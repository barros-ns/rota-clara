import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/delivery.dart';

const ink = Color(0xff142925);
const forest = Color(0xff164d40);
const accent = Color(0xffd5f481);
const canvas = Color(0xfff4f7f3);

String stamp(BuildContext context, DateTime dt) {
  final l = MaterialLocalizations.of(context);
  return '${l.formatShortDate(dt)} • ${l.formatTimeOfDay(TimeOfDay.fromDateTime(dt), alwaysUse24HourFormat: true)}';
}

String messageFor(Object error) {
  if (error is AuthException) {
    return switch (error.code) {
      'invalid_credentials' => 'E-mail ou senha incorretos.',
      'email_not_confirmed' => 'Confirme o e-mail antes de entrar.',
      'over_email_send_rate_limit' =>
        'Limite de envio atingido. Tente novamente mais tarde.',
      'user_already_exists' => 'Já existe uma conta com esse e-mail.',
      _ => 'Não foi possível autenticar. Confira os dados e tente novamente.',
    };
  }
  if (error is PostgrestException && error.code == 'P0001') {
    return error.message;
  }
  return 'Não foi possível completar a operação. Tente novamente.';
}

void notifyUser(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key});
  final String status;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      'atrasado' => (const Color(0xffffe6dd), const Color(0xff99351d)),
      'entregue' => (const Color(0xffdbf2df), const Color(0xff215936)),
      'em_rota' => (const Color(0xffe0ecff), const Color(0xff244a85)),
      _ => (const Color(0xffecf0eb), ink),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        child: Text(
          statusLabels[status] ?? status,
          style: TextStyle(
            color: fg,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

class EmptyNotice extends StatelessWidget {
  const EmptyNotice(this.icon, this.label, {super.key});
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 32, color: forest),
          const SizedBox(height: 12),
          Text(label, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}
