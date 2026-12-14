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

  group('DemoWorldStore full gamified workflow', () {
    test('creates land, logs payment with stage evolution, claims quest, unlocks upgrade', () {
      final store = DemoWorldStore();
      expect(store.lands.length, 4);
      expect(store.user.worldLevel, 12);
      expect(store.user.xp, 1280);

      // Log ₱2,400 on SLoan -> Stage 1 Poor -> Stage 2 Developing + +240 XP + quest ready
      final (updatedSloan, xpEarned, upgraded) = store.logPayment(
        landId: 'land_sloan',
        amount: 2400,
        method: 'GCash',
        referenceNote: 'GCash Ref #904821',
      );
      expect(updatedSloan.paidAmount, 2400);
      expect(updatedSloan.stage, 2);
      expect(updatedSloan.stageLabel, 'Developing');
      expect(xpEarned, 240);
      expect(upgraded, isTrue);
      expect(store.user.xp, 1520);

      // Plant SLoan Seeds quest should now be ready
      final seedQuest = store.quests.firstWhere((q) => q.id == 'q_3');
      expect(seedQuest.status, 'ready');

      // Claim Co-Owner Sync (+200 XP)
      final questXp = store.claimQuest('q_1');
      expect(questXp, 200);
      expect(store.user.xp, 1720);

      // Unlock & equip Master Builder (400 XP)
      final unlocked = store.unlockUpgrade('upg_builder');
      expect(unlocked, isTrue);
      expect(store.user.xp, 1320);
      store.equipUpgrade('upg_builder');
      expect(
        store.caretakerUpgrades.firstWhere((u) => u.id == 'upg_builder').equipped,
        isTrue,
      );

      // Invite caretaker & create land
      final liza = store.inviteCaretaker('Liza Cruz', roleTitle: 'Co-borrower');
      expect(liza.initials, 'LC');

      final newPlot = store.createLand(
        name: 'BPI House',
        purpose: 'Home Repair',
        category: 'shared',
        structureType: 'house',
        totalAmount: 30000,
        dueDate: '2026-12-28',
        products: const [LandProduct(id: 'p1', name: 'Roof Tiles', amount: 30000)],
        owners: const [],
      );
      expect(newPlot.name, 'BPI House');
      expect(store.lands.length, 5);

      // Mark notifications read
      store.markAllNotificationsRead();
      expect(store.notifications.where((n) => !n.isRead), isEmpty);
    });
  });
}
