import 'package:autoclair_app/features/commercial_offers/commercial_offer_models.dart';
import 'package:autoclair_app/features/commercial_offers/commercial_offers_page.dart';
import 'package:autoclair_app/features/commercial_offers/commercial_offers_service.dart';
import 'package:autoclair_app/features/vehicles/vehicle.dart';
import 'package:autoclair_app/features/vehicles/vehicle_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Garage extends VehicleService {
  List<Vehicle> vehicles = [];
  @override
  Future<List<Vehicle>> fetchVehicles() async => vehicles;
}

class _Offers extends CommercialOffersService {
  final ids = <String>[];
  @override
  Future<CommercialOfferBundle> fetchVehicleOffers(String vehicleId,
      {int limit = 120}) async {
    ids.add(vehicleId);
    return CommercialOfferBundle(
      vehicleId: vehicleId,
      vehicleName: 'Test',
      offers: const [],
      generatedAt: DateTime.utc(2026, 12, 8),
      activeSourceCount: 0,
      activeOfferCount: 0,
    );
  }
}

Vehicle _vehicle(String id, String model) => Vehicle(
  id: id, userId: 'test-owner', make: 'Test', model: model,
  isPrimary: true, createdAt: DateTime.utc(2026), updatedAt: DateTime.utc(2026),
);

void main() {
  testWidgets('empty garage cannot reset preferences for a null vehicle',
      (tester) async {
    final garage = _Garage();
    final offers = _Offers();
    await tester.pumpWidget(MaterialApp(home: CommercialOffersPage(
      vehicleService: garage, offersService: offers,
    )));
    await tester.pumpAndSettle();
    expect(tester.widget<PopupMenuButton<String>>(
      find.byType(PopupMenuButton<String>)).enabled, isFalse);
    expect(offers.ids, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('refresh replaces a deleted vehicle with the current garage',
      (tester) async {
    final garage = _Garage()..vehicles = [_vehicle('old', 'Ancien')];
    final offers = _Offers();
    await tester.pumpWidget(MaterialApp(home: CommercialOffersPage(
      vehicleService: garage, offersService: offers,
    )));
    await tester.pumpAndSettle();
    expect(offers.ids, ['old']);
    garage.vehicles = [_vehicle('new', 'Nouveau')];
    await tester.tap(find.byTooltip('Actualiser les résultats'));
    await tester.pumpAndSettle();
    expect(offers.ids, ['old', 'new']);
    expect(tester.takeException(), isNull);
  });
}
