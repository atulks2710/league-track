import 'dart:math';

import 'package:appdemo/mainscreens/password.dart';
import 'package:emailjs/emailjs.dart' as emailjs;
import 'package:flutter/material.dart';

class OtpScreen extends StatefulWidget {
  final String name;
  final String email;

  const OtpScreen({
    super.key,
    required this.name,
    required this.email,
  });

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen>
    with TickerProviderStateMixin {
  final TextEditingController otpController = TextEditingController();

  late String generatedOtp;

  bool _isSending = false;
  bool _isVerifying = false;
  bool _showContent = false;
  bool _buttonPressed = false;

  late AnimationController _ballController;
  late AnimationController _floatController;
  late AnimationController _pulseController;
  late AnimationController _bgController;

  @override
  void initState() {
    super.initState();

    _ballController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();

    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _bgController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..repeat(reverse: true);

    Future.delayed(const Duration(milliseconds: 350), () {
      if (mounted) {
        setState(() {
          _showContent = true;
        });
      }
    });

    sendOtpEmail();
  }

  @override
  void dispose() {
    otpController.dispose();
    _ballController.dispose();
    _floatController.dispose();
    _pulseController.dispose();
    _bgController.dispose();
    super.dispose();
  }

  Future<void> sendOtpEmail() async {
    generatedOtp = (100000 + Random().nextInt(900000)).toString();

    setState(() {
      _isSending = true;
    });

    try {
      await emailjs.send(
        'service_9ojkv3l',
        'template_un7c23a',
        {
          'user_email': widget.email,
          'otp': generatedOtp,
        },
        emailjs.Options(
          publicKey: 'bYv_H53zyOb-fGEWC',
          privateKey: 'm92CTminxfAAdBuTnmpdS',
        ),
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('OTP sent to Gmail'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint("EMAILJS ERROR: $e");

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to send OTP\n$e',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    }

    if (mounted) {
      setState(() {
        _isSending = false;
      });
    }
  }

  Future<void> verifyOtp() async {
    FocusScope.of(context).unfocus();

    setState(() {
      _isVerifying = true;
      _buttonPressed = true;
    });

    await Future.delayed(const Duration(milliseconds: 250));

    if (mounted) {
      setState(() {
        _buttonPressed = false;
      });
    }

    await Future.delayed(const Duration(seconds: 1));

    if (otpController.text.trim() == generatedOtp) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('OTP verified successfully'),
            backgroundColor: Colors.green,
          ),
        );

        Navigator.pushReplacement(
          context,
          PageRouteBuilder(
            transitionDuration: const Duration(milliseconds: 800),
            pageBuilder: (_, animation, __) {
              return FadeTransition(
                opacity: animation,
                child: PasswordSetupScreen(
                  name: widget.name,
                  email: widget.email,
                ),
              );
            },
          ),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Invalid OTP'),
          backgroundColor: Colors.red,
        ),
      );
    }

    if (mounted) {
      setState(() {
        _isVerifying = false;
      });
    }
  }

  Widget _buildFloatingBall({
    required double top,
    required double left,
    required double size,
    required double opacity,
  }) {
    return AnimatedBuilder(
      animation: _floatController,
      builder: (context, child) {
        return Positioned(
          top: top + (_floatController.value * 25),
          left: left,
          child: Opacity(
            opacity: opacity,
            child: Transform.rotate(
              angle: _ballController.value * 6.3,
              child: child,
            ),
          ),
        );
      },
      child: Icon(
        Icons.sports_soccer,
        size: size,
        color: Colors.white,
      ),
    );
  }

  Widget _buildOtpField() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: Colors.white.withOpacity(0.22),
        ),
        gradient: LinearGradient(
          colors: [
            Colors.white.withOpacity(0.14),
            Colors.white.withOpacity(0.05),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF38BDF8).withOpacity(0.12),
            blurRadius: 20,
            spreadRadius: 2,
          ),
        ],
      ),
      child: TextField(
        controller: otpController,
        keyboardType: TextInputType.number,
        maxLength: 6,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.bold,
          letterSpacing: 12,
          color: Colors.white,
        ),
        decoration: InputDecoration(
          counterText: '',
          hintText: '------',
          hintStyle: TextStyle(
            color: Colors.white.withOpacity(0.4),
            letterSpacing: 12,
          ),
          filled: true,
          fillColor: Colors.transparent,
          contentPadding: const EdgeInsets.symmetric(vertical: 22),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(26),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(26),
            borderSide: const BorderSide(
              color: Color(0xFF38BDF8),
              width: 2,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVerifyButton() {
    return AnimatedScale(
      scale: _buttonPressed ? 0.95 : 1,
      duration: const Duration(milliseconds: 140),
      child: SizedBox(
        width: double.infinity,
        height: 60,
        child: ElevatedButton(
          onPressed: _isVerifying ? null : verifyOtp,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.white.withOpacity(0.12),
            foregroundColor: Colors.white,
            elevation: 0,
            shadowColor: Colors.transparent,
            side: BorderSide(
              color: Colors.white.withOpacity(0.18),
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
          child: _isVerifying
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedBuilder(
                      animation: _ballController,
                      builder: (context, child) {
                        return Transform.rotate(
                          angle: _ballController.value * 6.3,
                          child: child,
                        );
                      },
                      child: const Icon(
                        Icons.sports_soccer,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'VERIFYING...',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                )
              : const Text(
                  'VERIFY & CONTINUE',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    letterSpacing: 1,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildResendButton() {
    return TextButton(
      onPressed: _isSending ? null : sendOtpEmail,
      child: Text(
        _isSending ? 'Sending OTP...' : 'Resend OTP',
        style: const TextStyle(
          color: Color(0xFF7DD3FC),
          fontWeight: FontWeight.bold,
          fontSize: 15,
        ),
      ),
    );
  }

  Widget _buildMainBall() {
    return AnimatedBuilder(
      animation: Listenable.merge([
        _ballController,
        _floatController,
        _pulseController,
      ]),
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, _floatController.value * 12),
          child: Transform.scale(
            scale: 1 + (_pulseController.value * 0.08),
            child: Transform.rotate(
              angle: _ballController.value * 6.3,
              child: child,
            ),
          ),
        );
      },
      child: Container(
        height: 120,
        width: 120,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            colors: [
              Color(0xFF38BDF8),
              Color(0xFF7C3AED),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF38BDF8).withOpacity(0.45),
              blurRadius: 35,
              spreadRadius: 5,
            ),
          ],
        ),
        child: const Icon(
          Icons.sports_soccer,
          size: 68,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _buildGlassContainer() {
    return AnimatedOpacity(
      opacity: _showContent ? 1 : 0,
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOut,
      child: AnimatedSlide(
        offset: _showContent ? Offset.zero : const Offset(0, 0.2),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutBack,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 28,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(34),
            border: Border.all(
              color: Colors.white.withOpacity(0.15),
            ),
            gradient: LinearGradient(
              colors: [
                Colors.white.withOpacity(0.14),
                Colors.white.withOpacity(0.05),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.22),
                blurRadius: 30,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Column(
            children: [
              const Text(
                'OTP Verification',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),

              const SizedBox(height: 14),

              Text(
                'Enter the 6-digit verification code sent to',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.75),
                  fontSize: 15,
                  height: 1.4,
                ),
              ),

              const SizedBox(height: 10),

              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(30),
                  color: Colors.white.withOpacity(0.08),
                  border: Border.all(
                    color: Colors.white.withOpacity(0.12),
                  ),
                ),
                child: Text(
                  widget.email,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF7DD3FC),
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),

              const SizedBox(height: 34),

              _buildOtpField(),

              const SizedBox(height: 10),

              _buildResendButton(),

              const SizedBox(height: 22),

              _buildVerifyButton(),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: AnimatedBuilder(
        animation: _bgController,
        builder: (context, child) {
          return Container(
            width: double.infinity,
            height: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(
                    const Color(0xFF020617),
                    const Color(0xFF111827),
                    _bgController.value,
                  )!,
                  Color.lerp(
                    const Color(0xFF0F172A),
                    const Color(0xFF1E1B4B),
                    _bgController.value,
                  )!,
                  Color.lerp(
                    const Color(0xFF1E293B),
                    const Color(0xFF312E81),
                    _bgController.value,
                  )!,
                ],
              ),
            ),
            child: Stack(
              children: [
                Positioned(
                  top: -120,
                  right: -80,
                  child: Container(
                    height: 260,
                    width: 260,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF38BDF8).withOpacity(0.16),
                    ),
                  ),
                ),

                Positioned(
                  bottom: -140,
                  left: -100,
                  child: Container(
                    height: 300,
                    width: 300,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF7C3AED).withOpacity(0.18),
                    ),
                  ),
                ),

                _buildFloatingBall(
                  top: 90,
                  left: 35,
                  size: 34,
                  opacity: 0.10,
                ),

                _buildFloatingBall(
                  top: 190,
                  left: 310,
                  size: 48,
                  opacity: 0.08,
                ),

                _buildFloatingBall(
                  top: 620,
                  left: 40,
                  size: 42,
                  opacity: 0.08,
                ),

                SafeArea(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 18,
                    ),
                    child: Column(
                      children: [
                        const SizedBox(height: 10),

                        _buildMainBall(),

                        const SizedBox(height: 24),

                        _buildGlassContainer(),

                        const SizedBox(height: 30),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}