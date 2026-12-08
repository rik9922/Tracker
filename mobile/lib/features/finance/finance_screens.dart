import 'dart:io';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:photo_view/photo_view.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/config.dart';
import '../../core/theme/goa_theme.dart';
import '../../core/utils/date_format.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/media_helper.dart';
import '../../core/utils/money.dart';
import '../../data/api/api_client.dart';
import '../../data/models/models.dart';
import '../../state/app_state.dart';
import '../../widgets/goa_widgets.dart';

// ==================== BUDGETS ====================
class BudgetsScreen extends ConsumerStatefulWidget {
  const BudgetsScreen({super.key, required this.tripId});
  final int tripId;

  @override
  ConsumerState<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends ConsumerState<BudgetsScreen> {
  List<BudgetModel> _budgets = const [];
  List<CategoryModel> _categories = const [];
  int _totalSpentMinor = 0;
  int _overallLimitMinor = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    try {
      final api = ref.read(apiProvider);
      final res = await Future.wait([
        api.budgetsSummary(widget.tripId),
        api.listCategories(widget.tripId),
      ]);
      final sum = res[0] as Map<String, dynamic>;
      final rawList = asList(sum['budgets'] ?? sum['category_budgets']);
      if (mounted) {
        setState(() {
          _budgets = rawList.map((e) => BudgetModel.fromJson(asMap(e))).toList();
          _totalSpentMinor = asInt(sum['total_spent_minor']);
          _overallLimitMinor =
              asInt(sum['overall_limit_minor'] ?? sum['limit_minor']);
          _categories = res[1] as List<CategoryModel>;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addBudget(String currency) async {
    int? catId;
    final limitCtrl = TextEditingController();
    var threshold = 80;
    final ok = await showGoaSheet<bool>(
      context: context,
      title: 'Set Budget Limit',
      child: StatefulBuilder(
        builder: (ctx, setS) => Column(
          children: [
            DropdownButtonFormField<int?>(
              initialValue: catId,
              decoration: const InputDecoration(labelText: 'Scope'),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('Overall Trip Budget'),
                ),
                ..._categories.map(
                  (c) => DropdownMenuItem<int?>(
                    value: c.id,
                    child: Text(c.name),
                  ),
                ),
              ],
              onChanged: (v) => setS(() => catId = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: limitCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Limit ($currency)',
                prefixText: '${currencySymbol(currency)} ',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('Alert threshold:'),
                Expanded(
                  child: Slider(
                    min: 50,
                    max: 100,
                    divisions: 10,
                    value: threshold.toDouble(),
                    label: '$threshold%',
                    onChanged: (v) => setS(() => threshold = v.round()),
                  ),
                ),
                Text('$threshold%'),
              ],
            ),
            const SizedBox(height: 12),
            GoaButton(
              label: 'Save Budget',
              expanded: true,
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      final minor = parseAmountToMinor(limitCtrl.text, currency: currency);
      if (minor == null || minor <= 0) return;
      await ref.read(apiProvider).saveBudget(
            widget.tripId,
            categoryId: catId,
            limitMinor: minor,
            alertThresholdPct: threshold,
          );
      bumpDataVersion(ref);
      _load();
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
    final curr = trip?.currency ?? 'INR';

    return Scaffold(
      appBar: AppBar(title: const Text('Budgets & Limits')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addBudget(curr),
        icon: const Icon(Icons.add),
        label: const Text('Set Limit'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                children: [
                  if (_overallLimitMinor > 0) ...[
                    GoaCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Overall Trip Budget',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          GoaProgressBar(
                            value: _totalSpentMinor / _overallLimitMinor,
                            color: _totalSpentMinor > _overallLimitMinor
                                ? p.danger
                                : p.primary,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${formatMinor(_totalSpentMinor, currency: curr)} spent of ${formatMinor(_overallLimitMinor, currency: curr)}',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (_budgets.isEmpty && _overallLimitMinor == 0)
                    GoaEmptyState(
                      icon: LucideIcons.pieChart,
                      title: 'No budgets configured',
                      subtitle:
                          'Set an overall trip budget or per-category caps for alerts.',
                      actionLabel: 'Set first budget',
                      onAction: () => _addBudget(curr),
                    )
                  else
                    for (final b in _budgets)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: GoaCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      b.category?.name ?? 'Overall Trip Budget',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                  ),
                                  IconButton(
                                    icon: Icon(LucideIcons.trash2,
                                        color: p.danger, size: 18),
                                    onPressed: () async {
                                      await ref
                                          .read(apiProvider)
                                          .deleteBudget(widget.tripId, b.id);
                                      _load();
                                    },
                                  ),
                                ],
                              ),
                              GoaProgressBar(
                                value: b.ratio,
                                color: b.ratio >= 1
                                    ? p.danger
                                    : b.ratio >= (b.alertThresholdPct / 100)
                                        ? p.warning
                                        : p.primary,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${formatMinor(b.spentMinor, currency: curr)} / ${formatMinor(b.limitMinor, currency: curr)} (${(b.ratio * 100).round()}%)',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                ],
              ),
            ),
    );
  }
}

// ==================== PERSONAL EXPENSES ====================
class PersonalExpensesScreen extends ConsumerStatefulWidget {
  const PersonalExpensesScreen({super.key, required this.tripId});
  final int tripId;

  @override
  ConsumerState<PersonalExpensesScreen> createState() =>
      _PersonalExpensesScreenState();
}

class _PersonalExpensesScreenState
    extends ConsumerState<PersonalExpensesScreen> {
  List<PersonalExpenseModel> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    try {
      final list =
          await ref.read(apiProvider).listPersonalExpenses(widget.tripId);
      if (mounted) setState(() => _items = list);
    } finally {
      if (mounted) setState(() => _loading = false);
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
    final curr = trip?.currency ?? 'INR';
    final total = _items.fold<int>(0, (s, e) => s + e.amountMinor);

    return Scaffold(
      appBar: AppBar(title: const Text('Personal Expenses')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push('/trips/${widget.tripId}/personal/new');
          _load();
        },
        icon: const Icon(Icons.add),
        label: const Text('Add Personal'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: p.heroGradient,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Private Spend (Only You)',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          formatMinor(total, currency: curr),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (_items.isEmpty)
                    const GoaEmptyState(
                      icon: LucideIcons.userCheck,
                      title: 'No private expenses',
                      subtitle:
                          'Log personal souvenirs or snacks here, and optionally share any item with the group later.',
                    )
                  else
                    for (final item in _items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: GoaCard(
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.title,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    Text(
                                      '${formatDisplayDate(item.expenseDate)} · ${titleCase(item.paymentMethod)}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    formatMinor(item.amountMinor,
                                        currency: item.currency),
                                    style: TextStyle(
                                      color: p.text,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () async {
                                      try {
                                        await ref
                                            .read(apiProvider)
                                            .sharePersonalExpense(
                                          widget.tripId,
                                          item.id,
                                          {'split_method': 'equal'},
                                        );
                                        bumpDataVersion(ref);
                                        if (context.mounted) {
                                          showGoaToast(
                                            context,
                                            'Converted to group bill!',
                                            isSuccess: true,
                                          );
                                        }
                                        _load();
                                      } catch (e) {
                                        if (context.mounted) {
                                          showGoaToast(
                                            context,
                                            friendlyError(e),
                                            isError: true,
                                          );
                                        }
                                      }
                                    },
                                    child: const Text('Split w/ group'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                ],
              ),
            ),
    );
  }
}

class PersonalExpenseFormScreen extends ConsumerStatefulWidget {
  const PersonalExpenseFormScreen({super.key, required this.tripId});
  final int tripId;

  @override
  ConsumerState<PersonalExpenseFormScreen> createState() =>
      _PersonalExpenseFormScreenState();
}

class _PersonalExpenseFormScreenState
    extends ConsumerState<PersonalExpenseFormScreen> {
  final _titleCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String _method = 'upi';
  bool _saving = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref
        .watch(tripsProvider)
        .trips
        .where((t) => t.id == widget.tripId)
        .firstOrNull;
    final curr = trip?.currency ?? 'INR';
    return Scaffold(
      appBar: AppBar(title: const Text('New Personal Expense')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GoaCard(
            child: Column(
              children: [
                TextField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Amount ($curr)',
                    prefixText: '${currencySymbol(curr)} ',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _method,
                  decoration:
                      const InputDecoration(labelText: 'Payment Method'),
                  items: const [
                    DropdownMenuItem(value: 'upi', child: Text('UPI')),
                    DropdownMenuItem(value: 'cash', child: Text('Cash')),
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
                  controller: _notesCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Notes (optional)'),
                ),
                const SizedBox(height: 16),
                GoaButton(
                  label: 'Save Personal Expense',
                  loading: _saving,
                  expanded: true,
                  onPressed: () async {
                    final minor =
                        parseAmountToMinor(_amountCtrl.text, currency: curr);
                    if (_titleCtrl.text.trim().isEmpty ||
                        minor == null ||
                        minor <= 0) {
                      showGoaToast(context, 'Enter valid title and amount',
                          isError: true);
                      return;
                    }
                    setState(() => _saving = true);
                    try {
                      await ref
                          .read(apiProvider)
                          .createPersonalExpense(widget.tripId, {
                        'title': _titleCtrl.text.trim(),
                        'amount_minor': minor,
                        'currency': curr,
                        'expense_date': todayIso(),
                        'payment_method': _method,
                        if (_notesCtrl.text.trim().isNotEmpty)
                          'notes': _notesCtrl.text.trim(),
                      });
                      if (context.mounted) context.pop();
                    } catch (e) {
                      if (context.mounted) {
                        showGoaToast(context, friendlyError(e), isError: true);
                      }
                    } finally {
                      if (mounted) setState(() => _saving = false);
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ==================== SHARED FUND ====================
class FundScreen extends ConsumerStatefulWidget {
  const FundScreen({super.key, required this.tripId});
  final int tripId;

  @override
  ConsumerState<FundScreen> createState() => _FundScreenState();
}

class _FundScreenState extends ConsumerState<FundScreen> {
  FundSummaryModel? _summary;
  List<FundTransactionModel> _txs = const [];
  List<TripMemberModel> _members = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    try {
      final api = ref.read(apiProvider);
      final res = await Future.wait([
        api.fundSummary(widget.tripId),
        api.listFundTransactions(widget.tripId),
        api.listMembers(widget.tripId),
      ]);
      if (mounted) {
        setState(() {
          _summary = res[0] as FundSummaryModel;
          _txs = res[1] as List<FundTransactionModel>;
          _members = res[2] as List<TripMemberModel>;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addTx(String kind) async {
    final curr = _summary?.currency ?? 'INR';
    int? memberId = _members.firstOrNull?.id;
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final ok = await showGoaSheet<bool>(
      context: context,
      title: kind == 'contribution' ? 'Add to Pool' : 'Withdraw from Pool',
      child: StatefulBuilder(
        builder: (ctx, setS) => Column(
          children: [
            DropdownButtonFormField<int>(
              initialValue: memberId,
              decoration: const InputDecoration(labelText: 'Member'),
              items: _members
                  .map((m) => DropdownMenuItem(
                        value: m.id,
                        child: Text(m.displayName),
                      ))
                  .toList(),
              onChanged: (v) => setS(() => memberId = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Amount ($curr)',
                prefixText: '${currencySymbol(curr)} ',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: notesCtrl,
              decoration: const InputDecoration(labelText: 'Notes'),
            ),
            const SizedBox(height: 16),
            GoaButton(
              label: kind == 'contribution' ? 'Contribute' : 'Withdraw',
              expanded: true,
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
      ),
    );
    if (ok == true && memberId != null) {
      final minor = parseAmountToMinor(amountCtrl.text, currency: curr);
      if (minor == null || minor <= 0) return;
      final payload = {
        'trip_member_id': memberId,
        'amount_minor': minor,
        'transaction_date': todayIso(),
        if (notesCtrl.text.trim().isNotEmpty) 'notes': notesCtrl.text.trim(),
      };
      if (kind == 'contribution') {
        await ref.read(apiProvider).addFundContribution(widget.tripId, payload);
      } else {
        await ref.read(apiProvider).addFundWithdrawal(widget.tripId, payload);
      }
      bumpDataVersion(ref);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    final sum = _summary;
    final curr = sum?.currency ?? 'INR';
    return Scaffold(
      appBar: AppBar(title: const Text('Shared Trip Fund')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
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
                        Text(
                          'Current Pool Balance',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          formatMinor(sum?.balanceMinor ?? 0, currency: curr),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Pooled: ${formatMinor(sum?.totalContributedMinor ?? 0, currency: curr)} · Spent: ${formatMinor(sum?.totalSpentMinor ?? 0, currency: curr)}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: GoaButton(
                                label: '+ Contribute',
                                compact: true,
                                style: GoaButtonStyle.secondary,
                                onPressed: () => _addTx('contribution'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: GoaButton(
                                label: 'Withdraw',
                                compact: true,
                                style: GoaButtonStyle.subtle,
                                onPressed: () => _addTx('withdrawal'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const GoaSectionHeader(title: 'Pool Ledger'),
                  const SizedBox(height: 8),
                  if (_txs.isEmpty)
                    const GoaCard(child: Text('No pool transactions yet.'))
                  else
                    for (final tx in _txs)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: GoaCard(
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${titleCase(tx.type)} · ${tx.memberName ?? 'Pool'}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    Text(
                                      tx.notes ??
                                          formatDisplayDate(tx.transactionDate ??
                                              tx.createdAt),
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                formatMinor(tx.amountMinor, currency: curr),
                                style: TextStyle(
                                  color: tx.type == 'contribution'
                                      ? p.success
                                      : p.danger,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                ],
              ),
            ),
    );
  }
}

// ==================== DEPOSITS ====================
class DepositsScreen extends ConsumerStatefulWidget {
  const DepositsScreen({super.key, required this.tripId});
  final int tripId;

  @override
  ConsumerState<DepositsScreen> createState() => _DepositsScreenState();
}

class _DepositsScreenState extends ConsumerState<DepositsScreen> {
  List<DepositModel> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    try {
      final list = await ref.read(apiProvider).listDeposits(widget.tripId);
      if (mounted) setState(() => _items = list);
    } finally {
      if (mounted) setState(() => _loading = false);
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
    final curr = trip?.currency ?? 'INR';

    return Scaffold(
      appBar: AppBar(title: const Text('Security Deposits')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final titleCtrl = TextEditingController();
          final amountCtrl = TextEditingController();
          final holderCtrl = TextEditingController();
          final ok = await showGoaSheet<bool>(
            context: context,
            title: 'Record Security Deposit',
            child: Column(
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Deposit for (e.g. Villa keys / Activa)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Amount ($curr)',
                    prefixText: '${currencySymbol(curr)} ',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: holderCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Held by (Vendor / Host)',
                  ),
                ),
                const SizedBox(height: 16),
                GoaButton(
                  label: 'Save Deposit',
                  expanded: true,
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              ],
            ),
          );
          if (ok == true && titleCtrl.text.trim().isNotEmpty) {
            final minor =
                parseAmountToMinor(amountCtrl.text, currency: curr) ?? 0;
            if (minor > 0) {
              await ref.read(apiProvider).createDeposit(widget.tripId, {
                'title': titleCtrl.text.trim(),
                'amount_minor': minor,
                'currency': curr,
                if (holderCtrl.text.trim().isNotEmpty)
                  'held_by_name': holderCtrl.text.trim(),
                'paid_at': todayIso(),
              });
              _load();
            }
          }
        },
        icon: const Icon(Icons.add),
        label: const Text('Add Deposit'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? const GoaEmptyState(
                  icon: LucideIcons.landmark,
                  title: 'No security deposits tracked',
                  subtitle:
                      'Track refundable villa, scooter, or gear deposits until checkout.',
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                  itemCount: _items.length,
                  itemBuilder: (_, i) {
                    final d = _items[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: GoaCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    d.title,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                ),
                                Text(
                                  formatMinor(d.amountMinor,
                                      currency: d.currency),
                                  style: TextStyle(
                                    color: p.primary,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                GoaBadge(
                                  label: titleCase(d.status),
                                  tone: d.status == 'returned'
                                      ? GoaBadgeTone.success
                                      : d.status == 'forfeited'
                                          ? GoaBadgeTone.danger
                                          : GoaBadgeTone.warning,
                                ),
                                if (d.heldByName != null) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    'Held by ${d.heldByName}',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ],
                            ),
                            if (d.status == 'held') ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  GoaButton(
                                    label: 'Mark Returned',
                                    compact: true,
                                    onPressed: () async {
                                      await ref
                                          .read(apiProvider)
                                          .returnDeposit(widget.tripId, d.id);
                                      _load();
                                    },
                                  ),
                                  const SizedBox(width: 8),
                                  GoaButton(
                                    label: 'Forfeit',
                                    compact: true,
                                    style: GoaButtonStyle.outline,
                                    onPressed: () async {
                                      await ref
                                          .read(apiProvider)
                                          .forfeitDeposit(widget.tripId, d.id);
                                      _load();
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}

// ==================== REPORTS (WITH FL_CHART + CSV/PDF EXPORT) ====================
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key, required this.tripId});
  final int tripId;

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  Map<String, dynamic>? _summary;
  List<Map<String, dynamic>> _daily = const [];
  List<Map<String, dynamic>> _members = const [];
  bool _loading = true;
  String? _exporting;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    try {
      final api = ref.read(apiProvider);
      final res = await Future.wait([
        api.reportSummary(widget.tripId),
        api.reportDaily(widget.tripId),
        api.reportMembers(widget.tripId),
      ]);
      if (mounted) {
        setState(() {
          _summary = res[0] as Map<String, dynamic>;
          _daily = res[1] as List<Map<String, dynamic>>;
          _members = res[2] as List<Map<String, dynamic>>;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _export(String format) async {
    setState(() => _exporting = format);
    try {
      final api = ref.read(apiProvider);
      final bytes = format == 'csv'
          ? await api.downloadReportCsv(widget.tripId)
          : await api.downloadReportPdf(widget.tripId);
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/goasplit-trip-${widget.tripId}-report.$format';
      await File(path).writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(path)],
          text: 'GoaSplit Trip Report ($format)',
        ),
      );
    } catch (e) {
      if (mounted) showGoaToast(context, friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _exporting = null);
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
    final curr = asString(_summary?['currency'], trip?.currency ?? 'INR');
    final cats = asList(_summary?['by_category'])
        .map((e) => asMap(e))
        .where((c) => asInt(c['total_minor']) > 0)
        .toList();
    final total = asInt(_summary?['total_spent_minor']);

    return Scaffold(
      appBar: AppBar(title: const Text('Trip Reports & Analytics')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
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
                        Text(
                          'Total Verified Spend',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          formatMinor(total, currency: curr),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: GoaButton(
                                label: 'Export CSV',
                                compact: true,
                                style: GoaButtonStyle.subtle,
                                loading: _exporting == 'csv',
                                icon: LucideIcons.fileSpreadsheet,
                                onPressed: () => _export('csv'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: GoaButton(
                                label: 'Export PDF',
                                compact: true,
                                style: GoaButtonStyle.secondary,
                                loading: _exporting == 'pdf',
                                icon: LucideIcons.fileText,
                                onPressed: () => _export('pdf'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  if (cats.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    const GoaSectionHeader(title: 'Category Breakdown'),
                    const SizedBox(height: 10),
                    GoaCard(
                      child: Column(
                        children: [
                          SizedBox(
                            height: 190,
                            child: PieChart(
                              PieChartData(
                                centerSpaceRadius: 44,
                                sectionsSpace: 3,
                                sections: [
                                  for (final c in cats)
                                    PieChartSectionData(
                                      value: asInt(c['total_minor']).toDouble(),
                                      color: parseHexColor(
                                          asStringOrNull(c['color'])),
                                      radius: 42,
                                      showTitle: false,
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          for (final c in cats)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Container(
                                    width: 12,
                                    height: 12,
                                    decoration: BoxDecoration(
                                      color: parseHexColor(
                                          asStringOrNull(c['color'])),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      asString(c['category_name'], 'General'),
                                    ),
                                  ),
                                  Text(
                                    formatMinor(asInt(c['total_minor']),
                                        currency: curr),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],

                  if (_daily.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    const GoaSectionHeader(title: 'Daily Spending'),
                    const SizedBox(height: 10),
                    GoaCard(
                      child: SizedBox(
                        height: 190,
                        child: BarChart(
                          BarChartData(
                            borderData: FlBorderData(show: false),
                            gridData: const FlGridData(show: false),
                            titlesData: FlTitlesData(
                              topTitles: const AxisTitles(),
                              rightTitles: const AxisTitles(),
                              leftTitles: const AxisTitles(),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  getTitlesWidget: (val, _) {
                                    final idx = val.toInt();
                                    if (idx < 0 || idx >= _daily.length) {
                                      return const SizedBox.shrink();
                                    }
                                    return Text(
                                      formatShortDate(
                                        asStringOrNull(_daily[idx]['date']),
                                      ),
                                      style: const TextStyle(fontSize: 10),
                                    );
                                  },
                                ),
                              ),
                            ),
                            barGroups: [
                              for (var i = 0; i < _daily.length; i++)
                                BarChartGroupData(
                                  x: i,
                                  barRods: [
                                    BarChartRodData(
                                      toY: asInt(_daily[i]['total_minor']) /
                                          100.0,
                                      color: p.primary,
                                      width: 16,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],

                  if (_members.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    const GoaSectionHeader(title: 'Member Stats'),
                    const SizedBox(height: 8),
                    for (final m in _members)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: GoaCard(
                          child: Row(
                            children: [
                              GoaAvatar(
                                name: asString(m['display_name'], 'Member'),
                                size: 36,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  asString(m['display_name'], 'Member'),
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                              ),
                              Text(
                                'Paid ${formatMinor(asInt(m['paid_minor']), currency: curr)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
    );
  }
}

// ==================== RECEIPT GALLERY ====================
class ReceiptGalleryScreen extends ConsumerStatefulWidget {
  const ReceiptGalleryScreen({super.key, required this.tripId});
  final int tripId;

  @override
  ConsumerState<ReceiptGalleryScreen> createState() =>
      _ReceiptGalleryScreenState();
}

class _ReceiptGalleryScreenState extends ConsumerState<ReceiptGalleryScreen> {
  List<ReceiptModel> _items = const [];
  bool _unattachedOnly = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    try {
      final list = await ref
          .read(apiProvider)
          .listReceipts(widget.tripId, unattachedOnly: _unattachedOnly);
      if (mounted) setState(() => _items = list);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final headers = ref.read(apiClientProvider).authHeaders;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Receipt Gallery'),
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.camera),
            onPressed: () async {
              final f = await MediaHelper.capturePhoto(crop: true);
              if (f != null) {
                await ref.read(apiProvider).uploadReceipt(widget.tripId, f);
                _load();
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All Receipts'),
                  selected: !_unattachedOnly,
                  onSelected: (_) {
                    setState(() => _unattachedOnly = false);
                    _load();
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Unattached'),
                  selected: _unattachedOnly,
                  onSelected: (_) {
                    setState(() => _unattachedOnly = true);
                    _load();
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _items.isEmpty
                    ? const GoaEmptyState(
                        icon: LucideIcons.image,
                        title: 'No receipts uploaded yet',
                        subtitle:
                            'Capture bills via Camera or inside any Expense.',
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.all(16),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                        ),
                        itemCount: _items.length,
                        itemBuilder: (_, i) {
                          final r = _items[i];
                          final url = ApiClient.resolveAssetUrl(r.fileUrl) ??
                              '${AppConfig.apiOrigin}/api/v1/trips/${widget.tripId}/receipts/${r.id}/file';
                          return GestureDetector(
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => Scaffold(
                                    backgroundColor: Colors.black,
                                    appBar: AppBar(
                                      backgroundColor: Colors.black,
                                      foregroundColor: Colors.white,
                                      title: Text(
                                          r.originalFilename ?? 'Receipt'),
                                    ),
                                    body: PhotoView(
                                      imageProvider:
                                          NetworkImage(url, headers: headers),
                                    ),
                                  ),
                                ),
                              );
                            },
                            child: GoaCard(
                              padding: EdgeInsets.zero,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(18),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    if (r.isPdf)
                                      const Center(
                                        child: Icon(LucideIcons.fileText,
                                            size: 40),
                                      )
                                    else
                                      Image.network(
                                        url,
                                        headers: headers,
                                        fit: BoxFit.cover,
                                      ),
                                    Positioned(
                                      left: 0,
                                      right: 0,
                                      bottom: 0,
                                      child: Container(
                                        color: Colors.black54,
                                        padding: const EdgeInsets.all(6),
                                        child: Text(
                                          r.originalFilename ?? 'Receipt',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
