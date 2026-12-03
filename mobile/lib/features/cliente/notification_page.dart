import 'package:flutter/material.dart';
import '../../core/ui.dart';
import '../../data/repositories/client_repository.dart';

class NotificationPage extends StatefulWidget {
  const NotificationPage(this.repository, this.openRelated, {super.key});
  final ClientRepository repository;
  final Future<void> Function(Map<String, dynamic>) openRelated;

  @override
  State<NotificationPage> createState() => _NotificationState();
}

class _NotificationState extends State<NotificationPage> {
  final items = <Map<String, dynamic>>[];
  final saving = <int>{};
  bool loading = false;
  bool hasMore = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool refresh = false}) async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      if (refresh || items.isEmpty) await widget.repository.dashboard();
      final rows = await widget.repository.notifications(
        before: refresh || items.isEmpty ? null : items.last['id'] as int,
      );
      if (mounted) {
        setState(() {
          if (refresh) items.clear();
          items.addAll(rows.take(25));
          hasMore = rows.length > 25;
        });
      }
    } catch (exception) {
      if (mounted) setState(() => error = messageFor(exception));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<bool> read(Map<String, dynamic> item) async {
    if (item['read_at'] != null) return true;
    final id = item['id'] as int;
    if (saving.contains(id) || loading) return false;
    setState(() => saving.add(id));
    try {
      await widget.repository.markRead(id);
      if (mounted) {
        setState(() => item['read_at'] = DateTime.now().toIso8601String());
      }
      return true;
    } catch (exception) {
      if (mounted) notifyUser(context, messageFor(exception));
      return false;
    } finally {
      if (mounted) setState(() => saving.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Notificações'),
      actions: [
        IconButton(
          tooltip: 'Atualizar',
          onPressed: loading || saving.isNotEmpty
              ? null
              : () => load(refresh: true),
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
            if (loading) const LinearProgressIndicator(),
            if (error case final message?)
              ListTile(
                title: Text(message),
                trailing: TextButton(
                  onPressed: () => load(refresh: true),
                  child: const Text('Tentar novamente'),
                ),
              ),
            if (!loading && error == null && items.isEmpty)
              const EmptyNotice(
                Icons.notifications_none,
                'Nenhuma notificação recebida.',
              ),
            for (final item in items)
              Card(
                child: ListTile(
                  leading: Icon(
                    item['read_at'] == null
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_none,
                  ),
                  title: Text(item['title'] as String),
                  subtitle: Text(
                    '${item['message']}\n${stamp(context, DateTime.parse(item['created_at'] as String).toLocal())}',
                  ),
                  onTap: () async {
                    if (await read(item) && mounted) {
                      try {
                        await widget.openRelated(item);
                      } catch (e) {
                        if (context.mounted) notifyUser(context, messageFor(e));
                      }
                    }
                  },
                  trailing: item['read_at'] == null
                      ? IconButton(
                          tooltip: 'Marcar como lida',
                          onPressed: () => read(item),
                          icon: const Icon(Icons.done),
                        )
                      : null,
                ),
              ),
            if (!loading && hasMore && items.isNotEmpty)
              TextButton(
                onPressed: saving.isNotEmpty ? null : load,
                child: const Text('Carregar mais'),
              ),
          ],
        ),
      ),
    ),
  );
}
