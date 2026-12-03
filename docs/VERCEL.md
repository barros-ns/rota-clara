# Publicação na Vercel

## Usando um repositório GitHub próprio

1. Envie as pastas deste projeto para um repositório novo na sua conta. O Atlas One é a referência de estrutura.
2. Na Vercel, abra **Add New → Project** e importe o novo repositório.
3. Selecione **Other** em Framework Preset e **mobile** em Root Directory. O `mobile/vercel.json` já configura os comandos e o diretório do build.
4. Configure `SUPABASE_URL` como `https://SEU_PROJETO.supabase.co` e `SUPABASE_PUBLISHABLE_KEY` com a chave publicável do projeto em Supabase → Settings → API Keys. Use as variáveis também em Preview se desejar validar por lá.
5. Clique em **Deploy** e espere o status **Ready**. Copie o domínio principal HTTPS.
6. Em Supabase → Authentication → URL Configuration, defina **Site URL** com esse domínio. Para confirmação local, adicione `http://localhost:8080/` aos Redirect URLs, se necessário.
7. Em Supabase → Authentication → SMTP, configure um provedor SMTP para permitir que e-mails de confirmação sejam enviados aos usuários externos. Confira a confirmação e o login com uma conta real de apresentação.
8. Em um Supabase de homologação, aplique as migrações pendentes na ordem do README. Valide as cinco contas em sessões separadas, incluindo cadastro, confirmação por e-mail, foto, troca de senha, GPS em HTTPS, solicitação, avaliação e indicadores. Use a Vercel Preview com esse banco antes de publicar.

## Usando a Vercel CLI com um build pronto

Entre na conta com `npx vercel login`. Execute `npx vercel --prod` de dentro do diretório que contém os **arquivos compilados** (`index.html`, `main.dart.js`, `flutter_bootstrap.js` e pastas de assets). Se a CLI pedir Framework Preset, use **Other** com diretório de saída **.**. Em seguida, finalize os passos 6–8 acima.

## Variáveis e permissões

Só a chave **publishable** vai no build. A API exige o token de cada sessão e verifica as permissões com as políticas do PostgreSQL. Mantenha a chave secreta do projeto fora do Flutter e do repositório.

O script de build verifica com Node.js o formato da chave antes de executar o Flutter. Ele aceita a chave publicável e a chave `anon` legada, e rejeita chaves privilegiadas sem imprimir o valor. Para um build manual, é possível rodar `node scripts/check-supabase-client-key.mjs` a partir de `mobile/` com a variável de ambiente definida. [Tipos de chaves do Supabase](https://supabase.com/docs/guides/getting-started/migrating-to-new-api-keys).

Se o SMTP ainda estiver pendente no dia da apresentação, crie uma conta de demonstração em **Authentication → Users → Add user → Create new user**, usando um e-mail sob seu controle, uma senha exclusiva e **Auto Confirm User**. Esse caminho permite demonstrar login e operações enquanto você configura os e-mails do cadastro público.

## Build e verificação da Etapa 7

A partir de `mobile/`, use o script `scripts/vercel-build.sh` com `SUPABASE_URL` e `SUPABASE_PUBLISHABLE_KEY` do ambiente autorizado. A chave publicável e a URL são incorporadas na compilação. O ZIP do build Web de validação usa parâmetros fictícios e serve para conferir o carregamento e os recursos visuais. Recompile com os parâmetros autorizados para conectar ao Supabase.

Após servir o build em localhost ou HTTPS, confira favicon, título, manifesto, ícones e o aparecimento da tela inicial antes do primeiro quadro Flutter. O favicon usa `?v=brand1` para invalidar a referência anterior. As demais imagens usam novos nomes. A instalação PWA depende do navegador e da plataforma.
