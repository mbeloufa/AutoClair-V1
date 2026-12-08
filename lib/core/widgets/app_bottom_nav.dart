import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class AppBottomNav extends StatelessWidget {
  const AppBottomNav({required this.currentIndex, super.key});
  final int currentIndex;
  static const locations = <String>[
    '/home', '/vehicles', '/history', '/nearby', '/bons-plans',
  ];
  @override
  Widget build(BuildContext context) => NavigationBar(
    selectedIndex: currentIndex,
    onDestinationSelected: (index) {
      if (index != currentIndex) context.go(locations[index]);
    },
    destinations: const [
      NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Accueil'),
      NavigationDestination(icon: Icon(Icons.directions_car_outlined), selectedIcon: Icon(Icons.directions_car), label: 'Garage'),
      NavigationDestination(icon: Icon(Icons.document_scanner_outlined), selectedIcon: Icon(Icons.document_scanner), label: 'Analyser'),
      NavigationDestination(icon: Icon(Icons.near_me_outlined), selectedIcon: Icon(Icons.near_me), label: 'Autour'),
      NavigationDestination(icon: Icon(Icons.local_offer_outlined), selectedIcon: Icon(Icons.local_offer), label: 'Bons plans'),
    ],
  );
}

class AccountShortcut extends StatelessWidget {
  const AccountShortcut({super.key});
  @override
  Widget build(BuildContext context) => IconButton(
    key: const ValueKey('roadmap-account-shortcut'),
    tooltip: 'Mon compte',
    icon: const Icon(Icons.account_circle_outlined),
    onPressed: () => context.push<void>('/account'),
  );
}
