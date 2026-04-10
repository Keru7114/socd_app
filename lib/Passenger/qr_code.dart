import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:socd_v1/shared/franchise_fields.dart';
import 'package:socd_v1/theme/app_theme.dart';

class QrScannerRatingPage extends StatefulWidget {
  const QrScannerRatingPage({super.key});

  @override
  State<QrScannerRatingPage> createState() => _QrScannerRatingPageState();
}

class _QrScannerRatingPageState extends State<QrScannerRatingPage> {
  final MobileScannerController _scannerController = MobileScannerController(
    facing: CameraFacing.back,
    formats: const [BarcodeFormat.qrCode],
  );

  String? scannedCode;
  double selectedRating = 4.5;
  final TextEditingController reviewController = TextEditingController();
  bool isSubmitting = false;
  bool _cameraAllowed = false;
  bool _isInitializing = true;
  bool _isHandlingScan = false;
  String? _activeHistoryEntryId;

  @override
  void initState() {
    super.initState();
    _checkAndRequestCameraPermission();
  }

  Future<void> _checkAndRequestCameraPermission() async {
    final status = await Permission.camera.status;
    if (status.isGranted) {
      setState(() {
        _cameraAllowed = true;
        _isInitializing = false;
      });
      return;
    }

    final result = await Permission.camera.request();
    if (result.isGranted) {
      setState(() {
        _cameraAllowed = true;
        _isInitializing = false;
      });
    } else if (result.isPermanentlyDenied) {
      setState(() {
        _cameraAllowed = false;
        _isInitializing = false;
      });
      Fluttertoast.showToast(
        msg: 'Camera permission permanently denied. Enable it in Settings.',
      );
    } else {
      setState(() {
        _cameraAllowed = false;
        _isInitializing = false;
      });
      Fluttertoast.showToast(
        msg: 'Camera permission denied. Please allow camera access.',
      );
    }
  }

  @override
  void reassemble() {
    super.reassemble();
    if (Platform.isAndroid) {
      _stopScannerSafely();
    }
    _startScannerSafely();
  }

  @override
  void dispose() {
    _scannerController.dispose();
    reviewController.dispose();
    super.dispose();
  }

  CollectionReference<Map<String, dynamic>>? _scanHistoryCollection(
    User? user,
  ) {
    if (user == null) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('qr_scan_history');
  }

  CollectionReference<Map<String, dynamic>>? _savedQrCollection(User? user) {
    if (user == null) return null;
    return FirebaseFirestore.instance.collection('qrcode_saved');
  }

  DocumentReference<Map<String, dynamic>>? _userDocument(User? user) {
    if (user == null) return null;
    return FirebaseFirestore.instance.collection('users').doc(user.uid);
  }

  String _savedQrDraftKey(String passengerId, String franchiseNumber) {
    final encodedFranchise =
        base64Url.encode(utf8.encode(franchiseNumber)).replaceAll('=', '');
    return '${passengerId}_$encodedFranchise';
  }

  Timestamp? _timestampFromDynamic(dynamic value) {
    if (value is Timestamp) {
      return value;
    }
    return null;
  }

  Future<bool> _saveSavedQrDraft(
    String franchiseNumber, {
    Timestamp? savedAt,
  }) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return false;
    final savedQrCollection = _savedQrCollection(currentUser);
    if (savedQrCollection == null) return false;

    final now = savedAt ?? Timestamp.now();
    final draftKey = _savedQrDraftKey(currentUser.uid, franchiseNumber);

    try {
      await savedQrCollection.doc(draftKey).set({
        'passengerId': currentUser.uid,
        ...franchiseNumberFields(franchiseNumber),
        'status': 'saved_for_later',
        'savedAt': now,
        'updatedAt': now,
      }, SetOptions(merge: true));
      return true;
    } catch (e) {
      debugPrint('Failed to save QR draft to qrcode_saved: $e');
      return false;
    }
  }

  Future<bool> _removeSavedQrDraft(String franchiseNumber) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return false;
    final savedQrCollection = _savedQrCollection(currentUser);
    if (savedQrCollection == null) return false;

    final draftKey = _savedQrDraftKey(currentUser.uid, franchiseNumber);

    try {
      await savedQrCollection.doc(draftKey).delete();
      return true;
    } catch (e) {
      debugPrint('Failed to remove QR draft from qrcode_saved: $e');
      return false;
    }
  }

  Future<bool> _saveSavedQrDraftFallback(
    String franchiseNumber, {
    Timestamp? savedAt,
  }) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return false;
    final userDocument = _userDocument(currentUser);
    if (userDocument == null) return false;

    final now = savedAt ?? Timestamp.now();
    final draftKey = _savedQrDraftKey(currentUser.uid, franchiseNumber);

    try {
      await userDocument.set({
        'savedQrRatings': {
          draftKey: {
            ...franchiseNumberFields(franchiseNumber),
            'passengerId': currentUser.uid,
            'status': 'saved_for_later',
            'savedAt': now,
            'updatedAt': now,
          },
        },
      }, SetOptions(merge: true));
      return true;
    } catch (e) {
      debugPrint('Failed to save QR draft to user fallback: $e');
      return false;
    }
  }

  Future<bool> _removeSavedQrDraftFallback(String franchiseNumber) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return false;
    final userDocument = _userDocument(currentUser);
    if (userDocument == null) return false;

    final draftKey = _savedQrDraftKey(currentUser.uid, franchiseNumber);

    try {
      await userDocument.update({
        'savedQrRatings.$draftKey': FieldValue.delete(),
      });
      return true;
    } catch (e) {
      debugPrint('Failed to remove QR draft from user fallback: $e');
      return false;
    }
  }

  List<Map<String, dynamic>> _savedDraftItemsFromSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    if (snapshot.docs.isEmpty) {
      return const [];
    }

    final items = <Map<String, dynamic>>[];
    for (final doc in snapshot.docs) {
      final value = doc.data();
      final franchiseNumber = readFranchiseNumber(value);
      if (franchiseNumber.isEmpty) continue;

      final savedAt = _timestampFromDynamic(value['savedAt']);
      final updatedAt = _timestampFromDynamic(value['updatedAt']);

      items.add({
        'entryId': doc.id,
        'franchiseNumber': franchiseNumber,
        'status': 'saved_for_later',
        'rating': null,
        'comment': '',
        'activityAt': updatedAt ?? savedAt,
      });
    }

    items.sort((a, b) {
      final aTime =
          (a['activityAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
      final bTime =
          (b['activityAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
      return bTime.compareTo(aTime);
    });
    return items;
  }

  List<Map<String, dynamic>> _savedDraftItemsFromUserData(
    Map<String, dynamic>? userData,
  ) {
    final savedDrafts = userData?['savedQrRatings'];
    if (savedDrafts is! Map) {
      return const [];
    }

    final items = <Map<String, dynamic>>[];
    for (final entry in savedDrafts.entries) {
      final rawValue = entry.value;
      if (rawValue is! Map) continue;

      final value = rawValue.map(
        (key, fieldValue) => MapEntry(key.toString(), fieldValue),
      );
      final franchiseNumber = readFranchiseNumber(value);
      if (franchiseNumber.isEmpty) continue;

      final savedAt = _timestampFromDynamic(value['savedAt']);
      final updatedAt = _timestampFromDynamic(value['updatedAt']);

      items.add({
        'entryId': entry.key,
        'franchiseNumber': franchiseNumber,
        'status': 'saved_for_later',
        'rating': null,
        'comment': '',
        'activityAt': updatedAt ?? savedAt,
      });
    }

    items.sort((a, b) {
      final aTime =
          (a['activityAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
      final bTime =
          (b['activityAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
      return bTime.compareTo(aTime);
    });
    return items;
  }

  List<Map<String, dynamic>> _mergeSavedDraftItems(
    List<Map<String, dynamic>> primaryItems,
    List<Map<String, dynamic>> fallbackItems,
  ) {
    final mergedByFranchise = <String, Map<String, dynamic>>{};

    void mergeItem(Map<String, dynamic> item) {
      final franchiseNumber = readFranchiseNumber(item);
      if (franchiseNumber.isEmpty) return;

      final existing = mergedByFranchise[franchiseNumber];
      if (existing == null) {
        mergedByFranchise[franchiseNumber] = item;
        return;
      }

      final existingTime =
          (existing['activityAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
      final nextTime =
          (item['activityAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
      if (nextTime >= existingTime) {
        mergedByFranchise[franchiseNumber] = item;
      }
    }

    for (final item in fallbackItems) {
      mergeItem(item);
    }
    for (final item in primaryItems) {
      mergeItem(item);
    }

    final items = mergedByFranchise.values.toList()
      ..sort((a, b) {
        final aTime =
            (a['activityAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
        final bTime =
            (b['activityAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
        return bTime.compareTo(aTime);
      });
    return items;
  }

  List<Map<String, dynamic>> _ratedItemsFromSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    final items = snapshot.docs
        .map((doc) {
          final data = doc.data();
          final franchiseNumber = readFranchiseNumber(data);
          if (franchiseNumber.isEmpty) {
            return <String, dynamic>{};
          }

          final createdAt = _timestampFromDynamic(data['createdAt']);
          final rating = (data['rating'] as num?)?.toDouble();
          final comment = ((data['comment'] as String?) ?? '').trim();

          return <String, dynamic>{
            'entryId': doc.id,
            'franchiseNumber': franchiseNumber,
            'status': 'rated',
            'rating': rating,
            'comment': comment,
            'activityAt': createdAt,
          };
        })
        .where((item) => item.isNotEmpty)
        .toList();

    items.sort((a, b) {
      final aTime =
          (a['activityAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
      final bTime =
          (b['activityAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
      return bTime.compareTo(aTime);
    });
    return items;
  }

  Future<String?> _createScanHistoryEntry(
    String franchiseNumber, {
    String status = 'scanned',
    double? rating,
    String comment = '',
    Timestamp? savedAt,
    Timestamp? ratedAt,
  }) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    final historyCollection = _scanHistoryCollection(currentUser);
    if (currentUser == null || historyCollection == null) {
      return null;
    }

    try {
      final userSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .get();
      final userData = userSnapshot.data() ?? <String, dynamic>{};
      final userName =
          '${userData['firstName'] ?? ''} ${userData['lastName'] ?? ''}'
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
      final now = Timestamp.now();
      final doc = historyCollection.doc();

      await doc.set({
        ...franchiseNumberFields(franchiseNumber),
        'passengerId': currentUser.uid,
        'passengerName': userName.isNotEmpty ? userName : 'Passenger',
        'status': status,
        'rating': rating,
        'comment': comment,
        'scannedAt': now,
        'updatedAt': now,
        'createdAtServer': FieldValue.serverTimestamp(),
        if (savedAt != null) 'savedAt': savedAt,
        if (ratedAt != null) 'ratedAt': ratedAt,
      });

      return doc.id;
    } catch (e) {
      debugPrint('Failed to create QR scan history entry: $e');
      return null;
    }
  }

  Future<bool> _updateScanHistoryEntry(
    String? historyId,
    Map<String, dynamic> data,
  ) async {
    if (historyId == null) return false;

    final currentUser = FirebaseAuth.instance.currentUser;
    final historyCollection = _scanHistoryCollection(currentUser);
    if (historyCollection == null) return false;

    try {
      await historyCollection.doc(historyId).set({
        ...data,
        'updatedAt': Timestamp.now(),
      }, SetOptions(merge: true));
      return true;
    } catch (e) {
      debugPrint('Failed to update QR scan history entry: $e');
      return false;
    }
  }

  Future<String?> _findSavedHistoryEntryId(String franchiseNumber) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    final historyCollection = _scanHistoryCollection(currentUser);
    if (historyCollection == null) return null;

    try {
      final query = await historyCollection
          .where('status', isEqualTo: 'saved_for_later')
          .get();
      for (final doc in query.docs) {
        if (franchiseNumberMatches(doc.data(), franchiseNumber)) {
          return doc.id;
        }
      }
      return null;
    } catch (e) {
      debugPrint('Failed to look up saved QR history entry: $e');
      return null;
    }
  }

  Future<bool> _deleteHistoryEntry(String? historyId) async {
    if (historyId == null) return false;

    final currentUser = FirebaseAuth.instance.currentUser;
    final historyCollection = _scanHistoryCollection(currentUser);
    if (historyCollection == null) return false;

    try {
      await historyCollection.doc(historyId).delete();
      return true;
    } catch (e) {
      debugPrint('Failed to delete QR scan history entry: $e');
      return false;
    }
  }

  Future<bool> _saveCurrentScanForLater({bool openSavedSheet = false}) async {
    final franchiseNumber = scannedCode;
    if (franchiseNumber == null || franchiseNumber.trim().isEmpty) {
      Fluttertoast.showToast(msg: 'Scan a driver QR code first.');
      await _cancelActiveScan();
      return false;
    }

    final savedAt = Timestamp.now();
    final didSaveDraft = await _saveSavedQrDraft(
      franchiseNumber,
      savedAt: savedAt,
    );
    final didSaveDraftFallback = didSaveDraft
        ? false
        : await _saveSavedQrDraftFallback(
            franchiseNumber,
            savedAt: savedAt,
          );
    var historyId = _activeHistoryEntryId;
    var didSaveHistory = false;
    final existingSavedHistoryId = await _findSavedHistoryEntryId(
      franchiseNumber,
    );

    if (existingSavedHistoryId != null && existingSavedHistoryId != historyId) {
      didSaveHistory = await _updateScanHistoryEntry(existingSavedHistoryId, {
        ...franchiseNumberFields(franchiseNumber),
        'status': 'saved_for_later',
        'savedAt': savedAt,
        'scannedAt': savedAt,
      });
      if (didSaveHistory) {
        await _deleteHistoryEntry(historyId);
        historyId = existingSavedHistoryId;
      }
    } else if (historyId != null) {
      didSaveHistory = await _updateScanHistoryEntry(historyId, {
        ...franchiseNumberFields(franchiseNumber),
        'status': 'saved_for_later',
        'savedAt': savedAt,
      });
    }

    if (!didSaveHistory) {
      historyId = await _createScanHistoryEntry(
        franchiseNumber,
        status: 'saved_for_later',
        savedAt: savedAt,
      );
      didSaveHistory = historyId != null;
    }

    if (!didSaveDraft && !didSaveDraftFallback && !didSaveHistory) {
      Fluttertoast.showToast(msg: 'Unable to save this QR right now.');
      if (mounted && scannedCode != null) {
        await _showScanChoiceDialog();
      }
      return false;
    }

    if (!mounted) return true;

    setState(() {
      _activeHistoryEntryId = historyId;
    });

    await _showSavedForLaterDialog(
      franchiseNumber: franchiseNumber,
      openSavedSheet: openSavedSheet,
    );
    if (!mounted) return true;

    _resetScanner();

    if (openSavedSheet) {
      await _showSavedForLaterSheet();
    } else {
      await _startScannerSafely();
    }

    return true;
  }

  Future<String?> _ensureActiveHistoryEntry() async {
    if (_activeHistoryEntryId != null) {
      return _activeHistoryEntryId;
    }
    if (scannedCode == null) {
      return null;
    }

    final historyId = await _createScanHistoryEntry(scannedCode!);
    if (!mounted || historyId == null) {
      return historyId;
    }

    setState(() {
      _activeHistoryEntryId = historyId;
    });
    return historyId;
  }

  Future<void> _prepareActiveHistoryEntry(String franchiseNumber) async {
    if (_activeHistoryEntryId != null) {
      return;
    }

    final historyId = await _createScanHistoryEntry(franchiseNumber);
    if (!mounted || scannedCode != franchiseNumber || historyId == null) {
      return;
    }

    setState(() {
      _activeHistoryEntryId = historyId;
    });
  }

  Future<void> _startScannerSafely() async {
    if (!mounted || !_cameraAllowed) return;

    try {
      await _scannerController.start();
    } catch (e) {
      debugPrint('Failed to start QR scanner: $e');
    }
  }

  Future<void> _stopScannerSafely() async {
    try {
      await _scannerController.stop();
    } catch (e) {
      debugPrint('Failed to stop QR scanner: $e');
    }
  }

  Future<void> _discardPendingHistoryEntry() async {
    final historyId = _activeHistoryEntryId;
    if (historyId == null) return;

    final currentUser = FirebaseAuth.instance.currentUser;
    final historyCollection = _scanHistoryCollection(currentUser);
    if (historyCollection == null) return;

    try {
      final snapshot = await historyCollection.doc(historyId).get();
      final data = snapshot.data();
      if (!snapshot.exists || data == null) return;

      final status = (data['status'] as String?) ?? 'scanned';
      if (status == 'scanned') {
        await historyCollection.doc(historyId).delete();
      }
    } catch (e) {
      debugPrint('Failed to clean pending QR scan history entry: $e');
    }
  }

  Future<void> _cancelActiveScan({bool restartScanner = true}) async {
    await _discardPendingHistoryEntry();
    if (!mounted) return;

    _resetScanner();
    if (restartScanner) {
      await _startScannerSafely();
    }
  }

  void _handleDetection(Barcode capture, MobileScannerArguments? args) async {
    final code = capture.rawValue?.trim();
    if (code == null ||
        code.isEmpty ||
        scannedCode != null ||
        _isHandlingScan) {
      return;
    }

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      Fluttertoast.showToast(msg: 'Please sign in to scan and rate drivers.');
      return;
    }

    setState(() {
      _isHandlingScan = true;
      scannedCode = code;
    });

    await _stopScannerSafely();
    unawaited(_prepareActiveHistoryEntry(code));
    await _showScanChoiceDialog();
  }

  Future<void> _submitRating() async {
    if (scannedCode == null) return;

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      Fluttertoast.showToast(msg: 'Login required to submit rating.');
      return;
    }

    final franchiseNumber = scannedCode!;
    final comment = reviewController.text.trim();

    setState(() {
      isSubmitting = true;
    });
    _showSubmittingDialog();

    try {
      final userSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .get();

      final userData = userSnapshot.data() ?? {};
      final userName =
          '${userData['firstName'] ?? ''} ${userData['lastName'] ?? ''}'
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();

      await FirebaseFirestore.instance.collection('driver_ratings').add({
        ...franchiseNumberFields(franchiseNumber),
        'rating': selectedRating,
        'comment': comment,
        'passengerId': currentUser.uid,
        'passengerName': userName.isNotEmpty ? userName : 'Passenger',
        'createdAt': FieldValue.serverTimestamp(),
        'isRead': false,
      });

      await _updateScanHistoryEntry(await _ensureActiveHistoryEntry(), {
        'status': 'rated',
        'rating': selectedRating,
        'comment': comment,
        'ratedAt': Timestamp.now(),
      });
      await _removeSavedQrDraft(franchiseNumber);
      await _removeSavedQrDraftFallback(franchiseNumber);

      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      Navigator.of(context).pop();
      await _showSuccessDialog();
      if (!mounted) return;
      _resetScanner();
      await _startScannerSafely();
    } catch (e) {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      Fluttertoast.showToast(msg: 'Error saving rating.');
    } finally {
      if (mounted) {
        setState(() {
          isSubmitting = false;
        });
      }
    }
  }

  void _resetScanner() {
    setState(() {
      _isHandlingScan = false;
      scannedCode = null;
      _activeHistoryEntryId = null;
      selectedRating = 4.5;
      reviewController.clear();
    });
  }

  void _showSubmittingDialog() {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(
                color: AppTheme.blue,
                strokeWidth: 3,
              ),
              const SizedBox(height: 18),
              Text(
                'Submitting rating...',
                style: GoogleFonts.dmSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.ink,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showSuccessDialog() {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Text(
            'Success',
            style: GoogleFonts.dmSans(
              fontWeight: FontWeight.w800,
              color: AppTheme.ink,
            ),
          ),
          content: Text(
            'Rating submitted successfully. Thank you.',
            style: GoogleFonts.dmSans(
              fontSize: 14,
              height: 1.5,
              color: AppTheme.muted,
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.blue,
                minimumSize: const Size(90, 44),
              ),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showSavedForLaterDialog({
    required String franchiseNumber,
    bool openSavedSheet = false,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFE7F0FF),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.bookmark_added_rounded,
                  color: AppTheme.blue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Saved for Later',
                  style: GoogleFonts.dmSans(
                    fontWeight: FontWeight.w800,
                    color: AppTheme.ink,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            'QR code $franchiseNumber was saved successfully. You can rate it later from Saved for Later.',
            style: GoogleFonts.dmSans(
              fontSize: 14,
              height: 1.5,
              color: AppTheme.muted,
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.blue,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                openSavedSheet ? 'Open Saved' : 'OK',
                style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showScanChoiceDialog() {
    if (scannedCode == null) {
      return Future.value();
    }

    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return WillPopScope(
          onWillPop: () async => false,
          child: Dialog(
            insetPadding: const EdgeInsets.symmetric(horizontal: 24),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE7F0FF),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Icon(
                          Icons.qr_code_2_rounded,
                          color: AppTheme.blue,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'QR scanned successfully',
                              style: GoogleFonts.dmSans(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Choose whether to rate this ride now or save it for later.',
                              style: GoogleFonts.dmSans(
                                fontSize: 12.5,
                                height: 1.45,
                                color: AppTheme.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppTheme.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Franchise number',
                          style: GoogleFonts.dmSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.muted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          scannedCode ?? '',
                          style: GoogleFonts.dmSans(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(dialogContext).pop();
                        _showRatingBottomSheet();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.blue,
                        elevation: 0,
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      icon: const Icon(Icons.star_rate_rounded),
                      label: Text(
                        'Rate Now',
                        style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.of(dialogContext).pop();
                        await _saveCurrentScanForLater();
                      },
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppTheme.line),
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: Text(
                        'Save For Later',
                        style: GoogleFonts.dmSans(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.center,
                    child: TextButton.icon(
                      onPressed: () async {
                        Navigator.of(dialogContext).pop();
                        await _saveCurrentScanForLater(openSavedSheet: true);
                      },
                      icon: const Icon(Icons.bookmark_added_rounded, size: 18),
                      label: Text(
                        'Review Saved',
                        style: GoogleFonts.dmSans(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.blue,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.center,
                    child: TextButton(
                      onPressed: () async {
                        Navigator.of(dialogContext).pop();
                        await _cancelActiveScan();
                      },
                      child: Text(
                        'Scan Again',
                        style: GoogleFonts.dmSans(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.muted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showRatingBottomSheet() {
    if (scannedCode == null) {
      return Future.value();
    }
    double tempRating = selectedRating;

    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.62,
          minChildSize: 0.45,
          maxChildSize: 0.9,
          builder: (_, scrollController) {
            return Container(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(30),
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.ink.withOpacity(0.12),
                    blurRadius: 32,
                    offset: const Offset(0, -12),
                  ),
                ],
              ),
              child: StatefulBuilder(
                builder: (context, modalSetState) {
                  return SingleChildScrollView(
                    controller: scrollController,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 44,
                            height: 5,
                            decoration: BoxDecoration(
                              color: AppTheme.line,
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Rate your ride',
                          style: GoogleFonts.dmSans(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.ink,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Your feedback helps passengers travel safer and lets drivers improve the experience.',
                          style: GoogleFonts.dmSans(
                            fontSize: 13.5,
                            height: 1.45,
                            color: AppTheme.muted,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppTheme.line),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE7F0FF),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: const Icon(
                                  Icons.qr_code_2_rounded,
                                  color: AppTheme.blue,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Scanned franchise',
                                      style: GoogleFonts.dmSans(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.muted,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      scannedCode ?? '',
                                      style: GoogleFonts.dmSans(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 22),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(5, (index) {
                            final starScore = (index + 1).toDouble();
                            return IconButton(
                              iconSize: 32,
                              onPressed: () {
                                modalSetState(() {
                                  tempRating = starScore;
                                });
                              },
                              icon: Icon(
                                starScore <= tempRating
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                color: const Color(0xFFF59E0B),
                              ),
                            );
                          }),
                        ),
                        Center(
                          child: Text(
                            tempRating.toStringAsFixed(1),
                            style: GoogleFonts.dmSans(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Center(
                          child: Text(
                            tempRating >= 4
                                ? 'Smooth and safe ride'
                                : tempRating >= 3
                                    ? 'Decent trip'
                                    : 'Needs improvement',
                            style: GoogleFonts.dmSans(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.muted,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Share your experience',
                          style: GoogleFonts.dmSans(
                            fontWeight: FontWeight.w700,
                            color: AppTheme.ink,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: reviewController,
                          maxLines: 4,
                          decoration: InputDecoration(
                            hintText: 'Tell us what stood out during the ride',
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(18),
                              borderSide: const BorderSide(
                                color: AppTheme.line,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(18),
                              borderSide: const BorderSide(
                                color: AppTheme.line,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(18),
                              borderSide: const BorderSide(
                                color: AppTheme.blue,
                                width: 1.4,
                              ),
                            ),
                            contentPadding: const EdgeInsets.all(16),
                          ),
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: isSubmitting
                                ? null
                                : () {
                                    setState(() {
                                      selectedRating = tempRating;
                                    });
                                    _submitRating();
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.blue,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                              minimumSize: const Size.fromHeight(52),
                            ),
                            child: isSubmitting
                                ? const CircularProgressIndicator(
                                    color: Colors.white,
                                  )
                                : const Text('Submit Rating'),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextButton(
                          onPressed: () async {
                            Navigator.of(context).pop();
                            await _cancelActiveScan();
                          },
                          child: Text(
                            'Scan Again',
                            style: GoogleFonts.dmSans(color: Colors.grey[700]!),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    ).whenComplete(() async {
      if (!mounted || isSubmitting || scannedCode == null) {
        return;
      }
      await _cancelActiveScan();
    });
  }

  Future<void> _removeSavedEntry(
    String franchiseNumber, {
    String? historyId,
  }) async {
    final linkedHistoryId =
        historyId ?? await _findSavedHistoryEntryId(franchiseNumber);
    final didRemoveDraft = await _removeSavedQrDraft(franchiseNumber);
    final didRemoveDraftFallback = await _removeSavedQrDraftFallback(
      franchiseNumber,
    );
    final didRemoveHistory = linkedHistoryId == null
        ? false
        : await _deleteHistoryEntry(linkedHistoryId);
    if (didRemoveDraft || didRemoveDraftFallback || didRemoveHistory) {
      Fluttertoast.showToast(msg: 'Removed from Saved for Later.');
    } else {
      Fluttertoast.showToast(msg: 'Unable to remove saved ride.');
    }
  }

  Future<void> _showSavedForLaterSheet({
    String initialFilter = 'saved_for_later',
  }) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    final savedQrCollection = _savedQrCollection(currentUser);
    final userDocument = _userDocument(currentUser);
    final historyCollection = _scanHistoryCollection(currentUser);

    if (currentUser == null ||
        savedQrCollection == null ||
        userDocument == null ||
        historyCollection == null) {
      Fluttertoast.showToast(msg: 'Please sign in to view your saved rides.');
      return;
    }

    await _stopScannerSafely();
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        var selectedFilter = const {
          'all',
          'pending',
          'saved_for_later',
          'rated',
        }.contains(initialFilter)
            ? initialFilter
            : 'all';

        final useSavedDraftStorage = savedQrCollection.path.isNotEmpty;
        if (useSavedDraftStorage) {
          return StatefulBuilder(
            builder: (context, setSheetState) {
              return _buildSavedForLaterSheetBody(
                sheetContext: sheetContext,
                currentUser: currentUser,
                savedQrCollection: savedQrCollection,
                userDocument: userDocument,
                selectedFilter: selectedFilter,
                onFilterChanged: (value) {
                  setSheetState(() {
                    selectedFilter = value;
                  });
                },
              );
            },
          );
        }

        return StatefulBuilder(
          builder: (context, setSheetState) {
            return DraggableScrollableSheet(
              initialChildSize: 0.78,
              minChildSize: 0.48,
              maxChildSize: 0.94,
              expand: false,
              builder: (_, scrollController) {
                return Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(32),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.ink.withOpacity(0.14),
                        blurRadius: 32,
                        offset: const Offset(0, -12),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 14, 12),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: const Color(0xFFE7F0FF),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: const Icon(
                                Icons.bookmark_added_rounded,
                                color: AppTheme.blue,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Saved for Later Ratings',
                                    style: GoogleFonts.dmSans(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Review saved QR codes and rate them when you are ready.',
                                    style: GoogleFonts.dmSans(
                                      fontSize: 12.5,
                                      height: 1.4,
                                      color: AppTheme.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.of(sheetContext).pop(),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child:
                            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                          stream: historyCollection
                              .orderBy('updatedAt', descending: true)
                              .snapshots(),
                          builder: (context, snapshot) {
                            if (snapshot.connectionState ==
                                ConnectionState.waiting) {
                              return const Center(
                                child: CircularProgressIndicator(
                                  color: AppTheme.blue,
                                ),
                              );
                            }

                            if (!snapshot.hasData ||
                                snapshot.data!.docs.isEmpty) {
                              return _buildHistoryEmptyView(
                                icon: Icons.bookmark_add_outlined,
                                title: 'No saved rides yet',
                                subtitle:
                                    'Saved QR codes that you want to rate later will appear here.',
                              );
                            }

                            final docs = snapshot.data!.docs;
                            final savedCount = docs.where((doc) {
                              return ((doc.data()['status'] as String?) ??
                                      'scanned') ==
                                  'saved_for_later';
                            }).length;
                            final ratedCount = docs.where((doc) {
                              return ((doc.data()['status'] as String?) ??
                                      'scanned') ==
                                  'rated';
                            }).length;
                            final pendingCount = docs.length - ratedCount;
                            final filteredDocs = docs.where((doc) {
                              final status =
                                  (doc.data()['status'] as String?) ??
                                      'scanned';
                              switch (selectedFilter) {
                                case 'pending':
                                  return status != 'rated';
                                case 'saved_for_later':
                                  return status == 'saved_for_later';
                                case 'rated':
                                  return status == 'rated';
                                default:
                                  return true;
                              }
                            }).toList();
                            final emptyTitle =
                                selectedFilter == 'saved_for_later'
                                    ? 'No saved rides yet'
                                    : selectedFilter == 'rated'
                                        ? 'No rated rides yet'
                                        : selectedFilter == 'pending'
                                            ? 'No pending reviews'
                                            : 'No saved rides yet';
                            final emptySubtitle = selectedFilter ==
                                    'saved_for_later'
                                ? 'Saved QR codes stay here until you rate them.'
                                : selectedFilter == 'rated'
                                    ? 'Once you submit a driver rating, it will appear here.'
                                    : selectedFilter == 'pending'
                                        ? 'QR codes that still need a rating will show up here.'
                                        : 'Saved QR codes that you want to rate later will appear here.';
                            final emptyIcon =
                                selectedFilter == 'saved_for_later'
                                    ? Icons.bookmark_add_outlined
                                    : selectedFilter == 'rated'
                                        ? Icons.star_outline_rounded
                                        : Icons.history_toggle_off_rounded;

                            return Column(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    8,
                                    20,
                                    0,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: _buildHistoryCountCard(
                                          label: 'Total',
                                          count: docs.length,
                                          icon: Icons.qr_code_2_rounded,
                                          iconColor: AppTheme.blue,
                                          tint: const Color(0xFFE7F0FF),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: _buildHistoryCountCard(
                                          label: 'Saved',
                                          count: savedCount,
                                          icon: Icons.bookmark_added_rounded,
                                          iconColor: const Color(0xFFD97706),
                                          tint: const Color(0xFFFFF7ED),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: _buildHistoryCountCard(
                                          label: 'Rated',
                                          count: ratedCount,
                                          icon: Icons.task_alt_rounded,
                                          iconColor: const Color(0xFF15803D),
                                          tint: const Color(0xFFF0FDF4),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                  ),
                                  child: Row(
                                    children: [
                                      _buildHistoryFilterPill(
                                        label: 'All',
                                        selected: selectedFilter == 'all',
                                        count: docs.length,
                                        onTap: () {
                                          setSheetState(() {
                                            selectedFilter = 'all';
                                          });
                                        },
                                      ),
                                      const SizedBox(width: 10),
                                      _buildHistoryFilterPill(
                                        label: 'Pending',
                                        selected: selectedFilter == 'pending',
                                        count: pendingCount,
                                        onTap: () {
                                          setSheetState(() {
                                            selectedFilter = 'pending';
                                          });
                                        },
                                      ),
                                      const SizedBox(width: 10),
                                      _buildHistoryFilterPill(
                                        label: 'Saved',
                                        selected:
                                            selectedFilter == 'saved_for_later',
                                        count: savedCount,
                                        onTap: () {
                                          setSheetState(() {
                                            selectedFilter = 'saved_for_later';
                                          });
                                        },
                                      ),
                                      const SizedBox(width: 10),
                                      _buildHistoryFilterPill(
                                        label: 'Rated',
                                        selected: selectedFilter == 'rated',
                                        count: ratedCount,
                                        onTap: () {
                                          setSheetState(() {
                                            selectedFilter = 'rated';
                                          });
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Expanded(
                                  child: filteredDocs.isEmpty
                                      ? _buildHistoryEmptyView(
                                          icon: emptyIcon,
                                          title: emptyTitle,
                                          subtitle: emptySubtitle,
                                        )
                                      : ListView.separated(
                                          controller: scrollController,
                                          padding: const EdgeInsets.fromLTRB(
                                            20,
                                            0,
                                            20,
                                            28,
                                          ),
                                          itemCount: filteredDocs.length,
                                          separatorBuilder: (_, __) =>
                                              const SizedBox(height: 12),
                                          itemBuilder: (context, index) {
                                            final doc = filteredDocs[index];
                                            final data = doc.data();
                                            final franchiseNumber =
                                                readFranchiseNumber(data);
                                            final status =
                                                (data['status'] as String?) ??
                                                    'scanned';
                                            final rating =
                                                (data['rating'] as num?)
                                                    ?.toDouble();
                                            final comment =
                                                ((data['comment'] as String?) ??
                                                        '')
                                                    .trim();
                                            final activityAt = data['savedAt']
                                                    as Timestamp? ??
                                                data['updatedAt']
                                                    as Timestamp? ??
                                                data['scannedAt'] as Timestamp?;

                                            return Container(
                                              padding: const EdgeInsets.all(
                                                16,
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(
                                                  0xFFF8FAFC,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(22),
                                                border: Border.all(
                                                  color: AppTheme.line,
                                                ),
                                              ),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Container(
                                                        width: 48,
                                                        height: 48,
                                                        decoration:
                                                            BoxDecoration(
                                                          color: Colors.white,
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(
                                                            16,
                                                          ),
                                                        ),
                                                        child: const Icon(
                                                          Icons
                                                              .qr_code_2_rounded,
                                                          color: AppTheme.blue,
                                                        ),
                                                      ),
                                                      const SizedBox(
                                                        width: 12,
                                                      ),
                                                      Expanded(
                                                        child: Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            Text(
                                                              franchiseNumber,
                                                              style: GoogleFonts
                                                                  .dmSans(
                                                                fontSize: 16,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w800,
                                                                color: AppTheme
                                                                    .ink,
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                              height: 4,
                                                            ),
                                                            Text(
                                                              activityAt == null
                                                                  ? 'Just now'
                                                                  : DateFormat(
                                                                      'MMM d, y - h:mm a',
                                                                    ).format(
                                                                      activityAt
                                                                          .toDate(),
                                                                    ),
                                                              style: GoogleFonts
                                                                  .dmSans(
                                                                fontSize: 12.5,
                                                                color: AppTheme
                                                                    .muted,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                      _buildHistoryStatusChip(
                                                        status,
                                                      ),
                                                    ],
                                                  ),
                                                  if (rating != null) ...[
                                                    const SizedBox(
                                                      height: 14,
                                                    ),
                                                    Row(
                                                      children: [
                                                        const Icon(
                                                          Icons.star_rounded,
                                                          color: Color(
                                                            0xFFF59E0B,
                                                          ),
                                                          size: 18,
                                                        ),
                                                        const SizedBox(
                                                          width: 6,
                                                        ),
                                                        Text(
                                                          '${rating.toStringAsFixed(1)} / 5.0',
                                                          style: GoogleFonts
                                                              .dmSans(
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: AppTheme.ink,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ],
                                                  if (comment.isNotEmpty) ...[
                                                    const SizedBox(
                                                      height: 10,
                                                    ),
                                                    Text(
                                                      comment,
                                                      style: GoogleFonts.dmSans(
                                                        fontSize: 13,
                                                        height: 1.45,
                                                        color: AppTheme.muted,
                                                      ),
                                                    ),
                                                  ],
                                                  if (status != 'rated') ...[
                                                    const SizedBox(
                                                      height: 14,
                                                    ),
                                                    Row(
                                                      children: [
                                                        Expanded(
                                                          child: OutlinedButton
                                                              .icon(
                                                            onPressed:
                                                                () async {
                                                              setState(() {
                                                                scannedCode =
                                                                    franchiseNumber;
                                                                _activeHistoryEntryId =
                                                                    doc.id;
                                                                _isHandlingScan =
                                                                    true;
                                                                selectedRating =
                                                                    rating ??
                                                                        4.5;
                                                                reviewController
                                                                        .text =
                                                                    comment;
                                                              });
                                                              Navigator.of(
                                                                sheetContext,
                                                              ).pop();
                                                              if (!mounted) {
                                                                return;
                                                              }
                                                              await _showRatingBottomSheet();
                                                            },
                                                            style:
                                                                OutlinedButton
                                                                    .styleFrom(
                                                              minimumSize:
                                                                  const Size
                                                                      .fromHeight(
                                                                48,
                                                              ),
                                                              side:
                                                                  const BorderSide(
                                                                color: AppTheme
                                                                    .blue,
                                                              ),
                                                              shape:
                                                                  RoundedRectangleBorder(
                                                                borderRadius:
                                                                    BorderRadius
                                                                        .circular(
                                                                  16,
                                                                ),
                                                              ),
                                                            ),
                                                            icon: const Icon(
                                                              Icons
                                                                  .rate_review_outlined,
                                                            ),
                                                            label: Text(
                                                              status ==
                                                                      'saved_for_later'
                                                                  ? 'Rate Saved QR'
                                                                  : 'Rate Now',
                                                              style: GoogleFonts
                                                                  .dmSans(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                color: AppTheme
                                                                    .blue,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                        if (status ==
                                                            'saved_for_later') ...[
                                                          const SizedBox(
                                                            width: 10,
                                                          ),
                                                          TextButton.icon(
                                                            onPressed: () =>
                                                                _removeSavedEntry(
                                                              doc.id,
                                                            ),
                                                            icon: const Icon(
                                                              Icons
                                                                  .delete_outline_rounded,
                                                              size: 18,
                                                            ),
                                                            label: Text(
                                                              'Remove',
                                                              style: GoogleFonts
                                                                  .dmSans(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                color: AppTheme
                                                                    .muted,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ],
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            );
                                          },
                                        ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );

    if (!mounted) return;
    if (scannedCode == null && !_isHandlingScan) {
      await _startScannerSafely();
    }
  }

  Widget _buildSavedForLaterSheetBody({
    required BuildContext sheetContext,
    required User currentUser,
    required CollectionReference<Map<String, dynamic>> savedQrCollection,
    required DocumentReference<Map<String, dynamic>> userDocument,
    required String selectedFilter,
    required ValueChanged<String> onFilterChanged,
  }) {
    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.48,
      maxChildSize: 0.94,
      expand: false,
      builder: (_, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            boxShadow: [
              BoxShadow(
                color: AppTheme.ink.withOpacity(0.14),
                blurRadius: 32,
                offset: const Offset(0, -12),
              ),
            ],
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 14, 12),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE7F0FF),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(
                        Icons.bookmark_added_rounded,
                        color: AppTheme.blue,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Saved for Later Ratings',
                            style: GoogleFonts.dmSans(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Review saved QR codes and rate them when you are ready.',
                            style: GoogleFonts.dmSans(
                              fontSize: 12.5,
                              height: 1.4,
                              color: AppTheme.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: savedQrCollection
                      .where('passengerId', isEqualTo: currentUser.uid)
                      .snapshots(),
                  builder: (context, savedSnapshot) {
                    if (savedSnapshot.connectionState ==
                            ConnectionState.waiting &&
                        !savedSnapshot.hasData) {
                      return const Center(
                        child: CircularProgressIndicator(color: AppTheme.blue),
                      );
                    }

                    return StreamBuilder<
                        DocumentSnapshot<Map<String, dynamic>>>(
                      stream: userDocument.snapshots(),
                      builder: (context, fallbackSnapshot) {
                        if (fallbackSnapshot.connectionState ==
                                ConnectionState.waiting &&
                            !fallbackSnapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(
                              color: AppTheme.blue,
                            ),
                          );
                        }

                        return StreamBuilder<
                            QuerySnapshot<Map<String, dynamic>>>(
                          stream: FirebaseFirestore.instance
                              .collection('driver_ratings')
                              .where(
                                'passengerId',
                                isEqualTo: currentUser.uid,
                              )
                              .snapshots(),
                          builder: (context, ratedSnapshot) {
                            if (ratedSnapshot.connectionState ==
                                    ConnectionState.waiting &&
                                !ratedSnapshot.hasData) {
                              return const Center(
                                child: CircularProgressIndicator(
                                  color: AppTheme.blue,
                                ),
                              );
                            }

                            if (savedSnapshot.hasError &&
                                fallbackSnapshot.hasError &&
                                ratedSnapshot.hasError) {
                              return _buildHistoryEmptyView(
                                icon: Icons.error_outline_rounded,
                                title: 'Unable to load saved rides',
                                subtitle:
                                    'Please try opening Saved for Later again.',
                              );
                            }

                            final savedItems = _mergeSavedDraftItems(
                              savedSnapshot.hasData
                                  ? _savedDraftItemsFromSnapshot(
                                      savedSnapshot.data!,
                                    )
                                  : <Map<String, dynamic>>[],
                              fallbackSnapshot.hasData
                                  ? _savedDraftItemsFromUserData(
                                      fallbackSnapshot.data?.data(),
                                    )
                                  : <Map<String, dynamic>>[],
                            );
                            final ratedItems = ratedSnapshot.hasData
                                ? _ratedItemsFromSnapshot(
                                    ratedSnapshot.data!,
                                  )
                                : <Map<String, dynamic>>[];
                            final allItems = [...savedItems, ...ratedItems]
                              ..sort((a, b) {
                                final aTime = (a['activityAt'] as Timestamp?)
                                        ?.millisecondsSinceEpoch ??
                                    0;
                                final bTime = (b['activityAt'] as Timestamp?)
                                        ?.millisecondsSinceEpoch ??
                                    0;
                                return bTime.compareTo(aTime);
                              });

                            if (allItems.isEmpty) {
                              return _buildHistoryEmptyView(
                                icon: Icons.bookmark_add_outlined,
                                title: 'No saved rides yet',
                                subtitle:
                                    'Saved QR codes that you want to rate later will appear here.',
                              );
                            }

                            final savedCount = savedItems.length;
                            final ratedCount = ratedItems.length;
                            final pendingCount = savedItems.length;
                            final filteredItems = allItems.where((item) {
                              final status = (item['status'] as String?) ??
                                  'saved_for_later';
                              switch (selectedFilter) {
                                case 'pending':
                                  return status != 'rated';
                                case 'saved_for_later':
                                  return status == 'saved_for_later';
                                case 'rated':
                                  return status == 'rated';
                                default:
                                  return true;
                              }
                            }).toList();
                            final emptyTitle =
                                selectedFilter == 'saved_for_later'
                                    ? 'No saved rides yet'
                                    : selectedFilter == 'rated'
                                        ? 'No rated rides yet'
                                        : selectedFilter == 'pending'
                                            ? 'No pending reviews'
                                            : 'No saved rides yet';
                            final emptySubtitle = selectedFilter ==
                                    'saved_for_later'
                                ? 'Saved QR codes stay here until you rate them.'
                                : selectedFilter == 'rated'
                                    ? 'Once you submit a driver rating, it will appear here.'
                                    : selectedFilter == 'pending'
                                        ? 'QR codes that still need a rating will show up here.'
                                        : 'Saved QR codes that you want to rate later will appear here.';
                            final emptyIcon =
                                selectedFilter == 'saved_for_later'
                                    ? Icons.bookmark_add_outlined
                                    : selectedFilter == 'rated'
                                        ? Icons.star_outline_rounded
                                        : Icons.history_toggle_off_rounded;

                            return Column(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    8,
                                    20,
                                    0,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: _buildHistoryCountCard(
                                          label: 'Total',
                                          count: allItems.length,
                                          icon: Icons.qr_code_2_rounded,
                                          iconColor: AppTheme.blue,
                                          tint: const Color(0xFFE7F0FF),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: _buildHistoryCountCard(
                                          label: 'Saved',
                                          count: savedCount,
                                          icon: Icons.bookmark_added_rounded,
                                          iconColor: const Color(0xFFD97706),
                                          tint: const Color(0xFFFFF7ED),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: _buildHistoryCountCard(
                                          label: 'Rated',
                                          count: ratedCount,
                                          icon: Icons.task_alt_rounded,
                                          iconColor: const Color(0xFF15803D),
                                          tint: const Color(0xFFF0FDF4),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                  ),
                                  child: Row(
                                    children: [
                                      _buildHistoryFilterPill(
                                        label: 'All',
                                        selected: selectedFilter == 'all',
                                        count: allItems.length,
                                        onTap: () => onFilterChanged('all'),
                                      ),
                                      const SizedBox(width: 10),
                                      _buildHistoryFilterPill(
                                        label: 'Pending',
                                        selected: selectedFilter == 'pending',
                                        count: pendingCount,
                                        onTap: () => onFilterChanged('pending'),
                                      ),
                                      const SizedBox(width: 10),
                                      _buildHistoryFilterPill(
                                        label: 'Saved',
                                        selected:
                                            selectedFilter == 'saved_for_later',
                                        count: savedCount,
                                        onTap: () => onFilterChanged(
                                          'saved_for_later',
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      _buildHistoryFilterPill(
                                        label: 'Rated',
                                        selected: selectedFilter == 'rated',
                                        count: ratedCount,
                                        onTap: () => onFilterChanged('rated'),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Expanded(
                                  child: filteredItems.isEmpty
                                      ? _buildHistoryEmptyView(
                                          icon: emptyIcon,
                                          title: emptyTitle,
                                          subtitle: emptySubtitle,
                                        )
                                      : ListView.separated(
                                          controller: scrollController,
                                          padding: const EdgeInsets.fromLTRB(
                                            20,
                                            0,
                                            20,
                                            28,
                                          ),
                                          itemCount: filteredItems.length,
                                          separatorBuilder: (_, __) =>
                                              const SizedBox(height: 12),
                                          itemBuilder: (context, index) {
                                            return _buildSavedForLaterEntryCard(
                                              item: filteredItems[index],
                                              sheetContext: sheetContext,
                                            );
                                          },
                                        ),
                                ),
                              ],
                            );
                          },
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSavedForLaterEntryCard({
    required Map<String, dynamic> item,
    required BuildContext sheetContext,
  }) {
    final franchiseNumber = readFranchiseNumber(item);
    final status = (item['status'] as String?) ?? 'saved_for_later';
    final rating = (item['rating'] as num?)?.toDouble();
    final comment = ((item['comment'] as String?) ?? '').trim();
    final activityAt = item['activityAt'] as Timestamp?;

    return Container(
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.qr_code_2_rounded,
                  color: AppTheme.blue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      franchiseNumber,
                      style: GoogleFonts.dmSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      activityAt == null
                          ? 'Just now'
                          : DateFormat(
                              'MMM d, y - h:mm a',
                            ).format(activityAt.toDate()),
                      style: GoogleFonts.dmSans(
                        fontSize: 12.5,
                        color: AppTheme.muted,
                      ),
                    ),
                  ],
                ),
              ),
              _buildHistoryStatusChip(status),
            ],
          ),
          if (rating != null) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(
                  Icons.star_rounded,
                  color: Color(0xFFF59E0B),
                  size: 18,
                ),
                const SizedBox(width: 6),
                Text(
                  '${rating.toStringAsFixed(1)} / 5.0',
                  style: GoogleFonts.dmSans(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink,
                  ),
                ),
              ],
            ),
          ],
          if (comment.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              comment,
              style: GoogleFonts.dmSans(
                fontSize: 13,
                height: 1.45,
                color: AppTheme.muted,
              ),
            ),
          ],
          if (status != 'rated') ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final linkedHistoryId = await _findSavedHistoryEntryId(
                        franchiseNumber,
                      );
                      setState(() {
                        scannedCode = franchiseNumber;
                        _activeHistoryEntryId = linkedHistoryId;
                        _isHandlingScan = true;
                        selectedRating = rating ?? 4.5;
                        reviewController.text = comment;
                      });
                      Navigator.of(sheetContext).pop();
                      if (!mounted) return;
                      await _showRatingBottomSheet();
                    },
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      side: const BorderSide(color: AppTheme.blue),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: const Icon(Icons.rate_review_outlined),
                    label: Text(
                      'Rate Saved QR',
                      style: GoogleFonts.dmSans(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.blue,
                      ),
                    ),
                  ),
                ),
                if (status == 'saved_for_later') ...[
                  const SizedBox(width: 10),
                  TextButton.icon(
                    onPressed: () => _removeSavedEntry(franchiseNumber),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: Text(
                      'Remove',
                      style: GoogleFonts.dmSans(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.muted,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHistoryStatusChip(String status) {
    late final Color backgroundColor;
    late final Color foregroundColor;
    late final String label;

    switch (status) {
      case 'rated':
        backgroundColor = const Color(0xFFDCFCE7);
        foregroundColor = const Color(0xFF166534);
        label = 'Rated';
        break;
      case 'saved_for_later':
        backgroundColor = const Color(0xFFFEF3C7);
        foregroundColor = const Color(0xFF92400E);
        label = 'Saved';
        break;
      default:
        backgroundColor = const Color(0xFFE0F2FE);
        foregroundColor = const Color(0xFF0C4A6E);
        label = 'Scanned';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: GoogleFonts.dmSans(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: foregroundColor,
        ),
      ),
    );
  }

  Widget _buildHistoryCountCard({
    required String label,
    required int count,
    required IconData icon,
    required Color iconColor,
    required Color tint,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(height: 12),
          Text(
            '$count',
            style: GoogleFonts.dmSans(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: GoogleFonts.dmSans(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppTheme.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryFilterPill({
    required String label,
    required bool selected,
    required int count,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppTheme.blue : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? AppTheme.blue : AppTheme.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: GoogleFonts.dmSans(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : AppTheme.muted,
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withOpacity(0.22)
                      : const Color(0xFFE7F0FF),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  count > 99 ? '99+' : '$count',
                  style: GoogleFonts.dmSans(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : AppTheme.blue,
                    height: 1,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryEmptyView({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: const Color(0xFFE7F0FF),
                borderRadius: BorderRadius.circular(28),
              ),
              child: Icon(icon, color: AppTheme.blue, size: 38),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              style: GoogleFonts.dmSans(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppTheme.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: GoogleFonts.dmSans(
                fontSize: 13.5,
                height: 1.5,
                color: AppTheme.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isInitializing) {
      return const Scaffold(
        backgroundColor: AppTheme.surface,
        body: Center(
          child: CircularProgressIndicator(
            color: AppTheme.blue,
            strokeWidth: 3,
          ),
        ),
      );
    }

    if (!_cameraAllowed) {
      return Scaffold(
        backgroundColor: AppTheme.surface,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.navy.withOpacity(0.08),
                      blurRadius: 30,
                      offset: const Offset(0, 16),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE7F0FF),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: const Icon(
                        Icons.qr_code_scanner_rounded,
                        size: 40,
                        color: AppTheme.blue,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Turn on camera access',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dmSans(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'The scanner needs camera access so ratings stay connected to real QR codes from drivers.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dmSans(
                        fontSize: 14,
                        height: 1.5,
                        color: AppTheme.muted,
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _checkAndRequestCameraPermission,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.blue,
                        ),
                        child: const Text('Enable Camera'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned(
              top: -80,
              right: -30,
              child: _orb(220, AppTheme.cyan.withOpacity(0.10)),
            ),
            Positioned(
              bottom: 120,
              left: -70,
              child: _orb(180, AppTheme.blue.withOpacity(0.08)),
            ),
            Column(
              children: [
                Container(
                  margin: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFF07112D),
                        Color(0xFF12367A),
                        Color(0xFF1384C8),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.navy.withOpacity(0.18),
                        blurRadius: 30,
                        offset: const Offset(0, 18),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'QR Driver Rating',
                              style: GoogleFonts.dmSans(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Scan the driver QR code to rate now, save it for later, or open your saved rides.',
                              style: GoogleFonts.dmSans(
                                color: Colors.white.withOpacity(0.82),
                                fontSize: 13.5,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _headerActionButton(
                            icon: Icons.bookmark_added_rounded,
                            onPressed: _showSavedForLaterSheet,
                          ),
                          const SizedBox(width: 10),
                          _headerActionButton(
                            icon: Icons.refresh_rounded,
                            onPressed: () async {
                              _resetScanner();
                              await _startScannerSafely();
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(32),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.ink.withOpacity(0.08),
                            blurRadius: 30,
                            offset: const Offset(0, 20),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(24),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  MobileScanner(
                                    controller: _scannerController,
                                    fit: BoxFit.contain,
                                    onDetect: (barcode, args) {
                                      if (barcode.rawValue != null) {
                                        _handleDetection(barcode, args);
                                      }
                                    },
                                  ),
                                  Container(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          AppTheme.ink.withOpacity(0.35),
                                          Colors.transparent,
                                          AppTheme.ink.withOpacity(0.18),
                                        ],
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                      ),
                                    ),
                                  ),
                                  Center(
                                    child: Container(
                                      width: 240,
                                      height: 240,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(28),
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 2.4,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: 18,
                                    right: 18,
                                    top: 18,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 12,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withOpacity(0.34),
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: Colors.white.withOpacity(0.15),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 36,
                                            height: 36,
                                            decoration: BoxDecoration(
                                              color: Colors.white.withOpacity(
                                                0.14,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: const Icon(
                                              Icons.center_focus_strong_rounded,
                                              color: Colors.white,
                                              size: 20,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  'Align the QR inside the frame',
                                                  style: GoogleFonts.dmSans(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 13.5,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  'Align it first to show the rating form automatically.',
                                                  style: GoogleFonts.dmSans(
                                                    color: Colors.white
                                                        .withOpacity(0.78),
                                                    fontSize: 11.5,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppTheme.line),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE7F0FF),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Icon(
                                    Icons.verified_user_outlined,
                                    color: AppTheme.blue,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Saved-for-later ratings',
                                        style: GoogleFonts.dmSans(
                                          fontWeight: FontWeight.w700,
                                          color: AppTheme.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Every accepted scan is logged automatically, and saved QR codes stay ready to rate later from Saved for Later.',
                                        style: GoogleFonts.dmSans(
                                          color: AppTheme.muted,
                                          fontSize: 12.5,
                                          height: 1.4,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _orb(double size, Color color) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    );
  }

  Widget _headerActionButton({
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.14),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.18)),
      ),
      child: IconButton(
        icon: Icon(icon),
        color: Colors.white,
        onPressed: onPressed,
      ),
    );
  }
}
