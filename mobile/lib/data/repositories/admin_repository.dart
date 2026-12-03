import 'package:supabase_flutter/supabase_flutter.dart';

class AdminRepository {
  const AdminRepository(this.client);

  static const pageSize = 25;
  final SupabaseClient client;

  Future<({List<AdminUser> users, Map<String, int> counts, bool hasMore})>
  users({
    required String search,
    required String? role,
    required bool? active,
    required int offset,
  }) async {
    final result = await client.rpc<Map<String, dynamic>>(
      'admin_users',
      params: {
        'p_search': search,
        'p_role': role,
        'p_active': active,
        'p_offset': offset,
      },
    );
    final rows = result['users'] as List<dynamic>;
    return (
      users: rows
          .take(pageSize)
          .map((row) => AdminUser(row as Map<String, dynamic>))
          .toList(),
      counts: Map<String, int>.from(result['counts'] as Map),
      hasMore: rows.length > pageSize,
    );
  }

  Future<void> update(AdminUser original, String role, bool active) async {
    await client.rpc(
      'admin_set_access',
      params: {
        'p_user_id': original.id,
        'p_role': role,
        'p_active': active,
        'p_expected_role': original.role,
        'p_expected_active': original.active,
      },
    );
  }

  Future<List<Map<String, dynamic>>> audit({int? before}) async {
    final rows = await client.rpc<List<dynamic>>(
      'admin_audit_events',
      params: {'p_before': before},
    );
    return rows.cast<Map<String, dynamic>>();
  }
}

class AdminUser {
  AdminUser(Map<String, dynamic> row)
    : id = row['id'] as String,
      name = row['name'] as String,
      email = row['email'] as String?,
      role = row['role'] as String,
      active = row['is_active'] as bool,
      createdAt = DateTime.tryParse(
        row['created_at'] as String? ?? '',
      )?.toLocal();

  final String id, name, role;
  final String? email;
  final bool active;
  final DateTime? createdAt;
}
