import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_clara/data/repositories/profile_repository.dart';
import 'package:rota_clara/features/historico/history_view.dart';
import 'package:rota_clara/features/perfil/profile_page.dart';
import 'package:rota_clara/features/supervisor/supervisor_dashboard.dart';
import 'package:rota_clara/models/delivery.dart';

void main() {
  test('tempo de cadastro usa dias e aniversários do calendário', () {
    expect(
      membershipAge(DateTime(2026, 12, 1), DateTime(2026, 12, 1)),
      'Membro desde hoje',
    );
    expect(
      membershipAge(DateTime(2026, 12, 1), DateTime(2026, 12, 4)),
      'Membro há 3 dias',
    );
    expect(
      membershipAge(DateTime(2026, 1, 31), DateTime(2026, 2, 28)),
      'Membro há 1 mês',
    );
    expect(
      membershipAge(DateTime(2025, 9, 20), DateTime(2026, 12, 20)),
      'Membro há 1 ano e 3 meses',
    );
  });

  test('valida assinatura e tamanho de imagem sem confiar na extensão', () {
    expect(avatarMime(Uint8List.fromList([0xff, 0xd8, 0xff])), 'image/jpeg');
    expect(
      avatarMime(
        Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
      ),
      'image/png',
    );
    expect(
      avatarMime(Uint8List.fromList('RIFF0000WEBP'.codeUnits)),
      'image/webp',
    );
    expect(avatarMime(Uint8List.fromList('<svg>'.codeUnits)), isNull);
    final oversized = Uint8List(ProfileRepository.maxAvatarBytes + 1)
      ..setAll(0, [0xff, 0xd8, 0xff]);
    expect(avatarMime(oversized), isNull);
  });

  testWidgets('decodifica um avatar PNG e rejeita imagem corrompida', (
    tester,
  ) async {
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg==',
    );
    await tester.runAsync(() async {
      expect(await validatedAvatarType(png), 'image/png');
      await expectLater(
        validatedAvatarType(Uint8List.sublistView(png, 0, 9)),
        throwsFormatException,
      );
    });
  });

  test('taxa histórica usa somente entregas classificadas', () {
    expect(delayRate(3, 1), '25,0%');
    expect(delayRate(0, 0), 'sem dados');
    expect(durationLabel(90000), '1 d 1 h');
  });

  testWidgets('histórico oferece resolução só para ocorrência aberta', (
    tester,
  ) async {
    int? resolved;
    final rows = [
      DeliveryEvent({
        'id': 1,
        'kind': 'ocorrencia',
        'note': 'Aguardando reparo',
        'occurred_at': '2026-01-01T12:00:00Z',
      }),
      DeliveryEvent({
        'id': 2,
        'kind': 'ocorrencia',
        'note': 'Reparo concluído',
        'occurred_at': '2026-01-01T12:00:00Z',
        'resolved_at': '2026-01-01T16:00:00Z',
      }),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HistoryView(
            Future.value(rows),
            resolveOccurrence: (id) => resolved = id,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Resolvida em'), findsOneWidget);
    final action = find.byTooltip('Resolver ocorrência');
    expect(action, findsOneWidget);
    await tester.tap(action);
    expect(resolved, 1);
  });
}
