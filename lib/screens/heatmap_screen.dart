import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_heatmap/flutter_map_heatmap.dart';
import 'package:latlong2/latlong.dart';
import '../services/api_service.dart';

enum HeatmapRange { last24h, last7d, last30d, allTime }

extension HeatmapRangeX on HeatmapRange {
  String get apiValue {
    switch (this) {
      case HeatmapRange.last24h:  return '24h';
      case HeatmapRange.last7d:   return '7d';
      case HeatmapRange.last30d:  return '30d';
      case HeatmapRange.allTime:  return 'all';
    }
  }
  String get label {
    switch (this) {
      case HeatmapRange.last24h:  return '24h';
      case HeatmapRange.last7d:   return '7 days';
      case HeatmapRange.last30d:  return '30 days';
      case HeatmapRange.allTime:  return 'All time';
    }
  }
}

enum HeatmapViewMode { heat, markers }

class HeatmapScreen extends StatefulWidget {
  const HeatmapScreen({super.key});
  @override
  State<HeatmapScreen> createState() => _HeatmapScreenState();
}

class _HeatmapScreenState extends State<HeatmapScreen> {
  bool _isLoading = true;
  List<dynamic> _points = [];
  String? _error;
  final MapController _mapController = MapController();
  bool _mapReady = false;

  // ✅ FIX 1: Default to 24h so first load always works
  HeatmapRange _selectedRange = HeatmapRange.last24h;
  HeatmapViewMode _viewMode = HeatmapViewMode.heat;
  double _currentZoom = 11.0;

  static const LatLng _defaultCenter = LatLng(27.7172, 85.3240);
  static const Color _primary = Color(0xFF2D6A4F);

  @override
  void initState() {
    super.initState();
    _loadHeatmapData();
  }

  Future<void> _loadHeatmapData() async {
    if (!mounted) return;
    setState(() { _isLoading = true; _error = null; });
    try {
      final points = await ApiService.getHeatmapPoints(
        range: _selectedRange.apiValue,
      );
      if (!mounted) return;
      setState(() { _points = points; _isLoading = false; });
      // ✅ FIX 2: Auto-fit map to data after load
      if (_mapReady && points.isNotEmpty) {
        _fitMapToData(points);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = 'Failed to load heatmap: $e'; _isLoading = false; });
    }
  }

  // ✅ Auto-fit camera to all data points with padding
  void _fitMapToData(List<dynamic> points) {
    if (points.isEmpty) return;
    final lats = points.map((p) => (p['latitude'] as num).toDouble()).toList();
    final lngs = points.map((p) => (p['longitude'] as num).toDouble()).toList();
    final bounds = LatLngBounds(
      LatLng(lats.reduce((a, b) => a < b ? a : b),
          lngs.reduce((a, b) => a < b ? a : b)),
      LatLng(lats.reduce((a, b) => a > b ? a : b),
          lngs.reduce((a, b) => a > b ? a : b)),
    );
    // Add padding so markers aren't edge-clipped
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: bounds,
        padding: const EdgeInsets.all(80),
        maxZoom: 14.0,  // don't over-zoom on a single point
      ),
    );
  }

  void _onRangeChanged(HeatmapRange range) {
    if (range == _selectedRange) return;
    setState(() => _selectedRange = range);
    _loadHeatmapData();
  }

  Color _conditionColor(String condition) {
    switch (condition) {
      case 'rage':    return Colors.red;
      case 'poached': return const Color(0xFFF59E0B);
      case 'injured': return Colors.blue;
      default:        return const Color(0xFF22C55E);
    }
  }

  double _markerRadius(int count) {
    if (count >= 10) return 44;
    if (count >= 5)  return 36;
    if (count >= 3)  return 28;
    if (count >= 2)  return 22;
    return 18;
  }

  String _conditionLabel(String condition) {
    switch (condition) {
      case 'rage':    return 'Aggressive';
      case 'poached': return 'Suspicious';
      case 'injured': return 'Injured';
      default:        return 'Normal';
    }
  }

  double _conditionWeight(String condition) {
    switch (condition) {
      case 'rage':    return 1.0;
      case 'poached': return 0.75;
      case 'injured': return 0.5;
      default:        return 0.25;
    }
  }

  List<WeightedLatLng> _buildHeatmapData() {
    return _points.map((point) {
      final condition = point['dominant_condition'] ?? 'normal';
      final count = (point['count'] as int?) ?? 1;
      final volumeBoost = (count.clamp(1, 10) / 10) * 0.25;
      final weight = (_conditionWeight(condition) + volumeBoost).clamp(0.0, 1.0);
      return WeightedLatLng(
        LatLng(
          (point['latitude'] as num).toDouble(),
          (point['longitude'] as num).toDouble(),
        ),
        weight,
      );
    }).toList();
  }

  // ✅ FIX 3: Scale heatmap radius with zoom so blobs are visible at city level
  double _heatmapRadius() {
    // At zoom 7 (country), radius 28 px = tiny dot.
    // At zoom 11–14 (city), we want a bigger blob.
    if (_currentZoom >= 14) return 60;
    if (_currentZoom >= 12) return 48;
    if (_currentZoom >= 10) return 38;
    if (_currentZoom >= 8)  return 30;
    return 22;
  }

  void _showPointDetail(Map<String, dynamic> point) {
    final condition = point['dominant_condition'] ?? 'normal';
    final color = _conditionColor(condition);
    final breakdown = point['conditions_breakdown'] as Map<String, dynamic>? ?? {};
    final count = point['count'] as int? ?? 0;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 20, offset: const Offset(0, -4))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 36, height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: color.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(width: 8, height: 8,
                          decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                      const SizedBox(width: 6),
                      Text(_conditionLabel(condition),
                          style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 13)),
                    ],
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$count report${count != 1 ? 's' : ''}',
                    style: const TextStyle(color: _primary, fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(Icons.location_on_outlined, size: 14, color: Colors.grey),
                const SizedBox(width: 4),
                Text(
                  '${(point['latitude'] as num).toStringAsFixed(4)}°N, '
                      '${(point['longitude'] as num).toStringAsFixed(4)}°E',
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
            if (point['last_reported_at'] != null) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.access_time, size: 14, color: Colors.grey),
                  const SizedBox(width: 4),
                  Text(
                    'Last: ${point['last_reported_at'].toString().substring(0, 16).replaceAll('T', ' ')}',
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ],
              ),
            ],
            if (breakdown.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text('Condition Breakdown',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              const SizedBox(height: 10),
              ...breakdown.entries.map((e) {
                final bColor = _conditionColor(e.key);
                final bCount = e.value as int;
                final pct = count > 0 ? bCount / count : 0.0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(width: 10, height: 10,
                              decoration: BoxDecoration(color: bColor, shape: BoxShape.circle)),
                          const SizedBox(width: 8),
                          Text(_conditionLabel(e.key),
                              style: const TextStyle(fontSize: 13)),
                          const Spacer(),
                          Text('$bCount', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: pct,
                          minHeight: 5,
                          backgroundColor: Colors.grey.shade100,
                          valueColor: AlwaysStoppedAnimation<Color>(bColor),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalReports = _points.fold<int>(0, (s, p) => s + (p['count'] as int? ?? 0));

    return Scaffold(
      backgroundColor: const Color(0xFFF0F4F1),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: _primary, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Wildlife Heatmap',
            style: TextStyle(color: _primary, fontWeight: FontWeight.bold, fontSize: 18)),
        actions: [
          // View mode toggle with label
          GestureDetector(
            onTap: () => setState(() {
              _viewMode = _viewMode == HeatmapViewMode.heat
                  ? HeatmapViewMode.markers
                  : HeatmapViewMode.heat;
            }),
            child: Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _viewMode == HeatmapViewMode.heat
                        ? Icons.location_on_outlined
                        : Icons.blur_on,
                    color: _primary, size: 16,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _viewMode == HeatmapViewMode.heat ? 'Markers' : 'Heat',
                    style: const TextStyle(color: _primary, fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.my_location, color: _primary, size: 20),
            tooltip: 'Fit to data',
            onPressed: () {
              if (_points.isNotEmpty) _fitMapToData(_points);
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: _primary, size: 20),
            onPressed: _loadHeatmapData,
          ),
        ],
      ),
      body: Column(
        children: [
          // Legend
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildLegendItem(Colors.red, 'Aggressive'),
                _buildLegendItem(const Color(0xFFF59E0B), 'Suspicious'),
                _buildLegendItem(Colors.blue, 'Injured'),
                _buildLegendItem(const Color(0xFF22C55E), 'Normal'),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFEEF0EE)),
          // Range selector
          _buildRangeSelector(),
          const Divider(height: 1, thickness: 1, color: Color(0xFFEEF0EE)),
          // Map
          Expanded(
            child: _isLoading
                ? const Center(child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: _primary),
                SizedBox(height: 12),
                Text('Loading hotspots...', style: TextStyle(color: Colors.grey, fontSize: 13)),
              ],
            ))
                : _error != null
                ? _buildErrorState()
                : _points.isEmpty
                ? _buildEmptyState()
                : _buildMap(),
          ),
          // Stats bar
          if (!_isLoading && _error == null)
            _buildStatsBar(totalReports),
        ],
      ),
    );
  }

  Widget _buildMap() {
    return FlutterMap(
      key: ValueKey('map_${_points.length}_${_viewMode.name}_${_selectedRange.name}'),
      mapController: _mapController,
      options: MapOptions(
        initialCenter: _defaultCenter,
        initialZoom: _currentZoom,
        minZoom: 3.0,
        maxZoom: 18.0,
        onMapReady: () {
          _mapReady = true;
          // ✅ Auto-fit after map is ready
          if (_points.isNotEmpty) {
            Future.microtask(() => _fitMapToData(_points));
          }
        },
        onPositionChanged: (pos, _) {
          // ✅ Track zoom for dynamic heatmap radius
          if (pos.zoom != null && pos.zoom != _currentZoom) {
            setState(() => _currentZoom = pos.zoom!);
          }
        },
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.wildsentinel.app',
        ),
        if (_viewMode == HeatmapViewMode.heat)
          HeatMapLayer(
            heatMapDataSource: InMemoryHeatMapDataSource(data: _buildHeatmapData()),
            heatMapOptions: HeatMapOptions(
              gradient: {
                0.2: Colors.green,
                0.45: Colors.blue,
                0.7: Colors.yellow,
                1.0: Colors.red,
              },
              minOpacity: 0.45,
              blurFactor: 0.75,
              // ✅ FIX 3: Dynamic radius based on zoom
              radius: _heatmapRadius(),
            ),
          ),
        if (_viewMode == HeatmapViewMode.markers) ...[
          CircleLayer(
            circles: _points.map((point) {
              final condition = point['dominant_condition'] ?? 'normal';
              final color = _conditionColor(condition);
              final count = (point['count'] as int?) ?? 1;
              return CircleMarker(
                point: LatLng(
                  (point['latitude'] as num).toDouble(),
                  (point['longitude'] as num).toDouble(),
                ),
                radius: _markerRadius(count).toDouble(),
                color: color.withValues(alpha: 0.25),
                borderColor: color,
                borderStrokeWidth: 2.5,
              );
            }).toList(),
          ),
          MarkerLayer(
            markers: _points.map((point) {
              final count = (point['count'] as int?) ?? 1;
              final condition = point['dominant_condition'] ?? 'normal';
              final color = _conditionColor(condition);
              final radius = _markerRadius(count);
              return Marker(
                point: LatLng(
                  (point['latitude'] as num).toDouble(),
                  (point['longitude'] as num).toDouble(),
                ),
                width: radius * 2,
                height: radius * 2,
                child: GestureDetector(
                  onTap: () => _showPointDetail(point),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color.withValues(alpha: 0.15),
                    ),
                    child: Center(
                      child: Text(
                        '$count',
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.bold,
                          fontSize: radius * 0.55,
                          shadows: const [Shadow(blurRadius: 4, color: Colors.white)],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }

  Widget _buildRangeSelector() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: HeatmapRange.values.map((range) {
          final selected = range == _selectedRange;
          return Expanded(
            child: GestureDetector(
              onTap: () => _onRangeChanged(range),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: selected ? _primary : const Color(0xFFF1F4F2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Text(
                    range.label,
                    style: TextStyle(
                      color: selected ? Colors.white : const Color(0xFF4A7C65),
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildStatsBar(int totalReports) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          _buildStatChip(
            Icons.location_on,
            '${_points.length} hotspot${_points.length != 1 ? 's' : ''}',
          ),
          const SizedBox(width: 12),
          _buildStatChip(
            Icons.bar_chart_rounded,
            '$totalReports total report${totalReports != 1 ? 's' : ''}',
          ),
          const Spacer(),
          Text(
            _selectedRange.label,
            style: const TextStyle(color: Colors.grey, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildStatChip(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: _primary),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12, fontWeight: FontWeight.w600)),
      ],
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.wifi_off_rounded, color: Colors.red, size: 36),
            ),
            const SizedBox(height: 16),
            const Text('Could not load heatmap', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 8),
            Text(_error!, textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _loadHeatmapData,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.map_outlined, color: _primary.withValues(alpha: 0.5), size: 36),
          ),
          const SizedBox(height: 16),
          const Text('No reports found', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 6),
          Text(
            'No sightings in the last ${_selectedRange.label.toLowerCase()}',
            style: const TextStyle(color: Colors.grey, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10, height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: color.withValues(alpha: 0.4), blurRadius: 4, spreadRadius: 1)]),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF555555), fontWeight: FontWeight.w500)),
      ],
    );
  }
}