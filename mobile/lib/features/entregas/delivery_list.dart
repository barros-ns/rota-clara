import 'package:flutter/material.dart';
import '../../core/ui.dart';
import '../../core/transport_ui.dart';
import '../../models/delivery.dart';

class DeliveryList extends StatelessWidget {
  const DeliveryList(this.items, this.open, {super.key});
  final List<Delivery> items;
  final ValueChanged<Delivery> open;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const EmptyNotice(
        Icons.inventory_2_outlined,
        'Nenhuma entrega encontrada.',
      );
    }
    return Column(
      children: [
        for (final item in items)
          Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => open(item),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: item.late
                          ? const Color(0xffffe6dd)
                          : const Color(0xffe4f0e8),
                      foregroundColor: ink,
                      child: Icon(
                        item.late ? Icons.schedule : transportIcon(item.mode),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.destination,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${item.mode.label} · ${item.vehicle}  •  ${stamp(context, item.dueAt)}',
                          ),
                          const SizedBox(height: 7),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              StatusBadge(item.status),
                              if (item.late) const StatusBadge('atrasado'),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
