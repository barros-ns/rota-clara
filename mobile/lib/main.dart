import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app/workspace.dart';
import 'core/ui.dart';
import 'core/brand.dart';
import 'features/auth/auth_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RotaClara(ready: false, initializing: true));
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  var ready = false;
  if (url.isNotEmpty && key.isNotEmpty) {
    try {
      await Supabase.initialize(url: url, publishableKey: key);
      ready = true;
    } catch (_) {
      ready = false;
    }
  }
  runApp(RotaClara(ready: ready));
}

class RotaClara extends StatelessWidget {
  const RotaClara({required this.ready, this.initializing = false, super.key});
  final bool initializing;
  final bool ready;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Rota Clara',
    debugShowCheckedModeBanner: false,
    locale: const Locale('pt', 'BR'),
    supportedLocales: const [Locale('pt', 'BR')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: forest,
        primary: forest,
        surface: Colors.white,
        onSurface: ink,
      ),
      scaffoldBackgroundColor: canvas,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: ink,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: accent,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xffdfe8dd)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    home: initializing
        ? const BrandSplash()
        : ready
        ? const SessionGate()
        : const Scaffold(
            body: EmptyNotice(
              Icons.cloud_off,
              'Não foi possível inicializar a conexão. Verifique a configuração do Supabase.',
            ),
          ),
  );
}

class SessionGate extends StatelessWidget {
  const SessionGate({super.key});
  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, _) {
        final session = auth.currentSession;
        return Navigator(
          pages: [
            MaterialPage<void>(
              key: ValueKey(session?.user.id ?? 'auth'),
              child: session == null ? const AuthPage() : const Workspace(),
            ),
          ],
          onDidRemovePage: (_) {},
        );
      },
    );
  }
}
