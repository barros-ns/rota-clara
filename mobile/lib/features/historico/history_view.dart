import 'package:flutter/material.dart';
import '../../core/ui.dart';
import '../../models/delivery.dart';

class HistoryView extends StatelessWidget {
  const HistoryView(this.events, {this.resolveOccurrence, super.key});
  final ValueChanged<int>? resolveOccurrence;
  final Future<List<DeliveryEvent>> events;
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: events,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (snapshot.hasError) {
        return EmptyNotice(Icons.error_outline, messageFor(snapshot.error!));
      }
      final items = snapshot.data ?? [];
      if (items.isEmpty) {
        return const EmptyNotice(Icons.history, 'Sem eventos registrados.');
      }
      return Column(
        children: [
          for (final event in items)
            Card(
              child: ListTile(
                leading: Icon(
                  event.kind == 'ocorrencia'
                      ? Icons.report_outlined
                      : Icons.history,
                  color: forest,
                ),
                title: Text(event.title),
                subtitle: Text(
                  [
                    ?event.actorName,
                    ?event.note,
                    stamp(context, event.occurredAt),
                    if (event.resolvedAt case final resolved?)
                      'Resolvida em ${stamp(context, resolved)}',
                  ].join('\n'),
                ),
                trailing:
                    event.kind == 'ocorrencia' &&
                        event.resolvedAt == null &&
                        event.id != null &&
                        resolveOccurrence != null
                    ? IconButton(
                        tooltip: 'Resolver ocorrência',
                        onPressed: () => resolveOccurrence!(event.id!),
                        icon: const Icon(Icons.check_circle_outline),
                      )
                    : null,
              ),
            ),
        ],
      );
    },
  );
}
