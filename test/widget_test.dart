import 'package:digi_transport/app.dart';
import 'package:digi_transport/models/app_settings.dart';
import 'package:digi_transport/models/delivery.dart';
import 'package:digi_transport/models/scan_record.dart';
import 'package:digi_transport/screens/home_screen.dart';
import 'package:digi_transport/screens/onboarding_screen.dart';
import 'package:digi_transport/screens/qr_action_modal.dart';
import 'package:digi_transport/screens/scan_detail_sheet.dart';
import 'package:digi_transport/services/digi_api.dart';
import 'package:digi_transport/services/scan_history_store.dart';
import 'fake_digi_api.dart';
import 'package:digi_transport/services/settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('home shows the app name', (tester) async {
    await tester.pumpWidget(const DigiTransportApp());
    await tester.pump();

    expect(find.text('DigiTransport'), findsOneWidget);
  });

  Future<void> seedReadyProfile() async {
    SharedPreferences.setMockInitialValues({
      SettingsStore.companyIdKey: 1,
      SettingsStore.companyConfirmedKey: true,
      SettingsStore.companyNameKey: 'ACME',
      SettingsStore.firstNameKey: 'Nikos',
      SettingsStore.lastNameKey: 'Papas',
      SettingsStore.identityUserIdKey: 'ABC1234',
      SettingsStore.tokenKey: 'token',
    });
  }

  testWidgets('QR button opens the action modal', (tester) async {
    await seedReadyProfile();
    await tester.pumpWidget(const DigiTransportApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.qr_code_2));
    await tester.pump();
    await tester.pump();

    expect(find.text('Σάρωση'), findsWidgets);
    expect(find.text('Έναρξη Δρομολογίου'), findsNothing);
    expect(find.text('Παραλαβή'), findsNothing);
  });

  testWidgets('settings persist first name', (tester) async {
    await seedReadyProfile();
    await tester.pumpWidget(const DigiTransportApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'driver01');
    await tester.tap(find.text('Αποθήκευση'));
    await tester.pumpAndSettle();

    expect(find.text('Αποθηκεύτηκε'), findsOneWidget);

    await tester.pumpWidget(const DigiTransportApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pumpAndSettle();

    expect(find.text('driver01'), findsOneWidget);
  });

  testWidgets('change vehicle dialog opens', (tester) async {
    SharedPreferences.setMockInitialValues({
      SettingsStore.companyIdKey: 1,
      SettingsStore.companyConfirmedKey: true,
      SettingsStore.isMetaforikiKey: true,
      SettingsStore.identityUserIdKey: 'ABC1234',
      SettingsStore.tokenKey: 'token',
      SettingsStore.firstNameKey: 'Nikos',
      SettingsStore.lastNameKey: 'Papas',
    });
    await tester.pumpWidget(
      MaterialApp(home: HomeScreen(api: FakeDigiApi())),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Αλλαγή'));
    await tester.pumpAndSettle();

    expect(find.text('Αλλαγή οχήματος'), findsOneWidget);
    expect(find.text('Πινακίδα'), findsOneWidget);

    await tester.tap(find.text('Άκυρο'));
    await tester.pumpAndSettle();

    expect(find.text('Αλλαγή οχήματος'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('change company restarts onboarding and keeps the name', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      SettingsStore.companyIdKey: 1,
      SettingsStore.companyConfirmedKey: true,
      SettingsStore.companyNameKey: 'ACME',
      SettingsStore.companyAfmKey: '111111111',
      SettingsStore.afmKey: '111111111',
      SettingsStore.usernameKey: 'acme-user',
      SettingsStore.tokenKey: 'token',
      SettingsStore.firstNameKey: 'Nikos',
      SettingsStore.lastNameKey: 'Papas',
      SettingsStore.identityUserIdKey: 'ABC1234',
      SettingsStore.pinKey: '1234',
      SettingsStore.lastVehicleNumberKey: 'IKE1234',
      SettingsStore.lastTransportTypeKey: 1,
      SettingsStore.lastTrailerNumberKey: 'TRL1',
      ScanHistoryStore.historyKey: '[{"id":"1"}]',
    });
    await tester.pumpWidget(const DigiTransportApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Αλλαγή εταιρείας'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Αλλαγή'));
    await tester.pumpAndSettle();

    expect(find.text('ΑΦΜ εταιρείας'), findsOneWidget);

    final store = SettingsStore();
    final settings = await store.load();
    expect(settings.firstName, 'Nikos');
    expect(settings.lastName, 'Papas');
    expect(settings.companyConfirmed, isFalse);
    expect(settings.companyId, 0);
    expect(settings.companyName, isEmpty);
    expect(settings.token, isEmpty);
    expect(settings.identityUserId, isEmpty);
    expect(await store.loadLastVehicleNumber(), isEmpty);
    expect(await store.loadLastTrailerNumber(), isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(ScanHistoryStore.historyKey), isNull);
  });

  testWidgets('name step keeps the saved first and last name', (tester) async {
    final api = FakeDigiApi(
      company: const CompanyDetails(
        id: 9,
        name: 'Νέα Εταιρεία',
        username: 'new-user',
        afm: '999999999',
        subscriptionKey: 'key',
        isMetaforiki: false,
        isContainer: false,
        isOther: true,
        shouldDisplayPlated: false,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: OnboardingScreen(
          settings: const AppSettings(firstName: 'Nikos', lastName: 'Papas'),
          onReady: (_) {},
          api: api,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '999999999');
    await tester.tap(find.text('Συνέχεια'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('Τα στοιχεία σου'), findsOneWidget);
    expect(find.text('Nikos'), findsOneWidget);
    expect(find.text('Papas'), findsOneWidget);
  });

  testWidgets('afm step asks for a value', (tester) async {
    await tester.pumpWidget(const DigiTransportApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Συνέχεια'));
    await tester.pumpAndSettle();

    expect(find.text('Συμπλήρωσε ΑΦΜ.'), findsOneWidget);
  });

  test('settings store writes values locally', () async {
    final store = SettingsStore();
    await store.save(
      const AppSettings(
        username: 'nick',
        afm: '999999999',
        subscriptionKey: 'abc',
      ),
    );

    final loaded = await store.load();
    expect(loaded.username, 'nick');
    expect(loaded.afm, '999999999');
    expect(loaded.subscriptionKey, 'abc');
    expect(loaded.environment, AadeEnvironment.development);
  });

  ScanRecord sampleScan({
    required String id,
    required QrFlowAction action,
    required DeliveryStatus status,
    DateTime? scannedAt,
    String? invoiceMark,
    String? vehicleNumber,
    bool vehicleFromDocument = false,
    int? packagingType,
    int? packagingQuantity,
    String? packagingTitle,
    String? carrierAfm,
    List<ScanAction> actions = const [],
  }) {
    return ScanRecord(
      id: id,
      qrUrl: 'https://example.com/fd/$id',
      action: action,
      scannedAt: scannedAt ?? DateTime(2026, 9, 1, 10),
      status: status,
      invoiceMark: invoiceMark,
      vehicleNumber: vehicleNumber,
      carrierAfm: carrierAfm,
      vehicleFromDocument: vehicleFromDocument,
      packagingType: packagingType,
      packagingQuantity: packagingQuantity,
      packagingTitle: packagingTitle,
      actions: actions,
    );
  }

  testWidgets('QR start flow shows AADE status instead of the scanned URL', (
    tester,
  ) async {
    const qrUrl =
        'https://beta-epsilondigital.epsilonnet.gr/fd/d16134dbe38e49e8709308def398fa17:6';
    final scan = sampleScan(
      id: '1',
      action: QrFlowAction.startRoute,
      status: DeliveryStatus.registered,
      invoiceMark: '111111111111111',
      actions: const [
        ScanAction(id: 'registerTransfer', label: 'Έναρξη διακίνησης'),
      ],
    );
    final api = FakeDigiApi(
      scans: [scan],
      openResult: OpenScanResult(scan: scan, existed: false),
      refreshed: scan,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: QrActionModal(
          onFinished: () {},
          api: api,
          scanQr: (_) async => qrUrl,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text(qrUrl), findsNothing);
    expect(find.text('Εκδόθηκε'), findsWidgets);
    expect(find.text('Έναρξη διακίνησης'), findsOneWidget);
    expect(find.text('ΜΑΡΚ 111111111111111'), findsOneWidget);
  });

  testWidgets('start route uses vehicle number from the delivery note', (
    tester,
  ) async {
    const qrUrl = 'https://example.com/fd/abc:6';
    final scan = sampleScan(
      id: '1',
      action: QrFlowAction.startRoute,
      status: DeliveryStatus.registered,
      invoiceMark: '111111111111111',
      vehicleNumber: 'IYY1234',
      vehicleFromDocument: true,
    );
    final api = FakeDigiApi(
      scans: [scan],
      openResult: OpenScanResult(scan: scan, existed: false),
      refreshed: scan,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: QrActionModal(
          onFinished: () {},
          api: api,
          scanQr: (_) async => qrUrl,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    expect(find.text('IYY1234'), findsOneWidget);
    expect(find.text('Αριθμός κυκλοφορίας'), findsNothing);
  });

  testWidgets('mismatched plate sends the app plate unless change is pressed', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      SettingsStore.isMetaforikiKey: true,
      SettingsStore.identityUserIdKey: 'IKE1234',
    });
    final scan = sampleScan(
      id: '1',
      action: QrFlowAction.startRoute,
      status: DeliveryStatus.registered,
      vehicleNumber: 'KIA8876',
      vehicleFromDocument: true,
      actions: const [
        ScanAction(id: 'registerTransfer', label: 'Έναρξη διακίνησης'),
      ],
    );
    final api = FakeDigiApi(scans: [scan], refreshed: scan);

    await tester.pumpWidget(
      MaterialApp(
        home: ScanDetailPage(record: scan, api: api),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.text('Έναρξη διακίνησης'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining(
        'Η πινακίδα στο δελτίο αποστολής είναι η KIA8876 ενώ εσείς έχετε το αυτοκίνητο IKE1234.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('OK'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(api.lastTransferVehicle, 'IKE1234');
  });

  testWidgets('home lists scans newest first and deletes only from the list', (
    tester,
  ) async {
    final newer = sampleScan(
      id: 'new',
      action: QrFlowAction.receive,
      status: DeliveryStatus.inTransit,
      scannedAt: DateTime(2026, 9, 11, 15, 30),
      invoiceMark: '999',
    );
    final older = sampleScan(
      id: 'old',
      action: QrFlowAction.startRoute,
      status: DeliveryStatus.registered,
      scannedAt: DateTime(2026, 1, 1, 10),
    );
    final api = FakeDigiApi(scans: [newer, older], refreshed: newer);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HomeScreen(api: api)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Σε διακίνηση'), findsOneWidget);
    expect(find.text('Εκδόθηκε'), findsOneWidget);
    final cardWidth = tester.getSize(
      find.ancestor(
        of: find.text('Σε διακίνηση'),
        matching: find.byType(Material),
      ).first,
    ).width;
    final listWidth = tester.getSize(find.byType(ListView)).width;
    expect(cardWidth, listWidth);
    expect(
      tester.getTopLeft(find.text('Σε διακίνηση')).dy <
          tester.getTopLeft(find.text('Εκδόθηκε')).dy,
      isTrue,
    );

    await tester.drag(find.text('Σε διακίνηση'), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.textContaining('Δεν αλλάζει κάτι στην ΑΑΔΕ'), findsOneWidget);

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('Σε διακίνηση'), findsNothing);
    expect(find.text('Εκδόθηκε'), findsOneWidget);
    expect(api.scans.map((record) => record.id), ['old']);
  });

  testWidgets('opening a list item refreshes AADE status when it changed', (
    tester,
  ) async {
    final saved = sampleScan(
      id: 'saved',
      action: QrFlowAction.startRoute,
      status: DeliveryStatus.registered,
      invoiceMark: '111',
    );
    final refreshed = saved.copyWith(
      status: DeliveryStatus.inTransit,
      vehicleNumber: 'IYY1234',
      actions: const [
        ScanAction(id: 'registerTransfer', label: 'Μεταφόρτωση'),
      ],
    );
    final api = FakeDigiApi(scans: [saved], refreshed: refreshed);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HomeScreen(api: api)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Εκδόθηκε'), findsOneWidget);

    await tester.tap(find.text('Εκδόθηκε'));
    await tester.pumpAndSettle();

    expect(find.text('Σε διακίνηση'), findsWidgets);
    expect(find.text('IYY1234'), findsOneWidget);
    expect(find.text('Έναρξη διακίνησης'), findsNothing);
    expect(find.text('Μεταφόρτωση'), findsOneWidget);
  });

  testWidgets('home card updates to the known status after an action', (
    tester,
  ) async {
    final scan = sampleScan(
      id: '1',
      action: QrFlowAction.receive,
      status: DeliveryStatus.inTransit,
      invoiceMark: '111',
    );
    final completed = scan.copyWith(status: DeliveryStatus.completed);
    final api = FakeDigiApi(
      scans: [scan],
      refreshed: scan,
      afterAction: completed,
    )..nextStatuses = const NextStatusesBy(
        dgtransport: [
          ScanAction(id: 'receiveAtHeadquarters', label: 'Παραλαβή στην έδρα'),
        ],
      );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HomeScreen(api: api)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Σε διακίνηση'), findsOneWidget);

    await tester.tap(find.text('Σε διακίνηση'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Παραλαβή στην έδρα'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('Ολοκληρώθηκε'), findsOneWidget);
    expect(find.text('Σε διακίνηση'), findsNothing);
    expect(api.lastChangeStatusAction, 'receiveAtHeadquarters');
  });

  testWidgets('scan detail shows DigiTransport steps before AADE options', (
    tester,
  ) async {
    final scan = sampleScan(
      id: '1',
      action: QrFlowAction.receive,
      status: DeliveryStatus.inTransit,
    );
    final api = FakeDigiApi(scans: [scan], refreshed: scan)
      ..nextStatuses = const NextStatusesBy(
        dgtransport: [
          ScanAction(id: 'receiveAtHeadquarters', label: 'Παραλαβή στην έδρα'),
        ],
        aade: [
          ScanAction(id: 'outcomeFull', label: 'Πλήρης παράδοση'),
        ],
      );

    await tester.pumpWidget(
      MaterialApp(
        home: ScanDetailPage(record: scan, api: api),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Παραλαβή στην έδρα'), findsOneWidget);
    expect(find.text('Πλήρης παράδοση'), findsNothing);
    await tester.tap(find.text('Περισσότερες επιλογές'));
    await tester.pump();
    expect(find.text('Πλήρης παράδοση'), findsOneWidget);
  });

  testWidgets('scanning a known MARK opens the saved card instead of the flow', (
    tester,
  ) async {
    const qrUrl = 'https://example.com/fd/abc:6';
    final saved = sampleScan(
      id: 'saved',
      action: QrFlowAction.startRoute,
      status: DeliveryStatus.inTransit,
      invoiceMark: '111111111111111',
      vehicleNumber: 'IYY1234',
      actions: const [
        ScanAction(id: 'registerTransfer', label: 'Μεταφόρτωση'),
      ],
    );
    final api = FakeDigiApi(
      scans: [saved],
      openResult: OpenScanResult(scan: saved, existed: true),
      refreshed: saved,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: QrActionModal(
          onFinished: () {},
          api: api,
          scanQr: (_) async => qrUrl,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('Διαγραφή'), findsNothing);
    expect(find.text('Έναρξη διακίνησης'), findsNothing);
    expect(find.text('Σε διακίνηση'), findsWidgets);
    expect(find.text('IYY1234'), findsOneWidget);
    expect(api.scans.map((record) => record.id), ['saved']);
  });

  testWidgets('issuer sees customer start and asks only for the plate', (
    tester,
  ) async {
    final scan = sampleScan(
      id: '1',
      action: QrFlowAction.startRoute,
      status: DeliveryStatus.registered,
      vehicleNumber: 'IYY1234',
      packagingType: 1,
      packagingQuantity: 4,
      packagingTitle: 'Παλέτα',
    );
    final api = FakeDigiApi(scans: [scan], refreshed: scan)
      ..nextStatuses = const NextStatusesBy(
        dgtransport: [
          ScanAction(
            id: 'startCustomerDelivery',
            label: 'Παράδοση στον πελάτη\nΈναρξη',
          ),
        ],
      );

    await tester.pumpWidget(
      MaterialApp(
        home: ScanDetailPage(record: scan, api: api),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Παράδοση στην έδρα μου'), findsNothing);
    expect(find.text('Παράδοση στον πελάτη\nΈναρξη'), findsOneWidget);

    await tester.tap(find.text('Παράδοση στον πελάτη\nΈναρξη'));
    await tester.pumpAndSettle();

    expect(find.text('IYY1234'), findsWidgets);
    expect(find.text('Πόσες συσκευασίες;'), findsNothing);
    expect(find.text('Είδος συσκευασίας'), findsNothing);
  });

  testWidgets('issuer delivery after start does not ask packaging', (tester) async {
    final scan = sampleScan(
      id: '1',
      action: QrFlowAction.startRoute,
      status: DeliveryStatus.inTransit,
      vehicleNumber: 'IYY1234',
    );
    final api = FakeDigiApi(scans: [scan], refreshed: scan)
      ..nextStatuses = const NextStatusesBy(
        dgtransport: [
          ScanAction(
            id: 'deliverToCustomer',
            label: 'Παράδοση στον πελάτη\nΠαράδοση',
          ),
        ],
      );

    await tester.pumpWidget(
      MaterialApp(
        home: ScanDetailPage(record: scan, api: api),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.text('Παράδοση στον πελάτη\nΠαράδοση'));
    await tester.pumpAndSettle();

    expect(find.text('Να δηλωθεί παράδοση στον πελάτη;'), findsOneWidget);
    expect(find.text('Πόσες συσκευασίες;'), findsNothing);
  });

  testWidgets('matching carrier AFM can start the route', (tester) async {
    SharedPreferences.setMockInitialValues({
      SettingsStore.companyAfmKey: '900000001',
      SettingsStore.isMetaforikiKey: false,
      SettingsStore.isContainerKey: false,
    });
    final scan = sampleScan(
      id: '1',
      action: QrFlowAction.startRoute,
      status: DeliveryStatus.registered,
      invoiceMark: '111',
      carrierAfm: '900000001',
    );
    final api = FakeDigiApi(scans: [scan], refreshed: scan)
      ..nextStatuses = const NextStatusesBy();

    await tester.pumpWidget(
      MaterialApp(
        home: ScanDetailPage(record: scan, api: api),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Έναρξη διακίνησης'), findsOneWidget);
  });

  testWidgets('completed notes show no actions', (tester) async {
    final scan = sampleScan(
      id: '1',
      action: QrFlowAction.startRoute,
      status: DeliveryStatus.completed,
      invoiceMark: '111',
    );
    final api = FakeDigiApi(scans: [scan], refreshed: scan)
      ..nextStatuses = const NextStatusesBy(
        dgtransport: [
          ScanAction(
            id: 'deliverToCustomer',
            label: 'Παράδοση στον πελάτη\nΠαράδοση',
          ),
        ],
        aade: [
          ScanAction(id: 'outcomeFull', label: 'Πλήρης παράδοση'),
        ],
      );

    await tester.pumpWidget(
      MaterialApp(
        home: ScanDetailPage(record: scan, api: api),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Ολοκληρώθηκε'), findsWidgets);
    expect(find.text('Παράδοση στον πελάτη\nΠαράδοση'), findsNothing);
    expect(find.text('Πλήρης παράδοση'), findsNothing);
    expect(find.text('Περισσότερες επιλογές'), findsNothing);
    expect(find.text('Δεν υπάρχει κάτι να δηλώσεις τώρα.'), findsOneWidget);
  });

  testWidgets('unknown status still offers carrier start', (tester) async {
    SharedPreferences.setMockInitialValues({
      SettingsStore.companyAfmKey: '900000001',
      SettingsStore.isMetaforikiKey: true,
    });
    final scan = sampleScan(
      id: '1',
      action: QrFlowAction.startRoute,
      status: DeliveryStatus.unknown,
      invoiceMark: '400016495975360',
      carrierAfm: '900000001',
    );
    final api = FakeDigiApi(scans: [scan], refreshed: scan)
      ..nextStatuses = const NextStatusesBy();

    await tester.pumpWidget(
      MaterialApp(
        home: ScanDetailPage(record: scan, api: api),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Άγνωστη κατάσταση'), findsWidgets);
    expect(find.text('Έναρξη διακίνησης'), findsOneWidget);
  });
}
