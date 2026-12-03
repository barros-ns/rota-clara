# Relatório da Etapa 7 do Rota Clara

A Etapa 7 aplica a identidade visual aos cabeçalhos, à instalação e à abertura em Android e Flutter Web. O símbolo vem do widget do cabeçalho com CircleAvatar e o glifo `Icons.route`. A exportação usa o Flutter na versão 3.41.4 e mantém o verde-limão `#d5f481`, a cor do glifo `#142925` e a relação de 24 para 38 entre o ícone e o círculo do cabeçalho. O login e os cinco perfis usam a implementação compartilhada.

| Área | Alteração da Etapa 7 |
| --- | --- |
| Flutter | `RotaClaraSymbol` compartilhado e `BrandSplash` durante a inicialização. |
| Android | PNG para as cinco densidades, ícone adaptativo a partir da API 26, tema de abertura legado e recursos da Splash Screen a partir da API 31. |
| Web | Favicon de 32 px, ícone de toque de 180 px, PNGs de 192 e 512 px no manifesto, versões com margem para máscara e abertura HTML até o primeiro quadro. |
| Documentação | WidgetTree, README, guia de build e publicação, planejamento e progresso das sete etapas. |

O PNG mestre de 1024 px e os PNGs por plataforma são regenerados pelo teste de exportação. As margens reservam espaço para os recortes do launcher e do navegador. A abertura Flutter acompanha o estado real da inicialização.

Referências de implementação. [Ícones adaptativos no Android](https://developer.android.com/develop/ui/views/launch/icon_design_adaptive), [Splash Screen no Android](https://developer.android.com/develop/ui/views/launch/splash-screen) e [inicialização Flutter Web](https://docs.flutter.dev/platform-integration/web/initialization).

## Revisão das sete etapas

| Etapa | Cobertura conferida |
| --- | --- |
| 1 · Perfil | Perfil nos cinco cargos. Edição em página no mobile e em modal no desktop. Regressões de descarte, salvamento e troca de senha. |
| 2 · Motorista | Lista e operações limitadas às atribuições. Criação restrita a despachante e supervisor. Regressão de autorização e reatribuição no PostgreSQL isolado. |
| 3 · Painel do cliente | Grupos de indicadores, ausência de dados, atalhos, abertura das entregas recentes e escala de texto. |
| 4 · Entregas e Rastreamento | Busca, filtros, contagem de resultados, estados da consulta e abertura de detalhes. |
| 5 · Serviços | Layout em uma ou duas colunas, contagens por perfil, falha parcial e navegação para as duas rotas. |
| 6 · Administração | Gerenciamento inicial, aba Perfil, tabela e cards, filtros, confirmação, auditoria e perda de acesso de conta inativa. |
| 7 · Branding | Exportação do símbolo a partir do cabeçalho, splash, assets Android, manifesto, favicon e inicialização Web. |

Os testes de interface usam respostas da API controladas. As verificações SQL simulam a identidade e os recursos de armazenamento num PostgreSQL isolado. A versão pública permanece em `1.0.0+1` e o pacote Android é `br.com.rotaclara.rota_clara`.

## Testes e build Web

| Verificação | Resultado |
| --- | --- |
| `flutter analyze --no-pub` | Concluído sem apontamentos. |
| `flutter test --no-pub` | 64 testes passaram na VM. |
| `flutter test --platform chrome --no-pub` | 64 testes passaram em Chromium. |
| Responsividade | A suíte cobre larguras de 360, 390, 768, 1024, 1440 e 1920 px. |
| Banco de dados | Aplicação da estrutura em PostgreSQL isolado e sete scripts de verificação executados com sucesso. |
| Assets | 33 PNGs conferidos quanto a dimensões e cores, com verificação de margem para máscara nos ícones Web. |
| `flutter build web --release` | Compilação concluída. O log registra aviso sobre a fonte CupertinoIcons. |
| Build Web no Chromium | Abertura, primeiro quadro Flutter, login, título, favicon e manifesto conferidos em 390 e 1440 px. A consulta de instalabilidade do Chromium retornou zero erros. |
| `flutter build apk --release --target-platform android-arm64` | APK de validação compilado. AAPT2 conferiu o nome, o identificador e os recursos de abertura e instalação. `apksigner` confirmou a assinatura de debug. O APK contém o executável Flutter para ARM64. |

O pacote `Rota_Clara_Web_Validacao_Etapa_7.zip` usa parâmetros fictícios do Supabase. Ele serve para reproduzir a validação de inicialização e branding. Gere um novo build com a URL e a chave publicável do ambiente de destino conforme o [guia da Vercel](VERCEL.md) para habilitar autenticação e operações da API. SHA-256 do pacote validado: `bae55fdecb7c9fcaa91f2d64c4c51f92df9c05ab4ded9cdb977dadb9c5571f91`.

Para reproduzir o teste Web, extraia o ZIP e execute `python -m http.server 8080` na raiz extraída. Abra `http://localhost:8080`. O Flutter Web continua carregando a fonte Roboto padrão de `fonts.gstatic.com` neste build.

## Preparação do Android

O ambiente usado para o build tem JDK 21 com `javac`, plataformas SDK 35 e 36, NDK `28.2.13676358` e CMake `3.22.1`. A API 35 atende aos plugins `jni` e `jni_flutter`.

O pacote `Rota_Clara_Android_Validacao_Etapa_7.zip` contém o APK de validação ARM64 com parâmetros fictícios do Supabase. SHA-256 do ZIP: `e5a45d60e3e728f4184ff8e798a975b9a41a4cbf43a527c4fbc20391b0b0da44`.

Com o Android SDK configurado, rode o comando abaixo a partir de `mobile/` com as variáveis do ambiente autorizado.

```bash
flutter build apk --release \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_PUBLISHABLE_KEY="$SUPABASE_PUBLISHABLE_KEY"
```

O build de release ainda usa a chave de debug prevista pelo projeto. Para distribuição em loja, configure a assinatura própria e use `flutter build appbundle --release` com as mesmas variáveis.

## Limitações da validação

- Os testes usaram respostas controladas e banco isolado. A homologação com Supabase, SMTP, armazenamento e contas reais depende de um ambiente autorizado.
- Os alvos versionados no projeto são Web e Android. A instalação do PWA e a abertura Android em aparelho físico ficaram fora da execução local.
- Os 17 arquivos SQL coincidem com a Etapa 6. Nenhuma migração, alteração em dados remotos ou publicação foi realizada.
