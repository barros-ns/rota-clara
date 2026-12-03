import 'package:flutter/material.dart';
import 'ui.dart';

/// Original header mark, exported by tool/generate_branding_test.dart.
class RotaClaraSymbol extends StatelessWidget {
  const RotaClaraSymbol({this.size = 38, super.key});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: FittedBox(
      child: SizedBox.square(
        dimension: 38,
        child: CircleAvatar(
          radius: 19,
          backgroundColor: accent,
          foregroundColor: ink,
          child: Icon(Icons.route, size: 24, color: ink),
        ),
      ),
    ),
  );
}

class BrandSplash extends StatelessWidget {
  const BrandSplash({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: canvas,
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const RotaClaraSymbol(size: 96),
          const SizedBox(height: 18),
          Text(
            'Rota Clara',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: ink,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 18),
          const SizedBox(width: 120, child: LinearProgressIndicator()),
        ],
      ),
    ),
  );
}
