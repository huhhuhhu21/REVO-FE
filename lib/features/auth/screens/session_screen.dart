import 'package:flutter/material.dart';

import '../../profile/screens/profile_screen.dart';
import 'auth_flow_screen.dart';

class SessionScreen extends StatefulWidget {
  const SessionScreen({super.key});

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  bool _showChangePassword = false;

  @override
  Widget build(BuildContext context) {
    if (_showChangePassword) {
      return AuthFlowScreen(
        mode: AuthMode.change,
        onBack: (_) {
          setState(() {
            _showChangePassword = false;
          });
        },
      );
    }

    return ProfileScreen(
      onChangePassword: () {
        setState(() {
          _showChangePassword = true;
        });
      },
    );
  }
}
