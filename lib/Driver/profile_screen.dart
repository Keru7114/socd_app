import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:socd_v1/Driver/personal_information.dart';
import 'package:socd_v1/shared/app_update_dialog.dart';
import 'package:socd_v1/shared/franchise_fields.dart';
import 'package:socd_v1/theme/app_theme.dart';

class DriverProfilePage extends StatefulWidget {
  const DriverProfilePage({super.key});

  @override
  State<DriverProfilePage> createState() => _DriverProfilePageState();
}

class _DriverProfilePageState extends State<DriverProfilePage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  bool _isLoggingOut = false;

  Future<void> _setUserOffline() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    await _firestore.collection('online_indicator').doc(user.uid).set({
      'online': false,
      'last_seen': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  String _normalizedText(dynamic value) {
    return (value ?? '').toString().trim();
  }

  DateTime? _ratingDateTimeValue(Map<String, dynamic> ratingData) {
    final rawTimestamp = ratingData['createdAt'] ?? ratingData['dateTime'];

    if (rawTimestamp is Timestamp) {
      return rawTimestamp.toDate();
    }

    if (rawTimestamp is DateTime) {
      return rawTimestamp;
    }

    return null;
  }

  String _ratingUserPhoto(Map<String, dynamic> ratingData) {
    final primaryPhoto = _normalizedText(ratingData['userPhoto']);
    if (primaryPhoto.isNotEmpty) return primaryPhoto;

    final fallbackPhoto = _normalizedText(ratingData['profile_picture']);
    if (fallbackPhoto.isNotEmpty) return fallbackPhoto;

    return _normalizedText(ratingData['profilePicture']);
  }

  Future<bool?> _showLogoutSheet() {
    return showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        final useVerticalActions = MediaQuery.sizeOf(context).width < 360;

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(30),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 48,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: AppTheme.line,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(
                    Icons.logout_rounded,
                    color: Color(0xFFDC2626),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Log out from your driver account?',
                  style: GoogleFonts.dmSans(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'You can sign back in anytime, but your online status will be updated immediately.',
                  style: GoogleFonts.dmSans(
                    fontSize: 13.5,
                    height: 1.5,
                    color: AppTheme.muted,
                  ),
                ),
                const SizedBox(height: 22),
                if (useVerticalActions)
                  Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context, false),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(54),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                            side: const BorderSide(color: AppTheme.line),
                          ),
                          child: Text(
                            'Cancel',
                            style: GoogleFonts.dmSans(
                              fontWeight: FontWeight.w700,
                              color: AppTheme.muted,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(context, true),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size.fromHeight(54),
                            backgroundColor: const Color(0xFFDC2626),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          child: Text(
                            'Log Out',
                            style: GoogleFonts.dmSans(
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context, false),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(54),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                            side: const BorderSide(color: AppTheme.line),
                          ),
                          child: Text(
                            'Cancel',
                            style: GoogleFonts.dmSans(
                              fontWeight: FontWeight.w700,
                              color: AppTheme.muted,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(context, true),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size.fromHeight(54),
                            backgroundColor: const Color(0xFFDC2626),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          child: Text(
                            'Log Out',
                            style: GoogleFonts.dmSans(
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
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
      },
    );
  }

  Future<void> _handleLogout() async {
    final shouldLogout = await _showLogoutSheet();
    if (shouldLogout != true || !mounted) return;

    setState(() {
      _isLoggingOut = true;
    });

    try {
      await _setUserOffline();
      await FirebaseAuth.instance.signOut();

      if (!mounted) return;
      Navigator.pushReplacementNamed(context, '/');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Logout failed. Try again.')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoggingOut = false;
        });
      }
    }
  }

  String _fullName(Map<String, dynamic> data) {
    final firstName = (data['firstName'] ?? '').toString().trim();
    final lastName = (data['lastName'] ?? '').toString().trim();
    final fullName = [
      firstName,
      lastName,
    ].where((value) => value.isNotEmpty).join(' ');

    return fullName.isEmpty ? 'Driver' : fullName;
  }

  double _averageRating(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    if (docs.isEmpty) return 0;

    final sum = docs.fold<double>(0, (total, doc) {
      final value = doc.data()['rating'];
      if (value is num) return total + value.toDouble();
      return total;
    });

    return sum / docs.length;
  }

  Widget _metricCard({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 18,
            offset: const Offset(0, 10),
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
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: AppTheme.blue, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.dmSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.muted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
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
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 18,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: const Color(0xFFE7F0FF),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: AppTheme.blue),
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

  Widget _buildHeroCard(
    Map<String, dynamic> userData,
    int ratingCount,
    double averageRating,
    bool isCompact,
  ) {
    final userPhoto = (userData['userPhoto'] ?? '').toString().trim();
    final email = (userData['email'] ?? 'No email').toString();
    final franchiseNumber = readFranchiseNumber(
      userData,
      fallback: 'No franchise number',
    );
    final plateNumber =
        (userData['plateNumber'] ?? 'No plate number').toString();

    return Container(
      padding: EdgeInsets.fromLTRB(
        isCompact ? 18 : 22,
        isCompact ? 18 : 22,
        isCompact ? 18 : 22,
        isCompact ? 20 : 24,
      ),
      decoration: AppTheme.glassPanel(
        colors: const [Color(0xFF07112D), Color(0xFF13377C), Color(0xFF0EA5E9)],
        radius: 30,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isCompact)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 32,
                      backgroundColor: Colors.white.withOpacity(0.18),
                      backgroundImage:
                          userPhoto.isNotEmpty ? NetworkImage(userPhoto) : null,
                      child:
                          userPhoto.isEmpty
                              ? const Icon(
                                Icons.person_rounded,
                                size: 40,
                                color: Colors.white,
                              )
                              : null,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _fullName(userData),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.dmSans(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            email,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.dmSans(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withOpacity(0.78),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const DriverPersonalInfoPage(),
                        ),
                      );
                      if (mounted) {
                        setState(() {});
                      }
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: Colors.white.withOpacity(0.12),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: Text(
                      'Edit Profile',
                      style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 34,
                  backgroundColor: Colors.white.withOpacity(0.18),
                  backgroundImage:
                      userPhoto.isNotEmpty ? NetworkImage(userPhoto) : null,
                  child:
                      userPhoto.isEmpty
                          ? const Icon(
                            Icons.person_rounded,
                            size: 44,
                            color: Colors.white,
                          )
                          : null,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _fullName(userData),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.dmSans(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.dmSans(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withOpacity(0.78),
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const DriverPersonalInfoPage(),
                      ),
                    );
                    if (mounted) {
                      setState(() {});
                    }
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.white.withOpacity(0.12),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  child: Text(
                    'Edit',
                    style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 18),
          Text(
            'Your driver profile keeps vehicle details, ratings, and account records in one place for quick review.',
            style: GoogleFonts.dmSans(
              color: Colors.white.withOpacity(0.84),
              fontSize: isCompact ? 13 : 13.5,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 18),
          if (isCompact)
            Column(
              children: [
                _profileStatTile(
                  label: 'Ratings',
                  value: ratingCount.toString(),
                ),
                const SizedBox(height: 10),
                _profileStatTile(
                  label: 'Average',
                  value:
                      averageRating > 0
                          ? averageRating.toStringAsFixed(1)
                          : '--',
                ),
              ],
            )
          else
            Row(
              children: [
                Expanded(
                  child: _profileStatTile(
                    label: 'Ratings',
                    value: ratingCount.toString(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _profileStatTile(
                    label: 'Average',
                    value:
                        averageRating > 0
                            ? averageRating.toStringAsFixed(1)
                            : '--',
                  ),
                ),
              ],
            ),
          const SizedBox(height: 10),
          _profileInfoPill(
            icon: Icons.confirmation_number_outlined,
            text: franchiseNumber,
          ),
          const SizedBox(height: 10),
          _profileInfoPill(icon: Icons.pin_outlined, text: plateNumber),
        ],
      ),
    );
  }

  Widget _profileStatTile({required String label, required String value}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.11),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.dmSans(
              color: Colors.white.withOpacity(0.78),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: GoogleFonts.dmSans(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _profileInfoPill({required IconData icon, required String text}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.11),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.12)),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.dmSans(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: GoogleFonts.dmSans(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppTheme.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: GoogleFonts.dmSans(fontSize: 13.5, color: AppTheme.muted),
        ),
      ],
    );
  }

  Widget _ratingHistoryCard(Map<String, dynamic> ratingData, int index) {
    final ratingValue = ((ratingData['rating'] ?? 0) as num).toDouble();
    final dateTime = _ratingDateTimeValue(ratingData);
    final userPhoto = _ratingUserPhoto(ratingData);
    final dateLabel =
        dateTime == null
            ? 'Unknown date'
            : DateFormat('MMM d, yyyy - h:mm a').format(dateTime);

    return TweenAnimationBuilder<double>(
      duration: Duration(milliseconds: 260 + (index * 40)),
      tween: Tween(begin: 0, end: 1),
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - value)),
            child: child,
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppTheme.line),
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
            CircleAvatar(
              radius: 24,
              backgroundColor: const Color(0xFFE2E8F0),
              backgroundImage:
                  userPhoto.isNotEmpty
                      ? NetworkImage(userPhoto)
                      : const AssetImage('assets/sf_logo.png') as ImageProvider,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Passenger',
                    style: GoogleFonts.dmSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    dateLabel,
                    style: GoogleFonts.dmSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.muted,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7ED),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.star_rounded,
                    size: 16,
                    color: Color(0xFFF59E0B),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    ratingValue.toStringAsFixed(1),
                    style: GoogleFonts.dmSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFFB45309),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyRatingsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.line),
      ),
      child: Column(
        children: [
          Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              color: const Color(0xFFE7F0FF),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Icon(
              Icons.star_outline_rounded,
              color: AppTheme.blue,
              size: 34,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No ratings yet',
            style: GoogleFonts.dmSans(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Passenger feedback will appear here once new ratings are submitted.',
            textAlign: TextAlign.center,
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

  Widget _buildContent(
    Map<String, dynamic> userData,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> ratingDocs,
    bool isCompact,
  ) {
    final franchiseNumber = readFranchiseNumber(
      userData,
      fallback: 'No franchise number',
    );
    final vehicleType =
        (userData['makeType'] ?? 'Vehicle details pending').toString();
    final contactNumber =
        (userData['contactNumber'] ?? 'No contact number').toString();
    final averageRating = _averageRating(ratingDocs);

    return Stack(
      children: [
        Positioned(
          top: -100,
          right: -60,
          child: Container(
            width: 220,
            height: 220,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.cyan.withOpacity(0.08),
            ),
          ),
        ),
        Positioned(
          top: 320,
          left: -80,
          child: Container(
            width: 170,
            height: 170,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.blue.withOpacity(0.06),
            ),
          ),
        ),
        SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isCompact)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Driver Profile',
                        style: GoogleFonts.dmSans(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Manage your information and review passenger feedback.',
                        style: GoogleFonts.dmSans(
                          fontSize: 13.5,
                          color: AppTheme.muted,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerRight,
                        child: IconButton.filled(
                          onPressed: _isLoggingOut ? null : _handleLogout,
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(0xFFFEE2E2),
                            foregroundColor: const Color(0xFFDC2626),
                          ),
                          icon:
                              _isLoggingOut
                                  ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        Color(0xFFDC2626),
                                      ),
                                    ),
                                  )
                                  : const Icon(Icons.logout_rounded),
                        ),
                      ),
                    ],
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Driver Profile',
                              style: GoogleFonts.dmSans(
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Manage your information and review passenger feedback.',
                              style: GoogleFonts.dmSans(
                                fontSize: 13.5,
                                color: AppTheme.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton.filled(
                        onPressed: _isLoggingOut ? null : _handleLogout,
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFFFEE2E2),
                          foregroundColor: const Color(0xFFDC2626),
                        ),
                        icon:
                            _isLoggingOut
                                ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      Color(0xFFDC2626),
                                    ),
                                  ),
                                )
                                : const Icon(Icons.logout_rounded),
                      ),
                    ],
                  ),
                const SizedBox(height: 18),
                _buildHeroCard(
                  userData,
                  ratingDocs.length,
                  averageRating,
                  isCompact,
                ),
                const SizedBox(height: 12),
                _actionCard(
                  icon: Icons.system_update_alt_rounded,
                  title: 'App Update',
                  subtitle:
                      'Download the latest Safe Trike APK and install it.',
                  onTap: () => showAppUpdateDialog(context),
                ),
                const SizedBox(height: 18),
                if (isCompact)
                  Column(
                    children: [
                      _metricCard(
                        icon: Icons.confirmation_number_outlined,
                        label: 'Franchise Number',
                        value: franchiseNumber,
                      ),
                      const SizedBox(height: 12),
                      _metricCard(
                        icon: Icons.two_wheeler_outlined,
                        label: 'Vehicle Type',
                        value: vehicleType,
                      ),
                    ],
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: _metricCard(
                          icon: Icons.confirmation_number_outlined,
                          label: 'Franchise Number',
                          value: franchiseNumber,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _metricCard(
                          icon: Icons.two_wheeler_outlined,
                          label: 'Vehicle Type',
                          value: vehicleType,
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                _metricCard(
                  icon: Icons.call_outlined,
                  label: 'Contact Number',
                  value: contactNumber,
                ),
                const SizedBox(height: 22),
                _sectionHeader(
                  'Rating History',
                  'A complete look at passenger ratings connected to your franchise.',
                ),
                const SizedBox(height: 12),
                if (ratingDocs.isEmpty)
                  _emptyRatingsCard()
                else
                  ...List.generate(
                    ratingDocs.length,
                    (index) => Padding(
                      padding: EdgeInsets.only(
                        bottom: index == ratingDocs.length - 1 ? 0 : 12,
                      ),
                      child: _ratingHistoryCard(
                        ratingDocs[index].data(),
                        index,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (_isLoggingOut)
          Positioned.fill(
            child: ColoredBox(color: Colors.black.withOpacity(0.12)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser == null) {
      return Scaffold(
        backgroundColor: AppTheme.surface,
        body: Center(
          child: Text(
            'No driver account is signed in.',
            style: GoogleFonts.dmSans(
              color: AppTheme.muted,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 360;

          return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream:
                _firestore.collection('users').doc(currentUser.uid).snapshots(),
            builder: (context, userSnapshot) {
              if (!userSnapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(color: AppTheme.blue),
                );
              }

              final userData = userSnapshot.data!.data();

              if (userData == null || userData['role'] != 'driver') {
                return Center(
                  child: Text(
                    'Driver profile not found.',
                    style: GoogleFonts.dmSans(
                      color: AppTheme.muted,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              }

              final franchiseNumber = readFranchiseNumber(userData);

              return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream:
                    franchiseNumber.isEmpty
                        ? null
                        : _firestore.collection('driver_ratings').snapshots(),
                builder: (context, ratingSnapshot) {
                  final ratingDocs =
                      List<QueryDocumentSnapshot<Map<String, dynamic>>>.from(
                        (ratingSnapshot.data?.docs ?? const []).where((doc) {
                          return franchiseNumberMatches(
                            doc.data(),
                            franchiseNumber,
                          );
                        }),
                      )..sort((left, right) {
                        final leftDateTime =
                            _ratingDateTimeValue(left.data()) ??
                            DateTime.fromMillisecondsSinceEpoch(0);
                        final rightDateTime =
                            _ratingDateTimeValue(right.data()) ??
                            DateTime.fromMillisecondsSinceEpoch(0);

                        return rightDateTime.compareTo(leftDateTime);
                      });
                  return _buildContent(userData, ratingDocs, isCompact);
                },
              );
            },
          );
        },
      ),
    );
  }
}
