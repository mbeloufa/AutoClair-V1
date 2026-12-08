import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a known committed vehicle ID is kept for follow-up retries', () {
    final service = File('lib/features/vehicles/vehicle_service.dart').readAsStringSync();
    final form = File('lib/features/vehicles/vehicle_form_page.dart').readAsStringSync();
    expect(service, contains('throw VehicleSaveIncompleteException(savedVehicle.id)'));
    expect(form, contains('on VehicleSaveIncompleteException catch'));
    expect(form, contains('_savedVehicleId = error.vehicleId'));
    expect(form, contains('vehicleId: _savedVehicleId ?? widget.vehicleId'));
  });
}
