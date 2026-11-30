# Convites, trava de boot e enums tolerantes (A6, A7, A17, A18) Implementation Plan

> **Nota do orquestrador (29/11/2026) — vale sobre o que o plano disser em contrário.**
> Este é o plano 2 de 6 das correções do code review de 06/11/2026, na ordem: push-e-sessao,
> convites-boot-enums, casa-e-avisos, mural-servidor, sessao-cliente, mural-cliente. Todos são
> executados em sequência **num único ramo, `fix/review-critico-altos`**, criado a partir do
> ramo do design system Material (`feat/material-design-system`), e não em ramos próprios a
> partir da `main`: onde o plano manda criar worktree ou ramo, use o worktree deste ramo.
> O plano foi escrito lendo a `main`, antes de as telas do cliente migrarem para o pacote
> `MaterialDesign`: `FMTheme.swift` e `FMStyles.swift` não existem mais, os textos ficam em
> `client/FridgeMagnet/DesignSystem/FMCopy.swift` e as telas usam componentes `MD*`. Em arquivo de
> tela, ache o trecho pelo símbolo e escreva a mudança com os componentes e papéis do pacote.
> Os testes do backend rodam contra um Postgres local cuja porta vem de
> `FRIDGEMAGNET_TEST_DB_PORT` (`TestSupport.dbPort`); código de teste novo usa esse helper, nunca
> a porta escrita à mão. As decisões de produto citadas estão em
> `docs/superpowers/specs/decisoes-code-review-2026-11-29.md`.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fechar quatro achados altos do code review de 06/11: removido não volta pelo mesmo código e o admin pode invalidar convites (A6); a folha Convidar só mostra código vivo (A7); o backend se recusa a subir com papel de banco que contorna a RLS (A17); app antigo não quebra quando o servidor ganha um valor novo de enum (A18).

**Architecture:** Tudo que é regra fica no backend. A6 e A7 são filtros e uma escrita em `household_invites` sob a RLS que já existe, sem migração nova: a coluna `revoked_at` e o `GRANT UPDATE` já estão lá. A17 troca a comparação de nome por uma consulta ao catálogo do Postgres (`pg_roles`, `pg_class`, `pg_has_role`), feita em todo ambiente, inclusive nos testes. A18 dá um caso `unknown` aos três enums de resposta no pacote compartilhado; a leitura tolerante só liga quando o decodificador traz uma chave de `userInfo` que só o cliente define, e o servidor continua estrito por padrão.

**Tech Stack:** Swift 6 (modo de linguagem 6), Vapor 4 + Fluent + PostgresNIO, Postgres 17 com RLS, pacote SwiftPM `FridgeMagnetShared`, SwiftUI (iOS + macOS), XCTest/XCTVapor nos dois lados.

**Spec:** `docs/superpowers/specs/code-review-2026-11-06.md` (achados A6, A7, A17, A18), relatórios brutos em `.backup/code-review-2026-11-06/M2-casa.md` e `M5-shared.md`, regras R1–R7 e itens F1-02, T04, F10 em `docs/superpowers/specs/prompts-reescritos.md`.

## Global Constraints

- O cliente nunca é confiável (R1, T04): toda autorização e regra de negócio é decidida no backend, com a RLS por `household_id` como segunda linha. O cliente só esconde botão por conveniência. Nada de segredo, nome de tabela, policy, papel de banco ou detalhe de proteção no código do cliente.
- Validação no servidor em toda escrita (R3). Pedido com valor fora do conjunto conhecido é recusado com 400 e nada é gravado.
- Nenhum dado sensível em log: nem código de convite, nem DSN, nem senha, nem token. Mensagem de erro de boot cita só o nome do papel e o motivo.
- Migração nova nunca edita migração já aplicada. Este plano não cria migração; se alguma tarefa achar que precisa de uma, para e relata.
- Não ler `.env*`, `*.p8`, `*.pem`, `*.key` nem `client/Local.xcconfig` (só copiá-lo para o worktree, sem abrir; ver Preparação).
- Swift 6 sem aviso novo de concorrência (R4). Nenhuma dependência nova.
- Texto visível em português do Brasil, sempre em `FMCopy` (R5).
- Commits em português, formato `tipo(escopo): resumo`; linha em branco; `Em linguagem simples: <frase sem jargão, sem nome de arquivo, de tipo ou sigla sem explicação>`; linha em branco; detalhes técnicos; por último as linhas de autoria que o harness da sessão executora indicar. Todo comando `git commit` deste plano termina com uma linha em branco e o marcador `<linhas de autoria indicadas pelo harness>`: **troque o marcador pelas linhas reais antes de rodar o comando**. Um commit gravado com o marcador literal, ou sem as linhas de autoria, está errado e precisa ser refeito antes do próximo passo (ainda não publicado, então pode ser emendado). Só os arquivos da tarefa, num worktree, nunca na `main`. Push só a pedido do Joel.
- Testes do backend: `cd backend && swift test` com Postgres local em 127.0.0.1:5432 e `FRIDGEMAGNET_APP_PASSWORD` e `FRIDGEMAGNET_OWNER_PASSWORD` no ambiente. Esperado no fim: `Executed N tests, with 0 failures`.
- Testes do cliente: `xcodegen generate --spec client/project.yml` e depois `xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO`. Esperado: `** TEST SUCCEEDED **`. Arquivo novo no cliente exige rodar o `xcodegen` de novo antes do `xcodebuild`.
- Verificação que depende de aparelho físico, conta Apple, segunda conta ou build assinado é do Joel: está na seção "Verificação humana", com passo a passo, e nunca é marcada como feita por quem executa.
- Fora de escopo: A5 (uma casa por pessoa) e A8 (último membro sai e a casa é apagada, com confirmação), já decididos pelo Joel em 29/11/2026 (itens 1 e 2 de `docs/superpowers/specs/decisoes-code-review-2026-11-29.md`) e implementados por outro plano, `docs/superpowers/plans/2026-11-29-correcoes-casa-e-avisos.md` (**a escrever**: o arquivo ainda não existe), que roda **depois** deste e pode reaproveitar, de dentro de `HouseholdController` (por exemplo em `leaveHousehold`), o helper `HouseholdController.revokeLiveInvites(householdID:on:)` da Task 3; M12 (sessão do removido voltar ao gate), M13 (limite de tentativas no `join`), M43 (`autoMigrate` dentro de `configure`). Não mexer neles: nada de `join`, `leaveHousehold` nem `create` (criar casa) muda aqui além da segunda leitura do convite em `join` (Task 3) e da troca de leitura de papel `MemberRole(rawValue:)` → `MemberRole(knownRawValue:)` dentro de `join` (Task 5).
- Decisões do Joel de 29/11/2026 que este plano aplica: **remover um membro revoga todos os convites vivos da casa** (item 6) e **"Gerar novo código" pede confirmação e revoga todos os códigos vivos da casa** (item 7). "Todos" quer dizer todos os não revogados da casa, qualquer que seja o admin que os criou: nenhuma das duas revogações filtra por `created_by_user_id`.

## Review Focus

1. **Código revogado ou vencido apresentado de novo**, pelo campo de código ou pelo link `fridgemagnet://join/<código>`, por quem foi removido ou por qualquer outra pessoa, em sequência **ou ao mesmo tempo que a remoção ou a revogação**. Esperado: 410 com `inviteExpired`, nenhuma linha nova em `household_members`, nunca 200 com inserção nem 500. O `join` lê o convite de novo depois de pegar o lock da casa; `removeMember` e `revokeInvites` revogam segurando esse mesmo lock até o commit; e `createInvite` pega o mesmo lock antes do INSERT e relê, já com ele, se quem pede ainda é admin da casa (403 sem gravar se não for). Conferir que nenhum dos **quatro** caminhos que gravam em `household_invites` ou leem dela para gravar membro (`join`, `removeMember`, `revokeInvites`, `createInvite`) grava fora dessa ordem. Sem o lock em `createInvite`, um coadmin removido no meio do próprio `POST /invites` sai com um código vivo que a revogação de `removeMember` não alcançou, e volta por ele. O alcance das duas revogações é a casa inteira (decisões do Joel de 29/11/2026, itens 6 e 7): o código criado por outro admin cai junto, e nenhum filtro por criador pode aparecer em `revokeLiveInvites`. Testes: Task 3 `testRemovedMemberCannotRejoinWithTheSameCode`, `testRemovingMemberRevokesEveryLiveInviteOfTheHousehold` (com código de outro admin), `testAdminRevokesInvitesAndOnlyTheNewCodeWorks`, `testRevokingInvitesAlsoDropsCodesCreatedByAnotherAdmin`, `testRemovedMemberRacingToRejoinNeverEndsUpInTheHousehold`, `testRemovedAdminRacingToCreateInviteNeverGetsALiveCode`.
2. **Remoção que falha não pode revogar nada.** Admin tentando remover a si mesmo (409 `cannotRemoveSelf`) ou um id que não existe (404): os convites continuam valendo. Teste: Task 3 `testFailedRemovalKeepsInvitesAlive`. A revogação de `removeMember` acontece depois do `delete` e antes do commit, sob o lock da casa; uma corrida entre a remoção e um `join` do removido nunca termina com o removido na lista (mesmo teste de corrida do item 1).
3. **Uma casa nunca toca a outra.** `household_invites` é a única tabela com RLS sem `FORCE`; revogar ou listar numa casa não pode alcançar convite de outra, nem por filtro esquecido. Testes: Task 2 `testListInvitesReturnsOnlyLiveInvitesOfTheCurrentHousehold` (convite de outra casa presente), Task 3 `testRevokingInvitesNeverTouchesAnotherHousehold`.
4. **Valor novo do servidor num app antigo**, em reação, papel e gênero, dentro do feed, da casa, da lista de membros e da sessão. Esperado: tudo decodifica, o valor vira `.unknown`, a barra de reações não desenha botão nem contagem para ele, o papel aparece como "Membro" e nunca como admin, e `.unknown` nunca volta ao servidor. Testes: Task 6 inteira; Task 5 `testUnknownCaseIsNeverEncoded`.
5. **Servidor recebendo valor novo ou o sentinela `_unknown` num pedido** (reação, papel, gênero). Esperado: 400 sem gravar. E papel de banco perigoso por herança, por `SET ROLE` (membro do dono do schema, ou de um papel superusuário ou com `BYPASSRLS`) ou por `CREATEROLE` (que até o Postgres 15 deixa o papel se dar a filiação no dono): o boot recusa. Testes: Task 5 `testStrictDecodingRejectsTheUnknownSentinelItself` e os três testes HTTP; Task 1 `testEachDangerousPrivilegeIsAViolationOnItsOwn` e `testConfigureRefusesToBootWhenRuntimeConnectionIsTheSchemaOwner`.

---

## Desenho

### A6 — o removido volta pelo mesmo código, e não há como invalidar convite

- **Causa confirmada.** `removeMember` (`backend/Sources/App/Controllers/HouseholdController.swift:414-474`) apaga a linha de `household_members` (`:472`) e não toca em `household_invites`. As rotas (`:37-52`) não têm revogação. O convite é reutilizável por 7 dias (`:26`, `:147`), e `resolve_invite` (`backend/Sources/App/Migrations/CreateHouseholdInvites.swift:51-60`) aceita qualquer código com `revoked_at IS NULL AND expires_at > now()`. Nada no código escreve `revoked_at`: o modelo diz "revogação explícita fica fora do escopo" (`backend/Sources/App/Models/HouseholdInvite.swift:31-35`) e a migração concedeu `UPDATE` de antemão "para a rota de revogação" (`CreateHouseholdInvites.swift:74-77`). Então o removido chama `POST /join` com o mesmo código e entra de novo como adulto.
- **Correção.** Um helper `static func revokeLiveInvites(householdID:on:)` faz `UPDATE ... SET revoked_at = agora WHERE household_id = casa AND revoked_at IS NULL` pelo Fluent, sob a RLS, sem filtro por criador. Ele é usado em dois lugares:
  - em `removeMember`, logo depois do `delete`, na mesma transação do middleware (se a revogação falhar, a remoção desfaz junto). Revoga **todos** os convites vivos da casa: decisão do Joel de 29/11/2026 (item 6);
  - na rota nova `DELETE /api/v1/households/current/invites`, só para admin (`RequireRoleMiddleware([.admin])`), que pega `lockHouseholdRow` antes do `UPDATE` e responde 204.
  No cliente, a folha ganha "Gerar novo código", que pede confirmação, chama essa rota e depois cria um convite. Confirmação e alcance (todos os códigos vivos da casa) são decisão do Joel de 29/11/2026 (item 7).
  Além disso, `createInvite` passa a pegar `lockHouseholdRow` antes do INSERT e a reler a filiação de quem pede (ver "Ordem com um `join` ao mesmo tempo", abaixo).
- **Reúso pelo plano da casa.** `revokeLiveInvites` fica `static` sem `private`, no mesmo molde de `wouldLeaveHouseholdWithoutAdmin`, para o `2026-11-29-correcoes-casa-e-avisos.md` (A5 e A8, executado depois deste; **a escrever**, o arquivo ainda não existe) chamar a mesma função em vez de uma cópia. A pré-condição vai no comentário: quem chama já segura `lockHouseholdRow` na mesma transação. Como `lockHouseholdRow` continua `private static` (`HouseholdController.swift`, `func lockHouseholdRow`), essa pré-condição só se cumpre dentro de `HouseholdController`: o consumidor previsto é `leaveHousehold`, no mesmo tipo. Decisão do planejador: não abrir `lockHouseholdRow`. Nenhum caminho deste plano precisa dele fora do controller (`createInvite` também está no mesmo tipo), e abrir o lock convidaria escrita de membro ou de convite fora do controller que concentra a ordem. Se um plano futuro precisar revogar de fora, ele abre os dois juntos e diz por quê. Apagar a casa já leva os convites junto (`household_invites.household_id` tem `onDelete: .cascade` em `CreateHouseholdInvites`), então aquele plano só precisa do helper se revogar antes de apagar ou num caminho que não apague.
- **Ordem com um `join` ao mesmo tempo.** Revogar não basta se o `join` já estiver no meio do caminho. Em `join` (`HouseholdController.swift`, `func join`), `resolveInviteHouseholdID` e a checagem "já é membro" rodam **antes** de `lockHouseholdRow`. O Postgres está em READ COMMITTED (nada no backend muda o nível de isolamento), então cada comando lê um retrato novo do banco:
  - o removido manda `join` enquanto o admin o remove. A primeira leitura vê o código válido; se o `removeMember` confirmar antes da checagem de membro, ela já não acha a linha dele; o `join` pega o lock (já solto), conta e insere. O removido volta com o código que acabou de ser revogado;
  - quem nunca foi membro: a primeira leitura vê o código válido, o `join` espera o lock que está com o `removeMember` e insere depois do commit;
  - `DELETE /invites` sem lock: um `join` que já passou pela primeira leitura grava depois de o admin ter recebido 204;
  - `createInvite` sem lock (quarto caminho, hoje `func createInvite` não pega `lockHouseholdRow`): o coadmin B manda `POST /invites`, e a transação dele já passou pelo `HouseholdContextMiddleware`, que leu B como membro e admin. Ao mesmo tempo, A remove B. O `UPDATE ... revoked_at` de `removeMember` roda num retrato em que o INSERT de B ainda não foi confirmado (ou ainda nem aconteceu), então não o alcança. A policy de `household_invites` só compara `household_id` com o contexto, nada de filiação, então o INSERT passa. B recebe um código vivo e volta pelo `join`: a primeira e a segunda leitura veem o código válido e B já não é membro. Um ex-admin hostil que mande `POST /invites` em laço tem boa chance de ganhar essa corrida.

  A correção tem três partes:
  - em `join`, logo depois de `lockHouseholdRow`, chamar `resolveInviteHouseholdID(code:on:)` de novo e exigir a mesma casa; se voltar nulo ou outra casa, responder 410 `inviteExpired` sem inserir;
  - `removeMember` já segura esse lock até o commit (o `delete` e a revogação ficam dentro dele), e `revokeInvites` passa a pegá-lo antes do `UPDATE`;
  - `createInvite` pega `lockHouseholdRow(householdID: context.householdID, on: sql)` antes do INSERT e, já com o lock, relê a linha de `household_members` de quem pede, nesta casa e com papel `admin` (consulta nova, retrato novo, sob a RLS). Se não achar, responde 403 `forbidden` com a mesma mensagem do `RequireRoleMiddleware` e não grava nada. A checagem fica dentro do controller, que já enxerga o `private static func lockHouseholdRow`.

  Assim, quando o `join` consegue o lock, a revogação ou já foi confirmada, e a segunda leitura (comando novo, retrato novo; `resolve_invite` é `STABLE` e usa o retrato do comando que a chama) enxerga `revoked_at`, ou ainda não começou, e então o `join` termina antes dela. Do mesmo jeito, quando `createInvite` consegue o lock, a remoção ou já foi confirmada, e a releitura não acha mais o requisitante (403), ou ainda não pegou o lock, e então o INSERT é confirmado antes e o `UPDATE` de `removeMember`, que só roda depois de ela pegar o lock, o alcança. A mesma releitura cobre um rebaixamento por `updateMemberRole`, que pega o mesmo lock. Os testes `testRemovedMemberRacingToRejoinNeverEndsUpInTheHousehold` (remoção × rejoin do removido) e `testRemovedAdminRacingToCreateInviteNeverGetsALiveCode` (remoção de um coadmin × `POST /invites` dele) repetem as duas corridas.
- **Folha de outro admin aberta durante uma revogação.** Consequência das decisões do Joel de 29/11/2026 (itens 6 e 7) que este plano não muda, por decisão do planejador: se a folha Convidar de um admin está aberta e outro admin troca o código ou remove alguém, essa folha continua mostrando o código que já morreu, e quem o receber pelo `ShareLink` vê "não é válido ou expirou". Não é brecha (o servidor recusa o código), é uma corrida visível com duas contas admin. Fechar e reabrir a folha já recarrega, porque a folha cria um view model novo a cada apresentação e carrega no `.task`. A Verificação humana 2 orienta isso. Recarregar sozinho quando a folha volta a aparecer ficou de fora: pediria observar o ciclo de vida da cena e não fecha a corrida (o outro admin pode revogar um segundo depois).
- **Por que assim.** A RLS e o `GRANT` já existem, então não há migração. A rota não tem alvo (nem id, nem código), então o código não aparece na URL nem no log de acesso do Vapor, e o `InviteDTO` não muda. Também combina com a folha, que mostra um código por vez.
- **Descartadas:**
  - `DELETE .../invites/:code`, que põe o código na URL e no log;
  - `id` no `InviteDTO`, que muda o contrato sem ganho para uma folha de um código;
  - bloquear só o removido, com uma lista de bloqueio `(household_id, user_id)` consultada no `join`: descartada pela decisão do Joel de 29/11/2026 (item 6), que manda revogar todos os convites vivos da casa; além disso pediria migração;
  - "Gerar novo código" revogando só os códigos criados pelo admin que toca (filtro por `created_by_user_id`): descartado pela decisão do Joel de 29/11/2026 (item 7), que manda revogar todos os códigos vivos da casa;
  - "Gerar novo código" agindo direto, sem confirmação: descartado pela mesma decisão do Joel (item 7);
  - convite de uso único, que é o F10 e muda a regra "7 dias, reutilizável até lotar";
  - mover `resolveInviteHouseholdID` e a checagem de membro para depois do lock, em vez de ler o convite de novo: a casa só se conhece depois de resolver o código, então o lock não tem como vir antes da primeira leitura;
  - `SELECT ... FOR UPDATE` na linha do convite: quando o código chega ao `join` ainda não há contexto de casa e a policy esconde a linha (é por isso que existe `resolve_invite`); travar o convite pediria mais uma consulta e mais uma ordem de locks, quando o lock da casa já é o ponto único de ordem das escritas de membro (cap de 10, último admin);
  - em `createInvite`, confiar só no papel que o middleware leu: ele foi lido antes do lock, e é exatamente essa leitura velha que deixa o removido sair com um código vivo;
  - pôr a filiação na policy de INSERT de `household_invites`: pediria migração, e a policy sozinha não ordena nada (o INSERT ainda pode rodar antes do commit da remoção).
- **Decisões do Joel de 29/11/2026:**
  - remover um membro revoga **todos** os convites vivos da casa (item 6). Isso derruba também um código recém-enviado a outra pessoa, inclusive por outro admin, que vai precisar de um novo;
  - "Gerar novo código" pede confirmação e revoga **todos** os códigos vivos da casa (item 7), inclusive o que outro admin acabou de mandar.
- **Decisões do planejador:**
  - a confirmação do item 7 é um `confirmationDialog` nativo, no mesmo molde dos diálogos de sair e remover de `HouseholdView` (o plano do design system mantém `confirmationDialog` nativo), com o botão de confirmar em papel `.destructive` e "Cancelar" em `.cancel`;
  - **sair** da casa por conta própria não revoga, porque quem sai escolheu sair e o teste `MembershipTests.testLeavingFreesSlotForNewJoinAtCapacity` já fixa que o código continua valendo depois de uma saída. É o padrão adotado enquanto o Joel não responde se quem sai pode voltar com o mesmo código (Perguntas abertas, item 1);
  - código revogado continua respondendo `inviteExpired` (410), sem código de erro novo, porque o cliente já mostra a mesma mensagem para "inválido" e "expirou" (`FMCopy.onboardingInvalidCodeError`);
  - o texto do diálogo e do rodapé diz que **todos** os códigos da casa param de funcionar, inclusive os já enviados, para o admin não achar que só o código da tela cai. É uma constante só, na forma condicional, porque embaixo do botão ela fica sempre visível e precisa se ler como consequência do toque, não como fato atual: "Ao gerar um novo código, todos os códigos de convite da casa deixam de funcionar, inclusive os que já foram enviados.";
  - "Gerar novo código" tem duas mensagens de erro. Falha **antes** de revogar (o `DELETE` recusado ou sem rede) mostra "Não foi possível trocar o código." (`FMCopy.inviteSheetReplaceErrorMessage`). Falha **depois** de revogar (o `DELETE` deu 204 e o `POST` falhou) mostra "Não foi possível gerar o convite." (`FMCopy.inviteSheetLoadErrorMessage`), porque os códigos antigos já caíram e dizer "não foi possível trocar" faria o admin continuar mandando um código morto. Nos dois casos, "Tentar de novo" chama `loadOrCreateInvite()`, que lista do servidor e gera um código novo se não sobrou nenhum vivo. Resta um caso que o cliente não distingue: o `DELETE` confirmado no servidor com a resposta perdida no caminho cai na primeira mensagem, embora os códigos tenham caído. O "Tentar de novo" mostra a verdade (lista vazia, código novo);
  - o texto de confirmação de remover membro (`FMCopy.householdRemoveConfirmMessage`) ganha, no fim, "Os códigos de convite da casa também deixam de funcionar.". Pela decisão do Joel de 29/11/2026 (item 6), remover alguém derruba também os convites pendentes enviados a outras pessoas, inclusive os de outro admin; sem o aviso, o admin só descobre quando o convidado reclamar. É o mesmo raciocínio do texto de "Gerar novo código". A Task 4 já mexe no arquivo de `FMCopy`, então a mudança vai junto. Sem teste automático do texto: os testes do cliente comparam com a constante de `FMCopy`, nunca com o literal (por exemplo `HouseholdViewModelTests` com `FMCopy.householdLastAdminBlockMessage`). A Verificação humana 1 confere o texto na tela;
  - em `createInvite`, quem deixou de ser admin enquanto esperava o lock recebe 403 `forbidden` com a mensagem do `RequireRoleMiddleware` ("Você não tem permissão para esta ação."), não um código de erro novo: para o cliente é o mesmo caso de quem não é admin.

### A7 — a folha Convidar mostra para sempre o convite vencido

- **Causa confirmada.** `listInvites` (`HouseholdController.swift:180-184`) filtra só `revokedAt == nil`, sem validade. A folha (`client/FridgeMagnet/Features/Household/InviteSheet.swift:103-116`) mostra o primeiro da lista e só cria um convite quando a lista vem vazia. Como nada revogava convite (A6), depois que o primeiro vence a lista nunca mais vem vazia: a folha mostra o vencido e nunca gera outro. O teste `backend/Tests/AppTests/InviteTests.swift:291-302` cria um único convite válido numa única casa, então passa com o defeito. Passaria até com a RLS de `household_invites` quebrada, porque o filtro explícito por casa no handler mascara a policy.
- **Correção.** Acrescentar `.filter(\.$expiresAt > Date())` em `listInvites` e reescrever o teste com um convite vivo, um vencido, um revogado e um de outra casa. A regra "sem vivo, gera um novo" do cliente já está certa e passa a funcionar sozinha; a Task 4 a fixa em teste ao extrair o view model.
- **Descartadas:**
  - filtrar a validade no cliente: a regra é do servidor, e o cliente continuaria preso se o relógio do aparelho estiver errado;
  - um `GET` que cria convite quando não há: `GET` com efeito colateral, e o cliente já faz isso em duas chamadas.
- **Decisão do planejador:** comparar com `Date()` do processo, o mesmo relógio que calculou `expiresAt` em `createInvite` (`:147`), em vez de `now()` do banco. A diferença entre os dois relógios num mesmo host não muda nada para uma validade de 7 dias.

### A17 — a trava de boot confere o nome do papel, não o privilégio

- **Causa confirmada.** `assertRuntimeDatabaseRole` (`backend/Sources/App/configure.swift:234-245`) faz `SELECT current_user` e recusa só se o nome for `fridgemagnet_owner`. Ela roda só fora de `.testing` (`:214-216`). Um papel com outro nome passa, seja superusuário (comum em Postgres gerenciado), seja com `BYPASSRLS`, seja membro do dono do schema. A causa de fundo é que a trava testa uma propriedade que só se correlaciona com o risco (o nome), em vez do risco em si (o privilégio). Duas imprecisões no comentário da própria trava (`:211-213`):
  - com `FORCE ROW LEVEL SECURITY` (todas as tabelas, menos `household_invites`) o dono continua sujeito às policies. O risco real do dono é escapar da RLS de `household_invites`, que não tem `FORCE`, e poder desligar a RLS com `ALTER TABLE`;
  - o Postgres trata como dono quem tem os privilégios do papel dono. Um papel membro de `fridgemagnet_owner` escapa da RLS da mesma forma, e o nome não pega isso.
- **Correção.**
  - `RuntimeDatabaseRoleGuard.fetchPrivileges` lê numa consulta só do catálogo:
    - `rolsuper` e `rolbypassrls` do `current_user`;
    - se ele é membro (direto, herdado ou por `SET ROLE`) do dono de alguma tabela de `public`;
    - se ele é membro de algum papel superusuário ou com `BYPASSRLS`;
    - `rolcreaterole` do `current_user`. Até o Postgres 15, um papel com `CREATEROLE` pode dar a si mesmo a filiação em `fridgemagnet_owner` (`GRANT fridgemagnet_owner TO <ele mesmo>`) e depois fazer `SET ROLE`, escapando da RLS. O Postgres local é o 17, mas a versão do provedor gerenciado ainda não foi escolhida, e o usuário administrativo que muitos provedores entregam tem `CREATEROLE` sem ser superusuário.
  - `violations(of:)` é pura e devolve a lista de motivos, mantendo a recusa pelo nome do dono.
  - `enforce(on:)` lança `UnsafeRuntimeRoleError`.
  - `configure` chama a trava **em todo ambiente**. Fora de testes, o erro sobe do `configure` e o `Entrypoint` registra e encerra o processo (`configure.swift:23-30`).
- **Por que assim.** A consulta mede exatamente o que desliga a RLS. Ligar a trava em `.testing` fecha um furo que ninguém via: uma suíte apontada para um papel superusuário passaria todos os testes de isolamento por engano.
- **Descartadas:**
  - checar só `rolsuper` e `rolbypassrls`, que deixa passar o membro do dono;
  - lista de nomes permitidos, o mesmo defeito de hoje com outra cara;
  - `fatalError` dentro da trava, que não dá para testar;
  - exigir Postgres 16 ou mais novo em vez de olhar `rolcreaterole`: vira uma regra escrita que ninguém confere no boot, e o papel de runtime nunca precisa criar papel em nenhuma versão.
- **Decisões do planejador:**
  - `pg_has_role(..., 'MEMBER')` em vez de `'USAGE'`, porque cobre também o membro `NOINHERIT` que pode fazer `SET ROLE`;
  - recusar `CREATEROLE` em toda versão, inclusive a 16 e a 17, em que ele já não concede papel sem `ADMIN`: o papel de runtime não tem motivo para ter esse atributo;
  - tabelas de `public` só, que é o único schema das migrações (`SET search_path = public` nas funções).

### A18 — enum fechado na resposta derruba o app antigo

- **Causa confirmada.**
  - `ReactionKind` (`Shared/Sources/FridgeMagnetShared/RecadoDTO.swift:7-25`), `MemberRole` (`HouseholdDTO.swift:6-10`) e `Gender` (`AuthDTO.swift:15-19`) usam o `Decodable` sintetizado de enum `String`, que lança `DecodingError` para valor fora do conjunto. `decodeIfPresent` também lança: ele só devolve nulo para chave ausente ou `null`.
  - O cliente decodifica respostas com esses enums em:
    - `APIClient.swift:92` (sessão);
    - `:108` (casa);
    - `:135` (membros);
    - `:244` (feed);
    - `:256` a `:457` (recado, reação, arquivados);
    - `:534` (renovação).
  - Um valor novo derruba o objeto e o array inteiro: o feed falha, e a casa cai no fallback do `SessionStore` (`client/FridgeMagnet/Core/Auth/SessionStore.swift:94-97`).
  - Os mesmos enums são usados nos pedidos (`SetReactionRequest`, `UpdateMemberRoleRequest`, `SessionRequest`, `UpdateProfileRequest`), em que o servidor precisa continuar estrito.
  - `APIErrorCode` já é tolerante na prática: `typedError` cai para `.http(status:)` quando o corpo de erro não decodifica (`APIClient.swift:600-605`).
- **Correção.**
  - Protocolo `WireEnum` no pacote compartilhado com:
    - `unknownCase`;
    - `knownCases` (todos menos o desconhecido, na ordem de declaração);
    - `init?(knownRawValue:)`;
    - `decodeWire(from:)` e `encodeWire(to:)`.
  - Os três enums ganham `case unknown = "_unknown"` e implementam `init(from:)` e `encode(to:)` chamando esses helpers.
  - A leitura é estrita por padrão. Só um decodificador com `userInfo[.fridgeMagnetLenientEnums] == true` transforma valor desconhecido em `.unknown`. O literal `_unknown` é recusado em modo estrito, e `.unknown` nunca é codificado, porque `encode` lança.
  - O servidor não liga a chave, então todo pedido continua estrito sem tocar em nenhum tipo de pedido. O decodificador do `APIClient` liga a chave.
  - No servidor, as leituras do banco passam a `init?(knownRawValue:)`, e a agregação de reações passa a `knownCases`.
  - No cliente:
    - a barra de reações desenha `knownCases` e esconde contagem desconhecida;
    - papel desconhecido aparece como "Membro" (`FMHouseholdRole.member`);
    - quem tem papel desconhecido não é admin para a interface (`myRole == .admin` é falso), e o servidor decide o resto.
- **Por que assim.** É o "caso desconhecido no pacote compartilhado" pedido, com a estrita como padrão (fail-closed). Um tipo de pedido novo que use um desses enums nasce estrito sem ninguém lembrar.
- **Descartadas:**
  - `init(from:)` tolerante em cada DTO de resposta (`RecadoDTO`, `ReactionCountDTO`, `RecadoReactionSummaryDTO`, `HouseholdDTO`, `MemberDTO`, `UserDTO`), sugestão do relatório bruto M5: seis decodificadores à mão que divergem no primeiro campo novo, e `MemberRole?` na resposta espalharia opcional por toda a interface;
  - um invólucro genérico `Tolerant<T>` nos campos: mexe em toda leitura no cliente e em toda construção no servidor;
  - `case unknown(String)`: o enum perde o `rawValue` `String` que o banco e o servidor usam.
- **Decisões do planejador:**
  - o valor bruto do sentinela é `"_unknown"`, que nunca colide com um valor real;
  - `encode` de `.unknown` lança, em vez de mandar o literal, para um bug do cliente aparecer antes da rede;
  - `glyph` de `.unknown` é `"❔"`, embora a barra nunca o desenhe;
  - `APIErrorCode` fica como está, porque o fallback já existe e é testado na Task 6;
  - `AuthProvider`, `DevicePlatform` e `APNSEnvironment` ficam fora, porque só aparecem em pedidos.

---

## Mapa de arquivos

```text
backend/Sources/App/
  Database/RuntimeDatabaseRoleGuard.swift              Task 1 (cria)
  configure.swift                                      Task 1
  Controllers/HouseholdController.swift                Task 2, Task 3, Task 5
  Models/HouseholdInvite.swift                         Task 3 (só comentário)
  Middleware/HouseholdContextMiddleware.swift          Task 5
  Identity/SessionService.swift                        Task 5
  Controllers/RecadoController.swift                   Task 5
backend/Tests/AppTests/
  RuntimeDatabaseRoleGuardTests.swift                  Task 1 (cria)
  InviteTests.swift                                    Task 2, Task 3
  WireEnumContractTests.swift                          Task 5 (cria)
  RecadoControllerTests.swift, RoleEnforcementTests.swift, AuthControllerTests.swift   Task 5
Shared/Sources/FridgeMagnetShared/
  WireEnum.swift                                       Task 5 (cria)
  RecadoDTO.swift, HouseholdDTO.swift, AuthDTO.swift   Task 5
client/FridgeMagnet/
  Core/Networking/APIClient.swift                      Task 2 (comentário), Task 4, Task 6
  Features/Household/InviteSheetViewModel.swift        Task 4 (cria)
  Features/Household/InviteSheet.swift                 Task 4
  DesignSystem/FMTheme.swift ou FMCopy.swift           Task 4 (onde `enum FMCopy` estiver na hora)
  DesignSystem/FMStyles.swift                          Task 5, Task 6
  Features/Household/HouseholdView.swift               Task 5
client/FridgeMagnetTests/
  InviteSheetViewModelTests.swift                      Task 4 (cria)
  TolerantDecodingTests.swift                          Task 6 (cria)
```

## Ordem e modelos

Sequencial: 1 → 2 → 3 → 4 → 5 → 6 → 7.
- A Task 1 é independente, mas mexe em `configure.swift`, que todo teste do backend executa: ela vai primeiro para que toda tarefa seguinte já rode com a trava ligada.
- A 3 depende da 2 (mesmo arquivo de teste e mesmo controller).
- A 4 depende da rota da 3.
- A 5 mexe em `HouseholdController.swift` depois da 3.
- A 6 depende dos tipos da 5.

Sugestão de modelo (decisão do planejador; o orquestrador decide):
- tarefas 1, 3 e 5 (segurança e contrato): o mais capaz;
- tarefas 2, 4 e 6: um intermediário;
- tarefa 7: o mais leve.

## Preparação do worktree

- [ ] **Criar o worktree** com `superpowers:using-git-worktrees`, a partir de `main`, num ramo `fix/convites-boot-enums`.
- [ ] **Copiar a configuração local do cliente sem abri-la** e gravar a base de avisos, da raiz do worktree:

```bash
G="$(git rev-parse --git-dir)"; MAIN="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
[ -f client/Local.xcconfig ] || cp "$MAIN/client/Local.xcconfig" client/Local.xcconfig   # cópia sem ler; ignorado pelo git
xcodegen generate --spec client/project.yml
xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO > "$G/fm-base.log" 2>&1
grep -E '\*\* TEST (SUCCEEDED|FAILED) \*\*|Executed [0-9]+ tests?, with [0-9]+ failures?' "$G/fm-base.log" | tail -n 2
grep -oE 'client/FridgeMagnet[A-Za-z]*/[^:]+\.swift:[0-9]+:[0-9]+: warning: .*' "$G/fm-base.log" | sed -E 's/:[0-9]+:[0-9]+:/:/' | sort -u > "$G/fm-warn-base.txt"
cd backend && swift test 2>&1 | tail -n 3
```

Esperado: `** TEST SUCCEEDED **` e, no backend, `Executed N tests, with 0 failures`. Anote os dois N. Se o `cp` falhar, pare e relate.

**Verificação do cliente (V)**, usada pelas tarefas 4, 5 e 6, da raiz do worktree:

```bash
G="$(git rev-parse --git-dir)"
xcodegen generate --spec client/project.yml
xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO > "$G/fm-mac.log" 2>&1
grep -E '\*\* TEST (SUCCEEDED|FAILED) \*\*|Executed [0-9]+ tests?, with [0-9]+ failures?' "$G/fm-mac.log" | tail -n 2
xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO > "$G/fm-ios.log" 2>&1
grep -E '\*\* BUILD (SUCCEEDED|FAILED) \*\*' "$G/fm-ios.log"
cat "$G/fm-mac.log" "$G/fm-ios.log" | grep -oE 'client/FridgeMagnet[A-Za-z]*/[^:]+\.swift:[0-9]+:[0-9]+: warning: .*' | sed -E 's/:[0-9]+:[0-9]+:/:/' | sort -u > "$G/fm-warn-now.txt"
comm -23 "$G/fm-warn-now.txt" "$G/fm-warn-base.txt"; echo "fim-avisos"
```

Esperado:
- `** TEST SUCCEEDED **`;
- `Executed N tests, with 0 failures`, com N igual à contagem anterior mais os testes novos da tarefa;
- `** BUILD SUCCEEDED **`;
- nada antes de `fim-avisos`.

---

### Task 1: Trava de boot pelo privilégio do papel de banco (A17)

**Files:**
- Create: `backend/Sources/App/Database/RuntimeDatabaseRoleGuard.swift`
- Modify: `backend/Sources/App/configure.swift`: o comentário do bloco de APNs que cita "`assertRuntimeDatabaseRole` logo abaixo" (hoje `:162-165`); o bloco `// MARK: Asserção de papel de banco no boot.` com o `if app.environment != .testing` logo abaixo (hoje `:210-216`); a função `private func assertRuntimeDatabaseRole` inteira, com o comentário `///` em cima (hoje `:232-245`). Ache pelos textos: a primeira troca muda o número das linhas seguintes.
- Test: `backend/Tests/AppTests/RuntimeDatabaseRoleGuardTests.swift`

**Interfaces:**
- Produces:
  - `struct RuntimeRolePrivileges: Equatable, Sendable { var roleName: String; var isSuperuser: Bool; var bypassesRLS: Bool; var canCreateRoles: Bool; var canActAsTableOwner: Bool; var canAssumePrivilegedRole: Bool }`
  - `enum RuntimeRoleViolation: String, Equatable, Sendable { case ownerRoleName, superuser, bypassRLS, createRole, tableOwner, privilegedMembership }`
  - `struct UnsafeRuntimeRoleError: Error, CustomStringConvertible { var roleName: String; var violations: [RuntimeRoleViolation] }`
  - `enum RuntimeDatabaseRoleGuard { static let schemaOwnerRoleName: String; static func violations(of: RuntimeRolePrivileges) -> [RuntimeRoleViolation]; static func fetchPrivileges(on: any SQLDatabase) async throws -> RuntimeRolePrivileges; static func enforce(on: any SQLDatabase) async throws }`

- [ ] **Step 1: Escrever o teste que falha**

```swift
@testable import App
import FluentSQL
import Foundation
import Vapor
import XCTVapor

/// A17 — a trava de boot mede o privilégio do papel de runtime, não o nome. A matriz pura
/// cobre cada privilégio perigoso sozinho; os testes de banco provam a consulta ao catálogo
/// contra os dois papéis reais de `scripts/dev-db.sh`; o último prova que `configure` recusa.
final class RuntimeDatabaseRoleGuardTests: XCTestCase {
    private static let safe = RuntimeRolePrivileges(
        roleName: "fridgemagnet_app",
        isSuperuser: false,
        bypassesRLS: false,
        canCreateRoles: false,
        canActAsTableOwner: false,
        canAssumePrivilegedRole: false
    )

    func testSafeRuntimeRoleHasNoViolation() {
        XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: Self.safe), [])
    }

    func testEachDangerousPrivilegeIsAViolationOnItsOwn() {
        var named = Self.safe
        named.roleName = "fridgemagnet_owner"
        var superuser = Self.safe
        superuser.isSuperuser = true
        var bypass = Self.safe
        bypass.bypassesRLS = true
        var creator = Self.safe
        creator.canCreateRoles = true
        var owner = Self.safe
        owner.canActAsTableOwner = true
        var member = Self.safe
        member.canAssumePrivilegedRole = true

        XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: named), [.ownerRoleName])
        XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: superuser), [.superuser])
        XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: bypass), [.bypassRLS])
        XCTAssertEqual(
            RuntimeDatabaseRoleGuard.violations(of: creator), [.createRole],
            "até o Postgres 15, CREATEROLE basta para se dar a filiação no dono"
        )
        XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: owner), [.tableOwner])
        XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: member), [.privilegedMembership])
    }

    func testManagedAdministrativeRolesWithAnyNameAreRefused() {
        var managed = Self.safe
        managed.roleName = "postgres"
        managed.isSuperuser = true
        managed.bypassesRLS = true
        XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: managed), [.superuser, .bypassRLS])

        // O administrador que muitos provedores entregam não é superusuário, mas cria papéis.
        var providerAdmin = Self.safe
        providerAdmin.roleName = "admin_do_provedor"
        providerAdmin.canCreateRoles = true
        XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: providerAdmin), [.createRole])
    }

    func testRuntimeConnectionOfTheTestSuiteIsSafe() async throws {
        try await TestSupport.withApp { app in
            let sql = try XCTUnwrap(app.db(.psql) as? any SQLDatabase)
            let privileges = try await RuntimeDatabaseRoleGuard.fetchPrivileges(on: sql)
            XCTAssertEqual(privileges.roleName, "fridgemagnet_app")
            XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: privileges), [])
        }
    }

    func testSchemaOwnerConnectionIsSeenAsTableOwner() async throws {
        try await TestSupport.withApp { app in
            let sql = try XCTUnwrap(app.db(.owner) as? any SQLDatabase)
            let privileges = try await RuntimeDatabaseRoleGuard.fetchPrivileges(on: sql)
            XCTAssertEqual(privileges.roleName, "fridgemagnet_owner")
            XCTAssertTrue(privileges.canActAsTableOwner, "o dono do schema é dono das tabelas de public")
            let found = RuntimeDatabaseRoleGuard.violations(of: privileges)
            XCTAssertTrue(found.contains(.ownerRoleName))
            XCTAssertTrue(found.contains(.tableOwner))
        }
    }

    func testConfigureRefusesToBootWhenRuntimeConnectionIsTheSchemaOwner() async throws {
        // Este teste troca o DSN de runtime do processo pelo do dono. Os valores anteriores
        // voltam no `defer`, para nenhum teste seguinte (nem um futuro que suba o
        // `Application` sem `TestSupport.makeApp`) herdar a conexão do dono sem perceber.
        let previousRuntimeURL = getenv("DATABASE_URL").map { String(cString: $0) }
        let previousOwnerURL = getenv("DATABASE_OWNER_URL").map { String(cString: $0) }
        defer {
            if let previousRuntimeURL {
                setenv("DATABASE_URL", previousRuntimeURL, 1)
            } else {
                unsetenv("DATABASE_URL")
            }
            if let previousOwnerURL {
                setenv("DATABASE_OWNER_URL", previousOwnerURL, 1)
            } else {
                unsetenv("DATABASE_OWNER_URL")
            }
        }

        let ownerDSN = "postgres://fridgemagnet_owner:\(TestSupport.dbPassword("FRIDGEMAGNET_OWNER_PASSWORD"))@127.0.0.1:5432/fridgemagnet_test?sslmode=disable"
        setenv("DATABASE_URL", ownerDSN, 1)
        setenv("DATABASE_OWNER_URL", ownerDSN, 1)
        let app = try await Application.make(.testing)
        app.clients.use { appInstance in
            ProviderJWKSStubClient(eventLoop: appInstance.eventLoopGroup.any())
        }

        var caught: (any Error)?
        do {
            try await configure(app)
        } catch {
            caught = error
        }
        try await app.asyncShutdown()

        let refusal = try XCTUnwrap(caught as? UnsafeRuntimeRoleError, "configure precisa recusar subir com o dono como papel de runtime")
        XCTAssertEqual(refusal.roleName, "fridgemagnet_owner")
        XCTAssertTrue(refusal.violations.contains(.tableOwner))
        XCTAssertFalse(refusal.description.contains("postgres://"), "a mensagem de recusa nunca carrega a DSN")
    }
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd backend && swift test --filter AppTests.RuntimeDatabaseRoleGuardTests 2>&1 | tail -n 15`
Expected: erro de compilação `cannot find 'RuntimeRolePrivileges' in scope`.

- [ ] **Step 3: Implementar `RuntimeDatabaseRoleGuard`**

```swift
import FluentSQL
import Foundation

/// O que o próprio Postgres diz do papel com que o processo serve requisições (A17). Cada
/// campo é uma forma de a Row-Level Security deixar de valer para esse papel.
struct RuntimeRolePrivileges: Equatable, Sendable {
    var roleName: String
    var isSuperuser: Bool
    var bypassesRLS: Bool
    /// `CREATEROLE`. Até o Postgres 15 ele deixa o papel se dar a filiação em qualquer papel
    /// que não seja superusuário, inclusive o dono do schema, e depois fazer `SET ROLE`.
    var canCreateRoles: Bool
    /// Membro (direto, herdado ou por `SET ROLE`) do dono de alguma tabela de `public`. O
    /// Postgres trata quem tem os privilégios do dono como dono: escapa da policy de tabela
    /// sem `FORCE` (`household_invites`) e pode desligar a RLS com `ALTER TABLE`.
    var canActAsTableOwner: Bool
    /// Membro de algum papel superusuário ou com `BYPASSRLS` — basta um `SET ROLE`.
    var canAssumePrivilegedRole: Bool
}

enum RuntimeRoleViolation: String, Equatable, Sendable {
    case ownerRoleName
    case superuser
    case bypassRLS
    case createRole
    case tableOwner
    case privilegedMembership

    var reason: String {
        switch self {
        case .ownerRoleName: "é o papel dono do schema"
        case .superuser: "é superusuário"
        case .bypassRLS: "tem BYPASSRLS"
        case .createRole: "pode criar e conceder papéis"
        case .tableOwner: "pode agir como dono das tabelas"
        case .privilegedMembership: "pode assumir um papel superusuário ou com BYPASSRLS"
        }
    }
}

struct UnsafeRuntimeRoleError: Error, CustomStringConvertible {
    var roleName: String
    var violations: [RuntimeRoleViolation]

    var description: String {
        "Backend recusando subir: o papel de banco de runtime \(roleName) "
            + violations.map(\.reason).joined(separator: "; ")
            + " — a Row-Level Security deixaria de isolar as casas"
    }
}

enum RuntimeRoleCheckError: Error, CustomStringConvertible {
    case roleRowMissing

    var description: String { "pg_roles não devolveu a linha do current_user" }
}

/// Trava de boot (A17, R2/T04): roda em todo ambiente, inclusive `.testing`, para que uma
/// suíte apontada por engano para um papel privilegiado falhe em vez de passar os testes
/// de isolamento sem isolar nada.
enum RuntimeDatabaseRoleGuard {
    static let schemaOwnerRoleName = "fridgemagnet_owner"

    static func violations(of privileges: RuntimeRolePrivileges) -> [RuntimeRoleViolation] {
        var found: [RuntimeRoleViolation] = []
        if privileges.roleName == schemaOwnerRoleName { found.append(.ownerRoleName) }
        if privileges.isSuperuser { found.append(.superuser) }
        if privileges.bypassesRLS { found.append(.bypassRLS) }
        if privileges.canCreateRoles { found.append(.createRole) }
        if privileges.canActAsTableOwner { found.append(.tableOwner) }
        if privileges.canAssumePrivilegedRole { found.append(.privilegedMembership) }
        return found
    }

    static func fetchPrivileges(on sql: any SQLDatabase) async throws -> RuntimeRolePrivileges {
        guard let row = try await sql.raw("""
            SELECT r.rolname::text AS role_name,
                   r.rolsuper AS is_superuser,
                   r.rolbypassrls AS bypasses_rls,
                   r.rolcreaterole AS can_create_roles,
                   EXISTS (
                       SELECT 1
                       FROM pg_catalog.pg_class c
                       JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
                       WHERE n.nspname = 'public'
                         AND c.relkind IN ('r', 'p')
                         AND pg_catalog.pg_has_role(r.oid, c.relowner, 'MEMBER')
                   ) AS can_act_as_table_owner,
                   EXISTS (
                       SELECT 1
                       FROM pg_catalog.pg_roles p
                       WHERE p.oid <> r.oid
                         AND (p.rolsuper OR p.rolbypassrls)
                         AND pg_catalog.pg_has_role(r.oid, p.oid, 'MEMBER')
                   ) AS can_assume_privileged_role
            FROM pg_catalog.pg_roles r
            WHERE r.rolname = current_user
            """).first()
        else {
            throw RuntimeRoleCheckError.roleRowMissing
        }
        return RuntimeRolePrivileges(
            roleName: try row.decode(column: "role_name", as: String.self),
            isSuperuser: try row.decode(column: "is_superuser", as: Bool.self),
            bypassesRLS: try row.decode(column: "bypasses_rls", as: Bool.self),
            canCreateRoles: try row.decode(column: "can_create_roles", as: Bool.self),
            canActAsTableOwner: try row.decode(column: "can_act_as_table_owner", as: Bool.self),
            canAssumePrivilegedRole: try row.decode(column: "can_assume_privileged_role", as: Bool.self)
        )
    }

    static func enforce(on sql: any SQLDatabase) async throws {
        let privileges = try await fetchPrivileges(on: sql)
        let found = violations(of: privileges)
        guard found.isEmpty else {
            throw UnsafeRuntimeRoleError(roleName: privileges.roleName, violations: found)
        }
    }
}
```

Em `configure.swift`, de baixo para cima (assim os números de hoje continuam valendo; se fizer em outra ordem, ache pelos textos):
- apagar a função `private func assertRuntimeDatabaseRole(_ app: Application)` inteira, com o comentário `///` de duas linhas em cima dela (hoje `:232-245`);
- substituir o bloco que começa em `// MARK: Asserção de papel de banco no boot.` e termina no `}` do `if app.environment != .testing { try await assertRuntimeDatabaseRole(app) }` (hoje `:210-216`) por:

```swift
    // MARK: Trava de papel de banco no boot (A17).
    // Mede o privilégio real do papel de runtime no catálogo do Postgres — superusuário,
    // BYPASSRLS, CREATEROLE, dono (ou membro do dono) das tabelas, ou membro de papel privilegiado — e
    // recusa subir. Em todo ambiente: em `.testing` é o que impede a suíte de passar os
    // testes de isolamento contra um papel que não é isolado. O erro sobe de `configure` e
    // o `Entrypoint` encerra o processo.
    guard let runtimeSQL = app.db(.psql) as? SQLDatabase else {
        fatalError("Banco de runtime (.psql) não é um SQLDatabase — impossível conferir o papel")
    }
    try await RuntimeDatabaseRoleGuard.enforce(on: runtimeSQL)
```

- no comentário do bloco `// MARK: Push notifications (APNs)` (hoje `:162-165`), trocar "`assertRuntimeDatabaseRole` logo abaixo" por "`RuntimeDatabaseRoleGuard` logo abaixo".

- [ ] **Step 4: Rodar e ver passar**

Run: `cd backend && swift test --filter AppTests.RuntimeDatabaseRoleGuardTests 2>&1 | tail -n 5` → `Executed 6 tests, with 0 failures`.
Run: `cd backend && swift test 2>&1 | tail -n 3` → `Executed N+6 tests, with 0 failures` (N da Preparação). Toda a suíte passa pela trava a cada `makeApp`.

- [ ] **Step 5: Commit**

```bash
git add backend/Sources/App/Database/RuntimeDatabaseRoleGuard.swift backend/Sources/App/configure.swift backend/Tests/AppTests/RuntimeDatabaseRoleGuardTests.swift
git commit -m "fix(backend): trava de boot confere o privilégio do papel de banco

Em linguagem simples: o servidor agora se recusa a ligar quando usa um acesso ao banco de dados poderoso demais, que deixaria uma família enxergar os dados de outra.

A17: consulta pg_roles/pg_class/pg_has_role do current_user e recusa superusuário,
BYPASSRLS, CREATEROLE, membro do dono das tabelas e membro de papel privilegiado, além
do nome do dono. Roda em todo ambiente, inclusive nos testes. O teste que sobe com o
dono restaura as variáveis de conexão no fim.

<linhas de autoria indicadas pelo harness>"
```

---

### Task 2: A lista de convites devolve só convite vivo (A7)

**Files:**
- Modify: `backend/Sources/App/Controllers/HouseholdController.swift`, `func listInvites` (hoje `:172-190`)
- Modify: `client/FridgeMagnet/Core/Networking/APIClient.swift`, comentário `///` em cima de `func listInvites()` (hoje `:166-168`)
- Test: `backend/Tests/AppTests/InviteTests.swift`, `testListInvitesReturnsOnlyLiveInvitesOfTheCurrentHousehold` (reescrever; hoje `:289-302`) e helper novo

**Interfaces:**
- Produces (helper de teste, privado de `InviteTests`, usado também na Task 3): `private static func insertInvite(app: Application, householdID: UUID, createdBy: UUID, code: String, expiresAt: Date, revokedAt: Date? = nil) async throws`

- [ ] **Step 1: Escrever o teste que falha**

Acrescente o helper depois de `makeUserAndToken` em `InviteTests`:

```swift
    /// Grava um convite direto pela conexão do dono — único jeito de ter um convite vencido
    /// ou revogado sem esperar 7 dias. Mesmo atalho de
    /// `testJoinWithExpiredInviteReturnsInviteExpired` (a tabela não tem FORCE, então o dono
    /// não passa pela policy).
    private static func insertInvite(
        app: Application,
        householdID: UUID,
        createdBy: UUID,
        code: String,
        expiresAt: Date,
        revokedAt: Date? = nil
    ) async throws {
        let invite = HouseholdInvite(
            householdID: householdID,
            code: code,
            createdByUserID: createdBy,
            expiresAt: expiresAt,
            revokedAt: revokedAt
        )
        try await invite.save(on: app.db(.owner))
    }
```

Substitua o teste inteiro `func testListInvitesReturnsOnlyLiveInvitesOfTheCurrentHousehold()` (na seção `// MARK: GET /api/v1/households/current/invites`; o helper acima já mudou o número das linhas) por:

```swift
    func testListInvitesReturnsOnlyLiveInvitesOfTheCurrentHousehold() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            let household = try await Self.postHousehold(app: app, bearer: admin.token)
            let live = try await Self.postInvite(app: app, bearer: admin.token)
            let liveCode = try XCTUnwrap(live.dto?.code)

            try await Self.insertInvite(
                app: app, householdID: household.id, createdBy: admin.id,
                code: "VENCID", expiresAt: Date().addingTimeInterval(-60)
            )
            try await Self.insertInvite(
                app: app, householdID: household.id, createdBy: admin.id,
                code: "REVOGD", expiresAt: Date().addingTimeInterval(3600), revokedAt: Date()
            )

            let otherAdmin = try await Self.makeUserAndToken(app: app, displayName: "Admin da Outra Casa")
            _ = try await Self.postHousehold(app: app, bearer: otherAdmin.token, name: "Outra Casa")
            let foreign = try await Self.postInvite(app: app, bearer: otherAdmin.token)
            XCTAssertEqual(foreign.status, .created)

            let result = try await Self.getInvites(app: app, bearer: admin.token)
            XCTAssertEqual(result.status, .ok)
            XCTAssertEqual(
                result.dtos?.map(\.code), [liveCode],
                "nem o vencido, nem o revogado, nem o convite da outra casa"
            )
        }
    }

    func testListInvitesIsEmptyWhenEveryInviteOfTheHouseholdExpired() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            let household = try await Self.postHousehold(app: app, bearer: admin.token)
            try await Self.insertInvite(
                app: app, householdID: household.id, createdBy: admin.id,
                code: "VENCID", expiresAt: Date().addingTimeInterval(-60)
            )

            let result = try await Self.getInvites(app: app, bearer: admin.token)
            XCTAssertEqual(result.status, .ok)
            XCTAssertEqual(
                result.dtos?.count, 0,
                "sem convite vivo a lista vem vazia — é o sinal para a folha gerar um novo"
            )
        }
    }
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd backend && swift test --filter AppTests.InviteTests 2>&1 | grep -E "error:|failed|Executed"`
Expected: as duas falham, a primeira com `("Optional(["VENCID", "<código>"])") is not equal to ("Optional(["<código>"])")` e a segunda com `("Optional(1)") is not equal to ("Optional(0)")`.

- [ ] **Step 3: Implementar**

Em `listInvites`, entre o filtro de `revokedAt` e o `sort`, entra `.filter(\.$expiresAt > Date())`, com este comentário em cima da consulta:

```swift
        // Só convite vivo (A7): não revogado e com validade no futuro. Sem nenhum vivo a
        // lista vem vazia, e é isso que faz a folha do cliente gerar um código novo em vez
        // de mostrar para sempre um que já venceu.
```

No `APIClient.listInvites`, o comentário `///` em cima de `func listInvites()` passa a dizer: "Só convites vivos (não revogados e dentro da validade), do mais recente para o mais antigo; lista vazia quer dizer que a casa não tem código válido."

- [ ] **Step 4: Rodar e ver passar**

Run: `cd backend && swift test --filter AppTests.InviteTests 2>&1 | tail -n 3` → `Executed 10 tests, with 0 failures` (eram 9; um reescrito, um novo).

- [ ] **Step 5: Commit**

```bash
git add backend/Sources/App/Controllers/HouseholdController.swift backend/Tests/AppTests/InviteTests.swift client/FridgeMagnet/Core/Networking/APIClient.swift
git commit -m "fix(convite): a lista de convites devolve só código ainda válido

Em linguagem simples: a tela de convidar deixa de mostrar um código vencido e passa a gerar um novo quando o antigo perde a validade.

A7: listInvites filtra expires_at no futuro. O teste agora tem convite vivo, vencido,
revogado e de outra casa, e um segundo caso prova a lista vazia.

<linhas de autoria indicadas pelo harness>"
```

---

### Task 3: Remover membro revoga os convites, e o admin tem rota para revogar (A6)

**Files:**
- Modify: `backend/Sources/App/Controllers/HouseholdController.swift`: comentário `///` do tipo (`:7-16`); rotas em `boot(routes:)` (`:48-52`); `func createInvite` (lock da casa e releitura do papel antes do INSERT); handler e helper novos depois de `func listInvites`; `func join` (segunda leitura do convite depois de `lockHouseholdRow`); `func removeMember` (hoje `:414-474`, mas a Task 2 e os passos acima desta tarefa mudam o número: ache pelo nome)
- Modify: `backend/Sources/App/Models/HouseholdInvite.swift:31-33` (comentário de `revokedAt`)
- Test: `backend/Tests/AppTests/InviteTests.swift`

**Interfaces:**
- Consumes: `InviteTests.insertInvite` (Task 2).
- Produces:
  - rota `DELETE /api/v1/households/current/invites`, só admin, sem corpo, 204 (idempotente); 403 para não admin; pega o lock da casa antes do `UPDATE`; revoga todo convite não revogado da casa, de qualquer criador (decisão do Joel de 29/11/2026, item 7). A Task 4 consome a rota;
  - `removeMember` passa a revogar todo convite não revogado da casa, de qualquer criador, na mesma transação, ainda sob o lock (decisão do Joel de 29/11/2026, item 6);
  - `join` lê o convite de novo depois do lock e responde 410 `inviteExpired` se ele deixou de valer ou mudou de casa;
  - `createInvite` pega o lock da casa antes do INSERT e relê, já com ele, se quem pede ainda é admin desta casa; se não for, 403 `forbidden` sem gravar. Contrato da rota igual para quem continua admin (201 com o `InviteDTO`);
  - `static func revokeLiveInvites(householdID: UUID, on database: any Database) async throws` em `HouseholdController`, interno (sem `private`), com a pré-condição "quem chama já segura `lockHouseholdRow` na mesma transação". Como `lockHouseholdRow` continua `private`, todo consumidor fica dentro de `HouseholdController`. Consumidor seguinte previsto: `leaveHousehold`, pelo `2026-11-29-correcoes-casa-e-avisos.md` (a escrever).
- Produces (helpers de teste, privados de `InviteTests`): `deleteInvites(app:bearer:)`, `deleteMember(app:bearer:memberID:)`, `memberID(app:bearer:displayName:)`, `promoteToAdmin(app:bearer:memberID:)` e `makeCoAdmin(app:adminToken:code:displayName:)`.

- [ ] **Step 1: Escrever os testes que falham**

Helpers novos em `InviteTests`, depois de `insertInvite`:

```swift
    private static func deleteInvites(app: Application, bearer: String) async throws -> HTTPStatus {
        var capturedStatus: HTTPStatus = .internalServerError
        try await app.testable().test(
            .DELETE, "/api/v1/households/current/invites",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
            }
        )
        return capturedStatus
    }

    private static func deleteMember(
        app: Application,
        bearer: String,
        memberID: UUID
    ) async throws -> (status: HTTPStatus, error: APIErrorResponse?) {
        var capturedStatus: HTTPStatus = .internalServerError
        var capturedError: APIErrorResponse?
        try await app.testable().test(
            .DELETE, "/api/v1/households/current/members/\(memberID.uuidString)",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
                if res.status != .noContent {
                    capturedError = try? res.content.decode(APIErrorResponse.self)
                }
            }
        )
        return (capturedStatus, capturedError)
    }

    private static func memberID(app: Application, bearer: String, displayName: String) async throws -> UUID {
        var captured: [MemberDTO]?
        try await app.testable().test(
            .GET, "/api/v1/households/current/members",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                captured = try res.content.decode([MemberDTO].self)
            }
        )
        return try XCTUnwrap(captured?.first { $0.displayName == displayName }?.id)
    }

    /// Mesmo pedido de `RoleEnforcementTests.patchMemberRole`, só com o que estes testes
    /// precisam: promover alguém a admin e ler o status.
    private static func promoteToAdmin(app: Application, bearer: String, memberID: UUID) async throws -> HTTPStatus {
        var capturedStatus: HTTPStatus = .internalServerError
        try await app.testable().test(
            .PATCH, "/api/v1/households/current/members/\(memberID.uuidString)/role",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(UpdateMemberRoleRequest(role: .admin), as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
            }
        )
        return capturedStatus
    }

    /// Segunda pessoa admin da mesma casa: entra pelo código e é promovida pelo primeiro
    /// admin. Serve para provar que as duas revogações alcançam a casa inteira, não só os
    /// códigos de quem revoga (decisões do Joel de 29/11/2026, itens 6 e 7).
    private static func makeCoAdmin(
        app: Application,
        adminToken: String,
        code: String,
        displayName: String
    ) async throws -> (id: UUID, token: String) {
        let coAdmin = try await makeUserAndToken(app: app, displayName: displayName)
        let joined = try await postJoin(app: app, bearer: coAdmin.token, code: code)
        XCTAssertEqual(joined.status, .ok)
        let coAdminMemberID = try await memberID(app: app, bearer: adminToken, displayName: displayName)
        let promoted = try await promoteToAdmin(app: app, bearer: adminToken, memberID: coAdminMemberID)
        XCTAssertEqual(promoted, .ok)
        return coAdmin
    }
```

Testes novos, numa seção `// MARK: Revogação (A6)` antes do teste do gerador. Os asserts nunca levam `await` dentro de `XCTAssert*`/`XCTUnwrap` (autoclosure não é assíncrona): o resultado vai antes para uma constante.

```swift
    func testRemovedMemberCannotRejoinWithTheSameCode() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let invite = try await Self.postInvite(app: app, bearer: admin.token)
            let code = try XCTUnwrap(invite.dto?.code)
            let adult = try await Self.makeUserAndToken(app: app, displayName: "Adulto")
            let joined = try await Self.postJoin(app: app, bearer: adult.token, code: code)
            XCTAssertEqual(joined.status, .ok)

            let adultMemberID = try await Self.memberID(app: app, bearer: admin.token, displayName: "Adulto")
            let removal = try await Self.deleteMember(app: app, bearer: admin.token, memberID: adultMemberID)
            XCTAssertEqual(removal.status, .noContent)

            let rejoin = try await Self.postJoin(app: app, bearer: adult.token, code: code)
            XCTAssertEqual(rejoin.status, .gone)
            XCTAssertEqual(rejoin.error?.code, .inviteExpired)
            let count = try await Self.memberCount(app: app, bearer: admin.token)
            XCTAssertEqual(count, 1, "o removido não volta pela mesma porta")
        }
    }

    /// Decisão do Joel de 29/11/2026 (item 6): remover alguém revoga todos os convites vivos
    /// da casa, inclusive o que outro admin acabou de criar para outra pessoa.
    func testRemovingMemberRevokesEveryLiveInviteOfTheHousehold() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let first = try await Self.postInvite(app: app, bearer: admin.token)
            let firstCode = try XCTUnwrap(first.dto?.code)
            let second = try await Self.postInvite(app: app, bearer: admin.token)
            let secondCode = try XCTUnwrap(second.dto?.code)
            let coAdmin = try await Self.makeCoAdmin(
                app: app, adminToken: admin.token, code: firstCode, displayName: "Coadmin"
            )
            let fromCoAdmin = try await Self.postInvite(app: app, bearer: coAdmin.token)
            let coAdminCode = try XCTUnwrap(fromCoAdmin.dto?.code)
            let adult = try await Self.makeUserAndToken(app: app, displayName: "Adulto")
            let joined = try await Self.postJoin(app: app, bearer: adult.token, code: firstCode)
            XCTAssertEqual(joined.status, .ok)

            let adultMemberID = try await Self.memberID(app: app, bearer: admin.token, displayName: "Adulto")
            let removal = try await Self.deleteMember(app: app, bearer: admin.token, memberID: adultMemberID)
            XCTAssertEqual(removal.status, .noContent)

            let listed = try await Self.getInvites(app: app, bearer: admin.token)
            XCTAssertEqual(listed.dtos?.count, 0)
            let newcomer = try await Self.makeUserAndToken(app: app, displayName: "Recém-chegada")
            for code in [firstCode, secondCode, coAdminCode] {
                let late = try await Self.postJoin(app: app, bearer: newcomer.token, code: code)
                XCTAssertEqual(late.error?.code, .inviteExpired, "todo código vivo da casa cai junto com a remoção, de qualquer admin")
            }
            let count = try await Self.memberCount(app: app, bearer: admin.token)
            XCTAssertEqual(count, 2, "ficam só Admin e Coadmin")
        }
    }

    /// Decisão do Joel de 29/11/2026 (item 7): "Gerar novo código" revoga todos os códigos
    /// vivos da casa, não só os criados por quem toca o botão.
    func testRevokingInvitesAlsoDropsCodesCreatedByAnotherAdmin() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let fromAdmin = try await Self.postInvite(app: app, bearer: admin.token)
            let adminCode = try XCTUnwrap(fromAdmin.dto?.code)
            let coAdmin = try await Self.makeCoAdmin(
                app: app, adminToken: admin.token, code: adminCode, displayName: "Coadmin"
            )
            let fromCoAdmin = try await Self.postInvite(app: app, bearer: coAdmin.token)
            let coAdminCode = try XCTUnwrap(fromCoAdmin.dto?.code)

            let revoked = try await Self.deleteInvites(app: app, bearer: admin.token)
            XCTAssertEqual(revoked, .noContent)

            let listedByCoAdmin = try await Self.getInvites(app: app, bearer: coAdmin.token)
            XCTAssertEqual(listedByCoAdmin.dtos?.count, 0, "o código do outro admin também saiu da lista")
            let newcomer = try await Self.makeUserAndToken(app: app, displayName: "Recém-chegada")
            for code in [adminCode, coAdminCode] {
                let attempt = try await Self.postJoin(app: app, bearer: newcomer.token, code: code)
                XCTAssertEqual(attempt.error?.code, .inviteExpired, "nenhum filtro por quem criou o convite")
            }
        }
    }

    func testFailedRemovalKeepsInvitesAlive() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let invite = try await Self.postInvite(app: app, bearer: admin.token)
            let code = try XCTUnwrap(invite.dto?.code)

            let adminMemberID = try await Self.memberID(app: app, bearer: admin.token, displayName: "Admin")
            let selfRemoval = try await Self.deleteMember(app: app, bearer: admin.token, memberID: adminMemberID)
            XCTAssertEqual(selfRemoval.status, .conflict)
            XCTAssertEqual(selfRemoval.error?.code, .cannotRemoveSelf)
            let unknownRemoval = try await Self.deleteMember(app: app, bearer: admin.token, memberID: UUID())
            XCTAssertEqual(unknownRemoval.status, .notFound)

            let listed = try await Self.getInvites(app: app, bearer: admin.token)
            XCTAssertEqual(listed.dtos?.map(\.code), [code], "remoção recusada não revoga nada")
            let newcomer = try await Self.makeUserAndToken(app: app, displayName: "Recém-chegada")
            let joined = try await Self.postJoin(app: app, bearer: newcomer.token, code: code)
            XCTAssertEqual(joined.status, .ok)
        }
    }

    func testAdminRevokesInvitesAndOnlyTheNewCodeWorks() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let old = try await Self.postInvite(app: app, bearer: admin.token)
            let oldCode = try XCTUnwrap(old.dto?.code)

            let revoked = try await Self.deleteInvites(app: app, bearer: admin.token)
            XCTAssertEqual(revoked, .noContent)
            let listed = try await Self.getInvites(app: app, bearer: admin.token)
            XCTAssertEqual(listed.dtos?.count, 0)

            let newcomer = try await Self.makeUserAndToken(app: app, displayName: "Recém-chegada")
            let withOld = try await Self.postJoin(app: app, bearer: newcomer.token, code: oldCode)
            XCTAssertEqual(withOld.error?.code, .inviteExpired)

            let fresh = try await Self.postInvite(app: app, bearer: admin.token)
            let freshCode = try XCTUnwrap(fresh.dto?.code)
            XCTAssertNotEqual(freshCode, oldCode)
            let withFresh = try await Self.postJoin(app: app, bearer: newcomer.token, code: freshCode)
            XCTAssertEqual(withFresh.status, .ok)
        }
    }

    func testRevokingWithoutLiveInviteIsIdempotent() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let first = try await Self.deleteInvites(app: app, bearer: admin.token)
            let second = try await Self.deleteInvites(app: app, bearer: admin.token)
            XCTAssertEqual(first, .noContent)
            XCTAssertEqual(second, .noContent)
        }
    }

    func testNonAdminCannotRevokeInvites() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let invite = try await Self.postInvite(app: app, bearer: admin.token)
            let code = try XCTUnwrap(invite.dto?.code)
            let adult = try await Self.makeUserAndToken(app: app, displayName: "Adulto")
            let joined = try await Self.postJoin(app: app, bearer: adult.token, code: code)
            XCTAssertEqual(joined.status, .ok)

            let attempt = try await Self.deleteInvites(app: app, bearer: adult.token)
            XCTAssertEqual(attempt, .forbidden)
            let listed = try await Self.getInvites(app: app, bearer: admin.token)
            XCTAssertEqual(listed.dtos?.map(\.code), [code])
        }
    }

    func testRevokingInvitesNeverTouchesAnotherHousehold() async throws {
        try await TestSupport.withApp { app in
            let adminA = try await Self.makeUserAndToken(app: app, displayName: "Admin A")
            _ = try await Self.postHousehold(app: app, bearer: adminA.token, name: "Casa A")
            _ = try await Self.postInvite(app: app, bearer: adminA.token)
            let adminB = try await Self.makeUserAndToken(app: app, displayName: "Admin B")
            _ = try await Self.postHousehold(app: app, bearer: adminB.token, name: "Casa B")
            let inviteB = try await Self.postInvite(app: app, bearer: adminB.token)
            let codeB = try XCTUnwrap(inviteB.dto?.code)

            let revoked = try await Self.deleteInvites(app: app, bearer: adminA.token)
            XCTAssertEqual(revoked, .noContent)

            let listedB = try await Self.getInvites(app: app, bearer: adminB.token)
            XCTAssertEqual(listedB.dtos?.map(\.code), [codeB])
            let newcomer = try await Self.makeUserAndToken(app: app, displayName: "Recém-chegada")
            let joined = try await Self.postJoin(app: app, bearer: newcomer.token, code: codeB)
            XCTAssertEqual(joined.status, .ok)
        }
    }

    /// Mesmo molde de `testJoinRejectsAtCapacity` e de
    /// `MembershipTests.testConcurrentLastTwoAdminsLeavingLeavesExactlyOneAdmin`: remoção e
    /// rejoin do removido em paralelo, repetidos algumas vezes para dar chance à janela entre
    /// a primeira leitura do convite no `join` e o lock da casa. Qualquer que seja a ordem, o
    /// removido nunca termina na casa: ou o `join` viu a linha dele antes do commit da
    /// remoção (200 sem inserir), ou viu a revogação na segunda leitura (410).
    func testRemovedMemberRacingToRejoinNeverEndsUpInTheHousehold() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)

            for round in 0..<5 {
                let invite = try await Self.postInvite(app: app, bearer: admin.token)
                let code = try XCTUnwrap(invite.dto?.code)
                let displayName = "Removido \(round)"
                let removed = try await Self.makeUserAndToken(app: app, displayName: displayName)
                let joined = try await Self.postJoin(app: app, bearer: removed.token, code: code)
                XCTAssertEqual(joined.status, .ok)
                let removedMemberID = try await Self.memberID(app: app, bearer: admin.token, displayName: displayName)

                async let removal = Self.deleteMember(app: app, bearer: admin.token, memberID: removedMemberID)
                async let rejoin = Self.postJoin(app: app, bearer: removed.token, code: code)
                let (removalResult, rejoinResult) = try await (removal, rejoin)

                XCTAssertEqual(removalResult.status, .noContent, "rodada \(round)")
                XCTAssertTrue(
                    [HTTPStatus.ok, .gone].contains(rejoinResult.status),
                    "rodada \(round): o rejoin só pode ser o 200 idempotente de antes da remoção ou 410"
                )
                let count = try await Self.memberCount(app: app, bearer: admin.token)
                XCTAssertEqual(count, 1, "rodada \(round): o removido nunca volta, nem em corrida com a remoção")
            }
        }
    }

    /// Quarto caminho (Review Focus 1): remoção de um coadmin e `POST /invites` do próprio
    /// removido em paralelo. Qualquer que seja a ordem, o removido nunca sai com um código
    /// vivo: ou o INSERT dele foi confirmado antes de a remoção pegar o lock da casa, e a
    /// revogação o alcança (410 depois), ou `createInvite` esperou o lock, releu o papel e
    /// respondeu 403 sem gravar, ou o middleware já não o achou na casa (403). Mesma ressalva
    /// de janela curta do teste acima: é guarda de regressão, a ordem se confere no código.
    func testRemovedAdminRacingToCreateInviteNeverGetsALiveCode() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let newcomer = try await Self.makeUserAndToken(app: app, displayName: "Recém-chegada")

            for round in 0..<5 {
                let invite = try await Self.postInvite(app: app, bearer: admin.token)
                let code = try XCTUnwrap(invite.dto?.code)
                let displayName = "Coadmin \(round)"
                let coAdmin = try await Self.makeCoAdmin(
                    app: app, adminToken: admin.token, code: code, displayName: displayName
                )
                let coAdminMemberID = try await Self.memberID(app: app, bearer: admin.token, displayName: displayName)

                async let removal = Self.deleteMember(app: app, bearer: admin.token, memberID: coAdminMemberID)
                async let creation = Self.postInvite(app: app, bearer: coAdmin.token)
                let (removalResult, creationResult) = try await (removal, creation)

                XCTAssertEqual(removalResult.status, .noContent, "rodada \(round)")
                XCTAssertTrue(
                    [HTTPStatus.created, .forbidden].contains(creationResult.status),
                    "rodada \(round): ou criou antes da remoção, ou foi recusado"
                )
                if let leakedCode = creationResult.dto?.code {
                    let attempt = try await Self.postJoin(app: app, bearer: newcomer.token, code: leakedCode)
                    XCTAssertEqual(
                        attempt.error?.code, .inviteExpired,
                        "rodada \(round): código criado pelo removido antes da remoção cai junto com ela"
                    )
                }
                let listed = try await Self.getInvites(app: app, bearer: admin.token)
                XCTAssertEqual(listed.dtos?.count, 0, "rodada \(round): nenhum código vivo sobra na casa")
                let count = try await Self.memberCount(app: app, bearer: admin.token)
                XCTAssertEqual(count, 1, "rodada \(round): só o Admin fica")
            }
        }
    }
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd backend && swift test --filter AppTests.InviteTests 2>&1 | grep -E "failed|Executed"`
Expected:
- `testRemovedMemberCannotRejoinWithTheSameCode` falha com `.ok` no lugar de `.gone`;
- `testRemovingMemberRevokesEveryLiveInviteOfTheHousehold` falha: a lista traz os três códigos, a recém-chegada entra pelo primeiro (os outros dois dão 200 idempotente, sem inserção, porque ela já é membro) e a contagem fica em 3, não em 2;
- os cinco testes da rota (`testAdminRevokesInvitesAndOnlyTheNewCodeWorks`, `testRevokingInvitesAlsoDropsCodesCreatedByAnotherAdmin`, `testRevokingWithoutLiveInviteIsIdempotent`, `testNonAdminCannotRevokeInvites`, `testRevokingInvitesNeverTouchesAnotherHousehold`) falham com `404 Not Found`, porque ela ainda não existe;
- `testFailedRemovalKeepsInvitesAlive` já passa e fica como guarda;
- `testRemovedMemberRacingToRejoinNeverEndsUpInTheHousehold` deve falhar em alguma das cinco rodadas (sem revogação, um rejoin que chega depois da remoção entra com 200 e a contagem fica em 2). Ele **não** separa sozinho a correção da corrida da correção em sequência: a janela entre a primeira leitura e o lock é curta e o teste pode passar mesmo sem a segunda leitura. Ele fica como guarda de regressão; a ordem entre as quatro rotas se confere no código (Review Focus 1);
- `testRemovedAdminRacingToCreateInviteNeverGetsALiveCode` falha já na primeira rodada, mas pelo motivo errado: sem revogação na remoção, o código do Admin (e o do coadmin, se ele criou) continua na lista. Com a revogação feita e sem o lock em `createInvite`, ele pode passar ou falhar conforme a janela; a mesma ressalva do teste anterior vale aqui: não separa sozinho o lock de `createInvite`, que se confere no código.

- [ ] **Step 3: Implementar**

Em `boot(routes:)`, depois de `adminScoped.get("current", "invites", use: listInvites)`:

```swift
        adminScoped.delete("current", "invites", use: revokeInvites)
```

Em `createInvite`, logo depois de `let userID = try user.requireID()` e antes de `let expiresAt = ...`:

```swift
        guard let sql = req.scopedDB as? SQLDatabase else {
            fatalError("HouseholdController.createInvite exige um SQLDatabase (FluentSQL escape hatch)")
        }

        // A6: mesmo lock de `join`, `removeMember`, `revokeInvites` e `updateMemberRole`,
        // segurado até o commit da transação do middleware. O middleware leu a filiação e o
        // papel de quem pede ANTES deste ponto. Se outro admin o removeu (ou rebaixou)
        // enquanto este pedido esperava, a revogação de `removeMember` já foi confirmada sem
        // alcançar este convite, que ainda não existia, e quem foi removido sairia com um
        // código vivo. Por isso a linha é lida de novo aqui, já com o lock: comando novo,
        // retrato novo em READ COMMITTED, sob a RLS. Se a remoção ainda não pegou o lock, este
        // INSERT é confirmado antes e o UPDATE dela o alcança.
        guard try await Self.lockHouseholdRow(householdID: context.householdID, on: sql) != nil else {
            throw Abort(.internalServerError)
        }
        let stillAdmin = try await HouseholdMember.query(on: req.scopedDB)
            .filter(\.$household.$id == context.householdID)
            .filter(\.$user.$id == userID)
            .filter(\.$role == MemberRole.admin.rawValue)
            .first()
        guard stillAdmin != nil else {
            return try Self.errorResponse(
                code: .forbidden,
                message: "Você não tem permissão para esta ação.",
                status: .forbidden
            )
        }
```

O laço de geração do código e o resto de `createInvite` ficam como estão.

Handler e helper novos depois de `listInvites`:

```swift
    // MARK: DELETE /api/v1/households/current/invites

    /// Admin-only (A6) — invalida todo convite ainda não revogado da casa, de qualquer admin
    /// que o tenha criado. Sem corpo e sem alvo de propósito: nenhum código viaja na URL (o
    /// log de acesso registra o caminho), e a folha do cliente mostra um código por vez, então
    /// "trocar o código" é revogar todos e criar um; o app pede confirmação antes. Idempotente:
    /// sem convite vivo, 204 do mesmo jeito.
    @Sendable
    func revokeInvites(req: Request) async throws -> Response {
        guard let context = req.householdContext else {
            throw Abort(.forbidden)
        }
        guard let sql = req.scopedDB as? SQLDatabase else {
            fatalError("HouseholdController.revokeInvites exige um SQLDatabase (FluentSQL escape hatch)")
        }

        // Mesmo lock de `join`, segurado até o commit da transação do middleware. Um `join`
        // que já passou pela primeira leitura do código ou termina antes desta revogação, ou
        // espera o lock e enxerga `revoked_at` na segunda leitura. Sem ele, o admin recebe 204
        // e um `join` em andamento ainda grava depois.
        guard try await Self.lockHouseholdRow(householdID: context.householdID, on: sql) != nil else {
            throw Abort(.internalServerError)
        }
        try await Self.revokeLiveInvites(householdID: context.householdID, on: req.scopedDB)
        return Response(status: .noContent)
    }

    /// `UPDATE household_invites SET revoked_at = agora` em todos os convites não revogados
    /// da casa, sem filtro por quem os criou, sob a policy `household_isolation` (o papel de
    /// runtime não é dono da tabela). Usado pela rota acima e por `removeMember`, na transação
    /// do `HouseholdContextMiddleware`. Fica `static` sem `private`, como
    /// `wouldLeaveHouseholdWithoutAdmin`, para qualquer outro caminho que precise invalidar os
    /// convites da casa usar esta função, nunca uma cópia. Quem chama precisa já segurar
    /// `lockHouseholdRow` na mesma transação: é o que ordena a revogação com um `join` ou um
    /// `createInvite` concorrente. Como `lockHouseholdRow` é `private`, isso só se cumpre
    /// dentro deste tipo (por exemplo, em `leaveHousehold`); chamar daqui de fora sem o lock
    /// reabre a corrida.
    static func revokeLiveInvites(householdID: UUID, on database: any Database) async throws {
        try await HouseholdInvite.query(on: database)
            .filter(\.$household.$id == householdID)
            .filter(\.$revokedAt == nil)
            .set(\.$revokedAt, to: Date())
            .update()
    }
```

Em `removeMember`, entre `try await member.delete(on: req.scopedDB)` e o `return`:

```swift
        // A6: o removido não pode voltar pelo mesmo código. Revoga todo convite vivo da casa,
        // de qualquer admin, na mesma transação e ainda sob o lock da casa pego acima — se a revogação falhar, a
        // remoção desfaz junto, e um `join` concorrente só segue depois do commit, quando a
        // segunda leitura do código já vê `revoked_at`. Sair por conta própria
        // (`leaveHousehold`) não revoga: quem sai escolheu sair.
        try await Self.revokeLiveInvites(householdID: context.householdID, on: req.scopedDB)
```

Em `join`, logo depois do `guard try await Self.lockHouseholdRow(householdID: householdID, on: sql) != nil else { throw Abort(.internalServerError) }` e antes da contagem `let memberCount = ...`:

```swift
            // A6: segunda leitura do convite, já com o lock da casa. O Postgres está em READ
            // COMMITTED: cada comando enxerga o que foi confirmado antes dele começar.
            // `removeMember` e `revokeInvites` revogam segurando este mesmo lock até o commit,
            // então uma revogação que terminou enquanto este `join` esperava aparece aqui. Sem
            // isto, quem passou pela primeira leitura antes da revogação (inclusive o membro que
            // acabou de ser removido) entraria com o código já revogado.
            guard try await Self.resolveInviteHouseholdID(code: normalizedCode, on: sql) == householdID else {
                return try Self.errorResponse(
                    code: .inviteExpired,
                    message: "Este convite expirou.",
                    status: .gone
                )
            }
```

O caminho "já é membro" (antes do lock) fica como está: ele responde 200 sem inserir nada, e uma remoção confirmada depois apaga a linha do mesmo jeito.

Comentários:
- no topo do tipo (`:15-16`), "as quatro rotas admin-only (criar/listar convite, trocar papel de membro)" passa a "as rotas admin-only (criar, listar e revogar convite; trocar papel e remover membro)";
- em `HouseholdInvite.revokedAt` (`:31-33`), o texto passa a "`nil` enquanto o convite está ativo. Preenchido por `DELETE /households/current/invites` e pela remoção de um membro (A6)".

- [ ] **Step 4: Rodar e ver passar**

Run: `cd backend && swift test --filter AppTests.InviteTests 2>&1 | tail -n 3` → `Executed 20 tests, with 0 failures` (10 da Task 2 + 10 desta: oito de revogação e os dois de corrida).
Run: `grep -n "created_by\|createdBy" backend/Sources/App/Controllers/HouseholdController.swift` → só a linha que já existia em `createInvite` (quem criou o convite); nada em `revokeLiveInvites`, `revokeInvites` nem `removeMember`.
Run: `grep -n "lockHouseholdRow(householdID: context.householdID" backend/Sources/App/Controllers/HouseholdController.swift` → cinco linhas, uma em cada um de `createInvite`, `revokeInvites`, `updateMemberRole`, `removeMember` e `leaveHousehold` (o `join` usa `householdID: householdID`). Em `createInvite`, a linha do lock vem antes do laço que grava o convite.
Run: `cd backend && swift test --filter AppTests.RoleEnforcementTests 2>&1 | tail -n 3` → `0 failures` (quem não é admin continua recebendo 403 do middleware, antes do lock).
Run: `cd backend && swift test --filter AppTests.MembershipTests 2>&1 | tail -n 3` → `0 failures` (em especial `testLeavingFreesSlotForNewJoinAtCapacity`, que prova que sair não revoga).

- [ ] **Step 5: Commit**

```bash
git add backend/Sources/App/Controllers/HouseholdController.swift backend/Sources/App/Models/HouseholdInvite.swift backend/Tests/AppTests/InviteTests.swift
git commit -m "fix(convite): remover membro invalida os códigos e o admin pode revogá-los

Em linguagem simples: quem é removido da casa não consegue mais voltar com o mesmo código de convite, e quem administra a casa pode invalidar de uma vez todos os códigos que ainda valem.

A6, com as decisões do Joel de 29/11/2026 (itens 6 e 7): removeMember revoga todos os
convites vivos da casa, de qualquer admin, na mesma transação; rota nova
DELETE /households/current/invites, só admin, sem alvo, 204 idempotente, sob o lock da
casa, com o mesmo alcance. join lê o convite de novo depois do lock e responde 410 se
ele foi revogado enquanto esperava, o que fecha a corrida entre remoção e rejoin.
createInvite pega o mesmo lock e relê o papel de quem pede antes de gravar (403 sem
gravar se ele deixou de ser admin), o que fecha a corrida entre a remoção de um admin e
um convite criado por ele. revokeLiveInvites fica interno para o plano da casa
reaproveitar dentro do controller. Sem migração: revoked_at e o GRANT UPDATE já existiam.

<linhas de autoria indicadas pelo harness>"
```

---

### Task 4: "Gerar novo código" na folha de convite (A6/A7 no cliente)

**Files:**
- Create: `client/FridgeMagnet/Features/Household/InviteSheetViewModel.swift`
- Modify: `client/FridgeMagnet/Features/Household/InviteSheet.swift`: estado novo em `struct InviteSheet`; a função que desenha o convite carregado (hoje `private func inviteContent(_:)`, com o código, a validade e o `ShareLink`); sai a classe `InviteSheetViewModel` declarada no próprio arquivo (hoje `private final class`, com `@MainActor @Observable` e o comentário em cima)
- Modify: `client/FridgeMagnet/Core/Networking/APIClient.swift` (método novo logo depois do fim de `func listInvites()`; a Task 2 mexeu no comentário dele, então ache pelo nome)
- Modify: o arquivo onde `enum FMCopy` estiver na hora (hoje `client/FridgeMagnet/DesignSystem/FMTheme.swift`; a migração visual em andamento o leva para `client/FridgeMagnet/DesignSystem/FMCopy.swift`): três textos novos logo depois de `static let inviteSheetLoadErrorMessage`, e uma frase a mais no fim do texto de `static func householdRemoveConfirmMessage(_:)`
- Test: `client/FridgeMagnetTests/InviteSheetViewModelTests.swift`

A camada visual do cliente está sendo reescrita para o pacote `MaterialDesign` por outro trabalho. **Antes de editar, leia `InviteSheet.swift`, `HouseholdView.swift` e o arquivo de `FMCopy` como estiverem na hora**, ache tudo pelo símbolo e pelo comportamento descritos aqui (nunca por número de linha) e use nos elementos novos o mesmo estilo dos vizinhos (ver o passo 3).

**Interfaces:**
- Consumes: rota `DELETE /api/v1/households/current/invites` (Task 3).
- Produces:
  - `APIClient.revokeInvites() async throws`, que lança `APIClientError` tipado quando o status não é 204;
  - `@MainActor @Observable final class InviteSheetViewModel { enum LoadState { case loading, loaded(InviteDTO), error(message: String) }; private(set) var state: LoadState; init(apiClient: APIClient = APIClient()); func loadOrCreateInvite() async; func replaceInvite() async }`;
  - `FMCopy.inviteSheetReplaceCTA`, `FMCopy.inviteSheetReplaceFootnote`, `FMCopy.inviteSheetReplaceErrorMessage`;
  - `replaceInvite()` com dois erros: falha ao revogar → `FMCopy.inviteSheetReplaceErrorMessage`; revogou e falhou ao criar → `FMCopy.inviteSheetLoadErrorMessage`;
  - `FMCopy.householdRemoveConfirmMessage(_:)` avisa que os códigos de convite da casa também deixam de funcionar (mesma assinatura, `HouseholdView` não muda).

- [ ] **Step 1: Escrever o teste que falha**

```swift
import XCTest
import FridgeMagnetShared
@testable import FridgeMagnet

/// Transporte falso da folha de convite — dono deste arquivo, mesmo padrão de
/// `HouseholdViewModelTests`. Simula o servidor pelo comportamento: `DELETE` bem-sucedido
/// esvazia a lista de convites vivos; `createStatus` diferente de 201 simula a criação que
/// falha depois de a revogação já ter sido confirmada.
private actor InviteStubTransport: APIClientTransport {
    private var liveInvites: [InviteDTO]
    private let createdInvite: InviteDTO
    private let revokeStatus: Int
    private let createStatus: Int
    private(set) var calls: [String] = []

    init(liveInvites: [InviteDTO], createdInvite: InviteDTO, revokeStatus: Int = 204, createStatus: Int = 201) {
        self.liveInvites = liveInvites
        self.createdInvite = createdInvite
        self.revokeStatus = revokeStatus
        self.createStatus = createStatus
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = request.url!
        let method = request.httpMethod ?? "GET"
        calls.append("\(method) \(url.path)")
        guard url.path.hasSuffix("/households/current/invites") else {
            fatalError("rota não esperada no teste: \(method) \(url.path)")
        }
        switch method {
        case "GET":
            return (try ServerWire.encoder.encode(liveInvites), Self.response(url, 200))
        case "POST":
            guard createStatus == 201 else { return (Data(), Self.response(url, createStatus)) }
            return (try ServerWire.encoder.encode(createdInvite), Self.response(url, 201))
        case "DELETE":
            if revokeStatus == 204 { liveInvites = [] }
            return (Data(), Self.response(url, revokeStatus))
        default:
            fatalError("método não esperado no teste: \(method)")
        }
    }

    private static func response(_ url: URL, _ status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
    }
}

@MainActor
final class InviteSheetViewModelTests: XCTestCase {
    private let baseURL = URL(string: "http://test.local")!
    private let invitesPath = "/api/v1/households/current/invites"

    private func invite(_ code: String) -> InviteDTO {
        InviteDTO(code: code, url: "fridgemagnet://join/\(code)", expiresAt: Date().addingTimeInterval(86_400))
    }

    private func shownCode(_ viewModel: InviteSheetViewModel) -> String? {
        if case .loaded(let invite) = viewModel.state { return invite.code }
        return nil
    }

    func testWithoutLiveInviteGeneratesANewOne() async {
        let transport = InviteStubTransport(liveInvites: [], createdInvite: invite("NOVO23"))
        let viewModel = InviteSheetViewModel(apiClient: APIClient(transport: transport, baseURL: baseURL))

        await viewModel.loadOrCreateInvite()

        XCTAssertEqual(shownCode(viewModel), "NOVO23")
        let calls = await transport.calls
        XCTAssertEqual(calls, ["GET \(invitesPath)", "POST \(invitesPath)"])
    }

    func testWithLiveInviteShowsItWithoutCreating() async {
        let transport = InviteStubTransport(liveInvites: [invite("VIVO45")], createdInvite: invite("NOVO23"))
        let viewModel = InviteSheetViewModel(apiClient: APIClient(transport: transport, baseURL: baseURL))

        await viewModel.loadOrCreateInvite()

        XCTAssertEqual(shownCode(viewModel), "VIVO45")
        let calls = await transport.calls
        XCTAssertEqual(calls, ["GET \(invitesPath)"])
    }

    func testReplaceInviteRevokesThenCreates() async {
        let transport = InviteStubTransport(liveInvites: [invite("VIVO45")], createdInvite: invite("NOVO23"))
        let viewModel = InviteSheetViewModel(apiClient: APIClient(transport: transport, baseURL: baseURL))
        await viewModel.loadOrCreateInvite()

        await viewModel.replaceInvite()

        XCTAssertEqual(shownCode(viewModel), "NOVO23")
        let calls = await transport.calls
        XCTAssertEqual(calls, ["GET \(invitesPath)", "DELETE \(invitesPath)", "POST \(invitesPath)"])
    }

    func testReplaceInviteFailureShowsErrorAndNeverCreates() async {
        let transport = InviteStubTransport(
            liveInvites: [invite("VIVO45")], createdInvite: invite("NOVO23"), revokeStatus: 403
        )
        let viewModel = InviteSheetViewModel(apiClient: APIClient(transport: transport, baseURL: baseURL))

        await viewModel.replaceInvite()

        guard case .error(let message) = viewModel.state else {
            return XCTFail("esperava erro depois de a revogação ser recusada")
        }
        XCTAssertEqual(message, FMCopy.inviteSheetReplaceErrorMessage)
        let calls = await transport.calls
        XCTAssertEqual(calls, ["DELETE \(invitesPath)"], "sem revogar, não cria código novo")
    }

    /// A revogação foi confirmada (204) e a criação falhou (500): os códigos antigos já
    /// caíram. A folha não pode dizer "não foi possível trocar", senão o admin continua
    /// mandando um código morto; diz que não gerou o convite, e "Tentar de novo" gera um.
    func testReplaceInviteFailingAfterRevokeSaysTheInviteWasNotGenerated() async {
        let transport = InviteStubTransport(
            liveInvites: [invite("VIVO45")], createdInvite: invite("NOVO23"), createStatus: 500
        )
        let viewModel = InviteSheetViewModel(apiClient: APIClient(transport: transport, baseURL: baseURL))

        await viewModel.replaceInvite()

        guard case .error(let message) = viewModel.state else {
            return XCTFail("esperava erro depois de a criação falhar")
        }
        XCTAssertEqual(message, FMCopy.inviteSheetLoadErrorMessage)
        XCTAssertNotEqual(message, FMCopy.inviteSheetReplaceErrorMessage, "os códigos antigos já caíram")
        let calls = await transport.calls
        XCTAssertEqual(calls, ["DELETE \(invitesPath)", "POST \(invitesPath)"])
    }
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: a Verificação do cliente (V), trocando o primeiro `xcodebuild ... test` por um com `-only-testing:FridgeMagnetTests/InviteSheetViewModelTests`.
Expected: falha de compilação no arquivo de teste, `cannot find 'InviteSheetViewModel' in scope`. Hoje o view model é `private` no nível do arquivo `InviteSheet.swift`, o que equivale a `fileprivate`: de outro arquivo ele simplesmente não existe, e o compilador não fala em nível de proteção. Pode aparecer junto `type 'FMCopy' has no member 'inviteSheetReplaceErrorMessage'`. Qualquer outro erro indica outro problema: pare e investigue.

- [ ] **Step 3: Implementar**

`client/FridgeMagnet/Features/Household/InviteSheetViewModel.swift`:

```swift
import FridgeMagnetShared
import Foundation
import Observation

/// Estado da folha de convite (carregando, carregado ou erro). Saiu de `InviteSheet.swift` para
/// ser testável. A regra de validade é do servidor: a lista só traz convite vivo (A7), e
/// revogar é uma rota só de admin (A6). Aqui só se decide o que mostrar.
@MainActor
@Observable
final class InviteSheetViewModel {
    enum LoadState {
        case loading
        case loaded(InviteDTO)
        case error(message: String)
    }

    private(set) var state: LoadState = .loading

    private let apiClient: APIClient

    init(apiClient: APIClient = APIClient()) {
        self.apiClient = apiClient
    }

    /// Mostra o convite vivo mais recente; sem nenhum vivo, gera um novo.
    func loadOrCreateInvite() async {
        state = .loading
        do {
            let invites = try await apiClient.listInvites()
            if let mostRecent = invites.first {
                state = .loaded(mostRecent)
                return
            }
            let created = try await apiClient.createInvite()
            state = .loaded(created)
        } catch {
            state = .error(message: FMCopy.inviteSheetLoadErrorMessage)
        }
    }

    /// "Gerar novo código": invalida todos os códigos vivos da casa, inclusive os de outro
    /// admin, e mostra um novo. A folha só chama isto depois de o admin confirmar no diálogo.
    /// Dois erros diferentes: se a revogação falhar, não cria nada e diz que não trocou; se
    /// a revogação passou e a criação falhou, os códigos antigos já caíram, então diz que
    /// não gerou o convite. Nos dois casos "Tentar de novo" volta para `loadOrCreateInvite()`,
    /// que lista do servidor e gera um código se não sobrou nenhum vivo.
    func replaceInvite() async {
        state = .loading
        do {
            try await apiClient.revokeInvites()
        } catch {
            state = .error(message: FMCopy.inviteSheetReplaceErrorMessage)
            return
        }
        do {
            let created = try await apiClient.createInvite()
            state = .loaded(created)
        } catch {
            state = .error(message: FMCopy.inviteSheetLoadErrorMessage)
        }
    }
}
```

`APIClient`, logo depois de `listInvites()`:

```swift
    /// `DELETE /api/v1/households/current/invites` — só admin no servidor; invalida todos os
    /// códigos vivos da casa. 204 sem corpo; qualquer outro status vira erro tipado.
    func revokeInvites() async throws {
        let (data, response) = try await send(
            path: "api/v1/households/current/invites", method: "DELETE", body: nil, requiresAuth: true
        )
        guard response.statusCode == 204 else {
            throw Self.typedError(from: data, fallbackStatus: response.statusCode)
        }
    }
```

`FMCopy`, depois de `inviteSheetLoadErrorMessage`, no arquivo onde o tipo estiver na hora (se a migração visual já tiver criado uma seção própria para a folha de convite em `FMCopy.swift`, os três entram nela, junto dos outros `inviteSheet*`):

```swift
    /// "Gerar novo código" revoga todos os códigos vivos da casa, inclusive os que outro
    /// admin já enviou, e só age depois da confirmação (decisão do Joel de 29/11/2026). O
    /// rodapé e a mensagem do diálogo dizem isso com todas as letras, na forma condicional:
    /// embaixo do botão a frase fica sempre visível e não pode parecer que o código da tela
    /// já morreu. `inviteSheetReplaceErrorMessage` só aparece quando a revogação falhou; se
    /// ela passou e a criação falhou, a folha usa `inviteSheetLoadErrorMessage`.
    static let inviteSheetReplaceCTA = "Gerar novo código"
    static let inviteSheetReplaceFootnote = "Ao gerar um novo código, todos os códigos de convite da casa deixam de funcionar, inclusive os que já foram enviados."
    static let inviteSheetReplaceErrorMessage = "Não foi possível trocar o código."
```

No mesmo arquivo, em `static func householdRemoveConfirmMessage(_ name: String) -> String`, o texto devolvido ganha uma frase no fim (o resto, inclusive a interpolação do nome, fica igual ao que estiver na hora). Com o texto de hoje, fica:

```swift
        "Remover \(name) da casa? Essa pessoa perde acesso imediatamente e precisa de um novo convite pra voltar. Os códigos de convite da casa também deixam de funcionar."
```

No comentário `///` em cima da função, acrescentar: "A última frase avisa que a remoção revoga todos os convites vivos da casa (decisão do Joel de 29/11/2026, item 6)." Se a migração visual já tiver mudado o texto, acrescente só a frase nova ao fim do que estiver lá.

`InviteSheet.swift`:
- apagar a classe `InviteSheetViewModel` declarada no próprio arquivo, inteira, com os atributos `@MainActor @Observable` e o comentário em cima que diz que ela "vive junto de `InviteSheet`" (o `#Preview` e o resto da folha ficam);
- em `struct InviteSheet`, logo abaixo de `@State private var viewModel = InviteSheetViewModel()`:

```swift
    @State private var isReplaceConfirmationPresented = false
```

- na função que desenha o convite carregado (hoje `inviteContent(_:)`), depois do `ShareLink` do convite e dentro da mesma pilha, entra o botão com confirmação. Revogar derruba também o código que outro admin acabou de mandar, então o toque só abre o diálogo, no mesmo mecanismo que `HouseholdView` usar na hora para sair da casa e remover membro (hoje `confirmationDialog`, que o plano do design system mantém nativo). Confirmação e alcance são decisão do Joel de 29/11/2026 (item 7).

Estilo: o mesmo dos elementos vizinhos no arquivo como estiver na hora. O código abaixo é o da folha no visual atual (`FMTypography`, `.secondary`). Se a folha já estiver no Material (o `ShareLink` com `.buttonStyle(.md(...))`), o botão passa a `Button { isReplaceConfirmationPresented = true } label: { MDButtonLabel(title: FMCopy.inviteSheetReplaceCTA) }` com `.buttonStyle(.md(.text, fullWidth: true))` no lugar do `.font(FMTypography.body)` (o `.confirmationDialog` continua preso a ele), e o `.font`/`.foregroundStyle` do rodapé pela tipografia e pela cor que a linha de validade (`FMCopy.inviteSheetExpiresLabel`) usar. Textos sempre de `FMCopy`, nunca literal; diálogo, papéis `.destructive`/`.cancel` e a mensagem não mudam.

```swift
            Button(FMCopy.inviteSheetReplaceCTA) {
                isReplaceConfirmationPresented = true
            }
            .font(FMTypography.body)
            .confirmationDialog(
                FMCopy.inviteSheetReplaceCTA,
                isPresented: $isReplaceConfirmationPresented,
                titleVisibility: .visible
            ) {
                Button(FMCopy.inviteSheetReplaceCTA, role: .destructive) {
                    Task { await viewModel.replaceInvite() }
                }
                Button(FMCopy.cancelButtonLabel, role: .cancel) {}
            } message: {
                Text(FMCopy.inviteSheetReplaceFootnote)
            }

            Text(FMCopy.inviteSheetReplaceFootnote)
                .font(FMTypography.label)
                .foregroundStyle(.secondary)
```

O diálogo não tem teste automático (é só apresentação); as regras "sem revogar, não cria" e "revogou e não criou, diz que não gerou" estão no view model e nos testes acima, e o passo 2 da Verificação humana confere o cancelar. O texto novo de remover membro também não tem teste automático: os testes do cliente comparam com a constante de `FMCopy`, nunca com o literal; o passo 1 da Verificação humana confere a frase na tela.

- [ ] **Step 4: Rodar e ver passar**

Run: a Verificação do cliente (V) completa.
Expected: `** TEST SUCCEEDED **`, com 5 testes a mais que a base, `** BUILD SUCCEEDED **` e nada antes de `fim-avisos`.
Run: `grep -rn "inviteSheetReplaceFootnote" client/FridgeMagnet` → a declaração em `FMCopy` e dois usos em `InviteSheet.swift` (a mensagem do diálogo e o rodapé), nenhum texto literal no lugar.

- [ ] **Step 5: Commit**

```bash
COPY_FILE="$(grep -rl '^enum FMCopy' client/FridgeMagnet/DesignSystem)"; echo "FMCopy em: $COPY_FILE"
git add client/FridgeMagnet/Features/Household/InviteSheetViewModel.swift client/FridgeMagnet/Features/Household/InviteSheet.swift client/FridgeMagnet/Core/Networking/APIClient.swift "$COPY_FILE" client/FridgeMagnetTests/InviteSheetViewModelTests.swift
git commit -m "feat(convite): botão para gerar novo código na folha de convite

Em linguagem simples: a tela de convidar ganha um botão que troca o código depois de pedir confirmação, e todos os códigos que já tinham sido enviados param de funcionar; o aviso de remover alguém da casa passa a dizer que os convites também deixam de valer.

A6/A7 no cliente, com as decisões do Joel de 29/11/2026 (itens 6 e 7):
APIClient.revokeInvites (DELETE /households/current/invites, que revoga todos os
códigos vivos da casa); InviteSheetViewModel sai para arquivo próprio e ganha
replaceInvite (revoga e cria, com erro próprio quando a revogação passou e a criação
falhou); o botão abre um confirmationDialog antes de revogar; o rodapé usa a forma
condicional; householdRemoveConfirmMessage avisa que os convites caem. Testes fixam
'sem convite vivo, gera um novo', 'sem revogar, não cria' e 'revogou e não criou'.

<linhas de autoria indicadas pelo harness>"
```

---

### Task 5: Caso desconhecido no contrato, estrito por padrão (A18, pacote e servidor)

**Files:**
- Create: `Shared/Sources/FridgeMagnetShared/WireEnum.swift`
- Modify: `Shared/Sources/FridgeMagnetShared/RecadoDTO.swift:3-25`, `HouseholdDTO.swift:3-10`, `AuthDTO.swift:13-19`
- Modify: `backend/Sources/App/Middleware/HouseholdContextMiddleware.swift:68`; `backend/Sources/App/Controllers/HouseholdController.swift`, as duas expressões `MemberRole(rawValue: existing.role) ?? .adulto` (em `func join`) e `MemberRole(rawValue: membership.role) ?? .adulto` (em `func members`), que as Tasks 2 e 3 já tiraram das linhas 260 e 326; `backend/Sources/App/Identity/SessionService.swift:187`; `backend/Sources/App/Controllers/RecadoController.swift:1106-1107` (comentário), `:1124`, `:1137`
- Modify (compilação do cliente): `client/FridgeMagnet/DesignSystem/FMStyles.swift`, `enum FMHouseholdRole` (hoje `:61-83`) e, em `struct FMReactionBar`, o comentário `///` em cima do tipo e o `ForEach(ReactionKind.allCases, id: \.self)` (o caso novo de `FMHouseholdRole`, feito antes nesta mesma tarefa, empurra essas linhas); `client/FridgeMagnet/Features/Household/HouseholdView.swift`, `private extension MemberRole` (hoje `:310-321`)
- Test: `backend/Tests/AppTests/WireEnumContractTests.swift`; um teste novo em `RecadoControllerTests.swift`, `RoleEnforcementTests.swift` e `AuthControllerTests.swift`

**Interfaces:**
- Produces (pacote `FridgeMagnetShared`, público):
  - `extension CodingUserInfoKey { static let fridgeMagnetLenientEnums: CodingUserInfoKey }`
  - `protocol WireEnum: RawRepresentable, CaseIterable, Hashable, Sendable where RawValue == String { static var unknownCase: Self { get } }`
  - em `extension WireEnum`: `static var knownCases: [Self]`, `init?(knownRawValue: String)`, `static func decodeWire(from: any Decoder) throws -> Self`, `func encodeWire(to: any Encoder) throws`
  - `ReactionKind`, `MemberRole` e `Gender` conformam a `WireEnum` e ganham `case unknown = "_unknown"`; `MemberRole` e `Gender` passam a `CaseIterable`
  - `FMHouseholdRole.member` (cliente), com rótulo "Membro" e símbolo `person.crop.circle`
  - `MemberRole.asHouseholdRole` deixa de ser `private`, para o teste da Task 6

- [ ] **Step 1: Escrever o teste que falha**

`backend/Tests/AppTests/WireEnumContractTests.swift`:

```swift
import Foundation
import FridgeMagnetShared
import XCTest

/// A18 — contrato dos enums do fio. Estrito por padrão (é o que o servidor usa em todo
/// pedido); tolerante só com a chave de `userInfo` que o cliente liga para ler respostas.
final class WireEnumContractTests: XCTestCase {
    private func json(_ text: String) -> Data { Data(text.utf8) }

    private var lenient: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.userInfo[.fridgeMagnetLenientEnums] = true
        return decoder
    }

    func testStrictDecodingRejectsValuesOutsideTheKnownSet() {
        let strict = JSONDecoder()
        XCTAssertThrowsError(try strict.decode(SetReactionRequest.self, from: json(#"{"kind":"fire"}"#)))
        XCTAssertThrowsError(try strict.decode(UpdateMemberRoleRequest.self, from: json(#"{"role":"idoso"}"#)))
        XCTAssertThrowsError(try strict.decode(UpdateProfileRequest.self, from: json(#"{"gender":"outro"}"#)))
    }

    func testStrictDecodingRejectsTheUnknownSentinelItself() {
        let strict = JSONDecoder()
        XCTAssertThrowsError(try strict.decode(SetReactionRequest.self, from: json(#"{"kind":"_unknown"}"#)))
        XCTAssertThrowsError(try strict.decode(UpdateMemberRoleRequest.self, from: json(#"{"role":"_unknown"}"#)))
        XCTAssertThrowsError(try strict.decode(UpdateProfileRequest.self, from: json(#"{"gender":"_unknown"}"#)))
    }

    func testStrictDecodingStillAcceptsEveryKnownValue() throws {
        let strict = JSONDecoder()
        for kind in ReactionKind.knownCases {
            let decoded = try strict.decode(SetReactionRequest.self, from: json(#"{"kind":"\#(kind.rawValue)"}"#))
            XCTAssertEqual(decoded.kind, kind)
        }
        for role in MemberRole.knownCases {
            let decoded = try strict.decode(UpdateMemberRoleRequest.self, from: json(#"{"role":"\#(role.rawValue)"}"#))
            XCTAssertEqual(decoded.role, role)
        }
        for gender in Gender.knownCases {
            let decoded = try strict.decode(UpdateProfileRequest.self, from: json(#"{"gender":"\#(gender.rawValue)"}"#))
            XCTAssertEqual(decoded.gender, gender)
        }
    }

    func testLenientDecodingMapsUnknownValuesToUnknownCase() throws {
        let count = try lenient.decode(ReactionCountDTO.self, from: json(#"{"kind":"fire","count":1}"#))
        XCTAssertEqual(count.kind, .unknown)
        let household = try lenient.decode(
            HouseholdDTO.self,
            from: json(#"{"id":"11111111-1111-1111-1111-111111111111","name":"Casa","memberCount":2,"myRole":"idoso"}"#)
        )
        XCTAssertEqual(household.myRole, .unknown)
        let user = try lenient.decode(
            UserDTO.self, from: json(#"{"id":"22222222-2222-2222-2222-222222222222","gender":"outro"}"#)
        )
        XCTAssertEqual(user.gender, .unknown)
        let known = try lenient.decode(ReactionCountDTO.self, from: json(#"{"kind":"love","count":3}"#))
        XCTAssertEqual(known.kind, .love, "a leitura tolerante não muda valor conhecido")
    }

    func testUnknownCaseIsNeverEncoded() {
        XCTAssertThrowsError(try JSONEncoder().encode(SetReactionRequest(kind: .unknown)))
        XCTAssertThrowsError(try JSONEncoder().encode(UpdateMemberRoleRequest(role: .unknown)))
        XCTAssertThrowsError(try JSONEncoder().encode(UpdateProfileRequest(gender: .unknown)))
    }

    func testKnownCasesKeepDeclarationOrderAndLeaveUnknownOut() {
        XCTAssertEqual(ReactionKind.knownCases, [.love, .laugh, .wow, .sad, .like, .thanks])
        XCTAssertEqual(MemberRole.knownCases, [.admin, .adulto, .crianca])
        XCTAssertEqual(Gender.knownCases, [.feminino, .masculino, .naoInformado])
        XCTAssertNil(MemberRole(knownRawValue: "_unknown"))
        XCTAssertNil(ReactionKind(knownRawValue: "fire"))
        XCTAssertEqual(MemberRole(knownRawValue: "admin"), .admin)
    }
}
```

Os três testes HTTP abaixo protegem a borda real do servidor. Eles passam antes da mudança, porque `_unknown` ainda não é caso, e continuam passando depois:

Em `RecadoControllerTests`, depois de `testOutOfSetReactionKindIsRejectedWithoutWritingRow`:

```swift
    func testUnknownSentinelReactionKindIsRejectedWithoutWritingRow() async throws {
        try await TestSupport.withApp { app in
            let (household, members) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 1)
            let admin = members[0]
            let posted = try await Self.postRecado(app: app, bearer: admin.token, text: "recado")
            let recadoID = try XCTUnwrap(posted.dto?.id)

            let reacted = try await Self.putReaction(
                app: app, bearer: admin.token, recadoID: recadoID, rawBody: ["kind": "_unknown"]
            )
            XCTAssertEqual(reacted.status, .badRequest)
            let count = try await Self.countReactionRows(app: app, householdID: household.id, recadoID: recadoID)
            XCTAssertEqual(count, 0, "o sentinela de leitura nunca vira escrita")
        }
    }
```

Em `RoleEnforcementTests`, depois de `testUpdateMemberRoleAlwaysDecodesFromTypedRequestBody` (copiado dele, trocando o corpo por `_unknown` e conferindo que o papel não mudou):

```swift
    func testUpdateMemberRoleRejectsUnknownSentinel() async throws {
        try await TestSupport.withApp { app in
            // A18: `_unknown` é o valor bruto do caso que só nasce na leitura tolerante do
            // cliente. Num pedido ele é um valor fora do conjunto como qualquer outro: 400,
            // e o papel gravado continua o mesmo.
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let members = try await Self.getMembers(app: app, bearer: admin.token)
            let adminMemberID = try XCTUnwrap(members.dtos?.first?.id)

            var capturedStatus: HTTPStatus = .internalServerError
            try await app.testable().test(
                .PATCH, "/api/v1/households/current/members/\(adminMemberID.uuidString)/role",
                beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                    req.headers.bearerAuthorization = BearerAuthorization(token: admin.token)
                    try req.content.encode(["role": "_unknown"], as: .json)
                },
                afterResponse: { (res: XCTHTTPResponse) async throws in
                    capturedStatus = res.status
                }
            )
            XCTAssertEqual(capturedStatus, .badRequest, "o sentinela de leitura nunca decodifica num pedido")

            let after = try await Self.getMembers(app: app, bearer: admin.token)
            XCTAssertEqual(after.dtos?.first?.role, .admin, "nada gravado")
        }
    }
```

Em `AuthControllerTests`, depois de `testUpdateProfileWithValidBearerSetsGender`:

```swift
    func testUpdateProfileRejectsUnknownGenderSentinel() async throws {
        try await TestSupport.withApp { app in
            let user = try await TestSupport.createTestUser(app: app, displayName: "Ana")
            let userID = try user.requireID()
            let token = try await TestSupport.makeAccessToken(app: app, userID: userID)

            try await app.testable().test(
                .PATCH, "/api/v1/auth/profile",
                beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                    req.headers.bearerAuthorization = BearerAuthorization(token: token)
                    try req.content.encode(["gender": "_unknown"], as: .json)
                },
                afterResponse: { (res: XCTHTTPResponse) async throws in
                    XCTAssertEqual(res.status, .badRequest)
                }
            )

            let reloaded = try await User.find(userID, on: app.db)
            XCTAssertNil(reloaded?.gender, "nada gravado")
        }
    }
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd backend && swift test --filter AppTests.WireEnumContractTests 2>&1 | tail -n 15`
Expected: erro de compilação, `type 'CodingUserInfoKey' has no member 'fridgeMagnetLenientEnums'` e `type 'ReactionKind' has no member 'unknown'`.

- [ ] **Step 3: Implementar**

`Shared/Sources/FridgeMagnetShared/WireEnum.swift`:

```swift
import Foundation

extension CodingUserInfoKey {
    /// Liga a leitura tolerante dos enums do contrato (A18). Só o decodificador de RESPOSTAS
    /// do cliente define esta chave; o servidor nunca a define, então todo pedido que ele
    /// recebe continua estrito sem que nenhum tipo de pedido precise lembrar disso.
    public static let fridgeMagnetLenientEnums = CodingUserInfoKey(rawValue: "fridgeMagnet.lenientEnums")!
}

/// Enum `String` do contrato que o servidor pode ampliar depois que um app já foi publicado.
/// `unknownCase` só nasce de leitura tolerante e nunca é codificado.
public protocol WireEnum: RawRepresentable, CaseIterable, Hashable, Sendable where RawValue == String {
    static var unknownCase: Self { get }
}

extension WireEnum {
    /// Todos os casos menos o desconhecido, na ordem de declaração — o que a interface oferece
    /// e o que o servidor agrega.
    public static var knownCases: [Self] {
        allCases.filter { $0 != unknownCase }
    }

    /// Como `init?(rawValue:)`, mas nunca devolve `unknownCase`: é o que o servidor usa para
    /// ler valor gravado no banco.
    public init?(knownRawValue: String) {
        guard let value = Self(rawValue: knownRawValue), value != Self.unknownCase else {
            return nil
        }
        self = value
    }

    public static func decodeWire(from decoder: any Decoder) throws -> Self {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        if let known = Self(knownRawValue: raw) {
            return known
        }
        if decoder.userInfo[.fridgeMagnetLenientEnums] as? Bool == true {
            return unknownCase
        }
        throw DecodingError.dataCorruptedError(
            in: container,
            debugDescription: "\(Self.self): valor fora do conjunto conhecido"
        )
    }

    public func encodeWire(to encoder: any Encoder) throws {
        guard self != Self.unknownCase else {
            throw EncodingError.invalidValue(
                rawValue,
                EncodingError.Context(
                    codingPath: encoder.codingPath,
                    debugDescription: "\(Self.self).unknown só existe na leitura e nunca é enviado"
                )
            )
        }
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
```

Os três enums seguem o mesmo molde, cada um escrito por inteiro abaixo. `ReactionKind` (`RecadoDTO.swift`):

```swift
public enum ReactionKind: String, Codable, Sendable, CaseIterable, WireEnum {
    case love
    case laugh
    case wow
    case sad
    case like
    case thanks
    /// Reação que esta versão do app não conhece (A18) — só nasce de leitura tolerante de
    /// resposta; a barra nunca a desenha e ela nunca é enviada ao servidor.
    case unknown = "_unknown"

    public static var unknownCase: ReactionKind { .unknown }

    public init(from decoder: any Decoder) throws {
        self = try Self.decodeWire(from: decoder)
    }

    public func encode(to encoder: any Encoder) throws {
        try encodeWire(to: encoder)
    }

    public var glyph: String {
        switch self {
        case .love: "❤️"
        case .laugh: "😂"
        case .wow: "😮"
        case .sad: "😢"
        case .like: "👍"
        case .thanks: "🙏"
        case .unknown: "❔"
        }
    }
}
```

O comentário do topo de `ReactionKind` (`RecadoDTO.swift:3-6`) ganha a frase "Valor novo do servidor vira `.unknown` só na leitura do cliente; o servidor continua recusando qualquer valor fora do conjunto."

`MemberRole` (`HouseholdDTO.swift`), mantendo o comentário `///` que já existe em cima e acrescentando a ele a mesma frase:

```swift
public enum MemberRole: String, Codable, Sendable, CaseIterable, WireEnum {
    case admin
    case adulto
    case crianca
    /// Papel que esta versão do app não conhece (A18) — só nasce de leitura tolerante de
    /// resposta; nunca dá permissão de admin na interface e nunca é enviado ao servidor.
    case unknown = "_unknown"

    public static var unknownCase: MemberRole { .unknown }

    public init(from decoder: any Decoder) throws {
        self = try Self.decodeWire(from: decoder)
    }

    public func encode(to encoder: any Encoder) throws {
        try encodeWire(to: encoder)
    }
}
```

`Gender` (`AuthDTO.swift`), também mantendo o comentário de cima e acrescentando a mesma frase:

```swift
public enum Gender: String, Codable, Sendable, CaseIterable, WireEnum {
    case feminino
    case masculino
    case naoInformado
    /// Gênero que esta versão do app não conhece (A18) — só nasce de leitura tolerante de
    /// resposta e nunca é enviado ao servidor.
    case unknown = "_unknown"

    public static var unknownCase: Gender { .unknown }

    public init(from decoder: any Decoder) throws {
        self = try Self.decodeWire(from: decoder)
    }

    public func encode(to encoder: any Encoder) throws {
        try encodeWire(to: encoder)
    }
}
```

Nenhum `switch` sobre `MemberRole` ou `Gender` fica sem o caso novo: no backend, no pacote e no cliente o único `switch` exaustivo é `asHouseholdRole` em `HouseholdView.swift`, tratado abaixo (`case .crianca` só aparece ali; `glyph` de `ReactionKind` já está no bloco acima).

Servidor, onde se lê o banco:
- `HouseholdContextMiddleware.swift:68`: `MemberRole(rawValue: membership.role)` → `MemberRole(knownRawValue: membership.role)`;
- `HouseholdController.swift`: `MemberRole(rawValue: existing.role) ?? .adulto` (em `func join`) e `MemberRole(rawValue: membership.role) ?? .adulto` (em `func members`) → `MemberRole(knownRawValue: existing.role) ?? .adulto` e `MemberRole(knownRawValue: membership.role) ?? .adulto`;
- `SessionService.swift:187`: `user.gender.flatMap(Gender.init(rawValue:))` → `user.gender.flatMap { Gender(knownRawValue: $0) }`;
- `RecadoController.swift:1124`: `ReactionKind(rawValue: reaction.kind)` → `ReactionKind(knownRawValue: reaction.kind)`;
- `RecadoController.swift:1137`: `ReactionKind.allCases` → `ReactionKind.knownCases`;
- `RecadoController.swift:1106-1107`: no comentário, `ReactionKind.allCases` → `ReactionKind.knownCases`.

Cliente, só para compilar e não desenhar o desconhecido:
- `FMStyles.swift`, `FMHouseholdRole`: novo `case member`; `symbolName` → `"person.crop.circle"`; `label` → `"Membro"`.
- `FMStyles.swift`, dentro de `struct FMReactionBar`: `ForEach(ReactionKind.allCases, id: \.self)` → `ForEach(ReactionKind.knownCases, id: \.self)`. No comentário `///` em cima de `struct FMReactionBar`, "deriva os 6 botões do `CaseIterable` do enum compartilhado" passa a "deriva os botões de `ReactionKind.knownCases`".
- `HouseholdView.swift`: `private extension MemberRole` → `extension MemberRole`. No `switch`, entra `case .unknown: .member`, com o comentário "papel que esta versão não conhece aparece como 'Membro'; a permissão é decidida no servidor".

- [ ] **Step 4: Rodar e ver passar**

Run: `cd backend && swift test 2>&1 | tail -n 3` → `Executed N+26 tests, with 0 failures` (base N da Preparação; +6 da Task 1, +1 da Task 2, +10 da Task 3, +9 desta).
Run: a Verificação do cliente (V) → `** TEST SUCCEEDED **` com a mesma contagem da Task 4, `** BUILD SUCCEEDED **` e nada antes de `fim-avisos`.

- [ ] **Step 5: Commit**

```bash
git add Shared/Sources/FridgeMagnetShared/WireEnum.swift Shared/Sources/FridgeMagnetShared/RecadoDTO.swift Shared/Sources/FridgeMagnetShared/HouseholdDTO.swift Shared/Sources/FridgeMagnetShared/AuthDTO.swift backend/Sources/App/Middleware/HouseholdContextMiddleware.swift backend/Sources/App/Controllers/HouseholdController.swift backend/Sources/App/Identity/SessionService.swift backend/Sources/App/Controllers/RecadoController.swift backend/Tests/AppTests/WireEnumContractTests.swift backend/Tests/AppTests/RecadoControllerTests.swift backend/Tests/AppTests/RoleEnforcementTests.swift backend/Tests/AppTests/AuthControllerTests.swift client/FridgeMagnet/DesignSystem/FMStyles.swift client/FridgeMagnet/Features/Household/HouseholdView.swift
git commit -m "fix(contrato): valor desconhecido ganha caso próprio e o servidor continua recusando

Em linguagem simples: o app e o servidor passam a ter um jeito combinado de tratar uma opção nova que uma versão antiga do app ainda não conhece, sem que o servidor aceite nada fora da lista.

A18: protocolo WireEnum no pacote compartilhado; ReactionKind, MemberRole e Gender
ganham case unknown = \"_unknown\". Leitura estrita por padrão, tolerante só com
userInfo[.fridgeMagnetLenientEnums]; .unknown nunca é codificado. O servidor lê o banco
por init?(knownRawValue:) e agrega por knownCases.

<linhas de autoria indicadas pelo harness>"
```

---

### Task 6: O cliente lê resposta com valor novo sem quebrar (A18, cliente)

**Files:**
- Modify: `client/FridgeMagnet/Core/Networking/APIClient.swift`, `private static let decoder: JSONDecoder = {` e o comentário `///` em cima dele (a Task 4 acrescentou `revokeInvites()` antes, então os números de hoje, `:569-586`, já não valem)
- Modify: `client/FridgeMagnet/DesignSystem/FMStyles.swift`, `struct FMReactionBar` (a Task 5 acrescentou um caso em `FMHouseholdRole` antes dele)
- Test: `client/FridgeMagnetTests/TolerantDecodingTests.swift`

**Interfaces:**
- Consumes: `CodingUserInfoKey.fridgeMagnetLenientEnums`, `ReactionKind.knownCases`, `.unknown` (Task 5), `MemberRole.asHouseholdRole`, `FMHouseholdRole.member` (Task 5).
- Produces: `FMReactionBar.visibleSummaryEntries(_ reactions: [ReactionCountDTO]) -> [ReactionCountDTO]`, um `static func` que devolve só os de contagem maior que zero e tipo conhecido, na ordem recebida.

- [ ] **Step 1: Escrever o teste que falha**

```swift
import XCTest
import FridgeMagnetShared
@testable import FridgeMagnet

/// Transporte que devolve sempre o mesmo JSON literal — o servidor "do futuro", com valores
/// que esta versão do app não conhece.
private struct CannedJSONTransport: APIClientTransport {
    let status: Int
    let json: String

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        (Data(json.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

/// A18 — um app antigo continua funcionando quando o servidor ganha um valor novo de reação,
/// papel ou gênero: a resposta decodifica, o valor vira `.unknown`, a interface não o desenha
/// e ele nunca volta ao servidor.
@MainActor
final class TolerantDecodingTests: XCTestCase {
    private func client(status: Int = 200, json: String) -> APIClient {
        APIClient(transport: CannedJSONTransport(status: status, json: json), baseURL: URL(string: "http://test.local")!)
    }

    func testFeedWithReactionUnknownToThisVersionStillDecodes() async throws {
        let json = """
        {"items":[{"id":"11111111-1111-1111-1111-111111111111","authorID":"22222222-2222-2222-2222-222222222222",\
        "authorDisplayName":"Ana","isMine":false,"text":"oi","sequence":1,\
        "createdAt":"2026-11-29T12:00:00Z","updatedAt":"2026-11-29T12:00:00Z","photos":[],"mentions":[],\
        "reactions":[{"kind":"love","count":2},{"kind":"fire","count":1}],"myReaction":"fire",\
        "commentCount":0,"latestComments":[],"canPin":false,"canArchive":false,"canUnarchive":false}],\
        "nextCursor":null,"pinned":[]}
        """
        let page = try await client(json: json).feed(cursor: nil)
        let recado = try XCTUnwrap(page.items.first)
        XCTAssertEqual(recado.reactions.map(\.kind), [.love, .unknown])
        XCTAssertEqual(recado.myReaction, .unknown)
    }

    func testHouseholdWithRoleUnknownToThisVersionStillDecodesAndIsNotAdmin() async throws {
        let json = #"{"id":"11111111-1111-1111-1111-111111111111","name":"Casa","memberCount":2,"myRole":"idoso"}"#
        let household = try await client(json: json).currentHousehold()
        XCTAssertEqual(household?.myRole, .unknown)
        XCTAssertNotEqual(household?.myRole, .admin)
    }

    func testMembersWithRoleUnknownToThisVersionShowAsMember() async throws {
        let json = """
        [{"id":"11111111-1111-1111-1111-111111111111","userID":"22222222-2222-2222-2222-222222222222",\
        "displayName":"Vó","role":"idoso","joinedAt":"2026-11-29T12:00:00Z","isSelf":false}]
        """
        let members = try await client(json: json).members()
        XCTAssertEqual(members.first?.role, .unknown)
        XCTAssertEqual(members.first?.role.asHouseholdRole, .member)
    }

    func testSessionWithGenderUnknownToThisVersionStillDecodes() async throws {
        defer { KeychainTokenStore.delete() }
        let json = #"{"accessToken":"a","refreshToken":"r","expiresIn":900,"user":{"id":"11111111-1111-1111-1111-111111111111","gender":"outro"}}"#
        let session = try await client(json: json).createSession(
            provider: .apple, identityToken: "token-de-teste", displayName: nil, gender: nil
        )
        XCTAssertEqual(session.user.gender, .unknown)
    }

    func testUnknownErrorCodeFallsBackToHTTPStatus() async {
        let api = client(status: 409, json: #"{"code":"rateLimited","message":"x"}"#)
        do {
            _ = try await api.joinHousehold(code: "ABC234")
            XCTFail("esperava erro")
        } catch {
            XCTAssertEqual(error as? APIClientError, .http(status: 409))
        }
    }

    func testUnknownValuesAreNeverSentBack() {
        XCTAssertThrowsError(try ServerWire.encoder.encode(SetReactionRequest(kind: .unknown)))
    }

    func testReactionBarOffersAndCountsOnlyKnownKinds() {
        XCTAssertEqual(ReactionKind.knownCases, [.love, .laugh, .wow, .sad, .like, .thanks])
        let visible = FMReactionBar.visibleSummaryEntries([
            ReactionCountDTO(kind: .love, count: 2),
            ReactionCountDTO(kind: .unknown, count: 1),
            ReactionCountDTO(kind: .unknown, count: 4),
            ReactionCountDTO(kind: .wow, count: 0),
        ])
        XCTAssertEqual(visible, [ReactionCountDTO(kind: .love, count: 2)])
    }
}
```

(Duas entradas `.unknown` no último teste reproduzem o servidor com duas reações novas. Sem o filtro, elas repetiriam o `id: \.kind` do `ForEach`.)

- [ ] **Step 2: Rodar e ver falhar**

Run: a Verificação do cliente (V) com `-only-testing:FridgeMagnetTests/TolerantDecodingTests` no `xcodebuild ... test`.
Expected:
- erro de compilação `type 'FMReactionBar' has no member 'visibleSummaryEntries'`;
- com só esse teste comentado, os quatro de decodificação falham com `APIClientError.decoding`.

- [ ] **Step 3: Implementar**

Em `APIClient`, dentro do bloco `private static let decoder: JSONDecoder = {`, logo depois de `decoder.dateDecodingStrategy = .iso8601`, acrescentar `decoder.userInfo[.fridgeMagnetLenientEnums] = true` e completar o comentário com: "A chave liga a leitura tolerante dos enums do contrato (A18): valor novo do servidor vira `.unknown` em vez de derrubar a resposta inteira. Só este decodificador de respostas a liga. O `encoder` não tem equivalente: `.unknown` nunca é enviado."

Em `struct FMReactionBar`, logo depois das três propriedades `let` (`reactions`, `myReaction`, `onTap`):

```swift
    /// Entradas da linha de resumo: contagem maior que zero e tipo que esta versão conhece
    /// (A18). Reação nova do servidor não aparece nem soma, e nunca repete o `id` do `ForEach`.
    static func visibleSummaryEntries(_ reactions: [ReactionCountDTO]) -> [ReactionCountDTO] {
        reactions.filter { $0.count > 0 && $0.kind != .unknown }
    }
```

- `private var totalCount: Int`: `reactions.reduce(0) { $0 + $1.count }` → `Self.visibleSummaryEntries(reactions).reduce(0) { $0 + $1.count }`;
- em `private var summaryRow`: `ForEach(reactions.filter { $0.count > 0 }, id: \.kind)` → `ForEach(Self.visibleSummaryEntries(reactions), id: \.kind)`.

- [ ] **Step 4: Rodar e ver passar**

Run: a Verificação do cliente (V) completa.
Expected: `** TEST SUCCEEDED **` com 7 testes a mais que na Task 5, `** BUILD SUCCEEDED **` e nada antes de `fim-avisos`.

- [ ] **Step 5: Commit**

```bash
git add client/FridgeMagnet/Core/Networking/APIClient.swift client/FridgeMagnet/DesignSystem/FMStyles.swift client/FridgeMagnetTests/TolerantDecodingTests.swift
git commit -m "fix(cliente): app desatualizado abre o mural mesmo com opção nova do servidor

Em linguagem simples: quando o servidor ganhar uma reação ou um tipo de membro novo, quem estiver com o app desatualizado continua usando o mural e a casa normalmente, só sem ver a novidade.

A18: o decodificador de respostas do APIClient liga a leitura tolerante; a barra de
reações esconde contagem desconhecida; testes com JSON literal de feed, casa, membros,
sessão e código de erro desconhecidos.

<linhas de autoria indicadas pelo harness>"
```

---

### Task 7: Verificação completa

- [ ] **Step 1:** `cd backend && swift test 2>&1 | tail -n 3` → `Executed <base + 26> tests, with 0 failures` (+6 da Task 1, +1 da Task 2, +10 da Task 3 com os dois testes de corrida e o de código de outro admin, +9 da Task 5).
- [ ] **Step 2:** a Verificação do cliente (V) → `** TEST SUCCEEDED **` com `<base + 12>` testes (+5 da Task 4, +7 da Task 6), `** BUILD SUCCEEDED **` no iOS e nada antes de `fim-avisos`.
- [ ] **Step 3:** conferir que nenhum resto do desenho antigo ficou para trás:
  `grep -rn "assertRuntimeDatabaseRole\|ReactionKind.allCases\|MemberRole(rawValue:\|Gender.init(rawValue:\|ReactionKind(rawValue:" backend/Sources client/FridgeMagnet Shared/Sources; echo "fim: $?"` → nenhuma linha antes de `fim: 1`.
- [ ] **Step 4:** conferir que nenhum código de convite vai para log: `grep -n "logger" backend/Sources/App/Controllers/HouseholdController.swift` mostra só as duas linhas que já existiam (colisão e falha de geração), sem o código.
- [ ] **Step 5:** conferir que todo commit do ramo tem as linhas de autoria e nenhum ficou com o marcador: `git log main..HEAD --format=%B | grep -c "linhas de autoria indicadas pelo harness"` → `0`; e `git log main..HEAD --format='%h %(trailers:key=Co-Authored-By,valueonly)'` mostra uma linha de autoria em cada um dos seis commits.
- [ ] **Step 6:** `superpowers:verification-before-completion` e depois `superpowers:finishing-a-development-branch`. O Joel escolhe entre merge, PR, manter ou descartar.

---

## Verificação humana (Joel — não marcar como feita por quem executa)

Precisa de backend local rodando com este ramo, do app de Debug instalado em dois aparelhos (ou iPhone e Mac) e de duas contas diferentes (segundo Apple ID, Google ou Microsoft).

1. **Removido não volta pelo mesmo código (A6).**
   1. Na conta A (admin), abra Casa → Convidar e anote o código.
   2. Na conta B, entre na casa com esse código.
   3. Na conta A, remova B por gesto na lista de membros.
   - Esperado: o diálogo de confirmação termina com "Os códigos de convite da casa também deixam de funcionar.".
   4. Na conta B, feche e reabra o app (a volta automática ao gate é o M12, fora deste plano) e tente "Entrar com código" com o mesmo código, e também tocando no link de convite.
   - Esperado: a mensagem "Esse código não é válido ou expirou…"; B continua fora da casa.
   5. Na conta A, abra Convidar de novo.
   - Esperado: um código **diferente** do anterior.
2. **Gerar novo código (A6).**
   1. Na conta A, em Convidar, anote o código e toque em "Gerar novo código".
   - Esperado: abre um diálogo de confirmação com o texto "Ao gerar um novo código, todos os códigos de convite da casa deixam de funcionar, inclusive os que já foram enviados." (o mesmo texto aparece embaixo do botão, na folha, desde que ela abre).
   2. Toque em "Cancelar".
   - Esperado: o mesmo código continua na folha.
   3. Toque de novo em "Gerar novo código" e confirme no diálogo.
   - Esperado: um código novo aparece.
   4. Na conta B (fora da casa), tente o código antigo e depois o novo.
   - Esperado: o antigo recusado com a mensagem acima; o novo entra.
   5. (Opcional, só com uma terceira conta C.) Com B já dentro da casa, na conta A promova B a admin na lista de membros. Na conta B, abra Convidar (se o botão não aparecer, feche e reabra o app). A folha vai mostrar o código que A gerou no passo 3, porque ela mostra o convite vivo mais recente da casa, de qualquer admin. Ainda na conta B, toque em "Gerar novo código" e confirme.
   - Esperado: aparece um código diferente do de A, agora criado por B. Anote esse código.
   6. Na conta A, se a folha Convidar estiver aberta, feche e reabra.
   - Esperado: a folha mostra o código de B. Uma folha que ficou aberta durante a troca feita por B continua mostrando o código antigo, já morto; é consequência das decisões do Joel de 29/11/2026 (itens 6 e 7), e fechar e reabrir a folha recarrega.
   7. Na conta A, toque em "Gerar novo código" e confirme. Na conta C, tente o código de B.
   - Esperado: recusado com a mensagem acima, porque a troca derruba todos os códigos da casa, inclusive os de outro admin (decisão do Joel de 29/11/2026, item 7). O teste `testRevokingInvitesAlsoDropsCodesCreatedByAnotherAdmin` já cobre a regra; estes passos só conferem de ponta a ponta.
3. **Convite vencido some da folha (A7).** Não dá para esperar 7 dias. Os testes da Task 2 cobrem a regra, e o passo 1.5 acima já mostra a folha gerando código quando não há convite vivo. Nada extra a fazer, salvo se o Joel quiser conferir no banco de desenvolvimento.
4. **Trava de boot no servidor de verdade (A17), antes do primeiro deploy.**
   - Antes de começar: fora do ambiente de testes, o `configure` lê a chave de assinatura das sessões, as variáveis de APNs e as de armazenamento de fotos **antes** de chegar à trava, e para num erro próprio se faltar alguma (`JWT_PRIVATE_KEY_PEM não definida…`, `APNS_PRIVATE_KEY_P8 não é uma chave P-256 válida` ou um `Backend recusando subir:` seguido do problema de configuração de APNs ou de armazenamento; repare que essas também começam com "Backend recusando subir", então o que identifica a trava é o trecho "o papel de banco de runtime"). Então defina **todas** as variáveis de produção, inclusive `DATABASE_OWNER_URL`, exatamente como no deploy real; só `DATABASE_URL` muda entre os dois passos abaixo.
   1. No provedor escolhido, suba o backend com `DATABASE_URL` apontando para o usuário administrativo que o provedor entrega.
   - Esperado: o processo encerra no boot e o log traz exatamente uma mensagem que começa com `Backend recusando subir: o papel de banco de runtime`, seguida do nome do papel e de um ou mais motivos da lista ("é superusuário", "tem BYPASSRLS", "pode criar e conceder papéis", "pode agir como dono das tabelas", "pode assumir um papel superusuário ou com BYPASSRLS"), terminando em "a Row-Level Security deixaria de isolar as casas". **Qualquer outra mensagem de falha não conta como verificação**: é uma variável faltando antes da trava; corrija e repita.
   2. Depois suba com o papel de runtime criado como `NOSUPERUSER NOBYPASSRLS NOCREATEROLE`, sem ser membro do dono nem de nenhum papel privilegiado.
   - Esperado: sobe e responde `GET /health` com 200.
   3. Anote a versão do Postgres do provedor no relato. Com `CREATEROLE` recusado em toda versão, ela não muda o resultado, mas fica registrada para o plano de deploy.
5. **App antigo com valor novo (A18).** Exige um servidor mais novo que o app, o que só acontece depois do primeiro valor novo de verdade. Os testes da Task 6 cobrem o caso. Fica para o Joel repetir quando a primeira reação ou o primeiro papel novo for criado: abrir o mural num aparelho com o build anterior e ver o feed carregar.

## Perguntas abertas

Decididas pelo Joel em 29/11/2026 e já aplicadas (saíram desta lista): remover um membro revoga todos os convites vivos da casa (item 6; a alternativa de bloquear só o removido foi descartada) e "Gerar novo código" pede confirmação e revoga todos os códigos vivos da casa (item 7; as alternativas de filtrar por quem criou o código e de agir sem confirmação foram descartadas).

1. **Quem sai da casa por conta própria pode voltar com o mesmo código enquanto ele valer?** Continua sem resposta do Joel. Padrão adotado por este plano (decisão do planejador): sim, sair não revoga nada (`leaveHousehold` fica intocado, e `MembershipTests.testLeavingFreesSlotForNewJoinAtCapacity` continua fixando isso). Se a resposta for "não", a mudança é chamar `revokeLiveInvites(householdID:on:)` em `leaveHousehold`, que fica no mesmo `HouseholdController` (a única forma de cumprir a pré-condição do lock, porque `lockHouseholdRow` é `private`), depois do `delete` e sob o lock que ele já pega, e reescrever aquele teste. O lugar natural é o `2026-11-29-correcoes-casa-e-avisos.md` (a escrever; o arquivo ainda não existe), que vai mexer em `leaveHousehold` para o A8. Até ele existir, a pergunta fica registrada aqui.
2. **A8 e A5 ficam com o `2026-11-29-correcoes-casa-e-avisos.md`** (a escrever), executado **depois** deste. As decisões já existem (Joel, 29/11/2026): uma casa por pessoa (item 1) e o último membro sai e a casa é apagada, com confirmação (item 2). Com a casa apagada, os convites dela somem junto (`onDelete: .cascade` em `household_invites.household_id`), então nenhum código fica vivo apontando para uma casa vazia. Este plano entrega `revokeLiveInvites` interno, com a pré-condição do lock no comentário, para aquele plano reaproveitar de dentro de `HouseholdController` se precisar revogar antes de apagar ou num caminho que não apague. Se ele precisar revogar de fora do controller, terá de abrir `lockHouseholdRow` junto e justificar; este plano não o abre (decisão do planejador, Desenho A6, "Reúso pelo plano da casa"). Quem escrever aquele plano também precisa saber que `createInvite` passa a pegar o lock da casa: um caminho novo que grave em `household_invites` segue a mesma ordem. A regra de uma casa por pessoa não muda nada aqui: nenhum teste da Task 3 põe quem já está numa casa para entrar em outra.
3. **Antecedência nova de lembrete.** O relatório bruto do revisor (M5) põe no mesmo achado o agendador de lembretes, que ignora antecedência fora de `ReminderOffset` (`client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift:252-264`). O A18 consolidado não cita isso, e o fio já é `Int`, então nada quebra na decodificação. Fica fora deste plano: o aparelho antigo deixa de lembrar sem aviso quando surgir uma antecedência nova. O Joel decide se entra aqui ou num plano próprio.
4. **Conflito previsto com o Plano B do design system** (`docs/superpowers/plans/2026-11-29-material-design-system-aplicacao.md`, Task 7). Ele reescreve o visual de `InviteSheet.swift`, `HouseholdView.swift` e dos componentes de `FMStyles.swift`. Quem fizer o merge por último leva o botão "Gerar novo código", o `FMHouseholdRole.member` e o filtro da barra de reações para os componentes `MD`.

## Cobertura dos achados

| Achado | Onde |
|---|---|
| A6 — remover revoga todos os convites vivos da casa (decisão do Joel de 29/11/2026, item 6) | Task 3 (`removeMember`), testes `testRemovedMemberCannotRejoinWithTheSameCode`, `testRemovingMemberRevokesEveryLiveInviteOfTheHousehold` (inclui código de outro admin), `testFailedRemovalKeepsInvitesAlive` |
| A6 — rota de revogar para o admin, com confirmação e alcance de casa inteira (decisão do Joel de 29/11/2026, item 7) | Task 3 (`DELETE .../invites`, `testRevokingInvitesAlsoDropsCodesCreatedByAnotherAdmin`), Task 4 (botão com `confirmationDialog` e `APIClient.revokeInvites`), Verificação humana 2 |
| A6 — helper de revogação reutilizável pelo plano da casa (A5/A8) | Task 3 (`static func revokeLiveInvites`, interno) |
| A6 — revogação ordenada com um `join` concorrente | Task 3 (segunda leitura do convite em `join` depois do lock; lock em `revokeInvites`), teste `testRemovedMemberRacingToRejoinNeverEndsUpInTheHousehold` |
| A6 — admin removido não sai com código vivo criado no meio da remoção | Task 3 (lock e releitura do papel em `createInvite`), teste `testRemovedAdminRacingToCreateInviteNeverGetsALiveCode` |
| A6 — avisos na tela coerentes com o alcance das revogações | Task 4 (rodapé condicional, dois erros em `replaceInvite`, frase nova em `householdRemoveConfirmMessage`), Verificação humana 1 e 2 |
| A7 — listar só convite com validade futura | Task 2 |
| A7 — sem nenhum vivo, gerar um novo | Task 4 (`testWithoutLiveInviteGeneratesANewOne`) |
| A7 — corrigir o teste "vivo / da casa atual" | Task 2 |
| A17 — `pg_roles` do `current_user`, recusar `rolsuper`/`rolbypassrls` e o nome do dono | Task 1 |
| A17 — recusar também `rolcreaterole`, membro do dono e membro de papel privilegiado | Task 1 (`testEachDangerousPrivilegeIsAViolationOnItsOwn`, `testManagedAdministrativeRolesWithAnyNameAreRefused`) |
| A18 — caso desconhecido nas respostas | Task 5 (pacote), Task 6 (cliente) |
| A18 — pedidos continuam estritos no servidor | Task 5 (`WireEnumContractTests` e os três testes HTTP) |

## Crítica independente de 29/11/2026 (veredito: pronto com correções)

Os nove itens foram conferidos no código da `main` e todos procedem. Onde cada um entrou:

| Item | Onde no plano |
|---|---|
| [important] revogação sem ordem com um `join` em andamento | Desenho A6 ("Ordem com um `join` ao mesmo tempo"); Task 3 Step 3 (segunda leitura em `join`, lock em `revokeInvites`, comentário em `removeMember`); teste de corrida na Task 3; contagens das Tasks 3, 5 e 7; Review Focus 1 e 2 |
| `CREATEROLE` até o Postgres 15 | Desenho A17; Task 1 (campo `canCreateRoles`, caso `.createRole`, consulta e matriz); Review Focus 5; Verificação humana 4 |
| números de linha que as tarefas anteriores deslocam | Tasks 2 a 6 passam a apontar o texto a procurar; a mesma troca foi feita onde a crítica não apontou mas o problema é igual (`removeMember` na Task 3, `APIClient` nas Tasks 4 e 6, `configure.swift` na Task 1, `InviteTests` na Task 2) |
| commits sem as linhas de autoria | Global Constraints; marcador no fim de cada `git commit`; Task 7 Step 5 confere |
| `setenv` do dono vazando para outros testes | Task 1, `testConfigureRefusesToBootWhenRuntimeConnectionIsTheSchemaOwner` com `defer` |
| falha de boot que não é a da trava | Verificação humana 4 |
| revogar tudo num toque sem confirmação | Task 4 (`confirmationDialog`); Desenho A6 (confirmação e alcance passaram a decisão do Joel de 29/11/2026, item 7); Verificação humana 2 |
| teste de papel e enums só descritos | Task 5 Steps 1 e 3, escritos por inteiro |
| mensagem de erro de compilação da Task 4 | Task 4 Step 2 |

## Segunda conferência independente de 29/11/2026 (veredito: pronto com correções)

Os nove itens foram conferidos na `main` e todos procedem. Onde cada um entrou:

| Item | Onde no plano |
|---|---|
| [important] `createInvite` grava em `household_invites` sem o lock da casa (quarto caminho) | Review Focus 1; Desenho A6 ("Correção", "Ordem com um `join` ao mesmo tempo", descartadas novas); Task 3 (Files, Interfaces, Step 1 com `testRemovedAdminRacingToCreateInviteNeverGetsALiveCode`, Step 2, Step 3 com o lock e a releitura do papel, Step 4 com o `grep` do lock, commit); contagens das Tasks 3, 5 e 7; Cobertura; Perguntas abertas 2 |
| [important] Verificação humana 2.5 conferia o código de A, não o de B | Verificação humana 2, passos 5 a 7 reescritos: B gera o próprio código, A reabre a folha e troca, C tenta o código de B |
| erro de `replaceInvite` depois de revogar | Desenho A6 (decisões do planejador); Task 4 (`replaceInvite` com dois `do`, transporte falso com `createStatus`, teste `testReplaceInviteFailingAfterRevokeSaysTheInviteWasNotGenerated`, contagem 5, commit); Task 7 Step 2 |
| rodapé lido como fato atual | Desenho A6 (decisões do planejador); Task 4 (`inviteSheetReplaceFootnote` na forma condicional, uma constante só para diálogo e rodapé, `grep` no Step 4); Verificação humana 2.1 |
| remoção não avisa que os convites caem | Desenho A6 (decisão do planejador substituída); Task 4 (frase nova em `householdRemoveConfirmMessage`, sem teste de literal); Verificação humana 1.3 |
| pré-condição do helper só cumprível dentro do controller; plano da casa inexistente | Global Constraints; Desenho A6 ("Reúso pelo plano da casa", com a decisão de não abrir `lockHouseholdRow`); Task 3 (Interfaces e comentário de `revokeLiveInvites`); Perguntas abertas 1 e 2 (plano "a escrever") |
| folha de outro admin mostra código morto | Desenho A6 ("Folha de outro admin aberta durante uma revogação"); Verificação humana 2.6 |
| "Fora de escopo" não citava a troca da Task 5 em `join` | Global Constraints |
| expectativa imprecisa de `testRemovingMemberRevokesEveryLiveInviteOfTheHousehold` | Task 3 Step 2 |

## Crítica não acatada

### Primeira conferência

Nenhuma. Os itens foram conferidos nestes pontos:
- `backend/Sources/App/Controllers/HouseholdController.swift:218` (primeira leitura do convite), `:248-263` (checagem de membro antes do lock), `:268` (lock), `:455` e `:472` (lock e `delete` em `removeMember`); não há troca de nível de isolamento em `backend/Sources`; `backend/Sources/App/Migrations/CreateHouseholdInvites.swift:53` (`resolve_invite` é `STABLE`);
- `scripts/dev-db.sh:61` (`fridgemagnet_app` criado sem `CREATEROLE`, então o teste contra o banco local continua sem violação);
- `backend/Sources/App/Controllers/HouseholdController.swift:260` e `:326`, `client/FridgeMagnet/DesignSystem/FMStyles.swift:243`, `client/FridgeMagnet/Core/Networking/APIClient.swift:582`, todos depois de trechos que as tarefas anteriores alteram;
- `backend/Tests/AppTests/TestSupport.swift:77-90` (`makeApp` redefine as variáveis, mas só para quem passa por ele);
- `backend/Sources/App/configure.swift:119-208` (chave das sessões, APNs e armazenamento lidos antes da trava, em `:210-216`);
- `client/FridgeMagnet/Features/Household/InviteSheet.swift:84` (`private final class` no nível do arquivo);
- `backend/Tests/AppTests/RoleEnforcementTests.swift:337-360`, `Shared/Sources/FridgeMagnetShared/HouseholdDTO.swift:6-10`, `Shared/Sources/FridgeMagnetShared/AuthDTO.swift:15-19`.

### Segunda conferência

Nenhum item recusado. Três partes opcionais ou alternativas que o plano não adotou, com o motivo:
- **Abrir `lockHouseholdRow`** (alternativa dos itens 1 e 6): não é preciso. `createInvite` (`backend/Sources/App/Controllers/HouseholdController.swift:140-170`) está no mesmo tipo que `private static func lockHouseholdRow` (`:550`), e o consumidor previsto de `revokeLiveInvites` é `leaveHousehold` (`:483`), também nele. Abrir o lock tiraria do controller o ponto único de ordem das escritas de membro e de convite.
- **Recarregar a lista quando a folha volta a aparecer** (item 7, opcional): não adotado. A folha cria o view model a cada apresentação (`client/FridgeMagnet/Features/Household/InviteSheet.swift:13`, `@State private var viewModel`) e carrega no `.task` (`:36`), então fechar e reabrir já recarrega; recarregar sozinho não fecha a corrida, porque o outro admin pode trocar o código um segundo depois. A consequência ficou registrada no Desenho A6 e na Verificação humana 2.6.
- **Resposta do `DELETE` perdida depois do commit** (item 3, segunda frase): o cliente não tem como distinguir esse caso de um `DELETE` que não chegou, então ele continua mostrando "Não foi possível trocar o código.". O "Tentar de novo" (`InviteSheet.swift:70`, dentro de `errorContent`) chama `loadOrCreateInvite`, que lista do servidor (`:107`) e gera um código novo quando os antigos já caíram, então o próximo toque mostra a verdade. Registrado nas decisões do planejador do Desenho A6.

Pontos conferidos nesta rodada:
- `backend/Sources/App/Controllers/HouseholdController.swift:140-170` (`createInvite` sem `lockHouseholdRow`), `:48-52` (`RequireRoleMiddleware` antes do handler), `:180-184` (`listInvites` filtra só pela casa, sem criador), `:374`, `:455` e `:507` (as três chamadas de `lockHouseholdRow(householdID: context.householdID` que já existem);
- `backend/Sources/App/Middleware/HouseholdContextMiddleware.swift:58` (filiação e papel lidos uma vez, no começo da transação);
- `backend/Sources/App/Migrations/CreateHouseholdInvites.swift:41-44` (a policy de `household_invites` só compara `household_id`, sem filiação);
- `client/FridgeMagnet/Features/Household/InviteSheet.swift:103-116` (a folha mostra o primeiro da lista e só cria com a lista vazia), `client/FridgeMagnet/Core/Networking/APIClient.swift:156-164` (`createInvite` lança em status diferente de 201);
- `client/FridgeMagnet/DesignSystem/FMTheme.swift:234-236` (texto atual de `householdRemoveConfirmMessage`), `client/FridgeMagnetTests/HouseholdViewModelTests.swift:168` (testes comparam com a constante, não com o literal);
- `backend/Tests/AppTests/InviteTests.swift` (9 testes hoje, helpers `postInvite`, `postJoin`, `getInvites` e `memberCount` com as assinaturas usadas);
- `.backup/review-fixes-2026-11-29/` sem `2026-11-29-correcoes-casa-e-avisos.md`.
