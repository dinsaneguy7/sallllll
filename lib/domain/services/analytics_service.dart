import '../models/models.dart';
import 'queue_engine.dart';
import 'service_tree_service.dart';

enum AnalyticsRange { today, last7Days, last30Days, allTime }

extension AnalyticsRangeLabel on AnalyticsRange {
  String get label => switch (this) {
        AnalyticsRange.today => 'Today',
        AnalyticsRange.last7Days => '7 Days',
        AnalyticsRange.last30Days => '30 Days',
        AnalyticsRange.allTime => 'All Time',
      };

  String get periodTitle => switch (this) {
        AnalyticsRange.today => 'Performer of the Day',
        AnalyticsRange.last7Days => 'Top Performer (7 Days)',
        AnalyticsRange.last30Days => 'Top Performer (30 Days)',
        AnalyticsRange.allTime => 'Top Performer (All Time)',
      };
}

class RevenueBucket {
  const RevenueBucket({
    required this.label,
    required this.revenue,
    required this.customerCount,
  });

  final String label;
  final int revenue;
  final int customerCount;
}

class PaymentMethodSummary {
  const PaymentMethodSummary({
    required this.method,
    required this.amount,
    required this.count,
    required this.sharePercent,
  });

  final PaymentMethod method;
  final int amount;
  final int count;
  final double sharePercent;
}

class StaffPerformanceStats {
  const StaffPerformanceStats({
    required this.staff,
    required this.customersServed,
    required this.servicesCompleted,
    required this.revenueAttributed,
    required this.timedServicesCount,
    required this.totalActiveMinutes,
    required this.avgServiceMinutes,
    required this.expectedMinutesForTimed,
    required this.efficiencyRatio,
    required this.preferredMatches,
    required this.overridesHandled,
    required this.performanceScore,
    required this.revenuePoints,
    required this.customerPoints,
    required this.throughputPoints,
    required this.efficiencyPoints,
    required this.usedNeutralEfficiency,
  });

  final Staff staff;
  final int customersServed;
  final int servicesCompleted;
  final double revenueAttributed;
  final int timedServicesCount;
  final double totalActiveMinutes;
  final double? avgServiceMinutes;
  final double expectedMinutesForTimed;

  /// `expectedMinutes / actualMinutes`. > 1.0 means faster than expected,
  /// < 1.0 means slower than expected. `null` when no timed services exist.
  final double? efficiencyRatio;
  final int preferredMatches;
  final int overridesHandled;

  /// Weighted 0–100 score:
  /// - Revenue Contribution: 40 pts
  /// - Customers Served: 25 pts
  /// - Service Throughput: 15 pts
  /// - Time Efficiency: 20 pts
  final double performanceScore;
  final double revenuePoints;
  final double customerPoints;
  final double throughputPoints;
  final double efficiencyPoints;
  final bool usedNeutralEfficiency;

  int get roundedRevenue => revenueAttributed.round();
}

class ServicePerformanceStats {
  const ServicePerformanceStats({
    required this.serviceNodeId,
    required this.name,
    required this.completedCount,
    required this.revenue,
    required this.avgActualMinutes,
    required this.expectedMinutes,
  });

  final String serviceNodeId;
  final String name;
  final int completedCount;
  final double revenue;
  final double? avgActualMinutes;
  final double? expectedMinutes;

  int get roundedRevenue => revenue.round();
}

class ServiceExecutionRecord {
  const ServiceExecutionRecord({
    required this.serviceDate,
    required this.tokenCode,
    required this.customerName,
    required this.serviceNodeId,
    required this.serviceName,
    this.staffId,
    required this.staffName,
    this.staffCode,
    this.preferredStaffName,
    this.overrideReason,
    this.startedAt,
    this.completedAt,
    this.actualMinutes,
    this.expectedMinutes,
    required this.rawPrice,
    required this.allocatedRevenue,
    required this.paymentStatus,
    this.paymentMethod,
  });

  final String serviceDate;
  final String tokenCode;
  final String customerName;
  final String serviceNodeId;
  final String serviceName;
  final String? staffId;
  final String staffName;
  final String? staffCode;
  final String? preferredStaffName;
  final String? overrideReason;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final double? actualMinutes;
  final double? expectedMinutes;
  final int rawPrice;
  final double allocatedRevenue;
  final PaymentStatus paymentStatus;
  final PaymentMethod? paymentMethod;

  /// `actual - expected`: negative means faster than expected, positive means slower.
  double? get varianceMinutes => (actualMinutes != null && expectedMinutes != null)
      ? actualMinutes! - expectedMinutes!
      : null;

  int get roundedRevenue => allocatedRevenue.round();
}

class StaffServiceBreakdown {
  const StaffServiceBreakdown({
    required this.staffId,
    required this.staffName,
    this.staffCode,
    required this.serviceNodeId,
    required this.serviceName,
    required this.completedCount,
    required this.revenue,
    required this.timedCount,
    this.avgActualMinutes,
    this.minActualMinutes,
    this.maxActualMinutes,
    this.expectedMinutes,
  });

  final String staffId;
  final String staffName;
  final String? staffCode;
  final String serviceNodeId;
  final String serviceName;
  final int completedCount;
  final double revenue;
  final int timedCount;
  final double? avgActualMinutes;
  final double? minActualMinutes;
  final double? maxActualMinutes;
  final double? expectedMinutes;

  double? get varianceMinutes =>
      (avgActualMinutes != null && expectedMinutes != null)
          ? avgActualMinutes! - expectedMinutes!
          : null;

  int get roundedRevenue => revenue.round();
}

class AnalyticsReport {
  const AnalyticsReport({
    required this.range,
    required this.rangeLabel,
    required this.startDate,
    required this.endDate,
    required this.totalWalkIns,
    required this.paidCustomersCount,
    required this.unpaidDoneCount,
    required this.activeCount,
    required this.waitingCount,
    required this.onHoldCount,
    required this.leftCount,
    required this.totalRevenue,
    required this.grossSubtotal,
    required this.totalDiscounts,
    required this.totalSurcharges,
    required this.pendingUnpaidAmount,
    required this.avgTicketValue,
    required this.avgWaitMinutes,
    required this.peakHourLabel,
    required this.peakHourCount,
    required this.totalServicesCompleted,
    required this.overrideCount,
    required this.topOverrideReason,
    required this.paymentBreakdown,
    required this.revenueBuckets,
    required this.staffStats,
    required this.performerOfPeriod,
    required this.topServices,
    required this.completionRatePercent,
    this.executionLogs = const [],
    this.staffServiceMatrix = const [],
  });

  final AnalyticsRange range;
  final String rangeLabel;
  final String? startDate;
  final String endDate;

  final int totalWalkIns;
  final int paidCustomersCount;
  final int unpaidDoneCount;
  final int activeCount;
  final int waitingCount;
  final int onHoldCount;
  final int leftCount;

  final int totalRevenue;
  final int grossSubtotal;
  final int totalDiscounts;
  final int totalSurcharges;
  final int pendingUnpaidAmount;
  final double avgTicketValue;

  final double? avgWaitMinutes;
  final String? peakHourLabel;
  final int peakHourCount;

  final int totalServicesCompleted;
  final int overrideCount;
  final String? topOverrideReason;

  final List<PaymentMethodSummary> paymentBreakdown;
  final List<RevenueBucket> revenueBuckets;
  final List<StaffPerformanceStats> staffStats;
  final StaffPerformanceStats? performerOfPeriod;
  final List<ServicePerformanceStats> topServices;
  final double completionRatePercent;

  /// One detailed row per completed service (`SC-026`), sorted newest first.
  final List<ServiceExecutionRecord> executionLogs;

  /// Grouped Staff × Service summary matrix (`SC-026`).
  final List<StaffServiceBreakdown> staffServiceMatrix;
}

class _StaffServiceAccumulator {
  _StaffServiceAccumulator({
    required this.staffId,
    required this.staffName,
    this.staffCode,
    required this.serviceNodeId,
    required this.serviceName,
    this.expectedMinutes,
  });

  final String staffId;
  final String staffName;
  final String? staffCode;
  final String serviceNodeId;
  final String serviceName;
  final double? expectedMinutes;
  int completedCount = 0;
  double revenue = 0;
  int timedCount = 0;
  double totalActualMinutes = 0;
  double? minActualMinutes;
  double? maxActualMinutes;
}

class _StaffAccumulator {
  _StaffAccumulator(this.staff);

  final Staff staff;
  final Set<String> customerIds = {};
  int servicesCompleted = 0;
  double revenueAttributed = 0;
  int timedServicesCount = 0;
  double totalActiveMinutes = 0;
  double expectedMinutesForTimed = 0;
  int preferredMatches = 0;
  int overridesHandled = 0;
}

class _ServiceAccumulator {
  _ServiceAccumulator({
    required this.serviceNodeId,
    required this.name,
    required this.expectedMinutes,
  });

  final String serviceNodeId;
  final String name;
  final double? expectedMinutes;
  int completedCount = 0;
  double revenue = 0;
  int timedCount = 0;
  double totalActualMinutes = 0;
}

/// Pure, deterministic, offline-first analytics calculator.
/// Derives every revenue figure, service duration, staff attribution, and
/// Performer of the Day score directly from live `QueueCustomer` records.
class AnalyticsService {
  const AnalyticsService._();

  static DateTime? _parseIso(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      return DateTime.parse(raw).toLocal();
    } catch (_) {
      return null;
    }
  }

  static double? _expectedMinutes(ServiceNode? node) {
    if (node == null) return null;
    final range = ServiceTreeService.durationRange(node);
    if (range == null) return null;
    return (range.bestMin + range.worstMin) / 2.0;
  }

  static String _formatHourLabel(int hour) {
    final h = hour % 24;
    if (h == 0) return '12 AM';
    if (h < 12) return '$h AM';
    if (h == 12) return '12 PM';
    return '${h - 12} PM';
  }

  static String _shortDateLabel(String serviceDate) {
    final parts = serviceDate.split('-');
    if (parts.length != 3) return serviceDate;
    const months = [
      '',
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final m = int.tryParse(parts[1]) ?? 0;
    final d = int.tryParse(parts[2]) ?? 0;
    if (m < 1 || m > 12 || d <= 0) return serviceDate;
    return '${months[m]} $d';
  }

  static String _shortHourLabel(int hour) {
    final h = hour % 24;
    if (h == 0) return '12a';
    if (h < 12) return '${h}a';
    if (h == 12) return '12p';
    return '${h - 12}p';
  }

  static AnalyticsReport compute({
    required AnalyticsRange range,
    required List<QueueCustomer> allCustomers,
    required List<Staff> staffList,
    required List<ServiceNode> serviceNodes,
    DateTime? now,
  }) {
    final refNow = now ?? DateTime.now();
    final todayDate = DateTime(refNow.year, refNow.month, refNow.day);
    final endDateStr = QueueEngine.formatServiceDate(todayDate);

    String? startDateStr;
    switch (range) {
      case AnalyticsRange.today:
        startDateStr = endDateStr;
      case AnalyticsRange.last7Days:
        startDateStr = QueueEngine.formatServiceDate(
          todayDate.subtract(const Duration(days: 6)),
        );
      case AnalyticsRange.last30Days:
        startDateStr = QueueEngine.formatServiceDate(
          todayDate.subtract(const Duration(days: 29)),
        );
      case AnalyticsRange.allTime:
        startDateStr = null;
    }

    final filtered = allCustomers.where((c) {
      if (startDateStr == null) return true;
      return c.serviceDate.compareTo(startDateStr) >= 0 &&
          c.serviceDate.compareTo(endDateStr) <= 0;
    }).toList();

    final nodeById = {for (final n in serviceNodes) n.id: n};
    final staffById = {for (final s in staffList) s.id: s};
    final staffAccMap = <String, _StaffAccumulator>{
      for (final s in staffList) s.id: _StaffAccumulator(s),
    };
    final serviceAccMap = <String, _ServiceAccumulator>{};
    final executionLogs = <ServiceExecutionRecord>[];
    final staffServiceAccMap = <String, _StaffServiceAccumulator>{};

    var paidCustomersCount = 0;
    var unpaidDoneCount = 0;
    var activeCount = 0;
    var waitingCount = 0;
    var onHoldCount = 0;
    var leftCount = 0;

    var totalRevenue = 0;
    var grossSubtotal = 0;
    var totalDiscounts = 0;
    var totalSurcharges = 0;
    var pendingUnpaidAmount = 0;
    var totalServicesCompleted = 0;
    var overrideCount = 0;
    final overrideReasonCounts = <String, int>{};

    var waitMinutesSum = 0.0;
    var waitTimedCount = 0;
    final hourCounts = <int, int>{};

    final payAmountMap = <PaymentMethod, int>{
      for (final m in PaymentMethod.values) m: 0,
    };
    final payCountMap = <PaymentMethod, int>{
      for (final m in PaymentMethod.values) m: 0,
    };

    final revenueByDate = <String, ({int rev, int count})>{};
    final revenueByHour = <int, ({int rev, int count})>{};

    for (final customer in filtered) {
      switch (customer.status) {
        case QueueStatus.active:
          activeCount++;
        case QueueStatus.waiting:
          waitingCount++;
        case QueueStatus.onHold:
          onHoldCount++;
        case QueueStatus.left:
          leftCount++;
        case QueueStatus.buffering:
          activeCount++;
        case QueueStatus.done:
          if (customer.paymentStatus == PaymentStatus.paid) {
            paidCustomersCount++;
          } else {
            unpaidDoneCount++;
          }
      }

      // Peak hour based on registration time (captures actual walk-in demand).
      final regAt = _parseIso(customer.registeredAt);
      if (regAt != null) {
        hourCounts[regAt.hour] = (hourCounts[regAt.hour] ?? 0) + 1;
      }

      // Wait time: registration -> earliest service start (or customer startedAt).
      if (regAt != null) {
        DateTime? firstStart = _parseIso(customer.startedAt);
        for (final sel in customer.effectiveServiceSelections) {
          final selStart = _parseIso(sel.startedAt);
          if (selStart != null &&
              (firstStart == null || selStart.isBefore(firstStart))) {
            firstStart = selStart;
          }
        }
        if (firstStart != null) {
          final diffMin = firstStart.difference(regAt).inSeconds / 60.0;
          // Ignore negative or obviously corrupted >24h jumps.
          if (diffMin >= 0 && diffMin <= 1440) {
            waitMinutesSum += diffMin;
            waitTimedCount++;
          }
        }
      }

      final selections = customer.effectiveServiceSelections;
      final doneSelections =
          selections.where((s) => s.status == QueueStatus.done).toList();

      final isPaidDone = customer.status == QueueStatus.done &&
          customer.paymentStatus == PaymentStatus.paid;
      final isUnpaidDone = customer.status == QueueStatus.done &&
          customer.paymentStatus == PaymentStatus.unpaid;

      var customerFinal = 0;
      if (isPaidDone) {
        final computedSub = QueueEngine.computeCustomerSubtotal(
          customer: customer,
          allNodes: serviceNodes,
          completedOnly: true,
        );
        final sub = customer.subtotalAmount ?? computedSub;
        customerFinal = customer.finalAmount ?? sub;
        final disc = customer.discountAmount ?? (sub - customerFinal);

        totalRevenue += customerFinal;
        grossSubtotal += sub;
        if (disc > 0) {
          totalDiscounts += disc;
        } else if (disc < 0) {
          totalSurcharges += -disc;
        }

        final method = customer.paymentMethod ?? PaymentMethod.cash;
        payAmountMap[method] = (payAmountMap[method] ?? 0) + customerFinal;
        payCountMap[method] = (payCountMap[method] ?? 0) + 1;

        final prevDay = revenueByDate[customer.serviceDate];
        revenueByDate[customer.serviceDate] = (
          rev: (prevDay?.rev ?? 0) + customerFinal,
          count: (prevDay?.count ?? 0) + 1,
        );

        final paidAt = _parseIso(customer.paidAt) ??
            _parseIso(customer.completedAt) ??
            regAt;
        if (paidAt != null) {
          final prevHr = revenueByHour[paidAt.hour];
          revenueByHour[paidAt.hour] = (
            rev: (prevHr?.rev ?? 0) + customerFinal,
            count: (prevHr?.count ?? 0) + 1,
          );
        }
      } else if (isUnpaidDone) {
        pendingUnpaidAmount += QueueEngine.computeCustomerSubtotal(
          customer: customer,
          allNodes: serviceNodes,
          completedOnly: true,
        );
      }

      // Attribute each completed service to its staff member & service node.
      if (doneSelections.isNotEmpty) {
        final servicePrices = <int>[];
        var rawDoneSum = 0;
        for (final sel in doneSelections) {
          final node = nodeById[sel.serviceNodeId];
          final price = node == null
              ? 0
              : (ServiceTreeService.effectivePrice(serviceNodes, node) ?? 0);
          servicePrices.add(price);
          rawDoneSum += price;
        }

        for (var i = 0; i < doneSelections.length; i++) {
          final sel = doneSelections[i];
          final node = nodeById[sel.serviceNodeId];
          final rawPrice = servicePrices[i];

          // Prorate actual paid finalAmount fairly across completed services so
          // staff & service revenue sums exactly to Total Revenue.
          double allocatedRevenue = 0;
          if (isPaidDone) {
            if (rawDoneSum > 0) {
              allocatedRevenue = customerFinal * (rawPrice / rawDoneSum);
            } else {
              allocatedRevenue = customerFinal / doneSelections.length;
            }
          }

          // Track service metrics (count all completed services).
          totalServicesCompleted++;
          final svcAcc = serviceAccMap.putIfAbsent(
            sel.serviceNodeId,
            () => _ServiceAccumulator(
              serviceNodeId: sel.serviceNodeId,
              name: node?.name ?? 'Removed Service',
              expectedMinutes: _expectedMinutes(node),
            ),
          );
          svcAcc.completedCount++;
          svcAcc.revenue += allocatedRevenue;

          // Actual duration for this completed service.
          final selStart = _parseIso(sel.startedAt);
          final selEnd = _parseIso(sel.completedAt);
          double? actualMinutes;
          if (selStart != null && selEnd != null) {
            final diff = selEnd.difference(selStart).inSeconds / 60.0;
            // Accept realistic durations (>0 up to 12 hours).
            if (diff > 0 && diff <= 720) {
              actualMinutes = diff;
              svcAcc.timedCount++;
              svcAcc.totalActualMinutes += diff;
            }
          }

          // Track override stats.
          final hasOverride =
              sel.overrideReason != null && sel.overrideReason!.trim().isNotEmpty;
          if (hasOverride) {
            overrideCount++;
            final reason = sel.overrideReason!.trim();
            overrideReasonCounts[reason] =
                (overrideReasonCounts[reason] ?? 0) + 1;
          }

          // Staff attribution.
          final staffId = sel.assignedStaffId ?? customer.assignedStaffId;
          final assignedStaff = staffId == null ? null : staffById[staffId];
          final preferredStaff = sel.preferredStaffId == null
              ? null
              : staffById[sel.preferredStaffId!];
          final expMinutes = _expectedMinutes(node);

          // Micro-level execution log row (every completed service).
          executionLogs.add(
            ServiceExecutionRecord(
              serviceDate: customer.serviceDate,
              tokenCode: customer.tokenCode,
              customerName: customer.name,
              serviceNodeId: sel.serviceNodeId,
              serviceName: node?.name ?? 'Removed Service',
              staffId: staffId,
              staffName: assignedStaff?.name ?? 'Unassigned',
              staffCode: assignedStaff?.staffCode,
              preferredStaffName: preferredStaff?.name,
              overrideReason: hasOverride ? sel.overrideReason!.trim() : null,
              startedAt: selStart,
              completedAt: selEnd,
              actualMinutes: actualMinutes,
              expectedMinutes: expMinutes,
              rawPrice: rawPrice,
              allocatedRevenue: allocatedRevenue,
              paymentStatus: customer.paymentStatus,
              paymentMethod: customer.paymentMethod,
            ),
          );

          if (staffId != null && assignedStaff != null) {
            final acc = staffAccMap[staffId]!;
            acc.customerIds.add(customer.id);
            acc.servicesCompleted++;
            acc.revenueAttributed += allocatedRevenue;

            if (sel.preferredStaffId != null) {
              if (sel.preferredStaffId == staffId && !hasOverride) {
                acc.preferredMatches++;
              } else if (hasOverride) {
                acc.overridesHandled++;
              }
            }

            if (actualMinutes != null) {
              acc.timedServicesCount++;
              acc.totalActiveMinutes += actualMinutes;
              final exp = expMinutes ?? actualMinutes;
              acc.expectedMinutesForTimed += exp;
            }

            final matrixKey = '$staffId::${sel.serviceNodeId}';
            final matrixAcc = staffServiceAccMap.putIfAbsent(
              matrixKey,
              () => _StaffServiceAccumulator(
                staffId: staffId,
                staffName: assignedStaff.name,
                staffCode: assignedStaff.staffCode,
                serviceNodeId: sel.serviceNodeId,
                serviceName: node?.name ?? 'Removed Service',
                expectedMinutes: expMinutes,
              ),
            );
            matrixAcc.completedCount++;
            matrixAcc.revenue += allocatedRevenue;
            if (actualMinutes != null) {
              matrixAcc.timedCount++;
              matrixAcc.totalActualMinutes += actualMinutes;
              if (matrixAcc.minActualMinutes == null ||
                  actualMinutes < matrixAcc.minActualMinutes!) {
                matrixAcc.minActualMinutes = actualMinutes;
              }
              if (matrixAcc.maxActualMinutes == null ||
                  actualMinutes > matrixAcc.maxActualMinutes!) {
                matrixAcc.maxActualMinutes = actualMinutes;
              }
            }
          }
        }
      }
    }

    // Compute peak hour.
    int? peakHour;
    var peakHourCount = 0;
    hourCounts.forEach((hr, cnt) {
      if (cnt > peakHourCount) {
        peakHourCount = cnt;
        peakHour = hr;
      }
    });

    // Compute top override reason.
    String? topOverrideReason;
    var topOverrideCount = 0;
    overrideReasonCounts.forEach((reason, cnt) {
      if (cnt > topOverrideCount) {
        topOverrideCount = cnt;
        topOverrideReason = reason;
      }
    });

    // Build payment method breakdown (include all with amount/count > 0).
    final paymentBreakdown = <PaymentMethodSummary>[];
    for (final method in PaymentMethod.values) {
      final amt = payAmountMap[method] ?? 0;
      final cnt = payCountMap[method] ?? 0;
      if (cnt > 0 || amt > 0) {
        paymentBreakdown.add(
          PaymentMethodSummary(
            method: method,
            amount: amt,
            count: cnt,
            sharePercent:
                totalRevenue > 0 ? (amt / totalRevenue) * 100.0 : 0.0,
          ),
        );
      }
    }
    paymentBreakdown.sort((a, b) => b.amount.compareTo(a.amount));

    // Build revenue trend buckets.
    final revenueBuckets = <RevenueBucket>[];
    if (range == AnalyticsRange.today) {
      if (revenueByHour.isNotEmpty) {
        final hours = revenueByHour.keys.toList()..sort();
        final minHr = hours.first;
        final maxHr = hours.last;
        for (var h = minHr; h <= maxHr; h++) {
          final bucket = revenueByHour[h];
          revenueBuckets.add(
            RevenueBucket(
              label: _shortHourLabel(h),
              revenue: bucket?.rev ?? 0,
              customerCount: bucket?.count ?? 0,
            ),
          );
        }
      }
    } else if (range == AnalyticsRange.last7Days) {
      for (var i = 6; i >= 0; i--) {
        final dt = todayDate.subtract(Duration(days: i));
        final ds = QueueEngine.formatServiceDate(dt);
        final bucket = revenueByDate[ds];
        revenueBuckets.add(
          RevenueBucket(
            label: _shortDateLabel(ds),
            revenue: bucket?.rev ?? 0,
            customerCount: bucket?.count ?? 0,
          ),
        );
      }
    } else {
      final sortedDates = revenueByDate.keys.toList()..sort();
      final displayDates = sortedDates.length > 14
          ? sortedDates.sublist(sortedDates.length - 14)
          : sortedDates;
      for (final ds in displayDates) {
        final bucket = revenueByDate[ds];
        revenueBuckets.add(
          RevenueBucket(
            label: _shortDateLabel(ds),
            revenue: bucket?.rev ?? 0,
            customerCount: bucket?.count ?? 0,
          ),
        );
      }
    }

    // Normalize staff metrics for realistic 0–100 Performer score.
    double maxRevenue = 0;
    int maxCustomers = 0;
    int maxServices = 0;
    for (final acc in staffAccMap.values) {
      if (acc.revenueAttributed > maxRevenue) {
        maxRevenue = acc.revenueAttributed;
      }
      if (acc.customerIds.length > maxCustomers) {
        maxCustomers = acc.customerIds.length;
      }
      if (acc.servicesCompleted > maxServices) {
        maxServices = acc.servicesCompleted;
      }
    }

    final staffStats = <StaffPerformanceStats>[];
    for (final acc in staffAccMap.values) {
      final custCount = acc.customerIds.length;
      final svcCount = acc.servicesCompleted;
      final hasActivity = svcCount > 0;

      final avgMin = acc.timedServicesCount > 0
          ? acc.totalActiveMinutes / acc.timedServicesCount
          : null;
      final efficiency = (acc.timedServicesCount > 0 &&
              acc.totalActiveMinutes > 0 &&
              acc.expectedMinutesForTimed > 0)
          ? acc.expectedMinutesForTimed / acc.totalActiveMinutes
          : null;

      double revPts = 0;
      double custPts = 0;
      double thruPts = 0;
      double effPts = 0;
      var usedNeutralEff = false;

      if (hasActivity) {
        revPts = maxRevenue > 0 ? (acc.revenueAttributed / maxRevenue) * 40 : 0;
        custPts = maxCustomers > 0 ? (custCount / maxCustomers) * 25 : 0;
        thruPts = maxServices > 0 ? (svcCount / maxServices) * 15 : 0;

        if (efficiency != null) {
          // Clamp efficiency ratio into [0.5, 1.3] so rushing doesn't game score.
          final clamped = efficiency.clamp(0.5, 1.3);
          effPts = ((clamped - 0.5) / 0.8) * 20;
        } else {
          effPts = 10;
          usedNeutralEff = true;
        }
      }

      staffStats.add(
        StaffPerformanceStats(
          staff: acc.staff,
          customersServed: custCount,
          servicesCompleted: svcCount,
          revenueAttributed: acc.revenueAttributed,
          timedServicesCount: acc.timedServicesCount,
          totalActiveMinutes: acc.totalActiveMinutes,
          avgServiceMinutes: avgMin,
          expectedMinutesForTimed: acc.expectedMinutesForTimed,
          efficiencyRatio: efficiency,
          preferredMatches: acc.preferredMatches,
          overridesHandled: acc.overridesHandled,
          performanceScore: revPts + custPts + thruPts + effPts,
          revenuePoints: revPts,
          customerPoints: custPts,
          throughputPoints: thruPts,
          efficiencyPoints: effPts,
          usedNeutralEfficiency: usedNeutralEff,
        ),
      );
    }

    staffStats.sort((a, b) {
      final scoreCmp = b.performanceScore.compareTo(a.performanceScore);
      if (scoreCmp != 0) return scoreCmp;
      final revCmp = b.revenueAttributed.compareTo(a.revenueAttributed);
      if (revCmp != 0) return revCmp;
      return b.customersServed.compareTo(a.customersServed);
    });

    StaffPerformanceStats? performer;
    for (final s in staffStats) {
      if (s.servicesCompleted > 0) {
        performer = s;
        break;
      }
    }

    final topServices = serviceAccMap.values
        .map(
          (acc) => ServicePerformanceStats(
            serviceNodeId: acc.serviceNodeId,
            name: acc.name,
            completedCount: acc.completedCount,
            revenue: acc.revenue,
            avgActualMinutes: acc.timedCount > 0
                ? acc.totalActualMinutes / acc.timedCount
                : null,
            expectedMinutes: acc.expectedMinutes,
          ),
        )
        .toList()
      ..sort((a, b) {
        final revCmp = b.revenue.compareTo(a.revenue);
        if (revCmp != 0) return revCmp;
        return b.completedCount.compareTo(a.completedCount);
      });

    final totalWalkIns = filtered.length;
    final settledBase = paidCustomersCount + unpaidDoneCount + leftCount;
    final completionRate = settledBase > 0
        ? ((paidCustomersCount + unpaidDoneCount) / settledBase) * 100.0
        : (totalWalkIns > 0 ? 0.0 : 0.0);

    executionLogs.sort((a, b) {
      final at = a.completedAt ?? a.startedAt;
      final bt = b.completedAt ?? b.startedAt;
      if (at != null && bt != null) {
        final cmp = bt.compareTo(at);
        if (cmp != 0) return cmp;
      }
      final dateCmp = b.serviceDate.compareTo(a.serviceDate);
      if (dateCmp != 0) return dateCmp;
      return b.tokenCode.compareTo(a.tokenCode);
    });

    final staffServiceMatrix = staffServiceAccMap.values
        .map(
          (m) => StaffServiceBreakdown(
            staffId: m.staffId,
            staffName: m.staffName,
            staffCode: m.staffCode,
            serviceNodeId: m.serviceNodeId,
            serviceName: m.serviceName,
            completedCount: m.completedCount,
            revenue: m.revenue,
            timedCount: m.timedCount,
            avgActualMinutes: m.timedCount > 0
                ? m.totalActualMinutes / m.timedCount
                : null,
            minActualMinutes: m.minActualMinutes,
            maxActualMinutes: m.maxActualMinutes,
            expectedMinutes: m.expectedMinutes,
          ),
        )
        .toList()
      ..sort((a, b) {
        final staffCmp = a.staffName.compareTo(b.staffName);
        if (staffCmp != 0) return staffCmp;
        return b.completedCount.compareTo(a.completedCount);
      });

    return AnalyticsReport(
      range: range,
      rangeLabel: range.label,
      startDate: startDateStr,
      endDate: endDateStr,
      totalWalkIns: totalWalkIns,
      paidCustomersCount: paidCustomersCount,
      unpaidDoneCount: unpaidDoneCount,
      activeCount: activeCount,
      waitingCount: waitingCount,
      onHoldCount: onHoldCount,
      leftCount: leftCount,
      totalRevenue: totalRevenue,
      grossSubtotal: grossSubtotal,
      totalDiscounts: totalDiscounts,
      totalSurcharges: totalSurcharges,
      pendingUnpaidAmount: pendingUnpaidAmount,
      avgTicketValue:
          paidCustomersCount > 0 ? totalRevenue / paidCustomersCount : 0,
      avgWaitMinutes:
          waitTimedCount > 0 ? waitMinutesSum / waitTimedCount : null,
      peakHourLabel: peakHour == null ? null : _formatHourLabel(peakHour!),
      peakHourCount: peakHourCount,
      totalServicesCompleted: totalServicesCompleted,
      overrideCount: overrideCount,
      topOverrideReason: topOverrideReason,
      paymentBreakdown: paymentBreakdown,
      revenueBuckets: revenueBuckets,
      staffStats: staffStats,
      performerOfPeriod: performer,
      topServices: topServices,
      completionRatePercent: completionRate,
      executionLogs: executionLogs,
      staffServiceMatrix: staffServiceMatrix,
    );
  }
}
