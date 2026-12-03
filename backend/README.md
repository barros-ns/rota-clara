# API Rota Clara

A Data API do Supabase expõe os recursos do PostgreSQL via REST. A camada de negócio usa funções SQL versionadas em `../database/`. O Flutter envia a chave pública na configuração do SDK e usa o JWT da sessão para autorizar operações.

| Recurso | Método | Finalidade |
| --- | --- | --- |
| `/auth/v1/signup` | POST | Cadastrar com nome, e-mail e senha |
| `/auth/v1/token?grant_type=password` | POST | Autenticar e obter sessão |
| `/rest/v1/profiles` | GET | Ler o próprio perfil |
| `/rest/v1/delivery_overview` | GET | Listar entregas autorizadas, com prazo e atraso |
| `/rest/v1/delivery_events` | GET | Listar eventos operacionais para a equipe e motorista autorizado |
| `/rest/v1/rpc/create_delivery` | POST | Criar entrega e primeiro evento |
| `/rest/v1/rpc/record_delivery_event` | POST | Avançar situação, cancelar ou registrar ocorrência |

A função de atualização bloqueia a linha durante a operação e grava o evento na mesma transação. As tabelas são somente leitura para usuários autenticados, observadas as políticas RLS. As duas funções de escrita exigem sessão e validam o perfil. Após o provisionamento do primeiro administrador, o gerenciamento de papéis segue as RPCs administrativas.

O cadastro aberto cria motoristas. No MVP, os perfis de operação abrangem a transportadora inteira. Despachante e supervisor podem criar entregas diretas e informar um motorista ativo no endpoint legado. Na aprovação de uma solicitação, a equipe informa o responsável pela entrega.

## Reatribuição de motorista

Aplique `database/reassign_delivery.sql` após o schema inicial. A função `list_reassignment_drivers` retorna nomes e IDs de motoristas apenas para supervisores. A função `reassign_delivery` recebe o ID da entrega, o motorista esperado, o novo motorista e o motivo. Ela valida o papel, bloqueia a entrega e grava a troca junto com o evento de histórico. O prazo e a situação são preservados. Um supervisor com a tela desatualizada precisa recarregar a entrega antes de gravar uma nova troca.

## API e permissões administrativas

| Perfil ativo | Entregas visíveis | Escrita operacional | Administração |
| --- | --- | --- | --- |
| Motorista | Atribuídas ao próprio usuário | Situação, ocorrências e GPS de entregas atribuídas | — |
| Despachante | Operação inteira | Criação, status, registro e resolução de ocorrências, cancelamento e atendimento | — |
| Supervisor | Operação inteira | Ações de despachante, reatribuição e visão gerencial | — |
| Cliente interno | Apenas com `client_id` igual a seu UUID | — | — |
| Administrador | — | — | Consulta e alteração de acesso, auditoria |

A Data API recebe o token do usuário. `POST /rest/v1/rpc/admin_users` pesquisa e filtra perfis, com e-mail e data de cadastro de Auth. `POST /rest/v1/rpc/admin_set_access` valida o papel ativo e a versão esperada dos dados, protege o último administrador e registra a alteração na mesma transação. `POST /rest/v1/rpc/admin_audit_events` consulta a auditoria administrativa. As listas retornam até 26 registros para uma página de 25 e detecção da próxima página.

A tabela de auditoria é acessada somente por RPC. As sessões de contas desativadas perdem autorização para entregas e para todas as RPCs operacionais e administrativas, mas podem consultar seu próprio perfil para exibir o estado da conta.

## Fluxo logístico

| Recurso | Uso |
| --- | --- |
| `GET /rest/v1/transport_requests` e `GET /rest/v1/request_events` | Solicitações e histórico, com RLS por cliente proprietário ou papel operacional |
| `POST /rest/v1/rpc/save_transport_request` | Cliente cria ou edita a própria solicitação pendente com revisão esperada |
| `POST /rest/v1/rpc/request_transport_drivers` | Despachante e supervisor consultam responsáveis ativos |
| `POST /rest/v1/rpc/decide_transport_request` | Equipe aprova ou rejeita. Cliente cancela a própria solicitação pendente |
| `POST /rest/v1/rpc/create_modal_delivery` | Despachante ou supervisor cria entrega com modalidade, origem opcional e operador opcional |
| `POST /rest/v1/rpc/record_delivery_event` | Inclui preparação e observações de mudança operacional |

A aprovação bloqueia a solicitação e grava a decisão, o vínculo e a criação da entrega na mesma transação. A restrição única em `deliveries.request_id` impede duplicação. Entregas originadas em solicitações exigem preparação antes de carregar. A partir de `driver_permissions.sql`, o motorista registra a preparação antes do carregamento também em entregas diretas. A transição legada em entregas diretas permanece disponível para despachante e supervisor.

O histórico registra data, ator e observação, com nome do ator preservado nos novos eventos. Em entregas antigas, a migração recupera o nome atual do perfil e o horário de conclusão quando existe evento de entrega. Na conclusão, o banco grava também o prazo usado para o indicador histórico. A falta de um evento antigo deixa o horário e a classificação de conclusão indeterminados.

## Experiência do cliente

| Recurso | Uso |
| --- | --- |
| `POST /rest/v1/rpc/client_dashboard` | Agrega indicadores do cliente autenticado, sincroniza atrasos e retorna o número de não lidas |
| `GET /rest/v1/client_notifications` e RPC `mark_client_notification_read` | Feed paginado e leitura persistente restrita ao dono |
| RPCs `client_delivery_history` e `client_request_history` | Timeline do cliente com eventos públicos, sem nomes ou observações internas. A justificativa de rejeição continua disponível |
| `GET /rest/v1/support_tickets` e `GET /rest/v1/support_messages` | Chamados e respostas visíveis ao cliente proprietário e à equipe ativa |
| RPCs `open_support_ticket` e `reply_support_ticket` | Abertura pelo cliente, complementos, resposta e transições pela equipe. O primeiro atendente é registrado |
| `GET /rest/v1/delivery_receipts` e RPC `record_delivery_receipt` | Recebimento em registro separado e exclusivo por entrega concluída. Contestação abre chamado na mesma transação |
| RPC `change_delivery_deadline` | Atualiza o prazo por despachante ou supervisor, verifica o prazo esperado e grava evento com motivo |

Avisos de decisão, eventos operacionais e atendimento são persistidos por gatilhos na transação que grava o evento. A chave de deduplicação usa a origem do evento. O atraso é registrado no próximo carregamento do painel ou feed do cliente, uma vez por entrega e vigência de prazo. A classificação histórica de atraso continua usando o prazo armazenado na conclusão. Contas inativas não acessam chamados, notificações ou recebimentos.

## Rastreamento geográfico

| Recurso | Uso |
| --- | --- |
| `GET /rest/v1/delivery_tracking` | Origem, destino, rota, previsão operacional e última posição. A RLS reutiliza a visibilidade da entrega. |
| RPC `save_delivery_tracking_plan` | Despachante ou supervisor atualiza a geometria declarada e a previsão, com controle de revisão. Pontos intermediários são opcionais. |
| RPC `record_delivery_location` | Responsável ativo envia coordenadas, precisão e horário da captura durante uma entrega ativa. O servidor valida limites, idade, frequência e duplicatas. |
| `delivery_location_samples` | Histórico privado de GPS. Anônimos e autenticados não recebem acesso REST direto. |

A atualização da última posição e a inserção da amostra são feitas na mesma transação, com a entrega bloqueada para evitar conflito com encerramento ou reatribuição. A reatribuição retira o ponto do responsável anterior da visualização e conserva o plano e as amostras privadas. A sincronização Realtime usa apenas a tabela de resumo, com filtro de ID e RLS. O navegador volta a consultar o banco a cada 30 segundos com a tela aberta.

## Perfil, avaliação e visão gerencial

| Recurso | Uso e autorização |
| --- | --- |
| RPC `update_own_profile_name` | Conta ativa altera somente seu nome. ID, papel, situação e data da conta ficam fora dos parâmetros. |
| Supabase Auth `POST /auth/v1/token?grant_type=password` e `PUT /auth/v1/user` | A sessão autentica novamente com senha atual e envia a nova senha somente ao Auth. O SDK envia `current_password` na atualização para projetos que o exigem no servidor. |
| Supabase Storage, bucket privado `rota-avatars` | A conta ativa lê, insere, substitui e remove somente seu objeto `<uuid>/avatar`. O bucket restringe o tipo MIME e o tamanho. O Flutter também verifica a assinatura, a decodificação e as dimensões antes de enviar. |
| `GET /rest/v1/delivery_reviews` e RPC `review_delivery` | Cliente ativo lê sua avaliação e registra nota de 1 a 5 após confirmação da entrega vinculada. A chave primária impede duplicação mesmo em requisições simultâneas. |
| RPC `resolve_delivery_occurrence` | Despachante ou supervisor resolve uma ocorrência aberta. O evento preserva a descrição e o horário original e passa a registrar a resolução e seu responsável. |
| RPC `supervisor_dashboard` | Somente supervisor ativo consulta indicadores agregados, sem dados individuais das avaliações ou comentários. |

Para exigir a senha atual também em integrações que chamem o Auth diretamente, confirme a configuração de troca de senha do projeto no Supabase durante a homologação. A Data API continua exigindo JWT e autorização no banco para os endpoints do aplicativo.

| Entidades | Relacionamentos |
| --- | --- |
| `auth.users`, `profiles`, `admin_audit` | O perfil usa o UUID da conta. A auditoria preserva ator, alvo, valores e data. |
| `transport_requests`, `request_events`, `deliveries` | O cliente possui solicitações. Cada solicitação aprovada gera no máximo uma entrega. Eventos registram a decisão. |
| `deliveries`, `delivery_events`, `delivery_tracking`, `delivery_location_samples` | A entrega possui responsável e cliente opcional. Ela tem eventos, um resumo geográfico e zero ou mais amostras privadas. Uma ocorrência pode ter uma resolução. |
| `support_tickets`, `support_messages`, `client_notifications` | O chamado pertence ao cliente e à entrega. Cada resposta mantém histórico. Notificações podem apontar para entrega, solicitação ou chamado. |
| `delivery_receipts`, `delivery_reviews` | Uma entrega pode ter um recebimento. Um recebimento confirmado pode ter uma avaliação. Uma contestação vincula o chamado gerado. |
| `storage.buckets`, `storage.objects` | `rota-avatars` possui no máximo um objeto no caminho de cada conta ativa. O acesso usa o UUID da sessão. |
