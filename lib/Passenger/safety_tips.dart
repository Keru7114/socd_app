import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class SafetyTipsCarousel extends StatefulWidget {
  const SafetyTipsCarousel({super.key});

  @override
  State<SafetyTipsCarousel> createState() => _SafetyTipsCarouselState();
}

class _SafetyTipsCarouselState extends State<SafetyTipsCarousel> {
  late PageController _controller;
  int _currentPage = 1; // Start at 1 because of duplicate first item
  Timer? _timer;

  final List<Map<String, String>> tips = [
    {"image": "assets/safety1.jpg", "text": "Secure"},
    {"image": "assets/safety2.jpg", "text": "Keep safe"},
    {"image": "assets/safety3.jpg", "text": "Observe"},
  ];

  late final List<Map<String, String>> loopTips;

  @override
  void initState() {
    super.initState();

    // Create loop with duplicates at start/end
    loopTips = [
      tips.last, // duplicate last at start
      ...tips,
      tips.first, // duplicate first at end
    ];

    _controller = PageController(initialPage: _currentPage, viewportFraction: 0.6);

    // Add listener to rebuild for smooth scaling
    _controller.addListener(() {
      setState(() {});
    });

    // Auto-scroll timer
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      _currentPage++;
      _controller
          .animateToPage(
            _currentPage,
            duration: const Duration(milliseconds: 1000),
            curve: Curves.easeInOut,
          )
          .then((_) {
        // Reset position instantly after reaching duplicate end
        if (_currentPage >= loopTips.length - 1) {
          _controller.jumpToPage(1);
          _currentPage = 1;
        }
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final h = constraints.maxHeight;
        final w = constraints.maxWidth;

        return Column(
          children: [
            Flexible(
              flex: 20,
              child: PageView.builder(
                controller: _controller,
                itemCount: loopTips.length,
                onPageChanged: (index) {
                  _currentPage = index;

                  // Smooth infinite loop adjustment
                  if (index == 0) {
                    Future.delayed(const Duration(milliseconds: 1000), () {
                      _controller.jumpToPage(loopTips.length - 2);
                      _currentPage = loopTips.length - 2;
                      setState(() {});
                    });
                  } else if (index == loopTips.length - 1) {
                    Future.delayed(const Duration(milliseconds: 1000), () {
                      _controller.jumpToPage(1);
                      _currentPage = 1;
                      setState(() {});
                    });
                  }
                },
                itemBuilder: (context, index) {
                  double page = 0;
                  try {
                    page = _controller.page ?? _controller.initialPage.toDouble();
                  } catch (_) {
                    page = _currentPage.toDouble();
                  }

                  double scale = 1 - (page - index).abs() * 0.2;
                  scale = scale.clamp(0.8, 1.0);

                  final tip = loopTips[index];
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildImageCard(
                        imagePath: tip["image"]!,
                        scale: scale,
                        height: h,
                        width: w,
                      ),
                      Flexible(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                              horizontal: w * 0.05, vertical: h * 0.05),
                          child: SingleChildScrollView(
                            child: Text(
                              tip["text"]!,
                              textAlign: TextAlign.center,
                              style: GoogleFonts.lora(
                                color: Colors.black,
                                fontSize: (h * 0.04).clamp(14, 18),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            Flexible(
              flex: 1,
              child: _buildIndicators(h),
            ),
          ],
        );
      },
    );
  }

  Widget _buildIndicators(double h) {
    int activeIndex = (_currentPage - 1) % tips.length;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(tips.length, (index) {
        bool isActive = activeIndex == index;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 500),
          margin: EdgeInsets.symmetric(horizontal: h * 0.01),
          width: isActive ? h * 0.08 : h * 0.03,
          height: h * 0.02,
          decoration: BoxDecoration(
            color: isActive ? Colors.deepPurpleAccent : const Color.fromARGB(255, 16, 16, 84),
            borderRadius: BorderRadius.circular(h * 0.01),
          ),
        );
      }),
    );
  }

  Widget _buildImageCard({
    required String imagePath,
    required double scale,
    required double height,
    required double width,
  }) {
    return TweenAnimationBuilder(
      tween: Tween<double>(begin: scale, end: scale),
      duration: const Duration(milliseconds: 500),
      builder: (context, double value, child) {
        return Transform.scale(
          scale: value,
          child: Container(
            margin: EdgeInsets.symmetric(horizontal: width * 0.01, vertical: height * 0.02),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                height: height * 0.9,
                width: width * 0.9,
                child: Image.asset(
                  imagePath,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
