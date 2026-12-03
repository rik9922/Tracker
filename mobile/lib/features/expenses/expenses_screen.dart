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

class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  final _searchCtrl = TextEditingController();
  List<ExpenseModel> _expenses = const [];
  List<CategoryModel> _categories = const [];
  bool _loading = false;
  String? _error;
  int? _categoryFilter;
  String? _methodFilter;
  bool _includeTrashed = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final trip = ref.read(tripsProvider).activeTrip;
    if (trip == null) return;
    setState(() {
      _loading = _expenses.isEmpty;
      _error = null;
    });
    try {
      final api = ref.read(apiProvider);
      final results = await Future.wait([
        api.listExpenses(
          trip.id,
          query: {
            if (_searchCtrl.text.trim().isNotEmpty)
              'search': _searchCtrl.text.trim(),
            if (_categoryFilter != null) 'category_id': _categoryFilter,
            if (_methodFilter != null) 'split_method': _methodFilter,
            if (_includeTrashed) 'include_trashed': 1,
          },
        ),
        api.listCategories(trip.id),
      ]);
      if (mounted) {
        setState(() {
          _expenses = results[0] as List<ExpenseModel>;
          _categories = results[1] as List<CategoryModel>;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Map<String, List<ExpenseModel>> _groupByDate(List<ExpenseModel> list) {
    final grouped = <String, List<ExpenseModel>>{};
    for (final e in list) {
      final key = e.expenseDate.isNotEmpty ? e.expenseDate : 'Undated';
      grouped.putIfAbsent(key, () => []).add(e);
    }
    return grouped;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    final activeTrip = ref.watch(tripsProvider).activeTrip;
    final queueState = ref.watch(offlineQueueProvider);

    ref.listen<int?>(
      tripsProvider.select((s) => s.activeTrip?.id),
      (prev, next) {
        if (next != null && next != prev) _load();
      },
    );
    ref.listen<int>(dataVersionProvider, (prev, next) {
      if (next != prev) _load();
    });

    if (activeTrip == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Ledger')),
        body: const GoaEmptyState(
          icon: LucideIcons.receiptText,
          title: 'No trip selected',
          subtitle: 'Create or pick a trip to view and filter bills.',
        ),
      );
    }

    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _expenses
        : _expenses.where((e) {
            return e.title.toLowerCase().contains(q) ||
                (e.merchantName ?? '').toLowerCase().contains(q) ||
                (e.locationName ?? '').toLowerCase().contains(q) ||
                (e.payersSummary ?? '').toLowerCase().contains(q);
          }).toList();
    final grouped = _groupByDate(filtered);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Expense Ledger'),
            Text(activeTrip.name, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        actions: [
          GoaCard(
            radius: 999,
            padding: EdgeInsets.zero,
            child: IconButton(
              tooltip: 'Trip Map',
              onPressed: () => context.push('/trips/${activeTrip.id}/map'),
              icon: const Icon(LucideIcons.map, size: 19),
            ),
          ),
          const SizedBox(width: 6),
          GoaCard(
            radius: 999,
            padding: EdgeInsets.zero,
            child: IconButton(
              tooltip: 'Receipt Gallery',
              onPressed: () =>
                  context.push('/trips/${activeTrip.id}/receipts'),
              icon: const Icon(LucideIcons.image, size: 19),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              children: [
                GoaCard(
                  radius: 999,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _load(),
                    decoration: InputDecoration(
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: 'Search bills, merchants, or locations...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchCtrl.clear();
                                _load();
                              },
                            )
                          : null,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        label: const Text('All'),
                        selected: _categoryFilter == null &&
                            _methodFilter == null &&
                            !_includeTrashed,
                        onSelected: (_) {
                          setState(() {
                            _categoryFilter = null;
                            _methodFilter = null;
                            _includeTrashed = false;
                          });
                          _load();
                        },
                      ),
                      const SizedBox(width: 6),
                      FilterChip(
                        label: const Text('Deleted'),
                        selected: _includeTrashed,
                        onSelected: (val) {
                          setState(() => _includeTrashed = val);
                          _load();
                        },
                      ),
                      for (final c in _categories) ...[
                        const SizedBox(width: 6),
                        FilterChip(
                          label: Text(c.name),
                          selected: _categoryFilter == c.id,
                          onSelected: (sel) {
                            setState(
                                () => _categoryFilter = sel ? c.id : null);
                            _load();
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (queueState.pendingCount > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: GoaCard(
                color: p.warningSoft,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                onTap: () => context.push('/pending-sync'),
                child: Row(
                  children: [
                    Icon(LucideIcons.cloudUpload, color: p.warning, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${queueState.pendingCount} offline items waiting to sync',
                        style: TextStyle(
                          color: p.warning,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Text(
                      'View',
                      style: TextStyle(
                        color: p.warning,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: _loading && filtered.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : _error != null && filtered.isEmpty
                    ? GoaErrorState(message: _error!, onRetry: _load)
                    : filtered.isEmpty
                        ? GoaEmptyState(
                            icon: LucideIcons.receiptText,
                            title: 'No bills match',
                            subtitle:
                                'Add a shared bill or clear your search/category filters.',
                            actionLabel: activeTrip.isReadOnly
                                ? null
                                : 'Add Expense',
                            onAction: activeTrip.isReadOnly
                                ? null
                                : () => context.push(
                                      '/expense/new?tripId=${activeTrip.id}',
                                    ),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.builder(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 4, 16, 118),
                              itemCount: grouped.length,
                              itemBuilder: (context, idx) {
                                final entry = grouped.entries.elementAt(idx);
                                final dayTotal = entry.value.fold<int>(
                                  0,
                                  (s, e) => s + e.amountBaseMinor,
                                );
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          6,
                                          6,
                                          6,
                                          8,
                                        ),
                                        child: Row(
                                          children: [
                                            Text(
                                              formatDisplayDate(entry.key)
                                                      .isNotEmpty
                                                  ? formatDisplayDate(entry.key)
                                                  : entry.key,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall,
                                            ),
                                            const Spacer(),
                                            Text(
                                              formatMinor(
                                                dayTotal,
                                                currency: activeTrip.currency,
                                              ),
                                              style: TextStyle(
                                                color: p.primary,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      // One unified Frosted Glass Slab per Day instead of separate boxes!
                                      GoaCard(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 4,
                                        ),
                                        radius: 24,
                                        child: Column(
                                          children: [
                                            for (var i = 0;
                                                i < entry.value.length;
                                                i++) ...[
                                              if (i > 0)
                                                Divider(
                                                  height: 1,
                                                  indent: 66,
                                                  color: Colors.white.withValues(
                                                    alpha:
                                                        p.isDark ? 0.08 : 0.45,
                                                  ),
                                                ),
                                              _DayLedgerRow(
                                                expense: entry.value[i],
                                                onTap: () => context.push(
                                                  '/trips/${activeTrip.id}/expenses/${entry.value[i].id}',
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

class _DayLedgerRow extends StatelessWidget {
  const _DayLedgerRow({
    required this.expense,
    required this.onTap,
  });

  final ExpenseModel expense;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    final catColor =
        parseHexColor(expense.category?.color, fallback: p.primary);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: catColor.withValues(alpha: 0.18),
              ),
              child: Icon(
                categoryIconData(expense.category?.icon),
                color: catColor,
                size: 18,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          expense.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium!
                              .copyWith(
                                decoration: expense.deletedAt != null
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                        ),
                      ),
                      if (expense.receipts.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Icon(LucideIcons.paperclip, size: 13, color: p.primary),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (expense.payersSummary != null) expense.payersSummary!,
                      titleCase(expense.splitMethod),
                      if (expense.locationName != null) expense.locationName!,
                    ].where((s) => s.isNotEmpty).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatMinor(
                    expense.amountMinor,
                    currency: expense.currency,
                  ),
                  style: TextStyle(
                    color: p.text,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                if (expense.deletedAt != null)
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: GoaBadge(
                      label: 'Deleted',
                      tone: GoaBadgeTone.danger,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
