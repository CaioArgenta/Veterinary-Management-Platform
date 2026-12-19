# UniVet — plataforma de gestão veterinária

Trabalho de Conclusão de Curso de Engenharia de Software do Centro Universitário de Ourinhos (UNIFIO).

- Aplicação publicada: <https://univet-clinica.vercel.app>
- Repositório: <https://github.com/CaioArgenta/Veterinary-Management-Platform>

O UniVet organiza a rotina do estabelecimento veterinário em torno do paciente animal, conectando tutores, cadastros de animais, agenda, prontuários, vacinação e gerenciamento de funcionários.

## Arquitetura e tecnologias

- **Frontend:** React, Vite e Tailwind CSS; publicação na Vercel.
- **Backend:** Node.js e Express, com API REST; publicação no Render.
- **Dados, identidade e armazenamento:** Supabase (PostgreSQL, Auth e Storage).
- **Versionamento:** Git e GitHub.

O backend valida o token de acesso, o perfil ativo e o vínculo ao estabelecimento. Os dados operacionais são isolados por estabelecimento mediante Row Level Security (RLS); restrições compostas garantem a integridade dos vínculos entre tabelas. A agenda impede a sobreposição de horários ativos de um mesmo profissional mediante uma restrição de exclusão GiST. As permissões por módulo e ação são verificadas na API, e as operações de escrita nas tabelas operacionais também possuem políticas restritivas no banco. A leitura direta em algumas tabelas via Supabase é limitada à clínica, mas não por módulo em todas as consultas.

A auditoria registra inclusão, alteração e exclusão nas tabelas cobertas por triggers, com data, registro, estabelecimento e, quando a operação possui sessão autenticada, usuário responsável. Registros históricos sem autoria não foram preenchidos retroativamente.

O administrador é criado no cadastro do estabelecimento. Funcionários são convidados por e-mail e definem a própria senha. O administrador determina as permissões de cada integrante da equipe.

## Executar localmente (Windows)

As instruções abaixo criam uma **base local isolada**, com dados artificiais. Não dependem das credenciais do UniVet publicado. Não importar o dump em produção: ele é um esquema inicial, não uma atualização incremental ou uma restauração dos dados.

### Pré-requisitos

- Git, Node.js 24 LTS (com npm e npx) e Docker Desktop iniciado.
- Conexão à internet para baixar dependências/imagens na primeira instalação.
- Portas locais 3000, 5173 e 54320–54324 livres (e outras portas do Supabase, caso solicitadas).

### 1. Obter o projeto

```cmd
cd %USERPROFILE%\Downloads
git clone https://github.com/CaioArgenta/Veterinary-Management-Platform.git UniVet-Teste-Local
cd UniVet-Teste-Local
```

A versão com as migrações deve estar no GitHub. Antes de publicar o pacote, é possível testá-lo em uma cópia independente da pasta. Não copie arquivos .env de produção para a pasta de teste, nem vincule a cópia de teste ao projeto remoto.

### 2. Criar o banco local

Com o Docker Desktop aberto:

```cmd
npx supabase@latest start
npx supabase@latest status
```

O Supabase cria os serviços e aplica as migrações. Se for preciso recriar os dados após um teste, faça isso **somente na cópia local de teste**, sem projeto vinculado:

```cmd
npx supabase@latest db reset --local
```

Esse reset descarta os dados locais. Nunca usar `--remote`, `--linked`, `--db-url` ou `db push` para este roteiro.

### 3. Configurar o backend e o frontend

A partir da raiz do projeto:

```cmd
copy UniVet\backend\.env.example UniVet\backend\.env
copy UniVet\frontend\.env.example UniVet\frontend\.env
notepad UniVet\backend\.env
notepad UniVet\frontend\.env
```

Faça isso somente na cópia de teste e não sobrescreva um .env existente sem conferi-lo. Use as chaves geradas pelo **Supabase local**, exibidas no `status`:

| Arquivo | Variável | Valor |
|---|---|---|
| backend/.env | SUPABASE_URL | http://127.0.0.1:54321 |
| backend/.env | SUPABASE_SECRET_KEY | Secret (ou service_role) local |
| backend/.env | SUPABASE_ANON_KEY | Publishable (ou anon) local |
| backend/.env | UNIVET_WEB_URL | http://localhost:5173 |
| frontend/.env | VITE_SUPABASE_URL | http://127.0.0.1:54321 |
| frontend/.env | VITE_SUPABASE_PUBLISHABLE_KEY | Publishable (ou anon) local |
| frontend/.env | VITE_API_URL | vazio (proxy do Vite) |

Não enviar chaves secretas ao GitHub e nunca colocar a chave secret/service_role no frontend. As chaves de produção não são necessárias.

Se os dois redirecionamentos ainda estiverem fixos no endereço publicado, execute na raiz `node configurar-redirecionamentos.cjs`. O script altera apenas a URL do convite e da recuperação de senha; em produção, o convite mantém o endereço publicado por padrão.

### 4. Criar dados fictícios e testar

Na raiz:

```cmd
cd UniVet\backend
npm ci
node scripts/seed-local.js
node --test test/relacionamentos.test.js test/convites.test.js
node scripts/teste-integracao-local.js
npm run dev
```

O seed local cria duas clínicas fictícias, usuários, tutores, animais, agenda, consultas, vacinações e permissões. O script de integração usa autenticação real no Supabase local e verifica isolamento entre clínicas, bloqueio de escrita do funcionário, FK composta, duas requisições concorrentes na agenda e auditoria. Ele se recusa a executar com URL remota. Não confundir os testes com mocks com a execução real desse script.

| Conta local | E-mail | Senha local |
|---|---|---|
| Administrador A | admin.a@example.com | UniVetLocal!2026 |
| Administrador B | admin.b@example.com | UniVetLocal!2026 |
| Funcionário A (somente leitura) | funcionario.a@example.com | UniVetLocal!2026 |

As credenciais são fictícias e exclusivas da demonstração local, nunca para uso em produção. Execute o seed uma única vez por base vazia.

### 5. Iniciar o frontend

Em outra janela CMD:

```cmd
cd %USERPROFILE%\Downloads\UniVet-Teste-Local\UniVet\frontend
npm ci
npm run dev
```

- Aplicação: <http://localhost:5173>
- API de teste: <http://localhost:3000/api/teste>
- Supabase Studio: <http://127.0.0.1:54323>
- Caixa local de e-mails de teste: <http://127.0.0.1:54324>. Convites e recuperações podem ser visualizados ali, sem envio real de e-mail.

Caso não queira iniciar pela tela de cadastro, use uma conta fictícia da tabela acima. O cadastro público também pode ser exercitado com novos dados fictícios. No ambiente local, confirmação de e-mail para cadastro público está desativada; a produção mantém sua configuração independente.

Para parar os serviços, encerre os dois servidores Node com Ctrl+C e execute `npx supabase@latest stop` na raiz da cópia de teste.

## Banco de dados e migrações

- `202612190001_schema_univet.sql`: estrutura do schema public exportada em 19/12/2026, com a extensão btree_gist explicitada para instalação nova. Sem registros de produção.
- `202612190002_privilegios_univet.sql`: privilégios explícitos de instalação, mais restritos que os grants amplos do dump; o objetivo é não conceder acesso direto indevido ao banco e evitar permissões herdadas do ambiente novo. A aplicação publicada não é modificada por este pacote.
- `202612190003_storage_avatars.sql`: configuração local do bucket de avatares com acesso público por URL e escrita restrita à pasta do próprio usuário, baseada no código do frontend. O dump público não inclui as configurações/tabelas gerenciadas de Auth e Storage.
- `supabase/config.toml`: configuração exclusiva para desenvolvimento local (PostgreSQL 17, Auth, Storage e caixa de e-mail de teste).

A definição local de Storage deve ser comparada com a configuração de produção se for necessária reprodução exata. A CLI cria os serviços gerenciados; os usuários de demonstração são gerados separadamente. A exportação do schema não é backup de dados, usuários reais ou fotografias. Testes de restauração de backups reais são uma etapa distinta.

## Roadmap

Financeiro, estoque, notificações, internação e gestão de leitos, integração com WhatsApp, portal dos tutores, multiunidade, aplicativo móvel e recursos de IA são evoluções futuras, fora do MVP atual.

## Equipe

Caio Argenta de Oliveira, Elias Marques e João Padovese — Engenharia de Software, UNIFIO.
