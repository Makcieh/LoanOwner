import 'package:flutter_test/flutter_test.dart';
import 'package:loanowner/data/services/demo_world_store.dart';
import 'package:loanowner/domain/models/models.dart';
import 'package:loanowner/ui/core/utils/formatters.dart';

void main() {
  group('StageSnapshot.compute', () {
    test('maps 0%, 1-49%, 50-99%, and 100% to Stages 1-4', () {
      expect(StageSnapshot.compute(0, 15000).stage, 1);
      expect(StageSnapshot.compute(0, 15000).label, 'Poor');

      expect(StageSnapshot.compute(1500, 15000).stage, 2);
      expect(StageSnapshot.compute(1500, 15000).label, 'Developing');

      expect(StageSnapshot.compute(37500, 50000).stage, 3);
      expect(StageSnapshot.compute(37500, 50000).label, 'Growing');

      expect(StageSnapshot.compute(40000, 40000).stage, 4);
      expect(StageSnapshot.compute(40000, 40000).label, 'Done');
    });
  });

  group('Formatters & Asset mapping', () {
    test('formats Philippine Peso with tabular commas', () {
      expect(formatPeso(0), '₱0');
      expect(formatPeso(2400), '₱2,400');
      expect(formatPeso(43300), '₱43,300');
    });

    test('resolves all 4 land types across all 4 stages', () {
      expect(landStageAssetPath('farm', 1), 'assets/images/land_stage1_poor.png');
      expect(landStageAssetPath('house', 2), 'assets/images/land_stage2_starter.png');
      expect(landStageAssetPath('hotel', 3), 'assets/images/land_hotel_stage3.png');
      expect(landStageAssetPath('orchard', 4), 'assets/images/land_orchard.png');
    });
  });

  group('Clean v0.1 world workflow (zero sample data)', () {
    test('starts empty at Level 1 and evolves through real user actions', () {
      final store = DemoWorldStore();
      expect(store.lands, isEmpty);
      expect(store.payments, isEmpty);
      expect(store.notifications, isEmpty);
      expect(store.caretakers.length, 1);
      expect(store.user.worldLevel, 1);
      expect(store.user.xp, 0);
      expect(store.user.streakDays, 0);

      // 1. Create a real land -> advances Claim Your First Land quest to ready
      final farm = store.createLand(
        name: 'My Farm Loan',
        purpose: 'Equipment',
        category: 'my_lands',
        structureType: 'farm',
        totalAmount: 10000,
        dueDate: '2026-12-28',
        products: const [LandProduct(id: 'p1', name: 'Tools', amount: 10000)],
        owners: const [],
      );
      expect(store.lands.length, 1);
      expect(farm.stage, 1);
      expect(store.quests.firstWhere((q) => q.id == 'q_first_land').status, 'ready');

      // 2. Log ₱4,000 payment -> Stage 1 -> Stage 2 + +400 XP + milestone notification
      final (updated, xpEarned, upgraded) = store.logPayment(
        landId: farm.id,
        amount: 4000,
        method: 'GCash',
        referenceNote: 'Ref #1001',
      );
      expect(updated.paidAmount, 4000);
      expect(updated.stage, 2);
      expect(updated.stageLabel, 'Developing');
      expect(xpEarned, 400);
      expect(upgraded, isTrue);
      expect(store.user.xp, 400);
      expect(store.notifications.length, 1);

      // 3. Claim quest (+150 XP -> 550 XP -> Level 2)
      final questXp = store.claimQuest('q_first_land');
      expect(questXp, 150);
      expect(store.user.xp, 550);
      expect(store.user.worldLevel, 2);

      // 4. Unlock & equip Master Builder (400 XP)
      expect(store.unlockUpgrade('upg_builder'), isTrue);
      expect(store.user.xp, 150);
      store.equipUpgrade('upg_builder');
      expect(
        store.caretakerUpgrades.firstWhere((u) => u.id == 'upg_builder').equipped,
        isTrue,
      );

      // 5. Invite caretaker & mark notifications read
      final liza = store.inviteCaretaker('Liza Cruz', roleTitle: 'Co-borrower');
      expect(liza.initials, 'LC');
      expect(store.caretakers.length, 2);

      store.markAllNotificationsRead();
      expect(store.notifications.where((n) => !n.isRead), isEmpty);
    });
  });
}
