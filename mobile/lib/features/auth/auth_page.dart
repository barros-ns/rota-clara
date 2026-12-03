import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/brand.dart';
import '../../core/ui.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      email = TextEditingController(),
      password = TextEditingController();
  bool signup = false, busy = false, hide = true;
  String? feedback;

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      feedback = null;
    });
    try {
      final auth = Supabase.instance.client.auth;
      if (signup) {
        final result = await auth.signUp(
          email: email.text.trim(),
          password: password.text,
          data: {'name': name.text.trim()},
        );
        if (mounted && result.session == null) {
          setState(() {
            signup = false;
            feedback =
                'Confira sua caixa de entrada para confirmar o cadastro e depois entre.';
          });
        }
      } else {
        await auth.signInWithPassword(
          email: email.text.trim(),
          password: password.text,
        );
      }
    } catch (error) {
      if (mounted) setState(() => feedback = messageFor(error));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Form(
                  key: form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          RotaClaraSymbol(),
                          SizedBox(width: 12),
                          Text(
                            'Rota Clara',
                            style: TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 30),
                      Text(
                        signup ? 'Crie sua conta' : 'Entre na sua conta',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        signup
                            ? 'O cadastro cria um perfil de motorista.'
                            : 'Acompanhe suas entregas e registre ocorrências.',
                      ),
                      const SizedBox(height: 24),
                      if (signup) ...[
                        TextFormField(
                          controller: name,
                          enabled: !busy,
                          maxLength: 80,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(labelText: 'Nome'),
                          validator: (value) => (value ?? '').trim().length < 2
                              ? 'Informe seu nome.'
                              : null,
                        ),
                        const SizedBox(height: 8),
                      ],
                      TextFormField(
                        controller: email,
                        enabled: !busy,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        decoration: const InputDecoration(labelText: 'E-mail'),
                        validator: (value) =>
                            RegExp(
                              r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                            ).hasMatch((value ?? '').trim())
                            ? null
                            : 'Informe um e-mail válido.',
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: password,
                        enabled: !busy,
                        obscureText: hide,
                        autofillHints: [
                          signup
                              ? AutofillHints.newPassword
                              : AutofillHints.password,
                        ],
                        onFieldSubmitted: (_) => submit(),
                        decoration: InputDecoration(
                          labelText: 'Senha',
                          suffixIcon: IconButton(
                            tooltip: hide ? 'Exibir senha' : 'Ocultar senha',
                            onPressed: () => setState(() => hide = !hide),
                            icon: Icon(
                              hide ? Icons.visibility : Icons.visibility_off,
                            ),
                          ),
                        ),
                        validator: (value) => (value ?? '').length < 8
                            ? 'Use pelo menos 8 caracteres.'
                            : null,
                      ),
                      if (feedback case final text?)
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Text(text),
                        ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: busy ? null : submit,
                        child: Text(
                          busy
                              ? 'Aguarde…'
                              : signup
                              ? 'Cadastrar'
                              : 'Entrar',
                        ),
                      ),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                signup = !signup;
                                feedback = null;
                              }),
                        child: Text(signup ? 'Já tenho conta' : 'Criar conta'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
