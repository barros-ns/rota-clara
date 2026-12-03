import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/ui.dart';
import '../../data/repositories/profile_repository.dart';
import '../../models/delivery.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage(this.profile, {required this.onNameChanged, super.key});
  final Map<String, dynamic> profile;
  final ValueChanged<String> onNameChanged;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late final repository = ProfileRepository(Supabase.instance.client);
  Uint8List? image;
  bool loadingPhoto = false, photoError = false, signingOut = false;
  bool get active => widget.profile['is_active'] != false;

  @override
  void initState() {
    super.initState();
    if (active) loadPhoto();
  }

  @override
  void didUpdateWidget(covariant ProfilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (active && oldWidget.profile['is_active'] == false) loadPhoto();
    if (!active) image = null;
  }

  Future<void> loadPhoto() async {
    setState(() {
      loadingPhoto = true;
      photoError = false;
    });
    try {
      final bytes = await repository.avatar();
      if (mounted && active) setState(() => image = bytes);
    } catch (_) {
      if (mounted) setState(() => photoError = true);
    } finally {
      if (mounted) setState(() => loadingPhoto = false);
    }
  }

  Future<void> edit(String name, String email, String role) async {
    final wide = MediaQuery.sizeOf(context).width >= 700;
    Widget editor(BuildContext context) => _ProfileEditor(
      repository: repository,
      name: name,
      email: email,
      role: role,
      image: image,
      modal: wide,
      onNameChanged: (updated) {
        if (mounted) widget.onNameChanged(updated);
      },
      onPhotoChanged: (updated) {
        if (mounted) {
          setState(() {
            image = updated;
            photoError = false;
          });
        }
      },
    );
    final editorResult = wide
        ? showDialog<bool>(
            context: context,
            barrierDismissible: false,
            useRootNavigator: false,
            builder: editor,
          )
        : Navigator.of(
            context,
          ).push<bool>(MaterialPageRoute<bool>(builder: editor));
    final saved = await editorResult;
    if (mounted && saved == true) notifyUser(context, 'Perfil atualizado.');
  }

  Future<void> password() async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PasswordDialog(repository),
    );
    if (mounted && changed == true) notifyUser(context, 'Senha alterada.');
  }

  Future<void> signOut() async {
    setState(() => signingOut = true);
    try {
      await repository.client.auth.signOut();
    } catch (error) {
      if (mounted) notifyUser(context, messageFor(error));
    } finally {
      if (mounted) setState(() => signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = repository.client.auth.currentUser;
    final created = DateTime.tryParse(user?.createdAt ?? '')?.toLocal();
    final name = widget.profile['name'] as String;
    final email = user?.email ?? 'E-mail indisponível';
    final role = roleLabels[widget.profile['role']] ?? 'Cargo indisponível';
    final roleIcon = switch (widget.profile['role']) {
      'motorista' => Icons.local_shipping_outlined,
      'despachante' => Icons.assignment_outlined,
      'supervisor' => Icons.insights_outlined,
      'administrador' => Icons.admin_panel_settings_outlined,
      _ => Icons.person_outline,
    };
    final theme = Theme.of(context);
    final registration = created == null
        ? 'Data indisponível'
        : MaterialLocalizations.of(context).formatFullDate(created);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ColoredBox(
                color: forest,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Meu perfil',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Seus dados e as configurações da conta.',
                        style: TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ProfileAvatar(name, image),
                    const SizedBox(height: 12),
                    Text(name, style: theme.textTheme.titleLarge),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Chip(
                          avatar: Icon(roleIcon, size: 18),
                          label: Text(role),
                        ),
                        if (widget.profile['is_active'] is bool)
                          Chip(
                            label: Text(
                              active ? 'Conta ativa' : 'Conta inativa',
                            ),
                          ),
                      ],
                    ),
                    if (created != null)
                      Text(
                        'Membro desde ${MaterialLocalizations.of(context).formatMonthYear(created)}',
                      ),
                    if (loadingPhoto) const LinearProgressIndicator(),
                    if (photoError)
                      TextButton(
                        onPressed: loadPhoto,
                        child: const Text('Tentar carregar foto novamente'),
                      ),
                    if (active) ...[
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: loadingPhoto || signingOut
                            ? null
                            : () => edit(name, email, role),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Editar perfil'),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Card(
          child: Column(
            children: [
              const ListTile(title: Text('Informações pessoais')),
              ListTile(
                leading: const Icon(Icons.badge_outlined),
                title: const Text('Nome completo'),
                subtitle: Text(name),
              ),
              ListTile(
                leading: const Icon(Icons.email_outlined),
                title: const Text('E-mail'),
                subtitle: Text(email),
              ),
              ListTile(
                leading: Icon(roleIcon),
                title: const Text('Cargo'),
                subtitle: Text(role),
              ),
              ListTile(
                leading: const Icon(Icons.calendar_today_outlined),
                title: const Text('Data de cadastro'),
                subtitle: Text(registration),
              ),
              if (created != null)
                ListTile(
                  leading: const Icon(Icons.schedule),
                  title: const Text('Tempo de cadastro'),
                  subtitle: Text(membershipAge(created, DateTime.now())),
                ),
            ],
          ),
        ),
        if (active)
          Card(
            child: ListTile(
              leading: const Icon(Icons.lock_outline),
              title: const Text('Segurança da conta'),
              subtitle: const Text('Alterar senha'),
              trailing: const Icon(Icons.chevron_right),
              onTap: signingOut ? null : password,
            ),
          ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: signingOut ? null : signOut,
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
            icon: const Icon(Icons.logout),
            label: Text(signingOut ? 'Saindo…' : 'Sair da conta'),
          ),
        ),
      ],
    );
  }
}

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar(this.name, this.image);
  final String name;
  final Uint8List? image;

  @override
  Widget build(BuildContext context) {
    final photo = image;
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .map((word) => word.characters.first.toUpperCase())
        .join();
    return CircleAvatar(
      radius: 38,
      backgroundColor: accent,
      foregroundColor: ink,
      foregroundImage: photo == null
          ? null
          : ResizeImage(
              MemoryImage(photo),
              width: 144,
              height: 144,
              policy: ResizeImagePolicy.fit,
            ),
      onForegroundImageError: photo == null ? null : (_, _) {},
      child: initials.isEmpty
          ? const Icon(Icons.person_outline)
          : Text(initials, style: Theme.of(context).textTheme.titleLarge),
    );
  }
}

class _ProfileEditor extends StatefulWidget {
  const _ProfileEditor({
    required this.repository,
    required this.name,
    required this.email,
    required this.role,
    required this.image,
    required this.modal,
    required this.onNameChanged,
    required this.onPhotoChanged,
  });

  final ProfileRepository repository;
  final String name, email, role;
  final Uint8List? image;
  final bool modal;
  final ValueChanged<String> onNameChanged;
  final ValueChanged<Uint8List?> onPhotoChanged;

  @override
  State<_ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<_ProfileEditor> {
  late String savedName = widget.name;
  late final name = TextEditingController(text: savedName);
  late Uint8List? savedPhoto = widget.image;
  late Uint8List? photo = widget.image;
  final form = GlobalKey<FormState>();
  String? photoMime, error;
  bool busy = false, confirming = false;
  bool get dirty => name.text.trim() != savedName || photo != savedPhoto;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> cancel() async {
    if (busy || confirming) return;
    if (!dirty) {
      Navigator.pop(context);
      return;
    }
    confirming = true;
    final discard = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: const Text('Descartar alterações?'),
        content: const Text(
          'As alterações ainda não salvas serão descartadas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Continuar editando'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    confirming = false;
    if (mounted && discard == true) Navigator.pop(context);
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException ? e.message : messageFor(e),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> pickPhoto() => run(() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Imagens JPEG, PNG ou WebP',
          extensions: ['jpg', 'jpeg', 'png', 'webp'],
          uniformTypeIdentifiers: [
            'public.jpeg',
            'public.png',
            'org.webmproject.webp',
          ],
        ),
      ],
    );
    if (file == null || !mounted) return;
    if (await file.length() > ProfileRepository.maxAvatarBytes) {
      throw const FormatException('Escolha uma imagem de até 2 MB.');
    }
    final bytes = await file.readAsBytes();
    final mime = await validatedAvatarType(bytes);
    if (mounted) {
      setState(() {
        photo = bytes;
        photoMime = mime;
      });
    }
  });

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    await run(() async {
      if (name.text.trim() != savedName) {
        final updated = await widget.repository.changeName(name.text.trim());
        if (!mounted) return;
        savedName = updated;
        widget.onNameChanged(updated);
      }
      if (photo != savedPhoto) {
        final selected = photo;
        if (selected == null) {
          await widget.repository.removeAvatar();
        } else {
          await widget.repository.saveAvatar(selected, photoMime!);
        }
        if (!mounted) return;
        savedPhoto = selected;
        widget.onPhotoChanged(selected);
      }
      if (mounted) Navigator.pop(context, true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final fields = Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ProfileAvatar(name.text, photo),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              OutlinedButton.icon(
                onPressed: busy ? null : pickPhoto,
                icon: const Icon(Icons.add_a_photo_outlined),
                label: Text(
                  photo == null ? 'Adicionar foto' : 'Substituir foto',
                ),
              ),
              if (photo != null)
                TextButton(
                  onPressed: busy ? null : () => setState(() => photo = null),
                  child: const Text('Remover foto'),
                ),
            ],
          ),
          const Text('JPEG, PNG ou WebP. Até 2 MB e 4096 × 4096 pixels.'),
          const SizedBox(height: 16),
          TextFormField(
            controller: name,
            enabled: !busy,
            maxLength: 80,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome completo'),
            onChanged: (_) => setState(() {}),
            validator: (value) {
              final count = (value ?? '').trim().runes.length;
              return count < 2 || count > 80
                  ? 'Informe de 2 a 80 caracteres.'
                  : null;
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('E-mail'),
            subtitle: Text(widget.email),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Cargo'),
            subtitle: Text(widget.role),
          ),
          if (busy) const LinearProgressIndicator(),
          if (error case final message?)
            Text(
              message,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    );
    final actions = [
      TextButton(
        onPressed: busy ? null : cancel,
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: busy ? null : save,
        child: Text(busy ? 'Aguarde…' : 'Salvar alterações'),
      ),
    ];
    return PopScope(
      canPop: !busy && !dirty,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) cancel();
      },
      child: widget.modal
          ? AlertDialog(
              title: const Text('Editar perfil'),
              scrollable: true,
              content: SizedBox(width: 470, child: fields),
              actions: actions,
            )
          : Scaffold(
              appBar: AppBar(title: const Text('Editar perfil')),
              body: SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    fields,
                    const SizedBox(height: 12),
                    OverflowBar(
                      spacing: 8,
                      alignment: MainAxisAlignment.end,
                      children: actions,
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

Future<String> validatedAvatarType(Uint8List bytes) async {
  final mime = avatarMime(bytes);
  if (mime == null) {
    throw const FormatException('Escolha uma imagem JPEG, PNG ou WebP válida.');
  }

  final (width, height) = await _avatarDimensions(bytes);
  if (width > 4096 || height > 4096) {
    throw const FormatException(
      'Escolha uma imagem de até 4096 × 4096 pixels.',
    );
  }
  return mime;
}

Future<(int, int)> _avatarDimensions(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      try {
        return (frame.image.width, frame.image.height);
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  } catch (_) {
    throw const FormatException('Não foi possível ler a imagem selecionada.');
  }
}

String membershipAge(DateTime created, DateTime today) {
  final start = DateTime.utc(created.year, created.month, created.day);
  final end = DateTime.utc(today.year, today.month, today.day);
  if (!end.isAfter(start)) return 'Membro desde hoje';
  var months = (end.year - start.year) * 12 + end.month - start.month;
  final lastDay = DateTime.utc(end.year, end.month + 1, 0).day;
  final anniversary = start.day <= lastDay ? start.day : lastDay;
  if (end.day < anniversary) months--;
  if (months == 0) {
    final days = end.difference(start).inDays;
    return days == 1 ? 'Membro há 1 dia' : 'Membro há $days dias';
  }
  final years = months ~/ 12;
  final remaining = months % 12;
  final parts = [
    if (years > 0) years == 1 ? '1 ano' : '$years anos',
    if (remaining > 0) remaining == 1 ? '1 mês' : '$remaining meses',
  ];
  return 'Membro há ${parts.join(' e ')}';
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog(this.repository);
  final ProfileRepository repository;
  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final form = GlobalKey<FormState>();
  final current = TextEditingController();
  final next = TextEditingController();
  final confirmation = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    current.dispose();
    next.dispose();
    confirmation.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.repository.changePassword(current.text, next.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = switch (e is AuthException ? e.code : null) {
          'invalid_credentials' => 'A senha atual está incorreta.',
          'weak_password' =>
            'Escolha uma senha que atenda às regras de segurança.',
          'same_password' => 'Escolha uma senha diferente da atual.',
          'over_request_rate_limit' =>
            'Muitas tentativas. Aguarde e tente novamente.',
          _ => messageFor(e),
        };
      });
    }
  }

  Widget passwordField(
    TextEditingController controller,
    String label,
    FormFieldValidator<String> validator,
  ) => TextFormField(
    controller: controller,
    enabled: !busy,
    obscureText: true,
    autocorrect: false,
    enableSuggestions: false,
    decoration: InputDecoration(labelText: label),
    validator: validator,
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      scrollable: true,
      title: const Text('Alterar senha'),
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            passwordField(
              current,
              'Senha atual',
              (value) =>
                  (value ?? '').isEmpty ? 'Informe sua senha atual.' : null,
            ),
            const SizedBox(height: 10),
            passwordField(next, 'Nova senha', (value) {
              if ((value ?? '').length < 8) {
                return 'Use pelo menos 8 caracteres.';
              }
              if (value == current.text) return 'Escolha uma senha diferente.';
              return null;
            }),
            const SizedBox(height: 10),
            passwordField(
              confirmation,
              'Confirme a nova senha',
              (value) =>
                  value == next.text ? null : 'As senhas precisam coincidir.',
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (busy) const LinearProgressIndicator(),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: busy ? null : submit,
          child: const Text('Salvar senha'),
        ),
      ],
    ),
  );
}
