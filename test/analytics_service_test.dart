import 'package:flutter_test/flutter_test.dart';
import 'package:kiosk_khata/domain/models/models.dart';
import 'package:kiosk_khata/domain/services/analytics_service.dart';

void main() {
  final now = DateTime(2026, 12, 30, 16, 0);

  const s1 = Staff(
    id: 'st_1',
    businessId: 'biz_1',
    name: 'Aarav',
    phone: '9800000001',
    staffCode: 'S-01',
    providesAll: true,
    createdAt: '2026-12-01T00:00:00Z',
    updatedAt: '2026-12-01T00:00:00Z',
  );
  const s2 = Staff(
    id: 'st_2',
    businessId: 'biz_1',
    name: 'Sita',
    phone: '9800000002',
    staffCode: 'S-02',
    providesAll: true,
    createdAt: '2026-12-01T00:00:00Z',
    updatedAt: '2026-12-01T00:00:00Z',
  );

  const haircut = ServiceNode(
    id: 'svc_hair',
    businessId: 'biz_1',
    name: 'Haircut',
    hasChildren: false,
    ownPrice: 400,
    timeType: ServiceTimeType.fixed,
    durationMin: 30,
  );
  const facial = ServiceNode(
    id: 'svc_facial',
    businessId: 'biz_1',
    name: 'Facial',
    hasChildren: false,
    ownPrice: 600,
    timeType: ServiceTimeType.fixed,
    durationMin: 40,
  );

  test('computes empty analytics report safely', () {
    final report = AnalyticsService.compute(
      range: AnalyticsRange.today,
      allCustomers: const [],
      staffList: const [s1, s2],
      serviceNodes: const [haircut, facial],
      now: now,
    );

    expect(report.totalRevenue, 0);
    expect(report.paidCustomersCount, 0);
    expect(report.performerOfPeriod, isNull);
    expect(report.paymentBreakdown, isEmpty);
    expect(report.revenueBuckets, isEmpty);
    expect(report.topServices, isEmpty);
  });

  test('prorates multi-service revenue, computes staff timing & performer', () {
    final c1 = QueueCustomer(
      id: 'c_1',
      businessId: 'biz_1',
      serviceDate: '2026-12-30',
      tokenNumber: 1,
      tokenCode: 'T-001',
      name: 'Ram',
      serviceNodeId: haircut.id,
      assignedStaffId: s1.id,
      serviceSelections: const [
        QueueServiceSelection(
          serviceNodeId: 'svc_hair',
          assignedStaffId: 'st_1',
          status: QueueStatus.done,
          startedAt: '2026-12-30T10:10:00',
          completedAt: '2026-12-30T10:35:00', // 25 min (expected 30)
        ),
        QueueServiceSelection(
          serviceNodeId: 'svc_facial',
          assignedStaffId: 'st_2',
          status: QueueStatus.done,
          startedAt: '2026-12-30T10:40:00',
          completedAt: '2026-12-30T11:30:00', // 50 min (expected 40)
        ),
      ],
      status: QueueStatus.done,
      paymentStatus: PaymentStatus.paid,
      subtotalAmount: 1000,
      discountType: DiscountType.fixed,
      discountValue: 100,
      discountAmount: 100,
      finalAmount: 900, // 400:600 ratio => 360 to Aarav, 540 to Sita
      paymentMethod: PaymentMethod.qr,
      registeredAt: '2026-12-30T10:00:00',
      startedAt: '2026-12-30T10:10:00',
      completedAt: '2026-12-30T11:30:00',
      paidAt: '2026-12-30T11:32:00',
      updatedAt: '2026-12-30T11:32:00',
    );

    final c2 = QueueCustomer(
      id: 'c_2',
      businessId: 'biz_1',
      serviceDate: '2026-12-30',
      tokenNumber: 2,
      tokenCode: 'T-002',
      name: 'Maya',
      serviceNodeId: haircut.id,
      assignedStaffId: s1.id,
      serviceSelections: const [
        QueueServiceSelection(
          serviceNodeId: 'svc_hair',
          assignedStaffId: 'st_1',
          status: QueueStatus.done,
          startedAt: '2026-12-30T10:50:00',
          completedAt: '2026-12-30T11:15:00', // 25 min (expected 30)
        ),
      ],
      status: QueueStatus.done,
      paymentStatus: PaymentStatus.paid,
      subtotalAmount: 400,
      discountType: DiscountType.none,
      discountValue: 0,
      discountAmount: 0,
      finalAmount: 400,
      paymentMethod: PaymentMethod.cash,
      registeredAt: '2026-12-30T10:45:00',
      startedAt: '2026-12-30T10:50:00',
      completedAt: '2026-12-30T11:15:00',
      paidAt: '2026-12-30T11:16:00',
      updatedAt: '2026-12-30T11:16:00',
    );

    final unpaid = QueueCustomer(
      id: 'c_3',
      businessId: 'biz_1',
      serviceDate: '2026-12-30',
      tokenNumber: 3,
      tokenCode: 'T-003',
      name: 'Bikash',
      serviceNodeId: haircut.id,
      assignedStaffId: s2.id,
      serviceSelections: const [
        QueueServiceSelection(
          serviceNodeId: 'svc_hair',
          assignedStaffId: 'st_2',
          status: QueueStatus.done,
          startedAt: '2026-12-30T12:00:00',
          completedAt: '2026-12-30T12:30:00',
        ),
      ],
      status: QueueStatus.done,
      paymentStatus: PaymentStatus.unpaid,
      registeredAt: '2026-12-30T11:55:00',
      updatedAt: '2026-12-30T12:30:00',
    );

    // Outside today (within 7 days)
    final oldPaid = QueueCustomer(
      id: 'c_old',
      businessId: 'biz_1',
      serviceDate: '2026-12-27',
      tokenNumber: 1,
      tokenCode: 'T-001',
      name: 'Older',
      serviceNodeId: facial.id,
      assignedStaffId: s2.id,
      serviceSelections: const [
        QueueServiceSelection(
          serviceNodeId: 'svc_facial',
          assignedStaffId: 'st_2',
          status: QueueStatus.done,
          startedAt: '2026-12-27T11:00:00',
          completedAt: '2026-12-27T11:40:00',
        ),
      ],
      status: QueueStatus.done,
      paymentStatus: PaymentStatus.paid,
      subtotalAmount: 600,
      finalAmount: 600,
      paymentMethod: PaymentMethod.cash,
      registeredAt: '2026-12-27T10:55:00',
      paidAt: '2026-12-27T11:42:00',
      updatedAt: '2026-12-27T11:42:00',
    );

    final today = AnalyticsService.compute(
      range: AnalyticsRange.today,
      allCustomers: [c1, c2, unpaid, oldPaid],
      staffList: const [s1, s2],
      serviceNodes: const [haircut, facial],
      now: now,
    );

    expect(today.totalRevenue, 1300);
    expect(today.grossSubtotal, 1400);
    expect(today.totalDiscounts, 100);
    expect(today.paidCustomersCount, 2);
    expect(today.unpaidDoneCount, 1);
    expect(today.pendingUnpaidAmount, 400);
    expect(today.avgTicketValue, 650);
    expect(today.peakHourLabel, '10 AM');
    expect(today.peakHourCount, 2);
    expect(today.avgWaitMinutes, closeTo(6.67, 0.05));

    final aarav = today.staffStats.firstWhere((s) => s.staff.id == 'st_1');
    final sita = today.staffStats.firstWhere((s) => s.staff.id == 'st_2');
    expect(aarav.customersServed, 2);
    expect(aarav.servicesCompleted, 2);
    expect(aarav.roundedRevenue, 760); // 360 + 400
    expect(aarav.avgServiceMinutes, closeTo(25.0, 0.01));
    expect(aarav.efficiencyRatio, closeTo(1.2, 0.01));

    expect(sita.customersServed, 2);
    expect(sita.servicesCompleted, 2);
    expect(sita.roundedRevenue, 540);
    expect(sita.avgServiceMinutes, closeTo(40.0, 0.01));

    // Attributed staff revenue sums exactly to totalRevenue.
    expect(aarav.roundedRevenue + sita.roundedRevenue, today.totalRevenue);

    // Aarav leads on revenue + speed efficiency => Performer of the Day.
    expect(today.performerOfPeriod?.staff.id, 'st_1');
    expect(today.performerOfPeriod!.performanceScore, greaterThan(90));

    // Micro-level execution logs & Staff × Service matrix (SC-026).
    expect(today.executionLogs.length, 4);
    final aaravHairMatrix = today.staffServiceMatrix.firstWhere(
      (m) => m.staffId == 'st_1' && m.serviceNodeId == 'svc_hair',
    );
    expect(aaravHairMatrix.completedCount, 2);
    expect(aaravHairMatrix.avgActualMinutes, closeTo(25.0, 0.01));
    expect(aaravHairMatrix.minActualMinutes, closeTo(25.0, 0.01));
    expect(aaravHairMatrix.maxActualMinutes, closeTo(25.0, 0.01));
    expect(aaravHairMatrix.varianceMinutes, closeTo(-5.0, 0.01));
    expect(aaravHairMatrix.roundedRevenue, 760);

    final sitaFacialMatrix = today.staffServiceMatrix.firstWhere(
      (m) => m.staffId == 'st_2' && m.serviceNodeId == 'svc_facial',
    );
    expect(sitaFacialMatrix.completedCount, 1);
    expect(sitaFacialMatrix.varianceMinutes, closeTo(10.0, 0.01));
    expect(sitaFacialMatrix.roundedRevenue, 540);

    // 7-day range includes oldPaid.
    final week = AnalyticsService.compute(
      range: AnalyticsRange.last7Days,
      allCustomers: [c1, c2, unpaid, oldPaid],
      staffList: const [s1, s2],
      serviceNodes: const [haircut, facial],
      now: now,
    );
    expect(week.totalRevenue, 1900);
    expect(week.revenueBuckets.length, 7);
  });
}
