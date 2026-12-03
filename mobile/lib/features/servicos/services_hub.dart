import 'package:flutter/material.dart';

import '../../core/ui.dart';
import '../../data/repositories/client_repository.dart';
import '../../data/repositories/request_repository.dart';

class ServicesHub extends StatefulWidget {
  const ServicesHub({
    required this.role,
    required this.userId,
    required this.requests,
    required this.clients,
    required this.openRequests,
    required this.openSupport,
    super.key,
  });

  final String role, userId;
  final RequestRepository requests;
  final ClientRepository clients;
  final Future<void> Function() openRequests, openSupport;

  @override
  State<ServicesHub> createState() => _ServicesHubState();
}

typedef _ServiceCopy = ({String description, String singular, String plural});

class _ServicesHubState extends State<ServicesHub> {
  late Future<int> requests;
  late Future<int> tickets;
  bool opening = false;

  bool get isClient => widget.role == 'cliente';

  Future<int> countRequests() => widget.requests.countForServices(
    clientId: isClient ? widget.userId : null,
  );

  Future<int> countTickets() => widget.clients.countForServices(
    clientId: isClient ? widget.userId : null,
  );

  @override
  void initState() {
    super.initState();
    requests = countRequests();
    tickets = countTickets();
  }

  @override
  void didUpdateWidget(covariant ServicesHub oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.role != widget.role || oldWidget.userId != widget.userId) {
      requests = countRequests();
      tickets = countTickets();
    }
  }

  Future<void> open({required bool transport}) async {
    if (opening) return;
    opening = true;
    try {
      await (transport ? widget.openRequests() : widget.openSupport());
    } finally {
      opening = false;
      if (mounted) {
        setState(() {
          if (transport) {
            requests = countRequests();
          } else {
            tickets = countTickets();
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final (requestCopy, supportCopy) = switch (widget.role) {
      'cliente' => (
        (
          description: 'Solicite um transporte e acompanhe suas solicitações.',
          singular: 'solicitação registrada',
          plural: 'solicitações registradas',
        ),
        (
          description: 'Abra chamados e acompanhe as respostas da equipe.',
          singular: 'chamado aberto',
          plural: 'chamados abertos',
        ),
      ),
      'despachante' => (
        (
          description:
              'Analise as solicitações recebidas e organize os transportes.',
          singular: 'solicitação aguardando análise',
          plural: 'solicitações aguardando análise',
        ),
        (
          description: 'Atenda chamados e resolva problemas da operação.',
          singular: 'chamado pendente',
          plural: 'chamados pendentes',
        ),
      ),
      _ => (
        (
          description:
              'Supervisione as solicitações e acompanhe pendências da operação.',
          singular: 'solicitação em andamento',
          plural: 'solicitações em andamento',
        ),
        (
          description:
              'Acompanhe os atendimentos e gerencie situações críticas.',
          singular: 'chamado em andamento',
          plural: 'chamados em andamento',
        ),
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Central de serviços',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 6),
        const Text(
          'Acesse as solicitações de transporte e os chamados de atendimento.',
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final wide = constraints.maxWidth >= 680 * scale;
            final request = _ServiceCard(
              key: const ValueKey('request-service-card'),
              title: 'Solicitações de transporte',
              icon: Icons.assignment_outlined,
              copy: requestCopy,
              count: requests,
              button: 'Acessar solicitações',
              stretch: wide,
              onOpen: () => open(transport: true),
            );
            final support = _ServiceCard(
              key: const ValueKey('support-service-card'),
              title: 'Central de atendimento',
              icon: Icons.support_agent_outlined,
              copy: supportCopy,
              count: tickets,
              button: 'Acessar atendimento',
              stretch: wide,
              onOpen: () => open(transport: false),
            );
            if (!wide) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [request, const SizedBox(height: 14), support],
              );
            }
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: request),
                  const SizedBox(width: 16),
                  Expanded(child: support),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.title,
    required this.icon,
    required this.copy,
    required this.count,
    required this.button,
    required this.stretch,
    required this.onOpen,
    super.key,
  });

  final String title, button;
  final IconData icon;
  final _ServiceCopy copy;
  final Future<int> count;
  final bool stretch;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        hoverColor: accent.withValues(alpha: 0.23),
        focusColor: accent.withValues(alpha: 0.3),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: stretch ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Icon(icon, color: forest, size: 30),
                ),
              ),
              const SizedBox(height: 16),
              Text(title, style: textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(copy.description, style: textTheme.bodyMedium),
              if (stretch) const Spacer(),
              const SizedBox(height: 16),
              FutureBuilder<int>(
                future: count,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done ||
                      !snapshot.hasData) {
                    return const SizedBox.shrink();
                  }
                  final quantity = snapshot.requireData;
                  final formatted = MaterialLocalizations.of(
                    context,
                  ).formatDecimal(quantity);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      '$formatted ${quantity == 1 ? copy.singular : copy.plural}',
                      style: textTheme.labelLarge?.copyWith(color: forest),
                    ),
                  );
                },
              ),
              FilledButton.icon(
                onPressed: onOpen,
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_forward),
                label: Text(button),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
