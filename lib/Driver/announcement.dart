import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:socd_v1/theme/app_theme.dart';

class DriverAdminPostPage extends StatefulWidget {
  const DriverAdminPostPage({super.key});

  @override
  State<DriverAdminPostPage> createState() => _DriverAdminPostPageState();
}

class _DriverAdminPostPageState extends State<DriverAdminPostPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final Map<String, bool> _likeStateOverrides = {};
  final Map<String, int> _likeCountOverrides = {};
  final Map<String, Future<void>> _likeSyncQueue = {};

  Stream<QuerySnapshot<Map<String, dynamic>>> _adminProfileStream() {
    return _firestore
        .collection('users')
        .where('role', whereIn: const ['admin', 'main_admin'])
        .snapshots();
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

    return _readString(announcementData, [
      'avatarUrl',
      'userphoto',
      'userPhoto',
      'photoUrl',
    ]);
  }

  String _profileDisplayName(Map<String, dynamic> profile) {
    final fullName = [
      _readString(profile, ['firstName']),
      _readString(profile, ['middleName']),
      _readString(profile, ['lastName']),
    ].where((value) => value.isNotEmpty).join(' ');

    if (fullName.isNotEmpty) {
      return fullName;
    }

    return _readString(profile, ['fullName', 'name', 'username']);
  }

  String _initialsFromName(String name, {String fallback = 'A'}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return fallback;
    }

    final parts =
        trimmed.split(RegExp(r'\s+')).where((part) => part.isNotEmpty).toList();

    if (parts.length >= 2) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }

    if (trimmed.length >= 2) {
      return trimmed.substring(0, 2).toUpperCase();
    }

    return trimmed.substring(0, 1).toUpperCase();
  }

  String _resolvedAdminAuthorName({
    required Map<String, dynamic> announcementData,
    required Map<String, Map<String, dynamic>> adminProfilesByLookup,
  }) {
    final profile = _resolvedAuthorProfile(
      announcementData,
      adminProfilesByLookup,
    );

    if (profile != null) {
      final profileName = _profileDisplayName(profile);
      if (profileName.isNotEmpty) {
        return profileName;
      }
    }

    return _readString(announcementData, ['authorName', 'username'], 'Admin');
  }

  String _resolvedAdminInitial({
    required Map<String, dynamic> announcementData,
    required Map<String, Map<String, dynamic>> adminProfilesByLookup,
  }) {
    final profile = _resolvedAuthorProfile(
      announcementData,
      adminProfilesByLookup,
    );

    if (profile != null) {
      final firstName = _readString(profile, ['firstName']);
      final lastName = _readString(profile, ['lastName']);
      final fullName = [
        firstName,
        lastName,
      ].where((value) => value.isNotEmpty).join(' ');
      if (fullName.isNotEmpty) {
        return _initialsFromName(fullName);
      }
    }

    return _initialsFromName(
      _resolvedAdminAuthorName(
        announcementData: announcementData,
        adminProfilesByLookup: adminProfilesByLookup,
      ),
    );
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

  List<String> _readStringList(Map<String, dynamic> data, List<String> keys) {
    final values = <String>{};

    for (final key in keys) {
      final rawValue = data[key];
      if (rawValue is Iterable) {
        for (final entry in rawValue) {
          final normalized = entry.toString().trim();
          if (normalized.isNotEmpty) {
            values.add(normalized);
          }
        }
      }
    }

    return values.toList();
  }

  String _currentUserEmail() {
    return (_auth.currentUser?.email ?? '').trim().toLowerCase();
  }

  bool _containsString(
    Iterable<String> values,
    String entry, {
    bool lowercase = false,
  }) {
    final normalizedEntry =
        lowercase ? entry.trim().toLowerCase() : entry.trim();
    if (normalizedEntry.isEmpty) {
      return false;
    }

    for (final value in values) {
      final normalizedValue =
          lowercase ? value.trim().toLowerCase() : value.trim();
      if (normalizedValue == normalizedEntry) {
        return true;
      }
    }

    return false;
  }

  bool _isAnnouncementLikedByUser({
    required Map<String, dynamic> announcementData,
    required String userId,
    required String userEmail,
  }) {
    if (userId.isEmpty && userEmail.isEmpty) {
      return false;
    }

    final likedUserIds = _readStringList(announcementData, ['likedByUserIds']);
    if (_containsString(likedUserIds, userId)) {
      return true;
    }

    final legacyLikedEntries = _readStringList(announcementData, ['likedBy']);
    if (_containsString(legacyLikedEntries, userId) ||
        _containsString(legacyLikedEntries, userEmail, lowercase: true)) {
      return true;
    }

    if (userEmail.isEmpty) {
      return false;
    }

    return _containsString(
      _readStringList(announcementData, ['likedByEmails']),
      userEmail,
      lowercase: true,
    );
  }

  Map<String, Object> _buildLikeUpdatePayload({
    required Map<String, dynamic> announcementData,
    required bool desiredLikeState,
    required String userId,
    required String userEmail,
  }) {
    final normalizedUserId = userId.trim();
    final normalizedEmail = userEmail.trim().toLowerCase();
    final likedUserIds = _readStringList(announcementData, ['likedByUserIds']);
    final legacyLikedEntries = _readStringList(announcementData, ['likedBy']);
    final likedEmails = _readStringList(announcementData, ['likedByEmails']);
    final hasLegacyField = announcementData.containsKey('likedBy');
    final hasLikedByEmailsField = announcementData.containsKey('likedByEmails');

    final update = <String, Object>{
      'likes': FieldValue.increment(desiredLikeState ? 1 : -1),
    };

    if (normalizedUserId.isNotEmpty) {
      if (desiredLikeState || _containsString(likedUserIds, normalizedUserId)) {
        update['likedByUserIds'] =
            desiredLikeState
                ? FieldValue.arrayUnion([normalizedUserId])
                : FieldValue.arrayRemove([normalizedUserId]);
      }
    }

    final legacyEntriesToRemove =
        <String>{
          if (_containsString(legacyLikedEntries, normalizedUserId))
            normalizedUserId,
          if (_containsString(
            legacyLikedEntries,
            normalizedEmail,
            lowercase: true,
          ))
            normalizedEmail,
        }.toList();

    if (desiredLikeState) {
      if (hasLegacyField) {
        final legacyEntryToAdd =
            normalizedUserId.isNotEmpty ? normalizedUserId : normalizedEmail;
        if (legacyEntryToAdd.isNotEmpty) {
          update['likedBy'] = FieldValue.arrayUnion([legacyEntryToAdd]);
        }
      }
    } else if (legacyEntriesToRemove.isNotEmpty) {
      update['likedBy'] = FieldValue.arrayRemove(legacyEntriesToRemove);
    }

    if (normalizedEmail.isNotEmpty &&
        (desiredLikeState && hasLikedByEmailsField ||
            _containsString(likedEmails, normalizedEmail, lowercase: true))) {
      update['likedByEmails'] =
          desiredLikeState
              ? FieldValue.arrayUnion([normalizedEmail])
              : FieldValue.arrayRemove([normalizedEmail]);
    }

    return update;
  }

  Map<String, Object> _buildLegacyLikeUpdatePayload({
    required Map<String, dynamic> announcementData,
    required bool desiredLikeState,
    required String userId,
    required String userEmail,
  }) {
    final legacyLikedEntries = _readStringList(announcementData, ['likedBy']);
    final normalizedUserId = userId.trim();
    final normalizedEmail = userEmail.trim().toLowerCase();
    final legacyEntriesToRemove =
        <String>{
          if (_containsString(legacyLikedEntries, normalizedUserId))
            normalizedUserId,
          if (_containsString(
            legacyLikedEntries,
            normalizedEmail,
            lowercase: true,
          ))
            normalizedEmail,
        }.toList();

    return {
      'likes': FieldValue.increment(desiredLikeState ? 1 : -1),
      'likedBy':
          desiredLikeState
              ? FieldValue.arrayUnion([
                if (normalizedUserId.isNotEmpty)
                  normalizedUserId
                else if (normalizedEmail.isNotEmpty)
                  normalizedEmail,
              ])
              : FieldValue.arrayRemove(legacyEntriesToRemove),
    };
  }

  bool _shouldUseLegacyLikePayload(Map<String, dynamic> announcementData) {
    return !announcementData.containsKey('likedByUserIds') &&
        !announcementData.containsKey('likedByEmails');
  }

  Future<void> _applyLikeUpdate({
    required DocumentReference<Map<String, dynamic>> postRef,
    required String userId,
    required bool desiredLikeState,
    required bool useLegacyPayload,
  }) async {
    final snapshot = await postRef.get();
    final data = snapshot.data();
    if (data == null) {
      throw StateError('Announcement not found.');
    }

    final announcementData = Map<String, dynamic>.from(data);
    final userEmail = _currentUserEmail();
    final remoteIsLiked = _isAnnouncementLikedByUser(
      announcementData: announcementData,
      userId: userId,
      userEmail: userEmail,
    );
    if (remoteIsLiked == desiredLikeState) {
      return;
    }

    final shouldUseLegacyPayload =
        useLegacyPayload || _shouldUseLegacyLikePayload(announcementData);

    await postRef.update(
      shouldUseLegacyPayload
          ? _buildLegacyLikeUpdatePayload(
            announcementData: announcementData,
            desiredLikeState: desiredLikeState,
            userId: userId,
            userEmail: userEmail,
          )
          : _buildLikeUpdatePayload(
            announcementData: announcementData,
            desiredLikeState: desiredLikeState,
            userId: userId,
            userEmail: userEmail,
          ),
    );
  }

  Future<void> _refreshData() async {
    setState(() {});
    await Future.delayed(const Duration(milliseconds: 500));
  }

  Future<void> _toggleLike({
    required String postId,
    required bool isLiked,
    required int likes,
  }) async {
    final user = _auth.currentUser;
    if (user == null) return;

    final nextIsLiked = !(_likeStateOverrides[postId] ?? isLiked);
    final currentLikes = _likeCountOverrides[postId] ?? likes;
    final nextLikes = math.max(0, currentLikes + (nextIsLiked ? 1 : -1));

    if (mounted) {
      setState(() {
        _likeStateOverrides[postId] = nextIsLiked;
        _likeCountOverrides[postId] = nextLikes;
      });
    }

    final queuedSync = (_likeSyncQueue[postId] ?? Future.value())
        .catchError((_) {})
        .then((_) => _syncLikeState(postId: postId, userId: user.uid));
    _likeSyncQueue[postId] = queuedSync;

    try {
      await queuedSync;
    } catch (error, stackTrace) {
      debugPrint(
        'Announcement like update failed for $postId: $error\n$stackTrace',
      );
      if (!mounted) return;
      if (!identical(_likeSyncQueue[postId], queuedSync)) return;

      setState(() {
        _likeStateOverrides.remove(postId);
        _likeCountOverrides.remove(postId);
      });

      final errorMessage =
          error is FirebaseException && error.code == 'permission-denied'
              ? 'Announcement like is blocked by Firestore rules. Deploy the latest firestore.rules.'
              : error is FirebaseException &&
                  error.message != null &&
                  error.message!.trim().isNotEmpty
              ? error.message!.trim()
              : 'Unable to update the announcement like right now.';

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(errorMessage)));
    } finally {
      if (identical(_likeSyncQueue[postId], queuedSync)) {
        if (mounted) {
          setState(() {
            _likeSyncQueue.remove(postId);
          });
        } else {
          _likeSyncQueue.remove(postId);
        }
      }
    }
  }

  Future<void> _syncLikeState({
    required String postId,
    required String userId,
  }) async {
    final desiredLikeState = _likeStateOverrides[postId];
    if (desiredLikeState == null) return;

    final postRef = _firestore.collection('announcement').doc(postId);
    try {
      await _applyLikeUpdate(
        postRef: postRef,
        userId: userId,
        desiredLikeState: desiredLikeState,
        useLegacyPayload: false,
      );
    } on FirebaseException catch (error) {
      if (error.code != 'permission-denied') {
        rethrow;
      }

      await _applyLikeUpdate(
        postRef: postRef,
        userId: userId,
        desiredLikeState: desiredLikeState,
        useLegacyPayload: true,
      );
    }
  }

  bool _effectiveLikeState({
    required String postId,
    required bool serverIsLiked,
  }) {
    return _likeStateOverrides[postId] ?? serverIsLiked;
  }

  int _effectiveLikeCount({required String postId, required int serverLikes}) {
    return _likeCountOverrides[postId] ?? serverLikes;
  }

  void _reconcileLikeOverride({
    required String postId,
    required bool serverIsLiked,
    required int serverLikes,
  }) {
    final hasOverride =
        _likeStateOverrides.containsKey(postId) ||
        _likeCountOverrides.containsKey(postId);
    if (!hasOverride || _likeSyncQueue.containsKey(postId)) {
      return;
    }

    if (_likeStateOverrides[postId] != serverIsLiked ||
        _likeCountOverrides[postId] != serverLikes) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      setState(() {
        _likeStateOverrides.remove(postId);
        _likeCountOverrides.remove(postId);
      });
    });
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
                          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                          child: _buildHero(snapshot.data?.docs.length ?? 0),
                        ),
                        Expanded(
                          child: RefreshIndicator(
                            color: AppTheme.blue,
                            onRefresh: _refreshData,
                            child: _buildAnnouncementContent(
                              snapshot,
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

        final serverIsLiked = _isAnnouncementLikedByUser(
          announcementData: data,
          userId: _auth.currentUser?.uid ?? '',
          userEmail: _currentUserEmail(),
        );

        final avatarUrl = _resolvedAdminAvatarUrl(
          announcementData: data,
          adminProfilesByLookup: adminProfilesByLookup,
        );
        final authorName = _resolvedAdminAuthorName(
          announcementData: data,
          adminProfilesByLookup: adminProfilesByLookup,
        );
        final avatarFallbackText = _resolvedAdminInitial(
          announcementData: data,
          adminProfilesByLookup: adminProfilesByLookup,
        );
        final topic = _readString(data, ['topic'], 'Announcement');
        final message = _readString(data, ['message', 'text']);
        final serverLikes = _readInt(data, ['likes']);
        final isLiked = _effectiveLikeState(
          postId: postId,
          serverIsLiked: serverIsLiked,
        );
        final likes = _effectiveLikeCount(
          postId: postId,
          serverLikes: serverLikes,
        );

        _reconcileLikeOverride(
          postId: postId,
          serverIsLiked: serverIsLiked,
          serverLikes: serverLikes,
        );

        return _AnnouncementCard(
          avatarUrl: avatarUrl,
          avatarFallbackText: avatarFallbackText,
          authorName: authorName,
          formattedDate: formattedDate,
          topic: topic,
          message: message,
          likes: likes,
          isLiked: isLiked,
          onLikeTap:
              () => _toggleLike(postId: postId, isLiked: isLiked, likes: likes),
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
            'Stay updated with official notices, important reminders, and service updates from the admin team.',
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
    required this.avatarFallbackText,
    required this.authorName,
    required this.formattedDate,
    required this.topic,
    required this.message,
    required this.likes,
    required this.isLiked,
    required this.onLikeTap,
  });

  final String avatarUrl;
  final String avatarFallbackText;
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
                    avatarUrl.isNotEmpty ? NetworkImage(avatarUrl) : null,
                child:
                    avatarUrl.isEmpty
                        ? Text(
                          avatarFallbackText,
                          style: GoogleFonts.dmSans(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.blue,
                          ),
                        )
                        : null,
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
                  'Official',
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
              gradient: const LinearGradient(
                colors: [Color(0xFFF8FBFF), Color(0xFFF1F6FD)],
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
