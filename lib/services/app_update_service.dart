import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:socd_v1/services/app_launch_service.dart';

class AppUpdateService {
  AppUpdateService._();

  static final AppUpdateService instance = AppUpdateService._();
  static const String githubRepoOwner = 'Keru7114';
  static const String githubRepoName = 'socd_app';
  static const String githubRepoBranch = 'main';

  static const String versionManifestUrl =
      'https://api.github.com/repos/'
      '$githubRepoOwner/$githubRepoName/contents/web/update/version.json'
      '?ref=$githubRepoBranch';
  static const String versionManifestBaseUrl =
      'https://raw.githubusercontent.com/'
      '$githubRepoOwner/$githubRepoName/$githubRepoBranch/web/update/version.json';
  static const MethodChannel _channel = MethodChannel('socd_v1/app_update');
  static const String _downloadedPathPreferenceKey =
      'app_update.downloaded.path';
  static const String _downloadedVersionPreferenceKey =
      'app_update.downloaded.version';
  static const String _downloadedBuildPreferenceKey =
      'app_update.downloaded.build';

  final http.Client _client = http.Client();

  Future<AppUpdateCheckResult> checkForUpdate() async {
    if (kIsWeb || !Platform.isAndroid) {
      throw const AppUpdateException(
        'In-app APK updates are only available on Android devices.',
      );
    }

    final installedVersion = await _getInstalledVersion();
    final manifest = await _fetchRemoteManifest();
    final isUpdateAvailable =
        _compareVersions(installedVersion, manifest.latestVersion) < 0;
    final downloadedPackage =
        isUpdateAvailable ? await getDownloadedUpdate(manifest) : null;

    if (!isUpdateAvailable) {
      await clearDownloadedUpdate(deleteFile: true);
    }

    return AppUpdateCheckResult(
      currentVersion: installedVersion,
      manifest: manifest,
      isUpdateAvailable: isUpdateAvailable,
      downloadedPackage: downloadedPackage,
    );
  }

  Future<AppDownloadedPackage?> getDownloadedUpdate(
    AppUpdateManifest manifest,
  ) async {
    if (kIsWeb || !Platform.isAndroid) {
      return null;
    }

    final preferences = await SharedPreferences.getInstance();
    final storedPath = preferences.getString(_downloadedPathPreferenceKey);
    final storedVersion = preferences.getString(
      _downloadedVersionPreferenceKey,
    );
    final storedBuild = preferences.getInt(_downloadedBuildPreferenceKey);

    if (storedPath == null ||
        storedVersion != manifest.latestVersion.versionName ||
        storedBuild != manifest.latestVersion.buildNumber) {
      return null;
    }

    final targetFile = File(storedPath);
    if (!targetFile.existsSync()) {
      await clearDownloadedUpdate();
      return null;
    }

    final bytesDownloaded = await targetFile.length();
    if (bytesDownloaded <= 0) {
      await clearDownloadedUpdate(deleteFile: true);
      return null;
    }

    return AppDownloadedPackage(
      filePath: targetFile.path,
      bytesDownloaded: bytesDownloaded,
    );
  }

  Future<void> clearDownloadedUpdate({bool deleteFile = false}) async {
    final preferences = await SharedPreferences.getInstance();
    final storedPath = preferences.getString(_downloadedPathPreferenceKey);

    if (deleteFile && storedPath != null) {
      final targetFile = File(storedPath);
      if (targetFile.existsSync()) {
        await targetFile.delete();
      }
    }

    await preferences.remove(_downloadedPathPreferenceKey);
    await preferences.remove(_downloadedVersionPreferenceKey);
    await preferences.remove(_downloadedBuildPreferenceKey);
  }

  Future<AppDownloadedPackage> downloadUpdate({
    required AppUpdateCheckResult update,
    required void Function(AppUpdateDownloadProgress progress) onProgress,
  }) async {
    final cachedPackage = await getDownloadedUpdate(update.manifest);
    if (cachedPackage != null) {
      onProgress(
        AppUpdateDownloadProgress(
          receivedBytes: cachedPackage.bytesDownloaded,
          totalBytes: cachedPackage.bytesDownloaded,
        ),
      );
      return cachedPackage;
    }

    final updateDirectory = await _getUpdateDirectory();
    final targetFile = await _getDownloadedPackageFile(update.manifest);

    await _deleteStaleDownloadedPackages(
      updateDirectory,
      keepPath: targetFile.path,
    );
    await clearDownloadedUpdate();

    if (targetFile.existsSync()) {
      await targetFile.delete();
    }

    final request = http.Request('GET', update.manifest.apkUri);
    http.StreamedResponse response;

    try {
      response = await _client
          .send(request)
          .timeout(const Duration(minutes: 10));
    } on TimeoutException {
      throw const AppUpdateException(
        'The update download timed out. Please try again.',
      );
    } on SocketException {
      throw const AppUpdateException(
        'No internet connection. Connect to the internet and try again.',
      );
    } catch (_) {
      throw const AppUpdateException(
        'Unable to start the update download right now.',
      );
    }

    if (response.statusCode != 200) {
      throw AppUpdateException(
        'The APK download returned ${response.statusCode} from '
        '${update.manifest.apkUri}. Check apkUrl in version.json.',
      );
    }

    final contentType = response.headers['content-type'] ?? '';
    if (_looksLikeHtmlContentType(contentType)) {
      throw AppUpdateException(
        '${update.manifest.apkUri} is returning HTML instead of an APK. '
        'Point apkUrl in version.json to a direct .apk download URL.',
      );
    }

    final totalBytes = response.contentLength ?? 0;
    var receivedBytes = 0;
    onProgress(
      AppUpdateDownloadProgress(
        receivedBytes: receivedBytes,
        totalBytes: totalBytes,
      ),
    );

    var shouldDeleteIncompleteFile = false;
    final sink = targetFile.openWrite();
    try {
      await for (final chunk in response.stream) {
        if (receivedBytes == 0 && _looksLikeHtmlPayload(chunk)) {
          shouldDeleteIncompleteFile = true;
          throw AppUpdateException(
            '${update.manifest.apkUri} is returning HTML instead of an APK. '
            'Point apkUrl in version.json to a direct .apk download URL.',
          );
        }

        receivedBytes += chunk.length;
        sink.add(chunk);
        onProgress(
          AppUpdateDownloadProgress(
            receivedBytes: receivedBytes,
            totalBytes: totalBytes,
          ),
        );
      }
    } on AppUpdateException {
      shouldDeleteIncompleteFile = true;
      rethrow;
    } catch (_) {
      shouldDeleteIncompleteFile = true;
      throw const AppUpdateException(
        'The update download was interrupted. Please try again.',
      );
    } finally {
      await sink.close();
      if (shouldDeleteIncompleteFile && targetFile.existsSync()) {
        await targetFile.delete();
      }
    }

    if (receivedBytes <= 0 || !targetFile.existsSync()) {
      throw const AppUpdateException(
        'The downloaded APK is empty. Redeploy the release file and try again.',
      );
    }

    await _rememberDownloadedUpdate(update.manifest, targetFile);

    return AppDownloadedPackage(
      filePath: targetFile.path,
      bytesDownloaded: receivedBytes,
    );
  }

  Future<bool> canRequestPackageInstalls() async {
    if (kIsWeb || !Platform.isAndroid) {
      return false;
    }

    try {
      final result = await _channel.invokeMethod<bool>(
        'canRequestPackageInstalls',
      );
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> openInstallSettings() async {
    if (kIsWeb || !Platform.isAndroid) {
      throw const AppUpdateException(
        'Install permission settings are only available on Android.',
      );
    }

    try {
      await AppLaunchService.instance.markSkipSplashOnce();
      await _channel.invokeMethod<void>('openInstallSettings');
    } catch (_) {
      await AppLaunchService.instance.clearSkipSplashOnce();
      throw const AppUpdateException(
        'Unable to open the install permission settings.',
      );
    }
  }

  Future<void> enqueuePublicUpdateDownload(AppUpdateManifest manifest) async {
    if (kIsWeb || !Platform.isAndroid) {
      throw const AppUpdateException(
        'Manual replacement downloads are only available on Android devices.',
      );
    }

    try {
      await _channel.invokeMethod<void>('enqueuePublicApkDownload', {
        'url': manifest.apkUri.toString(),
        'fileName': _storedApkFileName(manifest),
      });
    } on PlatformException catch (error) {
      throw AppUpdateException(
        error.message ?? 'Unable to save the release APK to Downloads.',
        code: error.code,
      );
    } catch (_) {
      throw const AppUpdateException(
        'Unable to save the release APK to Downloads.',
      );
    }
  }

  Future<void> openUninstallCurrentApp() async {
    if (kIsWeb || !Platform.isAndroid) {
      throw const AppUpdateException(
        'App uninstall is only available on Android devices.',
      );
    }

    try {
      await AppLaunchService.instance.markSkipSplashOnce();
      await _channel.invokeMethod<void>('openUninstallScreen');
    } on PlatformException catch (error) {
      await AppLaunchService.instance.clearSkipSplashOnce();
      throw AppUpdateException(
        error.message ?? 'Unable to open the Android uninstall screen.',
        code: error.code,
      );
    } catch (_) {
      await AppLaunchService.instance.clearSkipSplashOnce();
      throw const AppUpdateException(
        'Unable to open the Android uninstall screen.',
      );
    }
  }

  Future<void> installDownloadedApk(String filePath) async {
    if (kIsWeb || !Platform.isAndroid) {
      throw const AppUpdateException(
        'APK installation is only available on Android devices.',
      );
    }

    if (filePath.trim().isEmpty) {
      throw const AppUpdateException('The downloaded APK path is missing.');
    }

    try {
      await AppLaunchService.instance.markSkipSplashOnce();
      await _channel.invokeMethod<void>('installApk', {'path': filePath});
    } on PlatformException catch (error) {
      await AppLaunchService.instance.clearSkipSplashOnce();
      throw AppUpdateException(
        error.message ?? 'Unable to open the Android installer.',
        code: error.code,
      );
    } catch (_) {
      await AppLaunchService.instance.clearSkipSplashOnce();
      throw const AppUpdateException('Unable to open the Android installer.');
    }
  }

  Future<AppVersionInfo> _getInstalledVersion() async {
    try {
      final payload = await _channel.invokeMapMethod<String, dynamic>(
        'getInstalledVersion',
      );

      if (payload == null) {
        throw const AppUpdateException(
          'The installed app version could not be read.',
        );
      }

      return AppVersionInfo(
        versionName:
            _readString(payload['versionName'], fallback: '0.0.0') ?? '0.0.0',
        buildNumber: _readInt(payload['buildNumber']) ?? 0,
      );
    } on PlatformException catch (error) {
      throw AppUpdateException(
        error.message ?? 'The installed app version could not be read.',
      );
    } catch (_) {
      throw const AppUpdateException(
        'The installed app version could not be read.',
      );
    }
  }

  Future<AppUpdateManifest> _fetchRemoteManifest() async {
    final requestUri = Uri.parse(versionManifestUrl);
    final metadataUri = Uri.parse(versionManifestBaseUrl);

    http.Response response;
    try {
      response = await _client
          .get(
            requestUri,
            headers: const {
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'socd-v1-updater',
            },
          )
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const AppUpdateException(
        'The update server took too long to respond.',
      );
    } on SocketException {
      throw const AppUpdateException(
        'No internet connection. Connect to the internet and try again.',
      );
    } catch (_) {
      throw const AppUpdateException(
        'Unable to reach the update server right now.',
      );
    }

    if (response.statusCode != 200) {
      throw AppUpdateException(
        'The update manifest returned ${response.statusCode}. Check that '
        'web/update/version.json exists in $githubRepoOwner/$githubRepoName.',
      );
    }

    final body = response.body.trim();
    if (body.isEmpty) {
      throw const AppUpdateException('The update manifest is empty.');
    }

    final lowerBody = body.toLowerCase();
    if (lowerBody.startsWith('<!doctype html') ||
        lowerBody.startsWith('<html')) {
      throw AppUpdateException(
        'The update manifest is returning HTML instead of JSON. Check '
        '$versionManifestUrl and make sure web/update/version.json is pushed '
        'to GitHub as a real JSON file.',
      );
    }

    try {
      final decoded = _decodeManifestJson(body);
      return AppUpdateManifest.fromJson(decoded, metadataUri: metadataUri);
    } on FormatException {
      throw const AppUpdateException('The update manifest is not valid JSON.');
    } on AppUpdateException {
      rethrow;
    } catch (_) {
      throw const AppUpdateException('Unable to parse the update manifest.');
    }
  }

  Map<String, dynamic> _decodeManifestJson(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! Map) {
      throw const AppUpdateException(
        'The update manifest must be a JSON object.',
      );
    }

    final payload = Map<String, dynamic>.from(decoded);
    final encodedContent = _readString(payload['content']);
    final encoding = _readString(payload['encoding'])?.toLowerCase();

    if (encodedContent == null || encoding != 'base64') {
      return payload;
    }

    try {
      final normalizedContent = encodedContent.replaceAll('\n', '');
      final manifestBody = utf8.decode(base64.decode(normalizedContent)).trim();
      final manifestJson = jsonDecode(manifestBody);
      if (manifestJson is! Map) {
        throw const AppUpdateException(
          'The update manifest must be a JSON object.',
        );
      }
      return Map<String, dynamic>.from(manifestJson);
    } on FormatException {
      throw const AppUpdateException('The update manifest is not valid JSON.');
    } on AppUpdateException {
      rethrow;
    } catch (_) {
      throw const AppUpdateException('Unable to parse the update manifest.');
    }
  }

  int _compareVersions(AppVersionInfo left, AppVersionInfo right) {
    final leftParts = left.versionParts;
    final rightParts = right.versionParts;
    final partCount =
        leftParts.length > rightParts.length
            ? leftParts.length
            : rightParts.length;

    for (var index = 0; index < partCount; index++) {
      final leftValue = index < leftParts.length ? leftParts[index] : 0;
      final rightValue = index < rightParts.length ? rightParts[index] : 0;

      if (leftValue != rightValue) {
        return leftValue.compareTo(rightValue);
      }
    }

    return left.buildNumber.compareTo(right.buildNumber);
  }

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const suffixes = ['B', 'KB', 'MB', 'GB'];
    var value = bytes.toDouble();
    var suffixIndex = 0;

    while (value >= 1024 && suffixIndex < suffixes.length - 1) {
      value /= 1024;
      suffixIndex++;
    }

    final precision =
        value >= 100
            ? 0
            : value >= 10
            ? 1
            : 2;
    return '${value.toStringAsFixed(precision)} ${suffixes[suffixIndex]}';
  }

  String _safeApkFileName(String value) {
    final sanitized = value
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');

    final fallback = sanitized.isEmpty ? 'safe_trike_update' : sanitized;
    return fallback.toLowerCase().endsWith('.apk') ? fallback : '$fallback.apk';
  }

  String _safeFileSegment(String value, {String fallback = 'update'}) {
    final sanitized = value
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return sanitized.isEmpty ? fallback : sanitized;
  }

  String _storedApkFileName(AppUpdateManifest manifest) {
    final version = _safeFileSegment(
      manifest.latestVersion.versionName,
      fallback: 'version',
    );
    final buildSuffix =
        manifest.latestVersion.buildNumber > 0
            ? manifest.latestVersion.buildNumber.toString()
            : '0';
    final baseFileName = _safeApkFileName(manifest.fileName);

    return _safeApkFileName('${version}_${buildSuffix}_$baseFileName');
  }

  Future<Directory> _getUpdateDirectory() async {
    final directory = await getApplicationSupportDirectory();
    final updateDirectory = Directory(
      _joinPath(directory.path, 'app_update_downloads'),
    );
    if (!updateDirectory.existsSync()) {
      await updateDirectory.create(recursive: true);
    }
    return updateDirectory;
  }

  Future<File> _getDownloadedPackageFile(AppUpdateManifest manifest) async {
    final updateDirectory = await _getUpdateDirectory();
    return File(_joinPath(updateDirectory.path, _storedApkFileName(manifest)));
  }

  Future<void> _rememberDownloadedUpdate(
    AppUpdateManifest manifest,
    File targetFile,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_downloadedPathPreferenceKey, targetFile.path);
    await preferences.setString(
      _downloadedVersionPreferenceKey,
      manifest.latestVersion.versionName,
    );
    await preferences.setInt(
      _downloadedBuildPreferenceKey,
      manifest.latestVersion.buildNumber,
    );
  }

  Future<void> _deleteStaleDownloadedPackages(
    Directory updateDirectory, {
    String? keepPath,
  }) async {
    if (!updateDirectory.existsSync()) {
      return;
    }

    await for (final entity in updateDirectory.list()) {
      if (entity is! File) {
        continue;
      }

      if (!entity.path.toLowerCase().endsWith('.apk')) {
        continue;
      }

      if (keepPath != null &&
          entity.path.toLowerCase() == keepPath.toLowerCase()) {
        continue;
      }

      await entity.delete();
    }
  }

  String _joinPath(String base, String child) {
    final separator = Platform.pathSeparator;
    if (base.endsWith(separator)) {
      return '$base$child';
    }
    return '$base$separator$child';
  }

  static String? _readString(dynamic value, {String? fallback}) {
    if (value == null) return fallback;
    final text = value.toString().trim();
    return text.isEmpty ? fallback : text;
  }

  static int? _readInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value == null) return null;
    return int.tryParse(value.toString().trim());
  }

  bool _looksLikeHtmlContentType(String value) {
    final normalized = value.trim().toLowerCase();
    return normalized.contains('text/html') ||
        normalized.contains('application/xhtml');
  }

  bool _looksLikeHtmlPayload(List<int> bytes) {
    if (bytes.isEmpty) return false;

    final preview =
        utf8
            .decode(bytes.take(240).toList(), allowMalformed: true)
            .trimLeft()
            .toLowerCase();
    return preview.startsWith('<!doctype html') ||
        preview.startsWith('<html') ||
        preview.startsWith('<head') ||
        preview.startsWith('<body');
  }
}

class AppUpdateCheckResult {
  const AppUpdateCheckResult({
    required this.currentVersion,
    required this.manifest,
    required this.isUpdateAvailable,
    this.downloadedPackage,
  });

  final AppVersionInfo currentVersion;
  final AppUpdateManifest manifest;
  final bool isUpdateAvailable;
  final AppDownloadedPackage? downloadedPackage;
}

class AppUpdateManifest {
  const AppUpdateManifest({
    required this.latestVersion,
    required this.apkUri,
    required this.fileName,
    this.title,
    this.notes,
    this.publishedAt,
    this.forceUpdate = false,
  });

  final AppVersionInfo latestVersion;
  final Uri apkUri;
  final String fileName;
  final String? title;
  final String? notes;
  final String? publishedAt;
  final bool forceUpdate;

  factory AppUpdateManifest.fromJson(
    Map<String, dynamic> json, {
    required Uri metadataUri,
  }) {
    final versionName =
        AppUpdateService._readString(json['version']) ??
        AppUpdateService._readString(json['versionName']) ??
        AppUpdateService._readString(json['latestVersion']) ??
        AppUpdateService._readString(json['latest_version']);

    if (versionName == null) {
      throw const AppUpdateException(
        'version.json is missing a version field.',
      );
    }

    final inlineBuildNumber =
        versionName.contains('+')
            ? int.tryParse(versionName.split('+').last.trim())
            : null;
    final latestVersion = AppVersionInfo(
      versionName: versionName.split('+').first.trim(),
      buildNumber:
          AppUpdateService._readInt(json['buildNumber']) ??
          AppUpdateService._readInt(json['versionCode']) ??
          AppUpdateService._readInt(json['build']) ??
          inlineBuildNumber ??
          0,
    );

    final apkUrl =
        AppUpdateService._readString(json['apkUrl']) ??
        AppUpdateService._readString(json['apk_url']) ??
        AppUpdateService._readString(json['downloadUrl']) ??
        AppUpdateService._readString(json['download_url']);

    if (apkUrl == null) {
      throw const AppUpdateException(
        'version.json is missing apkUrl. On Firebase Spark, host the APK '
        'elsewhere and set apkUrl to its direct download URL.',
      );
    }

    final notes = _readNotes(json);
    final fileName =
        AppUpdateService._readString(json['fileName']) ??
        AppUpdateService._readString(json['apkName']) ??
        metadataUri.resolve(apkUrl).pathSegments.last;

    return AppUpdateManifest(
      latestVersion: latestVersion,
      apkUri: metadataUri.resolve(apkUrl),
      fileName: fileName.isEmpty ? 'safe_trike_update.apk' : fileName,
      title: AppUpdateService._readString(json['title']),
      notes: notes,
      publishedAt:
          AppUpdateService._readString(json['publishedAt']) ??
          AppUpdateService._readString(json['releasedAt']) ??
          AppUpdateService._readString(json['date']),
      forceUpdate:
          json['force'] == true ||
          json['mandatory'] == true ||
          json['required'] == true,
    );
  }

  static String? _readNotes(Map<String, dynamic> json) {
    final direct =
        AppUpdateService._readString(json['notes']) ??
        AppUpdateService._readString(json['releaseNotes']) ??
        AppUpdateService._readString(json['release_notes']) ??
        AppUpdateService._readString(json['changelog']) ??
        AppUpdateService._readString(json['message']) ??
        AppUpdateService._readString(json['description']);
    if (direct != null) {
      return direct;
    }

    const listKeys = ['notes', 'releaseNotes', 'release_notes', 'changelog'];
    for (final key in listKeys) {
      final value = json[key];
      if (value is! List) continue;

      final items =
          value
              .map((entry) => AppUpdateService._readString(entry))
              .whereType<String>()
              .toList();
      if (items.isNotEmpty) {
        return items.join('\n');
      }
    }

    return null;
  }
}

class AppVersionInfo {
  const AppVersionInfo({required this.versionName, required this.buildNumber});

  final String versionName;
  final int buildNumber;

  List<int> get versionParts {
    final matches =
        RegExp(r'\d+')
            .allMatches(versionName)
            .map((match) => int.tryParse(match.group(0) ?? '0') ?? 0)
            .toList();
    return matches.isEmpty ? const [0] : matches;
  }

  String get label =>
      buildNumber > 0 ? '$versionName+$buildNumber' : versionName;
}

class AppUpdateDownloadProgress {
  const AppUpdateDownloadProgress({
    required this.receivedBytes,
    required this.totalBytes,
  });

  final int receivedBytes;
  final int totalBytes;

  bool get hasKnownTotal => totalBytes > 0;

  double? get fraction => hasKnownTotal ? receivedBytes / totalBytes : null;
}

class AppDownloadedPackage {
  const AppDownloadedPackage({
    required this.filePath,
    required this.bytesDownloaded,
  });

  final String filePath;
  final int bytesDownloaded;
}

class AppUpdateException implements Exception {
  const AppUpdateException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}
