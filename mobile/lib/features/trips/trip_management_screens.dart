import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/goa_theme.dart';
import '../../core/utils/date_format.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import '../../data/api/api_client.dart';
import '../../data/models/models.dart';
import '../../state/app_state.dart';
import '../../widgets/goa_widgets.dart';

class TripPickerScreen extends ConsumerStatefulWidget {
  const TripPickerScreen({super.key});

  @override
  ConsumerState<TripPickerScreen> createState() => _TripPickerScreenState();
}

class _TripPickerScreenState extends ConsumerState<TripPickerScreen> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    final state = ref.watch(tripsProvider);
    final trips = state.trips.where((t) {
      if (_filter == 'all') return true;
      return t.effectiveStatus == _filter;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Your Trips'),
        actions: [
          IconButton(
            tooltip: 'Join via Code',
            icon: const Icon(LucideIcons.ticketPlus),
            onPressed: () => context.push('/join'),
          ),
        ],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                for (final pair in const [
                  ('all', 'All'),
                  ('active', 'Active'),
                  ('upcoming', 'Upcoming'),
                  ('completed', 'Completed'),
                  ('archived', 'Archived'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(pair.$2),
                      selected: _filter == pair.$1,
                      onSelected: (_) => setState(() => _filter = pair.$1),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(tripsProvider.notifier).refresh(),
              child: trips.isEmpty
                  ? GoaEmptyState(
                      icon: LucideIcons.palmtree,
                      title: 'No trips in this view',
                      subtitle: 'Start a new trip or join one with an invite code.',
                      actionLabel: 'Create trip',
                      onAction: () => context.push('/trips/create'),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                      itemCount: trips.length,
                      itemBuilder: (_, i) {
                        final t = trips[i];
                        final selected = t.id == state.activeTrip?.id;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: GoaCard(
                            borderColor: selected ? p.primary : null,
                            onTap: () async {
                              await ref
                                  .read(tripsProvider.notifier)
                                  .setActiveTrip(t.id);
                              if (context.mounted) context.pop();
                            },
                            child: Row(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    gradient: selected ? p.heroGradient : null,
                                    color: selected ? null : p.primarySoft,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(
                                    LucideIcons.palmtree,
                                    color: selected ? Colors.white : p.primary,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        t.name,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${t.destination ?? 'Trip'} · ${t.memberCount} members · ${t.currency}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                if (selected)
                                  Icon(
                                    Icons.check_circle,
                                    color: p.primary,
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/trips/create'),
        icon: const Icon(Icons.add),
        label: const Text('New Trip'),
      ),
    );
  }
}

class CreateTripScreen extends ConsumerStatefulWidget {
  const CreateTripScreen({super.key});

  @override
  ConsumerState<CreateTripScreen> createState() => _CreateTripScreenState();
}

class _CreateTripScreenState extends ConsumerState<CreateTripScreen> {
  final _nameCtrl = TextEditingController();
  final _destCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _startCtrl = TextEditingController(text: todayIso());
  final _endCtrl = TextEditingController(
    text: toIsoDate(DateTime.now().add(const Duration(days: 4))),
  );
  final _budgetCtrl = TextEditingController();

  String _currency = 'INR';
  String _splitMethod = 'equal';
  bool _simplify = true;
  bool _fundEnabled = true;
  int? _duplicateFromId;
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _destCtrl.dispose();
    _descCtrl.dispose();
    _startCtrl.dispose();
    _endCtrl.dispose();
    _budgetCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_nameCtrl.text.trim().isEmpty) {
      showGoaToast(context, 'Enter a trip name', isError: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final budgetMinor =
          parseAmountToMinor(_budgetCtrl.text, currency: _currency) ?? 0;
      final trip = await ref.read(apiProvider).createTrip({
        'name': _nameCtrl.text.trim(),
        if (_destCtrl.text.trim().isNotEmpty)
          'destination': _destCtrl.text.trim(),
        if (_descCtrl.text.trim().isNotEmpty)
          'description': _descCtrl.text.trim(),
        'start_date': _startCtrl.text.trim(),
        'end_date': _endCtrl.text.trim(),
        'currency': _currency,
        if (budgetMinor > 0) 'budget_minor': budgetMinor,
        'default_split_method': _splitMethod,
        'simplify_debts': _simplify,
        'is_fund_enabled': _fundEnabled,
        if (_duplicateFromId != null)
          'duplicate_from_trip_id': _duplicateFromId,
      });
      await ref.read(tripsProvider.notifier).refresh();
      await ref.read(tripsProvider.notifier).setActiveTrip(trip.id);
      if (!mounted) return;
      showGoaToast(context, 'Trip created!', isSuccess: true);
      context.go('/home');
    } catch (e) {
      if (mounted) showGoaToast(context, friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final existingTrips = ref.watch(tripsProvider).trips;
    return Scaffold(
      appBar: AppBar(title: const Text('Create Trip')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          GoaCard(
            child: Column(
              children: [
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Trip Name',
                    hintText: 'Goa Winter Retreat',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _destCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Destination (optional)',
                    hintText: 'North Goa, India',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _startCtrl,
                        readOnly: true,
                        onTap: () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate:
                                parseIsoDate(_startCtrl.text) ?? DateTime.now(),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (d != null) setState(() => _startCtrl.text = toIsoDate(d));
                        },
                        decoration:
                            const InputDecoration(labelText: 'Start Date'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _endCtrl,
                        readOnly: true,
                        onTap: () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate:
                                parseIsoDate(_endCtrl.text) ?? DateTime.now(),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (d != null) setState(() => _endCtrl.text = toIsoDate(d));
                        },
                        decoration:
                            const InputDecoration(labelText: 'End Date'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _currency,
                        decoration: const InputDecoration(labelText: 'Currency'),
                        items: supportedCurrencies
                            .map((c) => DropdownMenuItem(
                                  value: c.code,
                                  child: Text('${c.code} (${c.symbol})'),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _currency = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _budgetCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: 'Budget (opt)',
                          prefixText: '${currencySymbol(_currency)} ',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _splitMethod,
                  decoration:
                      const InputDecoration(labelText: 'Default Split Method'),
                  items: const [
                    DropdownMenuItem(value: 'equal', child: Text('Equal')),
                    DropdownMenuItem(value: 'exact', child: Text('Exact')),
                    DropdownMenuItem(
                        value: 'percentage', child: Text('Percentage')),
                    DropdownMenuItem(value: 'shares', child: Text('Shares')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _splitMethod = v);
                  },
                ),
                if (existingTrips.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int?>(
                    initialValue: _duplicateFromId,
                    decoration: const InputDecoration(
                      labelText: 'Copy settings/members from (optional)',
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                          value: null, child: Text('Fresh trip')),
                      ...existingTrips.map(
                        (t) => DropdownMenuItem<int?>(
                          value: t.id,
                          child: Text(t.name),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => _duplicateFromId = v),
                  ),
                ],
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Simplify Debts'),
                  subtitle: const Text('Minimize total transfers in Balances'),
                  value: _simplify,
                  onChanged: (v) => setState(() => _simplify = v),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enable Shared Trip Fund'),
                  subtitle: const Text('Pool group cash before expenses'),
                  value: _fundEnabled,
                  onChanged: (v) => setState(() => _fundEnabled = v),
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
            label: 'Create Trip',
            loading: _saving,
            expanded: true,
            onPressed: _submit,
          ),
        ),
      ),
    );
  }
}

class EditTripScreen extends ConsumerStatefulWidget {
  const EditTripScreen({super.key, required this.tripId});
  final int tripId;

  @override
  ConsumerState<EditTripScreen> createState() => _EditTripScreenState();
}

class _EditTripScreenState extends ConsumerState<EditTripScreen> {
  final _nameCtrl = TextEditingController();
  final _destCtrl = TextEditingController();
  final _budgetCtrl = TextEditingController();
  bool _simplify = true;
  bool _fundEnabled = false;
  TripModel? _trip;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      try {
        final trip = await ref.read(apiProvider).getTrip(widget.tripId);
        if (mounted) {
          setState(() {
            _trip = trip;
            _nameCtrl.text = trip.name;
            _destCtrl.text = trip.destination ?? '';
            _budgetCtrl.text = trip.budgetMinor > 0
                ? minorToDecimal(trip.budgetMinor, currency: trip.currency)
                : '';
            _simplify = trip.simplifyDebts;
            _fundEnabled = trip.isFundEnabled;
          });
        }
      } finally {
        if (mounted) setState(() => _loading = false);
      }
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _destCtrl.dispose();
    _budgetCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trip = _trip;
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Trip')),
      body: _loading || trip == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                GoaCard(
                  child: Column(
                    children: [
                      TextField(
                        controller: _nameCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Trip Name'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _destCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Destination'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _budgetCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: 'Trip Budget (${trip.currency})',
                        ),
                      ),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Simplify Debts'),
                        value: _simplify,
                        onChanged: (v) => setState(() => _simplify = v),
                      ),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Enable Shared Fund'),
                        value: _fundEnabled,
                        onChanged: (v) => setState(() => _fundEnabled = v),
                      ),
                      const SizedBox(height: 12),
                      GoaButton(
                        label: 'Save Changes',
                        loading: _saving,
                        expanded: true,
                        onPressed: () async {
                          setState(() => _saving = true);
                          try {
                            final b = parseAmountToMinor(
                                  _budgetCtrl.text,
                                  currency: trip.currency,
                                ) ??
                                0;
                            await ref.read(apiProvider).updateTrip(trip.id, {
                              'name': _nameCtrl.text.trim(),
                              'destination': _destCtrl.text.trim(),
                              'budget_minor': b,
                              'simplify_debts': _simplify,
                              'is_fund_enabled': _fundEnabled,
                            });
                            await ref.read(tripsProvider.notifier).refresh();
                            bumpDataVersion(ref);
                            if (context.mounted) {
                              showGoaToast(context, 'Trip updated',
                                  isSuccess: true);
                              context.pop();
                            }
                          } catch (e) {
                            if (context.mounted) {
                              showGoaToast(context, friendlyError(e),
                                  isError: true);
                            }
                          } finally {
                            if (mounted) setState(() => _saving = false);
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                GoaCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!trip.isReadOnly)
                        GoaButton(
                          label: 'End Trip (Close & Auto-Split)',
                          style: GoaButtonStyle.secondary,
                          icon: LucideIcons.lock,
                          onPressed: () async {
                            await ref
                                .read(apiProvider)
                                .closeTripWithAutoSplit(trip.id);
                            await ref.read(tripsProvider.notifier).refresh();
                            bumpDataVersion(ref);
                            if (context.mounted) {
                              showGoaToast(context, 'Trip closed',
                                  isSuccess: true);
                              context.pushReplacement('/trips/${trip.id}/share');
                            }
                          },
                        )
                      else
                        GoaButton(
                          label: 'Reopen Trip',
                          icon: LucideIcons.lockOpen,
                          onPressed: () async {
                            await ref.read(apiProvider).reopenTrip(trip.id);
                            await ref.read(tripsProvider.notifier).refresh();
                            bumpDataVersion(ref);
                            if (context.mounted) context.pop();
                          },
                        ),
                      const SizedBox(height: 10),
                      GoaButton(
                        label: 'Archive Trip',
                        style: GoaButtonStyle.outline,
                        onPressed: () async {
                          await ref.read(apiProvider).archiveTrip(trip.id);
                          await ref.read(tripsProvider.notifier).refresh();
                          if (context.mounted) context.go('/home');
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

class TripSettingsScreen extends ConsumerWidget {
  const TripSettingsScreen({super.key, required this.tripId});
  final int tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref
        .watch(tripsProvider)
        .trips
        .where((t) => t.id == tripId)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Trip Hub')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (trip != null) ...[
            GoaCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(trip.name,
                      style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 4),
                  Text(
                    '${trip.destination ?? 'No destination'} · ${formatDateRange(trip.startDate, trip.endDate)}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          for (final item in [
            (
              LucideIcons.pencil,
              'Edit Trip & Lifecycle',
              'Budget, currency, close/reopen/archive',
              '/trips/$tripId/edit'
            ),
            (
              LucideIcons.usersRound,
              'Trip Members & Invites',
              'Add guests, invite QR, WhatsApp share, roles',
              '/trips/$tripId/members'
            ),
            (
              LucideIcons.tag,
              'Expense Categories',
              'Manage Food, Drinks, Stay, Travel tags',
              '/trips/$tripId/categories'
            ),
            (
              LucideIcons.pieChart,
              'Budgets & Limits',
              'Overall & per-category spend alerts',
              '/trips/$tripId/budgets'
            ),
            (
              LucideIcons.activity,
              'Activity Audit Log',
              'Timeline of edits, deletes, settlements',
              '/trips/$tripId/activity'
            ),
            (
              LucideIcons.repeat,
              'Templates & Recurring Bills',
              'Quick reusable expense presets & split groups',
              '/trips/$tripId/automation'
            ),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GoaCard(
                onTap: () => context.push(item.$4),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(item.$1, color: context.goa.primary),
                  title: Text(item.$2,
                      style: Theme.of(context).textTheme.titleMedium),
                  subtitle: Text(item.$3),
                  trailing: const Icon(Icons.chevron_right),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key, required this.tripId});
  final int tripId;

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  List<CategoryModel> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    try {
      final list = await ref.read(apiProvider).listCategories(widget.tripId);
      if (mounted) setState(() => _items = list);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add() async {
    final nameCtrl = TextEditingController();
    var icon = 'utensils';
    var color = '#0F766E';
    final ok = await showGoaSheet<bool>(
      context: context,
      title: 'New Category',
      child: StatefulBuilder(
        builder: (ctx, setS) => Column(
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Category name'),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final pair in const [
                  ('utensils', 'Food'),
                  ('martini', 'Drinks'),
                  ('car', 'Transport'),
                  ('bed-double', 'Stay'),
                  ('shopping-bag', 'Shopping'),
                  ('ticket', 'Activities'),
                ])
                  ChoiceChip(
                    label: Text(pair.$2),
                    selected: icon == pair.$1,
                    onSelected: (_) => setS(() => icon = pair.$1),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final hex in const [
                  '#0F766E',
                  '#F97316',
                  '#1D4ED8',
                  '#9333EA',
                  '#15803D',
                  '#DB2777',
                ])
                  GestureDetector(
                    onTap: () => setS(() => color = hex),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: parseHexColor(hex),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: color == hex ? Colors.black : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            GoaButton(
              label: 'Create Category',
              expanded: true,
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      await ref.read(apiProvider).createCategory(
            widget.tripId,
            name: nameCtrl.text,
            icon: icon,
            color: color,
          );
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      floatingActionButton: FloatingActionButton(
        onPressed: _add,
        child: const Icon(Icons.add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _items.length,
              itemBuilder: (_, i) {
                final c = _items[i];
                final col = parseHexColor(c.color);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GoaCard(
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: col.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(categoryIconData(c.icon), color: col),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            c.name,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        if (!c.isDefault)
                          IconButton(
                            icon: Icon(LucideIcons.trash2,
                                color: context.goa.danger, size: 18),
                            onPressed: () async {
                              await ref
                                  .read(apiProvider)
                                  .deleteCategory(widget.tripId, c.id);
                              _load();
                            },
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class TripMembersScreen extends ConsumerStatefulWidget {
  const TripMembersScreen({super.key, required this.tripId});
  final int tripId;

  @override
  ConsumerState<TripMembersScreen> createState() => _TripMembersScreenState();
}

class _TripMembersScreenState extends ConsumerState<TripMembersScreen> {
  List<TripMemberModel> _members = const [];
  List<InvitationModel> _invites = const [];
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
        api.listMembers(widget.tripId),
        api
            .listInvitations(widget.tripId)
            .catchError((_) => const <InvitationModel>[]),
      ]);
      if (mounted) {
        setState(() {
          _members = res[0] as List<TripMemberModel>;
          _invites = res[1] as List<InvitationModel>;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addGuest() async {
    final nameCtrl = TextEditingController();
    final upiCtrl = TextEditingController();
    final ok = await showGoaSheet<bool>(
      context: context,
      title: 'Add Guest Member',
      child: Column(
        children: [
          TextField(
            controller: nameCtrl,
            decoration: const InputDecoration(labelText: 'Guest Name'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: upiCtrl,
            decoration: const InputDecoration(
              labelText: 'UPI ID (optional)',
              hintText: 'guest@upi',
            ),
          ),
          const SizedBox(height: 16),
          GoaButton(
            label: 'Add Member',
            expanded: true,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      await ref.read(apiProvider).addGuestMember(
            widget.tripId,
            nickname: nameCtrl.text,
            upiId: upiCtrl.text,
          );
      bumpDataVersion(ref);
      _load();
    }
  }

  Future<void> _createInvite() async {
    final inv = await ref.read(apiProvider).createInvitation(widget.tripId);
    await _load();
    if (!mounted) return;
    final deepLink = 'goasplit://join?token=${inv.token}';
    await showGoaSheet<void>(
      context: context,
      title: 'Invite Link Ready',
      child: Column(
        children: [
          QrImageView(
            data: deepLink,
            size: 200,
            backgroundColor: Colors.white,
          ),
          const SizedBox(height: 10),
          SelectableText(
            inv.token,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: GoaButton(
                  label: 'Copy Token',
                  style: GoaButtonStyle.outline,
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: inv.token));
                    showGoaToast(context, 'Invite token copied');
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GoaButton(
                  label: 'Share Invite',
                  icon: LucideIcons.share2,
                  onPressed: () {
                    SharePlus.instance.share(
                      ShareParams(
                        text:
                            'Join my trip on GoaSplit!\nInvite code: ${inv.token}\nLink: $deepLink',
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Trip Members'),
        actions: [
          IconButton(
            tooltip: 'Create Invite Link',
            icon: const Icon(LucideIcons.qrCode),
            onPressed: _createInvite,
          ),
          IconButton(
            tooltip: 'Add Guest',
            icon: const Icon(LucideIcons.userPlus),
            onPressed: _addGuest,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  GoaSectionHeader(
                    title: 'Members (${_members.length})',
                    actionLabel: '+ Guest',
                    onAction: _addGuest,
                  ),
                  const SizedBox(height: 8),
                  for (final m in _members)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: GoaCard(
                        onTap: () => context.push(
                          '/trips/${widget.tripId}/members/${m.id}',
                        ),
                        child: Row(
                          children: [
                            GoaAvatar(name: m.displayName, size: 40),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.displayName,
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                  Text(
                                    [
                                      titleCase(m.role),
                                      if (m.isPlaceholder) 'Guest',
                                      if (m.upiId != null) m.upiId!,
                                    ].join(' · '),
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            if (!m.isActive)
                              const GoaBadge(
                                label: 'Inactive',
                                tone: GoaBadgeTone.warning,
                              ),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                      ),
                    ),
                  if (_invites.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const GoaSectionHeader(title: 'Pending Invites'),
                    const SizedBox(height: 8),
                    for (final inv in _invites)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: GoaCard(
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  inv.email ?? 'Open code: ${inv.token}',
                                ),
                              ),
                              IconButton(
                                icon: Icon(LucideIcons.trash2,
                                    color: p.danger, size: 18),
                                onPressed: () async {
                                  await ref
                                      .read(apiProvider)
                                      .revokeInvitation(widget.tripId, inv.id);
                                  _load();
                                },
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

class MemberDetailsScreen extends ConsumerStatefulWidget {
  const MemberDetailsScreen({
    super.key,
    required this.tripId,
    required this.memberId,
  });

  final int tripId;
  final int memberId;

  @override
  ConsumerState<MemberDetailsScreen> createState() =>
      _MemberDetailsScreenState();
}

class _MemberDetailsScreenState extends ConsumerState<MemberDetailsScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      try {
        final d = await ref
            .read(apiProvider)
            .memberBalanceDetails(widget.tripId, widget.memberId);
        if (mounted) setState(() => _data = d);
      } finally {
        if (mounted) setState(() => _loading = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    final trip = ref
        .watch(tripsProvider)
        .trips
        .where((t) => t.id == widget.tripId)
        .firstOrNull;
    final currency = trip?.currency ?? 'INR';
    final d = _data;
    final bal = d != null ? asMap(d['balance']) : <String, dynamic>{};
    final member = d != null ? asMap(d['member']) : <String, dynamic>{};
    final net = asInt(bal['net_minor']);

    return Scaffold(
      appBar: AppBar(title: const Text('Member Summary')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : d == null
              ? const Center(child: Text('Could not load member details'))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    GoaCard(
                      child: Column(
                        children: [
                          GoaAvatar(
                            name: asString(member['display_name'], 'Member'),
                            size: 64,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            asString(member['display_name'], 'Member'),
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          if (asStringOrNull(member['upi_id']) != null)
                            Text(asString(member['upi_id'])),
                          const SizedBox(height: 14),
                          Text(
                            formatMinor(net, currency: currency, showSign: true),
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: net >= 0 ? p.success : p.danger,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              Column(
                                children: [
                                  const Text('Total Paid'),
                                  Text(
                                    formatMinor(asInt(bal['paid_minor']),
                                        currency: currency),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                              Column(
                                children: [
                                  const Text('Total Share'),
                                  Text(
                                    formatMinor(asInt(bal['owed_minor']),
                                        currency: currency),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }
}

class JoinTripScreen extends ConsumerStatefulWidget {
  const JoinTripScreen({super.key, this.initialToken});
  final String? initialToken;

  @override
  ConsumerState<JoinTripScreen> createState() => _JoinTripScreenState();
}

class _JoinTripScreenState extends ConsumerState<JoinTripScreen> {
  late final _tokenCtrl =
      TextEditingController(text: widget.initialToken ?? '');
  Map<String, dynamic>? _preview;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialToken != null && widget.initialToken!.isNotEmpty) {
      Future.microtask(_lookup);
    }
  }

  @override
  void dispose() {
    _tokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    if (_tokenCtrl.text.trim().isEmpty) return;
    setState(() => _loading = true);
    try {
      final res =
          await ref.read(apiProvider).previewInvitation(_tokenCtrl.text.trim());
      if (mounted) setState(() => _preview = res);
    } catch (e) {
      if (mounted) showGoaToast(context, friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tripInfo =
        _preview != null ? asMap(_preview!['trip']) : <String, dynamic>{};
    return Scaffold(
      appBar: AppBar(title: const Text('Join a Trip')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GoaCard(
            child: Column(
              children: [
                TextField(
                  controller: _tokenCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Invite Code or Token',
                    hintText: 'Paste invite code',
                  ),
                ),
                const SizedBox(height: 12),
                GoaButton(
                  label: 'Preview Invite',
                  loading: _loading,
                  expanded: true,
                  style: GoaButtonStyle.outline,
                  onPressed: _lookup,
                ),
              ],
            ),
          ),
          if (tripInfo.isNotEmpty) ...[
            const SizedBox(height: 14),
            GoaCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    asString(tripInfo['name'], 'Trip'),
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(asString(tripInfo['destination'], 'Shared Trip')),
                  const SizedBox(height: 14),
                  GoaButton(
                    label: 'Accept & Join Trip',
                    expanded: true,
                    onPressed: () async {
                      try {
                        final trip = await ref
                            .read(apiProvider)
                            .acceptInvitation(_tokenCtrl.text.trim());
                        await ref.read(tripsProvider.notifier).refresh();
                        await ref
                            .read(tripsProvider.notifier)
                            .setActiveTrip(trip.id);
                        if (!context.mounted) return;
                        showGoaToast(context, 'Joined ${trip.name}!',
                            isSuccess: true);
                        context.go('/home');
                      } catch (e) {
                        if (context.mounted) {
                          showGoaToast(context, friendlyError(e),
                              isError: true);
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
