import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/incident_report_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../theme/tokens/colors.dart';
import '../../../theme/tokens/spacing.dart';
import '../../../theme/tokens/typography.dart';
import '../../home/theme/home_light_theme.dart';
import '../widgets/ai_triage_card.dart';

class CitizenIncidentReportScreen extends StatefulWidget {
  const CitizenIncidentReportScreen({Key? key}) : super(key: key);

  @override
  State<CitizenIncidentReportScreen> createState() => _CitizenIncidentReportScreenState();
}

class _CitizenIncidentReportScreenState extends State<CitizenIncidentReportScreen> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();

  final List<({String type, String label, IconData icon})> _incidentTypes = const [
    (type: 'FIRE', label: 'Fire Emergency', icon: Icons.local_fire_department),
    (type: 'FLOOD', label: 'Flood / Waterlogging', icon: Icons.flood),
    (type: 'ROAD_ACCIDENT', label: 'Road Accident', icon: Icons.car_crash),
    (type: 'MEDICAL', label: 'Medical Emergency', icon: Icons.medical_services),
    (type: 'BUILDING_COLLAPSE', label: 'Structural Collapse', icon: Icons.domain_disabled),
    (type: 'LANDSLIDE', label: 'Landslide', icon: Icons.landscape),
    (type: 'EARTHQUAKE', label: 'Earthquake', icon: Icons.vibration),
    (type: 'CYCLONE', label: 'Cyclone / Gale Wind', icon: Icons.air),
    (type: 'OTHER', label: 'Other Disaster', icon: Icons.warning_amber),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<IncidentReportProvider>();
      provider.fetchCurrentLocation();

      final auth = context.read<AuthProvider>();
      if (!auth.isAuthenticated) {
        provider.setIsAnonymous(true);
      }
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<bool> _showSmsRationaleDialog(BuildContext context, String rationale) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.sms_failed_outlined, color: AppColors.critical),
            SizedBox(width: 8),
            Expanded(child: Text('Emergency SMS Fallback', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
          ],
        ),
        content: Text(
          '$rationale\n\nResQ AI uses SMS exclusively during offline distress emergencies to alert first responders when internet is down.\n\nWould you like to grant SMS permission to send this emergency alert?',
          style: const TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Skip SMS'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.critical, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Allow Emergency SMS'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _handleCriticalSubmit() async {
    final provider = context.read<IncidentReportProvider>();
    final auth = context.read<AuthProvider>();

    final success = await provider.submitCriticalIncident(
      userId: auth.currentUser?.id,
      userName: auth.currentUser?.name,
      token: auth.authToken,
      onExplainRationale: (rationale) => _showSmsRationaleDialog(context, rationale),
    );

    if (success && mounted) {
      final submitted = provider.submittedReport;
      if (submitted != null && submitted.isOfflineQueued) {
        String msg = '📦 Network unavailable. Critical report queued offline and will auto-sync.';
        if (submitted.notificationDeliveryStatus == 'BLOCKED_PERMISSION' ||
            submitted.notificationDeliveryStatus == 'PERMISSION_DENIED') {
          msg = '⚠️ SMS permission not granted. Critical report saved locally in offline queue and will auto-sync.';
        } else if (submitted.notificationDeliveryStatus == 'SENT_TO_MODEM') {
          msg = '📶 Offline: Critical emergency SMS dispatched directly to phone radio modem!';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: submitted.notificationDeliveryStatus == 'SENT_TO_MODEM'
                ? AppColors.success
                : const Color(0xFFD97706),
            duration: const Duration(seconds: 5),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🚨 CRITICAL INCIDENT TRANSMITTED TO DISPATCH!'),
            backgroundColor: AppColors.critical,
          ),
        );
      }
      Navigator.of(context).pushReplacementNamed('/incident-tracking');
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(provider.errorMessage ?? 'Critical transmission failed. Please retry.'),
          backgroundColor: AppColors.critical,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  void _handleSubmit() async {
    final provider = context.read<IncidentReportProvider>();
    final auth = context.read<AuthProvider>();

    provider.setTitle(_titleController.text);
    provider.setDescription(_descriptionController.text);

    final success = await provider.submitIncident(
      userId: auth.currentUser?.id,
      userName: auth.currentUser?.name,
      token: auth.authToken,
      onExplainRationale: (rationale) => _showSmsRationaleDialog(context, rationale),
    );

    if (success && mounted) {
      final submitted = provider.submittedReport;
      if (submitted != null && submitted.isOfflineQueued) {
        String message = '📦 Network unavailable. Report queued offline and will auto-sync.';
        Color bgColor = AppColors.warning;
        if (submitted.deliveryChannel == 'CELLULAR_SMS' && submitted.notificationDeliveryStatus == 'SENT_TO_MODEM') {
          message = '📶 No internet: Emergency SMS dispatched to phone radio modem! Report queued for server auto-sync.';
          bgColor = AppColors.success;
        } else if (submitted.notificationDeliveryStatus == 'BLOCKED_PERMISSION' ||
            submitted.notificationDeliveryStatus == 'PERMISSION_DENIED') {
          message = '⚠️ SMS permission not granted. Report saved locally in offline queue and will auto-sync when online.';
          bgColor = const Color(0xFFD97706);
        } else if (submitted.notificationDeliveryStatus == 'CELLULAR_UNAVAILABLE') {
          message = '⚠️ No cellular service or SIM detected. Report saved locally and queued for automatic sync.';
          bgColor = const Color(0xFFD97706);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: bgColor,
            duration: const Duration(seconds: 5),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Emergency Incident Reported Successfully!'),
            backgroundColor: AppColors.success,
          ),
        );
      }

      Navigator.of(context).pushReplacementNamed('/incident-tracking');
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(provider.errorMessage ?? 'Submission failed. Please check incident details.'),
          backgroundColor: AppColors.critical,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final provider = context.watch<IncidentReportProvider>();

    // Synchronize controller if voice dictation updated description
    if (provider.description.isNotEmpty && _descriptionController.text != provider.description) {
      _descriptionController.text = provider.description;
      _descriptionController.selection = TextSelection.fromPosition(
        TextPosition(offset: _descriptionController.text.length),
      );
    }

    return Scaffold(
      backgroundColor: HomeLightTheme.pageBackground,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Report Disaster Incident',
          style: TextStyle(
            color: HomeLightTheme.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: HomeLightTheme.textSecondary),
            tooltip: 'Reset form',
            onPressed: () {
              provider.resetForm();
              _titleController.clear();
              _descriptionController.clear();
            },
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Anonymous / Authenticated Banner
              _buildIntakeModeBanner(auth, provider),
              const SizedBox(height: AppSpacing.md),

              // Quick 1-Tap Critical Emergency Action (Requirement 3B)
              _buildQuickCriticalBanner(provider),
              const SizedBox(height: AppSpacing.lg),

              // Incident Type Selection
              Text('1. Incident Category', style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: AppSpacing.sm),
              _buildCategorySelector(provider),
              const SizedBox(height: AppSpacing.lg),

              // Title & Description
              Text('2. Incident Details', style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Incident Headline (Optional)',
                  hintText: 'e.g. Flash flooding at Tiptur Railway underpass',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.title),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _descriptionController,
                maxLines: 4,
                onChanged: (val) {
                  provider.setDescription(val);
                },
                decoration: InputDecoration(
                  labelText: 'Emergency Description (Optional in Critical Mode)',
                  hintText: 'Describe what happened, persons at risk, smoke, rising water, injuries...',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Padding(
                    padding: EdgeInsets.only(bottom: 50.0),
                    child: Icon(Icons.description),
                  ),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Voice Dictation Button (Requirement 4)
                      IconButton(
                        icon: Icon(
                          provider.isVoiceListening ? Icons.mic : Icons.mic_none,
                          color: provider.isVoiceListening ? AppColors.critical : AppColors.primary,
                        ),
                        tooltip: provider.isVoiceListening ? 'Listening... Tap to stop' : 'Voice Dictation',
                        onPressed: () => provider.toggleVoiceDictation(),
                      ),
                      // AI Triage Analysis Button
                      IconButton(
                        icon: const Icon(Icons.auto_awesome, color: AppColors.primary),
                        tooltip: 'Analyze with AI',
                        onPressed: () {
                          provider.requestAiTriagePreview(_descriptionController.text);
                        },
                      ),
                    ],
                  ),
                ),
              ),

              // Voice Status Indicator if listening or error
              if (provider.isVoiceListening) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.critical),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Listening... Speak clearly into microphone',
                      style: AppTypography.caption.copyWith(color: AppColors.critical, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ],
              if (provider.voiceError != null) ...[
                const SizedBox(height: 6),
                Text(
                  '⚠️ ${provider.voiceError}',
                  style: AppTypography.caption.copyWith(color: AppColors.warningDark),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),

              // Quick AI Triage button
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: provider.isAnalyzingAi
                      ? null
                      : () => provider.requestAiTriagePreview(_descriptionController.text),
                  icon: provider.isAnalyzingAi
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome, size: 16),
                  label: Text(provider.isAnalyzingAi ? 'Analyzing...' : 'AI Situational Triage Preview'),
                ),
              ),

              // AI Situational Triage Preview (if triggered)
              if (provider.aiTriage != null) ...[
                const SizedBox(height: AppSpacing.sm),
                AiTriageCard(triage: provider.aiTriage!),
                const SizedBox(height: AppSpacing.lg),
              ],

              // Location Section
              const SizedBox(height: AppSpacing.md),
              Text('3. Location & GPS Coordinates', style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: AppSpacing.sm),
              _buildLocationCard(provider),
              const SizedBox(height: AppSpacing.lg),

              // Media Evidence Section
              Text('4. Photo & Video Evidence (Optional)', style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: AppSpacing.xs),
              Text('Add up to 4 photos or video recordings for responder verification', style: AppTypography.caption),
              const SizedBox(height: AppSpacing.sm),
              _buildMediaSection(provider),
              const SizedBox(height: AppSpacing.xl),

              // Error banner if any
              if (provider.errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.errorLight,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: AppColors.error),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: AppColors.error),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          provider.errorMessage!,
                          style: AppTypography.bodySmall.copyWith(color: AppColors.errorDark),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],

              // Standard Submit Button
              ElevatedButton.icon(
                onPressed: provider.isSubmitting ? null : _handleSubmit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.critical,
                  foregroundColor: AppColors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSpacing.radiusMd)),
                  elevation: 4,
                ),
                icon: provider.isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(color: AppColors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.send_rounded),
                label: Text(
                  provider.isSubmitting ? 'TRANSMITTING INCIDENT...' : 'SUBMIT CITIZEN INCIDENT REPORT',
                  style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.8),
                ),
              ),

              const SizedBox(height: AppSpacing.md),
              Text(
                'Instant transmission to ResQ AI Command Center. Offline reports will be stored and automatically synchronized.',
                textAlign: TextAlign.center,
                style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: AppSpacing.xl),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickCriticalBanner(IncidentReportProvider provider) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: const Color(0xFFF87171)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.bolt, color: AppColors.critical, size: 24),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Immediate Threat to Life or Safety?',
                  style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.bold, color: AppColors.critical),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Skip optional descriptions and attachments. Transmit best available location instantly to dispatchers.',
            style: AppTypography.caption.copyWith(color: const Color(0xFF991B1B)),
          ),
          const SizedBox(height: AppSpacing.sm),
          ElevatedButton.icon(
            onPressed: provider.isSubmitting ? null : _handleCriticalSubmit,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.critical,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            icon: const Icon(Icons.emergency_share, size: 18),
            label: const Text(
              '1-TAP CRITICAL REPORT (INSTANT TRANSMIT)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIntakeModeBanner(AuthProvider auth, IncidentReportProvider provider) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.gray300),
      ),
      child: Row(
        children: [
          Icon(
            provider.isAnonymous ? Icons.shield_outlined : Icons.account_circle,
            color: provider.isAnonymous ? AppColors.primary : AppColors.success,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  provider.isAnonymous ? 'Anonymous Citizen Intake' : 'Verified Reporter',
                  style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.bold),
                ),
                Text(
                  provider.isAnonymous
                      ? 'No account required. Your identity remains private.'
                      : 'Logged in as ${auth.currentUser?.name ?? "User"}',
                  style: AppTypography.caption,
                ),
              ],
            ),
          ),
          if (auth.isAuthenticated)
            Switch(
              value: !provider.isAnonymous,
              onChanged: (val) {
                provider.setIsAnonymous(!val);
              },
            ),
        ],
      ),
    );
  }

  Widget _buildCategorySelector(IncidentReportProvider provider) {
    return SizedBox(
      height: 100,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _incidentTypes.length,
        separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
        itemBuilder: (context, index) {
          final item = _incidentTypes[index];
          final isSelected = provider.incidentType == item.type;

          return InkWell(
            onTap: () => provider.setIncidentType(item.type),
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            child: Container(
              width: 105,
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: isSelected ? AppColors.critical.withOpacity(0.08) : AppColors.surfaceLight,
                border: Border.all(
                  color: isSelected ? AppColors.critical : AppColors.gray300,
                  width: isSelected ? 2 : 1,
                ),
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    item.icon,
                    size: 32,
                    color: isSelected ? AppColors.critical : AppColors.textSecondary,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.caption.copyWith(
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      color: isSelected ? AppColors.critical : AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildLocationCard(IncidentReportProvider provider) {
    String locBadge = 'Live GPS (±${provider.locationAccuracy.toStringAsFixed(0)}m)';
    Color badgeColor = AppColors.success;
    if (!provider.hasLocation || (provider.latitude == 0.0 && provider.longitude == 0.0)) {
      locBadge = 'Location Unavailable';
      badgeColor = AppColors.gray500;
    } else if (provider.isLocationStale) {
      locBadge = 'Cached Location (Stale)';
      badgeColor = AppColors.warning;
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.gray300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.location_on, color: AppColors.critical),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  provider.locationName,
                  style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                icon: provider.isLocationLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location, color: AppColors.primary),
                tooltip: 'Re-detect GPS location',
                onPressed: provider.isLocationLoading ? null : () => provider.fetchCurrentLocation(),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeColor.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  locBadge,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: badgeColor),
                ),
              ),
              const SizedBox(width: 8),
              if (provider.hasLocation && !(provider.latitude == 0.0 && provider.longitude == 0.0))
                Text(
                  '${provider.latitude.toStringAsFixed(4)}, ${provider.longitude.toStringAsFixed(4)}',
                  style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                ),
            ],
          ),
          if (provider.locationError != null) ...[
            const SizedBox(height: 4),
            Text(
              provider.locationError!,
              style: AppTypography.caption.copyWith(color: AppColors.warningDark),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMediaSection(IncidentReportProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: provider.mediaFilePaths.length >= 4 ? null : provider.capturePhotoFromCamera,
                icon: const Icon(Icons.camera_alt),
                label: const Text('Camera'),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: provider.mediaFilePaths.length >= 4 ? null : provider.pickPhotoFromGallery,
                icon: const Icon(Icons.photo_library),
                label: const Text('Gallery'),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: provider.mediaFilePaths.length >= 4 ? null : provider.pickVideoFromGallery,
                icon: const Icon(Icons.videocam),
                label: const Text('Video'),
              ),
            ),
          ],
        ),

        if (provider.mediaFilePaths.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 80,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: provider.mediaFilePaths.length,
              separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
              itemBuilder: (context, index) {
                final path = provider.mediaFilePaths[index];
                return Stack(
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                        image: DecorationImage(
                          image: FileImage(File(path)),
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 2,
                      right: 2,
                      child: GestureDetector(
                        onTap: () => provider.removeMedia(index),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            color: Colors.black54,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.close, size: 14, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}
