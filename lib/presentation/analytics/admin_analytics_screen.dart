import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../domain/models/models.dart';
import '../../domain/services/analytics_service.dart';

/// Offline-first Admin Analytics Dashboard:
/// - Total Revenue, Avg Ticket, Paid Customers, Pending Unpaid
/// - Performer of the Day (or period) with transparent 0–100 calculation
/// - Pure-Flutter revenue trend bar chart & payment method share bars
/// - Per-staff customers served, services completed, revenue & actual time taken
/// - Top services performance & operational insights (peak hour, wait time, funnel)
class AdminAnalyticsScreen extends StatefulWidget {
  const AdminAnalyticsScreen({super.key});

  @override
  State<AdminAnalyticsScreen> createState() => _AdminAnalyticsScreenState();
}

class _AdminAnalyticsScreenState extends State<AdminAnalyticsScreen> {
  AnalyticsRange _range = AnalyticsRange.today;

  String _formatMoney(num value) => value.round().toString();

  String _formatDuration(double? minutes) {
    if (minutes == null || minutes.isNaN || minutes <= 0) return '—';
    if (minutes < 1) return '${(minutes * 60).round()}s';
    if (minutes < 60) {
      return minutes % 1 == 0
          ? '${minutes.round()}m'
          : '${minutes.toStringAsFixed(1)}m';
    }
    final totalMin = minutes.round();
    final hrs = totalMin ~/ 60;
    final rem = totalMin % 60;
    return rem == 0 ? '${hrs}h' : '${hrs}h ${rem}m';
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final report = AnalyticsService.compute(
      range: _range,
      allCustomers: controller.queueCustomers,
      staffList: controller.staffList,
      serviceNodes: controller.serviceNodes,
    );

    final subtitle = report.startDate == null
        ? 'All recorded days'
        : (report.startDate == report.endDate
            ? report.endDate
            : '${report.startDate} → ${report.endDate}');

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Admin Analytics',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            Text(
              '${controller.business?.name ?? 'Store'} • $subtitle',
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF52605A)),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => controller.tickClock(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1160),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                // Range filter chips
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final r in AnalyticsRange.values)
                      ChoiceChip(
                        label: Text(r.label),
                        selected: _range == r,
                        onSelected: (_) => setState(() => _range = r),
                      ),
                  ],
                ),
                const SizedBox(height: 14),

                // Top KPI grid
                _buildKpiGrid(report),
                const SizedBox(height: 16),

                // Performer of the Day / Period spotlight
                _buildPerformerCard(report),
                const SizedBox(height: 16),

                // Revenue trend + Payment breakdown (responsive 2-col on wide)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final trend = _buildRevenueTrendCard(report);
                    final payments = _buildPaymentBreakdownCard(report);
                    if (constraints.maxWidth >= 820) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 3, child: trend),
                          const SizedBox(width: 14),
                          Expanded(flex: 2, child: payments),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        trend,
                        const SizedBox(height: 14),
                        payments,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),

                // Staff Performance Leaderboard
                _buildStaffLeaderboardCard(report),
                const SizedBox(height: 16),

                // Top Services + Operational Insights
                LayoutBuilder(
                  builder: (context, constraints) {
                    final servicesCard = _buildTopServicesCard(report);
                    final insightsCard = _buildOperationalInsightsCard(report);
                    if (constraints.maxWidth >= 820) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 3, child: servicesCard),
                          const SizedBox(width: 14),
                          Expanded(flex: 2, child: insightsCard),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        servicesCard,
                        const SizedBox(height: 14),
                        insightsCard,
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKpiGrid(AnalyticsReport report) {
    final cards = [
      _KpiTile(
        label: 'Total Revenue',
        value: _formatMoney(report.totalRevenue),
        subtext: report.totalDiscounts > 0
            ? 'Gross ${_formatMoney(report.grossSubtotal)} • -${_formatMoney(report.totalDiscounts)} disc'
            : '${report.totalServicesCompleted} service(s) completed',
        icon: Icons.payments_rounded,
        accent: const Color(0xFF0F766E),
      ),
      _KpiTile(
        label: 'Paid Customers',
        value: '${report.paidCustomersCount}',
        subtext: '${report.totalWalkIns} total walk-in(s)',
        icon: Icons.check_circle_outline_rounded,
        accent: const Color(0xFF027A48),
      ),
      _KpiTile(
        label: 'Avg Ticket',
        value: report.paidCustomersCount > 0
            ? _formatMoney(report.avgTicketValue)
            : '—',
        subtext: 'Per paid customer',
        icon: Icons.receipt_long_rounded,
        accent: const Color(0xFF155EEF),
      ),
      _KpiTile(
        label: 'Pending Unpaid',
        value: _formatMoney(report.pendingUnpaidAmount),
        subtext: report.unpaidDoneCount == 0
            ? 'All done orders settled'
            : '${report.unpaidDoneCount} ready to pay',
        icon: Icons.pending_actions_rounded,
        accent: report.pendingUnpaidAmount > 0
            ? const Color(0xFFB54708)
            : const Color(0xFF52605A),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 900
            ? 4
            : (constraints.maxWidth >= 520 ? 2 : 2);
        const spacing = 10.0;
        final itemWidth =
            (constraints.maxWidth - spacing * (cols - 1)) / cols;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final c in cards) SizedBox(width: itemWidth, child: c),
          ],
        );
      },
    );
  }

  Widget _buildPerformerCard(AnalyticsReport report) {
    final performer = report.performerOfPeriod;
    return Card(
      color: performer == null ? Colors.white : const Color(0xFFF0FDF9),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: performer == null
              ? const Color(0xFFE2E8E5)
              : const Color(0xFF99F6E4),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: performer == null
            ? Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F5F4),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.emoji_events_outlined,
                      color: Color(0xFF66756F),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'No performer data yet',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Complete and settle walk-in services to calculate scores.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF52605A),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F766E),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.emoji_events_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              report.range.periodTitle.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.7,
                                color: Color(0xFF0F766E),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              performer.staff.name,
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF102A26),
                              ),
                            ),
                            Text(
                              [
                                if ((performer.staff.staffCode ?? '')
                                    .isNotEmpty)
                                  performer.staff.staffCode!,
                                '${performer.customersServed} customer(s)',
                                '${performer.servicesCompleted} service(s)',
                                'Revenue ${_formatMoney(performer.roundedRevenue)}',
                                'Avg ${_formatDuration(performer.avgServiceMinutes)}',
                              ].join(' • '),
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Color(0xFF3E524B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F766E),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            Text(
                              performer.performanceScore.toStringAsFixed(0),
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                height: 1.0,
                              ),
                            ),
                            const Text(
                              '/ 100',
                              style: TextStyle(
                                fontSize: 10,
                                color: Color(0xFFCCFBF1),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: Color(0xFFCCFBF1)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _ScorePill(
                        label: 'Revenue',
                        points: performer.revenuePoints,
                        maxPoints: 40,
                      ),
                      _ScorePill(
                        label: 'Customers',
                        points: performer.customerPoints,
                        maxPoints: 25,
                      ),
                      _ScorePill(
                        label: 'Services',
                        points: performer.throughputPoints,
                        maxPoints: 15,
                      ),
                      _ScorePill(
                        label: performer.usedNeutralEfficiency
                            ? 'Speed (neutral)'
                            : 'Speed vs Est.',
                        points: performer.efficiencyPoints,
                        maxPoints: 20,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Score formula: Revenue 40% + Customers 25% + Services 15% + Time Efficiency 20% (clamped 0.5×–1.3× expected duration).',
                    style: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF52605A),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildRevenueTrendCard(AnalyticsReport report) {
    final buckets = report.revenueBuckets;
    final maxRev = buckets.fold<int>(0, (m, b) => b.revenue > m ? b.revenue : m);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              report.range == AnalyticsRange.today
                  ? 'Revenue by Hour'
                  : 'Revenue Trend',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              report.range == AnalyticsRange.today
                  ? 'Hourly settled checkout totals'
                  : 'Daily settled checkout totals',
              style: const TextStyle(fontSize: 12, color: Color(0xFF52605A)),
            ),
            const SizedBox(height: 16),
            if (buckets.isEmpty || maxRev == 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Text(
                    'No paid revenue recorded in this period.',
                    style: TextStyle(fontSize: 13, color: Color(0xFF66756F)),
                  ),
                ),
              )
            else
              SizedBox(
                height: 160,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final b in buckets)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (b.revenue > 0)
                                Text(
                                  _formatMoney(b.revenue),
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF0F766E),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.clip,
                                ),
                              const SizedBox(height: 4),
                              Container(
                                height: b.revenue > 0
                                    ? (b.revenue / maxRev * 112).clamp(8, 112)
                                    : 4,
                                decoration: BoxDecoration(
                                  color: b.revenue > 0
                                      ? const Color(0xFF0F766E)
                                      : const Color(0xFFE2E8E5),
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(6),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                b.label,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Color(0xFF52605A),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentBreakdownCard(AnalyticsReport report) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Payment Methods',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            const Text(
              'Share of settled revenue',
              style: TextStyle(fontSize: 12, color: Color(0xFF52605A)),
            ),
            const SizedBox(height: 14),
            if (report.paymentBreakdown.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Text(
                    'No payments yet.',
                    style: TextStyle(fontSize: 13, color: Color(0xFF66756F)),
                  ),
                ),
              )
            else
              for (final p in report.paymentBreakdown) ...[
                Row(
                  children: [
                    Icon(
                      _paymentIcon(p.method),
                      size: 16,
                      color: const Color(0xFF0F766E),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${p.method.label} (${p.count})',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      '${_formatMoney(p.amount)} • ${p.sharePercent.toStringAsFixed(0)}%',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF102A26),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: (p.sharePercent / 100).clamp(0.0, 1.0),
                    minHeight: 8,
                    backgroundColor: const Color(0xFFE6ECE9),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      Color(0xFF0F766E),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
          ],
        ),
      ),
    );
  }

  IconData _paymentIcon(PaymentMethod method) => switch (method) {
        PaymentMethod.cash => Icons.payments_outlined,
        PaymentMethod.qr => Icons.qr_code_2_rounded,
        PaymentMethod.card => Icons.credit_card_rounded,
        PaymentMethod.other => Icons.more_horiz_rounded,
      };

  Widget _buildStaffLeaderboardCard(AnalyticsReport report) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Staff Performance',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            const Text(
              'Customers served, attributed revenue (prorated after discounts), and actual time taken',
              style: TextStyle(fontSize: 12, color: Color(0xFF52605A)),
            ),
            const SizedBox(height: 14),
            if (report.staffStats.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Text(
                    'No active staff members found.',
                    style: TextStyle(fontSize: 13, color: Color(0xFF66756F)),
                  ),
                ),
              )
            else
              for (var i = 0; i < report.staffStats.length; i++) ...[
                _buildStaffRow(report.staffStats[i], rank: i + 1),
                if (i < report.staffStats.length - 1)
                  const Divider(height: 18, color: Color(0xFFE8EDEB)),
              ],
          ],
        ),
      ),
    );
  }

  Widget _buildStaffRow(StaffPerformanceStats s, {required int rank}) {
    final isTop = rank == 1 && s.servicesCompleted > 0;
    final speedLabel = s.efficiencyRatio == null
        ? '—'
        : '${s.efficiencyRatio!.toStringAsFixed(2)}×';
    final speedColor = s.efficiencyRatio == null
        ? const Color(0xFF66756F)
        : (s.efficiencyRatio! >= 1.0
            ? const Color(0xFF027A48)
            : const Color(0xFFB54708));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isTop
                    ? const Color(0xFF0F766E)
                    : const Color(0xFFF0F4F2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '#$rank',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isTop ? Colors.white : const Color(0xFF4D5B55),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.staff.name,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if ((s.staff.staffCode ?? '').isNotEmpty)
                    Text(
                      s.staff.staffCode!,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF52605A),
                      ),
                    ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _formatMoney(s.roundedRevenue),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F766E),
                  ),
                ),
                Text(
                  s.servicesCompleted > 0
                      ? 'Score ${s.performanceScore.toStringAsFixed(0)}/100'
                      : 'No completed work',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF52605A),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _MiniStatChip(
              label: 'Customers',
              value: '${s.customersServed}',
            ),
            _MiniStatChip(
              label: 'Services',
              value: '${s.servicesCompleted}',
            ),
            _MiniStatChip(
              label: 'Total Time',
              value: s.timedServicesCount > 0
                  ? _formatDuration(s.totalActiveMinutes)
                  : '—',
            ),
            _MiniStatChip(
              label: 'Avg / Service',
              value: _formatDuration(s.avgServiceMinutes),
            ),
            _MiniStatChip(
              label: 'Speed vs Est.',
              value: speedLabel,
              valueColor: speedColor,
            ),
            if (s.overridesHandled > 0)
              _MiniStatChip(
                label: 'Overrides',
                value: '${s.overridesHandled}',
                valueColor: const Color(0xFFB54708),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildTopServicesCard(AnalyticsReport report) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Top Services',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            const Text(
              'Ranked by attributed revenue & actual vs expected time',
              style: TextStyle(fontSize: 12, color: Color(0xFF52605A)),
            ),
            const SizedBox(height: 12),
            if (report.topServices.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Text(
                    'No completed services yet.',
                    style: TextStyle(fontSize: 13, color: Color(0xFF66756F)),
                  ),
                ),
              )
            else
              for (var i = 0; i < report.topServices.length; i++) ...[
                Builder(
                  builder: (_) {
                    final svc = report.topServices[i];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  svc.name,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${svc.completedCount} done • Avg ${_formatDuration(svc.avgActualMinutes)} (est. ${_formatDuration(svc.expectedMinutes)})',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF52605A),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            _formatMoney(svc.roundedRevenue),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF102A26),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                if (i < report.topServices.length - 1)
                  const Divider(height: 1, color: Color(0xFFE8EDEB)),
              ],
          ],
        ),
      ),
    );
  }

  Widget _buildOperationalInsightsCard(AnalyticsReport report) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Operational Insights',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            const Text(
              'Queue flow & demand patterns',
              style: TextStyle(fontSize: 12, color: Color(0xFF52605A)),
            ),
            const SizedBox(height: 12),
            _InsightRow(
              label: 'Peak Hour',
              value: report.peakHourLabel == null
                  ? '—'
                  : '${report.peakHourLabel} (${report.peakHourCount})',
            ),
            _InsightRow(
              label: 'Avg Wait Time',
              value: _formatDuration(report.avgWaitMinutes),
            ),
            _InsightRow(
              label: 'Completion Rate',
              value: report.totalWalkIns == 0
                  ? '—'
                  : '${report.completionRatePercent.toStringAsFixed(0)}%',
            ),
            _InsightRow(
              label: 'Active / Waiting / Hold',
              value:
                  '${report.activeCount} / ${report.waitingCount} / ${report.onHoldCount}',
            ),
            _InsightRow(
              label: 'Left Before Service',
              value: '${report.leftCount}',
            ),
            _InsightRow(
              label: 'Total Discounts',
              value: report.totalDiscounts > 0
                  ? '-${_formatMoney(report.totalDiscounts)}'
                  : '0',
            ),
            if (report.totalSurcharges > 0)
              _InsightRow(
                label: 'Custom Surcharges',
                value: '+${_formatMoney(report.totalSurcharges)}',
              ),
            _InsightRow(
              label: 'Staff Overrides',
              value: report.overrideCount == 0
                  ? '0'
                  : '${report.overrideCount}',
            ),
            if (report.topOverrideReason != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Top override reason: "${report.topOverrideReason}"',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF52605A),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.subtext,
    required this.icon,
    required this.accent,
  });

  final String label;
  final String value;
  final String subtext;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 17, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF52605A),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtext,
              style: const TextStyle(
                fontSize: 11.5,
                color: Color(0xFF66756F),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _ScorePill extends StatelessWidget {
  const _ScorePill({
    required this.label,
    required this.points,
    required this.maxPoints,
  });

  final String label;
  final double points;
  final int maxPoints;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFCCFBF1)),
      ),
      child: Text(
        '$label: ${points.toStringAsFixed(1)}/$maxPoints',
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: Color(0xFF0F766E),
        ),
      ),
    );
  }
}

class _MiniStatChip extends StatelessWidget {
  const _MiniStatChip({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F8F7),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8E5)),
      ),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: 11.5, color: Color(0xFF52605A)),
          children: [
            TextSpan(text: '$label: '),
            TextSpan(
              text: value,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: valueColor ?? const Color(0xFF102A26),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InsightRow extends StatelessWidget {
  const _InsightRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF52605A),
              ),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFF102A26),
            ),
          ),
        ],
      ),
    );
  }
}
