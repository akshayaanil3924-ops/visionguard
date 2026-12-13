import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'event.dart';

class Api {
  // Chrome on the PC uses localhost; Android emulators reach the PC via 10.0.2.2.
  static String baseUrl =
      kIsWeb ? 'http://127.0.0.1:5000' : 'http://10.0.2.2:5000';

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final saved = p.getString('server');
    if (kIsWeb && (saved == null || saved == 'http://10.0.2.2:5000')) {
      baseUrl = 'http://127.0.0.1:5000';
    } else {
      baseUrl = saved ?? 'http://10.0.2.2:5000';
    }
  }

  static Future<void> save(String url) async {
    final p = await SharedPreferences.getInstance();

    baseUrl = url.endsWith('/')
        ? url.substring(0, url.length - 1)
        : url;

    await p.setString('server', baseUrl);
  }

  static Future<List<VgEvent>> events({
    String? type,
    String? status,
    int limit = 50,
  }) async {
    final q = <String, String>{'limit': '$limit'};

    if (type != null) q['type'] = type;
    if (status != null) q['status'] = status;

    final uri = Uri.parse('$baseUrl/events')
        .replace(queryParameters: q);

    final r = await http.get(uri)
        .timeout(const Duration(seconds: 5));

    if (r.statusCode != 200) {
      throw Exception('Server error ${r.statusCode}');
    }

    return (jsonDecode(r.body) as List)
        .map((e) => VgEvent.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<Map<String, dynamic>> stats() async {
    final r = await http.get(
      Uri.parse('$baseUrl/stats'),
    ).timeout(const Duration(seconds: 5));

    if (r.statusCode != 200) {
      throw Exception('Server error ${r.statusCode}');
    }

    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<void> ack(String id) async {
    final r = await http.patch(
      Uri.parse('$baseUrl/events/$id/ack'),
    ).timeout(const Duration(seconds: 5));

    if (r.statusCode != 200) {
      throw Exception('Server error ${r.statusCode}');
    }
  }

  static Future<List<Map<String, dynamic>>> cameras() async {
    final r = await http
        .get(Uri.parse('$baseUrl/cameras'))
        .timeout(const Duration(seconds: 4));

    if (r.statusCode != 200) {
      throw Exception('Server error ${r.statusCode}');
    }

    return (jsonDecode(r.body) as List)
        .map((camera) => Map<String, dynamic>.from(camera as Map))
        .toList();
  }

  static Future<Map<String, dynamic>> cameraStatus({String cameraId = 'cam1'}) async {
    final r = await http
        .get(Uri.parse('$baseUrl/camera/status/${Uri.encodeComponent(cameraId)}'))
        .timeout(const Duration(seconds: 4));

    if (r.statusCode != 200) {
      throw Exception('Server error ${r.statusCode}');
    }

    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Uint8List?> liveFrame({String cameraId = 'cam1'}) async {
    final r = await http
        .get(Uri.parse('$baseUrl/live/${Uri.encodeComponent(cameraId)}.jpg'))
        .timeout(const Duration(seconds: 4));

    return r.statusCode == 200 ? r.bodyBytes : null;
  }
}
