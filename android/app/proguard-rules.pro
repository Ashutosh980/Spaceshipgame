# R8 / ProGuard rules for release builds (minifyEnabled true in build.gradle).
# Most libraries (Flutter plugins, Firebase, Google Mobile Ads) ship their own
# consumer rules; these cover the gaps.

# Flutter engine and plugin registration are reached by reflection.
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class io.flutter.embedding.** { *; }

# Flutter references Play Core (deferred components) even when the app does
# not use it; without this R8 fails with "Missing class" errors.
-dontwarn com.google.android.play.core.**

# Google Mobile Ads (AdMob) and User Messaging Platform (GDPR consent).
-keep class com.google.android.gms.ads.** { *; }
-keep class com.google.android.ump.** { *; }

# Firebase: keep model classes and Crashlytics stack trace info.
-keep class com.google.firebase.** { *; }
-keepattributes SourceFile,LineNumberTable
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod
-keep public class * extends java.lang.Exception

# WorkManager (pulled in by Google Mobile Ads) creates its Room database
# (androidx.work.impl.WorkDatabase_Impl) by reflection at app start. If R8
# strips the generated class, the app crashes on launch with
# "Failed to create an instance of androidx.work.impl.WorkDatabase".
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class androidx.work.** { *; }
-dontwarn androidx.work.**
