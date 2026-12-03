import 'package:flutter/material.dart';
import '../../core/ui.dart';
import '../../core/transport_ui.dart';
import '../../models/delivery.dart';
import '../entregas/delivery_list.dart';

class Dashboard extends StatelessWidget {
  const Dashboard(this.items, this.open, this.filter, {super.key});
  final List<Delivery> items;
  final ValueChanged<Delivery> open;
  final ValueChanged<String> filter;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        padding: const EdgeInsets.all(25),
        decoration: BoxDecoration(
          color: forest,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.route, color: accent, size: 33),
            SizedBox(height: 12),
            Text(
              'Painel de entregas',
              style: TextStyle(
                fontSize: 30,
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: 5),
            Text(
              'Consulte prazos, acompanhe veículos em rota e veja o que exige atenção.',
              style: TextStyle(color: Color(0xffd9e9e1), fontSize: 15),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 620 ? 4 : 2;
          final cards = [
            (
              'pendente',
              Icons.inventory_2_outlined,
              items.where((d) => d.status == 'pendente').length,
            ),
            (
              'em_rota',
              Icons.local_shipping_outlined,
              items.where((d) => d.status == 'em_rota').length,
            ),
            ('atrasado', Icons.schedule, items.where((d) => d.late).length),
            (
              'entregue',
              Icons.task_alt,
              items.where((d) => d.status == 'entregue').length,
            ),
          ];
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final (status, icon, total) in cards)
                SizedBox(
                  width: (constraints.maxWidth - 10 * (columns - 1)) / columns,
                  child: Card(
                    margin: EdgeInsets.zero,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => filter(status),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              icon,
                              color: status == 'atrasado'
                                  ? const Color(0xff99351d)
                                  : forest,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '$total',
                              style: const TextStyle(
                                fontSize: 27,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              status == 'pendente'
                                  ? 'Pendentes'
                                  : status == 'em_rota'
                                  ? 'Em rota'
                                  : status == 'atrasado'
                                  ? 'Atrasadas'
                                  : 'Entregues',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      const SizedBox(height: 22),
      Text(
        'Desempenho por modalidade',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      for (final mode in TransportMode.values)
        Card(
          child: ListTile(
            leading: Icon(transportIcon(mode)),
            title: Text(mode.label),
            subtitle: Text(
              '${items.where((d) => d.mode == mode).length} entregas · '
              '${items.where((d) => d.mode == mode && d.late).length} em atraso · '
              '${items.where((d) => d.mode == mode && d.completedLate).length} concluídas fora do prazo',
            ),
          ),
        ),
      const SizedBox(height: 22),
      Text('Entregas em atraso', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      if (!items.any((d) => d.late))
        const EmptyNotice(
          Icons.task_alt,
          'Nenhuma entrega ativa está atrasada.',
        )
      else
        DeliveryList(items.where((d) => d.late).take(5).toList(), open),
    ],
  );
}
