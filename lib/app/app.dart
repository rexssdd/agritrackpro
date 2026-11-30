import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../views/auth/auth_view.dart';
import '../views/workspace/shell_view.dart';
import 'theme.dart';
import '../widgets/agri_farm_background.dart';

class AgriApp extends StatelessWidget {
  const AgriApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'AgriTrack Pro',
        debugShowCheckedModeBanner: false,
        theme: AgriTheme.light,
        builder: AgriFarmBackground.appBuilder,
        home: StreamBuilder<User?>(
          stream: FirebaseAuth.instance.authStateChanges(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            return snapshot.data == null ? const AuthView() : const ShellView();
          },
        ),
      );
}
