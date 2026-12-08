import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/goa_theme.dart';
import '../../core/utils/date_format.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/media_helper.dart';
import '../../core/utils/money.dart';
import '../../core/utils/split_calculator.dart';
import '../../data/api/api_client.dart';
import '../../data/models/models.dart';
import '../../data/offline/offline_maps_service.dart';
import '../../state/app_state.dart';
import '../../widgets/goa_widgets.dart';

class _ItemDraft {
  _ItemDraft({
    required this.name,
    this.quantity = '1',
    this.unitPrice = '',
    this.discount = '0',
    required this.memberIds,
  });

  String name;
  String quantity;
  String unitPrice;
  String discount;
  List<int> memberIds;
}

class ExpenseFormScreen extends ConsumerStatefulWidget {
  const ExpenseFormScreen({
    super.key,
    this.tripId,
    this.expenseId,
  });

  final int? tripId;
  final int? expenseId;

  @override
  ConsumerState<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends ConsumerState<ExpenseFormScreen> {
  final _titleCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _dateCtrl = TextEditingController(text: todayIso());
  final _timeCtrl = TextEditingController();
  final _merchantCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _rateCtrl = TextEditingController(text: '1.0');
  final _fundCtrl = TextEditingController();

  final _cgstCtrl = TextEditingController();
  final _sgstCtrl = TextEditingController();
  final _serviceCtrl = TextEditingController();
  final _tipCtrl = TextEditingController();
  final _discountCtrl = TextEditingController();

  late int? _tripId = widget.tripId;
  List<TripMemberModel> _members = const [];
  List<CategoryModel> _categories = const [];
  List<SavedSplitGroupModel> _savedGroups = const [];
  List<ExpenseTemplateModel> _templates = const [];
  FundSummaryModel? _fundSummary;

  bool _loadingMeta = true;
  bool _saving = false;
  bool _multiPayer = false;
  bool _payFromFund = false;
  int? _singlePayerId;
  int? _categoryId;
  String _currency = 'INR';
  String _splitMethod = 'equal';
  String _paymentMethod = 'upi';
  String _chargeDist = 'proportional';
  double? _lat;
  double? _lon;

  final Map<int, TextEditingController> _payerCtrls = {};
  final Set<int> _participantIds = {};
  final Map<int, TextEditingController> _exactCtrls = {};
  final Map<int, TextEditingController> _percentCtrls = {};
  final Map<int, int> _shareValues = {};
  final Map<int, TextEditingController> _adjCtrls = {};
  final List<_ItemDraft> _items = [];

  final List<LocalAttachment> _attachments = [];
  OcrScanModel? _ocrScan;
  bool _ocrLoading = false;

  bool get _isEditing => widget.expenseId != null;

  @override
  void initState() {
    super.initState();
    Future.microtask(_bootstrap);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _dateCtrl.dispose();
    _timeCtrl.dispose();
    _merchantCtrl.dispose();
    _locationCtrl.dispose();
    _notesCtrl.dispose();
    _rateCtrl.dispose();
    _fundCtrl.dispose();
    _cgstCtrl.dispose();
    _sgstCtrl.dispose();
    _serviceCtrl.dispose();
    _tipCtrl.dispose();
    _discountCtrl.dispose();
    for (final c in [
      ..._payerCtrls.values,
      ..._exactCtrls.values,
      ..._percentCtrls.values,
      ..._adjCtrls.values,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final trips = ref.read(tripsProvider).trips;
    final activeTrip = ref.read(tripsProvider).activeTrip;
    _tripId ??= activeTrip?.id ?? trips.firstOrNull?.id;
    if (_tripId == null) {
      if (mounted) setState(() => _loadingMeta = false);
      return;
    }

    final trip = trips.where((t) => t.id == _tripId).firstOrNull ?? activeTrip;
    if (trip != null) {
      _currency = trip.currency;
      _splitMethod = trip.defaultSplitMethod;
    }

    setState(() => _loadingMeta = true);
    try {
      final api = ref.read(apiProvider);
      final meId = ref.read(authProvider).user?.id;
      final res = await Future.wait([
        api.listMembers(_tripId!),
        api.listCategories(_tripId!),
        api
            .listSavedSplitGroups(_tripId!)
            .catchError((_) => const <SavedSplitGroupModel>[]),
        api
            .listTemplates(_tripId!)
            .catchError((_) => const <ExpenseTemplateModel>[]),
        if (trip?.isFundEnabled ?? false)
          api.fundSummary(_tripId!).then<FundSummaryModel?>((v) => v).catchError((_) => null)
        else
          Future<FundSummaryModel?>.value(null),
      ]);

      _members =
          (res[0] as List<TripMemberModel>).where((m) => m.isActive).toList();
      _categories = res[1] as List<CategoryModel>;
      _savedGroups = res[2] as List<SavedSplitGroupModel>;
      _templates = res[3] as List<ExpenseTemplateModel>;
      _fundSummary = res[4] as FundSummaryModel?;

      _categoryId ??= _categories.firstOrNull?.id;
      final selfMember = _members.where((m) => m.userId == meId).firstOrNull;
      _singlePayerId ??= selfMember?.id ?? _members.firstOrNull?.id;

      for (final m in _members) {
        _payerCtrls.putIfAbsent(m.id, () => TextEditingController());
        _exactCtrls.putIfAbsent(m.id, () => TextEditingController());
        _percentCtrls.putIfAbsent(m.id, () => TextEditingController());
        _adjCtrls.putIfAbsent(m.id, () => TextEditingController());
        _shareValues.putIfAbsent(m.id, () => 1);
      }
      if (_participantIds.isEmpty) {
        _participantIds.addAll(_members.map((m) => m.id));
      }

      if (_isEditing) {
        final exp = await api.getExpense(_tripId!, widget.expenseId!);
        _hydrateFromExpense(exp);
      } else if (_items.isEmpty) {
        _items.add(
          _ItemDraft(
            name: 'Item 1',
            memberIds: _members.map((m) => m.id).toList(),
          ),
        );
      }
    } catch (e) {
      if (mounted) showGoaToast(context, friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _loadingMeta = false);
    }
  }

  void _hydrateFromExpense(ExpenseModel exp) {
    _titleCtrl.text = exp.title;
    _amountCtrl.text = minorToDecimal(exp.amountMinor, currency: exp.currency);
    _currency = exp.currency;
    _categoryId = exp.categoryId;
    _dateCtrl.text = exp.expenseDate;
    _timeCtrl.text = exp.expenseTime ?? '';
    _merchantCtrl.text = exp.merchantName ?? '';
    _locationCtrl.text = exp.locationName ?? '';
    _lat = exp.latitude;
    _lon = exp.longitude;
    _notesCtrl.text = exp.notes ?? '';
    _splitMethod = exp.splitMethod;
    _paymentMethod = exp.paymentMethod;
    if (exp.exchangeRateScaled != null && exp.exchangeRateScaled! > 0) {
      _rateCtrl.text = (exp.exchangeRateScaled! / rateScale).toStringAsFixed(4);
    }

    final fundPayer =
        exp.payers.where((p) => p.payerType == 'fund').firstOrNull;
    final memberPayers =
        exp.payers.where((p) => p.payerType != 'fund').toList();
    if (fundPayer != null) {
      _payFromFund = true;
      _fundCtrl.text =
          minorToDecimal(fundPayer.amountMinor, currency: exp.currency);
    }
    if (memberPayers.length > 1 ||
        (fundPayer != null && memberPayers.isNotEmpty)) {
      _multiPayer = true;
      for (final mp in memberPayers) {
        if (mp.tripMemberId != null) {
          _payerCtrls[mp.tripMemberId!]?.text =
              minorToDecimal(mp.amountMinor, currency: exp.currency);
        }
      }
    } else if (memberPayers.length == 1) {
      _singlePayerId = memberPayers.first.tripMemberId;
    }

    if (exp.splits.isNotEmpty) {
      _participantIds
        ..clear()
        ..addAll(exp.splits.map((s) => s.tripMemberId));
      for (final s in exp.splits) {
        _exactCtrls[s.tripMemberId]?.text =
            minorToDecimal(s.owedMinor, currency: exp.currency);
        if (s.shareValue != null && exp.splitMethod == 'percentage') {
          _percentCtrls[s.tripMemberId]?.text =
              (s.shareValue!.toDouble() / 100.0).toStringAsFixed(2);
        }
        if (s.shareValue != null && exp.splitMethod == 'shares') {
          _shareValues[s.tripMemberId] = s.shareValue!.round();
        }
        if (s.shareValue != null && exp.splitMethod == 'adjustment') {
          _adjCtrls[s.tripMemberId]?.text =
              minorToDecimal(s.shareValue!.round(), currency: exp.currency);
        }
      }
    }

    if (exp.items.isNotEmpty) {
      _items
        ..clear()
        ..addAll(
          exp.items.map(
            (i) => _ItemDraft(
              name: i.name,
              quantity: i.quantity.toString(),
              unitPrice:
                  minorToDecimal(i.unitPriceMinor, currency: exp.currency),
              discount: minorToDecimal(i.discountMinor, currency: exp.currency),
              memberIds: List<int>.from(i.memberIds),
            ),
          ),
        );
    }
  }

  SplitComputationResult _computeSplit() {
    final totalMinor =
        parseAmountToMinor(_amountCtrl.text, currency: _currency) ?? 0;
    final selected =
        _members.where((m) => _participantIds.contains(m.id)).toList();

    final participants = selected.map((m) {
      final exact = parseAmountToMinor(
            _exactCtrls[m.id]?.text ?? '',
            currency: _currency,
          ) ??
          0;
      final pct = double.tryParse(_percentCtrls[m.id]?.text ?? '') ?? 0;
      final adj = parseAmountToMinor(
            _adjCtrls[m.id]?.text ?? '',
            currency: _currency,
          ) ??
          0;
      return SplitMemberInput(
        memberId: m.id,
        exactMinor: exact,
        percentageBps: (pct * 100).round(),
        shares: _shareValues[m.id] ?? 1,
        adjustmentMinor: adj,
      );
    }).toList();

    final itemInputs = _items
        .map(
          (i) => SplitItemInput(
            name: i.name,
            quantity: double.tryParse(i.quantity) ?? 1,
            unitPriceMinor:
                parseAmountToMinor(i.unitPrice, currency: _currency) ?? 0,
            discountMinor:
                parseAmountToMinor(i.discount, currency: _currency) ?? 0,
            memberIds: i.memberIds,
          ),
        )
        .toList();

    final charges = <AdditionalChargeInput>[
      for (final pair in [
        ('cgst', _cgstCtrl.text),
        ('sgst', _sgstCtrl.text),
        ('service_charge', _serviceCtrl.text),
        ('tip', _tipCtrl.text),
        ('discount', _discountCtrl.text),
      ])
        if ((parseAmountToMinor(pair.$2, currency: _currency) ?? 0) > 0)
          AdditionalChargeInput(
            type: pair.$1,
            amountMinor: parseAmountToMinor(pair.$2, currency: _currency)!,
            distribution: _chargeDist,
          ),
    ];

    return computeClientSplit(
      splitMethod: _splitMethod,
      totalMinor: totalMinor,
      participants: participants,
      items: itemInputs,
      additionalCharges: charges,
    );
  }

  Future<void> _attachReceipt(String mode) async {
    try {
      final file = mode == 'camera'
          ? await MediaHelper.capturePhoto(crop: true)
          : mode == 'gallery'
              ? await MediaHelper.pickImageFromGallery(crop: true)
              : await MediaHelper.pickReceiptDocument();
      if (file == null) return;
      setState(() => _attachments.add(file));
      if (ref.read(offlineQueueProvider).isOnline && _tripId != null) {
        await _runOcr(file);
      }
    } catch (e) {
      if (mounted) showGoaToast(context, friendlyError(e), isError: true);
    }
  }

  Future<void> _runOcr(LocalAttachment file) async {
    if (_tripId == null) return;
    setState(() => _ocrLoading = true);
    try {
      final api = ref.read(apiProvider);
      var scan = await api.createOcrScan(_tripId!, file: file);
      for (var i = 0; i < 8 && !scan.isCompleted && !scan.isFailed; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        scan = await api.getOcrScan(_tripId!, scan.id);
      }
      if (mounted) {
        setState(() => _ocrScan = scan);
        if (scan.isCompleted) {
          if (scan.merchant != null && _merchantCtrl.text.isEmpty) {
            _merchantCtrl.text = scan.merchant!;
            if (_titleCtrl.text.isEmpty) _titleCtrl.text = scan.merchant!;
          }
          if (scan.date != null && scan.date!.isNotEmpty) {
            _dateCtrl.text = scan.date!;
          }
          if (scan.detectedTotalMinor != null && _amountCtrl.text.isEmpty) {
            _amountCtrl.text = minorToDecimal(
              scan.detectedTotalMinor!,
              currency: _currency,
            );
          }
          showGoaToast(context, 'Receipt scanned!', isSuccess: true);
        }
      }
    } catch (e) {
      if (mounted) showGoaToast(context, friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _ocrLoading = false);
    }
  }

  Future<void> _pickMapLocation() async {
    if (_tripId == null) return;
    final result = await context.push<PickedMapLocation>(
      '/trips/$_tripId/map?pick=1${_lat != null ? '&lat=$_lat&lon=$_lon' : ''}',
    );
    if (result != null && mounted) {
      setState(() {
        _locationCtrl.text = result.locationName;
        _lat = result.latitude;
        _lon = result.longitude;
      });
    }
  }

  Future<void> _submit({bool confirmDuplicate = false}) async {
    if (_tripId == null) return;
    final totalMinor = parseAmountToMinor(_amountCtrl.text, currency: _currency);
    if (_titleCtrl.text.trim().isEmpty) {
      showGoaToast(context, 'Enter an expense title', isError: true);
      return;
    }
    if (totalMinor == null || totalMinor <= 0) {
      showGoaToast(context, 'Enter a valid positive amount', isError: true);
      return;
    }

    final splitResult = _computeSplit();
    if (!splitResult.isValid) {
      showGoaToast(
        context,
        splitResult.error ?? 'Check your split allocations',
        isError: true,
      );
      return;
    }

    final payers = <Map<String, dynamic>>[];
    if (!_multiPayer && !_payFromFund) {
      if (_singlePayerId == null) {
        showGoaToast(context, 'Select who paid', isError: true);
        return;
      }
      payers.add({
        'payer_type': 'member',
        'member_id': _singlePayerId,
        'amount_minor': totalMinor,
      });
    } else {
      final fundMinor = _payFromFund
          ? (parseAmountToMinor(_fundCtrl.text, currency: _currency) ?? 0)
          : 0;
      if (fundMinor > 0) {
        payers.add({'payer_type': 'fund', 'amount_minor': fundMinor});
      }
      var sum = fundMinor;
      for (final m in _members) {
        final v = parseAmountToMinor(
              _payerCtrls[m.id]?.text ?? '',
              currency: _currency,
            ) ??
            0;
        if (v > 0) {
          payers.add({
            'payer_type': 'member',
            'member_id': m.id,
            'amount_minor': v,
          });
          sum += v;
        }
      }
      if (sum != totalMinor) {
        showGoaToast(
          context,
          'Payer amounts must equal bill total (${formatMinor(totalMinor, currency: _currency)}).',
          isError: true,
        );
        return;
      }
    }

    final participants = splitResult.allocations.entries.map((entry) {
      final id = entry.key;
      final pct = double.tryParse(_percentCtrls[id]?.text ?? '') ?? 0;
      return <String, dynamic>{
        'member_id': id,
        if (_splitMethod == 'exact') 'amount_minor': entry.value,
        if (_splitMethod == 'percentage') 'percentage': pct,
        if (_splitMethod == 'shares') 'shares': _shareValues[id] ?? 1,
        if (_splitMethod == 'adjustment')
          'adjustment_minor':
              parseAmountToMinor(_adjCtrls[id]?.text ?? '', currency: _currency) ?? 0,
      };
    }).toList();

    final trip =
        ref.read(tripsProvider).trips.where((t) => t.id == _tripId).firstOrNull;
    final tripCurr = trip?.currency ?? 'INR';
    final rateNum = double.tryParse(_rateCtrl.text) ?? 1.0;

    final payload = <String, dynamic>{
      'title': _titleCtrl.text.trim(),
      'amount_minor': totalMinor,
      'currency': _currency,
      if (_currency != tripCurr)
        'exchange_rate_scaled': (rateNum * rateScale).round(),
      if (_categoryId != null) 'category_id': _categoryId,
      'transaction_date':
          _dateCtrl.text.trim().isEmpty ? todayIso() : _dateCtrl.text.trim(),
      if (_timeCtrl.text.trim().isNotEmpty)
        'transaction_time': _timeCtrl.text.trim(),
      'split_method': _splitMethod,
      'payment_method': _paymentMethod,
      if (_merchantCtrl.text.trim().isNotEmpty)
        'merchant_name': _merchantCtrl.text.trim(),
      if (_locationCtrl.text.trim().isNotEmpty)
        'location_name': _locationCtrl.text.trim(),
      if (_lat != null && _lon != null) 'latitude': _lat,
      if (_lat != null && _lon != null) 'longitude': _lon,
      if (_notesCtrl.text.trim().isNotEmpty) 'notes': _notesCtrl.text.trim(),
      'payers': payers,
      if (_splitMethod != 'itemized') 'participants': participants,
      if (_splitMethod == 'itemized')
        'items': _items
            .map((i) => {
                  'name': i.name.trim().isEmpty ? 'Item' : i.name.trim(),
                  'quantity': double.tryParse(i.quantity) ?? 1,
                  'unit_price_minor':
                      parseAmountToMinor(i.unitPrice, currency: _currency) ?? 0,
                  'discount_minor':
                      parseAmountToMinor(i.discount, currency: _currency) ?? 0,
                  'members':
                      i.memberIds.map((id) => {'member_id': id}).toList(),
                })
            .toList(),
      if (_splitMethod == 'itemized')
        'additional_charges': [
          for (final pair in [
            ('cgst', _cgstCtrl.text),
            ('sgst', _sgstCtrl.text),
            ('service_charge', _serviceCtrl.text),
            ('tip', _tipCtrl.text),
            ('discount', _discountCtrl.text),
          ])
            if ((parseAmountToMinor(pair.$2, currency: _currency) ?? 0) > 0)
              {
                'type': pair.$1,
                'amount_minor':
                    parseAmountToMinor(pair.$2, currency: _currency)!,
                'distribution': _chargeDist,
              },
        ],
      if (confirmDuplicate) 'allow_duplicate': true,
    };

    setState(() => _saving = true);
    try {
      final isOnline = ref.read(offlineQueueProvider).isOnline;
      if (!isOnline && !_isEditing) {
        await ref.read(offlineQueueProvider.notifier).enqueueExpense(
              tripId: _tripId!,
              payload: payload,
              files: _attachments,
            );
        if (!mounted) return;
        showGoaToast(
          context,
          'Saved offline! Will sync automatically when connected.',
          isSuccess: true,
        );
        context.pop();
        return;
      }

      final api = ref.read(apiProvider);
      final receiptIds = <int>[];
      for (final att in _attachments) {
        final uploaded = await api.uploadReceipt(_tripId!, att);
        receiptIds.add(uploaded.id);
      }
      if (receiptIds.isNotEmpty) {
        payload['receipt_ids'] = receiptIds;
      }

      if (_isEditing) {
        await api.updateExpense(_tripId!, widget.expenseId!, payload);
        bumpDataVersion(ref);
        if (!mounted) return;
        showGoaToast(context, 'Expense updated', isSuccess: true);
        context.pop();
      } else {
        await api.createExpense(_tripId!, payload);
        bumpDataVersion(ref);
        if (!mounted) return;
        showGoaToast(context, 'Expense added!', isSuccess: true);
        context.pop();
      }
    } on ApiException catch (e) {
      if (e.statusCode == 409 && e.duplicates.isNotEmpty && mounted) {
        final proceed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Possible duplicate bill'),
            content: Text(
              'A similar bill (${e.duplicates.first['title'] ?? 'expense'}) already exists on this date. Save anyway?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Save Anyway'),
              ),
            ],
          ),
        );
        if (proceed == true) {
          setState(() => _saving = false);
          await _submit(confirmDuplicate: true);
          return;
        }
      } else if (e.isNetworkError && !_isEditing) {
        await ref.read(offlineQueueProvider.notifier).enqueueExpense(
              tripId: _tripId!,
              payload: payload,
              files: _attachments,
            );
        if (mounted) {
          showGoaToast(
            context,
            'Server unreachable — queued offline!',
            isSuccess: true,
          );
          context.pop();
        }
      } else if (mounted) {
        showGoaToast(context, e.message, isError: true);
      }
    } catch (e) {
      if (mounted) showGoaToast(context, friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    final trip = ref
        .watch(tripsProvider)
        .trips
        .where((t) => t.id == _tripId)
        .firstOrNull;
    final splitPreview = _computeSplit();

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Expense' : 'Add Expense'),
        actions: [
          if (_templates.isNotEmpty && !_isEditing)
            IconButton(
              tooltip: 'Apply template',
              icon: const Icon(LucideIcons.bookmarkCheck),
              onPressed: () => showGoaSheet<void>(
                context: context,
                title: 'Use Expense Template',
                child: Column(
                  children: [
                    for (final tpl in _templates)
                      ListTile(
                        title: Text(tpl.name),
                        subtitle: Text(
                          '${tpl.title} · ${titleCase(tpl.splitMethod)}',
                        ),
                        trailing: tpl.amountMinor != null
                            ? Text(
                                formatMinor(
                                  tpl.amountMinor!,
                                  currency: tpl.currency,
                                ),
                              )
                            : null,
                        onTap: () {
                          setState(() {
                            _titleCtrl.text = tpl.title;
                            _splitMethod = tpl.splitMethod;
                            if (tpl.amountMinor != null) {
                              _amountCtrl.text = minorToDecimal(
                                tpl.amountMinor!,
                                currency: tpl.currency,
                              );
                            }
                            if (tpl.categoryId != null) {
                              _categoryId = tpl.categoryId;
                            }
                          });
                          Navigator.of(context).pop();
                        },
                      ),
                  ],
                ),
              ),
            ),
          IconButton(
            tooltip: 'Calculator',
            icon: const Icon(LucideIcons.calculator),
            onPressed: () async {
              final val = await showCalculatorSheet(
                context,
                initial: _amountCtrl.text,
              );
              if (val != null && mounted) {
                setState(() => _amountCtrl.text = val);
              }
            },
          ),
        ],
      ),
      body: _loadingMeta
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              children: [
                // Amount & Title hero card
                GoaCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _titleCtrl,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'What was this for?',
                          hintText: 'e.g., Thalassa dinner, Scooter rental',
                          prefixIcon: Icon(LucideIcons.receipt),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          SizedBox(
                            width: 102,
                            child: DropdownButtonFormField<String>(
                              initialValue: supportedCurrencies
                                      .any((c) => c.code == _currency)
                                  ? _currency
                                  : 'INR',
                              decoration:
                                  const InputDecoration(labelText: 'Curr'),
                              items: supportedCurrencies
                                  .map(
                                    (c) => DropdownMenuItem(
                                      value: c.code,
                                      child: Text(c.code),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) async {
                                if (v == null) return;
                                setState(() => _currency = v);
                                if (trip != null && v != trip.currency) {
                                  final rate = await ref
                                      .read(apiProvider)
                                      .lookupExchangeRate(
                                        from: v,
                                        to: trip.currency,
                                      )
                                      .catchError((_) => null);
                                  if (rate != null && mounted) {
                                    _rateCtrl.text =
                                        (rate / rateScale).toStringAsFixed(4);
                                  }
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _amountCtrl,
                              onChanged: (_) => setState(() {}),
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                              decoration: InputDecoration(
                                labelText: 'Amount',
                                prefixText: '${currencySymbol(_currency)} ',
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (trip != null && _currency != trip.currency) ...[
                        const SizedBox(height: 10),
                        TextField(
                          controller: _rateCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText:
                                'Exchange rate (1 $_currency = ? ${trip.currency})',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Receipt + OCR card
                GoaCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(LucideIcons.scanText,
                              size: 18, color: p.primary),
                          const SizedBox(width: 8),
                          Text(
                            'Receipt & Smart Scan (OCR)',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          GoaButton(
                            label: 'Camera',
                            compact: true,
                            style: GoaButtonStyle.outline,
                            icon: LucideIcons.camera,
                            onPressed: () => _attachReceipt('camera'),
                          ),
                          GoaButton(
                            label: 'Gallery',
                            compact: true,
                            style: GoaButtonStyle.outline,
                            icon: LucideIcons.image,
                            onPressed: () => _attachReceipt('gallery'),
                          ),
                          GoaButton(
                            label: 'PDF / File',
                            compact: true,
                            style: GoaButtonStyle.outline,
                            icon: LucideIcons.fileText,
                            onPressed: () => _attachReceipt('doc'),
                          ),
                        ],
                      ),
                      if (_ocrLoading) ...[
                        const SizedBox(height: 10),
                        const Row(
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 8),
                            Text('Scanning receipt text...'),
                          ],
                        ),
                      ],
                      if (_attachments.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 76,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _attachments.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (_, idx) {
                              final att = _attachments[idx];
                              return Stack(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: att.mimeType.contains('pdf')
                                        ? Container(
                                            width: 76,
                                            height: 76,
                                            color: p.surfaceMuted,
                                            child: const Center(
                                              child: Text('PDF'),
                                            ),
                                          )
                                        : Image.file(
                                            File(att.path),
                                            width: 76,
                                            height: 76,
                                            fit: BoxFit.cover,
                                          ),
                                  ),
                                  Positioned(
                                    right: 2,
                                    top: 2,
                                    child: GestureDetector(
                                      onTap: () => setState(
                                          () => _attachments.removeAt(idx)),
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          color: Colors.black54,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: const Icon(
                                          Icons.close,
                                          size: 14,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ],
                      if (_ocrScan != null &&
                          _ocrScan!.candidateTotalsMinor.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          'Tap detected amount:',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          children: _ocrScan!.candidateTotalsMinor
                              .map(
                                (cand) => ActionChip(
                                  label: Text(
                                    formatMinor(cand, currency: _currency),
                                  ),
                                  onPressed: () => setState(() {
                                    _amountCtrl.text = minorToDecimal(
                                      cand,
                                      currency: _currency,
                                    );
                                  }),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Category, Date, Payment Method & Location
                GoaCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Category & Details',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _categories
                            .map(
                              (c) => ChoiceChip(
                                label: Text(c.name),
                                selected: _categoryId == c.id,
                                onSelected: (_) =>
                                    setState(() => _categoryId = c.id),
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _dateCtrl,
                              readOnly: true,
                              onTap: () async {
                                final now = DateTime.now();
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate:
                                      parseIsoDate(_dateCtrl.text) ?? now,
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2032),
                                );
                                if (picked != null) {
                                  setState(
                                      () => _dateCtrl.text = toIsoDate(picked));
                                }
                              },
                              decoration: const InputDecoration(
                                labelText: 'Date',
                                prefixIcon: Icon(LucideIcons.calendarDays),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _paymentMethod,
                              decoration: const InputDecoration(
                                labelText: 'Payment',
                              ),
                              items: const [
                                DropdownMenuItem(
                                    value: 'upi', child: Text('UPI')),
                                DropdownMenuItem(
                                    value: 'cash', child: Text('Cash')),
                                DropdownMenuItem(
                                    value: 'debit_card',
                                    child: Text('Debit Card')),
                                DropdownMenuItem(
                                    value: 'credit_card',
                                    child: Text('Credit Card')),
                                DropdownMenuItem(
                                    value: 'bank_transfer',
                                    child: Text('Bank Transfer')),
                                DropdownMenuItem(
                                    value: 'other', child: Text('Other')),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _paymentMethod = v);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _merchantCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Merchant / Shack (optional)',
                          prefixIcon: Icon(LucideIcons.store),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _locationCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Location (optional)',
                                prefixIcon: Icon(LucideIcons.mapPin),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: 'Pick on map',
                            onPressed: _pickMapLocation,
                            icon: const Icon(LucideIcons.map),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _notesCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Notes (optional)',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Paid By card (Single / Multi-payer / Fund)
                GoaCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(LucideIcons.users, size: 18, color: p.primary),
                          const SizedBox(width: 8),
                          Text(
                            'Paid By',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const Spacer(),
                          ChoiceChip(
                            label: Text(
                                _multiPayer ? 'Multi-payer' : 'Single payer'),
                            selected: _multiPayer,
                            onSelected: (v) => setState(() => _multiPayer = v),
                          ),
                        ],
                      ),
                      if (trip?.isFundEnabled ?? false)
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Pay from Shared Fund'),
                          subtitle: _fundSummary != null
                              ? Text(
                                  'Available: ${formatMinor(_fundSummary!.balanceMinor, currency: _fundSummary!.currency)}',
                                )
                              : null,
                          value: _payFromFund,
                          onChanged: (v) => setState(() => _payFromFund = v),
                        ),
                      if (_payFromFund) ...[
                        const SizedBox(height: 8),
                        TextField(
                          controller: _fundCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: 'Amount from Shared Fund',
                            prefixText: '${currencySymbol(_currency)} ',
                          ),
                        ),
                      ],
                      if (!_multiPayer && !_payFromFund) ...[
                        const SizedBox(height: 10),
                        DropdownButtonFormField<int>(
                          initialValue: _members.any((m) => m.id == _singlePayerId)
                              ? _singlePayerId
                              : _members.firstOrNull?.id,
                          decoration:
                              const InputDecoration(labelText: 'Who paid?'),
                          items: _members
                              .map(
                                (m) => DropdownMenuItem(
                                  value: m.id,
                                  child: Text(m.displayName),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => _singlePayerId = v),
                        ),
                      ] else if (_multiPayer) ...[
                        const SizedBox(height: 10),
                        for (final m in _members)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Expanded(child: Text(m.displayName)),
                                SizedBox(
                                  width: 130,
                                  child: TextField(
                                    controller: _payerCtrls[m.id],
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: '0.00',
                                      prefixText:
                                          '${currencySymbol(_currency)} ',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Split Editor Card (All 7 methods + Saved Groups)
                GoaCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(LucideIcons.split, size: 18, color: p.primary),
                          const SizedBox(width: 8),
                          Text(
                            'Split Between',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const Spacer(),
                          if (_savedGroups.isNotEmpty)
                            TextButton.icon(
                              onPressed: () => showGoaSheet<void>(
                                context: context,
                                title: 'Saved Split Groups',
                                child: Column(
                                  children: [
                                    for (final g in _savedGroups)
                                      ListTile(
                                        title: Text(g.name),
                                        subtitle: Text(
                                          '${titleCase(g.splitMethod)} · ${g.memberIds.length} members',
                                        ),
                                        onTap: () {
                                          setState(() {
                                            _splitMethod = g.splitMethod;
                                            _participantIds
                                              ..clear()
                                              ..addAll(g.memberIds);
                                          });
                                          Navigator.of(context).pop();
                                        },
                                      ),
                                  ],
                                ),
                              ),
                              icon: const Icon(LucideIcons.usersRound, size: 16),
                              label: const Text('Groups'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final pair in const [
                              ('equal', 'Equal'),
                              ('exact', 'Exact'),
                              ('percentage', 'Percent %'),
                              ('shares', 'Shares'),
                              ('adjustment', 'Adjust'),
                              ('itemized', 'Itemized'),
                              ('individual', '1 Person'),
                            ])
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  label: Text(pair.$2),
                                  selected: _splitMethod == pair.$1,
                                  onSelected: (_) {
                                    setState(() {
                                      _splitMethod = pair.$1;
                                      if (pair.$1 == 'individual' &&
                                          _participantIds.length != 1) {
                                        final first = _participantIds.firstOrNull ??
                                            _members.firstOrNull?.id;
                                        _participantIds.clear();
                                        if (first != null) {
                                          _participantIds.add(first);
                                        }
                                      }
                                    });
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      if (_splitMethod != 'itemized') ...[
                        for (final m in _members) ...[
                          Row(
                            children: [
                              Checkbox(
                                value: _participantIds.contains(m.id),
                                onChanged: (checked) {
                                  setState(() {
                                    if (_splitMethod == 'individual') {
                                      _participantIds
                                        ..clear()
                                        ..add(m.id);
                                    } else if (checked == true) {
                                      _participantIds.add(m.id);
                                    } else {
                                      _participantIds.remove(m.id);
                                    }
                                  });
                                },
                              ),
                              Expanded(
                                child: Text(
                                  m.displayName,
                                  style: Theme.of(context).textTheme.bodyLarge,
                                ),
                              ),
                              if (_participantIds.contains(m.id) &&
                                  _splitMethod == 'exact')
                                SizedBox(
                                  width: 112,
                                  child: TextField(
                                    controller: _exactCtrls[m.id],
                                    onChanged: (_) => setState(() {}),
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    decoration: InputDecoration(
                                      isDense: true,
                                      hintText: '0.00',
                                      prefixText:
                                          '${currencySymbol(_currency)} ',
                                    ),
                                  ),
                                )
                              else if (_participantIds.contains(m.id) &&
                                  _splitMethod == 'percentage')
                                SizedBox(
                                  width: 96,
                                  child: TextField(
                                    controller: _percentCtrls[m.id],
                                    onChanged: (_) => setState(() {}),
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      hintText: '0',
                                      suffixText: '%',
                                    ),
                                  ),
                                )
                              else if (_participantIds.contains(m.id) &&
                                  _splitMethod == 'shares')
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.remove_circle_outline),
                                      onPressed: () => setState(() {
                                        final cur = _shareValues[m.id] ?? 1;
                                        if (cur > 1) _shareValues[m.id] = cur - 1;
                                      }),
                                    ),
                                    Text(
                                      '${_shareValues[m.id] ?? 1}×',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.add_circle_outline),
                                      onPressed: () => setState(() {
                                        final cur = _shareValues[m.id] ?? 1;
                                        _shareValues[m.id] = cur + 1;
                                      }),
                                    ),
                                  ],
                                )
                              else if (_participantIds.contains(m.id) &&
                                  _splitMethod == 'adjustment')
                                SizedBox(
                                  width: 112,
                                  child: TextField(
                                    controller: _adjCtrls[m.id],
                                    onChanged: (_) => setState(() {}),
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                      signed: true,
                                    ),
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      hintText: '+/- 0.00',
                                    ),
                                  ),
                                ),
                              if (splitPreview.allocations[m.id] != null)
                                Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: Text(
                                    formatMinor(
                                      splitPreview.allocations[m.id]!,
                                      currency: _currency,
                                    ),
                                    style: TextStyle(
                                      color: p.primary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ] else ...[
                        // Itemized lines + extra charges
                        for (var idx = 0; idx < _items.length; idx++)
                          Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: p.surfaceMuted,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        initialValue: _items[idx].name,
                                        onChanged: (v) {
                                          _items[idx].name = v;
                                        },
                                        decoration: const InputDecoration(
                                          isDense: true,
                                          labelText: 'Item name',
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      icon: Icon(LucideIcons.trash2,
                                          size: 18, color: p.danger),
                                      onPressed: _items.length <= 1
                                          ? null
                                          : () => setState(
                                              () => _items.removeAt(idx)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    SizedBox(
                                      width: 78,
                                      child: TextFormField(
                                        initialValue: _items[idx].quantity,
                                        onChanged: (v) => setState(
                                            () => _items[idx].quantity = v),
                                        keyboardType:
                                            const TextInputType.numberWithOptions(
                                                decimal: true),
                                        decoration: const InputDecoration(
                                          isDense: true,
                                          labelText: 'Qty',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextFormField(
                                        initialValue: _items[idx].unitPrice,
                                        onChanged: (v) => setState(
                                            () => _items[idx].unitPrice = v),
                                        keyboardType:
                                            const TextInputType.numberWithOptions(
                                                decimal: true),
                                        decoration: InputDecoration(
                                          isDense: true,
                                          labelText: 'Unit price',
                                          prefixText:
                                              '${currencySymbol(_currency)} ',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 4,
                                  children: _members.map((m) {
                                    final checked =
                                        _items[idx].memberIds.contains(m.id);
                                    return FilterChip(
                                      label: Text(m.displayName),
                                      selected: checked,
                                      onSelected: (sel) => setState(() {
                                        if (sel) {
                                          _items[idx].memberIds.add(m.id);
                                        } else {
                                          _items[idx].memberIds.remove(m.id);
                                        }
                                      }),
                                    );
                                  }).toList(),
                                ),
                              ],
                            ),
                          ),
                        GoaButton(
                          label: 'Add Item',
                          compact: true,
                          style: GoaButtonStyle.outline,
                          icon: Icons.add,
                          onPressed: () => setState(() {
                            _items.add(
                              _ItemDraft(
                                name: 'Item ${_items.length + 1}',
                                memberIds:
                                    _members.map((m) => m.id).toList(),
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _cgstCtrl,
                                onChanged: (_) => setState(() {}),
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                decoration: const InputDecoration(
                                    isDense: true, labelText: 'CGST'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _sgstCtrl,
                                onChanged: (_) => setState(() {}),
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                decoration: const InputDecoration(
                                    isDense: true, labelText: 'SGST'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _tipCtrl,
                                onChanged: (_) => setState(() {}),
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                decoration: const InputDecoration(
                                    isDense: true, labelText: 'Tip'),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (!splitPreview.isValid &&
                          (splitPreview.error?.isNotEmpty ?? false))
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            splitPreview.error!,
                            style: TextStyle(
                              color: p.danger,
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: GoaButton(
            label: _isEditing ? 'Update Expense' : 'Save Expense',
            loading: _saving,
            expanded: true,
            icon: Icons.check_circle_outline,
            onPressed: _submit,
          ),
        ),
      ),
    );
  }
}
