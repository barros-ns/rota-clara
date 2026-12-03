import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/transport_request.dart';

class RequestRepository {
  const RequestRepository(this.client);
  final SupabaseClient client;

  Future<int> countForServices({String? clientId}) {
    final query = client.from('transport_requests').count();
    return clientId == null
        ? query.eq('status', 'solicitada')
        : query.eq('client_id', clientId);
  }

  Future<List<TransportRequest>> list({
    required int offset,
    String? status,
  }) async {
    final query = client.from('transport_requests').select();
    final rows = await (status == null ? query : query.eq('status', status))
        .order('created_at')
        .order('id')
        .range(offset, offset + 25);
    return rows.map(TransportRequest.new).toList();
  }

  Future<TransportRequest?> find(String id) async {
    final row = await client
        .from('transport_requests')
        .select()
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : TransportRequest(row);
  }

  Future<List<Map<String, dynamic>>> history(
    String id, {
    bool clientView = false,
  }) async {
    if (clientView) {
      final rows = await client.rpc<List<dynamic>>(
        'client_request_history',
        params: {'p_request': id},
      );
      return rows.cast<Map<String, dynamic>>();
    }
    return client
        .from('request_events')
        .select()
        .eq('request_id', id)
        .order('id', ascending: true);
  }

  Future<void> save(
    Map<String, dynamic> fields,
    TransportRequest? existing,
  ) async {
    await client.rpc(
      'save_transport_request',
      params: {
        'p_fields': fields,
        'p_id': existing?.id,
        'p_revision': existing?.revision,
      },
    );
  }

  Future<List<Map<String, dynamic>>> drivers() async {
    final rows = await client.rpc<List<dynamic>>('request_transport_drivers');
    return rows.cast<Map<String, dynamic>>();
  }

  Future<void> decide(
    TransportRequest request,
    String action, {
    String? note,
    String? driverId,
    DateTime? dueAt,
    String? vehicle,
    String? operatorName,
  }) async {
    await client.rpc(
      'decide_transport_request',
      params: {
        'p_id': request.id,
        'p_revision': request.revision,
        'p_action': action,
        'p_note': note,
        'p_driver_id': driverId,
        'p_due_at': dueAt?.toUtc().toIso8601String(),
        'p_vehicle': vehicle,
        'p_operator': operatorName,
      },
    );
  }
}
