import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/delivery_tracking.dart';

class TrackingRepository {
  const TrackingRepository(this.client);
  final SupabaseClient client;

  Future<DeliveryTracking> read(String deliveryId) async {
    final row = await client
        .from('delivery_tracking')
        .select()
        .eq('delivery_id', deliveryId)
        .maybeSingle();
    return row == null
        ? const DeliveryTracking()
        : DeliveryTracking.fromRow(row);
  }

  RealtimeChannel subscribe(String deliveryId, void Function() refresh) =>
      client
          .channel('geo:$deliveryId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'delivery_tracking',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'delivery_id',
              value: deliveryId,
            ),
            callback: (_) => refresh(),
          )
          .subscribe();

  Future<void> savePlan(
    String deliveryId,
    DateTime? expected, {
    required LatLng? origin,
    required LatLng? destination,
    required List<LatLng>? via,
    required DateTime? eta,
  }) async {
    await client.rpc(
      'save_delivery_tracking_plan',
      params: {
        'p_delivery_id': deliveryId,
        'p_origin_lat': origin?.latitude,
        'p_origin_lng': origin?.longitude,
        'p_destination_lat': destination?.latitude,
        'p_destination_lng': destination?.longitude,
        'p_via': via
            ?.map((point) => [point.latitude, point.longitude])
            .toList(),
        'p_eta': eta?.toUtc().toIso8601String(),
        'p_expected_updated_at': expected?.toUtc().toIso8601String(),
      },
    );
  }

  Future<void> record(
    String deliveryId,
    LatLng position,
    double accuracy,
    DateTime timestamp,
  ) async {
    await client.rpc(
      'record_delivery_location',
      params: {
        'p_delivery_id': deliveryId,
        'p_lat': position.latitude,
        'p_lng': position.longitude,
        'p_accuracy_m': accuracy,
        'p_captured_at': timestamp.toUtc().toIso8601String(),
      },
    );
  }
}
