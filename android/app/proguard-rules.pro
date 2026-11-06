# Flutter Wrapper & Platform Channel Keep Rules
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.**  { *; }
-keep class io.flutter.util.**  { *; }
-keep class io.flutter.view.**  { *; }
-keep class io.flutter.**  { *; }
-keep class io.flutter.plugins.**  { *; }

# Flutter Play Store Split / Deferred Components (Offline AAC does not use dynamic modules)
-dontwarn com.google.android.play.core.**

# Application Native Entrypoints & Services
-keep class et.aac.ethiopian_aac.** { *; }

# Sqflite Native SQLite Database Engine
-keep class com.tekartik.sqflite.** { *; }

# Audioplayers Native Audio Engine
-keep class xyz.luan.audioplayers.** { *; }

# Record Native Audio Recording Engine
-keep class com.llfbandit.record.** { *; }

# Android Text-To-Speech Engine & Listeners
-keep class android.speech.tts.** { *; }

# General JNI and Reflection Safety
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod
-keepclasseswithmembers class * {
    native <methods>;
}
-keepclassmembers enum * {
    public static **[] values();
    public static ** valueOf(java.lang.String);
}
