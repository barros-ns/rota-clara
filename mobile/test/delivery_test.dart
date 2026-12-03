import 'package:flutter_test/flutter_test.dart';
import 'package:rota_clara/models/delivery.dart';

Delivery delivery(String status, DateTime dueAt) => Delivery({
  'id': 'test',
  'driver_id': 'motorista-de-teste',
  'destination': 'Terminal de Santos',
  'vehicle': 'TESTE-01',
  'status': status,
  'due_at': dueAt.toIso8601String(),
  'updated_at': dueAt.toIso8601String(),
});

void main() {
  test('somente entregas ativas com prazo vencido ficam atrasadas', () {
    final now = DateTime.now();
    final past = now.subtract(const Duration(hours: 1));
    final future = now.add(const Duration(hours: 1));
    expect(delivery('em_rota', past).late, isTrue);
    expect(delivery('pendente', future).late, isFalse);
    expect(delivery('entregue', past).late, isFalse);
    expect(delivery('cancelado', past).late, isFalse);
  });
}
