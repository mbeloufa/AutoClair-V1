import 'package:autoclair_app/core/widgets/app_bottom_nav.dart';
import 'package:autoclair_app/core/widgets/app_logo.dart';
import 'package:autoclair_app/features/home/home_page.dart';
import 'package:autoclair_app/features/home/offers_hub_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('all five tabs reach the correct route and account remains separate', (tester) async {
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        for (var i = 0; i < AppBottomNav.locations.length; i++)
          GoRoute(path: AppBottomNav.locations[i], builder: (context, state) =>
            Scaffold(appBar: AppBar(actions: const [AccountShortcut()]),
              body: Text('page-$i'), bottomNavigationBar: AppBottomNav(currentIndex: i))),
        GoRoute(path: '/account', builder: (context, state) => const Scaffold(body: Text('account-page'))),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    final names = ['Accueil', 'Garage', 'Analyser', 'Autour', 'Bons plans'];
    for (final i in [1, 2, 3, 4, 0]) {
      await tester.tap(find.text(names[i]));
      await tester.pumpAndSettle();
      expect(find.text('page-$i'), findsOneWidget);
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, i);
    }
    await tester.tap(find.byTooltip('Mon compte'));
    await tester.pumpAndSettle();
    expect(find.text('account-page'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('page-0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home shortcuts remain usable at 280 px and large text', (tester) async {
    await tester.binding.setSurfaceSize(const Size(280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taps = <String>[];
    await tester.pumpWidget(MaterialApp(home: MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
      child: Scaffold(appBar: AppBar(title: const AppLogo(compact: true)),
        body: SingleChildScrollView(child: Padding(padding: const EdgeInsets.all(16),
          child: RoadmapHomeLinks(onNearby: () => taps.add('nearby'),
            onOffers: () => taps.add('offers'), onPurchase: () => taps.add('purchase'),
            onSale: () => taps.add('sale'))))),
    )));
    await tester.pumpAndSettle();
    for (final entry in ['Autour de moi','Bons plans','Acheter une voiture','Vendre ma voiture']) {
      final target = find.text(entry);
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    expect(taps, ['nearby','offers','purchase','sale']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offers hub separates existing car from purchase', (tester) async {
    final router = GoRouter(initialLocation: '/bons-plans', routes: [
      GoRoute(path: '/bons-plans', builder: (_, _) => const OffersHubPage()),
      GoRoute(path: '/bons-plans/vehicule', builder: (_, _) => const Scaffold(body: Text('apv-route'))),
      GoRoute(path: '/offers', builder: (_, _) => const Scaffold(body: Text('purchase-route'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pour ma voiture'));
    await tester.pumpAndSettle();
    expect(find.text('apv-route'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Changer de voiture'));
    await tester.pumpAndSettle();
    expect(find.text('purchase-route'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
