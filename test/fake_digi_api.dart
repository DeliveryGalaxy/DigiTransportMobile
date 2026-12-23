import 'package:digi_transport/models/delivery.dart';
import 'package:digi_transport/models/scan_record.dart';
import 'package:digi_transport/services/digi_api.dart';

class FakeDigiApi extends DigiApi {
  FakeDigiApi({
    List<ScanRecord>? scans,
    this.openResult,
    this.refreshed,
    this.afterAction,
    this.company,
  }) : scans = [...?scans],
       super(baseUrl: 'http://test.local', token: 'token', companyAfm: '123456789');

  List<ScanRecord> scans;
  OpenScanResult? openResult;
  ScanRecord? refreshed;
  ScanRecord? afterAction;
  CompanyDetails? company;
  NextStatusesBy? nextStatuses;
  String? lastTransferVehicle;
  String? lastChangeStatusAction;
  String? lastChangeStatusVehicle;
  int? lastPackagingQuantity;
  String? lastPackagingTitle;

  @override
  Future<CompanyDetails> lookupCompany(String afm) async {
    return company!;
  }

  @override
  Future<List<ScanRecord>> listScans() async => scans;

  @override
  Future<OpenScanResult> openScan({
    required String qrUrl,
    required QrFlowAction action,
  }) async {
    return openResult!;
  }

  @override
  Future<ScanRecord> refreshScan(String id) async {
    return refreshed ?? scans.firstWhere((scan) => scan.id == id);
  }

  @override
  Future<NextStatusesBy> getNextStatuses(String id) async {
    if (nextStatuses != null) {
      return nextStatuses!;
    }
    final scan = refreshed ?? scans.firstWhere((item) => item.id == id);
    return NextStatusesBy(aade: scan.actions);
  }

  @override
  Future<ScanRecord> changeStatus({
    required String id,
    required String action,
    int? packagingType,
    int? packagingQuantity,
    String? otherPackagingTypeTitle,
    String? vehicleNumber,
    bool startTransfer = false,
  }) async {
    lastChangeStatusAction = action;
    lastChangeStatusVehicle = vehicleNumber;
    lastPackagingQuantity = packagingQuantity;
    lastPackagingTitle = otherPackagingTypeTitle;
    return _storeUpdated(id);
  }

  @override
  Future<void> deleteScan(String id) async {
    scans = scans.where((scan) => scan.id != id).toList();
  }

  @override
  Future<List<DeliveryEvent>> history(String id) async => const [];

  @override
  Future<ScanRecord> registerTransfer({
    required String id,
    required String vehicleNumber,
    required int transportType,
    String? trailerNumber,
  }) async {
    lastTransferVehicle = vehicleNumber;
    return _storeUpdated(id);
  }

  @override
  Future<ScanRecord> confirmOutcome({
    required String id,
    required String outcome,
    int? packagingType,
    int? packagingQuantity,
    String? otherPackagingTypeTitle,
  }) async {
    return _storeUpdated(id);
  }

  ScanRecord _storeUpdated(String id) {
    final updated = afterAction ?? refreshed ?? scans.firstWhere((scan) => scan.id == id);
    scans = [
      for (final scan in scans)
        if (scan.id == id) updated else scan,
    ];
    return updated;
  }
}
