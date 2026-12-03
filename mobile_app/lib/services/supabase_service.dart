import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseService {
  final SupabaseClient _client = Supabase.instance.client;

  // Example: fetch locations
  Future<List<Map<String, dynamic>>> fetchLocations() async {
    final res = await _client.from('locations').select();
    return List<Map<String, dynamic>>.from(res);
  }

  // Example: insert order
  Future<void> insertOrder(Map<String, dynamic> data) async {
    await _client.from('orders').insert(data);
  }

  // Add other CRUD methods as needed for FR‑Axx, FR‑Oxx, FR‑Pxx
}
