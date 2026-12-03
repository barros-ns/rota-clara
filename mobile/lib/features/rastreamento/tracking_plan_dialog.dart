import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../../core/transport_ui.dart';
import '../../core/ui.dart';
import '../../data/repositories/tracking_repository.dart';
import '../../models/delivery.dart';
import '../../models/delivery_tracking.dart';

class TrackingPlanDialog extends StatefulWidget {
  const TrackingPlanDialog(
    this.repository,
    this.delivery,
    this.tracking, {
    super.key,
  });
  final TrackingRepository repository;
  final Delivery delivery;
  final DeliveryTracking tracking;

  @override
  State<TrackingPlanDialog> createState() => _TrackingPlanState();
}

class _TrackingPlanState extends State<TrackingPlanDialog> {
  final form = GlobalKey<FormState>();
  late final origin = TextEditingController(
    text: format(widget.tracking.origin),
  );
  late final destination = TextEditingController(
    text: format(widget.tracking.destination),
  );
  late final waypoints = TextEditingController(
    text: widget.tracking.route
        .skip(1)
        .take((widget.tracking.route.length - 2).clamp(0, 200))
        .map(format)
        .join('\n'),
  );
  late bool hasRoute = widget.tracking.route.isNotEmpty;
  late DateTime? eta = widget.tracking.eta?.isAfter(DateTime.now()) == true
      ? widget.tracking.eta?.toLocal()
      : null;
  bool busy = false;
  String? error;

  String format(LatLng? point) =>
      point == null ? '' : '${point.latitude}, ${point.longitude}';

  @override
  void dispose() {
    origin.dispose();
    destination.dispose();
    waypoints.dispose();
    super.dispose();
  }

  List<String> get lines => waypoints.text
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();

  String? validatePoint(String? value, {bool requiredPoint = false}) {
    if (value == null || value.trim().isEmpty) {
      return requiredPoint ? 'Informe as coordenadas.' : null;
    }
    return parseTrackingCoordinate(value) == null
        ? 'Informe latitude e longitude válidas.'
        : null;
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.repository.savePlan(
        widget.delivery.id,
        widget.tracking.planUpdatedAt,
        origin: parseTrackingCoordinate(origin.text),
        destination: parseTrackingCoordinate(destination.text),
        via: hasRoute
            ? lines.map((line) => parseTrackingCoordinate(line)!).toList()
            : null,
        eta: eta,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (exception) {
      if (mounted) {
        setState(() {
          busy = false;
          error = messageFor(exception);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      title: const Text('Plano de rastreamento'),
      scrollable: true,
      content: SizedBox(
        width: 460,
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Use coordenadas verificadas. Separe latitude e longitude por vírgula e use ponto decimal.',
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: origin,
                enabled: !busy,
                maxLength: 60,
                decoration: const InputDecoration(
                  labelText: 'Origem · latitude, longitude',
                ),
                validator: (value) =>
                    validatePoint(value, requiredPoint: hasRoute),
              ),
              TextFormField(
                controller: destination,
                enabled: !busy,
                maxLength: 60,
                decoration: const InputDecoration(
                  labelText: 'Destino · latitude, longitude',
                ),
                validator: (value) => validatePoint(
                  value,
                  requiredPoint: hasRoute || eta != null,
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Registrar rota planejada'),
                subtitle: const Text(
                  'Só ative com um trajeto verificado para a modalidade.',
                ),
                value: hasRoute,
                onChanged: busy
                    ? null
                    : (value) => setState(() => hasRoute = value),
              ),
              if (hasRoute)
                TextFormField(
                  controller: waypoints,
                  enabled: !busy,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 12000,
                  decoration: const InputDecoration(
                    labelText: 'Pontos de passagem · um par por linha',
                    helperText:
                        'Vazio registra um único trecho planejado entre os dois pontos.',
                    helperMaxLines: 2,
                  ),
                  validator: (_) =>
                      lines.length > 200 ||
                          lines.any(
                            (line) => parseTrackingCoordinate(line) == null,
                          )
                      ? 'Revise os pares de coordenadas. Use até 200 pontos.'
                      : null,
                ),
              if (widget.delivery.mode != TransportMode.pomboCorreio)
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () async {
                              final value = await selectFutureDate(
                                context,
                                initial: eta,
                              );
                              if (mounted && value != null) {
                                setState(() => eta = value);
                              }
                            },
                      icon: const Icon(Icons.schedule),
                      label: Text(
                        eta == null
                            ? 'Adicionar previsão informada pela operação'
                            : 'Previsão ${stamp(context, eta!)}',
                      ),
                    ),
                    if (eta != null)
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => setState(() => eta = null),
                        child: const Text('Limpar previsão'),
                      ),
                  ],
                ),
              if (error case final message?) Text(message),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Voltar'),
        ),
        FilledButton(
          onPressed: busy ? null : save,
          child: Text(busy ? 'Salvando…' : 'Salvar plano'),
        ),
      ],
    ),
  );
}
