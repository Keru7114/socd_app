import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

class PersonalInfoPage extends StatefulWidget {
  const PersonalInfoPage({super.key});

  @override
  State<PersonalInfoPage> createState() => _PersonalInfoPageState();
}

class _PersonalInfoPageState extends State<PersonalInfoPage> {
  final _formKey = GlobalKey<FormState>();

  bool hasExistingData = false;
  bool isEditing = false;
  bool isSaving = false;

  final TextEditingController _firstNameController = TextEditingController();
  final TextEditingController _middleNameController = TextEditingController();
  final TextEditingController _lastNameController = TextEditingController();
  final TextEditingController _birthdateController = TextEditingController();
  final TextEditingController _ageController = TextEditingController();
  final TextEditingController _contactController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();

  String? _selectedGender;
  String? cloudinaryUrl;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _middleNameController.dispose();
    _lastNameController.dispose();
    _birthdateController.dispose();
    _ageController.dispose();
    _contactController.dispose();
    _addressController.dispose();
    super.dispose();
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

      if (data['role'] == 'passenger') {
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
          cloudinaryUrl = data['userPhoto'];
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

    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(2000),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );

    if (picked != null) {
      _birthdateController.text = DateFormat('yyyy-MM-dd').format(picked);

      var age = DateTime.now().year - picked.year;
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

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    setState(() {
      isSaving = true;
    });

    final userData = {
      'firstName': _firstNameController.text.trim(),
      'middleName': _middleNameController.text.trim(),
      'lastName': _lastNameController.text.trim(),
      'gender': _selectedGender,
      'birthdate': _birthdateController.text.trim(),
      'age': int.tryParse(_ageController.text.trim()) ?? 0,
      'contactNumber': _contactController.text.trim(),
      'address': _addressController.text.trim(),
      'role': 'passenger',
    };

    if (hasExistingData) {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .update(userData);
    } else {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .set(userData, SetOptions(merge: true));
    }

    setState(() {
      hasExistingData = true;
      isEditing = false;
      isSaving = false;
    });

    _showSuccessDialog();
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
      barrierDismissible: false,
      builder: (context) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 76,
                  width: 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Color(0xFF122056), Color(0xFF2847B8)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF2847B8).withOpacity(0.25),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 42,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Saved!',
                  style: GoogleFonts.dmSans(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF122056),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Your personal information has been updated successfully.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.dmSans(
                    fontSize: 15,
                    color: const Color(0xFF6A7288),
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      elevation: 0,
                      backgroundColor: const Color(0xFF122056),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      'Continue',
                      style: GoogleFonts.dmSans(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _fullName() {
    final parts =
        [
          _firstNameController.text.trim(),
          _middleNameController.text.trim(),
          _lastNameController.text.trim(),
        ].where((part) => part.isNotEmpty).toList();

    if (parts.isEmpty) return 'Passenger Profile';
    return parts.join(' ');
  }

  String _initials() {
    final name = _fullName();
    final pieces =
        name
            .split(' ')
            .where((element) => element.trim().isNotEmpty)
            .take(2)
            .toList();

    if (pieces.isEmpty || name == 'Passenger Profile') return 'PI';
    return pieces.map((e) => e[0].toUpperCase()).join();
  }

  Widget _buildProfileHero() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0E163E), Color(0xFF1D2F7A), Color(0xFF2A5BD7)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1D2F7A).withOpacity(0.22),
            blurRadius: 24,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withOpacity(0.28),
                    width: 1.5,
                  ),
                ),
                child: CircleAvatar(
                  radius: 38,
                  backgroundColor: Colors.white.withOpacity(0.16),
                  backgroundImage:
                      cloudinaryUrl != null
                          ? NetworkImage(cloudinaryUrl!)
                          : null,
                  child:
                      cloudinaryUrl == null
                          ? Text(
                            _initials(),
                            style: GoogleFonts.dmSans(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 24,
                            ),
                          )
                          : null,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Personal Information',
                      style: GoogleFonts.dmSans(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isEditing
                          ? 'Update your details and keep your profile complete.'
                          : 'Review your account details in one clean place.',
                      style: GoogleFonts.dmSans(
                        color: Colors.white.withOpacity(0.82),
                        fontSize: 14,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.12),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Colors.white.withOpacity(0.14)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _buildStatItem(
                    label: 'Profile',
                    value: hasExistingData ? 'Complete' : 'New',
                  ),
                ),
                Expanded(
                  child: _buildStatItem(
                    label: 'Mode',
                    value: isEditing ? 'Editing' : 'View',
                  ),
                ),
                Expanded(
                  child: _buildStatItem(label: 'Role', value: 'Passenger'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem({required String label, required String value}) {
    return Column(
      children: [
        Text(
          value,
          style: GoogleFonts.dmSans(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: GoogleFonts.dmSans(
            color: Colors.white.withOpacity(0.74),
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildInfoStrip() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: isEditing ? const Color(0xFFE8F0FF) : const Color(0xFFF4F7FB),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isEditing ? const Color(0xFFC8D8FF) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        children: [
          Container(
            height: 38,
            width: 38,
            decoration: BoxDecoration(
              color:
                  isEditing ? const Color(0xFF2A5BD7) : const Color(0xFF122056),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              isEditing ? Icons.edit_outlined : Icons.verified_user_outlined,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              isEditing
                  ? 'Editing is enabled. Make your changes, then save when you are ready.'
                  : 'Your information is currently locked to avoid accidental changes.',
              style: GoogleFonts.dmSans(
                color: const Color(0xFF334155),
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: const Color(0xFFE7ECF3)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withOpacity(0.04),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                height: 46,
                width: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF0FF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: const Color(0xFF1F4ED8)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.dmSans(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: GoogleFonts.dmSans(
                        fontSize: 13,
                        color: const Color(0xFF64748B),
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ...children,
        ],
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool readOnly = false,
    int maxLines = 1,
    TextInputType? keyboardType,
    VoidCallback? onTap,
    String? Function(String?)? validator,
  }) {
    final enabled = isEditing && !readOnly;

    return TextFormField(
      controller: controller,
      readOnly: readOnly || !isEditing,
      maxLines: maxLines,
      keyboardType: keyboardType,
      onTap: onTap,
      style: GoogleFonts.dmSans(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: const Color(0xFF0F172A),
      ),
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.dmSans(
          color: const Color(0xFF64748B),
          fontWeight: FontWeight.w500,
        ),
        prefixIcon: Icon(icon, color: const Color(0xFF64748B), size: 20),
        filled: true,
        fillColor: enabled ? const Color(0xFFF8FAFC) : const Color(0xFFF1F5F9),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Color(0xFFDC2626)),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.4),
        ),
      ),
    );
  }

  Widget _buildGenderField() {
    return DropdownButtonFormField<String>(
      value: _selectedGender,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Gender',
        labelStyle: GoogleFonts.dmSans(
          color: const Color(0xFF64748B),
          fontWeight: FontWeight.w500,
        ),
        prefixIcon: const Icon(
          Icons.wc_outlined,
          color: Color(0xFF64748B),
          size: 20,
        ),
        filled: true,
        fillColor:
            isEditing ? const Color(0xFFF8FAFC) : const Color(0xFFF1F5F9),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.4),
        ),
      ),
      items:
          ['Male', 'Female', 'Other']
              .map(
                (gender) => DropdownMenuItem(
                  value: gender,
                  child: Text(
                    gender,
                    style: GoogleFonts.dmSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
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
      validator: (value) => value == null ? 'Select gender' : null,
    );
  }

  Widget _buildPrimaryButton() {
    final label =
        !hasExistingData
            ? 'Save Information'
            : isEditing
            ? 'Update Information'
            : 'Edit Profile';

    final icon =
        !hasExistingData
            ? Icons.save_outlined
            : isEditing
            ? Icons.check_circle_outline
            : Icons.edit_outlined;

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: isSaving ? null : _handleButtonAction,
        icon:
            isSaving
                ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: Colors.white,
                  ),
                )
                : Icon(icon, size: 20),
        label: Text(
          isSaving ? 'Saving...' : label,
          style: GoogleFonts.dmSans(fontWeight: FontWeight.w700, fontSize: 15),
        ),
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: const Color(0xFF122056),
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            elevation: 0,
            expandedHeight: 110,
            backgroundColor: const Color(0xFF122056),
            iconTheme: const IconThemeData(color: Colors.white),
            flexibleSpace: FlexibleSpaceBar(
              titlePadding: const EdgeInsetsDirectional.only(
                start: 56,
                bottom: 16,
              ),
              title: Text(
                'Personal Information',
                style: GoogleFonts.dmSans(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    _buildProfileHero(),
                    const SizedBox(height: 18),
                    _buildInfoStrip(),
                    const SizedBox(height: 18),
                    _buildSectionCard(
                      title: 'Basic Details',
                      subtitle:
                          'Your identity details used across the passenger profile.',
                      icon: Icons.badge_outlined,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _buildField(
                                controller: _firstNameController,
                                label: 'First Name',
                                icon: Icons.person_outline,
                                validator:
                                    (value) =>
                                        value == null || value.trim().isEmpty
                                            ? 'Enter first name'
                                            : null,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _buildField(
                                controller: _middleNameController,
                                label: 'Middle Name',
                                icon: Icons.person_outline,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: _buildField(
                                controller: _lastNameController,
                                label: 'Last Name',
                                icon: Icons.person_outline,
                                validator:
                                    (value) =>
                                        value == null || value.trim().isEmpty
                                            ? 'Enter last name'
                                            : null,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(child: _buildGenderField()),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _buildSectionCard(
                      title: 'Personal Details',
                      subtitle:
                          'Quick information to help keep your account updated.',
                      icon: Icons.calendar_today_outlined,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _buildField(
                                controller: _birthdateController,
                                label: 'Birthdate',
                                icon: Icons.cake_outlined,
                                readOnly: true,
                                onTap: isEditing ? _pickBirthDate : null,
                                validator:
                                    (value) =>
                                        value == null || value.trim().isEmpty
                                            ? 'Select birthdate'
                                            : null,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _buildField(
                                controller: _ageController,
                                label: 'Age',
                                icon: Icons.hourglass_bottom_outlined,
                                readOnly: true,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _buildSectionCard(
                      title: 'Contact Details',
                      subtitle:
                          'Make sure this information stays accurate for support and account recovery.',
                      icon: Icons.contact_phone_outlined,
                      children: [
                        _buildField(
                          controller: _contactController,
                          label: 'Contact Number',
                          icon: Icons.phone_outlined,
                          keyboardType: TextInputType.phone,
                          validator:
                              (value) =>
                                  value == null || value.trim().isEmpty
                                      ? 'Enter contact number'
                                      : null,
                        ),
                        const SizedBox(height: 14),
                        _buildField(
                          controller: _addressController,
                          label: 'Address',
                          icon: Icons.home_outlined,
                          maxLines: 3,
                          validator:
                              (value) =>
                                  value == null || value.trim().isEmpty
                                      ? 'Enter address'
                                      : null,
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    _buildPrimaryButton(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
