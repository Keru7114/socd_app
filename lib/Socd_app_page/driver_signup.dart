import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:socd_v1/Socd_app_page/email_verification.dart';
import 'package:socd_v1/Socd_app_page/policy_dialogs.dart';
import 'package:socd_v1/shared/franchise_fields.dart';
import 'package:socd_v1/theme/app_theme.dart';

class DriverCreateAccountPage extends StatefulWidget {
  const DriverCreateAccountPage({super.key});

  @override
  State<DriverCreateAccountPage> createState() =>
      _DriverCreateAccountPageState();
}

class _DriverCreateAccountPageState extends State<DriverCreateAccountPage> {
  final _formKey = GlobalKey<FormState>();
  bool _agreeToTerms = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  late bool _isLoading = false;
  String? selectedGender;

  final TextEditingController firstNameController = TextEditingController();
  final TextEditingController middleNameController = TextEditingController();
  final TextEditingController lastNameController = TextEditingController();
  final TextEditingController birthdateController = TextEditingController();
  final TextEditingController emailController = TextEditingController();
  final TextEditingController contactnumberController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final TextEditingController confirmPasswordController =
      TextEditingController();
  final TextEditingController genderController = TextEditingController();
  final TextEditingController ageController = TextEditingController();
  final TextEditingController addressController = TextEditingController();
  final TextEditingController socdidnoController = TextEditingController();
  final TextEditingController makeTypeController = TextEditingController();
  final TextEditingController plateNumberController = TextEditingController();
  final TextEditingController licenseNumberController = TextEditingController();
  final TextEditingController licenseExpiryController = TextEditingController();
  final TextEditingController franchiseNumberController =
      TextEditingController();
  final TextEditingController franchiseExpiryController =
      TextEditingController();

  int _calculateAge(DateTime birthDate) {
    final today = DateTime.now();
    int age = today.year - birthDate.year;

    if (today.month < birthDate.month ||
        (today.month == birthDate.month && today.day < birthDate.day)) {
      age--;
    }

    return age;
  }

  @override
  void initState() {
    super.initState();

    licenseExpiryController.addListener(() => setState(() {}));
    franchiseExpiryController.addListener(() => setState(() {}));
  }

  bool _isDateExpired(String value) {
    try {
      if (value.isEmpty || value.length != 10) {
        return false;
      }
      final parts = value.split('/');
      final month = int.parse(parts[0]);
      final day = int.parse(parts[1]);
      final year = int.parse(parts[2]);

      final expiryDate = DateTime(year, month, day);
      final today = DateTime.now();
      final currentDate = DateTime(today.year, today.month, today.day);

      return expiryDate.isBefore(currentDate);
    } catch (e) {
      return true;
    }
  }

  bool get _isLicenseExpired => _isDateExpired(licenseExpiryController.text);

  bool get _isFranchiseExpired =>
      _isDateExpired(franchiseExpiryController.text);

  bool get _hasExpiredDocuments {
    if (licenseExpiryController.text.length != 10 ||
        franchiseExpiryController.text.length != 10) {
      return true; // disable gihapon ang button kung kulang pa
    }
    return _isLicenseExpired || _isFranchiseExpired;
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.dmSans(
        color: Colors.white.withOpacity(0.62),
        fontWeight: FontWeight.w500,
      ),
      labelStyle: GoogleFonts.dmSans(color: Colors.white.withOpacity(0.9)),
      errorStyle: GoogleFonts.dmSans(
        color: const Color(0xFFFFD2D8),
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
      ),
      filled: true,
      fillColor: Colors.white.withOpacity(0.09),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.16)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Colors.white, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Colors.red),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Colors.red, width: 2),
      ),
    );
  }

  Future<void> _createAccount() async {
    if (_hasExpiredDocuments) {
      _showExpiredDialog();
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    if (passwordController.text != confirmPasswordController.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Passwords do not match")),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: emailController.text.trim(),
        password: passwordController.text.trim(),
      );

      final user = cred.user!;
      await user.sendEmailVerification();

      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'uid': user.uid,
        'firstName': firstNameController.text.trim(),
        'middleName': middleNameController.text.trim(),
        'lastName': lastNameController.text.trim(),
        'birthdate': birthdateController.text.trim(),
        'gender': selectedGender,
        'age': int.tryParse(ageController.text) ?? 0,
        'address': addressController.text.trim(),
        'email': emailController.text.trim(),
        'contactNumber': contactnumberController.text.trim(),
        'makeType': makeTypeController.text.trim(),
        'plateNumber': plateNumberController.text.trim(),
        'licenseNumber': licenseNumberController.text.trim(),
        'licenseExpiry': licenseExpiryController.text.trim(),
        ...franchiseNumberFields(franchiseNumberController.text.trim()),
        ...franchiseExpiryFields(franchiseExpiryController.text.trim()),
        'socdIDNumber': socdidnoController.text.trim(),
        'role': 'driver',
        'createdAt': FieldValue.serverTimestamp(),
      });

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const CheckEmailVerificationPage()),
      );
    } on FirebaseAuthException catch (e) {
      final msg = e.code == 'email-already-in-use'
          ? "Email is already registered"
          : e.message ?? "Registration failed";

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    for (final c in [
      firstNameController,
      middleNameController,
      lastNameController,
      birthdateController,
      emailController,
      contactnumberController,
      passwordController,
      confirmPasswordController,
      genderController,
      ageController,
      addressController,
      socdidnoController,
      makeTypeController,
      plateNumberController,
      licenseNumberController,
      licenseExpiryController,
      franchiseNumberController,
      franchiseExpiryController,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _showExpiredDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Document Expired"),
        content: const Text(
            "Your license or franchise permit has expired. Please renew before registering."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("OK"),
          ),
        ],
      ),
    );
  }

  void _showDataPrivacyDialog() {
    showPolicyDialog(
      context: context,
      config: dataPrivacyDialogConfig,
    );
  }

  void _showTermsDialog() {
    showPolicyDialog(
      context: context,
      config: termsDialogConfig,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: Stack(
        children: [
          Positioned(
            top: -120,
            right: -70,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.cyan.withOpacity(0.10),
              ),
            ),
          ),
          Positioned(
            top: 300,
            left: -90,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.blue.withOpacity(0.08),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 980),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildSignupHero(),
                      const SizedBox(height: 18),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(bottom: 36),
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF0E1C45).withOpacity(0.92),
                              borderRadius: BorderRadius.circular(32),
                              border: Border.all(
                                  color: Colors.white.withOpacity(0.10)),
                              boxShadow: [
                                BoxShadow(
                                  color:
                                      const Color(0xFF102A67).withOpacity(0.22),
                                  blurRadius: 28,
                                  offset: const Offset(0, 18),
                                ),
                              ],
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(22),
                              child: Form(
                                key: _formKey,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      "Personal Information",
                                      style: GoogleFonts.dmSans(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      "Start with your personal identity details exactly as they appear on your documents.",
                                      style: GoogleFonts.dmSans(
                                        fontSize: 13,
                                        height: 1.45,
                                        color: Colors.white.withOpacity(0.74),
                                      ),
                                    ),
                                    const SizedBox(height: 24),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                "First Name",
                                                style: GoogleFonts.lora(
                                                    color: Colors.white,
                                                    fontSize: 15,
                                                    fontWeight:
                                                        FontWeight.bold),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                cursorColor: Colors.white,
                                                style: TextStyle(
                                                    color: Colors.white),
                                                controller: firstNameController,
                                                decoration:
                                                    _inputDecoration(""),
                                                validator: (value) {
                                                  if (value == null ||
                                                      value.trim().isEmpty) {
                                                    return "First name is required";
                                                  }
                                                  if (!RegExp(
                                                          r'^[a-zA-Z\s\-]+$')
                                                      .hasMatch(value)) {
                                                    return "Letters only";
                                                  }
                                                  return null;
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                "Middle Name",
                                                style: GoogleFonts.lora(
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.bold,
                                                    color: Colors.white),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                cursorColor: Colors.white,
                                                style: TextStyle(
                                                    color: Colors.white),
                                                controller:
                                                    middleNameController,
                                                decoration:
                                                    _inputDecoration(""),
                                                validator: (value) {
                                                  if (value == null ||
                                                      value.trim().isEmpty) {
                                                    return "Middle name is required";
                                                  }
                                                  if (!RegExp(
                                                          r'^[a-zA-Z\s\-]+$')
                                                      .hasMatch(value)) {
                                                    return "Letters only";
                                                  }
                                                  return null;
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),

                                    const SizedBox(height: 16),

                                    Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                "Last Name",
                                                style: GoogleFonts.lora(
                                                    color: Colors.white,
                                                    fontSize: 15,
                                                    fontWeight:
                                                        FontWeight.bold),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                cursorColor: Colors.white,
                                                style: TextStyle(
                                                    color: Colors.white),
                                                controller: lastNameController,
                                                decoration:
                                                    _inputDecoration(""),
                                                validator: (value) {
                                                  if (value == null ||
                                                      value.trim().isEmpty) {
                                                    return "Last name is required";
                                                  }
                                                  if (!RegExp(
                                                          r'^[a-zA-Z\s\-]+$')
                                                      .hasMatch(value)) {
                                                    return "Letters only";
                                                  }
                                                  return null;
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                "Birthdate",
                                                style: GoogleFonts.lora(
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.bold,
                                                    color: Colors.white),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                cursorColor: Colors.white,
                                                style: TextStyle(
                                                    color: Colors.white),
                                                controller: birthdateController,
                                                decoration: _inputDecoration(
                                                    "MM/DD/YYYY"),
                                                keyboardType:
                                                    TextInputType.number,
                                                inputFormatters: [
                                                  FilteringTextInputFormatter
                                                      .digitsOnly,
                                                  LengthLimitingTextInputFormatter(
                                                      8),
                                                  _DateInputFormatter(),
                                                ],
                                                onChanged: (value) {
                                                  if (value.length == 10) {
                                                    try {
                                                      final parts =
                                                          value.split('/');
                                                      final month =
                                                          int.parse(parts[0]);
                                                      final day =
                                                          int.parse(parts[1]);
                                                      final year =
                                                          int.parse(parts[2]);

                                                      final birthDate =
                                                          DateTime(
                                                              year, month, day);
                                                      final age = _calculateAge(
                                                          birthDate);

                                                      setState(() {
                                                        ageController.text =
                                                            age.toString();
                                                      });
                                                    } catch (e) {
                                                      ageController.clear();
                                                    }
                                                  } else {
                                                    ageController.clear();
                                                  }
                                                },
                                                validator: (value) {
                                                  if (value == null ||
                                                      value.isEmpty) {
                                                    return 'Please enter your birthdate';
                                                  }
                                                  if (!RegExp(
                                                          r'^(0[1-9]|1[0-2])/(0[1-9]|[12][0-9]|3[01])/\d{4}$')
                                                      .hasMatch(value)) {
                                                    return 'Enter valid date MM/DD/YYYY';
                                                  }
                                                  return null;
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 16),

                                    Row(
                                      children: [
                                        // Gender Field
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                "Gender",
                                                style: GoogleFonts.lora(
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.bold,
                                                    color: Colors.white),
                                              ),
                                              const SizedBox(height: 6),
                                              DropdownButtonFormField<String>(
                                                value: selectedGender,
                                                isExpanded: true,
                                                dropdownColor: const Color(
                                                  0xFF1D1163,
                                                ),
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                ),
                                                iconEnabledColor: Colors.white,
                                                decoration: _inputDecoration(
                                                  "",
                                                ).copyWith(
                                                  hintText:
                                                      null, // remove default hint
                                                ),
                                                hint: const Text(
                                                  "Select Gender",
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: Colors.white70,
                                                    fontSize: 14,
                                                  ),
                                                ),
                                                items: const [
                                                  DropdownMenuItem(
                                                    value: "Male",
                                                    child: Text(
                                                      "Male",
                                                      style: TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: "Female",
                                                    child: Text(
                                                      "Female",
                                                      style: TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: "LGBTQ",
                                                    child: Text(
                                                      "LGBTQ",
                                                      style: TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                                onChanged: (value) {
                                                  setState(() {
                                                    selectedGender = value;
                                                  });
                                                },
                                                validator: (value) {
                                                  if (value == null) {
                                                    return "Please select a gender";
                                                  }
                                                  return null;
                                                },
                                              ),
                                            ],
                                          ),
                                        ),

                                        const SizedBox(width: 16),

                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                "Age",
                                                style: GoogleFonts.lora(
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.bold,
                                                    color: Colors.white),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                cursorColor: Colors.white,
                                                controller: ageController,
                                                style: const TextStyle(
                                                    color: Colors.white),
                                                keyboardType:
                                                    TextInputType.number,
                                                decoration:
                                                    _inputDecoration("Age")
                                                        .copyWith(
                                                  hintStyle: const TextStyle(
                                                      color: Colors.white60),
                                                ),
                                                onChanged: (value) {
                                                  // Optional: update birthdate if user changes age manually
                                                  final age =
                                                      int.tryParse(value);
                                                  if (age != null &&
                                                      age >= 18) {
                                                    final today =
                                                        DateTime.now();
                                                    final birthYear =
                                                        today.year - age;
                                                    final birthDate = DateTime(
                                                        birthYear,
                                                        1,
                                                        1); // approximate January 1 as birthdate
                                                    birthdateController.text =
                                                        "${birthDate.month.toString().padLeft(2, '0')}/${birthDate.day.toString().padLeft(2, '0')}/${birthDate.year}";
                                                  }
                                                },
                                                validator: (value) {
                                                  if (value == null ||
                                                      value.isEmpty) {
                                                    return "Age is required";
                                                  }
                                                  final age =
                                                      int.tryParse(value);
                                                  if (age == null || age < 18) {
                                                    return "Must be 18+ years old";
                                                  }
                                                  return null;
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),

                                    const SizedBox(height: 16),
                                    const SizedBox(height: 6),
                                    Text(
                                      "Contact Details",
                                      style: GoogleFonts.dmSans(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      "Use active contact information so account verification and support updates can reach you.",
                                      style: GoogleFonts.dmSans(
                                        fontSize: 12.5,
                                        height: 1.45,
                                        color: Colors.white.withOpacity(0.72),
                                      ),
                                    ),
                                    const SizedBox(height: 18),

                                    Text(
                                      "Email",
                                      style: GoogleFonts.lora(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white),
                                    ),
                                    const SizedBox(height: 6),
                                    TextFormField(
                                      cursorColor: Colors.white,
                                      style: TextStyle(color: Colors.white),
                                      controller: emailController,
                                      decoration:
                                          _inputDecoration("example@gmail.com"),
                                      keyboardType: TextInputType.emailAddress,
                                      validator: (value) {
                                        if (value == null || value.isEmpty) {
                                          return "Email is required";
                                        }

                                        final emailRegex = RegExp(
                                            r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');

                                        if (!emailRegex.hasMatch(value)) {
                                          return "Enter a valid email address";
                                        }

                                        return null;
                                      },
                                    ),
                                    const SizedBox(height: 16),

                                    Text(
                                      "Address",
                                      style: GoogleFonts.lora(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white),
                                    ),
                                    const SizedBox(height: 6),
                                    TextFormField(
                                      cursorColor: Colors.white,
                                      style: TextStyle(color: Colors.white),
                                      controller: addressController,
                                      decoration: _inputDecoration(
                                          "P-1, Mobod, Oroquieta City"),
                                      validator: (value) {
                                        if (value == null || value.isEmpty) {
                                          return "Address is required";
                                        }
                                        return null;
                                      },
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      "Contact Number",
                                      style: GoogleFonts.lora(
                                          color: Colors.white,
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(height: 6),
                                    TextFormField(
                                      cursorColor: Colors.white,
                                      style: TextStyle(color: Colors.white),
                                      controller: contactnumberController,
                                      decoration:
                                          _inputDecoration("09*********"),
                                      keyboardType: TextInputType.phone,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.digitsOnly,
                                        LengthLimitingTextInputFormatter(11),
                                      ],
                                      validator: (value) {
                                        if (value == null ||
                                            value.trim().isEmpty) {
                                          return "Contact number is required";
                                        }
                                        if (!RegExp(r'^09\d{9}$')
                                            .hasMatch(value.trim())) {
                                          return "Use 09xxxxxxxxx format";
                                        }
                                        return null;
                                      },
                                    ),

                                    const SizedBox(height: 16),
                                    Text(
                                      "Driver & Vehicle Records",
                                      style: GoogleFonts.dmSans(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      "Provide your SOCD, vehicle, license, and franchise details so your profile can be properly reviewed.",
                                      style: GoogleFonts.dmSans(
                                        fontSize: 12.5,
                                        height: 1.45,
                                        color: Colors.white.withOpacity(0.72),
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    Text(
                                      "SOCD ID No.",
                                      style: GoogleFonts.lora(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white),
                                    ),
                                    const SizedBox(height: 6),
                                    TextFormField(
                                      controller: socdidnoController,
                                      style: const TextStyle(
                                          color: Colors.black,
                                          fontWeight:
                                              FontWeight.bold), // text color
                                      cursorColor: Colors.black,
                                      keyboardType: TextInputType.text,
                                      decoration: InputDecoration(
                                        hintText: "",
                                        hintStyle: const TextStyle(
                                          color:
                                              Colors.white, // hint text white
                                        ),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                          vertical: 12,
                                          horizontal: 12,
                                        ),

                                        // BORDER STYLING
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          borderSide: const BorderSide(
                                            color: Colors
                                                .white, // normal border color
                                            width: 1,
                                          ),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          borderSide: const BorderSide(
                                            color:
                                                Colors.white, // focused border
                                            width: 2,
                                          ),
                                        ),
                                        errorBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          borderSide: const BorderSide(
                                            color: Colors.red, // error border
                                            width: 1,
                                          ),
                                        ),
                                        focusedErrorBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          borderSide: const BorderSide(
                                            color: Colors
                                                .red, // error border when focused
                                            width: 2,
                                          ),
                                        ),
                                      ),
                                      validator: (value) {
                                        if (value == null || value.isEmpty) {
                                          return "SOCD ID No. is required";
                                        }
                                        return null;
                                      },
                                    ),

                                    const SizedBox(height: 16),

                                    Row(
                                      children: [
                                        // Make Type
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                "Make Type",
                                                style: GoogleFonts.lora(
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.bold,
                                                    color: Colors.white),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                controller: makeTypeController,
                                                style: const TextStyle(
                                                    color: Colors.black,
                                                    fontWeight: FontWeight
                                                        .bold), // text color
                                                cursorColor: Colors.black,
                                                decoration: InputDecoration(
                                                  hintText: "Honda",
                                                  hintStyle: TextStyle(
                                                    color: Colors.white.withOpacity(
                                                        0.6), // faded white hint
                                                  ),
                                                  contentPadding:
                                                      const EdgeInsets
                                                          .symmetric(
                                                    vertical: 12,
                                                    horizontal: 12,
                                                  ),

                                                  // OUTLINE BORDERS
                                                  enabledBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Colors
                                                          .white, // normal border color
                                                      width: 1,
                                                    ),
                                                  ),
                                                  focusedBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Colors
                                                          .white, // border color when focused
                                                      width: 2,
                                                    ),
                                                  ),
                                                  errorBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Colors
                                                          .red, // error border
                                                      width: 1,
                                                    ),
                                                  ),
                                                  focusedErrorBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Colors
                                                          .red, // error border when focused
                                                      width: 2,
                                                    ),
                                                  ),
                                                ),
                                                validator: (value) {
                                                  if (value == null ||
                                                      value.isEmpty) {
                                                    return "Make Type is required";
                                                  }
                                                  return null;
                                                },
                                              ),
                                            ],
                                          ),
                                        ),

                                        const SizedBox(width: 16),

                                        // Plate Number
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                "Plate Number",
                                                style: GoogleFonts.lora(
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.bold,
                                                    color: Colors.white),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                controller:
                                                    plateNumberController,
                                                style: const TextStyle(
                                                    color: Colors.black,
                                                    fontWeight: FontWeight
                                                        .bold), // text color
                                                cursorColor: Colors.black,
                                                decoration: InputDecoration(
                                                  hintText: "ABC1234",
                                                  hintStyle: TextStyle(
                                                    color: Colors.white.withOpacity(
                                                        0.6), // faded white hint
                                                  ),
                                                  contentPadding:
                                                      const EdgeInsets
                                                          .symmetric(
                                                    vertical: 12,
                                                    horizontal: 12,
                                                  ),

                                                  // BORDER STYLING
                                                  enabledBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Colors
                                                          .white, // normal border
                                                      width: 1,
                                                    ),
                                                  ),
                                                  focusedBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Colors
                                                          .white, // focused border
                                                      width: 2,
                                                    ),
                                                  ),
                                                  errorBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Colors
                                                          .red, // error border
                                                      width: 1,
                                                    ),
                                                  ),
                                                  focusedErrorBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Colors
                                                          .red, // error border when focused
                                                      width: 2,
                                                    ),
                                                  ),
                                                ),
                                                validator: (value) {
                                                  if (value == null ||
                                                      value.isEmpty) {
                                                    return "Plate Number is required";
                                                  }
                                                  return null;
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),

                                    /// LICENSE NUMBER
                                    const SizedBox(height: 16),

                                    /// ROW 1 → LICENSE NUMBER + LICENSE EXPIRATION
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                "License Number",
                                                style: GoogleFonts.lora(
                                                  color: Colors.white,
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                controller:
                                                    licenseNumberController,
                                                style: const TextStyle(
                                                    color: Colors.black,
                                                    fontWeight: FontWeight
                                                        .bold), // text color
                                                cursorColor: Colors.black,
                                                decoration: InputDecoration(
                                                  hintText: "K0000000000",
                                                  hintStyle: TextStyle(
                                                    color: Colors.white.withOpacity(
                                                        0.6), // faded white hint
                                                  ),
                                                  contentPadding:
                                                      const EdgeInsets
                                                          .symmetric(
                                                    vertical: 12,
                                                    horizontal: 12,
                                                  ),

                                                  // BORDERS
                                                  enabledBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Colors
                                                          .white, // normal border color
                                                      width: 1,
                                                    ),
                                                  ),
                                                  focusedBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Colors
                                                          .white, // border color when focused
                                                      width: 2,
                                                    ),
                                                  ),
                                                  errorBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Colors
                                                          .red, // error border
                                                      width: 1,
                                                    ),
                                                  ),
                                                  focusedErrorBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Colors
                                                          .red, // error border when focused
                                                      width: 2,
                                                    ),
                                                  ),
                                                ),
                                                validator: (value) {
                                                  if (value == null ||
                                                      value.isEmpty) {
                                                    return "License number is required";
                                                  }
                                                  return null;
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                "License Expiration Date",
                                                style: GoogleFonts.lora(
                                                  color: Colors.white,
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                controller:
                                                    licenseExpiryController,
                                                decoration: _inputDecoration(
                                                        "MM/DD/YYYY")
                                                    .copyWith(
                                                  errorText: _isLicenseExpired &&
                                                          licenseExpiryController
                                                                  .text
                                                                  .length ==
                                                              10
                                                      ? "License expired"
                                                      : null,

                                                  // Border colors
                                                  enabledBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide: BorderSide(
                                                      color: _isLicenseExpired &&
                                                              licenseExpiryController
                                                                      .text
                                                                      .length ==
                                                                  10
                                                          ? Colors.red
                                                          : Colors
                                                              .white, // <-- normal color (white for gradient background)
                                                      width: 1,
                                                    ),
                                                  ),
                                                  focusedBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide: BorderSide(
                                                      color: _isLicenseExpired &&
                                                              licenseExpiryController
                                                                      .text
                                                                      .length ==
                                                                  10
                                                          ? Colors.red
                                                          : Colors
                                                              .white, // <-- focused color
                                                      width: 2,
                                                    ),
                                                  ),
                                                  errorBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Colors.red,
                                                      width: 1,
                                                    ),
                                                  ),
                                                  focusedErrorBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Colors.red,
                                                      width: 2,
                                                    ),
                                                  ),
                                                ),
                                                keyboardType:
                                                    TextInputType.number,
                                                inputFormatters: [
                                                  FilteringTextInputFormatter
                                                      .digitsOnly,
                                                  LengthLimitingTextInputFormatter(
                                                      8),
                                                  _DateInputFormatter(),
                                                ],
                                                style: const TextStyle(
                                                    color: Colors.white),
                                                cursorColor: Colors.white,
                                                validator: (value) {
                                                  if (value == null ||
                                                      value.isEmpty) {
                                                    return "Expiration required";
                                                  }
                                                  return null;
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),

                                    const SizedBox(height: 16),

                                    /// ROW 2 → FRANCHISE NUMBER + FRANCHISE EXPIRATION
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                "Franchise Number",
                                                style: GoogleFonts.lora(
                                                  color: Colors.white,
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                cursorColor: Colors.black,
                                                style: const TextStyle(
                                                    color: Colors.black,
                                                    fontWeight: FontWeight
                                                        .bold), // text color
                                                controller:
                                                    franchiseNumberController,
                                                decoration: InputDecoration(
                                                  hintText: "O-123",
                                                  hintStyle: TextStyle(
                                                    color: Colors.white
                                                        .withOpacity(0.6),
                                                  ),

                                                  // OUTLINE BORDER COLOR
                                                  enabledBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Colors
                                                          .white, // <-- normal border color
                                                      width: 1,
                                                    ),
                                                  ),
                                                  focusedBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Colors
                                                          .white, // <-- border color when focused
                                                      width: 2,
                                                    ),
                                                  ),
                                                  errorBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Colors
                                                          .red, // <-- error border color
                                                      width: 1,
                                                    ),
                                                  ),
                                                  focusedErrorBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Colors.red,
                                                      width: 2,
                                                    ),
                                                  ),

                                                  contentPadding:
                                                      const EdgeInsets
                                                          .symmetric(
                                                    vertical: 12,
                                                    horizontal: 12,
                                                  ),
                                                ),
                                                validator: (value) {
                                                  if (value == null ||
                                                      value.isEmpty) {
                                                    return "Franchise number is required";
                                                  }
                                                  return null;
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                "Franchise Expiration Date",
                                                style: GoogleFonts.lora(
                                                  color: Colors.white,
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                cursorColor: Colors.white,
                                                style: TextStyle(
                                                    color: Colors.white),
                                                controller:
                                                    franchiseExpiryController, // ✅ CORRECT
                                                decoration: _inputDecoration(
                                                        "MM/DD/YYYY")
                                                    .copyWith(
                                                  errorText: _isFranchiseExpired &&
                                                          franchiseExpiryController
                                                                  .text
                                                                  .length ==
                                                              10
                                                      ? "Franchise expired"
                                                      : null,
                                                  enabledBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    borderSide: BorderSide(
                                                      color: _isFranchiseExpired &&
                                                              franchiseExpiryController
                                                                      .text
                                                                      .length ==
                                                                  10
                                                          ? Colors.red
                                                          : Colors.grey,
                                                    ),
                                                  ),
                                                ),
                                                keyboardType:
                                                    TextInputType.number,
                                                inputFormatters: [
                                                  FilteringTextInputFormatter
                                                      .digitsOnly,
                                                  LengthLimitingTextInputFormatter(
                                                      8),
                                                  _DateInputFormatter(),
                                                ],
                                                validator: (value) {
                                                  if (value == null ||
                                                      value.isEmpty) {
                                                    return "Expiration required";
                                                  }
                                                  return null;
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      "Security",
                                      style: GoogleFonts.dmSans(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      "Set a secure password before submitting your driver registration.",
                                      style: GoogleFonts.dmSans(
                                        fontSize: 12.5,
                                        height: 1.45,
                                        color: Colors.white.withOpacity(0.72),
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                "Password",
                                                style: GoogleFonts.lora(
                                                    color: Colors.white,
                                                    fontSize: 15,
                                                    fontWeight:
                                                        FontWeight.bold),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                cursorColor: Colors.white,
                                                style: TextStyle(
                                                    color: Colors.white),
                                                controller: passwordController,
                                                obscureText: _obscurePassword,
                                                decoration:
                                                    _inputDecoration("Password")
                                                        .copyWith(
                                                  suffixIcon: IconButton(
                                                    color: Colors.white,
                                                    icon: Icon(_obscurePassword
                                                        ? Icons.visibility_off
                                                        : Icons.visibility),
                                                    onPressed: () => setState(
                                                        () => _obscurePassword =
                                                            !_obscurePassword),
                                                  ),
                                                ),
                                                validator: (value) {
                                                  if (value == null ||
                                                      value.isEmpty) {
                                                    return "Password is required";
                                                  }
                                                  if (value.length < 8) {
                                                    return "Password must be at least 8 characters";
                                                  }
                                                  if (!RegExp(r'(?=.*[0-9])')
                                                      .hasMatch(value)) {
                                                    return "Must contain at least 1 number";
                                                  }
                                                  return null;
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                "Confirm password",
                                                style: GoogleFonts.lora(
                                                    color: Colors.white,
                                                    fontSize: 15,
                                                    fontWeight:
                                                        FontWeight.bold),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                cursorColor: Colors.white,
                                                style: TextStyle(
                                                    color: Colors.white),
                                                controller:
                                                    confirmPasswordController,
                                                obscureText:
                                                    _obscureConfirmPassword,
                                                decoration: _inputDecoration(
                                                        "Confirm Password")
                                                    .copyWith(
                                                  suffixIcon: IconButton(
                                                    color: Colors.white,
                                                    icon: Icon(
                                                        _obscureConfirmPassword
                                                            ? Icons
                                                                .visibility_off
                                                            : Icons.visibility),
                                                    onPressed: () => setState(() =>
                                                        _obscureConfirmPassword =
                                                            !_obscureConfirmPassword),
                                                  ),
                                                ),
                                                validator: (value) {
                                                  if (value == null ||
                                                      value.isEmpty) {
                                                    return "Confirm your password";
                                                  }
                                                  if (value !=
                                                      passwordController.text) {
                                                    return "Passwords do not match";
                                                  }
                                                  return null;
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 30),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14, vertical: 14),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withOpacity(0.08),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                            color:
                                                Colors.white.withOpacity(0.10)),
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Checkbox(
                                            value: _agreeToTerms,
                                            onChanged: (value) {
                                              setState(() {
                                                _agreeToTerms = value ?? false;
                                              });
                                            },
                                            activeColor: Colors.white,
                                            checkColor: const Color(0xFF12377E),
                                            side: BorderSide(
                                                color: Colors.white
                                                    .withOpacity(0.70)),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Padding(
                                              padding: const EdgeInsets.only(
                                                  top: 12),
                                              child: RichText(
                                                text: TextSpan(
                                                  children: [
                                                    TextSpan(
                                                      text: 'I agree to the ',
                                                      style: GoogleFonts.dmSans(
                                                        color: Colors.white,
                                                        fontSize: 12.5,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                    TextSpan(
                                                      text: 'Data Privacy',
                                                      style: GoogleFonts.dmSans(
                                                        color: const Color(
                                                            0xFF7DD3FC),
                                                        fontSize: 12.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                      recognizer:
                                                          TapGestureRecognizer()
                                                            ..onTap =
                                                                _showDataPrivacyDialog,
                                                    ),
                                                    TextSpan(
                                                      text: ' and ',
                                                      style: GoogleFonts.dmSans(
                                                        color: Colors.white,
                                                        fontSize: 12.5,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                    TextSpan(
                                                      text:
                                                          'Terms and Conditions',
                                                      style: GoogleFonts.dmSans(
                                                        color: const Color(
                                                            0xFF7DD3FC),
                                                        fontSize: 12.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                      recognizer:
                                                          TapGestureRecognizer()
                                                            ..onTap =
                                                                _showTermsDialog,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    if (_agreeToTerms && _hasExpiredDocuments)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 14, vertical: 12),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF7F1D1D)
                                              .withOpacity(0.26),
                                          borderRadius:
                                              BorderRadius.circular(18),
                                          border: Border.all(
                                              color: const Color(0xFFFCA5A5)),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(
                                                Icons.warning_amber_rounded,
                                                color: Color(0xFFFCA5A5)),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                "Check your license or franchise permit expiration date before submitting.",
                                                style: GoogleFonts.dmSans(
                                                  color: Colors.white,
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    if (_agreeToTerms && _hasExpiredDocuments)
                                      const SizedBox(height: 16),
                                    SizedBox(
                                      height: 56,
                                      child: ElevatedButton(
                                        onPressed: (!_agreeToTerms ||
                                                _isLoading ||
                                                _hasExpiredDocuments)
                                            ? null
                                            : () {
                                                if (!_formKey.currentState!
                                                    .validate()) {
                                                  return;
                                                }
                                                _createAccount();
                                              },
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor:
                                              const Color(0xFF38BDF8),
                                          disabledBackgroundColor:
                                              Colors.white.withOpacity(0.20),
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(18),
                                          ),
                                        ),
                                        child: _isLoading
                                            ? const SizedBox(
                                                width: 22,
                                                height: 22,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: Colors.white,
                                                ),
                                              )
                                            : Text(
                                                "Create Driver Account",
                                                style: GoogleFonts.dmSans(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w800,
                                                  color:
                                                      const Color(0xFF08213E),
                                                ),
                                              ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignupHero() {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 26),
      decoration: AppTheme.glassPanel(
        colors: const [
          Color(0xFF0B1538),
          Color(0xFF12377E),
          Color(0xFF0EA5E9),
        ],
        radius: 32,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Driver Sign Up",
            style: GoogleFonts.dmSans(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            "Register your driver profile, vehicle details, and validity dates in one secure onboarding flow.",
            style: GoogleFonts.dmSans(
              fontSize: 14,
              height: 1.5,
              color: Colors.white.withOpacity(0.84),
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _heroBadge(Icons.badge_outlined, "Driver Information"),
              _heroBadge(Icons.directions_car_outlined, "Details"),
              _heroBadge(Icons.verified_outlined, "Document validation"),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroBadge(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 16),
          const SizedBox(width: 8),
          Text(
            label,
            style: GoogleFonts.dmSans(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _DateInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    String digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    String formatted = '';

    for (int i = 0; i < digits.length; i++) {
      if (i == 2 || i == 4) {
        formatted += '/';
      }
      formatted += digits[i];
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
