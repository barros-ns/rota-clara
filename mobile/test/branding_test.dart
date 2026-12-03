import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_clara/core/brand.dart';
import 'package:rota_clara/core/ui.dart';
import 'package:rota_clara/main.dart';

void main() {
  testWidgets('símbolo compartilhado preserva a renderização original', (
    tester,
  ) async {
    Future<List<int>> pixels(Widget child) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox.square(dimension: 38, child: child),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return await tester.runAsync(() async {
            final image =
                await (key.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary)
                    .toImage(pixelRatio: 4);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            image.dispose();
            return bytes!.buffer
                .asUint8List(bytes.offsetInBytes, bytes.lengthInBytes)
                .toList();
          }) ??
          [];
    }

    final original = await pixels(
      const CircleAvatar(
        backgroundColor: accent,
        foregroundColor: ink,
        child: Icon(Icons.route),
      ),
    );
    final shared = await pixels(const RotaClaraSymbol());
    expect(shared, original);
    expect(shared, isNotEmpty);
  });

  testWidgets(
    'splash dá lugar ao resultado da inicialização sem espera artificial',
    (tester) async {
      await tester.pumpWidget(
        const RotaClara(ready: false, initializing: true),
      );
      expect(find.byType(BrandSplash), findsOneWidget);
      expect(find.text('Rota Clara'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await tester.pumpWidget(const RotaClara(ready: false));
      await tester.pump();
      expect(find.byType(BrandSplash), findsNothing);
      expect(
        find.textContaining('Verifique a configuração do Supabase'),
        findsOneWidget,
      );
    },
  );
}
