import 'package:appdemo/screens/passwordsetup/password_setup_screen.dart';
import 'package:flutter/material.dart';

import 'dart:math';

class OtpScreen extends StatefulWidget {
  final String name;
  final String email;

  OtpScreen({required this.name, required this.email});

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final TextEditingController otpController = TextEditingController();
  late String generatedOtp;
  bool _isVerifying = false;

  @override
  void initState() {
    super.initState();
    // ✉️ Mock OTP generation — simulate sending email via backend
    generatedOtp = (100000 + Random().nextInt(900000)).toString();
    print('📩 OTP sent to ${widget.email}: $generatedOtp');
  }

  void verifyOtp() {
    setState(() => _isVerifying = true);

    Future.delayed(Duration(seconds: 1), () {
      setState(() => _isVerifying = false);

      if (otpController.text.trim() == generatedOtp) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('✅ OTP verified successfully')),
        );

        // 🔐 Navigate to password creation screen
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => PasswordSetupScreen(
              name: widget.name,
              email: widget.email,
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('❌ Invalid OTP. Please try again')),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFFFFFBF5),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'OTP Verification',
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Text(
              'We sent a 6-digit code to ${widget.email}',
              style: TextStyle(fontSize: 16, color: Colors.grey[700]),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 30),
            TextField(
              controller: otpController,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: InputDecoration(
                hintText: 'Enter OTP',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),
            _isVerifying
                ? CircularProgressIndicator()
                : SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: verifyOtp,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.lightBlueAccent,
                        padding: EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: Text(
                        'Verify & Continue',
                        style: TextStyle(
                          fontSize: 16,
                          color: Colors.black87,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
          ],
        ),
      ),
    );
  }
}