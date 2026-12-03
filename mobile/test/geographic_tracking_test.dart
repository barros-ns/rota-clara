import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:rota_clara/features/rastreamento/delivery_map.dart';
import 'package:rota_clara/models/delivery.dart';
import 'package:rota_clara/models/delivery_tracking.dart';

class _LocalTiles extends TileProvider {
  @override
  ImageProvider getImage(
    TileCoordinates coordinates,
    TileLayer options,
  ) => MemoryImage(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a5XcAAAAASUVORK5CYII=',
    ),
  );
}

void main() {
  const origin = LatLng(-23.0, -46);
  const destination = LatLng(-23.0, -45.9);
  const position = LatLng(-23.0, -45.95);
  final now = DateTime.utc(2026, 12, 3, 12);

  test('valida pares sem inventar coordenadas', () {
    expect(parseTrackingCoordinate('-23.5, -46.6'), const LatLng(-23.5, -46.6));
    expect(parseTrackingCoordinate('NaN, 1'), isNull);
    expect(parseTrackingCoordinate('1, 181'), isNull);
    expect(parseTrackingCoordinate('Santos'), isNull);
    expect(parseTrackingCoordinate('1, 2, 3'), isNull);
  });

  test('estima distância somente com GPS recente e próximo do trajeto', () {
    DeliveryTracking track(LatLng fix, DateTime time, double accuracy) =>
        DeliveryTracking(
          origin: origin,
          destination: destination,
          position: fix,
          capturedAt: time,
          accuracy: accuracy,
          route: const [origin, destination],
        );
    expect(track(position, now, 10).remainingMeters(now), closeTo(5120, 80));
    expect(
      track(const LatLng(-24, -45.95), now, 10).remainingMeters(now),
      isNull,
    );
    expect(
      track(
        position,
        now.subtract(const Duration(minutes: 6)),
        10,
      ).remainingMeters(now),
      isNull,
    );
    expect(track(position, now, 250).remainingMeters(now), isNull);
    expect(
      const DeliveryTracking(position: position).remainingMeters(now),
      isNull,
    );
  });

  test('divide rotas aéreas ou marítimas que cruzam o antimeridiano', () {
    final pieces = routeSegments(const [LatLng(-10, 170), LatLng(-20, -170)]);
    expect(pieces, [
      const [LatLng(-10, 170), LatLng(-15, 180)],
      const [LatLng(-15, -180), LatLng(-20, -170)],
    ]);
  });

  testWidgets(
    'mostra estado vazio e desenha marcadores, rota e centralização',
    (tester) async {
      Future<void> render(
        DeliveryTracking info,
        TransportMode mode, {
        TileProvider? tiles,
      }) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DeliveryMap(info, mode, tileProvider: tiles),
            ),
          ),
        ),
      );
      await render(const DeliveryTracking(), TransportMode.aereo);
      expect(
        find.text('Ainda não há coordenadas para exibir no mapa.'),
        findsOneWidget,
      );
      expect(find.byType(FlutterMap), findsNothing);

      await render(
        const DeliveryTracking(
          origin: origin,
          destination: destination,
          position: position,
          route: [origin, destination],
        ),
        TransportMode.aereo,
        tiles: _LocalTiles(),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Origem'), findsOneWidget);
      expect(find.byTooltip('Destino'), findsOneWidget);
      expect(find.byTooltip('Última localização'), findsOneWidget);
      expect(find.byIcon(Icons.flight), findsOneWidget);
      expect(find.byType(PolylineLayer), findsOneWidget);
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      await tester.tap(find.text('Centralizar localização atual'));
      await tester.pumpAndSettle();
      final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
      expect(
        map.mapController!.camera.center.latitude,
        closeTo(position.latitude, 0.0001),
      );
      expect(
        map.mapController!.camera.center.longitude,
        closeTo(position.longitude, 0.0001),
      );
    },
  );
}
