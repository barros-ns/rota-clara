import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/delivery.dart';

class DeliveryRepository {
  DeliveryRepository(this.client);
  final SupabaseClient client;

  Future<Map<String, dynamic>> profile() => client
      .from('profiles')
      .select()
      .eq('id', client.auth.currentUser!.id)
      .single();

  Future<List<Delivery>> deliveries() async {
    final rows = await client
        .from('delivery_overview')
        .select()
        .order('due_at', ascending: true);
    return rows.map(Delivery.new).toList();
  }

  Future<Delivery?> byRequest(String requestId) async {
    final row = await client
        .from('delivery_overview')
        .select()
        .eq('request_id', requestId)
        .maybeSingle();
    return row == null ? null : Delivery(row);
  }

  Future<Delivery?> find(String id) async {
    final row = await client
        .from('delivery_overview')
        .select()
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : Delivery(row);
  }

  Future<List<DeliveryEvent>> history(
    String deliveryId, {
    bool clientView = false,
  }) async {
    if (clientView) {
      final rows = await client.rpc<List<dynamic>>(
        'client_delivery_history',
        params: {'p_delivery': deliveryId},
      );
      return rows.cast<Map<String, dynamic>>().map(DeliveryEvent.new).toList();
    }
    final rows = await client
        .from('delivery_events')
        .select()
        .eq('delivery_id', deliveryId)
        .order('occurred_at', ascending: true)
        .order('id', ascending: true);
    return rows.map(DeliveryEvent.new).toList();
  }

  Future<Map<String, dynamic>> supervisorDashboard() =>
      client.rpc<Map<String, dynamic>>('supervisor_dashboard');

  Future<void> resolveOccurrence(int eventId) async {
    await client.rpc(
      'resolve_delivery_occurrence',
      params: {'p_event': eventId},
    );
  }

  Future<void> create(
    String destination,
    String vehicle,
    DateTime dueAt, {
    TransportMode mode = TransportMode.rodoviario,
    String? origin,
    String? operatorName,
  }) async {
    await client.rpc(
      'create_modal_delivery',
      params: {
        'p_destination': destination,
        'p_vehicle': vehicle,
        'p_mode': mode.wireValue,
        'p_origin': origin,
        'p_operator': operatorName,
        'p_due_at': dueAt.toUtc().toIso8601String(),
      },
    );
  }

  Future<List<({String id, String name})>> reassignmentDrivers() async {
    final rows = await client.rpc<List<dynamic>>('list_reassignment_drivers');
    return rows
        .map((row) => (id: row['id'] as String, name: row['name'] as String))
        .toList();
  }

  Future<void> reassign(
    Delivery delivery,
    String driverId,
    String reason,
  ) async {
    await client.rpc(
      'reassign_delivery',
      params: {
        'p_delivery_id': delivery.id,
        'p_expected_driver_id': delivery.driverId,
        'p_driver_id': driverId,
        'p_reason': reason,
      },
    );
  }

  Future<void> changeDeadline(
    Delivery delivery,
    DateTime date,
    String reason,
  ) async {
    await client.rpc(
      'change_delivery_deadline',
      params: {
        'p_delivery': delivery.id,
        'p_expected': delivery.dueAt.toUtc().toIso8601String(),
        'p_new': date.toUtc().toIso8601String(),
        'p_reason': reason,
      },
    );
  }

  Future<void> record(String id, {String? status, String? note}) async {
    await client.rpc(
      'record_delivery_event',
      params: {'p_delivery_id': id, 'p_status': status, 'p_note': note},
    );
  }
}
