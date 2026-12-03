import 'package:flutter/material.dart';
import '../../core/ui.dart';
import '../../data/repositories/delivery_repository.dart';
import '../../models/delivery.dart';

class ReassignmentDialog extends StatefulWidget {
  const ReassignmentDialog(this.delivery, this.repository, {super.key});

  final Delivery delivery;
  final DeliveryRepository repository;

  @override
  State<ReassignmentDialog> createState() => _ReassignmentDialogState();
}

class _ReassignmentDialogState extends State<ReassignmentDialog> {
  final form = GlobalKey<FormState>();
  final reason = TextEditingController();
  late final drivers = widget.repository.reassignmentDrivers();
  String? selectedDriver;
  String? error;
  bool saving = false;

  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final driver = selectedDriver;
    if (driver == null || saving || !form.currentState!.validate()) return;

    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.repository.reassign(
        widget.delivery,
        driver,
        reason.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (exception) {
      if (mounted) {
        setState(() {
          error = messageFor(exception);
          saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      scrollable: true,
      title: const Text('Reatribuir responsável'),
      content: SizedBox(
        width: 420,
        child: FutureBuilder(
          future: drivers,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) return Text(messageFor(snapshot.error!));

            final options = snapshot.requireData
                .where((driver) => driver.id != widget.delivery.driverId)
                .toList();
            if (options.isEmpty) {
              return const Text('Nenhum outro responsável disponível.');
            }
            return Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(
                      labelText: 'Novo responsável',
                    ),
                    isExpanded: true,
                    items: [
                      for (final driver in options)
                        DropdownMenuItem(
                          value: driver.id,
                          child: Text(driver.name),
                        ),
                    ],
                    onChanged: saving
                        ? null
                        : (id) => setState(() => selectedDriver = id),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: reason,
                    enabled: !saving,
                    maxLength: 500,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Motivo da troca',
                    ),
                    validator: (value) => (value ?? '').trim().length < 5
                        ? 'Informe pelo menos 5 caracteres.'
                        : null,
                  ),
                  if (error case final message?) Text(message),
                ],
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Voltar'),
        ),
        FilledButton(
          onPressed: saving || selectedDriver == null ? null : save,
          child: Text(saving ? 'Salvando…' : 'Confirmar troca'),
        ),
      ],
    ),
  );
}
