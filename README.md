# ADMIN CBMCE — Portal de administração

Painel central do CBMCE. Login único: o mesmo e-mail e senha de administrador do Checklist
(Supabase Auth + `is_admin()`). Depois de entrar, o portal mostra os botões para cada sistema.

## Como o login único funciona
- O navegador guarda a sessão por endereço. Para o painel do Checklist reconhecer o login do portal,
  ele é servido **pelo mesmo endereço do portal**: o `vercel.json` repassa (proxy) tudo que não é
  arquivo do portal para `https://vistoria-whatsapp.vercel.app`.
- `/` = portal (login + botões). `/admin` = painel do Checklist (já logado).
- `/admin/login` redireciona para o portal. O "Sair" do Checklist também volta ao portal.
- O código do Checklist não foi alterado. O endereço antigo `vistoria-whatsapp.vercel.app/admin`
  continua funcionando, com o login próprio.

## Arquivos
- `index.html`: portal (login e botões). Lista de sistemas em `SYSTEMS`, no fim do arquivo.
- `config.js`: endereço do Supabase e chave **publicável** (`sb_publishable_...`), a mesma do Checklist.
  Nunca colocar aqui a `service_role`/chave secreta.
- `vercel.json`: redirecionamentos e o proxy para o Checklist.

## Publicar na Vercel
1. Crie um repositório (ex.: `NobreDev11/admin-cbmce`) com estes arquivos e importe na Vercel.
2. Framework Preset: **Other**. Sem build. Sem variáveis de ambiente.
3. Teste: entrar no portal → "Abrir admin do Checklist" deve abrir o painel **sem pedir login de novo**.
   Teste também salvar algo no painel (ex.: uma configuração) e o "Sair".

## Testar no computador
Abrir `index.html` direto testa só o login. O botão do Checklist só funciona publicado na Vercel.

## Ativar outros sistemas
Preencha `url` do sistema em `SYSTEMS`. SisDirso tem login próprio por enquanto.

## Escala de Serviço
O botão "Abrir Escala" abre `/escala/`, que o `vercel.json` repassa para `https://escala-cbmce.vercel.app`
(repo `NobreDev11/escala-cbmce`, pasta `C:\Projetos\web\CBMCE\Escala`). Mesmo endereço = mesmo login.
Se o endereço da Escala na Vercel for outro, ajuste a regra `/escala/:path*` no `vercel.json`.

## Página dos Usuários (`/usuarios`)
Página **pública, sem login**, para distribuir ao efetivo: `https://admin-cbmce.vercel.app/usuarios`.
Só tem links de usuário (nada administrativo). As páginas ficam em `pages.js`:
- Checklist de Vistoria → `https://vistoria-whatsapp.vercel.app/` (vistoria pública).
- Escala de Serviço → `https://escala-cbmce.vercel.app/` (pública a partir do PR #2 do `escala-cbmce`).
- SisDirso → `https://sisdirso-cbmce.vercel.app/` (login próprio com Google).

No portal, o cartão "Página dos Usuários" abre a página e tem o botão "Copiar link".

### Ativar/desativar páginas para o efetivo
Cada cartão do portal com página de usuário tem o botão **"Visível na página dos usuários"**.
Desligado = a página some de `/usuarios`. A escolha fica no Supabase, tabela `portal_pages`
(leitura pública, alteração só por administrador).

**Criar a tabela (uma vez):** Supabase → SQL Editor → colar `supabase/portal_pages.sql` → Run.
Enquanto a tabela não existir, os botões mostram "Falta criar a tabela" e a página dos usuários
mostra Checklist e SisDirso (a Escala fica oculta até ser ativada).

Para incluir uma nova página de usuário: novo bloco em `pages.js` e `userPage: "<id>"` no cartão do portal.

### Link oficial da Escala
No cartão da Escala, o responsável cola o link do PDF (Google Drive, "Qualquer pessoa com o link") e clica
em **Salvar link**. Todo o efetivo vê a escala desse link; ninguém troca pela página da Escala.
Fica em `portal_pages.link` (linha `escala`). **Uma vez:** rodar `supabase/portal_pages_link.sql` no SQL Editor.

## SisVTR (`/sisvtr`)
Dashboard da frota dentro do portal (`sisvtr.html`), com o **mesmo login** (sessão do portal + `is_admin()`).
Sem sessão → volta ao login do portal e, depois de entrar, abre o SisVTR.
- Dados: tabela `public.sisvtr_frota` no Supabase do Checklist. **Somente administradores** leem, editam e excluem (RLS `is_admin()`); nada é público.
- Estrutura: `supabase/sisvtr_frota.sql`. Os **dados** (planilha `arquivo_pronto_para_dashboard.xlsx`) não ficam no GitHub:
  são carregados uma vez pelo arquivo `sisvtr_dados_supabase.sql` (tabela + itens), guardado só no computador (pasta `SisVTR`).
- **Uma vez:** Supabase do Checklist → SQL Editor → colar `sisvtr_dados_supabase.sql` → Run (deve mostrar 1224 itens). Pode rodar de novo sem duplicar.
- **Só a 7ª CIA:** a página busca apenas `obm = '7ª CIA/1º BBM - CISP'` (constante `OBM_FIXA` em `sisvtr.html`). Para outra OBM, trocar a constante.
- **Sem valores (R$):** a página não busca nem mostra a coluna `valor` (nem cartões, nem tabela, nem edição). O valor continua guardado no banco.
- Mantido pelo chat SISVTR. O projeto antigo `NobreDev11/SisVTR` (login próprio, nunca publicado) não é usado aqui.

## Checklist - Mata Branca (`/mata-branca` e `/mata-branca-admin`)
Mesmo padrão do Checklist ABTS14: página pública para o efetivo + painel administrativo com o login do portal.
- **Página pública** `/mata-branca` (`mata-branca.html`, sem login): número do oficial, identificação, blocos com
  Conforme/Alteração e observações; gera o relatório e abre o WhatsApp. Lê o checklist da tabela `mb_config`
  e **grava cada envio** em `mb_vistorias`. Sem as tabelas (ou sem internet) usa a lista fixa `CHECKLIST` do arquivo
  e o WhatsApp funciona igual. Rascunho fica no navegador.
- **Admin** `/mata-branca-admin` (`mata-branca-admin.html`, sessão do portal + `is_admin()`): abas **Resumo**
  (por período: vistorias, alterações, por VTR, itens com mais alterações), **Vistorias** (filtros, detalhe,
  excluir, CSV) e **Checklist** (título, VTRs, perguntas, blocos e itens; salvar vale na hora para a página pública).
- **Uma vez:** Supabase do Checklist → SQL Editor → colar `supabase/mata_branca.sql` → Run. Cria `mb_config`
  (leitura pública, alteração só admin; já vem com os itens atuais) e `mb_vistorias` (envio público; ler/excluir só admin).
- Itens têm `id` fixo: renomear ou reordenar não bagunça rascunhos. Vistorias guardam o nome do item na hora do envio.
- Aparece na página dos usuários (id `mata-branca`, botão de visibilidade no cartão do portal).

## Acessos (administradores) na página principal
Seção **Acessos** no fim do portal: listar administradores, criar (senha gerada ou digitada), redefinir senha,
remover e "Minha senha". Mesmas regras do Admin → Acessos do Checklist: só administrador usa; ninguém remove
a si mesmo; sempre fica pelo menos um administrador; senha de 10 a 72 caracteres; conta já nasce confirmada.
Quem é criado aqui entra no portal, no admin do Checklist, no SisVTR e no admin do Mata Branca (mesmo login).

Servidor: `api/admins.js` (função da Vercel, sem dependências). **Configurar uma vez** na Vercel, projeto
`admin-cbmce` → Settings → Environment Variables: `SUPABASE_SERVICE_ROLE_KEY` = a mesma chave secreta
(service_role / sb_secret) que já está no projeto `vistoria-whatsapp`. Depois: Deployments → Redeploy.
Nunca colocar essa chave no código, no chat ou em arquivos.

## Ônibus (`/onibus`)
Controle de solicitações de transporte (`onibus.html`): solicitante, local, data(s), horário de saída e previsão de chegada,
viatura, condutor, passageiros e observações. Abas **Nova solicitação**, **Histórico** (busca, filtros, ficha, imprimir,
copiar resumo, CSV), **Cadastros** (solicitantes, viaturas, condutores, locais) e **Acessos** (só administrador).
- **Login próprio:** quem não é administrador entra direto em `https://admin-cbmce.vercel.app/onibus` com **usuário e senha**
  de operador (o usuário vira por trás o e-mail interno `usuario@onibus.cbmce.local`, que não recebe mensagens). Operador usa só o Ônibus (não abre o portal nem os outros painéis) e tem "Sair" e "Minha senha".
  Administrador do portal entra com o mesmo login e vê "← Portal" (sem "Sair", como os outros painéis).
- **Operadores:** criados pelo administrador no próprio Ônibus → aba **Acessos** (criar, redefinir senha, remover).
  Servidor `api/onibus-acessos.js` (usa a mesma `SUPABASE_SERVICE_ROLE_KEY` da Vercel; só administrador chama).
  Remover operador apaga a conta; se a pessoa também for administrador, só sai da lista de operadores.
- **Dados:** tabelas `onibus_solicitacoes` e `onibus_cadastros` no Supabase do Checklist, RLS `is_onibus()`
  (= administrador **ou** operador). Nada é público. Excluir solicitação de vez: só administrador (operador usa "Cancelada").
  Número automático `AAAA/NNNN` gerado no banco. Alertas de choque de agenda (mesma viatura/condutor), lotação e horário.
- **Uma vez:** Supabase do Checklist → SQL Editor → colar `supabase/onibus.sql` → Run. Pode rodar de novo.
- Na página dos usuários (id `onibus`) começa **oculto**; ative no botão do cartão do portal quando quiser divulgar o link.
- **Colar do WhatsApp** (botão verde em Nova solicitação e no Histórico): cola o texto copiado do WhatsApp
  (uma ou várias mensagens, formato `[hh:mm, dd/mm/aaaa] Nome: texto` ou exportação do Android) ou envia o **print**
  (lido no próprio navegador com Tesseract.js, carregado do jsDelivr só quando usado). `onibus-whatsapp.js` interpreta
  datas (dia 05, 02.12, amanhã, ontem, sábado, dias 10 a 12), horários (10:00, 10h, 07 da manhã, 16 horas, "até as"),
  viatura (TP 15, vtr tp 16…), condutor (condutor/cabo/sd X), solicitante (posto + nome ou quem mandou), local e
  finalidade, e "a definir". Mensagem sem data completa a anterior; mensagem só com data ("dia 01") corrige a anterior.
  Uma mensagem só → preenche o formulário direto; várias → lista para conferir e "Registrar selecionadas".
  Viatura/condutor que não existem viram cadastro novo. Cada importada guarda a mensagem original nas observações e uma
  chave no histórico (`log[].k`) para avisar "Já registrada antes" se colar de novo. Sem SQL novo.
