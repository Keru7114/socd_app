Keep only version.json in this folder when using Firebase Spark.

Firebase Spark cannot host Android .apk files, so the updater must download the
APK from GitHub Releases or another host.

Recommended GitHub Releases pattern:
https://github.com/OWNER/REPO/releases/download/v1.0.0/app-release.apk

Steps:
1. Build app-release.apk
2. Create a GitHub release tag like v1.0.0
3. Upload app-release.apk as a release asset
4. Set apkUrl in version.json to the direct release asset URL
5. Deploy Firebase Hosting so version.json updates

If apkUrl points to an HTML page instead of a direct APK file, the app update
dialog will reject it and show an error.
