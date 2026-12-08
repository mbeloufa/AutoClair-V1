import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:autoclair_app/features/commercial_offers/purchase_offer_search_page.dart';
import 'package:autoclair_app/features/commercial_offers/purchase_offer_search_service.dart';

class _FakeSearch extends PurchaseOfferSearchService {
  final calls = <PurchaseOfferSearchCriteria>[];
  final replies = <Completer<PurchaseOfferSearchBundle>>[];

  @override
  Future<PurchaseOfferSearchBundle> search({
    PurchaseOfferSearchCriteria criteria = const PurchaseOfferSearchCriteria(),
    int limit = 100,
  }) {
    calls.add(criteria);
    final reply = Completer<PurchaseOfferSearchBundle>();
    replies.add(reply);
    return reply.future;
  }
}

PurchaseOfferSearchBundle _bundle({List<String> brands = const ['Renault']}) =>
    PurchaseOfferSearchBundle(
      offers: const [],
      availableBrands: brands,
      generatedAt: DateTime.utc(2026, 12, 8),
      totalCount: 0,
    );

void main() {
  testWidgets('a newer refresh wins over an earlier pending response', (tester) async {
    await tester.binding.setSurfaceSize(const Size(480, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fake = _FakeSearch();
    await tester.pumpWidget(MaterialApp(home: PurchaseOfferSearchPage(service: fake)));
    expect(fake.calls, hasLength(1));
    final refresh = tester.widget<RefreshIndicator>(find.byType(RefreshIndicator));
    final pending = refresh.onRefresh();
    await tester.pump();
    expect(fake.calls, hasLength(2));
    fake.replies[1].complete(_bundle(brands: ['Peugeot']));
    await tester.pump();
    await pending;
    await tester.pumpAndSettle();
    fake.replies[0].complete(_bundle(brands: ['Renault']));
    await tester.pumpAndSettle();
    final brandField = find.byKey(const ValueKey('purchase-offer-brand-filter'));
    await tester.ensureVisible(brandField);
    await tester.tap(brandField);
    await tester.pumpAndSettle();
    expect(find.text('Peugeot'), findsOneWidget);
    expect(find.text('Renault'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reset clears the visible model, brand, type and fuel', (tester) async {
    await tester.binding.setSurfaceSize(const Size(480, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fake = _FakeSearch();
    await tester.pumpWidget(MaterialApp(home: PurchaseOfferSearchPage(service: fake)));
    fake.replies.single.complete(_bundle());
    await tester.pumpAndSettle();
    final model = find.byKey(const ValueKey('purchase-offer-model-filter'));
    await tester.ensureVisible(model);
    await tester.enterText(model, 'Clio');
    final brand = find.byKey(const ValueKey('purchase-offer-brand-filter'));
    await tester.ensureVisible(brand);
    await tester.tap(brand);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Renault').last);
    await tester.pumpAndSettle();
    final kind = find.byKey(const ValueKey('purchase-offer-kind-filter'));
    await tester.ensureVisible(kind);
    await tester.tap(kind);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Neuf').last);
    await tester.pumpAndSettle();
    final fuel = find.byKey(const ValueKey('purchase-offer-fuel-filter'));
    await tester.ensureVisible(fuel);
    await tester.tap(fuel);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Électrique').last);
    await tester.pumpAndSettle();
    final reset = find.text('Réinitialiser les critères');
    await tester.ensureVisible(reset);
    await tester.tap(reset);
    await tester.pump();
    expect(fake.calls.last.isEmpty, isTrue);
    fake.replies.last.complete(_bundle());
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(model).controller!.text, isEmpty);
    expect(tester.state<FormFieldState<String?>>(brand).value, isNull);
    expect(tester.state<FormFieldState<String>>(kind).value, 'ALL');
    expect(tester.state<FormFieldState<String>>(fuel).value, 'ALL');
    expect(tester.takeException(), isNull);
  });
}
