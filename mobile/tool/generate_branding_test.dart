// Run from mobile with flutter test tool/generate_branding_test.dart.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_clara/core/brand.dart';
import 'package:rota_clara/core/ui.dart';

void main() {
  testWidgets('export original Flutter symbol at platform resolutions', (
    tester,
  ) async {
    final icons = FontLoader('MaterialIcons');
    final font = FontLoader('Roboto');
    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    if (flutterRoot == null) {
      throw StateError('Set FLUTTER_ROOT to the Flutter SDK.');
    }
    icons.addFont(
      Future.value(
        ByteData.sublistView(
          File(
            '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ).readAsBytesSync(),
        ),
      ),
    );
    await tester.runAsync(icons.load);
    font.addFont(
      Future.value(
        ByteData.sublistView(
          File(
            '$flutterRoot/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
          ).readAsBytesSync(),
        ),
      ),
    );
    await tester.runAsync(font.load);

    Future<void> export(
      String path,
      Widget child,
      Size size, {
      double ratio = 1,
    }) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox.fromSize(size: size, child: child),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: ratio);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        final file = File(path);
        file.parent.createSync(recursive: true);
        file.writeAsBytesSync(
          data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      });
    }

    Future<void> mark(
      String path,
      int pixels, {
      double inset = 0,
      Color? background,
    }) => export(
      path,
      ColoredBox(
        color: background ?? Colors.transparent,
        child: Center(child: RotaClaraSymbol(size: 38 * (1 - 2 * inset))),
      ),
      const Size(38, 38),
      ratio: pixels / 38,
    );

    await mark('branding/rota-clara-1024.png', 1024);
    await mark('web/icons/rota-clara-splash.png', 192);
    for (final size in [32, 180, 192, 512]) {
      await mark(
        'web/icons/rota-clara-$size.png',
        size,
        inset: 0.08,
        background: canvas,
      );
    }
    for (final size in [192, 512]) {
      await mark(
        'web/icons/rota-clara-maskable-$size.png',
        size,
        inset: 0.18,
        background: canvas,
      );
    }

    for (final (density, factor) in [
      ('mdpi', 1.0),
      ('hdpi', 1.5),
      ('xhdpi', 2.0),
      ('xxhdpi', 3.0),
      ('xxxhdpi', 4.0),
    ]) {
      final root = 'android/app/src/main/res';
      await mark(
        '$root/mipmap-$density/ic_launcher.png',
        (48 * factor).round(),
        inset: 0.06,
      );
      await mark(
        '$root/drawable-$density/ic_launcher_foreground.png',
        (108 * factor).round(),
        inset: (1 - 66 / 108) / 2,
      );
      await mark(
        '$root/drawable-$density/splash_icon.png',
        (288 * factor).round(),
        inset: 1 / 6,
      );
      await export(
        '$root/drawable-$density/splash_branding.png',
        const Center(
          child: Text(
            'Rota Clara',
            style: TextStyle(
              color: ink,
              fontFamily: 'Roboto',
              fontSize: 24,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
        const Size(200, 80),
        ratio: factor,
      );
      await export(
        '$root/drawable-$density/launch_brand.png',
        const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            RotaClaraSymbol(size: 96),
            SizedBox(height: 18),
            Text(
              'Rota Clara',
              style: TextStyle(color: ink, fontFamily: 'Roboto', fontSize: 24),
            ),
          ],
        ),
        const Size(240, 180),
        ratio: factor,
      );
    }
  });
}
