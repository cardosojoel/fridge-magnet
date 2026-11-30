# Code review — FridgeMagnet, 06/11/2026

> Revisão de todo o código de `main` no commit `e702361`, feita na migração do GSD para o Superpowers.
> **Nada foi corrigido nesta etapa.** Cada achado aponta o item de `prompts-reescritos.md` a que se liga.

## Como foi feita

- **Método:** `superpowers:requesting-code-review`, com o modelo de revisor da skill. Sete revisores em
  Claude Opus com esforço máximo, um por módulo; o mural foi dividido em backend e cliente pelo tamanho.
- **Base:** o código inteiro de cada módulo em HEAD, comparado com os critérios de aceite dos itens
  entregues em `prompts-reescritos.md` e com as constraints do `.claude/CLAUDE.md`.
- **Prioridades pedidas aos revisores:**
  - autorização decidida só no cliente;
  - RLS faltando ou contornável;
  - segredo ou detalhe de backend no cliente;
  - dado sensível em log, cache ou tela bloqueada;
  - teste que não testa o que diz.
- **Confirmado versus falso positivo** (`superpowers:receiving-code-review`):
  - todo crítico e todo alto foi conferido pelo controlador no próprio código;
  - os médios que tocam RLS também foram conferidos;
  - os demais trazem a evidência citada pelo revisor e estão marcados como não reconferidos.
- **Decisões do controlador sobre os achados:**
  - 26 achados repetidos entre módulos foram fundidos;
  - um alto foi rebaixado para médio e um médio para baixo, com o motivo no próprio item;
  - entre os conferidos, nenhum se mostrou falso positivo.
- **Relatórios completos dos revisores:** ficam no backup local da revisão, fora do repositório.

## Testes

Rodados numa cópia exata de HEAD fora do repositório, contra um Postgres descartável, para não tocar nas
pastas de código.

| Suíte | Passaram | Falharam | Pulados | Observação |
|---|---|---|---|---|
| Backend (`swift test`) | 230 | 0 | 0 | — |
| Cliente (`xcodebuild test`, macOS) | 201 | 0 | 0 | 11 avisos de compilador no código do projeto |

Suítes verdes não cobrem nenhum crítico ou alto abaixo; vários deles são exatamente lacunas de teste.

## Resumo

| Severidade | Quantidade |
|---|---|
| crítico | 1 |
| alto | 18 |
| médio | 44 |
| baixo | 45 |
| **total, depois de fundir repetidos** | **108** |

**O que se confirmou bem:**
- isolamento entre casas por RLS nas tabelas de domínio;
- papel, casa e autor sempre resolvidos no servidor;
- o cliente só reflete os sinais do servidor (`isMine`, `canPin`, `canArchive`, papel);
- verificação dos tokens de login e rotação da sessão no backend;
- nenhum segredo rastreado no git nem no histórico.

**Onde os problemas se concentram:**
- ciclo de vida do aparelho e da sessão (push, logout, renovação);
- convite;
- fluxos do mural que o uso real ainda não exercitou.

## Antes de publicar este relatório

- O repositório já é público no GitHub, e este arquivo descreve falhas ainda não corrigidas, inclusive C1.
- Hoje não há backend publicado: nenhum build alcança o servidor a partir de um aparelho físico.
- Dar push deste arquivo antes de corrigir C1 e os altos de push e sessão é decisão do Joel.

## Crítico e alto — conferidos pelo controlador

| # | Sev. | Achado | Módulo | Item |
|---|---|---|---|---|
| C1 | crítico | Aparelho que passa para uma conta de outra casa continua recebendo o push da conta anterior | Push e device tokens | F1-04, R2, R3 |
| A1 | alto | Fim de sessão, saída ou remoção da casa não desliga push nem lembretes do aparelho | Autenticação e sessão, Casa, convite e membros, Push e device tokens | F1-03, F1-04, F2-04, R3 |
| A2 | alto | O app não tem como sair da conta | Autenticação e sessão | F1-03 |
| A3 | alto | A renovação única de sessão só vale dentro de cada `APIClient`, e o app cria 18 | Autenticação e sessão, Casa, convite e membros, Mural (cliente) | F1-03 |
| A4 | alto | Os tokens da Microsoft ficam no cache do MSAL no aparelho | Autenticação e sessão | F1-01, R3 |
| A5 | alto | `join` deixa a mesma pessoa entrar numa segunda casa, e a casa de cada requisição vira sorteio | Casa, convite e membros, Mural (backend) | F1-02, R2 |
| A6 | alto | Membro removido entra de novo com o mesmo código, e não há como invalidar um convite | Casa, convite e membros | F1-02 |
| A7 | alto | A folha Convidar mostra para sempre o convite vencido | Casa, convite e membros | F1-02 |
| A8 | alto | Quem está sozinho na casa nunca consegue sair | Casa, convite e membros | F1-02 |
| A9 | alto | As rotas de foto ignoram o arquivamento | Mural (backend) | F2-03, R1 |
| A10 | alto | Recado apagado ou arquivado continua tocando o lembrete nos aparelhos dos outros | Mural (backend), Mural (cliente) | F2-04 |
| A11 | alto | Editar um recado apaga todas as menções dele | Mural (backend), Mural (cliente) | F2-01 |
| A12 | alto | A dica de lembrete vencido fecha o compose e descarta o recado | Mural (cliente) | F2-04 |
| A13 | alto | Falha no envio das fotos faz "Postar" criar recados duplicados | Mural (cliente) | F2-01 |
| A14 | alto | Não há como escrever o primeiro comentário de um recado | Mural (cliente) | F2-01 |
| A15 | alto | O texto do recado aparece na tela bloqueada | Push e device tokens, Mural (backend), Mural (cliente) | F2-01, F2-04, R3 |
| A16 | alto | Quem recusa a permissão e depois ativa em Ajustes nunca volta a receber push | Push e device tokens | F1-04 |
| A17 | alto | A trava de boot confere o nome do papel do banco, não o privilégio | Casa, convite e membros, Mural (backend), Configuração e segredos | R2, T04 |
| A18 | alto | Enum fechado na resposta derruba o app antigo quando o servidor ganhar um caso novo | Camada compartilhada | R4, F10 |

### C1 — [crítico] Aparelho que passa para uma conta de outra casa continua recebendo o push da conta anterior

- **Arquivo e linha:** `backend/Sources/App/Controllers/DeviceController.swift:41-74`; `backend/Sources/App/Migrations/CreateDeviceTokens.swift:20`
- **Cenário de falha:** Ana (casa A) sai do app num iPad; Bruno, de outra casa, entra no mesmo iPad. O registro do token roda sob a RLS da casa de Bruno, não enxerga a linha antiga, bate no índice único e devolve 409. A linha continua apontando para Ana e a casa A: toda menção a Ana chega no iPad do Bruno com até 80 caracteres do recado.
- **Correção sugerida:** Reatribuir a linha do token por um caminho que enxergue a linha existente (função de banco dedicada que move ou apaga a linha pelo `apns_token`, executada com o usuário do token verificado) e desregistrar no logout (A1). Teste com dois usuários de casas diferentes no mesmo token.
- **Item do catálogo:** F1-04, R2, R3
- **Módulo:** Push e device tokens · **Confiança:** confirmado no código pelo controlador

### A1 — [alto] Fim de sessão, saída ou remoção da casa não desliga push nem lembretes do aparelho

- **Arquivo e linha:** `backend/Sources/App/Controllers/AuthController.swift:111-116`; `client/FridgeMagnet/Core/Auth/SessionStore.swift:58-70`; `backend/Sources/App/Controllers/HouseholdController.swift:472`, `:524`; `client/FridgeMagnet/Features/Household/HouseholdViewModel.swift:105`
- **Cenário de falha:** Depois de sair da conta, o aparelho segue recebendo menções daquela pessoa; quem saiu ou foi removido da casa mantém o token na casa antiga (recebe push dela) e os lembretes locais dos recados continuam disparando.
- **Correção sugerida:** Logout e saída/remoção apagam os tokens do aparelho/usuário naquela casa; o cliente remove os lembretes pendentes ao sair da conta, sair da casa ou ser removido. Precisa ir junto com A2.
- **Item do catálogo:** F1-03, F1-04, F2-04, R3
- **Módulo:** Autenticação e sessão, Casa, convite e membros, Push e device tokens · **Confiança:** confirmado no código pelo controlador

### A2 — [alto] O app não tem como sair da conta

- **Arquivo e linha:** `client/FridgeMagnet/Core/Auth/SessionStore.swift:57-61` (sem nenhum chamador)
- **Cenário de falha:** Quem empresta o aparelho ou quer trocar de conta não tem saída: a única forma é apagar o app. O logout revogado no servidor (F1-03) existe, mas é inalcançável.
- **Correção sugerida:** Botão "Sair da conta" na aba Casa chamando `signOut()`. Só depois de C1 e A1 estarem corrigidos — antes disso, sair da conta abre exatamente o caminho de C1.
- **Item do catálogo:** F1-03
- **Módulo:** Autenticação e sessão · **Confiança:** confirmado no código pelo controlador

### A3 — [alto] A renovação única de sessão só vale dentro de cada `APIClient`, e o app cria 18

- **Arquivo e linha:** `client/FridgeMagnet/Core/Networking/APIClient.swift:46-50`, `:503-539`; 18 chamadas `APIClient()` em 12 arquivos; `client/FridgeMagnetTests/APIClientRefreshTests.swift:133-154`
- **Cenário de falha:** Com o token de acesso vencido, o feed e a tela da Casa renovam ao mesmo tempo em instâncias diferentes com o mesmo token de renovação. O segundo uso é tratado como reuso e o servidor revoga a família inteira: a pessoa cai no login sem ter feito nada. Sessão encerrada numa tela também não leva ao login.
- **Correção sugerida:** Um coordenador de sessão único (ator compartilhado) injetado em todas as telas. Teste com duas instâncias renovando ao mesmo tempo.
- **Item do catálogo:** F1-03
- **Módulo:** Autenticação e sessão, Casa, convite e membros, Mural (cliente) · **Confiança:** confirmado no código pelo controlador

### A4 — [alto] Os tokens da Microsoft ficam no cache do MSAL no aparelho

- **Arquivo e linha:** `client/FridgeMagnet/Core/Auth/MicrosoftSignInService.swift:86-105` (o comentário cita `removeAccount`, mas não há chamada)
- **Cenário de falha:** Depois de cada login com Microsoft, o MSAL guarda tokens da conta no Keychain do aparelho, contra a regra de tokens de terceiros nunca ficarem no aparelho. Hoje está inativo por causa do standby de OAuth; vira real no dia em que o standby acabar.
- **Correção sugerida:** Chamar `removeAccount` logo depois de extrair o id_token, como o Google já faz com `signOut()`, e testar que o cache fica vazio.
- **Item do catálogo:** F1-01, R3
- **Módulo:** Autenticação e sessão · **Confiança:** confirmado no código pelo controlador

### A5 — [alto] `join` deixa a mesma pessoa entrar numa segunda casa, e a casa de cada requisição vira sorteio

- **Arquivo e linha:** `backend/Sources/App/Controllers/HouseholdController.swift:75` (criar barra), `:246` (entrar não barra); `backend/Sources/App/Middleware/HouseholdContextMiddleware.swift:58-60` (`.first()` sem ordem)
- **Cenário de falha:** Um membro da casa A recebe o código da casa B e entra. A cada requisição o middleware escolhe uma das duas casas: recados vão para a casa errada, o papel muda entre requisições e o feed alterna.
- **Correção sugerida:** Recusar `join` de quem já pertence a outra casa (mesma resposta de `create`) e garantir no banco uma casa por usuário (índice único em `household_members.user_id`), se essa for a regra do produto.
- **Item do catálogo:** F1-02, R2
- **Módulo:** Casa, convite e membros, Mural (backend) · **Confiança:** confirmado no código pelo controlador

### A6 — [alto] Membro removido entra de novo com o mesmo código, e não há como invalidar um convite

- **Arquivo e linha:** `backend/Sources/App/Controllers/HouseholdController.swift:413` (remover não revoga); rotas em `:37-52` (sem rota de revogar)
- **Cenário de falha:** O admin remove alguém; o código continua válido por até 7 dias e reutilizável, e a pessoa volta pela mesma porta.
- **Correção sugerida:** Ao remover um membro, revogar os convites vivos da casa (ou trocar o código) e criar a rota de revogar convite para o admin.
- **Item do catálogo:** F1-02
- **Módulo:** Casa, convite e membros · **Confiança:** confirmado no código pelo controlador

### A7 — [alto] A folha Convidar mostra para sempre o convite vencido

- **Arquivo e linha:** `backend/Sources/App/Controllers/HouseholdController.swift:180-184` (só filtra revogados); `client/FridgeMagnet/Features/Household/InviteSheet.swift:103-108`; teste `backend/Tests/AppTests/InviteTests.swift:291-302`
- **Cenário de falha:** Sete dias depois do primeiro convite, a folha mostra o código vencido; quem tenta entrar recebe erro, e o admin não consegue gerar outro pelo app. O teste que deveria pegar isso não testa nem "vivo" nem "da casa atual".
- **Correção sugerida:** Listar só convites com validade futura e, sem nenhum vivo, gerar um novo; corrigir o teste para criar um vencido e um de outra casa.
- **Item do catálogo:** F1-02
- **Módulo:** Casa, convite e membros · **Confiança:** confirmado no código pelo controlador

### A8 — [alto] Quem está sozinho na casa nunca consegue sair

- **Arquivo e linha:** `backend/Sources/App/Controllers/HouseholdController.swift:511-520`, `:534-545`
- **Cenário de falha:** Quem criou a casa e está sozinho recebe "Você é o único admin, promova outra pessoa" — não há outra pessoa, e o app nem tem a ação de promover (ver M14).
- **Correção sugerida:** Decidir o que é sair sendo o último membro (apagar a casa ou deixá-la vazia) e permitir; a mensagem atual só serve quando há outros membros.
- **Item do catálogo:** F1-02
- **Módulo:** Casa, convite e membros · **Confiança:** confirmado no código pelo controlador

### A9 — [alto] As rotas de foto ignoram o arquivamento

- **Arquivo e linha:** `backend/Sources/App/Controllers/RecadoPhotoController.swift:74`, `:158`, `:288-312`, `:351`; teste `backend/Tests/AppTests/RecadoPinArchiveTests.swift:484`
- **Cenário de falha:** Um membro que não é admin, com o id de um recado arquivado (do cache ou de antes do arquivamento), pede os links e recebe as fotos assinadas. Pela regra do Joel, arquivado some para todos, menos no painel do admin.
- **Correção sugerida:** Usar nas quatro rotas a mesma busca que exclui arquivados (`loadRecadoOrNotFound`), filtrar arquivados em `downloadURLs`, e incluir as rotas de foto no teste de "toda rota".
- **Item do catálogo:** F2-03, R1
- **Módulo:** Mural (backend) · **Confiança:** confirmado no código pelo controlador

### A10 — [alto] Recado apagado ou arquivado continua tocando o lembrete nos aparelhos dos outros

- **Arquivo e linha:** `client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift:227-238`; `backend/Sources/App/Controllers/RecadoController.swift:74-109`
- **Cenário de falha:** O autor apaga "consulta às 14h" porque a consulta foi cancelada; os outros membros recebem o lembrete mesmo assim, porque a reconciliação nunca toca recado que não veio no lote — e apagado ou arquivado nunca vem.
- **Correção sugerida:** O servidor passa a informar o conjunto de lembretes vivos da casa (ou os recados apagados/arquivados desde a última leitura) e o cliente reconcilia contra esse conjunto. Há contradição entre dois critérios do F2-04 ("nunca cancelar fora do lote" e "apagar cancela"); o desenho novo resolve as duas.
- **Item do catálogo:** F2-04
- **Módulo:** Mural (backend), Mural (cliente) · **Confiança:** confirmado no código pelo controlador

### A11 — [alto] Editar um recado apaga todas as menções dele

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/MuralFeedView.swift:105-116` (edição não recebe as menções); `Shared/Sources/FridgeMagnetShared/RecadoDTO.swift:446` (ausente vira lista vazia); `backend/Sources/App/Controllers/RecadoController.swift:403-415`
- **Cenário de falha:** A pessoa corrige um erro de digitação num recado que marcava duas pessoas; ao salvar, as duas marcações somem sem aviso.
- **Correção sugerida:** Pré-carregar as menções no modo edição e dar à lista de menções a mesma semântica de presença do lembrete (ausente preserva).
- **Item do catálogo:** F2-01
- **Módulo:** Mural (backend), Mural (cliente) · **Confiança:** confirmado no código pelo controlador

### A12 — [alto] A dica de lembrete vencido fecha o compose e descarta o recado

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/ComposeRecadoView.swift:175-183`; `client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift:286-290`
- **Cenário de falha:** A pessoa escreve um recado longo e escolhe um lembrete cujo disparo já passou; ao tocar em Postar, a dica é armada, mas a tela fecha porque só confere a mensagem de erro — o texto se perde e nada é publicado.
- **Correção sugerida:** Fechar só com sinal explícito de sucesso; teste que exerce o fechamento.
- **Item do catálogo:** F2-04
- **Módulo:** Mural (cliente) · **Confiança:** confirmado no código pelo controlador

### A13 — [alto] Falha no envio das fotos faz "Postar" criar recados duplicados

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift:296-327`, `:369-384`
- **Cenário de falha:** O recado é criado e o envio das fotos falha; a tela fica aberta com erro, e tocar em Postar de novo cria um segundo recado. Se o pedido de links falha, as fotos ficam girando para sempre.
- **Correção sugerida:** Depois que o recado existe, Postar vira "tentar enviar as fotos" do mesmo recado; falha no pedido de links marca as fotos como falhas.
- **Item do catálogo:** F2-01
- **Módulo:** Mural (cliente) · **Confiança:** confirmado no código pelo controlador

### A14 — [alto] Não há como escrever o primeiro comentário de um recado

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/RecadoCard.swift:93-96`, `:196-198`
- **Cenário de falha:** O detalhe (onde se comenta) só abre pelo resumo de comentários, que só aparece quando já existe comentário. Recado novo não pode ser comentado por ninguém.
- **Correção sugerida:** Abrir o detalhe por um botão de comentar sempre visível (ou tocando no cartão).
- **Item do catálogo:** F2-01
- **Módulo:** Mural (cliente) · **Confiança:** confirmado no código pelo controlador

### A15 — [alto] O texto do recado aparece na tela bloqueada

- **Arquivo e linha:** `backend/Sources/App/Push/MuralPushCopy.swift:14-38`; `backend/Sources/App/Controllers/RecadoController.swift:1244`; `client/FridgeMagnet/DesignSystem/FMTheme.swift:472-479`
- **Cenário de falha:** Uma menção leva até 80 caracteres do recado e o lembrete Time Sensitive até 60 para a tela bloqueada — por exemplo, o assunto de uma consulta médica visível para quem estiver perto do aparelho.
- **Correção sugerida:** Decisão do Joel: texto genérico ("Fulano marcou você num recado") ou trecho só com o aparelho desbloqueado (pré-visualização oculta). A regra R3 pede o genérico.
- **Item do catálogo:** F2-01, F2-04, R3
- **Módulo:** Push e device tokens, Mural (backend), Mural (cliente) · **Confiança:** confirmado no código pelo controlador

### A16 — [alto] Quem recusa a permissão e depois ativa em Ajustes nunca volta a receber push

- **Arquivo e linha:** `client/FridgeMagnet/Core/Push/PushRegistrationService.swift:128-147`
- **Cenário de falha:** O registro remoto só acontece quando a permissão é concedida no primer. Quem recusou e ligou depois em Ajustes nunca registra o token: nenhuma menção chega.
- **Correção sugerida:** A cada abertura do app, com permissão concedida, chamar o registro remoto (é também o que mantém o token atualizado).
- **Item do catálogo:** F1-04
- **Módulo:** Push e device tokens · **Confiança:** confirmado no código pelo controlador

### A17 — [alto] A trava de boot confere o nome do papel do banco, não o privilégio

- **Arquivo e linha:** `backend/Sources/App/configure.swift:210-216`, `:233-245`
- **Cenário de falha:** Num Postgres gerenciado que entrega um usuário superusuário (ou com `BYPASSRLS`) e alguém aponta o backend para ele, o servidor sobe e a RLS deixa de valer. Algumas rotas dependem só dela (os links de foto de `downloadURLs`).
- **Correção sugerida:** No boot, consultar `pg_roles` do `current_user` e recusar `rolsuper` ou `rolbypassrls`, além do nome do dono. Corrigir antes de qualquer deploy.
- **Item do catálogo:** R2, T04
- **Módulo:** Casa, convite e membros, Mural (backend), Configuração e segredos · **Confiança:** confirmado no código pelo controlador

### A18 — [alto] Enum fechado na resposta derruba o app antigo quando o servidor ganhar um caso novo

- **Arquivo e linha:** `Shared/Sources/FridgeMagnetShared/RecadoDTO.swift:7`; `Shared/Sources/FridgeMagnetShared/HouseholdDTO.swift:6`; `Shared/Sources/FridgeMagnetShared/AuthDTO.swift:15`; `client/FridgeMagnet/Core/Networking/APIClient.swift:244`
- **Cenário de falha:** O servidor ganha uma reação nova; um membro com a versão anterior do app abre o mural e o feed inteiro falha ao decodificar. Preventivo: hoje o app e o servidor andam juntos, mas o servidor muda durante o dogfooding.
- **Correção sugerida:** Caso "desconhecido" nas respostas (decodificação tolerante) e manter a decodificação estrita só nos pedidos que o servidor recebe.
- **Item do catálogo:** R4, F10
- **Módulo:** Camada compartilhada · **Confiança:** confirmado no código pelo controlador

## Médio

### M1 — [médio] Abrir o app sem rede manda quem tem casa para a tela de criar casa

- **Arquivo e linha:** `client/FridgeMagnet/Core/Auth/SessionStore.swift:36-42`; `client/FridgeMagnet/Core/Auth/SessionStore.swift:36-41`; `client/FridgeMagnet/Features/RootView.swift:49-58`; `client/FridgeMagnet/Features/Onboarding/OnboardingViewModel.swift:51-54`
- **Cenário de falha:** um membro com casa abre o app no metrô → vê "Criar casa / Entrar com código" como se tivesse perdido a casa; criar ou entrar responde 409; só relançar com rede resolve.
- **Correção sugerida:** estado próprio de erro de rede com "Tentar de novo" (ou `.loading` com novas tentativas), sem cair no gate de casa; teste de `hydrate` com transporte que lança erro de rede.
- **Item do catálogo:** F1-03, F1-02.
- **Módulo:** Autenticação e sessão, Casa, convite e membros · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.
- **Fundido com:** Sem rede no lançamento, quem tem casa cai em "Criar casa / Entrar com código"

### M2 — [médio] O login com Microsoft nunca une contas, e os testes supõem um `email_verified` que a Microsoft não envia

- **Arquivo e linha:** `backend/Sources/App/Identity/MicrosoftTokenVerifier.swift:34`; `backend/Tests/AppTests/TestSupport.swift:404-433`; `backend/Tests/AppTests/ProviderVerifierTests.swift:101-118`; `IdentityResolutionTests.swift:133-150`
- **Cenário de falha:** quando o standby acabar, o Joel entra com Apple (e-mail do Outlook verificado) e depois com Microsoft na mesma conta Outlook → ganha uma segunda conta interna, sem casa, contra a expectativa de F1-01.
- **Correção sugerida:** decidir. Ou registrar que a Microsoft não une contas, ou pedir `xms_edov` no registro do app e usar `emailVerified = (xms_edov == true) && email != nil`, nunca para `preferred_username`. Trocar o padrão dos fixtures pelo formato real (sem `email_verified`) e acrescentar o teste "Apple verificado + Microsoft com o mesmo e-mail → duas contas".
- **Item do catálogo:** F1-01, R1.
- **Módulo:** Autenticação e sessão · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M3 — [médio] O logout revoga só o token apresentado, não a família

- **Arquivo e linha:** `backend/Sources/App/Identity/SessionService.swift:114-123`
- **Cenário de falha:** um refresh token vaza e quem o pegou renova. O dono toca em "Sair" (quando o botão existir) → 204, e a outra sessão segue válida sem prazo.
- **Correção sugerida:** revogar a família do token apresentado, mesmo que ele já esteja revogado: `UPDATE refresh_tokens SET revoked_at = now() WHERE family_id = (SELECT family_id FROM refresh_tokens WHERE token_hash = $1) AND revoked_at IS NULL`. Teste: login, rotação T1→T2 feita "por outra pessoa", logout com T1, e T2 precisa falhar.
- **Item do catálogo:** F1-03, R3.
- **Módulo:** Autenticação e sessão · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M4 — [médio] O registro de push roda dentro do login e da renovação e pode travá-los

- **Arquivo e linha:** `client/FridgeMagnet/Core/Networking/APIClient.swift:93-94`; `client/FridgeMagnet/Core/Push/PushRegistrationService.swift:105-106`; `backend/Sources/App/Controllers/DeviceController.swift:15-17`; `client/FridgeMagnet/Core/Networking/APIClient.swift:94, 536-537`
- **Cenário de falha:** no iPad da família, que já tem token de push salvo, uma pessoa sem casa entra → o botão da Apple gira cerca de 10 s. Cada renovação dela na tela de criar ou entrar na casa atrasa a ação do mesmo jeito.
- **Correção sugerida:** disparar o reregistro fora do caminho crítico (`Task { await handler() }` depois de gravar o par e liberar `refreshTask`) e pular o registro quando o login informa que não há casa.
- **Item do catálogo:** F1-03, F1-04.
- **Módulo:** Autenticação e sessão, Push e device tokens · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.
- **Fundido com:** Login e renovação de sessão esperam o registro do aparelho, com até 10 s de espera

### M5 — [médio] O teste da correção do travamento do Google não cobre a correção

- **Arquivo e linha:** `client/FridgeMagnetTests/GoogleSignInServiceTests.swift:9-28`; `client/FridgeMagnet/Core/Auth/GoogleSignInService.swift:54-57`
- **Cenário de falha:** uma refatoração passa a ler o client ID em outro lugar e esquece a guarda → testes passam → `NSInvalidArgumentException` no primeiro toque em "Continuar com Google" sem `GIDClientID`.
- **Correção sugerida:** injetar a fonte do client ID em `GoogleSignInService` e testar `signIn()` com valor vazio, esperando `.notConfigured` sem tocar no `GIDSignIn`.
- **Item do catálogo:** F1-06, F1-01.
- **Módulo:** Autenticação e sessão · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M6 — [médio] Os fluxos do Google e da Microsoft chamam o SDK fora da thread principal

- **Arquivo e linha:** `client/FridgeMagnet/Core/Auth/GoogleSignInService.swift:53-84`; `client/FridgeMagnet/Core/Auth/MicrosoftSignInService.swift:45-84`
- **Cenário de falha:** quando o standby acabar, tocar em "Continuar com Google" ou "Continuar com Microsoft" faz chamadas de UIKit/AppKit fora da main thread: aviso do Main Thread Checker no mínimo, apresentação falhando ou travamento no pior caso.
- **Correção sugerida:** `@MainActor` em `signIn()` dos dois serviços e nos protocolos; isso também remove os `await` sem efeito e os avisos. Conferir com o Main Thread Checker no login real (R7).
- **Item do catálogo:** R4, F1-01.
- **Módulo:** Autenticação e sessão · **Confiança:** Hipótese do revisor — confirmar antes de corrigir.

### M7 — [médio] Qualquer resposta diferente de 200 na renovação apaga a sessão

- **Arquivo e linha:** `client/FridgeMagnet/Core/Networking/APIClient.swift:526-533`; `client/FridgeMagnetTests/APIClientRefreshTests.swift:156-176`
- **Cenário de falha:** deploy do backend, Postgres reiniciando ou proxy devolvendo 502 por alguns segundos → todo membro que abrir o app com token de acesso vencido nessa janela vai para o login (ou, numa instância de tela, fica com o app quebrado, ver o achado das instâncias), com o refresh token ainda válido no servidor.
- **Correção sugerida:** apagar a sessão só em 401; em 5xx e 429, lançar erro transitório sem tocar no Keychain. Teste com `refreshStatus: 500` conferindo que o par continua salvo.
- **Item do catálogo:** F1-03.
- **Módulo:** Autenticação e sessão · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M8 — [médio] Se a resposta de uma renovação se perde, a tentativa seguinte derruba a sessão

- **Arquivo e linha:** `backend/Sources/App/Identity/SessionService.swift:62-77`; `client/FridgeMagnet/Core/Networking/APIClient.swift:525`; `Shared/Sources/FridgeMagnetShared/AuthDTO.swift:110-134`; `client/FridgeMagnet/Core/Networking/APIClient.swift:519-538`
- **Cenário de falha:** a pessoa abre o app no elevador, a renovação sai, o sinal cai antes da resposta → fora do elevador o app tenta de novo, recebe 401 e manda para o login. No celular isso é frequente.
- **Correção sugerida:** janela curta no servidor para o antecessor imediato (token revogado por rotação há menos de N segundos, com sucessor ainda não usado): emitir um par novo na mesma família e revogar o sucessor não usado, em vez da família. Isto contraria a letra do critério de F1-03 ("reapresentar um token já trocado revoga a família inteira"), então é uma decisão do Joel sobre o próprio critério.
- **Item do catálogo:** F1-03.
- **Módulo:** Autenticação e sessão, Camada compartilhada · **Confiança:** Hipótese do revisor — confirmar antes de corrigir.
- **Fundido com:** A renovação decodifica o `SessionResponse` inteiro depois de o servidor já ter girado o token

### M9 — [médio] `scopedDB` cai em silêncio para `req.db`, e o handle da transação sobrevive ao commit

- **Arquivo e linha:** `backend/Sources/App/Middleware/HouseholdContextMiddleware.swift:35-37`; `backend/.build/checkouts/fluent-postgres-driver/Sources/FluentPostgresDriver/FluentPostgresDatabase.swift:64-84`
- **Cenário de falha:** um middleware externo futuro (como o de push de menção, que roda fora da transação) ou um gancho pós-resposta usa `req.scopedDB` → a consulta roda na transação de outra requisição e lê ou grava dados de outra casa. Nenhum caminho atual faz isso; o risco é latente.
- **Correção sugerida:** limpar a chave de armazenamento logo após o bloco da transação (`defer`) e fazer `scopedDB` lançar erro quando ausente.
- **Item do catálogo:** R2
- **Módulo:** Casa, convite e membros · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M10 — [médio] A asserção "nenhuma casa criada" é sempre verdadeira sob RLS

- **Arquivo e linha:** `backend/Tests/AppTests/HouseholdControllerTests.swift:153-154`
- **Cenário de falha:** um nome inválido que criasse a casa e depois respondesse 400 passaria no teste.
- **Correção sugerida:** depois das tentativas inválidas, `GET /households/current` com o mesmo token → 403; ou um `POST` válido → 201 (prova que não havia vínculo).
- **Item do catálogo:** F1-02 (prioridade 5 do contexto comum)
- **Módulo:** Casa, convite e membros · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M11 — [médio] A policy de `household_members` deixa gravar a própria linha em qualquer casa

- **Arquivo e linha:** `backend/Sources/App/Migrations/CreateHouseholdSchema.swift:64-70`
- **Cenário de falha:** um bug futuro (casa lida de um campo, ou vínculo gravado antes de resolver o código) põe a pessoa na casa de outra família ou a promove, e a camada de RLS aceita — a defesa em profundidade que R2 promete não está lá para esta tabela.
- **Correção sugerida:** separar: `FOR SELECT USING (household_id = ctx OR user_id = ctx_user)`; `FOR INSERT WITH CHECK (household_id = ctx)`; `FOR UPDATE USING (household_id = ctx) WITH CHECK (household_id = ctx)`; `FOR DELETE USING (household_id = ctx)`. Todas as escritas atuais já aplicam o contexto de casa antes (create `:89-105`, join `:237-290`, demais via middleware), então nada quebra.
- **Item do catálogo:** R2, T04
- **Módulo:** Casa, convite e membros · **Confiança:** Conferido pelo controlador: sem `WITH CHECK`, o `USING` da policy vale para o INSERT, e a cláusula do próprio usuário deixa inserir a própria linha em qualquer casa. Nenhuma rota explora hoje; é o backstop da RLS que não cobre.

### M12 — [médio] A sessão do membro removido não volta para o gate

- **Arquivo e linha:** `client/FridgeMagnet/Features/Household/HouseholdViewModel.swift:44-57`; `client/FridgeMagnet/Core/Auth/SessionStore.swift:77-79`; `client/FridgeMagnet/Core/Networking/APIClient.swift:98-110`; `backend/Sources/App/Middleware/HouseholdContextMiddleware.swift:98-104`
- **Cenário de falha:** o admin remove Maria; o app dela, aberto no Mural ou na Casa, passa a mostrar "Não foi possível carregar..." e "Tentar de novo" para sempre. Só relançando ela vê o gate. A verificação humana de F1-02 ("ver a segunda sessão cair na tela de casa") não acontece.
- **Correção sugerida:** código próprio no 403 do middleware (por exemplo `noHousehold`) e reação central no `APIClient`/`SessionStore` (um manipulador como o de sessão vencida chamando `refreshHouseholdState()`); no mínimo, `HouseholdViewModel.load()` chamar `refreshHouseholdState()` quando a casa vier nula.
- **Item do catálogo:** F1-02 (verificação humana: remover e ver a segunda sessão cair na tela de casa)
- **Módulo:** Casa, convite e membros, Camada compartilhada · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.
- **Fundido com:** O código `forbidden` cobre "não pertence a uma casa" e "sem permissão", e o cliente não reconhece o membro removido

### M13 — [médio] Entrada por código sem limite de tentativas

- **Arquivo e linha:** `backend/Sources/App/Controllers/HouseholdController.swift:194-235`; `backend/Sources/App/configure.swift:218-229`; `backend/Sources/App/Migrations/CreateHouseholdInvites.swift:62-72`
- **Cenário de falha:** hoje (uma casa, app fora da loja) o risco é baixo. Na abertura pública, com 10 mil convites vivos, um script acerta uma casa a cada ~89 mil tentativas — dezenas de minutos a 100 requisições por segundo — e entra como adulto na casa de uma família estranha.
- **Correção sugerida:** limitar falhas de `join` por usuário e por IP (por exemplo 10 por hora → 429) e registrar a tentativa sem o código; entra no endurecimento de F10, mas é barato fazer já.
- **Item do catálogo:** F1-02, F10 ("endurecer antes de abrir para outras famílias"), tabela de conflitos
- **Módulo:** Casa, convite e membros · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M14 — [médio] O app não tem como promover nem rebaixar membro

- **Arquivo e linha:** `client/FridgeMagnet/Core/Networking/APIClient.swift:191-214`; `client/FridgeMagnet/Features/Household/HouseholdView.swift:141-154`; `backend/Sources/App/Controllers/HouseholdController.swift:51`; `FMTheme.swift:241`
- **Cenário de falha:** o Joel quer a esposa como coadmin: não há opção. Ele tenta sair e recebe a instrução de promover alguém, sem como fazer. Filhos entram como adulto e ficam adultos (ninguém vira "criança"), o que pesa quando F8 chegar.
- **Correção sugerida:** `updateMemberRole(id:role:)` no `APIClient` e ação "Tornar admin / adulto / criança" no `swipeActions`/`contextMenu`, visível só para admin (conveniência; o servidor já decide).
- **Item do catálogo:** F1-02 ("só o admin promove ou rebaixa")
- **Módulo:** Casa, convite e membros, Camada compartilhada · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.
- **Fundido com:** A troca de papel existe no contrato e no servidor, mas nenhum cliente a usa

### M15 — [médio] No macOS o app provavelmente nunca obtém token de push

- **Arquivo e linha:** `client/project.yml:115`; `client/FridgeMagnet/Core/Push/PushRegistrationService.swift:163-166`; `client/project.yml:107-115`
- **Cenário de falha:** quem usa só o Mac ativa as notificações e nunca recebe menção, sem nenhum log.
- **Correção sugerida:** incluir `com.apple.developer.aps-environment: development` no entitlements (ou um arquivo por SDK) e registrar no log do sistema a falha de `didFailToRegister`, sem o token. Para confirmar: `codesign -d --entitlements - FridgeMagnet.app` no build do macOS e o Console ao tocar "Ativar notificações".
- **Item do catálogo:** F1-04, R4
- **Módulo:** Push e device tokens, Configuração e segredos · **Confiança:** Hipótese do revisor — confirmar antes de corrigir.
- **Fundido com:** A chave de push está só no formato do iOS; o macOS usa outra

### M16 — [médio] O pedido de permissão do sistema aparece sem o primer, e de novo depois de "Agora não"

- **Arquivo e linha:** `client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift:78-91, 238-239, 364-373`; `client/FridgeMagnet/Core/Push/PushRegistrationService.swift:128-139`; `client/FridgeMagnet/Features/Mural/MuralFeedViewModel.swift:101-105`; `client/FridgeMagnet/Features/RootView.swift:67-77`
- **Cenário de falha:** (1) aparelho virgem, a pessoa cria a casa; o `RootView` abre o primer e a aba Mural carrega ao mesmo tempo; quando o feed volta, o alerta do sistema cobre o primer antes de a pessoa ler o motivo. (2) quem tocou "Agora não" (o status segue indeterminado) recebe o alerta do sistema na próxima carga do mural: abrir o app, puxar para atualizar, fechar um detalhe. A verificação humana 4 deve falhar exatamente aqui.
- **Correção sugerida:** com status indeterminado, o agendador não agenda e não pede (mesmo tratamento de negado). O único caminho até o alerta do sistema passa a ser o botão do primer. Para "Agora não" ter volta, um item "Ativar notificações" na aba Casa que reabre o primer.
- **Item do catálogo:** F1-04 ("só depois de criar ou entrar na casa, com o motivo dito"), F2-04 ("Nenhum segundo pedido de permissão além do primer da Fase 1")
- **Módulo:** Push e device tokens · **Confiança:** Rebaixado de alto para médio pelo controlador: é real (contradiz "nenhum pedido fora do primer"), mas o efeito é um alerta do sistema sem contexto, sem perda de dado nem de acesso. Fundido com o achado igual do mural cliente.

### M17 — [médio] O push de menção some se o aparelho estiver sem rede, e chega sem som

- **Arquivo e linha:** `backend/Sources/App/Push/PushClient.swift:40-45`
- **Cenário de falha:** a filha está no metrô ou com o celular desligado quando a mãe a marca; quando a rede volta, nada chega. Com rede, o aviso aparece sem som nem vibração e passa despercebido.
- **Correção sugerida:** expiração de algumas horas (por exemplo agora + 24 h) e `sound: .default`.
- **Item do catálogo:** F2-01
- **Módulo:** Push e device tokens · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M18 — [médio] O push sai dentro da requisição, segurando a transação e sem prazo

- **Arquivo e linha:** `backend/Sources/App/Middleware/MentionPushDispatchMiddleware.swift:46-109`; `backend/Sources/App/configure.swift:100`; `APNSwift/Sources/APNS/APNSClient.swift:181`
- **Cenário de falha:** APNs lento ou conexão HTTP/2 meio aberta (rede de casa depois de o Mac dormir). Quem postou fica esperando; o app desiste em 60 s (padrão do URLSession) e mostra erro de um recado que já foi gravado; a pessoa tende a postar de novo, e saem recado e push em dobro. Enquanto isso, as outras requisições do mesmo event loop esperam conexão e caem depois de 10 s.
- **Correção sugerida:** devolver a resposta e despachar em tarefa de fundo ligada à aplicação; ler os tokens numa transação curta, enviar fora dela e gravar cada correção numa transação própria; prazo por envio (por exemplo 10 s, cancelando a tarefa).
- **Item do catálogo:** F2-01 ("disparado depois do commit; um token inválido não impede os outros")
- **Módulo:** Push e device tokens · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M19 — [médio] O servidor aceita qualquer texto como token, sem limite por pessoa

- **Arquivo e linha:** `backend/Sources/App/Controllers/DeviceController.swift:30-34`; `backend/Sources/App/Migrations/CreateDeviceTokens.swift:15, 20`
- **Cenário de falha:** um cliente alterado ou com defeito registra milhares de "tokens" na própria conta; cada menção a essa pessoa vira milhares de pares de chamadas ao APNs (falha, troca de ambiente, retentativa), dentro da requisição de quem postou e segurando a conexão do banco (achado 7). Um "token" de alguns KB passa do tamanho máximo de entrada do índice único e vira 500 em vez de 400.
- **Correção sugerida:** aceitar só hexadecimal de tamanho plausível (64 a 200 caracteres); limite de aparelhos por usuário (por exemplo 10, descartando o mais antigo).
- **Item do catálogo:** R1 (validação no servidor em toda escrita), F1-04
- **Módulo:** Push e device tokens · **Confiança:** Hipótese do revisor — confirmar antes de corrigir.

### M20 — [médio] Os testes do backend não provam o "depois do commit" nem isolam um token real de outra casa

- **Arquivo e linha:** `backend/Tests/AppTests/RecadoMentionPushTests.swift:265-283, 519-545`; `backend/Tests/AppTests/DeviceTokenTests.swift:259-284`
- **Cenário de falha:** alguém move o envio para dentro do handler "para simplificar"; a suíte continua verde e o push volta a sair antes do commit.
- **Correção sugerida:** `FakePushClient` com um gancho que, no envio, abre conexão independente (`withAppRoleConnection`) e confere que o recado existe; teste com usuário real de outra casa e token registrado (422 e zero envios); testes de removido, logout e conflito (hoje devem falhar, pelos achados 1, 2 e 6).
- **Item do catálogo:** F2-01, R2
- **Módulo:** Push e device tokens · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M21 — [médio] Os testes do primer no cliente não testam o que o nome promete

- **Arquivo e linha:** `client/FridgeMagnetTests/PushRegistrationServiceTests.swift:235-244, 248-255, 266-279`; `client/FridgeMagnet/Features/Household/NotificationPrimerView.swift:10-12`
- **Cenário de falha:** a regressão do achado 4 já existe com a suíte verde.
- **Correção sugerida:** teste de integração `MuralFeedViewModel` + agendador + `PushRegistrationService`, com centro falso em `.notDetermined` e primer recusado: zero pedidos de autorização. Testes de 403 e 409 sem retentativa.
- **Item do catálogo:** F1-04, R6
- **Módulo:** Push e device tokens · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M22 — [médio] Token morto nunca sai da tabela, e a correção de ambiente não se mantém

- **Arquivo e linha:** `backend/Sources/App/Push/PushClient.swift:46-51, 80-100`; `backend/Sources/App/Controllers/DeviceController.swift:49-50`
- **Cenário de falha:** depois de duas reinstalações, cada menção à pessoa gera chamadas mortas ao APNs dentro da requisição de quem postou (achado 7), com erro no log. Build Release rodado pelo Xcode (assinatura de desenvolvimento, `#if DEBUG` falso): a cada renovação o cliente volta a dizer "production", e o primeiro push seguinte sempre falha antes de corrigir.
- **Correção sugerida:** apagar a linha em `Unregistered`, em `DeviceTokenNotForTopic` e quando os dois ambientes recusarem; no reregistro, aceitar o ambiente do cliente só na criação ou enquanto o servidor não tiver corrigido.
- **Item do catálogo:** F1-04 ("corrigido pelo servidor quando a Apple recusa o token")
- **Módulo:** Push e device tokens · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M23 — [médio] Nenhum teste cobre o teto de 10 fotos no confirm, onde ele de fato vale

- **Arquivo e linha:** `backend/Sources/App/Controllers/RecadoPhotoController.swift:210-216`; `backend/Tests/AppTests/RecadoPhotoTests.swift:90-149`
- **Cenário de falha:** uma refatoração apaga o `guard` da linha 210 e a suíte passa. Um cliente que faz dois presigns antes de confirmar grava 20 fotos.
- **Correção sugerida:** Teste: presign de 10 e outro de 1 antes de confirmar; as 11 marcadas como enviadas no duplo; confirmar as 11 deve dar 400 `photoLimitExceeded` e zero linhas.
- **Item do catálogo:** F2-01 ("a 11ª é recusada no servidor")
- **Módulo:** Mural (backend) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M24 — [médio] O bloco de fixados tem um teto oculto de 50: o 51º fixado some do mural

- **Arquivo e linha:** `backend/Sources/App/Controllers/RecadoController.swift:72`
- **Cenário de falha:** Depois de meses fixando avisos da escola, a casa tem 51 fixados.
- **Correção sugerida:** Tirar o teto do bloco (o volume de uma família é pequeno) ou paginar o bloco.
- **Item do catálogo:** F2-03
- **Módulo:** Mural (backend) · **Confiança:** Conferido pelo controlador (`maxPinnedBlockSize = 50`, `RecadoController.swift:72`, `:283`).

### M25 — [médio] O teto de 25 MB e a lista de tipos não valem para o arquivo que de fato sobe

- **Arquivo e linha:** `backend/Sources/App/Storage/ObjectStorageClient.swift:95-98`; `backend/Sources/App/Controllers/RecadoPhotoController.swift:107-121`; `Shared/Sources/FridgeMagnetShared/RecadoPhotoDTO.swift:12-22`; `backend/.build/checkouts/soto-core/Sources/SotoSignerV4/signer.swift:207-208`
- **Cenário de falha:** Um cliente modificado ou com defeito pede um slot `image/jpeg` de 1 000 bytes e sobe vários gigabytes, até o teto do próprio R2 para um PUT único, ou um `text/html`.
- **Correção sugerida:** No `confirm`, recusar e apagar o objeto quando `byteSize > maxPhotoBytes`, ou quando o tipo real não estiver em `allowedContentTypes` ou não bater com a extensão da chave.
- **Item do catálogo:** F2-01, R1, R3
- **Módulo:** Mural (backend), Camada compartilhada · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.
- **Fundido com:** Tipo e tamanho declarados no pedido de upload não amarram o arquivo enviado

### M26 — [médio] Recado sem texto e sem foto é aceito e publicado na hora para a casa toda

- **Arquivo e linha:** `backend/Sources/App/Controllers/RecadoController.swift:121-129`; `backend/Sources/App/Models/Recado.swift:6-7`; `backend/Tests/AppTests/RecadoControllerTests.swift:389-401`
- **Cenário de falha:** A avó escolhe 3 fotos sem legenda, marca o neto e toca em Postar com o 4G fraco.
- **Correção sugerida:** Opção 1: estado de rascunho no servidor, por exemplo `published_at` nulo até haver texto ou a primeira foto confirmada. Feed e push só para recados publicados, com o push disparado na publicação.
- **Item do catálogo:** F2-01, R1
- **Módulo:** Mural (backend) · **Confiança:** Conferido pelo controlador (`RecadoController.swift:121-129` não exige texto nem foto).

### M27 — [médio] "ver mais" decidido por contagem de caracteres ignora o tamanho de letra

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/RecadoCard.swift:348-372`
- **Cenário de falha:** avó com tamanho de texto de acessibilidade; recado de 150 caracteres aparece cortado na quinta linha, sem botão.
- **Correção sugerida:** detectar o corte medindo (altura com e sem `lineLimit`, por `ViewThatFits` ou leitura de geometria em segundo plano).
- **Item do catálogo:** F2-01
- **Módulo:** Mural (cliente) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M28 — [médio] A edição não mostra as fotos que o recado já tem

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/ComposeRecadoView.swift:45-57`; `client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift:118-148`
- **Cenário de falha:** recado com 8 fotos e sem legenda; o autor quer só acrescentar um lembrete e Salvar fica desabilitado. Se acrescenta 5 fotos, o contador mostra 5/10 e o servidor recusa por teto, com as fotos girando.
- **Correção sugerida:** passar as fotos existentes ao compose (miniaturas com as URLs já buscadas), teto = existentes + novas, `canSubmit` considerar as existentes. Remover foto publicada é decisão de escopo.
- **Item do catálogo:** F2-03
- **Módulo:** Mural (cliente) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M29 — [médio] Atualizar com o backend parado some com os fixados e com as fotos da lista preservada

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/MuralFeedViewModel.swift:106-108`; `client/FridgeMagnet/Features/Mural/MuralFeedView.swift:245-249`; `client/FridgeMagnet/Features/Mural/RecadoCard.swift:74-76`
- **Cenário de falha:** puxar para atualizar com o servidor fora. Os recados fixados desaparecem e toda foto vira quadrado em branco, justamente no item "erro com o backend parado" da verificação humana.
- **Correção sugerida:** guardar fixados e URLs anteriores e só trocá-los no sucesso.
- **Item do catálogo:** F2-01, F2-03
- **Módulo:** Mural (cliente) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M30 — [médio] Editar o lembrete de um recado fora da primeira página não atualiza nem o aparelho do autor

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/MuralFeedView.swift:114-116`; `client/FridgeMagnet/Features/Mural/MuralFeedViewModel.swift:105`
- **Cenário de falha:** recado de 10 dias atrás com lembrete para sábado; o autor muda a hora ou remove o lembrete. No aparelho dele a requisição antiga continua e toca no horário velho.
- **Correção sugerida:** reconciliar `[recadoAtualizado]` no sucesso da edição, como `insertLocally` já faz.
- **Item do catálogo:** F2-04
- **Módulo:** Mural (cliente) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M31 — [médio] Foto em formato fora da lista do servidor derruba o lote inteiro

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/PhotoMetadataReader.swift:20-29`; `client/FridgeMagnet/Features/Mural/ComposeRecadoView.swift:240-244`; `client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift:373-384`; `RecadoPhotoController.swift:27-36`
- **Cenário de falha:** 4 fotos HEIC e 1 GIF; nenhuma sobe, e o achado de duplicação entra em cena.
- **Correção sugerida:** converter no cliente (ImageIO) para JPEG ou HEIC o que estiver fora da lista, reduzindo o tamanho acima de um limite; mensagem específica para tipo ou tamanho.
- **Item do catálogo:** F2-01
- **Módulo:** Mural (cliente) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M32 — [médio] Links de foto vencem em 1 hora e o feed não se renova

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/MuralFeedViewModel.swift:45`; `client/FridgeMagnet/Features/Mural/MuralFeedView.swift:62-64`; `Shared/Sources/FridgeMagnetShared/RecadoPhotoDTO.swift:118-131`; `RecadoPhotoController.swift:44`
- **Cenário de falha:** no Mac, o app fica aberto a tarde toda; depois de uma hora, rolar o feed mostra quadrados em branco no lugar das fotos.
- **Correção sugerida:** renovar URLs quando faltar pouco para `expiresAt` (ou na falha do `AsyncImage`), recarregar quando a cena volta a ficar ativa e, no macOS, comando de recarregar (botão ou Cmd-R).
- **Item do catálogo:** F2-01, F2-03 (paridade no macOS)
- **Módulo:** Mural (cliente) · **Confiança:** Hipótese do revisor — confirmar antes de corrigir.

### M33 — [médio] O arquivo original vai para o armazenamento com o metadado que tiver, provavelmente GPS

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/ComposeRecadoView.swift:279-290`; `client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift:394`; `client/FridgeMagnet/Features/Mural/PhotoMetadataReader.swift:31-34`
- **Cenário de falha:** foto do filho na porta da escola; o arquivo baixado pelo link assinado traz latitude e longitude da escola, sem ninguém ter escolhido localização (F2-02 fez da localização uma escolha explícita).
- **Correção sugerida:** regravar a imagem antes do envio com `kCGImageMetadataShouldExcludeGPS` (ou sem metadado; a data já viaja no item de confirm).
- **Item do catálogo:** F2-02, R3 (crianças)
- **Módulo:** Mural (cliente) · **Confiança:** Hipótese do revisor — confirmar antes de corrigir.

### M34 — [médio] O teste do confirm promete "só as chaves que subiram" e só conta chamadas

- **Arquivo e linha:** `client/FridgeMagnetTests/ComposeRecadoViewModelTests.swift:499-524`
- **Cenário de falha:** se o código confirmasse as três chaves, o teste passaria; no servidor, a chave que não chegou faz o confirm inteiro voltar 409 e marca as três como falhadas.
- **Correção sugerida:** decodificar `recorder.lastBody` e afirmar as chaves `key-0` e `key-2`.
- **Item do catálogo:** F2-01
- **Módulo:** Mural (cliente) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M35 — [médio] Recado recém-postado com foto aparece sem a foto

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/MuralFeedViewModel.swift:191-195`; `client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift:303-327`; `client/FridgeMagnet/Features/Mural/MuralFeedView.swift:118-123`; `client/FridgeMagnetTests/MuralFeedViewModelTests.swift:618-636`
- **Cenário de falha:** a pessoa posta 3 fotos do almoço e o cartão aparece só com o texto. Achando que falhou, posta de novo.
- **Correção sugerida:** depois do confirm, montar `photos` com os `ConfirmedPhotoDTO` e buscar as URLs desse recado; ou recarregar do topo quando houve foto.
- **Item do catálogo:** F2-01
- **Módulo:** Mural (cliente) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M36 — [médio] Tirar a própria reação apaga da tela as reações dos outros

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/RecadoDetailViewModel.swift:37-40`; `client/FridgeMagnet/Features/Mural/MuralFeedViewModel.swift:225-228`; `RecadoController.swift:598-621`; `client/FridgeMagnetTests/MuralFeedViewModelTests.swift:820-836`
- **Cenário de falha:** recado com ❤️ 4 (dos outros) e 😂 meu; toco 😂 para tirar e o cartão fica sem nenhuma reação até a próxima recarga, no feed e no detalhe.
- **Correção sugerida:** no 204, manter o resultado otimista (ou o servidor devolver 200 com o resumo). Teste com reações de terceiros.
- **Item do catálogo:** F2-01
- **Módulo:** Mural (cliente) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M37 — [médio] Toda recarga do topo troca a lista pelo esqueleto e joga a pessoa para o topo

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/MuralFeedViewModel.swift:85-88`; `client/FridgeMagnet/Features/Mural/MuralFeedView.swift:59-61`; `client/FridgeMagnetTests/MuralFeedViewModelTests.swift:1171-1199`
- **Cenário de falha:** a pessoa abre o 15º recado, lê os comentários, fecha e está de volta ao topo. Arquiva um recado e vê a lista inteira virar três cartões cinza.
- **Correção sugerida:** recarga com lista boa mantém `.loaded` e troca os itens no fim (indicador de atualização separado); o teste do arquivar deve afirmar sobre o que `state` expõe.
- **Item do catálogo:** F2-01, F2-03
- **Módulo:** Mural (cliente) · **Confiança:** Hipótese do revisor — confirmar antes de corrigir.

### M38 — [médio] `sequence` e `nextCursor` mostram a cada casa um contador global de recados de todas as casas

- **Arquivo e linha:** `Shared/Sources/FridgeMagnetShared/RecadoDTO.swift:166`; `backend/Sources/App/Migrations/CreateRecadoSchema.swift:96-102`; `backend/Sources/App/Controllers/RecadoController.swift:180-183`; `backend/Sources/App/Controllers/RecadoController.swift:293`
- **Cenário de falha:** qualquer pessoa que crie conta e casa publica um recado, lê `sequence` na resposta e apaga o recado, a cada minuto. A diferença entre duas leituras conta quantos recados as outras casas criaram no intervalo. Com duas casas no sistema (a do Joel e uma segunda família no dogfooding), a outra família descobre o ritmo exato de postagem da casa do Joel ao longo do dia.
- **Correção sugerida:** tirar `sequence` do `RecadoDTO` e trocar `nextCursor: Int64?` por um cursor opaco. Duas formas: a `sequence` cifrada ou assinada pelo servidor, ou o `id` do último recado da página, que o servidor resolve sob RLS (`WHERE sequence < (SELECT sequence FROM recados WHERE id = $1)`); com o `id`, apagar esse recado encerra a paginação, o que precisa de tratamento. Outra saída é um contador por casa.
- **Item do catálogo:** T01 ("nenhum dado de uma casa aparece para outra"), R2, F2-01.
- **Módulo:** Camada compartilhada, Mural (backend) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.
- **Fundido com:** O `sequence` é global e expõe o volume de recados de todas as casas

### M39 — [médio] O contrato não tem teste próprio, a chave do JSON é o nome da propriedade e os testes de injeção usam a grafia errada

- **Arquivo e linha:** `Shared/Package.swift:16-18`; `Shared/Sources/FridgeMagnetShared/RecadoDTO.swift:156-264`; `HouseholdDTO.swift:74-102`; `RecadoPhotoDTO.swift:119-153`
- **Cenário de falha:** (1) alguém troca `authorID` por `authorId` para casar com a documentação; as duas suítes passam e todo app instalado deixa de decodificar o mural. (2) alguém acrescenta `householdID: UUID?` a `CreateRecadoRequest` seguindo a convenção e o controller passa a lê-lo; `testPostWithForgedAuthorAndHouseholdInBodyIsIgnored` continua verde porque manda `householdId`.
- **Correção sugerida:** um target de teste no pacote com JSON de referência por DTO (codificar e comparar com texto literal; decodificar texto literal); um teste por pedido que compare o conjunto exato de chaves com uma lista permitida, o que pega campo novo em qualquer grafia; testes de injeção mandando as duas grafias; `CodingKeys` explícitas nos tipos de resposta.
- **Item do catálogo:** R2, T04, R6 (TDD).
- **Módulo:** Camada compartilhada · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M40 — [médio] O nome de exibição do login não passa pela validação do perfil e, no Microsoft, será o e-mail da conta

- **Arquivo e linha:** `Shared/Sources/FridgeMagnetShared/AuthDTO.swift:27-31`; `backend/Sources/App/Controllers/AuthController.swift:66-69`; `client/FridgeMagnet/Core/Auth/MicrosoftSignInService.swift:103`; `backend/Sources/App/Identity/MicrosoftTokenVerifier.swift:103`
- **Cenário de falha:** quando o standby de OAuth acabar, quem entrar pela primeira vez com Microsoft fica com o nome `fulano@outlook.com`. Os outros membros veem o e-mail em `MemberDTO.displayName`, `RecadoDTO.authorDisplayName`, `CommentDTO.authorDisplayName` e `MentionDTO.displayName`, e o push de menção mostra "fulano@outlook.com marcou você num recado" na tela bloqueada de cada pessoa marcada.
- **Correção sugerida:** aplicar no login a mesma normalização do PATCH (trim, de 1 a 80, descartando o valor inválido em vez de recusar o login). Para Google e Microsoft, o servidor pode tirar o nome da claim `name` do token já verificado, que é a fonte confiável (zero-trust); o corpo só precisa trazer nome no caso da Apple, que não põe nome no token. No cliente Microsoft, usar a claim `name` em vez de `username`.
- **Item do catálogo:** F1-01, F1-05, R1, R3 (e-mail em texto de notificação na tela bloqueada).
- **Módulo:** Camada compartilhada, Autenticação e sessão, Autenticação e sessão · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.
- **Fundido com:** O nome de exibição de quem entra com Microsoft é o e-mail; `/auth/session` grava o nome sem validar e devolve e-mail não verificado

### M41 — [médio] Entitlements não declaram o grupo de keychain que o MSAL usa por padrão

- **Arquivo e linha:** `client/project.yml:127-130`; `client/FridgeMagnet/Core/Auth/MicrosoftSignInService.swift:57-58`
- **Cenário de falha:** quando o standby de OAuth acabar, o login Microsoft completa a etapa web e falha ao gravar o cache no keychain (no iOS, erro de entitlement -34018). O usuário vê falha de login numa das três contas obrigatórias.
- **Correção sugerida:** `config.cacheConfig.keychainSharingGroup = Bundle.main.bundleIdentifier`, que é a forma documentada pelo MSAL para usar o grupo do próprio app, mantendo o entitlement atual. Outra saída é declarar os grupos padrão do MSAL.
- **Item do catálogo:** F1-01, R4
- **Módulo:** Configuração e segredos · **Confiança:** Hipótese do revisor — confirmar antes de corrigir.

### M42 — [médio] O cliente não versiona o lockfile do SPM: GoogleSignIn, MSAL e 7 pacotes transitivos flutuam

- **Arquivo e linha:** `client/project.yml:21-41`
- **Cenário de falha:** um clone novo do repositório público, ou uma resolução nova depois de apagar o `.xcodeproj` (que é gerado), puxa a versão mais recente de cada SDK de autenticação. Isso pula a verificação de legitimidade que R4 exige, e o build do Joel deixa de ser reproduzível.
- **Correção sugerida:** Versionar o lockfile, por exemplo como `client/Package.resolved`.
- **Item do catálogo:** R4
- **Módulo:** Configuração e segredos · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M43 — [médio] O processo que serve requisições exige e mantém a credencial do dono do schema

- **Arquivo e linha:** `backend/Sources/App/configure.swift:97-114`; `scripts/dev-backend.sh:5-9`
- **Cenário de falha:** (a) Qualquer vazamento do ambiente do processo (dump de crash, log de variáveis, leitura de `/proc/self/environ` por outra falha) entrega a credencial que desliga a RLS, e não só a de runtime.
- **Correção sugerida:** Tirar `autoMigrate()` de `configure` e deixar a migration só no comando `migrate`, que o Vapor já oferece.
- **Item do catálogo:** R2, T04
- **Módulo:** Configuração e segredos · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### M44 — [médio] Sem `APPLE_AUDIENCE` o backend sobe e nenhum login funciona; audience e topic nunca aparecem no boot

- **Arquivo e linha:** `backend/Sources/App/configure.swift:57-79`; `backend/Sources/App/Controllers/AuthController.swift:39-42`
- **Cenário de falha:** 1. Depois da troca de nome, o ambiente local ainda tem `APPLE_AUDIENCE` e `APNS_TOPIC` com o identificador antigo (pendência de T09). 2. O backend sobe sem erro. 3. O app novo, `com.fridgemagnet.app`, falha no login para todo mundo, e o diagnóstico depende de ler os logs de cada requisição.
- **Correção sugerida:** Fora de `.testing`, abortar o boot se `APPLE_AUDIENCE` faltar ou vier vazia: Apple é o único provedor ativo no MVP.
- **Item do catálogo:** T09, F1-01
- **Módulo:** Configuração e segredos · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

## Baixo

### B1 — [baixo] `fatalError` em caminho de requisição e corrida no primeiro login

- **Arquivo e linha:** `backend/Sources/App/Identity/IdentityResolver.swift:91-93`; `backend/Sources/App/Identity/SessionService.swift:53-55`
- **Cenário de falha:** alguém novo entra ao mesmo tempo no iPhone (Apple) e no Mac (Google) com o mesmo e-mail → duas contas permanentes.
- **Correção sugerida:** `throw Abort(.internalServerError)` no lugar dos `fatalError`; no resolver, capturar a violação de unicidade e reler por `(provider, subject)`; `ORDER BY created_at` na busca por e-mail.
- **Item do catálogo:** F1-01.
- **Módulo:** Autenticação e sessão · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B2 — [baixo] Aviso de concorrência em `SessionStore.swift:25` e handlers registrados numa `Task` solta

- **Arquivo e linha:** `client/FridgeMagnet/Core/Auth/SessionStore.swift:24-28`; `client/FridgeMagnet/Core/Push/PushRegistrationService.swift:103-108`
- **Cenário de falha:** nenhum imediato; se a ordem inverter, uma falha de renovação no primeiro `hydrate` deixa o app em `.loading` (por causa do `catch` de `SessionStore.swift:90-93`).
- **Correção sugerida:** `Task { [weak self] in ... }` no nível externo, como já faz o `PushRegistrationService`; a correção do achado das instâncias (tratar `sessionExpired` no `SessionStore`) elimina a dependência de ordem.
- **Item do catálogo:** R4.
- **Módulo:** Autenticação e sessão · **Confiança:** Hipótese do revisor — confirmar antes de corrigir.

### B3 — [baixo] Keychain: item vai para backup, no macOS cai no keychain de arquivo, e a gravação não é atômica

- **Arquivo e linha:** `client/FridgeMagnet/Core/Auth/KeychainTokenStore.swift:36-43`
- **Cenário de falha:** o backup do iPhone antigo é restaurado num novo e os dois seguem em uso → compartilham a mesma família de tokens, e a primeira renovação do segundo aparelho revoga a família e derruba os dois.
- **Correção sugerida:** `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, `kSecUseDataProtectionKeychain: true`, e `SecItemUpdate` com `SecItemAdd` só quando o item não existe, devolvendo o status.
- **Item do catálogo:** F1-03, R3.
- **Módulo:** Autenticação e sessão · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B4 — [baixo] Login da Apple e do Google sem nonce

- **Arquivo e linha:** `client/FridgeMagnet/Core/Auth/AppleSignInService.swift:30-43`; `client/FridgeMagnet/Core/Auth/GoogleSignInService.swift:63-72`
- **Cenário de falha:** um token do app que vaze por qualquer canal dentro da validade (ferramenta de depuração, log de terceiro) vira uma sessão de 30 dias renovável.
- **Correção sugerida:** o cliente gera um nonce aleatório, manda o SHA-256 ao provedor e o valor cru no `SessionRequest`; o backend confere a claim `nonce`. A Apple e o GoogleSignIn 9 aceitam nonce.
- **Item do catálogo:** F1-01, R1.
- **Módulo:** Autenticação e sessão · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B5 — [baixo] O app não reage à revogação do Sign in with Apple

- **Arquivo e linha:** `client/FridgeMagnet/Core/Auth/SessionStore.swift:36-42`; `client/FridgeMagnet/Core/Auth/AppleSignInService.swift`
- **Cenário de falha:** a pessoa revoga o acesso nos Ajustes achando que saiu do app → o app segue aberto na casa dela.
- **Correção sugerida:** guardar o `user` da credencial Apple e, no `hydrate` e ao receber `credentialRevokedNotification`, consultar `getCredentialState(forUserID:)` e chamar `signOut()` em `.revoked`.
- **Item do catálogo:** F1-03, F1-01.
- **Módulo:** Autenticação e sessão · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B6 — [baixo] Verificação do identity token: cache de JWKS sem nova busca e erros com status enganoso

- **Arquivo e linha:** `backend/Sources/App/Identity/AppleTokenVerifier.swift:60-74`; `GoogleTokenVerifier.swift:61-75`; `MicrosoftTokenVerifier.swift:119-142`; `backend/Sources/App/Controllers/AuthController.swift:39-53`
- **Cenário de falha:** o provedor começa a assinar com uma chave nova dentro da janela de cache → logins recusados por até 1 h.
- **Correção sugerida:** em `kid` desconhecido, invalidar e buscar uma vez, com limite de frequência; falha de JWKS → 503; provedor não configurado → 400 ou 501 com log em nível menor.
- **Item do catálogo:** F1-01.
- **Módulo:** Autenticação e sessão · **Confiança:** Hipótese do revisor — confirmar antes de corrigir.

### B7 — [baixo] `FOR UPDATE` na linha da casa bloqueia inserções de outros módulos na mesma casa

- **Arquivo e linha:** `backend/Sources/App/Controllers/HouseholdController.swift:550-558`
- **Cenário de falha:** uma requisição de recado lenta (a transação dura a requisição inteira) atrasa um `join` ou uma saída na mesma casa, e vice-versa. Só latência.
- **Correção sugerida:** `FOR NO KEY UPDATE`.
- **Item do catálogo:** F1-02, T01
- **Módulo:** Casa, convite e membros · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B8 — [baixo] `household_invites` sem `FORCE` e função `SECURITY DEFINER` do dono: desvio de R2 e endurecimento incompleto

- **Arquivo e linha:** `backend/Sources/App/Migrations/CreateHouseholdInvites.swift:32-44`; `backend/Sources/App/Models/HouseholdInvite.swift:7-10`
- **Cenário de falha:** alguém liga `FORCE` na tabela para fechar o desvio → nenhum convite funciona mais e os testes de join quebram sem pista da causa; ou um papel extra no banco consegue resolver códigos de qualquer casa.
- **Correção sugerida:** manter `FORCE` e trocar o mecanismo: policy `FOR SELECT USING (code = NULLIF(current_setting('app.invite_code', true), ''))`, com o `join` aplicando `app.invite_code` por `set_config(..., true)` e lendo direto como `fridgemagnet_app` (sem `SECURITY DEFINER`); ou um papel `NOLOGIN BYPASSRLS` só para ser dono das funções.
- **Item do catálogo:** R2 (desvio a confirmar com o Joel), T04
- **Módulo:** Casa, convite e membros · **Confiança:** Rebaixado de médio para baixo pelo controlador: FORCE só afeta o dono da tabela, e o papel de runtime não é o dono, então a RLS vale para ele; resta o desvio do padrão e o endurecimento da função.

### B9 — [baixo] Checagens feitas antes do lock não são refeitas depois dele

- **Arquivo e linha:** `backend/Sources/App/Controllers/HouseholdController.swift:362-378`; `RequireRoleMiddleware.swift:27`
- **Cenário de falha:** janelas de milissegundos; o caso mais visível é o duplo envio do mesmo código em dois aparelhos → um deles recebe 500.
- **Correção sugerida:** reler o membro (e o papel do requisitante) depois de `lockHouseholdRow`; refazer a checagem de vínculo existente depois do lock.
- **Item do catálogo:** F1-02 ("A casa nunca fica sem admin")
- **Módulo:** Casa, convite e membros · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B10 — [baixo] Lacunas menores de teste

- **Arquivo e linha:** `backend/Tests/AppTests/MembershipTests.swift:294-313`; `backend/Tests/AppTests/RoleEnforcementTests.swift:287-309`; `RoleEnforcementTests.swift:337-360`; `backend/Tests/AppTests/RLSIsolationTests.swift:53-112`
- **Cenário de falha:** trocar `set_config(..., true)` por `false` não derruba nenhum teste.
- **Correção sugerida:** acrescentar as asserções citadas. Para medir os testes de corrida (`InviteTests.swift:233-269`), eu rodaria `testJoinRejectsAtCapacity` umas 20 vezes numa worktree com `lockHouseholdRow` comentado, para ver se ele falha sempre ou só às vezes.
- **Item do catálogo:** F1-02, R2, T04
- **Módulo:** Casa, convite e membros · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B11 — [baixo] Nova tentativa após colisão de código não funciona dentro da transação

- **Arquivo e linha:** `backend/Sources/App/Controllers/HouseholdController.swift:149-169`; `backend/.build/checkouts/fluent-postgres-driver/Sources/FluentPostgresDriver/PostgresError+Database.swift:58-70`
- **Cenário de falha:** probabilidade desprezível hoje (k/887 mi por convite), mas o comentário promete um comportamento que não existe.
- **Correção sugerida:** `SAVEPOINT`/`ROLLBACK TO SAVEPOINT` por tentativa, ou `INSERT ... ON CONFLICT (code) DO NOTHING RETURNING id` repetindo quando vier vazio.
- **Item do catálogo:** F1-02
- **Módulo:** Casa, convite e membros · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B12 — [baixo] A policy de device_tokens aceita gravar linha de outra casa, e o fan-out depende só da RLS

- **Arquivo e linha:** `backend/Sources/App/Migrations/CreateDeviceTokens.swift:49-55`; `backend/Sources/App/Controllers/RecadoController.swift:1251-1253`
- **Cenário de falha:** uma rota futura que grave token com a casa errada não é barrada pelo banco; um fan-out futuro que inclua o próprio requisitante leva as linhas dele registradas em outras casas.
- **Correção sugerida:** `WITH CHECK (household_id = current_household_id)` na policy (a cláusula do usuário fica só no USING, para achar a linha que vai mudar de casa) e `.filter(\.$household.$id == context.householdID)` em `enqueueMentionPushes`, como `pushTest` já faz.
- **Item do catálogo:** R2
- **Módulo:** Push e device tokens · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B13 — [baixo] O texto do primer promete avisos que não existem

- **Arquivo e linha:** `client/FridgeMagnet/DesignSystem/FMTheme.swift:249, 254`
- **Cenário de falha:** a pessoa ativa esperando aviso de todo recado e de remédio, e não recebe; quem recusa segue a orientação e não volta a receber menções.
- **Correção sugerida:** algo como "Assim você fica sabendo quando alguém te marca num recado e na hora dos lembretes."
- **Item do catálogo:** F1-04 ("com o motivo dito"), R5
- **Módulo:** Push e device tokens · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B14 — [baixo] A chave de foto aceita qualquer extensão no confirm

- **Arquivo e linha:** `backend/Sources/App/Controllers/RecadoPhotoController.swift:431-438`; `backend/Sources/App/Storage/ObjectStorageClient.swift:157-162`
- **Cenário de falha:** hipótese. Uma chave com `..` só causaria dano se o R2 normalizasse o caminho depois de conferir a assinatura, e ainda exigiria conhecer as chaves de outra casa, que são UUIDs aleatórios nunca expostos fora dela.
- **Correção sugerida:** exigir que a extensão seja exatamente um dos valores de `allowedContentTypes` (regex fechada), ou aceitar só chaves que o próprio servidor emitiu.
- **Item do catálogo:** F2-01, R2
- **Módulo:** Mural (backend) · **Confiança:** Hipótese do revisor — confirmar antes de corrigir.

### B15 — [baixo] Dois testes prometem mais do que verificam

- **Arquivo e linha:** `backend/Tests/AppTests/RecadoFeedPaginationTests.swift:263`; `backend/Tests/AppTests/RecadoRLSIsolationTests.swift:189-212`
- **Cenário de falha:** uma migration futura acrescenta uma coluna obrigatória em `recados`. O INSERT do teste passa a falhar por NOT NULL, e o teste continua verde mesmo com a RLS quebrada.
- **Correção sugerida:** renomear o primeiro, ou arquivar um recado de verdade nele; no segundo, conferir que o erro tem SQLSTATE `42501`.
- **Item do catálogo:** R2, F2-01
- **Módulo:** Mural (backend) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B16 — [baixo] Duas corridas viram 500: troca rápida de reação e dois confirms simultâneos

- **Arquivo e linha:** `backend/Sources/App/Controllers/RecadoController.swift:572-587`; `backend/Sources/App/Controllers/RecadoPhotoController.swift:251-270`; `backend/Sources/App/Migrations/CreateRecadoSchema.swift:41`
- **Cenário de falha:** num recado sem reação, a pessoa toca ❤️ e logo 😂. O 😂 é desfeito na tela, e o servidor guarda ❤️.
- **Correção sugerida:** Reação: `INSERT ... ON CONFLICT (recado_id, user_id) DO UPDATE SET kind = EXCLUDED.kind`.
- **Item do catálogo:** F2-01
- **Módulo:** Mural (backend) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B17 — [baixo] O feed faz consultas em cascata (N+1) e `downloadURLs` aceita ids sem teto

- **Arquivo e linha:** `backend/Sources/App/Controllers/RecadoController.swift:940-1050`; `backend/Sources/App/Controllers/RecadoPhotoController.swift:293-304`
- **Cenário de falha:** com 50 fixados com comentários, a primeira carga do feed passa de 800 consultas.
- **Correção sugerida:** carregar os filhos em lote, com `recado_id IN (...)` agrupado em memória, e limitar `recadoIDs` (por exemplo, a 100).
- **Item do catálogo:** F2-01
- **Módulo:** Mural (backend) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B18 — [baixo] O limite real de texto é o padrão de 16 KB do Vapor, não os 20 000 caracteres

- **Arquivo e linha:** `backend/Sources/App/Controllers/RecadoController.swift:32-36`; `backend/Sources/App/configure.swift:92-230`; `backend/.build/checkouts/vapor/Sources/Vapor/Routing/Routes.swift:51`
- **Cenário de falha:** alguém cola um aviso longo da escola, de 18 KB, toca em Postar e recebe o erro genérico de publicação, sem saber o motivo.
- **Correção sugerida:** Usar `body: .collect(maxSize: "256kb")` nas rotas de texto, ou ajustar o padrão, e manter o teto de caracteres como a guarda com erro tipado.
- **Item do catálogo:** F2-01 ("texto sem limite rígido")
- **Módulo:** Mural (backend) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B19 — [baixo] Outros tetos silenciosos: comentários além do 200º e arquivados além do 200º

- **Arquivo e linha:** `backend/Sources/App/Controllers/RecadoController.swift:646-651`
- **Cenário de falha:** no 201º comentário de um recado "lista de compras", quem comenta não vê o próprio comentário ao abrir "Ver todos os 201 comentários".
- **Correção sugerida:** paginar, ou ao menos pegar os 200 mais recentes e reordenar. Nos arquivados, paginação simples.
- **Item do catálogo:** F2-01, F2-03
- **Módulo:** Mural (backend) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B20 — [baixo] "Concluir" no seletor de menção antes de a lista carregar apaga a seleção

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/MentionPickerView.swift:57-63`
- **Cenário de falha:** com rede lenta ou com erro ao carregar membros, a pessoa reabre o seletor e toca Concluir; as menções já escolhidas no compose ou no comentário somem.
- **Correção sugerida:** desabilitar Concluir fora de `.loaded`, ou devolver a seleção inicial sem mudança.
- **Item do catálogo:** F2-01
- **Módulo:** Mural (cliente) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B21 — [baixo] A folha de lembrete abre com combinação inválida perto da hora cheia

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/ReminderConfigView.swift:33-34`
- **Cenário de falha:** às 10:50 a folha abre com a dica "cairia no passado" e o botão desabilitado antes de a pessoa mexer em qualquer coisa.
- **Correção sugerida:** se o padrão cair no passado, usar a hora cheia seguinte.
- **Item do catálogo:** F2-04
- **Módulo:** Mural (cliente) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B22 — [baixo] A reconciliação deixa a requisição antiga em dois casos

- **Arquivo e linha:** `client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift:268-274`
- **Cenário de falha:** o autor antecipa o evento para daqui a 10 min com lembrete de 15 min; no aparelho do pai, que reconcilia depois, a requisição antiga continua e toca no horário velho, com o texto velho.
- **Correção sugerida:** com disparo no passado, remover se a pendente é de calendário e o instante difere; comparar também o título.
- **Item do catálogo:** F2-04
- **Módulo:** Mural (cliente) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B23 — [baixo] Apagar com falha não dá nenhum retorno

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/MuralFeedView.swift:278-293`
- **Cenário de falha:** backend parado; a pessoa confirma "Apagar" e nada acontece.
- **Correção sugerida:** mover o apagar para o view-model e reutilizar a mensagem compartilhada.
- **Item do catálogo:** F2-01
- **Módulo:** Mural (cliente) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B24 — [baixo] Carregar mais: cancelamento vira falha e a recarga não invalida a página em voo

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/MuralFeedViewModel.swift:154-179`; `client/FridgeMagnet/Features/Mural/MuralFeedView.swift:180-184`
- **Cenário de falha:** a pessoa rola até o fim e volta rápido; ao descer de novo, vê a mensagem de falha por um instante. Rede lenta mais pull-to-refresh pode deixar um buraco de páginas no meio do feed.
- **Correção sugerida:** ignorar `CancellationError` e `URLError.cancelled`; número de geração conferido antes de aplicar a página.
- **Item do catálogo:** F2-01
- **Módulo:** Mural (cliente) · **Confiança:** Hipótese do revisor — confirmar antes de corrigir.

### B25 — [baixo] Comentar com a lista em erro ou carregando troca a lista pelo comentário novo

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/RecadoDetailViewModel.swift:143-148`
- **Cenário de falha:** a lista de 6 comentários falhou ao recarregar e ficou visível; a pessoa comenta e a tela passa a mostrar só o comentário dela.
- **Correção sugerida:** acrescentar à `lastGood` e recarregar em seguida.
- **Item do catálogo:** F2-01
- **Módulo:** Mural (cliente) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B26 — [baixo] O teste do completador compara lista vazia com lista vazia

- **Arquivo e linha:** `client/FridgeMagnetTests/LocationSearchServiceTests.swift:45-54`
- **Cenário de falha:** se `completerDidUpdateResults` não publicasse nada, a asserção de "publica a lista recebida" continuaria passando.
- **Correção sugerida:** costura para injetar resultados, ou afirmar só a limpeza do erro, com nome condizente.
- **Item do catálogo:** F2-02
- **Módulo:** Mural (cliente) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B27 — [baixo] O teto de pendentes conta outros módulos e o gatilho não tem fuso

- **Arquivo e linha:** `client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift:241-248`
- **Cenário de falha:** quando Remédios agendar notificações, um lembrete de remédio pode ser removido para caber um de recado; numa viagem, o lembrete toca na hora local errada até a próxima reconciliação.
- **Correção sugerida:** filtrar pelo prefixo `recado-`; componentes com fuso ou gatilho por intervalo.
- **Item do catálogo:** F2-04 (risco latente para F4)
- **Módulo:** Mural (cliente) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B28 — [baixo] Os quatro avisos do compilador

- **Arquivo e linha:** `client/FridgeMagnet/DesignSystem/FMStyles.swift:489`; `client/FridgeMagnet/Features/Mural/LocationSearchService.swift:43`; `client/FridgeMagnet/Features/Mural/RecadoCard.swift:7`; `client/FridgeMagnetTests/PhotoMetadataReaderTests.swift:120`
- **Cenário de falha:** nenhum imediato.
- **Correção sugerida:** `let onTextChange: @MainActor (String) -> Void` (função isolada ao MainActor é Sendable) ou receber `Binding<String>`; `item.location.coordinate` sob `#available(iOS 26, macOS 26, *)`, mantendo `placemark` no iOS 18; declarar `Identifiable` no próprio `Shared` (os dois tipos já têm `id: UUID`); `nonisolated static func shouldDisplay` (função pura), em vez de isolar o teste.
- **Item do catálogo:** R4
- **Módulo:** Mural (cliente), Camada compartilhada · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.
- **Fundido com:** O cliente declara `Identifiable` retroativo em dois DTOs

### B29 — [baixo] Recado desafixado por outro membro aparece duas vezes durante a rolagem

- **Arquivo e linha:** `client/FridgeMagnet/Features/Mural/MuralFeedViewModel.swift:164-165`; `RecadoController.swift:271-275`
- **Cenário de falha:** um recado do bloco de fixados é desafixado por outro membro; ao rolar, ele volta numa página seguinte e aparece no bloco e no fluxo, e a reação nele atualiza só a cópia do fluxo.
- **Correção sugerida:** deduplicar contra `items + pinnedItems`.
- **Item do catálogo:** F2-03
- **Módulo:** Mural (cliente) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B30 — [baixo] Texto em inglês e fora do componente de cópia

- **Arquivo e linha:** `client/FridgeMagnet/DesignSystem/FMStyles.swift:272`; `client/FridgeMagnet/Features/Mural/RecadoCard.swift:278`
- **Cenário de falha:** aparelho em inglês mostra horário em inglês; usuário de VoiceOver ouve os nomes em inglês.
- **Correção sugerida:** rótulos de reação em `FMCopy` mais o traço `.isSelected`; `date.formatted(.relative(presentation: .named))` com locale `pt_BR`.
- **Item do catálogo:** R5, F2-01
- **Módulo:** Mural (cliente) · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B31 — [baixo] `UpdateRecadoRequest` mistura duas semânticas sem regra para campo novo

- **Arquivo e linha:** `Shared/Sources/FridgeMagnetShared/RecadoDTO.swift:399-470`; `backend/Sources/App/Controllers/RecadoController.swift:428-449`
- **Cenário de falha:** a Fase 3 acrescenta ao recado um vínculo de agenda com semântica de substituição; um membro com app antigo corrige uma vírgula no recado e apaga o vínculo.
- **Correção sugerida:** registrar no tipo que todo campo novo de `UpdateRecadoRequest` usa presença, documentar a ausência de `text`, e avaliar levar a localização para presença antes da App Store.
- **Item do catálogo:** F2-03, F2-04.
- **Módulo:** Camada compartilhada · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B32 — [baixo] `UserDTO.email` contradiz a própria documentação e ninguém o lê

- **Arquivo e linha:** `Shared/Sources/FridgeMagnetShared/AuthDTO.swift:136-145`; `backend/Sources/App/Controllers/AuthController.swift:81-85`; `backend/Sources/App/Identity/SessionService.swift:87-92`; `backend/Sources/App/Identity/MicrosoftTokenVerifier.swift:103`
- **Cenário de falha:** o mesmo usuário recebe e-mail no login e nulo na renovação. Uma tela futura que mostrar o e-mail exibe um valor não verificado, ou um valor que some depois de 15 minutos.
- **Correção sugerida:** tirar o campo do contrato, ou preenchê-lo do banco só quando verificado, igual nos dois caminhos.
- **Item do catálogo:** F1-01, R1.
- **Módulo:** Camada compartilhada · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B33 — [baixo] A chave de objeto e a URL assinada mostram a organização do armazenamento

- **Arquivo e linha:** `Shared/Sources/FridgeMagnetShared/RecadoPhotoDTO.swift:35-45`; `backend/Sources/App/Controllers/RecadoPhotoController.swift:420-438`; `backend/Sources/App/Storage/R2Config.swift:20`
- **Cenário de falha:** nenhuma falha hoje. Uma mudança futura que afrouxe `RecadoPhotoObjectKey.validate` reabre o oráculo de objeto alheio descrito em T-02-27.
- **Correção sugerida:** devolver um `uploadID` opaco (o UUID do sufixo) e remontar a chave no servidor com a casa do contexto, o recado da rota e esse id.
- **Item do catálogo:** R1 ("detalhe de arquitetura do backend"), F2-01.
- **Módulo:** Camada compartilhada · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B34 — [baixo] Data civil da foto viaja como instante

- **Arquivo e linha:** `Shared/Sources/FridgeMagnetShared/RecadoPhotoDTO.swift:66-69`; `Shared/Sources/FridgeMagnetShared/RecadoDTO.swift:40`; `client/FridgeMagnet/Features/Mural/PhotoMetadataReader.swift:46-57`
- **Cenário de falha:** foto tirada às 00:30 em São Paulo e vista por um membro em Manaus (uma hora a menos) aparece como tirada no dia anterior.
- **Correção sugerida:** usar `OffsetTimeOriginal` quando existir, ou mandar a data civil como texto `yyyy-MM-dd` só para exibição.
- **Item do catálogo:** F2-02.
- **Módulo:** Camada compartilhada · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B35 — [baixo] Dois formatos de corpo de erro, e o do framework expõe nome de tipo interno

- **Arquivo e linha:** `Shared/Sources/FridgeMagnetShared/APIError.swift:20`; `backend/.build/checkouts/vapor/Sources/Vapor/Error/AbortError.swift:46-81`; `backend/.build/checkouts/vapor/Sources/Vapor/Middleware/ErrorMiddleware.swift:21-57`; `backend/Sources/App/Controllers/DeviceController.swift:69-73`
- **Cenário de falha:** um 404 ou um 500 chega ao cliente como `.http(status:)` sem código; quem chama a API à mão lê nomes de tipo do backend no `reason`.
- **Correção sugerida:** um `ErrorMiddleware` próprio que traduza `DecodingError` em `APIErrorResponse(.validation, "Requisição inválida.")`, 404 num código `notFound` e 500 em `internalError`; um único código de convite; mensagens revistas em português.
- **Item do catálogo:** R1, R5, F1-02.
- **Módulo:** Camada compartilhada · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B36 — [baixo] Peças de um lado só e campos sem consumidor no pacote compartilhado

- **Arquivo e linha:** `Shared/Sources/FridgeMagnetShared/AuthDTO.swift:100-108`; `RecadoDTO.swift:15-24`; `RecadoPhotoDTO.swift:38`; `HouseholdDTO.swift:27-29`
- **Cenário de falha:** só o último item tem cenário de falha, e depende de código futuro.
- **Correção sugerida:** mover `SessionPolicy` para o backend; tirar os padrões `= Date()` e passar a data nas fixtures; podar os campos sem uso antes de congelar o contrato da App Store.
- **Item do catálogo:** R1 ("client burro").
- **Módulo:** Camada compartilhada · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B37 — [baixo] `dev-db.sh` registra o Postgres como item de login com nome genérico

- **Arquivo e linha:** `scripts/dev-db.sh:31-32`
- **Cenário de falha:** depois de rodar o `dev-db.sh`, aparece "postgres" em Itens de Início, sem dizer de qual projeto é.
- **Correção sugerida:** usar `brew services run postgresql@17`, que sobe o serviço sem registrar no login; ou criar um agente conforme a G1, conferido com `sfltool dumpbtm`.
- **Item do catálogo:** T07 (regra G1)
- **Módulo:** Configuração e segredos · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B38 — [baixo] Comentários que ficaram falsos com a troca de nome ou que descrevem a configuração errado

- **Arquivo e linha:** `client/project.yml:119-125`; `configure.swift:211-213`; `APIConfiguration.swift:9-10`; `project.yml:57-58`
- **Cenário de falha:** quem for diagnosticar a pendência do T09 lê que a capability já está no App ID novo e procura o defeito no lugar errado.
- **Correção sugerida:** corrigir os textos. Tirar `NSAllowsLocalNetworking` do Release, com um `Info.plist` por configuração ou injetando a chave por build setting.
- **Item do catálogo:** T09, R1
- **Módulo:** Configuração e segredos · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B39 — [baixo] Entre os arquivos sensíveis locais e o repositório público só há o `.gitignore`, e parte dele não está commitada

- **Arquivo e linha:** `scripts/dev-backend.sh:50-54`
- **Cenário de falha:** qualquer uma destas situações publica a chave ou o backup, e nada no GitHub barra o push:
- **Correção sugerida:** Commitar a mudança do `.gitignore` antes de qualquer outra operação no git, ou pôr `.backup/` em `.git/info/exclude` desde já. Decidir o destino de `PROMPT-*.md` e `.obsidian/`.
- **Item do catálogo:** T08, R1
- **Módulo:** Configuração e segredos · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B40 — [baixo] Modo de desenvolvimento e rota de teste de push são o padrão quando falta `--env`

- **Arquivo e linha:** `backend/Sources/App/configure.swift:225-229`; `Environment.swift:43-49`; `.vscode/launch.json:13-22`; `backend/Sources/App/configure.swift:227-229`
- **Cenário de falha:** um Dockerfile ou comando de start sem `--env production` deixa `POST /api/v1/dev/push-test` disponível em produção, com o log em `.info`. O impacto é limitado: a rota é só para admin e envia aos próprios aparelhos.
- **Correção sugerida:** Exigir opt-in explícito para a rota (por exemplo, `ENABLE_DEV_ROUTES=1` junto com o ambiente `.development`) e registrar no boot o ambiente detectado.
- **Item do catálogo:** T04
- **Módulo:** Configuração e segredos, Push e device tokens · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.
- **Fundido com:** A rota de push de teste depende de o servidor subir com o ambiente explícito

### B41 — [baixo] Nenhum build alcança o backend a partir de um aparelho físico

- **Arquivo e linha:** `client/FridgeMagnet/Core/Networking/APIConfiguration.swift:16-27`; `client/project.yml:96-99`
- **Cenário de falha:** As verificações humanas que pedem aparelho físico ou segunda conta em outro aparelho (itens 4, 6 e 7 do estado do projeto) e o uso real pela família não têm um build que funcione sem editar código.
- **Correção sugerida:** Confirmar que o domínio é dele.
- **Item do catálogo:** R7, R1
- **Módulo:** Configuração e segredos · **Confiança:** Hipótese do revisor — confirmar antes de corrigir.

### B42 — [baixo] O Key ID real da chave APNs está numa mensagem de commit pública

- **Arquivo e linha:** mensagem do commit `6203f03`, linha 4 (`AuthKey_<KEY_ID>.p8, Key ID <KEY_ID>`)
- **Cenário de falha:** qualquer pessoa lê o Key ID no GitHub. Sozinho, ele não assina push: é preciso também o `.p8` e o Team ID. O risco é baixo; o problema é a divergência com o critério de aceite.
- **Correção sugerida:** A decisão é do Joel: a regra G2 proíbe reescrever histórico publicado sem ela.
- **Item do catálogo:** T08
- **Módulo:** Configuração e segredos · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B43 — [baixo] Senhas entram cruas em DSN e em SQL, são impressas no terminal, e um DSN malformado vai inteiro para o log

- **Arquivo e linha:** `scripts/dev-backend.sh:43-44`; `backend/Tests/AppTests/TestSupport.swift:78-87`; `scripts/dev-db.sh:54`
- **Cenário de falha:** Uma senha gerada com `openssl rand -base64` contém `/` com frequência. Conferi aqui com um valor falso: `URL(string:)` devolve `nil` e o texto do erro contém a senha. O boot cai e a senha fica no terminal ou no log da hospedagem.
- **Correção sugerida:** Aplicar percent-encoding na senha ao montar o DSN, ou usar `SQLPostgresConfiguration(hostname:username:password:database:tls:)` nos testes.
- **Item do catálogo:** R3, T08
- **Módulo:** Configuração e segredos · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.

### B44 — [baixo] Troca de nome dos papéis e bancos sem caminho para os dados já existentes

- **Arquivo e linha:** `scripts/dev-db.sh:52-77`; `scripts/dev-backend.sh:43-44`
- **Cenário de falha:** depois da troca de nome, o app novo entra e não acha a casa. A família precisa recriar a casa e entrar de novo por convite.
- **Correção sugerida:** Conferir com `psql -l | grep -E 'jklar|fridgemagnet'`.
- **Item do catálogo:** T09
- **Módulo:** Configuração e segredos · **Confiança:** Hipótese do revisor — confirmar antes de corrigir.

### B45 — [baixo] Variável definida mas vazia passa pelo carregamento e só falha no primeiro uso

- **Arquivo e linha:** `backend/Sources/App/Push/APNSConfig.swift:33-47`; `backend/Sources/App/Storage/R2Config.swift:39-58`; `configure.swift:59-75`
- **Cenário de falha:** um segredo cadastrado vazio no provedor de hosting, ou `export R2_BUCKET_NAME="$BUCKET"` com `$BUCKET` indefinida. O boot é normal, e a primeira foto falha com o endpoint `https://.r2.cloudflarestorage.com`. É o "funciona até a primeira foto" que o comentário de `configure.swift:188-190` diz evitar.
- **Correção sugerida:** um helper `requiredEnv(_:)` que trate vazio ou só espaços como ausente, usado pelos três carregadores, e um caso de valor vazio em cada teste existente.
- **Item do catálogo:** T08 (falha explícita), R3
- **Módulo:** Configuração e segredos · **Confiança:** Evidência no código citada pelo revisor; não reconferido pelo controlador.
