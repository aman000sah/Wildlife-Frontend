import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../services/api_service.dart';
import 'heatmap_screen.dart';

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  List<dynamic> _alerts = [];
  bool _isLoading = true;
  String _userRole = 'user';
  // _isBroadcastEnabled removed — filtering relies on alert['status']
  // and the backend already filters what non-admins can see.

  @override
  void initState() {
    super.initState();
    _initializeData();
  }

  Future<void> _initializeData() async {
    await _loadUserRole();
    await _loadData();
  }

  Future<void> _loadUserRole() async {
    final prefs = await SharedPreferences.getInstance();
    final userStr = prefs.getString('user');
    if (userStr != null) {
      final user = jsonDecode(userStr);
      if (mounted) {
        setState(() => _userRole = user['role'] ?? 'user');
      }
    }
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final alerts = await ApiService.getAlerts();

      if (mounted) {
        setState(() {
          _alerts = alerts;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _approveReport(int reportId) async {
    final success = await ApiService.approveReport(reportId);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(success
            ? '✅ Report approved — alert published'
            : '❌ Failed to approve'),
        backgroundColor: success ? Colors.green : Colors.red,
      ));
      if (success) _loadData();
    }
  }

  Future<void> _rejectReport(int reportId) async {
    final success = await ApiService.rejectReport(reportId);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            success ? '✅ Report rejected' : '❌ Failed to reject'),
        backgroundColor: success ? Colors.grey : Colors.red,
      ));
      if (success) _loadData();
    }
  }

  Future<void> _resolveAlert(int alertId) async {
    final success = await ApiService.resolveAlert(alertId);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            success ? '✅ Alert resolved' : '❌ Failed to resolve'),
        backgroundColor: success ? Colors.green : Colors.red,
      ));
      if (success) _loadData();
    }
  }

  Color _severityColor(String severity) {
    switch (severity) {
      case 'critical': return Colors.red;
      case 'high':     return Colors.orange;
      case 'medium':   return Colors.yellow.shade700;
      default:         return Colors.green;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isAdmin = _userRole == 'admin' || _userRole == 'authority';

    // Admins see all alerts.
    // Regular users only see alerts with status == 'active'.
    // The backend is the true authority — this is a client-side safety net.
    final List<dynamic> displayAlerts = isAdmin
        ? _alerts
        : _alerts.where((a) => a['status'] == 'active').toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF2D6A4F),
        title: Text(
          isAdmin ? 'Alert Management' : 'Verified Active Alerts',
          style: const TextStyle(color: Colors.white),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
          child: CircularProgressIndicator(color: Color(0xFF2D6A4F)))
          : displayAlerts.isEmpty
          ? _buildEmptyState(isAdmin)
          : RefreshIndicator(
        onRefresh: _loadData,
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: displayAlerts.length,
          itemBuilder: (context, index) {
            final alert = displayAlerts[index];
            return isAdmin
                ? _buildAdminAlertCard(alert)
                : _buildUserAlertCard(alert);
          },
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isAdmin) {
    final String msg = isAdmin
        ? 'No active alerts'
        : 'No verified alerts available';
    final IconData icon = isAdmin
        ? Icons.check_circle_outline
        : Icons.notifications_off_outlined;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 64, color: Colors.grey),
          const SizedBox(height: 16),
          Text(msg,
              style: const TextStyle(fontSize: 18, color: Colors.grey)),
          const Text('All clear in your sector!',
              style: TextStyle(color: Colors.grey)),
          if (isAdmin) ...[
            const SizedBox(height: 16),
            const Text('Approve reports to generate alerts',
                style: TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ],
      ),
    );
  }

  // ── Card for regular users ──────────────────────────────────────────────────
  Widget _buildUserAlertCard(dynamic alert) {
    final severity = alert['severity'] ?? 'low';
    final color = _severityColor(severity);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: color, width: 4)),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4)],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text('${severity.toUpperCase()} RISK ALERT',
                      style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.bold,
                          fontSize: 11)),
                ),
                const Spacer(),
                Icon(Icons.verified, color: color, size: 20),
              ],
            ),
            const SizedBox(height: 8),
            Text(alert['message'] ?? 'Wildlife alert',
                style: const TextStyle(fontSize: 14)),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.map_outlined,
                        color: Color(0xFF2D6A4F)),
                    label: const Text('VIEW MAP',
                        style: TextStyle(color: Color(0xFF2D6A4F))),
                    onPressed: () {
                      Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const HeatmapScreen()));
                    },
                    style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFF2D6A4F))),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.shield_outlined,
                        color: Colors.white),
                    label: const Text('SAFETY GUIDE',
                        style: TextStyle(color: Colors.white)),
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text(
                                  'Stay away from the animal. '
                                      'Call forest dept: 1800-XXX-XXXX')));
                    },
                    style:
                    ElevatedButton.styleFrom(backgroundColor: color),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── Card for admin — shows verify/approve/resolve actions ──────────────────
  Widget _buildAdminAlertCard(dynamic alert) {
    final severity = alert['severity'] ?? 'low';
    final status = alert['status'] ?? 'active';
    final color = _severityColor(severity);
    final alertId = alert['alert_id'] as int?;
    final reportId = alert['report_id'] as int?;

    Color statusColor;
    switch (status) {
      case 'active':
        statusColor = Colors.green;
        break;
      case 'resolved':
        statusColor = Colors.grey;
        break;
      default:
        statusColor = Colors.orange;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: color, width: 4)),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4)],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(severity.toUpperCase(),
                      style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.bold,
                          fontSize: 11)),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(status.toUpperCase(),
                      style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 11)),
                ),
                const Spacer(),
                if (alertId != null)
                  Text('Alert #$alertId',
                      style: const TextStyle(
                          color: Colors.grey, fontSize: 11)),
              ],
            ),
            const SizedBox(height: 8),
            Text(alert['message'] ?? 'Wildlife alert',
                style: const TextStyle(fontSize: 14)),
            const SizedBox(height: 4),
            if (reportId != null)
              Text('Report ID: $reportId',
                  style: const TextStyle(color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 12),

            if (status == 'active' && alertId != null)
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => _resolveAlert(alertId),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.grey.shade200,
                        foregroundColor: Colors.black87,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      child: const Text('RESOLVE',
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),

            if (status == 'pending' && reportId != null)
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => _approveReport(reportId),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2D6A4F),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      child: const Text('APPROVE',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => _rejectReport(reportId),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red.shade50,
                        foregroundColor: Colors.red,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      child: const Text('REJECT',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
