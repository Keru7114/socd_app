import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:socd_v1/services/app_update_service.dart';
import 'package:socd_v1/theme/app_theme.dart';

Future<void> showAppUpdateDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _AppUpdateDialog(),
  );
}

Future<void> showAppUpdateDialogIfAvailable(BuildContext context) async {
  try {
    final result = await AppUpdateService.instance.checkForUpdate();
    if (!context.mounted || !result.isUpdateAvailable) {
      return;
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _AppUpdateDialog(initialResult: result),
    );
  } on AppUpdateException {
    return;
  } catch (_) {
    return;
  }
}

enum _AppUpdatePhase {
  checking,
  available,
  noUpdate,
  downloading,
  readyToInstall,
  replacementFlowStarted,
  launchedInstaller,
  error,
}

class _AppUpdateDialog extends StatefulWidget {
  const _AppUpdateDialog({this.initialResult});

  final AppUpdateCheckResult? initialResult;

  @override
  State<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<_AppUpdateDialog>
    with WidgetsBindingObserver {
  final AppUpdateService _updateService = AppUpdateService.instance;

  _AppUpdatePhase _phase = _AppUpdatePhase.checking;
  AppUpdateCheckResult? _result;
  AppUpdateDownloadProgress? _progress;
  String? _downloadedApkPath;
  String? _errorMessage;
  bool _needsInstallPermission = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final initialResult = widget.initialResult;
    if (initialResult != null) {
      final downloadedPackage = initialResult.downloadedPackage;
      _result = initialResult;
      _downloadedApkPath = downloadedPackage?.filePath;
      _progress =
          downloadedPackage == null
              ? null
              : AppUpdateDownloadProgress(
                receivedBytes: downloadedPackage.bytesDownloaded,
                totalBytes: downloadedPackage.bytesDownloaded,
              );
      _phase =
          downloadedPackage != null
              ? _AppUpdatePhase.readyToInstall
              : initialResult.isUpdateAvailable
              ? _AppUpdatePhase.available
              : _AppUpdatePhase.noUpdate;
      if (downloadedPackage != null) {
        unawaited(_refreshInstallPermission());
      }
      return;
    }

    _checkForUpdates();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_phase != _AppUpdatePhase.readyToInstall || !_needsInstallPermission) {
      return;
    }

    _refreshInstallPermission();
  }

  Future<void> _checkForUpdates() async {
    setState(() {
      _phase = _AppUpdatePhase.checking;
      _result = null;
      _errorMessage = null;
      _progress = null;
      _downloadedApkPath = null;
      _needsInstallPermission = false;
    });

    try {
      final result = await _updateService.checkForUpdate();
      final downloadedPackage = result.downloadedPackage;
      final needsPermission =
          downloadedPackage == null
              ? false
              : !await _updateService.canRequestPackageInstalls();
      if (!mounted) return;

      setState(() {
        _result = result;
        _downloadedApkPath = downloadedPackage?.filePath;
        _progress =
            downloadedPackage == null
                ? null
                : AppUpdateDownloadProgress(
                  receivedBytes: downloadedPackage.bytesDownloaded,
                  totalBytes: downloadedPackage.bytesDownloaded,
                );
        _needsInstallPermission = needsPermission;
        _phase =
            downloadedPackage != null
                ? _AppUpdatePhase.readyToInstall
                : result.isUpdateAvailable
                ? _AppUpdatePhase.available
                : _AppUpdatePhase.noUpdate;
      });
    } on AppUpdateException catch (error) {
      if (!mounted) return;
      setState(() {
        _phase = _AppUpdatePhase.error;
        _errorMessage = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _AppUpdatePhase.error;
        _errorMessage = 'Unable to check for updates right now.';
      });
    }
  }

  Future<void> _downloadUpdate() async {
    final result = _result;
    if (result == null) return;

    setState(() {
      _phase = _AppUpdatePhase.downloading;
      _errorMessage = null;
      _progress = const AppUpdateDownloadProgress(
        receivedBytes: 0,
        totalBytes: 0,
      );
      _downloadedApkPath = null;
    });

    try {
      final downloadedPackage = await _updateService.downloadUpdate(
        update: result,
        onProgress: (progress) {
          if (!mounted) return;
          setState(() {
            _progress = progress;
          });
        },
      );

      if (!mounted) return;
      final needsPermission = !await _updateService.canRequestPackageInstalls();
      if (!mounted) return;

      setState(() {
        _phase = _AppUpdatePhase.readyToInstall;
        _downloadedApkPath = downloadedPackage.filePath;
        _needsInstallPermission = needsPermission;
      });

      if (!needsPermission) {
        await _launchInstaller(downloadedPackage.filePath);
      }
    } on AppUpdateException catch (error) {
      if (!mounted) return;
      setState(() {
        _phase = _AppUpdatePhase.error;
        _errorMessage = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _AppUpdatePhase.error;
        _errorMessage = 'Unable to download the update right now.';
      });
    }
  }

  Future<void> _launchInstaller(String filePath) async {
    try {
      await _updateService.installDownloadedApk(filePath);
      if (!mounted) return;

      setState(() {
        _phase = _AppUpdatePhase.launchedInstaller;
        _needsInstallPermission = false;
      });
    } on AppUpdateException catch (error) {
      if (error.code == 'signature_mismatch') {
        await _startReplacementInstall();
        return;
      }
      if (!mounted) return;
      setState(() {
        _phase = _AppUpdatePhase.error;
        _errorMessage = error.message;
      });
    }
  }

  Future<void> _refreshInstallPermission() async {
    final canInstall = await _updateService.canRequestPackageInstalls();
    if (!mounted) return;

    setState(() {
      _needsInstallPermission = !canInstall;
    });
  }

  Future<void> _openInstallSettings() async {
    try {
      await _updateService.openInstallSettings();
      if (!mounted) return;
      setState(() {
        _needsInstallPermission = true;
      });
    } on AppUpdateException catch (error) {
      if (!mounted) return;
      setState(() {
        _phase = _AppUpdatePhase.error;
        _errorMessage = error.message;
      });
    }
  }

  Future<void> _openUninstallCurrentApp() async {
    try {
      await _updateService.openUninstallCurrentApp();
    } on AppUpdateException catch (error) {
      if (!mounted) return;
      setState(() {
        _phase = _AppUpdatePhase.error;
        _errorMessage = error.message;
      });
    }
  }

  Future<void> _startReplacementInstall() async {
    final result = _result;
    if (result == null) return;

    try {
      await _updateService.enqueuePublicUpdateDownload(result.manifest);
      if (!mounted) return;

      setState(() {
        _phase = _AppUpdatePhase.replacementFlowStarted;
        _errorMessage = null;
      });

      await _openUninstallCurrentApp();
    } on AppUpdateException catch (error) {
      if (!mounted) return;
      setState(() {
        _phase = _AppUpdatePhase.error;
        _errorMessage = error.message;
      });
    }
  }

  Future<void> _installUpdate() async {
    final filePath = _downloadedApkPath;
    if (filePath == null) return;

    final canInstall = await _updateService.canRequestPackageInstalls();
    if (!mounted) return;

    if (!canInstall) {
      setState(() {
        _needsInstallPermission = true;
      });
      await _openInstallSettings();
      return;
    }

    await _launchInstaller(filePath);
  }

  int get _activeStep {
    switch (_phase) {
      case _AppUpdatePhase.downloading:
        return 1;
      case _AppUpdatePhase.readyToInstall:
      case _AppUpdatePhase.replacementFlowStarted:
      case _AppUpdatePhase.launchedInstaller:
        return 2;
      case _AppUpdatePhase.checking:
      case _AppUpdatePhase.available:
      case _AppUpdatePhase.noUpdate:
      case _AppUpdatePhase.error:
        return 0;
    }
  }

  Widget _buildStep({
    required IconData icon,
    required String label,
    required int index,
  }) {
    final isActive = _activeStep == index;
    final isComplete = _activeStep > index;

    final backgroundColor =
        isComplete
            ? AppTheme.blue
            : isActive
            ? AppTheme.cyan
            : const Color(0xFFE2E8F0);
    final iconColor = isComplete || isActive ? Colors.white : AppTheme.muted;

    return Expanded(
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            style: GoogleFonts.dmSans(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: isComplete || isActive ? AppTheme.ink : AppTheme.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVersionCard() {
    final result = _result;
    if (result == null) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildVersionPill(
              label: 'Installed',
              value: result.currentVersion.label,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Icon(
              Icons.arrow_forward_rounded,
              color: AppTheme.blue.withOpacity(0.75),
            ),
          ),
          Expanded(
            child: _buildVersionPill(
              label: 'Latest',
              value: result.manifest.latestVersion.label,
              highlight: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVersionPill({
    required String label,
    required String value,
    bool highlight = false,
  }) {
    final accent = highlight ? AppTheme.blue : AppTheme.muted;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: highlight ? const Color(0xFFEAF2FF) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: highlight ? const Color(0xFFC7DCFF) : AppTheme.line,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.dmSans(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: GoogleFonts.dmSans(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotesCard() {
    final notes = _result?.manifest.notes;
    if (notes == null || notes.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'What\'s new',
            style: GoogleFonts.dmSans(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            notes,
            style: GoogleFonts.dmSans(
              fontSize: 13.5,
              height: 1.5,
              color: AppTheme.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDownloadCard() {
    final progress = _progress;
    if (_phase != _AppUpdatePhase.downloading &&
        _phase != _AppUpdatePhase.readyToInstall &&
        _phase != _AppUpdatePhase.launchedInstaller) {
      return const SizedBox.shrink();
    }

    final fraction = progress?.fraction;
    final progressLabel =
        progress == null
            ? 'Preparing download...'
            : progress.hasKnownTotal
            ? '${AppUpdateService.formatBytes(progress.receivedBytes)} / '
                '${AppUpdateService.formatBytes(progress.totalBytes)}'
            : '${AppUpdateService.formatBytes(progress.receivedBytes)} downloaded';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFE7F0FF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.download_rounded, color: AppTheme.blue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _phase == _AppUpdatePhase.downloading
                      ? 'Downloading update package'
                      : 'Update package is ready',
                  style: GoogleFonts.dmSans(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 10,
              value: _phase == _AppUpdatePhase.downloading ? fraction : 1,
              backgroundColor: const Color(0xFFE2E8F0),
              valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.blue),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  progressLabel,
                  style: GoogleFonts.dmSans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.muted,
                  ),
                ),
              ),
              Text(
                _phase == _AppUpdatePhase.downloading
                    ? fraction == null
                        ? '...'
                        : '${(fraction * 100).clamp(0, 100).toStringAsFixed(0)}%'
                    : '100%',
                style: GoogleFonts.dmSans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.blue,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  ({IconData icon, Color color, Color background, String title, String body})
  _headerContent() {
    switch (_phase) {
      case _AppUpdatePhase.checking:
        return (
          icon: Icons.system_update_alt_rounded,
          color: AppTheme.blue,
          background: const Color(0xFFE7F0FF),
          title: 'Checking for updates',
          body:
              'We\'re comparing this build with the latest version on your '
              'Firebase Hosting update channel.',
        );
      case _AppUpdatePhase.available:
        return (
          icon: Icons.download_for_offline_rounded,
          color: AppTheme.blue,
          background: const Color(0xFFE7F0FF),
          title: _result?.manifest.title ?? 'Update available',
          body:
              'Tap Update Now to download the APK and open the Android installer.',
        );
      case _AppUpdatePhase.noUpdate:
        return (
          icon: Icons.verified_rounded,
          color: const Color(0xFF15803D),
          background: const Color(0xFFDCFCE7),
          title: 'You\'re up to date',
          body: 'This device is already running the latest available build.',
        );
      case _AppUpdatePhase.downloading:
        return (
          icon: Icons.downloading_rounded,
          color: AppTheme.blue,
          background: const Color(0xFFE7F0FF),
          title: 'Downloading update',
          body: 'Keep this dialog open while the APK is downloading.',
        );
      case _AppUpdatePhase.readyToInstall:
        return (
          icon: Icons.install_mobile_rounded,
          color: const Color(0xFF0F766E),
          background: const Color(0xFFCCFBF1),
          title: 'Ready to install',
          body:
              _needsInstallPermission
                  ? 'Allow installs from this source first, then come back and tap '
                      'Install update.'
                  : 'The APK is already downloaded. Tap Install Update to open the '
                      'Android installer again.',
        );
      case _AppUpdatePhase.replacementFlowStarted:
        return (
          icon: Icons.swap_horiz_rounded,
          color: const Color(0xFF0F766E),
          background: const Color(0xFFCCFBF1),
          title: 'Replace current app',
          body:
              'The release APK is being saved to Downloads. Android needs you '
              'to uninstall the current app first because it was signed with a '
              'different certificate. After uninstalling, open the download '
              'notification or the APK in Downloads to install the new version.',
        );
      case _AppUpdatePhase.launchedInstaller:
        return (
          icon: Icons.open_in_new_rounded,
          color: const Color(0xFF0F766E),
          background: const Color(0xFFCCFBF1),
          title: 'Installer opened',
          body:
              'Finish the update in the Android package installer. If the APK '
              'was signed with the same key and has a newer version code, '
              'Android will replace the old app automatically after you tap '
              'Install.',
        );
      case _AppUpdatePhase.error:
        return (
          icon: Icons.error_outline_rounded,
          color: const Color(0xFFB91C1C),
          background: const Color(0xFFFEE2E2),
          title: 'Update unavailable',
          body:
              _errorMessage ??
              'Something went wrong while preparing the app update.',
        );
    }
  }

  List<Widget> _buildActions(BuildContext context) {
    switch (_phase) {
      case _AppUpdatePhase.checking:
      case _AppUpdatePhase.downloading:
        return [
          Expanded(
            child: OutlinedButton(
              onPressed: null,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: Text(
                _phase == _AppUpdatePhase.checking
                    ? 'Checking...'
                    : 'Downloading...',
                style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ];
      case _AppUpdatePhase.available:
        return [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: Text(
                'Later',
                style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton(
              onPressed: _downloadUpdate,
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: AppTheme.blue,
              ),
              child: Text(
                'Update Now',
                style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ];
      case _AppUpdatePhase.noUpdate:
        return [
          Expanded(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: AppTheme.blue,
              ),
              child: Text(
                'Close',
                style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ];
      case _AppUpdatePhase.readyToInstall:
        return [
          Expanded(
            child: OutlinedButton(
              onPressed: _needsInstallPermission ? _openInstallSettings : null,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: Text(
                'Open Settings',
                style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton(
              onPressed: _installUpdate,
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: AppTheme.blue,
              ),
              child: Text(
                'Install Update',
                style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ];
      case _AppUpdatePhase.replacementFlowStarted:
        return [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: Text(
                'Close',
                style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton(
              onPressed: _openUninstallCurrentApp,
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: AppTheme.blue,
              ),
              child: Text(
                'Open Uninstall',
                style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ];
      case _AppUpdatePhase.launchedInstaller:
        return [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: Text(
                'Close',
                style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton(
              onPressed: _installUpdate,
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: AppTheme.blue,
              ),
              child: Text(
                'Install Again',
                style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ];
      case _AppUpdatePhase.error:
        return [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: Text(
                'Close',
                style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton(
              onPressed:
                  _result?.isUpdateAvailable == true
                      ? _downloadUpdate
                      : _checkForUpdates,
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: AppTheme.blue,
              ),
              child: Text(
                _result?.isUpdateAvailable == true ? 'Download Again' : 'Retry',
                style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final header = _headerContent();

    return PopScope(
      canPop: _phase != _AppUpdatePhase.downloading,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        backgroundColor: Colors.transparent,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(30),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.10),
                    blurRadius: 30,
                    offset: const Offset(0, 18),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 22),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              color: header.background,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Icon(
                              header.icon,
                              color: header.color,
                              size: 30,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    header.title,
                                    style: GoogleFonts.dmSans(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    header.body,
                                    style: GoogleFonts.dmSans(
                                      fontSize: 13.5,
                                      height: 1.5,
                                      color: AppTheme.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 16,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: AppTheme.line),
                        ),
                        child: Row(
                          children: [
                            _buildStep(
                              icon: Icons.manage_search_rounded,
                              label: 'Check',
                              index: 0,
                            ),
                            _buildStep(
                              icon: Icons.download_rounded,
                              label: 'Download',
                              index: 1,
                            ),
                            _buildStep(
                              icon: Icons.install_mobile_rounded,
                              label: 'Install',
                              index: 2,
                            ),
                          ],
                        ),
                      ),
                      if (_result != null) ...[
                        const SizedBox(height: 16),
                        _buildVersionCard(),
                      ],
                      if (_result?.manifest.publishedAt != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Published: ${_result!.manifest.publishedAt}',
                          style: GoogleFonts.dmSans(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.muted,
                          ),
                        ),
                      ],
                      if (_result?.manifest.notes != null &&
                          _result!.manifest.notes!.trim().isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _buildNotesCard(),
                      ],
                      if (_phase == _AppUpdatePhase.readyToInstall &&
                          _needsInstallPermission) ...[
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF7ED),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: const Color(0xFFFED7AA)),
                          ),
                          child: Text(
                            'Android needs permission to install apps from this '
                            'source. Tap Open Settings, enable the permission, '
                            'then return here and tap Install Update.',
                            style: GoogleFonts.dmSans(
                              fontSize: 13,
                              height: 1.5,
                              color: const Color(0xFF9A3412),
                            ),
                          ),
                        ),
                      ],
                      if (_phase == _AppUpdatePhase.downloading ||
                          _phase == _AppUpdatePhase.readyToInstall ||
                          _phase == _AppUpdatePhase.launchedInstaller) ...[
                        const SizedBox(height: 16),
                        _buildDownloadCard(),
                      ],
                      const SizedBox(height: 22),
                      Row(children: _buildActions(context)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
