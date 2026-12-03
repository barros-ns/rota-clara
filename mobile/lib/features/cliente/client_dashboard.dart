import 'package:flutter/material.dart';
import '../../core/ui.dart';
import '../../models/delivery.dart';
import '../entregas/delivery_summary_card.dart';

class ClientDashboard extends StatelessWidget {
  const ClientDashboard({
    required this.metrics,
    required this.recent,
    required this.newRequest,
    required this.tracking,
    required this.open,
    this.loading = false,
    super.key,
  });

  final Map<String, dynamic>? metrics;
  final List<Delivery> recent;
  final VoidCallback newRequest, tracking;
  final ValueChanged<Delivery> open;
  final bool loading;

  static const overview = [
    (key: 'requested', label: 'Solicitadas', icon: Icons.assignment_outlined),
    (key: 'pending', label: 'Aguardando aprovação', icon: Icons.hourglass_top),
    (
      key: 'preparing',
      label: 'Em preparação',
      icon: Icons.inventory_2_outlined,
    ),
    (
      key: 'in_transit',
      label: 'Em transporte',
      icon: Icons.local_shipping_outlined,
    ),
    (key: 'completed', label: 'Concluídas', icon: Icons.task_alt),
  ];

  static const performance = [
    (key: 'late', label: 'Em atraso', icon: Icons.schedule),
    (
      key: 'on_time',
      label: 'Dentro do prazo',
      icon: Icons.event_available_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final data = metrics;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: const Color(0xffe4f0e8),
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Minhas entregas', style: textTheme.headlineMedium),
                const SizedBox(height: 6),
                const Text(
                  'Solicite transporte e acompanhe o andamento das suas entregas.',
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: newRequest,
                      icon: const Icon(Icons.add),
                      label: const Text('Solicitar transporte'),
                    ),
                    OutlinedButton.icon(
                      onPressed: tracking,
                      icon: const Icon(Icons.route),
                      label: const Text('Acompanhar entregas'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text('Visão geral das entregas', style: textTheme.titleLarge),
        const SizedBox(height: 10),
        if (data != null) ...[
          _MetricGroup(overview, data),
          const SizedBox(height: 20),
          Text('Atenção e desempenho', style: textTheme.titleLarge),
          const SizedBox(height: 10),
          _MetricGroup(performance, data),
        ] else if (!loading)
          const Text(
            'Indicadores indisponíveis. Atualize para tentar novamente.',
          ),
        const SizedBox(height: 24),
        Text('Entregas recentes', style: textTheme.titleLarge),
        const SizedBox(height: 10),
        if (recent.isEmpty && !loading)
          const EmptyNotice(
            Icons.inventory_2_outlined,
            'Nenhuma entrega recente.',
          )
        else
          for (final delivery in recent)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DeliverySummaryCard(
                delivery,
                onOpen: () => open(delivery),
              ),
            ),
      ],
    );
  }
}

typedef _Metric = ({String key, String label, IconData icon});

class _MetricGroup extends StatelessWidget {
  const _MetricGroup(this.items, this.data);

  final List<_Metric> items;
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context);
    final textRatio = (scale.scale(14) / 14).clamp(1.0, double.infinity);
    final textTheme = Theme.of(context).textTheme;
    final inheritedStyle = DefaultTextStyle.of(context).style;
    final boldText = MediaQuery.boldTextOf(context);
    final baseLabelStyle = inheritedStyle.merge(textTheme.bodyMedium);
    final labelStyle = boldText
        ? baseLabelStyle.copyWith(fontWeight: FontWeight.bold)
        : baseLabelStyle;
    final readings = [
      for (final metric in items)
        (
          text: switch (data[metric.key]) {
            null => 'Sem dados',
            final number when metric.key == 'on_time' => '$number%',
            final number => '$number',
          },
          style: inheritedStyle
              .merge(
                data[metric.key] == null
                    ? textTheme.titleMedium
                    : textTheme.headlineSmall,
              )
              .copyWith(fontWeight: FontWeight.w800),
        ),
    ];
    const gap = 12.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final capacity = ((width + gap) / (148 * textRatio + gap)).floor();
        final columns = switch (capacity) {
          >= 5 when items.length == 5 => 5,
          >= 3 when items.length == 5 => 3,
          >= 2 => 2,
          _ => 1,
        };
        final tileWidth = (width - gap * (columns - 1)) / columns;
        final painter = TextPainter(
          textScaler: scale,
          textDirection: Directionality.of(context),
          locale: Localizations.maybeLocaleOf(context),
          textHeightBehavior:
              DefaultTextHeightBehavior.maybeOf(context) ??
              DefaultTextStyle.of(context).textHeightBehavior,
        );
        double textHeight(String text, TextStyle style) {
          painter.text = TextSpan(text: text, style: style);
          painter.layout(
            maxWidth: (tileWidth - 2 * _MetricCard.padding).clamp(
              1.0,
              double.infinity,
            ),
          );
          return painter.height;
        }

        var contentHeight = 0.0;
        for (final (index, metric) in items.indexed) {
          final reading = readings[index];
          final height =
              textHeight(reading.text, reading.style) +
              textHeight(metric.label, labelStyle);
          if (height > contentHeight) contentHeight = height;
        }
        painter.dispose();
        final tileHeight =
            contentHeight.ceilToDouble() + _MetricCard.fixedHeight;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          alignment: WrapAlignment.center,
          children: [
            for (final (index, metric) in items.indexed)
              SizedBox(
                width:
                    columns == 2 &&
                        items.length.isOdd &&
                        index == items.length - 1
                    ? width
                    : tileWidth,
                height: tileHeight,
                child: _MetricCard(
                  metric,
                  data[metric.key],
                  readings[index].text,
                  readings[index].style,
                  labelStyle,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard(
    this.metric,
    this.value,
    this.displayValue,
    this.valueStyle,
    this.labelStyle,
  );

  static const padding = 12.0;
  static const iconSize = 21.0;
  static const iconSpacing = 6.0;
  static const fixedHeight = 2 * padding + iconSize + iconSpacing;

  final _Metric metric;
  final Object? value;
  final String displayValue;
  final TextStyle valueStyle, labelStyle;

  @override
  Widget build(BuildContext context) {
    final quantity = value;
    final hasDelay = metric.key == 'late' && quantity is num && quantity > 0;
    return Card(
      key: ValueKey(metric.key),
      margin: EdgeInsets.zero,
      color: hasDelay ? const Color(0xfffff1e9) : null,
      child: Padding(
        padding: const EdgeInsets.all(padding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              metric.icon,
              size: iconSize,
              color: hasDelay ? const Color(0xff99351d) : forest,
            ),
            const SizedBox(height: iconSpacing),
            Text(displayValue, style: valueStyle),
            Text(metric.label, style: labelStyle),
          ],
        ),
      ),
    );
  }
}
