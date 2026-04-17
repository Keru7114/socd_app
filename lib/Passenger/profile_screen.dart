import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:socd_v1/Passenger/about.dart';
import 'package:socd_v1/Passenger/edit_profile.dart';
import 'package:socd_v1/shared/app_update_dialog.dart';
import 'package:socd_v1/theme/app_theme.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  User? currentUser;
  String? cloudinaryUrl;
  bool isLoading = true;
  bool isLoggingOut = false;
  String firstName = '';
  String middleName = '';
  String lastName = '';

  @override
  void initState() {
    super.initState();
    _getCurrentUser();
  }

  Future<void> _getCurrentUser() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final doc =
          await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .get();

      final data = doc.data();
      if (!mounted) return;

      setState(() {
        currentUser = user;
        cloudinaryUrl = data?['userPhoto']?.toString().trim() ?? '';
        if (data?['role'] == 'passenger') {
          firstName = data?['firstName'] ?? '';
          middleName = data?['middleName'] ?? '';
          lastName = data?['lastName'] ?? '';
        }
        isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        currentUser = user;
        isLoading = false;
      });
    }
  }

  Future<void> _setUserOffline() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    await FirebaseFirestore.instance
        .collection('online_indicator')
        .doc(user.uid)
        .set({
          'online': false,
          'last_seen': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
  }

  String _fullName() {
    final parts =
        [
          firstName,
          middleName,
          lastName,
        ].where((part) => part.trim().isNotEmpty).toList();
    return parts.isEmpty ? 'Passenger Profile' : parts.join(' ');
  }

  String _initials() {
    final pieces =
        _fullName()
            .split(' ')
            .where((e) => e.trim().isNotEmpty)
            .take(2)
            .toList();
    if (pieces.isEmpty || _fullName() == 'Passenger Profile') return 'PP';
    return pieces.map((e) => e[0].toUpperCase()).join();
  }

  Future<bool?> _showLogoutDialog() {
    return showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: Text(
              'Confirm Logout',
              style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
            ),
            content: Text(
              'Are you sure you want to log out?',
              style: GoogleFonts.dmSans(color: AppTheme.muted),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(88, 42),
                  backgroundColor: AppTheme.blue,
                ),
                child: const Text('Log Out'),
              ),
            ],
          ),
    );
  }

  Future<void> _showDeleteAccountDialog() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: Text(
              'Delete Account',
              style: GoogleFonts.dmSans(
                fontWeight: FontWeight.w700,
                color: Colors.red,
              ),
            ),
            content: Text(
              'Are you sure you want to permanently delete your account? This action cannot be undone.',
              style: GoogleFonts.dmSans(color: AppTheme.muted, height: 1.45),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(88, 42),
                  backgroundColor: Colors.red,
                ),
                child: const Text('Delete'),
              ),
            ],
          ),
    );

    if (confirm == true && currentUser != null) {
      try {
        setState(() => isLoggingOut = true);

        final userDoc =
            await FirebaseFirestore.instance
                .collection('users')
                .doc(currentUser!.uid)
                .get();

        if (userDoc.exists && userDoc.data()?['role'] == 'passenger') {
          await FirebaseFirestore.instance
              .collection('users')
              .doc(currentUser!.uid)
              .delete();
        }

        await currentUser!.delete();

        if (mounted) {
          Navigator.pushReplacementNamed(context, '/');
        }
      } on FirebaseAuthException catch (e) {
        if (!mounted) return;
        setState(() => isLoggingOut = false);
        final message =
            e.code == 'requires-recent-login'
                ? 'Please log out and log in again before deleting your account.'
                : 'Failed to delete account. Try again.';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      } catch (_) {
        if (!mounted) return;
        setState(() => isLoggingOut = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Something went wrong.')));
      }
    }
  }

  Widget _buildHero({required bool isCompact}) {
    final heroName = isLoading ? 'Loading...' : _fullName();
    final heroEmail = currentUser?.email ?? 'No email';

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        isCompact ? 18 : 22,
        isCompact ? 18 : 22,
        isCompact ? 18 : 22,
        isCompact ? 20 : 24,
      ),
      decoration: AppTheme.glassPanel(
        colors: const [Color(0xFF0B1538), Color(0xFF12377E), Color(0xFF0EA5E9)],
        radius: 30,
      ),
      child: Column(
        children: [
          Flex(
            direction: isCompact ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment:
                isCompact
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withOpacity(0.2)),
                ),
                child: CircleAvatar(
                  radius: isCompact ? 34 : 38,
                  backgroundColor: Colors.white.withOpacity(0.16),
                  backgroundImage:
                      cloudinaryUrl != null && cloudinaryUrl!.isNotEmpty
                          ? NetworkImage(cloudinaryUrl!)
                          : null,
                  child:
                      cloudinaryUrl == null || cloudinaryUrl!.isEmpty
                          ? Text(
                            _initials(),
                            style: GoogleFonts.dmSans(
                              color: Colors.white,
                              fontSize: isCompact ? 22 : 24,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                          : null,
                ),
              ),
              SizedBox(width: isCompact ? 0 : 16, height: isCompact ? 14 : 0),
              if (isCompact)
                Column(
                  children: [
                    Text(
                      heroName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dmSans(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      heroEmail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dmSans(
                        color: Colors.white.withOpacity(0.78),
                        fontSize: 13,
                      ),
                    ),
                  ],
                )
              else
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        heroName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.dmSans(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        heroEmail,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.dmSans(
                          color: Colors.white.withOpacity(0.78),
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const EditProfilePage(),
                  ),
                );
                _getCurrentUser();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppTheme.ink,
                minimumSize: const Size.fromHeight(50),
              ),
              child: const Text('Edit Profile'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionTile({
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 360;

          return RefreshIndicator(
            onRefresh: _getCurrentUser,
            color: AppTheme.blue,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
              children: [
                SizedBox(
                  height:
                      MediaQuery.paddingOf(context).top + (isCompact ? 16 : 22),
                ),
                _buildHero(isCompact: isCompact),
                const SizedBox(height: 18),
                _actionTile(
                  icon: Icons.info_outline_rounded,
                  title: 'About',
                  subtitle: 'Learn more about the platform and team.',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const AboutUsPage()),
                    );
                  },
                ),
                const SizedBox(height: 12),
                _actionTile(
                  icon: Icons.system_update_alt_rounded,
                  title: 'App Update',
                  subtitle:
                      'Download the latest Safe Trike APK and install it.',
                  onTap: () => showAppUpdateDialog(context),
                ),
                const SizedBox(height: 12),
                _actionTile(
                  icon: Icons.delete_outline_rounded,
                  iconColor: Colors.red,
                  title: 'Delete Account',
                  subtitle: 'Permanently remove your passenger account.',
                  onTap: isLoggingOut ? () {} : _showDeleteAccountDialog,
                ),
                const SizedBox(height: 12),
                _actionTile(
                  icon: Icons.logout_rounded,
                  iconColor: Colors.orange,
                  title: isLoggingOut ? 'Logging out...' : 'Log Out',
                  subtitle: 'Securely sign out of your current session.',
                  onTap: () async {
                    final shouldLogout = await _showLogoutDialog();
                    if (shouldLogout == true) {
                      try {
                        setState(() => isLoggingOut = true);
                        await _setUserOffline();
                        await FirebaseAuth.instance.signOut();
                        if (mounted) {
                          Navigator.pushReplacementNamed(context, '/');
                        }
                      } catch (_) {
                        if (!mounted) return;
                        setState(() => isLoggingOut = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Logout failed. Try again.'),
                          ),
                        );
                      }
                    }
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
