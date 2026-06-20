import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  static String get baseUrl {
    if (kIsWeb) {
      return 'http://localhost:8000/api';
    } else if (Platform.isAndroid) {
      return 'http://10.0.2.2:8000/api';
    } else {
      return 'http://localhost:8000/api';
    }
  }

  // ── Token helpers ───────────────────────────────────────────────────────────

  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token');
  }

  static Future<void> saveToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('token', token);
  }

  static Future<void> clearToken() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    await prefs.remove('user');
  }

  static Future<Map<String, String>> getHeaders() async {
    final token = await getToken();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  // ── Auth ────────────────────────────────────────────────────────────────────

  static Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/register'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'name': name,
          'email': email,
          'phone': phone,
          'password': password,
          'role': 'user',
        }),
      ).timeout(const Duration(seconds: 15));
      return jsonDecode(response.body);
    } catch (e) {
      return {'error': 'Connection failed: $e'};
    }
  }

  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/login'),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {'username': email, 'password': password},
      ).timeout(const Duration(seconds: 15));

      final data = jsonDecode(response.body);
      if (data['access_token'] != null) {
        await saveToken(data['access_token']);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user', jsonEncode(data['user']));
      }
      return data;
    } catch (e) {
      return {'error': 'Connection failed: $e'};
    }
  }

  // ── Reports ─────────────────────────────────────────────────────────────────

  /// Current user's own reports (all statuses)
  static Future<List<dynamic>> getMyReports() async {
    try {
      final headers = await getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/reports/my'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return [];
    } catch (e) {
      return [];
    }
  }

  /// All reports — admin only
  static Future<List<dynamic>> getAllReports() async {
    try {
      final headers = await getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/reports/all'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return [];
    } catch (e) {
      return [];
    }
  }

  /// Public broadcasted sightings — visible only when approved + broadcast ON
  static Future<List<dynamic>> getBroadcastedSightings() async {
    try {
      final headers = await getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/alerts/broadcasted'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return [];
    } catch (e) {
      return [];
    }
  }

  /// Submit a new wildlife report
  /// ✅ UPDATED: image is now XFile? (from image_picker) instead of
  /// dart:io File. XFile works identically on web, Android, iOS, and
  /// desktop. We read raw bytes and send via MultipartFile.fromBytes
  /// instead of MultipartFile.fromPath, since fromPath relies on real
  /// filesystem paths which don't exist on Flutter Web (XFile.path is
  /// a blob: URL there, not a readable file path).
  static Future<Map<String, dynamic>> submitReport({
    required String species,
    required String condition,
    required double latitude,
    required double longitude,
    String? observations,
    XFile? image,
  }) async {
    try {
      final token = await getToken();
      final request = http.MultipartRequest(
          'POST', Uri.parse('$baseUrl/reports/submit'));

      if (token != null) {
        request.headers['Authorization'] = 'Bearer $token';
      }

      request.fields['species_reported'] = species;
      request.fields['condition'] = condition;
      request.fields['latitude'] = latitude.toString();
      request.fields['longitude'] = longitude.toString();
      if (observations != null) {
        request.fields['observations'] = observations;
      }
      if (image != null) {
        final bytes = await image.readAsBytes();
        request.files.add(
          http.MultipartFile.fromBytes(
            'image',
            bytes,
            filename: image.name,
          ),
        );
      }

      final response = await request.send()
          .timeout(const Duration(seconds: 30));
      final responseData = await response.stream.bytesToString();
      return jsonDecode(responseData);
    } catch (e) {
      return {'error': 'Connection failed: $e'};
    }
  }

  // ── Detection (ML) ──────────────────────────────────────────────────────────

  /// ML detection details for a specific report — GET /api/reports/{report_id}/detection
  /// Returns species_detected, confidence (0–1), is_verified, detected_at.
  /// Returns null if no detection record exists or the request fails.
  static Future<Map<String, dynamic>?> getReportDetection(int reportId) async {
    try {
      final headers = await getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/reports/$reportId/detection'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return null;
    } catch (e) {
      debugPrint('❌ getReportDetection error: $e');
      return null;
    }
  }

  // ── Alerts ──────────────────────────────────────────────────────────────────

  /// All alerts — used by alerts screen
  static Future<List<dynamic>> getAlerts() async {
    try {
      final headers = await getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/alerts/all'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return [];
    } catch (e) {
      return [];
    }
  }

  /// ✅ FIXED — calls POST /api/alerts/approve/{report_id}
  /// Same endpoint Swagger uses. Creates alert + triggers visibility.
  static Future<bool> approveReport(int reportId) async {
    try {
      final headers = await getHeaders();
      debugPrint('📡 approveReport → POST $baseUrl/alerts/approve/$reportId');

      final response = await http.post(
        Uri.parse('$baseUrl/alerts/approve/$reportId'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));

      debugPrint('📡 approveReport status: ${response.statusCode}');
      debugPrint('📡 approveReport body: ${response.body}');

      // Backend returns 200 or 201 on success
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      debugPrint('❌ approveReport error: $e');
      return false;
    }
  }

  /// ✅ FIXED — calls POST /api/alerts/reject/{report_id}
  /// Same endpoint Swagger uses. Sets is_visible = false.
  static Future<bool> rejectReport(int reportId) async {
    try {
      final headers = await getHeaders();
      debugPrint('📡 rejectReport → POST $baseUrl/alerts/reject/$reportId');

      final response = await http.post(
        Uri.parse('$baseUrl/alerts/reject/$reportId'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));

      debugPrint('📡 rejectReport status: ${response.statusCode}');
      debugPrint('📡 rejectReport body: ${response.body}');

      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      debugPrint('❌ rejectReport error: $e');
      return false;
    }
  }

  /// Resolve an active alert — admin only
  static Future<bool> resolveAlert(int alertId) async {
    try {
      final headers = await getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/alerts/resolve/$alertId'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      debugPrint('❌ resolveAlert error: $e');
      return false;
    }
  }

  // ── Admin ───────────────────────────────────────────────────────────────────

  /// Admin stats: pending_reviews, verified_today, broadcast_enabled
  static Future<Map<String, dynamic>> getAdminStats() async {
    try {
      final headers = await getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/admin/stats'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {
        'pending_reviews': 0,
        'verified_today': 0,
        'broadcast_enabled': false,
      };
    } catch (e) {
      return {
        'pending_reviews': 0,
        'verified_today': 0,
        'broadcast_enabled': false,
      };
    }
  }

  /// Toggle public broadcast on/off — admin only
  static Future<bool> broadcastAlert(bool enabled) async {
    try {
      final headers = await getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/admin/broadcast'),
        headers: headers,
        body: jsonEncode({'enabled': enabled}),
      ).timeout(const Duration(seconds: 10));
      debugPrint('📡 broadcastAlert → ${response.statusCode}: ${response.body}');
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('❌ broadcastAlert error: $e');
      return false;
    }
  }

  /// Update report status directly — used only for edge cases
  /// For approve/reject always use approveReport() / rejectReport()
  static Future<Map<String, dynamic>> updateReportStatus(
      int reportId, String status) async {
    try {
      final headers = await getHeaders();
      final response = await http.put(
        Uri.parse('$baseUrl/admin/reports/$reportId/status'),
        headers: headers,
        body: jsonEncode({'status': status}),
      ).timeout(const Duration(seconds: 10));
      debugPrint('📡 updateReportStatus → ${response.statusCode}: ${response.body}');
      return jsonDecode(response.body);
    } catch (e) {
      debugPrint('❌ updateReportStatus error: $e');
      return {'error': 'Connection failed: $e'};
    }
  }

  // ── Heatmap ─────────────────────────────────────────────────────────────────

  /// Clustered heatmap hotspots — GET /api/heatmap
  /// [range] one of: '24h', '7d', '30d', 'all' (default '7d')
  /// [condition] optional filter: normal, injured, rage, poached
  /// Backend applies its own visibility rule based on the logged-in
  /// user's role (admins see all reports, regular users only see
  /// broadcast-approved ones) — no client-side filtering needed.
  static Future<List<dynamic>> getHeatmapPoints({
    String range = '7d',
    String? condition,
  }) async {
    try {
      final headers = await getHeaders();
      final queryParams = <String, String>{'range': range};
      if (condition != null) queryParams['condition'] = condition;

      final uri = Uri.parse('$baseUrl/heatmap')
          .replace(queryParameters: queryParams);

      final response = await http.get(uri, headers: headers)
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        return decoded['points'] ?? [];
      }
      debugPrint('❌ getHeatmapPoints status: ${response.statusCode}: ${response.body}');
      return [];
    } catch (e) {
      debugPrint('❌ getHeatmapPoints error: $e');
      return [];
    }
  }

  /// Daily report-count trend — GET /api/heatmap/trend
  /// [range] one of: '24h', '7d', '30d', 'all' (default '30d')
  static Future<List<dynamic>> getHeatmapTrend({String range = '30d'}) async {
    try {
      final headers = await getHeaders();
      final uri = Uri.parse('$baseUrl/heatmap/trend')
          .replace(queryParameters: {'range': range});

      final response = await http.get(uri, headers: headers)
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        return decoded['buckets'] ?? [];
      }
      debugPrint('❌ getHeatmapTrend status: ${response.statusCode}: ${response.body}');
      return [];
    } catch (e) {
      debugPrint('❌ getHeatmapTrend error: $e');
      return [];
    }
  }

  // ── Image / ML ──────────────────────────────────────────────────────────────

  static Future<Map<String, dynamic>> detectSpecies(File image) async {
    try {
      final token = await getToken();
      final request =
      http.MultipartRequest('POST', Uri.parse('$baseUrl/detect'));
      if (token != null) request.headers['Authorization'] = 'Bearer $token';
      request.files
          .add(await http.MultipartFile.fromPath('image', image.path));
      final response = await request.send()
          .timeout(const Duration(seconds: 30));
      final responseData = await response.stream.bytesToString();
      return jsonDecode(responseData);
    } catch (e) {
      return {'error': 'Connection failed: $e'};
    }
  }
}
