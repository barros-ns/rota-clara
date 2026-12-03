import 'package:flutter/material.dart';
import '../../core/ui.dart';
import '../../data/repositories/admin_repository.dart';
import '../../models/delivery.dart';

class AdminPage extends StatefulWidget {
  const AdminPage(
    this.repository, {
    this.embedded = false,
    this.revision = 0,
    this.onAccessChanged,
    super.key,
  });
  final bool embedded;
  final int revision;
  final Future<void> Function()? onAccessChanged;

  final AdminRepository repository;

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  final search = TextEditingController();
  late Future<({List<AdminUser> users, Map<String, int> counts, bool hasMore})>
  result;
  String appliedSearch = '';
  String? role;
  bool? active;
  int offset = 0;

  @override
  void initState() {
    super.initState();
    result = fetch();
  }

  @override
  void didUpdateWidget(covariant AdminPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) result = fetch();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<({List<AdminUser> users, Map<String, int> counts, bool hasMore})>
  fetch() => widget.repository.users(
    search: appliedSearch,
    role: role,
    active: active,
    offset: offset,
  );

  void reload([int nextOffset = 0]) {
    setState(() {
      offset = nextOffset;
      result = fetch();
    });
  }

  void applySearch() {
    appliedSearch = search.text.trim();
    reload();
  }

  Future<void> openUser(AdminUser user) async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _AccessDialog(user, widget.repository),
    );
    if (!mounted || changed != true) return;
    notifyUser(context, 'Acesso atualizado.');
    reload(offset);
    await widget.onAccessChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Gerenciamento de usuários',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 6),
        const Text(
          'Consulte as contas e gerencie cargos e acesso ao aplicativo.',
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _AuditPage(widget.repository),
              ),
            ),
            icon: const Icon(Icons.history),
            label: const Text('Auditoria administrativa'),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                TextField(
                  controller: search,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => applySearch(),
                  decoration: InputDecoration(
                    labelText: 'Buscar nome ou e-mail',
                    prefixIcon: const Icon(Icons.person_search_outlined),
                    suffixIcon: IconButton(
                      tooltip: 'Buscar',
                      onPressed: applySearch,
                      icon: const Icon(Icons.search),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 600;
                    final filters = [
                      DropdownButtonFormField<String>(
                        key: ValueKey(role),
                        initialValue: role ?? 'todos',
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Cargo'),
                        items: [
                          for (final entry in {
                            'todos': 'Todos',
                            ...roleLabels,
                          }.entries)
                            DropdownMenuItem(
                              value: entry.key,
                              child: Text(entry.value),
                            ),
                        ],
                        onChanged: (value) {
                          role = value == 'todos' ? null : value;
                          reload();
                        },
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final option in [
                            (null, 'Todas'),
                            (true, 'Ativas'),
                            (false, 'Inativas'),
                          ])
                            ChoiceChip(
                              label: Text(option.$2),
                              selected: active == option.$1,
                              onSelected: (_) {
                                active = option.$1;
                                reload();
                              },
                            ),
                        ],
                      ),
                    ];
                    if (wide) {
                      return Row(
                        children: [
                          Expanded(child: filters.first),
                          const SizedBox(width: 16),
                          Expanded(child: filters.last),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        filters.first,
                        const SizedBox(height: 10),
                        filters.last,
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        FutureBuilder(
          future: result,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            if (snapshot.hasError) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(messageFor(snapshot.error!)),
                  TextButton(
                    onPressed: () => reload(offset),
                    child: const Text('Tentar novamente'),
                  ),
                ],
              );
            }
            final data = snapshot.requireData;
            final total = data.counts.values.fold(
              0,
              (sum, count) => sum + count,
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 850
                        ? 4
                        : constraints.maxWidth >= 320
                        ? 2
                        : 1;
                    final width =
                        (constraints.maxWidth - 12 * (columns - 1)) / columns;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final entry in {
                          'Total de usuários': total,
                          for (final role in roleLabels.entries)
                            role.value: data.counts[role.key] ?? 0,
                        }.entries)
                          SizedBox(
                            width: width,
                            child: Card(
                              margin: EdgeInsets.zero,
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${entry.value}',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.headlineSmall,
                                    ),
                                    SizedBox(
                                      height:
                                          MediaQuery.textScalerOf(
                                            context,
                                          ).scale(14) *
                                          3,
                                      child: Text(
                                        entry.key,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodyMedium,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),
                Text(
                  'Usuários cadastrados',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  data.users.isEmpty
                      ? 'Nenhum resultado nesta página.'
                      : '${offset + 1}–${offset + data.users.length} · ${data.users.length} usuários nesta página',
                ),
                const SizedBox(height: 12),
                if (data.users.isEmpty)
                  const EmptyNotice(
                    Icons.person_search_outlined,
                    'Nenhum usuário corresponde aos filtros.',
                  ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide =
                        constraints.maxWidth >=
                        820 * (MediaQuery.textScalerOf(context).scale(14) / 14);
                    if (wide) {
                      return Table(
                        columnWidths: const {
                          0: FlexColumnWidth(3),
                          1: FlexColumnWidth(1.7),
                          2: FlexColumnWidth(1.2),
                          3: FlexColumnWidth(2),
                          4: FixedColumnWidth(48),
                        },
                        defaultVerticalAlignment:
                            TableCellVerticalAlignment.middle,
                        children: [
                          const TableRow(
                            children: [
                              Padding(
                                padding: EdgeInsets.all(8),
                                child: Text('Usuário'),
                              ),
                              Text('Cargo'),
                              Text('Situação'),
                              Text('Cadastro'),
                              SizedBox(),
                            ],
                          ),
                          for (final user in data.users)
                            TableRow(
                              children: [
                                InkWell(
                                  onTap: () => openUser(user),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                      horizontal: 8,
                                    ),
                                    child: Row(
                                      children: [
                                        _UserAvatar(user.name),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                user.name,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              Text(user.email ?? 'Sem e-mail'),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: Text(
                                    roleLabels[user.role] ?? user.role,
                                  ),
                                ),
                                Text(user.active ? 'Ativo' : 'Inativo'),
                                Text(
                                  user.createdAt == null
                                      ? 'Indisponível'
                                      : stamp(context, user.createdAt!),
                                ),
                                _UserActions(user, () => openUser(user)),
                              ],
                            ),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        for (final user in data.users)
                          Card(
                            child: InkWell(
                              onTap: () => openUser(user),
                              borderRadius: BorderRadius.circular(16),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _UserAvatar(user.name),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            user.name,
                                            style: Theme.of(
                                              context,
                                            ).textTheme.titleMedium,
                                          ),
                                          Text(user.email ?? 'Sem e-mail'),
                                          Text(
                                            '${roleLabels[user.role]} · ${user.active ? 'Ativo' : 'Inativo'}',
                                          ),
                                          Text(
                                            user.createdAt == null
                                                ? 'Cadastro indisponível'
                                                : 'Cadastro em ${stamp(context, user.createdAt!)}',
                                          ),
                                        ],
                                      ),
                                    ),
                                    _UserActions(user, () => openUser(user)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: offset == 0
                          ? null
                          : () => reload(offset - AdminRepository.pageSize),
                      child: const Text('Anterior'),
                    ),
                    TextButton(
                      onPressed: data.hasMore
                          ? () => reload(offset + AdminRepository.pageSize)
                          : null,
                      child: const Text('Próxima'),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ],
    );
    if (widget.embedded) return content;
    return Scaffold(
      appBar: AppBar(title: const Text('Administração')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [content],
          ),
        ),
      ),
    );
  }
}

class _UserAvatar extends StatelessWidget {
  const _UserAvatar(this.name);
  final String name;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    backgroundColor: accent,
    foregroundColor: ink,
    child: Text(
      name
          .trim()
          .split(RegExp(r'\s+'))
          .where((word) => word.isNotEmpty)
          .take(2)
          .map((word) => word.characters.first.toUpperCase())
          .join(),
    ),
  );
}

class _UserActions extends StatelessWidget {
  const _UserActions(this.user, this.onOpen);
  final AdminUser user;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: 'Ações de ${user.name}',
    onSelected: (_) => onOpen(),
    itemBuilder: (_) => const [
      PopupMenuItem(value: 'access', child: Text('Consultar e alterar acesso')),
    ],
  );
}

class _AccessDialog extends StatefulWidget {
  const _AccessDialog(this.user, this.repository);

  final AdminUser user;
  final AdminRepository repository;

  @override
  State<_AccessDialog> createState() => _AccessDialogState();
}

class _AccessDialogState extends State<_AccessDialog> {
  late String role = widget.user.role;
  late bool active = widget.user.active;
  bool saving = false;
  String? error;

  Future<void> save() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar alteração de acesso?'),
        content: Text(
          '${widget.user.name} ficará com o cargo ${roleLabels[role]} e acesso ${active ? 'ativo' : 'inativo'}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Voltar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.repository.update(widget.user, role, active);
      if (mounted) Navigator.pop(context, true);
    } catch (exception) {
      if (mounted) {
        setState(() {
          error = messageFor(exception);
          saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final createdAt = user.createdAt;
    return PopScope(
      canPop: !saving,
      child: AlertDialog(
        scrollable: true,
        title: Text(user.name),
        content: SizedBox(
          width: 420,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(user.email ?? 'Sem e-mail'),
              Text(
                createdAt == null
                    ? 'Data de cadastro indisponível'
                    : 'Cadastro em ${stamp(context, createdAt)}',
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: role,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Cargo'),
                items: [
                  for (final entry in roleLabels.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: saving
                    ? null
                    : (value) => setState(() => role = value!),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Acesso ativo'),
                value: active,
                onChanged: saving
                    ? null
                    : (value) => setState(() => active = value),
              ),
              if (error case final message?) Text(message),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(context),
            child: const Text('Voltar'),
          ),
          FilledButton(
            onPressed: saving || (role == user.role && active == user.active)
                ? null
                : save,
            child: Text(saving ? 'Salvando…' : 'Salvar alteração'),
          ),
        ],
      ),
    );
  }
}

class _AuditPage extends StatefulWidget {
  const _AuditPage(this.repository);

  final AdminRepository repository;

  @override
  State<_AuditPage> createState() => _AuditPageState();
}

class _AuditPageState extends State<_AuditPage> {
  final entries = <Map<String, dynamic>>[];
  bool loading = false;
  bool hasMore = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final rows = await widget.repository.audit(
        before: entries.isEmpty ? null : entries.last['id'] as int,
      );
      if (mounted) {
        setState(() {
          entries.addAll(rows.take(AdminRepository.pageSize));
          hasMore = rows.length > AdminRepository.pageSize;
        });
      }
    } catch (exception) {
      if (mounted) setState(() => error = messageFor(exception));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String accessLabel(Map value) =>
      '${roleLabels[value['role']]} · ${value['is_active'] == true ? 'ativo' : 'inativo'}';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Auditoria administrativa')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 850),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            for (final entry in entries)
              Card(
                child: ListTile(
                  title: Text(
                    '${entry['actor_name']} alterou o acesso de ${entry['target_name']}',
                  ),
                  subtitle: Text(
                    '${accessLabel(entry['previous_value'] as Map)} → ${accessLabel(entry['new_value'] as Map)}\n'
                    '${stamp(context, DateTime.parse(entry['occurred_at'] as String).toLocal())}',
                  ),
                ),
              ),
            if (loading) const LinearProgressIndicator(),
            if (error case final message?) Text(message),
            if (!loading && error == null && entries.isEmpty)
              const ListTile(
                title: Text('Nenhuma alteração administrativa registrada.'),
              ),
            if (!loading && (hasMore && entries.isNotEmpty || error != null))
              TextButton(
                onPressed: load,
                child: Text(
                  error == null ? 'Carregar mais' : 'Tentar novamente',
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
