import 'package:flutter_test/flutter_test.dart';
import 'package:kiosk_khata/core/db/app_database.dart';
import 'package:kiosk_khata/domain/models/models.dart';
import 'package:kiosk_khata/domain/services/service_tree_service.dart';

void main() {
  group('ServiceTreeService', () {
    late InMemoryDatabase db;
    late ServiceTreeService tree;

    setUp(() {
      db = InMemoryDatabase();
      tree = ServiceTreeService(db);
    });

    test('enforces case-insensitive sibling uniqueness', () async {
      await tree.saveNode(
        businessId: 'biz_1',
        parentId: null,
        name: 'Hair',
        hasChildren: true,
        samePrice: false,
      );

      expect(
        () => tree.saveNode(
          businessId: 'biz_1',
          parentId: null,
          name: 'hair',
          hasChildren: true,
          samePrice: false,
        ),
        throwsA(isA<ServiceTreeException>()),
      );
    });

    test('inherits common price from ancestor branch and computes duration ranges', () async {
      final branch = await tree.saveNode(
        businessId: 'biz_1',
        parentId: null,
        name: 'Classic Cuts',
        hasChildren: true,
        samePrice: true,
        commonPrice: 300,
      );

      final fixedLeaf = await tree.saveNode(
        businessId: 'biz_1',
        parentId: branch.id,
        name: 'Trim',
        hasChildren: false,
        samePrice: false,
        timeType: ServiceTimeType.fixed,
        durationMin: 20,
      );

      final dynamicLeaf = await tree.saveNode(
        businessId: 'biz_1',
        parentId: branch.id,
        name: 'Fade',
        hasChildren: false,
        samePrice: false,
        timeType: ServiceTimeType.dynamicRange,
        minMin: 25,
        maxMin: 40,
        bufferMin: 5,
      );

      final nodes = await db.getServiceNodes();
      expect(ServiceTreeService.effectivePrice(nodes, fixedLeaf), 300);
      expect(ServiceTreeService.effectivePrice(nodes, dynamicLeaf), 300);
      expect(ServiceTreeService.durationRange(fixedLeaf)?.bestMin, 20);
      expect(ServiceTreeService.durationRange(fixedLeaf)?.worstMin, 20);
      expect(ServiceTreeService.durationRange(dynamicLeaf)?.bestMin, 25);
      expect(ServiceTreeService.durationRange(dynamicLeaf)?.worstMin, 45);
      expect(ServiceTreeService.fullPath(nodes, dynamicLeaf.id), 'Classic Cuts › Fade');
    });

    test('soft deletes subtree and removes stale permissions', () async {
      final branch = await tree.saveNode(
        businessId: 'biz_1',
        parentId: null,
        name: 'Spa',
        hasChildren: true,
        samePrice: false,
      );
      final leaf = await tree.saveNode(
        businessId: 'biz_1',
        parentId: branch.id,
        name: 'Facial',
        hasChildren: false,
        samePrice: false,
        ownPrice: 500,
        timeType: ServiceTimeType.fixed,
        durationMin: 30,
      );
      await db.replaceStaffPermissions('stf_1', [
        StaffServicePermission(
          staffId: 'stf_1',
          serviceNodeId: leaf.id,
          createdAt: '2026-12-19T00:00:00Z',
        ),
      ]);

      await tree.softDeleteSubtree(branch.id);

      expect(await db.getServiceNodes(), isEmpty);
      expect(await db.getPermissions(staffId: 'stf_1'), isEmpty);
    });
  });
}
