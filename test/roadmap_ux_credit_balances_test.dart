import 'package:autoclair_app/features/premium/premium_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('server credit sources are summed and labelled without technical keys', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body:
      CommercialBalancesView(balances: {
        'document': {'subscription': 4, 'purchased': 2, 'offered': 1},
        'vehicle_360': {'subscription': 0, 'purchased': 0, 'offered': 0},
      }),
    )));
    expect(find.text('Analyses de documents'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('Bilans 360'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.textContaining('subscription'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unavailable credits are not displayed as zero', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body:
      CommercialBalancesView(balances: {}),
    )));
    expect(find.text('Crédits non affichables pour le moment.'), findsOneWidget);
    expect(find.text('0'), findsNothing);
  });

  testWidgets('invalid server values are not silently counted', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body:
      CommercialBalancesView(balances: {
        'document': {'subscription': 4, 'purchased': -2, 'offered': 1},
      }),
    )));
    expect(find.text('À vérifier'), findsOneWidget);
    expect(find.text('3'), findsNothing);
  });
}
