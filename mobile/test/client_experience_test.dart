import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_clara/data/repositories/client_repository.dart';
import 'package:rota_clara/features/cliente/client_dashboard.dart';
import 'package:rota_clara/features/cliente/notification_page.dart';
import 'package:rota_clara/features/cliente/receipt_panel.dart';
import 'package:rota_clara/features/cliente/support_page.dart';
import 'package:rota_clara/models/delivery.dart';

class FakeClientRepository implements ClientRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  int? marked;
  String? outcome, replyText, nextStatus;
  Map<String, dynamic>? savedReview;
  @override
  Future<Map<String, dynamic>> dashboard() async => {'unread': 1};

  @override
  Future<List<Map<String, dynamic>>> notifications({int? before}) async => [
    {
      'id': 1,
      'title': 'Prazo atualizado',
      'message': 'Santos',
      'created_at': '2026-01-02T12:00:00Z',
    },
  ];

  @override
  Future<void> markRead(int id) async {
    marked = id;
  }

  @override
  Future<Map<String, dynamic>?> receipt(String deliveryId) async =>
      outcome == null
      ? null
      : {
          'outcome': outcome,
          if (outcome == 'contestado') 'ticket_id': 'ticket',
          'occurred_at': '2026-01-02T12:00:00Z',
        };

  @override
  Future<void> recordReceipt(
    String deliveryId,
    String outcome,
    String note,
  ) async {
    this.outcome = outcome;
  }

  @override
  Future<Map<String, dynamic>?> review(String deliveryId) async => savedReview;

  @override
  Future<Map<String, dynamic>> addReview(
    String deliveryId,
    int stars,
    String comment,
  ) async => savedReview = {
    'stars': stars,
    'comment': comment,
    'created_at': '2026-01-02T12:00:00Z',
  };

  @override
  Future<Map<String, dynamic>?> ticket(String id) async => {
    'id': id,
    'category': 'atraso',
    'status': nextStatus ?? 'aberto',
    'description': 'Aguardando atualização',
    'created_at': '2026-01-02T12:00:00Z',
  };

  @override
  Future<List<Map<String, dynamic>>> ticketMessages(String id) async => [
    if (replyText case final text?)
      {
        'actor_label': 'Equipe logística',
        'body': text,
        'new_status': nextStatus,
        'created_at': '2026-01-02T12:00:00Z',
      },
  ];

  @override
  Future<void> reply(
    String ticketId,
    String expectedStatus,
    String body,
    String? status,
  ) async {
    replyText = body;
    nextStatus = status ?? 'em_atendimento';
  }
}

void main() {
  testWidgets('cliente confirma, avalia uma vez e relê a avaliação', (
    tester,
  ) async {
    final repository = FakeClientRepository();
    Widget app() => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ReceiptPanel(repository, 'entrega', 'cliente'),
        ),
      ),
    );
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Avaliar serviço'), findsNothing);
    await tester.tap(find.text('Confirmar recebimento'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Confirmar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Avaliar serviço'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar avaliação'));
    await tester.pumpAndSettle();
    expect(find.text('Selecione de 1 a 5 estrelas.'), findsOneWidget);
    await tester.tap(find.byTooltip('4 estrelas'));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Comentário (opcional)'),
      'Entrega cuidadosa',
    );
    await tester.tap(find.text('Enviar avaliação'));
    await tester.pumpAndSettle();
    expect(find.text('4 de 5 estrelas'), findsOneWidget);
    expect(find.text('Entrega cuidadosa'), findsOneWidget);
    expect(find.text('Avaliar serviço'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('4 de 5 estrelas'), findsOneWidget);
  });

  testWidgets('contestação ou perfil da equipe não mostra avaliação', (
    tester,
  ) async {
    final repository = FakeClientRepository()..outcome = 'contestado';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ReceiptPanel(repository, 'entrega', 'cliente')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Avaliar serviço'), findsNothing);
    repository.outcome = 'confirmado';
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ReceiptPanel(repository, 'entrega', 'supervisor')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Avaliação do serviço'), findsNothing);
  });

  testWidgets('painel mostra percentual e atalhos do cliente', (tester) async {
    var requested = false;
    var tracking = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ClientDashboard(
              metrics: const {'requested': 4, 'pending': 2, 'on_time': 75},
              recent: const [],
              newRequest: () => requested = true,
              tracking: () => tracking = true,
              open: (_) {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('75%'), findsOneWidget);
    await tester.tap(find.text('Solicitar transporte'));
    await tester.tap(find.text('Acompanhar entregas'));
    expect(requested && tracking, isTrue);
  });

  for (final (width, scale, columns) in [
    (360.0, 1.0, 2),
    (390.0, 1.0, 2),
    (768.0, 1.0, 3),
    (1024.0, 1.0, 5),
    (1440.0, 1.0, 5),
    (1920.0, 1.0, 5),
    (360.0, 2.0, 1),
  ]) {
    testWidgets(
      'painel de $width px com escala $scale organiza os indicadores',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1000);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 924),
                    child: ClientDashboard(
                      metrics: const {
                        'requested': 4,
                        'pending': 2,
                        'preparing': 1,
                        'in_transit': 1,
                        'completed': 0,
                        'late': 2,
                        'on_time': null,
                      },
                      recent: const [],
                      newRequest: () {},
                      tracking: () {},
                      open: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        final overview = [
          for (final key in [
            'requested',
            'pending',
            'preparing',
            'in_transit',
            'completed',
          ])
            tester.getRect(find.byKey(ValueKey(key))),
        ];
        for (final card in overview) {
          expect(card.height, closeTo(overview.first.height, 0.01));
        }
        expect(
          overview.where((card) => card.top == overview.first.top),
          hasLength(columns),
        );
        if (columns == 2) {
          expect(
            overview.last.width,
            closeTo(2 * overview.first.width + 12, 0.01),
          );
        }
        final late = tester.getRect(find.byKey(const ValueKey('late')));
        final onTime = tester.getRect(find.byKey(const ValueKey('on_time')));
        expect(late.height, closeTo(onTime.height, 0.01));
        expect(late.width, closeTo(onTime.width, 0.01));
        expect(find.text('Sem dados'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('entrega recente mostra os dados e abre a entrega correta', (
    tester,
  ) async {
    final item = Delivery({
      'id': 'abc-123',
      'driver_id': 'driver',
      'destination': 'Terminal de Santos',
      'vehicle': 'T-1',
      'mode': 'ferroviario',
      'status': 'em_rota',
      'due_at': DateTime.now()
          .subtract(const Duration(hours: 1))
          .toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    });
    Delivery? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ClientDashboard(
              metrics: const {'late': 1},
              recent: [item],
              newRequest: () {},
              tracking: () {},
              open: (delivery) => opened = delivery,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Ferroviário'), findsOneWidget);
    expect(find.text('RC-ABC-123'), findsOneWidget);
    expect(find.textContaining('Prazo:'), findsOneWidget);
    expect(find.text('Em rota'), findsOneWidget);
    expect(find.text('Atrasado'), findsOneWidget);
    final destination = find.text('Terminal de Santos');
    await tester.ensureVisible(destination);
    await tester.pumpAndSettle();
    await tester.tap(destination.hitTestable());
    expect(opened, same(item));
  });

  testWidgets('notificação é marcada como lida', (tester) async {
    final repository = FakeClientRepository();
    await tester.pumpWidget(
      MaterialApp(home: NotificationPage(repository, (_) async {})),
    );
    await tester.pumpAndSettle();
    expect(find.text('Prazo atualizado'), findsOneWidget);
    await tester.tap(find.byTooltip('Marcar como lida'));
    await tester.pumpAndSettle();
    expect(repository.marked, 1);
    expect(find.byTooltip('Marcar como lida'), findsNothing);
  });

  testWidgets('contestação exige motivo e mostra chamado vinculado', (
    tester,
  ) async {
    final repository = FakeClientRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ReceiptPanel(repository, 'entrega', 'cliente')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Contestar recebimento'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(find.text('Descreva o motivo.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Não recebi a entrega.');
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(repository.outcome, 'contestado');
    expect(find.text('Ver chamado da contestação'), findsOneWidget);
  });

  testWidgets('equipe responde chamado e vê a atualização no histórico', (
    tester,
  ) async {
    final repository = FakeClientRepository();
    await tester.pumpWidget(
      MaterialApp(home: TicketDetail(repository, 'despachante', 'chamado')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Estamos verificando.');
    await tester.ensureVisible(find.text('Enviar resposta'));
    await tester.tap(find.text('Enviar resposta'));
    await tester.pumpAndSettle();
    expect(repository.nextStatus, 'em_atendimento');
    expect(find.textContaining('Estamos verificando.'), findsOneWidget);
  });
}
