import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_service.dart';
import 'alerts_screen.dart';
import 'report_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _currentIndex = 0;
  bool _isLoading = true;
  int _pendingCount = 0;
  int _verifiedTotal = 0;
  int _rejectedTotal = 0;
  List<dynamic> _reports = [];
  Map<int, double> _detectionConfidence = {};
  Map<int, String> _detectedSpeciesNames = {};

  @override
  void initState() {
    super.initState();
    _guardAndLoad();
  }

  // ✅ Defends this screen the same way the normal dashboard defends
  // itself: a non-admin (or an admin who switched back to user mode)
  // should never land here, e.g. via a stale deep link or back button.
  Future<void> _guardAndLoad() async {
    final prefs = await SharedPreferences.getInstance();
    final userStr = prefs.getString('user');
    String role = 'user';
    if (userStr != null) {
      try {
        role = jsonDecode(userStr)['role'] ?? 'user';
      } catch (_) {}
    }

    if (role != 'admin') {
      if (mounted) Navigator.pushReplacementNamed(context, '/dashboard');
      return;
    }

    await ApiService.setViewMode('admin');
    _loadAdminData();
  }

  Future<void> _loadAdminData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final stats = await ApiService.getAdminStats();
      final reports = await ApiService.getAllReports();

      // ✅ ML confidence/species now come straight back on each report
      // (ml_confidence / ml_species_detected) from /reports/all, so no
      // more per-report /detection round trips and no more "unknown"
      // species just because that second request didn't resolve in time.
      final confidenceMap = <int, double>{};
      final speciesNameMap = <int, String>{};

      for (final r in reports) {
        final reportId = int.tryParse(r['report_id'].toString());
        if (reportId == null) continue;

        final confidence = r['ml_confidence'];
        final species = r['ml_species_detected'];
        if (confidence != null) {
          confidenceMap[reportId] = (confidence as num).toDouble();
        }
        if (species != null && species.toString().isNotEmpty) {
          speciesNameMap[reportId] = species as String;
        }
      }

      // Fallback for any older reports that don't carry the new fields yet.
      final missingIds = reports
          .map((r) => int.tryParse(r['report_id'].toString()))
          .where((id) => id != null && !confidenceMap.containsKey(id))
          .cast<int>()
          .toList();

      if (missingIds.isNotEmpty) {
        await Future.wait(missingIds.map((id) async {
          final detection = await ApiService.getReportDetection(id);
          if (detection != null) {
            final confidence = detection['confidence'];
            final species = detection['species_detected'] ?? detection['species'];
            if (confidence != null) confidenceMap[id] = (confidence as num).toDouble();
            if (species != null) speciesNameMap[id] = species as String;
          }
        }));
      }

      if (mounted) {
        setState(() {
          _pendingCount = stats['pending_reviews'] ?? 0;
          _verifiedTotal = stats['verified_total'] ?? stats['verified_today'] ?? 0;
          _rejectedTotal = stats['rejected_total'] ?? 0;
          _reports = reports;
          _detectionConfidence = confidenceMap;
          _detectedSpeciesNames = speciesNameMap;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // ✅ No more bottom snackbars after verify/reject — the list just refreshes
  // and the card quietly moves from "Pending" to "Recent Activity".
  Future<void> _approveReport(int reportId) async {
    final success = await ApiService.approveReport(reportId);
    if (mounted && success) {
      _loadAdminData();
    }
  }

  Future<void> _rejectReport(int reportId) async {
    final success = await ApiService.rejectReport(reportId);
    if (mounted && success) {
      _loadAdminData();
    }
  }

  Future<void> _handleLogout() async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to log out?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), style: TextButton.styleFrom(foregroundColor: Colors.red), child: const Text('Logout')),
        ],
      ),
    );
    if (confirm == true) {
      await ApiService.clearToken();
      if (mounted) Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = _reports.where((r) => r['status'] == 'pending').toList();
    final reviewed = _reports.where((r) => r['status'] != 'pending').toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FB),
      appBar: AppBar(
        backgroundColor: Colors.white, elevation: 0,
        leading: Builder(builder: (context) => IconButton(icon: const Icon(Icons.menu, color: Color(0xFF2D6A4F)), onPressed: () => Scaffold.of(context).openDrawer())),
        title: const Text("WILD'S & SAFETY", style: TextStyle(color: Color(0xFF2D6A4F), fontWeight: FontWeight.bold, fontSize: 18)),
        actions: [
          GestureDetector(
            onTap: () => Navigator.pushNamed(context, '/settings'),
            child: const Padding(padding: EdgeInsets.only(right: 16.0), child: CircleAvatar(backgroundColor: Color(0xFFE8F5EE), child: Icon(Icons.person, color: Color(0xFF2D6A4F)))),
          ),
        ],
      ),
      drawer: Drawer(
        child: Column(children: [
          UserAccountsDrawerHeader(decoration: const BoxDecoration(color: Color(0xFF2D6A4F)), accountName: const Text('Admin Authority'), accountEmail: const Text('admin@wildsentinel.gov')),
          ListTile(leading: const Icon(Icons.dashboard), title: const Text("Dashboard"), onTap: () => Navigator.pop(context)),
          ListTile(leading: const Icon(Icons.settings), title: const Text("Settings"), onTap: () { Navigator.pop(context); Navigator.pushNamed(context, '/settings'); }),
          const Spacer(), const Divider(),
          ListTile(leading: const Icon(Icons.logout, color: Colors.red), title: const Text("Log Out"), onTap: _handleLogout),
          const SizedBox(height: 20),
        ]),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF2D6A4F)))
          : RefreshIndicator(
        onRefresh: _loadAdminData,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('OPERATIONAL OVERVIEW', style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.1)),
            const Text('Admin Dashboard', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF1B1B1B))),
            const SizedBox(height: 24),
            // ✅ 3 cards in one row — Pending / Verified / Rejected, sized to fit
            Row(children: [
              _buildStatCard(_pendingCount.toString(), 'PENDING', Icons.assignment_late_outlined, const Color(0xFF632E2E)),
              const SizedBox(width: 10),
              _buildStatCard(_verifiedTotal.toString(), 'VERIFIED', Icons.verified_outlined, const Color(0xFF2D6A4F)),
              const SizedBox(width: 10),
              _buildStatCard(_rejectedTotal.toString(), 'REJECTED', Icons.cancel_outlined, const Color(0xFFB91C1C)),
            ]),
            const SizedBox(height: 32),
            const Text('Pending Reports', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1B1B1B))),
            const SizedBox(height: 16),
            if (pending.isEmpty) Container(width: double.infinity, padding: const EdgeInsets.all(32), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)), child: const Center(child: Text('No pending reports', style: TextStyle(color: Colors.grey)))) else ...pending.map((r) => _buildMainReportCard(r)),
            const SizedBox(height: 24),
            const Text('Recent Activity', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1B1B1B))),
            const SizedBox(height: 16),
            if (reviewed.isEmpty) const Center(child: Text('No recent activity', style: TextStyle(color: Colors.grey))) else ...reviewed.map((r) => _buildCompactReportCard(r)),
          ]),
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex, selectedItemColor: const Color(0xFF2D6A4F), unselectedItemColor: Colors.grey, type: BottomNavigationBarType.fixed,
        onTap: (i) {
          if (i == 1) Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportScreen())).then((_) => _loadAdminData());
          else if (i == 2) Navigator.push(context, MaterialPageRoute(builder: (_) => const AlertsScreen()));
          else if (i == 3) Navigator.pushNamed(context, '/settings');
          else setState(() => _currentIndex = i);
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.dashboard), label: 'DASHBOARD'),
          BottomNavigationBarItem(icon: Icon(Icons.campaign), label: 'REPORT'),
          BottomNavigationBarItem(icon: Icon(Icons.notifications), label: 'ALERTS'),
          BottomNavigationBarItem(icon: Icon(Icons.settings), label: 'SETTINGS'),
        ],
      ),
    );
  }

  // ✅ Slightly smaller padding/icon/text sizes so 3 cards fit comfortably
  // in one row instead of the previous 2-card layout.
  Widget _buildStatCard(String value, String label, IconData icon, Color color) {
    return Expanded(child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(height: 10),
        Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        Text(label, style: const TextStyle(fontSize: 9, color: Colors.grey, fontWeight: FontWeight.bold, letterSpacing: 0.3)),
      ]),
    ));
  }

  Widget _buildMainReportCard(Map<String, dynamic> report) {
    final reportId = int.tryParse(report['report_id'].toString()) ?? 0;
    final raw = report['species_reported'] ?? 'Unknown';

    final species = (raw == 'Automated Detection' || raw.toString().toLowerCase().contains('unknown'))
        ? (_detectedSpeciesNames[reportId] ?? 'Analyzing Image...') : raw;

    final condition = report['condition'] ?? '';
    final confidence = _detectionConfidence[reportId];
    final hasImage = report['image_url'] != null && report['image_url'].toString().isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 4))]),
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.pets, color: Color(0xFF2D6A4F))),
          const SizedBox(width: 16),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(species, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF1B1B1B))),
            Text('Condition: $condition', style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
          ])),
          // ✅ ML confidence shown as a percentage on the right side,
          // above the Verify/Reject buttons — only for reports with a photo.
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text("PENDING", style: TextStyle(color: Color(0xFF632E2E), fontSize: 10, fontWeight: FontWeight.bold)),
              if (hasImage && confidence != null) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: const Color(0xFF2D6A4F).withOpacity(0.1), borderRadius: BorderRadius.circular(6)),
                  child: Text(
                    '${(confidence * 100).round()}% match',
                    style: const TextStyle(color: Color(0xFF2D6A4F), fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ],
          ),
        ]),
        const SizedBox(height: 20),
        Row(children: [
          Expanded(child: ElevatedButton(onPressed: () => _approveReport(reportId), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2D6A4F), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), elevation: 0), child: const Text("VERIFY", style: TextStyle(fontWeight: FontWeight.bold)))),
          const SizedBox(width: 12),
          Expanded(child: ElevatedButton(onPressed: () => _rejectReport(reportId), style: ElevatedButton.styleFrom(backgroundColor: Colors.grey.shade200, foregroundColor: Colors.black87, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), elevation: 0), child: const Text("REJECT", style: TextStyle(fontWeight: FontWeight.bold)))),
        ]),
      ]),
    );
  }

  // ✅ Recent Activity: confidence is now shown as a colored bar, not a
  // number. Blue = verified, red = rejected. No more forward chevron.
  Widget _buildCompactReportCard(Map<String, dynamic> report) {
    final reportId = int.tryParse(report['report_id'].toString()) ?? 0;
    final raw = report['species_reported'] ?? 'Unknown';
    final species = (raw == 'Automated Detection' || raw.toString().toLowerCase().contains('unknown'))
        ? (_detectedSpeciesNames[reportId] ?? 'Sighting') : raw;
    final status = (report['status'] ?? 'unknown').toString();
    final confidence = _detectionConfidence[reportId];

    final isRejected = status == 'rejected';
    final barColor = isRejected ? Colors.red : Colors.blue;
    // Fill the bar with the ML confidence when available; otherwise show
    // a full bar in the status color so the visual still reads correctly.
    final barValue = confidence ?? 1.0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 5, offset: const Offset(0, 2))]),
      child: Row(children: [
        Icon(Icons.pets, color: Colors.grey.shade400, size: 20),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(species, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Color(0xFF1B1B1B))),
            Text(status.toUpperCase(), style: TextStyle(color: barColor, fontSize: 11, fontWeight: FontWeight.bold)),
          ]),
          const SizedBox(height: 8),
          ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: barValue.clamp(0.0, 1.0), backgroundColor: Colors.grey.shade200, valueColor: AlwaysStoppedAnimation(barColor), minHeight: 4)),
        ])),
      ]),
    );
  }
}
