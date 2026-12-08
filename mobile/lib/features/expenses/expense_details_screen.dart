import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:photo_view/photo_view.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/config.dart';
import '../../core/theme/goa_theme.dart';
import '../../core/utils/date_format.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import '../../data/api/api_client.dart';
import '../../data/models/models.dart';
import '../../data/offline/offline_maps_service.dart';
import '../../state/app_state.dart';
import '../../widgets/goa_widgets.dart';

class ExpenseDetailsScreen extends ConsumerStatefulWidget {
  const ExpenseDetailsScreen({
    super.key,
    required this.tripId,
    required this.expenseId,
  });

  final int tripId;
  final int expenseId;

  @override
  ConsumerState<ExpenseDetailsScreen> createState() =>
      _ExpenseDetailsScreenState();
}

class _ExpenseDetailsScreenState extends ConsumerState<ExpenseDetailsScreen> {
  final _commentCtrl = TextEditingController();
  ExpenseModel? _expense;
  List<ExpenseCommentModel> _comments = const [];
  List<ActivityItemModel> _history = const [];
  bool _loading = true;
  bool _submittingComment = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _expense == null;
      _error = null;
    });
    try {
      final api = ref.read(apiProvider);
      final exp = await api.getExpense(widget.tripId, widget.expenseId);
      final comments = await api
          .listComments(widget.tripId, widget.expenseId)
          .catchError((_) => const <ExpenseCommentModel>[]);
      final hist = await api
          .expenseActivity(widget.tripId, widget.expenseId)
          .catchError((_) => const <ActivityItemModel>[]);
      if (mounted) {
        setState(() {
          _expense = exp;
          _comments = comments;
          _history = hist;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openPhotoViewer(String url, String title) {
    final headers = ref.read(apiClientProvider).authHeaders;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: Text(title),
          ),
          body: PhotoView(
            imageProvider: NetworkImage(url, headers: headers),
            minScale: PhotoViewComputedScale.contained,
            maxScale: PhotoViewComputedScale.covered * 4,
          ),
        ),
      ),
    );
  }

  Future<void> _recordRefund() async {
    final exp = _expense;
    if (exp == null) return;
    final amountCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    final ok = await showGoaSheet<bool>(
      context: context,
      title: 'Record Refund / Cashback',
      child: Column(
        children: [
          TextField(
            controller: amountCtrl,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Refund amount (${exp.currency})',
              hintText: '0.00',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: reasonCtrl,
            decoration: const InputDecoration(
              labelText: 'Reason (optional)',
              hintText: 'Overcharge / Cancelled item',
            ),
          ),
          const SizedBox(height: 16),
          GoaButton(
            label: 'Save refund',
            expanded: true,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final minor = parseAmountToMinor(amountCtrl.text, currency: exp.currency);
    if (minor == null || minor <= 0) {
      if (mounted) showGoaToast(context, 'Enter a valid amount', isError: true);
      return;
    }
    try {
      await ref.read(apiProvider).addRefund(widget.tripId, exp.id, {
        'amount_minor': minor,
        'currency': exp.currency,
        'refund_date': todayIso(),
        if (reasonCtrl.text.trim().isNotEmpty) 'reason': reasonCtrl.text.trim(),
      });
      bumpDataVersion(ref);
      await _load();
      if (mounted) showGoaToast(context, 'Refund recorded', isSuccess: true);
    } catch (e) {
      if (mounted) showGoaToast(context, friendlyError(e), isError: true);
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
    final headers = ref.read(apiClientProvider).authHeaders;
    final exp = _expense;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bill Details'),
        actions: [
          if (exp != null)
            IconButton(
              tooltip: 'Share summary',
              onPressed: () {
                final lines = [
                  '${exp.title} — ${formatMinor(exp.amountMinor, currency: exp.currency)}',
                  'Date: ${formatDisplayDate(exp.expenseDate)}',
                  'Split: ${titleCase(exp.splitMethod)}',
                  if (exp.payers.isNotEmpty)
                    'Paid by: ${exp.payers.map((x) => '${x.memberName ?? 'Fund'} (${formatMinor(x.amountMinor, currency: exp.currency)})').join(', ')}',
                  if (exp.splits.isNotEmpty)
                    'Shares: ${exp.splits.map((s) => '${s.memberName}: ${formatMinor(s.owedMinor, currency: exp.currency)}').join(', ')}',
                ];
                SharePlus.instance.share(ShareParams(text: lines.join('\n')));
              },
              icon: const Icon(LucideIcons.share2),
            ),
          if (exp != null && !(trip?.isReadOnly ?? false) && exp.deletedAt == null)
            IconButton(
              tooltip: 'Edit bill',
              onPressed: () => context.push(
                '/expense/new?tripId=${widget.tripId}&expenseId=${exp.id}',
              ),
              icon: const Icon(LucideIcons.pencil),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && exp == null
              ? GoaErrorState(message: _error!, onRetry: _load)
              : exp == null
                  ? const SizedBox.shrink()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              gradient: p.heroGradient,
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    GoaBadge(
                                      label: exp.category?.name ?? 'General',
                                      tone: GoaBadgeTone.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    GoaBadge(
                                      label: titleCase(exp.splitMethod),
                                      tone: GoaBadgeTone.secondary,
                                    ),
                                    if (exp.deletedAt != null) ...[
                                      const SizedBox(width: 8),
                                      const GoaBadge(
                                        label: 'Deleted',
                                        tone: GoaBadgeTone.danger,
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  exp.title,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  formatMinor(exp.amountMinor,
                                      currency: exp.currency),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 30,
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  [
                                    formatDisplayDate(exp.expenseDate),
                                    if (exp.expenseTime != null)
                                      formatTime(exp.expenseTime),
                                    titleCase(exp.paymentMethod),
                                  ].where((s) => s.isNotEmpty).join(' · '),
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          if (exp.notes != null && exp.notes!.isNotEmpty) ...[
                            GoaCard(
                              child: Text(
                                exp.notes!,
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],

                          if (exp.merchantName != null ||
                              exp.locationName != null ||
                              (exp.latitude != null && exp.longitude != null)) ...[
                            GoaCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (exp.merchantName != null)
                                    Row(
                                      children: [
                                        Icon(LucideIcons.store,
                                            size: 16, color: p.primary),
                                        const SizedBox(width: 8),
                                        Text(
                                          exp.merchantName!,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                      ],
                                    ),
                                  if (exp.locationName != null) ...[
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Icon(LucideIcons.mapPin,
                                            size: 16, color: p.secondary),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            exp.locationName!,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyLarge,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                  if (exp.latitude != null &&
                                      exp.longitude != null) ...[
                                    const SizedBox(height: 12),
                                    SizedBox(
                                      height: 150,
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(14),
                                        child: FlutterMap(
                                          options: MapOptions(
                                            initialCenter: LatLng(
                                              exp.latitude!,
                                              exp.longitude!,
                                            ),
                                            initialZoom: 14,
                                            interactionOptions:
                                                const InteractionOptions(
                                              flags: InteractiveFlag.none,
                                            ),
                                            onTap: (_, _) => context.push(
                                              '/trips/${widget.tripId}/map?focusExpenseId=${exp.id}',
                                            ),
                                          ),
                                          children: [
                                            TileLayer(
                                              urlTemplate:
                                                  AppConfig.osmRasterTileUrl,
                                              userAgentPackageName:
                                                  'com.goasplit.goasplit',
                                              tileProvider:
                                                  CachedDiskTileProvider(),
                                            ),
                                            MarkerLayer(
                                              markers: [
                                                Marker(
                                                  point: LatLng(
                                                    exp.latitude!,
                                                    exp.longitude!,
                                                  ),
                                                  child: Icon(
                                                    Icons.location_on,
                                                    color: p.secondary,
                                                    size: 34,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],

                          GoaSectionHeader(title: 'Paid By'),
                          const SizedBox(height: 8),
                          GoaCard(
                            child: Column(
                              children: [
                                for (final payer in exp.payers)
                                  Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 6),
                                    child: Row(
                                      children: [
                                        GoaAvatar(
                                          name: payer.payerType == 'fund'
                                              ? 'Fund'
                                              : (payer.memberName ?? 'Member'),
                                          size: 34,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            payer.payerType == 'fund'
                                                ? 'Shared Trip Fund'
                                                : (payer.memberName ??
                                                    'Member'),
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyLarge,
                                          ),
                                        ),
                                        Text(
                                          formatMinor(
                                            payer.amountMinor,
                                            currency: exp.currency,
                                          ),
                                          style: TextStyle(
                                            color: p.primary,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          GoaSectionHeader(
                            title: 'Split Breakdown',
                            subtitle: '${exp.splits.length} participants',
                          ),
                          const SizedBox(height: 8),
                          GoaCard(
                            child: Column(
                              children: [
                                for (final sp in exp.splits)
                                  Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 6),
                                    child: Row(
                                      children: [
                                        GoaAvatar(
                                          name: sp.memberName ?? 'Member',
                                          size: 32,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            sp.memberName ?? 'Member',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyLarge,
                                          ),
                                        ),
                                        Text(
                                          formatMinor(
                                            sp.owedMinor,
                                            currency: exp.currency,
                                          ),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),

                          if (exp.items.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            const GoaSectionHeader(title: 'Line Items'),
                            const SizedBox(height: 8),
                            GoaCard(
                              child: Column(
                                children: [
                                  for (final item in exp.items)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 6),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${item.name} × ${item.quantity}',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodyLarge,
                                            ),
                                          ),
                                          Text(
                                            formatMinor(
                                              item.totalMinor,
                                              currency: exp.currency,
                                            ),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],

                          if (exp.receipts.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            const GoaSectionHeader(title: 'Receipts'),
                            const SizedBox(height: 8),
                            SizedBox(
                              height: 120,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: exp.receipts.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 10),
                                itemBuilder: (_, i) {
                                  final r = exp.receipts[i];
                                  final resolved =
                                      ApiClient.resolveAssetUrl(r.fileUrl) ??
                                          '${AppConfig.apiOrigin}/api/v1/trips/${widget.tripId}/receipts/${r.id}/file';
                                  return GestureDetector(
                                    onTap: () => _openPhotoViewer(
                                      resolved,
                                      r.originalFilename ?? 'Receipt',
                                    ),
                                    child: Container(
                                      width: 110,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(color: p.border),
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child: r.isPdf
                                          ? Center(
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    LucideIcons.fileText,
                                                    color: p.primary,
                                                  ),
                                                  const SizedBox(height: 4),
                                                  const Text(
                                                    'PDF',
                                                    style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            )
                                          : Image.network(
                                              resolved,
                                              headers: headers,
                                              fit: BoxFit.cover,
                                            ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],

                          const SizedBox(height: 16),
                          GoaSectionHeader(
                            title: 'Refunds & Actions',
                            actionLabel: 'History (${_history.length})',
                            onAction: () => showGoaSheet<void>(
                              context: context,
                              title: 'Expense Audit History',
                              child: _history.isEmpty
                                  ? const Text('No history entries yet.')
                                  : Column(
                                      children: [
                                        for (final h in _history)
                                          ListTile(
                                            contentPadding: EdgeInsets.zero,
                                            title: Text(h.description),
                                            subtitle: Text(timeAgo(h.createdAt)),
                                          ),
                                      ],
                                    ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (exp.deletedAt == null)
                                GoaButton(
                                  label: 'Add refund',
                                  compact: true,
                                  style: GoaButtonStyle.outline,
                                  icon: LucideIcons.undo2,
                                  onPressed: _recordRefund,
                                ),
                              if (exp.deletedAt == null)
                                GoaButton(
                                  label: 'Duplicate',
                                  compact: true,
                                  style: GoaButtonStyle.outline,
                                  icon: LucideIcons.copy,
                                  onPressed: () async {
                                    final dup = await ref
                                        .read(apiProvider)
                                        .duplicateExpense(
                                          widget.tripId,
                                          exp.id,
                                        );
                                    bumpDataVersion(ref);
                                    if (!context.mounted) return;
                                    showGoaToast(
                                      context,
                                      'Bill duplicated',
                                      isSuccess: true,
                                    );
                                    context.pushReplacement(
                                      '/trips/${widget.tripId}/expenses/${dup.id}',
                                    );
                                  },
                                ),
                              if (exp.deletedAt == null)
                                GoaButton(
                                  label: 'Delete',
                                  compact: true,
                                  style: GoaButtonStyle.danger,
                                  icon: LucideIcons.trash2,
                                  onPressed: () async {
                                    await ref
                                        .read(apiProvider)
                                        .deleteExpense(widget.tripId, exp.id);
                                    bumpDataVersion(ref);
                                    if (!context.mounted) return;
                                    showGoaToast(context, 'Expense deleted');
                                    context.pop();
                                  },
                                )
                              else
                                GoaButton(
                                  label: 'Restore bill',
                                  compact: true,
                                  style: GoaButtonStyle.primary,
                                  icon: LucideIcons.rotateCcw,
                                  onPressed: () async {
                                    await ref
                                        .read(apiProvider)
                                        .restoreExpense(widget.tripId, exp.id);
                                    bumpDataVersion(ref);
                                    await _load();
                                  },
                                ),
                            ],
                          ),

                          if (exp.refunds.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            GoaCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Recorded Refunds',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 6),
                                  for (final rf in exp.refunds)
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${formatMinor(rf.amountMinor, currency: rf.currency)} ${rf.reason ?? ''}',
                                            style: TextStyle(
                                              decoration: rf.isVoided
                                                  ? TextDecoration.lineThrough
                                                  : null,
                                            ),
                                          ),
                                        ),
                                        if (!rf.isVoided)
                                          TextButton(
                                            onPressed: () async {
                                              await ref
                                                  .read(apiProvider)
                                                  .voidRefund(
                                                    widget.tripId,
                                                    rf.id,
                                                  );
                                              bumpDataVersion(ref);
                                              await _load();
                                            },
                                            child: const Text('Void'),
                                          ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                          ],

                          const SizedBox(height: 16),
                          GoaSectionHeader(
                            title: 'Comments (${_comments.length})',
                          ),
                          const SizedBox(height: 8),
                          for (final c in _comments)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: GoaCard(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    GoaAvatar(name: c.authorName, size: 30),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${c.authorName} · ${timeAgo(c.createdAt)}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                          const SizedBox(height: 3),
                                          Text(c.body),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _commentCtrl,
                                  decoration: const InputDecoration(
                                    hintText: 'Add a note or question...',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filled(
                                onPressed: _submittingComment
                                    ? null
                                    : () async {
                                        final text = _commentCtrl.text.trim();
                                        if (text.isEmpty) return;
                                        setState(
                                            () => _submittingComment = true);
                                        try {
                                          await ref
                                              .read(apiProvider)
                                              .addComment(
                                                widget.tripId,
                                                exp.id,
                                                text,
                                              );
                                          _commentCtrl.clear();
                                          await _load();
                                        } finally {
                                          if (mounted) {
                                            setState(() =>
                                                _submittingComment = false);
                                          }
                                        }
                                      },
                                icon: const Icon(Icons.send_rounded),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
    );
  }
}
