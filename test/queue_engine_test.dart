import 'package:flutter_test/flutter_test.dart';
import 'package:kiosk_khata/core/db/app_database.dart';
import 'package:kiosk_khata/domain/models/models.dart';
import 'package:kiosk_khata/domain/services/app_controller.dart';
import 'package:kiosk_khata/domain/services/auth_service.dart';
import 'package:kiosk_khata/domain/services/queue_engine.dart';
import 'package:kiosk_khata/domain/services/service_tree_service.dart';
import 'package:kiosk_khata/domain/services/staff_service.dart';

void main() {
  late InMemoryDatabase db;
  late AppController controller;
  late DateTime monday10am;

  setUp(() async {
    db = InMemoryDatabase();
    controller = await AppController.initialize(db);
    // 2026-12-21 is a Monday.
    monday10am = DateTime(2026, 12, 21, 10, 0);

    await controller.registerOwner(
      name: 'Owner One',
      phone: '9800000001',
      address: 'Main Road',
      pin: '1234',
      confirmPin: '1234',
      servesCustomers: false,
    );
    await controller.saveBusiness(
      name: 'Test Salon',
      location: 'Kathmandu',
      phone: '9800000002',
      openTime: '09:00',
      closeTime: '20:00',
      offDays: const ['Sat'],
    );
  });

  test('E-005: isStaffPresent handles weekly off-days and overnight shifts', () {
    final biz = controller.business!;
    final regular = Staff(
      id: 's1',
      businessId: biz.id,
      name: 'Regular',
      phone: '9800000010',
      providesAll: true,
      attendanceStatus: 'in',
      createdAt: '',
      updatedAt: '',
    );
    final night = Staff(
      id: 's2',
      businessId: biz.id,
      name: 'Night',
      phone: '9800000011',
      shiftStart: '22:00',
      shiftEnd: '06:00',
      providesAll: true,
      attendanceStatus: 'in',
      createdAt: '',
      updatedAt: '',
    );

    // Saturday is weekly off-day.
    final saturday10am = DateTime(2026, 12, 26, 10, 0);
    expect(QueueEngine.isStaffPresent(regular, monday10am, biz), isTrue);
    expect(QueueEngine.isStaffPresent(regular, saturday10am, biz), isFalse);

    // Overnight shift checks.
    final mon23pm = DateTime(2026, 12, 21, 23, 0);
    final tue02am = DateTime(2026, 12, 22, 2, 0);
    final tue12pm = DateTime(2026, 12, 22, 12, 0);
    expect(QueueEngine.isStaffPresent(night, mon23pm, biz), isTrue);
    expect(QueueEngine.isStaffPresent(night, tue02am, biz), isTrue);
    expect(QueueEngine.isStaffPresent(night, tue12pm, biz), isFalse);
  });

  test('E-002 & E-009: requires customer name, formats T-XXX, resets by date',
      () async {
    final leaf = await controller.saveServiceNode(
      parentId: null,
      name: 'Haircut',
      hasChildren: false,
      samePrice: false,
      ownPrice: 300,
      timeType: ServiceTimeType.fixed,
      durationMin: 20,
    );

    await expectLater(
      () => controller.registerCustomer(
        name: '   ',
        serviceNodeId: leaf.id,
        now: monday10am,
      ),
      throwsA(isA<QueueException>()),
    );

    final c1 = await controller.registerCustomer(
      name: 'Aarav',
      serviceNodeId: leaf.id,
      now: monday10am,
    );
    final c2 = await controller.registerCustomer(
      name: 'Bina',
      serviceNodeId: leaf.id,
      now: monday10am.add(const Duration(minutes: 1)),
    );
    expect(c1.tokenCode, 'T-001');
    expect(c2.tokenCode, 'T-002');

    // Next day resets token numbering to T-001.
    final tuesday10am = monday10am.add(const Duration(days: 1));
    final c3 = await controller.registerCustomer(
      name: 'Charan',
      serviceNodeId: leaf.id,
      now: tuesday10am,
    );
    expect(c3.tokenCode, 'T-001');
    expect(controller.queueSnapshot(monday10am).waitingCount, 2);
    expect(controller.queueSnapshot(tuesday10am).waitingCount, 1);
  });

  test('E-004, E-010, E-011: changeService, positions/badges, start guard & greedy ETA',
      () async {
    final cut = await controller.saveServiceNode(
      parentId: null,
      name: 'Cut',
      hasChildren: false,
      samePrice: false,
      ownPrice: 200,
      timeType: ServiceTimeType.fixed,
      durationMin: 20,
    );
    final shave = await controller.saveServiceNode(
      parentId: null,
      name: 'Shave',
      hasChildren: false,
      samePrice: false,
      ownPrice: 150,
      timeType: ServiceTimeType.dynamicRange,
      minMin: 10,
      maxMin: 15,
      bufferMin: 5,
    );

    final stfCutOnly = await controller.saveStaff(
      name: 'Sita',
      phone: '9800000020',
      providesAll: false,
    );
    await controller.saveStaffLeafPermissions(
      staffId: stfCutOnly.id,
      selectedLeafIds: {cut.id},
    );

    final c1 = await controller.registerCustomer(
      name: 'Ramesh',
      serviceNodeId: cut.id,
      preferredStaffId: stfCutOnly.id,
      now: monday10am,
    );
    final c2 = await controller.registerCustomer(
      name: 'Suman',
      serviceNodeId: cut.id,
      preferredStaffId: stfCutOnly.id,
      now: monday10am.add(const Duration(minutes: 1)),
    );

    final snap = controller.queueSnapshot(monday10am);
    expect(snap.estimates[c1.id]?.queuePosition, 1);
    expect(snap.estimates[c1.id]?.canStart, isTrue);
    expect(snap.estimates[c1.id]?.statusBadge, 'Ready now');
    expect(snap.estimates[c2.id]?.queuePosition, 2);
    expect(snap.estimates[c2.id]?.canStart, isFalse);
    expect(snap.estimates[c2.id]?.statusBadge, 'Waiting');

    // E-011: cannot start c2 ahead of c1 for the same staff.
    await expectLater(
      () => controller.startCustomer(customerId: c2.id, now: monday10am),
      throwsA(isA<QueueException>()),
    );

    // E-004: changing c2 to Shave clears preferredStaffId (Sita only does Cut).
    final changed = await controller.changeCustomerService(
      customerId: c2.id,
      newServiceNodeId: shave.id,
      now: monday10am,
    );
    expect(changed.preferredStaffId, isNull);
    final snapAfterChange = controller.queueSnapshot(monday10am);
    expect(
      snapAfterChange.estimates[c2.id]?.statusBadge,
      'No eligible staff',
    );
  });

  test('E-007b: blocks deleting service or staff referenced by waiting/active queue',
      () async {
    final cut = await controller.saveServiceNode(
      parentId: null,
      name: 'Cut',
      hasChildren: false,
      samePrice: false,
      ownPrice: 250,
      timeType: ServiceTimeType.fixed,
      durationMin: 15,
    );
    final staff = await controller.saveStaff(
      name: 'Hari',
      phone: '9800000030',
      providesAll: true,
    );
    final c1 = await controller.registerCustomer(
      name: 'Kiran',
      serviceNodeId: cut.id,
      preferredStaffId: staff.id,
      now: monday10am,
    );

    await expectLater(
      () => controller.deleteServiceSubtree(cut.id),
      throwsA(isA<ServiceTreeException>()),
    );
    await expectLater(
      () => controller.deactivateStaff(staff.id),
      throwsA(isA<StaffException>()),
    );

    await controller.markCustomerLeft(customerId: c1.id, now: monday10am);
    await controller.deleteServiceSubtree(cut.id);
    await controller.deactivateStaff(staff.id);
  });

  test('Go Live PIN gate blocks invalid PIN and activates isLive on valid PIN',
      () async {
    final ownerId = controller.owners.first.id;
    final cut = await controller.saveServiceNode(
      parentId: null,
      name: 'Cut',
      hasChildren: false,
      samePrice: false,
      ownPrice: 200,
      timeType: ServiceTimeType.fixed,
      durationMin: 15,
    );
    await controller.saveStaff(
      name: 'Maya',
      phone: '9800000040',
      providesAll: true,
    );
    expect(cut.isLeaf, isTrue);
    expect(controller.readiness.isReady, isTrue);

    await expectLater(
      () => controller.goLive(ownerId: ownerId, pin: '9999'),
      throwsA(isA<AuthException>()),
    );
    expect(controller.isLive, isFalse);

    final liveBiz = await controller.goLive(ownerId: ownerId, pin: '1234');
    expect(liveBiz.isLive, isTrue);
    expect(controller.isLive, isTrue);
  });

  test('v1.3: multi-service booking, per-service staff preview, update & delete guards',
      () async {
    final cut = await controller.saveServiceNode(
      parentId: null,
      name: 'Haircut',
      hasChildren: false,
      samePrice: false,
      ownPrice: 300,
      timeType: ServiceTimeType.fixed,
      durationMin: 20,
    );
    final facial = await controller.saveServiceNode(
      parentId: null,
      name: 'Facial',
      hasChildren: false,
      samePrice: false,
      ownPrice: 500,
      timeType: ServiceTimeType.dynamicRange,
      minMin: 30,
      maxMin: 40,
      bufferMin: 5,
    );

    final ravi = await controller.saveStaff(
      name: 'Ravi',
      phone: '9800000050',
      providesAll: true,
    );
    final sita = await controller.saveStaff(
      name: 'Sita',
      phone: '9800000051',
      providesAll: true,
    );

    // Register c1 with 2 services and different preferred staff.
    final c1 = await controller.registerCustomer(
      name: 'Dipesh',
      serviceSelections: [
        QueueServiceSelection(serviceNodeId: cut.id, preferredStaffId: ravi.id),
        QueueServiceSelection(
          serviceNodeId: facial.id,
          preferredStaffId: sita.id,
        ),
      ],
      now: monday10am,
    );
    expect(c1.effectiveServiceSelections.length, 2);
    expect(c1.serviceNodeId, cut.id);
    expect(c1.preferredStaffId, ravi.id);

    // Delete guard protects secondary service and secondary preferred staff.
    await expectLater(
      () => controller.deleteServiceSubtree(facial.id),
      throwsA(isA<ServiceTreeException>()),
    );
    await expectLater(
      () => controller.deactivateStaff(sita.id),
      throwsA(isA<StaffException>()),
    );

    // Start c1's first service (Haircut, 20 min) on Ravi.
    await controller.startCustomer(customerId: c1.id, now: monday10am);

    // Requirement 2: Active (started) customer cannot leave.
    await expectLater(
      () => controller.markCustomerLeft(customerId: c1.id, now: monday10am),
      throwsA(isA<QueueException>()),
    );

    final previews = QueueEngine.staffQueuePreviewsForLeaf(
      business: controller.business,
      staffList: controller.staffList,
      allNodes: controller.serviceNodes,
      allPermissions: controller.permissions,
      customers: controller.queueCustomers,
      leafNodeId: cut.id,
      now: monday10am.add(const Duration(minutes: 10)),
    );
    final raviPreview = previews.firstWhere((p) => p.staff.id == ravi.id);
    final sitaPreview = previews.firstWhere((p) => p.staff.id == sita.id);
    expect(raviPreview.isBusy, isTrue);
    expect(raviPreview.minWaitMin, 10);
    expect(raviPreview.projectedQueueNumber, 2);
    expect(sitaPreview.isBusy, isFalse);
    expect(sitaPreview.minWaitMin, 0);
    expect(sitaPreview.projectedQueueNumber, 1);

    // E-016: Another staff member (Sita) cannot start c1's second service
    // while Ravi is already actively serving c1's first service (Haircut).
    await expectLater(
      () => controller.startServiceSelection(
        customerId: c1.id,
        serviceIndex: 1,
        staffId: sita.id,
        now: monday10am.add(const Duration(minutes: 10)),
      ),
      throwsA(isA<QueueException>()),
    );

    // Completing Service 0 leaves c1 active until Service 1 is also Done.
    final afterFirstDone = await controller.completeServiceSelection(
      customerId: c1.id,
      serviceIndex: 0,
      now: monday10am.add(const Duration(minutes: 20)),
    );
    expect(afterFirstDone.status, QueueStatus.active);
    expect(
      afterFirstDone.effectiveServiceSelections[0].status,
      QueueStatus.done,
    );
    expect(
      afterFirstDone.effectiveServiceSelections[1].status,
      QueueStatus.waiting,
    );

    // Same staff (Ravi) can now start Service 1 continuously with an override reason
    // (since Sita was preferred for Facial).
    await expectLater(
      () => controller.startServiceSelection(
        customerId: c1.id,
        serviceIndex: 1,
        staffId: ravi.id,
        now: monday10am.add(const Duration(minutes: 20)),
      ),
      throwsA(isA<QueueException>()),
    );

    final afterOverride = await controller.startServiceSelection(
      customerId: c1.id,
      serviceIndex: 1,
      staffId: ravi.id,
      overrideReason: 'Preferred staff is busy',
      now: monday10am.add(const Duration(minutes: 20)),
    );
    expect(
      afterOverride.effectiveServiceSelections[1].overrideReason,
      'Preferred staff is busy',
    );
    expect(
      afterOverride.effectiveServiceSelections[1].overrideOriginalStaffId,
      sita.id,
    );
    final midSnap =
        controller.queueSnapshot(monday10am.add(const Duration(minutes: 20)));
    expect(midSnap.busyStaffIds, contains(ravi.id));
    expect(midSnap.busyStaffIds, isNot(contains(sita.id)));
    expect(midSnap.activeSelectionForStaff(ravi.id)?.serviceNodeId, facial.id);

    final afterSecondDone = await controller.completeServiceSelection(
      customerId: c1.id,
      serviceIndex: 1,
      now: monday10am.add(const Duration(minutes: 40)),
    );
    expect(afterSecondDone.status, QueueStatus.done);

    // Register c2 and test updateCustomer (add/remove/switch staff).
    final c2 = await controller.registerCustomer(
      name: 'Nisha',
      serviceSelections: [
        QueueServiceSelection(serviceNodeId: cut.id, preferredStaffId: ravi.id),
      ],
      now: monday10am.add(const Duration(minutes: 11)),
    );
    await expectLater(
      () => controller.updateCustomer(
        customerId: c2.id,
        newSelections: const [],
        now: monday10am,
      ),
      throwsA(isA<QueueException>()),
    );

    final updated = await controller.updateCustomer(
      customerId: c2.id,
      newName: 'Nisha K',
      newSelections: [
        QueueServiceSelection(
          serviceNodeId: facial.id,
          preferredStaffId: sita.id,
        ),
      ],
      now: monday10am.add(const Duration(minutes: 12)),
    );
    expect(updated.name, 'Nisha K');
    expect(updated.effectiveServiceSelections.length, 1);
    expect(updated.serviceNodeId, facial.id);
    expect(updated.preferredStaffId, sita.id);

    // Legacy v1.2 JSON without service_selections_json still hydrates cleanly.
    final legacy = QueueCustomer.fromJson({
      'id': 'legacy_1',
      'business_id': controller.businessId,
      'service_date': '2026-12-21',
      'token_number': 9,
      'token_code': 'T-009',
      'name': 'Old Record',
      'service_node_id': cut.id,
      'preferred_staff_id': ravi.id,
      'assigned_staff_id': null,
      'status': 'waiting',
      'registered_at': monday10am.toUtc().toIso8601String(),
      'updated_at': monday10am.toUtc().toIso8601String(),
    });
    expect(legacy.effectiveServiceSelections.length, 1);
    expect(legacy.effectiveServiceSelections.first.serviceNodeId, cut.id);
    expect(legacy.effectiveServiceSelections.first.preferredStaffId, ravi.id);
  });

  test('v1.5: buffer frees staff for same/other customers, prevents double-serving & enforces override reasons',
      () async {
    final color = await controller.saveServiceNode(
      parentId: null,
      name: 'Hair Color',
      hasChildren: false,
      samePrice: false,
      ownPrice: 800,
      timeType: ServiceTimeType.fixed,
      durationMin: 15,
      bufferMin: 20,
    );
    final trim = await controller.saveServiceNode(
      parentId: null,
      name: 'Trim',
      hasChildren: false,
      samePrice: false,
      ownPrice: 200,
      timeType: ServiceTimeType.fixed,
      durationMin: 10,
    );

    final ravi = await controller.saveStaff(
      name: 'Ravi',
      phone: '9800000060',
      providesAll: true,
    );
    final sita = await controller.saveStaff(
      name: 'Sita',
      phone: '9800000061',
      providesAll: true,
    );

    final custA = await controller.registerCustomer(
      name: 'Asha',
      serviceSelections: [
        QueueServiceSelection(
          serviceNodeId: color.id,
          preferredStaffId: ravi.id,
        ),
        QueueServiceSelection(
          serviceNodeId: trim.id,
          preferredStaffId: sita.id,
        ),
      ],
      now: monday10am,
    );
    final custB = await controller.registerCustomer(
      name: 'Bina',
      serviceSelections: [
        QueueServiceSelection(
          serviceNodeId: trim.id,
          preferredStaffId: ravi.id,
        ),
      ],
      now: monday10am.add(const Duration(minutes: 1)),
    );

    // Start Asha's Hair Color with Ravi.
    await controller.startServiceSelection(
      customerId: custA.id,
      serviceIndex: 0,
      staffId: ravi.id,
      now: monday10am,
    );

    // Rule C: Ravi cannot start Bina while hands-on with Asha.
    await expectLater(
      () => controller.startServiceSelection(
        customerId: custB.id,
        serviceIndex: 0,
        staffId: ravi.id,
        now: monday10am.add(const Duration(minutes: 5)),
      ),
      throwsA(isA<QueueException>()),
    );

    // Rule E: Moving Asha's Hair Color to Buffer frees Ravi immediately.
    final buffered = await controller.startServiceBuffer(
      customerId: custA.id,
      serviceIndex: 0,
      now: monday10am.add(const Duration(minutes: 10)),
    );
    expect(
      buffered.effectiveServiceSelections[0].status,
      QueueStatus.buffering,
    );
    final bufSnap =
        controller.queueSnapshot(monday10am.add(const Duration(minutes: 10)));
    expect(bufSnap.busyStaffIds, isNot(contains(ravi.id)));
    expect(bufSnap.estimates[custA.id]?.statusBadge, 'In buffer');

    // During buffer, Ravi can serve Bina!
    await controller.startServiceSelection(
      customerId: custB.id,
      serviceIndex: 0,
      staffId: ravi.id,
      now: monday10am.add(const Duration(minutes: 11)),
    );

    // Rule D + 2A: While Asha's Hair Color is buffering, Sita can serve Asha's Trim (preferred Sita, no reason needed).
    await controller.startServiceSelection(
      customerId: custA.id,
      serviceIndex: 1,
      staffId: sita.id,
      now: monday10am.add(const Duration(minutes: 12)),
    );

    // Complete Bina and Asha's Trim, then resume & finish Asha's buffered Hair Color.
    await controller.completeServiceSelection(
      customerId: custB.id,
      serviceIndex: 0,
      now: monday10am.add(const Duration(minutes: 21)),
    );
    await controller.completeServiceSelection(
      customerId: custA.id,
      serviceIndex: 1,
      now: monday10am.add(const Duration(minutes: 22)),
    );
    final resumed = await controller.resumeServiceSelection(
      customerId: custA.id,
      serviceIndex: 0,
      now: monday10am.add(const Duration(minutes: 30)),
    );
    expect(resumed.effectiveServiceSelections[0].status, QueueStatus.active);

    final finished = await controller.completeServiceSelection(
      customerId: custA.id,
      serviceIndex: 0,
      now: monday10am.add(const Duration(minutes: 35)),
    );
    expect(finished.status, QueueStatus.done);
  });

  test(
      'v1.6: undo start, PIN handoff, add/cancel service, hold/resume & overnight carry-over',
      () async {
    final cut = await controller.saveServiceNode(
      parentId: null,
      name: 'Haircut',
      hasChildren: false,
      samePrice: false,
      ownPrice: 300,
      timeType: ServiceTimeType.fixed,
      durationMin: 20,
    );
    final shave = await controller.saveServiceNode(
      parentId: null,
      name: 'Shave',
      hasChildren: false,
      samePrice: false,
      ownPrice: 150,
      timeType: ServiceTimeType.fixed,
      durationMin: 15,
    );
    final ravi = await controller.saveStaff(
      name: 'Ravi',
      phone: '9800000101',
      providesAll: true,
    );
    final sita = await controller.saveStaff(
      name: 'Sita',
      phone: '9800000102',
      providesAll: true,
    );

    final custA = await controller.registerCustomer(
      name: 'Asha',
      serviceSelections: [QueueServiceSelection(serviceNodeId: cut.id)],
      now: monday10am,
    );
    final custB = await controller.registerCustomer(
      name: 'Bina',
      serviceSelections: [QueueServiceSelection(serviceNodeId: cut.id)],
      now: monday10am.add(const Duration(minutes: 1)),
    );

    // UC-26: Hold & Resume waiting customer
    final held = await controller.holdCustomer(
      customerId: custB.id,
      now: monday10am.add(const Duration(minutes: 2)),
    );
    expect(held.status, QueueStatus.onHold);
    final heldSnap =
        controller.queueSnapshot(monday10am.add(const Duration(minutes: 2)));
    expect(heldSnap.holdCount, 1);
    expect(heldSnap.waitingCount, 1);
    final resumedB = await controller.resumeHeldCustomer(
      customerId: custB.id,
      now: monday10am.add(const Duration(minutes: 3)),
    );
    expect(resumedB.status, QueueStatus.waiting);

    // UC-20: Start then reject empty-reason Undo, then Undo Start with reason
    await controller.startServiceSelection(
      customerId: custA.id,
      serviceIndex: 0,
      staffId: ravi.id,
      now: monday10am.add(const Duration(minutes: 4)),
    );
    await expectLater(
      () => controller.undoServiceStart(
        customerId: custA.id,
        serviceIndex: 0,
        reason: '   ',
        now: monday10am.add(const Duration(minutes: 5)),
      ),
      throwsA(isA<QueueException>()),
    );
    final undone = await controller.undoServiceStart(
      customerId: custA.id,
      serviceIndex: 0,
      reason: 'Wrong customer tapped',
      now: monday10am.add(const Duration(minutes: 5)),
    );
    expect(undone.status, QueueStatus.waiting);
    expect(undone.effectiveServiceSelections.first.status, QueueStatus.waiting);
    expect(undone.effectiveServiceSelections.first.assignedStaffId, isNull);
    expect(undone.actionLogs.last, contains('Wrong customer tapped'));

    // UC-21: Re-start with Ravi, reject wrong PIN handoff, allow valid PIN handoff to Sita
    await controller.startServiceSelection(
      customerId: custA.id,
      serviceIndex: 0,
      staffId: ravi.id,
      now: monday10am.add(const Duration(minutes: 6)),
    );
    await expectLater(
      () => controller.handoffServiceWithPin(
        customerId: custA.id,
        serviceIndex: 0,
        newStaffId: sita.id,
        ownerPin: '9999',
        now: monday10am.add(const Duration(minutes: 7)),
      ),
      throwsA(isA<QueueException>()),
    );
    final handedOff = await controller.handoffServiceWithPin(
      customerId: custA.id,
      serviceIndex: 0,
      newStaffId: sita.id,
      ownerPin: '1234',
      now: monday10am.add(const Duration(minutes: 7)),
    );
    expect(
      handedOff.effectiveServiceSelections.first.assignedStaffId,
      sita.id,
    );
    expect(
      handedOff.effectiveServiceSelections.first.overrideReason,
      'Handoff from Ravi',
    );

    // UC-30: Overnight midnight carry-over keeps active custA, resets waiting custB
    final nextDay = DateTime(2026, 12, 22, 0, 15);
    final nextDaySnap = controller.queueSnapshot(nextDay);
    expect(
      nextDaySnap.activeCustomers.any((c) => c.id == custA.id),
      isTrue,
    );
    expect(
      nextDaySnap.waitingCustomers.any((c) => c.id == custB.id),
      isFalse,
    );

    // UC-24 & UC-25: Add Shave while active, complete Haircut, then cancel Shave -> auto-Done
    final withShave = await controller.addServiceToCustomer(
      customerId: custA.id,
      serviceNodeId: shave.id,
      now: monday10am.add(const Duration(minutes: 8)),
    );
    expect(withShave.effectiveServiceSelections.length, 2);
    await controller.completeServiceSelection(
      customerId: custA.id,
      serviceIndex: 0,
      now: monday10am.add(const Duration(minutes: 15)),
    );
    await expectLater(
      () => controller.cancelServiceSelectionWithPin(
        customerId: custA.id,
        serviceIndex: 1,
        reason: 'Customer changed mind',
        ownerPin: '9999',
        now: monday10am.add(const Duration(minutes: 16)),
      ),
      throwsA(isA<QueueException>()),
    );
    await expectLater(
      () => controller.cancelServiceSelectionWithPin(
        customerId: custA.id,
        serviceIndex: 1,
        reason: '',
        ownerPin: '1234',
        now: monday10am.add(const Duration(minutes: 16)),
      ),
      throwsA(isA<QueueException>()),
    );
    final afterCancel = await controller.cancelServiceSelectionWithPin(
      customerId: custA.id,
      serviceIndex: 1,
      reason: 'Customer changed mind',
      ownerPin: '1234',
      now: monday10am.add(const Duration(minutes: 16)),
    );
    expect(afterCancel.effectiveServiceSelections.length, 1);
    expect(afterCancel.status, QueueStatus.done);
    expect(afterCancel.actionLogs.last, contains('Customer changed mind'));
  });

  test(
      'SC-017: Same hands-on staff can start multiple services on the same customer (with override reason for others\' preferred)',
      () async {
    final s1 = await controller.saveServiceNode(
      parentId: null,
      name: 'Service 1',
      hasChildren: false,
      samePrice: false,
      ownPrice: 100,
      timeType: ServiceTimeType.fixed,
      durationMin: 15,
    );
    final s2 = await controller.saveServiceNode(
      parentId: null,
      name: 'Service 2',
      hasChildren: false,
      samePrice: false,
      ownPrice: 100,
      timeType: ServiceTimeType.fixed,
      durationMin: 10,
    );
    final s3 = await controller.saveServiceNode(
      parentId: null,
      name: 'Service 3',
      hasChildren: false,
      samePrice: false,
      ownPrice: 100,
      timeType: ServiceTimeType.fixed,
      durationMin: 10,
    );
    final s4 = await controller.saveServiceNode(
      parentId: null,
      name: 'Service 4',
      hasChildren: false,
      samePrice: false,
      ownPrice: 150,
      timeType: ServiceTimeType.fixed,
      durationMin: 20,
    );
    final s5 = await controller.saveServiceNode(
      parentId: null,
      name: 'Service 5',
      hasChildren: false,
      samePrice: false,
      ownPrice: 150,
      timeType: ServiceTimeType.fixed,
      durationMin: 20,
    );

    final staffA = await controller.saveStaff(
      name: 'Staff A',
      phone: '9800000011',
      providesAll: true,
    );
    final staffB = await controller.saveStaff(
      name: 'Staff B',
      phone: '9800000012',
      providesAll: true,
    );
    final staffC = await controller.saveStaff(
      name: 'Staff C',
      phone: '9800000013',
      providesAll: true,
    );

    final custX = await controller.registerCustomer(
      name: 'Customer X',
      serviceSelections: [
        QueueServiceSelection(serviceNodeId: s1.id, preferredStaffId: staffA.id),
        QueueServiceSelection(serviceNodeId: s2.id, preferredStaffId: staffA.id),
        QueueServiceSelection(serviceNodeId: s3.id, preferredStaffId: staffA.id),
        QueueServiceSelection(serviceNodeId: s4.id, preferredStaffId: staffC.id),
        QueueServiceSelection(serviceNodeId: s5.id, preferredStaffId: staffB.id),
      ],
      now: monday10am,
    );
    final custY = await controller.registerCustomer(
      name: 'Customer Y',
      serviceSelections: [
        QueueServiceSelection(serviceNodeId: s1.id, preferredStaffId: staffA.id),
      ],
      now: monday10am.add(const Duration(minutes: 1)),
    );

    // Staff A starts Service 1, then immediately starts Services 2 & 3 (no override reason)
    await controller.startServiceSelection(
      customerId: custX.id,
      serviceIndex: 0,
      staffId: staffA.id,
      now: monday10am.add(const Duration(minutes: 2)),
    );
    await controller.startServiceSelection(
      customerId: custX.id,
      serviceIndex: 1,
      staffId: staffA.id,
      now: monday10am.add(const Duration(minutes: 2)),
    );
    await controller.startServiceSelection(
      customerId: custX.id,
      serviceIndex: 2,
      staffId: staffA.id,
      now: monday10am.add(const Duration(minutes: 2)),
    );

    // Staff B cannot start Service 5 while Staff A is hands-on with Customer X (Rule B)
    await expectLater(
      () => controller.startServiceSelection(
        customerId: custX.id,
        serviceIndex: 4,
        staffId: staffB.id,
        now: monday10am.add(const Duration(minutes: 3)),
      ),
      throwsA(isA<QueueException>()),
    );

    // Staff A cannot start a *different* customer (Customer Y) while serving Customer X (Rule C)
    await expectLater(
      () => controller.startServiceSelection(
        customerId: custY.id,
        serviceIndex: 0,
        staffId: staffA.id,
        now: monday10am.add(const Duration(minutes: 3)),
      ),
      throwsA(isA<QueueException>()),
    );

    // Staff A starting Service 4 (pref C) without reason is rejected (Rule D)
    await expectLater(
      () => controller.startServiceSelection(
        customerId: custX.id,
        serviceIndex: 3,
        staffId: staffA.id,
        now: monday10am.add(const Duration(minutes: 3)),
      ),
      throwsA(isA<QueueException>()),
    );

    // Staff A starts Service 4 (pref C) & Service 5 (pref B) with explicit override reasons
    await controller.startServiceSelection(
      customerId: custX.id,
      serviceIndex: 3,
      staffId: staffA.id,
      overrideReason: 'Preferred staff is busy',
      now: monday10am.add(const Duration(minutes: 3)),
    );
    final updatedX = await controller.startServiceSelection(
      customerId: custX.id,
      serviceIndex: 4,
      staffId: staffA.id,
      overrideReason: 'Customer requested switch',
      now: monday10am.add(const Duration(minutes: 3)),
    );

    final sels = updatedX.effectiveServiceSelections;
    expect(sels.every((s) => s.status == QueueStatus.active), isTrue);
    expect(sels.every((s) => s.assignedStaffId == staffA.id), isTrue);
    expect(sels[3].overrideReason, 'Preferred staff is busy');
    expect(sels[3].overrideOriginalStaffId, staffC.id);
    expect(sels[4].overrideReason, 'Customer requested switch');
    expect(sels[4].overrideOriginalStaffId, staffB.id);
  });

  test('v1.8: computePricingBreakdown handles none, fixed, percent, and custom', () {
    final none = QueueEngine.computePricingBreakdown(
      subtotalAmount: 1000,
      discountType: DiscountType.none,
    );
    expect(none.finalAmount, 1000);
    expect(none.discountAmount, 0);

    final fixed = QueueEngine.computePricingBreakdown(
      subtotalAmount: 1000,
      discountType: DiscountType.fixed,
      discountValue: 150,
    );
    expect(fixed.finalAmount, 850);
    expect(fixed.discountAmount, 150);

    final clampedFixed = QueueEngine.computePricingBreakdown(
      subtotalAmount: 200,
      discountType: DiscountType.fixed,
      discountValue: 500,
    );
    expect(clampedFixed.finalAmount, 0);
    expect(clampedFixed.discountAmount, 200);

    final pct = QueueEngine.computePricingBreakdown(
      subtotalAmount: 1000,
      discountType: DiscountType.percent,
      discountValue: 12.5,
    );
    expect(pct.discountAmount, 125);
    expect(pct.finalAmount, 875);

    final customLower = QueueEngine.computePricingBreakdown(
      subtotalAmount: 1000,
      discountType: DiscountType.custom,
      discountValue: 750,
    );
    expect(customLower.finalAmount, 750);
    expect(customLower.discountAmount, 250);

    final customHigher = QueueEngine.computePricingBreakdown(
      subtotalAmount: 1000,
      discountType: DiscountType.custom,
      discountValue: 1200,
    );
    expect(customHigher.finalAmount, 1200);
    expect(customHigher.discountAmount, -200);
  });

  test('v1.8: payAndCompleteCustomer settles all services in one combined bill', () async {
    final db = InMemoryDatabase();
    final controller = await AppController.initialize(db);
    await controller.registerOwner(
      name: 'Owner',
      phone: '9800000001',
      address: 'Main',
      pin: '1234',
      confirmPin: '1234',
      servesCustomers: false,
    );
    await controller.saveBusiness(
      name: 'Shop',
      location: 'Center',
      phone: '9800000000',
      openTime: '09:00',
      closeTime: '20:00',
      offDays: const [],
    );
    final cut = await controller.saveServiceNode(
      parentId: null,
      name: 'Haircut',
      hasChildren: false,
      samePrice: false,
      ownPrice: 400,
      timeType: ServiceTimeType.fixed,
      durationMin: 20,
    );
    final shave = await controller.saveServiceNode(
      parentId: null,
      name: 'Shave',
      hasChildren: false,
      samePrice: false,
      ownPrice: 200,
      timeType: ServiceTimeType.fixed,
      durationMin: 15,
    );
    final staff = await controller.saveStaff(
      name: 'Ravi',
      phone: '9800000011',
      providesAll: true,
    );
    await controller.goLive(ownerId: controller.owners.first.id, pin: '1234');

    final cust = await controller.registerCustomer(
      name: 'Aarav',
      serviceSelections: [
        QueueServiceSelection(serviceNodeId: cut.id, preferredStaffId: staff.id),
        QueueServiceSelection(serviceNodeId: shave.id, preferredStaffId: staff.id),
      ],
      now: monday10am,
    );
    expect(
      QueueEngine.computeCustomerSubtotal(
        customer: cust,
        allNodes: controller.serviceNodes,
      ),
      600,
    );

    await controller.startServiceSelection(
      customerId: cust.id,
      serviceIndex: 0,
      staffId: staff.id,
      now: monday10am,
    );
    await controller.completeServiceSelection(
      customerId: cust.id,
      serviceIndex: 0,
      now: monday10am.add(const Duration(minutes: 15)),
    );
    await controller.startServiceSelection(
      customerId: cust.id,
      serviceIndex: 1,
      staffId: staff.id,
      now: monday10am.add(const Duration(minutes: 15)),
    );
    await controller.completeServiceSelection(
      customerId: cust.id,
      serviceIndex: 1,
      now: monday10am.add(const Duration(minutes: 25)),
    );

    // Pay & complete once for both completed services with 10% off via QR
    final paid = await controller.payAndCompleteCustomer(
      customerId: cust.id,
      discountType: DiscountType.percent,
      discountValue: 10,
      paymentMethod: PaymentMethod.qr,
      paymentNote: 'Combo discount',
      now: monday10am.add(const Duration(minutes: 25)),
    );

    expect(paid.status, QueueStatus.done);
    expect(paid.paymentStatus, PaymentStatus.paid);
    expect(
      paid.effectiveServiceSelections.every((s) => s.status == QueueStatus.done),
      isTrue,
    );
    expect(paid.subtotalAmount, 600);
    expect(paid.discountAmount, 60);
    expect(paid.finalAmount, 540);
    expect(paid.paymentMethod, PaymentMethod.qr);
    expect(paid.paymentNote, 'Combo discount');
    expect(paid.actionLogs.last, contains('Paid 540 via QR / Online'));

    // Snapshot tracks paid today total & excludes from unpaid list
    final snap = controller.queueSnapshot(monday10am.add(const Duration(minutes: 30)));
    expect(snap.unpaidDoneCustomers, isEmpty);
    expect(snap.paidTodayCustomers.length, 1);
    expect(snap.paidTodayTotal, 540);

    // Double payment is blocked
    await expectLater(
      () => controller.payAndCompleteCustomer(
        customerId: cust.id,
        now: monday10am.add(const Duration(minutes: 31)),
      ),
      throwsA(isA<QueueException>()),
    );

    // Legacy done JSON without payment_status defaults to paid
    final legacyJson = paid.toJson()..remove('payment_status');
    final restored = QueueCustomer.fromJson(legacyJson);
    expect(restored.paymentStatus, PaymentStatus.paid);
  });

  test('v1.9: customer can register with photo only or name, but not neither', () async {
    final db = InMemoryDatabase();
    final controller = await AppController.initialize(db);
    await controller.registerOwner(
      name: 'Owner',
      phone: '9800000001',
      address: 'Main',
      pin: '1234',
      confirmPin: '1234',
      servesCustomers: false,
    );
    await controller.saveBusiness(
      name: 'Shop',
      location: 'Center',
      phone: '9800000000',
      openTime: '09:00',
      closeTime: '20:00',
      offDays: const [],
    );
    final cut = await controller.saveServiceNode(
      parentId: null,
      name: 'Haircut',
      hasChildren: false,
      samePrice: false,
      ownPrice: 300,
      timeType: ServiceTimeType.fixed,
      durationMin: 20,
    );
    await controller.saveStaff(
      name: 'Ravi',
      phone: '9800000011',
      providesAll: true,
    );
    await controller.goLive(ownerId: controller.owners.first.id, pin: '1234');

    // Neither name nor photo fails
    await expectLater(
      () => controller.registerCustomer(
        name: '   ',
        serviceSelections: [QueueServiceSelection(serviceNodeId: cut.id)],
        now: monday10am,
      ),
      throwsA(isA<QueueException>()),
    );

    // Photo only succeeds and defaults name to Photo Guest
    const samplePhoto = 'aGVsbG8=';
    final photoCust = await controller.registerCustomer(
      name: '',
      photoBase64: samplePhoto,
      serviceSelections: [QueueServiceSelection(serviceNodeId: cut.id)],
      now: monday10am,
    );
    expect(photoCust.name, QueueEngine.defaultPhotoGuestName);
    expect(photoCust.hasPhoto, isTrue);
    expect(photoCust.photoBase64, samplePhoto);

    // JSON round-trip preserves photo_base64
    final roundTrip = QueueCustomer.fromJson(photoCust.toJson());
    expect(roundTrip.photoBase64, samplePhoto);
    expect(roundTrip.hasPhoto, isTrue);

    // Clearing photo while keeping blank name is blocked
    await expectLater(
      () => controller.updateCustomer(
        customerId: photoCust.id,
        newName: '',
        clearPhoto: true,
        newSelections: [QueueServiceSelection(serviceNodeId: cut.id)],
        now: monday10am,
      ),
      throwsA(isA<QueueException>()),
    );

    // Adding a name and clearing photo succeeds
    final named = await controller.updateCustomer(
      customerId: photoCust.id,
      newName: 'Sita',
      clearPhoto: true,
      newSelections: [QueueServiceSelection(serviceNodeId: cut.id)],
      now: monday10am,
    );
    expect(named.name, 'Sita');
    expect(named.hasPhoto, isFalse);
  });

  test('SC-024: pay only for completed services and cancel remaining services', () async {
    final db = InMemoryDatabase();
    final controller = await AppController.initialize(db);
    await controller.registerOwner(
      name: 'Owner',
      phone: '9800000001',
      address: 'Main',
      pin: '1234',
      confirmPin: '1234',
      servesCustomers: false,
    );
    await controller.saveBusiness(
      name: 'Shop',
      location: 'Center',
      phone: '9800000000',
      openTime: '09:00',
      closeTime: '20:00',
      offDays: const [],
    );
    final cut = await controller.saveServiceNode(
      parentId: null,
      name: 'Haircut',
      hasChildren: false,
      samePrice: false,
      ownPrice: 400,
      timeType: ServiceTimeType.fixed,
      durationMin: 20,
    );
    final shave = await controller.saveServiceNode(
      parentId: null,
      name: 'Shave',
      hasChildren: false,
      samePrice: false,
      ownPrice: 200,
      timeType: ServiceTimeType.fixed,
      durationMin: 15,
    );
    final facial = await controller.saveServiceNode(
      parentId: null,
      name: 'Facial',
      hasChildren: false,
      samePrice: false,
      ownPrice: 500,
      timeType: ServiceTimeType.fixed,
      durationMin: 25,
    );
    final staff = await controller.saveStaff(
      name: 'Ravi',
      phone: '9800000011',
      providesAll: true,
    );
    await controller.goLive(ownerId: controller.owners.first.id, pin: '1234');

    // Customer A: Haircut Done (400), Shave Waiting (200), Facial Waiting (500)
    final custA = await controller.registerCustomer(
      name: 'Bikram',
      serviceSelections: [
        QueueServiceSelection(serviceNodeId: cut.id, preferredStaffId: staff.id),
        QueueServiceSelection(serviceNodeId: shave.id, preferredStaffId: staff.id),
        QueueServiceSelection(serviceNodeId: facial.id, preferredStaffId: staff.id),
      ],
      now: monday10am,
    );

    // Paying with 0 completed services is blocked
    await expectLater(
      () => controller.payAndCompleteCustomer(
        customerId: custA.id,
        now: monday10am,
      ),
      throwsA(isA<QueueException>()),
    );

    // Start & finish only Haircut
    await controller.startServiceSelection(
      customerId: custA.id,
      serviceIndex: 0,
      staffId: staff.id,
      now: monday10am,
    );
    await controller.completeServiceSelection(
      customerId: custA.id,
      serviceIndex: 0,
      now: monday10am.add(const Duration(minutes: 20)),
    );

    final afterCut = controller.queueCustomers.firstWhere((c) => c.id == custA.id);
    expect(
      QueueEngine.computeCustomerSubtotal(
        customer: afterCut,
        allNodes: controller.serviceNodes,
      ),
      1100,
    );
    expect(
      QueueEngine.computeCustomerSubtotal(
        customer: afterCut,
        allNodes: controller.serviceNodes,
        completedOnly: true,
      ),
      400,
    );

    // Wrong PIN or blank reason is rejected for cancelRemainingServicesWithPin
    await expectLater(
      () => controller.cancelRemainingServicesWithPin(
        customerId: custA.id,
        reason: '',
        ownerPin: '1234',
        now: monday10am.add(const Duration(minutes: 21)),
      ),
      throwsA(isA<QueueException>()),
    );
    await expectLater(
      () => controller.cancelRemainingServicesWithPin(
        customerId: custA.id,
        reason: 'Customer leaving early',
        ownerPin: '9999',
        now: monday10am.add(const Duration(minutes: 21)),
      ),
      throwsA(isA<QueueException>()),
    );

    // Valid PIN cancels Shave & Facial, moves to Ready to Pay with only Haircut (400)
    final canceled = await controller.cancelRemainingServicesWithPin(
      customerId: custA.id,
      reason: 'Customer leaving early',
      ownerPin: '1234',
      now: monday10am.add(const Duration(minutes: 22)),
    );
    expect(canceled.status, QueueStatus.done);
    expect(canceled.paymentStatus, PaymentStatus.unpaid);
    expect(canceled.effectiveServiceSelections.length, 1);
    expect(canceled.actionLogs.last, contains('Canceled 2 remaining service(s)'));

    final paidA = await controller.payAndCompleteCustomer(
      customerId: custA.id,
      paymentMethod: PaymentMethod.cash,
      now: monday10am.add(const Duration(minutes: 23)),
    );
    expect(paidA.subtotalAmount, 400);
    expect(paidA.finalAmount, 400);
    expect(paidA.paymentStatus, PaymentStatus.paid);

    // Customer B: directly calls payAndCompleteCustomer with 1 done + 1 waiting
    // -> charges ONLY completed service (400) and excludes waiting service (200)
    final custB = await controller.registerCustomer(
      name: 'Nabin',
      serviceSelections: [
        QueueServiceSelection(serviceNodeId: cut.id, preferredStaffId: staff.id),
        QueueServiceSelection(serviceNodeId: shave.id, preferredStaffId: staff.id),
      ],
      now: monday10am.add(const Duration(minutes: 30)),
    );
    await controller.startServiceSelection(
      customerId: custB.id,
      serviceIndex: 0,
      staffId: staff.id,
      now: monday10am.add(const Duration(minutes: 30)),
    );
    await controller.completeServiceSelection(
      customerId: custB.id,
      serviceIndex: 0,
      now: monday10am.add(const Duration(minutes: 50)),
    );
    final paidB = await controller.payAndCompleteCustomer(
      customerId: custB.id,
      paymentMethod: PaymentMethod.cash,
      now: monday10am.add(const Duration(minutes: 51)),
    );
    expect(paidB.subtotalAmount, 400);
    expect(paidB.finalAmount, 400);
    expect(paidB.effectiveServiceSelections.length, 1);
    expect(
      paidB.actionLogs.any((l) => l.contains('Removed 1 remaining service(s) at checkout')),
      isTrue,
    );
  });
}
