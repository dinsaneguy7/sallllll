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
  int _activeTab = 0; // 0=Overview, 1=Revenue, 2=Staff, 3=Attendance, 4=Services, 5=Micro Details
  String? _selectedStaffId;
  String? _selectedServiceId;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatMoney(num value) => value.round().toString();

  String _formatClock(DateTime? dt) {
    if (dt == null) return '—';
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final suffix = dt.hour < 12 ? 'AM' : 'PM';
    return '$h:$m $suffix';
  }

  String _formatVariance(double? diffMin) {
    if (diffMin == null) return '—';
    final absVal = diffMin.abs();
    final txt = _formatDuration(absVal);
    if (diffMin.abs() < 0.05) return 'On time';
    return diffMin > 0 ? '+$txt' : '-$txt';
  }

  Color _varianceColor(double? diffMin) {
    if (diffMin == null) return const Color(0xFF66756F);
    if (diffMin <= 0.5) return const Color(0xFF027A48);
    if (diffMin <= 5) return const Color(0xFFB54708);
    return const Color(0xFFB42318);
  }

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
            constraints: const BoxConstraints(maxWidth: 1240),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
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
                const SizedBox(height: 10),

                // 6 dedicated analytics headers
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SegmentedButton<int>(
                    segments: [
                      const ButtonSegment(
                        value: 0,
                        icon: Icon(Icons.dashboard_outlined, size: 16),
                        label: Text('Overview'),
                      ),
                      const ButtonSegment(
                        value: 1,
                        icon: Icon(Icons.payments_outlined, size: 16),
                        label: Text('Revenue'),
                      ),
                      const ButtonSegment(
                        value: 2,
                        icon: Icon(Icons.groups_outlined, size: 16),
                        label: Text('Staff'),
                      ),
                      const ButtonSegment(
                        value: 3,
                        icon: Icon(Icons.how_to_reg_outlined, size: 16),
                        label: Text('Attendance'),
                      ),
                      const ButtonSegment(
                        value: 4,
                        icon: Icon(Icons.content_cut_outlined, size: 16),
                        label: Text('Services'),
                      ),
                      ButtonSegment(
                        value: 5,
                        icon: const Icon(Icons.table_chart_outlined, size: 16),
                        label: Text(
                          'Micro (${report.executionLogs.length})',
                        ),
                      ),
                    ],
                    selected: {_activeTab},
                    onSelectionChanged: (selection) {
                      setState(() => _activeTab = selection.first);
                    },
                  ),
                ),
                const SizedBox(height: 14),

                if (_activeTab == 0) ...[
                  // 1. Overview
                  _buildKpiGrid(report),
                  const SizedBox(height: 16),
                  _buildPerformerCard(report),
                  const SizedBox(height: 16),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final payments = _buildPaymentBreakdownCard(report);
                      final insightsCard = _buildOperationalInsightsCard(report);
                      if (constraints.maxWidth >= 820) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: payments),
                            const SizedBox(width: 14),
                            Expanded(child: insightsCard),
                          ],
                        );
                      }
                      return Column(
                        children: [
                          payments,
                          const SizedBox(height: 14),
                          insightsCard,
                        ],
                      );
                    },
                  ),
                ] else if (_activeTab == 1) ...[
                  // 2. Revenue
                  _buildKpiGrid(report),
                  const SizedBox(height: 16),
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
                  _buildRevenueBucketsTable(report),
                ] else if (_activeTab == 2) ...[
                  // 3. Staff
                  _buildPerformerCard(report),
                  const SizedBox(height: 16),
                  _buildStaffLeaderboardCard(report),
                  const SizedBox(height: 16),
                  _buildStaffComparisonGraphs(report),
                ] else if (_activeTab == 3) ...[
                  // 4. Attendance
                  _buildAttendanceTab(
                    report: report,
                    staffList: controller.staffList,
                    attendanceLogs: controller.attendanceLogs,
                    business: controller.business,
                  ),
                ] else if (_activeTab == 4) ...[
                  // 5. Services
                  _buildTopServicesCard(report),
                  const SizedBox(height: 16),
                  _buildServiceTimingGraphs(report),
                ] else ...[
                  // 6. Micro Details
                  _buildMicroDetailsTab(report),
                ],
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

  Widget _buildRevenueBucketsTable(AnalyticsReport report) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              report.range == AnalyticsRange.today
                  ? 'Hourly Revenue Ledger'
                  : 'Daily Revenue Ledger',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            const Text(
              'Settled customer count and revenue per bucket',
              style: TextStyle(fontSize: 12, color: Color(0xFF52605A)),
            ),
            const SizedBox(height: 12),
            if (report.revenueBuckets.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text(
                    'No settled revenue buckets in this period.',
                    style: TextStyle(fontSize: 13, color: Color(0xFF66756F)),
                  ),
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  headingRowColor: WidgetStateProperty.all(
                    const Color(0xFFF2F6F4),
                  ),
                  columns: const [
                    DataColumn(label: Text('Period')),
                    DataColumn(label: Text('Paid Customers'), numeric: true),
                    DataColumn(label: Text('Revenue'), numeric: true),
                    DataColumn(label: Text('Avg Ticket'), numeric: true),
                  ],
                  rows: [
                    for (final b in report.revenueBuckets)
                      DataRow(
                        cells: [
                          DataCell(
                            Text(
                              b.label,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          DataCell(Text('${b.customerCount}')),
                          DataCell(
                            Text(
                              _formatMoney(b.revenue),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F766E),
                              ),
                            ),
                          ),
                          DataCell(
                            Text(
                              b.customerCount > 0
                                  ? _formatMoney(b.revenue / b.customerCount)
                                  : '—',
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAttendanceTab({
    required AnalyticsReport report,
    required List<Staff> staffList,
    required List<AttendanceLog> attendanceLogs,
    required Business? business,
  }) {
    var inCount = 0;
    var breakCount = 0;
    var leaveCount = 0;
    for (final s in staffList) {
      if (s.attendanceStatus == 'in') {
        inCount++;
      } else if (s.attendanceStatus == 'break') {
        breakCount++;
      } else {
        leaveCount++;
      }
    }

    final staffById = {for (final s in staffList) s.id: s};
    final filteredPunches = attendanceLogs.where((log) {
      if (report.startDate != null &&
          log.serviceDate.compareTo(report.startDate!) < 0) {
        return false;
      }
      return log.serviceDate.compareTo(report.endDate) <= 0;
    }).toList()
      ..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));

    DateTime? parseLocal(String raw) {
      try {
        return DateTime.parse(raw).toLocal();
      } catch (_) {
        return null;
      }
    }

    // Derive per-staff attendance activity + true punch timestamps.
    final rows = staffList.map((staff) {
      final logs = report.executionLogs
          .where((l) => l.staffId == staff.id)
          .toList();
      final punches = filteredPunches
          .where((p) => p.staffId == staff.id)
          .toList()
        ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));

      final daysActive = {
        ...logs.map((l) => l.serviceDate),
        ...punches.map((p) => p.serviceDate),
      }.length;

      DateTime? firstClockIn;
      DateTime? lastLeave;
      double totalBreakMinutes = 0;
      DateTime? openBreakStart;
      for (final p in punches) {
        final ts = parseLocal(p.recordedAt);
        if (ts == null) continue;
        if (p.status == 'in' && firstClockIn == null) {
          firstClockIn = ts;
        }
        if (p.status == 'leave') {
          lastLeave = ts;
        }
        if (p.status == 'break') {
          openBreakStart ??= ts;
        } else if (openBreakStart != null) {
          final diff = ts.difference(openBreakStart).inSeconds / 60.0;
          if (diff > 0 && diff <= 720) {
            totalBreakMinutes += diff;
          }
          openBreakStart = null;
        }
      }
      // If currently on break today, count elapsed break time up to now.
      if (openBreakStart != null && report.range == AnalyticsRange.today) {
        final diff = DateTime.now().difference(openBreakStart).inSeconds / 60.0;
        if (diff > 0 && diff <= 720) {
          totalBreakMinutes += diff;
        }
      }

      DateTime? firstStart;
      DateTime? lastEnd;
      double activeMinutes = 0;
      for (final log in logs) {
        if (log.startedAt != null &&
            (firstStart == null || log.startedAt!.isBefore(firstStart))) {
          firstStart = log.startedAt;
        }
        if (log.completedAt != null &&
            (lastEnd == null || log.completedAt!.isAfter(lastEnd))) {
          lastEnd = log.completedAt;
        }
        if (log.actualMinutes != null) {
          activeMinutes += log.actualMinutes!;
        }
      }

      double? workSpanMin;
      if (firstStart != null &&
          lastEnd != null &&
          lastEnd.isAfter(firstStart) &&
          report.range == AnalyticsRange.today) {
        workSpanMin = lastEnd.difference(firstStart).inSeconds / 60.0;
      }
      final double? idleMin = workSpanMin != null
          ? (workSpanMin - activeMinutes).clamp(0, workSpanMin)
          : null;
      final double? utilizationPct = (workSpanMin != null && workSpanMin > 0)
          ? (activeMinutes / workSpanMin * 100.0).clamp(0, 100)
          : null;

      final shiftText = staff.usesBusinessHours
          ? '${business?.openTime ?? '—'}–${business?.closeTime ?? '—'}'
          : '${staff.shiftStart ?? '—'}–${staff.shiftEnd ?? '—'}';

      return (
        staff: staff,
        shiftText: shiftText,
        daysActive: daysActive,
        punchCount: punches.length,
        firstClockIn: firstClockIn,
        lastLeave: lastLeave,
        totalBreakMinutes: totalBreakMinutes,
        servicesCount: logs.length,
        firstStart: firstStart,
        lastEnd: lastEnd,
        workSpanMin: workSpanMin,
        activeMinutes: activeMinutes,
        idleMin: idleMin,
        utilizationPct: utilizationPct,
      );
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Live Attendance Status KPIs
        LayoutBuilder(
          builder: (context, constraints) {
            const spacing = 10.0;
            final cols = constraints.maxWidth >= 700 ? 4 : 2;
            final itemWidth =
                (constraints.maxWidth - spacing * (cols - 1)) / cols;
            final tiles = [
              _KpiTile(
                label: 'Active Staff',
                value: '${staffList.length}',
                subtext: 'Total registered',
                icon: Icons.groups_outlined,
                accent: const Color(0xFF0F766E),
              ),
              _KpiTile(
                label: 'Marked In',
                value: '$inCount',
                subtext: 'Live current status',
                icon: Icons.check_circle_outline_rounded,
                accent: const Color(0xFF027A48),
              ),
              _KpiTile(
                label: 'On Break',
                value: '$breakCount',
                subtext: 'Temporarily away',
                icon: Icons.coffee_outlined,
                accent: const Color(0xFFB54708),
              ),
              _KpiTile(
                label: 'On Leave',
                value: '$leaveCount',
                subtext: 'Absent today',
                icon: Icons.event_busy_outlined,
                accent: const Color(0xFFB42318),
              ),
            ];
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final t in tiles) SizedBox(width: itemWidth, child: t),
              ],
            );
          },
        ),
        const SizedBox(height: 14),

        // Staff Attendance & Utilization Table
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Staff Attendance & Work Span',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Live In/Break/Leave status, scheduled shift, active days, first-to-last service span, hands-on time, and idle gap',
                  style: TextStyle(fontSize: 12, color: Color(0xFF52605A)),
                ),
                const SizedBox(height: 12),
                if (rows.isEmpty)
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
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      headingRowColor: WidgetStateProperty.all(
                        const Color(0xFFF2F6F4),
                      ),
                      columnSpacing: 16,
                      columns: const [
                        DataColumn(label: Text('Staff')),
                        DataColumn(label: Text('Live Status')),
                        DataColumn(label: Text('Shift')),
                        DataColumn(label: Text('Days Active'), numeric: true),
                        DataColumn(label: Text('Punches'), numeric: true),
                        DataColumn(label: Text('Clock In')),
                        DataColumn(label: Text('Break Total')),
                        DataColumn(label: Text('Last Leave')),
                        DataColumn(label: Text('Services'), numeric: true),
                        DataColumn(label: Text('First Start')),
                        DataColumn(label: Text('Last End')),
                        DataColumn(label: Text('Hands-On')),
                        DataColumn(label: Text('Idle Gap')),
                        DataColumn(label: Text('Utilization')),
                      ],
                      rows: [
                        for (final r in rows)
                          DataRow(
                            cells: [
                              DataCell(
                                Text(
                                  r.staff.staffCode == null
                                      ? r.staff.name
                                      : '${r.staff.name} (${r.staff.staffCode})',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              DataCell(
                                _AttendanceStatusBadge(
                                  status: r.staff.attendanceStatus,
                                ),
                              ),
                              DataCell(Text(r.shiftText)),
                              DataCell(Text('${r.daysActive}')),
                              DataCell(Text('${r.punchCount}')),
                              DataCell(Text(_formatClock(r.firstClockIn))),
                              DataCell(
                                Text(
                                  r.totalBreakMinutes > 0
                                      ? _formatDuration(r.totalBreakMinutes)
                                      : '—',
                                ),
                              ),
                              DataCell(Text(_formatClock(r.lastLeave))),
                              DataCell(Text('${r.servicesCount}')),
                              DataCell(Text(_formatClock(r.firstStart))),
                              DataCell(Text(_formatClock(r.lastEnd))),
                              DataCell(
                                Text(
                                  r.activeMinutes > 0
                                      ? _formatDuration(r.activeMinutes)
                                      : '—',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              DataCell(Text(_formatDuration(r.idleMin))),
                              DataCell(
                                Text(
                                  r.utilizationPct == null
                                      ? '—'
                                      : '${r.utilizationPct!.toStringAsFixed(0)}%',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: r.utilizationPct == null
                                        ? const Color(0xFF66756F)
                                        : (r.utilizationPct! >= 70
                                            ? const Color(0xFF027A48)
                                            : const Color(0xFFB54708)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                const Text(
                  'Historical clock-in / break / leave punch logs are recorded automatically whenever a staff member or owner changes attendance status (schema v1.10).',
                  style: TextStyle(
                    fontSize: 11,
                    color: Color(0xFF66756F),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Historical Attendance Punch Log Table
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Attendance Punch Log (${filteredPunches.length})',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Exact timestamped clock-in, break, and leave transitions recorded in this period',
                  style: TextStyle(fontSize: 12, color: Color(0xFF52605A)),
                ),
                const SizedBox(height: 12),
                if (filteredPunches.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Center(
                      child: Text(
                        'No attendance punches recorded in this period yet.',
                        style: TextStyle(fontSize: 13, color: Color(0xFF66756F)),
                      ),
                    ),
                  )
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      headingRowColor: WidgetStateProperty.all(
                        const Color(0xFFF2F6F4),
                      ),
                      columnSpacing: 16,
                      columns: const [
                        DataColumn(label: Text('Date')),
                        DataColumn(label: Text('Time')),
                        DataColumn(label: Text('Staff')),
                        DataColumn(label: Text('Previous')),
                        DataColumn(label: Text('New Status')),
                        DataColumn(label: Text('Source')),
                        DataColumn(label: Text('Note')),
                      ],
                      rows: [
                        for (final p in filteredPunches)
                          DataRow(
                            cells: [
                              DataCell(Text(p.serviceDate)),
                              DataCell(
                                Text(
                                  _formatClock(parseLocal(p.recordedAt)),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  staffById[p.staffId]?.name ?? p.staffId,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  p.previousStatus?.toUpperCase() ?? '—',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF66756F),
                                  ),
                                ),
                              ),
                              DataCell(
                                _AttendanceStatusBadge(status: p.status),
                              ),
                              DataCell(
                                Text(
                                  p.source,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              DataCell(Text(p.note ?? '—')),
                            ],
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Active Hands-On Utilization Graph (Today)
        if (report.range == AnalyticsRange.today)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Today\'s Hands-On Utilization',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Active service time as a percentage of each staff member\'s first-to-last service span',
                    style: TextStyle(fontSize: 12, color: Color(0xFF52605A)),
                  ),
                  const SizedBox(height: 14),
                  for (final r in rows) ...[
                    Row(
                      children: [
                        SizedBox(
                          width: 110,
                          child: Text(
                            r.staff.name,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: ((r.utilizationPct ?? 0) / 100)
                                  .clamp(0.0, 1.0),
                              minHeight: 14,
                              backgroundColor: const Color(0xFFE6ECE9),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                (r.utilizationPct ?? 0) >= 70
                                    ? const Color(0xFF027A48)
                                    : const Color(0xFF0F766E),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 52,
                          child: Text(
                            r.utilizationPct == null
                                ? '—'
                                : '${r.utilizationPct!.toStringAsFixed(0)}%',
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildStaffComparisonGraphs(AnalyticsReport report) {
    final maxStaffRev = report.staffStats.fold<double>(
      0,
      (m, s) => s.revenueAttributed > m ? s.revenueAttributed : m,
    );
    final maxStaffWork = report.staffStats.fold<int>(
      0,
      (m, s) {
        final localMax = s.servicesCompleted > s.customersServed
            ? s.servicesCompleted
            : s.customersServed;
        return localMax > m ? localMax : m;
      },
    );

    return Column(
      children: [
        // 1. Staff Revenue Comparison
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Staff Revenue Comparison',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Prorated settled revenue attributed to each staff member',
                  style: TextStyle(fontSize: 12, color: Color(0xFF52605A)),
                ),
                const SizedBox(height: 14),
                if (report.staffStats.isEmpty || maxStaffRev == 0)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'No settled staff revenue in this period.',
                        style: TextStyle(fontSize: 13, color: Color(0xFF66756F)),
                      ),
                    ),
                  )
                else
                  for (final s in report.staffStats) ...[
                    Row(
                      children: [
                        SizedBox(
                          width: 110,
                          child: Text(
                            s.staff.name,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: maxStaffRev > 0
                                  ? (s.revenueAttributed / maxStaffRev)
                                      .clamp(0.0, 1.0)
                                  : 0,
                              minHeight: 16,
                              backgroundColor: const Color(0xFFE6ECE9),
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                Color(0xFF0F766E),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 96,
                          child: Text(
                            '${_formatMoney(s.roundedRevenue)} (${report.totalRevenue > 0 ? ((s.revenueAttributed / report.totalRevenue) * 100).toStringAsFixed(0) : '0'}%)',
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 2. Staff Customers vs Services Dual Bar Graph
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Customers & Services per Staff',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Wrap(
                  spacing: 12,
                  children: [
                    _LegendDot(color: Color(0xFF155EEF), label: 'Customers'),
                    _LegendDot(
                      color: Color(0xFF0F766E),
                      label: 'Services Done',
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (report.staffStats.isEmpty || maxStaffWork == 0)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'No completed staff work in this period.',
                        style: TextStyle(fontSize: 13, color: Color(0xFF66756F)),
                      ),
                    ),
                  )
                else
                  for (final s in report.staffStats) ...[
                    Text(
                      s.staff.name,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    _LabeledBarRow(
                      label: 'Customers',
                      valueText: '${s.customersServed}',
                      fraction: maxStaffWork > 0
                          ? s.customersServed / maxStaffWork
                          : 0,
                      color: const Color(0xFF155EEF),
                    ),
                    const SizedBox(height: 4),
                    _LabeledBarRow(
                      label: 'Services',
                      valueText: '${s.servicesCompleted}',
                      fraction: maxStaffWork > 0
                          ? s.servicesCompleted / maxStaffWork
                          : 0,
                      color: const Color(0xFF0F766E),
                    ),
                    const SizedBox(height: 12),
                  ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildServiceTimingGraphs(AnalyticsReport report) {
    final timedServices = report.topServices
        .where((s) => s.avgActualMinutes != null || s.expectedMinutes != null)
        .toList();
    final maxSvcTime = timedServices.fold<double>(
      0,
      (m, s) {
        final a = s.avgActualMinutes ?? 0;
        final e = s.expectedMinutes ?? 0;
        final top = a > e ? a : e;
        return top > m ? top : m;
      },
    );
    final timedMatrix = report.staffServiceMatrix
        .where((m) => m.avgActualMinutes != null || m.expectedMinutes != null)
        .toList();
    final maxMatrixTime = timedMatrix.fold<double>(
      0,
      (m, row) {
        final a = row.avgActualMinutes ?? 0;
        final e = row.expectedMinutes ?? 0;
        final top = a > e ? a : e;
        return top > m ? top : m;
      },
    );

    return Column(
      children: [

        // 3. Actual vs Expected Service Time Comparison
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Actual vs Expected Time per Service',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Wrap(
                  spacing: 12,
                  children: [
                    _LegendDot(
                      color: Color(0xFF94A3B8),
                      label: 'Expected (Est.)',
                    ),
                    _LegendDot(
                      color: Color(0xFF027A48),
                      label: 'Actual (On time/Fast)',
                    ),
                    _LegendDot(
                      color: Color(0xFFB54708),
                      label: 'Actual (Over Est.)',
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (timedServices.isEmpty || maxSvcTime == 0)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'No timed services recorded yet.',
                        style: TextStyle(fontSize: 13, color: Color(0xFF66756F)),
                      ),
                    ),
                  )
                else
                  for (final svc in timedServices) ...[
                    Builder(
                      builder: (_) {
                        final isOver = svc.avgActualMinutes != null &&
                            svc.expectedMinutes != null &&
                            svc.avgActualMinutes! > svc.expectedMinutes! + 0.5;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${svc.name} (${svc.completedCount} done)',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            _LabeledBarRow(
                              label: 'Expected',
                              valueText: _formatDuration(svc.expectedMinutes),
                              fraction: maxSvcTime > 0
                                  ? (svc.expectedMinutes ?? 0) / maxSvcTime
                                  : 0,
                              color: const Color(0xFF94A3B8),
                            ),
                            const SizedBox(height: 4),
                            _LabeledBarRow(
                              label: 'Actual',
                              valueText: _formatDuration(svc.avgActualMinutes),
                              fraction: maxSvcTime > 0
                                  ? (svc.avgActualMinutes ?? 0) / maxSvcTime
                                  : 0,
                              color: isOver
                                  ? const Color(0xFFB54708)
                                  : const Color(0xFF027A48),
                            ),
                            const SizedBox(height: 12),
                          ],
                        );
                      },
                    ),
                  ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 4. Staff × Service Time Breakdown Graph
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Who Took What Time (Staff × Service)',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Average actual duration vs estimated duration for each staff-service pair',
                  style: TextStyle(fontSize: 12, color: Color(0xFF52605A)),
                ),
                const SizedBox(height: 14),
                if (timedMatrix.isEmpty || maxMatrixTime == 0)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'No staff-service timing data recorded yet.',
                        style: TextStyle(fontSize: 13, color: Color(0xFF66756F)),
                      ),
                    ),
                  )
                else
                  for (final row in timedMatrix) ...[
                    Builder(
                      builder: (_) {
                        final diff = row.varianceMinutes;
                        final barColor = _varianceColor(diff);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${row.staffName} • ${row.serviceName} (×${row.completedCount})',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${_formatDuration(row.avgActualMinutes)} / est. ${_formatDuration(row.expectedMinutes)}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: barColor,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(5),
                              child: LinearProgressIndicator(
                                value: maxMatrixTime > 0
                                    ? ((row.avgActualMinutes ?? 0) /
                                            maxMatrixTime)
                                        .clamp(0.0, 1.0)
                                    : 0,
                                minHeight: 11,
                                backgroundColor: const Color(0xFFE6ECE9),
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(barColor),
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                        );
                      },
                    ),
                  ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMicroDetailsTab(AnalyticsReport report) {
    final staffOptions = <String, String>{};
    for (final s in report.staffStats) {
      staffOptions[s.staff.id] = s.staff.name;
    }
    final serviceOptions = <String, String>{};
    for (final svc in report.topServices) {
      serviceOptions[svc.serviceNodeId] = svc.name;
    }

    final query = _searchQuery.trim().toLowerCase();

    final filteredMatrix = report.staffServiceMatrix.where((row) {
      if (_selectedStaffId != null && row.staffId != _selectedStaffId) {
        return false;
      }
      if (_selectedServiceId != null &&
          row.serviceNodeId != _selectedServiceId) {
        return false;
      }
      if (query.isNotEmpty) {
        final hay =
            '${row.staffName} ${row.staffCode ?? ''} ${row.serviceName}'
                .toLowerCase();
        if (!hay.contains(query)) return false;
      }
      return true;
    }).toList();

    final filteredLogs = report.executionLogs.where((log) {
      if (_selectedStaffId != null && log.staffId != _selectedStaffId) {
        return false;
      }
      if (_selectedServiceId != null &&
          log.serviceNodeId != _selectedServiceId) {
        return false;
      }
      if (query.isNotEmpty) {
        final hay =
            '${log.tokenCode} ${log.customerName} ${log.staffName} ${log.staffCode ?? ''} ${log.serviceName} ${log.overrideReason ?? ''}'
                .toLowerCase();
        if (!hay.contains(query)) return false;
      }
      return true;
    }).toList();

    final filteredRev = filteredLogs.fold<double>(
      0,
      (sum, r) => sum + r.allocatedRevenue,
    );
    final timedLogs =
        filteredLogs.where((r) => r.actualMinutes != null).toList();
    final avgMin = timedLogs.isEmpty
        ? null
        : timedLogs.fold<double>(0, (s, r) => s + r.actualMinutes!) /
            timedLogs.length;
    final fastestMin = timedLogs.isEmpty
        ? null
        : timedLogs
            .map((r) => r.actualMinutes!)
            .reduce((a, b) => a < b ? a : b);
    final slowestMin = timedLogs.isEmpty
        ? null
        : timedLogs
            .map((r) => r.actualMinutes!)
            .reduce((a, b) => a > b ? a : b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Filter controls card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Filter Micro Details',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 190,
                      child: DropdownButtonFormField<String?>(
                        initialValue: staffOptions.containsKey(_selectedStaffId)
                            ? _selectedStaffId
                            : null,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Staff',
                          isDense: true,
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('All Staff'),
                          ),
                          for (final e in staffOptions.entries)
                            DropdownMenuItem<String?>(
                              value: e.key,
                              child: Text(
                                e.value,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) => setState(() => _selectedStaffId = v),
                      ),
                    ),
                    SizedBox(
                      width: 210,
                      child: DropdownButtonFormField<String?>(
                        initialValue:
                            serviceOptions.containsKey(_selectedServiceId)
                                ? _selectedServiceId
                                : null,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Service',
                          isDense: true,
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('All Services'),
                          ),
                          for (final e in serviceOptions.entries)
                            DropdownMenuItem<String?>(
                              value: e.key,
                              child: Text(
                                e.value,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) =>
                            setState(() => _selectedServiceId = v),
                      ),
                    ),
                    SizedBox(
                      width: 240,
                      child: TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          labelText: 'Search token / customer / staff',
                          isDense: true,
                          prefixIcon: const Icon(Icons.search, size: 18),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close, size: 16),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                        ),
                        onChanged: (v) => setState(() => _searchQuery = v),
                      ),
                    ),
                    if (_selectedStaffId != null ||
                        _selectedServiceId != null ||
                        _searchQuery.isNotEmpty)
                      TextButton.icon(
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _selectedStaffId = null;
                            _selectedServiceId = null;
                            _searchQuery = '';
                          });
                        },
                        icon: const Icon(Icons.clear_all, size: 18),
                        label: const Text('Reset'),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _MiniStatChip(
                      label: 'Records',
                      value: '${filteredLogs.length}',
                    ),
                    _MiniStatChip(
                      label: 'Revenue',
                      value: _formatMoney(filteredRev),
                      valueColor: const Color(0xFF0F766E),
                    ),
                    _MiniStatChip(
                      label: 'Avg Time',
                      value: _formatDuration(avgMin),
                    ),
                    _MiniStatChip(
                      label: 'Fastest',
                      value: _formatDuration(fastestMin),
                      valueColor: const Color(0xFF027A48),
                    ),
                    _MiniStatChip(
                      label: 'Slowest',
                      value: _formatDuration(slowestMin),
                      valueColor: const Color(0xFFB54708),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Table 1: Staff × Service Matrix
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Staff × Service Summary Table',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Exact breakdown of which staff performed which service, count, average/min/max time vs estimate, and revenue',
                  style: TextStyle(fontSize: 12, color: Color(0xFF52605A)),
                ),
                const SizedBox(height: 12),
                if (filteredMatrix.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'No matching staff-service records.',
                        style: TextStyle(fontSize: 13, color: Color(0xFF66756F)),
                      ),
                    ),
                  )
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      headingRowColor: WidgetStateProperty.all(
                        const Color(0xFFF2F6F4),
                      ),
                      columnSpacing: 18,
                      columns: const [
                        DataColumn(label: Text('Staff')),
                        DataColumn(label: Text('Service')),
                        DataColumn(label: Text('Count'), numeric: true),
                        DataColumn(label: Text('Avg Time')),
                        DataColumn(label: Text('Min – Max')),
                        DataColumn(label: Text('Est.')),
                        DataColumn(label: Text('Diff vs Est.')),
                        DataColumn(label: Text('Revenue'), numeric: true),
                      ],
                      rows: [
                        for (final row in filteredMatrix)
                          DataRow(
                            cells: [
                              DataCell(
                                Text(
                                  row.staffCode == null
                                      ? row.staffName
                                      : '${row.staffName} (${row.staffCode})',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              DataCell(Text(row.serviceName)),
                              DataCell(Text('${row.completedCount}')),
                              DataCell(
                                Text(
                                  _formatDuration(row.avgActualMinutes),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  row.minActualMinutes == null
                                      ? '—'
                                      : '${_formatDuration(row.minActualMinutes)} – ${_formatDuration(row.maxActualMinutes)}',
                                ),
                              ),
                              DataCell(
                                Text(_formatDuration(row.expectedMinutes)),
                              ),
                              DataCell(
                                Text(
                                  _formatVariance(row.varianceMinutes),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: _varianceColor(row.varianceMinutes),
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  _formatMoney(row.roundedRevenue),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0F766E),
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Table 2: Exact Service Execution Log
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Exact Service Execution Log (${filteredLogs.length})',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Every individual completed service with timestamps, duration vs estimate, staff, payment status, and override reason',
                  style: TextStyle(fontSize: 12, color: Color(0xFF52605A)),
                ),
                const SizedBox(height: 12),
                if (filteredLogs.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'No completed service execution logs match these filters.',
                        style: TextStyle(fontSize: 13, color: Color(0xFF66756F)),
                      ),
                    ),
                  )
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      headingRowColor: WidgetStateProperty.all(
                        const Color(0xFFF2F6F4),
                      ),
                      columnSpacing: 16,
                      columns: const [
                        DataColumn(label: Text('Date')),
                        DataColumn(label: Text('Token')),
                        DataColumn(label: Text('Customer')),
                        DataColumn(label: Text('Service')),
                        DataColumn(label: Text('Staff')),
                        DataColumn(label: Text('Start')),
                        DataColumn(label: Text('End')),
                        DataColumn(label: Text('Taken')),
                        DataColumn(label: Text('Est.')),
                        DataColumn(label: Text('Diff')),
                        DataColumn(label: Text('Billed'), numeric: true),
                        DataColumn(label: Text('Payment')),
                        DataColumn(label: Text('Override')),
                      ],
                      rows: [
                        for (final log in filteredLogs)
                          DataRow(
                            cells: [
                              DataCell(Text(log.serviceDate)),
                              DataCell(
                                Text(
                                  log.tokenCode,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              DataCell(Text(log.customerName)),
                              DataCell(Text(log.serviceName)),
                              DataCell(Text(log.staffName)),
                              DataCell(Text(_formatClock(log.startedAt))),
                              DataCell(Text(_formatClock(log.completedAt))),
                              DataCell(
                                Text(
                                  _formatDuration(log.actualMinutes),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(_formatDuration(log.expectedMinutes)),
                              ),
                              DataCell(
                                Text(
                                  _formatVariance(log.varianceMinutes),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: _varianceColor(log.varianceMinutes),
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  log.paymentStatus == PaymentStatus.paid
                                      ? _formatMoney(log.roundedRevenue)
                                      : '${_formatMoney(log.rawPrice)}*',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color:
                                        log.paymentStatus == PaymentStatus.paid
                                            ? const Color(0xFF0F766E)
                                            : const Color(0xFFB54708),
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  log.paymentStatus == PaymentStatus.paid
                                      ? (log.paymentMethod?.label ?? 'Paid')
                                      : 'Unpaid',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color:
                                        log.paymentStatus == PaymentStatus.paid
                                            ? const Color(0xFF027A48)
                                            : const Color(0xFFB54708),
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  log.overrideReason ?? '—',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: log.overrideReason != null
                                        ? const Color(0xFFB54708)
                                        : const Color(0xFF66756F),
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                const Text(
                  '* Unpaid services show base list price until checkout settles final prorated amount.',
                  style: TextStyle(fontSize: 11, color: Color(0xFF66756F)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _AttendanceStatusBadge extends StatelessWidget {
  const _AttendanceStatusBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, bg, fg) = switch (status) {
      'in' => ('IN', const Color(0xFFECFDF3), const Color(0xFF027A48)),
      'break' => ('BREAK', const Color(0xFFFFFAEB), const Color(0xFFB54708)),
      _ => ('LEAVE', const Color(0xFFFEF3F2), const Color(0xFFB42318)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: Color(0xFF52605A)),
        ),
      ],
    );
  }
}

class _LabeledBarRow extends StatelessWidget {
  const _LabeledBarRow({
    required this.label,
    required this.valueText,
    required this.fraction,
    required this.color,
  });

  final String label;
  final String valueText;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 68,
          child: Text(
            label,
            style: const TextStyle(fontSize: 11.5, color: Color(0xFF52605A)),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: fraction.clamp(0.0, 1.0),
              minHeight: 11,
              backgroundColor: const Color(0xFFE6ECE9),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 52,
          child: Text(
            valueText,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
        ),
      ],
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
