import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:socd_v1/theme/app_theme.dart';

class PolicyDialogSection {
  final String title;
  final String body;

  const PolicyDialogSection({
    required this.title,
    required this.body,
  });
}

class PolicyDialogConfig {
  final String title;
  final String badge;
  final String subtitle;
  final String effectiveDate;
  final String intro;
  final String footer;
  final IconData icon;
  final List<Color> gradientColors;
  final List<PolicyDialogSection> sections;

  const PolicyDialogConfig({
    required this.title,
    required this.badge,
    required this.subtitle,
    required this.effectiveDate,
    required this.intro,
    required this.footer,
    required this.icon,
    required this.gradientColors,
    required this.sections,
  });
}

const PolicyDialogConfig dataPrivacyDialogConfig = PolicyDialogConfig(
  title: 'Data Privacy Policy',
  badge: 'Privacy',
  subtitle: 'How Safe Trike collects, uses, protects, and retains account data.',
  effectiveDate: 'Effective Date: [Insert Date]',
  intro:
      'Safe Trike values your privacy and is committed to protecting the personal information of its users, including passengers, drivers, and administrators. By using the app, you consent to the collection, use, and storage of your data as described below.',
  footer: 'Review this policy carefully before continuing your registration.',
  icon: Icons.privacy_tip_outlined,
  gradientColors: [
    Color(0xFF08142F),
    Color(0xFF12377E),
    Color(0xFF0EA5E9),
  ],
  sections: [
    PolicyDialogSection(
      title: '1. Information We Collect',
      body:
          '- Personal Information: Full name, contact number, email, profile picture\n- Transport Information: reports, complaints, driver details, trip records submitted voluntarily\n- Communications: Messages or reports submitted through the app\nNote: No real-time location tracking is performed.',
    ),
    PolicyDialogSection(
      title: '2. How We Use Your Information',
      body:
          '- Facilitate communication between passengers and the SOCD office\n- Manage reports, complaints, and announcements\n- Verify user identity for accountability and safety\n- Improve the quality, reliability, and security of the app',
    ),
    PolicyDialogSection(
      title: '3. Sharing and Disclosure',
      body:
          'We do not sell or share your personal information to third parties. Your data may be accessed by:\n- SOCD office administrators for official transport management purposes\n- Authorized app personnel for maintenance, support, or legal compliance',
    ),
    PolicyDialogSection(
      title: '4. Data Security',
      body:
          'We implement reasonable administrative, technical, and physical safeguards to protect your personal data from unauthorized access, disclosure, or alteration.',
    ),
    PolicyDialogSection(
      title: '5. User Responsibilities',
      body:
          '- Provide accurate and truthful information\n- Respect privacy of other users\n- Avoid submitting false reports or malicious content',
    ),
    PolicyDialogSection(
      title: '6. Data Retention',
      body:
          'Your data will be stored only as long as necessary for operational purposes and legal compliance.',
    ),
    PolicyDialogSection(
      title: '7. Contact Information',
      body:
          'For questions about this Data Privacy Policy, contact: [SOCD / App Administrator Contact Info]',
    ),
  ],
);

const PolicyDialogConfig termsDialogConfig = PolicyDialogConfig(
  title: 'Terms and Conditions',
  badge: 'Terms',
  subtitle: 'The responsibilities, limitations, and rules for using Safe Trike.',
  effectiveDate: 'Effective Date: [Insert Date]',
  intro: 'By using Safe Trike, you agree to the following terms:',
  footer: 'Continue only if you understand and agree with these terms.',
  icon: Icons.article_outlined,
  gradientColors: [
    Color(0xFF102A43),
    Color(0xFF1D4ED8),
    Color(0xFF38BDF8),
  ],
  sections: [
    PolicyDialogSection(
      title: '1. Acceptance of Terms',
      body:
          'Use of this app signifies acceptance of these Terms and Conditions. Continued use constitutes agreement to any updates.',
    ),
    PolicyDialogSection(
      title: '2. User Eligibility',
      body:
          '- Users must be 18 years old or above\n- Users must provide accurate personal and transport information',
    ),
    PolicyDialogSection(
      title: '3. User Conduct',
      body:
          'Users agree not to:\n- Submit false, misleading, or malicious reports\n- Harass, threaten, or harm other users\n- Attempt unauthorized access to the app or system',
    ),
    PolicyDialogSection(
      title: '4. App Usage',
      body:
          '(SR) Safe Route is intended for communication, report submissions, and announcements.',
    ),
    PolicyDialogSection(
      title: '5. Intellectual Property',
      body:
          'All content, logos, and design elements of the app are property of Safe Trike. Users may not copy or distribute without authorization.',
    ),
    PolicyDialogSection(
      title: '6. Limitation of Liability',
      body:
          'The app and administrators are not liable for inaccurate information submitted by users, delays in report processing or announcements, or any damages arising from app use.',
    ),
    PolicyDialogSection(
      title: '7. Modification of Terms',
      body:
          'Safe Trike reserves the right to update Terms and Conditions. Users will be notified within the app or via official announcements.',
    ),
    PolicyDialogSection(
      title: '8. Contact',
      body:
          'For inquiries regarding these Terms, contact: [SOCD / App Administrator]',
    ),
  ],
);

Future<void> showPolicyDialog({
  required BuildContext context,
  required PolicyDialogConfig config,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0xCC08142F),
    builder: (dialogContext) {
      final size = MediaQuery.sizeOf(dialogContext);
      final isWide = size.width >= 720;

      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.symmetric(
          horizontal: isWide ? 36 : 16,
          vertical: 20,
        ),
        child: Container(
          constraints: BoxConstraints(
            maxWidth: 760,
            maxHeight: size.height * 0.88,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: Colors.white.withOpacity(0.78)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0F172A).withOpacity(0.22),
                blurRadius: 34,
                offset: const Offset(0, 18),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(30),
            child: Material(
              color: const Color(0xFFF8FAFC),
              child: Column(
                children: [
                  _PolicyHeader(config: config),
                  Expanded(
                    child: SelectionArea(
                      child: Scrollbar(
                        thumbVisibility: isWide,
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _PolicyOverview(config: config),
                              const SizedBox(height: 16),
                              ...List.generate(config.sections.length, (index) {
                                final section = config.sections[index];
                                return Padding(
                                  padding: EdgeInsets.only(
                                    bottom:
                                        index == config.sections.length - 1
                                            ? 0
                                            : 12,
                                  ),
                                  child: _PolicySectionCard(
                                    index: index + 1,
                                    section: section,
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        top: BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            config.footer,
                            style: GoogleFonts.dmSans(
                              color: AppTheme.muted,
                              fontSize: 12.5,
                              height: 1.45,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        FilledButton.icon(
                          onPressed: () => Navigator.pop(dialogContext),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.ink,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 14,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: Text(
                            'Close',
                            style: GoogleFonts.dmSans(
                              fontWeight: FontWeight.w800,
                            ),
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
      );
    },
  );
}

class _PolicyHeader extends StatelessWidget {
  final PolicyDialogConfig config;

  const _PolicyHeader({required this.config});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 20, 14, 20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: config.gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.14),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withOpacity(0.18)),
            ),
            child: Icon(config.icon, color: Colors.white, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    config.badge.toUpperCase(),
                    style: GoogleFonts.dmSans(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  config.title,
                  style: GoogleFonts.dmSans(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  config.subtitle,
                  style: GoogleFonts.dmSans(
                    color: Colors.white.withOpacity(0.84),
                    fontSize: 13.5,
                    height: 1.45,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded),
            color: Colors.white,
            tooltip: 'Close',
          ),
        ],
      ),
    );
  }
}

class _PolicyOverview extends StatelessWidget {
  final PolicyDialogConfig config;

  const _PolicyOverview({required this.config});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withOpacity(0.05),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MetaPill(
                icon: Icons.event_outlined,
                label: config.effectiveDate,
              ),
              _MetaPill(
                icon: Icons.segment_rounded,
                label: '${config.sections.length} sections',
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            config.intro,
            style: GoogleFonts.dmSans(
              color: AppTheme.ink,
              fontSize: 14,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MetaPill({
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppTheme.blue),
          const SizedBox(width: 8),
          Text(
            label,
            style: GoogleFonts.dmSans(
              color: AppTheme.ink,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _PolicySectionCard extends StatelessWidget {
  final int index;
  final PolicyDialogSection section;

  const _PolicySectionCard({
    required this.index,
    required this.section,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFFE8F1FF),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(
              child: Text(
                '$index',
                style: GoogleFonts.dmSans(
                  color: AppTheme.blue,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  section.title,
                  style: GoogleFonts.dmSans(
                    color: AppTheme.ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  section.body,
                  style: GoogleFonts.dmSans(
                    color: AppTheme.muted,
                    fontSize: 13.5,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
