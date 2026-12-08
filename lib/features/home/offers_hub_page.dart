import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_bottom_nav.dart';

class OffersHubPage extends StatelessWidget {
  const OffersHubPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Bons plans'), actions: const [AccountShortcut()]),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _OfferChoice(icon: Icons.build_outlined, title: 'Pour ma voiture',
          subtitle: 'Entretien, pneus, réparations',
          onTap: () => context.push<void>('/bons-plans/vehicule')),
        const SizedBox(height: 12),
        _OfferChoice(icon: Icons.directions_car_outlined, title: 'Changer de voiture',
          subtitle: 'Offres de voitures neuves et d’occasion',
          onTap: () => context.push<void>('/offers')),
      ],
    ),
    bottomNavigationBar: const AppBottomNav(currentIndex: 4),
  );
}
class _OfferChoice extends StatelessWidget {
  const _OfferChoice({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      leading: Icon(icon, color: AppColors.primary),
      title: Text(title, style: Theme.of(context).textTheme.titleMedium),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    ),
  );
}
