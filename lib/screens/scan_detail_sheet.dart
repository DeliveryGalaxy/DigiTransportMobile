import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/delivery.dart';
import '../models/scan_record.dart';
import '../services/carrier_match.dart';
import '../services/digi_api.dart';
import '../services/plate_text.dart';
import '../services/settings_store.dart';
import '../theme/app_theme.dart';
import 'change_vehicle_dialog.dart';

enum _PlateChoice { change, ok }

class _PartialDelivery {
  const _PartialDelivery({
    required this.quantity,
    required this.title,
    this.vehicleNumber = '',
  });

  final int? quantity;
  final String title;
  final String vehicleNumber;
}

class ScanDetailPage extends StatefulWidget {
  const ScanDetailPage({
    super.key,
    required this.record,
    required this.api,
    this.onChanged,
  });

  final ScanRecord record;
  final DigiApi api;
  final ValueChanged<ScanRecord>? onChanged;

  @override
  State<ScanDetailPage> createState() => _ScanDetailPageState();
}

class _ScanDetailPageState extends State<ScanDetailPage> {
  late ScanRecord _record;
  bool _busy = false;
  bool _loadingStatus = true;
  bool _loadingHistory = true;
  bool _showMoreOptions = false;
  NextStatusesBy _nextStatuses = const NextStatusesBy();
  List<DeliveryEvent> _events = [];
  String? _historyError;

  @override
  void initState() {
    super.initState();
    _record = widget.record;
    _refresh();
    _loadHistory();
  }

  Future<void> _refresh() async {
    try {
      final updated = await widget.api.refreshScan(_record.id);
      NextStatusesBy next;
      try {
        next = await widget.api.getNextStatuses(_record.id);
      } on DigiApiException {
        next = NextStatusesBy(aade: updated.actions);
      }
      final settings = await SettingsStore().load();
      if (updated.status == DeliveryStatus.completed) {
        next = const NextStatusesBy();
      } else {
        next = withCarrierRouteActions(
          next,
          actsAsCarrier: canActAsCarrier(
            plated: settings.shouldDisplayPlated,
            companyAfm: settings.companyAfm,
            carrierAfm: updated.carrierAfm,
          ),
          status: updated.status,
        );
      }
      if (!mounted) return;
      setState(() {
        _record = updated;
        _nextStatuses = next;
        _loadingStatus = false;
      });
      widget.onChanged?.call(updated);
    } on DigiApiException {
      if (!mounted) return;
      setState(() => _loadingStatus = false);
    }
  }

  Future<void> _loadHistory() async {
    try {
      final events = await widget.api.history(_record.id);
      if (!mounted) return;
      setState(() {
        _loadingHistory = false;
        _events = events;
      });
    } on DigiApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingHistory = false;
        _historyError = error.message;
      });
    }
  }

  Future<void> _onAction(ScanAction action) async {
    switch (action.id) {
      case 'receiveAtHeadquarters':
        if (await _confirm('Να δηλωθεί παραλαβή στην έδρα;')) {
          await _submitChangeStatus(action.id);
        }
      case 'receiveFromSupplier':
        await _receiveFromSupplier();
      case 'startCustomerDelivery':
        await _startCustomerDelivery();
      case 'deliverToCustomer':
        await _deliverToCustomer(action);
      case 'registerTransfer':
        await _transfer(action.label);
      case 'outcomeFull':
        if (await _confirm('Να δηλωθεί πλήρης παράδοση;')) {
          await _submitOutcome(DeliveryOutcome.full);
        }
      case 'outcomeNone':
        if (await _confirm('Να δηλωθεί ότι η παράδοση δεν έγινε;')) {
          await _submitOutcome(DeliveryOutcome.none);
        }
      case 'outcomePartial':
        await _partial();
      case 'reject':
        await _reject();
    }
  }

  Future<void> _receiveFromSupplier() async {
    final result = await _askPackagingDetails(title: 'Παραλαβή από προμηθευτή');
    if (result == null || !mounted) return;
    if (result.quantity == null || result.quantity! <= 0) {
      _showMessage('Συμπλήρωσε πλήθος συσκευασιών.');
      return;
    }
    if (result.title.isEmpty) {
      _showMessage('Συμπλήρωσε είδος συσκευασίας.');
      return;
    }
    final startTransfer = await _confirm('Να γίνει και έναρξη διακίνησης με το όχημά σου;');
    await _submitChangeStatus(
      'receiveFromSupplier',
      packagingType: _packagingTypeFor(result.title),
      packagingQuantity: result.quantity,
      otherPackagingTypeTitle: result.title,
      startTransfer: startTransfer,
    );
  }

  Future<void> _startCustomerDelivery() async {
    final result = await _askPackagingDetails(
      title: 'Παράδοση στον πελάτη',
      askVehicle: true,
      askPackaging: false,
    );
    if (result == null || !mounted) return;
    if (result.vehicleNumber.isEmpty) {
      _showMessage('Συμπλήρωσε αριθμό κυκλοφορίας.');
      return;
    }
    await _submitChangeStatus(
      'startCustomerDelivery',
      vehicleNumber: result.vehicleNumber,
    );
  }

  Future<void> _deliverToCustomer(ScanAction action) async {
    if (!action.requiresPackaging) {
      if (await _confirm('Να δηλωθεί παράδοση στον πελάτη;')) {
        await _submitChangeStatus('deliverToCustomer');
      }
      return;
    }
    final result = await _askPackagingDetails(title: 'Παράδοση στον πελάτη');
    if (result == null || !mounted) return;
    if (result.quantity == null || result.quantity! <= 0) {
      _showMessage('Συμπλήρωσε πλήθος συσκευασιών.');
      return;
    }
    if (result.title.isEmpty) {
      _showMessage('Συμπλήρωσε είδος συσκευασίας.');
      return;
    }
    await _submitChangeStatus(
      'deliverToCustomer',
      packagingType: _packagingTypeFor(result.title),
      packagingQuantity: result.quantity,
      otherPackagingTypeTitle: result.title,
    );
  }

  int _packagingTypeFor(String title) {
    if (_record.packagingType != null && title == _record.packagingLabel) {
      return _record.packagingType!;
    }
    return 6;
  }

  Future<_PartialDelivery?> _askPackagingDetails({
    required String title,
    bool askVehicle = false,
    bool askPackaging = true,
  }) async {
    final settings = askVehicle ? await SettingsStore().load() : null;
    if (!mounted) return null;
    final vehiclePrefill = _record.vehicleNumber?.trim().isNotEmpty == true
        ? _record.vehicleNumber!.trim()
        : (settings != null && settings.identityUserId.trim().isNotEmpty
            ? normalizePlate(settings.identityUserId.trim())
            : '');
    final quantityController = TextEditingController(
      text: _record.packagingQuantity?.toString() ?? '',
    );
    final titleController = TextEditingController(text: _record.packagingLabel);
    final vehicleController = TextEditingController(text: vehiclePrefill);
    final result = await showDialog<_PartialDelivery>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 280,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (askVehicle)
                  TextField(
                    controller: vehicleController,
                    decoration: const InputDecoration(labelText: 'Αριθμός κυκλοφορίας'),
                  ),
                if (askPackaging) ...[
                  TextField(
                    controller: quantityController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Πόσες συσκευασίες;'),
                  ),
                  TextField(
                    controller: titleController,
                    decoration: const InputDecoration(labelText: 'Είδος συσκευασίας'),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Άκυρο'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(
                _PartialDelivery(
                  quantity: int.tryParse(quantityController.text.trim()),
                  title: titleController.text.trim(),
                  vehicleNumber: vehicleController.text.trim(),
                ),
              ),
              child: const Text('OK'),
            ),
          ],
        );
      },
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        quantityController.dispose();
        titleController.dispose();
        vehicleController.dispose();
      });
    });
    return result;
  }

  Future<void> _submitChangeStatus(
    String action, {
    int? packagingType,
    int? packagingQuantity,
    String? otherPackagingTypeTitle,
    String? vehicleNumber,
    bool startTransfer = false,
  }) async {
    setState(() => _busy = true);
    try {
      final updated = await widget.api.changeStatus(
        id: _record.id,
        action: action,
        packagingType: packagingType,
        packagingQuantity: packagingQuantity,
        otherPackagingTypeTitle: otherPackagingTypeTitle,
        vehicleNumber: vehicleNumber,
        startTransfer: startTransfer,
      );
      _apply(updated, 'Η κατάσταση ενημερώθηκε.');
    } on DigiApiException catch (error) {
      _fail(error.message);
    }
  }

  Future<void> _transfer(String label) async {
    final documentPlate = _record.vehicleNumber?.trim() ?? '';
    final transport = _record.transportType ?? TransportType.privateTruck;
    final settings = await SettingsStore().load();
    if (!mounted) return;
    final appPlate = settings.shouldDisplayPlated
        ? normalizePlate(settings.identityUserId.trim())
        : '';
    var vehicle = documentPlate;
    if (appPlate.isNotEmpty &&
        documentPlate.isNotEmpty &&
        !_samePlate(appPlate, documentPlate)) {
      final choice = await _askPlateChoice(
        appPlate: appPlate,
        documentPlate: documentPlate,
      );
      if (choice == null || !mounted) return;
      if (choice == _PlateChoice.change) {
        final next = await changeDeclaredVehicle(context, api: widget.api);
        if (next == null || !mounted) return;
        vehicle = normalizePlate(next.identityUserId.trim());
      } else {
        vehicle = appPlate;
      }
      await _submitTransfer(vehicle, transport);
      return;
    } else if (vehicle.isEmpty && appPlate.isNotEmpty) {
      vehicle = appPlate;
    } else if (vehicle.isEmpty && transport != TransportType.none) {
      _showMessage('Δεν υπάρχει πινακίδα στο app.');
      return;
    }
    final plate = vehicle.isEmpty ? 'χωρίς πινακίδα' : vehicle;
    if (await _confirm('Να δηλωθεί $label με όχημα $plate;')) {
      await _submitTransfer(vehicle, transport);
    }
  }

  bool _samePlate(String left, String right) {
    String key(String value) => normalizePlate(value).replaceAll(RegExp(r'\s+'), '');
    return key(left) == key(right);
  }

  Future<_PlateChoice?> _askPlateChoice({
    required String appPlate,
    required String documentPlate,
  }) {
    return showDialog<_PlateChoice>(
      context: context,
      builder: (context) {
        return AlertDialog(
          content: Text(
            'Η πινακίδα στο δελτίο αποστολής είναι η $documentPlate ενώ εσείς έχετε το αυτοκίνητο $appPlate.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(_PlateChoice.change),
              child: const Text('Αλλαγή'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(_PlateChoice.ok),
              child: const Text('OK'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Ακύρωση'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _partial() async {
    final result = await _askPackagingDetails(title: 'Μερική παράδοση');
    if (result == null || !mounted) return;
    if (result.quantity == null || result.quantity! <= 0) {
      _showMessage('Συμπλήρωσε πλήθος συσκευασιών.');
      return;
    }
    if (result.title.isEmpty) {
      _showMessage('Συμπλήρωσε τίτλο συσκευασίας.');
      return;
    }
    await _submitOutcome(
      DeliveryOutcome.partial,
      packagingQuantity: result.quantity,
      otherPackagingTypeTitle: result.title,
    );
  }

  Future<void> _reject() async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Απόρριψη παραλαβής'),
          content: SizedBox(
            width: 280,
            child: TextField(
              controller: controller,
              decoration: const InputDecoration(labelText: 'Γιατί; (προαιρετικό)'),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Άκυρο'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(controller.text.trim()),
              child: const Text('OK'),
            ),
          ],
        );
      },
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), controller.dispose);
    });
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final updated = await widget.api.rejectDelivery(id: _record.id, reason: reason);
      _apply(updated, 'Η παραλαβή απορρίφθηκε.');
    } on DigiApiException catch (error) {
      _fail(error.message);
    }
  }

  Future<void> _submitTransfer(String vehicle, TransportType transport) async {
    setState(() => _busy = true);
    try {
      final updated = await widget.api.registerTransfer(
        id: _record.id,
        vehicleNumber: vehicle,
        transportType: transport.code,
        trailerNumber: _record.trailerNumber,
      );
      await SettingsStore().saveLastVehicle(
        vehicleNumber: vehicle,
        transportType: transport.code,
        trailerNumber: _record.trailerNumber,
      );
      _apply(updated, 'Η διακίνηση καταχωρήθηκε.');
    } on DigiApiException catch (error) {
      _fail(error.message);
    }
  }

  Future<void> _submitOutcome(
    DeliveryOutcome outcome, {
    int? packagingQuantity,
    String? otherPackagingTypeTitle,
  }) async {
    setState(() => _busy = true);
    try {
      final updated = await widget.api.confirmOutcome(
        id: _record.id,
        outcome: outcome.apiValue,
        packagingType: packagingQuantity == null ? null : 6,
        packagingQuantity: packagingQuantity,
        otherPackagingTypeTitle: otherPackagingTypeTitle,
      );
      _apply(updated, outcome.label);
    } on DigiApiException catch (error) {
      _fail(error.message);
    }
  }

  void _apply(ScanRecord updated, String message) {
    if (!mounted) return;
    widget.onChanged?.call(updated);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() => _busy = false);
    _showMessage(message);
  }

  Future<bool> _confirm(String message) {
    return showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Άκυρο'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('OK'),
            ),
          ],
        );
      },
    ).then((value) => value == true);
  }

  void _showMessage(String message) {
    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          content: Text(message),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }

  bool _isCustomerDeliveryAction(ScanAction action) {
    return action.id == 'startCustomerDelivery' || action.id == 'deliverToCustomer';
  }

  Widget _actionButton({
    required ScanAction action,
    required bool filled,
  }) {
    final large = _isCustomerDeliveryAction(action);
    final label = Text(
      action.label,
      textAlign: TextAlign.center,
    );
    final style = large
        ? const ButtonStyle(
            minimumSize: WidgetStatePropertyAll(Size.fromHeight(76)),
            textStyle: WidgetStatePropertyAll(
              TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.25),
            ),
          )
        : null;
    if (filled) {
      return FilledButton(
        onPressed: () => _onAction(action),
        style: style,
        child: label,
      );
    }
    return OutlinedButton(
      onPressed: () => _onAction(action),
      style: style,
      child: label,
    );
  }

  @override
  Widget build(BuildContext context) {
    final record = _record;
    final dgtransportActions = _nextStatuses.dgtransport;
    final aadeActions = _nextStatuses.aade;
    final actions = dgtransportActions.isNotEmpty ? dgtransportActions : aadeActions;
    final extraAadeActions = dgtransportActions.isNotEmpty ? aadeActions : const <ScanAction>[];
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: Text(record.status.label),
      ),
      body: _loadingStatus
          ? const Center(child: CircularProgressIndicator())
          : ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text(
            record.invoiceMark == null || record.invoiceMark!.isEmpty
                ? 'Στοιχεία δελτίου'
                : 'ΜΑΡΚ ${record.invoiceMark}',
            style: const TextStyle(
              color: AppColors.navy,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 16),
          _DetailRow(label: 'Κατάσταση', value: record.status.label),
          _DetailRow(label: 'Σάρωση', value: record.scannedAtLabel),
          if (record.dispatchTimestamp != null && record.dispatchTimestamp!.isNotEmpty)
            _DetailRow(label: 'Έναρξη', value: record.dispatchTimestamp!),
          if (record.vehicleNumber != null && record.vehicleNumber!.isNotEmpty)
            _DetailRow(label: 'Όχημα', value: record.vehicleNumber!),
          if (record.transportType != null)
            _DetailRow(label: 'Μέσο', value: record.transportType!.label),
          if (record.trailerNumber != null && record.trailerNumber!.isNotEmpty)
            _DetailRow(label: 'Ρυμουλκούμενο', value: record.trailerNumber!),
          if (record.lastAction != null && record.lastAction!.isNotEmpty)
            _DetailRow(label: 'Τελευταία ενέργεια', value: record.lastAction!),
          if (record.lastMessage != null && record.lastMessage!.isNotEmpty)
            _DetailRow(label: 'Μήνυμα', value: record.lastMessage!),
          const SizedBox(height: 8),
          const Text(
            'Τι θέλεις να κάνεις;',
            style: TextStyle(
              color: AppColors.navy,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          if (_busy)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (actions.isEmpty && extraAadeActions.isEmpty)
            const Text(
              'Δεν υπάρχει κάτι να δηλώσεις τώρα.',
              style: TextStyle(color: AppColors.muted, fontSize: 16),
            )
          else ...[
            for (var index = 0; index < actions.length; index++) ...[
              SizedBox(
                width: double.infinity,
                child: _actionButton(
                  action: actions[index],
                  filled: index == 0,
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (extraAadeActions.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _showMoreOptions = !_showMoreOptions),
                  child: Text(
                    _showMoreOptions ? 'Λιγότερες επιλογές' : 'Περισσότερες επιλογές',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            if (_showMoreOptions)
              for (final action in extraAadeActions) ...[
                SizedBox(
                  width: double.infinity,
                  child: _actionButton(action: action, filled: false),
                ),
                const SizedBox(height: 8),
              ],
          ],
          const SizedBox(height: 20),
          const Text(
            'QR για άλλον',
            style: TextStyle(
              color: AppColors.navy,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Δείξε αυτή την εικόνα για να τη σκανάρει άλλο κινητό.',
            style: TextStyle(color: AppColors.muted, fontSize: 14),
          ),
          const SizedBox(height: 12),
          Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: QrImageView(
                  data: record.qrUrl,
                  size: 180,
                  backgroundColor: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Ιστορικό',
            style: TextStyle(
              color: AppColors.navy,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          _historyBody(),
        ],
      ),
    );
  }

  Widget _historyBody() {
    if (_loadingHistory) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_historyError != null) {
      return Text(_historyError!, style: const TextStyle(color: AppColors.muted));
    }
    if (_events.isEmpty) {
      return const Text(
        'Δεν υπάρχει ιστορικό από την ΑΑΔΕ.',
        style: TextStyle(color: AppColors.muted, fontSize: 15),
      );
    }
    return Column(
      children: [
        for (final event in _events)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _DetailRow(
              label: event.eventTypeLabel,
              value: [
                if (event.eventTimestamp != null && event.eventTimestamp!.isNotEmpty)
                  event.eventTimestamp!,
                if (event.vehicleNumber != null && event.vehicleNumber!.isNotEmpty)
                  event.vehicleNumber!,
                if (event.outcome != null && event.outcome!.isNotEmpty) event.outcome!,
              ].join(' · '),
            ),
          ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.muted, fontSize: 15),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: AppColors.navy,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<bool> confirmLocalScanDelete(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        content: const Text(
          'Να φύγει από τη λίστα; Δεν αλλάζει κάτι στην ΑΑΔΕ.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Άκυρο'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('OK'),
          ),
        ],
      );
    },
  );
  return confirmed == true;
}

Future<void> showScanRecordSheet({
  required BuildContext context,
  required ScanRecord record,
  required DigiApi api,
  ValueChanged<ScanRecord>? onChanged,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => ScanDetailPage(
        record: record,
        api: api,
        onChanged: onChanged,
      ),
    ),
  );
}
