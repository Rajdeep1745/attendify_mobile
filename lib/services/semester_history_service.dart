import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/constants.dart';
import 'api_client.dart';

class SemesterHistoryService {
  static Future<Map<String, dynamic>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final response = await ApiClient.get(
      Uri.parse('$baseUrl/users/me/history'),
      headers: {'Authorization': 'Bearer ${prefs.getString('token')}'},
    );
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode != 200) {
      throw Exception(data['error'] ?? 'Unable to load semester history');
    }
    return data;
  }
}
