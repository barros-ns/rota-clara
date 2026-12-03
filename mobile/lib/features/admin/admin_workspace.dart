import 'package:flutter/material.dart';

import '../../core/brand.dart';
import '../../data/repositories/admin_repository.dart';
import '../perfil/profile_page.dart';
import 'admin_page.dart';

class AdminWorkspace extends StatefulWidget {
  const AdminWorkspace({
    required this.profile,
    required this.repository,
    required this.onRefresh,
    required this.onNameChanged,
    required this.refreshing,
    this.error,
    super.key,
  });

  final Map<String, dynamic> profile;
  final AdminRepository repository;
  final Future<void> Function() onRefresh;
  final ValueChanged<String> onNameChanged;
  final bool refreshing;
  final String? error;

  @override
  State<AdminWorkspace> createState() => _AdminWorkspaceState();
}

class _AdminWorkspaceState extends State<AdminWorkspace> {
  int page = 0, revision = 0;

  Future<void> refresh() async {
    setState(() => revision++);
    await widget.onRefresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const Padding(
        padding: EdgeInsets.all(9),
        child: RotaClaraSymbol(),
      ),
      title: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        children: [
          const Text(
            'Rota Clara',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.shield_outlined, size: 14),
              const SizedBox(width: 4),
              Text(
                'Administrador',
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Atualizar acesso',
          onPressed: widget.refreshing ? null : refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: page,
      onDestinationSelected: (value) => setState(() => page = value),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.manage_accounts_outlined),
          label: 'Gerenciamento',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          label: 'Perfil',
        ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: ListView(
          key: ValueKey(page),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 36),
          children: [
            if (widget.refreshing) const LinearProgressIndicator(),
            if (widget.error case final message?) Text(message),
            if (page == 0)
              AdminPage(
                widget.repository,
                embedded: true,
                revision: revision,
                onAccessChanged: widget.onRefresh,
              )
            else
              ProfilePage(widget.profile, onNameChanged: widget.onNameChanged),
          ],
        ),
      ),
    ),
  );
}
