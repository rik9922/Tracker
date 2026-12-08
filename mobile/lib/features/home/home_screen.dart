import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/goa_theme.dart';
import '../../core/utils/date_format.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import '../../data/api/api_client.dart';
import '../../data/models/models.dart';
import '../../state/app_state.dart';
import '../../widgets/goa_widgets.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  DashboardModel? _dashboard;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadDashboard);
  }

  Future<void> _loadDashboard() async {
    final trip = ref.read(tripsProvider).activeTrip;
    if (trip == null) return;
    setState(() {
      _loading = _dashboard == null || _dashboard!.trip.id != trip.id;
      _error = null;
    });
    try {
      final api = ref.read(apiProvider);
      var dash = await api.dashboard(trip.id);
      if (dash.recentExpenses.isEmpty && dash.expensesCount > 0) {
        final recents = await api
            .listExpenses(trip.id, query: {'per_page': 5})
            .catchError((_) => const <ExpenseModel>[]);
        dash = DashboardModel(
          trip: dash.trip,
          totalSpentMinor: dash.totalSpentMinor,
          expensesCount: dash.expensesCount,
          daysCount: dash.daysCount,
          dailyAverageMinor: dash.dailyAverageMinor,
          budgetLimitMinor: dash.budgetLimitMinor,
          myNetMinor: dash.myNetMinor,
          myPaidMinor: dash.myPaidMinor,
          myOwedMinor: dash.myOwedMinor,
          unsplitEqualExpensesCount: dash.unsplitEqualExpensesCount,
          fundBalanceMinor: dash.fundBalanceMinor,
          pendingSettlementsCount: dash.pendingSettlementsCount,
          unreadNotificationsCount: dash.unreadNotificationsCount,
          recentExpenses: recents,
          suggestions: dash.suggestions,
          categoryBreakdown: dash.categoryBreakdown,
        );
      }
      if (mounted) setState(() => _dashboard = dash);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openWorkspaceSheet(TripModel trip) {
    final p = context.goa;
    showGoaSheet<void>(
      context: context,
      title: 'Trip Tools',
      child: Column(
        children: [
          for (final item in [
            (
              LucideIcons.wallet,
              'Shared Trip Fund',
              'Pool cash & track withdrawals',
              '/trips/${trip.id}/fund'
            ),
            (
              LucideIcons.userCheck,
              'Personal Expenses',
              'Private spend & 1-tap group convert',
              '/trips/${trip.id}/personal'
            ),
            (
              LucideIcons.landmark,
              'Security Deposits',
              'Villa, scooter & gear deposit tracking',
              '/trips/${trip.id}/deposits'
            ),
            (
              LucideIcons.image,
              'Receipt Gallery',
              'Photos, PDFs & OCR uploads',
              '/trips/${trip.id}/receipts'
            ),
            (
              LucideIcons.pieChart,
              'Budgets & Limits',
              'Group & per-category spend caps',
              '/trips/${trip.id}/budgets'
            ),
            (
              LucideIcons.activity,
              'Audit Timeline',
              'Full bill & settlement history',
              '/trips/${trip.id}/activity'
            ),
          ])
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.primary.withValues(alpha: 0.12),
                ),
                child: Icon(item.$1, size: 18, color: p.primary),
              ),
              title: Text(item.$2, style: Theme.of(context).textTheme.titleMedium),
              subtitle: Text(item.$3),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).pop();
                context.push(item.$4);
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    final tripsState = ref.watch(tripsProvider);
    final activeTrip = tripsState.activeTrip;
    final queueState = ref.watch(offlineQueueProvider);

    ref.listen<int?>(
      tripsProvider.select((s) => s.activeTrip?.id),
      (prev, next) {
        if (next != null && next != prev) _loadDashboard();
      },
    );
    ref.listen<int>(dataVersionProvider, (prev, next) {
      if (next != prev) _loadDashboard();
    });

    if (tripsState.isLoading && activeTrip == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (activeTrip == null) {
      return Scaffold(
        body: SafeArea(
          child: GoaEmptyState(
            icon: LucideIcons.palmtree,
            title: 'Plan your next trip',
            subtitle:
                'Create a shared trip to track group expenses, receipts, settlements, and budgets.',
            actionLabel: 'Create first trip',
            onAction: () => context.push('/trips/create'),
          ),
        ),
      );
    }

    final dash = _dashboard;
    final curr = activeTrip.currency;
    final totalSpent = dash?.totalSpentMinor ?? 0;
    final budgetLimit = dash?.budgetLimitMinor ?? activeTrip.budgetMinor;
    final myNet = dash?.myNetMinor ?? 0;
    final fundBalance = dash?.fundBalanceMinor ?? 0;
    final budgetRatio =
        budgetLimit > 0 ? (totalSpent / budgetLimit).clamp(0.0, 1.0) : 0.0;
    final unread = dash?.unreadNotificationsCount ?? 0;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: p.primary,
          onRefresh: () async {
            await ref.read(tripsProvider.notifier).refresh();
            await _loadDashboard();
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 114),
            children: [
              // Clean studio header: Open trip switcher on left + unified glass action pill on right
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => context.push('/trips'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    activeTrip.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.titleLarge,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 20,
                                  color: p.textMuted,
                                ),
                              ],
                            ),
                            const SizedBox(height: 1),
                            Text(
                              '${activeTrip.destination ?? 'Trip'} · ${activeTrip.memberCount} members · ${formatDateRange(activeTrip.startDate, activeTrip.endDate)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GoaCard(
                    radius: 999,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (queueState.pendingCount > 0)
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              LucideIcons.cloudUpload,
                              size: 18,
                              color: p.warning,
                            ),
                            onPressed: () => context.push('/pending-sync'),
                          ),
                        Stack(
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(LucideIcons.bell, size: 18),
                              onPressed: () => context.push('/notifications'),
                            ),
                            if (unread > 0)
                              Positioned(
                                right: 9,
                                top: 9,
                                child: Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: p.secondary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(
                            LucideIcons.slidersHorizontal,
                            size: 18,
                          ),
                          onPressed: () =>
                              context.push('/trips/${activeTrip.id}/settings'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 26),

              // Signature Open-Canvas Hero Total + Inline Actions (Wise/Revolut polish)
              Text(
                'GROUP SPEND',
                style: Theme.of(context).textTheme.labelSmall,
              ),
              const SizedBox(height: 6),
              SplitAmountText(
                formatted: formatMinor(totalSpent, currency: curr),
                fontSize: 42,
              ),
              if (budgetLimit > 0) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: GoaProgressBar(
                        height: 5,
                        value: budgetRatio,
                        color: totalSpent > budgetLimit ? p.danger : p.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${(budgetRatio * 100).round()}% of ${formatMinor(budgetLimit, currency: curr, compactDecimals: true)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 18),

              // Dual Signature Pill Actions
              Row(
                children: [
                  Expanded(
                    child: GoaButton(
                      label: "Everyone's Share",
                      compact: true,
                      icon: LucideIcons.usersRound,
                      onPressed: () =>
                          context.push('/trips/${activeTrip.id}/share'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GoaButton(
                      label: 'Settle Up',
                      compact: true,
                      style: GoaButtonStyle.subtle,
                      icon: LucideIcons.handCoins,
                      onPressed: () =>
                          context.push('/trips/${activeTrip.id}/settle'),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 18),

              // Balanced 2-Column Glass Bento Pair (100% visible, ZERO horizontal clipping)
              Row(
                children: [
                  Expanded(
                    child: GoaCard(
                      radius: 22,
                      padding: const EdgeInsets.all(15),
                      onTap: () => context.go('/balances'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            myNet >= 0 ? 'OWED TO YOU' : 'YOU OWE',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          const SizedBox(height: 8),
                          SplitAmountText(
                            formatted:
                                formatMinor(myNet.abs(), currency: curr),
                            fontSize: 22,
                            color: myNet >= 0 ? p.success : p.danger,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${dash?.suggestions.length ?? 0} open transfers',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GoaCard(
                      radius: 22,
                      padding: const EdgeInsets.all(15),
                      onTap: () =>
                          context.push('/trips/${activeTrip.id}/fund'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TRIP POOL',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          const SizedBox(height: 8),
                          SplitAmountText(
                            formatted:
                                formatMinor(fundBalance, currency: curr),
                            fontSize: 22,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${dash?.expensesCount ?? 0} total bills',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              if (dash != null && dash.unsplitEqualExpensesCount > 0) ...[
                const SizedBox(height: 12),
                GoaCard(
                  radius: 16,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  color: p.warning.withValues(alpha: 0.14),
                  borderColor: p.warning.withValues(alpha: 0.35),
                  onTap: () => context.push('/trips/${activeTrip.id}/share'),
                  child: Row(
                    children: [
                      Icon(LucideIcons.sparkles, color: p.warning, size: 17),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${dash.unsplitEqualExpensesCount} equal bills waiting to be divided',
                          style: TextStyle(
                            color: p.warning,
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                      Icon(Icons.chevron_right, size: 18, color: p.warning),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 14),

              // Restrained 4-Slot Monochrome Studio Strip (No noisy rainbow circles!)
              GoaCard(
                radius: 22,
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                child: Row(
                  children: [
                    _StudioAction(
                      icon: LucideIcons.map,
                      label: 'Map',
                      onTap: () =>
                          context.push('/trips/${activeTrip.id}/map'),
                    ),
                    _StudioAction(
                      icon: LucideIcons.barChart3,
                      label: 'Reports',
                      onTap: () =>
                          context.push('/trips/${activeTrip.id}/reports'),
                    ),
                    _StudioAction(
                      icon: LucideIcons.usersRound,
                      label: 'Members',
                      onTap: () =>
                          context.push('/trips/${activeTrip.id}/members'),
                    ),
                    _StudioAction(
                      icon: LucideIcons.layoutGrid,
                      label: 'More',
                      onTap: () => _openWorkspaceSheet(activeTrip),
                    ),
                  ],
                ),
              ),

              if (_error != null && _dashboard == null) ...[
                const SizedBox(height: 16),
                GoaErrorState(message: _error!, onRetry: _loadDashboard),
              ],

              if (dash != null && dash.suggestions.isNotEmpty) ...[
                const SizedBox(height: 22),
                GoaSectionHeader(
                  title: 'Pending Transfers',
                  actionLabel: 'All',
                  onAction: () => context.go('/balances'),
                ),
                const SizedBox(height: 8),
                GoaCard(
                  radius: 22,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (var i = 0;
                          i < dash.suggestions.take(3).length;
                          i++) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            color: Colors.white
                                .withValues(alpha: p.isDark ? 0.06 : 0.5),
                          ),
                        InkWell(
                          onTap: () => context.push(
                            '/trips/${activeTrip.id}/settle?from=${dash.suggestions[i].fromMemberId}&to=${dash.suggestions[i].toMemberId}&amount=${dash.suggestions[i].amountMinor}',
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                GoaAvatar(
                                  name: dash.suggestions[i].fromName,
                                  size: 32,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    '${dash.suggestions[i].fromName} → ${dash.suggestions[i].toName}',
                                    style:
                                        Theme.of(context).textTheme.bodyLarge,
                                  ),
                                ),
                                SplitAmountText(
                                  formatted: formatMinor(
                                    dash.suggestions[i].amountMinor,
                                    currency: curr,
                                  ),
                                  fontSize: 15,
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
              ],

              const SizedBox(height: 22),
              GoaSectionHeader(
                title: 'Recent Activity',
                actionLabel: 'See all',
                onAction: () => context.go('/expenses'),
              ),
              const SizedBox(height: 8),
              if (_loading && dash == null)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (dash == null || dash.recentExpenses.isEmpty)
                const GoaCard(
                  child: Text(
                    'No expenses logged yet. Tap + below to record a bill.',
                  ),
                )
              else
                GoaCard(
                  radius: 22,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (var i = 0; i < dash.recentExpenses.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            indent: 62,
                            color: Colors.white
                                .withValues(alpha: p.isDark ? 0.06 : 0.5),
                          ),
                        InkWell(
                          onTap: () => context.push(
                            '/trips/${activeTrip.id}/expenses/${dash.recentExpenses[i].id}',
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(
                                      alpha: p.isDark ? 0.07 : 0.65,
                                    ),
                                  ),
                                  child: Icon(
                                    categoryIconData(
                                      dash.recentExpenses[i].category?.icon,
                                    ),
                                    color: p.text,
                                    size: 17,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        dash.recentExpenses[i].title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      Text(
                                        [
                                          formatShortDate(
                                            dash.recentExpenses[i].expenseDate,
                                          ),
                                          if (dash.recentExpenses[i]
                                                  .payersSummary !=
                                              null)
                                            dash.recentExpenses[i]
                                                .payersSummary!,
                                        ].join(' · '),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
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
                                    dash.recentExpenses[i].amountMinor,
                                    currency: dash.recentExpenses[i].currency,
                                  ),
                                  fontSize: 15.5,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StudioAction extends StatelessWidget {
  const _StudioAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              Icon(icon, size: 20, color: p.text),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: p.textMuted,
                      fontWeight: FontWeight.w600,
                      fontSize: 11.5,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
