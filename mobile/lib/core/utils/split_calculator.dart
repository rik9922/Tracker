class SplitMemberInput {
  const SplitMemberInput({
    required this.memberId,
    this.weight = 1,
    this.exactMinor = 0,
    this.percentageBps = 0,
    this.shares = 1,
    this.adjustmentMinor = 0,
  });

  final int memberId;
  final int weight;
  final int exactMinor;
  final int percentageBps;
  final int shares;
  final int adjustmentMinor;
}

class SplitItemInput {
  const SplitItemInput({
    required this.name,
    required this.quantity,
    required this.unitPriceMinor,
    this.discountMinor = 0,
    required this.memberIds,
  });

  final String name;
  final double quantity;
  final int unitPriceMinor;
  final int discountMinor;
  final List<int> memberIds;
}

class AdditionalChargeInput {
  const AdditionalChargeInput({
    required this.type,
    required this.amountMinor,
    this.distribution = 'proportional',
  });

  /// cgst | sgst | service_charge | tip | delivery | discount | other
  final String type;
  final int amountMinor;
  final String distribution;
}

class SplitComputationResult {
  const SplitComputationResult({
    required this.allocations,
    required this.expectedTotalMinor,
    required this.isValid,
    this.error,
  });

  final Map<int, int> allocations;
  final int expectedTotalMinor;
  final bool isValid;
  final String? error;
}

/// Deterministic largest-remainder proportional allocation.
/// Ties break by memberId ascending (matches backend MoneyAllocator).
Map<int, int> allocateProportionally(
  int totalMinor,
  List<({int memberId, num weight})> weightedMembers,
) {
  final result = <int, int>{
    for (final m in weightedMembers) m.memberId: 0,
  };
  if (weightedMembers.isEmpty || totalMinor == 0) {
    return result;
  }

  final totalWeight = weightedMembers.fold<double>(
    0,
    (sum, m) => sum + (m.weight > 0 ? m.weight.toDouble() : 0),
  );
  if (totalWeight <= 0) {
    return result;
  }

  final sign = totalMinor < 0 ? -1 : 1;
  final absTotal = totalMinor.abs();

  final rows = <({int memberId, int floorVal, double remainder})>[];
  var allocated = 0;

  for (final member in weightedMembers) {
    final w = member.weight > 0 ? member.weight.toDouble() : 0.0;
    final exact = (absTotal * w) / totalWeight;
    final floored = exact.floor();
    allocated += floored;
    rows.add((
      memberId: member.memberId,
      floorVal: floored,
      remainder: exact - floored,
    ));
  }

  rows.sort((a, b) {
    final diff = b.remainder.compareTo(a.remainder);
    if (diff.abs() > 1e-12) {
      return diff;
    }
    return a.memberId.compareTo(b.memberId);
  });

  var left = absTotal - allocated;
  final byId = <int, int>{};
  for (final row in rows) {
    final extra = left > 0 ? 1 : 0;
    if (left > 0) left--;
    byId[row.memberId] = sign * (row.floorVal + extra);
  }
  return byId;
}

SplitComputationResult computeClientSplit({
  required String splitMethod,
  required int totalMinor,
  required List<SplitMemberInput> participants,
  List<SplitItemInput> items = const [],
  List<AdditionalChargeInput> additionalCharges = const [],
}) {
  if (totalMinor <= 0) {
    return const SplitComputationResult(
      allocations: {},
      expectedTotalMinor: 0,
      isValid: false,
      error: 'Enter an amount greater than 0.',
    );
  }

  if (splitMethod == 'itemized') {
    return _computeItemized(
      totalMinor: totalMinor,
      items: items,
      additionalCharges: additionalCharges,
    );
  }

  if (participants.isEmpty) {
    return SplitComputationResult(
      allocations: const {},
      expectedTotalMinor: totalMinor,
      isValid: false,
      error: 'Select at least one person.',
    );
  }

  switch (splitMethod) {
    case 'equal':
      final alloc = allocateProportionally(
        totalMinor,
        participants.map((p) => (memberId: p.memberId, weight: 1)).toList(),
      );
      return SplitComputationResult(
        allocations: alloc,
        expectedTotalMinor: totalMinor,
        isValid: true,
      );

    case 'individual':
      if (participants.length != 1) {
        return SplitComputationResult(
          allocations: const {},
          expectedTotalMinor: totalMinor,
          isValid: false,
          error: 'Select 1 person for an individual expense.',
        );
      }
      return SplitComputationResult(
        allocations: {participants.first.memberId: totalMinor},
        expectedTotalMinor: totalMinor,
        isValid: true,
      );

    case 'exact':
      final alloc = <int, int>{};
      var sum = 0;
      for (final p in participants) {
        if (p.exactMinor < 0) {
          return SplitComputationResult(
            allocations: const {},
            expectedTotalMinor: totalMinor,
            isValid: false,
            error: 'Exact amounts cannot be negative.',
          );
        }
        alloc[p.memberId] = p.exactMinor;
        sum += p.exactMinor;
      }
      if (sum != totalMinor) {
        return SplitComputationResult(
          allocations: alloc,
          expectedTotalMinor: totalMinor,
          isValid: false,
          error: 'Exact shares must add up to the bill total.',
        );
      }
      return SplitComputationResult(
        allocations: alloc,
        expectedTotalMinor: totalMinor,
        isValid: true,
      );

    case 'percentage':
      final totalBps =
          participants.fold<int>(0, (s, p) => s + p.percentageBps);
      if (totalBps != 10000) {
        return SplitComputationResult(
          allocations: const {},
          expectedTotalMinor: totalMinor,
          isValid: false,
          error: 'Percentages must total 100.00%.',
        );
      }
      final alloc = allocateProportionally(
        totalMinor,
        participants
            .map((p) => (memberId: p.memberId, weight: p.percentageBps))
            .toList(),
      );
      return SplitComputationResult(
        allocations: alloc,
        expectedTotalMinor: totalMinor,
        isValid: true,
      );

    case 'shares':
      final totalShares = participants.fold<int>(0, (s, p) => s + p.shares);
      if (totalShares <= 0) {
        return SplitComputationResult(
          allocations: const {},
          expectedTotalMinor: totalMinor,
          isValid: false,
          error: 'Total shares must be greater than 0.',
        );
      }
      final alloc = allocateProportionally(
        totalMinor,
        participants
            .map((p) => (memberId: p.memberId, weight: p.shares))
            .toList(),
      );
      return SplitComputationResult(
        allocations: alloc,
        expectedTotalMinor: totalMinor,
        isValid: true,
      );

    case 'adjustment':
      final totalAdjustments =
          participants.fold<int>(0, (s, p) => s + p.adjustmentMinor);
      final remaining = totalMinor - totalAdjustments;
      if (remaining < 0) {
        return SplitComputationResult(
          allocations: const {},
          expectedTotalMinor: totalMinor,
          isValid: false,
          error: 'Adjustments exceed total amount.',
        );
      }
      final base = allocateProportionally(
        remaining,
        participants.map((p) => (memberId: p.memberId, weight: 1)).toList(),
      );
      final alloc = <int, int>{};
      for (final p in participants) {
        final owed = (base[p.memberId] ?? 0) + p.adjustmentMinor;
        if (owed < 0) {
          return SplitComputationResult(
            allocations: const {},
            expectedTotalMinor: totalMinor,
            isValid: false,
            error: 'Negative adjustments exceed member share.',
          );
        }
        alloc[p.memberId] = owed;
      }
      return SplitComputationResult(
        allocations: alloc,
        expectedTotalMinor: totalMinor,
        isValid: true,
      );

    default:
      return SplitComputationResult(
        allocations: const {},
        expectedTotalMinor: totalMinor,
        isValid: false,
        error: 'Unsupported split method.',
      );
  }
}

SplitComputationResult _computeItemized({
  required int totalMinor,
  required List<SplitItemInput> items,
  required List<AdditionalChargeInput> additionalCharges,
}) {
  if (items.isEmpty) {
    return SplitComputationResult(
      allocations: const {},
      expectedTotalMinor: totalMinor,
      isValid: false,
      error: 'Add at least one bill item.',
    );
  }

  final subtotals = <int, int>{};
  for (final item in items) {
    if (item.memberIds.isEmpty) {
      return SplitComputationResult(
        allocations: const {},
        expectedTotalMinor: totalMinor,
        isValid: false,
        error: 'Assign "${item.name.isEmpty ? 'item' : item.name}" to someone.',
      );
    }
    final lineTotal =
        (item.quantity * item.unitPriceMinor).round() - item.discountMinor;
    if (lineTotal < 0) {
      return SplitComputationResult(
        allocations: const {},
        expectedTotalMinor: totalMinor,
        isValid: false,
        error: 'Item total cannot be negative.',
      );
    }
    final split = allocateProportionally(
      lineTotal,
      item.memberIds.map((id) => (memberId: id, weight: 1)).toList(),
    );
    for (final entry in split.entries) {
      subtotals[entry.key] = (subtotals[entry.key] ?? 0) + entry.value;
    }
  }

  final memberIds = subtotals.keys.toList()..sort();
  final total = Map<int, int>.from(subtotals);

  for (final charge in additionalCharges) {
    if (charge.amountMinor == 0) continue;
    final signedAmount =
        charge.type == 'discount' ? -charge.amountMinor.abs() : charge.amountMinor;
    final weights = charge.distribution == 'equal'
        ? memberIds.map((id) => (memberId: id, weight: 1)).toList()
        : memberIds
            .map((id) => (memberId: id, weight: subtotals[id] ?? 0))
            .toList();
    final distributed = allocateProportionally(signedAmount, weights);
    for (final entry in distributed.entries) {
      total[entry.key] = (total[entry.key] ?? 0) + entry.value;
    }
  }

  final computedSum = total.values.fold<int>(0, (s, v) => s + v);
  if (computedSum != totalMinor) {
    return SplitComputationResult(
      allocations: total,
      expectedTotalMinor: computedSum,
      isValid: false,
      error: 'Items & charges sum doesn\'t match bill total.',
    );
  }

  return SplitComputationResult(
    allocations: total,
    expectedTotalMinor: totalMinor,
    isValid: true,
  );
}
