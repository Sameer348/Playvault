import 'package:flutter/material.dart';

import '../features/shell/main_shell.dart';
import '../shared/app_logo.dart';
import 'theme.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1300), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          transitionDuration: Motion.slow,
          pageBuilder: (_, a, _) =>
              FadeTransition(opacity: a, child: const MainShell()),
        ),
      );
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = CurvedAnimation(parent: _c, curve: Curves.easeOutBack);
    final fade = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.35, 1, curve: Curves.easeOut),
    );
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.2),
            radius: 1.1,
            colors: [AppColors.surface, AppColors.background],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ScaleTransition(
                scale: Tween(begin: 0.82, end: 1.0).animate(scale),
                child: FadeTransition(
                  opacity: _c,
                  child: const AppLogo(size: 96),
                ),
              ),
              const SizedBox(height: Space.xl),
              FadeTransition(
                opacity: fade,
                child: Column(
                  children: [
                    Text(
                      'Playvault',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(letterSpacing: 0.5),
                    ),
                    const SizedBox(height: Space.xs),
                    Text(
                      'Offline games. No ads. Ever.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
