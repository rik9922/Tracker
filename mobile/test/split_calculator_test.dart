import 'package:flutter_test/flutter_test.dart';
import 'package:goasplit/core/utils/split_calculator.dart';

void main() {
  group('Split calculator parity across all 7 methods', () {
    test('equal split allocates remainder deterministically by memberId asc', () {
      final res = computeClientSplit(
        splitMethod: 'equal',
        totalMinor: 1000,
        participants: const [
          SplitMemberInput(memberId: 1),
          SplitMemberInput(memberId: 2),
          SplitMemberInput(memberId: 3),
        ],
      );
      expect(res.isValid, isTrue);
      expect(res.allocations[1], 334);
      expect(res.allocations[2], 333);
      expect(res.allocations[3], 333);
    });

    test('exact split requires matching sum', () {
      final bad = computeClientSplit(
        splitMethod: 'exact',
        totalMinor: 1000,
        participants: const [
          SplitMemberInput(memberId: 1, exactMinor: 400),
          SplitMemberInput(memberId: 2, exactMinor: 500),
        ],
      );
      expect(bad.isValid, isFalse);

      final good = computeClientSplit(
        splitMethod: 'exact',
        totalMinor: 1000,
        participants: const [
          SplitMemberInput(memberId: 1, exactMinor: 400),
          SplitMemberInput(memberId: 2, exactMinor: 600),
        ],
      );
      expect(good.isValid, isTrue);
    });

    test('percentage split validates 10000 bps and splits accurately', () {
      final res = computeClientSplit(
        splitMethod: 'percentage',
        totalMinor: 20000,
        participants: const [
          SplitMemberInput(memberId: 1, percentageBps: 7500),
          SplitMemberInput(memberId: 2, percentageBps: 2500),
        ],
      );
      expect(res.isValid, isTrue);
      expect(res.allocations[1], 15000);
      expect(res.allocations[2], 5000);
    });

    test('shares split distributes proportionally', () {
      final res = computeClientSplit(
        splitMethod: 'shares',
        totalMinor: 30000,
        participants: const [
          SplitMemberInput(memberId: 1, shares: 2),
          SplitMemberInput(memberId: 2, shares: 1),
        ],
      );
      expect(res.isValid, isTrue);
      expect(res.allocations[1], 20000);
      expect(res.allocations[2], 10000);
    });

    test('adjustment split applies extra offset + equal remainder', () {
      final res = computeClientSplit(
        splitMethod: 'adjustment',
        totalMinor: 10000,
        participants: const [
          SplitMemberInput(memberId: 1, adjustmentMinor: 2000),
          SplitMemberInput(memberId: 2, adjustmentMinor: 0),
        ],
      );
      expect(res.isValid, isTrue);
      expect(res.allocations[1], 6000);
      expect(res.allocations[2], 4000);
    });

    test('individual split requires single member', () {
      final res = computeClientSplit(
        splitMethod: 'individual',
        totalMinor: 5000,
        participants: const [SplitMemberInput(memberId: 9)],
      );
      expect(res.isValid, isTrue);
      expect(res.allocations[9], 5000);
    });

    test('itemized split distributes line items + proportional tax', () {
      final res = computeClientSplit(
        splitMethod: 'itemized',
        totalMinor: 11000,
        participants: const [],
        items: const [
          SplitItemInput(
            name: 'Pizza',
            quantity: 1,
            unitPriceMinor: 6000,
            memberIds: [1, 2],
          ),
          SplitItemInput(
            name: 'Mocktail',
            quantity: 1,
            unitPriceMinor: 4000,
            memberIds: [2],
          ),
        ],
        additionalCharges: const [
          AdditionalChargeInput(type: 'cgst', amountMinor: 1000),
        ],
      );
      expect(res.isValid, isTrue);
      // Subtotals: #1 = 3000, #2 = 7000; tax 1000 -> #1 = 300, #2 = 700
      expect(res.allocations[1], 3300);
      expect(res.allocations[2], 7700);
    });
  });
}
