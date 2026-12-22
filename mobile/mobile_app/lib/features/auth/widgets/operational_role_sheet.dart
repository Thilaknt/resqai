import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../services/push_notification_service.dart';
import '../../home/theme/home_light_theme.dart';

/// Interactive Operational Role Switcher BottomSheet
/// Mirrors the SIH Web reference prototype role configuration,
/// allowing rapid role selection (Citizen, Field Responder, Admin, Agency, Volunteer)
/// while preserving genuine backend authentication and role separation without a login screen.
class OperationalRoleSheet extends StatelessWidget {
  final String? targetRouteOnSwitch;

  const OperationalRoleSheet({
    super.key,
    this.targetRouteOnSwitch,
  });

  static Future<void> show(BuildContext context, {String? targetRouteOnSwitch}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => OperationalRoleSheet(targetRouteOnSwitch: targetRouteOnSwitch),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, _) {
        final currentRole = authProvider.currentUser?.role.toLowerCase() ?? 'user';

        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: [
              BoxShadow(
                color: Colors.black12,
                blurRadius: 20,
                offset: Offset(0, -5),
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                // Drag handle
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Sheet Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'OPERATIONAL ROLE SELECTOR',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.1,
                            color: HomeLightTheme.intelBlue,
                            fontFamily: 'monospace',
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Switch Active Persona',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: HomeLightTheme.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20, color: Colors.grey),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                Text(
                  'Select your operational role: Official Emergency Services (Fire & Rescue, Medical EMS) or Community Responder.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 16),

                // Roles List
                ...AuthProvider.predefinedRoles.entries.map((entry) {
                  final key = entry.key;
                  final config = entry.value;
                  final isSelected = (authProvider.currentUser?.email == config['email']) ||
                      (key == 'citizen' && (currentRole == 'user' || currentRole.isEmpty));

                  IconData icon;
                  Color accentColor;
                  Color bgColor;

                  switch (key) {
                    case 'fire_rescue':
                      icon = Icons.local_fire_department;
                      accentColor = const Color(0xFFDC2626);
                      bgColor = HomeLightTheme.emergencyRedLight;
                      break;
                    case 'medical':
                      icon = Icons.medical_services;
                      accentColor = const Color(0xFF2563EB);
                      bgColor = HomeLightTheme.intelBlueLight;
                      break;
                    case 'responder':
                      icon = Icons.person_pin_circle;
                      accentColor = const Color(0xFF059669);
                      bgColor = const Color(0xFFECFDF5);
                      break;
                    case 'admin':
                      icon = Icons.admin_panel_settings;
                      accentColor = const Color(0xFF7C3AED);
                      bgColor = const Color(0xFFF5F3FF);
                      break;
                    case 'citizen':
                    default:
                      icon = Icons.person;
                      accentColor = const Color(0xFF0F172A);
                      bgColor = Colors.grey.shade100;
                      break;
                  }

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      onTap: () async {
                        HapticFeedback.lightImpact();
                        final scaffoldMessenger = ScaffoldMessenger.of(context);
                        final rootNav = Navigator.of(context, rootNavigator: true);

                        final success = await authProvider.switchRole(key);
                        if (!success) {
                          if (context.mounted) {
                            scaffoldMessenger.showSnackBar(
                              SnackBar(
                                content: Text(authProvider.error ?? 'Failed to switch role to ${config["title"]}'),
                                backgroundColor: const Color(0xFFDC2626),
                              ),
                            );
                          }
                          return;
                        }

                        if (rootNav.mounted) {
                          PushNotificationService().updateOperationalRole(
                            role: authProvider.currentUser?.role ?? key,
                            userId: authProvider.currentUser?.responderId ?? authProvider.currentUser?.id,
                            agencyId: authProvider.currentUser?.agencyId,
                            phone: authProvider.currentUser?.phoneNumber,
                            authToken: authProvider.authToken,
                          );
                          final destination = targetRouteOnSwitch ?? authProvider.homeRouteForCurrentRole;
                          rootNav.pushNamedAndRemoveUntil(destination, (route) => false);
                        }
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isSelected ? bgColor : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isSelected ? accentColor : Colors.grey.shade200,
                            width: isSelected ? 1.8 : 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: bgColor,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(icon, color: accentColor, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        config['title']!,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
                                          color: HomeLightTheme.textPrimary,
                                        ),
                                      ),
                                      if (isSelected) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: accentColor,
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: const Text(
                                            'ACTIVE',
                                            style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.w900,
                                              color: Colors.white,
                                              letterSpacing: 0.5,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    config['subtitle']!,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              isSelected ? Icons.check_circle : Icons.chevron_right,
                              color: isSelected ? accentColor : Colors.grey.shade400,
                              size: 18,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      );
      },
    );
  }
}
