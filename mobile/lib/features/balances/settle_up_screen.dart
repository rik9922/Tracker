import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/goa_theme.dart';
import '../../core/utils/date_format.dart';
import '../../core/utils/media_helper.dart';
import '../../core/utils/money.dart';
import '../../core/utils/upi.dart';
import '../../data/api/api_client.dart';
import '../../data/models/models.dart';
import '../../state/app_state.dart';
import '../../widgets/goa_widgets.dart';

class SettleUpScreen extends ConsumerStatefulWidget {
  const SettleUpScreen({
    super.key,
    required this.tripId,
    this.fromMemberId,
    this.toMemberId,
    this.amountMinor,
  });

  final int tripId;
  final int? fromMemberId;
  final int? toMemberId;
  final int? amountMinor;

  @override
  ConsumerState<SettleUpScreen> createState() => _SettleUpScreenState();
}

class _SettleUpScreenState extends ConsumerState<SettleUpScreen> {
  final _amountCtrl = TextEditingController();
  final _dateCtrl = TextEditingController(text: todayIso());
  final _refCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _customUpiCtrl = TextEditingController();

  List<TripMemberModel> _members = const [];
  BalancesModel? _balances;
  int? _fromId;
  int? _toId;
  String _method = 'upi';
  LocalAttachment? _screenshot;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _fromId = widget.fromMemberId;
    _toId = widget.toMemberId;
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _dateCtrl.dispose();
    _refCtrl.dispose();
    _notesCtrl.dispose();
    _customUpiCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final api = ref.read(apiProvider);
      final res = await Future.wait([
        api.listMembers(widget.tripId),
        api.getBalances(widget.tripId),
      ]);
      _members =
          (res[0] as List<TripMemberModel>).where((m) => m.isActive).toList();
      _balances = res[1] as BalancesModel;

      final trip = ref
          .read(tripsProvider)
          .trips
          .where((t) => t.id == widget.tripId)
          .firstOrNull;
      final currency = _balances?.currency ?? trip?.currency ?? 'INR';

      if (widget.amountMinor != null && widget.amountMinor! > 0) {
        _amountCtrl.text = minorToDecimal(widget.amountMinor!, currency: currency);
      } else if (_fromId == null &&
          _toId == null &&
          (_balances?.simplifiedDebts.isNotEmpty ?? false)) {
        final first = _balances!.simplifiedDebts.first;
        _fromId = first.fromMemberId;
        _toId = first.toMemberId;
        _amountCtrl.text =
            minorToDecimal(first.amountMinor, currency: currency);
      }
      _fromId ??= _members.firstOrNull?.id;
      _toId ??= _members.where((m) => m.id != _fromId).firstOrNull?.id;
    } catch (e) {
      if (mounted) showGoaToast(context, friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    final trip = ref
        .read(tripsProvider)
        .trips
        .where((t) => t.id == widget.tripId)
        .firstOrNull;
    final currency = _balances?.currency ?? trip?.currency ?? 'INR';
    final amountMinor = parseAmountToMinor(_amountCtrl.text, currency: currency);
    if (_fromId == null || _toId == null || _fromId == _toId) {
      showGoaToast(context, 'Pick two different members', isError: true);
      return;
    }
    if (amountMinor == null || amountMinor <= 0) {
      showGoaToast(context, 'Enter a positive amount', isError: true);
      return;
    }

    final payload = {
      'from_member_id': _fromId,
      'to_member_id': _toId,
      'amount_minor': amountMinor,
      'payment_method': _method,
      'payment_date': _dateCtrl.text.trim(),
      if (_refCtrl.text.trim().isNotEmpty) 'reference': _refCtrl.text.trim(),
      if (_notesCtrl.text.trim().isNotEmpty) 'notes': _notesCtrl.text.trim(),
    };

    setState(() => _saving = true);
    try {
      if (!ref.read(offlineQueueProvider).isOnline) {
        await ref.read(offlineQueueProvider.notifier).enqueueSettlement(
              tripId: widget.tripId,
              payload: payload,
              screenshot: _screenshot,
            );
        if (!mounted) return;
        showGoaToast(context, 'Settlement queued offline!', isSuccess: true);
        context.pop();
        return;
      }

      await ref.read(apiProvider).createSettlement(
            widget.tripId,
            payload,
            screenshot: _screenshot,
          );
      bumpDataVersion(ref);
      if (!mounted) return;
      showGoaToast(context, 'Settlement recorded!', isSuccess: true);
      context.pop();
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
        .where((t) => t.id == widget.tripId)
        .firstOrNull;
    final currency = _balances?.currency ?? trip?.currency ?? 'INR';
    final receiver = _members.where((m) => m.id == _toId).firstOrNull;
    final payeeUpi = _customUpiCtrl.text.trim().isNotEmpty
        ? _customUpiCtrl.text.trim()
        : (receiver?.upiId ?? '');
    final minor = parseAmountToMinor(_amountCtrl.text, currency: currency) ?? 0;
    final upiUri = buildUpiPaymentUri(
      upiId: payeeUpi,
      payeeName: receiver?.displayName ?? 'Member',
      amountMinor: minor,
      currency: currency,
      note: 'GoaSplit ${trip?.name ?? ''}'.trim(),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Settle Up')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              children: [
                GoaCard(
                  child: Column(
                    children: [
                      DropdownButtonFormField<int>(
                        initialValue: _fromId,
                        decoration: const InputDecoration(labelText: 'From (Payer)'),
                        items: _members
                            .map((m) => DropdownMenuItem(
                                  value: m.id,
                                  child: Text(m.displayName),
                                ))
                            .toList(),
                        onChanged: (v) => setState(() => _fromId = v),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        initialValue: _toId,
                        decoration:
                            const InputDecoration(labelText: 'To (Receiver)'),
                        items: _members
                            .map((m) => DropdownMenuItem(
                                  value: m.id,
                                  child: Text(m.displayName),
                                ))
                            .toList(),
                        onChanged: (v) => setState(() => _toId = v),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _amountCtrl,
                        onChanged: (_) => setState(() {}),
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Amount ($currency)',
                          prefixText: '${currencySymbol(currency)} ',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // UPI Pay & QR Card
                GoaCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(LucideIcons.qrCode, color: p.primary, size: 18),
                          const SizedBox(width: 8),
                          Text(
                            'Instant UPI Payment',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _customUpiCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Payee UPI ID',
                          hintText: receiver?.upiId ?? 'name@upi',
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          GoaButton(
                            label: 'Open UPI App',
                            compact: true,
                            icon: LucideIcons.externalLink,
                            onPressed: upiUri == null
                                ? null
                                : () async {
                                    final ok = await launchUrl(
                                      upiUri,
                                      mode: LaunchMode.externalApplication,
                                    );
                                    if (!ok && context.mounted) {
                                      showGoaToast(
                                        context,
                                        'No UPI app found on this device. Scan the QR instead!',
                                      );
                                    }
                                  },
                          ),
                          GoaButton(
                            label: 'Show QR Code',
                            compact: true,
                            style: GoaButtonStyle.outline,
                            icon: LucideIcons.qrCode,
                            onPressed: upiUri == null
                                ? null
                                : () => showGoaSheet<void>(
                                      context: context,
                                      title:
                                          'Scan & Pay ${receiver?.displayName ?? ''}',
                                      child: Column(
                                        children: [
                                          QrImageView(
                                            data: upiUri.toString(),
                                            size: 220,
                                            backgroundColor: Colors.white,
                                          ),
                                          const SizedBox(height: 10),
                                          Text(
                                            formatMinor(minor,
                                                currency: currency),
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                          Text(payeeUpi),
                                        ],
                                      ),
                                    ),
                          ),
                          if (isValidUpiId(payeeUpi))
                            GoaButton(
                              label: 'Copy UPI',
                              compact: true,
                              style: GoaButtonStyle.subtle,
                              icon: LucideIcons.copy,
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: payeeUpi));
                                showGoaToast(context, 'UPI ID copied');
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                GoaCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: _method,
                        decoration:
                            const InputDecoration(labelText: 'Payment Method'),
                        items: const [
                          DropdownMenuItem(value: 'upi', child: Text('UPI')),
                          DropdownMenuItem(value: 'cash', child: Text('Cash')),
                          DropdownMenuItem(
                            value: 'bank_transfer',
                            child: Text('Bank Transfer'),
                          ),
                          DropdownMenuItem(
                              value: 'debit_card', child: Text('Debit Card')),
                          DropdownMenuItem(
                              value: 'credit_card', child: Text('Credit Card')),
                          DropdownMenuItem(value: 'other', child: Text('Other')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _method = v);
                        },
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _refCtrl,
                        decoration: const InputDecoration(
                          labelText: 'UTR / Reference ID (optional)',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _notesCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Notes (optional)',
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Payment Proof Screenshot (optional)',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          GoaButton(
                            label: 'Camera',
                            compact: true,
                            style: GoaButtonStyle.outline,
                            icon: LucideIcons.camera,
                            onPressed: () async {
                              final f = await MediaHelper.capturePhoto();
                              if (f != null && mounted) {
                                setState(() => _screenshot = f);
                              }
                            },
                          ),
                          const SizedBox(width: 8),
                          GoaButton(
                            label: 'Gallery',
                            compact: true,
                            style: GoaButtonStyle.outline,
                            icon: LucideIcons.image,
                            onPressed: () async {
                              final f = await MediaHelper.pickImageFromGallery();
                              if (f != null && mounted) {
                                setState(() => _screenshot = f);
                              }
                            },
                          ),
                        ],
                      ),
                      if (_screenshot != null) ...[
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.file(
                            File(_screenshot!.path),
                            height: 120,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: GoaButton(
            label: 'Record Settlement',
            loading: _saving,
            expanded: true,
            onPressed: _save,
          ),
        ),
      ),
    );
  }
}
