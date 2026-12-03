import 'package:flutter/material.dart';
import '../../core/ui.dart';
import '../../core/transport_ui.dart';
import '../../data/repositories/request_repository.dart';
import '../../models/delivery.dart';
import '../../models/transport_request.dart';

const requestFields = {
  'title': ('Título', 3, 120),
  'cargo': ('Descrição da carga', 5, 500),
  'origin': ('Endereço de origem', 3, 180),
  'destination': ('Endereço de destino', 3, 180),
  'recipient': ('Destinatário e contato', 2, 180),
  'weight_kg': ('Peso em kg (opcional)', 0, 15),
  'dimensions': ('Dimensões (opcional)', 0, 100),
  'observations': ('Observações (opcional)', 0, 500),
};

class RequestForm extends StatefulWidget {
  const RequestForm(this.repository, {this.existing, super.key});
  final RequestRepository repository;
  final TransportRequest? existing;

  @override
  State<RequestForm> createState() => _RequestFormState();
}

class _RequestFormState extends State<RequestForm> {
  final form = GlobalKey<FormState>();
  late final controllers = {
    for (final key in requestFields.keys)
      key: TextEditingController(text: widget.existing?.data[key]?.toString()),
  };
  late TransportMode mode = widget.existing?.mode ?? TransportMode.rodoviario;
  late DateTime? deadline = widget.existing?.desiredAt;
  late String priority =
      widget.existing?.data['priority'] as String? ?? 'normal';
  bool busy = false;
  String? error;

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  double? weight(String value) => double.tryParse(value.replaceAll(',', '.'));

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    final due = deadline;
    if (due == null || !due.isAfter(DateTime.now())) {
      setState(() => error = 'Selecione um prazo futuro.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    final fields = {
      for (final entry in controllers.entries)
        entry.key: entry.key == 'weight_kg'
            ? weight(entry.value.text.trim())
            : entry.value.text.trim(),
      'mode': mode.wireValue,
      'priority': priority,
      'desired_at': due.toUtc().toIso8601String(),
    };
    try {
      await widget.repository.save(fields, widget.existing);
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
        widget.existing == null ? 'Solicitar transporte' : 'Editar solicitação',
      ),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TransportPicker(
                mode,
                busy ? null : (value) => setState(() => mode = value!),
              ),
              const SizedBox(height: 12),
              for (final entry in requestFields.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextFormField(
                    controller: controllers[entry.key],
                    enabled: !busy,
                    maxLength: entry.value.$3,
                    keyboardType: entry.key == 'weight_kg'
                        ? const TextInputType.numberWithOptions(decimal: true)
                        : TextInputType.text,
                    decoration: InputDecoration(labelText: entry.value.$1),
                    validator: (raw) {
                      final value = (raw ?? '').trim();
                      if (value.length < entry.value.$2) {
                        return 'Preencha este campo.';
                      }
                      if (entry.key == 'weight_kg' && value.isNotEmpty) {
                        final parsed = weight(value);
                        if (parsed == null ||
                            !parsed.isFinite ||
                            parsed < 0.001 ||
                            parsed >= 1000000000) {
                          return 'Informe um peso válido a partir de 0,001 kg.';
                        }
                      }
                      return null;
                    },
                  ),
                ),
              DropdownButtonFormField<String>(
                initialValue: priority,
                decoration: const InputDecoration(labelText: 'Prioridade'),
                items: const [
                  DropdownMenuItem(value: 'normal', child: Text('Normal')),
                  DropdownMenuItem(value: 'alta', child: Text('Alta')),
                ],
                onChanged: busy
                    ? null
                    : (value) => setState(() => priority = value!),
              ),
              OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () async {
                        final value = await selectFutureDate(
                          context,
                          initial: deadline,
                        );
                        if (mounted && value != null) {
                          setState(() => deadline = value);
                        }
                      },
                icon: const Icon(Icons.calendar_today),
                label: Text(
                  deadline == null
                      ? 'Selecionar prazo desejado'
                      : stamp(context, deadline!),
                ),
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
          child: Text(busy ? 'Salvando…' : 'Salvar solicitação'),
        ),
      ],
    ),
  );
}
