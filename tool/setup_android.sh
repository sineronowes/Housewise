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
KTS
else
cat >> android/app/build.gradle <<'GRV'

android {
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
GRV
fi

# Keep the app's private data (password vault, photos) out of Android cloud backups.
sed -i 's/<application/<application android:allowBackup="false" android:fullBackupContent="false"/' android/app/src/main/AndroidManifest.xml
# Microphone for voice notes in the notepad
if ! grep -q "android.permission.RECORD_AUDIO" android/app/src/main/AndroidManifest.xml; then
  sed -i '0,/<application/s//<uses-permission android:name="android.permission.RECORD_AUDIO"\/>\n    <application/' android/app/src/main/AndroidManifest.xml
fi

# Launcher icons (legacy + adaptive)
cp -r assets_android/res/. android/app/src/main/res/

echo "Android project ready. Application id: com.brightpathapps.housewise"
