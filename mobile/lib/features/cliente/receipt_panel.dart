import 'package:flutter/material.dart';
import '../../core/ui.dart';
import '../../data/repositories/client_repository.dart';
import '../historico/progress_timeline.dart';
import 'review_panel.dart';
import 'support_page.dart';

class ReceiptPanel extends StatefulWidget {
  const ReceiptPanel(this.repository, this.deliveryId, this.role, {super.key});
  final ClientRepository repository;
  final String deliveryId, role;

  @override
  State<ReceiptPanel> createState() => _ReceiptState();
}

class _ReceiptState extends State<ReceiptPanel> {
  late Future<Map<String, dynamic>?> receipt = widget.repository.receipt(
    widget.deliveryId,
  );

  void reload() {
    final next = widget.repository.receipt(widget.deliveryId);
    setState(() {
      receipt = next;
    });
  }

  Future<void> record(String outcome) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _ReceiptDialog(widget.repository, widget.deliveryId, outcome),
    );
    if (!mounted || saved != true) return;
    reload();
    notifyUser(
      context,
      outcome == 'contestado'
          ? 'Recebimento contestado. O chamado foi aberto.'
          : 'Recebimento confirmado.',
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: receipt,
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
      final row = snapshot.data;
      final contested = row?['outcome'] == 'contestado';
      final ticketId = row?['ticket_id'] as String?;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Recebimento', style: Theme.of(context).textTheme.titleLarge),
          ProgressTimeline(
            steps: const [
              'Entrega operacional concluída',
              'Aguardando confirmação de recebimento',
            ],
            current: row == null ? 1 : 2,
            terminal: row == null
                ? null
                : contested
                ? 'Recebimento contestado'
                : 'Recebimento confirmado',
            terminalIcon: contested
                ? Icons.report_outlined
                : Icons.check_circle_outline,
          ),
          if (row != null)
            ListTile(
              dense: true,
              title: Text(
                stamp(
                  context,
                  DateTime.parse(row['occurred_at'] as String).toLocal(),
                ),
              ),
              subtitle: row['note'] == null
                  ? null
                  : Text(row['note'] as String),
            ),
          if (row?['outcome'] == 'confirmado' && widget.role == 'cliente')
            ReviewPanel(widget.repository, widget.deliveryId),
          if (ticketId != null)
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      TicketDetail(widget.repository, widget.role, ticketId),
                ),
              ),
              icon: const Icon(Icons.support_agent),
              label: const Text('Ver chamado da contestação'),
            ),
          if (row == null && widget.role == 'cliente')
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: () => record('confirmado'),
                  child: const Text('Confirmar recebimento'),
                ),
                OutlinedButton(
                  onPressed: () => record('contestado'),
                  child: const Text('Contestar recebimento'),
                ),
              ],
            ),
        ],
      );
    },
  );
}

class _ReceiptDialog extends StatefulWidget {
  const _ReceiptDialog(this.repository, this.deliveryId, this.outcome);
  final ClientRepository repository;
  final String deliveryId, outcome;

  @override
  State<_ReceiptDialog> createState() => _ReceiptDialogState();
}

class _ReceiptDialogState extends State<_ReceiptDialog> {
  final form = GlobalKey<FormState>();
  final note = TextEditingController();
  bool saving = false;
  String? error;
  bool get contested => widget.outcome == 'contestado';

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.repository.recordReceipt(
        widget.deliveryId,
        widget.outcome,
        note.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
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
      scrollable: true,
      title: Text(
        contested ? 'Contestar recebimento?' : 'Confirmar recebimento?',
      ),
      content: SizedBox(
        width: 420,
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                contested
                    ? 'A contestação abre um chamado e fica registrada junto à entrega.'
                    : 'Confirme que você recebeu a entrega.',
              ),
              TextFormField(
                controller: note,
                enabled: !saving,
                maxLength: 1000,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: contested ? 'Motivo' : 'Observação (opcional)',
                ),
                validator: (value) =>
                    contested && (value ?? '').trim().length < 5
                    ? 'Descreva o motivo.'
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
          child: Text(saving ? 'Salvando…' : 'Confirmar'),
        ),
      ],
    ),
  );
}
