import 'package:flutter/material.dart';
import '../../core/ui.dart';
import '../../data/repositories/client_repository.dart';

class ReviewPanel extends StatefulWidget {
  const ReviewPanel(this.repository, this.deliveryId, {super.key});
  final ClientRepository repository;
  final String deliveryId;

  @override
  State<ReviewPanel> createState() => _ReviewPanelState();
}

class _ReviewPanelState extends State<ReviewPanel> {
  late Future<Map<String, dynamic>?> review = widget.repository.review(
    widget.deliveryId,
  );

  void reload() {
    final next = widget.repository.review(widget.deliveryId);
    setState(() {
      review = next;
    });
  }

  Future<void> open() async {
    final saved = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReviewDialog(widget.repository, widget.deliveryId),
    );
    if (!mounted || saved == null) return;
    setState(() {
      review = Future.value(saved);
    });
    notifyUser(context, 'Avaliação registrada.');
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: review,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator();
      }
      if (snapshot.hasError) {
        return ListTile(
          title: const Text('Não foi possível carregar a avaliação.'),
          trailing: TextButton(
            onPressed: reload,
            child: const Text('Tentar novamente'),
          ),
        );
      }
      final entry = snapshot.data;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          Text(
            'Avaliação do serviço',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (entry == null)
            OutlinedButton.icon(
              onPressed: open,
              icon: const Icon(Icons.star_outline),
              label: const Text('Avaliar serviço'),
            )
          else ...[
            Text('${entry['stars']} de 5 estrelas'),
            Text(
              stamp(
                context,
                DateTime.parse(entry['created_at'] as String).toLocal(),
              ),
            ),
            if (entry['comment'] case final String comment) Text(comment),
          ],
        ],
      );
    },
  );
}

class _ReviewDialog extends StatefulWidget {
  const _ReviewDialog(this.repository, this.deliveryId);
  final ClientRepository repository;
  final String deliveryId;

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  final comment = TextEditingController();
  final form = GlobalKey<FormState>();
  int? stars;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    comment.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final entry = await widget.repository.addReview(
        widget.deliveryId,
        stars!,
        comment.text.trim(),
      );
      if (mounted) Navigator.pop(context, entry);
    } catch (e) {
      // A concurrent submission (or a lost response) may have already saved it.
      if (e is Exception) {
        try {
          final entry = await widget.repository.review(widget.deliveryId);
          if (!mounted) return;
          if (entry != null) {
            Navigator.pop(context, entry);
            return;
          }
        } catch (_) {
          // Display the original submission failure.
        }
      }
      if (mounted) {
        setState(() {
          busy = false;
          error = messageFor(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      scrollable: true,
      title: const Text('Avaliar serviço'),
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FormField<int>(
              validator: (value) =>
                  value == null ? 'Selecione de 1 a 5 estrelas.' : null,
              builder: (field) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    children: [
                      for (var count = 1; count <= 5; count++)
                        IconButton(
                          tooltip: count == 1 ? '1 estrela' : '$count estrelas',
                          isSelected: (stars ?? 0) >= count,
                          selectedIcon: const Icon(Icons.star),
                          icon: const Icon(Icons.star_outline),
                          onPressed: busy
                              ? null
                              : () {
                                  setState(() => stars = count);
                                  field.didChange(count);
                                },
                        ),
                    ],
                  ),
                  if (field.errorText case final message?)
                    Text(
                      message,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ],
              ),
            ),
            TextFormField(
              controller: comment,
              enabled: !busy,
              maxLines: 3,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Comentário (opcional)',
              ),
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (busy) const LinearProgressIndicator(),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: busy ? null : submit,
          child: const Text('Enviar avaliação'),
        ),
      ],
    ),
  );
}
