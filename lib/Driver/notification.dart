import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:socd_v1/shared/franchise_fields.dart';
import 'package:socd_v1/theme/app_theme.dart';

class RatingsNotificationPage extends StatefulWidget {
  const RatingsNotificationPage({
    super.key,
    this.initialFranchiseNumber,
  });

  final String? initialFranchiseNumber;

  @override
  State<RatingsNotificationPage> createState() =>
      _RatingsNotificationPageState();
}

class _RatingsNotificationPageState extends State<RatingsNotificationPage> {
  String? franchiseNumber;
  bool _showUnreadOnly = false;
  bool _isLoadingFranchiseNumber = true;

  @override
  void initState() {
    super.initState();
    final initialFranchiseNumber =
        _normalizedText(widget.initialFranchiseNumber);

    if (initialFranchiseNumber.isNotEmpty) {
      franchiseNumber = initialFranchiseNumber;
      _isLoadingFranchiseNumber = false;
      return;
    }

    _loadFranchiseNumber();
  }

  String _normalizedText(dynamic value) {
    return (value ?? '').toString().trim();
  }

  DateTime _notificationDateTime(
    Map<String, dynamic> data, {
    DateTime? fallback,
  }) {
    final rawTimestamp = data['createdAt'] ?? data['dateTime'];

    if (rawTimestamp is Timestamp) {
      return rawTimestamp.toDate();
    }

    if (rawTimestamp is DateTime) {
      return rawTimestamp;
    }

    return fallback ?? DateTime.now();
  }

  Future<void> _loadFranchiseNumber() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (!mounted) return;
      setState(() {
        franchiseNumber = '';
        _isLoadingFranchiseNumber = false;
      });
      return;
    }

    final userDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();

    final userData = userDoc.data();

    if (!mounted) return;

    setState(() {
      franchiseNumber = userData != null && userData['role'] == 'driver'
          ? readFranchiseNumber(userData)
          : '';
      _isLoadingFranchiseNumber = false;
    });
  }

  String _formatTimeAgo(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime.toLocal());

    if (difference.inSeconds < 60) return 'Just now';
    if (difference.inMinutes < 60) return '${difference.inMinutes}m ago';
    if (difference.inHours < 24) return '${difference.inHours}h ago';
    if (difference.inDays < 7) return '${difference.inDays}d ago';

    return DateFormat('MMM d').format(dateTime.toLocal());
  }

  Future<void> _toggleReadStatus(String docId, bool isRead) async {
    await FirebaseFirestore.instance
        .collection('driver_ratings')
        .doc(docId)
        .update({'isRead': !isRead});
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    int? badgeCount,
  }) {
    final showBadge = badgeCount != null && badgeCount > 0;
    final badgeLabel = badgeCount != null && badgeCount > 99
        ? '99+'
        : (badgeCount?.toString() ?? '');

    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppTheme.blue : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppTheme.blue : AppTheme.line,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: GoogleFonts.dmSans(
                color: selected ? Colors.white : AppTheme.muted,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
            if (showBadge) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 3,
                ),
                constraints: const BoxConstraints(
                  minWidth: 20,
                  minHeight: 20,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withOpacity(0.22)
                      : const Color(0xFFEF4444),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: selected
                        ? Colors.white.withOpacity(0.18)
                        : Colors.white,
                    width: 1,
                  ),
                ),
                child: Text(
                  badgeLabel,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.dmSans(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    height: 1,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(String title, String subtitle) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: const Color(0xFFE7F0FF),
                borderRadius: BorderRadius.circular(28),
              ),
              child: const Icon(
                Icons.notifications_none_rounded,
                color: AppTheme.blue,
                size: 40,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: GoogleFonts.dmSans(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppTheme.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: GoogleFonts.dmSans(
                fontSize: 13.5,
                height: 1.5,
                color: AppTheme.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ratingCard({
    required String docId,
    required String? userPhoto,
    required double rating,
    required DateTime dateTime,
    required bool isRead,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: isRead ? null : () => _toggleReadStatus(docId, isRead),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isRead ? Colors.white : const Color(0xFFEEF4FF),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isRead ? AppTheme.line : const Color(0xFFBFDBFE),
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: const Color(0xFFE2E8F0),
              backgroundImage: userPhoto != null && userPhoto.isNotEmpty
                  ? NetworkImage(userPhoto)
                  : const AssetImage('assets/sf_logo.png') as ImageProvider,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Passenger',
                          style: GoogleFonts.dmSans(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.ink,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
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
                              rating.toStringAsFixed(1),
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
                  const SizedBox(height: 8),
                  Text(
                    'A new Passenger rating.',
                    style: GoogleFonts.dmSans(
                      fontSize: 13.5,
                      height: 1.45,
                      color: AppTheme.muted,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isRead
                              ? const Color(0xFFF8FAFC)
                              : const Color(0xFFDBEAFE),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          isRead ? 'Viewed' : 'Tap to mark as read',
                          style: GoogleFonts.dmSans(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: isRead ? AppTheme.muted : AppTheme.blue,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        _formatTimeAgo(dateTime),
                        style: GoogleFonts.dmSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.muted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingFranchiseNumber) {
      return Scaffold(
        backgroundColor: AppTheme.surface,
        body: const Center(
          child: CircularProgressIndicator(color: AppTheme.blue),
        ),
      );
    }

    final resolvedFranchiseNumber = _normalizedText(franchiseNumber);

    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFF4F8FF),
              Color(0xFFEAF2FF),
              Color(0xFFF8FAFC),
            ],
          ),
        ),
        child: SafeArea(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: resolvedFranchiseNumber.isEmpty
                ? null
                : FirebaseFirestore.instance
                    .collection('driver_ratings')
                    .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: CircularProgressIndicator(color: AppTheme.blue),
                );
              }

              if (snapshot.hasError) {
                return _buildEmptyState(
                  'Unable to load notifications',
                  'Please try again in a moment.',
                );
              }

              final allNotifications =
                  List<QueryDocumentSnapshot<Map<String, dynamic>>>.from(
                (snapshot.data?.docs ?? const []).where((doc) {
                  return franchiseNumberMatches(
                    doc.data(),
                    resolvedFranchiseNumber,
                  );
                }),
              )..sort((left, right) {
                      final leftDateTime = _notificationDateTime(
                        left.data(),
                        fallback: DateTime.fromMillisecondsSinceEpoch(0),
                      );
                      final rightDateTime = _notificationDateTime(
                        right.data(),
                        fallback: DateTime.fromMillisecondsSinceEpoch(0),
                      );

                      return rightDateTime.compareTo(leftDateTime);
                    });
              final unreadCount = allNotifications.where((doc) {
                final data = doc.data();
                return data['isRead'] != true;
              }).length;

              final visibleNotifications = _showUnreadOnly
                  ? allNotifications.where((doc) {
                      final data = doc.data();
                      return data['isRead'] != true;
                    }).toList()
                  : allNotifications;

              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            IconButton(
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppTheme.ink,
                              ),
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(
                                Icons.arrow_back_ios_new_rounded,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Notifications',
                                    style: GoogleFonts.dmSans(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.ink,
                                    ),
                                  ),
                                  Text(
                                    'Passenger ratings',
                                    style: GoogleFonts.dmSans(
                                      fontSize: 13,
                                      color: AppTheme.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(18),
                          decoration: AppTheme.glassPanel(
                            colors: const [
                              Color(0xFF07112D),
                              Color(0xFF13377C),
                              Color(0xFF0EA5E9),
                            ],
                            radius: 28,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Container(
                                        width: 48,
                                        height: 48,
                                        decoration: BoxDecoration(
                                          color: Colors.white.withOpacity(0.14),
                                          borderRadius:
                                              BorderRadius.circular(16),
                                        ),
                                        child: const Icon(
                                          Icons.notifications_active_outlined,
                                          color: Colors.white,
                                        ),
                                      ),
                                      if (unreadCount > 0)
                                        Positioned(
                                          top: -6,
                                          right: -10,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 3,
                                            ),
                                            constraints: const BoxConstraints(
                                              minWidth: 20,
                                              minHeight: 20,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFEF4444),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              border: Border.all(
                                                color: Colors.white,
                                                width: 1.4,
                                              ),
                                            ),
                                            child: Text(
                                              unreadCount > 99
                                                  ? '99+'
                                                  : unreadCount.toString(),
                                              textAlign: TextAlign.center,
                                              style: GoogleFonts.dmSans(
                                                color: Colors.white,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                height: 1,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: Colors.white.withOpacity(0.12),
                                      ),
                                    ),
                                    child: Text(
                                      unreadCount == 1
                                          ? '1 unread alert'
                                          : '$unreadCount unread alerts',
                                      style: GoogleFonts.dmSans(
                                        color: Colors.white,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Stay on top of fresh passenger ratings and quickly clear after reviewing them.',
                                style: GoogleFonts.dmSans(
                                  color: Colors.white.withOpacity(0.84),
                                  fontSize: 13.5,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            _filterChip(
                              label: 'All',
                              selected: !_showUnreadOnly,
                              onTap: () {
                                setState(() {
                                  _showUnreadOnly = false;
                                });
                              },
                            ),
                            const SizedBox(width: 10),
                            _filterChip(
                              label: 'Unread',
                              selected: _showUnreadOnly,
                              badgeCount: unreadCount,
                              onTap: () {
                                setState(() {
                                  _showUnreadOnly = true;
                                });
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: visibleNotifications.isEmpty
                        ? _buildEmptyState(
                            _showUnreadOnly
                                ? 'No unread alerts'
                                : 'No ratings yet',
                            _showUnreadOnly
                                ? 'You are all caught up for now.'
                                : 'Passenger ratings will appear here once they arrive.',
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
                            physics: const BouncingScrollPhysics(),
                            itemCount: visibleNotifications.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final doc = visibleNotifications[index];
                              final data = doc.data();
                              final dateTime = _notificationDateTime(data);
                              final isRead = data['isRead'] == true;
                              final rating =
                                  ((data['rating'] ?? 0) as num).toDouble();
                              final primaryPhoto =
                                  _normalizedText(data['userPhoto']);
                              final fallbackPhoto =
                                  _normalizedText(data['profile_picture']);
                              final userPhoto = primaryPhoto.isNotEmpty
                                  ? primaryPhoto
                                  : fallbackPhoto;

                              return _ratingCard(
                                docId: doc.id,
                                userPhoto: userPhoto.isEmpty ? null : userPhoto,
                                rating: rating,
                                dateTime: dateTime,
                                isRead: isRead,
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
