import 'package:appdemo/mainscreens/login.dart';
import 'package:appdemo/mainscreens/signup.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

class FootballFeveApp extends StatelessWidget {
  const FootballFeveApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'League Track',
      theme: ThemeData(
        fontFamily: 'Roboto',
        useMaterial3: true,
      ),
      home: const WelcomeWrapper(),
    );
  }
}

class WelcomeWrapper extends StatefulWidget {
  const WelcomeWrapper({super.key});

  @override
  State<WelcomeWrapper> createState() => _WelcomeWrapperState();
}

class _WelcomeWrapperState extends State<WelcomeWrapper> {
  bool _checkingLogin = true;

  @override
  void initState() {
    super.initState();

    final user = FirebaseAuth.instance.currentUser;
    Future.delayed(const Duration(milliseconds: 1000), () {
      if (!mounted) return;

      if (user != null) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const LoginPage()),
        );
      } else {
        setState(() {
          _checkingLogin = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingLogin) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    } else {
      return const WelcomeScreen();
    }
  }
}

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  bool _showContent = false;
  late final AnimationController _ballController;

  @override
  void initState() {
    super.initState();

    _ballController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();

    Future.delayed(const Duration(milliseconds: 900), () {
      if (mounted) {
        setState(() {
          _showContent = true;
        });
      }
    });
  }

  @override
  void dispose() {
    _ballController.dispose();
    super.dispose();
  }

  Widget _glowOrb({
    required double left,
    required double top,
    required double size,
    required Color color,
  }) {
    return Positioned(
      left: left,
      top: top,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withOpacity(0.12),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.20),
              blurRadius: 40,
              spreadRadius: 10,
            ),
          ],
        ),
      ),
    );
  }

  Widget _classicButton({
    required String label,
    required VoidCallback onPressed,
  }) {
    return _PressScaleButton(
      onPressed: onPressed,
      child: SizedBox(
        width: double.infinity,
        height: 56,
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.white.withOpacity(0.06),
            foregroundColor: Colors.white,
            elevation: 0,
            shadowColor: Colors.transparent,
            side: BorderSide(color: Colors.white.withOpacity(0.34), width: 1.3),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 17,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  Widget _quoteBlock() {
    return AnimatedOpacity(
      opacity: _showContent ? 1 : 0,
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOut,
      child: AnimatedSlide(
        offset: _showContent ? Offset.zero : const Offset(0, 0.10),
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeOutCubic,
        child: Column(
          children: [
            Text(
              'Football is the art,',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                color: Colors.white.withOpacity(0.88),
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.w500,
                height: 1.35,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'players are the artists.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                color: Colors.white.withOpacity(0.88),
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.w500,
                height: 1.35,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'League Track welcomes the artist in you.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                color: Colors.white.withOpacity(0.70),
                fontWeight: FontWeight.w400,
                height: 1.45,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/foot.jpg',
            fit: BoxFit.cover,
          ),
          Container(
            color: const Color(0xFF020617).withOpacity(0.68),
          ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF020617).withOpacity(0.35),
                  const Color(0xFF0F172A).withOpacity(0.55),
                  const Color(0xFF020617).withOpacity(0.82),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
          _glowOrb(
            left: -50,
            top: 90,
            size: 180,
            color: const Color(0xFF38BDF8),
          ),
          _glowOrb(
            left: 260,
            top: 170,
            size: 140,
            color: const Color(0xFFC4B5FD),
          ),
          _glowOrb(
            left: 40,
            top: 560,
            size: 220,
            color: const Color(0xFF8B5CF6),
          ),
          SafeArea(
            child: SingleChildScrollView(
              child: SizedBox(
                height: MediaQuery.of(context).size.height -
                    MediaQuery.of(context).padding.top,
                child: Column(
                  children: [
                    const SizedBox(height: 48),
                    AnimatedBuilder(
                      animation: _ballController,
                      builder: (context, child) {
                        return Transform.translate(
                          offset: Offset(
                            0,
                            (0.5 - (_ballController.value - 0.5).abs()) * 12,
                          ),
                          child: Transform.rotate(
                            angle: _ballController.value * 6.3,
                            child: child,
                          ),
                        );
                      },
                      child: Container(
                        height: 118,
                        width: 118,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withOpacity(0.08),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.18),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF38BDF8).withOpacity(0.18),
                              blurRadius: 26,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.sports_soccer,
                          size: 68,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 26),
                      child: Column(
                        children: [
                          const FaIcon(
                            FontAwesomeIcons.futbol,
                            size: 18,
                            color: Color(0xFF67E8F9),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'LEAGUE\nTRACK',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 40,
                              fontWeight: FontWeight.bold,
                              color: Colors.white.withOpacity(0.96),
                              letterSpacing: 1.8,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 18),
                          _quoteBlock(),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 30.0),
                      child: AnimatedOpacity(
                        opacity: _showContent ? 1 : 0,
                        duration: const Duration(milliseconds: 750),
                        curve: Curves.easeOut,
                        child: AnimatedSlide(
                          offset:
                              _showContent ? Offset.zero : const Offset(0, 0.12),
                          duration: const Duration(milliseconds: 850),
                          curve: Curves.easeOutCubic,
                          child: Column(
                            children: [
                              _classicButton(
                                label: 'CREATE ACCOUNT',
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          const CreateAccountPage(),
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(height: 16),
                              _classicButton(
                                label: 'LOGIN',
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          const LoginPage(),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 36),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PressScaleButton extends StatefulWidget {
  final VoidCallback? onPressed;
  final Widget child;

  const _PressScaleButton({
    required this.onPressed,
    required this.child,
  });

  @override
  State<_PressScaleButton> createState() => _PressScaleButtonState();
}

class _PressScaleButtonState extends State<_PressScaleButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown:
          widget.onPressed == null ? null : (_) => setState(() => _pressed = true),
      onTapCancel:
          widget.onPressed == null ? null : () => setState(() => _pressed = false),
      onTapUp:
          widget.onPressed == null ? null : (_) => setState(() => _pressed = false),
      onTap: widget.onPressed,
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}