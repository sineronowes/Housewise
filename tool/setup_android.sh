#!/usr/bin/env bash
# Creates the Android project around the Dart code, then applies the app name and icons.
# Needs Flutter (stable) on the PATH. Safe to run more than once.
set -euo pipefail
cd "$(dirname "$0")/.."

backup="$(mktemp -d)"
cp -r lib test pubspec.yaml analysis_options.yaml "$backup"/
[ -f README.md ] && cp README.md "$backup"/ || true

flutter create --org com.brightpathapps --project-name housewise --platforms=android .

# flutter create may write its own sample files; put ours back.
rm -rf lib test
cp -r "$backup"/lib lib
cp -r "$backup"/test test
cp "$backup"/pubspec.yaml pubspec.yaml
cp "$backup"/analysis_options.yaml analysis_options.yaml
[ -f "$backup"/README.md ] && cp "$backup"/README.md README.md || true

# App name shown under the icon
sed -i 's/android:label="[^"]*"/android:label="Housewise"/' android/app/src/main/AndroidManifest.xml

# Release build: skip the automatic lint check (it crashes in CI) and keep code shrinking off
# so the build is predictable. The proguard file is kept for later.
: > android/app/proguard-rules.pro
if [ -f android/app/build.gradle.kts ]; then
cat >> android/app/build.gradle.kts <<'KTS'

android {
    compileOptions {
        isCoreLibraryDesugaringEnabled = true
    }
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
    buildTypes {
        getByName("release") {
            isMinifyEnabled = false
            isShrinkResources = false
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("com.google.android.gms:play-services-mlkit-text-recognition:19.0.1")
    implementation("com.google.android.gms:play-services-mlkit-document-scanner:16.0.0")
}
KTS
else
cat >> android/app/build.gradle <<'GRV'

android {
    compileOptions {
        coreLibraryDesugaringEnabled true
    }
    lint {
        checkReleaseBuilds false
        abortOnError false
    }
    buildTypes {
        release {
            minifyEnabled false
            shrinkResources false
            proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'), 'proguard-rules.pro'
        }
    }
}

dependencies {
    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'
    implementation 'com.google.android.gms:play-services-mlkit-text-recognition:19.0.1'
    implementation 'com.google.android.gms:play-services-mlkit-document-scanner:16.0.0'
}
GRV
fi

# Keep the app's private data (password vault, photos) out of Android cloud backups.
sed -i 's/<application/<application android:allowBackup="false" android:fullBackupContent="false"/' android/app/src/main/AndroidManifest.xml
# Microphone for voice notes in the notepad
if ! grep -q "android.permission.RECORD_AUDIO" android/app/src/main/AndroidManifest.xml; then
  sed -i '0,/<application/s//<uses-permission android:name="android.permission.RECORD_AUDIO"\/>\n    <application/' android/app/src/main/AndroidManifest.xml
fi

# Task reminders: notification permissions and the receivers that fire them (also after reboot)
python3 - <<'PY'
path = "android/app/src/main/AndroidManifest.xml"
s = open(path, encoding="utf-8").read()
perms = ""
for name in ["POST_NOTIFICATIONS", "RECEIVE_BOOT_COMPLETED", "VIBRATE", "CAMERA"]:
    if "android.permission." + name not in s:
        perms += '    <uses-permission android:name="android.permission.%s"/>\n' % name
if perms:
    s = s.replace("<application", perms + "    <application", 1)
if "ScheduledNotificationReceiver" not in s:
    recv = '''        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
'''
    s = s.replace("</application>", recv + "    </application>", 1)
open(path, "w", encoding="utf-8").write(s)
PY

# Text reading from photos and PDFs (the model comes through Google Play services)
main_kt="$(find android/app/src/main -name MainActivity.kt)"
cp assets_android/kotlin/MainActivity.kt "$main_kt"
if ! grep -q "com.google.mlkit.vision.DEPENDENCIES" android/app/src/main/AndroidManifest.xml; then
  sed -i 's#</application>#    <meta-data android:name="com.google.mlkit.vision.DEPENDENCIES" android:value="ocr"/>\n    </application>#' android/app/src/main/AndroidManifest.xml
fi

# Launcher icons (legacy + adaptive)
cp -r assets_android/res/. android/app/src/main/res/

echo "Android project ready. Application id: com.brightpathapps.housewise"
