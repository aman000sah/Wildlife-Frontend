import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

  List<dynamic> _myReports = [];
  List<dynamic> _publicSightings = [];
  List<dynamic> _alerts = [];

  bool _isLoading = true;
  bool _broadcastOn = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Auto-refresh when app comes back to foreground
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _loadData();
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final userStr = prefs.getString('user');
      if (userStr != null) {
        final user = jsonDecode(userStr);
        if (mounted) {
          setState(() {
            _userName = user['name'] ?? 'User';
            _userRole = user['role'] ?? 'user';
          });
        }
      }

      // Run all fetches in parallel
      final results = await Future.wait([
        ApiService.getMyReports(),
        ApiService.getBroadcastedSightings(),
        ApiService.getAlerts(),
        ApiService.getAdminStats(),
      ]);

      if (mounted) {
        setState(() {
          _myReports       = results[0] as List<dynamic>;
          _publicSightings = results[1] as List<dynamic>;
          _alerts          = results[2] as List<dynamic>;
          _broadcastOn     = (results[3] as Map<String, dynamic>)['broadcast_enabled'] ?? false;
          _isLoading       = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Color helpers ───────────────────────────────────────────────────────────

  Color _conditionColor(String condition) {
    switch (condition.toLowerCase()) {
      case 'rage':    return Colors.red;
      case 'injured': return Colors.blue;
      case 'poached': return Colors.yellow.shade700;
      default:        return Colors.green;
    }
  }

  // ✅ Handles both report statuses and alert severities
  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'verified':   return Colors.green;
      case 'active':     return Colors.green;
      case 'critical':   return Colors.red;
      case 'high':       return Colors.orange;
      case 'medium':     return Colors.yellow.shade700;
      case 'suspicious': return Colors.red;
      case 'rejected':   return Colors.grey;
      default:           return Colors.orange;
    }
  }

  Color _alertColor(String severity) {
    switch (severity.toLowerCase()) {
      case 'critical': return Colors.red;
      case 'high':     return Colors.orange;
      case 'medium':   return Colors.yellow.shade700;
      default:         return Colors.green;
    }
  }

  String _timeAgo(String? timestamp) {
    if (timestamp == null) return '';
    try {
      final dt = DateTime.parse(timestamp);
      final diff = DateTime.now().difference(dt);
      if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
      if (diff.inHours < 24)   return '${diff.inHours}h ago';
      return '${diff.inDays}d ago';
    } catch (_) {
      return '';
    }
  }

  // ── Build ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFF2D6A4F),
        elevation: 0,
        automaticallyImplyLeading: false,
        title: const Row(
          children: [
            Icon(Icons.pets, color: Colors.white, size: 22),
            SizedBox(width: 8),
            Text(
              "WILD SENTINEL",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
                letterSpacing: 1,
              ),
            ),
          ],
        ),
        actions: [
          Stack(
            children: [
              IconButton(
                icon: const Icon(Icons.notifications_outlined,
                    color: Colors.white, size: 26),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const AlertsScreen()))
                    .then((_) => _loadData()),
              ),
              if (_alerts.isNotEmpty)
                Positioned(
                  right: 6,
                  top: 6,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: Center(
                      child: Text(
                        '${_alerts.length}',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          GestureDetector(
            onTap: () => Navigator.pushNamed(context, '/settings'),
            child: Container(
              margin: const EdgeInsets.only(right: 12),
              child: const CircleAvatar(
                radius: 16,
                backgroundColor: Color(0xFF40916C),
                child: Icon(Icons.person, color: Colors.white, size: 18),
              ),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
          child: CircularProgressIndicator(color: Color(0xFF2D6A4F)))
          : RefreshIndicator(
        onRefresh: _loadData,
        color: const Color(0xFF2D6A4F),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Green header ──────────────────────────────────────
              Container(
                color: const Color(0xFF2D6A4F),
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Welcome back, $_userName",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        // Submit Report
                        Expanded(
                          child: GestureDetector(
                            onTap: () async {
                              await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) =>
                                      const ReportScreen()));
                              _loadData();
                            },
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: const Color(0xFF40916C),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                crossAxisAlignment:
                                CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: Colors.white
                                          .withValues(alpha: 0.2),
                                      borderRadius:
                                      BorderRadius.circular(8),
                                    ),
                                    child: const Icon(
                                        Icons.add_circle_outline,
                                        color: Colors.white,
                                        size: 22),
                                  ),
                                  const SizedBox(height: 12),
                                  const Text("Submit Report",
                                      style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 14)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // SOS
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              ScaffoldMessenger.of(context)
                                  .showSnackBar(const SnackBar(
                                content:
                                Text('SOS sent to authorities!'),
                                backgroundColor: Colors.red,
                              ));
                            },
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.red.shade400,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                crossAxisAlignment:
                                CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: Colors.white
                                          .withValues(alpha: 0.2),
                                      borderRadius:
                                      BorderRadius.circular(8),
                                    ),
                                    child: const Icon(Icons.emergency,
                                        color: Colors.white, size: 22),
                                  ),
                                  const SizedBox(height: 12),
                                  const Text("Contact SOS",
                                      style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 14)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── My Reports summary tabs ───────────────────
                    _buildReportTabs(),
                    const SizedBox(height: 24),

                    // ── Recent Sightings ──────────────────────────
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text("Recent Sightings",
                            style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1B1B1B))),
                        TextButton(
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                  const HeatmapScreen())),
                          child: const Text("VIEW HEATMAP",
                              style: TextStyle(
                                  color: Color(0xFF2D6A4F),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Broadcast OFF banner for regular users
                    if (!_broadcastOn && _userRole != 'admin')
                      _buildBroadcastOffBanner(),

                    // Show public sightings if broadcast on OR admin
                    if (_broadcastOn || _userRole == 'admin') ...[
                      if (_publicSightings.isEmpty)
                        _buildPendingState()
                      else
                        ..._publicSightings
                            .map((r) => _buildSightingCard(r)),
                    ],

                    const SizedBox(height: 24),

                    // ── Active Alerts ─────────────────────────────
                    if (_alerts.isNotEmpty) ...[
                      const Text("Active Alerts",
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1B1B1B))),
                      const SizedBox(height: 12),
                      ..._alerts.take(3).map((a) => _buildAlertCard(a)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
                color: Colors.black12,
                blurRadius: 8,
                offset: Offset(0, -2))
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          selectedItemColor: const Color(0xFF2D6A4F),
          unselectedItemColor: Colors.grey,
          backgroundColor: Colors.white,
          elevation: 0,
          type: BottomNavigationBarType.fixed,
          selectedLabelStyle:
          const TextStyle(fontWeight: FontWeight.w600, fontSize: 11),
          onTap: (i) {
            if (i == 1) {
              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const ReportScreen()))
                  .then((_) => _loadData());
            } else if (i == 2) {
              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const AlertsScreen()))
                  .then((_) => _loadData());
            } else if (i == 3) {
              Navigator.pushNamed(context, '/settings');
            } else {
              setState(() => _currentIndex = i);
            }
          },
          items: const [
            BottomNavigationBarItem(
                icon: Icon(Icons.dashboard_outlined),
                activeIcon: Icon(Icons.dashboard),
                label: 'Dashboard'),
            BottomNavigationBarItem(
                icon: Icon(Icons.add_circle_outline),
                activeIcon: Icon(Icons.add_circle),
                label: 'Report'),
            BottomNavigationBarItem(
                icon: Icon(Icons.notifications_outlined),
                activeIcon: Icon(Icons.notifications),
                label: 'Alerts'),
            BottomNavigationBarItem(
                icon: Icon(Icons.settings_outlined),
                activeIcon: Icon(Icons.settings),
                label: 'Settings'),
          ],
        ),
      ),
    );
  }

  // ── Widgets ─────────────────────────────────────────────────────────────────

  Widget _buildBroadcastOffBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: Colors.orange.shade700),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              "No public sightings available yet.\n"
                  "Authorities will publish alerts once verified.",
              style:
              TextStyle(color: Colors.orange.shade800, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingState() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Center(
        child: Column(
          children: [
            Icon(Icons.nature_people_outlined, size: 48, color: Colors.grey),
            SizedBox(height: 8),
            Text("No verified sightings yet",
                style: TextStyle(
                    color: Colors.grey, fontWeight: FontWeight.w600)),
            Text("Check back after admin review",
                style: TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _buildReportTabs() {
    final verified =
        _myReports.where((r) => r['status'] == 'verified').length;
    final pending =
        _myReports.where((r) => r['status'] == 'pending').length;
    final draft =
        _myReports.where((r) => r['status'] == 'suspicious').length;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("MY REPORTS",
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey,
                  letterSpacing: 1)),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildStatusTab('● Verified ($verified)', Colors.green),
              const SizedBox(width: 16),
              _buildStatusTab('● Review ($pending)', Colors.orange),
              const SizedBox(width: 16),
              _buildStatusTab('● Draft ($draft)', Colors.grey),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatusTab(String label, Color color) {
    return Text(label,
        style: TextStyle(
            color: color, fontSize: 13, fontWeight: FontWeight.w500));
  }

  Widget _buildSightingCard(dynamic report) {
    final condition = (report['condition'] ?? 'normal').toString();
    final species =
        report['species_reported'] ?? report['species'] ?? 'Unknown';

    // ✅ Broadcasted sightings may not have a 'status' field —
    // fall back to severity or 'verified' since they are always approved
    final status =
        report['status'] ?? report['severity'] ?? 'verified';

    final condColor = _conditionColor(condition);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: condColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.pets, color: condColor, size: 30),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: condColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    condition.toUpperCase(),
                    style: TextStyle(
                        color: condColor,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5),
                  ),
                ),
                const SizedBox(height: 4),
                Text(species,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: Color(0xFF1B1B1B))),
                const SizedBox(height: 2),
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined,
                        size: 12, color: Colors.grey),
                    const SizedBox(width: 2),
                    Text(
                      '${(report['latitude'] as num?)?.toStringAsFixed(2)}, '
                          '${(report['longitude'] as num?)?.toStringAsFixed(2)}',
                      style:
                      const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _timeAgo(report['timestamp']?.toString()),
                style: const TextStyle(color: Colors.grey, fontSize: 11),
              ),
              const SizedBox(height: 4),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: _statusColor(status).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  status.toUpperCase(),
                  style: TextStyle(
                      color: _statusColor(status),
                      fontSize: 10,
                      fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAlertCard(dynamic alert) {
    final severity = alert['severity'] ?? 'low';
    final color = _alertColor(severity);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border(left: BorderSide(color: color, width: 4)),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)
        ],
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: color, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${severity.toUpperCase()} RISK',
                    style: TextStyle(
                        color: color,
                        fontSize: 11,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text(alert['message'] ?? 'Wildlife alert in your area',
                    style: const TextStyle(
                        fontSize: 13, color: Color(0xFF1B1B1B)),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
