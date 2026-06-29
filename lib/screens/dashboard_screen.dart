import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:geolocator/geolocator.dart';
import 'package:fl_chart/fl_chart.dart';
import 'dart:convert';
import '../services/api_service.dart';
import 'report_screen.dart';
import 'alerts_screen.dart';
import 'heatmap_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  int _currentIndex = 0;
  String _userName = 'User';
  String _userRole = 'user';

  List<dynamic> _verifiedSightings = [];
  List<dynamic> _alerts = [];
  Position? _currentPosition;
  Map<String, dynamic> _summaryStats = {};

  bool _isLoading = true;
  bool _isFirstLoad = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeData();
  }

  Future<void> _initializeData() async {
    await _getCurrentLocation();
    await _loadData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _loadData();
    }
  }

  Future<void> _getCurrentLocation() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.whileInUse || permission == LocationPermission.always) {
        final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.low);
        if (mounted) setState(() => _currentPosition = pos);
      }
    } catch (_) {}
  }

  Future<void> _loadData() async {
    if (!mounted) return;

    if (_isFirstLoad) {
      setState(() => _isLoading = true);
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final userStr = prefs.getString('user');
      if (userStr != null) {
        try {
          final user = jsonDecode(userStr);
          if (mounted) {
            setState(() {
              _userName = user['name'] ?? 'User';
              _userRole = user['role'] ?? 'user';
            });
          }
        } catch (_) {}
      }

      // ✅ Recent Sightings now comes from /alerts/recent
      // (RecentSightingResponse — carries species_reported,
      // ml_species_detected/confidence, condition, status, timestamp).
      // /alerts/all (AlertResponse) is kept only for the bell-icon badge
      // count, since that's the only thing it actually has the right
      // shape for.
      final results = await Future.wait([
        ApiService.getRecentSightings(),
        ApiService.getAlerts(),
        ApiService.getSummaryStats(),
      ]);

      final sightings = results[0] as List<dynamic>;
      final allAlerts = results[1] as List<dynamic>;
      final summary = results[2] as Map<String, dynamic>;

      if (mounted) {
        setState(() {
          _verifiedSightings = sightings;
          // Active alerts for the badge
          _alerts = allAlerts.where((a) => a['status'] == 'active').toList();
          _summaryStats = summary;
          _isLoading = false;
          _isFirstLoad = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSosDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(children: const [Icon(Icons.emergency, color: Colors.red), SizedBox(width: 8), Text('Contact SOS')]),
        content: const Text('Alert nearby authorities about an immediate concern?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () { Navigator.pop(context); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('SOS sent to authorities!'), backgroundColor: Colors.red)); },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade400, foregroundColor: Colors.white),
            child: const Text('Contact Now'),
          ),
        ],
      ),
    );
  }

  Color _conditionColor(String condition) {
    switch (condition.toLowerCase()) {
      case 'rage': return Colors.red;
      case 'injured': return Colors.blue;
      case 'poached': return Colors.yellow.shade700;
      default: return Colors.green;
    }
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'verified': case 'active': return Colors.green;
      case 'critical': return Colors.red;
      case 'high': return Colors.orange;
      case 'medium': return Colors.yellow.shade700;
      case 'suspicious': return Colors.red;
      case 'rejected': return Colors.grey;
      default: return Colors.orange;
    }
  }

  String _timeAgo(String? timestamp) {
    if (timestamp == null) return '';
    try {
      final dt = DateTime.parse(timestamp);
      final diff = DateTime.now().difference(dt);
      if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
      if (diff.inHours < 24) return '${diff.inHours}h ago';
      return '${diff.inDays}d ago';
    } catch (_) { return ''; }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFF2D6A4F), elevation: 0, automaticallyImplyLeading: false,
        title: const Row(children: [Icon(Icons.pets, color: Colors.white, size: 22), SizedBox(width: 8), Text("WILD SENTINEL", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16, letterSpacing: 1))]),
        actions: [
          Stack(
            children: [
              IconButton(icon: const Icon(Icons.notifications_outlined, color: Colors.white, size: 26), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AlertsScreen())).then((_) => _loadData())),
              if (_alerts.isNotEmpty)
                Positioned(right: 6, top: 6, child: Container(width: 18, height: 18, decoration: BoxDecoration(color: Colors.red, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)), child: Center(child: Text('${_alerts.length}', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold))))),
            ],
          ),
          IconButton(icon: Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), shape: BoxShape.circle), child: const Icon(Icons.emergency, color: Colors.white, size: 18)), tooltip: 'Contact SOS', onPressed: _showSosDialog),
          GestureDetector(onTap: () => Navigator.pushNamed(context, '/settings'), child: Container(margin: const EdgeInsets.only(right: 12), child: const CircleAvatar(radius: 16, backgroundColor: Color(0xFF40916C), child: Icon(Icons.person, color: Colors.white, size: 18)))),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF2D6A4F)))
          : RefreshIndicator(
        onRefresh: _loadData, color: const Color(0xFF2D6A4F),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _buildKpiSection(),
                const SizedBox(height: 24),

                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  const Text("Recent Sightings", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1B1B1B))),
                  // ✅ Heatmap button restored
                  TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HeatmapScreen())), child: const Text("VIEW HEATMAP", style: TextStyle(color: Color(0xFF2D6A4F), fontSize: 12, fontWeight: FontWeight.w600))),
                ]),
                const SizedBox(height: 8),

                if (_verifiedSightings.isEmpty) _buildPendingState() else ..._verifiedSightings.map((r) => _buildSightingCard(r)),
              ]),
            ),
          ]),
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex, selectedItemColor: const Color(0xFF2D6A4F), unselectedItemColor: Colors.grey, backgroundColor: Colors.white, elevation: 8, type: BottomNavigationBarType.fixed, selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 11),
        onTap: (i) {
          if (i == 1) Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportScreen())).then((_) => _loadData());
          else if (i == 2) Navigator.push(context, MaterialPageRoute(builder: (_) => const AlertsScreen())).then((_) => _loadData());
          else if (i == 3) Navigator.pushNamed(context, '/settings');
          else setState(() => _currentIndex = i);
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.dashboard_outlined), activeIcon: Icon(Icons.dashboard), label: 'Dashboard'),
          BottomNavigationBarItem(icon: Icon(Icons.add_circle_outline), activeIcon: Icon(Icons.add_circle), label: 'Report'),
          BottomNavigationBarItem(icon: Icon(Icons.notifications_outlined), activeIcon: Icon(Icons.notifications), label: 'Alerts'),
          BottomNavigationBarItem(icon: Icon(Icons.settings_outlined), activeIcon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }

  // ── Wildlife Report Overview (app-wide usage statistics) ───────────────────
  Widget _buildKpiSection() {
    final totalReports = (_summaryStats['total_reports'] ?? 0) as int;
    final breakdown = (_summaryStats['condition_breakdown'] ?? {}) as Map<String, dynamic>;
    final speciesList = (_summaryStats['species_breakdown'] ?? []) as List<dynamic>;

    final normal = (breakdown['normal'] ?? 0) as int;
    final injured = (breakdown['injured'] ?? 0) as int;
    final rage = (breakdown['rage'] ?? 0) as int;
    final poached = (breakdown['poached'] ?? 0) as int;
    final conditionTotal = normal + injured + rage + poached;

    // Verification Pipeline — 4 independent counts, shown as its own donut.
    final aiVerified = (_summaryStats['ai_verified_total'] ?? 0) as int;
    final aiFlagged = (_summaryStats['ai_flagged_total'] ?? 0) as int;
    final adminVerified = (_summaryStats['verified_total'] ?? 0) as int;
    final adminRejected = (_summaryStats['rejected_total'] ?? 0) as int;
    final verificationTotal = aiVerified + aiFlagged + adminVerified + adminRejected;

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // ── Header: title + plain-text total, no boxed card ───────────────
        Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Expanded(
            child: Text("Wildlife Report Overview", style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF1B1B1B))),
          ),
        ]),
        const SizedBox(height: 2),
        Text(
          totalReports == 0 ? 'No reports submitted yet' : '$totalReports reports submitted to date',
          style: const TextStyle(fontSize: 12.5, color: Color(0xFF7A8C82)),
        ),

        const SizedBox(height: 18),

        // ── Two donuts side by side: Condition (left) + Verification     ──
        // Pipeline (right). Each has its own legend stacked directly
        // beneath it, so the numbers always sit under the chart they
        // belong to rather than being mixed into one combined list.
        // The two donuts use DIFFERENT palettes on purpose — they answer
        // different questions (what kind of sighting vs. how it was
        // verified) and shouldn't be visually confused with each other.
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _buildDonutWithLegend(
                total: totalReports,
                emptyHint: 'Stats will appear once reports come in',
                isEmpty: conditionTotal == 0,
                sections: [
                  if (normal > 0) PieChartSectionData(value: normal.toDouble(), color: const Color(0xFF2D6A4F), title: '', radius: 22),
                  if (injured > 0) PieChartSectionData(value: injured.toDouble(), color: const Color(0xFF3F7CAC), title: '', radius: 22),
                  if (rage > 0) PieChartSectionData(value: rage.toDouble(), color: const Color(0xFFCC3333), title: '', radius: 22),
                  if (poached > 0) PieChartSectionData(value: poached.toDouble(), color: const Color(0xFFD08A3E), title: '', radius: 22),
                ],
                legendItems: [
                  _LegendItem('Normal', normal, const Color(0xFF2D6A4F)),
                  _LegendItem('Injured', injured, const Color(0xFF3F7CAC)),
                  _LegendItem('Rage', rage, const Color(0xFFCC3333)),
                  _LegendItem('Poached', poached, const Color(0xFFD08A3E)),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildSolidPieWithLegend(
                isEmpty: verificationTotal == 0,
                emptyHint: 'No reports yet',
                // Distinct palette from the condition donut — teal /
                // mustard / indigo / maroon, so the two charts never
                // read as the same kind of data at a glance.
                sections: [
                  if (aiVerified > 0) PieChartSectionData(value: aiVerified.toDouble(), color: const Color(0xFF1B7A7A), title: '', radius: 50),
                  if (aiFlagged > 0) PieChartSectionData(value: aiFlagged.toDouble(), color: const Color(0xFFC9A227), title: '', radius: 50),
                  if (adminVerified > 0) PieChartSectionData(value: adminVerified.toDouble(), color: const Color(0xFF5B5BA8), title: '', radius: 50),
                  if (adminRejected > 0) PieChartSectionData(value: adminRejected.toDouble(), color: const Color(0xFF8C3B4A), title: '', radius: 50),
                ],
                legendItems: [
                  _LegendItem('AI Verified', aiVerified, const Color(0xFF1B7A7A)),
                  _LegendItem('AI Low Match', aiFlagged, const Color(0xFFC9A227)),
                  _LegendItem('Admin Approved', adminVerified, const Color(0xFF5B5BA8)),
                  _LegendItem('Dismissed', adminRejected, const Color(0xFF8C3B4A)),
                ],
              ),
            ),
          ],
        ),

        // ── Species breakdown — ranked bar chart ──────────────────────────
        if (speciesList.isNotEmpty) ...[
          const SizedBox(height: 18),
          const Divider(height: 1, color: Color(0xFFEFF1EF)),
          const SizedBox(height: 14),
          const Text("ANIMALS REPORTED", style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF7A8C82), letterSpacing: 1)),
          const SizedBox(height: 12),
          _buildSpeciesBarChart(speciesList),
        ],
      ]),
    );
  }

  // ✅ One donut + its own legend stacked directly underneath — used for
  // BOTH the Condition chart and the Verification Pipeline chart, so
  // each lives in a self-contained column and the two never blend
  // together visually despite sitting side by side in the same row.
  Widget _buildDonutWithLegend({
    required int total,
    required String emptyHint,
    required bool isEmpty,
    required List<PieChartSectionData> sections,
    required List<_LegendItem> legendItems,
  }) {
    if (isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: Column(children: [
            Icon(Icons.bar_chart_rounded, size: 32, color: Colors.grey.shade300),
            const SizedBox(height: 8),
            Text(emptyHint, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade500, fontSize: 11.5)),
          ]),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: SizedBox(
            width: 110, height: 110,
            child: Stack(alignment: Alignment.center, children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 3,
                  centerSpaceRadius: 34,
                  startDegreeOffset: -90,
                  sections: sections,
                ),
              ),
              Column(mainAxisSize: MainAxisSize.min, children: [
                Text('$total', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Color(0xFF1B1B1B))),
                const Text('total', style: TextStyle(fontSize: 9.5, color: Color(0xFF9AA59E), fontWeight: FontWeight.w600)),
              ]),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        ...legendItems.map((item) => Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: _buildLegendRow(item.label, item.count, item.color),
        )),
      ],
    );
  }

  // ✅ Solid pie chart (no center hole, no total number) — used only for
  // the Verification Pipeline chart, so it reads visually distinct from
  // the Condition donut next to it, per request.
  Widget _buildSolidPieWithLegend({
    required bool isEmpty,
    required String emptyHint,
    required List<PieChartSectionData> sections,
    required List<_LegendItem> legendItems,
  }) {
    if (isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: Column(children: [
            Icon(Icons.pie_chart_outline_rounded, size: 32, color: Colors.grey.shade300),
            const SizedBox(height: 8),
            Text(emptyHint, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade500, fontSize: 11.5)),
          ]),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: SizedBox(
            width: 110, height: 110,
            child: PieChart(
              PieChartData(
                sectionsSpace: 2,
                centerSpaceRadius: 0,
                startDegreeOffset: -90,
                sections: sections,
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        ...legendItems.map((item) => Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: _buildLegendRow(item.label, item.count, item.color),
        )),
      ],
    );
  }

  Widget _buildLegendRow(String label, int count, Color color) {
    return Row(children: [
      Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 8),
      Expanded(child: Text(label, style: const TextStyle(fontSize: 12.5, color: Color(0xFF1B1B1B)))),
      Text('$count', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: color)),
    ]);
  }

  // ✅ Ranked horizontal bar chart, one bar per species — handles long
  // animal names (e.g. "pelecaniformes") far better than vertical bars
  // would. Shows the top 6 species by report count; "+N more species"
  // note covers the long tail without cluttering the card.
  Widget _buildSpeciesBarChart(List<dynamic> speciesList) {
    final top = speciesList.take(6).toList();
    final maxCount = top.isEmpty ? 1 : (top.first['count'] as int);
    final remaining = speciesList.length - top.length;

    const barColors = [
      Color(0xFF2D6A4F), Color(0xFF3F7CAC), Color(0xFFD08A3E),
      Color(0xFF6B5B95), Color(0xFFCC3333), Color(0xFF4F8A8B),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...List.generate(top.length, (i) {
          final entry = top[i];
          final name = _capitalize((entry['species'] ?? 'Unknown').toString());
          final count = (entry['count'] ?? 0) as int;
          final fraction = maxCount == 0 ? 0.0 : count / maxCount;
          final color = barColors[i % barColors.length];

          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              SizedBox(
                width: 78,
                child: Text(name, style: const TextStyle(fontSize: 12, color: Color(0xFF1B1B1B), fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: fraction,
                    minHeight: 14,
                    backgroundColor: const Color(0xFFF1F3F1),
                    valueColor: AlwaysStoppedAnimation(color),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(width: 24, child: Text('$count', textAlign: TextAlign.end, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color))),
            ]),
          );
        }),
        if (remaining > 0)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text('+$remaining more species reported', style: const TextStyle(fontSize: 11, color: Color(0xFF9AA59E))),
          ),
      ],
    );
  }

  String _capitalize(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  Widget _buildPendingState() {
    return Container(padding: const EdgeInsets.all(24), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)), child: const Center(child: Column(children: [Icon(Icons.nature_people_outlined, size: 48, color: Colors.grey), SizedBox(height: 8), Text("No verified sightings yet", style: TextStyle(color: Colors.grey, fontWeight: FontWeight.w600)), Text("Check back after admin review", style: TextStyle(color: Colors.grey, fontSize: 12))])));
  }

  Widget _buildSightingCard(dynamic report) {
    final condition = (report['condition'] ?? 'normal').toString();

    // ✅ species_reported now comes straight from RecentSightingResponse.
    // Fall back to the ML-detected species if species_reported is itself
    // "Automated Detection"/"unknown" (e.g. older reports created before
    // species_reported reliably held the final detected name).
    String species = (report['species_reported'] ?? 'Unknown').toString();
    if (species.toLowerCase().contains('unknown') || species == 'Automated Detection') {
      final mlSpecies = report['ml_species_detected'];
      if (mlSpecies != null && mlSpecies.toString().isNotEmpty) {
        species = mlSpecies as String;
      }
    }

    final status = (report['status'] ?? 'verified').toString();
    final condColor = _conditionColor(condition);

    return Container(
      margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)]),
      child: Row(children: [
        Container(width: 60, height: 60, decoration: BoxDecoration(color: condColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)), child: Icon(Icons.pets, color: condColor, size: 30)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: condColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)), child: Text(condition.toUpperCase(), style: TextStyle(color: condColor, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5))),
          const SizedBox(height: 4),
          Text(species, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF1B1B1B))),
        ])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          // ✅ Timestamp: RecentSightingResponse's "timestamp" field
          // (the report's actual submission time), correctly named —
          // /alerts/all's AlertResponse never had this field at all.
          Text(_timeAgo(report['timestamp']?.toString()), style: const TextStyle(color: Colors.grey, fontSize: 11)),
          const SizedBox(height: 4),
          Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: _statusColor(status).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(4)), child: Text(status.toUpperCase(), style: TextStyle(color: _statusColor(status), fontSize: 10, fontWeight: FontWeight.w600))),
        ]),
      ]),
    );
  }
}

// ✅ Small data holder for one row of a donut's legend — lets
// _buildDonutWithLegend stay generic so it can render either the
// Condition donut or the Verification Pipeline donut from the same code.
class _LegendItem {
  final String label;
  final int count;
  final Color color;
  const _LegendItem(this.label, this.count, this.color);
}
