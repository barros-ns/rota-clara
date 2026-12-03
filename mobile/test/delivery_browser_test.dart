import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_clara/features/entregas/delivery_browser.dart';
import 'package:rota_clara/models/delivery.dart';

Delivery fixture(
  String id,
  String destination,
  String mode,
  String status, {
  bool late = false,
}) => Delivery({
  'id': id,
  'driver_id': 'driver',
  'origin': 'Porto Centro',
  'destination': destination,
  'vehicle': 'FROTA-$id',
  'mode': mode,
  'status': status,
  'completed_late': status == 'entregue' && late,
  'due_at': DateTime.now()
      .add(Duration(hours: late ? -1 : 1))
      .toIso8601String(),
  'updated_at': DateTime.now().toIso8601String(),
});

Future<void> render(
  WidgetTester tester, {
  required double width,
  List<Delivery> deliveries = const [],
  bool loading = false,
  String? error,
  VoidCallback? retry,
  ValueChanged<Delivery>? open,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 950);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final search = TextEditingController();
  addTearDown(search.dispose);
  var query = '', status = 'todas';
  TransportMode? mode;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: StatefulBuilder(
            builder: (context, setState) => DeliveryBrowser(
              isClient: true,
              deliveries: deliveries,
              search: search,
              query: query,
              status: status,
              mode: mode,
              loading: loading,
              error: error,
              onSearch: (value) =>
                  setState(() => query = value.trim().toLowerCase()),
              onStatus: (value) => setState(() => status = value),
              onMode: (value) => setState(() => mode = value),
              onClearFilters: () => setState(() {
                status = 'todas';
                mode = null;
              }),
              onOpen: open ?? (_) {},
              onRetry: retry ?? () {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  for (final (width, wide) in [
    (360.0, false),
    (390.0, false),
    (768.0, true),
    (1440.0, true),
    (1920.0, true),
  ]) {
    testWidgets('pesquisa e filtros a $width px', (tester) async {
      final air = fixture(
        'a01',
        'Terminal Santos',
        'aereo',
        'em_rota',
        late: true,
      );
      final rail = fixture(
        'b02',
        'Estação Cubatão',
        'ferroviario',
        'entregue',
        late: true,
      );
      Delivery? opened;
      await render(
        tester,
        width: width,
        deliveries: [air, rail],
        open: (value) => opened = value,
      );

      expect(find.text('Rastreamento'), findsOneWidget);
      expect(find.text('2 resultados'), findsOneWidget);
      expect(find.text('Concluída fora do prazo'), findsOneWidget);
      final field = find.byType(TextField);
      for (final term in [
        ' porto centro ',
        'terminal santos',
        ' FROTA-a01 ',
        'rc-a01',
      ]) {
        await tester.enterText(field, term);
        await tester.pump();
        expect(
          find.text(term.contains('centro') ? '2 resultados' : '1 resultado'),
          findsOneWidget,
        );
        expect(find.text('Terminal Santos'), findsOneWidget);
      }
      await tester.enterText(field, 'inexistente');
      await tester.pump();
      expect(find.text('0 resultados'), findsOneWidget);
      expect(
        find.text('Nenhuma entrega corresponde à busca ou aos filtros.'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Limpar busca'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Filtros'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), wide ? findsNothing : findsOneWidget);
      expect(find.text('Filtros complementares'), findsOneWidget);
      await tester.tap(find.text('Todas as modalidades'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(air.mode.label).last);
      await tester.pumpAndSettle();
      expect(find.text('Filtros (1)'), findsOneWidget);
      expect(find.text('1 resultado'), findsOneWidget);
      expect(find.text('Estação Cubatão'), findsNothing);

      final horizontal = find.byWidgetPredicate(
        (widget) =>
            widget is SingleChildScrollView &&
            widget.scrollDirection == Axis.horizontal,
      );
      final late = find.widgetWithText(ChoiceChip, 'Atrasado');
      if (late.hitTestable().evaluate().isEmpty) {
        await tester.drag(horizontal, const Offset(-1600, 0));
        await tester.pumpAndSettle();
      }
      await tester.tap(late.hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Filtros (2)'), findsOneWidget);
      expect(find.text('1 resultado'), findsOneWidget);
      expect(find.text('Origem: Porto Centro'), findsOneWidget);
      expect(find.text('RC-A01'), findsOneWidget);
      expect(find.text('Identificação: FROTA-a01'), findsOneWidget);
      expect(find.textContaining('Prazo:'), findsOneWidget);
      expect(find.text('Em rota'), findsWidgets);
      final result = find.text('Terminal Santos');
      await tester.ensureVisible(result);
      await tester.pumpAndSettle();
      await tester.tap(result.hitTestable());
      expect(opened, same(air));

      final clear = find.text('Limpar filtros');
      await tester.ensureVisible(clear);
      await tester.pumpAndSettle();
      await tester.tap(clear.hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('2 resultados'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('lista realmente vazia tem mensagem própria', (tester) async {
    await render(tester, width: 390);
    expect(find.text('Nenhuma entrega disponível.'), findsOneWidget);
  });

  testWidgets('carregamento sem dados evita exibir lista vazia', (
    tester,
  ) async {
    await render(tester, width: 390, loading: true);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('0 resultados'), findsNothing);
    expect(find.text('Nenhuma entrega disponível.'), findsNothing);
  });

  testWidgets('falha de consulta apresenta nova tentativa', (tester) async {
    var retried = false;
    await render(
      tester,
      width: 390,
      error: 'Falha de rede',
      retry: () => retried = true,
    );
    expect(find.text('Falha de rede'), findsOneWidget);
    expect(find.text('Nenhuma entrega disponível.'), findsNothing);
    await tester.tap(find.text('Tentar novamente'));
    expect(retried, isTrue);
  });
}
