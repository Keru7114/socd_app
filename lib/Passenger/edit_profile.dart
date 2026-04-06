import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:page_transition/page_transition.dart';
import 'package:socd_v1/Passenger/personal_information.dart';
import 'package:socd_v1/theme/app_theme.dart';

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage>
    with TickerProviderStateMixin {
  File? _imageFile;
  User? currentUser;
  String cloudinaryUrl = '';
  bool _isUploading = false;
  bool _isSuccess = false;

  late AnimationController _rotationController;
  late AnimationController _successController;

  @override
  void initState() {
    super.initState();
    _rotationController =
        AnimationController(vsync: this, duration: const Duration(seconds: 2))
          ..repeat();
    _successController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _getCurrentUser();
  }

  @override
  void dispose() {
    _rotationController.dispose();
    _successController.dispose();
    super.dispose();
  }

  Future<void> _getCurrentUser() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      Fluttertoast.showToast(msg: 'No authenticated user found');
      return;
    }

    setState(() {
      currentUser = user;
    });

    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      final data = userDoc.data();
      if (data != null && mounted) {
        setState(() {
          cloudinaryUrl = (data['userPhoto'] ?? '').toString().trim();
        });
      }
    } catch (_) {
      Fluttertoast.showToast(msg: 'Error fetching profile');
    }
  }

  Future<String?> uploadImage(File imageFile) async {
    const cloudName = 'dzvvjmvry';
    const uploadPreset = 'socd_preset';

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null || currentUser.email == null) {
      Fluttertoast.showToast(msg: 'Unable to get user email.');
      return null;
    }

    final emailSafe = currentUser.email!.replaceAll(RegExp(r'[^\w]'), '_');
    final url =
        Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/image/upload');

    final request = http.MultipartRequest('POST', url)
      ..fields['upload_preset'] = uploadPreset
      ..fields['folder'] = 'profile/$emailSafe'
      ..files.add(await http.MultipartFile.fromPath('file', imageFile.path));

    try {
      final response = await request.send();
      final res = await http.Response.fromStream(response);

      if (response.statusCode == 200) {
        final data = json.decode(res.body);
        return data['secure_url'];
      } else {
        Fluttertoast.showToast(msg: 'Failed to upload image');
        return null;
      }
    } catch (_) {
      Fluttertoast.showToast(msg: 'Upload error');
      return null;
    }
  }

  Future<void> _pickImage() async {
    if (_isUploading) return;

    final pickedFile =
        await ImagePicker().pickImage(source: ImageSource.gallery);
    if (pickedFile == null) return;

    setState(() {
      _imageFile = File(pickedFile.path);
      _isUploading = true;
    });

    final imageUrl = await uploadImage(_imageFile!);

    if (imageUrl != null && currentUser != null) {
      final userDocRef = FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser!.uid);
      final userDoc = await userDocRef.get();

      if (userDoc.exists) {
        await userDocRef.update({
          'userPhoto': imageUrl,
          'photoUpdatedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } else {
        await userDocRef.set({
          'authUid': currentUser!.uid,
          'uid': currentUser!.uid,
          'email': currentUser!.email,
          'role': 'passenger',
          'userPhoto': imageUrl,
          'photoCreatedAt': FieldValue.serverTimestamp(),
          'photoUpdatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      setState(() {
        cloudinaryUrl = imageUrl;
        _isSuccess = true;
        _isUploading = false;
      });

      _successController.forward(from: 0);
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => _isSuccess = false);
      });
    } else {
      setState(() => _isUploading = false);
    }
  }

  Future<void> _refreshProfile() async {
    await Future.delayed(const Duration(milliseconds: 800));
    await _getCurrentUser();
  }

  Future<void> _showChangePasswordDialog() async {
    final currentPasswordController = TextEditingController();
    final newPasswordController = TextEditingController();
    final confirmPasswordController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final messenger = ScaffoldMessenger.of(context);

    bool obscureCurrent = true;
    bool obscureNew = true;
    bool obscureConfirm = true;
    bool isSaving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: !isSaving,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> submit() async {
              if (!formKey.currentState!.validate()) return;

              final user = FirebaseAuth.instance.currentUser;
              if (user == null || user.email == null) {
                Fluttertoast.showToast(msg: 'No authenticated user found');
                return;
              }

              setDialogState(() => isSaving = true);

              try {
                final credential = EmailAuthProvider.credential(
                  email: user.email!,
                  password: currentPasswordController.text.trim(),
                );

                await user.reauthenticateWithCredential(credential);
                await user.updatePassword(newPasswordController.text.trim());

                if (!mounted) return;
                Navigator.pop(dialogContext);
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('Password changed successfully.'),
                  ),
                );
              } on FirebaseAuthException catch (e) {
                String message = 'Unable to change password.';

                if (e.code == 'wrong-password' ||
                    e.code == 'invalid-credential') {
                  message = 'Current password is incorrect.';
                } else if (e.code == 'weak-password') {
                  message = 'New password is too weak.';
                } else if (e.code == 'requires-recent-login') {
                  message = 'Please sign in again, then try changing it.';
                }

                Fluttertoast.showToast(msg: message);
                if (mounted) {
                  setDialogState(() => isSaving = false);
                }
              } catch (_) {
                Fluttertoast.showToast(msg: 'Something went wrong.');
                if (mounted) {
                  setDialogState(() => isSaving = false);
                }
              }
            }

            InputDecoration buildDecoration({
              required String label,
              required IconData icon,
              required bool obscure,
              required VoidCallback toggle,
            }) {
              return InputDecoration(
                labelText: label,
                prefixIcon: Icon(icon),
                suffixIcon: IconButton(
                  onPressed: toggle,
                  icon: Icon(
                    obscure
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                ),
              );
            }

            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 24,
              ),
              child: AnimatedPadding(
                duration: const Duration(milliseconds: 180),
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(dialogContext).viewInsets.bottom,
                ),
                child: SingleChildScrollView(
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 420),
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF12377E).withOpacity(0.14),
                          blurRadius: 30,
                          offset: const Offset(0, 18),
                        ),
                      ],
                    ),
                    child: Form(
                      key: formKey,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE7F0FF),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: const Icon(
                              Icons.lock_outline_rounded,
                              color: AppTheme.blue,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Change Password',
                            style: GoogleFonts.dmSans(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Enter your current password and choose a new secure password.',
                            style: GoogleFonts.dmSans(
                              fontSize: 13,
                              height: 1.45,
                              color: AppTheme.muted,
                            ),
                          ),
                          const SizedBox(height: 18),
                          TextFormField(
                            controller: currentPasswordController,
                            obscureText: obscureCurrent,
                            decoration: buildDecoration(
                              label: 'Current Password',
                              icon: Icons.password_rounded,
                              obscure: obscureCurrent,
                              toggle: () => setDialogState(
                                () => obscureCurrent = !obscureCurrent,
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Enter your current password';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: newPasswordController,
                            obscureText: obscureNew,
                            decoration: buildDecoration(
                              label: 'New Password',
                              icon: Icons.lock_reset_rounded,
                              obscure: obscureNew,
                              toggle: () => setDialogState(
                                () => obscureNew = !obscureNew,
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Enter a new password';
                              }
                              if (value.trim().length < 6) {
                                return 'Password must be at least 6 characters';
                              }
                              if (value.trim() ==
                                  currentPasswordController.text.trim()) {
                                return 'New password must be different';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: confirmPasswordController,
                            obscureText: obscureConfirm,
                            decoration: buildDecoration(
                              label: 'Confirm Password',
                              icon: Icons.verified_user_outlined,
                              obscure: obscureConfirm,
                              toggle: () => setDialogState(
                                () => obscureConfirm = !obscureConfirm,
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Confirm your new password';
                              }
                              if (value.trim() !=
                                  newPasswordController.text.trim()) {
                                return 'Passwords do not match';
                              }
                              return null;
                            },
                            onFieldSubmitted: (_) => isSaving ? null : submit(),
                          ),
                          const SizedBox(height: 20),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: isSaving
                                      ? null
                                      : () => Navigator.pop(dialogContext),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size.fromHeight(54),
                                    side: const BorderSide(color: AppTheme.line),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                  ),
                                  child: Text(
                                    'Cancel',
                                    style: GoogleFonts.dmSans(
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.ink,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: isSaving ? null : submit,
                                  style: ElevatedButton.styleFrom(
                                    minimumSize: const Size.fromHeight(54),
                                    backgroundColor: AppTheme.blue,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                  ),
                                  child: isSaving
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : Text(
                                          'Update',
                                          style: GoogleFonts.dmSans(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    currentPasswordController.dispose();
    newPasswordController.dispose();
    confirmPasswordController.dispose();
  }

  Widget _buildActionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Color iconColor = AppTheme.blue,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppTheme.line),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: iconColor.withOpacity(0.10),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: iconColor),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.dmSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: GoogleFonts.dmSans(
                      fontSize: 13,
                      color: AppTheme.muted,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded, size: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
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
            style: GoogleFonts.dmSans(
              fontSize: 13,
              color: AppTheme.muted,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Scaffold(
          backgroundColor: AppTheme.surface,
          appBar: AppBar(
            backgroundColor: AppTheme.surface,
            title: Text(
              'Edit Profile',
              style: GoogleFonts.dmSans(
                fontWeight: FontWeight.w700,
                color: AppTheme.ink,
              ),
            ),
            centerTitle: true,
          ),
          body: RefreshIndicator(
            onRefresh: _refreshProfile,
            color: AppTheme.blue,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
                  decoration: AppTheme.glassPanel(
                    colors: const [
                      Color(0xFF0B1538),
                      Color(0xFF12377E),
                      Color(0xFF0EA5E9),
                    ],
                    radius: 30,
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.14),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.16),
                              ),
                            ),
                            child: Text(
                              'Account Settings',
                              style: GoogleFonts.dmSans(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          CircleAvatar(
                            radius: 54,
                            backgroundColor: Colors.white.withOpacity(0.16),
                            backgroundImage: _imageFile != null
                                ? FileImage(_imageFile!)
                                : (cloudinaryUrl.isNotEmpty
                                    ? NetworkImage(cloudinaryUrl)
                                    : null) as ImageProvider<Object>?,
                            child: _imageFile == null && cloudinaryUrl.isEmpty
                                ? Text(
                                    'PP',
                                    style: GoogleFonts.dmSans(
                                      color: Colors.white,
                                      fontSize: 28,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  )
                                : null,
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: _pickImage,
                            child: Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: const Icon(
                                Icons.camera_alt_outlined,
                                color: AppTheme.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Manage Your Profile',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.dmSans(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Update your photo, security details, and personal information in one place.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.dmSans(
                          color: Colors.white.withOpacity(0.84),
                          fontSize: 14,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                _buildSectionHeader(
                  'Account Access',
                  'Keep your email and password settings up to date.',
                ),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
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
                          Icons.alternate_email_rounded,
                          color: AppTheme.blue,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Email',
                              style: GoogleFonts.dmSans(
                                fontWeight: FontWeight.w700,
                                color: AppTheme.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              currentUser?.email ?? 'Loading...',
                              style: GoogleFonts.dmSans(
                                color: AppTheme.muted,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _buildActionCard(
                  icon: Icons.lock_outline_rounded,
                  title: 'Change Password',
                  subtitle: 'Update your password directly from this screen.',
                  onTap: _showChangePasswordDialog,
                ),
                const SizedBox(height: 22),
                _buildSectionHeader(
                  'Passenger Details',
                  'Review the profile details used across the app.',
                ),
                _buildActionCard(
                  icon: Icons.badge_outlined,
                  title: 'Personal Information',
                  subtitle: 'Review and update your passenger details.',
                  onTap: () {
                    Navigator.push(
                      context,
                      PageTransition(
                        type: PageTransitionType.rightToLeft,
                        child: const PersonalInfoPage(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        if (_isUploading) _buildLoadingOverlay(),
        if (_isSuccess) _buildSuccessOverlay(),
      ],
    );
  }

  Widget _buildLoadingOverlay() {
    return Container(
      color: Colors.black.withOpacity(0.4),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RotationTransition(
              turns: _rotationController,
              child: Container(
                width: 90,
                height: 90,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: SweepGradient(
                    colors: [
                      Color(0xFF1D1163),
                      Color(0xFF6A5AE0),
                      Color(0xFF1D1163),
                    ],
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Uploading photo...',
              style: GoogleFonts.lato(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.bold,
                decoration: TextDecoration.none,
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildSuccessOverlay() {
    return Container(
      color: Colors.black.withOpacity(0.5),
      child: Center(
        child: ScaleTransition(
          scale: CurvedAnimation(
            parent: _successController,
            curve: Curves.easeOutBack,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF1D1163),
                ),
                child: const Icon(Icons.check, color: Colors.white, size: 45),
              ),
              const SizedBox(height: 15),
              Text(
                'Photo updated successfully!',
                style: GoogleFonts.lato(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  decoration: TextDecoration.none,
                ),
              )
            ],
          ),
        ),
      ),
    );
  }
}
