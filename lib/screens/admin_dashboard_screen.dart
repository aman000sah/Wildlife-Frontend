import 'package:flutter/material.dart';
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
  bool _isBroadcastEnabled = false;
  bool _isBroadcastLoading = false;
  bool _isLoading = true;
  int _pendingCount = 0;
  int _verifiedToday = 0;
  List<dynamic> _reports = [];
  Map<int, double> _detectionConfidence = {};

  // ─── Lifecycle ──────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _loadAdminData();
  }

  // ─── Data loading ────────────────────────────────────────────────────────────
  Future<void> _loadAdminData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final stats = await ApiService.getAdminStats();
      final reports = await ApiService.getAllReports();

      // Fetch ML confidence for pending reports only — that's what
      // the admin needs to see while deciding verify/reject.
      final pending = reports.where((r) => r['status'] == 'pending');
      final confidenceMap = <int, double>{};
      await Future.wait(pending.map((r) async {
        final reportId = r['report_id'] as int;
        final detection = await ApiService.getReportDetection(reportId);
        final confidence = detection?['confidence'];
        if (confidence != null) {
          confidenceMap[reportId] = (confidence as num).toDouble();
        }
      }));

      if (mounted) {
        setState(() {
          _pendingCount = stats['pending_reviews'] ?? 0;
          _verifiedToday = stats['verified_today'] ?? 0;
          _isBroadcastEnabled = stats['broadcast_enabled'] ?? false;
          _reports = reports;
          _detectionConfidence = confidenceMap;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        _showSnack('Failed to load data: $e', isError: true);
      }
    }
  }

  // ─── Approve report ──────────────────────────────────────────────────────────
  Future<void> _approveReport(int reportId) async {
    final success = await ApiService.approveReport(reportId);
    if (mounted) {
      _showSnack(
        success
            ? '✅ Report approved — alert published'
            : '❌ Failed to approve report',
        isError: !success,
      );
      if (success) _loadAdminData();
    }
  }

  // ─── Reject report ───────────────────────────────────────────────────────────
  Future<void> _rejectReport(int reportId) async {
    final success = await ApiService.rejectReport(reportId);
    if (mounted) {
      _showSnack(
        success ? '✅ Report rejected' : '❌ Failed to reject report',
        isError: !success,
      );
      if (success) _loadAdminData();
    }
  }

  // ─── Broadcast toggle ────────────────────────────────────────────────────────
  Future<void> _toggleBroadcast(bool newValue) async {
    if (_isBroadcastLoading) return;
    setState(() => _isBroadcastLoading = true);

    final success = await ApiService.broadcastAlert(newValue);

    if (!mounted) return;

    setState(() {
      _isBroadcastLoading = false;
      if (success) _isBroadcastEnabled = newValue;
    });

    if (success) {
      _showSnack(
        newValue
            ? '📡 Broadcast enabled — alerts going live'
            : '🔇 Broadcast disabled',
        isError: false,
      );
      _loadAdminData();
    } else {
      _showSnack('Failed to update broadcast — check connection',
          isError: true);
    }
  }

  // ─── Logout ──────────────────────────────────────────────────────────────────
  Future<void> _handleLogout() async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text(
            'Are you sure you want to log out of the admin panel?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ApiService.clearToken();
      if (mounted) {
        Navigator.pushNamedAndRemoveUntil(
            context, '/login', (route) => false);
      }
    }
  }

  // ─── Snackbar helper ─────────────────────────────────────────────────────────
  void _showSnack(String msg, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontSize: 13.5)),
        backgroundColor:
        isError ? const Color(0xFFB71C1C) : const Color(0xFF2D6A4F),
        behavior: SnackBarBehavior.floating,
        shape:
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin:
        const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      ),
    );
  }

  // ─── Computed getters ─────────────────────────────────────────────────────────
  List<dynamic> get _pendingReports =>
      _reports.where((r) => r['status'] == 'pending').toList();

  List<dynamic> get _reviewedReports =>
      _reports.where((r) => r['status'] != 'pending').toList();

  // ─── Build ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu, color: Color(0xFF2D6A4F)),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        title: const Text(
          "WILD'S & SAFETY",
          style: TextStyle(
            color: Color(0xFF2D6A4F),
            fontWeight: FontWeight.bold,
            fontSize: 18,
            letterSpacing: 1.2,
          ),
        ),
        actions: [
          GestureDetector(
            onTap: () => Navigator.pushNamed(context, '/settings'),
            child: Padding(
              padding: const EdgeInsets.only(right: 16.0),
              child: CircleAvatar(
                backgroundColor: Colors.green.shade100,
                radius: 18,
                child: const Icon(Icons.person,
                    color: Color(0xFF2D6A4F), size: 20),
              ),
            ),
          ),
        ],
      ),

      // ─── Drawer ──────────────────────────────────────────────────────────────
      drawer: Drawer(
        child: Column(
          children: [
            UserAccountsDrawerHeader(
              decoration: const BoxDecoration(color: Color(0xFF2D6A4F)),
              currentAccountPicture: const CircleAvatar(
                backgroundColor: Colors.white,
                child: Icon(Icons.admin_panel_settings,
                    color: Color(0xFF2D6A4F), size: 40),
              ),
              accountName: const Text('Admin Authority'),
              accountEmail: const Text('admin@wildsentinel.gov'),
            ),
            ListTile(
              leading: const Icon(Icons.dashboard),
              title: const Text('Dashboard'),
              onTap: () => Navigator.pop(context),
            ),
            ListTile(
              leading: const Icon(Icons.settings),
              title: const Text('Settings'),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(context, '/settings');
              },
            ),
            const Spacer(),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout, color: Colors.red),
              title: const Text('Log Out',
                  style: TextStyle(color: Colors.red)),
              onTap: () {
                Navigator.pop(context);
                _handleLogout();
              },
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),

      // ─── Body ─────────────────────────────────────────────────────────────────
      body: _isLoading
          ? const Center(
          child:
          CircularProgressIndicator(color: Color(0xFF2D6A4F)))
          : RefreshIndicator(
        onRefresh: _loadAdminData,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              const Text(
                'OPERATIONAL OVERVIEW',
                style: TextStyle(
                  color: Colors.grey,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Admin Dashboard',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1B1B1B),
                ),
              ),
              const SizedBox(height: 24),

              // Stat cards
              Row(
                children: [
                  _buildStatCard(
                    _pendingCount.toString(),
                    'PENDING REVIEWS',
                    Icons.assignment_late_outlined,
                    const Color(0xFF632E2E),
                  ),
                  const SizedBox(width: 16),
                  _buildStatCard(
                    _verifiedToday.toString(),
                    'VERIFIED TODAY',
                    Icons.verified_outlined,
                    const Color(0xFF2D6A4F),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Broadcast toggle
              _buildBroadcastToggle(),
              const SizedBox(height: 32),

              // Pending reports section
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Pending Reports',
                    style: TextStyle(
                        fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    '${_pendingReports.length} pending',
                    style: const TextStyle(color: Colors.grey),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              if (_pendingReports.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Center(
                    child: Text('No pending reports',
                        style: TextStyle(color: Colors.grey)),
                  ),
                )
              else
                ..._pendingReports.map((report) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _buildMainReportCard(report),
                )),

              const SizedBox(height: 24),

              // Recent activity section
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Recent Activity',
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold),
                  ),
                  TextButton(
                    onPressed: () {},
                    child: const Text('View Archive',
                        style: TextStyle(color: Colors.grey)),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              if (_reviewedReports.isEmpty)
                const Center(
                  child: Text('No reviewed reports yet',
                      style: TextStyle(color: Colors.grey)),
                )
              else
                ..._reviewedReports.map((report) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _buildCompactReportCard(report),
                )),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),

      // ─── Bottom nav ───────────────────────────────────────────────────────────
      // FIX: items 1 (REPORT) and 2 (ALERTS) now navigate to their screens
      // instead of being dead setState calls.
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        selectedItemColor: const Color(0xFF2D6A4F),
        unselectedItemColor: Colors.grey,
        showUnselectedLabels: true,
        type: BottomNavigationBarType.fixed,
        onTap: (index) {
          if (index == 1) {
            Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const ReportScreen()))
                .then((_) => _loadAdminData());
          } else if (index == 2) {
            Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const AlertsScreen()));
          } else if (index == 3) {
            Navigator.pushNamed(context, '/settings');
          } else {
            setState(() => _currentIndex = index);
          }
        },
        items: const [
          BottomNavigationBarItem(
              icon: Icon(Icons.dashboard), label: 'DASHBOARD'),
          BottomNavigationBarItem(
              icon: Icon(Icons.campaign), label: 'REPORT'),
          BottomNavigationBarItem(
              icon: Icon(Icons.notifications), label: 'ALERTS'),
          BottomNavigationBarItem(
              icon: Icon(Icons.settings), label: 'SETTINGS'),
        ],
      ),
    );
  }

  // ─── Widgets ──────────────────────────────────────────────────────────────────

  Widget _buildStatCard(
      String value, String label, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 12),
            Text(value,
                style: const TextStyle(
                    fontSize: 32, fontWeight: FontWeight.bold)),
            Text(label,
                style: const TextStyle(
                    fontSize: 10,
                    color: Colors.grey,
                    fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  Widget _buildBroadcastToggle() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0xFFEFE6E6),
        borderRadius: BorderRadius.circular(16),
        border: const Border(
          left: BorderSide(color: Color(0xFF632E2E), width: 4),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Public Alert Broadcast',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF632E2E),
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _isBroadcastEnabled
                      ? 'Broadcasting active — sector notified'
                      : 'Enable immediate sector notification',
                  style: TextStyle(
                      color: Colors.grey.shade700, fontSize: 13),
                ),
              ],
            ),
          ),
          if (_isBroadcastLoading)
            const SizedBox(
              width: 36,
              height: 36,
              child: Padding(
                padding: EdgeInsets.all(6),
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Color(0xFF632E2E),
                ),
              ),
            )
          else
            Switch(
              value: _isBroadcastEnabled,
              activeColor: const Color(0xFF2D6A4F),
              onChanged: _toggleBroadcast,
            ),
        ],
      ),
    );
  }

  Widget _buildMainReportCard(Map<String, dynamic> report) {
    final species = report['species_reported'] ?? 'Unknown Species';
    final condition = report['condition'] ?? '';
    final timestamp = report['timestamp'] ?? '';
    final reportId = report['report_id'] as int;
    final confidence = _detectionConfidence[reportId];

    String displayTime = '';
    try {
      final dt = DateTime.parse(timestamp).toLocal();
      displayTime =
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      displayTime = timestamp;
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child:
                const Icon(Icons.pets, color: Color(0xFF2D6A4F)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(species,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16)),
                    const SizedBox(height: 4),
                    RichText(
                      text: TextSpan(
                        children: [
                          TextSpan(
                            text: 'Condition: $condition  •  $displayTime',
                            style: TextStyle(
                                color: Colors.grey.shade600, fontSize: 11),
                          ),
                          if (confidence != null)
                            TextSpan(
                              text:
                              '  •  ML Confidence: ${(confidence * 100).round()}%',
                              style: const TextStyle(
                                color: Color(0xFF2D6A4F),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF632E2E),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text('PENDING',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: () => _approveReport(reportId),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2D6A4F),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    elevation: 0,
                  ),
                  child: const Text('VERIFY',
                      style:
                      TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => _rejectReport(reportId),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.grey.shade200,
                    foregroundColor: Colors.black87,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    elevation: 0,
                  ),
                  child: const Text('REJECT',
                      style:
                      TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompactReportCard(Map<String, dynamic> report) {
    final species = report['species_reported'] ?? 'Unknown';
    final status = report['status'] ?? 'unknown';
    final isVisible = report['is_visible'] ?? false;

    Color color;
    double progress;
    switch (status) {
      case 'verified':
        color = Colors.teal;
        progress = 1.0;
        break;
      case 'rejected':
        color = Colors.red;
        progress = 0.3;
        break;
      case 'suspicious':
        color = Colors.orange;
        progress = 0.5;
        break;
      default:
        color = Colors.blueGrey;
        progress = 0.6;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.pets,
                color: Colors.grey.shade400, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(species,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14)),
                    Row(
                      children: [
                        Icon(
                          isVisible
                              ? Icons.visibility
                              : Icons.visibility_off,
                          size: 13,
                          color:
                          isVisible ? Colors.green : Colors.grey,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          status.toUpperCase(),
                          style: TextStyle(
                              color: color,
                              fontSize: 11,
                              fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    backgroundColor: Colors.grey.shade200,
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                    minHeight: 4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.chevron_right, color: Colors.grey, size: 18),
        ],
      ),
    );
  }
}
