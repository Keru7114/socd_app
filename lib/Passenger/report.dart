import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:socd_v1/shared/franchise_fields.dart';
import 'package:socd_v1/theme/app_theme.dart';

class IncidentReportForm extends StatefulWidget {
  const IncidentReportForm({super.key});

  @override
  State<IncidentReportForm> createState() => _IncidentReportFormState();
}

class _IncidentReportFormState extends State<IncidentReportForm> {
  final _formKey = GlobalKey<FormState>();
  final picker = ImagePicker();

  final fullNameController = TextEditingController();
  final contactController = TextEditingController();
  final otherIncidentController = TextEditingController();
  final descriptionController = TextEditingController();
  final searchController = TextEditingController();
  final placeController = TextEditingController();
  final dateController = TextEditingController();
  final timeController = TextEditingController();
  final franchiseFocus = FocusNode();

  final List<String> incidentTypeOptions = const [
    'Rude behavior',
    'Reckless driving',
    'Refusing passengers',
    'Delayed service',
    'Unsafe Driving',
    'Waste Management Issues',
    'Poor Customer Service',
    'Illegal Parking',
    'Unhygienic Conditions',
  ];

  List<String> franchiseList = [];
  List<String> filteredFranchises = [];
  String? selectedFranchise;
  String? selectedIncidentType;
  File? selectedImage;
  DateTime? selectedDate;
  TimeOfDay? selectedTime;
  bool showDropdown = false;
  bool isSubmitting = false;
  bool _isLoadingFranchises = false;
  String? _franchiseLoadMessage;
  Timer? _timer;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _reportHistoryStream;

  @override
  void initState() {
    super.initState();
    _resetDateTime();

    franchiseFocus.addListener(() {
      if (!mounted) return;
      setState(() {
        showDropdown = franchiseFocus.hasFocus;
        if (franchiseFocus.hasFocus) {
          filteredFranchises = _filterFranchises(searchController.text);
        }
      });
    });

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _initReportHistoryStream();
      await loadUserDetails();
      await loadFranchises();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    franchiseFocus.dispose();
    fullNameController.dispose();
    contactController.dispose();
    otherIncidentController.dispose();
    descriptionController.dispose();
    searchController.dispose();
    placeController.dispose();
    dateController.dispose();
    timeController.dispose();
    super.dispose();
  }

  void _resetDateTime() {
    final now = DateTime.now();
    selectedDate = now;
    selectedTime = TimeOfDay.fromDateTime(now);
    dateController.text = DateFormat('yyyy-MM-dd').format(now);
    timeController.text = DateFormat('h:mm a').format(now);
  }

  void _initReportHistoryStream() {
    final user = FirebaseAuth.instance.currentUser;
    if (user?.email == null) return;
    _reportHistoryStream =
        FirebaseFirestore.instance
            .collection('incident_reports')
            .where('email', isEqualTo: user!.email)
            .snapshots();
  }

  List<String> _buildFranchiseNumbers() {
    return List<String>.generate(
      2500,
      (index) => 'O-${(index + 1).toString().padLeft(4, '0')}',
    );
  }

  String _buildFullName(Map<String, dynamic>? data) {
    return [
      (data?['firstName'] ?? '').toString().trim(),
      (data?['middleName'] ?? '').toString().trim(),
      (data?['lastName'] ?? '').toString().trim(),
    ].where((part) => part.isNotEmpty).join(' ');
  }

  Future<Map<String, dynamic>?> _currentUserData(User user) async {
    final doc =
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
    if (doc.exists) {
      return doc.data();
    }

    final query =
        await FirebaseFirestore.instance
            .collection('users')
            .where('uid', isEqualTo: user.uid)
            .limit(1)
            .get();

    if (query.docs.isEmpty) return null;
    return query.docs.first.data();
  }

  List<String> _filterFranchises(String query) {
    final search = query.trim().toLowerCase();
    if (search.isEmpty) return List<String>.from(franchiseList);
    return franchiseList
        .where((item) => item.toLowerCase().contains(search))
        .toList();
  }

  Future<void> loadFranchises() {
    if (_isLoadingFranchises) return Future<void>.value();

    if (mounted) {
      setState(() {
        _isLoadingFranchises = true;
      });
    }

    final items = _buildFranchiseNumbers();

    if (!mounted) return Future<void>.value();
    setState(() {
      franchiseList = items;
      filteredFranchises = _filterFranchises(searchController.text);
      _isLoadingFranchises = false;
      _franchiseLoadMessage = null;
      if (franchiseFocus.hasFocus) {
        showDropdown = true;
      }
    });

    return Future<void>.value();
  }

  Future<void> loadUserDetails() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final data = await _currentUserData(user);
      if (data == null || !mounted) return;
      final fullName = _buildFullName(data);

      setState(() {
        fullNameController.text = fullName;
        contactController.text =
            (data['contactNumber'] ?? '').toString().trim();
      });
    } catch (e) {
      debugPrint('Error loading user details: $e');
    }
  }

  Future<void> pickImage() async {
    final source = await showDialog<ImageSource>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(
              'Choose Image Source',
              style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.camera_alt_rounded),
                  title: const Text('Take a Photo'),
                  onTap: () => Navigator.pop(dialogContext, ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_rounded),
                  title: const Text('Choose from Gallery'),
                  onTap:
                      () => Navigator.pop(dialogContext, ImageSource.gallery),
                ),
              ],
            ),
          ),
    );

    if (source == null) return;
    final picked = await picker.pickImage(source: source, imageQuality: 85);
    if (picked == null || !mounted) return;
    setState(() => selectedImage = File(picked.path));
  }

  Future<String?> uploadImage(File imageFile) async {
    const cloudName = 'dzvvjmvry';
    const uploadPreset = 'socd_preset';

    final email = FirebaseAuth.instance.currentUser?.email;
    if (email == null) {
      _showToast('Unable to get user email.', isError: true);
      return null;
    }

    final request =
        http.MultipartRequest(
            'POST',
            Uri.parse(
              'https://api.cloudinary.com/v1_1/$cloudName/image/upload',
            ),
          )
          ..fields['upload_preset'] = uploadPreset
          ..fields['folder'] = 'incident_reports/$email'
          ..files.add(
            await http.MultipartFile.fromPath('file', imageFile.path),
          );

    try {
      final response = await request.send();
      final result = await http.Response.fromStream(response);
      if (response.statusCode != 200) {
        debugPrint('Cloudinary error: ${result.body}');
        return null;
      }
      final data = json.decode(result.body) as Map<String, dynamic>;
      return data['secure_url']?.toString();
    } catch (e) {
      debugPrint('Upload error: $e');
      return null;
    }
  }

  Future<bool> isConnected() async {
    final results = await Connectivity().checkConnectivity();
    return results.any((item) => item != ConnectivityResult.none);
  }

  Future<void> submitForm() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showToast('Please sign in first.', isError: true);
      return;
    }

    if (selectedFranchise == null || selectedFranchise!.isEmpty) {
      _showToast('Please select a franchise.', isError: true);
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    if (selectedIncidentType == null &&
        otherIncidentController.text.trim().isEmpty) {
      _showToast('Please select or specify an incident type.', isError: true);
      return;
    }

    if (isSubmitting) return;
    setState(() => isSubmitting = true);
    var submittedSuccessfully = false;

    try {
      if (!await isConnected()) {
        _showToast('No internet. Please try again later.', isError: true);
        return;
      }

      final userData = await _currentUserData(user);
      final complainantName = _buildFullName(userData);
      final complainantContact =
          (userData?['contactNumber'] ?? '').toString().trim();

      if (complainantName.isEmpty) {
        _showToast('Unable to load your account name.', isError: true);
        return;
      }

      final imageUrl =
          selectedImage != null ? await uploadImage(selectedImage!) : null;

      await FirebaseFirestore.instance.collection('incident_reports').add({
        'fullname': complainantName,
        ...franchiseFields(selectedFranchise!),
        'contact_number': complainantContact,
        'date': dateController.text.trim(),
        'time': timeController.text.trim(),
        'location': placeController.text.trim(),
        'incident_types': [
          if (selectedIncidentType != null && selectedIncidentType!.isNotEmpty)
            selectedIncidentType!
          else
            otherIncidentController.text.trim(),
        ],
        'description': descriptionController.text.trim(),
        'image_url': imageUrl ?? '',
        'status': 'Open',
        'created_at': FieldValue.serverTimestamp(),
        'email': user.email,
      });

      clearForm();
      submittedSuccessfully = true;
    } catch (e) {
      debugPrint('Submit error: $e');
      _showToast('Failed to submit report.', isError: true);
    } finally {
      if (mounted) setState(() => isSubmitting = false);
    }

    if (submittedSuccessfully && mounted) {
      await _showSubmissionSuccessDialog();
    }
  }

  void clearForm() {
    _formKey.currentState?.reset();
    searchController.clear();
    placeController.clear();
    otherIncidentController.clear();
    descriptionController.clear();
    setState(() {
      selectedFranchise = null;
      selectedIncidentType = null;
      selectedImage = null;
      filteredFranchises = [];
      showDropdown = false;
      _resetDateTime();
    });
    unawaited(loadUserDetails());
  }

  void _showToast(String message, {bool isError = false}) {
    Fluttertoast.showToast(
      msg: message,
      gravity: ToastGravity.TOP,
      backgroundColor:
          isError ? const Color(0xFFDC2626) : const Color(0xFF16A34A),
      textColor: Colors.white,
      fontSize: 13,
    );
  }

  Future<void> _showSubmissionSuccessDialog() {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder:
          (dialogContext) => Dialog(
            insetPadding: const EdgeInsets.symmetric(horizontal: 28),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: const Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFF16A34A),
                      size: 34,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Submitted Successfully',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.dmSans(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Your complaint or incident report was submitted successfully.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.dmSans(
                      fontSize: 14,
                      height: 1.5,
                      color: AppTheme.muted,
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.blue,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        'OK',
                        style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
    );
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'open':
        return const Color(0xFF16A34A);
      case 'in progress':
        return const Color(0xFFF59E0B);
      case 'under review':
        return const Color(0xFF2563EB);
      case 'resolved':
        return const Color(0xFF7C3AED);
      case 'closed':
        return const Color(0xFFEF4444);
      default:
        return AppTheme.muted;
    }
  }

  Color _statusSurfaceColor(String status) {
    return _statusColor(status).withOpacity(0.12);
  }

  IconData _statusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'open':
        return Icons.mark_email_unread_outlined;
      case 'in progress':
        return Icons.pending_actions_rounded;
      case 'under review':
        return Icons.find_in_page_outlined;
      case 'resolved':
        return Icons.verified_rounded;
      case 'closed':
        return Icons.lock_outline_rounded;
      default:
        return Icons.inventory_2_outlined;
    }
  }

  String _valueOrFallback(dynamic value, {String fallback = 'N/A'}) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  List<String> _incidentTypeItems(dynamic incidentTypes) {
    if (incidentTypes is Iterable) {
      return incidentTypes
          .map((item) => item.toString().trim())
          .where((item) => item.isNotEmpty)
          .toList();
    }

    final value = incidentTypes?.toString().trim() ?? '';
    return value.isEmpty ? const [] : [value];
  }

  String _formatHistoryTimestamp(Timestamp? timestamp) {
    if (timestamp == null) return 'Pending sync';
    return DateFormat('MMM d, y • h:mm a').format(timestamp.toDate());
  }

  bool _isActiveStatus(String status) {
    switch (status.toLowerCase()) {
      case 'resolved':
      case 'closed':
        return false;
      default:
        return true;
    }
  }

  Widget _historyMetricCard({
    required IconData icon,
    required String label,
    required String value,
    required Color accent,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          color: accent.withOpacity(0.10),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: accent.withOpacity(0.18)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: accent.withOpacity(0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: accent, size: 18),
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: GoogleFonts.dmSans(
                color: AppTheme.ink,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: GoogleFonts.dmSans(
                color: AppTheme.muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _historyStatusBadge(String status) {
    final color = _statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _statusSurfaceColor(status),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_statusIcon(status), size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            status.toUpperCase(),
            style: GoogleFonts.dmSans(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyMetaCard({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FBFF),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE4ECF8)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFFE8F1FF),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: AppTheme.blue, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.dmSans(
                    color: AppTheme.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    color: AppTheme.ink,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(Widget child) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.94),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withOpacity(0.85)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF12377E).withOpacity(0.08),
            blurRadius: 28,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _sectionTitle(String title, String subtitle, IconData icon) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: const Color(0xFFE8F1FF),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(icon, color: AppTheme.blue),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.dmSans(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: GoogleFonts.dmSans(
                  fontSize: 13,
                  height: 1.45,
                  color: AppTheme.muted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool enabled = true,
    int maxLines = 1,
    bool requiredField = true,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    Widget? prefixIcon,
  }) {
    return TextFormField(
      controller: controller,
      enabled: enabled,
      readOnly: !enabled,
      maxLines: maxLines,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      style: GoogleFonts.dmSans(
        color: enabled ? AppTheme.ink : AppTheme.muted,
        fontWeight: enabled ? FontWeight.w600 : FontWeight.w700,
      ),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: prefixIcon,
        hintText:
            label == 'Place of Incident'
                ? 'Enter address where the incident happened'
                : null,
        fillColor: enabled ? Colors.white : const Color(0xFFF8FAFC),
      ),
      validator:
          requiredField
              ? (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter ${label.toLowerCase()}';
                }
                return null;
              }
              : null,
    );
  }

  Widget _pickerField(
    TextEditingController controller,
    String label,
    IconData icon,
    VoidCallback onTap,
  ) {
    return TextFormField(
      controller: controller,
      readOnly: true,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: AppTheme.blue),
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Please select a ${label.toLowerCase()}';
        }
        return null;
      },
      onTap: onTap,
    );
  }

  Widget _historyButton({bool compact = false}) {
    return TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: Colors.white.withOpacity(0.12),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 14,
          vertical: compact ? 10 : 12,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      onPressed: _showHistoryDialog,
      icon: const Icon(Icons.history_rounded),
      label: Text(
        'History',
        style: GoogleFonts.dmSans(
          color: Colors.white,
          fontSize: compact ? 13 : 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _heroChip({
    required IconData icon,
    required String label,
    required String value,
    required EdgeInsetsGeometry padding,
    required double iconSize,
    required double labelFontSize,
    required double valueFontSize,
  }) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.11),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.12)),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.white, size: iconSize),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    color: Colors.white.withOpacity(0.72),
                    fontSize: labelFontSize,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    color: Colors.white,
                    fontSize: valueFontSize,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showHistoryPhotoPreview(BuildContext context, String imageUrl) {
    showDialog<void>(
      context: context,
      builder:
          (dialogContext) => Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.all(16),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Stack(
                children: [
                  InteractiveViewer(
                    minScale: 0.9,
                    maxScale: 4,
                    child: Image.network(
                      imageUrl,
                      fit: BoxFit.contain,
                      errorBuilder:
                          (_, __, ___) => Container(
                            height: 320,
                            color: Colors.white,
                            alignment: Alignment.center,
                            child: Text(
                              'Unable to load image',
                              style: GoogleFonts.dmSans(
                                color: AppTheme.muted,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                    ),
                  ),
                  Positioned(
                    top: 14,
                    right: 14,
                    child: IconButton.filled(
                      onPressed: () => Navigator.pop(dialogContext),
                      icon: const Icon(Icons.close_rounded),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black.withOpacity(0.55),
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
    );
  }

  Widget _historyEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                color: const Color(0xFFE8F1FF),
                borderRadius: BorderRadius.circular(26),
              ),
              child: const Icon(
                Icons.inbox_outlined,
                color: AppTheme.blue,
                size: 36,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'No reports yet',
              style: GoogleFonts.dmSans(
                color: AppTheme.ink,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Your submitted complaints and incident reports will appear here with their progress and attached evidence.',
              textAlign: TextAlign.center,
              style: GoogleFonts.dmSans(
                color: AppTheme.muted,
                fontSize: 13.5,
                height: 1.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistorySummary(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final activeCount =
        docs.where((doc) {
          final status = _valueOrFallback(
            doc.data()['status'],
            fallback: 'Open',
          );
          return _isActiveStatus(status);
        }).length;
    final resolvedCount = docs.length - activeCount;
    final withPhotoCount =
        docs.where((doc) {
          final imageUrl = (doc.data()['image_url'] ?? '').toString().trim();
          return imageUrl.isNotEmpty;
        }).length;

    return Column(
      children: [
        Row(
          children: [
            _historyMetricCard(
              icon: Icons.folder_copy_outlined,
              label: 'Total',
              value: '${docs.length}',
              accent: AppTheme.blue,
            ),
            const SizedBox(width: 10),
            _historyMetricCard(
              icon: Icons.schedule_rounded,
              label: 'Active',
              value: '$activeCount',
              accent: const Color(0xFFF59E0B),
            ),
            const SizedBox(width: 10),
            _historyMetricCard(
              icon: Icons.verified_rounded,
              label: 'Resolved',
              value: '$resolvedCount',
              accent: const Color(0xFF16A34A),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFE5EDF9)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF12377E).withOpacity(0.06),
                blurRadius: 18,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F1FF),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.photo_library_outlined,
                  color: AppTheme.blue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Evidence attached',
                      style: GoogleFonts.dmSans(
                        color: AppTheme.ink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$withPhotoCount report${withPhotoCount == 1 ? '' : 's'} include photo evidence.',
                      style: GoogleFonts.dmSans(
                        color: AppTheme.muted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryCard(
    BuildContext dialogContext,
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    final status = _valueOrFallback(data['status'], fallback: 'Open');
    final imageUrl = (data['image_url'] ?? '').toString().trim();
    final createdAt = data['created_at'] as Timestamp?;
    final incidentItems = _incidentTypeItems(data['incident_types']);
    final description = _valueOrFallback(data['description']);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: _statusColor(status).withOpacity(0.14)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF12377E).withOpacity(0.07),
            blurRadius: 22,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: _statusSurfaceColor(status),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(_statusIcon(status), color: _statusColor(status)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      readFranchise(data, fallback: 'Unknown Franchise'),
                      style: GoogleFonts.dmSans(
                        color: AppTheme.ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Report #${doc.id.substring(0, 6).toUpperCase()} • ${_formatHistoryTimestamp(createdAt)}',
                      style: GoogleFonts.dmSans(
                        color: AppTheme.muted,
                        fontSize: 12,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _historyStatusBadge(status),
            ],
          ),
          if (incidentItems.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children:
                  incidentItems
                      .take(4)
                      .map(
                        (item) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE8F1FF),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            item,
                            style: GoogleFonts.dmSans(
                              color: AppTheme.blue,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      )
                      .toList(),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            description,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.dmSans(
              color: AppTheme.ink.withOpacity(0.84),
              fontSize: 13.5,
              height: 1.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _historyMetaCard(
                  icon: Icons.place_outlined,
                  label: 'Location',
                  value: _valueOrFallback(data['location']),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _historyMetaCard(
                  icon: Icons.schedule_rounded,
                  label: 'Date & Time',
                  value:
                      '${_valueOrFallback(data['date'])}\n${_valueOrFallback(data['time'])}',
                ),
              ),
            ],
          ),
          if (imageUrl.isNotEmpty) ...[
            const SizedBox(height: 14),
            InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: () => _showHistoryPhotoPreview(dialogContext, imageUrl),
              child: Ink(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: Image.network(
                        imageUrl,
                        height: 144,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder:
                            (_, __, ___) => Container(
                              height: 144,
                              color: const Color(0xFFE2E8F0),
                              alignment: Alignment.center,
                              child: const Text('Unable to load image'),
                            ),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      bottom: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.48),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Tap to expand evidence',
                          style: GoogleFonts.dmSans(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHistoryContent(
    BuildContext dialogContext,
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snapshot,
  ) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: AppTheme.blue),
            const SizedBox(height: 14),
            Text(
              'Loading your report history...',
              style: GoogleFonts.dmSans(
                color: AppTheme.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
    }

    if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
      return _historyEmptyState();
    }

    final docs = List<QueryDocumentSnapshot<Map<String, dynamic>>>.from(
      snapshot.data!.docs,
    )..sort((a, b) {
      final aTime = a.data()['created_at'] as Timestamp?;
      final bTime = b.data()['created_at'] as Timestamp?;
      return (bTime?.millisecondsSinceEpoch ?? 0).compareTo(
        aTime?.millisecondsSinceEpoch ?? 0,
      );
    });

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
      children: [
        _buildHistorySummary(docs),
        const SizedBox(height: 16),
        ...docs.asMap().entries.map((entry) {
          return Padding(
            padding: EdgeInsets.only(
              bottom: entry.key == docs.length - 1 ? 0 : 14,
            ),
            child: _buildHistoryCard(dialogContext, entry.value),
          );
        }),
      ],
    );
  }

  void _showHistoryDialog() {
    final user = FirebaseAuth.instance.currentUser;
    if (user?.email == null) {
      _showToast('Please sign in to view your report history.', isError: true);
      return;
    }

    showDialog<void>(
      context: context,
      builder:
          (dialogContext) => Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.fromLTRB(14, 18, 14, 14),
            child: Container(
              width: double.infinity,
              height: MediaQuery.of(dialogContext).size.height * 0.82,
              decoration: BoxDecoration(
                color: const Color(0xFFF8FBFF),
                borderRadius: BorderRadius.circular(32),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.12),
                    blurRadius: 34,
                    offset: const Offset(0, 18),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(32),
                child: Column(
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(20, 20, 14, 20),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0xFF07112D),
                            Color(0xFF12377E),
                            Color(0xFF0EA5E9),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.14),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Icon(
                              Icons.inventory_2_outlined,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Your Report History',
                                  style: GoogleFonts.dmSans(
                                    color: Colors.white,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Track every submission and review the latest status of each report.',
                                  style: GoogleFonts.dmSans(
                                    color: Colors.white.withOpacity(0.84),
                                    fontSize: 12.5,
                                    height: 1.4,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(dialogContext),
                            icon: const Icon(Icons.close_rounded),
                            color: Colors.white,
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                        stream: _reportHistoryStream,
                        builder:
                            (context, snapshot) =>
                                _buildHistoryContent(dialogContext, snapshot),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
    );
  }

  Widget _buildFranchiseDropdownState({
    required IconData icon,
    required String title,
    required String subtitle,
    bool isLoading = false,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: const Color(0xFFF8FBFF),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFD7E2F1)),
              ),
              child:
                  isLoading
                      ? const Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.3,
                            color: AppTheme.blue,
                          ),
                        ),
                      )
                      : Icon(icon, color: AppTheme.blue, size: 24),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: GoogleFonts.dmSans(
                color: AppTheme.ink,
                fontWeight: FontWeight.w800,
                fontSize: 13.8,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: GoogleFonts.dmSans(
                color: AppTheme.muted,
                fontWeight: FontWeight.w500,
                fontSize: 12,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedFranchiseCard(String franchise) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FBFF),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFD7E2F1)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFFE7F0FF),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.check_circle_rounded,
              color: AppTheme.blue,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Selected Franchise',
                  style: GoogleFonts.dmSans(
                    color: AppTheme.muted,
                    fontWeight: FontWeight.w700,
                    fontSize: 11.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  franchise,
                  style: GoogleFonts.dmSans(
                    color: AppTheme.ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 14.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFranchiseOptionTile(String franchise) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () {
        FocusManager.instance.primaryFocus?.unfocus();
        setState(() {
          selectedFranchise = franchise;
          searchController.text = franchise;
          filteredFranchises = [];
          showDropdown = false;
        });
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withOpacity(0.04),
              blurRadius: 14,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: const Color(0xFFE7F0FF),
                borderRadius: BorderRadius.circular(15),
              ),
              child: const Icon(
                Icons.local_taxi_rounded,
                color: AppTheme.blue,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    franchise,
                    style: GoogleFonts.dmSans(
                      color: AppTheme.ink,
                      fontWeight: FontWeight.w800,
                      fontSize: 13.8,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tap to use this franchise in your report.',
                    style: GoogleFonts.dmSans(
                      color: AppTheme.muted,
                      fontWeight: FontWeight.w600,
                      fontSize: 11.6,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.arrow_forward_rounded,
                size: 18,
                color: AppTheme.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormContent() {
    return Form(
      key: _formKey,
      child: Column(
        children: [
          _card(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionTitle(
                  'Select Franchise',
                  'Search and choose the franchise involved in the report.',
                  Icons.search_rounded,
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: searchController,
                  focusNode: franchiseFocus,
                  onTap: () {
                    if (franchiseList.isEmpty && !_isLoadingFranchises) {
                      loadFranchises();
                    }
                    setState(() {
                      filteredFranchises = _filterFranchises(
                        searchController.text,
                      );
                      showDropdown = true;
                    });
                  },
                  decoration: InputDecoration(
                    hintText: 'Search and select a franchise number',
                    filled: true,
                    fillColor: const Color(0xFFF8FBFF),
                    contentPadding: const EdgeInsets.symmetric(vertical: 18),
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (searchController.text.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              setState(() {
                                searchController.clear();
                                selectedFranchise = null;
                                filteredFranchises = franchiseList;
                                showDropdown = franchiseFocus.hasFocus;
                              });
                            },
                          ),
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xFFD7E2F1),
                              ),
                            ),
                            child: Icon(
                              showDropdown
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              color: AppTheme.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    suffixIconConstraints: const BoxConstraints(minWidth: 0),
                  ),
                  onChanged: (value) {
                    if (value.trim().isNotEmpty &&
                        franchiseList.isEmpty &&
                        !_isLoadingFranchises) {
                      loadFranchises();
                    }
                    setState(() {
                      if (selectedFranchise != value) selectedFranchise = null;
                      filteredFranchises = _filterFranchises(value);
                      showDropdown = true;
                    });
                  },
                ),
                if (selectedFranchise != null) ...[
                  const SizedBox(height: 12),
                  _buildSelectedFranchiseCard(selectedFranchise!),
                ],
                if (showDropdown)
                  Container(
                    margin: const EdgeInsets.only(top: 12),
                    constraints: const BoxConstraints(maxHeight: 290),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FBFF),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AppTheme.line),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF0F172A).withOpacity(0.05),
                          blurRadius: 20,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                          decoration: const BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: AppTheme.line),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE7F0FF),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: const Icon(
                                  Icons.format_list_bulleted_rounded,
                                  color: AppTheme.blue,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Franchises',
                                      style: GoogleFonts.dmSans(
                                        color: AppTheme.ink,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14.4,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Choose the right franchise before you submit the report.',
                                      style: GoogleFonts.dmSans(
                                        color: AppTheme.muted,
                                        fontWeight: FontWeight.w500,
                                        fontSize: 11.8,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: const Color(0xFFD7E2F1),
                                  ),
                                ),
                                child: Text(
                                  _isLoadingFranchises
                                      ? '...'
                                      : '${filteredFranchises.length}',
                                  style: GoogleFonts.dmSans(
                                    color: AppTheme.blue,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child:
                              _isLoadingFranchises
                                  ? _buildFranchiseDropdownState(
                                    icon: Icons.hourglass_top_rounded,
                                    title: 'Loading franchises',
                                    subtitle:
                                        'We are preparing the latest franchise list for you.',
                                    isLoading: true,
                                  )
                                  : filteredFranchises.isEmpty
                                  ? _buildFranchiseDropdownState(
                                    icon:
                                        searchController.text.trim().isEmpty
                                            ? Icons.inbox_rounded
                                            : Icons.search_off_rounded,
                                    title:
                                        searchController.text.trim().isEmpty
                                            ? 'No franchises available'
                                            : 'No match found',
                                    subtitle:
                                        searchController.text.trim().isEmpty
                                            ? (_franchiseLoadMessage ??
                                                'There are no franchise numbers to show right now.')
                                            : 'Try a different franchise number or search keyword.',
                                  )
                                  : ListView.builder(
                                    padding: const EdgeInsets.fromLTRB(
                                      0,
                                      10,
                                      0,
                                      12,
                                    ),
                                    itemCount: filteredFranchises.length,
                                    itemBuilder:
                                        (context, index) =>
                                            _buildFranchiseOptionTile(
                                              filteredFranchises[index],
                                            ),
                                  ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _card(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionTitle(
                  'Passenger Details',
                  'Your basic details are filled in automatically for accuracy.',
                  Icons.badge_outlined,
                ),
                const SizedBox(height: 18),
                _field(
                  fullNameController,
                  'Complainants name',
                  enabled: false,
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                ),
                const SizedBox(height: 12),
                _field(
                  contactController,
                  'Contact Number',
                  enabled: false,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [LengthLimitingTextInputFormatter(15)],
                  prefixIcon: const Icon(Icons.phone_outlined),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _card(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionTitle(
                  'Incident Type',
                  'Choose the issue that matches what happened.',
                  Icons.warning_amber_rounded,
                ),
                const SizedBox(height: 18),
                DropdownButtonFormField<String>(
                  value: selectedIncidentType,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Select incident type',
                    prefixIcon: Icon(Icons.warning_amber_rounded),
                  ),
                  items:
                      incidentTypeOptions
                          .map(
                            (type) => DropdownMenuItem(
                              value: type,
                              child: Text(type),
                            ),
                          )
                          .toList(),
                  onChanged: (value) {
                    setState(() {
                      selectedIncidentType = value;
                      otherIncidentController.clear();
                    });
                  },
                  validator: (_) {
                    if (selectedIncidentType == null &&
                        otherIncidentController.text.trim().isEmpty) {
                      return 'Please select or specify an incident type';
                    }
                    return null;
                  },
                ),
                if (selectedIncidentType == null) ...[
                  const SizedBox(height: 12),
                  _field(
                    otherIncidentController,
                    'Other (please specify)',
                    requiredField: false,
                    prefixIcon: const Icon(Icons.edit_note_rounded),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          _card(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionTitle(
                  'Incident Details',
                  'Add the location, date, time, and full description of what happened.',
                  Icons.description_outlined,
                ),
                const SizedBox(height: 18),
                _field(
                  placeController,
                  'Place of Incident',
                  prefixIcon: const Icon(Icons.location_on_outlined),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: _pickerField(
                          dateController,
                          'Date',
                          Icons.calendar_today_outlined,
                          () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: selectedDate ?? DateTime.now(),
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2100),
                            );
                            if (picked == null) return;
                            setState(() {
                              selectedDate = picked;
                              dateController.text = DateFormat(
                                'yyyy-MM-dd',
                              ).format(picked);
                            });
                          },
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: _pickerField(
                          timeController,
                          'Time',
                          Icons.access_time_rounded,
                          () async {
                            final picked = await showTimePicker(
                              context: context,
                              initialTime: selectedTime ?? TimeOfDay.now(),
                            );
                            if (picked == null) return;
                            final current = DateTime.now();
                            final composed = DateTime(
                              current.year,
                              current.month,
                              current.day,
                              picked.hour,
                              picked.minute,
                            );
                            setState(() {
                              selectedTime = picked;
                              timeController.text = DateFormat(
                                'h:mm a',
                              ).format(composed);
                            });
                          },
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _field(
                  descriptionController,
                  'Detailed Description',
                  maxLines: 5,
                  prefixIcon: const Icon(Icons.notes_rounded),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _card(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionTitle(
                  'Evidence',
                  'Add an optional photo if it helps explain the incident better.',
                  Icons.photo_camera_back_outlined,
                ),
                const SizedBox(height: 18),
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: pickImage,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child:
                        selectedImage == null
                            ? const Row(
                              children: [
                                Icon(
                                  Icons.add_a_photo_outlined,
                                  color: AppTheme.blue,
                                ),
                                SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Upload photo from your camera or gallery.',
                                  ),
                                ),
                              ],
                            )
                            : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(16),
                                  child: Image.file(
                                    selectedImage!,
                                    height: 190,
                                    width: double.infinity,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton.icon(
                                    onPressed: () {
                                      setState(() => selectedImage = null);
                                    },
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                    ),
                                    label: const Text('Remove'),
                                  ),
                                ),
                              ],
                            ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: isSubmitting ? null : submitForm,
              child:
                  isSubmitting
                      ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                      : const Text('Submit Report'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroSection(DateTime now) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final isCompact = maxWidth < 360;
        final isLargePhone = maxWidth >= 430;
        final chipSpacing = isCompact ? 6.0 : 10.0;
        final chipPadding = EdgeInsets.symmetric(
          horizontal: isCompact ? 8 : 12,
          vertical: isCompact ? 9 : 12,
        );

        Widget heroIntro() {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Complaints or\nIncident Report',
                style: GoogleFonts.dmSans(
                  color: Colors.white,
                  fontSize:
                      isCompact
                          ? 24
                          : isLargePhone
                          ? 30
                          : 28,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Ang pag-report kinahanglan tinuod ug gikan sa imong kasinatian isip pasahero. Kung dili tinuod ang report, posible nga adunay tulubagon.',
                style: GoogleFonts.dmSans(
                  fontSize: isCompact ? 12.3 : 13,
                  height: 1.5,
                  color: Colors.white.withOpacity(0.88),
                ),
              ),
            ],
          );
        }

        final chips = [
          _heroChip(
            icon: Icons.location_on_outlined,
            label: 'Area',
            value: 'Oroquieta City',
            padding: chipPadding,
            iconSize: isCompact ? 15 : 16,
            labelFontSize: isCompact ? 9.5 : 10,
            valueFontSize: isCompact ? 11 : 11.6,
          ),
          _heroChip(
            icon: Icons.calendar_today_outlined,
            label: 'Date',
            value: DateFormat('MMM d, y').format(now),
            padding: chipPadding,
            iconSize: isCompact ? 15 : 16,
            labelFontSize: isCompact ? 9.5 : 10,
            valueFontSize: isCompact ? 11 : 11.6,
          ),
          _heroChip(
            icon: Icons.access_time_rounded,
            label: 'Time',
            value: DateFormat('h:mm:ss a').format(now),
            padding: chipPadding,
            iconSize: isCompact ? 15 : 16,
            labelFontSize: isCompact ? 9.5 : 10,
            valueFontSize: isCompact ? 11 : 11.6,
          ),
        ];

        return Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(
            isCompact ? 18 : 22,
            isCompact ? 18 : 22,
            isCompact ? 18 : 22,
            isCompact ? 20 : 24,
          ),
          decoration: AppTheme.glassPanel(radius: 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isCompact) ...[
                heroIntro(),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _historyButton(compact: true),
                ),
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: heroIntro()),
                    const SizedBox(width: 12),
                    _historyButton(),
                  ],
                ),
              SizedBox(height: isCompact ? 16 : 18),
              Row(
                children:
                    chips
                        .asMap()
                        .entries
                        .map(
                          (entry) => Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                left: entry.key == 0 ? 0 : chipSpacing / 2,
                                right:
                                    entry.key == chips.length - 1
                                        ? 0
                                        : chipSpacing / 2,
                              ),
                              child: entry.value,
                            ),
                          ),
                        )
                        .toList(),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();

    return GestureDetector(
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: Scaffold(
        backgroundColor: AppTheme.surface,
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFF4F8FF), Color(0xFFEAF2FF), Color(0xFFF8FAFC)],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 5, 18, 0),
                  child: _buildHeroSection(now),
                ),
                const SizedBox(height: 18),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 140),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [_buildFormContent()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
