import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/brand.dart';
import '../core/ui.dart';
import '../data/repositories/client_repository.dart';
import '../data/repositories/request_repository.dart';
import '../features/cliente/client_dashboard.dart';
import '../features/cliente/notification_page.dart';
import '../features/cliente/support_page.dart';
import '../features/solicitacoes/request_form.dart';
import '../data/repositories/admin_repository.dart';
import '../features/admin/admin_workspace.dart';
import '../data/repositories/delivery_repository.dart';
import '../features/entregas/delivery_detail.dart';
import '../features/entregas/delivery_form.dart';
import '../features/entregas/delivery_browser.dart';
import '../features/painel/dashboard.dart';
import '../features/perfil/profile_page.dart';
import '../features/solicitacoes/requests_page.dart';
import '../features/supervisor/supervisor_dashboard.dart';
import '../features/servicos/services_hub.dart';
import '../models/delivery.dart';

class Workspace extends StatefulWidget {
  const Workspace({super.key});
  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> {
  final repository = DeliveryRepository(Supabase.instance.client);
  late final clientRepository = ClientRepository(repository.client);
  late Timer timer;
  Map<String, dynamic>? clientMetrics;
  List<Delivery> recentDeliveries = [];
  Map<String, dynamic>? profile;
  List<Delivery> deliveries = [];
  int page = 0;
  int nameRevision = 0;
  bool loading = true;
  bool fetching = false;
  String? error;
  String status = 'todas', query = '';
  TransportMode? mode;
  final search = TextEditingController();

  bool canAccessServices(Object? role) =>
      const {'cliente', 'despachante', 'supervisor'}.contains(role);

  bool get canCreateDelivery =>
      profile?['is_active'] != false &&
      const {'despachante', 'supervisor'}.contains(profile?['role']);

  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 15), (tick) {
      setState(() {});
      if (tick.tick % 4 == 0 &&
          profile?['role'] == 'cliente' &&
          ModalRoute.of(context)?.isCurrent == true) {
        unawaited(load());
      }
    });
  }

  @override
  void dispose() {
    timer.cancel();
    search.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (fetching) return;
    final requestedNameRevision = nameRevision;
    setState(() {
      fetching = true;
      error = null;
    });
    try {
      final p = await repository.profile();
      if (!mounted) return;
      final previousProfile = profile;
      final restricted =
          p['is_active'] == false || p['role'] == 'administrador';
      final accessChanged =
          previousProfile?['role'] != p['role'] ||
          previousProfile?['is_active'] != p['is_active'];
      setState(() {
        profile = requestedNameRevision == nameRevision
            ? p
            : {...p, 'name': previousProfile!['name']};
        if (accessChanged) {
          page = 0;
          deliveries = [];
          recentDeliveries = [];
          clientMetrics = null;
        }
        loading = false;
      });
      if (restricted) return;
      final list = await repository.deliveries();
      if (!mounted) return;
      setState(() {
        deliveries = p['role'] == 'motorista'
            ? list
                  .where(
                    (d) => d.driverId == repository.client.auth.currentUser?.id,
                  )
                  .toList()
            : list;
      });
      if (p['role'] == 'cliente') {
        final (metrics, recent) = await (
          clientRepository.dashboard(),
          clientRepository.recentDeliveries(),
        ).wait;
        if (mounted) {
          setState(() {
            clientMetrics = metrics;
            recentDeliveries = recent;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          error = messageFor(e);
        });
      }
    } finally {
      if (mounted) setState(() => fetching = false);
    }
  }

  void filter(String value) {
    setState(() {
      status = value;
      mode = null;
      query = '';
      search.clear();
      page = 1;
    });
  }

  Future<void> open(Delivery delivery) async {
    final current = profile;
    if (current == null || current['is_active'] == false) return;
    final role = current['role'] as String;
    if (role == 'motorista') {
      try {
        final assigned = await repository.find(delivery.id);
        if (!mounted) return;
        if (assigned == null ||
            assigned.driverId != repository.client.auth.currentUser?.id) {
          notifyUser(context, 'Entrega indisponível.');
          await load();
          return;
        }
        delivery = assigned;
      } catch (e) {
        if (mounted) notifyUser(context, messageFor(e));
        return;
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DeliveryDetail(delivery, repository, role),
      ),
    );
    if (mounted) await load();
  }

  Future<void> openDeliveryById(String id) async {
    final delivery = await repository.find(id);
    if (!mounted) return;
    if (delivery == null) {
      notifyUser(context, 'Entrega indisponível.');
    } else {
      await open(delivery);
    }
  }

  Future<void> openRequests() async {
    final role = profile!['role'] as String;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => RequestsPage(repository, role)),
    );
    if (mounted) await load();
  }

  Future<void> newRequest() async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => RequestForm(RequestRepository(repository.client)),
    );
    if (!mounted || saved != true) return;
    notifyUser(context, 'Solicitação enviada.');
    await load();
  }

  Future<void> openSupport() async {
    final role = profile!['role'] as String;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            SupportPage(clientRepository, role, openDelivery: openDeliveryById),
      ),
    );
    if (mounted && role == 'cliente') await load();
  }

  Future<void> openNotification(Map<String, dynamic> item) async {
    if (item['ticket_id'] case final String ticketId) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TicketDetail(
            clientRepository,
            'cliente',
            ticketId,
            openDelivery: openDeliveryById,
          ),
        ),
      );
    } else if (item['delivery_id'] case final String deliveryId) {
      await openDeliveryById(deliveryId);
    } else if (item['request_id'] case final String requestId) {
      final requests = RequestRepository(repository.client);
      final request = await requests.find(requestId);
      if (!mounted) return;
      if (request == null) {
        notifyUser(context, 'Solicitação indisponível.');
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              RequestDetail(requests, repository, request, 'cliente'),
        ),
      );
    }
  }

  Future<void> openNotifications() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NotificationPage(clientRepository, openNotification),
      ),
    );
    if (mounted) await load();
  }

  Future<void> create() async {
    if (!canCreateDelivery) return;
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DeliveryForm(repository),
    );
    if (!mounted || created != true) return;
    filter('todas');
    notifyUser(context, 'Entrega cadastrada.');
    await load();
  }

  void updateOwnName(String name) {
    setState(() {
      nameRevision++;
      profile = {...profile!, 'name': name};
    });
  }

  Future<void> openSupervisor() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SupervisorDashboard(
        repository,
        openDelivery: openDeliveryById,
        openRequests: openRequests,
        openSupport: openSupport,
      ),
    ),
  );

  Widget _restrictedWorkspace(Map<String, dynamic> current) {
    final active = current['is_active'] != false;
    if (active) {
      return AdminWorkspace(
        profile: current,
        repository: AdminRepository(repository.client),
        onRefresh: load,
        onNameChanged: updateOwnName,
        refreshing: fetching,
        error: error,
      );
    }
    return Scaffold(
      appBar: AppBar(
        leading: const Padding(
          padding: EdgeInsets.all(9),
          child: RotaClaraSymbol(),
        ),
        title: const Text('Rota Clara'),
        actions: [
          IconButton(
            tooltip: 'Atualizar acesso',
            onPressed: fetching ? null : load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (!active)
                const ListTile(
                  title: Text('Acesso desativado'),
                  subtitle: Text(
                    'Entre em contato com um administrador para reativar sua conta.',
                  ),
                ),
              if (error case final message?) Text(message),
              const SizedBox(height: 12),
              ProfilePage(current, onNameChanged: updateOwnName),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = profile;
    final showServices = canAccessServices(current?['role']);
    if (current != null &&
        (current['is_active'] == false || current['role'] == 'administrador')) {
      return _restrictedWorkspace(current);
    }
    return Scaffold(
      appBar: AppBar(
        leading: const Padding(
          padding: EdgeInsets.all(9),
          child: RotaClaraSymbol(),
        ),
        title: const Text(
          'Rota Clara',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Atualizar entregas',
            onPressed: fetching ? null : load,
            icon: const Icon(Icons.refresh),
          ),
          if (current?['role'] == 'cliente')
            IconButton(
              tooltip: 'Notificações',
              onPressed: openNotifications,
              icon: Badge.count(
                count: (clientMetrics?['unread'] as int?) ?? 0,
                isLabelVisible: ((clientMetrics?['unread'] as int?) ?? 0) > 0,
                child: const Icon(Icons.notifications_outlined),
              ),
            ),
          if (current == null)
            IconButton(
              tooltip: 'Sair',
              onPressed: () async {
                try {
                  await repository.client.auth.signOut();
                } catch (e) {
                  if (context.mounted) notifyUser(context, messageFor(e));
                }
              },
              icon: const Icon(Icons.logout),
            ),
        ],
      ),
      floatingActionButton: canCreateDelivery && page == 1
          ? FloatingActionButton.extended(
              onPressed: create,
              label: const Text('Nova entrega'),
              icon: const Icon(Icons.add),
            )
          : null,
      bottomNavigationBar: current == null
          ? null
          : NavigationBar(
              selectedIndex: page,
              onDestinationSelected: (value) => setState(() => page = value),
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  label: 'Painel',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.local_shipping_outlined),
                  label: 'Entregas',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  label: 'Perfil',
                ),
                if (showServices)
                  const NavigationDestination(
                    icon: Icon(Icons.miscellaneous_services_outlined),
                    selectedIcon: Icon(Icons.miscellaneous_services),
                    label: 'Serviços',
                  ),
              ],
            ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: ListView(
                  key: ValueKey(page),
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 94),
                  children: [
                    if (fetching && (page != 1 || current == null))
                      const LinearProgressIndicator(),
                    if (error case final text?
                        when page != 1 || current == null)
                      Card(
                        child: ListTile(
                          title: Text(text),
                          trailing: TextButton(
                            onPressed: load,
                            child: const Text('Tentar novamente'),
                          ),
                        ),
                      ),
                    if (current != null)
                      switch (page) {
                        0 =>
                          current['role'] == 'cliente'
                              ? ClientDashboard(
                                  metrics: clientMetrics,
                                  recent: recentDeliveries,
                                  loading: fetching,
                                  newRequest: newRequest,
                                  tracking: () => filter('todas'),
                                  open: open,
                                )
                              : Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (current['role'] == 'supervisor')
                                      Card(
                                        child: ListTile(
                                          leading: const Icon(
                                            Icons.insights_outlined,
                                          ),
                                          title: const Text('Visão gerencial'),
                                          trailing: const Icon(
                                            Icons.chevron_right,
                                          ),
                                          onTap: openSupervisor,
                                        ),
                                      ),
                                    Dashboard(deliveries, open, filter),
                                  ],
                                ),
                        1 => DeliveryBrowser(
                          isClient: current['role'] == 'cliente',
                          deliveries: deliveries,
                          search: search,
                          query: query,
                          status: status,
                          mode: mode,
                          loading: fetching,
                          error: error,
                          onSearch: (text) =>
                              setState(() => query = text.trim().toLowerCase()),
                          onStatus: (value) => setState(() => status = value),
                          onMode: (value) => setState(() => mode = value),
                          onClearFilters: () => setState(() {
                            status = 'todas';
                            mode = null;
                          }),
                          onOpen: open,
                          onRetry: load,
                        ),
                        3 when showServices => ServicesHub(
                          role: current['role'] as String,
                          userId: current['id'] as String,
                          requests: RequestRepository(repository.client),
                          clients: clientRepository,
                          openRequests: openRequests,
                          openSupport: openSupport,
                        ),
                        _ => ProfilePage(current, onNameChanged: updateOwnName),
                      },
                  ],
                ),
              ),
            ),
    );
  }
}
