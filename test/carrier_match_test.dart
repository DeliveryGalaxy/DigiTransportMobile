import 'package:digi_transport/models/delivery.dart';
import 'package:digi_transport/models/scan_record.dart';
import 'package:digi_transport/services/carrier_match.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('matching carrier AFM can start the route', () {
    expect(
      canActAsCarrier(
        plated: false,
        companyAfm: 'EL 900000001',
        carrierAfm: '900000001, 900000002',
      ),
      isTrue,
    );
    expect(
      canActAsCarrier(
        plated: false,
        companyAfm: '123456789',
        carrierAfm: '900000001',
      ),
      isFalse,
    );
    expect(
      canActAsCarrier(
        plated: true,
        companyAfm: '123456789',
        carrierAfm: '',
      ),
      isTrue,
    );

    final next = withCarrierRouteActions(
      const NextStatusesBy(),
      actsAsCarrier: true,
      status: DeliveryStatus.registered,
    );
    expect(next.aade.single.id, 'registerTransfer');
    expect(next.aade.single.label, 'Έναρξη διακίνησης');

    final unknown = withCarrierRouteActions(
      const NextStatusesBy(),
      actsAsCarrier: true,
      status: DeliveryStatus.unknown,
    );
    expect(unknown.aade.single.id, 'registerTransfer');
    expect(unknown.aade.single.label, 'Έναρξη διακίνησης');
  });
}
