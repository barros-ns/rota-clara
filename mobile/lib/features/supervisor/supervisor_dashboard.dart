import 'package:flutter/material.dart';
import '../../core/ui.dart';
import '../../data/repositories/delivery_repository.dart';
import '../../models/delivery.dart';

class SupervisorDashboard extends StatefulWidget {
  const SupervisorDashboard(
    this.repository, {
    required this.openDelivery,
    required this.openRequests,
    required this.openSupport,
    super.key,
  });
  final DeliveryRepository repository;
  final Future<void> Function(String) openDelivery;
  final Future<void> Function() openRequests, openSupport;

  @override
  State<SupervisorDashboard> createState() => _SupervisorDashboardState();
}

class _SupervisorDashboardState extends State<SupervisorDashboard> {
  late Future<Map<String, dynamic>> metrics = widget.repository
      .supervisorDashboard();

  void reload() {
    final next = widget.repository.supervisorDashboard();
    setState(() {
      metrics = next;
    });
  }

  Future<void> open(Future<void> Function() action) async {
    try {
      await action();
      if (mounted) reload();
    } catch (error) {
      if (mounted) notifyUser(context, messageFor(error));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Visão gerencial'),
      actions: [
        IconButton(
          onPressed: reload,
          tooltip: 'Atualizar indicadores',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder(
      future: metrics,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: TextButton.icon(
              onPressed: reload,
              icon: const Icon(Icons.refresh),
              label: Text('${messageFor(snapshot.error!)} Tentar novamente'),
            ),
          );
        }
        final data = snapshot.requireData;
        final deliveries = data['deliveries'] as Map<String, dynamic>;
        final requests = data['requests'] as Map<String, dynamic>;
        final tickets = data['tickets'] as Map<String, dynamic>;
        final satisfaction = data['satisfaction'] as Map<String, dynamic>;
        final attention = (data['attention'] as List)
            .cast<Map<String, dynamic>>();
        final byMode = (data['by_mode'] as List).cast<Map<String, dynamic>>();
        final byDriver = (data['by_driver'] as List)
            .cast<Map<String, dynamic>>();
        final count = satisfaction['count'] as int;
        final average = satisfaction['average'] as num?;
        final distribution = (satisfaction['distribution'] as List).cast<int>();
        final mean = (tickets['mean_seconds'] as num?)?.round();
        final onTime = deliveries['on_time'] as int;
        final late = deliveries['late_completed'] as int;

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: ListTile(
                    title: const Text('Pontualidade das entregas'),
                    subtitle: Text(
                      '$onTime no prazo · $late fora do prazo\n'
                      '${deliveries['late_active']} em atraso agora · ${deliveries['unknown_deadline']} sem dados históricos\n'
                      'Taxa histórica: ${delayRate(onTime, late)}',
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    title: const Text('Solicitações de transporte'),
                    subtitle: Text(
                      '${requests['total']} recebidas · ${requests['pending']} pendentes · ${requests['priority_pending']} prioritárias\n'
                      '${oldestLabel(context, requests['oldest'])}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => open(widget.openRequests),
                  ),
                ),
                Card(
                  child: ListTile(
                    title: const Text('Chamados de atendimento'),
                    subtitle: Text(
                      '${tickets['pending']} pendentes · ${tickets['resolved']} com resolução registrada\n'
                      '${oldestLabel(context, tickets['oldest'])}\n'
                      'Tempo médio até a primeira resolução: ${mean == null ? 'sem dados' : durationLabel(mean)}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => open(widget.openSupport),
                  ),
                ),
                Card(
                  child: ListTile(
                    title: const Text('Satisfação dos clientes'),
                    subtitle: Text(
                      average == null
                          ? 'Nenhuma avaliação registrada'
                          : 'Média ${average.toStringAsFixed(2).replaceAll('.', ',')} de 5 · $count avaliações\n'
                                '${[for (var i = 0; i < 5; i++) '${i + 1}★ ${distribution[i]}'].join(' · ')}',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Entregas para atenção',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(
                  '${data['open_occurrences']} ocorrências abertas. Até oito entregas, priorizadas por atraso e prazo.',
                ),
                if (attention.isEmpty)
                  const Text('Nenhuma entrega exige atenção agora.'),
                for (final row in attention)
                  Card(
                    child: ListTile(
                      title: Text(row['destination'] as String),
                      subtitle: Text(
                        [
                          TransportMode.fromValue(row['mode']).label,
                          if (row['late'] == true) 'Prazo vencido',
                          if ((row['open_count'] as int) > 0)
                            '${row['open_count']} ocorrências abertas',
                        ].join(' · '),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () =>
                          open(() => widget.openDelivery(row['id'] as String)),
                    ),
                  ),
                const SizedBox(height: 12),
                _Performance(
                  'Por modalidade',
                  byMode,
                  (row) => TransportMode.fromValue(row['mode']).label,
                ),
                const SizedBox(height: 12),
                _Performance(
                  'Por responsável',
                  byDriver,
                  (row) => row['name'] as String,
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _Performance extends StatelessWidget {
  const _Performance(this.title, this.rows, this.label);
  final String title;
  final List<Map<String, dynamic>> rows;
  final String Function(Map<String, dynamic>) label;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleLarge),
      if (rows.isEmpty) const Text('Sem entregas para comparar.'),
      for (final row in rows)
        Card(
          child: ListTile(
            title: Text(label(row)),
            subtitle: Text(
              '${row['total']} entregas · ${row['on_time']} no prazo · ${row['late_completed']} fora do prazo\n'
              '${row['late_active']} em atraso agora · Taxa histórica: ${delayRate(row['on_time'] as int, row['late_completed'] as int)}',
            ),
          ),
        ),
    ],
  );
}

String oldestLabel(BuildContext context, Object? value) => value is String
    ? 'Pendência mais antiga: ${stamp(context, DateTime.parse(value).toLocal())}'
    : 'Nenhuma pendência';

String delayRate(int onTime, int late) {
  final total = onTime + late;
  if (total == 0) return 'sem dados';
  return '${(100 * late / total).toStringAsFixed(1).replaceAll('.', ',')}%';
}

String durationLabel(int seconds) {
  if (seconds < 60) return 'menos de 1 min';
  final duration = Duration(seconds: seconds);
  return [
    if (duration.inDays > 0) '${duration.inDays} d',
    if (duration.inHours % 24 > 0) '${duration.inHours % 24} h',
    if (duration.inMinutes % 60 > 0) '${duration.inMinutes % 60} min',
  ].join(' ');
}
