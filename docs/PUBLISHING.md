# From this folder to Google Play

Status: the first version built successfully on GitHub. Newer features (meters, notebook) are written but each new build is the first compile of them; if a build shows an error, send me the error text and I will fix it.

## 1. Google Play developer account
- Register at play.google.com/console (one-time fee of about USD 25, identity verification needed).
- Personal accounts created recently must first run a **closed test with at least 12 testers for 14 days** before production access. Check the current rule in the console.

## 2. Build the app (pick one)

### A. No computer needed: GitHub Actions (free)
1. Create a GitHub account and a new **private** repository.
2. Upload everything in this folder (keep the `.github`, `lib`, `tool`, `test`, `assets_android` folders).
3. Every time you upload files (a commit), GitHub builds the **APK** automatically. Open the **Actions** tab, open the newest run, and download `housewise-apk` from Artifacts at the bottom. Install it on your phone to test.
4. When you are ready to publish, open **Actions > Build Android release > Run workflow**. That run also builds the **AAB** and offers it as a separate download, `housewise-aab`.

### B. On a PC (Windows, Mac or Linux)
1. Install Flutter (flutter.dev) and Android Studio (for the Android SDK), then run `flutter doctor`.
2. In this folder run:
   ```
   bash tool/setup_android.sh     # on Windows use Git Bash or WSL
   flutter pub get
   flutter test
   flutter build appbundle --release
   ```
   The bundle is at `build/app/outputs/bundle/release/app-release.aab`.
   (For a test APK only, run `flutter build apk --release`.)

## 3. Create your upload key (once) and keep it safe
```
keytool -genkey -v -keystore upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```
- Back up `upload.jks` and the passwords in two places. Never put the file in a public repository.
- Enrol in **Play App Signing** when you create the app (the default). Google then holds the final signing key, and a lost upload key can be reset.

**Sign the bundle**
- PC: `KS_PASS=yourpassword bash tool/sign_aab.sh upload.jks upload` gives `housewise_v1_signed.aab`.
- GitHub: add repository secrets `KEYSTORE_BASE64` (output of `base64 -w0 upload.jks`), `KEYSTORE_PASSWORD` and `KEY_ALIAS` (`upload`). The workflow then produces the signed bundle automatically.

Play rejects bundles signed with the default debug key, so do not upload an unsigned build.

## 4. Create the app in Play Console
1. **Create app**: name `Housewise: Budget & Bills`, default language English, App, Free.
2. Fill **App content** and **Store listing** using `store/listing.md` (all text and answers are ready).
3. Host `store/privacy_policy.md` as a web page (GitHub Pages or Google Sites work), put your email in it, and paste the URL.
4. Upload `store/icon_512.png`, `store/feature_graphic_1024x500.png` and at least 2 phone screenshots from the APK.
5. **Testing > Closed testing** (or Internal testing first): upload the signed `.aab`, add testers, roll out.
6. After the testing period, apply for production and roll out.

## 5. Updating later
Increase the number after `+` in `pubspec.yaml` (for example `1.0.1+2`) for every upload, rebuild, sign, upload.

## Things to check before release
- Application id is `com.brightpathapps.housewise`. It cannot change after publishing.
- Play requires a recent target API level. The newest stable Flutter handles this; the console warns you if it is too old.
- The bill estimator ships with sample slab rates (labelled in the app). Users enter their own rates.
- Receipt and warranty photos use the phone's camera app or gallery; the app has no internet code of its own. After each build the log of the step "Show permissions used by the APK" lists every permission the app asks for. Check it, and answer Data safety in Play Console to match (the app itself sends no data anywhere).
- Not included yet (planned for later phases): currency rates, push reminders, backup/restore, PDF/Excel export, khata, ads, PIN lock.
