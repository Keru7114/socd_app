import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:socd_v1/Passenger/message.dart';
import 'package:socd_v1/shared/franchise_fields.dart';
import 'package:socd_v1/Passenger/safety_tips.dart';
import 'package:socd_v1/theme/app_theme.dart';
import 'package:url_launcher/url_launcher.dart';

class PassengerHomeScreen extends StatefulWidget {
  const PassengerHomeScreen({super.key});

  @override
  State<PassengerHomeScreen> createState() => _PassengerHomeScreenState();
}

class _PassengerHomeScreenState extends State<PassengerHomeScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;

  late final AnimationController _animationController;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;

  List<String> franchiseList = [];
  List<String> filteredFranchises = [];
  bool _isOpeningSupportMessages = false;
  bool _isLoadingFranchises = false;
  String? _franchiseLoadMessage;

  @override
  void initState() {
    super.initState();
    loadFranchises();

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -0.05),
      end: Offset.zero,
    ).animate(_fadeAnimation);

    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) {
        _removeOverlay();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _focusNode.dispose();
    _animationController.dispose();
    _removeOverlay();
    super.dispose();
  }

  void _removeOverlay() {
    if (_overlayEntry != null) {
      _overlayEntry?.remove();
      _overlayEntry = null;
    }
    _animationController.reset();
  }

  bool _hasFranchiseNumber(Map<String, dynamic> data) {
    return readFranchiseNumber(data).isNotEmpty;
  }

  void _refreshFranchiseSuggestions(String value) {
    final search = value.trim().toLowerCase();
    filteredFranchises =
        search.isEmpty
            ? List<String>.from(franchiseList)
            : franchiseList
                .where((item) => item.toLowerCase().contains(search))
                .toList();
  }

  void _openFranchiseSuggestions([String? value]) {
    _refreshFranchiseSuggestions(value ?? _searchController.text);

    _removeOverlay();
    _showOverlay();
  }

  Future<void> loadFranchises() async {
    if (_isLoadingFranchises) return;

    if (mounted) {
      setState(() {
        _isLoadingFranchises = true;
      });
    }

    try {
      final snapshot =
          await FirebaseFirestore.instance
              .collection('users')
              .where('role', isEqualTo: 'driver')
              .get();
      final driverDocs = snapshot.docs.toList();
      final sourceDocs =
          driverDocs.where((doc) => _hasFranchiseNumber(doc.data())).toList();

      franchiseList =
          sourceDocs
              .map((doc) => readFranchiseNumber(doc.data()))
              .where((item) => item.isNotEmpty)
              .toSet()
              .toList()
            ..sort();

      debugPrint(
        'PassengerHomeScreen.loadFranchises -> driverDocs: ${sourceDocs.length}, franchises: ${franchiseList.length}',
      );

      _franchiseLoadMessage =
          franchiseList.isNotEmpty
              ? null
              : driverDocs.isEmpty
              ? 'Found 0 driver documents in users.'
              : 'Found ${driverDocs.length} driver document(s), but none has a franchiseNumber.';
    } catch (e) {
      debugPrint('Error loading franchises: $e');
      _franchiseLoadMessage = 'Unable to load franchises: $e';
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingFranchises = false;
        });
      }

      if (_focusNode.hasFocus) {
        _openFranchiseSuggestions();
      }
    }
  }

  Future<void> _showFranchiseInfoDialog(String franchiseNumber) async {
    final snapshot =
        await FirebaseFirestore.instance
            .collection('users')
            .where('role', isEqualTo: 'driver')
            .get();
    final sourceDocs =
        snapshot.docs.where((doc) => _hasFranchiseNumber(doc.data())).toList();

    final matchingDocs =
        sourceDocs.where((doc) {
          final value = readFranchiseNumber(doc.data());
          return value.toLowerCase() == franchiseNumber.toLowerCase();
        }).toList();

    if (matchingDocs.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No information found for $franchiseNumber')),
      );
      return;
    }

    final data = matchingDocs.first.data();
    final vehicleType = data['makeType'] ?? 'Not specified';
    final plateNumber = data['plateNumber'] ?? 'N/A';

    DateTime? parseDate(String? value) {
      if (value == null) return null;
      try {
        final parts = value.split('/');
        if (parts.length != 3) return null;
        final day = int.parse(parts[0]);
        final month = int.parse(parts[1]);
        final year = int.parse(parts[2]);
        return DateTime(year, month, day);
      } catch (_) {
        return null;
      }
    }

    final franchiseExpiry = parseDate(readFranchiseExpiry(data));
    final status =
        franchiseExpiry != null
            ? franchiseExpiry.isBefore(DateTime.now())
                ? 'Expired'
                : 'Valid'
            : 'N/A';

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) {
        final statusColor = _franchiseStatusColor(status);
        final statusBackground = statusColor.withOpacity(0.12);
        final validUntil = _formatFranchiseDate(franchiseExpiry);

        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 24,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(32),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0F172A).withOpacity(0.18),
                  blurRadius: 32,
                  offset: const Offset(0, 18),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(32),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(22, 20, 16, 20),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0xFF07112D),
                            Color(0xFF12377E),
                            Color(0xFF0EA5E9),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.14),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: const Icon(
                              Icons.verified_user_rounded,
                              color: Colors.white,
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Franchise Info',
                                  style: GoogleFonts.dmSans(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  franchiseNumber,
                                  style: GoogleFonts.dmSans(
                                    color: Colors.white.withOpacity(0.92),
                                    fontSize: 14.2,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Public verification details from Safe Trike.',
                                  style: GoogleFonts.dmSans(
                                    color: Colors.white.withOpacity(0.82),
                                    fontSize: 12.4,
                                    height: 1.4,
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
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FBFF),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(
                                color: const Color(0xFFD7E2F1),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _buildFranchiseSummaryCard(
                                    icon: Icons.shield_rounded,
                                    label: 'Status',
                                    value: status,
                                    valueColor: statusColor,
                                    accentColor: statusBackground,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildFranchiseSummaryCard(
                                    icon: Icons.event_available_rounded,
                                    label: 'Valid Until',
                                    value: validUntil,
                                    valueColor: AppTheme.ink,
                                    accentColor: const Color(0xFFE7F0FF),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          _buildFranchiseDetailCard(
                            icon: Icons.confirmation_number_rounded,
                            label: 'Franchise Number',
                            value: franchiseNumber,
                          ),
                          const SizedBox(height: 12),
                          _buildFranchiseDetailCard(
                            icon: Icons.two_wheeler_rounded,
                            label: 'Make Type',
                            value: vehicleType.toString(),
                          ),
                          const SizedBox(height: 12),
                          _buildFranchiseDetailCard(
                            icon: Icons.pin_outlined,
                            label: 'Plate Number',
                            value: plateNumber.toString(),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE7F0FF),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Icon(
                                    Icons.info_outline_rounded,
                                    color: AppTheme.blue,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'This information is shared for public franchise verification only. Personal driver or operator details are not displayed.',
                                    style: GoogleFonts.dmSans(
                                      fontSize: 12.4,
                                      color: AppTheme.muted,
                                      height: 1.45,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: () => Navigator.pop(context),
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size.fromHeight(52),
                                backgroundColor: AppTheme.blue,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18),
                                ),
                              ),
                              child: Text(
                                'Close',
                                style: GoogleFonts.dmSans(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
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

  Color _franchiseStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'valid':
        return const Color(0xFF16A34A);
      case 'expired':
        return const Color(0xFFDC2626);
      default:
        return AppTheme.muted;
    }
  }

  String _formatFranchiseDate(DateTime? date) {
    if (date == null) return 'N/A';
    return '${date.month}/${date.day}/${date.year}';
  }

  Widget _buildFranchiseSummaryCard({
    required IconData icon,
    required String label,
    required String value,
    required Color valueColor,
    required Color accentColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: accentColor,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: valueColor, size: 20),
          ),
          const SizedBox(height: 12),
          Text(
            label,
            style: GoogleFonts.dmSans(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.muted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: GoogleFonts.dmSans(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFranchiseDetailCard({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withOpacity(0.04),
            blurRadius: 14,
            offset: const Offset(0, 8),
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
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(icon, color: AppTheme.blue, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.dmSans(
                    fontSize: 11.6,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.muted,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: GoogleFonts.dmSans(
                    fontSize: 14.2,
                    fontWeight: FontWeight.w800,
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

  Future<String> _fetchFirstName() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return 'Passenger';

    final snapshot =
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();

    final data = snapshot.data();
    if (data == null || data['role'] != 'passenger') return 'Passenger';
    return (data['firstName'] ?? 'Passenger').toString();
  }

  int _chatUnreadCounter(Map<String, dynamic>? data) {
    final unreadValue = data?['unreadForUser'];
    if (unreadValue is num) return unreadValue.toInt();
    return int.tryParse('${unreadValue ?? 0}') ?? 0;
  }

  bool _isUnreadIncomingMessage({
    required Map<String, dynamic> data,
    required String currentUserId,
  }) {
    if (data['isRead'] == true) return false;

    final receiverId = (data['receiverId'] ?? '').toString();
    if (receiverId.isNotEmpty) {
      return receiverId == currentUserId;
    }

    final receiverIds = data['receiverIds'];
    if (receiverIds is Iterable) {
      for (final value in receiverIds) {
        if (value?.toString() == currentUserId) {
          return true;
        }
      }
    }

    final senderId = (data['senderId'] ?? '').toString();
    return senderId.isNotEmpty && senderId != currentUserId;
  }

  Future<void> _markSupportMessagesRead(
    String currentUserId, {
    Map<String, dynamic>? prefetchedConversationData,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> prefetchedMessages =
        const [],
  }) async {
    final conversationRef = FirebaseFirestore.instance
        .collection('chats')
        .doc(supportConversationIdForUser(currentUserId));

    Map<String, dynamic>? conversationData = prefetchedConversationData;
    if (conversationData == null) {
      final conversationSnapshot = await conversationRef.get();
      if (!conversationSnapshot.exists) return;
      conversationData = conversationSnapshot.data();
    }

    final batch = FirebaseFirestore.instance.batch();
    var hasUnreadIncoming = false;

    final messageDocs =
        prefetchedMessages.isNotEmpty
            ? prefetchedMessages
            : (await conversationRef.collection('messages').get()).docs;

    for (final doc in messageDocs) {
      if (_isUnreadIncomingMessage(
        data: doc.data(),
        currentUserId: currentUserId,
      )) {
        hasUnreadIncoming = true;
        batch.update(doc.reference, {'isRead': true});
      }
    }

    if (hasUnreadIncoming || _chatUnreadCounter(conversationData) > 0) {
      batch.update(conversationRef, {
        'unreadForUser': 0,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    if (hasUnreadIncoming || _chatUnreadCounter(conversationData) > 0) {
      await batch.commit();
    }
  }

  Future<void> _openSupportMessages({
    Map<String, dynamic>? prefetchedConversationData,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> prefetchedMessages =
        const [],
  }) async {
    if (_isOpeningSupportMessages) return;

    final currentUser = FirebaseAuth.instance.currentUser;
    if (!mounted) return;

    final navigation = Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (context) => ChatAdminScreen(
              initialConversationData: prefetchedConversationData,
              initialMessages: prefetchedMessages,
            ),
      ),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (mounted) {
        setState(() {
          _isOpeningSupportMessages = true;
        });
      }

      if (currentUser != null) {
        try {
          await _markSupportMessagesRead(
            currentUser.uid,
            prefetchedConversationData: prefetchedConversationData,
            prefetchedMessages: prefetchedMessages,
          );
        } catch (_) {}
      }
    });

    try {
      await navigation;
    } finally {
      if (mounted) {
        setState(() {
          _isOpeningSupportMessages = false;
        });
      }
    }
  }

  Widget _buildMessageShortcut() {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.idTokenChanges(),
      builder: (context, authSnapshot) {
        final currentUser = authSnapshot.data;
        if (currentUser == null) {
          return _messageShortcutButton(unreadCount: 0);
        }

        final conversationRef = FirebaseFirestore.instance
            .collection('chats')
            .doc(supportConversationIdForUser(currentUser.uid));

        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: conversationRef.snapshots(),
          builder: (context, conversationSnapshot) {
            final fallbackUnreadCount = _chatUnreadCounter(
              conversationSnapshot.data?.data(),
            );

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: conversationRef.collection('messages').snapshots(),
              builder: (context, messagesSnapshot) {
                final docs =
                    messagesSnapshot.data?.docs ??
                    <QueryDocumentSnapshot<Map<String, dynamic>>>[];
                final unreadFromMessages =
                    docs.where((doc) {
                      return _isUnreadIncomingMessage(
                        data: doc.data(),
                        currentUserId: currentUser.uid,
                      );
                    }).length;
                final unreadCount =
                    unreadFromMessages > fallbackUnreadCount
                        ? unreadFromMessages
                        : fallbackUnreadCount;

                return _messageShortcutButton(
                  unreadCount: _isOpeningSupportMessages ? 0 : unreadCount,
                  prefetchedConversationData: conversationSnapshot.data?.data(),
                  prefetchedMessages: docs,
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _messageShortcutButton({
    required int unreadCount,
    Map<String, dynamic>? prefetchedConversationData,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> prefetchedMessages =
        const [],
  }) {
    final badgeLabel = unreadCount > 99 ? '99+' : unreadCount.toString();

    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap:
          () => _openSupportMessages(
            prefetchedConversationData: prefetchedConversationData,
            prefetchedMessages: prefetchedMessages,
          ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.12),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withOpacity(0.12)),
        ),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(
                  Icons.chat_bubble_outline_rounded,
                  color: Colors.white,
                  size: 22,
                ),
                if (unreadCount > 0)
                  Positioned(
                    top: -8,
                    right: -12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 18,
                        minHeight: 18,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: Colors.white, width: 1.4),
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
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Message',
              style: GoogleFonts.dmSans(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    const horizontalPadding = 18.0;
    const heroTopSpacing = 5.0;
    final heroHeight = screenWidth < 360 ? 276.0 : 252.0;

    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: Stack(
        children: [
          Positioned(
            top: -120,
            right: -70,
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.cyan.withOpacity(0.10),
              ),
            ),
          ),
          Positioned(
            top: 260,
            left: -90,
            child: Container(
              width: 190,
              height: 190,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.blue.withOpacity(0.08),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Stack(
              children: [
                RefreshIndicator(
                  color: AppTheme.blue,
                  onRefresh: loadFranchises,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            horizontalPadding,
                            heroTopSpacing + heroHeight + 18,
                            horizontalPadding,
                            24,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSearchCard(),
                              const SizedBox(height: 20),
                              _sectionTitle(
                                'Safety Tips',
                                'Travel smarter with quick reminders.',
                              ),
                              const SizedBox(height: 12),
                              _buildSafetyCard(),
                              const SizedBox(height: 20),
                              _sectionTitle(
                                'Emergency Hotlines',
                                'Reach help fast when you need it.',
                              ),
                              const SizedBox(height: 12),
                              _buildHotlinesCard(),
                              const SizedBox(height: 120),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  top: heroTopSpacing,
                  left: horizontalPadding,
                  right: horizontalPadding,
                  child: SizedBox(
                    height: heroHeight,
                    child: _buildHeroSection(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
      decoration: AppTheme.glassPanel(
        colors: const [Color(0xFF0B1538), Color(0xFF12377E), Color(0xFF0EA5E9)],
        radius: 30,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(0),
                  child: Image.asset('assets/sf_logo.png'),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: FutureBuilder<String>(
                  future: _fetchFirstName(),
                  builder: (context, snapshot) {
                    final name = snapshot.data ?? 'Passenger';
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Welcome back,',
                          style: GoogleFonts.dmSans(
                            color: Colors.white.withOpacity(0.8),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.dmSans(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              _buildMessageShortcut(),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            'Search verified franchise numbers, stay updated, and keep emergency help within reach.',
            style: GoogleFonts.dmSans(
              color: Colors.white.withOpacity(0.84),
              fontSize: 14,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _heroInfoPill(
                  Icons.verified_outlined,
                  'Verified franchise check',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _heroInfoPill(
                  Icons.phone_in_talk_outlined,
                  'Emergency contacts',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroInfoPill(IconData icon, String text) {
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
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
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

  Widget _buildSearchCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppTheme.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Franchise Search',
            style: GoogleFonts.dmSans(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Type a franchise number like O-123 to quickly verify public franchise information.',
            style: GoogleFonts.dmSans(
              fontSize: 13.5,
              color: AppTheme.muted,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 18),
          CompositedTransformTarget(
            link: _layerLink,
            child: TextField(
              focusNode: _focusNode,
              controller: _searchController,
              onTap: () {
                if (franchiseList.isEmpty && !_isLoadingFranchises) {
                  loadFranchises();
                }
                _openFranchiseSuggestions();
              },
              onChanged: (value) {
                if (value.trim().isNotEmpty &&
                    franchiseList.isEmpty &&
                    !_isLoadingFranchises) {
                  loadFranchises();
                }
                _openFranchiseSuggestions(value);
                setState(() {});
              },
              style: GoogleFonts.dmSans(
                color: AppTheme.ink,
                fontWeight: FontWeight.w600,
                fontSize: 14.5,
              ),
              decoration: InputDecoration(
                hintText: 'Search franchise number',
                filled: true,
                fillColor: const Color(0xFFF8FBFF),
                contentPadding: const EdgeInsets.symmetric(vertical: 18),
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_searchController.text.isNotEmpty)
                      IconButton(
                        onPressed: () {
                          _searchController.clear();
                          _openFranchiseSuggestions('');
                          setState(() {});
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFD7E2F1)),
                        ),
                        child: Icon(
                          _overlayEntry == null
                              ? Icons.keyboard_arrow_down_rounded
                              : Icons.keyboard_arrow_up_rounded,
                          color: AppTheme.muted,
                        ),
                      ),
                    ),
                  ],
                ),
                suffixIconConstraints: const BoxConstraints(minWidth: 0),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showOverlay() {
    final width = MediaQuery.of(context).size.width - 56;

    _overlayEntry = OverlayEntry(
      builder:
          (context) => Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  onTap: () {
                    _focusNode.unfocus();
                    _removeOverlay();
                  },
                  behavior: HitTestBehavior.translucent,
                  child: const SizedBox(),
                ),
              ),
              Positioned(
                width: width,
                child: CompositedTransformFollower(
                  link: _layerLink,
                  offset: const Offset(0, 72),
                  showWhenUnlinked: false,
                  child: FadeTransition(
                    opacity: _fadeAnimation,
                    child: SlideTransition(
                      position: _slideAnimation,
                      child: Material(
                        color: Colors.transparent,
                        child: Container(
                          constraints: const BoxConstraints(maxHeight: 320),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FBFF),
                            borderRadius: BorderRadius.circular(26),
                            border: Border.all(color: AppTheme.line),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(
                                  0xFF0F172A,
                                ).withOpacity(0.10),
                                blurRadius: 26,
                                offset: const Offset(0, 14),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  16,
                                  16,
                                  14,
                                ),
                                decoration: const BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(color: AppTheme.line),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFE7F0FF),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: const Icon(
                                        Icons.travel_explore_rounded,
                                        color: AppTheme.blue,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Franchise Directory',
                                            style: GoogleFonts.dmSans(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w800,
                                              color: AppTheme.ink,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Tap a result to view public franchise details.',
                                            style: GoogleFonts.dmSans(
                                              fontSize: 11.8,
                                              fontWeight: FontWeight.w500,
                                              color: AppTheme.muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        border: Border.all(
                                          color: const Color(0xFFD7E2F1),
                                        ),
                                      ),
                                      child: Text(
                                        _isLoadingFranchises
                                            ? '...'
                                            : '${filteredFranchises.length}',
                                        style: GoogleFonts.dmSans(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                          color: AppTheme.blue,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child:
                                    _isLoadingFranchises
                                        ? _buildFranchiseOverlayState(
                                          icon: Icons.hourglass_top_rounded,
                                          title: 'Loading franchises',
                                          subtitle:
                                              'We are gathering the latest franchise numbers for you.',
                                          isLoading: true,
                                        )
                                        : filteredFranchises.isEmpty
                                        ? _buildFranchiseOverlayState(
                                          icon:
                                              _searchController.text
                                                      .trim()
                                                      .isEmpty
                                                  ? Icons.inbox_rounded
                                                  : Icons.search_off_rounded,
                                          title:
                                              _searchController.text
                                                      .trim()
                                                      .isEmpty
                                                  ? 'No franchises available'
                                                  : 'No match found',
                                          subtitle:
                                              _searchController.text
                                                      .trim()
                                                      .isEmpty
                                                  ? (_franchiseLoadMessage ??
                                                      'No franchise numbers are available right now.')
                                                  : 'Try a different franchise number or check your spelling.',
                                        )
                                        : ListView.builder(
                                          padding: const EdgeInsets.fromLTRB(
                                            12,
                                            12,
                                            12,
                                            14,
                                          ),
                                          itemCount: filteredFranchises.length,
                                          itemBuilder: (context, index) {
                                            final item =
                                                filteredFranchises[index];
                                            return InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                              onTap: () {
                                                _searchController.text = item;
                                                _focusNode.unfocus();
                                                _removeOverlay();
                                                Future.delayed(
                                                  const Duration(
                                                    milliseconds: 100,
                                                  ),
                                                  () =>
                                                      _showFranchiseInfoDialog(
                                                        item,
                                                      ),
                                                );
                                              },
                                              child: Container(
                                                margin: EdgeInsets.only(
                                                  bottom:
                                                      index ==
                                                              filteredFranchises
                                                                      .length -
                                                                  1
                                                          ? 0
                                                          : 10,
                                                ),
                                                padding: const EdgeInsets.all(
                                                  14,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: Colors.white,
                                                  borderRadius:
                                                      BorderRadius.circular(20),
                                                  border: Border.all(
                                                    color: const Color(
                                                      0xFFE2E8F0,
                                                    ),
                                                  ),
                                                  boxShadow: [
                                                    BoxShadow(
                                                      color: const Color(
                                                        0xFF0F172A,
                                                      ).withOpacity(0.04),
                                                      blurRadius: 16,
                                                      offset: const Offset(
                                                        0,
                                                        10,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                child: Row(
                                                  children: [
                                                    Container(
                                                      width: 44,
                                                      height: 44,
                                                      decoration: BoxDecoration(
                                                        color: const Color(
                                                          0xFFE7F0FF,
                                                        ),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              16,
                                                            ),
                                                      ),
                                                      child: const Icon(
                                                        Icons
                                                            .local_taxi_rounded,
                                                        color: AppTheme.blue,
                                                        size: 22,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 14),
                                                    Expanded(
                                                      child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          _highlightMatch(item),
                                                          const SizedBox(
                                                            height: 4,
                                                          ),
                                                          Text(
                                                            'Tap to view franchise details',
                                                            style:
                                                                GoogleFonts.dmSans(
                                                                  fontSize:
                                                                      11.8,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                  color:
                                                                      AppTheme
                                                                          .muted,
                                                                ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                    const SizedBox(width: 10),
                                                    Container(
                                                      width: 34,
                                                      height: 34,
                                                      decoration: BoxDecoration(
                                                        color: const Color(
                                                          0xFFF8FAFC,
                                                        ),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              12,
                                                            ),
                                                      ),
                                                      child: const Icon(
                                                        Icons
                                                            .arrow_outward_rounded,
                                                        size: 18,
                                                        color: AppTheme.muted,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
    );

    Overlay.of(context).insert(_overlayEntry!);
    _animationController.forward(from: 0);
  }

  Widget _buildFranchiseOverlayState({
    required IconData icon,
    required String title,
    required String subtitle,
    bool isLoading = false,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFD7E2F1)),
              ),
              child:
                  isLoading
                      ? const Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.3,
                            color: AppTheme.blue,
                          ),
                        ),
                      )
                      : Icon(icon, color: AppTheme.blue, size: 24),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: GoogleFonts.dmSans(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppTheme.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: GoogleFonts.dmSans(
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                color: AppTheme.muted,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _highlightMatch(String text) {
    final query = _searchController.text;

    if (query.isEmpty) {
      return Text(
        text,
        style: GoogleFonts.dmSans(
          color: AppTheme.ink,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final startIndex = lowerText.indexOf(lowerQuery);

    if (startIndex == -1) {
      return Text(
        text,
        style: GoogleFonts.dmSans(
          color: AppTheme.ink,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    final endIndex = startIndex + query.length;

    return RichText(
      text: TextSpan(
        style: GoogleFonts.dmSans(
          color: AppTheme.ink,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        children: [
          TextSpan(text: text.substring(0, startIndex)),
          TextSpan(
            text: text.substring(startIndex, endIndex),
            style: GoogleFonts.dmSans(
              color: AppTheme.blue,
              fontWeight: FontWeight.w700,
            ),
          ),
          TextSpan(text: text.substring(endIndex)),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, String subtitle) {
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

  Widget _buildSafetyCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppTheme.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.29,
          child: const SafetyTipsCarousel(),
        ),
      ),
    );
  }

  Widget _buildHotlinesCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppTheme.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        children: [
          _hotlineTile('SOCD', '09123456789', 'assets/socdLogo.png'),
          _hotlineTile('PNP', '09123456789', 'assets/pnpLogo.png'),
          _hotlineTile('CDRRMO', '09123456789', 'assets/cdrrmoLogo.png'),
        ],
      ),
    );
  }

  Widget _hotlineTile(String title, String number, String iconAsset) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE8EDF5)),
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Image.asset(iconAsset, fit: BoxFit.contain),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.dmSans(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: AppTheme.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  number,
                  style: GoogleFonts.dmSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.muted,
                  ),
                ),
              ],
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _confirmCall(title, number),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFE8F5E9),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.call_rounded, color: Colors.green),
            ),
          ),
        ],
      ),
    );
  }

  void _confirmCall(String title, String number) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: Text(
            'Confirm Call',
            style: GoogleFonts.dmSans(
              fontWeight: FontWeight.w700,
              color: AppTheme.ink,
            ),
          ),
          content: Text(
            'Do you want to call $title at $number?',
            style: GoogleFonts.dmSans(fontSize: 14, color: AppTheme.muted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                'Cancel',
                style: GoogleFonts.dmSans(
                  color: AppTheme.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                _makePhoneCall(number);
              },
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(88, 42),
                backgroundColor: AppTheme.blue,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text('Call'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _makePhoneCall(String number) async {
    final phoneUri = Uri(
      scheme: 'tel',
      path: number.replaceAll(RegExp(r'[^0-9+]'), ''),
    );

    if (await canLaunchUrl(phoneUri)) {
      await launchUrl(phoneUri);
    } else if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not launch dialer')));
    }
  }
}
