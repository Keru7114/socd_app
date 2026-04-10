import 'dart:ui';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:socd_v1/Passenger/home_screen.dart';
import 'package:socd_v1/Passenger/announcement.dart';
import 'package:socd_v1/Passenger/profile_screen.dart';
import 'package:socd_v1/Passenger/report.dart';
import 'package:socd_v1/Passenger/qr_code.dart';
import 'package:socd_v1/theme/app_theme.dart';

class PassengerBottomNavPage extends StatefulWidget {
  const PassengerBottomNavPage({
    super.key,
    this.initialIndex = 0,
  });

  final int initialIndex;

  @override
  State<PassengerBottomNavPage> createState() => _PassengerBottomNavPageState();
}

class _PassengerBottomNavPageState extends State<PassengerBottomNavPage>
    with SingleTickerProviderStateMixin {
  int _currentIndex = 0;
  DateTime _lastViewedAnnouncementAt = DateTime.now();

  late AnimationController _animationController;
  late List<Animation<double>> _iconAnimations;
  late List<Animation<double>> _textAnimations;

  final List<String> _labels = [
    'Home',
    'Report',
    'Scan QR',
    'Announcement',
    'Profile',
  ];

  final List<IconData> _icons = [
    Icons.home_rounded,
    Icons.file_copy_rounded,
    Icons.qr_code_scanner_rounded,
    Icons.campaign_rounded,
    Icons.person_rounded,
  ];

  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();

    _currentIndex = widget.initialIndex.clamp(0, 4);
    if (_currentIndex == 3) {
      _lastViewedAnnouncementAt = DateTime.now();
    }

    _pages = [
      const PassengerHomeScreen(),
      const IncidentReportForm(),
      const QrScannerRatingPage(),
      const AdminPostPage(),
      const ProfileScreen(),
    ];

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _iconAnimations = List.generate(
      5,
      (index) => Tween<double>(begin: 1.0, end: 1.2).animate(
        CurvedAnimation(
          parent: _animationController,
          curve: Interval(
            index * 0.1,
            0.5 + (index * 0.1),
            curve: Curves.elasticOut,
          ),
        ),
      ),
    );

    _textAnimations = List.generate(
      5,
      (index) => Tween<double>(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(
          parent: _animationController,
          curve: Interval(
            index * 0.1,
            0.5 + (index * 0.1),
            curve: Curves.easeOut,
          ),
        ),
      ),
    );

    _animationController.value = 1.0;
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  void _onItemTapped(int index) {
    if (_currentIndex == index) return;

    setState(() {
      _currentIndex = index;
      if (index == 3) {
        _lastViewedAnnouncementAt = DateTime.now();
      }
    });

    _animationController.reset();
    _animationController.forward();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final navBackground =
        isDark ? const Color(0xFF172033) : Colors.white.withOpacity(0.94);
    final borderColor =
        isDark ? Colors.white.withOpacity(0.08) : Colors.white.withOpacity(0.78);

    return Scaffold(
      extendBody: true,
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 400),
        transitionBuilder: (child, animation) {
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.03, 0),
                end: Offset.zero,
              ).animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
              ),
              child: child,
            ),
          );
        },
        child: Container(
          key: ValueKey<int>(_currentIndex),
          child: _pages[_currentIndex],
        ),
      ),

      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(0, 0, 0, 2),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
          decoration: BoxDecoration(
            color: navBackground,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: borderColor),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isDark ? 0.28 : 0.08),
                blurRadius: 28,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List.generate(5, (index) {
                  final isSelected = _currentIndex == index;
                  final isCenterItem = index == 2;
                  final activeColor =
                      isCenterItem ? const Color(0xFF1D4ED8) : AppTheme.blue;

                  return Expanded(
                    child: GestureDetector(
                      onTap: () => _onItemTapped(index),
                      behavior: HitTestBehavior.opaque,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? activeColor.withOpacity(isDark ? 0.20 : 0.10)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AnimatedBuilder(
                              animation: _animationController,
                              builder: (context, child) {
                                final scale = isSelected
                                    ? _iconAnimations[index].value
                                    : 1.0;

                                return Transform.scale(
                                  scale: scale,
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 260),
                                    curve: Curves.easeOutCubic,
                                    width: isCenterItem
                                        ? (isSelected ? 46 : 42)
                                        : (isSelected ? 42 : 38),
                                    height: isCenterItem
                                        ? (isSelected ? 46 : 42)
                                        : (isSelected ? 42 : 38),
                                    decoration: BoxDecoration(
                                      gradient: isSelected
                                          ? LinearGradient(
                                              colors: isCenterItem
                                                  ? const [
                                                      Color(0xFF2563EB),
                                                      Color.fromARGB(255, 0, 0, 0),
                                                    ]
                                                  : const [
                                                      Color(0xFF3B82F6),
                                                      Color.fromARGB(255, 0, 0, 0),
                                                    ],
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                            )
                                          : null,
                                      color: isSelected
                                          ? null
                                          : (isDark
                                              ? const Color(0xFF253047)
                                              : const Color(0xFFF1F5F9)),
                                      shape: BoxShape.circle,
                                      boxShadow: isSelected
                                          ? [
                                              BoxShadow(
                                                color: activeColor.withOpacity(
                                                  0.28,
                                                ),
                                                blurRadius: 16,
                                                offset: const Offset(0, 6),
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Center(
                                          child: Icon(
                                            _icons[index],
                                            color: isSelected
                                                ? Colors.white
                                                : (isDark
                                                    ? Colors.white70
                                                    : AppTheme.muted),
                                            size: isCenterItem ? 20 : 18,
                                          ),
                                        ),
                                        if (index == 3)
                                          Positioned(
                                            top: -2,
                                            right: -2,
                                            child: _AnnouncementBadge(
                                              lastViewedAt:
                                                  _lastViewedAnnouncementAt,
                                              isSelected: isSelected,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 6),
                            AnimatedBuilder(
                              animation: _animationController,
                              builder: (context, child) {
                                final opacity = isSelected
                                    ? _textAnimations[index].value
                                    : 1.0;

                                return Opacity(
                                  opacity: opacity,
                                  child: Text(
                                    _labels[index],
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.dmSans(
                                      fontSize: 11,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                      color: isSelected
                                          ? activeColor
                                          : (isDark
                                              ? const Color.fromARGB(255, 255, 255, 255)
                                              : AppTheme.muted),
                                      letterSpacing: 0.1,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AnnouncementBadge extends StatelessWidget {
  const _AnnouncementBadge({
    required this.lastViewedAt,
    required this.isSelected,
  });

  final DateTime lastViewedAt;
  final bool isSelected;

  DateTime? _readAnnouncementTime(Map<String, dynamic> data) {
    for (final key in ['createdAt', 'timestamp']) {
      final value = data[key];
      if (value is Timestamp) {
        return value.toDate();
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('announcement')
          .orderBy('createdAt', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || isSelected) {
          return const SizedBox();
        }

        final unreadCount = snapshot.data!.docs.where((doc) {
          final data = doc.data() as Map<String, dynamic>;
          final createdAt = _readAnnouncementTime(data);
          return createdAt != null && createdAt.isAfter(lastViewedAt);
        }).length;

        if (unreadCount <= 0) {
          return const SizedBox();
        }

        final label = unreadCount > 9 ? '9+' : unreadCount.toString();

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
          decoration: BoxDecoration(
            color: const Color(0xFFEF4444),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white, width: 1.5),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: GoogleFonts.dmSans(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              height: 1,
            ),
          ),
        );
      },
    );
  }
}
