import '../models/delivery.dart';
import '../models/scan_record.dart';

String normalizeAfm(String? value) {
  return (value ?? '')
      .trim()
      .replaceFirst(RegExp(r'^EL', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s+'), '');
}

bool companyAfmMatchesCarrier(String? companyAfm, String? carrierAfm) {
  final company = normalizeAfm(companyAfm);
  if (company.isEmpty) return false;
  return (carrierAfm ?? '')
      .split(',')
      .map(normalizeAfm)
      .contains(company);
}

bool canActAsCarrier({
  required bool plated,
  required String companyAfm,
  String? carrierAfm,
}) {
  return plated || companyAfmMatchesCarrier(companyAfm, carrierAfm);
}

List<ScanAction> carrierActionsFor(DeliveryStatus status) {
  switch (status) {
    case DeliveryStatus.unknown:
    case DeliveryStatus.registered:
      return const [
        ScanAction(id: 'registerTransfer', label: 'Έναρξη διακίνησης'),
      ];
    case DeliveryStatus.inTransit:
      return const [
        ScanAction(id: 'registerTransfer', label: 'Μεταφόρτωση'),
        ScanAction(id: 'outcomeFull', label: 'Πλήρης παράδοση'),
        ScanAction(id: 'outcomePartial', label: 'Μερική παράδοση'),
        ScanAction(id: 'outcomeNone', label: 'Αποτυχία παράδοσης'),
      ];
    case DeliveryStatus.inTransitReturn:
      return const [
        ScanAction(id: 'registerTransfer', label: 'Συνέχεια επιστροφής'),
      ];
    case DeliveryStatus.rejected:
      return const [
        ScanAction(id: 'registerTransfer', label: 'Επιστροφή μετά από απόρριψη'),
      ];
    default:
      return const [];
  }
}

NextStatusesBy withCarrierRouteActions(
  NextStatusesBy next, {
  required bool actsAsCarrier,
  required DeliveryStatus status,
}) {
  if (!actsAsCarrier) return next;
  final ids = next.aade.map((action) => action.id).toSet();
  final missing = carrierActionsFor(status)
      .where((action) => !ids.contains(action.id))
      .toList();
  if (missing.isEmpty) return next;
  return NextStatusesBy(
    dgtransport: next.dgtransport,
    aade: [...next.aade, ...missing],
    rest: next.rest,
  );
}
