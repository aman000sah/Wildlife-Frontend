import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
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
  bool _isAdminView = false;
  Map<int, String> _detectedSpeciesNames = {};
  Position? _currentPosition;

  @override
  void initState() {
    super.initState();
    _initializeData();
  }

  Future<void> _initializeData() async {
    await _loadViewMode();
    await _getCurrentLocation();
    await _loadData();
  }

  Future<void> _getCurrentLocation() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.whileInUse || permission == LocationPermission.always) {
        // Reduced timeout and lower accuracy for faster initial load
        final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.medium,
        ).timeout(const Duration(seconds: 5));
        if (mounted) setState(() => _currentPosition = pos);
      }
    } catch (e) {
      debugPrint('Distance calculation will be skipped: $e');
    }
  }

  // ✅ Admin vs user view is now driven by the SAME view-mode flag used by
  // Settings' Admin Panel / Switch to User toggle — not by raw account
  // role. An admin who has switched to "user" mode sees the normal
  // Verified Active Alerts screen here too, with no Resolve/Approve/
  // Reject controls, until they switch back.
  Future<void> _loadViewMode() async {
    final viewMode = await ApiService.getViewMode();
    if (mounted) {
      setState(() => _isAdminView = viewMode == 'admin');
    }
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final alerts = await ApiService.getAlerts();

      final speciesNameMap = <int, String>{};
      final List<int> reportIdsToFetch = [];

      for (var a in alerts) {
        final id = int.tryParse(a['report_id']?.toString() ?? '');
        final msg = (a['message'] ?? '').toString().toLowerCase();
        // Fetch if message mentions unknown/detection, or if name resolution is missing
        if (id != null && (msg.contains('unknown') || msg.contains('detection'))) {
          reportIdsToFetch.add(id);
        }
      }

      if (reportIdsToFetch.isNotEmpty) {
        await Future.wait(reportIdsToFetch.map((id) async {
          final detection = await ApiService.getReportDetection(id);
          if (detection != null) {
            final species = detection['species_detected'] ?? detection['species'];
            if (species != null) speciesNameMap[id] = species as String;
          }
        }));
      }

      if (mounted) {
        setState(() {
          _alerts = alerts;
          _detectedSpeciesNames = speciesNameMap;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _getAlertMessage(dynamic alert) {
    String message = alert['message'] ?? 'Wildlife alert';
    final reportId = int.tryParse(alert['report_id']?.toString() ?? '');

    // 1. Resolve Species Name
    if (reportId != null && _detectedSpeciesNames.containsKey(reportId)) {
      final species = _detectedSpeciesNames[reportId]!;
      message = message.replaceAll(RegExp(r'Unknown', caseSensitive: false), species)
          .replaceAll(RegExp(r'Automated Detection', caseSensitive: false), species);
    }

    // 2. Resolve Accurate Distance
    if (_currentPosition != null && alert['latitude'] != null && alert['longitude'] != null) {
      try {
        final double targetLat = (alert['latitude'] as num).toDouble();
        final double targetLng = (alert['longitude'] as num).toDouble();

        final double distanceInMeters = Geolocator.distanceBetween(
            _currentPosition!.latitude, _currentPosition!.longitude, targetLat, targetLng
        );
        final String distStr = (distanceInMeters / 1000).toStringAsFixed(1);

        // Match both "(5.5 km away)" and "5.5 km away" without brackets
        final distanceRegex = RegExp(r'\(?[\d.]+\s*km away\)?');
        if (message.contains(distanceRegex)) {
          message = message.replaceAll(distanceRegex, '($distStr km away)');
        } else {
          message = '$message ($distStr km away)';
        }
      } catch (_) {}
    }

    // 3. Clean up backend artifacts like "ConditionEnum.normal"
    message = message.replaceAll('ConditionEnum.', '');

    return message;
  }

  Future<void> _approveReport(int reportId) async {
    final success = await ApiService.approveReport(reportId);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(success ? '✅ Report approved' : '❌ Failed to approve'),
        backgroundColor: success ? Colors.green : Colors.red,
      ));
      if (success) _loadData();
    }
  }

  Future<void> _rejectReport(int reportId) async {
    final success = await ApiService.rejectReport(reportId);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(success ? '✅ Report rejected' : '❌ Failed to reject'),
        backgroundColor: success ? Colors.grey : Colors.red,
      ));
      if (success) _loadData();
    }
  }

  Future<void> _resolveAlert(int alertId) async {
    final success = await ApiService.resolveAlert(alertId);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(success ? '✅ Alert resolved' : '❌ Failed to resolve'),
        backgroundColor: success ? Colors.green : Colors.red,
      ));
      if (success) _loadData();
    }
  }

  Color _severityColor(String severity) {
    switch (severity.toLowerCase()) {
      case 'critical': return Colors.red;
      case 'high':     return Colors.orange;
      case 'medium':   return Colors.yellow.shade700;
      default:         return Colors.green;
    }
  }

  @override
  Widget build(BuildContext context) {
    // ✅ No more broadcast gate. Every verified report becomes an active
    // Alert (see admin's approve_report), and every active Alert is shown
    // to normal users here — full stop. Rejected reports never become
    // alerts at all, so there's nothing to filter out on that side either.
    final List<dynamic> displayAlerts = _isAdminView
        ? _alerts
        : _alerts.where((a) => a['status'] == 'active').toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FB),
      appBar: AppBar(
        backgroundColor: const Color(0xFF2D6A4F),
        elevation: 0,
        title: Text(_isAdminView ? 'Alert Management' : 'Verified Active Alerts',
            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loadData),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF2D6A4F)))
          : displayAlerts.isEmpty
          ? _buildEmptyState(_isAdminView)
          : RefreshIndicator(
        onRefresh: _loadData,
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: displayAlerts.length,
          itemBuilder: (context, index) {
            final alert = displayAlerts[index];
            return _isAdminView ? _buildAdminAlertCard(alert) : _buildUserAlertCard(alert);
          },
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isAdminView) {
    final String msg = isAdminView ? 'No active alerts' : 'No verified alerts available';
    final IconData icon = isAdminView ? Icons.check_circle_outline : Icons.notifications_off_outlined;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 64, color: Colors.grey.shade400),
          const SizedBox(height: 16),
          Text(msg, style: TextStyle(fontSize: 18, color: Colors.grey.shade600, fontWeight: FontWeight.bold)),
          Text('All clear in your sector!', style: TextStyle(color: Colors.grey.shade500)),
        ],
      ),
    );
  }

  Widget _buildUserAlertCard(dynamic alert) {
    final severity = alert['severity'] ?? 'low';
    final color = _severityColor(severity);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white, borderRadius: BorderRadius.circular(16),
        border: Border(left: BorderSide(color: color, width: 5)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                  child: Text('${severity.toUpperCase()} RISK', style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 10, letterSpacing: 0.5)),
                ),
                const Spacer(),
                const Icon(Icons.verified, color: Colors.green, size: 18),
              ],
            ),
            const SizedBox(height: 12),
            Text(_getAlertMessage(alert), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF1B1B1B))),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.map_outlined, color: Color(0xFF2D6A4F), size: 18),
                    label: const Text('VIEW MAP', style: TextStyle(color: Color(0xFF2D6A4F), fontSize: 12, fontWeight: FontWeight.bold)),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HeatmapScreen())),
                    style: OutlinedButton.styleFrom(side: const BorderSide(color: Color(0xFF2D6A4F)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.shield_outlined, color: Colors.white, size: 18),
                    label: const Text('SAFETY GUIDE', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                    onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Stay away from the animal. Call forest dept.'))),
                    style: ElevatedButton.styleFrom(backgroundColor: color, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAdminAlertCard(dynamic alert) {
    final severity = alert['severity'] ?? 'low';
    final status = alert['status'] ?? 'active';
    final color = _severityColor(severity);
    final alertId = int.tryParse(alert['alert_id']?.toString() ?? '');
    final reportId = int.tryParse(alert['report_id']?.toString() ?? '');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white, borderRadius: BorderRadius.circular(16),
        border: Border(left: BorderSide(color: color, width: 5)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                  child: Text(severity.toUpperCase(), style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 10)),
                ),
                const SizedBox(width: 8),
                Text(status.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey)),
                const Spacer(),
                if (alertId != null) Text('Alert #$alertId', style: const TextStyle(color: Colors.grey, fontSize: 10)),
              ],
            ),
            const SizedBox(height: 12),
            Text(_getAlertMessage(alert), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF1B1B1B))),
            const SizedBox(height: 14),
            if (status == 'active' && alertId != null)
              SizedBox(width: double.infinity, child: ElevatedButton(onPressed: () => _resolveAlert(alertId), style: ElevatedButton.styleFrom(backgroundColor: Colors.grey.shade100, foregroundColor: Colors.black87, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))), child: const Text('RESOLVE', style: TextStyle(fontWeight: FontWeight.bold)))),
            if (status == 'pending' && reportId != null)
              Row(children: [
                Expanded(child: ElevatedButton(onPressed: () => _approveReport(reportId), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2D6A4F), foregroundColor: Colors.white, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))), child: const Text('APPROVE', style: TextStyle(fontWeight: FontWeight.bold)))),
                const SizedBox(width: 10),
                Expanded(child: ElevatedButton(onPressed: () => _rejectReport(reportId), style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade50, foregroundColor: Colors.red, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))), child: const Text('REJECT', style: TextStyle(fontWeight: FontWeight.bold)))),
              ]),
          ],
        ),
      ),
    );
  }
}
