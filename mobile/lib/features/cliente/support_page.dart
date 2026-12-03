import 'package:flutter/material.dart';
import '../../core/ui.dart';
import '../../data/repositories/client_repository.dart';
import '../../models/delivery.dart';

const ticketCategories = {
  'informacoes': 'Solicitação de informações',
  'problema': 'Problema com a entrega',
  'atraso': 'Atraso',
  'danificada': 'Carga danificada',
  'nao_recebida': 'Carga não recebida',
  'alteracao': 'Solicitação de alteração',
  'outros': 'Outros',
};
const ticketStatuses = {
  'aberto': 'Aberto',
  'em_atendimento': 'Em atendimento',
  'aguardando_resposta': 'Aguardando resposta',
  'resolvido': 'Resolvido',
  'encerrado': 'Encerrado',
};

class SupportPage extends StatefulWidget {
  const SupportPage(
    this.repository,
    this.role, {
    this.delivery,
    this.openDelivery,
    super.key,
  });
  final ClientRepository repository;
  final String role;
  final Delivery? delivery;
  final Future<void> Function(String)? openDelivery;

  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> {
  String? status;
  int offset = 0;
  late Future<List<Map<String, dynamic>>> items = fetch();

  Future<List<Map<String, dynamic>>> fetch() => widget.repository.tickets(
    deliveryId: widget.delivery?.id,
    status: status,
    offset: offset,
  );

  void reload([int nextOffset = 0]) => setState(() {
    offset = nextOffset;
    items = fetch();
  });

  Future<void> open(String id) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TicketDetail(
          widget.repository,
          widget.role,
          id,
          openDelivery: widget.openDelivery,
        ),
      ),
    );
    if (mounted) reload(offset);
  }

  Future<void> create(Delivery delivery) async {
    final id = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _NewTicketDialog(widget.repository, delivery.id),
    );
    if (!mounted || id == null) return;
    notifyUser(context, 'Chamado aberto.');
    await open(id);
  }

  @override
  Widget build(BuildContext context) {
    final delivery = widget.delivery;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Central de atendimento'),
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
              if (delivery != null) Text('Entrega ${delivery.trackingCode}'),
              if (widget.role == 'cliente')
                if (delivery != null)
                  FilledButton.icon(
                    onPressed: () => create(delivery),
                    icon: const Icon(Icons.add),
                    label: const Text('Abrir chamado'),
                  )
                else
                  const Text(
                    'Para abrir um chamado, selecione uma entrega em Rastreamento.',
                  ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: 'todos',
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Situação'),
                items: [
                  for (final entry in {
                    'todos': 'Todos',
                    ...ticketStatuses,
                  }.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: (value) {
                  status = value == 'todos' ? null : value;
                  reload();
                },
              ),
              FutureBuilder(
                future: items,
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
                        const EmptyNotice(
                          Icons.support_agent,
                          'Nenhum chamado encontrado.',
                        ),
                      for (final ticket in rows.take(25))
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.support_agent),
                            title: Text(
                              ticketCategories[ticket['category']] ?? 'Chamado',
                            ),
                            subtitle: Text(
                              '${ticketStatuses[ticket['status']]} · ${ticket['description']}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => open(ticket['id'] as String),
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
}

class TicketDetail extends StatefulWidget {
  const TicketDetail(
    this.repository,
    this.role,
    this.id, {
    this.openDelivery,
    super.key,
  });
  final ClientRepository repository;
  final String role, id;
  final Future<void> Function(String)? openDelivery;

  @override
  State<TicketDetail> createState() => _TicketDetailState();
}

class _TicketDetailState extends State<TicketDetail> {
  final form = GlobalKey<FormState>();
  final message = TextEditingController();
  late Future<
    ({Map<String, dynamic>? ticket, List<Map<String, dynamic>> messages})
  >
  data = fetch();
  bool saving = false;
  String? selectedStatus;

  Future<({Map<String, dynamic>? ticket, List<Map<String, dynamic>> messages})>
  fetch() async {
    final (ticket, messages) = await (
      widget.repository.ticket(widget.id),
      widget.repository.ticketMessages(widget.id),
    ).wait;
    return (ticket: ticket, messages: messages);
  }

  void reload() => setState(() {
    selectedStatus = null;
    data = fetch();
  });

  @override
  void dispose() {
    message.dispose();
    super.dispose();
  }

  Future<void> reply(String current) async {
    if (saving || !form.currentState!.validate()) return;
    setState(() => saving = true);
    try {
      await widget.repository.reply(
        widget.id,
        current,
        message.text.trim(),
        selectedStatus,
      );
      if (!mounted) return;
      message.clear();
      reload();
      notifyUser(context, 'Resposta registrada.');
    } catch (e) {
      if (mounted) notifyUser(context, messageFor(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Detalhes do chamado'),
      actions: [
        IconButton(
          tooltip: 'Atualizar',
          onPressed: saving ? null : reload,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder(
      future: data,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return EmptyNotice(Icons.error_outline, messageFor(snapshot.error!));
        }
        final result = snapshot.requireData;
        final ticket = result.ticket;
        if (ticket == null) {
          return const EmptyNotice(
            Icons.support_agent,
            'Chamado indisponível.',
          );
        }
        final status = ticket['status'] as String;
        final isClient = widget.role == 'cliente';
        final canReply =
            status != 'encerrado' && (!isClient || status != 'resolvido');
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  ticketCategories[ticket['category']] ?? 'Chamado',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                SelectableText('Chamado ${ticket['id']}'),
                Text(
                  '${ticketStatuses[status]} · Aberto em ${stamp(context, DateTime.parse(ticket['created_at'] as String).toLocal())}',
                ),
                Text(
                  'Atendimento: ${ticket['assignee_name'] ?? 'Aguardando responsável'}',
                ),
                if (widget.openDelivery case final open?)
                  TextButton.icon(
                    onPressed: () async {
                      try {
                        await open(ticket['delivery_id'] as String);
                      } catch (e) {
                        if (context.mounted) notifyUser(context, messageFor(e));
                      }
                    },
                    icon: const Icon(Icons.route),
                    label: const Text('Ver entrega vinculada'),
                  ),
                const SizedBox(height: 10),
                Text(ticket['description'] as String),
                const SizedBox(height: 16),
                Text(
                  'Histórico de respostas',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (result.messages.isEmpty)
                  const Text('Nenhuma resposta registrada.'),
                for (final entry in result.messages)
                  Card(
                    child: ListTile(
                      title: Text(
                        '${entry['actor_label']} · ${ticketStatuses[entry['new_status']]}',
                      ),
                      subtitle: Text(
                        '${entry['body']}\n${stamp(context, DateTime.parse(entry['created_at'] as String).toLocal())}',
                      ),
                    ),
                  ),
                if (canReply)
                  Form(
                    key: form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 16),
                        if (!isClient)
                          DropdownButtonFormField<String>(
                            initialValue: status == 'resolvido'
                                ? 'encerrado'
                                : selectedStatus,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Situação após a resposta',
                            ),
                            items: [
                              if (status == 'resolvido')
                                const DropdownMenuItem(
                                  value: 'encerrado',
                                  child: Text('Encerrado'),
                                )
                              else ...[
                                const DropdownMenuItem(
                                  value: null,
                                  child: Text('Atualização padrão'),
                                ),
                                for (final option in [
                                  'em_atendimento',
                                  'aguardando_resposta',
                                  'resolvido',
                                ])
                                  DropdownMenuItem(
                                    value: option,
                                    child: Text(ticketStatuses[option]!),
                                  ),
                              ],
                            ],
                            onChanged: saving
                                ? null
                                : (value) =>
                                      setState(() => selectedStatus = value),
                          ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: message,
                          enabled: !saving,
                          maxLength: 1000,
                          minLines: 2,
                          maxLines: 4,
                          decoration: const InputDecoration(
                            labelText: 'Resposta',
                          ),
                          validator: (value) => (value ?? '').trim().length < 2
                              ? 'Informe uma resposta.'
                              : null,
                        ),
                        FilledButton(
                          onPressed: saving
                              ? null
                              : () {
                                  if (status == 'resolvido') {
                                    selectedStatus = 'encerrado';
                                  }
                                  reply(status);
                                },
                          child: Text(saving ? 'Salvando…' : 'Enviar resposta'),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _NewTicketDialog extends StatefulWidget {
  const _NewTicketDialog(this.repository, this.deliveryId);
  final ClientRepository repository;
  final String deliveryId;

  @override
  State<_NewTicketDialog> createState() => _NewTicketState();
}

class _NewTicketState extends State<_NewTicketDialog> {
  final form = GlobalKey<FormState>();
  final description = TextEditingController();
  String category = 'informacoes';
  String? error;
  bool saving = false;

  @override
  void dispose() {
    description.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final id = await widget.repository.openTicket(
        widget.deliveryId,
        category,
        description.text.trim(),
      );
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = messageFor(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      title: const Text('Abrir chamado'),
      scrollable: true,
      content: SizedBox(
        width: 460,
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: category,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Categoria'),
                items: [
                  for (final entry in ticketCategories.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: saving
                    ? null
                    : (value) => setState(() => category = value!),
              ),
              TextFormField(
                controller: description,
                enabled: !saving,
                maxLength: 1000,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Descrição'),
                validator: (value) => (value ?? '').trim().length < 5
                    ? 'Descreva o motivo do chamado.'
                    : null,
              ),
              if (error case final text?) Text(text),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Voltar'),
        ),
        FilledButton(
          onPressed: saving ? null : save,
          child: Text(saving ? 'Salvando…' : 'Abrir chamado'),
        ),
      ],
    ),
  );
}
