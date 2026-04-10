import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:socd_v1/Driver/home_screen.dart';
import 'package:socd_v1/Driver/announcement.dart';
import 'package:socd_v1/Driver/profile_screen.dart';
import 'package:socd_v1/theme/app_theme.dart';

class DriverBottomNavPage extends StatefulWidget {
  const DriverBottomNavPage({
    super.key,
    this.initialIndex = 0,
  });

  final int initialIndex;

  @override
  State<DriverBottomNavPage> createState() => _DriverBottomNavPageState();
}

class _DriverBottomNavPageState extends State<DriverBottomNavPage>
    with SingleTickerProviderStateMixin {
  int _currentIndex = 0;

  late AnimationController _animationController;
  late List<Animation<double>> _iconAnimations;
  late List<Animation<double>> _textAnimations;

  final List<String> _labels = ['Home', 'Announcement', 'Profile'];

  final List<IconData> _icons = [
    Icons.home_rounded,
    Icons.campaign_rounded,
    Icons.person_rounded,
  ];

  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();

    _currentIndex = widget.initialIndex.clamp(0, 2);

    _pages = [
      const DriverHomePage(),
      const DriverAdminPostPage(),
      const DriverProfilePage(),
    ];

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _iconAnimations = List.generate(
      3,
      (index) => Tween<double>(begin: 1.0, end: 1.2).animate(
        CurvedAnimation(
          parent: _animationController,
          curve: Interval(
            index * 0.15,
            0.5 + (index * 0.15),
            curve: Curves.elasticOut,
          ),
        ),
      ),
    );

    _textAnimations = List.generate(
      3,
      (index) => Tween<double>(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(
          parent: _animationController,
          curve: Interval(
            index * 0.15,
            0.5 + (index * 0.15),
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
    });

    _animationController.reset();
    _animationController.forward();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final navBackground =
        isDark ? const Color(0xFF261C1A) : Colors.white.withOpacity(0.94);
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
        minimum: const EdgeInsets.fromLTRB(0, 0, 0, 0),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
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
                children: List.generate(3, (index) {
                  final isSelected = _currentIndex == index;

                  return Expanded(
                    child: GestureDetector(
                      onTap: () => _onItemTapped(index),
                      behavior: HitTestBehavior.opaque,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color.fromARGB(255, 26, 72, 255).withOpacity(isDark ? 0.18 : 0.10)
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
                                    width: isSelected ? 46 : 42,
                                    height: isSelected ? 46 : 42,
                                    decoration: BoxDecoration(
                                      gradient: isSelected
                                          ? const LinearGradient(
                                              colors: [
                                                  Color(0xFF2563EB),
                                                  Color(0xFF0EA5E9),
                                              ],
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                            )
                                          : null,
                                      color: isSelected
                                          ? null
                                          : (isDark
                                              ? const Color(0xFF3B302C)
                                              : const Color(0xFFF8FAFC)),
                                      shape: BoxShape.circle,
                                      boxShadow: isSelected
                                          ? [
                                              BoxShadow(
                                                color: const Color.fromARGB(255, 26, 37, 255).withOpacity(
                                                  0.26,
                                                ),
                                                blurRadius: 16,
                                                offset: const Offset(0, 6),
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: Icon(
                                      _icons[index],
                                      color: isSelected
                                          ? Colors.white
                                          : (isDark
                                              ? Colors.white70
                                              : AppTheme.muted),
                                      size: 18,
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
                                          ? const Color.fromARGB(255, 26, 41, 255)
                                          : (isDark
                                              ? Colors.white60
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
