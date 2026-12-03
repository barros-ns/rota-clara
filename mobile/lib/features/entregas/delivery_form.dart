import 'package:flutter/material.dart';
import '../../core/ui.dart';
import '../../core/transport_ui.dart';
import '../../models/delivery.dart';
import '../../data/repositories/delivery_repository.dart';

class DeliveryForm extends StatefulWidget {
  const DeliveryForm(this.repository, {super.key});
  final DeliveryRepository repository;
  @override
  State<DeliveryForm> createState() => _DeliveryFormState();
}

class _DeliveryFormState extends State<DeliveryForm> {
  final form = GlobalKey<FormState>();
  final destination = TextEditingController(),
      vehicle = TextEditingController(),
      origin = TextEditingController(),
      operatorName = TextEditingController();
  TransportMode mode = TransportMode.rodoviario;
  DateTime? dueAt;
  String? error;
  bool busy = false;

  @override
  void dispose() {
    destination.dispose();
    vehicle.dispose();
    origin.dispose();
    operatorName.dispose();
    super.dispose();
  }

  Future<void> selectDeadline() async {
    final selected = await selectFutureDate(context, initial: dueAt);
    if (!mounted || selected == null) return;
    setState(() {
      dueAt = selected;
      error = null;
    });
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    final deadline = dueAt;
    if (deadline == null || !deadline.isAfter(DateTime.now())) {
      setState(() => error = 'Selecione um prazo futuro.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.repository.create(
        destination.text.trim(),
        vehicle.text.trim(),
        deadline,
        mode: mode,
        origin: origin.text.trim(),
        operatorName: mode.operatorLabel == null
            ? null
            : operatorName.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = messageFor(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Nova entrega'),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TransportPicker(
              mode,
              busy
                  ? null
                  : (value) {
                      setState(() {
                        mode = value!;
                        vehicle.clear();
                        operatorName.clear();
                      });
                    },
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: origin,
              enabled: !busy,
              maxLength: 180,
              decoration: const InputDecoration(labelText: 'Origem (opcional)'),
              validator: (value) {
                final length = value?.trim().length ?? 0;
                return length > 0 && length < 3
                    ? 'Informe pelo menos 3 caracteres.'
                    : null;
              },
            ),
            TextFormField(
              controller: destination,
              enabled: !busy,
              maxLength: 180,
              decoration: const InputDecoration(
                labelText: 'Destino ou endereço',
              ),
              validator: (text) =>
                  (text ?? '').trim().length < 3 ? 'Informe o destino.' : null,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: vehicle,
              enabled: !busy,
              maxLength: 30,
              decoration: InputDecoration(labelText: mode.identifier),
              validator: (text) => (text ?? '').trim().length < 2
                  ? 'Informe a identificação.'
                  : null,
            ),
            const SizedBox(height: 8),
            if (mode.operatorLabel case final label?)
              TextFormField(
                controller: operatorName,
                enabled: !busy,
                maxLength: 120,
                decoration: InputDecoration(labelText: '$label (opcional)'),
              ),
            OutlinedButton.icon(
              onPressed: busy ? null : selectDeadline,
              icon: const Icon(Icons.calendar_month),
              label: Text(
                dueAt == null ? 'Selecionar prazo' : stamp(context, dueAt!),
              ),
            ),
            if (error case final text?)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(text),
              ),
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
        child: Text(busy ? 'Salvando…' : 'Cadastrar'),
      ),
    ],
  );
}
