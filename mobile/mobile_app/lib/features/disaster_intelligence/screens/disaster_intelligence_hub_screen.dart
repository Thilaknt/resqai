import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../providers/disaster_intelligence_provider.dart';
import '../../../providers/notification_provider.dart';
import '../../../models/disaster_alert_model.dart';
import '../../../models/shelter_model.dart';
import '../../../models/risk_zone_model.dart';
import '../../../theme/tokens/colors.dart';
import '../../../theme/tokens/spacing.dart';
import '../../../theme/tokens/typography.dart';
import '../widgets/cache_status_badge.dart';
import '../widgets/alert_detail_sheet.dart';

class DisasterIntelligenceHubScreen extends StatefulWidget {
  final int initialTabIndex;

  const DisasterIntelligenceHubScreen({
    super.key,
    this.initialTabIndex = 0,
  });

  @override
  State<DisasterIntelligenceHubScreen> createState() => _DisasterIntelligenceHubScreenState();
}

class _DisasterIntelligenceHubScreenState extends State<DisasterIntelligenceHubScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String _alertFilter = 'ACTIVE'; // 'ACTIVE', 'SACHET', 'CRITICAL', 'ALL'

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this, initialIndex: widget.initialTabIndex);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final notif = context.read<NotificationProvider>();
      context.read<DisasterIntelligenceProvider>().initializeIntelligence(notificationProvider: notif);
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _handleRefresh() async {
    final notif = context.read<NotificationProvider>();
    await context.read<DisasterIntelligenceProvider>().refreshAllIntelligence(notificationProvider: notif);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<DisasterIntelligenceProvider>();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Disaster Intelligence'),
        centerTitle: false,
        actions: [
          IconButton(
            icon: provider.isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.refresh),
            tooltip: 'Refresh Intelligence Feeds',
            onPressed: provider.isRefreshing ? null : _handleRefresh,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: AppColors.primary,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: [
            Tab(
              icon: Badge(
                isLabelVisible: provider.criticalAlertsCount > 0,
                label: Text('${provider.criticalAlertsCount}'),
                child: const Icon(Icons.campaign),
              ),
              text: 'Alerts',
            ),
            const Tab(icon: Icon(Icons.cloud), text: 'Weather'),
            Tab(
              icon: Icon(
                Icons.radar,
                color: provider.riskStatus == LocationRiskStatus.inside
                    ? Colors.redAccent
                    : (provider.riskStatus == LocationRiskStatus.near ? Colors.amberAccent : null),
              ),
              text: 'Risk Zones',
            ),
            const Tab(icon: Icon(Icons.night_shelter), text: 'Shelters'),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Top Telemetry Header: Location chip & Cache / Live badge
            _buildTopTelemetryBar(provider),

            // Tab Views
            Expanded(
              child: provider.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _buildAlertsTab(provider),
                        _buildWeatherTab(provider),
                        _buildRiskZonesTab(provider),
                        _buildSheltersTab(provider),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopTelemetryBar(DisasterIntelligenceProvider provider) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        border: const Border(bottom: BorderSide(color: AppColors.gray200)),
      ),
      child: Row(
        children: [
          Icon(
            provider.hasLocationPermission ? Icons.my_location : Icons.location_off,
            size: 16,
            color: provider.hasLocationPermission ? AppColors.primary : AppColors.textSecondary,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              provider.locationName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          CacheStatusBadge(
            isOffline: provider.isOffline,
            isServingFromCache: provider.isServingFromCache,
            lastUpdated: provider.lastUpdated,
            staleWarning: provider.staleWarning,
            onRefresh: _handleRefresh,
          ),
        ],
      ),
    );
  }

  // ==================== 1. OFFICIAL ALERTS TAB ====================

  Widget _buildAlertsTab(DisasterIntelligenceProvider provider) {
    List<DisasterAlertModel> filteredList;
    switch (_alertFilter) {
      case 'SACHET':
        filteredList = provider.allAlerts.where((a) => a.isExternalCap && a.isActive).toList();
        break;
      case 'CRITICAL':
        filteredList = provider.allAlerts.where((a) => a.isCritical && a.isActive).toList();
        break;
      case 'ALL':
        filteredList = provider.allAlerts;
        break;
      case 'ACTIVE':
      default:
        filteredList = provider.activeAlerts;
        break;
    }

    return RefreshIndicator(
      onRefresh: _handleRefresh,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          // Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildFilterChip('Active Alerts', 'ACTIVE', provider.activeAlerts.length),
                const SizedBox(width: 8),
                _buildFilterChip('Official SACHET CAP', 'SACHET', provider.sachetCapAlerts.length),
                const SizedBox(width: 8),
                _buildFilterChip('Critical', 'CRITICAL', provider.criticalAlertsCount),
                const SizedBox(width: 8),
                _buildFilterChip('All / History', 'ALL', provider.allAlerts.length),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Empty state
          if (filteredList.isEmpty)
            Container(
              padding: const EdgeInsets.all(AppSpacing.xl),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                border: Border.all(color: AppColors.gray200),
              ),
              child: Column(
                children: [
                  const Icon(Icons.check_circle_outline, size: 48, color: AppColors.success),
                  const SizedBox(height: AppSpacing.sm),
                  Text('No Active Alerts Matching Filter', style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(
                    'No severe weather, flood, or emergency advisories in effect for your sector.',
                    textAlign: TextAlign.center,
                    style: AppTypography.caption,
                  ),
                ],
              ),
            )
          else
            ...filteredList.map((alert) => _buildAlertCard(alert)),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String value, int count) {
    final isSelected = _alertFilter == value;
    return ChoiceChip(
      label: Text('$label ($count)'),
      selected: isSelected,
      selectedColor: AppColors.primary,
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        color: isSelected ? Colors.white : AppColors.textPrimary,
      ),
      onSelected: (_) => setState(() => _alertFilter = value),
    );
  }

  Widget _buildAlertCard(DisasterAlertModel alert) {
    Color sevColor = AppColors.textSecondary;
    if (alert.isCritical) sevColor = AppColors.critical;
    else if (alert.isWarning) sevColor = AppColors.warning;
    else if (alert.severity == 'ADVISORY') sevColor = AppColors.primary;

    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: BorderSide(
          color: alert.isCritical ? AppColors.critical : AppColors.gray300,
          width: alert.isCritical ? 1.5 : 1.0,
        ),
      ),
      child: InkWell(
        onTap: () => AlertDetailSheet.show(context, alert),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top tag: CAP Identifier or Authority + Severity badge
              Row(
                children: [
                  if (alert.isExternalCap) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        alert.capIdentifier ?? 'NDMA SACHET',
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.primary),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: sevColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      alert.severity.toUpperCase(),
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: sevColor),
                    ),
                  ),
                  const Spacer(),
                  if (alert.isExpired)
                    const Text('EXPIRED', style: TextStyle(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.bold))
                  else if (alert.issuedAt != null)
                    Text(
                      'Issued: ${alert.issuedAt!.toLocal().toString().split(' ')[1].substring(0, 5)}',
                      style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                    ),
                ],
              ),
              const SizedBox(height: 8),

              // Title / Headline
              Text(
                alert.title,
                style: AppTypography.titleMedium.copyWith(
                  fontWeight: FontWeight.bold,
                  color: alert.isExpired ? AppColors.textSecondary : AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),

              // Description snippet
              Text(
                alert.message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodySmall,
              ),

              // Affected target region
              if (alert.areaDesc != null && alert.areaDesc!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.location_on, size: 14, color: AppColors.critical),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        alert.areaDesc!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    alert.sender ?? 'ResQ AI Command Center',
                    style: AppTypography.caption.copyWith(color: AppColors.textSecondary, fontSize: 10),
                  ),
                  const Text('View details →', style: TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w600)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==================== 2. LOCAL WEATHER INTELLIGENCE TAB ====================

  Widget _buildWeatherTab(DisasterIntelligenceProvider provider) {
    final weather = provider.weather;

    if (weather == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.cloud_off, size: 48, color: AppColors.gray400),
            const SizedBox(height: AppSpacing.sm),
            Text('Weather Telemetry Unavailable', style: AppTypography.titleMedium),
            const SizedBox(height: AppSpacing.md),
            ElevatedButton(
              onPressed: _handleRefresh,
              child: const Text('Retry Weather Fetch'),
            ),
          ],
        ),
      );
    }

    Color riskColor = AppColors.success;
    if (weather.riskLevel == 'HIGH' || weather.riskLevel == 'SEVERE') {
      riskColor = AppColors.critical;
    } else if (weather.riskLevel == 'ELEVATED') {
      riskColor = AppColors.warning;
    }

    return RefreshIndicator(
      onRefresh: _handleRefresh,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          // Hero Temperature Card
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.primary, AppColors.primaryDark],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.25),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      weather.locationName,
                      style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'WMO CODE ${weather.weatherCode}',
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Text(
                      '${weather.temperature.toStringAsFixed(1)}°',
                      style: const TextStyle(fontSize: 48, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            weather.weatherCondition,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Updated: ${weather.timestamp.toLocal().toString().split(' ')[1].substring(0, 5)}',
                            style: const TextStyle(color: Colors.white70, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Risk Level Banner
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: riskColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(color: riskColor),
            ),
            child: Row(
              children: [
                Icon(Icons.shield_outlined, color: riskColor),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'METEOROLOGICAL RISK: ${weather.riskLevel}',
                        style: TextStyle(fontWeight: FontWeight.bold, color: riskColor, fontSize: 12),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        weather.riskAdvisory,
                        style: AppTypography.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // 4-Telemetry Grid
          Row(
            children: [
              Expanded(
                child: _buildTelemetryTile(
                  icon: Icons.air,
                  label: 'Wind Speed',
                  value: '${weather.windSpeed.toStringAsFixed(1)} ${weather.windSpeedUnit}',
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _buildTelemetryTile(
                  icon: Icons.water_drop,
                  label: 'Humidity',
                  value: '${weather.humidity}%',
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _buildTelemetryTile(
                  icon: Icons.umbrella,
                  label: 'Precipitation',
                  value: '${weather.precipitation.toStringAsFixed(1)} ${weather.precipitationUnit}',
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _buildTelemetryTile(
                  icon: Icons.speed,
                  label: 'Condition Status',
                  value: weather.weatherCondition,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          // Source Attribution
          Text(
            'Source: ${weather.source}\nTelemetric station coordinates: ${weather.latitude.toStringAsFixed(4)}, ${weather.longitude.toStringAsFixed(4)}',
            textAlign: TextAlign.center,
            style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildTelemetryTile({required IconData icon, required String label, required String value}) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.gray200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(height: 6),
          Text(label, style: AppTypography.caption.copyWith(color: AppColors.textSecondary)),
          const SizedBox(height: 2),
          Text(value, style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  // ==================== 3. SPATIAL RISK ZONE AWARENESS TAB ====================

  Widget _buildRiskZonesTab(DisasterIntelligenceProvider provider) {
    Color statusColor;
    String statusTitle;
    IconData statusIcon;

    switch (provider.riskStatus) {
      case LocationRiskStatus.inside:
        statusColor = AppColors.critical;
        statusTitle = 'INSIDE DISASTER HAZARD ZONE';
        statusIcon = Icons.warning_rounded;
        break;
      case LocationRiskStatus.near:
        statusColor = AppColors.warning;
        statusTitle = 'NEAR DISASTER HAZARD ZONE';
        statusIcon = Icons.error_outline;
        break;
      case LocationRiskStatus.outside:
        statusColor = AppColors.success;
        statusTitle = 'OUTSIDE ALL ACTIVE HAZARD ZONES';
        statusIcon = Icons.shield;
        break;
    }

    return RefreshIndicator(
      onRefresh: _handleRefresh,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          // Radar Hero Banner
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
              border: Border.all(color: statusColor, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(statusIcon, color: statusColor, size: 28),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        statusTitle,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: statusColor),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  provider.riskAdvisory,
                  style: AppTypography.bodyMedium.copyWith(height: 1.35),
                ),
                const Divider(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Distance to perimeter: ${provider.distanceToNearestRiskZoneKm == 0 ? "0 km (Inside)" : "${provider.distanceToNearestRiskZoneKm.toStringAsFixed(1)} km"}',
                      style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'Backend Spatial Check: ${provider.matchedRiskZones.isNotEmpty ? "MATCHED" : "CLEAR"}',
                      style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // Monitored Hazard Zones Header
          Text('Monitored Spatial Risk Zones (${provider.allRiskZones.length})', style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: AppSpacing.sm),

          if (provider.allRiskZones.isEmpty)
            Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                border: Border.all(color: AppColors.gray200),
              ),
              child: const Text('No active risk zones configured on backend server.', textAlign: TextAlign.center),
            )
          else
            ...provider.allRiskZones.map((zone) => _buildRiskZoneCard(zone, provider)),
        ],
      ),
    );
  }

  Widget _buildRiskZoneCard(RiskZoneModel zone, DisasterIntelligenceProvider provider) {
    final dist = zone.distanceFrom(provider.latitude, provider.longitude);
    final isInside = dist <= zone.radiusKm;

    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: BorderSide(color: isInside ? AppColors.critical : AppColors.gray200),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isInside ? AppColors.critical.withValues(alpha: 0.15) : AppColors.primary.withValues(alpha: 0.1),
          child: Icon(
            Icons.location_searching,
            color: isInside ? AppColors.critical : AppColors.primary,
          ),
        ),
        title: Text(zone.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${zone.riskType} • Severity: ${zone.severity} • Radius: ${zone.radiusKm} km'),
            Text(
              isInside ? '⚠️ CURRENTLY INSIDE' : 'Approx. ${dist.toStringAsFixed(1)} km from your position',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: isInside ? AppColors.critical : AppColors.textSecondary,
              ),
            ),
          ],
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: zone.active ? AppColors.success.withValues(alpha: 0.15) : AppColors.gray300,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            zone.active ? 'ACTIVE' : 'INACTIVE',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: zone.active ? AppColors.successDark : Colors.black54,
            ),
          ),
        ),
      ),
    );
  }

  // ==================== 4. EMERGENCY SHELTER DIRECTORY TAB ====================

  Widget _buildSheltersTab(DisasterIntelligenceProvider provider) {
    final shelters = provider.sheltersSortedByDistance;

    return RefreshIndicator(
      onRefresh: _handleRefresh,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          // Shelters Summary Bar
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Column(
                  children: [
                    Text('${provider.operationalSheltersCount}', style: AppTypography.titleLarge.copyWith(fontWeight: FontWeight.bold, color: AppColors.primary)),
                    const Text('Operational', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                  ],
                ),
                Container(height: 28, width: 1, color: AppColors.gray300),
                Column(
                  children: [
                    Text('${provider.totalAvailableCapacity}', style: AppTypography.titleLarge.copyWith(fontWeight: FontWeight.bold, color: AppColors.success)),
                    const Text('Available Spots', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                  ],
                ),
                Container(height: 28, width: 1, color: AppColors.gray300),
                Column(
                  children: [
                    Text('${shelters.length}', style: AppTypography.titleLarge.copyWith(fontWeight: FontWeight.bold)),
                    const Text('Total Directory', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Shelter List sorted by distance
          if (shelters.isEmpty)
            Container(
              padding: const EdgeInsets.all(AppSpacing.xl),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                border: Border.all(color: AppColors.gray200),
              ),
              child: const Text('No evacuation shelters found in database.', textAlign: TextAlign.center),
            )
          else
            ...shelters.map((shelter) => _buildShelterCard(shelter, provider)),
        ],
      ),
    );
  }

  Widget _buildShelterCard(ShelterModel shelter, DisasterIntelligenceProvider provider) {
    final distKm = shelter.distanceFrom(provider.latitude, provider.longitude);
    final isFull = shelter.isFull;

    Color statusColor = AppColors.success;
    if (shelter.status == 'FULL' || isFull) statusColor = AppColors.critical;
    else if (shelter.status == 'STANDBY') statusColor = AppColors.warning;
    else if (shelter.status == 'CLOSED') statusColor = Colors.grey;

    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: BorderSide(color: AppColors.gray200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: Name & Status
            Row(
              children: [
                Expanded(
                  child: Text(
                    shelter.name,
                    style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    shelter.status.toUpperCase(),
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),

            // Distance & Address
            Row(
              children: [
                const Icon(Icons.near_me, size: 14, color: AppColors.primary),
                const SizedBox(width: 4),
                Text(
                  '${distKm < 900 ? distKm.toStringAsFixed(1) : "—"} km away',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.primary),
                ),
                if (shelter.address != null) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '• ${shelter.address!}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),

            // Capacity Progress Bar
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Occupancy: ${shelter.currentOccupancy} / ${shelter.capacity} spots',
                  style: AppTypography.caption.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  '${(shelter.occupancyRate * 100).toInt()}% filled',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: shelter.occupancyRate > 0.85 ? AppColors.critical : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: shelter.occupancyRate,
                backgroundColor: AppColors.gray200,
                color: shelter.occupancyRate > 0.85 ? AppColors.critical : AppColors.primary,
                minHeight: 6,
              ),
            ),
            const SizedBox(height: 10),

            // Facilities tags
            if (shelter.facilities.isNotEmpty) ...[
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: shelter.facilities.take(4).map((f) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceLight,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: AppColors.gray300),
                  ),
                  child: Text(f, style: const TextStyle(fontSize: 10, color: AppColors.textSecondary)),
                )).toList(),
              ),
              const SizedBox(height: 10),
            ],

            // Action Buttons: Call & Directions
            Row(
              children: [
                if (shelter.contactPhone != null && shelter.contactPhone!.isNotEmpty)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final uri = Uri(scheme: 'tel', path: shelter.contactPhone);
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(uri);
                        }
                      },
                      icon: const Icon(Icons.call, size: 16),
                      label: const Text('Call'),
                    ),
                  ),
                if (shelter.contactPhone != null && shelter.contactPhone!.isNotEmpty)
                  const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final url = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${shelter.latitude},${shelter.longitude}');
                      if (await canLaunchUrl(url)) {
                        await launchUrl(url, mode: LaunchMode.externalApplication);
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.directions, size: 16),
                    label: const Text('Directions'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
