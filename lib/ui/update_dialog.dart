import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/update_service.dart';

/// Shows the Amharic update dialog ("አዲስ ስሪት አለ").
///
/// Safety rule: Even if `updateInfo.mandatory` is `true`, this dialog is
/// ALWAYS dismissible (`barrierDismissible: true` and "በኋላ" button enabled)
/// because an AAC app is a user's voice and must never block communication.
Future<void> showAppUpdateDialog(
  BuildContext context,
  AppUpdateInfo updateInfo,
) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => UpdateDialog(updateInfo: updateInfo),
  );
}

class UpdateDialog extends ConsumerStatefulWidget {
  const UpdateDialog({
    super.key,
    required this.updateInfo,
  });

  final AppUpdateInfo updateInfo;

  @override
  ConsumerState<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends ConsumerState<UpdateDialog> {
  bool _isDownloading = false;
  int _progressPercent = 0;
  String? _errorMessageAm;
  CancelToken? _cancelToken;

  @override
  void dispose() {
    if (_cancelToken != null && !_cancelToken!.isCancelled) {
      _cancelToken!.cancel('Dialog disposed');
    }
    super.dispose();
  }

  Future<void> _startDownload() async {
    final cancelToken = CancelToken();
    setState(() {
      _isDownloading = true;
      _progressPercent = 0;
      _errorMessageAm = null;
      _cancelToken = cancelToken;
    });

    final updateService = ref.read(updateServiceProvider);
    final result = await updateService.downloadAndInstallApk(
      updateInfo: widget.updateInfo,
      cancelToken: cancelToken,
      onProgressPercent: (pct) {
        if (!mounted) return;
        setState(() {
          _progressPercent = pct;
        });
      },
    );

    if (!mounted) return;

    if (result.isSuccess) {
      ref.invalidate(installedVersionNameProvider);
      final nav = Navigator.of(context);
      nav.pop();
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Row(
              children: [
                Icon(Icons.check_circle, color: Color(0xFF2E7D32)),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'ማውረድ ተጠናቋል (100%)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                ),
              ],
            ),
            content: Text(
              result.apkPath != null
                  ? 'አዲሱ ስሪት (${widget.updateInfo.versionName}) ወርዷል። የአንድሮይድ መጫኛው ተከፍቷል።'
                  : 'አዲሱ ስሪት (${widget.updateInfo.versionName}) በተሳካ ሁኔታ ወርዷል!',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('እሺ (OK)'),
              ),
            ],
          ),
        );
      }
      return;
    }

    if (result.status == UpdateInstallStatus.cancelled) {
      setState(() {
        _isDownloading = false;
        _cancelToken = null;
      });
      return;
    }

    setState(() {
      _isDownloading = false;
      _cancelToken = null;
      _errorMessageAm = result.messageAm ?? UpdateMessagesAm.downloadFailed;
    });
  }

  void _cancelDownload() {
    _cancelToken?.cancel('Cancelled by user');
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.updateInfo;
    return AlertDialog(
      key: const Key('app_update_dialog'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Row(
        children: [
          Icon(Icons.system_update_rounded, color: Color(0xFF0288D1), size: 28),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              UpdateMessagesAm.dialogTitle,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 20,
              ),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFE1F5FE),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'ስሪት (Version): ${info.versionName}',
                  key: const Key('update_dialog_version_name'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: Color(0xFF01579B),
                  ),
                ),
              ),
              if (info.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  info.notes,
                  key: const Key('update_dialog_notes'),
                  style: const TextStyle(
                    fontSize: 16,
                    height: 1.45,
                    color: Color(0xFF1E293B),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              const Text(
                UpdateMessagesAm.installPermissionExplanation,
                style: TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFF64748B),
                  height: 1.35,
                ),
              ),
              if (_isDownloading) ...[
                const SizedBox(height: 16),
                LinearProgressIndicator(
                  key: const Key('update_download_progress_bar'),
                  value: _progressPercent / 100.0,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(4),
                ),
                const SizedBox(height: 8),
                Text(
                  UpdateMessagesAm.downloadingProgress(_progressPercent),
                  key: const Key('update_download_progress_text'),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: Color(0xFF0288D1),
                  ),
                ),
              ],
              if (_errorMessageAm != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEBEE),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFEF5350)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: Color(0xFFC62828),
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessageAm!,
                          key: const Key('update_download_error_text'),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFB71C1C),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (_isDownloading)
          TextButton.icon(
            key: const Key('update_cancel_button'),
            onPressed: _cancelDownload,
            icon: const Icon(Icons.close),
            label: const Text(UpdateMessagesAm.cancel),
          ),
        TextButton(
          key: const Key('update_later_button'),
          onPressed: () {
            if (_isDownloading) {
              _cancelDownload();
            }
            Navigator.of(context).pop();
          },
          child: const Text(
            UpdateMessagesAm.later,
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
        ),
        if (!_isDownloading)
          FilledButton.icon(
            key: const Key('update_download_now_button'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF0288D1),
              foregroundColor: Colors.white,
              minimumSize: const Size(120, 44),
            ),
            onPressed: _startDownload,
            icon: const Icon(Icons.download_rounded, size: 20),
            label: const Text(
              UpdateMessagesAm.downloadNow,
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
          ),
      ],
    );
  }
}
