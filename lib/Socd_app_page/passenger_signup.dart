import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:socd_v1/Socd_app_page/email_verification.dart';
import 'package:socd_v1/Socd_app_page/policy_dialogs.dart';
import 'package:socd_v1/theme/app_theme.dart';

class PassengerCreateAccountPage extends StatefulWidget {
  const PassengerCreateAccountPage({super.key});

  @override
  State<PassengerCreateAccountPage> createState() =>
      _PassengerCreateAccountPageState();
}

class _PassengerCreateAccountPageState
    extends State<PassengerCreateAccountPage> {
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

  int _calculateAge(DateTime birthDate) {
    final today = DateTime.now();
    int age = today.year - birthDate.year;

    if (today.month < birthDate.month ||
        (today.month == birthDate.month && today.day < birthDate.day)) {
      age--;
    }
    return age;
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
    if (!_formKey.currentState!.validate()) return;

    if (passwordController.text != confirmPasswordController.text) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Passwords do not match")));
      return;
    }

    setState(() => _isLoading = true);

    try {
      UserCredential userCredential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(
            email: emailController.text.trim(),
            password: passwordController.text.trim(),
          );

      User user = userCredential.user!;

      // ✉ Send email verification
      await user.sendEmailVerification();

      // 💾 Save user info
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'uid': user.uid,
        'firstName': firstNameController.text.trim(),
        'middleName': middleNameController.text.trim(),
        'lastName': lastNameController.text.trim(),
        'birthdate': birthdateController.text.trim(),
        'gender': selectedGender,
        'age': int.tryParse(ageController.text.trim()) ?? 0,
        'address': addressController.text.trim(),
        'email': emailController.text.trim(),
        'contactNumber': contactnumberController.text.trim(),
        'role': 'passenger',
        'createdAt': FieldValue.serverTimestamp(),
      });

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const CheckEmailVerificationPage()),
      );
    } on FirebaseAuthException catch (e) {
      String message = e.message ?? "Registration failed";

      if (e.code == 'email-already-in-use') {
        message = "Email is already registered";
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.red),
      );
    } finally {
      setState(() => _isLoading = false);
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
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _showDataPrivacyDialog() {
    showPolicyDialog(context: context, config: dataPrivacyDialogConfig);
  }

  void _showTermsDialog() {
    showPolicyDialog(context: context, config: termsDialogConfig);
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
            top: 280,
            left: -90,
            child: Container(
              width: 210,
              height: 210,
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
                  constraints: const BoxConstraints(maxWidth: 940),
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
                                color: Colors.white.withOpacity(0.10),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(
                                    0xFF102A67,
                                  ).withOpacity(0.22),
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
                                      "Use your real name and up-to-date details for account verification.",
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
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                cursorColor: Colors.white,
                                                style: TextStyle(
                                                  color: Colors.white,
                                                ),
                                                controller: firstNameController,
                                                decoration: _inputDecoration(
                                                  "",
                                                ),
                                                validator: (value) {
                                                  if (value == null ||
                                                      value.trim().isEmpty) {
                                                    return "First name is required";
                                                  }
                                                  if (!RegExp(
                                                    r"^[a-zA-Z\s'-]{2,30}$",
                                                  ).hasMatch(value.trim())) {
                                                    return "Letters only (2–30 chars)";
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
                                                  color: Colors.white,
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                cursorColor: Colors.white,
                                                style: TextStyle(
                                                  color: Colors.white,
                                                ),
                                                controller:
                                                    middleNameController,
                                                decoration: _inputDecoration(
                                                  "",
                                                ),
                                                validator: (value) {
                                                  if (value != null &&
                                                      value.isNotEmpty) {
                                                    if (!RegExp(
                                                      r"^[a-zA-Z\s'-]{2,30}$",
                                                    ).hasMatch(value.trim())) {
                                                      return "Letters only (2–30 chars)";
                                                    }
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
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                cursorColor: Colors.white,
                                                style: TextStyle(
                                                  color: Colors.white,
                                                ),
                                                controller: lastNameController,
                                                decoration: _inputDecoration(
                                                  "",
                                                ),
                                                validator: (value) {
                                                  if (value == null ||
                                                      value.trim().isEmpty) {
                                                    return "Last name is required";
                                                  }
                                                  if (!RegExp(
                                                    r"^[a-zA-Z\s'-]{2,30}$",
                                                  ).hasMatch(value.trim())) {
                                                    return "Letters only (2–30 chars)";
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
                                                  color: Colors.white,
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                cursorColor: Colors.white,
                                                style: TextStyle(
                                                  color: Colors.white,
                                                ),
                                                controller: birthdateController,
                                                decoration: _inputDecoration(
                                                  "MM/DD/YYYY",
                                                ),
                                                keyboardType:
                                                    TextInputType.number,
                                                inputFormatters: [
                                                  FilteringTextInputFormatter
                                                      .digitsOnly,
                                                  LengthLimitingTextInputFormatter(
                                                    8,
                                                  ),
                                                  _DateInputFormatter(),
                                                ],
                                                onChanged: (value) {
                                                  if (value.length == 10) {
                                                    try {
                                                      final parts = value.split(
                                                        '/',
                                                      );
                                                      final month = int.parse(
                                                        parts[0],
                                                      );
                                                      final day = int.parse(
                                                        parts[1],
                                                      );
                                                      final year = int.parse(
                                                        parts[2],
                                                      );

                                                      final birthDate =
                                                          DateTime(
                                                            year,
                                                            month,
                                                            day,
                                                          );
                                                      final age = _calculateAge(
                                                        birthDate,
                                                      );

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
                                                    r'^(0[1-9]|1[0-2])/(0[1-9]|[12][0-9]|3[01])/\d{4}$',
                                                  ).hasMatch(value)) {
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
                                                  color: Colors.white,
                                                ),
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
                                                  color: Colors.white,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                cursorColor: Colors.white,
                                                controller: ageController,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                ),
                                                keyboardType:
                                                    TextInputType.number,
                                                decoration: _inputDecoration(
                                                  "Age",
                                                ).copyWith(
                                                  hintStyle: const TextStyle(
                                                    color: Colors.white60,
                                                  ),
                                                ),
                                                onChanged: (value) {
                                                  // Optional: update birthdate if user changes age manually
                                                  final age = int.tryParse(
                                                    value,
                                                  );
                                                  if (age != null &&
                                                      age >= 18) {
                                                    final today =
                                                        DateTime.now();
                                                    final birthYear =
                                                        today.year - age;
                                                    final birthDate = DateTime(
                                                      birthYear,
                                                      1,
                                                      1,
                                                    ); // approximate January 1 as birthdate
                                                    birthdateController.text =
                                                        "${birthDate.month.toString().padLeft(2, '0')}/${birthDate.day.toString().padLeft(2, '0')}/${birthDate.year}";
                                                  }
                                                },
                                                validator: (value) {
                                                  if (value == null ||
                                                      value.isEmpty) {
                                                    return "Age is required";
                                                  }
                                                  final age = int.tryParse(
                                                    value,
                                                  );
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
                                      "Make sure your email and phone number are active so we can reach you when needed.",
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
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    TextFormField(
                                      cursorColor: Colors.white,
                                      style: TextStyle(color: Colors.white),
                                      controller: emailController,
                                      decoration: _inputDecoration(
                                        "example@gmail.com",
                                      ),
                                      keyboardType: TextInputType.emailAddress,
                                      validator: (value) {
                                        if (value == null || value.isEmpty) {
                                          return "Email is required";
                                        }

                                        final emailRegex = RegExp(
                                          r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$',
                                        );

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
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    TextFormField(
                                      cursorColor: Colors.white,
                                      style: TextStyle(color: Colors.white),
                                      controller: addressController,
                                      decoration: _inputDecoration(
                                        "P-1, Mobod, Oroquieta City",
                                      ),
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
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    TextFormField(
                                      cursorColor: Colors.white,
                                      style: TextStyle(color: Colors.white),
                                      controller: contactnumberController,
                                      decoration: _inputDecoration(
                                        "09*********",
                                      ),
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
                                        if (!RegExp(
                                          r'^09\d{9}$',
                                        ).hasMatch(value.trim())) {
                                          return "Use 09xxxxxxxxx format";
                                        }
                                        return null;
                                      },
                                    ),
                                    const SizedBox(height: 16),
                                    const SizedBox(height: 6),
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
                                      "Create a strong password to protect your account and submitted reports.",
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
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                cursorColor: Colors.white,
                                                style: TextStyle(
                                                  color: Colors.white,
                                                ),
                                                controller: passwordController,
                                                obscureText: _obscurePassword,
                                                decoration: _inputDecoration(
                                                  "Password",
                                                ).copyWith(
                                                  suffixIcon: IconButton(
                                                    icon: Icon(
                                                      _obscurePassword
                                                          ? Icons.visibility_off
                                                          : Icons.visibility,
                                                    ),
                                                    color: Colors.white,
                                                    onPressed: () {
                                                      setState(() {
                                                        _obscurePassword =
                                                            !_obscurePassword;
                                                      });
                                                    },
                                                  ),
                                                ),
                                                validator: (value) {
                                                  if (value == null ||
                                                      value.isEmpty) {
                                                    return "Password is required";
                                                  }
                                                  if (value.length < 8) {
                                                    return "Minimum 8 characters";
                                                  }
                                                  if (!RegExp(
                                                    r'[A-Z]',
                                                  ).hasMatch(value)) {
                                                    return "At least 1 uppercase letter";
                                                  }
                                                  if (!RegExp(
                                                    r'[0-9]',
                                                  ).hasMatch(value)) {
                                                    return "At least 1 number";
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
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              TextFormField(
                                                cursorColor: Colors.white,
                                                style: TextStyle(
                                                  color: Colors.white,
                                                ),
                                                controller:
                                                    confirmPasswordController,
                                                obscureText:
                                                    _obscureConfirmPassword,
                                                decoration: _inputDecoration(
                                                  "Confirm Password",
                                                ).copyWith(
                                                  suffixIcon: IconButton(
                                                    color: Colors.white,
                                                    icon: Icon(
                                                      _obscureConfirmPassword
                                                          ? Icons.visibility_off
                                                          : Icons.visibility,
                                                    ),
                                                    onPressed:
                                                        () => setState(
                                                          () =>
                                                              _obscureConfirmPassword =
                                                                  !_obscureConfirmPassword,
                                                        ),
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
                                        horizontal: 14,
                                        vertical: 14,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withOpacity(0.08),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: Colors.white.withOpacity(0.10),
                                        ),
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
                                              color: Colors.white.withOpacity(
                                                0.70,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Padding(
                                              padding: const EdgeInsets.only(
                                                top: 12,
                                              ),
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
                                                          0xFF7DD3FC,
                                                        ),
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
                                                          0xFF7DD3FC,
                                                        ),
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
                                    const SizedBox(height: 30),
                                    SizedBox(
                                      height: 56,
                                      child: ElevatedButton(
                                        onPressed:
                                            (!_agreeToTerms || _isLoading)
                                                ? null
                                                : _createAccount,
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(
                                            0xFF38BDF8,
                                          ),
                                          disabledBackgroundColor: Colors.white
                                              .withOpacity(0.20),
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              18,
                                            ),
                                          ),
                                        ),
                                        child:
                                            _isLoading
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
                                                  "Create Passenger Account",
                                                  style: GoogleFonts.dmSans(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w800,
                                                    color: const Color(
                                                      0xFF08213E,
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
        colors: const [Color(0xFF08142F), Color(0xFF12377E), Color(0xFF0EA5E9)],
        radius: 32,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Passenger Sign Up",
            style: GoogleFonts.dmSans(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            "Create your passenger account with complete personal details so verification and support stay fast and secure.",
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
              _heroBadge(Icons.verified_user_outlined, "Email verification"),
              _heroBadge(Icons.shield_outlined, "Secure sign-up"),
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
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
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
