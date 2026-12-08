import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_bottom_nav.dart';

class NearbyPage extends StatelessWidget {
  const NearbyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Autour de moi'), actions: const [AccountShortcut()]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
        children: [
          Text(
            'Que recherchez-vous ?',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          _NearbyServiceCard(
            icon: Icons.local_gas_station_rounded,
            title: 'Une station-service',
            description:
                'Prix des carburants',
            foreground: AppColors.success,
            background: AppColors.successSoft,
            onTap: () => context.push<void>('/fuel-prices'),
          ),
          const SizedBox(height: 12),
          _NearbyServiceCard(
            icon: Icons.ev_station_rounded,
            title: 'Une borne de recharge',
            description:
                'Connecteurs et puissance',
            foreground: AppColors.accent,
            background: AppColors.softPrimary,
            onTap: () => context.push<void>('/charging-prices'),
          ),
          const SizedBox(height: 12),
          _NearbyServiceCard(
            icon: Icons.local_parking_rounded,
            title: 'Un parking',
            description:
                'Places et tarifs',
            foreground: AppColors.warning,
            background: AppColors.warningSoft,
            onTap: () => context.push<void>('/parking'),
          ),
          const SizedBox(height: 12),
          _NearbyServiceCard(
            icon: Icons.fact_check_outlined,
            title: 'Un contrôle technique',
            description:
                'Centres et tarifs',
            foreground: AppColors.info,
            background: AppColors.infoSoft,
            onTap: () => context.push<void>('/technical-controls'),
          ),
          const SizedBox(height: 18),
          const _LocationPrivacyNote(),
        ],
      ),
      bottomNavigationBar: const AppBottomNav(currentIndex: 3),
    );
  }
}

class _NearbyServiceCard extends StatelessWidget {
  const _NearbyServiceCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.foreground,
    required this.background,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final Color foreground;
  final Color background;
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
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Icon(icon, color: foreground, size: 29),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 5),
                    Text(
                      description,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),

                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, color: foreground),
            ],
          ),
        ),
      ),
    );
  }
}

class _LocationPrivacyNote extends StatelessWidget {
  const _LocationPrivacyNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.location_on_outlined, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Utilisez votre position ou choisissez un lieu.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
