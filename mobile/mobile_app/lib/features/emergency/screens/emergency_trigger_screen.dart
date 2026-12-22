import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/emergency_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/dashboard_provider.dart';
import '../../home/theme/home_light_theme.dart';
import '../widgets/emergency_button.dart';
import '../widgets/voice_listener.dart';

class EmergencyTriggerScreen extends StatefulWidget {
  const EmergencyTriggerScreen({Key? key}) : super(key: key);

  @override
  State<EmergencyTriggerScreen> createState() => _EmergencyTriggerScreenState();
}

class _EmergencyTriggerScreenState extends State<EmergencyTriggerScreen> with SingleTickerProviderStateMixin {
  final TextEditingController _messageController = TextEditingController();
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<EmergencyProvider>().initializeSpeech();
    });

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.08).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _messageController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HomeLightTheme.pageBackground,
      appBar: AppBar(
        title: const Text(
          'Emergency SOS Dispatch', 
          style: TextStyle(
            color: HomeLightTheme.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: HomeLightTheme.textPrimary),
      ),
      body: Consumer<EmergencyProvider>(
        builder: (context, provider, child) {
          return SafeArea(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(height: 12),
                  
                  // Voice Trigger Status Banner
                  VoiceListener(isListening: provider.isListening),
                  
                  const SizedBox(height: 12),
                  
                  // Recognized Voice Text Output
                  if (provider.recognizedText.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12.0),
                      child: Text(
                        'Heard: "${provider.recognizedText}"',
                        style: const TextStyle(
                          color: HomeLightTheme.textSecondary,
                          fontStyle: FontStyle.italic,
                          fontSize: 14,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),

                  const SizedBox(height: 36),
                  
                  // The Large Red Emergency Button
                  EmergencyButton(
                    onTap: () async {
                      final auth = context.read<AuthProvider>();
                      final dashboard = context.read<DashboardProvider>();
                      final uid = auth.currentUser?.id ?? 'citizen_user';
                      await provider.triggerEmergency(
                        source: 'manual_button', 
                        message: _messageController.text,
                        userId: uid,
                        latitude: dashboard.userLatitude != 0.0 ? dashboard.userLatitude : null,
                        longitude: dashboard.userLongitude != 0.0 ? dashboard.userLongitude : null,
                      );
                      if (context.mounted && provider.isAlertActive) {
                        Navigator.pushNamed(context, '/alert-status');
                      }
                    },
                    isAlertActive: provider.isAlertActive,
                    pulseAnimation: _pulseAnimation,
                  ),

                  if (provider.isAlertActive) ...[
                    const SizedBox(height: 24),
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: HomeLightTheme.emergencyRedLight,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: HomeLightTheme.emergencyRedBorder),
                      ),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.warning_amber_rounded, color: HomeLightTheme.emergencyRed, size: 20),
                              SizedBox(width: 8),
                              Text(
                                'ACTIVE ALERT BROADCASTING',
                                style: TextStyle(
                                  color: HomeLightTheme.emergencyRed,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: HomeLightTheme.emergencyRed,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                            ),
                            onPressed: () => Navigator.pushNamed(context, '/alert-status'),
                            icon: const Icon(Icons.track_changes, size: 18),
                            label: const Text('View Live Dispatch Status', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 40),

                  // Optional Text input for manual context
                  TextField(
                    controller: _messageController,
                    onChanged: provider.updateManualMessage,
                    style: const TextStyle(color: HomeLightTheme.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'Enter emergency context or description (optional)',
                      hintStyle: const TextStyle(color: HomeLightTheme.textMuted),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: HomeLightTheme.borderLight),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: HomeLightTheme.borderLight),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: HomeLightTheme.emergencyRed, width: 1.5),
                      ),
                      prefixIcon: const Icon(Icons.edit_note_rounded, color: HomeLightTheme.textSecondary),
                      contentPadding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
                    ),
                    maxLines: 2,
                  ),

                  const SizedBox(height: 24),
                  
                  // Toggle Voice Monitoring Button
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: OutlinedButton.icon(
                      onPressed: () => provider.toggleListening(),
                      icon: Icon(
                        provider.isListening ? Icons.mic_off : Icons.mic, 
                        color: provider.isListening ? HomeLightTheme.emergencyRed : HomeLightTheme.textPrimary,
                      ),
                      label: Text(
                        provider.isListening ? 'Stop Voice Trigger' : 'Start Voice SOS Detection',
                        style: TextStyle(
                           color: provider.isListening ? HomeLightTheme.emergencyRed : HomeLightTheme.textPrimary,
                           fontSize: 15,
                           fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        side: BorderSide(
                          color: provider.isListening ? HomeLightTheme.emergencyRed : HomeLightTheme.borderLight,
                          width: 1.5,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
