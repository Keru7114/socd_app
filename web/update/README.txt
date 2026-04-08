This app now reads its update manifest directly from GitHub raw content:
https://raw.githubusercontent.com/Keru7114/socd_app/main/web/update/version.json

Keep version.json in this folder and push it to the main branch so the updater
can read it without Firebase Hosting.

APK files should come from GitHub Releases, not from web hosting.

Recommended release asset pattern for this repo:
https://github.com/Keru7114/socd_app/releases/download/v1.0.1/app-release.apk

Release steps:
1. Build app-release.apk for the version you want to ship.
2. Create a GitHub release tag like v1.0.1 in Keru7114/socd_app.
3. Upload app-release.apk as the release asset.
4. Update web/update/version.json with the matching version, buildNumber, and apkUrl.
5. Push version.json to GitHub.

If apkUrl points to an HTML page instead of a direct APK file, the app update
dialog will reject it and show an error.
