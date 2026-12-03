# WidgetTree

```text
RotaClara
└── MaterialApp
    └── SessionGate
        └── StreamBuilder<AuthState>
            └── Navigator
                ├── AuthPage → Scaffold → SafeArea → ScrollView → Card → Form
                │   ├── TextFormField (nome no cadastro, e-mail e senha)
                │   └── Botões de entrada, cadastro e troca de modo
                └── Workspace → Scaffold
                    ├── AppBar (atualização e notificações do cliente)
                    ├── ListView
                    │   ├── ClientDashboard → cabeçalho, grupos de indicadores e DeliverySummaryCard
                    │   ├── Dashboard → cartões, modalidades e lista de atenção
                    │   │   └── Visão gerencial (supervisor) → SupervisorDashboard
                    │   ├── Entregas / Rastreamento → DeliveryBrowser
                    │   ├── Serviços → ServicesHub → dois cards de acesso
                    │   └── ProfilePage → cards de apresentação, informações e segurança
                    ├── NavigationBar → Painel, Entregas, Perfil e Serviços quando permitido
                    └── FloatingActionButton (despachante e supervisor) → DeliveryForm → AlertDialog → Form
```

Administradores ativos usam AdminWorkspace com Gerenciamento como aba inicial e Perfil como segunda aba. A primeira incorpora AdminPage, com busca, filtros, totais por cargo, paginação, alteração de acesso e auditoria. A segunda reutiliza ProfilePage. Contas inativas veem o aviso e podem sair. O Workspace consulta o acesso no servidor antes de escolher o ambiente.

```text
Serviços
├── RequestsPage → FutureBuilder → filtros e ListTiles
│   └── RequestDetail → ProgressTimeline, histórico, RequestForm e RequestDecisionDialog
└── SupportPage → filtros e lista
    └── TicketDetail → histórico, formulário de resposta e detalhes da entrega

Notificações → NotificationPage → feed paginado → solicitação, entrega ou chamado

DeliveryList → DeliveryDetail → Scaffold → ListView
├── Card → StatusBadge, origem, destino, prazo, modalidade, responsável e ações
├── ProgressTimeline → etapas operacionais
├── HistoryView → FutureBuilder → eventos e resolução de ocorrência pela equipe
├── ReceiptPanel → FutureBuilder → confirmação ou contestação
│   └── ReviewPanel → FutureBuilder → nota/data/comentário ou diálogo de avaliação
└── TrackingPage → resumo, precisão, horário e controles de localização
    ├── DeliveryMap → FlutterMap → TileLayer + PolylineLayer + MarkerLayer
    └── TrackingPlanDialog → Form de coordenadas, pontos e previsão
```

```text
ProfilePage → Column
├── Card de apresentação → banner, CircleAvatar, nome, cargo, situação e data
├── Card de informações pessoais → ListTiles somente leitura
├── Editar perfil → página dedicada ou diálogo conforme a largura
│   └── Form compartilhado → avatar, nome, e-mail e cargo somente leitura
├── Segurança da conta → AlertDialog → senha atual, nova e confirmação
└── Sair da conta

SupervisorDashboard → Scaffold → FutureBuilder → ListView
├── Cards → pontualidade, solicitações, atendimento e satisfação
├── ListTile → entrega atrasada ou com ocorrência aberta → DeliveryDetail
└── ListTiles → desempenho por modalidade e por responsável
```

O Workspace do motorista lista apenas suas atribuições e consulta novamente a entrega antes de abrir os detalhes. Avanço e ocorrência dependem da atribuição. O botão de criação fica na área de entregas da equipe operacional.


```text
ClientDashboard → Column
├── Card de cabeçalho → título e ações de solicitação e acompanhamento
├── Visão geral das entregas → LayoutBuilder → Wrap de cinco indicadores
├── Atenção e desempenho → LayoutBuilder → Wrap de dois indicadores
└── Entregas recentes → DeliverySummaryCard → detalhes da entrega
```

Os cards usam a largura disponível e a escala de texto. A lista de entregas recentes reutiliza os ícones de modalidade e os indicadores de situação. O Workspace mantém o carregamento e as ações de navegação.

```text
DeliveryBrowser → Column
├── Cabeçalho → título por perfil e descrição
├── Card → TextField, limpar busca, filtros e contador de filtros ativos
│   ├── Scrollbar → SingleChildScrollView horizontal → ChoiceChips de situação
│   └── Modalidade → painel integrado ou BottomSheet conforme a largura
└── Resultados → contador, estados de carregamento, vazio e erro
    └── DeliverySummaryCard → detalhes existentes
```

O Workspace fornece as entregas e mantém o estado dos filtros, a navegação para detalhes e as permissões. O card de resultado reutiliza o resumo do painel do cliente com origem, identificação e destaque histórico de atraso na listagem.

```text
ServicesHub → Column
├── Cabeçalho → título e descrição
└── LayoutBuilder → Row com altura compartilhada ou Column
    ├── Card de solicitações → InkWell, ícone, texto, FutureBuilder, botão → RequestsPage
    └── Card de atendimento → InkWell, ícone, texto, FutureBuilder, botão → SupportPage
```

As descrições e contagens são determinadas pelo perfil ativo. A consulta usa os recursos de solicitações e chamados já acessíveis pela sessão.

```text
AdminWorkspace → Scaffold
├── AppBar → símbolo Rota Clara, identificação Administrador e atualizar acesso
├── NavigationBar → Gerenciamento e Perfil
└── ListView
    ├── AdminPage → busca, filtros e FutureBuilder
    │   ├── Wrap → cards de total e cargos
    │   ├── Table ou cards → usuários e menu de ações
    │   └── Diálogo de acesso → confirmação → RPC administrativa
    └── ProfilePage → perfil compartilhado da Etapa 1
```

```text
Inicialização da plataforma
├── Android → LaunchTheme → símbolo e nome
└── Web → index.html → splash HTML → primeiro quadro Flutter

RotaClara → MaterialApp
├── Inicialização do Supabase → BrandSplash → RotaClaraSymbol
├── Falha na inicialização → EmptyNotice
└── SessionGate → AuthPage ou Workspace
    └── Cabeçalhos de login, operação e administração → RotaClaraSymbol
```

A plataforma exibe a abertura enquanto o Flutter carrega. O widget BrandSplash cobre a inicialização no Flutter. O primeiro quadro remove a abertura HTML e o término da inicialização encaminha a sessão para a tela adequada.
