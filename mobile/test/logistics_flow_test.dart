import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_clara/features/historico/progress_timeline.dart';
import 'package:rota_clara/models/delivery.dart';

void main() {
  test(
    'preserva modalidade legada e distingue atraso ativo de conclusão tardia',
    () {
      const oldDelivery = {
        'id': '1',
        'driver_id': '2',
        'destination': 'Santos',
        'vehicle': 'ABC',
        'due_at': '2026-01-02T12:00:00Z',
        'updated_at': '2026-01-02T13:00:00Z',
      };
      final preparing = Delivery({...oldDelivery, 'status': 'em_preparacao'});
      final completed = Delivery({
        ...oldDelivery,
        'status': 'entregue',
        'mode': 'pombo_correio',
        'delivered_at': '2026-01-02T13:00:00Z',
        'completed_late': true,
      });

      expect(preparing.mode, TransportMode.rodoviario);
      expect(preparing.active, isTrue);
      expect(preparing.late, isTrue);
      expect(completed.mode, TransportMode.pomboCorreio);
      expect(completed.mode.wireValue, 'pombo_correio');
      expect(completed.late, isFalse);
      expect(completed.completedLate, isTrue);
      expect(completed.deliveredAt, isNotNull);
    },
  );

  testWidgets(
    'timeline distingue etapa concluída, atual, futura e encerramento',
    (tester) async {
      const steps = ['Solicitação enviada', 'Em preparação', 'Carregado'];
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: ProgressTimeline(steps: steps, current: 1)),
        ),
      );
      expect(find.text('Concluída'), findsOneWidget);
      expect(find.text('Atual'), findsOneWidget);
      expect(find.text('Pendente'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ProgressTimeline(
              steps: steps,
              current: 2,
              terminal: 'Entrega cancelada',
            ),
          ),
        ),
      );
      expect(find.text('Concluída'), findsNWidgets(2));
      expect(find.text('Atual'), findsNothing);
      expect(find.text('Entrega cancelada'), findsOneWidget);
    },
  );
}
