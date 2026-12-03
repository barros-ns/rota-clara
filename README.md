# Rota Clara

MVP de acompanhamento de entregas em Flutter, com Supabase Auth, API REST/RPC e PostgreSQL remoto.

| Pasta | Conteúdo |
| --- | --- |
| `mobile/` | Flutter, componentes, telas e configuração de build Vercel |
| `backend/` | Contrato da API e regras das operações |
| `database/` | Migração e verificação transacional |
| `docs/` | WidgetTree e roteiro de publicação |

## Executar

Instale o Flutter 3.41.4. Na pasta `mobile`, rode `flutter pub get` e depois:

```bash
flutter run -d chrome --web-port 8080 \
  --dart-define=SUPABASE_URL=https://SEU_PROJETO.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=SUA_CHAVE_PUBLICAVEL
```

Use a chave **publishable** em Project Settings → API Keys do Supabase. Para usar outro projeto Supabase, aplique as migrações na ordem indicada em Administração e acesso e ajuste os valores.

## Demonstrar o fluxo integrado

1. Cadastre e confirme contas de demonstração. O cadastro público usa o papel Motorista. Um administrador ativo atribui os demais papéis na aba **Gerenciamento**.
2. Como cliente, solicite transporte em **Serviços → Solicitações de transporte**. Como despachante, analise a solicitação e aprove com prazo futuro e um responsável ativo.
3. Como responsável, avance por **Em preparação**, **Carregado** e **Em rota**. Registre a localização em uma entrega com plano de rastreamento e adicione uma ocorrência.
4. Como supervisor, compare os indicadores em **Painel → Visão gerencial**, abra a entrega e resolva a ocorrência pelo histórico.
5. Como responsável, finalize a entrega. Como cliente, confira as notificações, a timeline e confirme o recebimento. Depois, registre uma avaliação. Para demonstrar contestação, use outra entrega concluída.
6. Volte à visão gerencial e confira a satisfação consolidada. Use as abas de entregas e serviços para testar filtros, busca e atendimento.

| Perfil ativo | Escopo de entregas | Ações no processo |
| --- | --- | --- |
| Motorista | Atribuídas ao perfil | Avançar entregas atribuídas, registrar ocorrência e compartilhar GPS em entrega ativa |
| Despachante | Operação inteira | Decidir solicitações, operar entregas, editar prazo e plano geográfico, resolver ocorrências e atender chamados |
| Supervisor | Operação inteira | Ações de despachante, reatribuição de responsável e indicadores gerenciais |
| Cliente interno | Vinculadas ao perfil | Solicitar transporte, rastrear, abrir chamados, confirmar ou contestar e avaliar após confirmar |
| Administrador | Área administrativa | Gerenciar cargos e ativação, consultar usuários e auditoria |

Todos os perfis ativos podem editar o cadastro pessoal. Contas inativas veem os dados básicos da própria conta e a opção de sair. Uma entrega ativa passa a ser destacada automaticamente quando o prazo vence.

Veja [publicação na Vercel](docs/VERCEL.md), [API](backend/README.md), [WidgetTree](docs/WIDGET_TREE.md) e [relatório final](RELATORIO_FINAL.md).

## Administração e acesso

Em um banco novo, aplique `database/schema.sql`, `database/reassign_delivery.sql`, `database/admin_security.sql`, `database/logistics_flow.sql`, `database/client_experience.sql`, `database/geographic_tracking.sql`, `database/final_experience.sql` e `database/driver_permissions.sql` nessa ordem. Em um banco existente, aplique somente as migrações pendentes. Com uma conta confirmada, edite o UUID em `database/bootstrap_admin.sql` e execute por um proprietário do banco. O administrador inicial usa **Gerenciamento** para atribuir cargos a outras contas cadastradas.

Clientes só acessam entregas vinculadas ao seu perfil. Entregas antigas sem vínculo continuam acessíveis aos perfis operacionais conforme suas permissões. A aprovação de uma solicitação cria a entrega já vinculada à conta que a solicitou.

O plano e o estado da expansão estão em `IMPLEMENTATION_PLAN.md` e `IMPLEMENTATION_PROGRESS.md`.

## Ambiente administrativo

O administrador ativo inicia na aba **Gerenciamento**, com busca por nome ou e-mail, filtros por cargo e situação, distribuição global por cargo, paginação e auditoria. Os registros aparecem em tabela nas telas largas e em cards nas telas compactas. Abra uma conta ou o menu de ações para consultar os dados e alterar o acesso mediante confirmação.

A aba **Perfil** usa a tela pessoal compartilhada, com edição responsiva e alteração de senha. O botão de atualização consulta novamente o acesso e a lista. Os indicadores usam os totais por cargo retornados pela API. Criação de contas, convites e totais globais por situação ainda dependem de funcionalidades de backend futuras.

## Fluxo logístico

- **Cliente interno** abre **Serviços → Solicitações de transporte** pela barra principal. Preenche carga, endereços, modalidade, destinatário e prazo desejado. Pode editar ou cancelar enquanto estiver aguardando decisão.
- **Despachante e supervisor** abrem a mesma área para analisar solicitações. A aprovação exige responsável ativo, identificação de transporte e prazo operacional. A rejeição exige justificativa.
- A aprovação cria uma entrega vinculada à solicitação e à conta do cliente. O responsável avança por **Pendente de preparação → Em preparação → Carregado → Em rota → Entregue**.
- Os detalhes exibem as etapas, os eventos com ator, data e observações e os atrasos ativos ou históricos. As entregas diretas e a reatribuição de responsável continuam disponíveis.
- A criação direta fica com despachante e supervisor. O motorista vê e opera apenas suas atribuições e deve registrar **Em preparação** antes de **Carregado**, inclusive nas entregas diretas.
- O filtro de modalidade fica em **Entregas**. O painel mostra volume, atrasos ativos e conclusões fora do prazo por modalidade. A opção **Pombo-correio** é demonstrativa.

Para testar em um banco isolado após as migrações, execute `database/verify_logistics_flow.sql`. O teste abre uma transação com contas e entregas fictícias e termina com rollback.

## Experiência do cliente

- **Painel** reúne os atalhos **Solicitar transporte** e **Acompanhar entregas**. Os cards se ajustam à largura e se dividem em visão geral e atenção e desempenho. O percentual no prazo usa as conclusões com horário e prazo registrados e aparece como **Sem dados** quando faltam referências. As entregas recentes mostram destino, modalidade, código, prazo e situação, com acesso aos detalhes.
- **Entregas** e **Rastreamento** compartilham a busca por origem, destino, identificação ou código. O cabeçalho mostra a quantidade de resultados. Use os chips para filtrar por situação e **Filtros** para escolher a modalidade. Em telas estreitas, os chips rolam na horizontal e o filtro abre num painel inferior. Os cards abrem os detalhes, com timeline e acesso a **Ver mapa de rastreamento**. O cliente continua vendo apenas as entregas vinculadas à sua conta.
- **Notificações** tem avisos internos persistentes e contador de não lidas. Para registrar atrasos, a aplicação sincroniza o painel do cliente ao abrir, ao atualizar e periodicamente enquanto o Workspace do cliente está visível. Não exige push ou serviço de envio.
- **Atendimento da entrega** permite ao cliente abrir um chamado com categoria e descrição. A equipe responde e gerencia a situação em **Serviços → Central de atendimento**, na barra principal.
- **Recebimento** fica nos detalhes após a conclusão operacional. O cliente confirma ou contesta com observações. Uma contestação abre chamado e preserva a situação operacional e o histórico.
- **Alterar prazo** nos detalhes permite que despachantes e supervisores ajustem um prazo ativo, com motivo auditado e aviso para o cliente vinculado.

A verificação SQL desta etapa está em `database/verify_client_experience.sql`. Execute em ambiente isolado após a migração. A validação usa dados fictícios em uma transação revertida ao final.

## Central de Serviços

A aba **Serviços** organiza os acessos às solicitações e ao atendimento. Os cards ficam lado a lado em telas largas e empilhados em telas compactas. Clique no card ou no botão para abrir o serviço.

O cliente vê o total das próprias solicitações e os chamados próprios com status **Aberto**. Despachante e supervisor veem as solicitações sem decisão e os chamados ativos da operação. As contagens usam as consultas existentes e são atualizadas ao voltar da rota correspondente. Quando uma consulta falha, seu indicador fica oculto e o acesso segue disponível.

## Rastreamento geográfico

1. Nos detalhes da entrega, selecione **Ver mapa de rastreamento**.
2. Despachantes e supervisores podem usar **Editar plano de rastreamento** para registrar latitude e longitude verificadas de origem e destino. Opcionalmente, informam pontos de passagem próprios da modalidade e uma previsão operacional de chegada. Use ponto decimal e um par de coordenadas por linha.
3. O responsável pode enviar a posição do dispositivo uma vez ou compartilhar a cada 30 segundos enquanto a tela estiver em primeiro plano e a entrega estiver ativa. O cliente vinculado e a equipe veem a última posição e seu horário. O botão **Centralizar localização atual** move a câmera até o ponto.
4. Em rota, a distância restante só aparece quando há um trajeto informado e GPS recente, preciso e próximo do traçado. A previsão só aparece quando foi informada pela operação e ainda está no futuro. A modalidade **Pombo-correio** é demonstrativa e não coleta GPS.

O mapa usa Flutter Map com tiles do OpenStreetMap e crédito visível. Ele não envia endereços a um geocodificador nem consulta serviços de roteamento. Use somente para o volume acadêmico previsto e observe a [política de tiles](https://operations.osmfoundation.org/policies/tiles/).

No navegador, teste geolocalização em HTTPS ou em localhost com um navegador que permita GPS. No Android, o manifesto inclui localização aproximada e precisa em primeiro plano. O projeto compila contra API 36 e requer JDK 17 e SDK Android instalados para gerar APK. O projeto desta entrega contém a plataforma Android e a Web.

A migração `database/geographic_tracking.sql` inclui o resumo geográfico em `supabase_realtime` se a publicação já existir. Com Realtime indisponível, a tela consulta periodicamente a API e oferece atualização manual. Teste as permissões e a persistência em banco isolado com `database/verify_geographic_tracking.sql`.

## Perfil, avaliações e supervisão

- **Perfil** mostra nome, e-mail, cargo, data de criação no Supabase Auth e tempo de cadastro. A conta ativa usa **Editar perfil** para trocar nome e foto privada. O formulário abre em uma tela dedicada abaixo de 700 px e em um diálogo a partir dessa largura. A senha fica em **Segurança da conta**. As fotos aceitas são JPEG, PNG e WebP de até 2 MB e 4096 × 4096 pixels na interface. A senha atual é conferida pelo Auth antes de definir a nova. As credenciais ficam no formulário durante a operação e seguem apenas para o Supabase Auth.
- **Detalhes → Recebimento → Avaliar serviço** aparece ao cliente vinculado após confirmar. A avaliação tem 1 a 5 estrelas e comentário opcional. O banco registra uma única avaliação por entrega com data de servidor.
- **Painel → Visão gerencial** reúne pontualidade, atrasos, desempenho por modalidade e responsável, solicitações, ocorrências, chamados e satisfação. O tempo médio usa a primeira resolução registrada. A taxa de atraso considera conclusões com prazo e horário conhecidos. A fila mostra até oito entregas priorizadas por atraso e vencimento.
- Despachantes e supervisores encerram ocorrências no **Histórico da entrega**. A resolução registra ator e horário no evento original. Ocorrências anteriores à Etapa 5 começam abertas, pois a base antiga não registrava resolução.

Para rodar os testes Flutter, use `flutter analyze` e `flutter test` a partir de `mobile/`. Para testar a Etapa 5 no banco, execute `database/verify_final_experience.sql` após as migrações em ambiente isolado. O script reverte os dados de teste. A verificação das políticas de Storage pelo SQL exercita os metadados e as permissões, enquanto o envio e a leitura de arquivos reais exigem um serviço Storage ativo.

A verificação `database/verify_driver_permissions.sql` cobre as regras da Etapa 2 de UI/UX. Execute-a após `driver_permissions.sql` em um banco isolado. Use `verify.sql` imediatamente após `schema.sql` para verificar a base original.

## Identidade visual e release

Android e Flutter Web usam o símbolo original do cabeçalho. O componente compartilhado é `mobile/lib/core/brand.dart`. Os ícones do Android, o favicon, os ícones instaláveis Web e as telas de abertura foram exportados a partir dele.

Para regenerar os PNGs, rode o comando abaixo a partir de `mobile/` com Flutter 3.41.4 e `FLUTTER_ROOT` apontando para o SDK.

```bash
flutter test tool/generate_branding_test.dart
```

As instruções do Flutter Web estão em [Publicação na Vercel](docs/VERCEL.md). A compilação Android usa o SDK e o NDK exigidos pela versão Flutter do projeto.

### APK Android de distribuição

A versão `1.0.0+1` usa o identificador `br.com.rotaclara.rota_clara`. Para futuras atualizações, preserve a chave de distribuição original e use um número de build superior ao distribuir uma nova versão.

Guarde o arquivo PKCS12 e o `key.properties` fornecidos separadamente em uma pasta privada, fora do repositório. O caminho `storeFile` é resolvido em relação à pasta do `key.properties`. Defina `ROTA_CLARA_KEY_PROPERTIES` com o caminho absoluto desse arquivo. O build de release exige uma chave de distribuição.

Em PowerShell, na pasta `mobile/`, com as variáveis públicas do Supabase configuradas, execute o comando abaixo.

```powershell
$env:ROTA_CLARA_KEY_PROPERTIES = 'C:\pasta-privada\key.properties'
$env:ORG_GRADLE_PROJECT_shrink = 'false'
flutter build apk --release --target-platform android-arm64 "--dart-define=SUPABASE_URL=$env:SUPABASE_URL" "--dart-define=SUPABASE_PUBLISHABLE_KEY=$env:SUPABASE_PUBLISHABLE_KEY"
```

O APK ARM64 destina-se à instalação direta em aparelhos compatíveis. A propriedade `shrink` desativa o R8 nesta compilação de baixo consumo de memória. Faça cópias seguras dos arquivos de assinatura. Uma versão de testes com o mesmo identificador e assinatura diferente precisa ser desinstalada antes da instalação da release. A desinstalação apaga os dados locais do aplicativo no aparelho.

Veja os resultados da revisão e as limitações em [Relatório da Etapa 7](docs/RELEASE_UI_UX.md).
