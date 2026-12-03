import 'package:flutter/material.dart';
import '../../core/transport_ui.dart';
import '../../core/ui.dart';
import '../../models/delivery.dart';

class DeliverySummaryCard extends StatelessWidget {
  const DeliverySummaryCard(
    this.delivery, {
    required this.onOpen,
    this.showRouteDetails = false,
    super.key,
  });

  final Delivery delivery;
  final VoidCallback onOpen;
  final bool showRouteDetails;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: const Color(0xffe4f0e8),
                foregroundColor: forest,
                child: Icon(transportIcon(delivery.mode)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      delivery.destination,
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (delivery.origin case final origin?
                        when showRouteDetails)
                      Text('Origem: $origin', style: textTheme.bodyMedium),
                    Text(delivery.mode.label, style: textTheme.bodyMedium),
                    const SizedBox(height: 6),
                    Text(delivery.trackingCode, style: textTheme.bodySmall),
                    if (showRouteDetails)
                      Text(
                        'Identificação: ${delivery.vehicle}',
                        style: textTheme.bodySmall,
                      ),
                    Text(
                      'Prazo: ${stamp(context, delivery.dueAt)}',
                      style: textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        StatusBadge(delivery.status),
                        if (delivery.late) const StatusBadge('atrasado'),
                      ],
                    ),
                    if (showRouteDetails && delivery.completedLate)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'Concluída fora do prazo',
                          style: textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}
