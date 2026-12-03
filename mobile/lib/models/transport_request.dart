import 'delivery.dart';

const requestLabels = {
  'solicitada': 'Aguardando aprovação',
  'aprovada': 'Aprovada',
  'rejeitada': 'Rejeitada',
  'cancelada': 'Cancelada',
};

class TransportRequest {
  TransportRequest(this.data);

  final Map<String, dynamic> data;
  String get id => data['id'] as String;
  int get revision => data['revision'] as int;
  String get title => data['title'] as String;
  String get status => data['status'] as String;
  String get destination => data['destination'] as String;
  TransportMode get mode => TransportMode.fromValue(data['mode']);
  DateTime get desiredAt =>
      DateTime.parse(data['desired_at'] as String).toLocal();
  bool get pending => status == 'solicitada';
}
