import 'package:flutter_test/flutter_test.dart';
import 'package:kiosk_khata/core/db/app_database.dart';
import 'package:kiosk_khata/domain/models/models.dart';
import 'package:kiosk_khata/domain/services/service_tree_service.dart';
import 'package:kiosk_khata/domain/services/staff_service.dart';

void main() {
  group('StaffService permissions', () {
    late InMemoryDatabase db;
    late ServiceTreeService tree;
    late StaffService staffSvc;

    setUp(() {
      db = InMemoryDatabase();
      tree = ServiceTreeService(db);
      staffSvc = StaffService(db);
    });

    test('stores only leaf IDs and derives tri-state branch values', () async {
      final branch = await tree.saveNode(
        businessId: 'biz_1',
        parentId: null,
        name: 'Hair',
        hasChildren: true,
        samePrice: false,
      );
      final leafA = await tree.saveNode(
        businessId: 'biz_1',
        parentId: branch.id,
        name: 'Cut',
        hasChildren: false,
        samePrice: false,
        ownPrice: 200,
        timeType: ServiceTimeType.fixed,
        durationMin: 20,
      );
      final leafB = await tree.saveNode(
        businessId: 'biz_1',
        parentId: branch.id,
        name: 'Wash',
        hasChildren: false,
        samePrice: false,
        ownPrice: 100,
        timeType: ServiceTimeType.fixed,
        durationMin: 10,
      );

      final staff = await staffSvc.saveStaff(
        businessId: 'biz_1',
        name: 'Sita',
        phone: '9800000010',
        providesAll: false,
      );

      // Deliberately include branch.id alongside one leaf.
      await staffSvc.saveLeafPermissions(
        staffId: staff.id,
        selectedNodeIds: {branch.id, leafA.id},
      );

      final saved = await db.getPermissions(staffId: staff.id);
      expect(saved.map((p) => p.serviceNodeId).toList(), [leafA.id]);

      final nodes = await db.getServiceNodes();
      expect(
        StaffService.nodeTriState(
          allNodes: nodes,
          nodeId: branch.id,
          selectedLeafIds: {leafA.id},
        ),
        TriState.mixed,
      );
      expect(
        StaffService.nodeTriState(
          allNodes: nodes,
          nodeId: branch.id,
          selectedLeafIds: {leafA.id, leafB.id},
        ),
        TriState.checked,
      );
      expect(
        StaffService.nodeTriState(
          allNodes: nodes,
          nodeId: branch.id,
          selectedLeafIds: {},
        ),
        TriState.unchecked,
      );
    });
  });
}
