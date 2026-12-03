import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_clara/data/repositories/admin_repository.dart';
import 'package:rota_clara/features/admin/admin_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FakeAdminRepository implements AdminRepository {
  static final user = AdminUser({
    'id': 'user-1',
    'name': 'Maria Teste',
    'email': 'maria@example.test',
    'role': 'motorista',
    'is_active': true,
    'created_at': '2026-01-02T12:00:00Z',
  });

  String lastSearch = '';
  bool? lastFilter;
  ({String role, bool active})? updateRequest;

  @override
  SupabaseClient get client => throw UnimplementedError();

  @override
  Future<({List<AdminUser> users, Map<String, int> counts, bool hasMore})>
  users({
    required String search,
    required String? role,
    required bool? active,
    required int offset,
  }) async {
    lastSearch = search;
    lastFilter = active;
    return (users: [user], counts: {'motorista': 1}, hasMore: false);
  }

  @override
  Future<void> update(AdminUser original, String role, bool active) async {
    updateRequest = (role: role, active: active);
  }

  @override
  Future<List<Map<String, dynamic>>> audit({int? before}) async => [
    {
      'id': 1,
      'actor_name': 'Admin',
      'target_name': 'Maria Teste',
      'previous_value': {'role': 'motorista', 'is_active': true},
      'new_value': {'role': 'motorista', 'is_active': false},
      'occurred_at': '2026-01-02T12:30:00Z',
    },
  ];
}

void main() {
  for (final width in [360.0, 390.0, 768.0, 1024.0, 1440.0, 1920.0]) {
    testWidgets('gerenciamento se adapta a $width px', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(home: AdminPage(FakeAdminRepository())),
      );
      await tester.pumpAndSettle();
      expect(find.text('Gerenciamento de usuários'), findsOneWidget);
      expect(find.text('Total de usuários'), findsOneWidget);
      expect(find.text('Convites pendentes'), findsNothing);
      expect(find.text('Criar usuário'), findsNothing);
      final account = find.text('Maria Teste');
      await tester.ensureVisible(account);
      await tester.pumpAndSettle();
      expect(find.byType(Table), width >= 1024 ? findsOneWidget : findsNothing);
      await tester.tap(find.byTooltip('Ações de Maria Teste').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Consultar e alterar acesso'));
      await tester.pumpAndSettle();
      expect(find.byType(Switch), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('pesquisa, filtra, confirma alteração e abre auditoria', (
    tester,
  ) async {
    final repository = FakeAdminRepository();
    await tester.pumpWidget(MaterialApp(home: AdminPage(repository)));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'maria@example.test');
    await tester.tap(find.byTooltip('Buscar'));
    await tester.pumpAndSettle();
    expect(repository.lastSearch, 'maria@example.test');

    await tester.tap(find.text('Ativas'));
    await tester.pumpAndSettle();
    expect(repository.lastFilter, isTrue);

    final account = find.text('Maria Teste');
    await tester.ensureVisible(account);
    await tester.pumpAndSettle();
    await tester.tap(account.hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salvar alteração'));
    await tester.pumpAndSettle();
    expect(repository.updateRequest, isNull);
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(repository.updateRequest?.active, isFalse);
    expect(repository.updateRequest?.role, 'motorista');

    final audit = find.text('Auditoria administrativa');
    await tester.ensureVisible(audit);
    await tester.tap(audit);
    await tester.pumpAndSettle();
    expect(find.text('Admin alterou o acesso de Maria Teste'), findsOneWidget);
  });
}
