import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:socd_v1/Socd_app_page/driver_signup.dart';
import 'package:socd_v1/Socd_app_page/passenger_signup.dart';
import 'package:socd_v1/theme/app_theme.dart';

class UserRolePage extends StatefulWidget {
  const UserRolePage({super.key});

  @override
  State<UserRolePage> createState() => _UserRolePageState();
}

class _UserRolePageState extends State<UserRolePage> {
  String? selectedRole;

  final List<Map<String, dynamic>> roles = const [
    {
      'label': 'Passenger',
      'icon': Icons.person_outline_rounded,
      'title': 'Report, scan, and stay updated',
    },
    {
      'label': 'Driver',
      'icon': Icons.directions_car_outlined,
      'title': 'Manage profile, announcement, and ratings',
    },
  ];

  void _continue() {
    if (selectedRole == 'Passenger') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => const PassengerCreateAccountPage(),
        ),
      );
    } else if (selectedRole == 'Driver') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => const DriverCreateAccountPage(),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: Stack(
        children: [
          Positioned(
            top: -90,
            right: -60,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.cyan.withOpacity(0.10),
              ),
            ),
          ),
          Positioned(
            top: 220,
            left: -70,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.blue.withOpacity(0.08),
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 26),
                    decoration: AppTheme.glassPanel(),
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
                          ),
                          child: Text(
                            'Create Account',
                            style: GoogleFonts.dmSans(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Choose your role.',
                          style: GoogleFonts.dmSans(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                            height: 1.05,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Pick the role that matches how you will use the app so we can tailor the experience from the start.',
                          style: GoogleFonts.dmSans(
                            color: Colors.white.withOpacity(0.84),
                            fontSize: 14.5,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  ...roles.map((role) {
                    final isSelected = selectedRole == role['label'];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(28),
                        onTap: () {
                          setState(() {
                            selectedRole = role['label'] as String;
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(
                              color: isSelected ? AppTheme.blue : AppTheme.line,
                              width: isSelected ? 1.6 : 1,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.05),
                                blurRadius: 18,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 58,
                                height: 58,
                                decoration: BoxDecoration(
                                  color:
                                      isSelected
                                          ? const Color(0xFFE7F0FF)
                                          : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Icon(
                                  role['icon'] as IconData,
                                  color:
                                      isSelected ? AppTheme.blue : AppTheme.ink,
                                  size: 28,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      role['label'] as String,
                                      style: GoogleFonts.dmSans(
                                        fontSize: 19,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      role['title'] as String,
                                      style: GoogleFonts.dmSans(
                                        fontSize: 13.5,
                                        color: AppTheme.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                isSelected
                                    ? Icons.check_circle_rounded
                                    : Icons.circle_outlined,
                                color:
                                    isSelected
                                        ? AppTheme.blue
                                        : const Color(0xFF94A3B8),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: selectedRole == null ? null : _continue,
                      child: Text(
                        selectedRole == null
                            ? 'Select a Role'
                            : 'Continue as $selectedRole',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
