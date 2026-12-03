import 'package:flutter/material.dart';
import '../../core/ui.dart';
import '../../core/transport_ui.dart';
import '../../data/repositories/request_repository.dart';
import '../../models/transport_request.dart';

class RequestDecisionDialog extends StatefulWidget {
  const RequestDecisionDialog(
    this.repository,
    this.request,
    this.action, {
    super.key,
  });
  final RequestRepository repository;
  final TransportRequest request;
  final String action;

  @override
  State<RequestDecisionDialog> createState() => _DecisionState();
}

class _DecisionState extends State<RequestDecisionDialog> {
  final form = GlobalKey<FormState>();
  final note = TextEditingController(),
      vehicle = TextEditingController(),
      operatorName = TextEditingController();
  late final drivers = widget.repository.drivers();
  late DateTime? dueAt = widget.request.desiredAt;
  String? driverId, error;
  bool busy = false;

  bool get approving => widget.action == 'aprovada';
  bool get rejecting => widget.action == 'rejeitada';

  @override
  void dispose() {
    note.dispose();
    vehicle.dispose();
    operatorName.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    if (approving &&
        (driverId == null ||
            dueAt == null ||
            !dueAt!.isAfter(DateTime.now()))) {
      setState(
        () => error =
            'Selecione o responsável e informe um prazo operacional futuro.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.repository.decide(
        widget.request,
        widget.action,
        note: note.text.trim(),
        driverId: driverId,
        dueAt: approving ? dueAt : null,
        vehicle: approving ? vehicle.text.trim() : null,
        operatorName: approving ? operatorName.text.trim() : null,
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
      title: Text(
        approving
            ? 'Aprovar e criar entrega'
            : rejecting
            ? 'Rejeitar solicitação'
            : 'Cancelar solicitação',
      ),
      scrollable: true,
      content: SizedBox(
        width: 460,
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (approving) ...[
                FutureBuilder(
                  future: drivers,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const LinearProgressIndicator();
                    }
                    if (snapshot.hasError) {
                      return Text(messageFor(snapshot.error!));
                    }
                    final options = snapshot.requireData;
                    if (options.isEmpty) {
                      return const Text('Nenhum responsável ativo encontrado.');
                    }
                    return DropdownButtonFormField<String>(
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Responsável pelo transporte',
                      ),
                      items: [
                        for (final item in options)
                          DropdownMenuItem(
                            value: item['id'] as String,
                            child: Text(item['name'] as String),
                          ),
                      ],
                      onChanged: busy
                          ? null
                          : (id) => setState(() => driverId = id),
                    );
                  },
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: vehicle,
                  enabled: !busy,
                  maxLength: 30,
                  decoration: InputDecoration(
                    labelText: widget.request.mode.identifier,
                  ),
                  validator: (value) => (value ?? '').trim().length < 2
                      ? 'Informe a identificação.'
                      : null,
                ),
                if (widget.request.mode.operatorLabel case final label?)
                  TextFormField(
                    controller: operatorName,
                    enabled: !busy,
                    maxLength: 120,
                    decoration: InputDecoration(labelText: '$label (opcional)'),
                  ),
                OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          final value = await selectFutureDate(
                            context,
                            initial: dueAt,
                          );
                          if (mounted && value != null) {
                            setState(() => dueAt = value);
                          }
                        },
                  icon: const Icon(Icons.calendar_today),
                  label: Text(
                    'Prazo operacional ${dueAt == null ? '' : stamp(context, dueAt!)}',
                  ),
                ),
              ],
              TextFormField(
                controller: note,
                enabled: !busy,
                maxLength: 500,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: rejecting
                      ? 'Justificativa'
                      : 'Observação (opcional)',
                ),
                validator: (value) =>
                    rejecting && (value ?? '').trim().length < 5
                    ? 'Informe pelo menos 5 caracteres.'
                    : null,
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
          onPressed: busy || (approving && driverId == null) ? null : submit,
          child: Text(busy ? 'Salvando…' : 'Confirmar'),
        ),
      ],
    ),
  );
}
