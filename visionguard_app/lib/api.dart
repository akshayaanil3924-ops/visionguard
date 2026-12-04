import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'event.dart';

class Api {
  static String baseUrl = 'http://10.0.2.2:5000';

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    baseUrl = p.getString('server') ?? baseUrl;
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
}