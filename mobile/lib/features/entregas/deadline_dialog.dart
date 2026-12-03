import 'package:flutter/material.dart';
import '../../core/transport_ui.dart';
import '../../core/ui.dart';
import '../../data/repositories/delivery_repository.dart';
import '../../models/delivery.dart';

class DeadlineDialog extends StatefulWidget {
  const DeadlineDialog(this.repository, this.delivery, {super.key});
  final DeliveryRepository repository;
  final Delivery delivery;

  @override
  State<DeadlineDialog> createState() => _DeadlineState();
}

class _DeadlineState extends State<DeadlineDialog> {
  final form = GlobalKey<FormState>();
  final reason = TextEditingController();
  DateTime? deadline;
  String? error;
  bool saving = false;

  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final selected = deadline;
    if (selected == null || saving || !form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.repository.changeDeadline(
        widget.delivery,
        selected,
        reason.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = messageFor(e);
          saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      title: const Text('Alterar prazo'),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton.icon(
                onPressed: saving
                    ? null
                    : () async {
                        final selected = await selectFutureDate(
                          context,
                          initial: widget.delivery.dueAt,
                        );
                        if (mounted && selected != null) {
                          setState(() => deadline = selected);
                        }
                      },
                icon: const Icon(Icons.calendar_today),
                label: Text(
                  deadline == null
                      ? 'Selecionar novo prazo'
                      : stamp(context, deadline!),
                ),
              ),
              TextFormField(
                controller: reason,
                enabled: !saving,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Motivo da alteração',
                ),
                validator: (value) => (value ?? '').trim().length < 5
                    ? 'Informe pelo menos 5 caracteres.'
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
          onPressed: saving || deadline == null ? null : save,
          child: Text(saving ? 'Salvando…' : 'Confirmar'),
        ),
      ],
    ),
  );
}
