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
    await prefs.remove('view_mode');
  }

  // ── View mode (admin dashboard vs normal user dashboard) ────────────────────
  // This is a LOCAL display preference only — it never touches the token or
  // changes what the backend allows. A user with role == 'admin' can flip
  // between "user" and "admin" views from Settings without logging out.
  static Future<String> getViewMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('view_mode') ?? 'user';
  }

  static Future<void> setViewMode(String mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('view_mode', mode);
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

  // ── Alerts ──────────────────────────────────────────────────────────────────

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

  // ✅ NEW: Recent Sightings feed. Hits /alerts/recent, which returns
  // RecentSightingResponse rows — these actually carry species_reported,
  // ml_species_detected/confidence, condition, status, and timestamp.
  // (AlertResponse from getAlerts() above carries NONE of those, which is
  // why species/timestamp were always blank on the dashboard before.)
  static Future<List<dynamic>> getRecentSightings() async {
    try {
      final headers = await getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/alerts/recent'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<bool> approveReport(int reportId) async {
    try {
      final headers = await getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/alerts/approve/$reportId'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      return false;
    }
  }

  static Future<bool> rejectReport(int reportId) async {
    try {
      final headers = await getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/alerts/reject/$reportId'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      return false;
    }
  }

  static Future<bool> resolveAlert(int alertId) async {
    try {
      final headers = await getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/alerts/resolve/$alertId'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      return false;
    }
  }

  // ── Admin ───────────────────────────────────────────────────────────────────

  static Future<Map<String, dynamic>> getAdminStats() async {
    try {
      final headers = await getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/admin/stats'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) return jsonDecode(response.body);
      // Return null or throw to indicate lack of permission
      return {};
    } catch (e) {
      return {};
    }
  }

  static Future<Map<String, dynamic>> updateReportStatus(
      int reportId, String status) async {
    try {
      final headers = await getHeaders();
      final response = await http.put(
        Uri.parse('$baseUrl/admin/reports/$reportId/status'),
        headers: headers,
        body: jsonEncode({'status': status}),
      ).timeout(const Duration(seconds: 10));
      return jsonDecode(response.body);
    } catch (e) {
      return {'error': 'Connection failed: $e'};
    }
  }

  // ── Stats (community-wide) ──────────────────────────────────────────────────

  static Future<Map<String, dynamic>> getPublicStats() async {
    try {
      final headers = await getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/stats/public'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {'total_reports': 0, 'verified_total': 0, 'reports_this_week': 0};
    } catch (e) {
      return {'total_reports': 0, 'verified_total': 0, 'reports_this_week': 0};
    }
  }

  // ✅ NEW: KPI summary for the dashboard's overview section. App-wide,
  // no auth dependency on the backend side — visible to every user.
  static Future<Map<String, dynamic>> getSummaryStats() async {
    final fallback = {
      'total_reports': 0,
      'condition_breakdown': {'normal': 0, 'injured': 0, 'rage': 0, 'poached': 0},
      'suspicious_total': 0,
      'verified_total': 0,
      'pending_total': 0,
      'rejected_total': 0,
      'incidents_resolved': 0,
      'active_alerts': 0,
    };
    try {
      final headers = await getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/stats/summary'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return fallback;
    } catch (e) {
      return fallback;
    }
  }

  // ── Heatmap ─────────────────────────────────────────────────────────────────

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
      return [];
    } catch (e) {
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
      return null;
    }
  }
}
