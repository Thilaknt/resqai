import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/auth_provider.dart';
import '../../home/theme/home_light_theme.dart';
import '../widgets/resq_logo_widget.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({Key? key}) : super(key: key);

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _revealController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    
    // Restrained 650ms animation that never delays emergency access
    _revealController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _revealController,
      curve: Curves.easeOutCubic,
    );

    _scaleAnimation = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(parent: _revealController, curve: Curves.easeOutCubic),
    );

    _revealController.forward();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    // Purposeful startup: initialize auth while animation plays smoothly
    final authProvider = context.read<AuthProvider>();
    
    // Concurrently wait for auth initialization and minimum smooth frame display
    await Future.wait([
      authProvider.initializeAuth(),
      Future.delayed(const Duration(milliseconds: 750)),
    ]);

    if (!mounted) return;

    // Smooth transition to authoritative role screen
    Navigator.of(context).pushReplacementNamed(authProvider.homeRouteForCurrentRole);
  }

  @override
  void dispose() {
    _revealController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    if (disableAnimations && !_revealController.isCompleted) {
      _revealController.value = 1.0;
    }

    return Scaffold(
      backgroundColor: HomeLightTheme.porcelain,
      body: SafeArea(
        child: Center(
          child: AnimatedBuilder(
            animation: _revealController,
            builder: (context, child) {
              return Opacity(
                opacity: _fadeAnimation.value,
                child: Transform.scale(
                  scale: _scaleAnimation.value,
                  child: child,
                ),
              );
            },
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // ResQ AI High-Definition Insignia
                const ResqLogoWidget(size: 104),
                const SizedBox(height: 24),

                // Authoritative Typography
                const Text(
                  'ResQ AI',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.1,
                    color: HomeLightTheme.navyBlue,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Predictive Crisis & Emergency Response',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                    color: HomeLightTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 48),

                // Subtle Porcelain Ambient Progress Indicator
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.0,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      HomeLightTheme.navyBlue.withValues(alpha: 0.6),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
