import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_bottom_nav.dart';
import '../../core/widgets/app_logo.dart';
import '../documents/document_analysis_service.dart';
import '../documents/document_history_item.dart';
import '../vehicle_care/vehicle_care_models.dart';
import '../vehicle_care/vehicle_maintenance_presentation.dart';
import '../vehicle_care/vehicle_care_service.dart';
import '../vehicles/vehicle.dart';
import '../vehicles/vehicle_brand_logo.dart';
import '../vehicles/vehicle_service.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _vehicleService = VehicleService();
  final _analysisService = DocumentAnalysisService();
  final _careService = VehicleCareService();

  List<Vehicle> _vehicles = const [];
  List<DocumentHistoryItem> _documents = const [];
  VehicleCareBundle? _primaryCare;
  bool _loading = true;
  int _loadGeneration = 0;
  String? _dashboardError;

  Vehicle? get _primaryVehicle {
    for (final vehicle in _vehicles) {
      if (vehicle.isPrimary) return vehicle;
    }
    return _vehicles.isEmpty ? null : _vehicles.first;
  }

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    if (!mounted) return;
    final generation = ++_loadGeneration;
    if (mounted) {
      setState(() {
        _loading = true;
        _dashboardError = null;
      });
    }

    var vehicles = <Vehicle>[];
    var documents = <DocumentHistoryItem>[];
    VehicleCareBundle? primaryCare;
    final errors = <String>[];

    try {
      vehicles = await _vehicleService.fetchVehicles();
    } on VehicleServiceException catch (error) {
      errors.add(error.message);
    }

    try {
      documents = await _analysisService.fetchDocuments();
    } on DocumentAnalysisException catch (error) {
      errors.add(error.message);
    }

    Vehicle? primary;
    for (final vehicle in vehicles) {
      if (vehicle.isPrimary) {
        primary = vehicle;
        break;
      }
    }
    primary ??= vehicles.isEmpty ? null : vehicles.first;

    if (primary != null) {
      try {
        primaryCare = await _careService.loadBundle(primary.id);
      } on VehicleCareException catch (error) {
        errors.add(error.message);
      }
    }

    if (!mounted || generation != _loadGeneration) return;

    setState(() {
      _vehicles = vehicles;
      _documents = documents;
      _primaryCare = primaryCare;
      _dashboardError = errors.isEmpty ? null : errors.first;
      _loading = false;
    });
  }

  Future<void> _openDocumentUpload() async {
    await context.push<void>('/documents/new');
    if (mounted) await _loadDashboard();
  }

  Future<void> _openVehicleCare({String? section}) async {
    final vehicle = _primaryVehicle;
    if (vehicle == null) {
      final changed = await context.push<bool>('/vehicles/new');
      if (changed == true) await _loadDashboard();
      return;
    }

    final suffix = section == null ? '' : '?section=$section';
    await context.push<void>('/vehicles/${vehicle.id}/care$suffix');
    if (mounted) await _loadDashboard();
  }

  Future<void> _openMileage() async {
    final vehicle = _primaryVehicle;
    if (vehicle == null) {
      await _openVehicleCare();
      return;
    }

    final changed = await context.push<bool>(
      '/vehicles/${vehicle.id}/care/odometer/new',
      extra: vehicle.mileage,
    );
    if (changed == true) await _loadDashboard();
  }

  List<_HomeActionItem> _buildPriorityItems() {
    final vehicle = _primaryVehicle;
    if (vehicle == null) {
      return [
        _HomeActionItem(
          icon: Icons.directions_car_outlined,
          title: 'Ajoutez votre premier véhicule',
          subtitle: 'Créez votre carnet.',
          priority: _HomeActionPriority.info,
          onTap: () => _openVehicleCare(),
        ),
      ];
    }

    final items = <_HomeActionItem>[];
    final care = _primaryCare;

    if (care != null) {
      final maintenanceGroups = groupVehicleMaintenanceSchedules(
        care.schedules,
        currentMileage: vehicle.mileage,
      );
      final overdue = maintenanceGroups
          .where((group) => group.isOverdue(currentMileage: vehicle.mileage))
          .length;
      final dueSoon = maintenanceGroups
          .where((group) => group.isDueSoon(currentMileage: vehicle.mileage))
          .length;
      final recalls = care.dashboard.recalls
          .where((recall) => recall.status.toUpperCase() == 'SCHEDULED')
          .length;

      if (overdue > 0) {
        items.add(
          _HomeActionItem(
            icon: Icons.build_circle_outlined,
            title: overdue == 1
                ? 'Un entretien semble en retard'
                : '$overdue entretiens semblent en retard',
            subtitle: 'Vérifiez votre carnet.',
            priority: _HomeActionPriority.urgent,
            onTap: () => _openVehicleCare(section: 'maintenance'),
          ),
        );
      }

      if (recalls > 0) {
        items.add(
          _HomeActionItem(
            icon: Icons.campaign_outlined,
            title: recalls == 1
                ? 'Un rappel constructeur est programmé'
                : '$recalls rappels constructeur sont programmés',
            subtitle:
                'Voir l’intervention.',
            priority: _HomeActionPriority.urgent,
            onTap: () => _openVehicleCare(section: 'alerts'),
          ),
        );
      }

      if (care.suggestions.isNotEmpty) {
        final count = care.suggestions.length;
        items.add(
          _HomeActionItem(
            icon: Icons.auto_awesome_outlined,
            title: count == 1
                ? 'Une information de document à confirmer'
                : '$count informations de documents à confirmer',
            subtitle: 'Vérifiez les opérations.',
            priority: _HomeActionPriority.info,
            onTap: () => _openVehicleCare(section: 'overview'),
          ),
        );
      }

      if (overdue == 0 && dueSoon > 0) {
        items.add(
          _HomeActionItem(
            icon: Icons.event_available_outlined,
            title: dueSoon == 1
                ? 'Un entretien approche'
                : '$dueSoon entretiens approchent',
            subtitle:
                'Voir le prochain entretien.',
            priority: _HomeActionPriority.warning,
            onTap: () => _openVehicleCare(section: 'maintenance'),
          ),
        );
      }
    }

    if (vehicle.mileage == null) {
      items.add(
        _HomeActionItem(
          icon: Icons.speed_outlined,
          title: 'Renseignez le kilométrage actuel',
          subtitle:
              'Pour actualiser vos entretiens.',
          priority: _HomeActionPriority.info,
          onTap: _openMileage,
        ),
      );
    }

    final failedDocuments = _documents
        .where((document) => document.status == 'failed')
        .length;
    if (failedDocuments > 0) {
      items.add(
        _HomeActionItem(
          icon: Icons.refresh_rounded,
          title: failedDocuments == 1
              ? 'Une analyse doit être relancée'
              : '$failedDocuments analyses doivent être relancées',
          subtitle: 'Voir mes documents.',
          priority: _HomeActionPriority.warning,
          onTap: () => context.go('/history'),
        ),
      );
    }

    return items;
  }

  String? _nextVehicleAction(Vehicle vehicle) {
    final care = _primaryCare;
    if (care == null || care.schedules.isEmpty) return null;

    final maintenanceGroups = groupVehicleMaintenanceSchedules(
      care.schedules,
      currentMileage: vehicle.mileage,
    );
    if (maintenanceGroups.isEmpty) return null;
    final group = maintenanceGroups.first;
    if (group.isOverdue(currentMileage: vehicle.mileage)) {
      return '${group.title} à régulariser';
    }
    if (group.dueMileage != null) {
      return '${group.title} vers ${_formatInteger(group.dueMileage!)} km';
    }
    if (group.dueDate != null) {
      return '${group.title} avant le ${_formatDate(group.dueDate!)}';
    }
    return group.title;
  }

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    final fullName = user?.userMetadata?['full_name']?.toString().trim();
    final firstName = fullName == null || fullName.isEmpty
        ? null
        : fullName.split(RegExp(r'\s+')).first;
    final vehicle = _primaryVehicle;
    final priorityItems = _buildPriorityItems();

    return Scaffold(
      appBar: AppBar(
        title: const AppLogo(compact: true),
        backgroundColor: Colors.transparent,
        actions: const [AccountShortcut(), SizedBox(width: 4)],
      ),
      body: RefreshIndicator(
        onRefresh: _loadDashboard,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Text(
              firstName == null ? 'Bienvenue' : 'Bonjour $firstName',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 14),
            if (_loading && vehicle == null)
              const _LoadingCard(height: 120)
            else if (vehicle != null)
              _PrimaryVehicleCard(
                vehicle: vehicle,
                health: !_loading && _dashboardError == null ? _primaryCare?.dashboard.health : null,
                nextAction: !_loading && _dashboardError == null ? _nextVehicleAction(vehicle) : null,
                onTap: () => _openVehicleCare(),
              )
            else if (_dashboardError == null)
              _EmptyVehicleCard(onTap: () => _openVehicleCare()),
            if (_dashboardError != null) ...[
              const SizedBox(height: 12),
              _DashboardWarning(message: _dashboardError!, onRetry: _loadDashboard),
            ],
            if (vehicle != null && priorityItems.isNotEmpty) ...[
              const SizedBox(height: 14),
              _PriorityPanel(items: priorityItems),
            ] else if (vehicle != null && _primaryCare != null &&
                !_loading && _dashboardError == null) ...[
              const SizedBox(height: 12),
              const _UpToDateLine(),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              key: const ValueKey('roadmap-home-analyze'),
              onPressed: _openDocumentUpload,
              icon: const Icon(Icons.document_scanner_outlined),
              label: const Text('Analyser un document'),
            ),
            const SizedBox(height: 12),
            RoadmapHomeLinks(
              onNearby: () => context.go('/nearby'),
              onOffers: () => context.go('/bons-plans'),
              onPurchase: () => context.push<void>('/used-purchase'),
              onSale: () => context.push<void>('/sale-preparation'),
            ),
            const SizedBox(height: 12),
            ExpansionTile(
              key: const ValueKey('roadmap-more-services'),
              tilePadding: const EdgeInsets.symmetric(horizontal: 8),
              title: const Text('Autres services'),
              children: [
                _SmartTripHomeCard(onTap: () => context.push<void>('/smart-trip')),
                const SizedBox(height: 10),
                _EmergencyAssistanceHomeCard(onTap: () => context.push<void>('/emergency-assistance')),
                const SizedBox(height: 10),
                _LegalSupportHomeCard(onTap: () => context.push<void>('/legal-support')),
                const SizedBox(height: 10),
              ],
            ),
          ],
        ),
      ),
      bottomNavigationBar: const AppBottomNav(currentIndex: 0),
    );
  }
}

class _UpToDateLine extends StatelessWidget {
  const _UpToDateLine();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Votre suivi est à jour',
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.successSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.check_rounded,
              color: AppColors.success,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            'Vous êtes à jour',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: AppColors.success,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _PriorityPanel extends StatelessWidget {
  const _PriorityPanel({required this.items});

  final List<_HomeActionItem> items;

  @override
  Widget build(BuildContext context) {
    final actionableCount = items.where((item) => item.onTap != null).length;
    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.06),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.softPrimary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.task_alt_rounded,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'À faire',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              Text(
                '$actionableCount',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          for (var index = 0; index < items.length; index++) ...[
            _PriorityRow(item: items[index]),
            if (index < items.length - 1) const Divider(height: 20),
          ],
        ],
      ),
    );
  }
}

class _PriorityRow extends StatelessWidget {
  const _PriorityRow({required this.item});

  final _HomeActionItem item;

  @override
  Widget build(BuildContext context) {
    final style = _HomeActionStyle.from(item.priority);
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: style.background,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(item.icon, color: style.foreground, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 3),
                Text(
                  item.subtitle,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (item.onTap != null) ...[
            const SizedBox(width: 4),
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Icon(Icons.chevron_right, color: AppColors.textMuted),
            ),
          ],
        ],
      ),
    );

    if (item.onTap == null) return content;

    return InkWell(
      onTap: item.onTap,
      borderRadius: BorderRadius.circular(15),
      child: content,
    );
  }
}

class _PrimaryVehicleCard extends StatelessWidget {
  const _PrimaryVehicleCard({
    required this.vehicle,
    required this.health,
    required this.nextAction,
    required this.onTap,
  });

  final Vehicle vehicle;
  final VehicleHealthSummary? health;
  final String? nextAction;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final details = <String>[
      if (vehicle.nickname?.trim().isNotEmpty == true) vehicle.makeAndModel,
      if (vehicle.vehicleYear != null) vehicle.vehicleYear.toString(),
      if (vehicle.fuelType?.trim().isNotEmpty == true) vehicle.fuelType!,
      if (vehicle.mileage != null) '${_formatInteger(vehicle.mileage!)} km',
    ];
    final healthStyle = _VehicleHealthStyle.from(health?.overallStatus);

    return Material(
      color: AppColors.primaryDark,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  VehicleBrandLogo(
                    brand: vehicle.make,
                    size: 54,
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.white.withValues(alpha: 0.13),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          vehicle.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(
                            context,
                          ).textTheme.titleLarge?.copyWith(color: Colors.white),
                        ),
                        if (details.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            details.join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.74),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: Colors.white),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Flexible(child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: healthStyle.background,
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          healthStyle.icon,
                          color: healthStyle.foreground,
                          size: 17,
                        ),
                        const SizedBox(width: 6),
                        Flexible(child: Text(
                          health?.statusLabel ?? 'Suivi à compléter',
                          style: TextStyle(
                            color: healthStyle.foreground,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        )),
                      ],
                    ),
                  )),
                ],
              ),
              if (nextAction != null) ...[
                const SizedBox(height: 14),
                Text(
                  'Prochaine étape',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.66),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  nextAction!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyVehicleCard extends StatelessWidget {
  const _EmptyVehicleCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: AppColors.softPrimary,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: const Icon(
                  Icons.add_road_outlined,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ajouter mon véhicule',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Créez votre carnet.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _SmartTripHomeCard extends StatelessWidget {
  const _SmartTripHomeCard({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    key: const ValueKey('home-smart-trip-card'),
    color: AppColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(22),
      side: const BorderSide(color: AppColors.border),
    ),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.softPrimary,
                borderRadius: BorderRadius.circular(17),
              ),
              child: const Icon(
                Icons.alt_route_outlined,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Trajet intelligent',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Comparez péages, carburant et temps avant de partir.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textMuted,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right, color: AppColors.primary),
          ],
        ),
      ),
    ),
  );
}

class _EmergencyAssistanceHomeCard extends StatelessWidget {
  const _EmergencyAssistanceHomeCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: const ValueKey('home-emergency-assistance-card'),
      color: Theme.of(context).colorScheme.errorContainer,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: const Padding(
          padding: EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.health_and_safety_outlined, size: 30),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Assistance immédiate',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Voyant, bruit, panne ou comportement inhabituel : savoir quoi faire maintenant.',
                    ),
                  ],
                ),
              ),
              SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegalSupportHomeCard extends StatelessWidget {
  const _LegalSupportHomeCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: const ValueKey('home-legal-support-card'),
      color: Theme.of(context).colorScheme.secondaryContainer,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: const Padding(
          padding: EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.fact_check_outlined, size: 28),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Litiges & démarches',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Organiser un dossier, vérifier les sources officielles et préparer la prochaine démarche.',
                    ),
                  ],
                ),
              ),
              SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}

class RoadmapHomeLinks extends StatelessWidget {
  const RoadmapHomeLinks({
    required this.onNearby, required this.onOffers,
    required this.onPurchase, required this.onSale, super.key,
  });
  final VoidCallback onNearby, onOffers, onPurchase, onSale;

  @override
  Widget build(BuildContext context) {
    final actions = <(IconData, String, VoidCallback)>[
      (Icons.near_me_outlined, 'Autour de moi', onNearby),
      (Icons.local_offer_outlined, 'Bons plans', onOffers),
      (Icons.search_outlined, 'Acheter une voiture', onPurchase),
      (Icons.sell_outlined, 'Vendre ma voiture', onSale),
    ];
    return LayoutBuilder(builder: (context, constraints) {
      final singleColumn = constraints.maxWidth < 270 ||
          MediaQuery.textScalerOf(context).scale(14) > 20;
      final width = singleColumn ? constraints.maxWidth : (constraints.maxWidth - 10) / 2;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (var i = 0; i < actions.length; i++)
            SizedBox(
              width: width,
              child: Card(
                child: InkWell(
                  key: ValueKey('roadmap-home-link-$i'),
                  borderRadius: BorderRadius.circular(22),
                  onTap: actions[i].$3,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(actions[i].$1, color: AppColors.primary),
                        const SizedBox(height: 8),
                        Text(actions[i].$2, style: Theme.of(context).textTheme.titleMedium),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }
}

class _DashboardWarning extends StatelessWidget {
  const _DashboardWarning({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.sync_problem_outlined, color: AppColors.warning),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          IconButton(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Réessayer',
          ),
        ],
      ),
    );
  }
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
      ),
      alignment: Alignment.center,
      child: const CircularProgressIndicator(),
    );
  }
}

enum _HomeActionPriority { urgent, warning, info, success }

class _HomeActionItem {
  const _HomeActionItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.priority,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final _HomeActionPriority priority;
  final VoidCallback? onTap;
}

class _HomeActionStyle {
  const _HomeActionStyle(this.background, this.foreground);

  final Color background;
  final Color foreground;

  factory _HomeActionStyle.from(_HomeActionPriority priority) =>
      switch (priority) {
        _HomeActionPriority.urgent => const _HomeActionStyle(
          AppColors.errorSoft,
          AppColors.error,
        ),
        _HomeActionPriority.warning => const _HomeActionStyle(
          AppColors.warningSoft,
          AppColors.warning,
        ),
        _HomeActionPriority.info => const _HomeActionStyle(
          AppColors.infoSoft,
          AppColors.info,
        ),
        _HomeActionPriority.success => const _HomeActionStyle(
          AppColors.successSoft,
          AppColors.success,
        ),
      };
}

class _VehicleHealthStyle {
  const _VehicleHealthStyle(this.background, this.foreground, this.icon);

  final Color background;
  final Color foreground;
  final IconData icon;

  factory _VehicleHealthStyle.from(String? status) => switch (status) {
    'GOOD' => const _VehicleHealthStyle(
      AppColors.successSoft,
      AppColors.success,
      Icons.verified_outlined,
    ),
    'WATCH' => const _VehicleHealthStyle(
      AppColors.warningSoft,
      AppColors.warning,
      Icons.visibility_outlined,
    ),
    'ACTION_NEEDED' => const _VehicleHealthStyle(
      AppColors.errorSoft,
      AppColors.error,
      Icons.priority_high,
    ),
    _ => const _VehicleHealthStyle(
      AppColors.infoSoft,
      AppColors.info,
      Icons.fact_check_outlined,
    ),
  };
}

String _formatDate(DateTime value) {
  final local = value.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  return '$day/$month/${local.year}';
}

String _formatInteger(int value) {
  final raw = value.toString();
  final buffer = StringBuffer();
  for (var index = 0; index < raw.length; index++) {
    if (index > 0 && (raw.length - index) % 3 == 0) buffer.write(' ');
    buffer.write(raw[index]);
  }
  return buffer.toString();
}
