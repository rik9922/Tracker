import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/goa_theme.dart';
import '../../core/utils/date_format.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import '../../data/api/api_client.dart';
import '../../data/models/models.dart';
import '../../state/app_state.dart';
import '../../widgets/goa_widgets.dart';

class SettlementHistoryScreen extends ConsumerStatefulWidget {
  const SettlementHistoryScreen({super.key, required this.tripId});
  final int tripId;

  @override
  ConsumerState<SettlementHistoryScreen> createState() =>
      _SettlementHistoryScreenState();
}

class _SettlementHistoryScreenState
    extends ConsumerState<SettlementHistoryScreen> {
  List<SettlementModel> _items = const [];
  String? _statusFilter;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    setState(() {
      _loading = _items.isEmpty;
      _error = null;
    });
    try {
      final list = await ref
          .read(apiProvider)
          .listSettlements(widget.tripId, status: _statusFilter);
      if (mounted) setState(() => _items = list);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  GoaBadgeTone _tone(String status) => switch (status) {
        'confirmed' => GoaBadgeTone.success,
        'pending' => GoaBadgeTone.warning,
        'rejected' => GoaBadgeTone.danger,
        _ => GoaBadgeTone.neutral,
      };

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    return Scaffold(
      appBar: AppBar(title: const Text('Settlement History')),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                for (final pair in const [
                  (null, 'All'),
                  ('pending', 'Pending'),
                  ('confirmed', 'Confirmed'),
                  ('rejected', 'Rejected'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(pair.$2),
                      selected: _statusFilter == pair.$1,
                      onSelected: (_) {
                        setState(() => _statusFilter = pair.$1);
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? GoaErrorState(message: _error!, onRetry: _load)
                    : _items.isEmpty
                        ? const GoaEmptyState(
                            icon: LucideIcons.handCoins,
                            title: 'No settlements yet',
                            subtitle:
                                'Recorded transfers between trip members will appear here.',
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.builder(
                              padding: const EdgeInsets.all(16),
                              itemCount: _items.length,
                              itemBuilder: (_, i) {
                                final s = _items[i];
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: GoaCard(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '${s.fromName} → ${s.toName}',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium,
                                              ),
                                            ),
                                            Text(
                                              formatMinor(s.amountMinor,
                                                  currency: s.currency),
                                              style: TextStyle(
                                                color: p.primary,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 16,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            GoaBadge(
                                              label: titleCase(s.status),
                                              tone: _tone(s.status),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              '${titleCase(s.paymentMethod)} · ${formatDisplayDate(s.paymentDate ?? s.createdAt)}',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall,
                                            ),
                                          ],
                                        ),
                                        if (s.status == 'pending') ...[
                                          const SizedBox(height: 10),
                                          Row(
                                            children: [
                                              GoaButton(
                                                label: 'Confirm',
                                                compact: true,
                                                onPressed: () async {
                                                  await ref
                                                      .read(apiProvider)
                                                      .confirmSettlement(
                                                          widget.tripId, s.id);
                                                  bumpDataVersion(ref);
                                                  _load();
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
                                                          widget.tripId, s.id);
                                                  bumpDataVersion(ref);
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
                          ),
          ),
        ],
      ),
    );
  }
}
