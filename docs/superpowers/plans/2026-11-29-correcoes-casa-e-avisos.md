# Casa única, saída do último membro e avisos sem conteúdo (A5, A8, A15) Implementation Plan

> **Nota do orquestrador (29/11/2026) — vale sobre o que o plano disser em contrário.**
> Este é o plano 3 de 6 das correções do code review de 06/11/2026, na ordem: push-e-sessao,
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

**Goal:** Cada pessoa pertence a no máximo uma casa, garantido pelo servidor e pelo banco (A5); quem está sozinho na casa consegue sair, e essa saída apaga a casa com tudo o que há nela, fotos inclusive, depois de uma confirmação explícita (A8); e nenhum aviso, seja push de menção ou lembrete local, leva trecho do recado para a tela bloqueada (A15).

**Architecture:** Uma migração nova cria o índice único em `household_members.user_id` e se recusa a rodar, sem apagar nada, se já existir alguém em duas casas. Todo caminho que resolve "a casa desta pessoa" passa por um helper só, `HouseholdContextMiddleware.membership(of:on:)`, que falha fechado se achar duas linhas. `join` e `create` recusam quem já tem casa com o mesmo 409 `alreadyMember`, inclusive na corrida em que o índice é quem barra. `leaveHousehold` relê os membros já com a trava da casa (`FOR UPDATE`). Se a pessoa for a única, a casa só é apagada quando o corpo traz `confirmsDeletionOfHouseholdID` igual à casa dela, conferido sob a trava. Nesse caso as fotos saem primeiro do armazenamento, em lotes, e qualquer falha devolve 503 com as linhas do banco intactas (a nova tentativa termina o serviço). Depois a linha de `households` é apagada e as chaves estrangeiras em cascata levam o resto. Os textos de aviso deixam de receber o texto do recado: o backend nem passa mais o texto ao montador do push, e o cliente monta o título do lembrete só com o nome do autor e reescreve, no lançamento, os lembretes antigos que ainda estão pendentes.

**Tech Stack:** Swift 6 (modo de linguagem 6), Vapor 4 + Fluent + FluentSQL sobre Postgres 17 com RLS (PL/pgSQL na migração), SotoS3 (armazenamento S3 compatível), pacote SwiftPM `FridgeMagnetShared`, SwiftUI multiplataforma (iOS 18, macOS 26), UserNotifications, XCTest/XCTVapor, XcodeGen.

**Spec:** `docs/superpowers/specs/code-review-2026-11-06.md` (achados A5, A8 e A15; relacionados M1, M11, M14, B7, B9, B33, M40) e os relatórios brutos `.backup/code-review-2026-11-06/M2-casa.md`, `M3-push.md`, `M4a-mural-backend.md` e `M4b-mural-cliente.md`. Restrições R1 a R7 e itens F1-02, F2-01 e F2-04 em `docs/superpowers/specs/prompts-reescritos.md`. Decisões de produto: `docs/superpowers/specs/decisoes-code-review-2026-11-29.md` (decisões 1, 2 e 3 valem para este plano). A seção "Desenho" abaixo é a autoridade sobre as escolhas.

**Pressupõe aplicados, nesta ordem, antes deste plano:** `docs/superpowers/plans/2026-11-29-correcoes-push-e-sessao.md` (inteiro) e `docs/superpowers/plans/2026-11-29-correcoes-convites-boot-enums.md` (inteiro). A "Preparação do worktree" confere isso antes da Task 1. O plano reaproveita o que os dois deixam e não duplica nada:
- do plano de push: o apagamento dos aparelhos em `leaveHousehold` (Task 3 dele); `SessionStore.notificationClearer` e `AccountNotificationClearing.clearAccountNotifications()` (Task 5); `RecadoReminderScheduler.isReminderIdentifier(_:)` (Task 5); e a resolução de casa em `DeviceController.register` (Task 2), que passa a usar o helper deste plano;
- do plano de convites: a segunda leitura do convite em `join` depois da trava e `lockHouseholdRow` em `createInvite` (Task 3 dele); e `MemberRole(knownRawValue:)` no middleware e no `join` (Task 5).

`revokeLiveInvites` (do plano de convites) **não** é chamado aqui. A casa apagada leva os convites junto pela cascata, e a saída comum continua sem revogar (pergunta aberta 1).

---

## Desenho

### Causa raiz confirmada no código (main `d6504f5`; os números de linha são de hoje e mudam depois dos dois planos anteriores, então o executor acha cada trecho pelo símbolo)

**A5.**
- `backend/Sources/App/Controllers/HouseholdController.swift:75-84`: `create` procura qualquer vínculo da pessoa (`filter(\.$user.$id == userID).first()`) e devolve 409 `alreadyMember`.
- `:246-263`: `join` só pergunta se a pessoa já é membro **da casa do convite**. Quem está na casa A e manda um código válido da casa B passa por esse `if`, pega a trava de B (`:268`) e ganha uma segunda linha (`:285-290`).
- No banco só existe `unique(household_id, user_id)` (`backend/Sources/App/Migrations/CreateHouseholdSchema.swift:30`), que não impede duas casas. O comentário de `HouseholdMember` (`backend/Sources/App/Models/Household.swift:29-32`) promete "uma única casa no total", e nada no código garante isso.
- Depois disso a casa de cada requisição vira sorteio. `HouseholdContextMiddleware.respond` (`backend/Sources/App/Middleware/HouseholdContextMiddleware.swift:58-60`) e `resolveHouseholdSummary` (`:116-118`) fazem `.first()` sem `ORDER BY`, e o Postgres não garante ordem. Recados vão para a casa errada, o papel muda entre requisições e o feed alterna.
- Depois do plano de push, `DeviceController.register` também resolve a casa com o mesmo `.first()` (o Review Focus daquele plano pede que mude junto).
- Causa vizinha (B9): as duas checagens de vínculo rodam antes de qualquer trava. Dois `join` da mesma pessoa para casas diferentes pegam travas diferentes e os dois inserem. Um `create` e um `join` simultâneos também.

**A8.**
- `HouseholdController.swift:511-522`: `leaveHousehold` chama `wouldLeaveHouseholdWithoutAdmin` (`:534-545`), que conta os admins **excluindo** o requisitante. Quem está sozinho tem zero admins restantes e recebe sempre 409 `lastAdmin` ("Você é o único admin da casa. Promova outra pessoa a admin antes de sair."), mas não há ninguém para promover e o app não tem a ação de promover (M14).
- O teste `backend/Tests/AppTests/MembershipTests.swift:345-353` (`testLastAdminCannotLeave`) fixa esse comportamento.
- No cliente, `HouseholdViewModel.leaveHousehold()` mostra a mesma mensagem, e a aba Casa tem um único diálogo de saída para todos.

**Como as fotos são guardadas e apagadas hoje** (pedido do grupo):
- **Chave.** `RecadoPhotoObjectKey.make` (`backend/Sources/App/Controllers/RecadoPhotoController.swift:424-426`) gera `households/<casa>/recados/<recado>/<uuid>.<ext>`. A linha só nasce no `confirm`, em `recado_photos.object_key` (`CreateRecadoSchema.swift:31-42`, `unique(object_key)`).
- **Envio.** O `presign` assina um PUT de 600 s sem gravar linha (`RecadoPhotoController.swift:40`, `:103-139`). Um envio feito e nunca confirmado já fica órfão hoje.
- **Remoção.** `RecadoController.destroy` (`RecadoController.swift:495-538`) lê as chaves, apaga as linhas e então chama `objectStorageClient.deleteObjects`. Uma falha só vai para o log e o objeto fica órfão sem registro. `RecadoPhotoController.deletePhoto` (`:374-385`) faz o mesmo.
- **`SotoS3ObjectStorageClient.deleteObjects`** (`backend/Sources/App/Storage/ObjectStorageClient.swift:125-131`) manda **um** pedido `DeleteObjects` com todas as chaves e **descarta a resposta**. A API S3 aceita no máximo 1000 chaves por pedido, e falhas por chave voltam em `DeleteObjectsOutput.errors` sem lançar (`backend/.build/checkouts/soto/Sources/Soto/Services/S3/S3_shapes.swift:3221-3226`). Uma casa com mais de 1000 fotos, ou uma falha parcial, deixaria órfãos em silêncio.
- **Cascata.** Todas as tabelas da casa apontam para `households` com `onDelete: .cascade`: `household_members` (`CreateHouseholdSchema.swift:27`), `household_invites` (`CreateHouseholdInvites.swift:15`), `device_tokens` (`CreateDeviceTokens.swift:14`) e as cinco do mural (`CreateRecadoSchema.swift:24, 34, 47, 61, 71`). As ações de integridade referencial do Postgres rodam como dono da tabela filha e não passam pela RLS, então um `DELETE` na linha de `households` feito pelo papel de runtime, sob a policy da própria casa, leva tudo. A Task 4 prova isso contando as linhas de cada tabela.

**A15.**
- **Push de menção.** `backend/Sources/App/Push/MuralPushCopy.swift:14-38` monta `"<autor> marcou você num recado: \"<até 80 caracteres>\""` (comentário igual, com "comentário"). `RecadoController.enqueueMentionPushes` (`RecadoController.swift:1232-1261`) recebe `text`/`hasPhotos` e chama `MuralPushCopy.preview`. Os três chamadores passam o texto: `create` (`:209-216`), `update` (`:452-460`) e criação de comentário (`:732-740`).
- **Lembrete local.** `FMCopy.muralReminderNotificationTitle(text:autor:)` (`client/FridgeMagnet/DesignSystem/FMTheme.swift:472-479`, com o corte em `:483-494`) põe até 60 caracteres do recado no título. `RecadoReminderScheduler.schedule(...)` (`client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift:383-386`) usa esse título.
- **Adiar.** `handleActionResponse` (`:326-328`) **reaproveita o título da notificação entregue**, que o delegate lê em `client/FridgeMagnet/FridgeMagnetApp.swift:53`. Um lembrete agendado pela versão antiga continua passando o texto adiante a cada adiamento.
- **Pendentes antigos.** Os lembretes já agendados com texto continuam pendentes depois da atualização, porque a reconciliação não reagenda quando o instante de disparo não mudou (`:271-274`).
- **Testes que fixam o vazamento:**
  - `backend/Tests/AppTests/RecadoMentionPushTests.swift:156`, `:321-360`, `:392` e `:396-421`;
  - `client/FridgeMagnetTests/RecadoReminderSchedulerTests.swift:142` e `:328-345` (o título "Consulta no consultório" preservado ao adiar).
- **Mais nenhum ponto monta texto de aviso** (conferido por busca de `UNMutableNotificationContent`, `content.title`, `content.body`, `APNSAlertNotification` e `sendAlertNotification`). O único outro é a rota de push de teste, só de desenvolvimento: `DeviceController.swift:110-111`, "Notificação de teste.", sem conteúdo de recado.

### Correção escolhida

1. **Uma casa por pessoa no banco: decisão do Joel de 29/11/2026 (decisão 1).** A forma é decisão do planejador:
   - migração nova `AddOneHouseholdPerUser`, registrada por último em `configure.swift`, no banco `.owner`, que cria `CREATE UNIQUE INDEX household_members_one_household_per_user ON household_members (user_id)` dentro de um bloco `DO`;
   - se o índice bater em duplicata, o bloco pega `unique_violation` e levanta uma exceção em português, sem ids: "Há pessoa em mais de uma casa: a regra de uma casa por pessoa não foi aplicada e nada foi apagado.", com `HINT` da consulta de diagnóstico. A migração falha, o `autoMigrate` derruba o boot e **nenhuma linha é apagada**;
   - o bloco é um comando só, então não sobra estado parcial;
   - a construção de índice não passa pela RLS, então ela enxerga todas as linhas, o que uma checagem prévia com `SELECT` (cega pela RLS forçada, inclusive para o dono) não faria;
   - o SQL fica num `static func createUniqueIndex(on:)` para o teste rodar a mesma recusa dentro de uma transação que desfaz tudo;
   - quem resolve a duplicata, se o banco de desenvolvimento tiver uma, é o Joel (Verificação humana 1).
2. **Resolução de casa sem sorteio** (decisão do planejador):
   - `HouseholdContextMiddleware.membership(of:on:)` lê até duas linhas do usuário e lança `MultipleHouseholdMembershipsError` se vierem duas (falha fechada);
   - com o índice, duas linhas são impossíveis, e o helper é a segunda linha de defesa;
   - usam o helper `respond`, `resolveHouseholdSummary`, `create`, `join` e `DeviceController.register`. Nenhum `.first()` solto sobre `household_members` filtrado só por usuário sobra no backend (grep na Task 1);
   - no middleware, o erro vira 500 com log sem id.
3. **`join` recusa quem já tem casa: decisão do Joel de 29/11/2026 (decisão 1),** com a mesma resposta de `create`: 409 `alreadyMember`, "Você já pertence a uma casa." A ordem é decisão do planejador:
   - o vínculo atual é lido logo depois do contexto de usuário, e o convite é resolvido como hoje (404 ou 410 primeiro);
   - vínculo em outra casa dá 409. Vínculo na mesma casa continua sendo o 200 idempotente de hoje;
   - depois da trava e da segunda leitura do convite (plano de convites), o vínculo é relido (B9). Se outro `join` da mesma pessoa para a mesma casa terminou enquanto este esperava, a resposta é o 200 idempotente, não um erro;
   - a gravação da filiação traduz violação de restrição em `AlreadyInAHouseholdError`, que sai da transação (ela desfaz) e vira 409. Isso cobre a corrida entre casas diferentes, em que o índice é quem barra;
   - `create` usa a mesma tradução, e a linha da casa recém-criada some no `ROLLBACK`.
4. **Casa apagada no meio de um `join`** (decisão do planejador): `Household.find` nulo, ou `lockHouseholdRow` nulo porque a casa foi apagada enquanto o `join` esperava a trava, deixam de ser 500 e viram 410 `inviteExpired`, "Este convite expirou." O convite morreu com a casa.
5. **Último membro sai e a casa é apagada, com confirmação: decisão do Joel de 29/11/2026 (decisão 2).** O resto é decisão do planejador:
   - **Contrato.** `DELETE /api/v1/households/current/membership` ganha corpo opcional `LeaveHouseholdRequest { confirmsDeletionOfHouseholdID: UUID }`. A confirmação nomeia a casa que a pessoa viu no diálogo: um `Bool` não diria qual casa apagar, e uma tela parada (a aba Casa do Mac mostrando uma casa que o iPhone já apagou e trocou por outra) faria o servidor apagar a casa nova, que a pessoa nunca viu nesse diálogo. Sem corpo não há confirmação, e o app antigo continua funcionando. Corpo malformado (campo ausente ou que não é UUID) dá 400 antes de qualquer leitura. `APIErrorCode` ganha `householdDeletionNotConfirmed`.
   - **O id do corpo só restringe.** A casa apagada é sempre a do contexto (`context.householdID`, vinda do JWT e de `household_members`). O id do corpo nunca escolhe o alvo: ele só precisa ser igual a ela. Se for diferente, nada é apagado.
   - **Sob a trava** (`lockHouseholdRow`, `FOR UPDATE`), `leaveHousehold` relê todos os membros da casa:
     - sem a linha do requisitante (removido enquanto esperava): 403 `forbidden`, a mesma resposta do middleware;
     - trava nula (a casa foi apagada por outro aparelho da mesma pessoa): também 403;
     - **um membro só:** sem corpo, ou com `confirmsDeletionOfHouseholdID` diferente de `context.householdID`, 409 `householdDeletionNotConfirmed` (o cliente recarrega, item 6); com o id igual, `deleteHousehold`;
     - **dois ou mais:** exatamente o caminho de hoje (409 `lastAdmin` para o único admin; senão apaga a filiação e os aparelhos, como o plano de push deixou). A confirmação é ignorada: ela **nunca** apaga casa com outros membros. Quem é o único admin com outros membros continua barrado; promover é o M14, fora deste plano.
   - **`deleteHousehold`**:
     - lê as chaves de `recado_photos` da casa;
     - pede ao armazenamento que apague todas, em lotes de até 1000, e qualquer chave não apagada é erro;
     - se o armazenamento falhar, responde 503 `internalError`, "Não foi possível apagar a casa agora. Tente de novo.". Nada foi gravado no banco, então todas as linhas da casa ficam. Os arquivos, nem sempre: com mais de 1000 fotos, os lotes anteriores ao que falhou já foram apagados, e algumas fotos da casa deixam de abrir. A nova tentativa termina o serviço;
     - se der certo, apaga a linha de `households`, e a cascata leva membros, convites, aparelhos, recados, fotos, comentários, reações e menções.
     - Ordem escolhida de propósito: apagar no armazenamento **antes** do banco. Se o banco falhar depois (500), as linhas ficam e continuam apontando para objetos que já não existem, e a nova tentativa apaga de novo (apagar chave inexistente é sucesso no S3). Na ordem inversa, a falha deixaria arquivo sem registro nenhum.
     - Uma causa possível de 500 no `DELETE` em `households` é um impasse (40P01) com uma escrita concorrente do próprio dono em outro aparelho. Exemplo: uma edição de recado que acrescenta marcação faz o `UPDATE` e segura a linha do recado; depois o `INSERT` em `recado_mentions` espera o `FOR KEY SHARE` na casa, que esta exclusão segura; e a cascata espera a linha do recado. O Postgres aborta uma das duas, e pode ser a exclusão. Nesse caso vale o mesmo de cima: as linhas ficam, as fotos já saíram, e a nova tentativa termina.
   - **Corridas.** O `FOR UPDATE` na casa conflita com o `FOR KEY SHARE` que todo `INSERT` em tabela filha pega na linha da casa para conferir a chave estrangeira:
     - um `confirm` de foto, um recado novo, um `join` ou um registro de aparelho que chegou antes terminam antes de a releitura começar, e a contagem ou as chaves os veem;
     - os que chegam depois esperam e, quando a casa some, falham. O `join` dá 410 (item 4); um recado ou foto em voo do próprio dono, em outro aparelho, dá 500, o que é risco residual aceito. No impasse descrito acima, quem dá 500 pode ser a exclusão.
     - Se um `join` ganhar a trava, a saída confirmada encontra dois membros e responde 409 `lastAdmin`: a casa não é apagada com alguém dentro.
     - **Dois admins saindo juntos** (sem corpo, pela saída comum). O primeiro pega a trava, vê dois membros, sai e recebe 204. O segundo pega a trava depois, relê os membros e se encontra sozinho: recebe 409 `householdDeletionNotConfirmed`, nunca um segundo 204, e continua admin da casa. No app, isso cai no ramo "servidor pede confirmação" do item 6: a tela recarrega e abre o diálogo de apagar. O `MembershipTests.testConcurrentLastTwoAdminsLeavingLeavesExactlyOneAdmin` passa a esperar isso (Task 4).
   - **Armazenamento** (decisão do planejador): `SotoS3ObjectStorageClient.deleteObjects` passa a dividir em lotes de 1000 e a lançar `ObjectStorageDeleteError(failedCount:)` quando a resposta traz falhas por chave. O erro leva só a contagem, nunca a chave. Os dois chamadores de hoje já tratam erro como melhor esforço, então nada muda para eles, a não ser que agora a falha aparece no log.
6. **Cliente depois de apagar a casa** (decisão do planejador):
   - **Diálogo.** O `HouseholdViewModel` decide qual diálogo abrir: "Apagar a casa?" quando a casa em tela tem um membro só, e o diálogo de saída de hoje no resto. O pedido de apagar guarda o id da casa em tela no momento em que o diálogo abre (`.deleteHousehold(householdID:)`).
   - **Confirmação.** Só a confirmação "Apagar a casa e sair" manda o corpo, com `confirmsDeletionOfHouseholdID` igual a esse id.
   - **Servidor pede confirmação a um pedido sem confirmação.** Se ele responde `householdDeletionNotConfirmed` a uma saída comum (a tela achava que havia outros, ou o outro admin saiu no mesmo instante), o view model recarrega e abre o diálogo de apagar com o id da casa recarregada.
   - **Servidor recusa uma confirmação já enviada.** Se a resposta `householdDeletionNotConfirmed` vem para um pedido que já levava a confirmação (a casa em tela não é mais a casa da pessoa; ou um intermediário descartou o corpo do `DELETE`; ou o servidor ainda é antigo), o view model recarrega e mostra `householdDeleteErrorMessage`, **sem** reabrir o diálogo. Reabrir faria a pessoa confirmar de novo e receber a mesma resposta, num ciclo sem saída.
   - **403 na saída.** A casa já não existe para essa pessoa (apagada por outro aparelho dela, ou ela foi removida). O view model chama `SessionStore.refreshHouseholdState()`, que com o 403 confirmado vai à tela sem casa e limpa os lembretes. Sem isso, a aba Casa ficaria com uma casa que não existe, e toda nova tentativa receberia 403.
   - **Sucesso (204), na saída comum e na exclusão.** O view model chama `SessionStore.householdEnded(sessionMark:)`, que zera a casa em cache, vai para `.needsHousehold` (o `RootView` mostra criar ou entrar com código) e limpa os lembretes e avisos locais pelo `notificationClearer` do plano de push.
   - **Por que não `refreshHouseholdState()`.** Hoje o sucesso chama `refreshHouseholdState()`, que só limpa se o `GET` seguinte vier 403. Sem rede, cai no ramo de falha (M1) e os lembretes da casa apagada continuariam tocando. O 204 já é a confirmação do servidor.
   - **Aparelho.** O desregistro não muda. Sair da casa não desregistra (Desenho do plano de push, item 7 (ii)), e as linhas de `device_tokens` da casa sumiram na cascata.
7. **Aviso sem trecho do recado: decisão do Joel de 29/11/2026 (decisão 3).** Os textos e o mecanismo são decisão do planejador.
   - **Push.**
     - Título "Você foi mencionado" (como hoje).
     - Corpo "`<autor>` marcou você num recado", ou "`<autor>` marcou você num comentário", sem nada depois. É o exemplo do Joel, com o nome de exibição de hoje e "Alguém" quando falta.
     - `enqueueMentionPushes` perde os parâmetros `text` e `hasPhotos`, e `MuralPushCopy.preview` deixa de existir: o texto do recado nem chega ao código que monta o aviso.
     - O `2026-11-29-correcoes-mural-servidor.md` confere exatamente isso no Step 0 das Tasks 2 e 5 dele: a chamada em `update` sem `text: normalizedText`.
   - **Lembrete.**
     - Título "Lembrete do recado de `<autor>`", ou "Lembrete de um recado" sem nome. O corpo segue como hoje ("Evento às 14:30 · em 15 min"): é a hora do evento, não trecho do texto (pergunta aberta 2).
     - O nome do autor vai também no `userInfo` da notificação (chave `authorName`). O adiar monta o título de novo a partir dele, em vez de copiar o título entregue.
     - No lançamento, `rewritePendingReminderTitles()` reescreve os lembretes de recado pendentes cujo título não é o genérico, mantendo gatilho, corpo e `userInfo`.
     - **Releitura antes de cada regravação** (decisão do planejador). Entre a listagem e cada agendamento há pontos de espera no MainActor, e no lançamento outras rotinas mexem nos lembretes: a limpeza da conta (403 no `hydrate`, saída da conta, `householdEnded`), `cancelReminder` e a reconciliação com horário trocado. Regravar o pedido lido antes ressuscitaria o lembrete de uma casa apagada ou de uma conta que saiu, ou voltaria ao horário antigo. Por isso, logo antes de regravar, a rotina lista de novo e só regrava se o mesmo identificador ainda estiver pendente, com o mesmo gatilho e o mesmo título antigo.
     - Os adiados pendentes (gatilho por intervalo, no máximo 20 minutos) não são reescritos, porque recriar o gatilho por intervalo reinicia a contagem. Fica no risco residual.
     - As notificações **já entregues** antes da atualização (lembretes e pushes de menção na Central de Notificações) não são removidas no lançamento (decisão do planejador). Fica no risco residual, com o motivo.

### Alternativas descartadas

- **Apagar a duplicata na migração** (manter a casa mais antiga, por exemplo): proibido pelo pedido, "nunca apagar dado em silêncio".
- **Checar duplicata com `SELECT` antes do índice:** sob `FORCE ROW LEVEL SECURITY` o dono só enxerga as linhas do contexto, então a checagem daria zero. Ligar e desligar `FORCE` dentro da migração mexeria na proteção da tabela.
- **Ordenar o `.first()` (por `created_at`) em vez do índice:** tiraria o sorteio, mas não impediria a segunda casa, e a pessoa continuaria em duas casas, só que sempre vendo uma.
- **Rota própria `DELETE /api/v1/households/current` para apagar a casa:** a decisão do Joel é "a saída apaga a casa". Uma rota de apagar abriria uma segunda porta com regra própria, e a saída comum continuaria barrando quem está sozinho.
- **Confirmação em parâmetro de URL, ou numa rota `POST`:** um corpo tipado no pacote compartilhado segue o padrão dos outros pedidos. O risco conhecido do corpo em `DELETE` é que a RFC 9110 não dá semântica a ele, e um intermediário pode descartá-lo ou recusar o pedido. O desenho falha fechado nos dois lados: sem corpo, o servidor não apaga nada (409 `householdDeletionNotConfirmed`), e o app, quando já tinha mandado a confirmação, mostra o erro em vez de reabrir o diálogo (item 6). Se a hospedagem real descartar o corpo, a Verificação humana 2 mostra isso ("Não foi possível apagar a casa agora" a cada tentativa), e a troca para parâmetro de consulta fica pequena: o mesmo id, lido de `req.query`.
- **Confirmação com `Bool`:** não diz qual casa apagar. Ver o item 5 (Contrato): uma tela parada faria o servidor apagar uma casa que a pessoa nunca viu no diálogo.
- **Apagar no banco primeiro e as fotos depois do commit** (como `destroy` faz hoje): a falha do armazenamento deixaria arquivo sem registro, que é exatamente o órfão silencioso que o pedido proíbe.
- **Fila de remoção pendente (tabela de chaves a apagar, com tarefa de fundo):** fecha também os órfãos do `presign` não confirmado, mas pede tabela nova sem casa, política de RLS própria e um trabalhador que não existe. Fica como pergunta aberta 4.
- **Varredura por prefixo `households/<casa>/` no armazenamento:** pediria listar objetos (permissão de listagem do token de armazenamento não confirmada; uma falha dela travaria a saída) e não fecha a janela do PUT assinado que chega depois.
- **Pré-visualização oculta (`hiddenPreviewsBodyPlaceholder`) mantendo o trecho:** descartada pela decisão do Joel (texto genérico); depende do ajuste de cada aparelho e do relógio.
- **Reescrever o título só na reconciliação:** a reconciliação só vê os recados da página carregada; lembretes de recados mais antigos ficariam com o texto até tocar.
- **Atualizar o estado do cliente com `refreshHouseholdState()` depois da exclusão:** sem rede, cai no fallback de M1 e não limpa os lembretes (item 6 acima).

### Risco residual aceito (para o Joel decidir se quer tratar depois)

- **Foto enviada e não confirmada.** O objeto que chegou ao armazenamento por um PUT assinado e nunca foi confirmado não tem linha, então não é apagado com a casa. Isso já acontece hoje com recado apagado. O mesmo vale para um PUT assinado que termina depois da exclusão (o link vale 10 minutos). Pergunta aberta 4.
- **Requisição de escrita em voo do próprio dono,** em outro aparelho, no instante da exclusão (recado, comentário, confirmação de foto). Na maioria dos casos ela espera a trava e falha com 500 depois que a casa some; o app mostra o erro genérico e, na próxima carga, a pessoa cai no gate. Mas uma escrita que já segurava a linha de um recado (edição que acrescenta marcação) pode formar um impasse com a cascata, e aí o Postgres pode abortar **a exclusão** (500). Nesse caso as linhas da casa ficam, as fotos já foram apagadas do armazenamento, e a pessoa vê "Não foi possível apagar a casa agora. Tente de novo."; a nova tentativa termina.
- **Falha do armazenamento no meio dos lotes** (casa com mais de 1000 fotos): o 503 deixa todas as linhas, mas os lotes anteriores já sumiram do armazenamento. Até a nova tentativa, algumas fotos da casa não abrem.
- **Lembrete adiado pendente da versão antiga:** até 20 minutos com o título antigo.
- **Notificações já entregues antes da atualização** (lembretes e pushes de menção na Central de Notificações e na tela bloqueada): continuam mostrando o texto do recado até a pessoa dispensá-las, sair da conta ou sair da casa (as duas últimas limpam tudo, plano de push). Motivo para não remover no lançamento: os pushes de menção não têm identificador reconhecível pelo app, e só dariam para achar pelo texto do servidor; remover os lembretes entregues pediria duas operações novas no protocolo do centro de notificações e mudança em mais três falsos de teste de outras telas. O efeito acontece uma vez, na atualização, e hoje só nos aparelhos da família do Joel (o app ainda não foi publicado).
- **Reescrita dos lembretes antigos:** entre a releitura e o agendamento ainda há uma espera curta. Uma limpeza disparada exatamente nesse intervalo, no primeiro lançamento depois da atualização, ainda poderia ser desfeita.
- **Outros aparelhos da mesma pessoa** que não abrem o app continuam com os lembretes locais da casa apagada até a próxima abertura, que recebe 403 e limpa (plano de push, Task 5). É a mesma limitação da terceira pergunta sem resposta do arquivo de decisões.
- **Nome do autor na tela bloqueada:** fica, como no exemplo do Joel. No login com Microsoft o nome de exibição pode ser o e-mail (M40, fora deste plano).

---

## Global Constraints

- **O cliente nunca é confiável.** A exclusão da casa só acontece com a intenção explícita no corpo, nomeando a casa, **e** com o requisitante como único membro, conferido no servidor, na mesma transação, sob a trava da casa. O id do corpo só restringe: a casa apagada é sempre a do contexto, e um id diferente não apaga nada. O cliente escolhe o diálogo por conveniência; quem decide é a resposta do servidor. Usuário e casa vêm do JWT verificado e de `household_members`, nunca do corpo. Nenhum nome de tabela, policy, função de banco ou detalhe de proteção entra no código ou nos comentários do cliente.
- **Validação no servidor em toda escrita.** `LeaveHouseholdRequest` malformado dá 400 sem gravar. A confirmação nunca apaga casa com outro membro, nem casa diferente da que ela nomeia.
- **Nenhum dado sensível em log:** nem texto de recado, nem chave de objeto, nem URL assinada, nem id de usuário ou de casa em log novo. O log da falha do armazenamento leva só a contagem. A mensagem da migração não leva id.
- **Migração nova nunca edita migração aplicada.** `CreateHouseholdSchema` e as demais ficam intocadas, inclusive os comentários. A mudança entra em `AddOneHouseholdPerUser`, registrada por último em `configure.swift`, no banco `.owner`.
- **Commits** em português no formato do histórico: título `tipo(escopo): resumo`; linha em branco; `Em linguagem simples: <frase sem jargão, sem nome de arquivo, de função ou sigla sem explicação>`; linha em branco; detalhes técnicos; por último as linhas de autoria que o harness da sessão executora indicar. Os heredocs deste plano terminam com o marcador `<linhas de autoria indicadas pelo harness da sessão executora>`: **troque o marcador pelas linhas reais antes de rodar o `git commit`**. Um commit gravado com o marcador literal está errado e precisa ser refeito antes do próximo passo (ainda não publicado). Só os arquivos da tarefa. Push só a pedido do Joel.
- **Execução** num worktree criado com `superpowers:using-git-worktrees` a partir da `main` que já tem os dois planos anteriores, nunca na `main`. Não ler `.env*`, `*.p8`, `*.pem`, `*.key` nem `client/Local.xcconfig` (só copiá-lo, sem abrir; ver Preparação).
- **Testes do backend:** `cd backend && swift test` com Postgres local em `127.0.0.1:5432` e `FRIDGEMAGNET_APP_PASSWORD` e `FRIDGEMAGNET_OWNER_PASSWORD` no ambiente. Filtro de uma tarefa: `cd backend && swift test --filter '<Classe>/<prefixo do teste>'`. Fim de toda tarefa de backend: a suíte inteira, `Executed N tests, with 0 failures`.
- **Testes do cliente:** `xcodegen generate --spec client/project.yml` e depois `xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO`. Filtro: acrescentar `-only-testing:FridgeMagnetTests/<Classe>`. Arquivo novo no cliente exige o `xcodegen` de novo. Fim de toda tarefa de cliente: a suíte inteira com `** TEST SUCCEEDED **`, e nenhum aviso novo nos arquivos tocados (Swift 6, R4): `xcodebuild ... test CODE_SIGNING_ALLOWED=NO 2>&1 | tee "${TMPDIR:-/tmp}/fm-cliente.log" | tail -3; grep -E '(RecadoReminderScheduler|FridgeMagnetApp|FMCopy|FMTheme|APIClient|SessionStore|HouseholdViewModel|HouseholdView|JoinByCodeViewModel|JoinByCodeView|OnboardingViewModel|OnboardingView)\.swift:[0-9]+:[0-9]+: warning' "${TMPDIR:-/tmp}/fm-cliente.log"; echo "fim-avisos: $?"` deve terminar em `fim-avisos: 1`.
- **Texto visível** só em `FMCopy` (R5), em português do Brasil. O `FMCopy` pode estar em `client/FridgeMagnet/DesignSystem/FMTheme.swift` ou em `client/FridgeMagnet/DesignSystem/FMCopy.swift` (depois da Task 1 do plano `docs/superpowers/plans/2026-11-29-material-design-system-aplicacao.md`): edite onde ele estiver.
- **Convivência com a migração para o Material.** `client/FridgeMagnet/Features/**` e `client/FridgeMagnet/DesignSystem/**` estão sendo reescritos para o pacote `MaterialDesign` (componentes `MD*`). Em `HouseholdView.swift`, `JoinByCodeView.swift`, `OnboardingView.swift` e no `FMCopy`, leia o arquivo como estiver no worktree e mude pelo símbolo (tipo, propriedade, ação), nunca por número de linha; o ponto exato de inserção é fixado na execução, com os componentes `MD*` se a tela já tiver migrado. Toda lógica nova fica em view model, `SessionStore`, `APIClient`, agendador, `Shared` e backend.
- **Verificação que depende de aparelho físico, conta Apple, segunda conta da família ou build assinado é do Joel** (R7): está em "Verificação humana", com passo a passo, e nunca é marcada como feita por quem executa.
- **Fora do escopo deste plano:** promover ou rebaixar membro (M14); a policy de `household_members` sem `WITH CHECK` (M11); o gate sem rede (M1); limite de tentativas no `join` (M13); membro removido voltar ao gate na hora (M12); `FOR NO KEY UPDATE` na trava da casa (B7, ver Review Focus 1); órfãos de envio não confirmado (pergunta aberta 4).

## Review Focus

1. **Exclusão da casa ao mesmo tempo que um `join` ou outra escrita na casa.** Esperado: nunca uma casa apagada com alguém dentro, nunca quem entrou numa casa que sumiu, nunca 500 no `join`. Testes com ordem determinística:
   - exclusão antes, `join` depois: Task 4 `testJoinAfterHouseholdDeletedIsRefusedAsInvalidInvite` (404);
   - `join` antes, exclusão depois: Task 4 `testConfirmationNeverDeletesHouseholdWithOtherMembers` (`lastAdmin`, casa com 2 membros);
   - `join` parado na trava enquanto a casa é apagada: Task 2 `testJoinWaitingOnLockWhenHouseholdIsDeletedGetsGone` (410 e o entrante sem casa). Está na Task 2 porque prova o 410 da trava nula, que a Task 2 cria; ele independe da rota de saída;
   - guarda de regressão, sem garantia de passar pelo ramo da exclusão: Task 4 `testDeletingHouseholdWhileSomeoneJoinsNeverStrandsTheJoiner` (cinco rodadas em paralelo);
   - dois aparelhos apagando juntos: `testTwoDevicesDeletingAtOnceEndInOneDeletionAndOneForbidden`.

   A garantia de fundo é o `FOR UPDATE` de `lockHouseholdRow` conflitar com o `FOR KEY SHARE` das chaves estrangeiras: conferir no código que `deleteHousehold` só roda depois da trava e que a leitura das chaves de foto vem depois dela. **Se alguém aplicar o B7 (`FOR NO KEY UPDATE`), essa garantia some** (um `confirm` de foto entre a leitura das chaves e o `DELETE` deixaria arquivo órfão), e o comentário de `deleteHousehold` diz isso.
2. **Falha do armazenamento no meio da exclusão.** Esperado: 503, a casa e as linhas de foto continuam (com mais de 1000 fotos, os lotes anteriores ao que falhou já saíram do armazenamento), e a nova tentativa termina e apaga todas as chaves. O mesmo vale para um 500 no `DELETE` em `households` (impasse com escrita do próprio dono): conferir no código que nenhum passo depois do armazenamento depende de os arquivos ainda existirem. Teste: Task 4 `testStorageFailureKeepsHouseholdAndRetryFinishes`. Lote acima de 1000 chaves e falha por chave na resposta: Task 3 `testDeleteBatchesSplitAtTheStorageLimitKeepingOrder`. O tratamento de `errors` da resposta real só se confere no código (sem rede nos testes) e na Verificação humana 3.
3. **Confirmação ausente, malformada, de outra casa ou usada com outros membros.** Esperado: sozinho e sem confirmação, 409 `householdDeletionNotConfirmed` e casa intacta; confirmação que nomeia outra casa (tela parada), o mesmo 409 e nada apagado; corpo malformado, 400 sem gravar; com outro membro, a confirmação é ignorada (único admin recebe `lastAdmin`, quem não é o único sai normalmente e a casa fica). No cliente, a confirmação recusada não reabre o diálogo, e o 403 leva à tela sem casa. Testes: Task 4 `testSoleMemberLeavingWithoutConfirmationKeepsHousehold`, `testConfirmationForAnotherHouseholdDeletesNothing`, `testMalformedLeaveBodyIsRejectedAndDeletesNothing`, `testConfirmationNeverDeletesHouseholdWithOtherMembers` e `MembershipTests.testConcurrentLastTwoAdminsLeavingLeavesExactlyOneAdmin`; Task 7 `testServerAskingForConfirmationOpensDeleteDialog`, `testServerRefusingSentConfirmationShowsErrorInsteadOfReopeningDialog` e `testForbiddenWhileLeavingRechecksSessionAndLeavesHousehold`.
4. **A mesma pessoa entrando em duas casas ao mesmo tempo** (dois códigos em dois aparelhos, ou criar e entrar juntos). Esperado: exatamente uma casa, a outra resposta 409 `alreadyMember`, nunca 500. Testes: Task 2 `testSameUserJoiningTwoHouseholdsAtOnceEndsInExactlyOne`, `testSameUserCreatingAndJoiningAtOnceEndsInExactlyOne`, `testSameUserCreatingTwiceAtOnceEndsInExactlyOne`. Conferir no código que o 409 desses caminhos sai **fora** da transação (o `ROLLBACK` leva a casa recém-criada); não há teste que conte casas órfãs, porque a RLS forçada não deixa contar `households` sem contexto.
5. **Texto do recado em qualquer aviso:** menção em recado novo, em edição que acrescenta marcação, em comentário, recado só de foto, texto longo; lembrete agendado, adiado (inclusive o agendado pela versão antiga) e o já pendente na atualização. Esperado: só nome do autor e frase fixa. Testes: Task 5 (quatro testes de push) e Task 6 `testScheduledReminderTitleNeverCarriesRecadoText`, `testSnoozeRebuildsGenericTitleInsteadOfReusingDeliveredOne`, `testRewritePendingReminderTitlesDropsRecadoTextAndKeepsTheRest` e `testRewriteSkipsReminderRemovedWhileRewriting` (a reescrita não ressuscita lembrete limpo no meio do caminho). O grep da Task 5 Step 4 prova que nenhuma chamada de `enqueueMentionPushes` recebe texto. As notificações já entregues antes da atualização ficam de fora de propósito (risco residual).

Também para o revisor conferir no código:
- nenhum `.first()` sobre `household_members` filtrado só por usuário sobra no backend (grep da Task 1 Step 4);
- `leaveHousehold` não lê mais a filiação antes da trava;
- o caminho de dois ou mais membros continua apagando os aparelhos da pessoa (Task 3 do plano de push, teste `DeviceTokenTests.testLeavingHouseholdDeletesOwnDevicesInThatHousehold` verde);
- os dois métodos de lançamento do `AppDelegate`, `application(_:didFinishLaunchingWithOptions:)` no iOS e `applicationDidFinishLaunching(_:)` no macOS, chamam `rewritePendingReminderTitles()` logo depois de `registerCategories()` (Task 6, sem teste unitário: grep).

---

## Mapa de arquivos

```text
backend/Sources/App/Migrations/AddOneHouseholdPerUser.swift      Task 1 (cria)
backend/Sources/App/configure.swift                               Task 1 (uma linha)
backend/Sources/App/Middleware/HouseholdContextMiddleware.swift   Task 1
backend/Sources/App/Controllers/DeviceController.swift            Task 1 (resolução de casa)
backend/Sources/App/Models/Household.swift                        Task 1 (comentário de HouseholdMember)
backend/Tests/AppTests/OneHouseholdPerUserTests.swift             Task 1 (cria), Task 2
backend/Sources/App/Controllers/HouseholdController.swift         Tasks 1, 2, 4
backend/Sources/App/Storage/ObjectStorageClient.swift             Task 3
backend/Tests/AppTests/ObjectStorageClientTests.swift             Task 3 (cria)
Shared/Sources/FridgeMagnetShared/HouseholdDTO.swift              Task 4 (LeaveHouseholdRequest)
Shared/Sources/FridgeMagnetShared/APIError.swift                  Task 2 (comentário de alreadyMember), Task 4 (householdDeletionNotConfirmed)
backend/Tests/AppTests/HouseholdDeletionTests.swift               Task 4 (cria)
backend/Tests/AppTests/RecadoPhotoTests.swift                     Task 4 (FakeObjectStorageClient.failNextDelete)
backend/Tests/AppTests/MembershipTests.swift                      Task 4 (testLastAdminCannotLeave, testConcurrentLastTwoAdminsLeavingLeavesExactlyOneAdmin)
backend/Sources/App/Push/MuralPushCopy.swift                      Task 5
backend/Sources/App/Controllers/RecadoController.swift            Task 5
backend/Tests/AppTests/RecadoMentionPushTests.swift               Task 5
FMCopy (FMTheme.swift ou FMCopy.swift)                            Tasks 6, 7, 8
client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift  Task 6
client/FridgeMagnet/FridgeMagnetApp.swift                         Task 6
client/FridgeMagnetTests/RecadoReminderSchedulerTests.swift       Task 6
client/FridgeMagnet/Core/Networking/APIClient.swift               Tasks 7, 8
client/FridgeMagnet/Core/Auth/SessionStore.swift                  Task 7
client/FridgeMagnet/Features/Household/HouseholdViewModel.swift   Task 7
client/FridgeMagnet/Features/Household/HouseholdView.swift        Task 7
client/FridgeMagnetTests/HouseholdViewModelTests.swift            Task 7
client/FridgeMagnetTests/SessionStoreTests.swift                  Task 7 (arquivo do plano de push)
client/FridgeMagnet/Features/Onboarding/JoinByCodeViewModel.swift Task 8
client/FridgeMagnet/Features/Onboarding/JoinByCodeView.swift      Task 8
client/FridgeMagnet/Features/Onboarding/OnboardingViewModel.swift Task 8
client/FridgeMagnet/Features/Onboarding/OnboardingView.swift      Task 8
client/FridgeMagnetTests/JoinByCodeViewModelTests.swift           Task 8
client/FridgeMagnetTests/OnboardingViewModelTests.swift           Task 8
```

## Ordem e modelos

| Task | Achado | Depende de |
|---|---|---|
| 1 Índice de uma casa por pessoa e resolução sem sorteio | A5 | Preparação |
| 2 `join` e `create` recusam quem já tem casa, inclusive em corrida | A5 | 1 |
| 3 Armazenamento apaga em lotes e não engole falha | A8 | — |
| 4 Último membro sai e a casa é apagada, com confirmação | A8 | 2, 3 |
| 5 Push de menção sem trecho do recado | A15 | — |
| 6 Lembrete local sem trecho do recado | A15 | — |
| 7 Cliente: apagar a casa com confirmação e limpar o aparelho | A8 | 4 |
| 8 Cliente: "Você já pertence a uma casa" | A5 | 2 |
| 9 Verificação completa | todos | 1–8 |

Sequencial. As Tasks 1, 2 e 4 mexem em `HouseholdController.swift`. A 4 usa o erro de armazenamento da 3 e o pacote compartilhado que a 7 consome. A 5 e a 6 são independentes, mas ficam na fila para não disputar o mesmo worktree.

Sugestão de modelo (decisão do planejador; o orquestrador decide): Tasks 1, 2 e 4 (banco, concorrência, exclusão de dados) no mais capaz; 3, 6 e 7 num intermediário; 5 e 8 no mais leve que siga o passo a passo; 9 no mais leve.

## Preparação do worktree

- [ ] **Criar o worktree** com `superpowers:using-git-worktrees`, a partir da `main`, num ramo `fix/casa-e-avisos`.
- [ ] **Conferir que os dois planos anteriores estão na `main`** (da raiz do worktree):

```bash
grep -c "static func revokeLiveInvites" backend/Sources/App/Controllers/HouseholdController.swift      # 1
grep -c "lockHouseholdRow(householdID: context.householdID" backend/Sources/App/Controllers/HouseholdController.swift   # 5
grep -c "DeviceToken.query" backend/Sources/App/Controllers/HouseholdController.swift                 # 2
grep -c "claim_device_token" backend/Sources/App/Controllers/DeviceController.swift                   # 1 ou mais
grep -c "knownRawValue" backend/Sources/App/Middleware/HouseholdContextMiddleware.swift              # 1
grep -cE "func clearAccountNotifications|static func isReminderIdentifier" client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift   # 2
grep -c "notificationClearer" client/FridgeMagnet/Core/Auth/SessionStore.swift                        # 1 ou mais
```

Se algum número não bater, **pare e relate**: este plano não roda sem os dois anteriores.

- [ ] **Copiar a configuração local do cliente sem abri-la e gravar as bases** (da raiz do worktree):

```bash
MAIN="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
[ -f client/Local.xcconfig ] || cp "$MAIN/client/Local.xcconfig" client/Local.xcconfig   # cópia sem ler; ignorado pelo git
xcodegen generate --spec client/project.yml
xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO 2>&1 | tail -3
cd backend && swift test 2>&1 | tail -3
```

Esperado: `** TEST SUCCEEDED **` e `Executed N tests, with 0 failures`. Anote os dois N.

- [ ] **Resíduo no banco de teste.** A migração nova roda no `configure` antes da limpeza de cada teste. Se o primeiro `swift test` da Task 1 falhar em todos os testes com a mensagem "Há pessoa em mais de uma casa", o resíduo é do banco `fridgemagnet_test` (nunca do de desenvolvimento): limpe as mesmas tabelas de `TestSupport.cleanIdentityTables` com o superusuário local, `psql -d fridgemagnet_test -c "TRUNCATE TABLE refresh_tokens, household_invites, device_tokens, recado_mentions, recado_comments, recado_reactions, recado_photos, recados, household_members, households, linked_identities, users RESTART IDENTITY CASCADE"`, e rode de novo. **Nunca** rode isso em `fridgemagnet_dev`.

---

### Task 1: Índice de uma casa por pessoa e resolução sem sorteio (A5)

**Files:**
- Create: `backend/Sources/App/Migrations/AddOneHouseholdPerUser.swift`
- Modify: `backend/Sources/App/configure.swift` (uma linha depois do último `app.migrations.add`, que é o `AddDeviceTokenClaim` do plano de push)
- Modify: `backend/Sources/App/Middleware/HouseholdContextMiddleware.swift` (`respond`, `resolveHouseholdSummary`, helper novo)
- Modify: `backend/Sources/App/Controllers/HouseholdController.swift` (`create`: a checagem de vínculo existente passa ao helper; o resto de `create` muda na Task 2)
- Modify: `backend/Sources/App/Controllers/DeviceController.swift` (`register`: a consulta de filiação da Task 2 do plano de push passa ao helper)
- Modify: `backend/Sources/App/Models/Household.swift` (comentário de `HouseholdMember`)
- Create: `backend/Tests/AppTests/OneHouseholdPerUserTests.swift`

**Interfaces:**
- Produces:
  - `struct AddOneHouseholdPerUser: AsyncMigration` com `static let indexName = "household_members_one_household_per_user"` e `static func createUniqueIndex(on sql: any SQLDatabase) async throws`.
  - `static func membership(of userID: UUID, on database: any Database) async throws -> HouseholdMember?` em `HouseholdContextMiddleware`; lança `MultipleHouseholdMembershipsError` (struct `Error`, interna) quando acha duas linhas.
  - Helpers privados de `OneHouseholdPerUserTests` (a Task 2 usa): `makeUserAndToken(app:displayName:) -> (id: UUID, token: String)`, `postHousehold(app:bearer:name:) -> (status: HTTPStatus, dto: HouseholdDTO?, error: APIErrorResponse?)`, `createdHousehold(app:bearer:name:) -> HouseholdDTO` (chama `postHousehold`, confere 201 e desembrulha; existe porque `XCTUnwrap` não aceita `await` dentro), `postInvite(app:bearer:) -> String` (código), `postJoin(app:bearer:code:) -> (status: HTTPStatus, dto: HouseholdDTO?, error: APIErrorResponse?)`, `getCurrent(app:bearer:) -> (status: HTTPStatus, dto: HouseholdDTO?)`.

- [ ] **Step 1: Escrever os testes que falham**

`backend/Tests/AppTests/OneHouseholdPerUserTests.swift`, com os helpers acima no molde de `MembershipTests` (mesmos `app.testable().test`, `BearerAuthorization`, `JoinHouseholdRequest`, `CreateHouseholdRequest`; `postHousehold` devolve o erro quando o status não é 201, `postJoin` quando não é 200) e estes testes:

```swift
@testable import App
import Fluent
import FluentSQL
import Foundation
import FridgeMagnetShared
import XCTVapor

/// A5 — uma casa por pessoa (decisão do Joel de 29/11/2026, item 1): o banco recusa a segunda
/// filiação, a migração se recusa a rodar sobre dados que já violam a regra sem apagar nada,
/// e a resolução de casa falha fechada em vez de sortear.
final class OneHouseholdPerUserTests: XCTestCase {
    private struct RollbackOnPurpose: Error {}

    // (helpers privados descritos em Interfaces)

    func testDatabaseRefusesSecondMembershipForSameUser() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let houseA = try await Self.createdHousehold(app: app, bearer: ana.token, name: "Casa A")
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            let houseB = try await Self.createdHousehold(app: app, bearer: bruno.token, name: "Casa B")
            XCTAssertNotEqual(houseA.id, houseB.id)

            do {
                try await TestSupport.withAppRoleConnection(app: app, householdID: houseB.id, userID: ana.id) { sql in
                    try await sql.raw("""
                        INSERT INTO household_members (id, household_id, user_id, role, created_at)
                        VALUES (\(bind: UUID()), \(bind: houseB.id), \(bind: ana.id), 'adulto', now())
                        """).run()
                }
                XCTFail("o banco aceitou a mesma pessoa em duas casas")
            } catch let error as any DatabaseError {
                XCTAssertTrue(error.isConstraintFailure, "a recusa é de restrição de unicidade")
            }
        }
    }

    /// Roda o mesmo SQL da migração numa transação do dono que desfaz tudo no fim: o índice é
    /// derrubado, a duplicata é criada, a migração se recusa e nada some. Também prova que a
    /// resolução de casa falha fechada com duas linhas.
    func testMigrationRefusesWhenSomeoneIsInTwoHouseholdsAndDeletesNothing() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            _ = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa A")
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            let houseB = try await Self.createdHousehold(app: app, bearer: bruno.token, name: "Casa B")

            do {
                try await app.db(.owner).transaction { database in
                    let sql = try XCTUnwrap(database as? any SQLDatabase)
                    try await sql.raw("SELECT set_config('app.current_user_id', \(bind: ana.id.uuidString), true)").run()
                    try await sql.raw("SELECT set_config('app.current_household_id', \(bind: houseB.id.uuidString), true)").run()
                    try await sql.raw("DROP INDEX \(unsafeRaw: AddOneHouseholdPerUser.indexName)").run()
                    try await sql.raw("""
                        INSERT INTO household_members (id, household_id, user_id, role, created_at)
                        VALUES (\(bind: UUID()), \(bind: houseB.id), \(bind: ana.id), 'adulto', now())
                        """).run()

                    try await sql.raw("SAVEPOINT antes_do_indice").run()
                    do {
                        try await AddOneHouseholdPerUser.createUniqueIndex(on: sql)
                        XCTFail("a migração rodou sobre uma pessoa em duas casas")
                    } catch {
                        XCTAssertTrue(
                            String(reflecting: error).contains("nada foi apagado"),
                            "a recusa diz o que aconteceu"
                        )
                    }
                    try await sql.raw("ROLLBACK TO SAVEPOINT antes_do_indice").run()

                    let row = try await sql.raw(
                        "SELECT count(*) AS n FROM household_members WHERE user_id = \(bind: ana.id)"
                    ).first()
                    XCTAssertEqual(try row?.decode(column: "n", as: Int.self), 2, "a migração não apagou nenhuma das duas filiações")

                    do {
                        _ = try await HouseholdContextMiddleware.membership(of: ana.id, on: database)
                        XCTFail("com duas filiações, a resolução de casa sorteou uma")
                    } catch is MultipleHouseholdMembershipsError {}

                    throw RollbackOnPurpose()
                }
                XCTFail("a transação deveria ter sido desfeita")
            } catch is RollbackOnPurpose {}

            let index = try await (app.db as! any SQLDatabase).raw(
                "SELECT 1 AS ok FROM pg_indexes WHERE indexname = \(bind: AddOneHouseholdPerUser.indexName)"
            ).first()
            XCTAssertNotNil(index, "o índice voltou com o ROLLBACK da transação de teste")
        }
    }

    func testHouseholdResolutionReturnsTheOnlyMembership() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let house = try await Self.createdHousehold(app: app, bearer: ana.token, name: "Casa A")
            let nobody = try await Self.makeUserAndToken(app: app, displayName: "Sem casa")

            try await app.db.transaction { database in
                try await HouseholdContextMiddleware.applyCurrentUserContext(userID: ana.id, on: database)
                let found = try await HouseholdContextMiddleware.membership(of: ana.id, on: database)
                XCTAssertEqual(found?.$household.id, house.id)
            }
            try await app.db.transaction { database in
                try await HouseholdContextMiddleware.applyCurrentUserContext(userID: nobody.id, on: database)
                let none = try await HouseholdContextMiddleware.membership(of: nobody.id, on: database)
                XCTAssertNil(none)
            }
        }
    }
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd backend && swift test --filter OneHouseholdPerUserTests`
Expected: falha de compilação: `cannot find 'AddOneHouseholdPerUser' in scope`, `type 'HouseholdContextMiddleware' has no member 'membership'` e `cannot find type 'MultipleHouseholdMembershipsError'`. Se comentar os dois últimos testes, `testDatabaseRefusesSecondMembershipForSameUser` falha com "o banco aceitou a mesma pessoa em duas casas".

- [ ] **Step 3: Implementar**

`AddOneHouseholdPerUser.swift`:

```swift
import Fluent
import FluentSQL

/// A5 — uma casa por pessoa (decisão do Joel de 29/11/2026, item 1): índice único em
/// `household_members.user_id`. `unique(household_id, user_id)` de `CreateHouseholdSchema`
/// só impedia a mesma casa duas vezes.
///
/// Se já existir alguém em duas casas, a migração **se recusa** e não apaga nada: o bloco
/// `DO` é um comando só, a construção do índice enxerga todas as linhas (não passa pela RLS,
/// ao contrário de um `SELECT` do dono sob `FORCE`), e a duplicata é resolvida por uma
/// pessoa, nunca aqui. Roda no banco owner, como as demais.
struct AddOneHouseholdPerUser: AsyncMigration {
    static let indexName = "household_members_one_household_per_user"

    /// Separado de `prepare` para o teste rodar a mesma recusa numa transação que desfaz tudo.
    static func createUniqueIndex(on sql: any SQLDatabase) async throws {
        try await sql.raw("""
            DO $$
            BEGIN
                CREATE UNIQUE INDEX \(unsafeRaw: indexName) ON household_members (user_id);
            EXCEPTION WHEN unique_violation THEN
                RAISE EXCEPTION 'Há pessoa em mais de uma casa: a regra de uma casa por pessoa não foi aplicada e nada foi apagado.'
                    USING ERRCODE = 'unique_violation',
                          HINT = 'Como superusuário: SELECT user_id, count(*) FROM household_members GROUP BY user_id HAVING count(*) > 1; decida qual filiação fica e rode as migrações de novo.';
            END
            $$
            """).run()
    }

    func prepare(on database: Database) async throws {
        guard let sql = database as? SQLDatabase else {
            fatalError("AddOneHouseholdPerUser exige um SQLDatabase (FluentSQL escape hatch)")
        }
        try await Self.createUniqueIndex(on: sql)
    }

    func revert(on database: Database) async throws {
        guard let sql = database as? SQLDatabase else {
            fatalError("AddOneHouseholdPerUser exige um SQLDatabase (FluentSQL escape hatch)")
        }
        try await sql.raw("DROP INDEX IF EXISTS \(unsafeRaw: Self.indexName)").run()
    }
}
```

`configure.swift`: `app.migrations.add(AddOneHouseholdPerUser(), to: .owner)` logo depois do último `app.migrations.add` existente.

`HouseholdContextMiddleware.swift`: o helper e o erro:

```swift
/// Duas filiações para a mesma pessoa — impossível com o índice de `AddOneHouseholdPerUser`;
/// existe para a resolução de casa falhar fechada em vez de sortear uma delas (A5).
struct MultipleHouseholdMembershipsError: Error {}
```

```swift
    /// A5 — a única linha de `household_members` da pessoa, ou nenhuma. Lê até duas linhas e
    /// lança se vierem duas: com o índice único é inalcançável, mas sem ele um `.first()`
    /// devolveria uma casa qualquer a cada requisição. Toda resolução de "a casa desta
    /// pessoa" no backend passa por aqui. Quem chama já aplicou `app.current_user_id`.
    static func membership(of userID: UUID, on database: any Database) async throws -> HouseholdMember? {
        let rows = try await HouseholdMember.query(on: database)
            .filter(\.$user.$id == userID)
            .limit(2)
            .all()
        guard rows.count < 2 else { throw MultipleHouseholdMembershipsError() }
        return rows.first
    }
```

Em `respond`, a consulta `HouseholdMember.query(...).filter(\.$user.$id == userID).first()` vira:

```swift
            let found: HouseholdMember?
            do {
                found = try await Self.membership(of: userID, on: transactionDB)
            } catch is MultipleHouseholdMembershipsError {
                req.logger.critical("household_members: pessoa com mais de uma filiação; índice de uma casa por pessoa ausente?")
                throw Abort(.internalServerError)
            }
            guard let membership = found else {
                return try Self.forbiddenResponse()
            }
```

Em `resolveHouseholdSummary`, a mesma consulta vira `try await Self.membership(of: userID, on: transactionDB)` (o erro sobe; o login responde 500, o que só acontece sem o índice).

Em `HouseholdController.create`, `existingMembership` passa a vir de `HouseholdContextMiddleware.membership(of: userID, on: transactionDB)`. Em `DeviceController.register`, o `if let membership = try await HouseholdMember.query(...).first()` da Task 2 do plano de push vira `if let membership = try await HouseholdContextMiddleware.membership(of: userID, on: transactionDB)`, e o comentário "A resolução de casa é a mesma de `HouseholdContextMiddleware.respond`" passa a citar o helper.

Em `Household.swift`, o comentário de `HouseholdMember` passa a dizer que a unicidade de casa por pessoa vem do índice `household_members_one_household_per_user` (`AddOneHouseholdPerUser`, A5), não do 409 de `create`.

- [ ] **Step 4: Rodar e ver passar**

Run: `cd backend && swift test --filter OneHouseholdPerUserTests`
Expected: `Executed 3 tests, with 0 failures`.
Run (da raiz do worktree; percorre as seis linhas depois de cada `HouseholdMember.query` e acusa o bloco que termina em `.first()` filtrando por usuário sem filtrar por casa):

```bash
awk '/HouseholdMember\.query/ { start = FILENAME ":" FNR; u = 0; h = 0; n = 7 }
     n > 0 { if (/user\.\$id ==/) u = 1; if (/household\.\$id ==/) h = 1
             if (/\.first\(\)/) { if (u && !h) print "SOLTO " start; n = 0 } else n-- }' \
  $(grep -rl 'HouseholdMember.query' backend/Sources)
echo "fim-first: $?"
```

Expected: só `fim-first: 0`, nenhuma linha `SOLTO`. Na `main` de hoje, o mesmo comando acusa exatamente os três pontos que esta tarefa corrige (`respond`, `resolveHouseholdSummary` e `create`), o que prova que ele enxerga o padrão. Depois, a conferência à mão, porque o `awk` só olha seis linhas: `grep -rn -B6 '\.first()' backend/Sources | grep 'HouseholdMember.query'` lista cada consulta de `household_members` que termina em `.first()`; abra cada uma e confira que filtra por casa (`\.$household.$id ==`) ou por id de membro. O helper `membership(of:on:)` usa `.limit(2).all()` e não aparece.
Run: `cd backend && swift test`
Expected: `Executed N tests, with 0 failures`.

- [ ] **Step 5: Commit**

```bash
git add backend/Sources/App/Migrations/AddOneHouseholdPerUser.swift backend/Sources/App/configure.swift backend/Sources/App/Middleware/HouseholdContextMiddleware.swift backend/Sources/App/Controllers/HouseholdController.swift backend/Sources/App/Controllers/DeviceController.swift backend/Sources/App/Models/Household.swift backend/Tests/AppTests/OneHouseholdPerUserTests.swift
git commit -F- <<'EOF'
fix(casa): o banco passa a garantir uma casa por pessoa

Em linguagem simples: o sistema deixa de aceitar a mesma pessoa em duas casas, e cada pedido sempre enxerga a casa certa, em vez de uma escolhida ao acaso.

Migração AddOneHouseholdPerUser cria índice único em household_members.user_id e, se já
houver duplicata, se recusa sem apagar nada (bloco DO, mensagem sem ids). A resolução de
casa do middleware, do resumo de sessão, de create e do registro de aparelho passa por
HouseholdContextMiddleware.membership(of:on:), que falha fechada com duas linhas. Achado A5.

<linhas de autoria indicadas pelo harness da sessão executora>
EOF
```

---

### Task 2: `join` e `create` recusam quem já tem casa, inclusive em corrida (A5)

**Files:**
- Modify: `backend/Sources/App/Controllers/HouseholdController.swift` (`create`, `join`, helpers privados novos; comentário do topo do tipo)
- Modify: `Shared/Sources/FridgeMagnetShared/APIError.swift` (só o comentário de `alreadyMember`)
- Test: `backend/Tests/AppTests/OneHouseholdPerUserTests.swift`

**Interfaces:**
- Consumes: `HouseholdContextMiddleware.membership(of:on:)` e os helpers de teste (Task 1); a segunda leitura do convite e `MemberRole(knownRawValue:)` em `join` (plano de convites).
- Produces:
  - `POST /api/v1/households/join` responde 409 `APIErrorResponse(code: .alreadyMember, message: "Você já pertence a uma casa.")` para quem já tem filiação em **outra** casa, antes de qualquer escrita; a mesma casa segue no 200 idempotente.
  - `join` com a casa apagada no meio do caminho (`Household.find` ou `lockHouseholdRow` nulos) responde 410 `inviteExpired`, "Este convite expirou.".
  - `create` e `join` traduzem violação de restrição na gravação da filiação em 409 `alreadyMember`, fora da transação.
  - Helpers privados em `HouseholdController`: `static func alreadyMemberResponse() throws -> Response`; `static func saveMembership(_ member: HouseholdMember, on database: any Database) async throws` (lança `AlreadyInAHouseholdError` em `isConstraintFailure`); `struct AlreadyInAHouseholdError: Error`; `static func alreadyInThisHouseholdResponse(household: Household, membership: HouseholdMember, on database: any Database) async throws -> Response` (o 200 idempotente de hoje, extraído).

- [ ] **Step 1: Escrever os testes que falham**

Em `OneHouseholdPerUserTests`, seção `// MARK: join e create (A5)`:

```swift
    func testMemberOfOneHouseholdCannotJoinAnother() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let houseA = try await Self.createdHousehold(app: app, bearer: ana.token, name: "Casa A")
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            let houseB = try await Self.createdHousehold(app: app, bearer: bruno.token, name: "Casa B")
            let codeB = try await Self.postInvite(app: app, bearer: bruno.token)

            let attempt = try await Self.postJoin(app: app, bearer: ana.token, code: codeB)

            XCTAssertEqual(attempt.status, .conflict)
            XCTAssertEqual(attempt.error?.code, .alreadyMember)
            XCTAssertEqual(attempt.error?.message, "Você já pertence a uma casa.", "mesma resposta de criar casa")
            let anaNow = try await Self.getCurrent(app: app, bearer: ana.token)
            XCTAssertEqual(anaNow.dto?.id, houseA.id, "Ana continua só na casa A")
            let brunoNow = try await Self.getCurrent(app: app, bearer: bruno.token)
            XCTAssertEqual(brunoNow.dto?.id, houseB.id)
            XCTAssertEqual(brunoNow.dto?.memberCount, 1, "a casa B não ganhou ninguém")
        }
    }

    func testSameUserJoiningTwoHouseholdsAtOnceEndsInExactlyOne() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            _ = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa A")
            let codeA = try await Self.postInvite(app: app, bearer: ana.token)
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            _ = try await Self.postHousehold(app: app, bearer: bruno.token, name: "Casa B")
            let codeB = try await Self.postInvite(app: app, bearer: bruno.token)

            for round in 0..<5 {
                let carla = try await Self.makeUserAndToken(app: app, displayName: "Carla \(round)")
                async let intoA = Self.postJoin(app: app, bearer: carla.token, code: codeA)
                async let intoB = Self.postJoin(app: app, bearer: carla.token, code: codeB)
                let (resultA, resultB) = try await (intoA, intoB)

                let statuses = [resultA.status, resultB.status]
                XCTAssertEqual(statuses.filter { $0 == .ok }.count, 1, "rodada \(round): uma entrada só")
                XCTAssertEqual(statuses.filter { $0 == .conflict }.count, 1, "rodada \(round): a outra é recusada, nunca 500")
                XCTAssertEqual([resultA.error?.code, resultB.error?.code].compactMap { $0 }, [.alreadyMember])
                let current = try await Self.getCurrent(app: app, bearer: carla.token)
                let winner = resultA.status == .ok ? resultA.dto?.id : resultB.dto?.id
                XCTAssertEqual(current.dto?.id, winner, "rodada \(round): a casa resolvida é a que aceitou")
            }
            let countA = try await Self.getCurrent(app: app, bearer: ana.token).dto?.memberCount ?? 0
            let countB = try await Self.getCurrent(app: app, bearer: bruno.token).dto?.memberCount ?? 0
            XCTAssertEqual(countA + countB, 2 + 5, "cada Carla entrou em exatamente uma casa")
        }
    }

    func testSameUserCreatingAndJoiningAtOnceEndsInExactlyOne() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            _ = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa A")
            let codeA = try await Self.postInvite(app: app, bearer: ana.token)

            for round in 0..<5 {
                let carla = try await Self.makeUserAndToken(app: app, displayName: "Carla \(round)")
                async let creating = Self.postHousehold(app: app, bearer: carla.token, name: "Casa da Carla \(round)")
                async let joining = Self.postJoin(app: app, bearer: carla.token, code: codeA)
                let (created, joined) = try await (creating, joining)

                let successes = [created.status == .created, joined.status == .ok].filter { $0 }.count
                XCTAssertEqual(successes, 1, "rodada \(round): criar ou entrar, nunca os dois")
                let refusal = created.status == .created ? joined : created
                XCTAssertEqual(refusal.status, .conflict, "rodada \(round): nunca 500")
                XCTAssertEqual(refusal.error?.code, .alreadyMember)
                let current = try await Self.getCurrent(app: app, bearer: carla.token)
                XCTAssertEqual(current.status, .ok)
            }
        }
    }

    func testSameUserCreatingTwiceAtOnceEndsInExactlyOne() async throws {
        try await TestSupport.withApp { app in
            for round in 0..<5 {
                let carla = try await Self.makeUserAndToken(app: app, displayName: "Carla \(round)")
                async let first = Self.postHousehold(app: app, bearer: carla.token, name: "Primeira \(round)")
                async let second = Self.postHousehold(app: app, bearer: carla.token, name: "Segunda \(round)")
                let (one, two) = try await (first, second)

                XCTAssertEqual([one.status.code, two.status.code].sorted(), [201, 409], "rodada \(round)")
                XCTAssertEqual([one.error?.code, two.error?.code].compactMap { $0 }, [.alreadyMember])
                let current = try await Self.getCurrent(app: app, bearer: carla.token)
                let winner = one.status == .created ? one.dto?.id : two.dto?.id
                XCTAssertEqual(current.dto?.id, winner)
            }
        }
    }

    /// A8 — o `join` parado na trava da casa enquanto o último membro a apaga. A trava e a
    /// exclusão são feitas numa conexão separada do papel de runtime, para a ordem ser
    /// determinística: o `join` só segue depois do COMMIT, a trava volta nula e a resposta é
    /// 410, nunca 500 nem uma filiação numa casa que sumiu. A exclusão aqui é SQL direto de
    /// propósito: o que este teste prova é o `join`, não a rota de saída (Task 4).
    func testJoinWaitingOnLockWhenHouseholdIsDeletedGetsGone() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            let house = try await Self.createdHousehold(app: app, bearer: admin.token, name: "Casa que some")
            let code = try await Self.postInvite(app: app, bearer: admin.token)
            let joiner = try await Self.makeUserAndToken(app: app, displayName: "Chegando")

            let joining = try await TestSupport.withAppRoleConnection(app: app, householdID: house.id, userID: admin.id) { sql in
                try await sql.raw("SELECT id FROM households WHERE id = \(bind: house.id) FOR UPDATE").run()
                let task = Task { try await Self.postJoin(app: app, bearer: joiner.token, code: code) }
                try await Self.waitUntilAnotherConnectionWaitsOnALock(sql)
                try await sql.raw("DELETE FROM households WHERE id = \(bind: house.id)").run()
                return task
            }
            let joined = try await joining.value

            XCTAssertEqual(joined.status, .gone, "a casa sumiu enquanto o join esperava: o convite morreu com ela")
            XCTAssertEqual(joined.error?.code, .inviteExpired)
            let joinerNow = try await Self.getCurrent(app: app, bearer: joiner.token)
            XCTAssertEqual(joinerNow.status, .forbidden, "ninguém fica numa casa apagada")
        }
    }
```

Helper privado novo no mesmo arquivo:

```swift
    /// Espera, por até 5 s, outra conexão ficar bloqueada numa trava. A suíte roda em série
    /// (`swift test` sem `--parallel`), então a única outra conexão esperando é a do teste.
    private static func waitUntilAnotherConnectionWaitsOnALock(_ sql: any SQLDatabase) async throws {
        struct NobodyWaitedOnTheLock: Error {}
        for _ in 0..<100 {
            let row = try await sql.raw(
                "SELECT count(*) AS n FROM pg_locks WHERE NOT granted AND pid <> pg_backend_pid()"
            ).first()
            if try (row?.decode(column: "n", as: Int.self) ?? 0) > 0 { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw NobodyWaitedOnTheLock()
    }
```

O teste de hoje `InviteTests.testJoinWithCodeOfExistingMemberReturnsOkWithoutDuplicateRow` continua valendo (o 200 idempotente na mesma casa) e é a guarda do outro lado.

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd backend && swift test --filter 'OneHouseholdPerUserTests/testS|OneHouseholdPerUserTests/testMember|OneHouseholdPerUserTests/testJoinWaiting'`
Expected:
- `testMemberOfOneHouseholdCannotJoinAnother` falha com `("500 Internal Server Error") is not equal to ("409 Conflict")`: o índice da Task 1 recusa a gravação, que ainda não é traduzida;
- os três de corrida falham com algum 500 (`nunca 500`) na rodada em que o índice barra a segunda gravação;
- `testJoinWaitingOnLockWhenHouseholdIsDeletedGetsGone` falha com `("500 Internal Server Error") is not equal to ("410 Gone")`: hoje a trava nula vira `Abort(.internalServerError)`. Se falhar com `NobodyWaitedOnTheLock`, o `join` não chegou à trava: pare e relate, porque a ordem do `join` não é a que este plano supõe.

- [ ] **Step 3: Implementar**

Em `join`, a forma final, sobre o que os planos anteriores deixaram (a segunda leitura do convite e o `knownRawValue` ficam como estão; o 404/410 do convite inválido ou vencido não muda):

```swift
        do {
            return try await req.db.transaction { transactionDB in
                guard let sql = transactionDB as? SQLDatabase else {
                    fatalError("HouseholdController.join exige um SQLDatabase (FluentSQL escape hatch)")
                }
                try await HouseholdContextMiddleware.applyCurrentUserContext(userID: userID, on: transactionDB)

                // A5: a filiação atual da pessoa, em qualquer casa (decisão do Joel de
                // 29/11/2026, item 1: quem já tem casa não entra em outra).
                let currentMembership = try await HouseholdContextMiddleware.membership(of: userID, on: transactionDB)

                guard let householdID = try await Self.resolveInviteHouseholdID(code: normalizedCode, on: sql) else {
                    // (404 inviteInvalid / 410 inviteExpired — bloco de hoje, sem mudança)
                }

                if let currentMembership, currentMembership.$household.id != householdID {
                    return try Self.alreadyMemberResponse()
                }

                try await HouseholdContextMiddleware.applyCurrentHouseholdContext(householdID: householdID, on: transactionDB)

                // A8: a casa pode ter sido apagada entre a resolução do código e aqui.
                guard let household = try await Household.find(householdID, on: transactionDB) else {
                    return try Self.errorResponse(code: .inviteExpired, message: "Este convite expirou.", status: .gone)
                }

                if let currentMembership {
                    return try await Self.alreadyInThisHouseholdResponse(
                        household: household, membership: currentMembership, on: transactionDB
                    )
                }

                // (comentário de hoje sobre o lock do cap de 10)
                guard try await Self.lockHouseholdRow(householdID: householdID, on: sql) != nil else {
                    // A8: apagada pelo último membro enquanto este join esperava a trava.
                    return try Self.errorResponse(code: .inviteExpired, message: "Este convite expirou.", status: .gone)
                }

                // (segunda leitura do convite — plano de convites, Task 3, sem mudança)

                // A5/B9: a filiação de novo, já com a trava. Outro join da mesma pessoa para
                // esta casa que terminou enquanto este esperava aparece aqui (200 idempotente);
                // um para outra casa não pega esta trava, e quem o barra é o índice, na gravação.
                if let raced = try await HouseholdContextMiddleware.membership(of: userID, on: transactionDB) {
                    guard raced.$household.id == householdID else { return try Self.alreadyMemberResponse() }
                    return try await Self.alreadyInThisHouseholdResponse(household: household, membership: raced, on: transactionDB)
                }

                // (contagem e householdFull de hoje, sem mudança)

                let member = HouseholdMember(householdID: householdID, userID: userID, role: MemberRole.adulto.rawValue)
                try await Self.saveMembership(member, on: transactionDB)

                // (HouseholdDTO de hoje, 200)
            }
        } catch is AlreadyInAHouseholdError {
            // A5: o índice barrou a segunda filiação (outra casa, ao mesmo tempo). Fora da
            // transação de propósito: ela já foi desfeita quando o erro chegou aqui.
            return try Self.alreadyMemberResponse()
        }
```

A consulta "já é membro desta casa" de hoje (`filter(household).filter(user).first()`) sai: `currentMembership` cobre o mesmo caso.

Em `create`: o `return try Self.errorResponse(code: .alreadyMember, ...)` passa a `return try Self.alreadyMemberResponse()`, `try await member.save(on: transactionDB)` passa a `try await Self.saveMembership(member, on: transactionDB)`, e o `return try await req.db.transaction { ... }` fica dentro do mesmo `do { } catch is AlreadyInAHouseholdError { return try Self.alreadyMemberResponse() }` (o `ROLLBACK` leva a linha de `households` gravada antes).

Helpers privados novos, junto de `errorResponse`:

```swift
    /// A5 — a mesma resposta de `create` e `join` para quem já tem casa (decisão do Joel de
    /// 29/11/2026, item 1).
    private static func alreadyMemberResponse() throws -> Response {
        try Self.errorResponse(code: .alreadyMember, message: "Você já pertence a uma casa.", status: .conflict)
    }

    /// Grava a filiação. Violação de restrição aqui é sempre a segunda casa da mesma pessoa
    /// (índice de `AddOneHouseholdPerUser`), porque a mesma casa já foi conferida sob a trava;
    /// vira `AlreadyInAHouseholdError` para quem chama responder 409 fora da transação.
    private static func saveMembership(_ member: HouseholdMember, on database: any Database) async throws {
        do {
            try await member.save(on: database)
        } catch let error as any DatabaseError where error.isConstraintFailure {
            throw AlreadyInAHouseholdError()
        }
    }
```

`struct AlreadyInAHouseholdError: Error {}` privado ao arquivo; `alreadyInThisHouseholdResponse` é o bloco do 200 idempotente de hoje (contagem de membros da casa + `HouseholdDTO` com `MemberRole(knownRawValue: membership.role) ?? .adulto`).

Comentário do topo do tipo: acrescentar que `create` e `join` recusam quem já pertence a uma casa (A5), com o banco como última garantia.

`APIError.swift`: o comentário de `APIErrorCode.alreadyMember` passa a citar as duas rotas: "`POST /api/v1/households` e `POST /api/v1/households/join` quando o usuário já pertence a uma casa (409) — plano 01-02; `join` desde o achado A5 (decisão do Joel de 29/11/2026, item 1)." O caso em si não muda.

- [ ] **Step 4: Rodar e ver passar**

Run: `cd backend && swift test --filter OneHouseholdPerUserTests`
Expected: `Executed 8 tests, with 0 failures`.
Run: `cd backend && swift test --filter InviteTests && swift test --filter MembershipTests && swift test --filter HouseholdControllerTests`
Expected: as três com `0 failures` (em especial `testJoinWithCodeOfExistingMemberReturnsOkWithoutDuplicateRow`, `testCreateHouseholdWhenAlreadyMemberIsRejectedWithConflict` e as corridas do plano de convites).
Run: `cd backend && swift test`
Expected: `Executed N tests, with 0 failures`.

- [ ] **Step 5: Commit**

```bash
git add backend/Sources/App/Controllers/HouseholdController.swift Shared/Sources/FridgeMagnetShared/APIError.swift backend/Tests/AppTests/OneHouseholdPerUserTests.swift
git commit -F- <<'EOF'
fix(casa): quem já tem casa não entra em outra

Em linguagem simples: quem já mora numa casa no aplicativo não consegue mais entrar em outra com um código de convite, nem tocando duas vezes em aparelhos diferentes ao mesmo tempo.

join recusa filiação em outra casa com o mesmo 409 alreadyMember de create, relê a filiação
depois da trava e traduz a violação do índice de uma casa por pessoa em 409 fora da
transação (create também). Casa apagada no meio do join, inclusive com o join parado na
trava, vira 410, não 500 (teste determinístico com a trava segura em outra conexão). O
comentário de alreadyMember no pacote compartilhado passa a citar join. Achado A5.

<linhas de autoria indicadas pelo harness da sessão executora>
EOF
```

---

### Task 3: Armazenamento apaga em lotes e não engole falha (A8)

**Files:**
- Modify: `backend/Sources/App/Storage/ObjectStorageClient.swift` (documentação de `deleteObjects` no protocolo; `SotoS3ObjectStorageClient.deleteObjects`; tipo de erro novo)
- Create: `backend/Tests/AppTests/ObjectStorageClientTests.swift`

**Interfaces:**
- Produces:
  - `struct ObjectStorageDeleteError: Error { let failedCount: Int }`, interno, sem chave nenhuma dentro.
  - `static let maxKeysPerDeleteRequest = 1000` e `static func deleteBatches(_ keys: [String]) -> [[String]]` em `SotoS3ObjectStorageClient`.
  - Contrato de `ObjectStorageClient.deleteObjects(keys:)`: só volta sem erro quando **todas** as chaves foram apagadas (ou já não existiam); qualquer outra coisa lança. A Task 4 depende disso.

- [ ] **Step 1: Escrever o teste que falha**

```swift
@testable import App
import XCTest

final class ObjectStorageClientTests: XCTestCase {
    /// A API S3 aceita no máximo 1000 chaves por pedido de remoção em lote. Uma casa com mais
    /// fotos que isso não pode virar um pedido recusado inteiro (A8).
    func testDeleteBatchesSplitAtTheStorageLimitKeepingOrder() {
        let keys = (0..<2501).map { "households/x/recados/y/\($0).jpg" }

        let batches = SotoS3ObjectStorageClient.deleteBatches(keys)

        XCTAssertEqual(SotoS3ObjectStorageClient.maxKeysPerDeleteRequest, 1000)
        XCTAssertEqual(batches.map(\.count), [1000, 1000, 501])
        XCTAssertEqual(batches.flatMap { $0 }, keys, "nenhuma chave some nem troca de ordem")
        XCTAssertEqual(SotoS3ObjectStorageClient.deleteBatches(Array(keys.prefix(1000))).count, 1)
        XCTAssertTrue(SotoS3ObjectStorageClient.deleteBatches([]).isEmpty, "lista vazia não vira pedido")
    }
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd backend && swift test --filter ObjectStorageClientTests`
Expected: falha de compilação: `type 'SotoS3ObjectStorageClient' has no member 'deleteBatches'`.

- [ ] **Step 3: Implementar**

`SotoS3ObjectStorageClient.deleteObjects` passa a percorrer `Self.deleteBatches(keys)` e, para cada lote, chamar `s3.deleteObjects(bucket: bucketName, delete: S3.Delete(objects: batch.map { S3.ObjectIdentifier(key: $0) }, quiet: true))`. Com `quiet: true` a resposta só lista as falhas. Se `output.errors` vier não vazio, lança `ObjectStorageDeleteError(failedCount: errors.count)` sem olhar as chaves. Os nomes `S3.Delete(objects:quiet:)` e `DeleteObjectsOutput.errors` são os do pacote resolvido (`backend/.build/checkouts/soto/Sources/Soto/Services/S3/S3_shapes.swift`, `struct Delete` e `struct DeleteObjectsOutput`). Se o executor achar outra assinatura no worktree, ajusta ao que achar e relata. `deleteBatches` é um `stride` de `maxKeysPerDeleteRequest` sobre o array. Lista vazia continua sem chamada de rede (comportamento de hoje, que `destroy` usa).

Comentário de `deleteObjects` no protocolo: "Só volta sem erro quando todas as chaves foram apagadas ou já não existiam; falha parcial lança. Nunca registrar as chaves em log."

`NoopObjectStorageClient` fica como está.

- [ ] **Step 4: Rodar e ver passar**

Run: `cd backend && swift test --filter ObjectStorageClientTests`
Expected: `Executed 1 test, with 0 failures`.
Run: `cd backend && swift test`
Expected: `Executed N tests, with 0 failures` (os testes de foto usam o duplo e não mudam).

- [ ] **Step 5: Commit**

```bash
git add backend/Sources/App/Storage/ObjectStorageClient.swift backend/Tests/AppTests/ObjectStorageClientTests.swift
git commit -F- <<'EOF'
fix(fotos): apagar fotos em lote não esconde mais falha nem passa do limite

Em linguagem simples: quando o sistema apaga muitas fotos de uma vez, ele divide o pedido em partes que o serviço de arquivos aceita e avisa se alguma foto não foi apagada, em vez de seguir como se tudo tivesse dado certo.

SotoS3ObjectStorageClient.deleteObjects divide em lotes de 1000 chaves (limite da API S3)
e lança ObjectStorageDeleteError(failedCount:) quando a resposta traz falhas por chave.
Prepara a exclusão da casa do achado A8.

<linhas de autoria indicadas pelo harness da sessão executora>
EOF
```

---

### Task 4: Último membro sai e a casa é apagada, com confirmação (A8)

**Files:**
- Modify: `Shared/Sources/FridgeMagnetShared/HouseholdDTO.swift` (`LeaveHouseholdRequest`, depois de `JoinHouseholdRequest`)
- Modify: `Shared/Sources/FridgeMagnetShared/APIError.swift` (caso novo no fim de `APIErrorCode`, como estiver no worktree)
- Modify: `backend/Sources/App/Controllers/HouseholdController.swift` (`leaveHousehold`; helpers novos `leaveConfirmedHouseholdID` e `deleteHousehold`)
- Modify: `backend/Tests/AppTests/RecadoPhotoTests.swift` (`FakeObjectStorageClient.failNextDelete()`)
- Modify: `backend/Tests/AppTests/MembershipTests.swift` (`testLastAdminCannotLeave` e `testConcurrentLastTwoAdminsLeavingLeavesExactlyOneAdmin`)
- Create: `backend/Tests/AppTests/HouseholdDeletionTests.swift`

**Interfaces:**
- Consumes: `ObjectStorageDeleteError` e o contrato de `deleteObjects` (Task 3); `lockHouseholdRow`, `wouldLeaveHouseholdWithoutAdmin` e o apagamento de `DeviceToken` em `leaveHousehold` (plano de push, Task 3); `FakeObjectStorageClient` (`markUploaded`, `deletedKeys`).
- Produces:
  - `public struct LeaveHouseholdRequest: Codable, Sendable { public var confirmsDeletionOfHouseholdID: UUID; public init(confirmsDeletionOfHouseholdID: UUID) }`. O campo é obrigatório: o corpo só existe quando há confirmação. A Task 7 consome.
  - `APIErrorCode.householdDeletionNotConfirmed`: `DELETE .../membership` (409) de quem é o único membro sem a confirmação no corpo, ou com a confirmação de outra casa. A Task 7 consome.
  - `DELETE /api/v1/households/current/membership`:
    - **204:** saiu, ou a casa foi apagada (único membro com a confirmação da própria casa);
    - **409:** `householdDeletionNotConfirmed` (único membro sem confirmação, ou com o id de outra casa) ou `lastAdmin` (único admin com outros membros, mensagem de hoje);
    - **403** `forbidden`: removido ou casa apagada enquanto esperava a trava;
    - **503** `internalError`, "Não foi possível apagar a casa agora. Tente de novo.": o armazenamento falhou; nenhuma linha foi apagada no banco (com mais de 1000 fotos, parte dos arquivos pode já ter saído);
    - **500:** o `DELETE` em `households` falhou depois das fotos (por exemplo, impasse com escrita concorrente do próprio dono); as linhas ficam e a nova tentativa termina;
    - **400:** corpo malformado.
  - `FakeObjectStorageClient.failNextDelete()` (teste): a próxima chamada a `deleteObjects` lança `ObjectStorageDeleteError(failedCount: keys.count)` sem registrar nada.

- [ ] **Step 1: Escrever os testes que falham**

`FakeObjectStorageClient` ganha `private var shouldFailNextDelete = false`, `func failNextDelete() { shouldFailNextDelete = true }` e, no começo de `deleteObjects`, `if shouldFailNextDelete { shouldFailNextDelete = false; throw ObjectStorageDeleteError(failedCount: keys.count) }`.

`MembershipTests.testLastAdminCannotLeave`: a primeira tentativa (sozinho, sem corpo) passa a esperar `.conflict` com `attempt.error?.code == .householdDeletionNotConfirmed`. Depois do `joinAsAdulto` e **antes** do `patchMemberRole`, entra uma tentativa nova que espera `.conflict` com `.lastAdmin`: o caso real "único admin com outros membros", que continua barrado. O fim (promovido, sai com 204) fica igual.

`MembershipTests.testConcurrentLastTwoAdminsLeavingLeavesExactlyOneAdmin` é reescrito. Com a regra nova, o segundo a pegar a trava relê os membros, se encontra sozinho e, sem corpo, recebe 409 `householdDeletionNotConfirmed`: o teste de hoje (`errorCodes == [.lastAdmin]`) falharia sempre. O preparo (dois admins na mesma casa) e as duas saídas em paralelo ficam; as asserções passam a ser:

```swift
            let statuses = [raceA.status, raceB.status]
            XCTAssertEqual(statuses.filter { $0 == .noContent }.count, 1, "exatamente uma das duas saídas concorrentes deve ter sucesso, nunca duas")
            XCTAssertEqual(statuses.filter { $0 == .conflict }.count, 1)

            // Quem pegou a trava depois já está sozinho: o servidor pede a confirmação de
            // apagar a casa (A8), e o app reabre o diálogo de apagar. Nunca dois 204.
            let errorCodes = [raceA.error?.code, raceB.error?.code].compactMap { $0 }
            XCTAssertEqual(errorCodes, [.householdDeletionNotConfirmed])

            // Quem ficou continua admin e sozinho — a casa nunca ficou sem admin.
            let stayedBearer = raceA.status == .conflict ? adminA.token : adminB.token
            let remaining = try await Self.getMembers(app: app, bearer: stayedBearer)
            XCTAssertEqual(remaining.dtos?.count, 1)
            XCTAssertEqual(remaining.dtos?.first?.role, .admin)
```

O comentário `///` do teste, se houver, e o do topo da classe passam a dizer que a corrida termina em um 204 e um pedido de confirmação de apagar.

`backend/Tests/AppTests/HouseholdDeletionTests.swift`. Helpers privados no molde de `MembershipTests` e `RecadoPhotoTests`:
- `makeUserAndToken`;
- `postHousehold(...) -> HouseholdDTO`;
- `postInvite(...) -> String`;
- `postJoin(...) -> (status, dto, error)`;
- `getCurrent(...) -> (status, dto)`;
- `leave(app:bearer:confirmingDeletionOf: UUID?) -> (status, error)`: `nil` manda sem corpo, senão `LeaveHouseholdRequest(confirmsDeletionOfHouseholdID:)`;
- `leaveWithRawBody(app:bearer:json: [String: String]) -> HTTPStatus`;
- `postRecado(app:bearer:request: CreateRecadoRequest) -> RecadoDTO`;
- `postComment(app:bearer:recadoID:text:mentionedUserIDs:)`;
- `putReaction(app:bearer:recadoID:kind:)`;
- `postDevice(app:bearer:apnsToken:)`;
- `uploadPhotos(app:bearer:recadoID:fake:count:) -> [String]` (presign, `markUploaded`, confirm; igual a `RecadoPhotoTests.uploadAndConfirmPhotos`);
- `rowCount(app:table:householdID:) -> Int`, abaixo.

```swift
    /// Linhas de `table` daquela casa, lidas pelo papel de runtime com o contexto da casa (a
    /// mesma RLS das rotas). `households` filtra por `id`; as demais, por `household_id`.
    private static func rowCount(app: Application, table: String, householdID: UUID) async throws -> Int {
        let column = table == "households" ? "id" : "household_id"
        return try await TestSupport.withAppRoleConnection(app: app, householdID: householdID) { sql in
            let row = try await sql.raw(
                "SELECT count(*) AS n FROM \(unsafeRaw: table) WHERE \(unsafeRaw: column) = \(bind: householdID)"
            ).first()
            return try row?.decode(column: "n", as: Int.self) ?? -1
        }
    }

    private static let householdTables = [
        "households", "household_members", "household_invites", "device_tokens",
        "recados", "recado_photos", "recado_comments", "recado_reactions", "recado_mentions",
    ]

    /// A lista acima é conferida contra o esquema real: toda tabela com `household_id` tem de
    /// estar nela, e toda chave estrangeira para `households` tem de ser em cascata. Uma
    /// tabela nova com dado da casa faz este teste falhar até entrar na lista (e na
    /// contagem), em vez de escapar dele. Lido pelo dono, que enxerga o catálogo inteiro.
    private static func assertHouseholdTablesMatchSchema(app: Application) async throws {
        let sql = try XCTUnwrap(app.db(.owner) as? any SQLDatabase)
        let columnRows = try await sql.raw("""
            SELECT table_name AS t FROM information_schema.columns
            WHERE table_schema = 'public' AND column_name = 'household_id'
            """).all()
        let withHouseholdID = Set(try columnRows.map { try $0.decode(column: "t", as: String.self) })
        XCTAssertEqual(
            withHouseholdID.union(["households"]), Set(Self.householdTables),
            "tabela com household_id fora da lista: acrescente-a e confira a cascata"
        )

        let foreignKeyRows = try await sql.raw("""
            SELECT conrelid::regclass::text AS t, confdeltype::text AS action FROM pg_constraint
            WHERE contype = 'f' AND confrelid = 'households'::regclass
            """).all()
        let notCascading = try foreignKeyRows
            .filter { try $0.decode(column: "action", as: String.self) != "c" }
            .map { try $0.decode(column: "t", as: String.self) }
        XCTAssertEqual(notCascading, [], "toda referência a households é ON DELETE CASCADE")
        let referencing = Set(try foreignKeyRows.map { try $0.decode(column: "t", as: String.self) })
        XCTAssertEqual(referencing, withHouseholdID, "cada household_id é chave estrangeira para households")
    }
```

Antes de escrever, confira no worktree que os dois planos anteriores não criaram tabela nova com `household_id`: `grep -rn '"household_id"' backend/Sources/App/Migrations` deve listar só as oito tabelas filhas da lista (e a linha do `unique(on: "household_id", "user_id")` de `household_members`). Se aparecer outra, acrescente-a à lista e relate.

Testes:

```swift
    func testSoleMemberLeavingWithoutConfirmationKeepsHousehold() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let house = try await Self.postHousehold(app: app, bearer: ana.token)

            let withoutBody = try await Self.leave(app: app, bearer: ana.token, confirmingDeletionOf: nil)

            XCTAssertEqual(withoutBody.status, .conflict)
            XCTAssertEqual(withoutBody.error?.code, .householdDeletionNotConfirmed)
            let current = try await Self.getCurrent(app: app, bearer: ana.token)
            XCTAssertEqual(current.dto?.id, house.id, "sem confirmação explícita, nada é apagado")
        }
    }

    /// A confirmação nomeia a casa que a pessoa viu no diálogo. Cenário real: a aba Casa do Mac
    /// ficou parada mostrando a casa 1; no iPhone a pessoa apagou a casa 1 e criou a casa 2. A
    /// confirmação vinda do Mac, com o id da casa 1, não pode apagar a casa 2.
    func testConfirmationForAnotherHouseholdDeletesNothing() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let first = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa 1")
            let deleted = try await Self.leave(app: app, bearer: ana.token, confirmingDeletionOf: first.id)
            XCTAssertEqual(deleted.status, .noContent)
            let second = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa 2")
            _ = try await Self.postRecado(app: app, bearer: ana.token, request: CreateRecadoRequest(text: "recado da casa 2"))

            let stale = try await Self.leave(app: app, bearer: ana.token, confirmingDeletionOf: first.id)

            XCTAssertEqual(stale.status, .conflict)
            XCTAssertEqual(stale.error?.code, .householdDeletionNotConfirmed, "o app recarrega e mostra a casa de agora")
            let current = try await Self.getCurrent(app: app, bearer: ana.token)
            XCTAssertEqual(current.dto?.id, second.id, "a casa 2, que a pessoa não viu no diálogo, fica")
            let recados = try await Self.rowCount(app: app, table: "recados", householdID: second.id)
            XCTAssertEqual(recados, 1, "nada da casa 2 é apagado")
        }
    }

    func testMalformedLeaveBodyIsRejectedAndDeletesNothing() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let house = try await Self.postHousehold(app: app, bearer: ana.token)

            let notAnID = try await Self.leaveWithRawBody(app: app, bearer: ana.token, json: ["confirmsDeletionOfHouseholdID": "sim"])
            let missingField = try await Self.leaveWithRawBody(app: app, bearer: ana.token, json: ["confirmsHouseholdDeletion": "true"])

            XCTAssertEqual(notAnID, .badRequest)
            XCTAssertEqual(missingField, .badRequest, "corpo presente sem o id não é confirmação nem saída comum")
            let current = try await Self.getCurrent(app: app, bearer: ana.token)
            XCTAssertEqual(current.dto?.id, house.id)
        }
    }

    /// Decisão do Joel de 29/11/2026 (item 2): sozinho, com confirmação, a saída apaga a casa
    /// e tudo o que há nela — linhas de todas as tabelas da casa e as fotos no armazenamento.
    func testSoleMemberConfirmingDeletesHouseholdAndEverythingInIt() async throws {
        try await TestSupport.withApp { app in
            let fake = FakeObjectStorageClient()
            app.objectStorageClient = fake
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let house = try await Self.postHousehold(app: app, bearer: ana.token)
            _ = try await Self.postInvite(app: app, bearer: ana.token)
            try await Self.postDevice(app: app, bearer: ana.token, apnsToken: "device-token-casa-apagada")
            let recado = try await Self.postRecado(app: app, bearer: ana.token, request: CreateRecadoRequest(
                text: "Consulta da vó na quinta",
                mentionedUserIDs: [ana.id],
                eventAt: Date().addingTimeInterval(2 * 24 * 3600),
                remindOffsetSeconds: ReminderOffset.fifteenMinutes.rawValue
            ))
            try await Self.postComment(app: app, bearer: ana.token, recadoID: recado.id, text: "anotado", mentionedUserIDs: [ana.id])
            try await Self.putReaction(app: app, bearer: ana.token, recadoID: recado.id, kind: .love)
            let photoKeys = try await Self.uploadPhotos(app: app, bearer: ana.token, recadoID: recado.id, fake: fake, count: 2)

            try await Self.assertHouseholdTablesMatchSchema(app: app)
            for table in Self.householdTables {
                let before = try await Self.rowCount(app: app, table: table, householdID: house.id)
                XCTAssertGreaterThan(before, 0, "controle: \(table) tem linha antes da exclusão")
            }

            let result = try await Self.leave(app: app, bearer: ana.token, confirmingDeletionOf: house.id)

            XCTAssertEqual(result.status, .noContent)
            for table in Self.householdTables {
                let after = try await Self.rowCount(app: app, table: table, householdID: house.id)
                XCTAssertEqual(after, 0, "\(table) não guarda nada da casa apagada")
            }
            let deleted = await fake.deletedKeys
            XCTAssertEqual(Set(deleted), Set(photoKeys), "as fotos saem do armazenamento, não ficam órfãs")
            let current = try await Self.getCurrent(app: app, bearer: ana.token)
            XCTAssertEqual(current.status, .forbidden, "Ana volta a não ter casa")
            let fresh = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa nova")
            XCTAssertNotEqual(fresh.id, house.id, "e pode criar outra")
        }
    }

    func testStorageFailureKeepsHouseholdAndRetryFinishes() async throws {
        try await TestSupport.withApp { app in
            let fake = FakeObjectStorageClient()
            app.objectStorageClient = fake
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let house = try await Self.postHousehold(app: app, bearer: ana.token)
            let recado = try await Self.postRecado(app: app, bearer: ana.token, request: CreateRecadoRequest(text: "com foto"))
            let photoKeys = try await Self.uploadPhotos(app: app, bearer: ana.token, recadoID: recado.id, fake: fake, count: 3)
            await fake.failNextDelete()

            let failed = try await Self.leave(app: app, bearer: ana.token, confirmingDeletionOf: house.id)

            XCTAssertEqual(failed.status, .serviceUnavailable)
            XCTAssertEqual(failed.error?.code, .internalError)
            XCTAssertEqual(failed.error?.message, "Não foi possível apagar a casa agora. Tente de novo.")
            let stillThere = try await Self.getCurrent(app: app, bearer: ana.token)
            XCTAssertEqual(stillThere.dto?.id, house.id, "a casa continua, com todas as linhas")
            let photosLeft = try await Self.rowCount(app: app, table: "recado_photos", householdID: house.id)
            XCTAssertEqual(photosLeft, 3, "o 503 não apaga nenhuma linha do banco")

            let retry = try await Self.leave(app: app, bearer: ana.token, confirmingDeletionOf: house.id)

            XCTAssertEqual(retry.status, .noContent)
            let deleted = await fake.deletedKeys
            XCTAssertEqual(Set(deleted), Set(photoKeys))
            let gone = try await Self.rowCount(app: app, table: "households", householdID: house.id)
            XCTAssertEqual(gone, 0)
        }
    }

    /// Também a ordem determinística "`join` antes, exclusão depois": a entrada terminou, e a
    /// saída confirmada encontra dois membros.
    func testConfirmationNeverDeletesHouseholdWithOtherMembers() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let house = try await Self.postHousehold(app: app, bearer: ana.token)
            let code = try await Self.postInvite(app: app, bearer: ana.token)
            let bia = try await Self.makeUserAndToken(app: app, displayName: "Bia")
            let joined = try await Self.postJoin(app: app, bearer: bia.token, code: code)
            XCTAssertEqual(joined.status, .ok)

            let onlyAdmin = try await Self.leave(app: app, bearer: ana.token, confirmingDeletionOf: house.id)
            XCTAssertEqual(onlyAdmin.status, .conflict)
            XCTAssertEqual(onlyAdmin.error?.code, .lastAdmin, "único admin com outros membros continua barrado")
            let afterRefusal = try await Self.getCurrent(app: app, bearer: ana.token)
            XCTAssertEqual(afterRefusal.dto?.memberCount, 2, "a casa não foi apagada com a Bia dentro")

            let adult = try await Self.leave(app: app, bearer: bia.token, confirmingDeletionOf: house.id)
            XCTAssertEqual(adult.status, .noContent, "quem não é o único sai normalmente")

            let current = try await Self.getCurrent(app: app, bearer: ana.token)
            XCTAssertEqual(current.dto?.id, house.id, "a confirmação nunca apaga casa com mais alguém")
            XCTAssertEqual(current.dto?.memberCount, 1)
        }
    }

    /// Ordem determinística "exclusão antes, `join` depois": o convite morreu na cascata, e o
    /// código passa a não existir (404), nunca 200 nem 500.
    func testJoinAfterHouseholdDeletedIsRefusedAsInvalidInvite() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            let house = try await Self.postHousehold(app: app, bearer: admin.token)
            let code = try await Self.postInvite(app: app, bearer: admin.token)
            let joiner = try await Self.makeUserAndToken(app: app, displayName: "Chegando")

            let deleted = try await Self.leave(app: app, bearer: admin.token, confirmingDeletionOf: house.id)
            XCTAssertEqual(deleted.status, .noContent)
            let joined = try await Self.postJoin(app: app, bearer: joiner.token, code: code)

            XCTAssertEqual(joined.status, .notFound)
            XCTAssertEqual(joined.error?.code, .inviteInvalid)
            let joinerNow = try await Self.getCurrent(app: app, bearer: joiner.token)
            XCTAssertEqual(joinerNow.status, .forbidden, "ninguém numa casa apagada")
        }
    }

    /// Guarda de regressão, não prova da garantia: exclusão e entrada em paralelo, cinco
    /// vezes, sem controle de quem pega a trava primeiro. Pode passar sem nunca exercitar o
    /// ramo da exclusão contra um `join` em espera; esse ramo é provado, com ordem
    /// determinística, por `OneHouseholdPerUserTests.testJoinWaitingOnLockWhenHouseholdIsDeletedGetsGone`
    /// (Task 2), e as duas ordens simples pelos dois testes acima. Aqui só se exige que
    /// nenhum resultado fuja do permitido.
    func testDeletingHouseholdWhileSomeoneJoinsNeverStrandsTheJoiner() async throws {
        try await TestSupport.withApp { app in
            for round in 0..<5 {
                let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin \(round)")
                let house = try await Self.postHousehold(app: app, bearer: admin.token)
                let code = try await Self.postInvite(app: app, bearer: admin.token)
                let joiner = try await Self.makeUserAndToken(app: app, displayName: "Chegando \(round)")

                async let leaving = Self.leave(app: app, bearer: admin.token, confirmingDeletionOf: house.id)
                async let joining = Self.postJoin(app: app, bearer: joiner.token, code: code)
                let (leaveResult, joinResult) = try await (leaving, joining)

                switch leaveResult.status {
                case .noContent:
                    XCTAssertTrue(
                        [HTTPStatus.notFound, .gone].contains(joinResult.status),
                        "rodada \(round): o convite morreu com a casa; nunca 200 nem 500 (veio \(joinResult.status))"
                    )
                    let joinerNow = try await Self.getCurrent(app: app, bearer: joiner.token)
                    XCTAssertEqual(joinerNow.status, .forbidden, "rodada \(round): ninguém numa casa apagada")
                case .conflict:
                    XCTAssertEqual(leaveResult.error?.code, .lastAdmin, "rodada \(round)")
                    XCTAssertEqual(joinResult.status, .ok, "rodada \(round): a entrada ganhou a trava")
                    let adminNow = try await Self.getCurrent(app: app, bearer: admin.token)
                    XCTAssertEqual(adminNow.dto?.id, house.id)
                    XCTAssertEqual(adminNow.dto?.memberCount, 2)
                default:
                    XCTFail("rodada \(round): status inesperado na saída: \(leaveResult.status)")
                }
            }
        }
    }

    func testTwoDevicesDeletingAtOnceEndInOneDeletionAndOneForbidden() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let house = try await Self.postHousehold(app: app, bearer: ana.token)

            async let first = Self.leave(app: app, bearer: ana.token, confirmingDeletionOf: house.id)
            async let second = Self.leave(app: app, bearer: ana.token, confirmingDeletionOf: house.id)
            let (one, two) = try await (first, second)

            XCTAssertEqual([one.status.code, two.status.code].sorted(), [204, 403].sorted(), "nunca 500")
        }
    }
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd backend && swift test --filter HouseholdDeletionTests && swift test --filter 'MembershipTests/testLastAdmin|MembershipTests/testConcurrentLastTwo'`
Expected: falha de compilação: `cannot find 'LeaveHouseholdRequest' in scope`, `type 'APIErrorCode' has no member 'householdDeletionNotConfirmed'`. Depois de acrescentar só os dois tipos do pacote compartilhado, os testes falham pelo comportamento (hoje quem está sozinho sempre recebe 409 `lastAdmin`, e o corpo é ignorado):
- `testSoleMemberConfirmingDeletesHouseholdAndEverythingInIt`, `testStorageFailureKeepsHouseholdAndRetryFinishes`, `testJoinAfterHouseholdDeletedIsRefusedAsInvalidInvite` e `testConfirmationForAnotherHouseholdDeletesNothing` recebem 409 `lastAdmin` onde esperam 204 ou 503;
- `testTwoDevicesDeletingAtOnceEndInOneDeletionAndOneForbidden` recebe `[409, 409]` no lugar de `[204, 403]`;
- `testSoleMemberLeavingWithoutConfirmationKeepsHousehold` recebe `.lastAdmin` no lugar de `.householdDeletionNotConfirmed`;
- `testMalformedLeaveBodyIsRejectedAndDeletesNothing` recebe 409 no lugar de 400;
- `MembershipTests.testLastAdminCannotLeave` e `testConcurrentLastTwoAdminsLeavingLeavesExactlyOneAdmin` recebem `.lastAdmin` no lugar de `.householdDeletionNotConfirmed`.

Já passam antes da implementação, e isso é esperado:
- `testConfirmationNeverDeletesHouseholdWithOtherMembers`, a guarda do caso com outros membros;
- `testDeletingHouseholdWhileSomeoneJoinsNeverStrandsTheJoiner`, porque hoje toda rodada cai no ramo `.conflict`/`lastAdmin` que o teste aceita. Ele é guarda de regressão, não prova (ver o comentário dele).

- [ ] **Step 3: Implementar**

`LeaveHouseholdRequest` no pacote compartilhado, com o comentário: "Corpo opcional de `DELETE /api/v1/households/current/membership` (A8). Só existe quando a pessoa confirmou apagar a casa, e nomeia a casa que ela viu no diálogo. Só vale quando quem sai é o último membro e o id é o da casa dela: aí a casa e tudo o que há nela são apagados. Id de outra casa não apaga nada. Com outros membros o servidor ignora o corpo. Sem corpo, não há confirmação." `APIErrorCode.householdDeletionNotConfirmed` com comentário no molde dos vizinhos (único membro sem a confirmação, ou com a confirmação de outra casa).

Em `HouseholdController`:

```swift
    /// A8 — a casa que a pessoa confirmou apagar, lida do corpo. Sem corpo (app antigo, saída
    /// comum) é `nil`; corpo malformado lança e a rota responde 400 antes de qualquer leitura.
    /// O id só restringe: quem decide a casa é o contexto, e um id diferente não apaga nada.
    private static func leaveConfirmedHouseholdID(_ req: Request) throws -> UUID? {
        guard let body = req.body.data, body.readableBytes > 0 else { return nil }
        return try req.content.decode(LeaveHouseholdRequest.self).confirmsDeletionOfHouseholdID
    }
```

`leaveHousehold`, forma final:
1. Lê `confirmedHouseholdID` com o helper, logo depois de `context`, `userID` e `sql`.
2. Pega `lockHouseholdRow` (comentário de hoje). Trava nula: 403 `forbidden`, "Você ainda não pertence a uma casa.".
3. **Sob a trava**, lê todos os membros da casa (`HouseholdMember.query(on: req.scopedDB).filter(\.$household.$id == context.householdID).all()`). A leitura da filiação antes da trava sai.
4. Sem a linha do requisitante: 403 com a mesma mensagem.
5. `members.count == 1`: se `confirmedHouseholdID != context.householdID` (sem corpo, ou id de outra casa), 409 `householdDeletionNotConfirmed`, "Você é a única pessoa da casa. Para sair, confirme que a casa e tudo o que há nela serão apagados."; se for igual, `return try await Self.deleteHousehold(householdID: context.householdID, req: req)`. Comentário no ramo: na corrida de dois admins saindo juntos, o segundo chega aqui sozinho e sem corpo, e recebe este 409; o app reabre o diálogo de apagar.
6. Dois ou mais: o resto de hoje, com `excludingMemberID: try membership.requireID()`, o 409 `lastAdmin` e a mensagem de hoje; depois `membership.delete` e o apagamento de `DeviceToken` do plano de push, nessa ordem.

```swift
    /// A8 — apaga a casa de quem é o último membro (decisão do Joel de 29/11/2026, item 2).
    /// Pré-condição: a transação do middleware segura `lockHouseholdRow` (FOR UPDATE) e, já com
    /// a trava, o requisitante foi conferido como único membro e confirmou no corpo esta casa.
    ///
    /// Ordem: fotos no armazenamento, depois o banco. Se o armazenamento falhar (503), nenhuma
    /// linha foi apagada, mas os lotes anteriores ao que falhou já saíram do armazenamento.
    /// Se o DELETE abaixo falhar (500; por exemplo, impasse com uma escrita concorrente do
    /// próprio dono que já segurava a linha de um recado), as linhas ficam sem parte dos
    /// arquivos. Nos dois casos a nova tentativa termina: apagar chave inexistente é sucesso,
    /// e nada aqui depende de o arquivo ainda existir. O FOR UPDATE da trava
    /// conflita com o FOR KEY SHARE que todo INSERT nas tabelas da casa pega para a chave
    /// estrangeira: um `confirm` de foto em voo terminou antes desta leitura ou espera e falha
    /// depois. Trocar a trava por FOR NO KEY UPDATE (B7) quebra isso e deixa arquivo órfão.
    /// O DELETE em `households` leva o resto pelas chaves estrangeiras em cascata (a ação
    /// referencial roda como dono da tabela filha, fora da RLS).
    private static func deleteHousehold(householdID: UUID, req: Request) async throws -> Response {
        let objectKeys = try await RecadoPhoto.query(on: req.scopedDB)
            .filter(\.$household.$id == householdID)
            .all()
            .map(\.objectKey)
        do {
            try await req.application.objectStorageClient.deleteObjects(keys: objectKeys)
        } catch {
            // Só a contagem: nada de chave, id ou erro cru no log.
            req.logger.error("exclusão de casa: o armazenamento não apagou as fotos (\(objectKeys.count)); a casa não foi apagada")
            return try Self.errorResponse(
                code: .internalError,
                message: "Não foi possível apagar a casa agora. Tente de novo.",
                status: .serviceUnavailable
            )
        }
        guard let household = try await Household.find(householdID, on: req.scopedDB) else {
            return try Self.errorResponse(code: .forbidden, message: "Você ainda não pertence a uma casa.", status: .forbidden)
        }
        try await household.delete(on: req.scopedDB)
        return Response(status: .noContent)
    }
```

Atualizar o comentário `///` de `leaveHousehold`: o último membro sai apagando a casa, com confirmação (A8), e quem é o único admin com outros membros continua barrado.

- [ ] **Step 4: Rodar e ver passar**

Run: `cd backend && swift test --filter HouseholdDeletionTests`
Expected: `Executed 9 tests, with 0 failures`.
Run: `cd backend && swift test --filter MembershipTests && swift test --filter DeviceTokenTests && swift test --filter InviteTests && swift test --filter OneHouseholdPerUserTests`
Expected: as quatro com `0 failures` (em especial `testLastAdminCannotLeave` e `testConcurrentLastTwoAdminsLeavingLeavesExactlyOneAdmin`, os dois reescritos, `testLeavingFreesSlotForNewJoinAtCapacity`, `testLeavingHouseholdDeletesOwnDevicesInThatHousehold` e `testJoinWaitingOnLockWhenHouseholdIsDeletedGetsGone`).
Run: `cd backend && swift test`
Expected: `Executed N tests, with 0 failures`.

- [ ] **Step 5: Commit**

```bash
git add Shared/Sources/FridgeMagnetShared/HouseholdDTO.swift Shared/Sources/FridgeMagnetShared/APIError.swift backend/Sources/App/Controllers/HouseholdController.swift backend/Tests/AppTests/HouseholdDeletionTests.swift backend/Tests/AppTests/RecadoPhotoTests.swift backend/Tests/AppTests/MembershipTests.swift
git commit -F- <<'EOF'
fix(casa): quem está sozinho consegue sair, e a casa é apagada com confirmação

Em linguagem simples: quem ficou sozinho numa casa agora consegue sair dela; depois de confirmar, a casa é apagada com todos os recados, fotos, comentários, convites e avisos, e nada disso fica guardado.

DELETE /households/current/membership aceita LeaveHouseholdRequest, que nomeia a casa
confirmada. Sob a trava da casa, releitura dos membros: único membro sem confirmação, ou
com o id de outra casa, dá 409 householdDeletionNotConfirmed; com o id da própria casa, as
fotos saem do armazenamento (falha dá 503 e nenhuma linha sai do banco) e a linha de
households sai com cascata. Com outros membros nada muda (lastAdmin continua). Na corrida
de dois admins saindo juntos, quem fica recebe o pedido de confirmação de apagar; o teste
dessa corrida foi reescrito. Achado A8, decisão do Joel de 29/11/2026.

<linhas de autoria indicadas pelo harness da sessão executora>
EOF
```

---

### Task 5: Push de menção sem trecho do recado (A15)

**Files:**
- Modify: `backend/Sources/App/Push/MuralPushCopy.swift`
- Modify: `backend/Sources/App/Controllers/RecadoController.swift` (`enqueueMentionPushes` e as três chamadas: `create`, `update`, criação de comentário; o comentário que cita `MuralPushCopy.commentMentionBody`)
- Test: `backend/Tests/AppTests/RecadoMentionPushTests.swift`

**Interfaces:**
- Produces: `MuralPushCopy.recadoMentionBody(author: String) -> String` e `MuralPushCopy.commentMentionBody(author: String) -> String`; `MuralPushCopy.preview` deixa de existir; `enqueueMentionPushes(for:recipients:authorID:authorName:isComment:)`, sem `text` nem `hasPhotos`.

- [ ] **Step 1: Ajustar os testes para a regra nova**

Em `RecadoMentionPushTests`:
- `testMentioningThreeMembersEachWithOneDeviceSendsThreeNotifications`: a linha `XCTAssertTrue(sent.allSatisfy { $0.body.contains("reunião hoje") })` vira `XCTAssertTrue(sent.allSatisfy { $0.body == "Admin marcou você num recado" })` e `XCTAssertFalse(sent.contains { $0.body.contains("reunião") }, "nada do recado vai para a tela bloqueada")`. "Admin" é o nome que `TestSupport.makeHouseholdWithMembers` dá ao criador.
- `testCommentMentionUsesCommentPushCopy`: a linha com `contains("isso aqui é pra vocês verem")` vira `XCTAssertTrue(sent.allSatisfy { $0.body == "Admin marcou você num comentário" })` e `XCTAssertFalse(sent.contains { $0.body.contains("vocês verem") })`.
- `testPatchAddingOneMemberToExistingMentionsSendsOnlyToTheAddedMember`: acrescenta `XCTAssertEqual(sent.first?.body, "Admin marcou você num recado")` e `XCTAssertFalse(sent.first?.body.contains("editado") ?? true)`.
- `testPreviewUsesPhotoPlaceholderWhenNoTextAndTruncatesLongText` é substituído por:

```swift
    func testRecadoMentionPushNeverCarriesRecadoText() async throws {
        try await TestSupport.withApp { app in
            let fakeClient = FakePushClient()
            app.pushService = PushService(client: fakeClient)
            let (_, members) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 2)
            let admin = members[0]
            let adult = members[1]
            try await Self.registerDevice(app: app, bearer: adult.token, apnsToken: "generic-recado-token")

            let sensitive = "Resultado da biópsia da vó saiu, me liga " + String(repeating: "a", count: 200)
            for text in [nil, sensitive] as [String?] {
                let posted = try await Self.postRecado(app: app, bearer: admin.token, text: text, mentionedUserIDs: [adult.userID])
                XCTAssertEqual(posted.status, .created)
            }

            let sent = await fakeClient.sentNotifications
            XCTAssertEqual(sent.count, 2)
            XCTAssertTrue(sent.allSatisfy { $0.title == "Você foi mencionado" })
            XCTAssertTrue(sent.allSatisfy { $0.body == "Admin marcou você num recado" }, "com ou sem texto, o corpo é o mesmo")
            XCTAssertFalse(sent.contains { $0.body.contains("biópsia") || $0.body.contains("uma foto") })
        }
    }
```

- `testCommentMentionPreviewTruncatesAtEightyCharacters` é substituído por `testCommentMentionPushNeverCarriesCommentText`, no mesmo molde: comentário "Exame do Carlos às 15h" mais 200 caracteres; esperado `sent.count == 1`, `body == "Admin marcou você num comentário"` e nada de "Exame".

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd backend && swift test --filter RecadoMentionPushTests`
Expected: FAIL nos cinco testes tocados, com o corpo de hoje (`Admin marcou você num recado: "reunião hoje"`) diferente do esperado.

- [ ] **Step 3: Implementar**

`MuralPushCopy`: fica `mentionTitle`; `recadoMentionBody(author:)` devolve `"\(author) marcou você num recado"` e `commentMentionBody(author:)` devolve `"\(author) marcou você num comentário"`; `previewMaxLength` e `preview(fromText:hasPhotos:)` saem. O comentário do tipo passa a dizer: "Texto genérico por decisão do Joel de 29/11/2026 (achado A15, R3): o aviso aparece na tela bloqueada e nunca leva trecho do recado ou do comentário. Nenhum parâmetro aqui recebe o texto, de propósito."

`enqueueMentionPushes` perde `text` e `hasPhotos` (e o comentário de `hasPhotos`) e monta o corpo com `isComment ? MuralPushCopy.commentMentionBody(author: authorName) : MuralPushCopy.recadoMentionBody(author: authorName)`. As três chamadas perdem as linhas `text: ...` e `hasPhotos: false`.

- [ ] **Step 4: Rodar e ver passar**

Run: `cd backend && swift test --filter RecadoMentionPushTests`
Expected: `Executed N tests, with 0 failures`.
Run: `grep -n -A8 'enqueueMentionPushes(' backend/Sources/App/Controllers/RecadoController.swift | grep -cE 'text:|hasPhotos:'`
Expected: `0` (nenhuma chamada nem a assinatura leva texto; é o que o Step 0 das Tasks 2 e 5 do `2026-11-29-correcoes-mural-servidor.md` confere).
Run: `grep -rn 'preview' backend/Sources/App/Push`
Expected: nada.
Run: `cd backend && swift test`
Expected: `Executed N tests, with 0 failures`.

- [ ] **Step 5: Commit**

```bash
git add backend/Sources/App/Push/MuralPushCopy.swift backend/Sources/App/Controllers/RecadoController.swift backend/Tests/AppTests/RecadoMentionPushTests.swift
git commit -F- <<'EOF'
fix(push): aviso de marcação não mostra mais o texto do recado

Em linguagem simples: quando alguém é marcado num recado ou comentário, o aviso que aparece na tela do celular bloqueado diz só quem marcou, sem mostrar nada do que foi escrito.

MuralPushCopy perde a prévia; enqueueMentionPushes não recebe mais texto nem hasPhotos, e
as três chamadas (criar, editar, comentar) deixam de passar o texto. Corpo: "<autor> marcou
você num recado" / "num comentário". Achado A15, decisão do Joel de 29/11/2026.

<linhas de autoria indicadas pelo harness da sessão executora>
EOF
```

---

### Task 6: Lembrete local sem trecho do recado (A15)

**Files:**
- Modify: FMCopy (`FMTheme.swift` ou `FMCopy.swift`): `muralReminderNotificationTitle`; saem `reminderTitleCharacterLimit` e `truncatedAtWordBoundary` (sem outro uso; confira com `grep -rn truncatedAtWordBoundary client/FridgeMagnet`)
- Modify: `client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift` (`schedule(...)`, `handleActionResponse(...)`, função nova `rewritePendingReminderTitles()`, chave nova de `userInfo`)
- Modify: `client/FridgeMagnet/FridgeMagnetApp.swift` (delegate de resposta e os dois ramos de lançamento)
- Test: `client/FridgeMagnetTests/RecadoReminderSchedulerTests.swift`

**Interfaces:**
- Consumes: `RecadoReminderScheduler.isReminderIdentifier(_:)` (plano de push, Task 5).
- Produces:
  - `static func muralReminderNotificationTitle(autor: String?) -> String` em `FMCopy`: "Lembrete do recado de `<autor>`", ou "Lembrete de um recado" com nome nulo ou só espaços.
  - `nonisolated static let userInfoAuthorNameKey = "authorName"` em `RecadoReminderScheduler`.
  - `func handleActionResponse(actionIdentifier: String, requestIdentifier: String, authorName: String?, recadoID: String?, eventAtSeconds: TimeInterval?) async`: o parâmetro `title` sai.
  - `func rewritePendingReminderTitles() async`: reescreve os lembretes de recado pendentes com gatilho de calendário cujo título não é o genérico; mantém identificador, gatilho, corpo, som, categoria, nível e `userInfo`; não toca nos adiados (gatilho por intervalo) nem em notificação que não é de recado; nunca pede permissão; relê os pendentes logo antes de cada regravação e pula o que sumiu ou mudou de gatilho ou de título no meio do caminho.
  - Teste: `FakeNotificationCenter` ganha `var pendingRequestsAfterFirstList: [UNNotificationRequest]?`, que troca `pendingRequests` depois da primeira listagem (simula uma limpeza ou reconciliação que rodou entre a listagem e a regravação).

- [ ] **Step 1: Escrever os testes que falham**

Helper novo no arquivo de teste:

```swift
    private func calendarRequest(
        identifier: String,
        title: String,
        body: String,
        author: String?,
        fireDate: Date
    ) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = RecadoReminderScheduler.categoryIdentifier
        if let author { content.userInfo = [RecadoReminderScheduler.userInfoAuthorNameKey: author] }
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
        return UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        )
    }
```

Testes novos:

```swift
    func testScheduledReminderTitleNeverCarriesRecadoText() async {
        let center = FakeNotificationCenter()
        let sut = makeScheduler(center: center)
        let recado = makeRecado(
            text: "Exame de sangue do Carlos às 7h",
            eventAt: now.addingTimeInterval(7200),
            remindOffsetSeconds: 900
        )

        await sut.reconcile([recado], now: now)

        let content = center.scheduledRequests[0].content
        XCTAssertEqual(content.title, "Lembrete do recado de Alguém")
        XCTAssertEqual(content.title, FMCopy.muralReminderNotificationTitle(autor: "Alguém"))
        XCTAssertFalse(content.title.contains("Exame") || content.body.contains("Exame"), "nada do recado na tela bloqueada")
        XCTAssertEqual(content.userInfo[RecadoReminderScheduler.userInfoAuthorNameKey] as? String, "Alguém")
    }

    func testReminderTitleWithoutAuthorIsStillGeneric() {
        XCTAssertEqual(FMCopy.muralReminderNotificationTitle(autor: nil), "Lembrete de um recado")
        XCTAssertEqual(FMCopy.muralReminderNotificationTitle(autor: "   "), "Lembrete de um recado")
    }

    func testSnoozeRebuildsGenericTitleInsteadOfReusingDeliveredOne() async {
        let center = FakeNotificationCenter()
        let sut = makeScheduler(center: center)
        let recadoID = UUID()

        await sut.handleActionResponse(
            actionIdentifier: RecadoReminderScheduler.snoozeActionIdentifier(minutes: 5),
            requestIdentifier: RecadoReminderScheduler.requestIdentifier(for: recadoID),
            authorName: nil,
            recadoID: recadoID.uuidString,
            eventAtSeconds: now.addingTimeInterval(600).timeIntervalSince1970
        )

        let content = center.scheduledRequests[0].content
        XCTAssertEqual(content.title, FMCopy.muralReminderNotificationTitle(autor: nil), "lembrete antigo sem nome guardado cai no genérico")
        XCTAssertNil(content.userInfo[RecadoReminderScheduler.userInfoAuthorNameKey])
    }

    func testRewritePendingReminderTitlesDropsRecadoTextAndKeepsTheRest() async {
        let center = FakeNotificationCenter()
        let requester = FakeReminderAuthorizationRequester()
        let eventFire = now.addingTimeInterval(3600)
        let oldID = RecadoReminderScheduler.requestIdentifier(for: UUID())
        let genericID = RecadoReminderScheduler.requestIdentifier(for: UUID())
        let snoozedID = RecadoReminderScheduler.requestIdentifier(for: UUID())
        let otherContent = UNMutableNotificationContent()
        otherContent.title = "Remédio da Ana"
        center.pendingRequests = [
            calendarRequest(identifier: oldID, title: "Exame de sangue do Carlos", body: "Evento às 10:00 · em 1 h", author: nil, fireDate: eventFire),
            calendarRequest(identifier: genericID, title: FMCopy.muralReminderNotificationTitle(autor: "Ana"), body: "x", author: "Ana", fireDate: eventFire),
            pendingSnoozedRequest(identifier: snoozedID),
            UNNotificationRequest(identifier: "outro-aviso", content: otherContent, trigger: nil),
        ]
        let sut = makeScheduler(center: center, requester: requester)

        await sut.rewritePendingReminderTitles()

        XCTAssertEqual(center.scheduledRequests.map(\.identifier), [oldID], "só o lembrete antigo com texto é reescrito")
        let rewritten = center.scheduledRequests[0]
        XCTAssertEqual(rewritten.content.title, FMCopy.muralReminderNotificationTitle(autor: nil))
        XCTAssertEqual(rewritten.content.body, "Evento às 10:00 · em 1 h", "o corpo fica")
        XCTAssertEqual(rewritten.content.categoryIdentifier, RecadoReminderScheduler.categoryIdentifier)
        XCTAssertEqual(fireDate(of: rewritten), eventFire, "o disparo não muda")
        XCTAssertTrue(center.removedIdentifiers.isEmpty)
        XCTAssertEqual(requester.requestCount, 0, "reescrever nunca pede permissão")
    }

    /// No lançamento, a limpeza da conta (403, saída da conta, casa apagada) ou a reconciliação
    /// podem mexer nos lembretes entre a listagem e a regravação. A reescrita não pode
    /// ressuscitar o que foi tirado nem voltar ao horário antigo.
    func testRewriteSkipsReminderRemovedWhileRewriting() async {
        let center = FakeNotificationCenter()
        let eventFire = now.addingTimeInterval(3600)
        let clearedID = RecadoReminderScheduler.requestIdentifier(for: UUID())
        let movedID = RecadoReminderScheduler.requestIdentifier(for: UUID())
        let keptID = RecadoReminderScheduler.requestIdentifier(for: UUID())
        let kept = calendarRequest(identifier: keptID, title: "Remédio do vô às 8h", body: "b", author: nil, fireDate: eventFire)
        center.pendingRequests = [
            calendarRequest(identifier: clearedID, title: "Consulta da casa apagada", body: "a", author: nil, fireDate: eventFire),
            calendarRequest(identifier: movedID, title: "Reunião da escola", body: "c", author: nil, fireDate: eventFire),
            kept,
        ]
        // Depois da primeira listagem: um lembrete foi limpo e outro foi reagendado para outro
        // horário (com o título antigo, para o teste provar que o gatilho também é conferido).
        center.pendingRequestsAfterFirstList = [
            calendarRequest(identifier: movedID, title: "Reunião da escola", body: "c", author: nil, fireDate: eventFire.addingTimeInterval(1800)),
            kept,
        ]
        let sut = makeScheduler(center: center)

        await sut.rewritePendingReminderTitles()

        XCTAssertEqual(center.scheduledRequests.map(\.identifier), [keptID], "só o que continua igual é regravado")
        XCTAssertFalse(center.pendingRequests.contains { $0.identifier == clearedID }, "o lembrete limpo não volta")
        let moved = center.pendingRequests.first { $0.identifier == movedID }
        XCTAssertEqual(moved.flatMap { fireDate(of: $0) }, eventFire.addingTimeInterval(1800), "o horário novo fica")
    }
```

No `FakeNotificationCenter`, `listPendingRequests()` passa a ser:

```swift
    var pendingRequestsAfterFirstList: [UNNotificationRequest]?

    func listPendingRequests() async -> [UNNotificationRequest] {
        let snapshot = pendingRequests
        if let next = pendingRequestsAfterFirstList {
            pendingRequests = next
            pendingRequestsAfterFirstList = nil
        }
        return snapshot
    }
```

Os outros testes não usam a propriedade nova, então continuam vendo sempre a mesma lista.

Testes de hoje que mudam (o executor confere, ao fim do Step 4, com `grep -n -A6 'handleActionResponse(' client/FridgeMagnetTests/RecadoReminderSchedulerTests.swift | grep -c 'title:'`, que deve dar `0`):
- `testReconcileFutureReminderSchedulesExactlyOneRequestWithDeterministicIdentifierAndFireDate`: a asserção do título passa a `FMCopy.muralReminderNotificationTitle(autor: "Alguém")`.
- `testSnoozeActionReschedulesFromNowUnderSameIdentifierWithSnoozedBodyAndSameCategory`: passa `authorName: "Alguém"` no lugar de `title: "Consulta no consultório"`, e a asserção "o título recebido é preservado" vira `XCTAssertEqual(request.content.title, FMCopy.muralReminderNotificationTitle(autor: "Alguém"), "o título é o genérico, montado de novo")`. Também acrescenta `XCTAssertEqual(request.content.userInfo[RecadoReminderScheduler.userInfoAuthorNameKey] as? String, "Alguém")`.
- As outras chamadas de `handleActionResponse` (`testUnknownActionIdentifierSchedulesNothingAndRemovesNothing`, `testSnoozedReminderCarriesTimeSensitiveInterruptionLevel` e as que existirem): `title: "..."` vira `authorName: nil`. Antes de editar, rode `grep -n 'title: "' client/FridgeMagnetTests/RecadoReminderSchedulerTests.swift` e troque todas.

- [ ] **Step 2: Rodar e ver falhar**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/RecadoReminderSchedulerTests`
Expected: falha de compilação: `extra argument 'autor'`/`missing argument for parameter 'text'`, `type 'RecadoReminderScheduler' has no member 'userInfoAuthorNameKey'`, `incorrect argument label in call (have 'authorName:', expected 'title:')` e `value of type 'RecadoReminderScheduler' has no member 'rewritePendingReminderTitles'`.

- [ ] **Step 3: Implementar**

FMCopy, no lugar do título de hoje (o comentário passa a citar a decisão do Joel de 29/11/2026, achado A15: o título nunca leva trecho do recado):

```swift
    static func muralReminderNotificationTitle(autor: String?) -> String {
        let name = (autor ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return "Lembrete de um recado" }
        return "Lembrete do recado de \(name)"
    }
```

`RecadoReminderScheduler`:
- **`schedule(...)`.** Monta `content.title = FMCopy.muralReminderNotificationTitle(autor: recado.authorDisplayName)` e grava `recado.authorDisplayName`, quando não nulo, em `userInfo[Self.userInfoAuthorNameKey]`, junto das duas chaves de hoje. O `userInfo` só aceita tipos de property list, e uma `String` serve.
- **`handleActionResponse`.** Monta o título com `FMCopy.muralReminderNotificationTitle(autor: authorName)` e regrava o `authorName` no `userInfo` do adiado, quando não nulo. Atualizar o comentário: o título não é mais o recebido.
- **`rewritePendingReminderTitles()`**, nova seção `// MARK: - Lembretes antigos (A15)`. Percorre `await center.listPendingRequests()`. Para cada pedido com `Self.isReminderIdentifier(request.identifier)` e gatilho `UNCalendarNotificationTrigger` cujo `content.title` difere de `FMCopy.muralReminderNotificationTitle(autor: userInfo[Self.userInfoAuthorNameKey] as? String)`, agenda um `UNNotificationRequest` com o mesmo identificador, o mesmo gatilho e uma cópia mutável do conteúdo (`mutableCopy() as? UNMutableNotificationContent`) com o título trocado. **Antes de cada agendamento**, chama `await center.listPendingRequests()` de novo e só segue se achar o mesmo identificador com gatilho de calendário de `dateComponents` igual e o mesmo `content.title` da primeira leitura; senão pula. Entre essa releitura e o `scheduleRequest` não pode haver outro `await`. Falha ao agendar: registrar e seguir, como o resto do arquivo. Comentários: "Os adiados (gatilho por intervalo, até 20 min) ficam de fora de propósito: recriar o gatilho reiniciaria a contagem." e "Relê antes de regravar: no lançamento, a limpeza da conta, o cancelamento e a reconciliação rodam junto, e regravar o pedido lido antes ressuscitaria um lembrete tirado ou voltaria ao horário antigo." Com no máximo 24 pendentes (`maxPendingRequests`), reler a cada item é barato.

`FridgeMagnetApp.swift`:
- no delegate `userNotificationCenter(_:didReceive:)`, sai a leitura de `content.title`, entra `let authorName = userInfo[RecadoReminderScheduler.userInfoAuthorNameKey] as? String`, e a chamada passa `authorName: authorName`;
- nos dois ramos de lançamento (`application(_:didFinishLaunchingWithOptions:)` no iOS e `applicationDidFinishLaunching(_:)` no macOS), logo depois de `reminderScheduler.registerCategories()`: `Task { await reminderScheduler.rewritePendingReminderTitles() }`.

- [ ] **Step 4: Rodar e ver passar**

Run: o comando do Step 2.
Expected: `** TEST SUCCEEDED **`.
Run: `grep -c 'rewritePendingReminderTitles()' client/FridgeMagnet/FridgeMagnetApp.swift; grep -rn 'recado.text' client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift; grep -c 'content.title' client/FridgeMagnet/FridgeMagnetApp.swift`
Expected: `2`; nada; `0`.
Run: testes do cliente completos + checagem de avisos (Global Constraints).
Expected: `** TEST SUCCEEDED **`; `fim-avisos: 1`.

- [ ] **Step 5: Commit**

```bash
git add client/FridgeMagnet/DesignSystem client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift client/FridgeMagnet/FridgeMagnetApp.swift client/FridgeMagnetTests/RecadoReminderSchedulerTests.swift
git commit -F- <<'EOF'
fix(lembrete): lembrete do recado não mostra mais o texto na tela bloqueada

Em linguagem simples: o lembrete de um recado passa a dizer só de quem é o recado e a hora do compromisso, sem mostrar o que foi escrito; os lembretes já marcados antes também são corrigidos quando o aplicativo abre.

FMCopy.muralReminderNotificationTitle(autor:) só usa o nome do autor; o nome vai no
userInfo e o adiar monta o título de novo em vez de copiar o entregue;
rewritePendingReminderTitles reescreve no lançamento os pendentes antigos com gatilho de
calendário, relendo antes de cada regravação para não ressuscitar lembrete limpo. Achado
A15, decisão do Joel de 29/11/2026.

<linhas de autoria indicadas pelo harness da sessão executora>
EOF
```

O `git add client/FridgeMagnet/DesignSystem` pega o arquivo onde o `FMCopy` estiver. Antes do commit, `git status --short client/FridgeMagnet/DesignSystem` deve listar só esse arquivo.

---

### Task 7: Cliente — apagar a casa com confirmação e limpar o aparelho (A8)

**Files:**
- Modify: `client/FridgeMagnet/Core/Networking/APIClient.swift` (`leaveHousehold`)
- Modify: `client/FridgeMagnet/Core/Auth/SessionStore.swift` (função nova `householdEnded(sessionMark:)` e a marca `sessionMark`)
- Modify: `client/FridgeMagnet/Features/Household/HouseholdViewModel.swift`
- Modify: `client/FridgeMagnet/Features/Household/HouseholdView.swift` (o botão "Sair da casa" e o diálogo de saída; pelo símbolo)
- Modify: FMCopy (quatro textos novos)
- Test: `client/FridgeMagnetTests/HouseholdViewModelTests.swift`, `client/FridgeMagnetTests/SessionStoreTests.swift`

**Interfaces:**
- Consumes: `LeaveHouseholdRequest(confirmsDeletionOfHouseholdID:)` e `APIErrorCode.householdDeletionNotConfirmed` (Task 4); `SessionStore.init(apiClient:notificationClearer:)`, `SessionStore.refreshHouseholdState()` (que limpa os avisos no 403, plano de push), `FakeAccountNotificationClearer` e `SessionStubTransport` (plano de push, Task 5).
- Produces:
  - **`APIClient`:** `func leaveHousehold(confirmingDeletionOf householdID: UUID? = nil) async throws`. Com um id, manda o corpo `LeaveHouseholdRequest(confirmsDeletionOfHouseholdID: householdID)`; com `nil`, sem corpo, como hoje.
  - **`SessionStore`:** `var sessionMark: Int` (o `sessionGeneration` atual) e `func householdEnded(sessionMark: Int) async`. A função só age se `sessionMark == sessionGeneration`, a mesma regra de `resolveHouseholdState`: a exclusão da casa apaga as fotos antes de responder, e um 204 que chega depois de sair da conta, ou de outra conta entrar no aparelho, não pode mexer no estado nem nos avisos da sessão seguinte. Passando na guarda, zera `household`, vai para `.needsHousehold` e chama `notificationClearer.clearAccountNotifications()`, sem rede. O view model lê `sessionStore?.sessionMark` antes de enviar o pedido e o devolve no sucesso.
  - **`HouseholdViewModel`:**
    - `enum LeaveConfirmation: Equatable { case leave; case deleteHousehold(householdID: UUID) }`;
    - `private(set) var pendingLeaveConfirmation: LeaveConfirmation?`;
    - `func requestLeave()`, `func cancelLeave()` e `func confirmLeave(_ confirmation: LeaveConfirmation) async`;
    - `nonisolated static func leaveConfirmation(for household: HouseholdDTO?) -> LeaveConfirmation` (`.deleteHousehold(householdID: household.id)` só com `memberCount == 1`; `.leave` no resto, inclusive sem casa carregada);
    - `func leaveHousehold(confirmingDeletionOf householdID: UUID? = nil) async`, que substitui o `leaveHousehold()` de hoje e mantém as chamadas sem argumento.
  - **`FMCopy`:**
    - `householdDeleteConfirmTitle` = "Apagar a casa?";
    - `householdDeleteConfirmMessage` = "Você é a única pessoa nesta casa. Ao sair, a casa é apagada com tudo o que há nela: recados, fotos, comentários e lembretes. Isso não pode ser desfeito.";
    - `householdDeleteConfirmButton` = "Apagar a casa e sair";
    - `householdDeleteErrorMessage` = "Não foi possível apagar a casa agora. Tente de novo.".

- [ ] **Step 1: Escrever os testes que falham**

Em `HouseholdViewModelTests.swift`, o `HouseholdStubTransport` ganha `private(set) var deleteMembershipBodies: [Data?] = []`, preenchido no ramo `DELETE .../membership` com `request.httpBody` antes de responder. `testLastAdminBlockShowsInlineMessageAndKeepsListIntact` passa a usar dois membros: `me` admin e `other` adulto, com `memberCount: 2`, e a asserção final `XCTAssertEqual(members.count, 1)` passa a `XCTAssertEqual(members.count, 2)`. O cenário "único admin com outros membros" é o que continua barrado; com um membro só o fluxo agora é o de apagar.

Testes novos (todos com `SessionStore(apiClient: client, notificationClearer: clearer)`, nunca o limpador real):

```swift
    func testLeaveAsSoleMemberAsksToDeleteHouseholdAndOthersAskPlainLeave() {
        let alone = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 1, myRole: .admin)
        let shared = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 2, myRole: .admin)
        XCTAssertEqual(HouseholdViewModel.leaveConfirmation(for: alone), .deleteHousehold(householdID: alone.id), "o pedido nomeia a casa em tela")
        XCTAssertEqual(HouseholdViewModel.leaveConfirmation(for: shared), .leave)
        XCTAssertEqual(HouseholdViewModel.leaveConfirmation(for: nil), .leave, "sem casa carregada, o servidor decide")
    }

    func testRequestLeaveUsesLoadedMemberCount() async {
        let me = makeMember(name: "Eu", role: .admin, isSelf: true)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 1, myRole: .admin)
        let transport = HouseholdStubTransport(household: .household(household), members: .members([me]), deleteMembership: .noContent)
        let client = APIClient(transport: transport, baseURL: url())
        let sut = HouseholdViewModel(apiClient: client, sessionStore: SessionStore(apiClient: client, notificationClearer: FakeAccountNotificationClearer()))
        await sut.load()

        sut.requestLeave()

        XCTAssertEqual(sut.pendingLeaveConfirmation, .deleteHousehold(householdID: household.id))
        sut.cancelLeave()
        XCTAssertNil(sut.pendingLeaveConfirmation)
    }

    func testConfirmDeleteSendsExplicitConfirmationAndEndsHouseholdOnDevice() async throws {
        let me = makeMember(name: "Eu", role: .admin, isSelf: true)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 1, myRole: .admin)
        let transport = HouseholdStubTransport(household: .household(household), members: .members([me]), deleteMembership: .noContent)
        let client = APIClient(transport: transport, baseURL: url())
        let clearer = FakeAccountNotificationClearer()
        let sessionStore = SessionStore(apiClient: client, notificationClearer: clearer)
        await sessionStore.refreshHouseholdState()
        let sut = HouseholdViewModel(apiClient: client, sessionStore: sessionStore)
        await sut.load()

        await sut.confirmLeave(.deleteHousehold(householdID: household.id))

        let bodies = await transport.deleteMembershipBodies
        let sent = try JSONDecoder().decode(LeaveHouseholdRequest.self, from: try XCTUnwrap(bodies.last ?? nil))
        XCTAssertEqual(sent.confirmsDeletionOfHouseholdID, household.id, "a confirmação vai explícita e nomeia a casa mostrada")
        XCTAssertEqual(sessionStore.state, .needsHousehold, "volta para criar ou entrar com código")
        XCTAssertNil(sessionStore.household)
        XCTAssertEqual(clearer.clearCount, 1, "os lembretes da casa apagada saem do aparelho")
        XCTAssertNil(sut.pendingLeaveConfirmation)
    }

    func testConfirmPlainLeaveSendsNoBody() async {
        let admin = makeMember(name: "Admin", role: .admin, isSelf: false)
        let me = makeMember(name: "Eu", role: .adulto, isSelf: true)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 2, myRole: .adulto)
        let transport = HouseholdStubTransport(household: .household(household), members: .members([admin, me]), deleteMembership: .noContent)
        let client = APIClient(transport: transport, baseURL: url())
        let sut = HouseholdViewModel(apiClient: client, sessionStore: SessionStore(apiClient: client, notificationClearer: FakeAccountNotificationClearer()))
        await sut.load()

        await sut.confirmLeave(.leave)

        let bodies = await transport.deleteMembershipBodies
        XCTAssertEqual(bodies.count, 1)
        XCTAssertNil(bodies[0], "saída comum não manda confirmação de apagar")
    }

    func testServerAskingForConfirmationOpensDeleteDialog() async {
        let me = makeMember(name: "Eu", role: .admin, isSelf: true)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 1, myRole: .admin)
        let transport = HouseholdStubTransport(
            household: .household(household), members: .members([me]),
            deleteMembership: .apiError(.householdDeletionNotConfirmed, status: 409)
        )
        let client = APIClient(transport: transport, baseURL: url())
        let sessionStore = SessionStore(apiClient: client, notificationClearer: FakeAccountNotificationClearer())
        await sessionStore.refreshHouseholdState()
        let sut = HouseholdViewModel(apiClient: client, sessionStore: sessionStore)
        await sut.load()

        await sut.confirmLeave(.leave)

        XCTAssertEqual(
            sut.pendingLeaveConfirmation, .deleteHousehold(householdID: household.id),
            "a tela achava que havia outros (ou o outro admin saiu no mesmo instante); o servidor pede a confirmação de apagar"
        )
        XCTAssertNil(sut.actionErrorMessage)
        XCTAssertEqual(sessionStore.state, .inHousehold)
    }

    /// A confirmação já foi enviada e o servidor ainda pede confirmação: a casa em tela não é
    /// mais a da pessoa, ou o corpo se perdeu no caminho. Reabrir o diálogo seria um ciclo sem
    /// saída; o app recarrega e mostra o erro.
    func testServerRefusingSentConfirmationShowsErrorInsteadOfReopeningDialog() async {
        let me = makeMember(name: "Eu", role: .admin, isSelf: true)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 1, myRole: .admin)
        let transport = HouseholdStubTransport(
            household: .household(household), members: .members([me]),
            deleteMembership: .apiError(.householdDeletionNotConfirmed, status: 409)
        )
        let client = APIClient(transport: transport, baseURL: url())
        let clearer = FakeAccountNotificationClearer()
        let sessionStore = SessionStore(apiClient: client, notificationClearer: clearer)
        await sessionStore.refreshHouseholdState()
        let sut = HouseholdViewModel(apiClient: client, sessionStore: sessionStore)
        await sut.load()

        await sut.confirmLeave(.deleteHousehold(householdID: household.id))

        XCTAssertNil(sut.pendingLeaveConfirmation, "o diálogo não reabre")
        XCTAssertEqual(sut.actionErrorMessage, FMCopy.householdDeleteErrorMessage)
        XCTAssertEqual(sessionStore.state, .inHousehold)
        XCTAssertEqual(clearer.clearCount, 0)
        let bodies = await transport.deleteMembershipBodies
        XCTAssertEqual(bodies.count, 1, "nenhuma nova tentativa sozinha")
    }

    /// 403 na saída: a casa já não existe para esta pessoa (outro aparelho dela a apagou).
    /// O app reconfirma a sessão e vai para a tela sem casa, em vez de ficar numa casa que
    /// não existe recebendo 403 a cada tentativa.
    func testForbiddenWhileLeavingRechecksSessionAndLeavesHousehold() async {
        let me = makeMember(name: "Eu", role: .admin, isSelf: true)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 1, myRole: .admin)
        let transport = HouseholdStubTransport(
            household: .household(household), members: .members([me]),
            deleteMembership: .apiError(.forbidden, status: 403)
        )
        let client = APIClient(transport: transport, baseURL: url())
        let clearer = FakeAccountNotificationClearer()
        let sessionStore = SessionStore(apiClient: client, notificationClearer: clearer)
        await sessionStore.refreshHouseholdState()
        let sut = HouseholdViewModel(apiClient: client, sessionStore: sessionStore)
        await sut.load()
        await transport.setHouseholdResponse(.noHousehold)

        await sut.confirmLeave(.deleteHousehold(householdID: household.id))

        XCTAssertEqual(sessionStore.state, .needsHousehold, "o 403 confirmado leva à tela sem casa")
        XCTAssertNil(sessionStore.household)
        XCTAssertEqual(clearer.clearCount, 1, "os lembretes da casa que sumiu saem do aparelho")
        XCTAssertNil(sut.actionErrorMessage)
    }

    func testStorageFailureWhileDeletingShowsRetryMessageAndKeepsHousehold() async {
        let me = makeMember(name: "Eu", role: .admin, isSelf: true)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 1, myRole: .admin)
        let transport = HouseholdStubTransport(
            household: .household(household), members: .members([me]),
            deleteMembership: .apiError(.internalError, status: 503)
        )
        let client = APIClient(transport: transport, baseURL: url())
        let clearer = FakeAccountNotificationClearer()
        let sessionStore = SessionStore(apiClient: client, notificationClearer: clearer)
        await sessionStore.refreshHouseholdState()
        let sut = HouseholdViewModel(apiClient: client, sessionStore: sessionStore)
        await sut.load()

        await sut.confirmLeave(.deleteHousehold(householdID: household.id))

        XCTAssertEqual(sut.actionErrorMessage, FMCopy.householdDeleteErrorMessage)
        XCTAssertEqual(sessionStore.state, .inHousehold)
        XCTAssertEqual(clearer.clearCount, 0, "a casa continua: nada é limpo")
    }
```

Em `SessionStoreTests.swift` (do plano de push):

```swift
    func testHouseholdEndedMovesToGateAndClearsNotificationsWithoutNetwork() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-7"))
        let transport = SessionStubTransport(householdReply: .networkFailure)
        let (store, clearer) = makeStore(transport: transport)

        await store.householdEnded(sessionMark: store.sessionMark)

        XCTAssertEqual(store.state, .needsHousehold)
        XCTAssertNil(store.household)
        XCTAssertEqual(clearer.clearCount, 1)
        let requests = await transport.recordedRequests
        XCTAssertTrue(requests.isEmpty, "o 204 já confirmou; nenhuma ida à rede, que pode estar fora")
    }
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/HouseholdViewModelTests -only-testing:FridgeMagnetTests/SessionStoreTests`
Expected: falha de compilação: `type 'HouseholdViewModel' has no member 'leaveConfirmation'`, `value of type 'HouseholdViewModel' has no member 'confirmLeave'`, `value of type 'SessionStore' has no member 'householdEnded'` e `type 'FMCopy' has no member 'householdDeleteErrorMessage'`.

- [ ] **Step 3: Implementar**

`APIClient.leaveHousehold(confirmingDeletionOf:)`: com um id, `body = try Self.encoder.encode(LeaveHouseholdRequest(confirmsDeletionOfHouseholdID: householdID))`; com `nil`, `body = nil`; o resto igual. A retentativa em 401 já reenvia o mesmo corpo (`send(path:method:body:requiresAuth:)`). Comentário: "Só manda a confirmação quando a pessoa confirmou apagar a casa que estava na tela, e ela nomeia essa casa; quem decide se a casa é apagada é o servidor."

`SessionStore.householdEnded(sessionMark:)`, com o comentário: "O servidor confirmou (204) a saída ou a exclusão da casa. Diferente de `refreshHouseholdState()`, não depende da rede, que pode cair logo depois e jogar no ramo de falha sem limpar os lembretes." O corpo é o descrito em Interfaces.

`HouseholdViewModel`:
- `requestLeave()` limpa `actionErrorMessage` e grava `pendingLeaveConfirmation = Self.leaveConfirmation(for: currentGood?.household)`. O id da casa fica preso ao pedido nesse instante: o diálogo confirma a casa que estava na tela.
- `cancelLeave()` zera `pendingLeaveConfirmation`.
- `confirmLeave(_:)` zera `pendingLeaveConfirmation` e chama `leaveHousehold(confirmingDeletionOf:)` com o id de `.deleteHousehold(householdID:)`, ou `nil` em `.leave`.
- `leaveHousehold(confirmingDeletionOf householdID:)`:
  - sucesso: `await sessionStore?.householdEnded(sessionMark:)` com a marca lida antes do pedido, no lugar de `refreshHouseholdState()`;
  - `.lastAdmin`: como hoje;
  - `.householdDeletionNotConfirmed` **sem** confirmação enviada (`householdID == nil`): `await load()` e depois `pendingLeaveConfirmation = currentGood.map { .deleteHousehold(householdID: $0.household.id) }`; se não houver casa carregada, `actionErrorMessage = FMCopy.householdDeleteErrorMessage`;
  - `.householdDeletionNotConfirmed` **com** confirmação enviada: `await load()` e depois `actionErrorMessage = FMCopy.householdDeleteErrorMessage`, sem reabrir o diálogo (a casa em tela mudou, ou o corpo se perdeu; reabrir seria um ciclo);
  - `.forbidden`: `await sessionStore?.refreshHouseholdState()`. Com o 403 confirmado, ele vai à tela sem casa e limpa os lembretes; sem rede, cai no ramo de falha de hoje (M1, fora deste plano);
  - qualquer outro erro: com confirmação enviada (`catch where householdID != nil`), `FMCopy.householdDeleteErrorMessage`; sem, o genérico de hoje.
- Os comentários `///` mudam junto.

`HouseholdView` (pelo símbolo, como estiver no worktree):
- o botão "Sair da casa" passa a chamar `viewModel.requestLeave()`, e o `@State` de presença do diálogo de saída sai;
- o diálogo de saída passa a ser apresentado por `Binding(get: { viewModel.pendingLeaveConfirmation != nil }, set: { if !$0 { viewModel.cancelLeave() } })`;
- com `.deleteHousehold` (`if case .deleteHousehold = viewModel.pendingLeaveConfirmation`), o título é `FMCopy.householdDeleteConfirmTitle`, a mensagem `FMCopy.householdDeleteConfirmMessage` e o botão destrutivo `FMCopy.householdDeleteConfirmButton`; com `.leave`, os três textos de hoje;
- o botão destrutivo **captura a escolha antes** de disparar a ação (`let choice = viewModel.pendingLeaveConfirmation ?? .leave; Task { await viewModel.confirmLeave(choice) }`), no mesmo molde do diálogo de remover membro, porque fechar o diálogo chama `cancelLeave()`;
- cancelar chama `viewModel.cancelLeave()`.

- [ ] **Step 4: Rodar e ver passar**

Run: o comando do Step 2.
Expected: `** TEST SUCCEEDED **`.
Run: `grep -c 'viewModel.requestLeave()' client/FridgeMagnet/Features/Household/HouseholdView.swift; grep -c 'confirmLeave(' client/FridgeMagnet/Features/Household/HouseholdView.swift; grep -c 'isLeaveConfirmationPresented' client/FridgeMagnet/Features/Household/HouseholdView.swift`
Expected: `1`, `1`, `0`.
Run: testes do cliente completos + checagem de avisos (Global Constraints).
Expected: `** TEST SUCCEEDED **`; `fim-avisos: 1`.

- [ ] **Step 5: Commit**

```bash
git add client/FridgeMagnet/Core/Networking/APIClient.swift client/FridgeMagnet/Core/Auth/SessionStore.swift client/FridgeMagnet/Features/Household/HouseholdViewModel.swift client/FridgeMagnet/Features/Household/HouseholdView.swift client/FridgeMagnet/DesignSystem client/FridgeMagnetTests/HouseholdViewModelTests.swift client/FridgeMagnetTests/SessionStoreTests.swift
git commit -F- <<'EOF'
feat(casa): sair sendo a única pessoa pede confirmação e apaga a casa

Em linguagem simples: quem está sozinho na casa e toca em sair vê um aviso de que a casa será apagada; ao confirmar, a casa some, o aplicativo volta para a tela de criar ou entrar numa casa e os lembretes dela deixam de tocar no aparelho.

HouseholdViewModel escolhe o diálogo pela contagem da casa, manda LeaveHouseholdRequest com
o id da casa em tela só na confirmação de apagar e abre o diálogo de apagar quando o
servidor pede a uma saída comum; confirmação recusada mostra o erro sem reabrir o diálogo,
e o 403 reconfirma a sessão. No 204, SessionStore.householdEnded(sessionMark:) vai ao gate e limpa as
notificações sem depender da rede.
Achado A8, decisão do Joel de 29/11/2026.

<linhas de autoria indicadas pelo harness da sessão executora>
EOF
```

Antes do commit, `git status --short client/FridgeMagnet/DesignSystem` deve listar só o arquivo do `FMCopy`.

---

### Task 8: Cliente — "Você já pertence a uma casa" (A5)

**Files:**
- Modify: `client/FridgeMagnet/Core/Networking/APIClient.swift` (`createHousehold`: erro tipado)
- Modify: `client/FridgeMagnet/Features/Onboarding/JoinByCodeViewModel.swift`, `OnboardingViewModel.swift`
- Modify: `client/FridgeMagnet/Features/Onboarding/JoinByCodeView.swift`, `OnboardingView.swift` (a função `submit()` de cada uma; pelo símbolo)
- Modify: FMCopy (`onboardingAlreadyMemberError`)
- Test: `client/FridgeMagnetTests/JoinByCodeViewModelTests.swift`, `client/FridgeMagnetTests/OnboardingViewModelTests.swift`

**Interfaces:**
- Consumes: o 409 `alreadyMember` de `join` e `create` (Task 2).
- Produces:
  - `FMCopy.onboardingAlreadyMemberError = "Você já pertence a uma casa."`;
  - `JoinByCodeViewModel.SubmitError.alreadyMember`;
  - `private(set) var needsSessionRefresh = false` nos dois view models, verdadeiro só depois de um `alreadyMember`;
  - `APIClient.createHousehold` lança `APIClientError.apiError(code)` quando o corpo de erro decodifica (`typedError`), e `.http(status:)` no resto, como hoje.

- [ ] **Step 1: Escrever os testes que falham**

`JoinByCodeViewModelTests`:

```swift
    func testAlreadyMemberShowsMessageAndAsksForSessionRefresh() async {
        let sut = makeSUT(outcome: .apiError(.alreadyMember, status: 409))
        sut.code = "ABC234"

        await sut.submit()

        XCTAssertEqual(sut.submitError, .alreadyMember)
        XCTAssertEqual(sut.errorMessage, FMCopy.onboardingAlreadyMemberError)
        XCTAssertTrue(sut.needsSessionRefresh, "o servidor diz que já há casa: a tela pede para reconfirmar a sessão")
        XCTAssertEqual(sut.code, "ABC234")
        XCTAssertNil(sut.joinedHousehold)
    }
```

e, em `testInvalidAndExpiredCodesProduceSameMessageAndPreserveTypedCode`, `XCTAssertFalse(sut.needsSessionRefresh)`.

`OnboardingViewModelTests`: `OnboardingStubTransport.Outcome` ganha `case apiError(APIErrorCode, status: Int)`, que responde o `APIErrorResponse` codificado por `ServerWire.encoder`. O `switch` de `GatedTransport` ganha o mesmo caso.

```swift
    func testAlreadyMemberOnCreateShowsMessageAndAsksForSessionRefresh() async {
        let sut = makeSUT(outcome: .apiError(.alreadyMember, status: 409))
        sut.houseName = "Família Silva"

        await sut.submitCreate()

        XCTAssertEqual(sut.errorMessage, FMCopy.onboardingAlreadyMemberError)
        XCTAssertTrue(sut.needsSessionRefresh)
        XCTAssertEqual(sut.houseName, "Família Silva")
        XCTAssertNil(sut.createdHousehold)
    }
```

e, em `testFailedCreationPreservesTypedTextAndShowsGenericError`, `XCTAssertFalse(sut.needsSessionRefresh)`.

- [ ] **Step 2: Rodar e ver falhar**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/JoinByCodeViewModelTests -only-testing:FridgeMagnetTests/OnboardingViewModelTests`
Expected: falha de compilação: `type 'JoinByCodeViewModel.SubmitError' has no member 'alreadyMember'`, `value of type 'JoinByCodeViewModel' has no member 'needsSessionRefresh'` e `type 'FMCopy' has no member 'onboardingAlreadyMemberError'`.

- [ ] **Step 3: Implementar**

- **`APIClient.createHousehold`.** `throw APIClientError.http(status:)` vira `throw Self.typedError(from: data, fallbackStatus: response.statusCode)`.
- **`JoinByCodeViewModel`.** Ganha o caso de erro, a mensagem em `errorMessage` e um `catch APIClientError.apiError(.alreadyMember)` que grava os dois. `submit()` zera `needsSessionRefresh` no começo, junto de `submitError`.
- **`OnboardingViewModel.submitCreate()`.** Faz o mesmo com `errorMessage` e `needsSessionRefresh`. O comentário de hoje ("sem distinguir 400/409 nesta fatia") deixa de valer e é trocado.
- **Views.** Em `JoinByCodeView.submit()` e `OnboardingView.submit()`, a condição de reconfirmar a sessão passa a `viewModel.joinedHousehold != nil || viewModel.needsSessionRefresh` (em `OnboardingView`, `createdHousehold`).
  - Motivo, no comentário: quem viu o gate por falha de rede (M1) e já tem casa volta para ela em vez de ficar preso na mensagem.
  - Conveniência: o servidor já recusou a segunda casa.

- [ ] **Step 4: Rodar e ver passar**

Run: o comando do Step 2.
Expected: `** TEST SUCCEEDED **`.
Run: `grep -c 'needsSessionRefresh' client/FridgeMagnet/Features/Onboarding/JoinByCodeView.swift client/FridgeMagnet/Features/Onboarding/OnboardingView.swift`
Expected: `1` em cada arquivo.
Run: testes do cliente completos + checagem de avisos (Global Constraints).
Expected: `** TEST SUCCEEDED **`; `fim-avisos: 1`.

- [ ] **Step 5: Commit**

```bash
git add client/FridgeMagnet/Core/Networking/APIClient.swift client/FridgeMagnet/Features/Onboarding client/FridgeMagnet/DesignSystem client/FridgeMagnetTests/JoinByCodeViewModelTests.swift client/FridgeMagnetTests/OnboardingViewModelTests.swift
git commit -F- <<'EOF'
fix(casa): o app avisa quem já tem casa e volta para ela

Em linguagem simples: se alguém que já está numa casa tenta criar outra ou entrar em outra com um código, o aplicativo explica que a pessoa já pertence a uma casa e a leva de volta para ela.

createHousehold passa a devolver o erro tipado; JoinByCodeViewModel e OnboardingViewModel
traduzem alreadyMember em FMCopy.onboardingAlreadyMemberError e pedem a reconfirmação da
sessão. Achado A5 no cliente.

<linhas de autoria indicadas pelo harness da sessão executora>
EOF
```

Antes do commit, `git status --short client/FridgeMagnet/DesignSystem client/FridgeMagnet/Features/Onboarding` deve listar só o arquivo do `FMCopy` e os quatro de Onboarding desta tarefa.

---

### Task 9: Verificação completa

**Files:** nenhum.

- [ ] **Step 1: Suítes inteiras**

Run: `cd backend && swift test 2>&1 | tail -3`
Expected: `Executed N tests, with 0 failures`, com N igual à base da Preparação mais os testes novos (Task 1: 3; Task 2: 5; Task 3: 1; Task 4: 9, todos em `HouseholdDeletionTests`, porque os dois de `MembershipTests` foram reescritos e não somam; Task 5: o mesmo número, porque dois testes foram substituídos).
Run: testes do cliente completos + checagem de avisos (Global Constraints).
Expected: `** TEST SUCCEEDED **`; `fim-avisos: 1`.
Run: `xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E '\*\* BUILD (SUCCEEDED|FAILED) \*\*'`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 2: Buscas finais**

Run: `grep -rn 'marcou você num [a-z]*: ' backend/Sources; grep -rn 'muralReminderNotificationTitle(text' client`
Expected: nada nos dois.
Run: `grep -n -A6 'handleActionResponse(' client/FridgeMagnetTests/RecadoReminderSchedulerTests.swift | grep -c 'title:'`
Expected: `0` (nenhuma chamada de `handleActionResponse` passa título; os argumentos ficam nas linhas seguintes à abertura da chamada, por isso o `-A6`).
Run: `grep -rn 'confirmsHouseholdDeletion' Shared backend/Sources client/FridgeMagnet`
Expected: nada (o contrato é `confirmsDeletionOfHouseholdID`; o nome antigo só aparece, de propósito, no teste de corpo malformado).
Run: `git log --format='%B' main..HEAD | grep -c '^Em linguagem simples: '`
Expected: `8`.

- [ ] **Step 3: Encerrar o ramo** com `superpowers:finishing-a-development-branch`. O Joel escolhe entre merge, PR, manter ou descartar.

---

## Perguntas abertas

Decididas pelo Joel em 29/11/2026 e aplicadas aqui: uma casa por pessoa (item 1), apagar a casa na saída do último membro, com confirmação (item 2), e texto genérico nos avisos (item 3).

Seguem sem resposta no arquivo de decisões. Para cada uma, o padrão que este plano adotou:

1. **Quem sai da casa por conta própria pode voltar com o mesmo código enquanto ele valer?** Padrão (decisão do planejador, o mesmo do plano de convites): sim. A saída comum não revoga convite. A exclusão da casa apaga os convites junto (cascata), então ninguém volta para uma casa que não existe.
2. **Ao editar as marcações de um recado antigo, a marcação de quem já saiu da casa some ou é preservada?** Fora deste plano (mural). Na casa apagada, todas as marcações somem com ela.
3. **Aparelho em que o app não é aberto pode ainda tocar o lembrete de um recado apagado?** Este plano não muda isso. Para a casa apagada, o aparelho em que a pessoa confirmou limpa na hora (`householdEnded`). Os outros aparelhos dela limpam na próxima abertura (403, plano de push).

Novas, levantadas por este plano:

4. **Arquivos de foto enviados e nunca confirmados** (e o PUT assinado que chega até 10 minutos depois da exclusão) não têm registro e ficam no armazenamento. Isso já acontece hoje com recado apagado. Padrão: aceitar e registrar aqui. Alternativas para o Joel: uma fila de remoção com tarefa de fundo, ou uma varredura periódica por prefixo, que pede permissão de listagem no token de armazenamento.
5. **O corpo do lembrete mantém a hora do evento** ("Evento às 14:30 · em 15 min"). Padrão: mantém, porque é a hora, não trecho do texto, e sem ela o lembrete perde a função. Se o Joel quiser nem a hora na tela bloqueada, o corpo vira "Abra o app para ver o lembrete".
6. **O nome do autor aparece na tela bloqueada** (como no exemplo do Joel). Padrão: aparece. No login com Microsoft o nome de exibição pode ser o e-mail da conta (achado M40, fora deste plano).
7. **Quem apaga a casa precisa ser admin?** Padrão: não. Sozinho, a pessoa já é admin pela regra "a casa nunca fica sem admin". O servidor exige só ser o único membro e confirmar.

## Verificação humana (do Joel — nunca marcar como feita sem o relato dele)

1. **Banco de desenvolvimento antes do primeiro boot com este ramo.** No Terminal, com o Postgres local de pé, rode como o seu usuário (o superusuário local, o único que enxerga todas as linhas): `psql -d fridgemagnet_dev -c "SELECT count(*) AS pessoas_em_duas_casas FROM (SELECT user_id FROM household_members GROUP BY user_id HAVING count(*) > 1) d;"`. Se der `0`, o servidor sobe normalmente. Se der mais que `0`, o servidor **não** sobe ("Há pessoa em mais de uma casa... nada foi apagado"): decida qual filiação de cada pessoa fica antes de seguir. Nada é apagado sem essa decisão.
2. **Apagar a casa sozinho, no iPhone e no Mac** (uma conta só basta):
   1. crie uma casa de teste, poste um recado com uma foto e um lembrete para daqui a 5 minutos;
   2. na aba Casa, toque "Sair da casa" e confira o título "Apagar a casa?" e o texto sobre recados, fotos, comentários e lembretes; cancele e confira que nada mudou;
   3. toque de novo e confirme "Apagar a casa e sair": o app volta para criar casa ou entrar com código;
   4. espere passar a hora do lembrete: ele **não** deve tocar;
   5. rode este passo também contra o servidor hospedado, se ele já existir: se a cada confirmação aparecer "Não foi possível apagar a casa agora. Tente de novo." e a casa continuar, o corpo do pedido está se perdendo no caminho até o servidor (ver Alternativas descartadas). Relate, sem apagar a casa por outro meio.
3. **Fotos fora do armazenamento.** Depois do passo 2, abra o painel do armazenamento de fotos e confira que a pasta `households/<id da casa de teste>/` ficou vazia. Para achar o id: o caminho das fotos aparece no painel antes da exclusão. Se sobrar arquivo, relate quantos, sem copiar nomes.
4. **Uma casa por pessoa, com segunda e terceira contas.** Quem já tem casa nunca vê o campo de código: o app só mostra a tela de criar casa ou entrar com código para quem está sem casa, e o link `fridgemagnet://join/<código>` só é lido por essa tela. Para a conta A, que tem casa, chegar até ela, use o caminho de quando o app abre sem falar com o servidor:
   1. a conta B (com outra casa) gera um código de convite na aba Casa;
   2. no aparelho da conta A, feche o app por completo, deixe o aparelho sem acesso ao servidor (modo avião no iPhone, ou o servidor parado) e abra o app: ele mostra a tela de criar casa ou entrar com código, mesmo com A tendo casa (é o defeito M1, fora deste plano; se um dia ele for corrigido e o app abrir na casa, este roteiro deixa de valer e o teste automático da Task 2 fica como prova);
   3. religue a rede (ou suba o servidor) **sem fechar o app** e digite o código da casa B no campo de entrar com código;
   4. esperado: a mensagem "Você já pertence a uma casa." e, em seguida, o app volta para a casa da conta A;
   5. para o link, repita o passo 2, religue a rede e abra `fridgemagnet://join/<código>` (por exemplo, tocando nele no app Notas ou Mensagens): mesmo resultado do passo 4. É preciso repetir o passo 2 porque o passo 4 já devolveu A para a casa dela;
   6. bloqueio do único admin: uma **terceira** conta C, sem casa, entra na casa da conta B com um código novo de B. Confira na aba Casa de B que agora há 2 membros. Com a conta B, toque "Sair da casa": o diálogo deve ser o de saída comum (não "Apagar a casa?"), e ao confirmar continua o bloqueio "Você é o único admin da casa...". Sem a conta C, a casa de B teria só B: aí o diálogo esperado é "Apagar a casa?", e é preciso **cancelar**, senão a casa de B é apagada. Se não houver terceira conta, use a conta A só depois de ela sair de uma casa que tenha outras pessoas (se A estiver sozinha, sair apaga a casa dela).
5. **Aviso de marcação na tela bloqueada, com segunda conta e aparelho físico:**
   1. com o iPhone bloqueado e "Mostrar pré-visualizações: Sempre" (Ajustes > Notificações), peça à outra conta que marque você num recado com texto, num recado só de foto e num comentário;
   2. esperado nos três: "Você foi mencionado" e "<nome> marcou você num recado" (ou "num comentário"), sem nada do texto.
6. **Lembrete na tela bloqueada, no iPhone e no Mac:**
   1. poste um recado com o texto "teste sigiloso" e lembrete "na hora" para daqui a 2 minutos, e bloqueie o aparelho;
   2. esperado: título "Lembrete do recado de <seu nome>" e a hora no corpo, sem "teste sigiloso";
   3. use o toque longo, adie 5 minutos e confira que o lembrete adiado tem o mesmo título genérico.
7. **Lembrete agendado antes da atualização** (opcional, se houver um aparelho com a versão antiga): agende um lembrete na versão antiga para daqui a 30 minutos, instale este build sem apagar o app, abra o app uma vez e espere o disparo. Esperado: título genérico. Avisos que já estavam na Central de Notificações antes da atualização continuam com o texto antigo até serem dispensados (risco residual aceito); isso não é falha deste passo.

## Self-review

- **Cobertura:**
  - **A5:** índice com recusa sem apagar (Task 1), resolução sem sorteio (Task 1), `join` recusando como `create` e as corridas (Task 2), cliente (Task 8).
  - **A8:** sozinho consegue sair (Task 4); confirmação explícita no app (Task 7) e no servidor (Task 4), amarrada à casa mostrada (Tasks 4 e 7); conferência sob a trava (Task 4); único admin com outros membros barrado (Task 4); dois admins saindo juntos (Task 4, `MembershipTests` reescrito); fotos e todas as tabelas, com a lista conferida contra o esquema (Tasks 3 e 4); corrida com `join` em ordem determinística (Tasks 2 e 4); falha no meio das fotos (Tasks 3 e 4); cliente volta ao gate e limpa lembretes, inclusive no 403, e não entra em ciclo quando a confirmação é recusada (Task 7).
  - **A15:** os três pontos do backend (Task 5) e os quatro do cliente: agendar, adiar, delegate e pendentes antigos, com releitura antes de regravar (Task 6). Os já entregues antes da atualização ficam no risco residual.
- **Tipos:**
  - `LeaveHouseholdRequest.confirmsDeletionOfHouseholdID` e `APIErrorCode.householdDeletionNotConfirmed` (Task 4) são os nomes usados na Task 7; `HouseholdViewModel.LeaveConfirmation.deleteHousehold(householdID:)`, `leaveConfirmation(for:)` e `leaveHousehold(confirmingDeletionOf:)` (Task 7) são os mesmos nos testes e na view;
  - `HouseholdContextMiddleware.membership(of:on:)` e `MultipleHouseholdMembershipsError` (Task 1) são os nomes das Tasks 1 e 2;
  - `ObjectStorageDeleteError(failedCount:)` (Task 3) é o da Task 4;
  - `FMCopy.muralReminderNotificationTitle(autor:)` e `userInfoAuthorNameKey` (Task 6) são os mesmos nos testes.
- **Proporção:** o código aparece inteiro só onde decide algo que a assinatura não decide: o SQL da migração, a ordem do `join`, a ordem e a trava de `deleteHousehold` e o texto fixado pela decisão. O resto vai por assinatura e teste.

## Crítica não acatada

Rodada de 29/11/2026 (conferência independente, veredito "pronto com correções"). Os onze itens foram conferidos no código da `main` (`d6504f5`) e todos procedem. Nenhum foi recusado. Três foram atendidos por uma das saídas que a própria conferência ofereceu, ou com ajuste de lugar, e o motivo fica aqui:

- **Teste em paralelo de exclusão e `join`** (Task 4). A conferência pedia contar os ramos e exigir pelo menos um `.noContent`, ou rebaixar o teste a guarda de regressão. Ficou a segunda opção (decisão do planejador). Quem pega a trava primeiro depende do agendamento das duas requisições, e exigir um ramo deixaria o teste instável. As duas ordens simples e o `join` parado na trava passaram a ter testes determinísticos.
- **O caso "`join` parado na trava" está na Task 2, não na Task 4** (`OneHouseholdPerUserTests.testJoinWaitingOnLockWhenHouseholdIsDeletedGetsGone`). O teste apaga a casa por SQL direto, na conexão que segura a trava, e o que ele prova é o 410 da trava nula em `join`, que a Task 2 cria. Hoje esse ramo é `throw Abort(.internalServerError)` (`backend/Sources/App/Controllers/HouseholdController.swift:268-270`). Na Task 4 ele já nasceria verde, sem fase vermelha. A ordem "`join` antes, exclusão depois" não ganhou teste próprio: virou uma asserção a mais (`memberCount == 2` depois do `lastAdmin`) em `testConfirmationNeverDeletesHouseholdWithOtherMembers`, que já faz exatamente essa sequência.
- **Notificações já entregues antes da atualização** (Task 6). Ficaram no risco residual, que é a segunda opção da conferência, e não houve remoção no lançamento (decisão do planejador). Os pushes de menção não têm identificador que o app reconheça: o servidor só manda título e corpo (`backend/Sources/App/Controllers/RecadoController.swift:1258`, `PendingMentionPush(deviceTokenID:title:body:)`). Remover os lembretes entregues pediria duas operações novas em `LocalNotificationScheduling` (`client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift:22-28`) e mudança nos três falsos que a conformam (`client/FridgeMagnetTests/RecadoReminderSchedulerTests.swift:12`, `ComposeRecadoViewModelTests.swift:1108` e `MuralFeedViewModelTests.swift:389`), para um efeito que acontece uma vez e só nos aparelhos da família.
