package et.aac.ethiopian_aac

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.admin.DevicePolicyManager
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import org.json.JSONObject
import java.io.File
import java.io.RandomAccessFile
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import javax.net.ssl.HttpsURLConnection

object AutoUpdateManager {
    private const val UPDATE_JSON_URL =
        "https://raw.githubusercontent.com/habtshd/aac-updates/main/version.json"
    private const val PREFS_NAME = "aac_auto_update_prefs"
    private const val KEY_AUTO_UPDATE_ENABLED = "auto_update_enabled"
    private const val KEY_PENDING_APK_PATH = "pending_apk_path"
    private const val KEY_PENDING_VERSION_CODE = "pending_version_code"
    private const val KEY_PENDING_VERSION_NAME = "pending_version_name"
    private const val KEY_AWAITING_INSTALL_PERMISSION = "awaiting_install_permission"
    private const val KEY_DISMISSED_VERSION_CODE = "dismissed_version_code"

    private const val PERIODIC_JOB_ID = 9402
    private const val IMMEDIATE_JOB_ID = 9403
    private const val NOTIFICATION_CHANNEL_ID = "aac_auto_updates"
    private const val NOTIFICATION_ID = 9404

    const val ACTION_INSTALL_STATUS = "et.aac.ethiopian_aac.ACTION_UPDATE_INSTALL_STATUS"

    private const val PARALLEL_CONNECTIONS = 6
    private const val PARALLEL_THRESHOLD_BYTES = 2L * 1024L * 1024L

    private val running = AtomicBoolean(false)

    fun schedule(context: Context, triggerImmediate: Boolean = false) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP) return
        val appCtx = context.applicationContext
        val prefs = appCtx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(KEY_AUTO_UPDATE_ENABLED, true)) return

        val scheduler = appCtx.getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler
            ?: return
        val component = ComponentName(appCtx, AutoUpdateJobService::class.java)

        val hasPeriodic = scheduler.allPendingJobs.any { it.id == PERIODIC_JOB_ID }
        if (!hasPeriodic) {
            val periodic = JobInfo.Builder(PERIODIC_JOB_ID, component)
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setPeriodic(15L * 60L * 1000L)
                .setPersisted(true)
                .build()
            scheduler.schedule(periodic)
        }

        if (triggerImmediate) {
            val immediate = JobInfo.Builder(IMMEDIATE_JOB_ID, component)
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setOverrideDeadline(24L * 60L * 60L * 1000L)
                .build()
            scheduler.schedule(immediate)
        }
    }

    fun checkAndUpdateNow(context: Context) {
        val appCtx = context.applicationContext
        if (!running.compareAndSet(false, true)) return
        try {
            val prefs = appCtx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            if (!prefs.getBoolean(KEY_AUTO_UPDATE_ENABLED, true)) return

            val currentCode = getCurrentVersionCode(appCtx)
            val manifest = fetchManifest() ?: return
            val latestCode = manifest.optLong("latestVersionCode", 0L)
            val versionName = manifest.optString("versionName", "").trim()
            val apkUrl = manifest.optString("apkUrl", "").trim()
            val expectedSha = manifest.optString("sha256", "").trim().lowercase()

            if (latestCode <= currentCode || !apkUrl.startsWith("https://")) {
                cleanupUpdateApks(appCtx)
                clearPending(appCtx)
                return
            }
            if (prefs.getLong(KEY_DISMISSED_VERSION_CODE, 0L) == latestCode) {
                return
            }

            val safeVer = versionName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
            val targetApk = File(appCtx.cacheDir, "ethiopian_aac_update_${safeVer}_$latestCode.apk")

            if (!targetApk.exists() ||
                (expectedSha.isNotEmpty() && computeSha256(targetApk) != expectedSha)
            ) {
                targetApk.delete()
                val ok = downloadApk(apkUrl, targetApk)
                if (!ok || !targetApk.exists() || targetApk.length() <= 0L) {
                    targetApk.delete()
                    return
                }
                if (expectedSha.isNotEmpty() && computeSha256(targetApk) != expectedSha) {
                    targetApk.delete()
                    return
                }
            }

            prefs.edit()
                .putString(KEY_PENDING_APK_PATH, targetApk.absolutePath)
                .putLong(KEY_PENDING_VERSION_CODE, latestCode)
                .putString(KEY_PENDING_VERSION_NAME, versionName)
                .apply()

            installApk(appCtx, targetApk, latestCode, versionName)
        } catch (_: Exception) {
        } finally {
            running.set(false)
        }
    }

    fun resumePendingInstallIfReady(context: Context) {
        val appCtx = context.applicationContext
        val prefs = appCtx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val path = prefs.getString(KEY_PENDING_APK_PATH, null) ?: return
        val versionCode = prefs.getLong(KEY_PENDING_VERSION_CODE, 0L)
        val versionName = prefs.getString(KEY_PENDING_VERSION_NAME, "") ?: ""
        if (versionCode <= getCurrentVersionCode(appCtx)) {
            cleanupUpdateApks(appCtx)
            clearPending(appCtx)
            cancelNotification(appCtx)
            return
        }
        // Only auto-resume on Activity resume when we were waiting for the user
        // to grant "Install unknown apps" in system Settings—never re-launch an
        // already-prompted or cancelled PackageInstaller confirmation dialog.
        if (!prefs.getBoolean(KEY_AWAITING_INSTALL_PERMISSION, false)) {
            return
        }
        val canInstall = Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            appCtx.packageManager.canRequestPackageInstalls()
        if (!canInstall) return
        val file = File(path)
        if (!file.exists() || file.length() <= 0L) {
            clearPending(appCtx)
            return
        }
        prefs.edit().putBoolean(KEY_AWAITING_INSTALL_PERMISSION, false).apply()
        Executors.newSingleThreadExecutor().execute {
            installApk(appCtx, file, versionCode, versionName)
        }
    }

    fun installApk(
        context: Context,
        apkFile: File,
        versionCode: Long = 0L,
        versionName: String = ""
    ): Boolean {
        if (!apkFile.exists() || apkFile.length() <= 0L) return false
        val appCtx = context.applicationContext

        val dpm = appCtx.getSystemService(Context.DEVICE_POLICY_SERVICE) as? DevicePolicyManager
        val isDeviceOwner = dpm?.isDeviceOwnerApp(appCtx.packageName) == true
        val canInstall = isDeviceOwner ||
            Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            appCtx.packageManager.canRequestPackageInstalls()

        if (!canInstall) {
            appCtx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putBoolean(KEY_AWAITING_INSTALL_PERMISSION, true)
                .apply()
            val permIntent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${appCtx.packageName}")
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            postUpdateNotification(appCtx, versionName, permIntent)
            return false
        }
        appCtx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY_AWAITING_INSTALL_PERMISSION, false)
            .apply()

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP) return false

        val installer = appCtx.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(appCtx.packageName)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
        }

        var session: PackageInstaller.Session? = null
        return try {
            val sessionId = installer.createSession(params)
            session = installer.openSession(sessionId)
            session.openWrite("base.apk", 0, apkFile.length()).use { out ->
                apkFile.inputStream().use { input ->
                    input.copyTo(out, 64 * 1024)
                }
                session.fsync(out)
            }

            val callbackIntent = Intent(appCtx, AutoUpdateReceiver::class.java).apply {
                action = ACTION_INSTALL_STATUS
                putExtra(KEY_PENDING_VERSION_CODE, versionCode)
                putExtra(KEY_PENDING_VERSION_NAME, versionName)
            }
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val pendingIntent = PendingIntent.getBroadcast(appCtx, sessionId, callbackIntent, flags)
            session.commit(pendingIntent.intentSender)
            true
        } catch (_: Exception) {
            session?.abandon()
            false
        }
    }

    internal fun cleanupUpdateApks(context: Context) {
        try {
            context.cacheDir.listFiles()?.forEach { f ->
                if (f.isFile &&
                    f.name.startsWith("ethiopian_aac_update_") &&
                    (f.name.endsWith(".apk") || f.name.endsWith(".part"))
                ) {
                    f.delete()
                }
            }
        } catch (_: Exception) {
        }
    }

    internal fun clearPending(context: Context) {
        context.applicationContext
            .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .remove(KEY_PENDING_APK_PATH)
            .remove(KEY_PENDING_VERSION_CODE)
            .remove(KEY_PENDING_VERSION_NAME)
            .remove(KEY_AWAITING_INSTALL_PERMISSION)
            .apply()
    }

    internal fun markVersionDismissed(context: Context, versionCode: Long) {
        if (versionCode <= 0L) return
        context.applicationContext
            .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putLong(KEY_DISMISSED_VERSION_CODE, versionCode)
            .apply()
    }

    internal fun cancelNotification(context: Context) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        nm?.cancel(NOTIFICATION_ID)
    }

    internal fun postUpdateNotification(
        context: Context,
        versionName: String,
        actionIntent: Intent
    ) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                NOTIFICATION_CHANNEL_ID,
                "App Updates",
                NotificationManager.IMPORTANCE_HIGH
            )
            nm.createNotificationChannel(channel)
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pi = PendingIntent.getActivity(context, NOTIFICATION_ID, actionIntent, flags)
        val label = if (versionName.isNotEmpty()) "v$versionName" else "New version"
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            android.app.Notification.Builder(context, NOTIFICATION_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            android.app.Notification.Builder(context)
        }
        val notification = builder
            .setSmallIcon(android.R.drawable.stat_sys_download_done)
            .setContentTitle("Ethiopian AAC $label Ready")
            .setContentText("Tap to finish installing the update.")
            .setContentIntent(pi)
            .setAutoCancel(true)
            .build()
        nm.notify(NOTIFICATION_ID, notification)
    }

    private fun getCurrentVersionCode(context: Context): Long {
        return try {
            val info = context.packageManager.getPackageInfo(context.packageName, 0)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                info.versionCode.toLong()
            }
        } catch (_: Exception) {
            0L
        }
    }

    private fun fetchManifest(): JSONObject? {
        val url = "$UPDATE_JSON_URL?t=${System.currentTimeMillis()}"
        val conn = (URL(url).openConnection() as HttpsURLConnection).apply {
            connectTimeout = 15_000
            readTimeout = 15_000
            setRequestProperty("Cache-Control", "no-cache")
            setRequestProperty("Pragma", "no-cache")
        }
        return try {
            if (conn.responseCode != HttpURLConnection.HTTP_OK) return null
            val body = conn.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
                .trimStart('\uFEFF')
            JSONObject(body)
        } finally {
            conn.disconnect()
        }
    }

    private fun downloadApk(urlStr: String, target: File): Boolean {
        val part = File(target.parentFile, "${target.name}.part")
        part.delete()
        val total = probeContentLengthForParallel(urlStr)
        val ok = if (total != null && total >= PARALLEL_THRESHOLD_BYTES) {
            downloadParallel(urlStr, part, total)
        } else {
            downloadSingle(urlStr, part)
        }
        if (!ok) {
            part.delete()
            return false
        }
        return part.renameTo(target)
    }

    private fun probeContentLengthForParallel(urlStr: String): Long? {
        return try {
            val conn = (URL(urlStr).openConnection() as HttpsURLConnection).apply {
                requestMethod = "HEAD"
                instanceFollowRedirects = true
                connectTimeout = 10_000
                readTimeout = 10_000
            }
            try {
                if (conn.responseCode !in 200..299) return null
                val acceptRanges = conn.getHeaderField("Accept-Ranges")?.lowercase() ?: ""
                if (!acceptRanges.contains("bytes")) return null
                val len = conn.getHeaderFieldLong("Content-Length", -1L)
                if (len >= PARALLEL_THRESHOLD_BYTES) len else null
            } finally {
                conn.disconnect()
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun downloadParallel(urlStr: String, part: File, total: Long): Boolean {
        val raf = RandomAccessFile(part, "rw")
        raf.setLength(total)
        val writeLock = Any()
        val chunkSize = (total + PARALLEL_CONNECTIONS - 1L) / PARALLEL_CONNECTIONS
        val pool = Executors.newFixedThreadPool(PARALLEL_CONNECTIONS)
        val failed = AtomicBoolean(false)
        val futures = mutableListOf<java.util.concurrent.Future<*>>()

        try {
            for (i in 0 until PARALLEL_CONNECTIONS) {
                val start = i * chunkSize
                if (start >= total) break
                val end = minOf(start + chunkSize - 1L, total - 1L)
                futures.add(pool.submit {
                    var cursor = start
                    var attempts = 0
                    while (cursor <= end && !failed.get()) {
                        val before = cursor
                        try {
                            val conn = (URL(urlStr).openConnection() as HttpsURLConnection).apply {
                                instanceFollowRedirects = true
                                connectTimeout = 30_000
                                readTimeout = 60_000
                                setRequestProperty("Range", "bytes=$cursor-$end")
                            }
                            try {
                                if (conn.responseCode != HttpURLConnection.HTTP_PARTIAL) {
                                    throw IllegalStateException("Expected 206, got ${conn.responseCode}")
                                }
                                val buf = ByteArray(64 * 1024)
                                conn.inputStream.use { input ->
                                    while (cursor <= end) {
                                        val maxRead = minOf(buf.size.toLong(), end - cursor + 1L).toInt()
                                        val read = input.read(buf, 0, maxRead)
                                        if (read <= 0) break
                                        synchronized(writeLock) {
                                            raf.seek(cursor)
                                            raf.write(buf, 0, read)
                                        }
                                        cursor += read
                                    }
                                }
                            } finally {
                                conn.disconnect()
                            }
                        } catch (_: Exception) {
                            attempts = if (cursor > before) 0 else attempts + 1
                            if (attempts >= 5) {
                                failed.set(true)
                                break
                            }
                            try {
                                Thread.sleep(2000L)
                            } catch (_: InterruptedException) {
                                failed.set(true)
                                break
                            }
                        }
                    }
                })
            }
            for (f in futures) {
                f.get()
            }
            return !failed.get()
        } catch (_: Exception) {
            return false
        } finally {
            pool.shutdownNow()
            try {
                raf.close()
            } catch (_: Exception) {
            }
        }
    }

    private fun downloadSingle(urlStr: String, part: File): Boolean {
        return try {
            val conn = (URL(urlStr).openConnection() as HttpsURLConnection).apply {
                instanceFollowRedirects = true
                connectTimeout = 30_000
                readTimeout = 60_000
            }
            try {
                if (conn.responseCode !in 200..299) return false
                part.outputStream().use { out ->
                    conn.inputStream.use { input ->
                        input.copyTo(out, 64 * 1024)
                    }
                }
                true
            } finally {
                conn.disconnect()
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun computeSha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        val buf = ByteArray(64 * 1024)
        file.inputStream().use { input ->
            var read: Int
            while (input.read(buf).also { read = it } > 0) {
                digest.update(buf, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }
}

class AutoUpdateJobService : JobService() {
    override fun onStartJob(params: JobParameters?): Boolean {
        Executors.newSingleThreadExecutor().execute {
            try {
                AutoUpdateManager.checkAndUpdateNow(applicationContext)
            } finally {
                jobFinished(params, false)
            }
        }
        return true
    }

    override fun onStopJob(params: JobParameters?): Boolean = true
}

class AutoUpdateReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        when (action) {
            Intent.ACTION_MY_PACKAGE_REPLACED -> {
                AutoUpdateManager.cleanupUpdateApks(context)
                AutoUpdateManager.clearPending(context)
                AutoUpdateManager.cancelNotification(context)
                AutoUpdateManager.schedule(context, triggerImmediate = false)
            }

            AutoUpdateManager.ACTION_INSTALL_STATUS -> {
                val status = intent.getIntExtra(
                    PackageInstaller.EXTRA_STATUS,
                    PackageInstaller.STATUS_FAILURE
                )
                when (status) {
                    PackageInstaller.STATUS_SUCCESS -> {
                        AutoUpdateManager.cleanupUpdateApks(context)
                        AutoUpdateManager.clearPending(context)
                        AutoUpdateManager.cancelNotification(context)
                    }

                    PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                        @Suppress("DEPRECATION")
                        val confirmIntent =
                            intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT) ?: return
                        confirmIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        if (MainActivity.isInForeground) {
                            try {
                                context.startActivity(confirmIntent)
                            } catch (_: Exception) {
                            }
                        } else {
                            val versionName = intent.getStringExtra("pending_version_name") ?: ""
                            AutoUpdateManager.postUpdateNotification(
                                context,
                                versionName,
                                confirmIntent
                            )
                        }
                    }

                    else -> {
                        val dismissedCode = intent.getLongExtra("pending_version_code", 0L)
                        if (status == PackageInstaller.STATUS_FAILURE_ABORTED && dismissedCode > 0L) {
                            AutoUpdateManager.markVersionDismissed(context, dismissedCode)
                        }
                        AutoUpdateManager.clearPending(context)
                        AutoUpdateManager.cancelNotification(context)
                    }
                }
            }
        }
    }
}
