import 'dart:async';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/transport_ui.dart';
import '../../core/ui.dart';
import '../../data/repositories/delivery_repository.dart';
import '../../data/repositories/tracking_repository.dart';
import '../../models/delivery.dart';
import '../../models/delivery_tracking.dart';
import 'delivery_map.dart';
import 'device_location.dart';
import 'tracking_plan_dialog.dart';

class TrackingPage extends StatefulWidget {
  const TrackingPage(this.initial, this.deliveries, this.role, {super.key});

  final Delivery initial;
  final DeliveryRepository deliveries;
  final String role;

  @override
  State<TrackingPage> createState() => _TrackingState();
}

class _TrackingState extends State<TrackingPage> with WidgetsBindingObserver {
  late Delivery delivery = widget.initial;
  late final trackingRepository = TrackingRepository(widget.deliveries.client);
  late final RealtimeChannel channel;
  Timer? pollTimer, shareTimer;
  DeliveryTracking? tracking;
  bool available = true, loading = true, reading = false, sending = false;
  String? readError, gpsError;
  int captureVersion = 0;
  bool requestingFromButton = false;

  bool get demo => delivery.mode == TransportMode.pomboCorreio;
  bool get mayEdit =>
      delivery.active && ['despachante', 'supervisor'].contains(widget.role);
  bool get maySend =>
      delivery.active &&
      !demo &&
      ['motorista', 'despachante', 'supervisor'].contains(widget.role) &&
      delivery.driverId == widget.deliveries.client.auth.currentUser?.id;
  bool get visible =>
      mounted &&
      ModalRoute.of(context)?.isCurrent == true &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(refresh());
    channel = trackingRepository.subscribe(delivery.id, () {
      if (visible) unawaited(refresh());
    });
    pollTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (visible) unawaited(refresh());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    captureVersion++;
    pollTimer?.cancel();
    shareTimer?.cancel();
    unawaited(widget.deliveries.client.removeChannel(channel));
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      // The native permission prompt can briefly take focus before returning it.
      if (state != AppLifecycleState.inactive || !requestingFromButton) {
        stopSharing();
      }
    } else if (visible && !reading) {
      unawaited(refresh());
    }
  }

  void stopSharing() {
    captureVersion++;
    if (shareTimer != null) {
      shareTimer!.cancel();
      setState(() => shareTimer = null);
    }
  }

  Future<void> refresh() async {
    if (!mounted || reading) return;
    reading = true;
    try {
      final (record, info) = await (
        widget.deliveries.find(delivery.id),
        trackingRepository.read(delivery.id),
      ).wait;
      if (!mounted) return;
      setState(() {
        available = record != null;
        if (record != null) delivery = record;
        tracking = record == null ? null : info;
        readError = null;
        loading = false;
      });
      if ((!available || !maySend) && shareTimer != null) stopSharing();
    } catch (_) {
      if (mounted) {
        setState(() {
          readError =
              'Não foi possível atualizar o rastreamento. Confira a conexão e tente novamente.';
          loading = false;
        });
      }
    } finally {
      reading = false;
    }
  }

  Future<void> capture({required bool askPermission}) async {
    if (sending || !available || !maySend || !visible) return;
    final version = captureVersion;
    requestingFromButton = askPermission;
    setState(() {
      sending = true;
      gpsError = null;
    });
    try {
      final position = await locateDeliveryDevice(askPermission: askPermission);
      if (!visible || version != captureVersion || !maySend) return;
      await trackingRepository.record(
        delivery.id,
        LatLng(position.latitude, position.longitude),
        position.accuracy,
        position.timestamp,
      );
      if (mounted) await refresh();
    } on LocationUnavailable catch (e) {
      if (mounted && version == captureVersion) {
        stopSharing();
        setState(() => gpsError = e.message);
      }
    } catch (exception) {
      if (mounted && version == captureVersion) {
        stopSharing();
        setState(() => gpsError = messageFor(exception));
      }
    } finally {
      requestingFromButton = false;
      if (mounted) setState(() => sending = false);
    }
  }

  void enableSharing() {
    if (!visible || !maySend || sending || shareTimer != null) return;
    setState(
      () => shareTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (!visible || !maySend) {
          stopSharing();
        } else {
          unawaited(capture(askPermission: false));
        }
      }),
    );
    unawaited(capture(askPermission: true));
  }

  Future<void> editPlan(DeliveryTracking info) async {
    stopSharing();
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => TrackingPlanDialog(trackingRepository, delivery, info),
    );
    if (mounted && changed == true) {
      notifyUser(context, 'Plano atualizado.');
      await refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = tracking;
    final now = DateTime.now();
    final eta = info?.eta;
    final remaining = !demo && delivery.status == 'em_rota'
        ? info?.remainingMeters(now)
        : null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rastreamento geográfico'),
        actions: [
          IconButton(
            tooltip: 'Atualizar rastreamento',
            onPressed: refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : !available
          ? const EmptyNotice(
              Icons.lock_outline,
              'Esta entrega não está disponível.',
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: ListView(
                  padding: const EdgeInsets.all(18),
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        transportIcon(delivery.mode),
                        color: forest,
                      ),
                      title: Text(delivery.mode.label),
                      subtitle: Text('Código ${delivery.trackingCode}'),
                      trailing: StatusBadge(delivery.status),
                    ),
                    Text(
                      'Origem: ${delivery.origin ?? 'Endereço não informado'}',
                    ),
                    Text('Destino: ${delivery.destination}'),
                    Text('Prazo: ${stamp(context, delivery.dueAt)}'),
                    if (demo)
                      const Text(
                        'Modalidade demonstrativa. O GPS do dispositivo fica indisponível.',
                      ),
                    if (readError case final error?) ...[
                      const SizedBox(height: 8),
                      Text(error),
                    ],
                    if (info != null) ...[
                      const SizedBox(height: 12),
                      DeliveryMap(info, delivery.mode),
                      if (info.capturedAt case final time?)
                        Text(
                          'Localização capturada em ${stamp(context, time.toLocal())} · precisão de ${info.accuracy?.round() ?? 0} m',
                        )
                      else
                        const Text(
                          'Nenhuma localização do responsável foi registrada.',
                        ),
                      if (info.origin case final point?)
                        Text(
                          'Coordenadas de origem: ${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}',
                        ),
                      if (info.destination case final point?)
                        Text(
                          'Coordenadas de destino: ${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}',
                        ),
                      if (info.route.isNotEmpty)
                        const Text(
                          'Traçado planejado informado pela operação.',
                        ),
                      if (remaining != null)
                        Text(
                          'Distância restante estimada pela rota: ${(remaining / 1000).toStringAsFixed(1)} km',
                        ),
                      if (!demo &&
                          delivery.active &&
                          eta != null &&
                          eta.isAfter(now))
                        Text(
                          'Previsão informada pela operação: ${stamp(context, eta.toLocal())}',
                        ),
                      if (mayEdit)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            onPressed: sending ? null : () => editPlan(info),
                            icon: const Icon(Icons.edit_location_alt_outlined),
                            label: const Text('Editar plano de rastreamento'),
                          ),
                        ),
                    ],
                    if (maySend) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'A localização fica visível para a equipe e para o cliente vinculado. O envio automático funciona somente nesta tela, em primeiro plano.',
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: sending || shareTimer != null
                                ? null
                                : () => capture(askPermission: true),
                            icon: const Icon(Icons.my_location),
                            label: Text(
                              sending
                                  ? 'Enviando…'
                                  : 'Enviar minha localização',
                            ),
                          ),
                          OutlinedButton(
                            onPressed: shareTimer != null
                                ? stopSharing
                                : sending
                                ? null
                                : enableSharing,
                            child: Text(
                              shareTimer == null
                                  ? 'Compartilhar nesta tela'
                                  : 'Pausar compartilhamento',
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (gpsError case final error?) Text(error),
                  ],
                ),
              ),
            ),
    );
  }
}
