import 'dart:async';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:socd_v1/theme/app_theme.dart';

const List<String> kSupportAdminRoles = ['main_admin', 'admin'];

String supportConversationIdForUser(String userId) => 'support_user_$userId';

class ChatAdminScreen extends StatefulWidget {
  const ChatAdminScreen({
    super.key,
    this.initialConversationData,
    this.initialMessages = const [],
  });

  final Map<String, dynamic>? initialConversationData;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> initialMessages;

  @override
  State<ChatAdminScreen> createState() => _ChatAdminScreenState();
}

class _ChatAdminScreenState extends State<ChatAdminScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  StreamSubscription<User?>? _authSub;

  String? adminUid;
  List<String> _adminUids = const [];
  Map<String, dynamic> _currentUserProfileData = const {};
  Map<String, dynamic> _adminProfileData = const {};
  Map<String, Map<String, dynamic>> _adminProfilesById = const {};
  String adminAvatarUrl = '';
  String? _initializedAuthUid;
  String? userId;
  String userAvatarUrl = '';
  final Color _composerFill = const Color(0xFFF7FAFC);
  bool _isBootstrappingConversation = true;
  bool _isSending = false;
  bool _isMarkingMessagesRead = false;
  int _lastMessageCount = 0;

  String? get _conversationId {
    if (userId == null) return null;
    return supportConversationIdForUser(userId!);
  }

  DocumentReference<Map<String, dynamic>>? get _conversationRef =>
      _conversationId == null
          ? null
          : _firestore.collection('chats').doc(_conversationId);

  CollectionReference<Map<String, dynamic>>? get _messagesRef =>
      _conversationRef?.collection('messages');

  @override
  void initState() {
    super.initState();

    final initialUser = FirebaseAuth.instance.currentUser;
    if (initialUser != null) {
      userId = initialUser.uid;
      _lastMessageCount = widget.initialMessages.length;
    }

    // Wait for the token-aware auth stream before touching Firestore.
    _authSub = FirebaseAuth.instance.idTokenChanges().listen((user) {
      if (user == null) {
        _initializedAuthUid = null;
        if (!mounted) return;
        setState(() {
          adminUid = null;
          _adminUids = const [];
          _currentUserProfileData = const {};
          _adminProfileData = const {};
          _adminProfilesById = const {};
          adminAvatarUrl = '';
          userId = null;
          userAvatarUrl = '';
          _isBootstrappingConversation = false;
          _lastMessageCount = 0;
        });
        return;
      }

      if (_initializedAuthUid == user.uid) return;
      _initializedAuthUid = user.uid;
      unawaited(_bootstrapConversationForUser(user));
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToBottom();
    });
  }

  Future<void> _bootstrapConversationForUser(User user) async {
    if (!mounted) return;
    setState(() {
      userId = user.uid;
      _isBootstrappingConversation = true;
      _lastMessageCount = 0;
    });

    await _loadCurrentUserProfile();
    await _initAdmin();
  }

  Future<void> _loadCurrentUserProfile() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    try {
      final doc =
          await _firestore.collection('users').doc(currentUser.uid).get();
      final data = doc.data();
      if (!mounted || data == null) return;

      setState(() {
        _currentUserProfileData = data;
        userAvatarUrl = _readString(data, [
          'userPhoto',
          'profile_picture',
          'userphoto',
          'photoUrl',
        ]);
      });
    } catch (_) {}
  }

  Future<void> _initAdmin() async {
    try {
      final snapshot =
          await _firestore
              .collection('users')
              .where('role', whereIn: kSupportAdminRoles)
              .get();

      if (!mounted) return;
      if (snapshot.docs.isEmpty) {
        setState(() {
          _isBootstrappingConversation = false;
        });
        return;
      }

      final adminDocs =
          snapshot.docs.toList()..sort((first, second) {
            final firstRole = (first.data()['role'] ?? '').toString();
            final secondRole = (second.data()['role'] ?? '').toString();
            return _supportRolePriority(
              firstRole,
            ).compareTo(_supportRolePriority(secondRole));
          });

      final adminData = adminDocs.first.data();
      final adminId = adminDocs.first.id;
      final avatarUrl = _readString(adminData, [
        'userPhoto',
        'profile_picture',
        'avatarUrl',
        'userphoto',
        'photoUrl',
      ]);

      setState(() {
        adminUid = adminId;
        _adminUids = adminDocs
            .map((doc) => doc.id)
            .where((id) => id.isNotEmpty)
            .toList(growable: false);
        _adminProfileData = adminData;
        _adminProfilesById = _buildAdminProfileLookup(adminDocs);
        adminAvatarUrl = avatarUrl;
      });

      await _ensureConversation();
      await _markConversationRead();
      if (mounted) {
        setState(() {
          _isBootstrappingConversation = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isBootstrappingConversation = false;
        });
      }
    }
  }

  String _readString(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      final value = data[key];
      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
    }
    return '';
  }

  Map<String, Map<String, dynamic>> _buildAdminProfileLookup(
    Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final lookup = <String, Map<String, dynamic>>{};

    for (final doc in docs) {
      final data = doc.data();
      final keys = <String>{
        doc.id.trim(),
        (data['uid'] ?? '').toString().trim(),
        (data['authUid'] ?? '').toString().trim(),
        (data['userId'] ?? '').toString().trim(),
        (data['adminId'] ?? '').toString().trim(),
        _readString(data, ['email', 'userEmail']).toLowerCase(),
      }.where((value) => value.isNotEmpty);

      for (final key in keys) {
        lookup[key] = data;
      }
    }

    return lookup;
  }

  Map<String, dynamic>? _adminProfileForSender(String senderId) {
    final normalizedSenderId = senderId.trim();
    final lookupKeys = <String>{
      normalizedSenderId,
      normalizedSenderId.toLowerCase(),
    }.where((value) => value.isNotEmpty);

    for (final key in lookupKeys) {
      final adminData = _adminProfilesById[key];
      if (adminData != null) {
        return adminData;
      }
    }

    return _adminProfileData.isEmpty ? null : _adminProfileData;
  }

  String _initialsFromText(String value) {
    final tokens = value
        .trim()
        .split(RegExp(r'[^A-Za-z0-9]+'))
        .where((token) => token.isNotEmpty)
        .toList(growable: false);

    if (tokens.isEmpty) {
      return '';
    }

    if (tokens.length >= 2) {
      return '${tokens[0][0]}${tokens[1][0]}'.toUpperCase();
    }

    final token = tokens.first;
    return (token.length >= 2 ? token.substring(0, 2) : token).toUpperCase();
  }

  String _monogramFromLeadingText(String value) {
    final tokens = value
        .trim()
        .split(RegExp(r'[^A-Za-z0-9]+'))
        .where((token) => token.isNotEmpty)
        .toList(growable: false);

    if (tokens.isEmpty) {
      return '';
    }

    final token = tokens.first;
    return (token.length >= 2 ? token.substring(0, 2) : token).toUpperCase();
  }

  String _initialsFromNames({
    required String firstName,
    required String lastName,
    String displayName = '',
  }) {
    final normalizedFirst = firstName.trim();
    final normalizedLast = lastName.trim();

    if (normalizedFirst.isNotEmpty && normalizedLast.isNotEmpty) {
      return '${normalizedFirst[0]}${normalizedLast[0]}'.toUpperCase();
    }

    final combinedName = [
      normalizedFirst,
      normalizedLast,
      displayName.trim(),
    ].where((part) => part.isNotEmpty).join(' ');

    return _initialsFromText(combinedName);
  }

  String _initialsFromEmail(String email) {
    final localPart = email.trim().split('@').first;
    return _initialsFromText(localPart);
  }

  String _resolveAvatarInitials({
    required Map<String, dynamic> data,
    required String fallback,
    bool preferEmail = false,
    bool preferFirstName = false,
  }) {
    final email = _readString(data, ['email', 'userEmail']);
    final displayName = _readString(data, ['displayName', 'name', 'userName']);
    final firstNameInitials = _monogramFromLeadingText(
      _readString(data, ['firstName']),
    );
    final displayNameInitials = _monogramFromLeadingText(displayName);
    final lastNameInitials = _monogramFromLeadingText(
      _readString(data, ['lastName']),
    );
    final nameInitials = _initialsFromNames(
      firstName: _readString(data, ['firstName']),
      lastName: _readString(data, ['lastName']),
      displayName: displayName,
    );
    final emailInitials = _initialsFromEmail(email);

    final orderedCandidates =
        preferEmail
            ? [
              emailInitials,
              firstNameInitials,
              displayNameInitials,
              nameInitials,
              lastNameInitials,
            ]
            : preferFirstName
            ? [
              firstNameInitials,
              displayNameInitials,
              nameInitials,
              emailInitials,
              lastNameInitials,
            ]
            : [
              nameInitials,
              firstNameInitials,
              displayNameInitials,
              emailInitials,
              lastNameInitials,
            ];

    for (final candidate in orderedCandidates) {
      if (candidate.isNotEmpty) {
        return candidate;
      }
    }

    return fallback;
  }

  String _userAvatarInitials() {
    return _resolveAvatarInitials(
      data: _currentUserProfileData,
      fallback: 'ME',
      preferFirstName: true,
    );
  }

  String _adminAvatarInitialsForSender(String senderId) {
    final adminData = _adminProfileForSender(senderId);
    if (adminData == null) {
      return _resolveAvatarInitials(
        data: _adminProfileData,
        fallback: 'AD',
        preferEmail: true,
      );
    }

    return _resolveAvatarInitials(
      data: adminData,
      fallback: 'AD',
      preferEmail: true,
    );
  }

  Widget _buildMessageAvatar({
    required double radius,
    required String avatarUrl,
    required String initials,
  }) {
    final diameter = radius * 2;
    final hasAvatar = avatarUrl.trim().isNotEmpty;

    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: hasAvatar ? const Color(0xFFE7F0FF) : null,
        gradient:
            hasAvatar
                ? null
                : const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF8B5CF6), Color(0xFF3B82F6)],
                ),
        image:
            hasAvatar
                ? DecorationImage(
                  image: NetworkImage(avatarUrl),
                  fit: BoxFit.cover,
                )
                : null,
      ),
      alignment: Alignment.center,
      child:
          hasAvatar
              ? null
              : Text(
                initials,
                style: GoogleFonts.dmSans(
                  color: Colors.white,
                  fontSize: radius * 0.8,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
    );
  }

  int _supportRolePriority(String role) {
    switch (role.trim().toLowerCase()) {
      case 'main_admin':
        return 0;
      case 'admin':
        return 1;
      default:
        return 2;
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _ensureConversation() async {
    if (_conversationRef == null || userId == null || _adminUids.isEmpty) {
      return;
    }

    final currentUser = FirebaseAuth.instance.currentUser;
    final userDoc = await _firestore.collection('users').doc(userId).get();
    final userData = userDoc.data() ?? <String, dynamic>{};
    final firstName = (userData['firstName'] ?? '').toString().trim();
    final lastName = (userData['lastName'] ?? '').toString().trim();
    final fullName = [
      firstName,
      lastName,
    ].where((part) => part.isNotEmpty).join(' ');
    final participants = <String>{
      userId!,
      ..._adminUids,
    }.toList(growable: false);

    final baseData = {
      'adminId': adminUid,
      'adminIds': _adminUids,
      'chatType': 'support',
      'userId': userId,
      'participants': participants,
      'supportRoles': kSupportAdminRoles,
      'userName':
          fullName.isNotEmpty ? fullName : (currentUser?.email ?? 'Passenger'),
      'userEmail': currentUser?.email ?? '',
      'userAvatarUrl': _readString(userData, [
        'userPhoto',
        'avatarUrl',
        'userphoto',
        'photoUrl',
      ]),
      'adminAvatarUrl': adminAvatarUrl,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    final conversationSnapshot = await _conversationRef!.get();
    if (conversationSnapshot.exists) {
      final existingData = conversationSnapshot.data() ?? <String, dynamic>{};
      final patch = <String, dynamic>{...baseData};

      if (existingData['unreadForAdmin'] is! num) {
        patch['unreadForAdmin'] = 0;
      }
      if (existingData['unreadForAdmins'] is! num) {
        patch['unreadForAdmins'] = 0;
      }
      if (existingData['unreadForUser'] is! num) {
        patch['unreadForUser'] = 0;
      }

      await _conversationRef!.set(patch, SetOptions(merge: true));
      return;
    }

    try {
      await _conversationRef!.set({
        ...baseData,
        'createdAt': FieldValue.serverTimestamp(),
        'lastMessage': '',
        'lastMessageSenderId': '',
        'unreadForAdmin': 0,
        'unreadForAdmins': 0,
        'unreadForUser': 0,
      });
    } on FirebaseException {
      rethrow;
    }
  }

  Future<void> _markConversationRead() async {
    if (_conversationRef == null) return;
    try {
      await _conversationRef!.update({
        'unreadForUser': 0,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      if (e.code != 'not-found') rethrow;
    }
  }

  bool _isUnreadIncomingMessageForUser(Map<String, dynamic> data) {
    if (userId == null) return false;
    if (data['isRead'] == true) return false;

    final receiverId = (data['receiverId'] ?? '').toString();
    if (receiverId.isNotEmpty) {
      return receiverId == userId;
    }

    final receiverIds = data['receiverIds'];
    if (receiverIds is Iterable) {
      for (final value in receiverIds) {
        if (value?.toString() == userId) {
          return true;
        }
      }
    }

    final senderId = (data['senderId'] ?? '').toString();
    return senderId.isNotEmpty && senderId != userId;
  }

  Future<void> _markIncomingMessagesRead(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) async {
    if (_messagesRef == null || _conversationRef == null || userId == null) {
      return;
    }

    final unreadIncoming =
        docs.where((doc) {
          final data = doc.data();
          return _isUnreadIncomingMessageForUser(data);
        }).toList();

    if (unreadIncoming.isEmpty) {
      await _markConversationRead();
      return;
    }

    if (_isMarkingMessagesRead) return;
    _isMarkingMessagesRead = true;

    try {
      final batch = _firestore.batch();

      for (final doc in unreadIncoming) {
        batch.update(doc.reference, {'isRead': true});
      }

      batch.update(_conversationRef!, {
        'unreadForUser': 0,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      await batch.commit();
    } finally {
      _isMarkingMessagesRead = false;
    }
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (_isSending ||
        text.isEmpty ||
        userId == null ||
        _adminUids.isEmpty ||
        _messagesRef == null) {
      return;
    }

    HapticFeedback.lightImpact();

    final draft = text;
    _controller.clear();
    if (mounted) {
      setState(() {
        _isSending = true;
      });
    }

    try {
      await _ensureConversation();

      await _messagesRef!.add({
        'text': text,
        'senderId': userId,
        'receiverId': adminUid,
        'receiverIds': _adminUids,
        'receiverRoles': kSupportAdminRoles,
        'createdAt': FieldValue.serverTimestamp(),
        'isRead': false,
        'adminRead': false,
        'adminSeen': false,
      });

      await _conversationRef!.set({
        'adminId': adminUid,
        'adminIds': _adminUids,
        'chatType': 'support',
        'userId': userId,
        'participants': <String>{
          userId!,
          ..._adminUids,
        }.toList(growable: false),
        'lastMessage': text,
        'lastMessageSenderId': userId,
        'updatedAt': FieldValue.serverTimestamp(),
        'unreadForAdmin': FieldValue.increment(1),
        'unreadForAdmins': FieldValue.increment(1),
        'adminRead': false,
        'adminSeen': false,
        'adminAvatarUrl': adminAvatarUrl,
        'userAvatarUrl': userAvatarUrl,
      }, SetOptions(merge: true));

      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      _controller.text = draft;
      _controller.selection = TextSelection.collapsed(offset: draft.length);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Message failed to send: $e')));
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
        });
      }
    }
  }

  void _handleFetchedMessages(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final count = docs.length;
    final hasUnreadIncoming = docs.any((doc) {
      final data = doc.data();
      return _isUnreadIncomingMessageForUser(data);
    });

    if (count == _lastMessageCount && !hasUnreadIncoming) return;
    _lastMessageCount = count;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _markIncomingMessagesRead(docs);
      _scrollToBottom();
    });
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 120), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  DateTime? _messageDateTime(Map<String, dynamic> data) {
    final createdAt = data['createdAt'];

    if (createdAt is Timestamp) {
      return createdAt.toDate();
    }

    if (createdAt is DateTime) {
      return createdAt;
    }

    return null;
  }

  bool _isSameDay(DateTime first, DateTime second) {
    return first.year == second.year &&
        first.month == second.month &&
        first.day == second.day;
  }

  String _formatMessageDate(DateTime dateTime) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final messageDay = DateTime(dateTime.year, dateTime.month, dateTime.day);

    if (_isSameDay(messageDay, today)) {
      return 'Today';
    }

    if (_isSameDay(messageDay, today.subtract(const Duration(days: 1)))) {
      return 'Yesterday';
    }

    return DateFormat('MMMM d, y').format(dateTime);
  }

  String _formatMessageTime(DateTime? dateTime) {
    if (dateTime == null) return '';
    return DateFormat('h:mm a').format(dateTime);
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _resolvedMessageDocs(
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snapshot,
  ) {
    final liveDocs = snapshot.data?.docs;
    if (liveDocs != null) {
      return liveDocs;
    }

    return widget.initialMessages;
  }

  Widget _dateSeparator(String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Text(
            label,
            style: GoogleFonts.dmSans(
              color: AppTheme.muted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  Widget _conversationEmptyState() {
    return Center(
      child: Text(
        'Start your Conversation.',
        style: GoogleFonts.dmSans(
          color: AppTheme.muted,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget _bubble({
    required String text,
    required bool isMe,
    String? avatarUrl,
    String? avatarInitials,
    String? metaText,
    String? senderLabel,
  }) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(isMe ? 20 * (1 - value) : -20 * (1 - value), 0),
            child: child,
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment:
              isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (!isMe && senderLabel != null && senderLabel.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 44, bottom: 4),
                child: Text(
                  senderLabel,
                  style: GoogleFonts.dmSans(
                    color: AppTheme.blue,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            Row(
              mainAxisAlignment:
                  isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (!isMe)
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white.withOpacity(0.8)),
                    ),
                    child: _buildMessageAvatar(
                      radius: 16,
                      avatarUrl: avatarUrl ?? '',
                      initials: avatarInitials ?? 'AD',
                    ),
                  ),
                const SizedBox(width: 6),
                Flexible(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOut,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: isMe ? AppTheme.blue : Colors.white,
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(22),
                        topRight: const Radius.circular(22),
                        bottomLeft: Radius.circular(isMe ? 22 : 8),
                        bottomRight: Radius.circular(isMe ? 8 : 22),
                      ),
                      border:
                          isMe
                              ? null
                              : Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.06),
                          blurRadius: 14,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Text(
                      text,
                      style: GoogleFonts.dmSans(
                        color: isMe ? Colors.white : Colors.black87,
                        fontSize: 14,
                        height: 1.4,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (isMe)
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white.withOpacity(0.8)),
                    ),
                    child: _buildMessageAvatar(
                      radius: 16,
                      avatarUrl: avatarUrl ?? '',
                      initials: avatarInitials ?? 'ME',
                    ),
                  ),
              ],
            ),
            if (metaText != null && metaText.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(
                  top: 6,
                  left: isMe ? 0 : 44,
                  right: isMe ? 44 : 0,
                ),
                child: Text(
                  metaText,
                  style: GoogleFonts.dmSans(
                    color: AppTheme.muted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _incomingSenderLabel(String senderId) {
    final adminData = _adminProfileForSender(senderId);
    if (adminData == null) return 'Admin';

    final role = (adminData['role'] ?? '').toString().trim().toLowerCase();
    final lastName = (adminData['lastName'] ?? '').toString().trim();

    if (role == 'main_admin') {
      return 'Admin';
    }

    if (role == 'admin' && lastName.isNotEmpty) {
      return 'Admin / $lastName';
    }

    return 'Admin';
  }

  String _adminAvatarForSender(String senderId) {
    final adminData = _adminProfileForSender(senderId);
    if (adminData == null) return adminAvatarUrl;

    return _readString(adminData, [
      'userPhoto',
      'profile_picture',
      'avatarUrl',
      'userphoto',
      'photoUrl',
    ]);
  }

  Widget _adminHeaderCard(Map<String, dynamic> data) {
    const displayName = 'SOCD';
    final avatarUrl = _readString(data, [
      'userPhoto',
      'profile_picture',
      'userphoto',
      'photoUrl',
    ]);
    final initials = _resolveAvatarInitials(
      data: data,
      fallback: 'AD',
      preferEmail: true,
    );

    return Container(
      key: const ValueKey("content"),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.92),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.65)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF13377C).withOpacity(0.12),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              _buildMessageAvatar(
                radius: 23,
                avatarUrl: avatarUrl,
                initials: initials,
              ),
              Positioned(
                bottom: 2,
                right: 2,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: AppTheme.blue,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  displayName,
                  style: GoogleFonts.dmSans(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: AppTheme.ink,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFE7F0FF),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              "ADMIN",
              style: GoogleFonts.dmSans(
                color: AppTheme.blue,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFF4F8FF), Color(0xFFEAF2FF), Color(0xFFF8FAFC)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Row(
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
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Message",
                            style: GoogleFonts.dmSans(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink,
                            ),
                          ),
                          Text(
                            "Chat Safe Trike Admin",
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
              ),
              SizedBox(height: 104, child: _adminHeaderCard(_adminProfileData)),
              Expanded(
                child: Container(
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.78),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: Colors.white.withOpacity(0.72)),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF12377E).withOpacity(0.08),
                        blurRadius: 24,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child:
                      _messagesRef == null
                          ? (_isBootstrappingConversation
                              ? const Center(
                                child: CircularProgressIndicator(
                                  color: AppTheme.blue,
                                ),
                              )
                              : _conversationEmptyState())
                          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                            stream: _messagesRef!
                                .orderBy('createdAt', descending: false)
                                .snapshots(includeMetadataChanges: true),
                            builder: (context, snapshot) {
                              final docs = _resolvedMessageDocs(snapshot);

                              if (snapshot.hasError) {
                                if (docs.isEmpty) {
                                  return _conversationEmptyState();
                                }

                                return Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Text(
                                      'Unable to load messages.\n${snapshot.error}',
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.dmSans(
                                        color: AppTheme.muted,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                );
                              }

                              if (docs.isNotEmpty) {
                                _handleFetchedMessages(docs);

                                return ListView.builder(
                                  controller: _scrollController,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 18,
                                  ),
                                  physics: const BouncingScrollPhysics(),
                                  itemCount: docs.length,
                                  itemBuilder: (context, index) {
                                    final data = docs[index].data();
                                    final messageDate = _messageDateTime(data);
                                    final previousDate =
                                        index == 0
                                            ? null
                                            : _messageDateTime(
                                              docs[index - 1].data(),
                                            );
                                    final senderId =
                                        (data['senderId'] ?? '').toString();
                                    final text =
                                        (data['text'] ?? '').toString();
                                    final isMe = senderId == userId;
                                    final isLastOutgoing =
                                        isMe && index == docs.length - 1;
                                    final statusText =
                                        isLastOutgoing
                                            ? (docs[index]
                                                    .metadata
                                                    .hasPendingWrites
                                                ? 'Sending...'
                                                : 'Sent')
                                            : null;
                                    final timeText = _formatMessageTime(
                                      messageDate,
                                    );
                                    final metaParts = <String>[
                                      if (timeText.isNotEmpty) timeText,
                                      if (statusText != null &&
                                          statusText.isNotEmpty)
                                        statusText,
                                    ];
                                    final showDateSeparator =
                                        messageDate != null &&
                                        (previousDate == null ||
                                            !_isSameDay(
                                              previousDate,
                                              messageDate,
                                            ));

                                    return Column(
                                      children: [
                                        if (showDateSeparator)
                                          _dateSeparator(
                                            _formatMessageDate(messageDate),
                                          ),
                                        _bubble(
                                          text: text,
                                          isMe: isMe,
                                          avatarUrl:
                                              isMe
                                                  ? userAvatarUrl
                                                  : _adminAvatarForSender(
                                                    senderId,
                                                  ),
                                          avatarInitials:
                                              isMe
                                                  ? _userAvatarInitials()
                                                  : _adminAvatarInitialsForSender(
                                                    senderId,
                                                  ),
                                          metaText: metaParts.join(' - '),
                                          senderLabel:
                                              isMe
                                                  ? null
                                                  : _incomingSenderLabel(
                                                    senderId,
                                                  ),
                                        ),
                                      ],
                                    );
                                  },
                                );
                              }

                              if (snapshot.connectionState ==
                                      ConnectionState.waiting &&
                                  widget.initialMessages.isEmpty &&
                                  widget.initialConversationData == null &&
                                  _isBootstrappingConversation) {
                                return const Center(
                                  child: CircularProgressIndicator(
                                    color: AppTheme.blue,
                                  ),
                                );
                              }

                              return _conversationEmptyState();
                            },
                          ),
                ),
              ),
              Container(
                margin: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.08),
                      blurRadius: 24,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        style: GoogleFonts.dmSans(
                          fontSize: 14,
                          color: AppTheme.ink,
                          fontWeight: FontWeight.w500,
                        ),
                        decoration: InputDecoration(
                          hintText: "Type your message",
                          filled: true,
                          fillColor: _composerFill,
                          hintStyle: GoogleFonts.dmSans(color: AppTheme.muted),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onSubmitted: (_) => _sendMessage(),
                      ),
                    ),
                    const SizedBox(width: 6),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _controller,
                      builder: (context, value, child) {
                        final hasText = value.text.trim().isNotEmpty;

                        return AnimatedScale(
                          scale: hasText || _isSending ? 1 : 0.92,
                          duration: const Duration(milliseconds: 200),
                          child: IconButton.filled(
                            style: IconButton.styleFrom(
                              backgroundColor: AppTheme.blue,
                              foregroundColor: Colors.white,
                            ),
                            icon:
                                _isSending
                                    ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                              Colors.white,
                                            ),
                                      ),
                                    )
                                    : const Icon(Icons.send_rounded),
                            onPressed: _isSending ? null : _sendMessage,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
