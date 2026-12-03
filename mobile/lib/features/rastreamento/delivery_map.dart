import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/transport_ui.dart';
import '../../core/ui.dart';
import '../../models/delivery.dart';
import '../../models/delivery_tracking.dart';

class DeliveryMap extends StatefulWidget {
  const DeliveryMap(this.tracking, this.mode, {this.tileProvider, super.key});
  final DeliveryTracking tracking;
  final TransportMode mode;
  final TileProvider? tileProvider;

  @override
  State<DeliveryMap> createState() => _DeliveryMapState();
}

class _DeliveryMapState extends State<DeliveryMap> {
  final controller = MapController();
  bool tileError = false;
  int tileAttempt = 0;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void failedTile() {
    if (tileError) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !tileError) setState(() => tileError = true);
    });
  }

  Marker marker(LatLng point, String title, IconData icon, Color color) =>
      Marker(
        point: point,
        width: 46,
        height: 46,
        child: Tooltip(
          message: title,
          child: CircleAvatar(
            backgroundColor: color,
            foregroundColor: Colors.white,
            child: Icon(icon),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final info = widget.tracking;
    final markers = [
      if (info.origin case final point?)
        marker(point, 'Origem', Icons.trip_origin, forest),
      if (info.destination case final point?)
        marker(point, 'Destino', Icons.flag_outlined, Colors.teal),
      if (info.position case final point?)
        marker(
          point,
          'Última localização',
          transportIcon(widget.mode),
          Colors.blue.shade800,
        ),
    ];
    final points = {
      ...markers.map((item) => item.point),
      ...info.route,
    }.toList();
    if (points.isEmpty) {
      return const EmptyNotice(
        Icons.map_outlined,
        'Ainda não há coordenadas para exibir no mapa.',
      );
    }
    final worldSpan =
        points.map((point) => point.longitude).reduce((a, b) => a > b ? a : b) -
        points.map((point) => point.longitude).reduce((a, b) => a < b ? a : b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 340,
            child: FlutterMap(
              mapController: controller,
              options: MapOptions(
                initialCenter: info.position ?? points.first,
                initialZoom: 12,
                minZoom: 2,
                maxZoom: 19,
                initialCameraFit: points.length > 1 && worldSpan <= 180
                    ? CameraFit.coordinates(
                        coordinates: points,
                        padding: const EdgeInsets.all(36),
                        maxZoom: 15,
                      )
                    : null,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                TileLayer(
                  key: ValueKey(tileAttempt),
                  tileProvider: widget.tileProvider,
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'br.com.rotaclara.rota_clara',
                  maxNativeZoom: 19,
                  errorTileCallback: (_, _, _) => failedTile(),
                ),
                if (info.route.isNotEmpty)
                  PolylineLayer(
                    polylines: [
                      for (final segment in routeSegments(info.route))
                        Polyline(
                          points: segment,
                          color: forest,
                          strokeWidth: 4,
                        ),
                    ],
                  ),
                MarkerLayer(markers: markers),
              ],
            ),
          ),
        ),
        Wrap(
          spacing: 4,
          children: [
            OutlinedButton.icon(
              onPressed: info.position == null
                  ? null
                  : () => controller.move(info.position!, 15),
              icon: const Icon(Icons.my_location),
              label: const Text('Centralizar localização atual'),
            ),
            TextButton(
              onPressed: () => launchUrl(
                Uri.parse('https://www.openstreetmap.org/copyright'),
              ),
              child: const Text('© OpenStreetMap contributors'),
            ),
          ],
        ),
        if (tileError)
          ListTile(
            title: const Text(
              'Parte do mapa não carregou. As coordenadas salvas continuam disponíveis.',
            ),
            trailing: TextButton(
              onPressed: () => setState(() {
                tileError = false;
                tileAttempt++;
              }),
              child: const Text('Tentar novamente'),
            ),
          ),
      ],
    );
  }
}
