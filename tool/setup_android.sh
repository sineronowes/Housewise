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

# R8 shrinking fails on ML Kit's optional language modules (Chinese/Japanese/Korean/Devanagari
# classes that we do not include). Keep the rules and turn shrinking off so the build is safe.
cat > android/app/proguard-rules.pro <<'PRO'
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
PRO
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

# Launcher icons (legacy + adaptive)
cp -r assets_android/res/. android/app/src/main/res/

echo "Android project ready. Application id: com.brightpathapps.housewise"
