import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/goa_theme.dart';
import '../../core/utils/money.dart';
import '../../data/api/api_client.dart';
import '../../data/models/models.dart';
import '../../state/app_state.dart';
import '../../widgets/goa_widgets.dart';

class BalancesScreen extends ConsumerStatefulWidget {
  const BalancesScreen({super.key});

  @override
  ConsumerState<BalancesScreen> createState() => _BalancesScreenState();
}

class _BalancesScreenState extends ConsumerState<BalancesScreen> {
  BalancesModel? _balances;
  List<SettlementModel> _pending = const [];
  bool _simplified = true;
  bool _loading = false;
  bool _splitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    final trip = ref.read(tripsProvider).activeTrip;
    if (trip == null) return;
    setState(() {
      _loading = _balances == null;
      _error = null;
    });
    try {
      final api = ref.read(apiProvider);
      final res = await Future.wait([
        api.getBalances(trip.id, simplified: _simplified),
        api.listSettlements(trip.id, status: 'pending'),
      ]);
      if (mounted) {
        setState(() {
          _balances = res[0] as BalancesModel;
          _pending = res[1] as List<SettlementModel>;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _splitEqually() async {
    final trip = ref.read(tripsProvider).activeTrip;
    if (trip == null) return;
    setState(() => _splitting = true);
    try {
      final updated = await ref.read(apiProvider).splitEqually(trip.id);
      bumpDataVersion(ref);
      if (mounted) {
        setState(() => _balances = updated);
        showGoaToast(context, 'All bills split equally!', isSuccess: true);
      }
    } catch (e) {
      if (mounted) showGoaToast(context, friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _splitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    final trip = ref.watch(tripsProvider).activeTrip;
    final meId = ref.watch(authProvider).user?.id;

    ref.listen<int?>(
      tripsProvider.select((s) => s.activeTrip?.id),
      (prev, next) {
        if (next != null && next != prev) _load();
      },
    );
    ref.listen<int>(dataVersionProvider, (prev, next) {
      if (next != prev) _load();
    });

    if (trip == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Balances')),
        body: const GoaEmptyState(
          icon: LucideIcons.scale,
          title: 'No trip selected',
          subtitle: 'Select a trip to see balances and settle debts.',
        ),
      );
    }

    final bal = _balances;
    final currency = bal?.currency ?? trip.currency;
    final debts = bal == null
        ? const <DebtSuggestionModel>[]
        : (_simplified
            ? bal.simplifiedDebts
            : (bal.pairwiseDebts.isNotEmpty
                ? bal.pairwiseDebts
                : bal.simplifiedDebts));
    final myPos = bal?.members.where((m) => m.userId == meId).firstOrNull;
    final maxAbsNet = bal == null || bal.members.isEmpty
        ? 1
        : bal.members.fold<int>(
            1,
            (mx, m) => math.max(mx, m.netMinor.abs()),
          );

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Balances'),
            Text(trip.name, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        actions: [
          GoaCard(
            radius: 999,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Everyone\'s Share',
                  icon: const Icon(LucideIcons.usersRound, size: 18),
                  onPressed: () => context.push('/trips/${trip.id}/share'),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Settlement History',
                  icon: const Icon(LucideIcons.history, size: 18),
                  onPressed: () => context.push('/trips/${trip.id}/settlements'),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
        ],
      ),
      body: _loading && bal == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && bal == null
              ? GoaErrorState(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 114),
                    children: [
                      if (myPos != null) ...[
                        Text(
                          myPos.netMinor >= 0
                              ? 'YOUR OVERALL CREDIT'
                              : 'YOUR OVERALL BALANCE',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        const SizedBox(height: 6),
                        SplitAmountText(
                          formatted: formatMinor(
                            myPos.netMinor,
                            currency: currency,
                            showSign: true,
                          ),
                          fontSize: 36,
                          color:
                              myPos.netMinor >= 0 ? p.success : p.danger,
                        ),
                        const SizedBox(height: 16),
                      ],

                      Row(
                        children: [
                          GoaCard(
                            radius: 999,
                            padding: const EdgeInsets.all(4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _PillToggle(
                                  label: 'Simplified',
                                  selected: _simplified,
                                  onTap: () {
                                    setState(() => _simplified = true);
                                    _load();
                                  },
                                ),
                                _PillToggle(
                                  label: 'All Pairs',
                                  selected: !_simplified,
                                  onTap: () {
                                    setState(() => _simplified = false);
                                    _load();
                                  },
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          if (!trip.isReadOnly)
                            GoaButton(
                              label: 'Settle Up',
                              compact: true,
                              icon: LucideIcons.handCoins,
                              onPressed: () =>
                                  context.push('/trips/${trip.id}/settle'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      if (bal != null && bal.unsplitEqualExpensesCount > 0) ...[
                        GoaCard(
                          color: p.warning.withValues(alpha: 0.14),
                          borderColor: p.warning.withValues(alpha: 0.35),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${bal.unsplitEqualExpensesCount} equal bills aren\'t split across active members yet.',
                                style: TextStyle(
                                  color: p.warning,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 10),
                              GoaButton(
                                label: 'Split Equally Now',
                                compact: true,
                                loading: _splitting,
                                onPressed: _splitEqually,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      GoaSectionHeader(
                        title: 'Suggested Transfers',
                        subtitle: '${debts.length} transfers',
                      ),
                      const SizedBox(height: 8),

                      if (debts.isEmpty)
                        const GoaCard(
                          child: Row(
                            children: [
                              Icon(Icons.check_circle_outline,
                                  color: Color(0xFF15803D)),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'All squared up! Zero pending transfers.',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        GoaCard(
                          radius: 22,
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            children: [
                              for (var i = 0; i < debts.length; i++) ...[
                                if (i > 0)
                                  Divider(
                                    height: 1,
                                    color: Colors.white.withValues(
                                      alpha: p.isDark ? 0.06 : 0.5,
                                    ),
                                  ),
                                InkWell(
                                  onTap: trip.isReadOnly
                                      ? null
                                      : () => context.push(
                                            '/trips/${trip.id}/settle?from=${debts[i].fromMemberId}&to=${debts[i].toMemberId}&amount=${debts[i].amountMinor}',
                                          ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 13,
                                    ),
                                    child: Row(
                                      children: [
                                        GoaAvatar(
                                          name: debts[i].fromName,
                                          size: 36,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${debts[i].fromName} pays ${debts[i].toName}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium,
                                              ),
                                              Text(
                                                'Tap to settle via UPI or cash',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall,
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        SplitAmountText(
                                          formatted: formatMinor(
                                            debts[i].amountMinor,
                                            currency: currency,
                                          ),
                                          fontSize: 16,
                                          color: p.secondary,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),

                      if (_pending.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        GoaSectionHeader(
                          title: 'Pending Confirmations',
                          actionLabel: 'History',
                          onAction: () =>
                              context.push('/trips/${trip.id}/settlements'),
                        ),
                        const SizedBox(height: 8),
                        for (final s in _pending)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: GoaCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${s.fromName} paid ${s.toName}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                      ),
                                      SplitAmountText(
                                        formatted: formatMinor(
                                          s.amountMinor,
                                          currency: s.currency,
                                        ),
                                        fontSize: 15,
                                        color: p.primary,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      GoaButton(
                                        label: 'Confirm',
                                        compact: true,
                                        onPressed: () async {
                                          await ref
                                              .read(apiProvider)
                                              .confirmSettlement(
                                                trip.id,
                                                s.id,
                                              );
                                          bumpDataVersion(ref);
                                          await _load();
                                        },
                                      ),
                                      const SizedBox(width: 8),
                                      GoaButton(
                                        label: 'Reject',
                                        compact: true,
                                        style: GoaButtonStyle.outline,
                                        onPressed: () async {
                                          await ref
                                              .read(apiProvider)
                                              .rejectSettlement(
                                                trip.id,
                                                s.id,
                                              );
                                          bumpDataVersion(ref);
                                          await _load();
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],

                      const SizedBox(height: 22),
                      GoaSectionHeader(
                        title: 'Member Breakdown',
                        actionLabel: 'Share sheet',
                        onAction: () =>
                            context.push('/trips/${trip.id}/share'),
                      ),
                      const SizedBox(height: 8),
                      if (bal != null)
                        GoaCard(
                          radius: 22,
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            children: [
                              for (var i = 0; i < bal.members.length; i++) ...[
                                if (i > 0)
                                  Divider(
                                    height: 18,
                                    color: Colors.white.withValues(
                                      alpha: p.isDark ? 0.06 : 0.5,
                                    ),
                                  ),
                                InkWell(
                                  onTap: () => context.push(
                                    '/trips/${trip.id}/members/${bal.members[i].memberId}',
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          GoaAvatar(
                                            name: bal.members[i].displayName,
                                            size: 32,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  bal.members[i].displayName,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleMedium,
                                                ),
                                                Text(
                                                  'Paid ${formatMinor(bal.members[i].paidMinor, currency: currency, compactDecimals: true)} · Share ${formatMinor(bal.members[i].owedMinor, currency: currency, compactDecimals: true)}',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall,
                                                ),
                                              ],
                                            ),
                                          ),
                                          SplitAmountText(
                                            formatted: formatMinor(
                                              bal.members[i].netMinor,
                                              currency: currency,
                                              showSign: true,
                                            ),
                                            fontSize: 15.5,
                                            color: bal.members[i].netMinor > 0
                                                ? p.success
                                                : bal.members[i].netMinor < 0
                                                    ? p.danger
                                                    : p.textMuted,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      GoaProgressBar(
                                        height: 4,
                                        value: bal.members[i].netMinor.abs() /
                                            math.max(1, maxAbsNet),
                                        color: bal.members[i].netMinor >= 0
                                            ? p.success
                                            : p.danger,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}

class _PillToggle extends StatelessWidget {
  const _PillToggle({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: selected ? p.text : Colors.transparent,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? p.background : p.textMuted,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
