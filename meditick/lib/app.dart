import 'package:flutter/material.dart';
import 'package:meditick/core/constants/app_constants.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/features/navigation/main_shell.dart';

class MediTickApp extends StatelessWidget {
  const MediTickApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const MainShell(),
    );
  }
}
