import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/delivery.dart';

class ClientRepository {
  const ClientRepository(this.client);
  final SupabaseClient client;

  Future<Map<String, dynamic>> dashboard() =>
      client.rpc<Map<String, dynamic>>('client_dashboard');

  Future<List<Delivery>> recentDeliveries() async {
    final rows = await client
        .from('delivery_overview')
        .select()
        .order('created_at')
        .order('id')
        .limit(5);
    return rows.map(Delivery.new).toList();
  }

  Future<List<Map<String, dynamic>>> notifications({int? before}) {
    final query = client.from('client_notifications').select();
    return (before == null ? query : query.lt('id', before))
        .order('id')
        .limit(26);
  }

  Future<void> markRead(int id) async {
    await client.rpc('mark_client_notification_read', params: {'p_id': id});
  }

  Future<int> countForServices({String? clientId}) {
    final query = client.from('support_tickets').count();
    return clientId == null
        ? query.inFilter('status', [
            'aberto',
            'em_atendimento',
            'aguardando_resposta',
          ])
        : query.eq('client_id', clientId).eq('status', 'aberto');
  }

  Future<List<Map<String, dynamic>>> tickets({
    String? deliveryId,
    String? status,
    int offset = 0,
  }) {
    var query = client.from('support_tickets').select();
    if (deliveryId != null) query = query.eq('delivery_id', deliveryId);
    if (status != null) query = query.eq('status', status);
    return query.order('updated_at').order('id').range(offset, offset + 25);
  }

  Future<Map<String, dynamic>?> ticket(String id) =>
      client.from('support_tickets').select().eq('id', id).maybeSingle();

  Future<List<Map<String, dynamic>>> ticketMessages(String id) => client
      .from('support_messages')
      .select()
      .eq('ticket_id', id)
      .order('id', ascending: true);

  Future<String> openTicket(
    String deliveryId,
    String category,
    String description,
  ) => client.rpc<String>(
    'open_support_ticket',
    params: {
      'p_delivery': deliveryId,
      'p_category': category,
      'p_description': description,
    },
  );

  Future<void> reply(
    String ticketId,
    String expectedStatus,
    String body,
    String? status,
  ) async {
    await client.rpc(
      'reply_support_ticket',
      params: {
        'p_ticket': ticketId,
        'p_expected_status': expectedStatus,
        'p_message': body,
        'p_status': status,
      },
    );
  }

  Future<Map<String, dynamic>?> receipt(String deliveryId) => client
      .from('delivery_receipts')
      .select()
      .eq('delivery_id', deliveryId)
      .maybeSingle();

  Future<Map<String, dynamic>?> review(String deliveryId) => client
      .from('delivery_reviews')
      .select('stars,comment,created_at')
      .eq('delivery_id', deliveryId)
      .maybeSingle();

  Future<Map<String, dynamic>> addReview(
    String deliveryId,
    int stars,
    String comment,
  ) => client.rpc<Map<String, dynamic>>(
    'review_delivery',
    params: {'p_delivery': deliveryId, 'p_stars': stars, 'p_comment': comment},
  );

  Future<void> recordReceipt(
    String deliveryId,
    String outcome,
    String note,
  ) async {
    await client.rpc(
      'record_delivery_receipt',
      params: {'p_delivery': deliveryId, 'p_outcome': outcome, 'p_note': note},
    );
  }
}
