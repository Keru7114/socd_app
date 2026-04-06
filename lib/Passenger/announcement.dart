import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:socd_v1/theme/app_theme.dart';

class AdminPostPage extends StatefulWidget {
  const AdminPostPage({super.key});

  @override
  State<AdminPostPage> createState() => _AdminPostPageState();
}

class _AdminPostPageState extends State<AdminPostPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Stream<QuerySnapshot<Map<String, dynamic>>> _adminProfileStream() {
    return _firestore
        .collection('users')
        .where('role', whereIn: const ['admin', 'main_admin'])
        .snapshots();
  }

  String _fallbackAdminAvatarUrl(
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snapshot,
  ) {
    if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
      return '';
    }

    return _readString(snapshot.data!.docs.first.data(), [
      'userPhoto',
      'profile_picture',
      'avatarUrl',
      'userphoto',
      'photoUrl',
    ]);
  }

  Map<String, Map<String, dynamic>> _adminProfilesByLookup(
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snapshot,
  ) {
    final lookup = <String, Map<String, dynamic>>{};
    if (!snapshot.hasData) return lookup;

    for (final doc in snapshot.data!.docs) {
      final data = doc.data();
      final keys = <String>{
        doc.id.trim(),
        (data['uid'] ?? '').toString().trim(),
        (data['authUid'] ?? '').toString().trim(),
        (data['email'] ?? '').toString().trim().toLowerCase(),
      }.where((value) => value.isNotEmpty);

      for (final key in keys) {
        lookup[key] = data;
      }
    }

    return lookup;
  }

  Map<String, dynamic>? _resolvedAuthorProfile(
    Map<String, dynamic> announcementData,
    Map<String, Map<String, dynamic>> adminProfilesByLookup,
  ) {
    final lookupKeys = <String>[
      _readString(announcementData, ['authorId', 'adminId', 'uid', 'userId']),
      _readString(announcementData, ['authorUid', 'authUid']),
      _readString(announcementData, ['authorEmail', 'email']).toLowerCase(),
    ].where((value) => value.isNotEmpty);

    for (final key in lookupKeys) {
      final profile = adminProfilesByLookup[key];
      if (profile != null) return profile;
    }

    return null;
  }

  String _resolvedAdminAvatarUrl({
    required Map<String, dynamic> announcementData,
    required Map<String, Map<String, dynamic>> adminProfilesByLookup,
    required String fallbackAvatarUrl,
  }) {
    final profile = _resolvedAuthorProfile(
      announcementData,
      adminProfilesByLookup,
    );

    final profileAvatar =
        profile == null
            ? ''
            : _readString(profile, [
              'userPhoto',
              'profile_picture',
              'avatarUrl',
              'userphoto',
              'photoUrl',
            ]);

    if (profileAvatar.isNotEmpty) {
      return profileAvatar;
    }

    if (fallbackAvatarUrl.isNotEmpty) {
      return fallbackAvatarUrl;
    }

    return _readString(announcementData, [
      'avatarUrl',
      'userphoto',
      'userPhoto',
      'photoUrl',
    ]);
  }

  String _readString(
    Map<String, dynamic> data,
    List<String> keys, [
    String fallback = '',
  ]) {
    for (final key in keys) {
      final value = data[key];
      if (value is String && value.trim().isNotEmpty) {
        return value;
      }
    }
    return fallback;
  }

  int _readInt(
    Map<String, dynamic> data,
    List<String> keys, [
    int fallback = 0,
  ]) {
    for (final key in keys) {
      final value = data[key];
      if (value is int) {
        return value;
      }
    }
    return fallback;
  }

  Timestamp? _readTimestamp(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      final value = data[key];
      if (value is Timestamp) {
        return value;
      }
    }
    return null;
  }

  Future<void> _refreshData() async {
    setState(() {});
    await Future.delayed(const Duration(milliseconds: 500));
  }

  Future<void> _toggleLike({
    required String postId,
    required bool isLiked,
  }) async {
    final user = _auth.currentUser;
    if (user == null) return;

    final postRef = _firestore.collection('announcement').doc(postId);
    if (isLiked) {
      await postRef.update({
        'likes': FieldValue.increment(-1),
        'likedBy': FieldValue.arrayRemove([user.uid]),
      });
    } else {
      await postRef.update({
        'likes': FieldValue.increment(1),
        'likedBy': FieldValue.arrayUnion([user.uid]),
      });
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
            right: -50,
            child: _orb(240, AppTheme.cyan.withOpacity(0.10)),
          ),
          Positioned(
            top: 220,
            left: -70,
            child: _orb(180, AppTheme.blue.withOpacity(0.08)),
          ),
          SafeArea(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _adminProfileStream(),
              builder: (context, adminSnapshot) {
                final fallbackAvatarUrl = _fallbackAdminAvatarUrl(
                  adminSnapshot,
                );
                final adminProfilesByLookup = _adminProfilesByLookup(
                  adminSnapshot,
                );

                return StreamBuilder<QuerySnapshot>(
                  stream:
                      _firestore
                          .collection('announcement')
                          .orderBy('createdAt', descending: true)
                          .snapshots(),
                  builder: (context, snapshot) {
                    return Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 5, 20, 18),
                          child: _buildHero(snapshot.data?.docs.length ?? 0),
                        ),
                        Expanded(
                          child: RefreshIndicator(
                            color: AppTheme.blue,
                            onRefresh: _refreshData,
                            child: _buildAnnouncementContent(
                              snapshot,
                              fallbackAvatarUrl: fallbackAvatarUrl,
                              adminProfilesByLookup: adminProfilesByLookup,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnnouncementContent(
    AsyncSnapshot<QuerySnapshot<Object?>> snapshot, {
    required String fallbackAvatarUrl,
    required Map<String, Map<String, dynamic>> adminProfilesByLookup,
  }) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return ListView(
        physics: AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        children: [
          SizedBox(height: 180),
          Center(child: CircularProgressIndicator(color: AppTheme.blue)),
        ],
      );
    }

    if (snapshot.hasError) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          const SizedBox(height: 32),
          _buildErrorState(snapshot.error.toString()),
        ],
      );
    }

    if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
      return ListView(
        physics: AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [SizedBox(height: 32), _EmptyAnnouncementState()],
      );
    }

    final posts = snapshot.data!.docs;
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      itemCount: posts.length,
      separatorBuilder: (_, __) => const SizedBox(height: 16),
      itemBuilder: (context, index) {
        final doc = posts[index];
        final data = doc.data() as Map<String, dynamic>;
        final postId = doc.id;

        final timestamp = _readTimestamp(data, ['createdAt', 'timestamp']);
        final formattedDate =
            timestamp == null
                ? 'Just now'
                : DateFormat(
                  'MMM d, yyyy • hh:mm a',
                ).format(timestamp.toDate());

        final likedBy =
            List<String>.from(
              data['likedBy'] ?? [],
            ).where((e) => e.isNotEmpty).toList();
        final isLiked = likedBy.contains(_auth.currentUser?.uid);

        final avatarUrl = _resolvedAdminAvatarUrl(
          announcementData: data,
          adminProfilesByLookup: adminProfilesByLookup,
          fallbackAvatarUrl: fallbackAvatarUrl,
        );
        final authorName = _readString(data, [
          'authorName',
          'username',
        ], 'Admin');
        final topic = _readString(data, ['topic'], 'Announcement');
        final message = _readString(data, ['message', 'text']);
        final likes = _readInt(data, ['likes']);

        return _AnnouncementCard(
          avatarUrl: avatarUrl,
          authorName: authorName,
          formattedDate: formattedDate,
          topic: topic,
          message: message,
          likes: likes,
          isLiked: isLiked,
          onLikeTap: () => _toggleLike(postId: postId, isLiked: isLiked),
        );
      },
    );
  }

  Widget _buildHero(int count) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: AppTheme.glassPanel(radius: 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.14),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withOpacity(0.18)),
            ),
            child: const Icon(
              Icons.campaign_rounded,
              color: Colors.white,
              size: 28,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Announcements',
            style: GoogleFonts.dmSans(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Stay updated with official notices, important reminders, and service updates from the admin.',
            style: GoogleFonts.dmSans(
              fontSize: 14,
              height: 1.5,
              color: Colors.white.withOpacity(0.82),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              _heroPill(Icons.feed_outlined, '$count posts'),
              const SizedBox(width: 10),
              _heroPill(Icons.swipe_down_alt_rounded, 'Pull to refresh'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroPill(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withOpacity(0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: Colors.white),
          const SizedBox(width: 8),
          Text(
            text,
            style: GoogleFonts.dmSans(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(String error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: AppTheme.ink.withOpacity(0.08),
                blurRadius: 24,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 42,
                color: Color(0xFFDC2626),
              ),
              const SizedBox(height: 12),
              Text(
                'Unable to load announcements',
                style: GoogleFonts.dmSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.ink,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                error,
                textAlign: TextAlign.center,
                style: GoogleFonts.dmSans(color: AppTheme.muted, height: 1.45),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _orb(double size, Color color) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    );
  }
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({
    required this.avatarUrl,
    required this.authorName,
    required this.formattedDate,
    required this.topic,
    required this.message,
    required this.likes,
    required this.isLiked,
    required this.onLikeTap,
  });

  final String avatarUrl;
  final String authorName;
  final String formattedDate;
  final String topic;
  final String message;
  final int likes;
  final bool isLiked;
  final VoidCallback onLikeTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: AppTheme.ink.withOpacity(0.06),
            blurRadius: 24,
            offset: const Offset(0, 16),
          ),
        ],
        border: Border.all(color: AppTheme.line.withOpacity(0.85)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: const Color(0xFFE7F0FF),
                backgroundImage:
                    avatarUrl.isNotEmpty
                        ? NetworkImage(avatarUrl)
                        : const AssetImage('assets/socdLogo.png')
                            as ImageProvider,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      authorName,
                      style: GoogleFonts.dmSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      formattedDate,
                      style: GoogleFonts.dmSans(
                        fontSize: 12.5,
                        color: AppTheme.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Admin',
                  style: GoogleFonts.dmSans(
                    color: AppTheme.blue,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [const Color(0xFFF8FBFF), const Color(0xFFF1F6FD)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppTheme.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  topic,
                  style: GoogleFonts.dmSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.ink,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  style: GoogleFonts.dmSans(
                    fontSize: 14,
                    height: 1.6,
                    color: AppTheme.ink.withOpacity(0.88),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          InkWell(
            onTap: onLikeTap,
            borderRadius: BorderRadius.circular(999),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color:
                    isLiked ? const Color(0xFFE7F0FF) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: isLiked ? const Color(0xFFBFDBFE) : AppTheme.line,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isLiked ? Icons.thumb_up_rounded : Icons.thumb_up_outlined,
                    color: isLiked ? AppTheme.blue : AppTheme.muted,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$likes likes',
                    style: GoogleFonts.dmSans(
                      color: isLiked ? AppTheme.blue : AppTheme.muted,
                      fontWeight: FontWeight.w700,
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

class _EmptyAnnouncementState extends StatelessWidget {
  const _EmptyAnnouncementState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: AppTheme.ink.withOpacity(0.06),
                blurRadius: 24,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 74,
                height: 74,
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: const Icon(
                  Icons.notifications_active_outlined,
                  size: 34,
                  color: AppTheme.blue,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'No announcements yet',
                style: GoogleFonts.dmSans(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'New official updates will appear here as soon as they are posted.',
                textAlign: TextAlign.center,
                style: GoogleFonts.dmSans(color: AppTheme.muted, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
