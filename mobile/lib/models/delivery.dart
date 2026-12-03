const statusLabels = {
  'pendente': 'Pendente de preparação',
  'em_preparacao': 'Em preparação',
  'carregado': 'Carregado',
  'em_rota': 'Em rota',
  'entregue': 'Entregue',
  'cancelado': 'Cancelado',
  'atrasado': 'Atrasado',
};

const nextStatuses = {
  'pendente': 'em_preparacao',
  'em_preparacao': 'carregado',
  'carregado': 'em_rota',
  'em_rota': 'entregue',
};

const roleLabels = {
  'motorista': 'Motorista',
  'despachante': 'Despachante',
  'supervisor': 'Supervisor',
  'cliente': 'Cliente interno',
  'administrador': 'Administrador',
};

class Delivery {
  Delivery(Map<String, dynamic> row)
    : id = row['id'] as String,
      driverId = row['driver_id'] as String,
      destination = row['destination'] as String,
      vehicle = row['vehicle'] as String,
      status = row['status'] as String,
      mode = TransportMode.fromValue(row['mode']),
      completedLate = row['completed_late'] == true,
      origin = row['origin'] as String?,
      operatorName = row['transport_operator'] as String?,
      requestId = row['request_id'] as String?,
      clientId = row['client_id'] as String?,
      deliveredAt = DateTime.tryParse(
        row['delivered_at'] as String? ?? '',
      )?.toLocal(),
      dueAt = DateTime.parse(row['due_at'] as String).toLocal(),
      updatedAt = DateTime.parse(row['updated_at'] as String).toLocal();

  final String id, driverId, destination, vehicle, status;
  final DateTime dueAt, updatedAt;
  final DateTime? deliveredAt;
  final String? origin, operatorName, requestId, clientId;
  String get trackingCode => 'RC-${id.toUpperCase()}';
  final TransportMode mode;
  final bool completedLate;
  bool get active => nextStatuses.containsKey(status);
  bool get late => active && DateTime.now().isAfter(dueAt);
}

class DeliveryEvent {
  DeliveryEvent(Map<String, dynamic> row)
    : id = row['id'] as int?,
      kind = row['kind'] as String,
      status = row['status'] as String?,
      note = row['note'] as String?,
      actorName = row['actor_name'] as String?,
      resolvedAt = DateTime.tryParse(
        row['resolved_at'] as String? ?? '',
      )?.toLocal(),
      occurredAt = DateTime.parse(row['occurred_at'] as String).toLocal();
  final int? id;
  final DateTime? resolvedAt;
  final String kind;
  final String? status, note, actorName;
  final DateTime occurredAt;
  String get title => switch (kind) {
    'criacao' => 'Entrega cadastrada',
    'ocorrencia' => 'Ocorrência registrada',
    'prazo' => 'Prazo atualizado',
    'reatribuicao' => 'Responsável reatribuído',
    'solicitacao_enviada' => 'Solicitação enviada',
    'solicitacao_aprovada' => 'Solicitação aprovada',
    _ => 'Situação alterada para ${statusLabels[status]}',
  };
}

enum TransportMode {
  rodoviario(
    'Rodoviário',
    'Placa ou identificação do veículo',
    'Transportadora',
  ),
  aereo('Aéreo', 'Identificação do voo', 'Companhia aérea'),
  maritimo(
    'Marítimo / Transatlântico',
    'Identificação da viagem',
    'Embarcação',
  ),
  ferroviario(
    'Ferroviário',
    'Identificação ferroviária',
    'Operadora ferroviária',
  ),
  pomboCorreio(
    'Pombo-correio (demonstração)',
    'Identificação demonstrativa',
    null,
  );

  const TransportMode(this.label, this.identifier, this.operatorLabel);
  final String label, identifier;
  final String? operatorLabel;
  String get wireValue => this == pomboCorreio ? 'pombo_correio' : name;

  static TransportMode fromValue(Object? value) => values.firstWhere(
    (mode) => mode.wireValue == value,
    orElse: () => rodoviario,
  );
}
