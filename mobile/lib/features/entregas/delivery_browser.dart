import 'package:flutter/material.dart';

import '../../core/ui.dart';
import '../../models/delivery.dart';
import 'delivery_summary_card.dart';

class DeliveryBrowser extends StatefulWidget {
  const DeliveryBrowser({
    required this.isClient,
    required this.deliveries,
    required this.search,
    required this.query,
    required this.status,
    required this.mode,
    required this.loading,
    required this.error,
    required this.onSearch,
    required this.onStatus,
    required this.onMode,
    required this.onClearFilters,
    required this.onOpen,
    required this.onRetry,
    super.key,
  });

  final bool isClient, loading;
  final List<Delivery> deliveries;
  final TextEditingController search;
  final String query, status;
  final TransportMode? mode;
  final String? error;
  final ValueChanged<String> onSearch, onStatus;
  final ValueChanged<TransportMode?> onMode;
  final ValueChanged<Delivery> onOpen;
  final VoidCallback onClearFilters, onRetry;

  @override
  State<DeliveryBrowser> createState() => _DeliveryBrowserState();
}

class _DeliveryBrowserState extends State<DeliveryBrowser> {
  final chips = ScrollController();
  bool expanded = false;

  @override
  void dispose() {
    chips.dispose();
    super.dispose();
  }

  String get filterLabel {
    final count =
        (widget.status == 'todas' ? 0 : 1) + (widget.mode == null ? 0 : 1);
    return count == 0 ? 'Filtros' : 'Filtros ($count)';
  }

  void clearSearch() {
    widget.search.clear();
    widget.onSearch('');
  }

  Future<void> showFilters() {
    FocusScope.of(context).unfocus();
    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Filtros complementares',
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              _ModeFilter(widget.mode, (mode) {
                widget.onMode(mode);
                Navigator.pop(sheetContext);
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget controls(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final ratio = MediaQuery.textScalerOf(context).scale(14) / 14;
          final wide = constraints.maxWidth >= 560 * ratio;
          final search = TextField(
            controller: widget.search,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              labelText: 'Buscar entregas',
              hintText: 'Endereço, identificação ou código',
              suffixIcon: widget.search.text.isEmpty
                  ? null
                  : IconButton(
                      onPressed: clearSearch,
                      tooltip: 'Limpar busca',
                      icon: const Icon(Icons.close),
                    ),
            ),
            onChanged: widget.onSearch,
          );
          final buttons = Wrap(
            alignment: WrapAlignment.start,
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                onPressed: wide
                    ? () => setState(() => expanded = !expanded)
                    : showFilters,
                icon: Icon(wide && expanded ? Icons.expand_less : Icons.tune),
                label: Text(filterLabel),
              ),
              if (widget.status != 'todas' || widget.mode != null)
                TextButton(
                  onPressed: widget.onClearFilters,
                  child: const Text('Limpar filtros'),
                ),
            ],
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide)
                Row(
                  children: [
                    Expanded(child: search),
                    const SizedBox(width: 12),
                    buttons,
                  ],
                )
              else ...[
                search,
                const SizedBox(height: 8),
                buttons,
              ],
              const SizedBox(height: 8),
              Scrollbar(
                controller: chips,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: chips,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      for (final entry in {
                        'todas': 'Todas',
                        ...statusLabels,
                      }.entries)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(entry.value),
                            selected: widget.status == entry.key,
                            onSelected: (_) => widget.onStatus(entry.key),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (wide && expanded) ...[
                const Divider(height: 24),
                Text(
                  'Filtros complementares',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 370),
                    child: _ModeFilter(widget.mode, widget.onMode),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final visible = widget.deliveries.where((delivery) {
      final matchesStatus =
          widget.status == 'todas' ||
          (widget.status == 'atrasado'
              ? delivery.late
              : delivery.status == widget.status);
      final searchable =
          '${delivery.destination} ${delivery.origin ?? ''} ${delivery.vehicle} ${delivery.trackingCode}';
      return matchesStatus &&
          (widget.mode == null || widget.mode == delivery.mode) &&
          searchable.toLowerCase().contains(widget.query);
    }).toList();
    final unavailable =
        widget.deliveries.isEmpty && (widget.loading || widget.error != null);
    final results = visible.length == 1
        ? '1 resultado'
        : '${visible.length} resultados';
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.isClient ? 'Rastreamento' : 'Entregas',
          style: textTheme.headlineMedium,
        ),
        const SizedBox(height: 4),
        Text(
          widget.isClient
              ? 'Consulte o andamento das entregas vinculadas à sua conta.'
              : 'Busque entregas e acompanhe a situação do transporte.',
        ),
        if (!unavailable) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(results, style: textTheme.titleSmall),
          ),
        ],
        const SizedBox(height: 16),
        controls(context),
        const SizedBox(height: 16),
        if (widget.loading) const LinearProgressIndicator(),
        if (widget.error case final message?)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(message),
                  TextButton(
                    onPressed: widget.onRetry,
                    child: const Text('Tentar novamente'),
                  ),
                ],
              ),
            ),
          ),
        if (!unavailable) ...[
          if (visible.isEmpty)
            EmptyNotice(
              widget.deliveries.isEmpty
                  ? Icons.inventory_2_outlined
                  : Icons.search_off,
              widget.deliveries.isEmpty
                  ? 'Nenhuma entrega disponível.'
                  : 'Nenhuma entrega corresponde à busca ou aos filtros.',
            ),
          for (final delivery in visible)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DeliverySummaryCard(
                delivery,
                showRouteDetails: true,
                onOpen: () => widget.onOpen(delivery),
              ),
            ),
        ],
      ],
    );
  }
}

class _ModeFilter extends StatelessWidget {
  const _ModeFilter(this.value, this.onChanged);
  final TransportMode? value;
  final ValueChanged<TransportMode?> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    key: ValueKey(value),
    initialValue: value?.wireValue ?? 'todas',
    isExpanded: true,
    decoration: const InputDecoration(labelText: 'Modalidade'),
    items: [
      const DropdownMenuItem(
        value: 'todas',
        child: Text('Todas as modalidades'),
      ),
      for (final mode in TransportMode.values)
        DropdownMenuItem(value: mode.wireValue, child: Text(mode.label)),
    ],
    onChanged: (selected) => onChanged(
      selected == 'todas' ? null : TransportMode.fromValue(selected),
    ),
  );
}
