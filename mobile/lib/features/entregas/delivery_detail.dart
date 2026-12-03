import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/ui.dart';
import '../../core/transport_ui.dart';
import '../../data/repositories/delivery_repository.dart';
import '../../data/repositories/client_repository.dart';
import '../cliente/receipt_panel.dart';
import '../cliente/support_page.dart';
import 'deadline_dialog.dart';
import '../../models/delivery.dart';
import '../historico/history_view.dart';
import '../historico/progress_timeline.dart';
import '../rastreamento/tracking_page.dart';
import 'reassignment_dialog.dart';

class DeliveryDetail extends StatefulWidget {
  const DeliveryDetail(this.initial, this.repository, this.role, {super.key});
  final Delivery initial;
  final DeliveryRepository repository;
  final String role;
  @override
  State<DeliveryDetail> createState() => _DeliveryDetailState();
}

class _DeliveryDetailState extends State<DeliveryDetail> {
  late Delivery delivery;
  late Future<List<DeliveryEvent>> events;
  late Timer timer;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    delivery = widget.initial;
    events = widget.repository.history(
      delivery.id,
      clientView: widget.role == 'cliente',
    );
    timer = Timer.periodic(const Duration(seconds: 15), (_) => setState(() {}));
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  Future<void> reload() async {
    final fresh = await widget.repository.find(delivery.id);
    if (!mounted) return;
    if (fresh == null) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      delivery = fresh;
      events = widget.repository.history(
        delivery.id,
        clientView: widget.role == 'cliente',
      );
    });
  }

  Future<void> act({String? status, String? note}) async {
    setState(() => busy = true);
    try {
      await widget.repository.record(delivery.id, status: status, note: note);
      if (mounted) {
        notifyUser(
          context,
          status == null ? 'Ocorrência registrada.' : 'Situação atualizada.',
        );
      }
      await reload();
    } catch (error) {
      if (mounted) notifyUser(context, messageFor(error));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> resolveOccurrence(int eventId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Resolver ocorrência?'),
        content: const Text(
          'A ocorrência e a data da resolução ficam no histórico.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Resolver'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || busy) return;
    setState(() => busy = true);
    try {
      await widget.repository.resolveOccurrence(eventId);
      if (mounted) notifyUser(context, 'Ocorrência resolvida.');
      await reload();
    } catch (error) {
      if (mounted) notifyUser(context, messageFor(error));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> advance(String status) async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _OccurrenceDialog(status: status),
    );
    if (mounted && note != null) await act(status: status, note: note);
  }

  Future<void> occurrence() async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => const _OccurrenceDialog(),
    );
    if (mounted && note != null) await act(note: note);
  }

  Future<void> reassign() async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ReassignmentDialog(delivery, widget.repository),
    );
    if (!mounted || changed != true) return;
    notifyUser(context, 'Responsável reatribuído.');
    try {
      await reload();
    } catch (error) {
      if (mounted) notifyUser(context, messageFor(error));
    }
  }

  Future<void> changeDeadline() async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DeadlineDialog(widget.repository, delivery),
    );
    if (!mounted || saved != true) return;
    notifyUser(context, 'Prazo atualizado.');
    try {
      await reload();
    } catch (e) {
      if (mounted) notifyUser(context, messageFor(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final next = nextStatuses[delivery.status];
    final isClient = widget.role == 'cliente';
    final operation =
        widget.role == 'despachante' || widget.role == 'supervisor';
    final assignedDriver =
        widget.role == 'motorista' &&
        delivery.driverId == widget.repository.client.auth.currentUser?.id;
    final editable = delivery.active && (assignedDriver || operation);
    final customerServices =
        (isClient || operation) && delivery.clientId != null;
    final customerRepository = ClientRepository(widget.repository.client);
    final cancelled = delivery.status == 'cancelado';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalhes da entrega'),
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            onPressed: busy
                ? null
                : () async {
                    try {
                      await reload();
                    } catch (e) {
                      if (context.mounted) notifyUser(context, messageFor(e));
                    }
                  },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          StatusBadge(delivery.status),
                          if (delivery.late) const StatusBadge('atrasado'),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        delivery.destination,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(transportIcon(delivery.mode), size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${delivery.mode.label} · ${delivery.vehicle}',
                            ),
                          ),
                        ],
                      ),
                      if (delivery.origin case final origin?)
                        Text('Origem: $origin'),
                      if (delivery.operatorName case final operatorName?)
                        Text(operatorName),
                      if (delivery.completedLate)
                        const Text('Concluída fora do prazo'),
                      Text('Prazo ${stamp(context, delivery.dueAt)}'),
                      if (isClient)
                        SelectableText('Código ${delivery.trackingCode}'),
                      if (delivery.deliveredAt case final completed?)
                        Text('Conclusão ${stamp(context, completed)}'),
                      Text(
                        'Última atualização ${stamp(context, delivery.updatedAt)}',
                      ),
                      if (editable) ...[
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (next != null)
                              FilledButton.icon(
                                onPressed: busy ? null : () => advance(next),
                                icon: const Icon(Icons.arrow_forward),
                                label: Text(
                                  'Marcar como ${statusLabels[next]!.toLowerCase()}',
                                ),
                              ),
                            OutlinedButton.icon(
                              onPressed: busy ? null : occurrence,
                              icon: const Icon(Icons.report_outlined),
                              label: const Text('Registrar ocorrência'),
                            ),
                            if (operation)
                              OutlinedButton.icon(
                                onPressed: busy ? null : changeDeadline,
                                icon: const Icon(Icons.calendar_today),
                                label: const Text('Alterar prazo'),
                              ),
                            if (widget.role == 'supervisor')
                              OutlinedButton.icon(
                                onPressed: busy ? null : reassign,
                                icon: const Icon(Icons.swap_horiz),
                                label: Text(
                                  delivery.mode == TransportMode.rodoviario
                                      ? 'Reatribuir motorista'
                                      : 'Reatribuir responsável',
                                ),
                              ),
                            if (widget.role == 'supervisor' ||
                                widget.role == 'despachante')
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : () => advance('cancelado'),
                                child: const Text('Cancelar entrega'),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        TrackingPage(delivery, widget.repository, widget.role),
                  ),
                ),
                icon: const Icon(Icons.map_outlined),
                label: const Text('Ver mapa de rastreamento'),
              ),
              if (customerServices) ...[
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SupportPage(
                        customerRepository,
                        widget.role,
                        delivery: delivery,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.support_agent),
                  label: const Text('Atendimento da entrega'),
                ),
                if (delivery.status == 'entregue')
                  ReceiptPanel(
                    customerRepository,
                    delivery.id,
                    widget.role,
                    key: ValueKey(delivery.id),
                  ),
              ],
              if (busy) const LinearProgressIndicator(),
              const SizedBox(height: 22),
              Text(
                'Acompanhamento',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              FutureBuilder(
                future: events,
                builder: (context, snapshot) {
                  final history = snapshot.data ?? [];
                  final previous = history.reversed
                      .where(
                        (event) =>
                            event.status != null && event.status != 'cancelado',
                      )
                      .firstOrNull;
                  final state = cancelled ? previous?.status : delivery.status;
                  final hasPreparation =
                      delivery.requestId != null ||
                      state == 'pendente' ||
                      state == 'em_preparacao' ||
                      history.any((event) => event.status == 'em_preparacao');
                  final stages = [
                    if (delivery.requestId != null) ...[
                      'Solicitação enviada',
                      'Solicitação aprovada',
                    ],
                    for (final status in nextStatuses.keys)
                      if (status != 'em_preparacao' || hasPreparation)
                        statusLabels[status]!,
                    statusLabels['entregue']!,
                  ];
                  final currentStage = stages.indexOf(
                    statusLabels[state] ?? '',
                  );
                  return ProgressTimeline(
                    steps: stages,
                    current: cancelled ? currentStage + 1 : currentStage,
                    terminal: cancelled ? 'Entrega cancelada' : null,
                  );
                },
              ),
              const SizedBox(height: 16),
              Text(
                'Histórico da entrega',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              HistoryView(
                events,
                resolveOccurrence: operation && !busy
                    ? resolveOccurrence
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OccurrenceDialog extends StatefulWidget {
  const _OccurrenceDialog({this.status});
  final String? status;
  bool get isStatus => status != null;
  @override
  State<_OccurrenceDialog> createState() => _OccurrenceDialogState();
}

class _OccurrenceDialogState extends State<_OccurrenceDialog> {
  final form = GlobalKey<FormState>();
  final controller = TextEditingController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(switch (widget.status) {
      null => 'Registrar ocorrência',
      'cancelado' => 'Cancelar entrega?',
      final status => 'Confirmar: ${statusLabels[status]}',
    }),
    content: SizedBox(
      width: 420,
      child: Form(
        key: form,
        child: TextFormField(
          controller: controller,
          minLines: 2,
          maxLines: 5,
          maxLength: 500,
          decoration: InputDecoration(
            labelText: widget.isStatus
                ? 'Observação (opcional)'
                : 'O que aconteceu?',
          ),
          validator: (value) =>
              !widget.isStatus && (value ?? '').trim().length < 5
              ? 'Escreva ao menos 5 caracteres.'
              : null,
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Voltar'),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState!.validate()) {
            Navigator.pop(context, controller.text.trim());
          }
        },
        child: Text(widget.isStatus ? 'Confirmar' : 'Registrar'),
      ),
    ],
  );
}
