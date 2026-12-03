import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/goa_theme.dart';
import '../../core/utils/money.dart';
import '../../data/api/api_client.dart';
import '../../data/models/models.dart';
import '../../state/app_state.dart';
import '../../widgets/goa_widgets.dart';

class ViewShareScreen extends ConsumerStatefulWidget {
  const ViewShareScreen({super.key, required this.tripId});
  final int tripId;

  @override
  ConsumerState<ViewShareScreen> createState() => _ViewShareScreenState();
}

class _ViewShareScreenState extends ConsumerState<ViewShareScreen> {
  BalancesModel? _balances;
  bool _loading = true;
  bool _splitting = false;
  bool _togglingTrip = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    setState(() {
      _loading = _balances == null;
      _error = null;
    });
    try {
      var bal = await ref.read(apiProvider).getBalances(widget.tripId);
      final activeCount = bal.members.where((m) => m.isActive).length;
      if (bal.unsplitEqualExpensesCount > 0 &&
          bal.simplifiedDebts.isEmpty &&
          activeCount >= 2) {
        bal = await ref.read(apiProvider).splitEqually(widget.tripId);
        bumpDataVersion(ref);
      }
      if (mounted) setState(() => _balances = bal);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _buildShareMessage(TripModel? trip, BalancesModel bal) {
    final curr = bal.currency;
    final perPerson = bal.members.isNotEmpty
        ? (bal.totalSpentMinor / bal.members.length).round()
        : 0;
    final lines = <String>[
      'GoaSplit — ${trip?.name ?? 'Trip'} Share Summary',
      'Total Spent: ${formatMinor(bal.totalSpentMinor, currency: curr)} (${bal.totalExpensesCount} bills)',
      'Average per person: ${formatMinor(perPerson, currency: curr)}',
      '',
      'Each member:',
      ...bal.members.map(
        (m) =>
            '• ${m.displayName}: Paid ${formatMinor(m.paidMinor, currency: curr)} · Share ${formatMinor(m.owedMinor, currency: curr)} · Net ${formatMinor(m.netMinor, currency: curr, showSign: true)}',
      ),
      if (bal.simplifiedDebts.isNotEmpty) ...[
        '',
        'Who pays whom:',
        ...bal.simplifiedDebts.map(
          (d) =>
              '• ${d.fromName} → ${d.toName}: ${formatMinor(d.amountMinor, currency: curr)}',
        ),
      ] else ...[
        '',
        'All settled! Zero balance remaining.',
      ],
    ];
    return lines.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    final trip = ref
        .watch(tripsProvider)
        .trips
        .where((t) => t.id == widget.tripId)
        .firstOrNull;
    final bal = _balances;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Everyone's Share"),
            if (trip != null)
              Text(trip.name, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        actions: [
          if (bal != null)
            IconButton(
              tooltip: 'Share on WhatsApp',
              icon: const Icon(LucideIcons.messageCircle),
              onPressed: () async {
                final text = _buildShareMessage(trip, bal);
                final wa = Uri.parse(
                  'whatsapp://send?text=${Uri.encodeComponent(text)}',
                );
                if (!await launchUrl(wa, mode: LaunchMode.externalApplication)) {
                  await SharePlus.instance.share(ShareParams(text: text));
                }
              },
            ),
          if (bal != null)
            IconButton(
              tooltip: 'Share summary',
              icon: const Icon(LucideIcons.share2),
              onPressed: () {
                SharePlus.instance.share(
                  ShareParams(text: _buildShareMessage(trip, bal)),
                );
              },
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null || bal == null
              ? GoaErrorState(
                  message: _error ?? 'Could not load shares',
                  onRetry: _load,
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                    children: [
                      // Hero Summary Card
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: p.heroGradient,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Group Total',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.8),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              formatMinor(
                                bal.totalSpentMinor,
                                currency: bal.currency,
                              ),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 30,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${bal.totalExpensesCount} expenses · ${bal.members.length} members · Avg ${formatMinor(bal.members.isNotEmpty ? (bal.totalSpentMinor / bal.members.length).round() : 0, currency: bal.currency)}/person',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.9),
                                fontSize: 13,
                              ),
                            ),
                            if (bal.unsplitEqualExpensesCount > 0) ...[
                              const SizedBox(height: 12),
                              GoaButton(
                                label: 'Split Unassigned Bills Equally',
                                compact: true,
                                style: GoaButtonStyle.secondary,
                                loading: _splitting,
                                onPressed: () async {
                                  setState(() => _splitting = true);
                                  try {
                                    final updated = await ref
                                        .read(apiProvider)
                                        .splitEqually(widget.tripId);
                                    bumpDataVersion(ref);
                                    if (mounted) {
                                      setState(() => _balances = updated);
                                      showGoaToast(
                                        context,
                                        'Split equally across active members!',
                                        isSuccess: true,
                                      );
                                    }
                                  } finally {
                                    if (mounted) {
                                      setState(() => _splitting = false);
                                    }
                                  }
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      const GoaSectionHeader(title: 'Per-Person Breakdown'),
                      const SizedBox(height: 8),
                      for (final m in bal.members)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: GoaCard(
                            child: Row(
                              children: [
                                GoaAvatar(name: m.displayName, size: 38),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        m.displayName,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      Text(
                                        'Paid ${formatMinor(m.paidMinor, currency: bal.currency)} · Share ${formatMinor(m.owedMinor, currency: bal.currency)}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                GoaBadge(
                                  label: m.netMinor > 0
                                      ? 'Gets ${formatMinor(m.netMinor, currency: bal.currency)}'
                                      : m.netMinor < 0
                                          ? 'Owes ${formatMinor(m.netMinor.abs(), currency: bal.currency)}'
                                          : 'Settled',
                                  tone: m.netMinor > 0
                                      ? GoaBadgeTone.success
                                      : m.netMinor < 0
                                          ? GoaBadgeTone.danger
                                          : GoaBadgeTone.neutral,
                                ),
                              ],
                            ),
                          ),
                        ),

                      const SizedBox(height: 16),
                      GoaSectionHeader(
                        title: 'Who Pays Whom',
                        subtitle: '${bal.simplifiedDebts.length} transfers',
                      ),
                      const SizedBox(height: 8),
                      if (bal.simplifiedDebts.isEmpty)
                        const GoaCard(
                          child: Text(
                            'All balances are settled cleanly!',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        )
                      else
                        for (final d in bal.simplifiedDebts)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: GoaCard(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${d.fromName} → ${d.toName}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                  ),
                                  Text(
                                    formatMinor(d.amountMinor,
                                        currency: bal.currency),
                                    style: TextStyle(
                                      color: p.secondary,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  if (!(trip?.isReadOnly ?? false))
                                    GoaButton(
                                      label: 'Settle',
                                      compact: true,
                                      onPressed: () => context.push(
                                        '/trips/${widget.tripId}/settle?from=${d.fromMemberId}&to=${d.toMemberId}&amount=${d.amountMinor}',
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),

                      if (trip != null) ...[
                        const SizedBox(height: 20),
                        GoaButton(
                          label: trip.isReadOnly
                              ? 'Reopen Trip'
                              : 'End Trip & Lock Shares',
                          style: trip.isReadOnly
                              ? GoaButtonStyle.outline
                              : GoaButtonStyle.secondary,
                          loading: _togglingTrip,
                          expanded: true,
                          icon: trip.isReadOnly
                              ? LucideIcons.lockOpen
                              : LucideIcons.lock,
                          onPressed: () async {
                            setState(() => _togglingTrip = true);
                            try {
                              if (trip.isReadOnly) {
                                await ref
                                    .read(apiProvider)
                                    .reopenTrip(widget.tripId);
                              } else {
                                await ref
                                    .read(apiProvider)
                                    .closeTripWithAutoSplit(widget.tripId);
                              }
                              await ref.read(tripsProvider.notifier).refresh();
                              bumpDataVersion(ref);
                              await _load();
                            } catch (e) {
                              if (context.mounted) {
                                showGoaToast(context, friendlyError(e),
                                    isError: true);
                              }
                            } finally {
                              if (mounted) setState(() => _togglingTrip = false);
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                ),
    );
  }
}
