import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:rota_clara/main.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _TestAuthStorage implements GotrueAsyncStorage {
  const _TestAuthStorage();

  @override
  Future<String?> getItem({required String key}) async => null;

  @override
  Future<void> setItem({required String key, required String value}) async {}

  @override
  Future<void> removeItem({required String key}) async {}
}

Future<Supabase> signInAs(
  String Function() role,
  bool Function() active, {
  List<String>? passwordRequests,
  List<Request>? countRequests,
  int? Function(String)? serviceCount,
  List<Map<String, dynamic>> Function(bool detail)? deliveryRows,
  bool Function()? deliveryFailure,
}) async {
  final expiration = DateTime.now().add(const Duration(hours: 1));
  final payload = base64Url.encode(
    utf8.encode(jsonEncode({'exp': expiration.millisecondsSinceEpoch ~/ 1000})),
  );
  var name = 'Conta de teste';
  final mock = MockClient((request) async {
    if (request.url.path == '/storage/v1/object/rota-avatars/001/avatar' &&
        request.method == 'HEAD') {
      return Response('', 404, request: request);
    }
    if (request.url.path == '/auth/v1/token' ||
        request.url.path == '/auth/v1/user') {
      final args = jsonDecode(request.body) as Map<String, dynamic>;
      passwordRequests?.add(
        '${request.method}:${args['password']}:${args['current_password']}',
      );
      if (args['password'] == 'senha-errada') {
        return Response(
          '{"code":"invalid_credentials","message":"Invalid credentials"}',
          400,
          headers: {
            'content-type': 'application/json',
            'x-supabase-api-version': '2024-01-01',
          },
          request: request,
        );
      }
    }
    final resource = request.url.pathSegments.last;
    if (resource == 'delivery_overview' && deliveryFailure?.call() == true) {
      return Response(
        '{"code":"PGRST000","message":"Indisponível no teste"}',
        503,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    }
    if (request.method == 'HEAD' &&
        const {'transport_requests', 'support_tickets'}.contains(resource)) {
      countRequests?.add(request);
      final count = serviceCount?.call(resource);
      return Response(
        '',
        count == null ? 403 : 200,
        headers: count == null ? {} : {'content-range': '*/$count'},
        request: request,
      );
    }
    final user = {
      'id': '001',
      'aud': 'authenticated',
      'email': 'test@example.invalid',
      'created_at': '2026-01-01T12:00:00Z',
    };
    final response = switch (request.url.path) {
      '/auth/v1/token' => {
        'access_token': 'e30.$payload.test',
        'token_type': 'bearer',
        'refresh_token': 'local-test',
        'expires_in': 3600,
        'user': user,
      },
      '/auth/v1/user' => user,
      '/rest/v1/rpc/update_own_profile_name' =>
        name = (jsonDecode(request.body) as Map)['p_name'] as String,
      '/rest/v1/rpc/supervisor_dashboard' => {
        'deliveries': {
          'on_time': 3,
          'late_completed': 1,
          'late_active': 0,
          'unknown_deadline': 0,
        },
        'requests': {'total': 4, 'pending': 0, 'priority_pending': 0},
        'tickets': {'pending': 0, 'resolved': 0},
        'satisfaction': {
          'count': 1,
          'average': 4,
          'distribution': [0, 0, 0, 1, 0],
        },
        'attention': [],
        'by_mode': [],
        'by_driver': [],
        'open_occurrences': 0,
      },
      '/rest/v1/profiles' => {
        'id': '001',
        'name': name,
        'role': role(),
        'is_active': active(),
      },
      '/rest/v1/rpc/admin_users' => {
        'users': [],
        'counts': {'administrador': 1},
      },
      '/rest/v1/rpc/client_dashboard' => {'unread': 0},
      '/rest/v1/delivery_overview' =>
        deliveryRows?.call(request.url.queryParameters.containsKey('id')) ??
            <Object>[],
      '/rest/v1/delivery_events' ||
      '/rest/v1/transport_requests' ||
      '/rest/v1/support_tickets' => <Object>[],
      final path => throw StateError('Chamada inesperada: $path'),
    };
    return Response(
      jsonEncode(response),
      200,
      headers: {'content-type': 'application/json'},
      request: request,
    );
  });
  final supabase = await Supabase.initialize(
    url: 'https://test.example.invalid',
    publishableKey: 'local-test-key',
    httpClient: mock,
    authOptions: const FlutterAuthClientOptions(
      autoRefreshToken: false,
      pkceAsyncStorage: _TestAuthStorage(),
      detectSessionInUri: false,
      persistSession: false,
    ),
  );
  await supabase.client.auth.signInWithPassword(
    email: 'test@example.invalid',
    password: 'test-only',
  );
  return supabase;
}

void main() {
  const app = RotaClara(ready: true);
  late Supabase supabase;
  late String currentRole;
  late bool currentActive;
  final passwordRequests = <String>[];
  final countRequests = <Request>[];
  var requestsCount = 3;
  int? ticketsCount = 0;

  List<Map<String, dynamic>> listRows = [];
  List<Map<String, dynamic>>? detailRows;
  var deliveryFailure = false;
  void resetDeliveries() {
    listRows = [];
    detailRows = null;
  }

  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    supabase = await signInAs(
      () => currentRole,
      () => currentActive,
      passwordRequests: passwordRequests,
      countRequests: countRequests,
      serviceCount: (table) =>
          table == 'transport_requests' ? requestsCount : ticketsCount,
      deliveryRows: (detail) => detail ? (detailRows ?? listRows) : listRows,
      deliveryFailure: () => deliveryFailure,
    );
  });
  tearDownAll(() async {
    await supabase.dispose().timeout(const Duration(seconds: 5));
  });
  final services = find.byWidgetPredicate(
    (widget) => widget is NavigationDestination && widget.label == 'Serviços',
  );
  final requests = find.text('Solicitações de transporte');
  final support = find.text('Central de atendimento');

  for (final (role, width, requestLabel, ticketLabel, description) in [
    (
      'cliente',
      360.0,
      'solicitações registradas',
      '0 chamados abertos',
      'suas solicitações',
    ),
    (
      'despachante',
      768.0,
      'solicitações aguardando análise',
      '0 chamados pendentes',
      'organize os transportes',
    ),
    (
      'supervisor',
      1440.0,
      'solicitações em andamento',
      '0 chamados em andamento',
      'pendências da operação',
    ),
  ]) {
    testWidgets('$role abre e volta das duas rotas de Serviços', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      requestsCount = 3;
      ticketsCount = 0;
      countRequests.clear();
      currentRole = role;
      currentActive = true;
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();

      expect(
        services,
        findsOneWidget,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((widget) => widget.data)
            .toList()
            .toString(),
      );
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      expect(
        find.text('Visão gerencial'),
        role == 'supervisor' ? findsOneWidget : findsNothing,
      );
      if (role == 'supervisor') {
        await tester.tap(find.text('Visão gerencial'));
        await tester.pumpAndSettle();
        expect(find.textContaining('25,0%'), findsOneWidget);
        expect(find.textContaining('Média 4,00 de 5'), findsOneWidget);
        await tester.tap(find.byTooltip('Atualizar indicadores'));
        await tester.pumpAndSettle();
        expect(find.textContaining('25,0%'), findsOneWidget);
        await tester.tap(find.byTooltip('Voltar'));
        await tester.pumpAndSettle();
      }
      expect(
        tester.widget<NavigationDestination>(services).icon,
        isA<Icon>().having(
          (icon) => icon.icon,
          'ícone',
          Icons.miscellaneous_services_outlined,
        ),
      );
      await tester.tap(services);
      await tester.pumpAndSettle();
      expect(find.text('Central de serviços'), findsOneWidget);
      expect(requests, findsOneWidget);
      expect(support, findsOneWidget);
      expect(find.textContaining(description), findsOneWidget);
      expect(find.text('3 $requestLabel'), findsOneWidget);
      expect(find.text(ticketLabel), findsOneWidget);

      final primary = tester.getRect(
        find.byKey(const ValueKey('request-service-card')),
      );
      final secondary = tester.getRect(
        find.byKey(const ValueKey('support-service-card')),
      );
      expect(primary.width, closeTo(secondary.width, 0.01));
      final accessRequests = find.widgetWithText(
        FilledButton,
        'Acessar solicitações',
      );
      final accessSupport = find.widgetWithText(
        FilledButton,
        'Acessar atendimento',
      );
      if (width > 700) {
        expect(primary.top, secondary.top);
        expect(primary.height, closeTo(secondary.height, 0.01));
        expect(
          tester.getBottomLeft(accessRequests).dy,
          tester.getBottomLeft(accessSupport).dy,
        );
      } else {
        expect(secondary.top, greaterThan(primary.bottom));
      }
      final requestQuery = countRequests
          .firstWhere(
            (request) => request.url.path.endsWith('/transport_requests'),
          )
          .url
          .queryParameters;
      final ticketQuery = countRequests
          .firstWhere(
            (request) => request.url.path.endsWith('/support_tickets'),
          )
          .url
          .queryParameters;
      expect(
        requestQuery,
        role == 'cliente'
            ? {'client_id': 'eq.001'}
            : {'status': 'eq.solicitada'},
      );
      expect(
        ticketQuery,
        role == 'cliente'
            ? {'client_id': 'eq.001', 'status': 'eq.aberto'}
            : {
                'status':
                    'in.("aberto","em_atendimento","aguardando_resposta")',
              },
      );

      await tester.tap(requests);
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(AppBar, 'Solicitações de transporte'),
        findsOneWidget,
      );
      expect(find.text('Nenhuma solicitação nesta lista.'), findsOneWidget);
      expect(
        find.text('Solicitar transporte'),
        role == 'cliente' ? findsOneWidget : findsNothing,
      );
      requestsCount = 4;
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      expect(requests, findsOneWidget);
      expect(support, findsOneWidget);

      expect(find.text('4 $requestLabel'), findsOneWidget);
      await tester.ensureVisible(accessSupport);
      await tester.pumpAndSettle();
      await tester.tap(accessSupport.hitTestable());
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(AppBar, 'Central de atendimento'),
        findsOneWidget,
      );
      expect(find.text('Nenhum chamado encontrado.'), findsOneWidget);
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      expect(requests, findsOneWidget);
      expect(support, findsOneWidget);
    });
  }

  testWidgets('administrador inicia no gerenciamento e navega para o perfil', (
    tester,
  ) async {
    currentRole = 'administrador';
    currentActive = true;
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    expect(find.text('Gerenciamento de usuários'), findsOneWidget);
    expect(find.text('Gerenciar usuários'), findsNothing);
    expect(find.byIcon(Icons.route), findsOneWidget);
    expect(find.byIcon(Icons.shield_outlined), findsOneWidget);
    expect(find.text('Administrador'), findsWidgets);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );
    expect(find.byType(NavigationDestination), findsNWidgets(2));
    await tester.tap(find.widgetWithText(NavigationDestination, 'Perfil'));
    await tester.pumpAndSettle();
    expect(find.text('Meu perfil'), findsOneWidget);
    expect(find.text('Gerenciamento de usuários'), findsNothing);
    await tester.tap(
      find.widgetWithText(NavigationDestination, 'Gerenciamento'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Gerenciamento de usuários'), findsOneWidget);
    await tester.tap(find.byTooltip('Atualizar acesso'));
    await tester.pumpAndSettle();
    expect(find.text('Gerenciamento de usuários'), findsOneWidget);
    currentActive = false;
    await tester.tap(find.byTooltip('Atualizar acesso'));
    await tester.pumpAndSettle();
    expect(find.text('Gerenciamento de usuários'), findsNothing);
    expect(find.text('Acesso desativado'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('falha na contagem de chamados mantém os dois acessos', (
    tester,
  ) async {
    currentRole = 'cliente';
    currentActive = true;
    requestsCount = 3;
    ticketsCount = null;
    addTearDown(() => ticketsCount = 0);
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    await tester.tap(services);
    await tester.pumpAndSettle();
    expect(find.text('3 solicitações registradas'), findsOneWidget);
    expect(find.text('0 chamados abertos'), findsNothing);
    expect(find.text('Acessar solicitações'), findsOneWidget);
    expect(find.text('Acessar atendimento'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (role, active) in [
    ('motorista', true),
    ('administrador', true),
    ('cliente', false),
  ]) {
    testWidgets('$role com acesso ativo=$active não vê Serviços', (
      tester,
    ) async {
      currentRole = role;
      currentActive = active;
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      expect(services, findsNothing);
      expect(find.byTooltip('Serviços'), findsNothing);
      expect(find.text('Visão gerencial'), findsNothing);
    });
  }

  for (final role in ['motorista', 'cliente', 'despachante', 'supervisor']) {
    testWidgets('criação de entregas no papel $role', (tester) async {
      currentRole = role;
      currentActive = true;
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Entregas'));
      await tester.pumpAndSettle();
      expect(
        find.text(role == 'cliente' ? 'Rastreamento' : 'Entregas'),
        findsWidgets,
      );
      expect(find.text('0 resultados'), findsOneWidget);
      final create = find.widgetWithText(FloatingActionButton, 'Nova entrega');
      final mayCreate = role == 'despachante' || role == 'supervisor';
      expect(create, mayCreate ? findsOneWidget : findsNothing);
      if (mayCreate) {
        await tester.tap(create);
        await tester.pumpAndSettle();
        expect(
          find.widgetWithText(AlertDialog, 'Nova entrega'),
          findsOneWidget,
        );
      }
    });
  }

  testWidgets('motorista vê apenas atribuições próprias e revalida ao abrir', (
    tester,
  ) async {
    currentRole = 'motorista';
    currentActive = true;
    addTearDown(resetDeliveries);
    Map<String, dynamic> row(String id, String driverId, String destination) =>
        {
          'id': id,
          'driver_id': driverId,
          'destination': destination,
          'vehicle': 'UX-01',
          'status': 'pendente',
          'due_at': '2027-01-02T12:00:00Z',
          'updated_at': '2026-01-01T12:00:00Z',
        };
    listRows = [
      row('a', '001', 'Entrega atribuída'),
      row('b', '002', 'Entrega alheia'),
    ];
    detailRows = [listRows.first];
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Entregas'));
    await tester.pumpAndSettle();
    expect(find.text('Entrega alheia'), findsNothing);
    final assigned = find.text('Entrega atribuída');
    await tester.ensureVisible(assigned);
    await tester.pumpAndSettle();
    await tester.tap(assigned.hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Detalhes da entrega'), findsOneWidget);
    expect(find.text('Marcar como em preparação'), findsOneWidget);
    expect(find.text('Registrar ocorrência'), findsOneWidget);
    expect(find.text('Cancelar entrega'), findsNothing);
    expect(find.text('Alterar prazo'), findsNothing);
    expect(find.text('Reatribuir motorista'), findsNothing);
    await tester.tap(find.byTooltip('Voltar'));
    await tester.pumpAndSettle();
    detailRows = [];
    await tester.ensureVisible(assigned);
    await tester.pumpAndSettle();
    await tester.tap(assigned.hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Entrega indisponível.'), findsOneWidget);
    expect(find.text('Detalhes da entrega'), findsNothing);
  });

  testWidgets('troca de cargo retira dados antigos mesmo se a lista falhar', (
    tester,
  ) async {
    currentRole = 'supervisor';
    currentActive = true;
    listRows = [
      {
        'id': 'outra',
        'driver_id': '002',
        'destination': 'Entrega de outro motorista',
        'vehicle': 'UX-02',
        'status': 'pendente',
        'due_at': '2027-01-02T12:00:00Z',
        'updated_at': '2026-01-01T12:00:00Z',
      },
    ];
    addTearDown(() {
      deliveryFailure = false;
      resetDeliveries();
    });
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Entregas'));
    await tester.pumpAndSettle();
    expect(find.text('Entrega de outro motorista'), findsOneWidget);
    expect(find.text('Nova entrega'), findsOneWidget);

    currentRole = 'motorista';
    deliveryFailure = true;
    await tester.tap(find.byTooltip('Atualizar entregas'));
    await tester.pumpAndSettle();
    expect(find.text('Tentar novamente'), findsOneWidget);
    expect(find.text('Visão gerencial'), findsNothing);
    expect(services, findsNothing);

    await tester.tap(find.widgetWithText(NavigationDestination, 'Entregas'));
    await tester.pumpAndSettle();
    expect(find.text('Entrega de outro motorista'), findsNothing);
    expect(find.text('Nova entrega'), findsNothing);
  });

  for (final (role, width) in [
    ('motorista', 360.0),
    ('cliente', 390.0),
    ('despachante', 768.0),
    ('supervisor', 1024.0),
    ('administrador', 1440.0),
  ]) {
    testWidgets('perfil de $role usa editor adequado a $width px', (
      tester,
    ) async {
      currentRole = role;
      currentActive = true;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Perfil'));
      await tester.pumpAndSettle();
      expect(find.text('Meu perfil'), findsOneWidget);
      expect(find.text('test@example.invalid'), findsOneWidget);
      expect(find.text('Data de cadastro'), findsOneWidget);
      expect(find.textContaining('Membro desde'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);

      await tester.tap(find.text('Editar perfil').hitTestable());
      await tester.pumpAndSettle();
      expect(
        find.byType(AlertDialog),
        width >= 700 ? findsOneWidget : findsNothing,
      );
      expect(
        find.widgetWithText(AppBar, 'Editar perfil'),
        width < 700 ? findsOneWidget : findsNothing,
      );
      final name = find.widgetWithText(TextFormField, 'Nome completo');
      await tester.enterText(name, 'Alteração descartada');
      await tester.ensureVisible(find.text('Cancelar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Descartar alterações?'), findsOneWidget);
      await tester.tap(find.text('Descartar').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Alteração descartada'), findsNothing);

      if (role == 'motorista') {
        await tester.tap(find.text('Editar perfil').hitTestable());
        await tester.pumpAndSettle();
        final save = find.text('Salvar alterações');
        await tester.enterText(name, ' ');
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        await tester.tap(save.hitTestable());
        await tester.pumpAndSettle();
        expect(find.text('Informe de 2 a 80 caracteres.'), findsOneWidget);
        await tester.enterText(name, '  Nicolas Teste  ');
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        await tester.tap(save.hitTestable());
        await tester.pumpAndSettle();
        expect(find.text('Perfil atualizado.'), findsOneWidget);
        expect(find.text('Nicolas Teste'), findsWidgets);
      }
    });
  }

  testWidgets('perfil inativo mantém informações e saída sem ações de edição', (
    tester,
  ) async {
    currentRole = 'cliente';
    currentActive = false;
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    expect(find.text('Conta inativa'), findsOneWidget);
    expect(find.text('Editar perfil'), findsNothing);
    expect(find.text('Alterar senha'), findsNothing);
    await tester.scrollUntilVisible(find.text('Sair da conta'), 200);
    expect(find.text('Sair da conta'), findsOneWidget);
  });

  testWidgets(
    'senha atual incorreta impede atualização, senha válida reautentica antes de atualizar',
    (tester) async {
      currentRole = 'motorista';
      currentActive = true;
      passwordRequests.clear();
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perfil'));
      await tester.pumpAndSettle();
      final change = find.text('Alterar senha');
      await tester.scrollUntilVisible(
        change.hitTestable(),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(change.hitTestable());
      await tester.pumpAndSettle();
      final old = find.widgetWithText(TextFormField, 'Senha atual');
      await tester.enterText(old, 'senha-errada');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nova senha'),
        'senha-nova',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Confirme a nova senha'),
        'senha-nova',
      );
      await tester.tap(find.text('Salvar senha'));
      await tester.pumpAndSettle();
      expect(find.text('A senha atual está incorreta.'), findsOneWidget);
      expect(passwordRequests, ['POST:senha-errada:null']);
      await tester.enterText(old, 'test-only');
      await tester.tap(find.text('Salvar senha'));
      await tester.pumpAndSettle();
      expect(find.text('Senha alterada.'), findsOneWidget);
      expect(passwordRequests, [
        'POST:senha-errada:null',
        'POST:test-only:null',
        'PUT:senha-nova:test-only',
      ]);
    },
  );
}
