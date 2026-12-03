import 'package:flutter/material.dart';
import '../../core/transport_ui.dart';
import '../../core/ui.dart';
import '../../data/repositories/delivery_repository.dart';
import '../../data/repositories/request_repository.dart';
import '../../models/transport_request.dart';
import '../entregas/delivery_detail.dart';
import '../historico/progress_timeline.dart';
import 'request_decision_dialog.dart';
import 'request_form.dart';

class RequestsPage extends StatefulWidget {
  const RequestsPage(this.deliveries, this.role, {super.key});
  final DeliveryRepository deliveries;
  final String role;

  @override
  State<RequestsPage> createState() => _RequestsPageState();
}

class _RequestsPageState extends State<RequestsPage> {
  late final repository = RequestRepository(widget.deliveries.client);
  int offset = 0;
  String? status;
  late Future<List<TransportRequest>> results = fetch();

  Future<List<TransportRequest>> fetch() =>
      repository.list(offset: offset, status: status);

  void reload([int nextOffset = 0]) => setState(() {
    offset = nextOffset;
    results = fetch();
  });

  Future<void> create() async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => RequestForm(repository),
    );
    if (!mounted || saved != true) return;
    reload();
    notifyUser(context, 'Solicitação enviada.');
  }

  Future<void> open(TransportRequest request) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            RequestDetail(repository, widget.deliveries, request, widget.role),
      ),
    );
    if (mounted && changed == true) {
      reload();
      notifyUser(context, 'Solicitação atualizada.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Solicitações de transporte'),
      actions: [
        IconButton(
          tooltip: 'Atualizar',
          onPressed: reload,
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
            if (widget.role == 'cliente')
              FilledButton.icon(
                onPressed: create,
                icon: const Icon(Icons.add),
                label: const Text('Solicitar transporte'),
              ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: 'todas',
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Situação'),
              items: [
                for (final entry in {
                  'todas': 'Todas',
                  ...requestLabels,
                }.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) {
                status = value == 'todas' ? null : value;
                reload();
              },
            ),
            const SizedBox(height: 12),
            FutureBuilder(
              future: results,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const LinearProgressIndicator();
                }
                if (snapshot.hasError) {
                  return ListTile(
                    title: Text(messageFor(snapshot.error!)),
                    trailing: TextButton(
                      onPressed: reload,
                      child: const Text('Tentar novamente'),
                    ),
                  );
                }
                final rows = snapshot.requireData;
                return Column(
                  children: [
                    if (rows.isEmpty)
                      const ListTile(
                        title: Text('Nenhuma solicitação nesta lista.'),
                      ),
                    for (final request in rows.take(25))
                      Card(
                        child: ListTile(
                          leading: Icon(transportIcon(request.mode)),
                          title: Text(request.title),
                          subtitle: Text(
                            '${request.destination}\n${request.mode.label} · ${requestLabels[request.status]}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => open(request),
                        ),
                      ),
                    if (offset > 0 || rows.length > 25)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton(
                            onPressed: offset == 0
                                ? null
                                : () => reload(offset - 25),
                            child: const Text('Anterior'),
                          ),
                          TextButton(
                            onPressed: rows.length <= 25
                                ? null
                                : () => reload(offset + 25),
                            child: const Text('Próxima'),
                          ),
                        ],
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class RequestDetail extends StatefulWidget {
  const RequestDetail(
    this.repository,
    this.deliveries,
    this.request,
    this.role, {
    super.key,
  });
  final RequestRepository repository;
  final DeliveryRepository deliveries;
  final TransportRequest request;
  final String role;

  @override
  State<RequestDetail> createState() => _RequestDetailState();
}

class _RequestDetailState extends State<RequestDetail> {
  late final history = widget.repository.history(
    widget.request.id,
    clientView: widget.role == 'cliente',
  );
  bool opening = false;

  Future<void> dialog(Widget view) async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => view,
    );
    if (mounted && changed == true) Navigator.pop(context, true);
  }

  Future<void> openDelivery() async {
    setState(() => opening = true);
    try {
      final delivery = await widget.deliveries.byRequest(widget.request.id);
      if (!mounted) return;
      if (delivery == null) {
        notifyUser(context, 'A entrega vinculada não está disponível.');
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              DeliveryDetail(delivery, widget.deliveries, widget.role),
        ),
      );
    } catch (exception) {
      if (mounted) notifyUser(context, messageFor(exception));
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final client = widget.role == 'cliente';
    return Scaffold(
      appBar: AppBar(title: const Text('Detalhes da solicitação')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                request.title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text('${request.mode.label} · ${requestLabels[request.status]}'),
              Text('Prazo desejado ${stamp(context, request.desiredAt)}'),
              for (final entry in requestFields.entries)
                if (entry.key != 'title' && request.data[entry.key] != null)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(entry.value.$1.replaceFirst(' (opcional)', '')),
                    subtitle: Text(request.data[entry.key].toString()),
                  ),
              Text(
                'Prioridade ${request.data['priority'] == 'alta' ? 'alta' : 'normal'}',
              ),
              const SizedBox(height: 12),
              if (request.pending)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (client) ...[
                      FilledButton(
                        onPressed: () => dialog(
                          RequestForm(widget.repository, existing: request),
                        ),
                        child: const Text('Editar'),
                      ),
                      OutlinedButton(
                        onPressed: () => dialog(
                          RequestDecisionDialog(
                            widget.repository,
                            request,
                            'cancelada',
                          ),
                        ),
                        child: const Text('Cancelar solicitação'),
                      ),
                    ] else ...[
                      FilledButton(
                        onPressed: () => dialog(
                          RequestDecisionDialog(
                            widget.repository,
                            request,
                            'aprovada',
                          ),
                        ),
                        child: const Text('Aprovar'),
                      ),
                      OutlinedButton(
                        onPressed: () => dialog(
                          RequestDecisionDialog(
                            widget.repository,
                            request,
                            'rejeitada',
                          ),
                        ),
                        child: const Text('Rejeitar'),
                      ),
                    ],
                  ],
                ),
              if (request.status == 'aprovada')
                FilledButton.icon(
                  onPressed: opening ? null : openDelivery,
                  icon: const Icon(Icons.route),
                  label: Text(opening ? 'Carregando…' : 'Acompanhar entrega'),
                ),
              const SizedBox(height: 10),
              ProgressTimeline(
                steps: const ['Solicitação enviada', 'Solicitação aprovada'],
                current: request.pending ? 0 : 1,
                terminal:
                    request.status == 'cancelada' ||
                        request.status == 'rejeitada'
                    ? requestLabels[request.status]
                    : null,
              ),
              const SizedBox(height: 10),
              Text('Histórico', style: Theme.of(context).textTheme.titleLarge),
              FutureBuilder(
                future: history,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  if (snapshot.hasError) {
                    return Text(messageFor(snapshot.error!));
                  }
                  return Column(
                    children: [
                      for (final event in snapshot.requireData)
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.history),
                            title: Text(switch (event['stage']) {
                              'editada' => 'Solicitação editada',
                              'solicitada' => 'Solicitação enviada',
                              _ =>
                                'Solicitação ${requestLabels[event['stage']]?.toLowerCase()}',
                            }),
                            subtitle: Text(
                              [
                                ?event['actor_name'],
                                if (event['note'] != null) event['note'],
                                stamp(
                                  context,
                                  DateTime.parse(
                                    event['occurred_at'] as String,
                                  ).toLocal(),
                                ),
                              ].join('\n'),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
