import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'package:socd_v1/shared/franchise_fields.dart';
import 'package:socd_v1/theme/app_theme.dart';

class DriverPersonalInfoPage extends StatefulWidget {
  const DriverPersonalInfoPage({super.key});

  @override
  State<DriverPersonalInfoPage> createState() => _DriverPersonalInfoPageState();
}

class _DriverPersonalInfoPageState extends State<DriverPersonalInfoPage>
    with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();

  bool hasExistingData = false;
  bool isEditing = false;
  bool isSaving = false;

  // PERSONAL
  final TextEditingController _firstNameController = TextEditingController();
  final TextEditingController _middleNameController = TextEditingController();
  final TextEditingController _lastNameController = TextEditingController();
  final TextEditingController _birthdateController = TextEditingController();
  final TextEditingController _ageController = TextEditingController();
  final TextEditingController _contactController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();

  // DRIVER
  final TextEditingController _licenseNumberController =
      TextEditingController();
  final TextEditingController _licenseExpiryController =
      TextEditingController();
  final TextEditingController _franchiseNumberController =
      TextEditingController();
  final TextEditingController _franchiseExpiryController =
      TextEditingController();
  final TextEditingController _plateNumberController = TextEditingController();
  final TextEditingController _makeTypeController = TextEditingController();
  final TextEditingController _socdIdController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();

  String? _selectedGender;

  // IMAGE UPLOAD
  File? _imageFile;
  String cloudinaryUrl = '';
  bool _isUploading = false;
  bool _isSuccess = false;
  late AnimationController _successController;
  late AnimationController _rotationController;
  bool _isFormattingFranchiseNumber = false;
  String _lastFranchiseNumberValue = '';

  User? currentUser;

  @override
  void initState() {
    super.initState();

    // Initialize controllers first
    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();

    _successController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _getCurrentUser();
    _loadUserData();
    _franchiseNumberController.addListener(_handleFranchiseNumberInput);
  }

  @override
  void dispose() {
    _franchiseNumberController.removeListener(_handleFranchiseNumberInput);
    _firstNameController.dispose();
    _middleNameController.dispose();
    _lastNameController.dispose();
    _birthdateController.dispose();
    _ageController.dispose();
    _contactController.dispose();
    _addressController.dispose();

    _licenseNumberController.dispose();
    _licenseExpiryController.dispose();
    _franchiseNumberController.dispose();
    _franchiseExpiryController.dispose();
    _plateNumberController.dispose();
    _makeTypeController.dispose();
    _socdIdController.dispose();
    _emailController.dispose();

    _successController.dispose();
    _rotationController.dispose();
    super.dispose();
  }

  void _handleFranchiseNumberInput() {
    if (_isFormattingFranchiseNumber) return;

    final formattedValue = formatFranchiseDigitsInput(
      _franchiseNumberController.text,
      previousValue: _lastFranchiseNumberValue,
    );

    if (formattedValue != _franchiseNumberController.text) {
      _isFormattingFranchiseNumber = true;
      _franchiseNumberController.value = TextEditingValue(
        text: formattedValue,
        selection: TextSelection.collapsed(offset: formattedValue.length),
      );
      _isFormattingFranchiseNumber = false;
    }

    _lastFranchiseNumberValue = _franchiseNumberController.text;
  }

  void _setFranchiseNumberInput(String value) {
    _lastFranchiseNumberValue = value;
    _franchiseNumberController.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  void _moveFranchiseCursorToEnd() {
    Future.microtask(() {
      if (!mounted) return;

      final offset = _franchiseNumberController.text.length;
      _franchiseNumberController.selection = TextSelection.collapsed(
        offset: offset,
      );
    });
  }

  Future<void> _writeDriverProfile(
    Map<String, dynamic> changes, {
    bool includePhotoCreatedAt = false,
  }) async {
    final signedInUser = FirebaseAuth.instance.currentUser;
    if (signedInUser == null) {
      throw FirebaseAuthException(code: 'no-current-user');
    }

    final userDocRef = FirebaseFirestore.instance
        .collection('users')
        .doc(signedInUser.uid);
    final snapshot = await userDocRef.get();
    final existingData = snapshot.data();

    final payload = <String, dynamic>{
      ...changes,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (snapshot.exists) {
      if (!(existingData?.containsKey('uid') ?? false)) {
        payload['uid'] = signedInUser.uid;
      }

      if (!(existingData?.containsKey('authUid') ?? false)) {
        payload['authUid'] = signedInUser.uid;
      }

      if (!(existingData?.containsKey('role') ?? false)) {
        payload['role'] = 'driver';
      }

      final storedEmail = (existingData?['email'] ?? '').toString().trim();
      if (storedEmail.isEmpty && signedInUser.email != null) {
        payload['email'] = signedInUser.email!.trim();
      }

      if (includePhotoCreatedAt &&
          !(existingData?.containsKey('photoCreatedAt') ?? false)) {
        payload['photoCreatedAt'] = FieldValue.serverTimestamp();
      }

      await userDocRef.update(payload);
      return;
    }

    payload['uid'] = signedInUser.uid;
    payload['authUid'] = signedInUser.uid;
    payload['role'] = 'driver';

    if (signedInUser.email != null && signedInUser.email!.trim().isNotEmpty) {
      payload['email'] = signedInUser.email!.trim();
    }

    if (includePhotoCreatedAt) {
      payload['photoCreatedAt'] = FieldValue.serverTimestamp();
    }

    if (!payload.containsKey('createdAt')) {
      payload['createdAt'] = FieldValue.serverTimestamp();
    }

    await userDocRef.set(payload, SetOptions(merge: true));
  }

  // ================= IMAGE PICKER =================
  Future<void> _pickImage() async {
    if (_isUploading) return;

    try {
      final signedInUser = FirebaseAuth.instance.currentUser;
      if (signedInUser == null) {
        Fluttertoast.showToast(
          msg: "No user logged in",
          gravity: ToastGravity.BOTTOM,
        );
        return;
      }

      if (currentUser == null && mounted) {
        setState(() {
          currentUser = signedInUser;
        });
      }

      final pickedFile = await ImagePicker().pickImage(
        source: ImageSource.gallery,
      );
      if (pickedFile == null) return;

      setState(() {
        _imageFile = File(pickedFile.path);
        _isUploading = true;
      });

      String? imageUrl = await uploadImage(_imageFile!);

      if (imageUrl != null) {
        await _writeDriverProfile({
          'userPhoto': imageUrl,
          'photoUpdatedAt': FieldValue.serverTimestamp(),
        }, includePhotoCreatedAt: true);

        setState(() {
          cloudinaryUrl = imageUrl;
          _isSuccess = true;
        });

        _successController.forward(from: 0);

        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) setState(() => _isSuccess = false);
        });
      } else {
        Fluttertoast.showToast(
          msg: "Failed to upload image",
          gravity: ToastGravity.BOTTOM,
        );
      }
    } on FirebaseException catch (e) {
      debugPrint("Error saving driver profile photo: $e");
      Fluttertoast.showToast(
        msg: e.message ?? "Error saving profile photo",
        gravity: ToastGravity.BOTTOM,
      );
    } catch (e) {
      debugPrint("Error saving driver profile photo: $e");
      Fluttertoast.showToast(
        msg: "Error saving profile photo",
        gravity: ToastGravity.BOTTOM,
      );
    } finally {
      if (mounted) {
        setState(() => _isUploading = false);
      }
    }
  }

  Future<void> _getCurrentUser() async {
    User? user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    setState(() {
      currentUser = user;
    });

    try {
      final userDoc =
          await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .get();

      final data = userDoc.data();
      if (data != null) {
        setState(() {
          cloudinaryUrl = (data['userPhoto'] ?? '').toString().trim();
        });
      }
    } catch (e) {
      debugPrint("Error fetching user: $e");
      Fluttertoast.showToast(
        msg: "Error fetching profile",
        gravity: ToastGravity.BOTTOM,
      );
    }
  }

  Future<String?> uploadImage(File imageFile) async {
    const cloudName = 'dzvvjmvry';
    const uploadPreset = 'socd_preset';

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null || currentUser.email == null) {
      Fluttertoast.showToast(msg: "Unable to get user email.");
      return null;
    }

    final emailSafe = currentUser.email!.replaceAll(RegExp(r'[^\w]'), '_');
    final url = Uri.parse(
      "https://api.cloudinary.com/v1_1/$cloudName/image/upload",
    );

    final request =
        http.MultipartRequest('POST', url)
          ..fields['upload_preset'] = uploadPreset
          ..fields['folder'] = 'profile/$emailSafe'
          ..files.add(
            await http.MultipartFile.fromPath('file', imageFile.path),
          );

    try {
      final response = await request.send();
      final res = await http.Response.fromStream(response);

      if (response.statusCode == 200) {
        final data = json.decode(res.body);
        return data['secure_url'];
      } else {
        Fluttertoast.showToast(msg: "Failed to upload image: ${res.body}");
        return null;
      }
    } catch (e) {
      Fluttertoast.showToast(msg: "Upload error: $e");
      return null;
    }
  }

  Future<void> _loadUserData() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    final userDoc =
        await FirebaseFirestore.instance
            .collection('users')
            .doc(currentUser.uid)
            .get();

    if (userDoc.exists) {
      final data = userDoc.data()!;
      if (data['role'] == 'driver') {
        setState(() {
          hasExistingData = true;
          isEditing = false;

          _firstNameController.text = data['firstName'] ?? '';
          _middleNameController.text = data['middleName'] ?? '';
          _lastNameController.text = data['lastName'] ?? '';
          _selectedGender = data['gender'];

          _birthdateController.text = data['birthdate'] ?? '';
          _ageController.text = data['age']?.toString() ?? '';

          _contactController.text = data['contactNumber'] ?? '';
          _addressController.text = data['address'] ?? '';

          _licenseNumberController.text = data['licenseNumber'] ?? '';
          _licenseExpiryController.text = data['licenseExpiry'] ?? '';

          _setFranchiseNumberInput(
            franchiseDigitsForInput(readFranchiseNumber(data)),
          );
          _franchiseExpiryController.text = readFranchiseExpiry(data);

          _plateNumberController.text = data['plateNumber'] ?? '';
          _makeTypeController.text = data['makeType'] ?? '';

          _socdIdController.text = data['socdIDNumber'] ?? '';
          _emailController.text = data['email'] ?? '';
        });
      }
    } else {
      setState(() {
        isEditing = true;
      });
    }
  }

  void _pickBirthDate() async {
    if (!isEditing) return;

    DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime(2000),
      firstDate: DateTime(1950),
      lastDate: DateTime.now(),
    );

    if (picked != null) {
      _birthdateController.text = DateFormat('MM/dd/yyyy').format(picked);

      int age = DateTime.now().year - picked.year;
      if (DateTime.now().month < picked.month ||
          (DateTime.now().month == picked.month &&
              DateTime.now().day < picked.day)) {
        age--;
      }
      _ageController.text = age.toString();
    }
  }

  Future<void> _saveUserData() async {
    if (!_formKey.currentState!.validate()) return;

    final signedInUser = FirebaseAuth.instance.currentUser;
    if (signedInUser == null) return;

    setState(() {
      isSaving = true;
    });

    final userData = {
      'firstName': _firstNameController.text.trim(),
      'middleName': _middleNameController.text.trim(),
      'lastName': _lastNameController.text.trim(),
      'gender': _selectedGender,
      'birthdate': _birthdateController.text.trim(),
      'age': int.tryParse(_ageController.text) ?? 0,
      'contactNumber': _contactController.text.trim(),
      'address': _addressController.text.trim(),
      'licenseNumber': _licenseNumberController.text.trim(),
      'licenseExpiry': _licenseExpiryController.text.trim(),
      ...franchiseNumberFields(_franchiseNumberController.text.trim()),
      ...franchiseExpiryFields(_franchiseExpiryController.text.trim()),
      'plateNumber': _plateNumberController.text.trim(),
      'makeType': _makeTypeController.text.trim(),
      'socdIDNumber': _socdIdController.text.trim(),
      'email': _emailController.text.trim(),
    };

    try {
      await _writeDriverProfile(userData);

      if (!mounted) return;

      setState(() {
        hasExistingData = true;
        isEditing = false;
      });

      _showSuccessDialog();
    } on FirebaseException catch (e) {
      debugPrint("Error saving driver profile: $e");
      Fluttertoast.showToast(
        msg: e.message ?? "Unable to update driver information",
        gravity: ToastGravity.BOTTOM,
      );
    } catch (e) {
      debugPrint("Error saving driver profile: $e");
      Fluttertoast.showToast(
        msg: "Unable to update driver information",
        gravity: ToastGravity.BOTTOM,
      );
    } finally {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  void _handleButtonAction() {
    if (!hasExistingData) {
      _saveUserData();
      return;
    }

    if (!isEditing) {
      setState(() {
        isEditing = true;
      });
      return;
    }

    _saveUserData();
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F5E9),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.green,
                    size: 38,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  "Saved Successfully",
                  style: GoogleFonts.dmSans(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  "Your driver information has been updated and is ready to review.",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.dmSans(
                    fontSize: 13.5,
                    height: 1.5,
                    color: AppTheme.muted,
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text("Continue"),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildLoadingOverlay() {
    return Container(
      color: Colors.black.withOpacity(0.34),
      child: Center(
        child: Container(
          width: 210,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RotationTransition(
                turns: _rotationController,
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: SweepGradient(
                      colors: [
                        Color(0xFF13377C),
                        Color(0xFF0EA5E9),
                        Color(0xFF13377C),
                      ],
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Container(
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                "Uploading photo...",
                style: GoogleFonts.dmSans(
                  color: AppTheme.ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSuccessOverlay() {
    return Container(
      color: Colors.black.withOpacity(0.42),
      child: Center(
        child: ScaleTransition(
          scale: CurvedAnimation(
            parent: _successController,
            curve: Curves.easeOutBack,
          ),
          child: Container(
            width: 220,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 78,
                  height: 78,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F5E9),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.green,
                    size: 40,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  "Photo updated",
                  style: GoogleFonts.dmSans(
                    color: AppTheme.ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(
    String label, {
    IconData? icon,
    String? hintText,
    String? prefixText,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hintText,
      prefixText: prefixText,
      prefixIcon:
          icon == null ? null : Icon(icon, color: AppTheme.muted, size: 20),
      labelStyle: GoogleFonts.dmSans(color: AppTheme.muted),
      hintStyle: GoogleFonts.dmSans(color: AppTheme.muted),
      prefixStyle: GoogleFonts.dmSans(
        color: AppTheme.ink,
        fontWeight: FontWeight.w700,
      ),
      filled: true,
      fillColor: isEditing ? Colors.white : const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: const BorderSide(color: AppTheme.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: const BorderSide(color: AppTheme.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: const BorderSide(color: AppTheme.blue, width: 1.5),
      ),
    );
  }

  Widget _sectionTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: GoogleFonts.dmSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppTheme.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: GoogleFonts.dmSans(fontSize: 13, color: AppTheme.muted),
        ),
      ],
    );
  }

  Widget _sectionCard({
    required String title,
    required String subtitle,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppTheme.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(title, subtitle),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }

  Widget _textField(
    TextEditingController controller,
    String label, {
    IconData? icon,
    TextInputType? keyboardType,
    bool forceReadOnly = false,
    VoidCallback? onTap,
    String? hintText,
    String? prefixText,
    TextAlign textAlign = TextAlign.start,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return TextFormField(
      controller: controller,
      readOnly: forceReadOnly || !isEditing,
      keyboardType: keyboardType,
      textAlign: textAlign,
      inputFormatters: inputFormatters,
      onTap: onTap,
      style: GoogleFonts.dmSans(
        color: AppTheme.ink,
        fontWeight: FontWeight.w500,
      ),
      decoration: _inputDecoration(
        label,
        icon: icon,
        hintText: hintText,
        prefixText: prefixText,
      ),
      validator: (v) => v == null || v.trim().isEmpty ? "Required" : null,
    );
  }

  Widget _buildProfileHero() {
    final ImageProvider? profileImage =
        _imageFile != null
            ? FileImage(_imageFile!)
            : (cloudinaryUrl.isNotEmpty ? NetworkImage(cloudinaryUrl) : null);

    return Container(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
      decoration: AppTheme.glassPanel(
        colors: const [Color(0xFF07112D), Color(0xFF13377C), Color(0xFF0EA5E9)],
        radius: 30,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              CircleAvatar(
                radius: 40,
                backgroundColor: Colors.white.withOpacity(0.18),
                backgroundImage: profileImage,
                child:
                    profileImage == null
                        ? const Icon(
                          Icons.person_rounded,
                          size: 44,
                          color: Colors.white,
                        )
                        : null,
              ),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Colors.white.withOpacity(0.18)),
                  ),
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    iconSize: 18,
                    onPressed: _isUploading ? null : _pickImage,
                    icon: Icon(Icons.camera_alt_rounded, color: AppTheme.blue),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Colors.white.withOpacity(0.12)),
                  ),
                  child: Text(
                    isEditing ? 'Editing enabled' : 'View mode',
                    style: GoogleFonts.dmSans(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Driver Information',
                  style: GoogleFonts.dmSans(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isEditing
                      ? 'Update your records, upload a new photo, and save changes when you are ready.'
                      : 'Review your saved profile details here. You can change your photo anytime, and switch to edit mode for the rest of your information.',
                  style: GoogleFonts.dmSans(
                    color: Colors.white.withOpacity(0.82),
                    fontSize: 13.5,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Colors.white.withOpacity(0.12)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.camera_alt_rounded,
                        color: Colors.white,
                        size: 15,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _isUploading
                            ? 'Uploading photo...'
                            : 'Photo changes save instantly',
                        style: GoogleFonts.dmSans(
                          color: Colors.white,
                          fontSize: 12,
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        backgroundColor: AppTheme.surface,
        title: Text(
          "Personal Information",
          style: GoogleFonts.dmSans(
            fontWeight: FontWeight.w700,
            color: AppTheme.ink,
          ),
        ),
        centerTitle: false,
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.96),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: Colors.white),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.08),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ElevatedButton(
            onPressed: isSaving ? null : _handleButtonAction,
            child:
                isSaving
                    ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.6,
                      ),
                    )
                    : Text(
                      !hasExistingData
                          ? "Save Information"
                          : isEditing
                          ? "Update Information"
                          : "Edit Profile",
                    ),
          ),
        ),
      ),
      body: Stack(
        children: [
          Positioned(
            top: -110,
            right: -70,
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.cyan.withOpacity(0.08),
              ),
            ),
          ),
          Positioned(
            top: 330,
            left: -90,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.blue.withOpacity(0.05),
              ),
            ),
          ),
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 140),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildProfileHero(),
                  const SizedBox(height: 18),
                  _sectionCard(
                    title: "Personal Details",
                    subtitle:
                        "Basic identity and contact information for your profile.",
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _textField(
                              _firstNameController,
                              "First Name",
                              icon: Icons.person_outline_rounded,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _textField(
                              _middleNameController,
                              "Middle Name",
                              icon: Icons.badge_outlined,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _textField(
                        _lastNameController,
                        "Last Name",
                        icon: Icons.person_outline_rounded,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: _selectedGender,
                        isExpanded: true,
                        decoration: _inputDecoration(
                          "Gender",
                          icon: Icons.wc_rounded,
                        ),
                        items:
                            ["Male", "Female"]
                                .map(
                                  (g) => DropdownMenuItem(
                                    value: g,
                                    child: Text(g, style: GoogleFonts.dmSans()),
                                  ),
                                )
                                .toList(),
                        onChanged:
                            isEditing
                                ? (value) {
                                  setState(() {
                                    _selectedGender = value;
                                  });
                                }
                                : null,
                        validator:
                            (value) =>
                                value == null || value.isEmpty
                                    ? "Required"
                                    : null,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _textField(
                              _birthdateController,
                              "Birthdate",
                              icon: Icons.calendar_today_outlined,
                              forceReadOnly: true,
                              onTap: isEditing ? _pickBirthDate : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _textField(
                              _ageController,
                              "Age",
                              icon: Icons.numbers_rounded,
                              forceReadOnly: true,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _textField(
                        _contactController,
                        "Contact Number",
                        icon: Icons.call_outlined,
                        keyboardType: TextInputType.phone,
                      ),
                      const SizedBox(height: 12),
                      _textField(
                        _addressController,
                        "Address",
                        icon: Icons.location_on_outlined,
                      ),
                      const SizedBox(height: 12),
                      _textField(
                        _emailController,
                        "Email",
                        icon: Icons.email_outlined,
                        keyboardType: TextInputType.emailAddress,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _sectionCard(
                    title: "License Information",
                    subtitle:
                        "Keep your driver credentials current and reviewable.",
                    children: [
                      _textField(
                        _licenseNumberController,
                        "License Number",
                        icon: Icons.badge_outlined,
                      ),
                      const SizedBox(height: 12),
                      _textField(
                        _licenseExpiryController,
                        "License Expiry",
                        icon: Icons.event_available_outlined,
                        hintText: "MM/DD/YYYY",
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _sectionCard(
                    title: "Franchise Information",
                    subtitle:
                        "Driver franchise and registration details used in the app.",
                    children: [
                      _textField(
                        _franchiseNumberController,
                        "Franchise Number",
                        icon: Icons.confirmation_number_outlined,
                        keyboardType: TextInputType.number,
                        hintText: franchiseNumberDigitsPlaceholder,
                        prefixText: franchiseNumberPrefix,
                        textAlign: TextAlign.right,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        onTap: _moveFranchiseCursorToEnd,
                      ),
                      const SizedBox(height: 12),
                      _textField(
                        _franchiseExpiryController,
                        "Franchise Expiry",
                        icon: Icons.event_available_outlined,
                        hintText: "MM/DD/YYYY",
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _sectionCard(
                    title: "Vehicle Information",
                    subtitle:
                        "Vehicle identity details shown in your account records.",
                    children: [
                      _textField(
                        _plateNumberController,
                        "Plate Number",
                        icon: Icons.pin_outlined,
                      ),
                      const SizedBox(height: 12),
                      _textField(
                        _makeTypeController,
                        "Make / Type",
                        icon: Icons.two_wheeler_outlined,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _sectionCard(
                    title: "SOCD Information",
                    subtitle:
                        "Organization details connected to your driver account.",
                    children: [
                      _textField(
                        _socdIdController,
                        "SOCD ID Number",
                        icon: Icons.badge_outlined,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_isUploading) _buildLoadingOverlay(),
          if (_isSuccess) _buildSuccessOverlay(),
        ],
      ),
    );
  }
}
