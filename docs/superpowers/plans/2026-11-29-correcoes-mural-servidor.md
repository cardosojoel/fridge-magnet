# Mural: arquivamento, lembretes e menções (A9, A10, A11) Implementation Plan

> **Nota do orquestrador (29/11/2026) — vale sobre o que o plano disser em contrário.**
> Este é o plano 4 de 6 das correções do code review de 06/11/2026, na ordem: push-e-sessao,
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

**Goal:** Fechar três falhas altas do mural: as rotas de foto passam a respeitar o arquivamento (A9), o lembrete de um recado apagado, arquivado ou sem lembrete deixa de tocar nos aparelhos dos outros membros (A10) e editar um recado deixa de apagar as menções dele (A11).

**Architecture:** A9 é só servidor: as três rotas de foto por id passam a usar a mesma busca que já esconde o arquivado (`RecadoController.loadRecadoOrNotFound`), e `downloadURLs` só assina foto de recado arquivado para o admin. A10 ganha uma rota nova, `POST /api/v1/recados/reminders/active`: o aparelho manda os ids dos recados que têm lembrete pendente nele e o servidor devolve quais continuam vivos (existem, não arquivados, com lembrete); o aparelho remove só os que o servidor não devolveu, e nunca remove nada se a consulta falhar. A poda roda depois de cada carga do mural, sem segurar o retorno da carga, e também quando o app volta a ficar ativo. A11 dá a `UpdateRecadoRequest.mentionedUserIDs` a semântica de presença (ausente ou nulo preserva, lista é o conjunto novo), o servidor valida só as menções acrescentadas (com filtro explícito de casa no auxiliar de validação), e o compose de edição pré-carrega as menções e só manda a lista quando a pessoa mexeu nela.

**Tech Stack:** Swift 6, Vapor 4 + Fluent sobre Postgres com RLS por `household_id` (`backend/`), SwiftUI multiplataforma (`client/`), pacote SPM `FridgeMagnetShared` (`Shared/`), XCTest/XCTVapor no backend e XCTest no cliente.

**Spec:** `docs/superpowers/specs/code-review-2026-11-06.md` (achados A9, A10, A11 e os relacionados B20, B22, B31, M30); critérios de `docs/superpowers/specs/prompts-reescritos.md` F2-01, F2-03, F2-04 e regras R1 a R7. Relatórios brutos: `.backup/code-review-2026-11-06/M4a-mural-backend.md`, `M4b-mural-cliente.md`.

---

## Desenho

O código de `main` (`d6504f5`) é o mesmo da revisão (`e702361`) em `backend/`, `client/` e `Shared/`: os commits depois dela só mexem em documentação. As linhas abaixo são as de hoje.

### A9 — rotas de foto e arquivamento

**Causa confirmada.** A regra "arquivado some para todos" vive num ponto só, `RecadoController.loadRecadoOrNotFound` (`backend/Sources/App/Controllers/RecadoController.swift:1158-1172`), que filtra `archivedAt == nil`. O plano 02-11 pôs o filtro ali para "toda rota existente herdar a invisibilidade sem ser editada uma por uma" (comentário em `:1153-1157`). Só que a função é `private`, e o `RecadoPhotoController` (feito numa onda paralela, antes do arquivamento existir) repete a busca à mão, sem o filtro:
- `presign`: `RecadoPhotoController.swift:74-79`;
- `confirm`: `:158-163`;
- `deletePhoto`: `:351-356`;
- `downloadURLs` (`:287-332`) busca as fotos por `recado_id ~~ recadoIDs` (`:301-304`) sem olhar o recado: não confere arquivamento, papel nem casa (só a RLS separa as casas).

O teste "toda rota" (`backend/Tests/AppTests/RecadoPinArchiveTests.swift:484-543`) lista nove rotas e deixa as quatro de foto de fora.

**Correção.** `loadRecadoOrNotFound` deixa de ser `private` (vira `static func` interna, como `resolvedCapturedAt` já é) e as três rotas de foto por id passam a chamá-la. Assim ficam 404 para todo papel, como as outras nove. `downloadURLs` resolve primeiro quais dos ids pedidos são visíveis para quem pede:
- casa do contexto, como filtro explícito além da RLS;
- `archivedAt == nil` quando o papel não é admin.

Depois busca as fotos só desses recados. O admin continua recebendo as fotos do painel de Arquivados (`client/FridgeMagnet/Features/Mural/ArchivedRecadosViewModel.swift:93-104`).

**Descartado.**
- Usar `loadRecadoOrNotFound` também em `downloadURLs`: ela dá 404 para todo papel, e o painel do admin ficaria sem fotos.
- Policy de RLS que esconda arquivados: quebraria o painel do admin e o desarquivar, e exigiria migração.
- *Decisão do planejador:* o filtro explícito por casa em `downloadURLs` entra junto. Custa uma linha e tira essa rota da lista das que dependem só da RLS (a lista do A17).
- *Decisão do planejador:* apagar ou mover o objeto da foto no arquivamento, para que um link já emitido pare de abrir. Quebraria o painel de Arquivados do admin e o desarquivar, que precisam da foto no mesmo lugar. Com o risco abaixo aceito, nada compensa esse custo.

**Risco aceito (decisão do Joel de 29/11/2026, item 8 das decisões):** uma URL de leitura assinada antes do arquivamento continua valendo até o fim da validade, que é de 1 h (`RecadoPhotoController.getExpirySeconds = 3600`, `RecadoPhotoController.swift:44`). Quem guardou o link de uma foto antes de o recado ser arquivado (pelo autor ou pelo admin) ainda consegue abrir a foto por até uma hora; a correção só impede que links novos sejam emitidos. A decisão aceita o link durar "até 1 hora", e por isso o plano não encurta a validade dos links de leitura do mural: `getExpirySeconds` continua 3600, e nenhuma tarefa mexe nele. Que o objeto também não seja apagado nem movido é decisão do planejador, registrada no Descartado acima, não do Joel.

Nenhum teste deste plano espera que um link já emitido pare de abrir. `testPhotoURLsOfArchivedRecadoGoOnlyToAdmin` só prova que nenhum link novo da foto arquivada é assinado para quem não é admin (`signedGetKeys` depois do arquivamento).

### A10 — lembrete de recado apagado ou arquivado

**Causa confirmada.** Cada aparelho agenda o lembrete localmente ao ver o recado num lote do feed. A reconciliação percorre só o lote recebido (`client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift:238-290`) e, de propósito, nunca toca recado ausente (`:227-229`): ausente pode ser só "fora desta página". O cancelamento por apagar ou arquivar só roda no aparelho de quem agiu:
- arquivar: `client/FridgeMagnet/Features/Mural/MuralFeedViewModel.swift:289-292`;
- apagar: `client/FridgeMagnet/Features/Mural/MuralFeedView.swift:282-285`.

O servidor não oferece sinal que separe "apagado ou arquivado" de "fora da página". As rotas estão em `RecadoController.swift:74-109`. O feed exclui arquivados (`:247`, `:281`), e o recado apagado some do banco (`destroy`, `:470-541`). Daí a contradição entre dois critérios do F2-04: "a reconciliação nunca cancela o lembrete de um recado que só não veio nesta página" contra "arquivar, apagar ou remover o lembrete cancela no aparelho". Com a informação de um lote só, o cliente não cumpre os dois.

**Correção (decisão do planejador).** É o desenho mais simples que cumpre os dois critérios: o aparelho pergunta pelos próprios pendentes, e o servidor diz quais estão vivos.
- **Rota** `POST /api/v1/recados/reminders/active`:
  - corpo `ActiveReminderLookupRequest { recadoIDs: [UUID] }`, no máximo `ActiveReminderLookupRequest.maxRecadoIDs = 100`; acima disso, 400 `validation`;
  - resposta `ActiveReminderLookupResponse { activeRecadoIDs: [UUID] }`, com os ids pedidos que existem na casa (RLS mais filtro explícito), não estão arquivados e têm o par de lembrete preenchido, na ordem do pedido e sem repetição;
  - mesma resposta para qualquer papel; apagado e arquivado são indistinguíveis, então a rota não vira oráculo de "este recado foi só arquivado".
- **Sem filtro de horário:** um recado vivo com disparo já passado continua ativo. É o que preserva um lembrete adiado (adiar reagenda sob o mesmo identificador, `RecadoReminderScheduler.swift:314-349`).
- **Cliente:** a poda é um método só, `MuralFeedViewModel.pruneOrphanReminders()` (interno, não privado):
  - lê os ids dos lembretes de recado pendentes neste aparelho;
  - se houver algum, consulta a rota;
  - remove só os pendentes cujo id não voltou;
  - qualquer falha da consulta (rede, 5xx, 404 de servidor antigo, corpo que não decodifica) não remove nada.
- **Duas entradas para a poda:**
  - `MuralFeedViewModel.load()` (primeira página, também pela recarga do topo), depois da reconciliação do lote. A poda sai numa `Task` guardada em `pruneTask`, sem segurar o retorno de `load()`: o indicador do puxar para atualizar não espera a consulta extra, e os testes aguardam `pruneTask?.value`;
  - a volta do app para a frente: `MuralFeedView` lê `@Environment(\.scenePhase)` e, num `.onChange(of: scenePhase)`, chama a poda quando a fase passa a `.active`, sem recarregar o feed e sem mudança visual. É o caso mais comum: o app ficou em segundo plano com o Mural aberto, e na volta a `.task` da tela não roda de novo. Hoje não existe nenhuma ligação com `scenePhase` no cliente (nenhuma ocorrência em `client/FridgeMagnet`); a `.task` de `MuralFeedView.swift:59-61` só roda quando a tela aparece.
  - Sem `initial: true` no `.onChange`: na abertura, a `.task` já faz a carga e a poda. Duas podas ao mesmo tempo são inofensivas, porque cada uma só retira o que o servidor disse que não vale e remover um identificador já removido não faz nada.
  - No Mac, a fase da cena acompanha a janela: esconder o app ou minimizar a janela muda a fase, mas só trocar para outro app com a janela visível pode não mudar, e aí a poda não roda nessa volta. A verificação humana, item 2, confere os dois aparelhos e esse caso do Mac.
- **A reconciliação do lote continua sem tocar em recado ausente.** Quem remove um ausente é só a poda, e só com a palavra do servidor.
- **A poda não pede permissão** e não roda sem permissão concedida (indeterminado ou negado devolve lista vazia): sem permissão, um lembrete pendente não toca, e isso não piora o M16.
- **Bônus:** o lembrete retirado na edição de um recado fora da primeira página também passa a sair dos outros aparelhos (parte do M30/B22). Mudança de horário fora da página continua como está (B22).

**Descartado.**
- `GET` com o conjunto vivo inteiro da casa: para ficar limitado precisaria de janela de horário, e a janela mata adiamentos longos.
- Lista de ids apagados ou arquivados desde um cursor: exige tabela de lápides (o apagado some do banco), migração, cursor por aparelho e política de retenção.
- Janela por `sequence` no cliente (sugestão do relatório do cliente): é heurística e ainda precisaria da rota por ids para recados antigos.
- `GET /recados/:id` por pendente: N requisições.
- Push silencioso de cancelamento: o F2-04 deixa lembrete por push remoto fora de escopo, e ele depende de C1 e A1.

**Limitação que fica (Perguntas abertas, item 1):** um aparelho em que o app não é aberto nem trazido de volta para a frente entre a exclusão e a hora do disparo ainda toca. Quem volta ao app com o Mural já aberto em segundo plano está coberto pela segunda entrada acima. É o espelho da limitação já aceita no F2-04 ("quem nunca abre o app até a hora do disparo não recebe naquele aparelho"). O plano adota por padrão deixar como está; o Joel ainda não respondeu.

### A11 — editar apaga as menções

**Causa confirmada.** São três pontas.
- **Tela:** `MuralFeedView.swift:105-116` monta o compose de edição com texto, localização e lembrete, sem as menções; `ComposeRecadoView.swift:45-57` nem tem o parâmetro. `ComposeRecadoViewModel.swift:81` começa com `selectedMentions = []`, o `init` (`:156-179`) não recebe menções, e `submit` (`:298`, `:313-321`) manda esse conjunto vazio. O seletor (`ComposeRecadoView.swift:104`) abre com `viewModel.selectedMentions`, por isso também abre vazio.
- **Contrato:** `Shared/Sources/FridgeMagnetShared/RecadoDTO.swift:446` decodifica a chave ausente como `[]`, e `:482` sempre emite a chave.
- **Servidor:** `RecadoController.swift:403-426` trata a lista como substituição e apaga o que não veio.

Mais uma causa, que o relatório consolidado não cita e o bruto do backend cita: `:392-401` revalida o conjunto inteiro contra os membros atuais. Corrigir só o cliente faria o salvamento de um recado que marcou alguém que já saiu da casa dar 422.

**Correção.**
- **Contrato** (*decisão do planejador*): `UpdateRecadoRequest.mentionedUserIDs: [UUID]?`, com semântica de presença.
  - Chave ausente ou nula: `nil`, preserva. O nulo não ganha caso próprio porque `[]` já diz "tirar todas", então não há o terceiro estado que justificou o `ReminderUpdate`.
  - `[]`: tira todas.
  - Lista: o conjunto novo inteiro.
  - O encode omite a chave quando `nil`.
  - O tipo passa a registrar a regra do B31: campo novo de `UpdateRecadoRequest` usa presença.
- **Servidor:** com `nil` não toca nenhuma linha de menção. Com lista, valida contra `household_members` só os ids acrescentados (os que já estavam no recado continuam válidos mesmo de quem saiu), remove os retirados e grava os acrescentados, e o push continua só para quem entrou.
- **Filtro de casa na validação** (*decisão do planejador*): o auxiliar `resolveHouseholdMemberUserIDs` (`RecadoController.swift:1201-1222`) consulta `household_members` sem filtro de casa (`:1214-1217`) e confia só na RLS. A policy dessa tabela também deixa ver as linhas do próprio requisitante em qualquer casa (`user_id = current_user_id`, `backend/Sources/App/Migrations/CreateHouseholdSchema.swift:65-70`). Hoje não é explorável, porque quem pede é sempre membro da casa do contexto, mas o plano passa a usar o auxiliar como validação principal da edição. Ele ganha o parâmetro `householdID` e o filtro `.filter(\.$household.$id == householdID)`; as três chamadas (`create` em `:168`, `update` em `:394`, `createComment` em `:700`) passam `context.householdID`. É uma linha e entra na lista do A17 das consultas que deixam de depender só da RLS.
- **Cliente:**
  - `ComposeRecadoViewModel` recebe `initialMentions` e ganha `mentionsTouched`, com o mesmo espírito de `reminderTouched`;
  - na edição, manda `mentionedUserIDs` só se a pessoa mexeu no seletor; senão manda `nil`;
  - a criação continua igual;
  - o seletor já abre pré-marcado, porque lê `viewModel.selectedMentions`.
- Na tela, o único toque é passar `initialMentions` de `MuralFeedView` para `ComposeRecadoView` e dali para o view model, sem mudar nada visual.

**Descartado.**
- Só pré-carregar no cliente, mantendo a substituição: um cliente que não fala de menção, ou de versão antiga, segue apagando, e o B31 pede presença.
- Revalidar o conjunto inteiro: dá o 422 acima.
- Enum de presença de três casos: sem ganho sobre `[UUID]?`.

**Pergunta ao Joel (Perguntas abertas, item 2):** ao mexer no seletor, um membro que saiu da casa some da seleção em silêncio, porque `MentionPickerViewModel.selectedMentions` só resolve quem está na lista de membros atual (`MentionPickerView.swift:57-63`). A marcação de quem saiu só se perde quando alguém mexe nas marcações, e o servidor aceita tanto mantê-la quanto tirá-la. Isso é decisão de produto:
- aceitar como está (este plano implementa assim);
- ou preservar. A alternativa barata é o compose, ao receber o resultado do seletor na edição, mesclar as menções iniciais cujo id não está na lista de membros que o seletor carregou. Fica só no cliente, sem tocar no servidor, e vira uma tarefa pequena depois da Task 3 se o Joel pedir.

**Efeito colateral aceito:**
- O B20 (tocar em Concluir antes de a lista carregar devolve vazio) continua aberto. Ele agora só pesa numa edição em que a pessoa abriu o seletor; antes, toda edição apagava.

### Ordem de publicação

Backend antes do app.
- **App novo contra servidor antigo:** a poda recebe 404 e não remove nada (seguro). A edição sem mexer em menção manda o corpo sem a chave, que o servidor antigo lê como `[]` e apaga, exatamente como hoje.
- **App antigo contra servidor novo:** continua mandando `mentionedUserIDs` sempre, e a correção do A11 só chega quando os aparelhos atualizarem.

Hoje não há backend publicado, então isso vale para o primeiro deploy.

---

## Global Constraints

- O cliente nunca é confiável: toda autorização e toda regra de negócio ficam no backend, com RLS por `household_id` e filtro explícito de casa nas consultas novas. O cliente só reflete o que o servidor responde. Nenhum segredo, nenhum detalhe de proteção (nome de tabela, policy, papel do banco) em código ou comentário do cliente.
- Validação no servidor em toda escrita e em toda entrada nova: tamanho da lista de ids (`ActiveReminderLookupRequest.maxRecadoIDs = 100`), menção acrescentada validada contra `household_members`, autoria antes de ler o corpo (ordem atual de `update` mantida).
- Recado de outra casa ou arquivado: 404 em rota por id, nunca 403. Ausente da resposta em rota de lote, sem erro.
- Nenhum dado sensível em log: nada de texto de recado, id de foto, chave de objeto, URL assinada nem id de recado em `req.logger` novo. Este plano não cria log novo.
- Nenhuma migração: o grupo não muda esquema nem policy. Se uma tarefa descobrir que precisa, cria migração nova; migração já aplicada nunca é editada.
- `MuralFeedView.swift` e `ComposeRecadoView.swift` estão sendo migrados para o pacote `MaterialDesign` (Plano B, Tasks 8 e 9). Neles só entra o repasse de `initialMentions` (Task 3) e, em `MuralFeedView`, a leitura de `scenePhase` com um `.onChange` que chama a poda (Task 6). Tudo localizado pelo símbolo (não pela linha), sem tocar em modificador visual. Toda lógica nova fica em view model, agendador, `APIClient`, `Shared` e backend.
- Parâmetros novos de `init` sempre com valor padrão, para não quebrar chamadas existentes (inclusive as dos testes do Plano B, como `ComposeRecadoView(mode: .editing(recadoID: UUID()), initialText: "x") { _ in }`).
- Swift 6 sem aviso novo de concorrência. Texto visível novo: nenhum; a rota nova só devolve mensagem de erro em português, no molde das existentes.
- Texto de aviso (decisão do Joel de 29/11/2026, item 3 das decisões): o aviso de menção e o lembrete de recado não levam trecho do recado. Quem implementa isso é o `2026-11-29-correcoes-casa-e-avisos.md`, combinado para rodar antes deste. Em 29/11/2026 esse plano ainda não existe na pasta `.backup/review-fixes-2026-11-29/`, e em `main` (`d6504f5`) as duas coisas ainda levam o texto: `RecadoReminderScheduler.schedule(recado:eventAt:offset:fireDate:identifier:)` monta `content.title` com `FMCopy.muralReminderNotificationTitle(text: recado.text, ...)`, e a chamada de `enqueueMentionPushes` dentro de `RecadoController.update` passa `text: normalizedText`. Nada aqui é garantia de que a decisão 3 já vale no ramo. Por isso:
  - a Task 2 (Step 0) e a Task 5 (Step 0) começam conferindo, no código como estiver, se o outro plano já passou. Se ainda houver texto do recado no aviso de menção de `update` ou no título do lembrete, o executor não corrige aqui (é escopo do outro plano), avisa o orquestrador e segue a tarefa, que não depende disso;
  - este plano não cria nem altera texto de aviso ou de lembrete: a chamada de `enqueueMentionPushes` em `update` mantém os argumentos que tiver, e o conteúdo montado por `RecadoReminderScheduler` (`schedule(...)` e `handleActionResponse(...)`) não é tocado;
  - nenhum texto novo de aviso leva conteúdo do recado. Se uma tarefa achar que precisa de um, para e pergunta ao orquestrador.
- Se o `2026-11-29-correcoes-casa-e-avisos.md` rodar antes, como combinado, as linhas citadas neste plano (as de `main` em `d6504f5`) podem ter mudado em `RecadoController.swift`, `RecadoReminderScheduler.swift` e nos testes de aviso. O executor localiza cada trecho pelo símbolo citado e lê o arquivo como estiver na hora.
- Testes do backend: `cd backend && swift test`, com Postgres local em 127.0.0.1:5432 e `FRIDGEMAGNET_APP_PASSWORD` e `FRIDGEMAGNET_OWNER_PASSWORD` no ambiente. Filtro por classe: `swift test --filter <Classe>`. Passou quando a saída termina com `Executed N tests, with 0 failures`.
- Testes do cliente: `xcodegen generate --spec client/project.yml` e depois `xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO`. Uma classe só com `-only-testing:FridgeMagnetTests/<Classe>`. Passou quando a saída tem `** TEST SUCCEEDED **`.
- Commits em português no formato do histórico: título `tipo(escopo): resumo`; linha em branco; `Em linguagem simples: <frase sem nome de arquivo, sem nome de tipo e sem sigla sem explicação>`; linha em branco; detalhes técnicos; por último, as linhas de autoria que o harness da sessão executora indicar. Commit só dos arquivos da tarefa, num worktree, nunca na `main`. Push só com pedido do Joel.
- Verificação que depende de aparelho físico, conta Apple ou segunda conta da família é do Joel: fica na seção "Verificação humana" e nunca é marcada como feita por quem executa o plano.
- Não ler `.env*`, `*.p8`, `*.pem`, `*.key` nem `client/Local.xcconfig`.

## Review Focus

1. **A consulta do conjunto vivo falha (sem rede, servidor fora, servidor antigo sem a rota).** O esperado é que nenhum lembrete seja removido. Teste: Task 6 `testLoadKeepsEveryPendingReminderWhenTheLiveSetLookupFails`.
2. **Lembrete de recado vivo que não veio na página, que já disparou e foi adiado, ou que é de outro módulo.** O esperado é que nenhum desses seja podado. Testes: Task 4 `testActiveRemindersReturnsOnlyRecadosStillLiveWithReminderForEveryRole` (disparo passado continua ativo), Task 5 `testPendingReminderRecadoIDsListsCalendarAndSnoozedRecadoRequestsOnly` e `testRecadoIDFromRequestIdentifierRoundTripsAndRejectsForeignIdentifiers`, Task 6 `testLoadCancelsPendingReminderOfRecadoTheServerNoLongerReportsAndKeepsTheRest`.
3. **Recado arquivado visto por papéis diferentes.** Nas rotas de foto por id, 404 para autor e admin. Em `downloadURLs`, nada para quem não é admin e as fotos para o admin. No conjunto vivo, "não ativo" para todos, sem distinguir apagado de arquivado. Testes: Task 1 `testArchivedRecadoIsNotFoundOnEveryRecadoRoute` e `testPhotoURLsOfArchivedRecadoGoOnlyToAdmin`; Task 4, o laço por papel. Fora do foco: um link de leitura emitido antes do arquivamento continua abrindo por até 1 h, risco aceito (decisão do Joel de 29/11/2026, Desenho A9). A revisão não cobra revogação desse link nem mudança em `getExpirySeconds`.
4. **Editar recado que marcou alguém que saiu da casa.** Salvar sem mexer, ou reenviando a marcação antiga, nunca dá 422 e não perde a linha. Acrescentar quem não é da casa continua 422 sem gravar nada. Testes: Task 2 `testPatchResendingMentionOfFormerMemberIsAcceptedAndKeepsTheRow` e `testPatchAddingNonMemberIsRejectedAndChangesNothing`.
5. **Corpo de edição sem a chave de menções, com a chave nula ou com lista vazia.** Ausente e nulo preservam, `[]` tira todas. A lista de ids da consulta de lembretes é limitada: 101 dá 400 tipado, 100 passa. Testes: Task 2 `testPatchWithoutMentionKeyOrWithNullPreservesMentions` e `testPatchWithExplicitEmptyMentionListClearsMentions`; Task 3 `testEditSaveWithUntouchedMentionsOmitsMentionKey`; Task 4 `testActiveRemindersRejectsListAboveTheCapWithTypedError`.
6. **App que volta para a frente com o Mural aberto.** A poda roda sem recarregar o feed, e a carga não fica presa à consulta extra. Os testes com transporte que trava nunca contam a consulta da poda como chamada do feed. Testes: Task 6 `testPruneOnItsOwnRemovesGoneReminderWithoutTouchingTheFeed`, e os testes existentes com `MuralFeedGatedTransport` e `MuralFeedArchiveGatedTransport` verdes; verificação humana item 2.

---

## Mapa de arquivos

```text
backend/Sources/App/Controllers/RecadoController.swift      Task 1 (loadRecadoOrNotFound interna), Task 2 (update e filtro de casa do auxiliar de menção), Task 4 (rota nova)
backend/Sources/App/Controllers/RecadoPhotoController.swift Task 1
backend/Tests/AppTests/RecadoPinArchiveTests.swift          Task 1
backend/Tests/AppTests/RecadoControllerTests.swift          Task 2
backend/Tests/AppTests/RecadoReminderTests.swift            Task 4
Shared/Sources/FridgeMagnetShared/RecadoDTO.swift           Task 2 (UpdateRecadoRequest), Task 4 (tipos da consulta)
client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift  Task 3
client/FridgeMagnet/Features/Mural/ComposeRecadoView.swift       Task 3 (só repasse do parâmetro)
client/FridgeMagnet/Features/Mural/MuralFeedView.swift           Task 3 (só repasse do parâmetro), Task 6 (scenePhase chama a poda)
client/FridgeMagnetTests/ComposeRecadoViewModelTests.swift       Task 3
client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift  Task 5
client/FridgeMagnetTests/RecadoReminderSchedulerTests.swift           Task 5
client/FridgeMagnet/Core/Networking/APIClient.swift              Task 6
client/FridgeMagnet/Features/Mural/MuralFeedViewModel.swift      Task 6
client/FridgeMagnetTests/MuralFeedViewModelTests.swift           Task 6
```

## Ordem e paralelismo

O plano executa num worktree só. Nele, a ordem padrão é toda em série: 1, 2, 3, 4, 5, 6, 7.

| Task | Depende de | Paralelo com (no mesmo worktree) | Sugestão de modelo (o orquestrador decide) |
|---|---|---|---|
| 1 A9 rotas de foto | — | 5, com commits em série | capaz (autorização) |
| 2 A11 contrato e servidor | 1 (mesmo arquivo do controller) | — | capaz (autorização e contrato) |
| 3 A11 cliente | 2 | — | leve |
| 4 A10 rota do conjunto vivo | 2 (mesmos arquivos de controller e de `Shared`) | — | capaz (zero-trust) |
| 5 A10 agendador | — | 1, com commits em série | leve |
| 6 A10 ligação no feed | 3 (mesmo `MuralFeedView.swift`), 4, 5 | — | capaz (caminho que apaga dado do aparelho) |
| 7 Verificação final | 1-6 | — | leve |

Por que quase nada corre em paralelo num worktree só:
- As tarefas de cliente (Task 2 Step 5, Tasks 3, 5 e 6) rodam `xcodegen generate` e `xcodebuild` no mesmo projeto e na mesma DerivedData. Duas execuções ao mesmo tempo travam o banco de build do Xcode, e regenerar o projeto durante a compilação de outra tarefa derruba o build. Elas correm em série entre si.
- O alvo de teste do cliente compila tudo do app e do pacote `Shared`. Uma tarefa que edita `Shared/Sources/FridgeMagnetShared/RecadoDTO.swift` (Tasks 2 e 4) enquanto outra compila o cliente dá falha falsa. Por isso as Tasks 2 e 4 também não correm ao lado de tarefa de cliente.
- As Tasks 1, 2 e 4 tocam `RecadoController.swift` e correm em série.
- `git add` e `git commit` simultâneos colidem no `index.lock`. Mesmo no único par permitido, os commits saem um de cada vez.

O único par seguro no mesmo worktree é a Task 1 (só arquivos de `backend/`, sem `Shared`) ao lado da Task 5 (só arquivos de `client/`): o build do backend fica em `backend/.build`, o do cliente na DerivedData, e nenhum dos dois edita o que o outro compila. Mais paralelismo que isso só com worktrees separados, um por linha de trabalho, juntando os ramos antes da Task 6.

---

### Task 1: A9 — rotas de foto respeitam o arquivamento

**Files:**
- Modify: `backend/Sources/App/Controllers/RecadoController.swift:1145-1172`
- Modify: `backend/Sources/App/Controllers/RecadoPhotoController.swift:74-79`, `:158-163`, `:287-332`, `:351-356`
- Test: `backend/Tests/AppTests/RecadoPinArchiveTests.swift:482-543` (tabela e teste existentes) e teste novo no mesmo arquivo

**Interfaces:**
- Consumes: `FakeObjectStorageClient` (actor declarado em `backend/Tests/AppTests/RecadoPhotoTests.swift:879`, interno ao alvo de teste; `markUploaded(key:)`, `signedPutKeys`, `signedGetKeys`, `deletedKeys`).
- Produces: `static func loadRecadoOrNotFound(_ recadoID: UUID, on db: any Database, includeArchived: Bool = false) async throws -> Recado` em `RecadoController`, agora interna (sem `private`). A Task 2 e a Task 4 não dependem disso.

- [ ] **Step 1: Escrever os testes que falham**

Em `RecadoPinArchiveTests`, acrescentar os dois auxiliares privados logo depois de `getArchived` (`:125-139`):

```swift
    /// Anexa UMA foto confirmada ao recado (presign → objeto marcado como enviado no duplo →
    /// confirm) e devolve o id da linha e a chave — as rotas de foto da tabela de 404 precisam
    /// de uma foto real do recado arquivado (A9).
    private static func attachConfirmedPhoto(
        app: Application,
        bearer: String,
        recadoID: UUID,
        fake: FakeObjectStorageClient
    ) async throws -> (photoID: UUID, objectKey: String) {
        var objectKey: String?
        try await app.testable().test(
            .POST, "/api/v1/recados/\(recadoID)/photos/presign",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(
                    PresignPhotoUploadRequest(slots: [PhotoUploadSlotRequest(contentType: "image/jpeg", byteSize: 1_000)]),
                    as: .json
                )
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .ok)
                objectKey = try res.content.decode(PresignPhotoUploadResponse.self).uploads.first?.objectKey
            }
        )
        let key = try XCTUnwrap(objectKey)
        await fake.markUploaded(key: key)

        var photoID: UUID?
        try await app.testable().test(
            .POST, "/api/v1/recados/\(recadoID)/photos/confirm",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(
                    ConfirmPhotoUploadRequest(photos: [ConfirmPhotoUploadItem(objectKey: key, capturedAt: nil)]),
                    as: .json
                )
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .created)
                photoID = try res.content.decode([ConfirmedPhotoDTO].self).first?.id
            }
        )
        return (try XCTUnwrap(photoID), key)
    }

    private static func postPhotoURLs(
        app: Application,
        bearer: String,
        recadoIDs: [UUID]
    ) async throws -> [RecadoPhotoURLsDTO] {
        var captured: PhotoDownloadURLsResponse?
        try await app.testable().test(
            .POST, "/api/v1/recados/photos/urls",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(PhotoDownloadURLsRequest(recadoIDs: recadoIDs), as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .ok)
                captured = try res.content.decode(PhotoDownloadURLsResponse.self)
            }
        )
        return try XCTUnwrap(captured).recados
    }
```

Em `assertAllRecadoRoutesReturn404`:
- a assinatura passa a ser `private static func assertAllRecadoRoutesReturn404(app: Application, bearer: String, recadoID: UUID, photoID: UUID) async throws`;
- o comentário passa de "nove operações" para "doze operações: as nove do recado e as três de foto por id (A9)";
- três entradas entram no fim de `routeCases`:

```swift
            .init(name: "pedir envio de foto", method: .POST, suffix: "/photos/presign", encodeBody: {
                try $0.content.encode(
                    PresignPhotoUploadRequest(slots: [PhotoUploadSlotRequest(contentType: "image/jpeg", byteSize: 1_000)]),
                    as: .json
                )
            }),
            .init(name: "confirmar foto", method: .POST, suffix: "/photos/confirm", encodeBody: {
                try $0.content.encode(
                    ConfirmPhotoUploadRequest(photos: [ConfirmPhotoUploadItem(objectKey: "chave-qualquer", capturedAt: nil)]),
                    as: .json
                )
            }),
            .init(name: "apagar foto", method: .DELETE, suffix: "/photos/\(photoID)", encodeBody: nil),
```

Substituir o corpo de `testArchivedRecadoIsNotFoundOnEveryRecadoRoute` por:

```swift
    func testArchivedRecadoIsNotFoundOnEveryRecadoRoute() async throws {
        try await TestSupport.withApp { app in
            let fake = FakeObjectStorageClient()
            app.objectStorageClient = fake
            let (_, members) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 3)
            let admin = members[0]
            let author = members[1]

            let recado = try await Self.postRecado(app: app, bearer: author.token, text: "arquivado e inalcançável")
            let photo = try await Self.attachConfirmedPhoto(app: app, bearer: author.token, recadoID: recado.id, fake: fake)
            try await Self.archive(app: app, bearer: author.token, recadoID: recado.id)
            let signedPutsBefore = await fake.signedPutKeys.count

            // As doze operações, rodadas DUAS vezes: como autor e como admin — invisível
            // para todo papel, inclusive quem poderia desarquivar.
            try await Self.assertAllRecadoRoutesReturn404(
                app: app, bearer: author.token, recadoID: recado.id, photoID: photo.photoID
            )
            try await Self.assertAllRecadoRoutesReturn404(
                app: app, bearer: admin.token, recadoID: recado.id, photoID: photo.photoID
            )

            let signedPutsAfter = await fake.signedPutKeys.count
            XCTAssertEqual(signedPutsAfter, signedPutsBefore, "nenhuma URL de envio é assinada para recado arquivado")
            let deletedKeys = await fake.deletedKeys
            XCTAssertTrue(deletedKeys.isEmpty, "nenhuma foto de recado arquivado sai do armazenamento por estas rotas")
        }
    }
```

Teste novo, logo depois dele:

```swift
    func testPhotoURLsOfArchivedRecadoGoOnlyToAdmin() async throws {
        try await TestSupport.withApp { app in
            let fake = FakeObjectStorageClient()
            app.objectStorageClient = fake
            let (_, members) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 3)
            let admin = members[0]
            let author = members[1]
            let third = members[2]

            let archived = try await Self.postRecado(app: app, bearer: author.token, text: "foto imprópria")
            let archivedPhoto = try await Self.attachConfirmedPhoto(
                app: app, bearer: author.token, recadoID: archived.id, fake: fake
            )
            let live = try await Self.postRecado(app: app, bearer: author.token, text: "foto do almoço")
            let livePhoto = try await Self.attachConfirmedPhoto(app: app, bearer: author.token, recadoID: live.id, fake: fake)
            try await Self.archive(app: app, bearer: admin.token, recadoID: archived.id)
            let signedBefore = await fake.signedGetKeys.count

            // Autor não admin e terceiro membro, com o id guardado de antes do arquivamento.
            for bearer in [author.token, third.token] {
                let recados = try await Self.postPhotoURLs(app: app, bearer: bearer, recadoIDs: [archived.id, live.id])
                XCTAssertEqual(recados.map(\.recadoID), [live.id], "recado arquivado não devolve foto a quem não é admin")
                XCTAssertEqual(recados.first?.photos.map(\.id), [livePhoto.photoID])
            }
            let signedForNonAdmins = await fake.signedGetKeys.dropFirst(signedBefore)
            XCTAssertFalse(
                signedForNonAdmins.contains(archivedPhoto.objectKey),
                "nenhuma URL de leitura da foto arquivada chega a ser assinada para quem não é admin"
            )

            // O painel de Arquivados do admin continua vendo a foto.
            let adminRecados = try await Self.postPhotoURLs(app: app, bearer: admin.token, recadoIDs: [archived.id])
            XCTAssertEqual(adminRecados.map(\.recadoID), [archived.id])
            XCTAssertEqual(adminRecados.first?.photos.map(\.id), [archivedPhoto.photoID])
        }
    }
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd backend && swift test --filter RecadoPinArchiveTests`
Expected: FAIL.
- `testArchivedRecadoIsNotFoundOnEveryRecadoRoute`: as três linhas de foto falham com "… deve responder 404 para recado arquivado", e o status de cada uma é diferente:
  - pedir envio: 200 (autor) e 403 (admin);
  - confirmar: 400 (autor), porque `chave-qualquer` cai na validação de formato da chave (`RecadoPhotoController.swift:190-198`), e 403 (admin);
  - apagar foto: 204 (autor), que apaga a foto de verdade, e 403 (admin);
  - as asserções finais também falham: `signedPutKeys` cresce com o pedido de envio do autor, e `deletedKeys` deixa de estar vazio.
- `testPhotoURLsOfArchivedRecadoGoOnlyToAdmin`: os não admin recebem `[archived.id, live.id]`.

- [ ] **Step 3: Implementar**

Em `RecadoController.swift`:
- `:1158`: `private static func loadRecadoOrNotFound(` vira `static func loadRecadoOrNotFound(`;
- no comentário de `:1147-1157`, uma frase a mais: "Interna (não `private`) de propósito: as rotas de foto por id de `RecadoPhotoController` usam esta mesma função, senão a invisibilidade do arquivado volta a ter duas cópias (A9)".

Em `RecadoPhotoController.swift`, nas três rotas por id, a busca manual vira a função comum:

```swift
        // Mesma busca de toda rota de recado por id: casa alheia (RLS) e recado arquivado
        // são 404 para qualquer papel (A9) — nunca uma cópia da consulta sem o filtro.
        let recado = try await RecadoController.loadRecadoOrNotFound(recadoID, on: req.scopedDB)
```
- `presign`: troca o `guard let recado … else { throw Abort(.notFound) }` de `:74-79` (o comentário "1. Carregar o recado sob RLS" passa a citar o arquivamento);
- `confirm`: o mesmo em `:158-163`;
- `deletePhoto`: o mesmo em `:351-356`.

Em `downloadURLs`, `guard req.householdContext != nil` (`:289-291`) vira `guard let context = req.householdContext else { throw Abort(.forbidden) }`. A busca de fotos (`:298-304`) passa a ser:

```swift
        // Quais dos ids pedidos este requisitante pode ver: casa do contexto (explícito, além
        // da RLS) e, para quem não é admin, só recado não arquivado — arquivado some do mural
        // de todos; só o painel de Arquivados do admin continua vendo as fotos (A9, D-15).
        // Id alheio, apagado ou arquivado simplesmente não aparece na resposta, sem erro.
        var visibleRecados = Recado.query(on: req.scopedDB)
            .filter(\.$household.$id == context.householdID)
            .filter(\.$id ~~ body.recadoIDs)
        if context.role != .admin {
            visibleRecados = visibleRecados.filter(\.$archivedAt == nil)
        }
        let visibleRecadoIDs = try await visibleRecados.all().map { try $0.requireID() }
        guard !visibleRecadoIDs.isEmpty else {
            return try Self.jsonResponse(PhotoDownloadURLsResponse(recados: []), status: .ok)
        }

        let photos = try await RecadoPhoto.query(on: req.scopedDB)
            .filter(\.$recado.$id ~~ visibleRecadoIDs)
            .sort(\.$position, .ascending)
            .all()
```
O resto da função (agrupar por recado e assinar na ordem de `body.recadoIDs`) fica igual.

- [ ] **Step 4: Rodar e ver passar**

Run: `cd backend && swift test --filter RecadoPinArchiveTests && swift test --filter RecadoPhotoTests`
Expected: as duas execuções terminam com `Executed N tests, with 0 failures`.

- [ ] **Step 5: Commit**

```bash
git add backend/Sources/App/Controllers/RecadoController.swift backend/Sources/App/Controllers/RecadoPhotoController.swift backend/Tests/AppTests/RecadoPinArchiveTests.swift
git commit -F- <<'EOF'
fix(mural): rotas de foto respeitam o recado arquivado

Em linguagem simples: ninguém consegue mais enviar ou apagar fotos de um recado arquivado, e só o administrador da casa continua vendo as fotos dele na pasta de arquivados.

As três rotas de foto por id passam a usar RecadoController.loadRecadoOrNotFound (agora interna) e respondem 404 para recado arquivado, para qualquer papel. downloadURLs filtra por casa e, para quem não é admin, exclui recados arquivados antes de assinar. O teste de "toda rota" cobre as três rotas de foto, e um teste novo cobre os links de leitura por papel. Achado A9 do code review de 06/11/2026.
EOF
```

---

### Task 2: A11 — menções com semântica de presença no contrato e no servidor

**Files:**
- Modify: `Shared/Sources/FridgeMagnetShared/RecadoDTO.swift:399-496` (`UpdateRecadoRequest`)
- Modify: `backend/Sources/App/Controllers/RecadoController.swift:392-426` (`update`, bloco de menções), `:1195-1222` (`resolveHouseholdMemberUserIDs`) e as chamadas dele em `:168` e `:700`
- Test: `backend/Tests/AppTests/RecadoControllerTests.swift` (auxiliares e quatro testes novos na seção `// MARK: Plano 02-02 — menções estruturadas`, depois de `testPatchReplacesMentionSetPreservingSurvivingRows`)

**Interfaces:**
- Consumes: nada de outra tarefa.
- Produces: `UpdateRecadoRequest.mentionedUserIDs: [UUID]?`. `nil` preserva, `[]` tira todas, lista é o conjunto novo. O init passa a ser `init(text: String?, mentionedUserIDs: [UUID]? = nil, location: RecadoLocationDTO? = nil, reminder: ReminderUpdate = .absent)`. O encode omite a chave quando `nil`. A Task 3 usa esse contrato.

- [ ] **Step 0: Conferir a pré-condição do aviso de menção (só leitura)**

O `2026-11-29-correcoes-casa-e-avisos.md` deve rodar antes e tirar o trecho do recado do aviso de menção (decisão do Joel de 29/11/2026, item 3). Confira no código como estiver, sem editar nada:

Run: `awk '/func update\(req/,/func destroy\(req/' backend/Sources/App/Controllers/RecadoController.swift | grep -n -A8 'enqueueMentionPushes('`
Expected: a chamada de `enqueueMentionPushes` dentro de `RecadoController.update` não leva mais o texto do recado (nada de `text: normalizedText` nem outro argumento com o texto). Se o comando não achar a chamada, porque o outro plano renomeou ou mudou a função, abra `update(req:)` e leia a chamada de aviso de menção perto do fim da função.

Se a chamada ainda levar o texto: não corrija nesta tarefa, porque é escopo do outro plano. Avise o orquestrador, com o trecho encontrado, e siga para o Step 1: nada desta tarefa depende do texto do aviso.

- [ ] **Step 1: Escrever os testes que falham**

Auxiliares privados em `RecadoControllerTests`, ao lado de `patchRecado` (`:75-105`):

```swift
    /// PATCH com corpo JSON LITERAL — "chave ausente" e "chave nula" só existem no fio; montar
    /// o tipo em Swift provaria o encode, não o contrato que o cliente real fala (A11).
    private static func patchRecadoRawJSON(
        app: Application,
        bearer: String,
        recadoID: UUID,
        json: String
    ) async throws -> (status: HTTPStatus, dto: RecadoDTO?, error: APIErrorResponse?) {
        var capturedStatus: HTTPStatus = .internalServerError
        var capturedDTO: RecadoDTO?
        var capturedError: APIErrorResponse?
        try await app.testable().test(
            .PATCH, "/api/v1/recados/\(recadoID.uuidString)",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                req.headers.contentType = .json
                req.body = ByteBuffer(string: json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
                if res.status == .ok {
                    capturedDTO = try res.content.decode(RecadoDTO.self)
                } else {
                    capturedError = try? res.content.decode(APIErrorResponse.self)
                }
            }
        )
        return (capturedStatus, capturedDTO, capturedError)
    }

    /// O próprio membro sai da casa pela rota de auto-serviço — é como a família real gera
    /// uma menção a quem já não é membro.
    private static func leaveHousehold(app: Application, bearer: String) async throws {
        try await app.testable().test(
            .DELETE, "/api/v1/households/current/membership",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .noContent)
            }
        )
    }
```

Testes:

```swift
    func testPatchWithoutMentionKeyOrWithNullPreservesMentions() async throws {
        try await TestSupport.withApp { app in
            let (household, members) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 3)
            let admin = members[0]
            let marked = [members[1].userID, members[2].userID]
            let posted = try await Self.postRecado(
                app: app, bearer: admin.token, text: "reunião às 19h", mentionedUserIDs: marked
            )
            let recadoID = try XCTUnwrap(posted.dto?.id)

            for json in [
                #"{"text":"reunião às 19h30"}"#,
                #"{"text":"reunião às 19h45","mentionedUserIDs":null}"#,
            ] {
                let patched = try await Self.patchRecadoRawJSON(app: app, bearer: admin.token, recadoID: recadoID, json: json)
                XCTAssertEqual(patched.status, .ok)
                let dto = try XCTUnwrap(patched.dto)
                XCTAssertEqual(
                    Set(dto.mentions.map(\.userID)), Set(marked),
                    "corpo que não fala de menção preserva as marcações: \(json)"
                )
            }
            let count = try await Self.countMentionRows(app: app, householdID: household.id, recadoID: recadoID)
            XCTAssertEqual(count, 2, "nenhuma linha de menção foi apagada")
        }
    }

    func testPatchWithExplicitEmptyMentionListClearsMentions() async throws {
        try await TestSupport.withApp { app in
            let (household, members) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 2)
            let admin = members[0]
            let posted = try await Self.postRecado(
                app: app, bearer: admin.token, text: "com marcação", mentionedUserIDs: [members[1].userID]
            )
            let recadoID = try XCTUnwrap(posted.dto?.id)

            let patched = try await Self.patchRecadoRawJSON(
                app: app, bearer: admin.token, recadoID: recadoID,
                json: #"{"text":"sem marcação","mentionedUserIDs":[]}"#
            )

            XCTAssertEqual(patched.status, .ok)
            XCTAssertEqual(patched.dto?.mentions.isEmpty, true, "lista vazia explícita tira todas as marcações")
            let count = try await Self.countMentionRows(app: app, householdID: household.id, recadoID: recadoID)
            XCTAssertEqual(count, 0)
        }
    }

    func testPatchResendingMentionOfFormerMemberIsAcceptedAndKeepsTheRow() async throws {
        try await TestSupport.withApp { app in
            let (household, members) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 3)
            let admin = members[0]
            let stays = members[1]
            let leaves = members[2]
            let posted = try await Self.postRecado(
                app: app, bearer: admin.token, text: "reunião na escola",
                mentionedUserIDs: [stays.userID, leaves.userID]
            )
            let recadoID = try XCTUnwrap(posted.dto?.id)
            try await Self.leaveHousehold(app: app, bearer: leaves.token)

            // O que o compose de edição manda quando a pessoa mexe em outra coisa do seletor:
            // o conjunto que já estava, inclusive quem saiu da casa.
            let patched = try await Self.patchRecado(
                app: app, bearer: admin.token, recadoID: recadoID, text: "reunião na escola às 18h",
                mentionedUserIDs: [stays.userID, leaves.userID]
            )

            XCTAssertEqual(patched.status, .ok, "reenviar uma marcação que já existia nunca é recusado")
            let dto = try XCTUnwrap(patched.dto)
            XCTAssertEqual(Set(dto.mentions.map(\.userID)), Set([stays.userID, leaves.userID]))
            let count = try await Self.countMentionRows(app: app, householdID: household.id, recadoID: recadoID)
            XCTAssertEqual(count, 2)
        }
    }

    func testPatchAddingNonMemberIsRejectedAndChangesNothing() async throws {
        try await TestSupport.withApp { app in
            let (household, members) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 2)
            let admin = members[0]
            let posted = try await Self.postRecado(
                app: app, bearer: admin.token, text: "original", mentionedUserIDs: [members[1].userID]
            )
            let recadoID = try XCTUnwrap(posted.dto?.id)

            let patched = try await Self.patchRecado(
                app: app, bearer: admin.token, recadoID: recadoID, text: "não deveria gravar",
                mentionedUserIDs: [members[1].userID, UUID()]
            )

            XCTAssertEqual(patched.status, .unprocessableEntity)
            XCTAssertEqual(patched.error?.code, .notHouseholdMember)
            let count = try await Self.countMentionRows(app: app, householdID: household.id, recadoID: recadoID)
            XCTAssertEqual(count, 1, "a marcação existente continua")
            let feed = try await Self.getFeed(app: app, bearer: admin.token)
            XCTAssertEqual(feed.page?.items.first { $0.id == recadoID }?.text, "original", "nem o texto foi gravado")
        }
    }
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd backend && swift test --filter RecadoControllerTests`
Expected: FAIL.
- `testPatchWithoutMentionKeyOrWithNullPreservesMentions` falha porque as marcações somem.
- `testPatchResendingMentionOfFormerMemberIsAcceptedAndKeepsTheRow` falha com 422 em vez de 200.
- Os outros dois já passam hoje e ficam como trava da regra.

- [ ] **Step 3: Implementar**

Em `UpdateRecadoRequest`:
- propriedade `public var mentionedUserIDs: [UUID]?`;
- init com `mentionedUserIDs: [UUID]? = nil`;
- `init(from:)` lê `self.mentionedUserIDs = try container.decodeIfPresent([UUID].self, forKey: .mentionedUserIDs)` (sem `?? []`);
- `encode(to:)` usa `try container.encodeIfPresent(mentionedUserIDs, forKey: .mentionedUserIDs)`.

Os comentários do tipo (`:399-403`, `:406-410`, `:438-442`, `:472-478`) passam a dizer:
- `mentionedUserIDs` tem semântica de PRESENÇA, como `reminder`: ausente ou nulo preserva as menções, `[]` tira todas e uma lista é o conjunto novo inteiro (A11);
- a localização é a única que continua com substituição;
- regra para campo novo deste tipo: semântica de presença, chave ausente nunca apaga nada (B31).

Em `resolveHouseholdMemberUserIDs` (`:1201-1222`):
- a assinatura passa a ser `private static func resolveHouseholdMemberUserIDs(_ requested: [UUID], householdID: UUID, on database: any Database) async throws -> [UUID]`;
- a consulta de `:1214-1217` ganha `.filter(\.$household.$id == householdID)` antes do filtro por `user_id`;
- o doc-comment (`:1195-1200`) ganha: "filtro explícito de casa além da RLS — a policy de `household_members` também mostra as linhas do próprio requisitante em qualquer casa, e a validação de menção não pode depender disso (A11, lista do A17)";
- as chamadas em `create` (`:168`) e `createComment` (`:700`) passam `householdID: context.householdID`; a de `update` está no bloco abaixo.

Em `RecadoController.update`, o trecho de `:392-426` (de `let requestedMentionIDs` até o fim do laço que grava as acrescentadas) vira:

```swift
        // Menções com semântica de PRESENÇA (A11): `nil` — chave ausente ou nula — não toca
        // nenhuma linha; uma lista é o conjunto novo inteiro. Só os ids ACRESCENTADOS passam
        // pela validação de pertença: uma marcação que já existia continua válida mesmo que a
        // pessoa tenha saído da casa depois (revalidar tudo daria 422 ao corrigir a digitação
        // de um recado antigo). Validação ANTES de qualquer gravação, como antes.
        let existingMentions = try await RecadoMention.query(on: req.scopedDB)
            .filter(\.$recado.$id == recadoID)
            .all()
        let existingMentionedUserIDs = Set(existingMentions.map(\.$mentionedUser.id))
        var removedMentions: [RecadoMention] = []
        var addedUserIDs: [UUID] = []
        if let requestedMentionIDs = body.mentionedUserIDs {
            let candidates = requestedMentionIDs.filter { !existingMentionedUserIDs.contains($0) }
            do {
                addedUserIDs = try await Self.resolveHouseholdMemberUserIDs(
                    candidates, householdID: context.householdID, on: req.scopedDB
                )
            } catch is MentionValidationError {
                return try Self.errorResponse(
                    code: .notHouseholdMember,
                    message: "Um ou mais pessoas marcadas não pertencem a esta casa.",
                    status: .unprocessableEntity
                )
            }
            let requestedSet = Set(requestedMentionIDs)
            removedMentions = existingMentions.filter { !requestedSet.contains($0.$mentionedUser.id) }
        }

        // As retiradas somem, as acrescentadas entram, as que permanecem mantêm o created_at
        // original. Só o conjunto ACRESCENTADO dispara push.
        for mention in removedMentions {
            try await mention.delete(on: req.scopedDB)
        }
        for mentionedUserID in addedUserIDs {
            let mention = RecadoMention(
                householdID: recado.$household.id,
                recadoID: recadoID,
                mentionedUserID: mentionedUserID
            )
            try await mention.save(on: req.scopedDB)
        }
```
`enqueueMentionPushes(... recipients: addedUserIDs ...)` (`:452-460` em `d6504f5`) fica como está: o bloco acima só produz `addedUserIDs`. Os outros argumentos dessa chamada e o texto do aviso são escopo do `2026-11-29-correcoes-casa-e-avisos.md` (aviso sem trecho do recado, decisão do Joel de 29/11/2026), combinado para rodar antes. Esta tarefa não os muda, nem para tirar o texto (se o Step 0 achou o texto ainda lá, o orquestrador já foi avisado), nem para devolvê-los ao formato antigo.

- [ ] **Step 4: Rodar e ver passar**

Run: `cd backend && swift test --filter RecadoControllerTests && swift test --filter RecadoMentionPushTests && swift test --filter RecadoReminderTests`
Expected: as três execuções terminam com `Executed N tests, with 0 failures`. Os testes antigos mandam a lista sempre, então a substituição explícita continua coberta por `testPatchReplacesMentionSetPreservingSurvivingRows` e o push só para quem foi acrescentado por `testPatchAddingOneMemberToExistingMentionsSendsOnlyToTheAddedMember`. O filtro de casa no auxiliar não muda comportamento visível hoje; os testes de menção recusada na criação de recado e de comentário (`RecadoControllerTests`, `RecadoMentionPushTests`) e os quatro novos desta tarefa são a trava de que ele não quebrou a validação.

- [ ] **Step 5: Conferir que o cliente ainda compila com o tipo novo**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' build CODE_SIGNING_ALLOWED=NO`
Expected: `** BUILD SUCCEEDED **`. `ComposeRecadoViewModel` passa `[UUID]` para um `[UUID]?`.

- [ ] **Step 6: Commit**

```bash
git add Shared/Sources/FridgeMagnetShared/RecadoDTO.swift backend/Sources/App/Controllers/RecadoController.swift backend/Tests/AppTests/RecadoControllerTests.swift
git commit -F- <<'EOF'
fix(mural): editar recado sem falar de menção preserva as marcações

Em linguagem simples: corrigir o texto de um recado deixa de apagar as pessoas marcadas nele, e uma marcação antiga continua valendo mesmo que a pessoa tenha saído da casa.

UpdateRecadoRequest.mentionedUserIDs vira [UUID]? com semântica de presença: ausente ou nulo preserva, [] tira todas, lista é o conjunto novo; o encode omite a chave quando nula. O PATCH valida contra os membros só os ids acrescentados e continua mandando push só para eles. resolveHouseholdMemberUserIDs passa a filtrar pela casa do contexto, além da RLS, nas três chamadas. Achado A11 (lado do contrato e do servidor) e regra de campo novo do B31.
EOF
```

---

### Task 3: A11 — compose de edição pré-carrega as menções e só manda a lista quando ela mudou

**Files:**
- Modify: `client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift:78-81`, `:156-179`, `:235-239`, `:312-321`
- Modify: `client/FridgeMagnet/Features/Mural/ComposeRecadoView.swift` (só o `init`, símbolo `init(mode:initialText:initialLocation:initialReminder:onSuccess:)`, hoje em `:45-57`)
- Modify: `client/FridgeMagnet/Features/Mural/MuralFeedView.swift` (só a chamada de `ComposeRecadoView` no ramo `if let editingRecado` de `composeSheet`, hoje em `:105-116`)
- Test: `client/FridgeMagnetTests/ComposeRecadoViewModelTests.swift` (seção `// MARK: setMentions(_:) (plano 02-06 Task 2)`, `:841-886`)

**Interfaces:**
- Consumes: `UpdateRecadoRequest(text:mentionedUserIDs: [UUID]?, location:reminder:)` da Task 2.
- Produces:
  - `ComposeRecadoViewModel.init(mode:initialText:initialLocation:initialReminder:initialMentions: [MentionDTO] = [], apiClient:photoUploadService:notificationCenter:)`;
  - `private(set) var mentionsTouched: Bool`;
  - `ComposeRecadoView.init(mode:initialText:initialLocation:initialReminder:initialMentions: [MentionDTO] = [], onSuccess:)`.

- [ ] **Step 1: Escrever os testes que falham**

No fim da seção de menções de `ComposeRecadoViewModelTests`. O auxiliar `recordedBodyJSON(_:)` já existe na classe, em `:893-897`.

```swift
    // MARK: Menções na edição (A11)

    private let ana = MentionDTO(userID: UUID(), displayName: "Ana")
    private let bruno = MentionDTO(userID: UUID(), displayName: "Bruno")

    func testEditModeOpensWithExistingMentionsPreselectedAndUntouched() {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(
            mode: .editing(recadoID: UUID()), initialText: "Reunião", initialMentions: [ana, bruno],
            apiClient: APIClient(transport: transport, baseURL: url())
        )

        XCTAssertEqual(sut.selectedMentions.map(\.userID), [ana.userID, bruno.userID], "o compose de edição abre com as marcações do recado")
        XCTAssertFalse(sut.mentionsTouched, "pré-carga não é mexer")
    }

    func testEditSaveWithUntouchedMentionsOmitsMentionKey() async throws {
        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(), status: 200), recorder: recorder)
        let sut = ComposeRecadoViewModel(
            mode: .editing(recadoID: UUID()), initialText: "Reunião às 19h", initialMentions: [ana, bruno],
            apiClient: APIClient(transport: transport, baseURL: url())
        )
        sut.text = "Reunião às 19h30"

        await sut.submit { _ in }

        let json = try await recordedBodyJSON(recorder)
        XCTAssertFalse(json.keys.contains("mentionedUserIDs"), "sem mexer, o corpo não fala de menção — o servidor preserva")
    }

    func testEditSaveAfterChangingMentionsSendsTheWholeNewSet() async throws {
        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(), status: 200), recorder: recorder)
        let sut = ComposeRecadoViewModel(
            mode: .editing(recadoID: UUID()), initialText: "Reunião", initialMentions: [ana, bruno],
            apiClient: APIClient(transport: transport, baseURL: url())
        )

        sut.setMentions([ana])
        await sut.submit { _ in }

        XCTAssertTrue(sut.mentionsTouched)
        let json = try await recordedBodyJSON(recorder)
        XCTAssertEqual(json["mentionedUserIDs"] as? [String], [ana.userID.uuidString], "mexeu: vai o conjunto novo inteiro")
    }

    func testEditSaveAfterRemovingEveryMentionSendsEmptyList() async throws {
        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(), status: 200), recorder: recorder)
        let sut = ComposeRecadoViewModel(
            mode: .editing(recadoID: UUID()), initialText: "Reunião", initialMentions: [ana],
            apiClient: APIClient(transport: transport, baseURL: url())
        )

        sut.setMentions([])
        await sut.submit { _ in }

        let json = try await recordedBodyJSON(recorder)
        XCTAssertEqual(json["mentionedUserIDs"] as? [String], [], "tirar todas é lista vazia explícita, nunca chave ausente")
    }
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/ComposeRecadoViewModelTests`
Expected: FAIL na compilação, com `extra argument 'initialMentions' in call` e `value of type 'ComposeRecadoViewModel' has no member 'mentionsTouched'`.

- [ ] **Step 3: Implementar no view model**

Em `ComposeRecadoViewModel`:
- logo depois de `selectedMentions` (`:81`):

```swift
    /// Marca de "mexeu nas menções nesta sessão" (A11) — mesmo papel de `reminderTouched`:
    /// `UpdateRecadoRequest.mentionedUserIDs` tem semântica de PRESENÇA, então a edição só
    /// manda a lista quando a pessoa confirmou o seletor; sem isso o corpo não fala de
    /// menção e o servidor preserva as marcações do recado (inclusive de quem saiu da casa).
    private(set) var mentionsTouched = false
```
- `init`: parâmetro `initialMentions: [MentionDTO] = []` entre `initialReminder` e `apiClient`, e `self.selectedMentions = initialMentions`, com um comentário de uma linha no molde dos de localização e lembrete;
- `setMentions(_:)` (`:237-239`) também faz `mentionsTouched = true`;
- em `submit`, ramo `.editing` (`:312-321`): `mentionedUserIDs: mentionsTouched ? mentionedUserIDs : nil`. O ramo `.new` não muda.

- [ ] **Step 4: Repassar o parâmetro nas duas telas (sem mudança visual)**

Estes dois arquivos podem já ter sido migrados pelo Plano B. Localize pelos símbolos, não pelas linhas.
- `ComposeRecadoView`: no `init` que hoje recebe `mode`, `initialText`, `initialLocation`, `initialReminder` e `onSuccess`, entra `initialMentions: [MentionDTO] = []` logo depois de `initialReminder`. Ele é repassado como `initialMentions: initialMentions` na construção de `ComposeRecadoViewModel` dentro de `State(initialValue:)`. Nada mais muda: o seletor de menção já abre com `viewModel.selectedMentions.map(\.userID)`, e a linha de chips já lê `viewModel.selectedMentions`.
- `MuralFeedView`: em `composeSheet`, no ramo `if let editingRecado`, a chamada `ComposeRecadoView(mode: .editing(recadoID: editingRecado.id), …, initialReminder: …)` ganha `initialMentions: editingRecado.mentions` como último argumento antes da closure. O comentário que já explica a pré-carga de localização e lembrete ganha uma frase: "As menções também vêm pré-carregadas (A11): o seletor abre marcado, e salvar sem mexer nele não fala de menção."

- [ ] **Step 5: Rodar e ver passar**

Run: `xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/ComposeRecadoViewModelTests`
Expected: `** TEST SUCCEEDED **`, com `testSetMentionsWithThreeMembersSendsAllThreeUserIDsOnSubmit` (modo novo) ainda verde.

- [ ] **Step 6: Commit**

```bash
git add client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift client/FridgeMagnet/Features/Mural/ComposeRecadoView.swift client/FridgeMagnet/Features/Mural/MuralFeedView.swift client/FridgeMagnetTests/ComposeRecadoViewModelTests.swift
git commit -F- <<'EOF'
fix(mural): a edição de recado abre com as pessoas marcadas

Em linguagem simples: ao editar um recado, as pessoas marcadas aparecem já selecionadas, e salvar sem mexer nelas não muda nenhuma marcação.

ComposeRecadoViewModel recebe initialMentions e ganha mentionsTouched; na edição, mentionedUserIDs só vai no corpo quando a pessoa confirmou o seletor (nil preserva no servidor). As telas só repassam editingRecado.mentions, sem mudança visual. Achado A11 (lado do cliente).
EOF
```

---

### Task 4: A10 — servidor responde quais lembretes continuam vivos

**Files:**
- Modify: `Shared/Sources/FridgeMagnetShared/RecadoDTO.swift` (tipos novos no fim do arquivo)
- Modify: `backend/Sources/App/Controllers/RecadoController.swift:74-109` (rota) e handler novo depois de `archivedList` (`:896-926`)
- Test: `backend/Tests/AppTests/RecadoReminderTests.swift` (auxiliares e três testes numa seção nova `// MARK: Conjunto vivo de lembretes (A10)`)

**Interfaces:**
- Consumes: `UpdateRecadoRequest` da Task 2 (o teste limpa o lembrete por JSON literal sem a chave de menções).
- Produces:
  - `public struct ActiveReminderLookupRequest: Codable, Sendable { public static let maxRecadoIDs = 100; public var recadoIDs: [UUID]; public init(recadoIDs: [UUID]) }`;
  - `public struct ActiveReminderLookupResponse: Codable, Sendable { public var activeRecadoIDs: [UUID]; public init(activeRecadoIDs: [UUID]) }`;
  - rota `POST /api/v1/recados/reminders/active`: 200 com a resposta; 400 `validation` acima do teto; 403 sem casa (middleware).

  A Task 6 consome os dois tipos e a rota.

- [ ] **Step 1: Escrever os testes que falham**

Auxiliares privados em `RecadoReminderTests`, depois de `findInFeed` (`:150-156`). Arquivar não ganha auxiliar novo: o arquivo já tem `recadoActionRequest(app:method:path:bearer:)` (`:402-422`, `@discardableResult`, devolve `(status, dto)`), usado pelos testes de fixar e arquivar, e o teste abaixo o reaproveita. Só `deleteRecado` é novo, porque não existe neste arquivo.

```swift
    private static func postActiveReminders(
        app: Application,
        bearer: String,
        recadoIDs: [UUID]
    ) async throws -> (status: HTTPStatus, response: ActiveReminderLookupResponse?, error: APIErrorResponse?) {
        var capturedStatus: HTTPStatus = .internalServerError
        var capturedResponse: ActiveReminderLookupResponse?
        var capturedError: APIErrorResponse?
        try await app.testable().test(
            .POST, "/api/v1/recados/reminders/active",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(ActiveReminderLookupRequest(recadoIDs: recadoIDs), as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
                if res.status == .ok {
                    capturedResponse = try res.content.decode(ActiveReminderLookupResponse.self)
                } else {
                    capturedError = try? res.content.decode(APIErrorResponse.self)
                }
            }
        )
        return (capturedStatus, capturedResponse, capturedError)
    }

    private static func deleteRecado(app: Application, bearer: String, recadoID: UUID) async throws {
        try await app.testable().test(
            .DELETE, "/api/v1/recados/\(recadoID.uuidString)",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .noContent)
            }
        )
    }
```

Testes:

```swift
    // MARK: Conjunto vivo de lembretes (A10)

    func testActiveRemindersReturnsOnlyRecadosStillLiveWithReminderForEveryRole() async throws {
        try await TestSupport.withApp { app in
            let (household, members) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 3)
            let admin = members[0]
            let author = members[1]
            let otherDevice = members[2]
            let eventAt = Self.wholeSecondDate(secondsFromNow: 7200)

            func postWithReminder(_ text: String) async throws -> UUID {
                let posted = try await Self.postRecado(
                    app: app, bearer: author.token, text: text, eventAt: eventAt, remindOffsetSeconds: 900
                )
                return try XCTUnwrap(posted.dto?.id)
            }

            let live = try await postWithReminder("dentista quinta 15h")
            let deleted = try await postWithReminder("consulta cancelada")
            let archived = try await postWithReminder("arquivado pelo admin")
            let cleared = try await postWithReminder("lembrete tirado na edição")
            let pastFire = try await postWithReminder("já tocou e foi adiado")
            let postedWithout = try await Self.postRecado(app: app, bearer: author.token, text: "sem lembrete")
            let withoutReminder = try XCTUnwrap(postedWithout.dto?.id)

            try await Self.deleteRecado(app: app, bearer: author.token, recadoID: deleted)
            let archivedResult = try await Self.recadoActionRequest(
                app: app, method: .PUT, path: "/api/v1/recados/\(archived)/archive", bearer: admin.token
            )
            XCTAssertEqual(archivedResult.status, .ok)
            let clearedPatch = try await Self.patchRecadoRawJSON(
                app: app, bearer: author.token, recadoID: cleared,
                json: #"{"text":"lembrete tirado na edição","eventAt":null,"remindOffsetSeconds":null}"#
            )
            XCTAssertEqual(clearedPatch.status, .ok)
            // Disparo no passado, recado vivo: é o caso do lembrete adiado no aparelho.
            try await Self.writeReminderDirectly(
                app: app, householdID: household.id, recadoID: pastFire,
                eventAt: Self.wholeSecondDate(secondsFromNow: -86_400), remindOffsetSeconds: 900
            )

            let (_, membersB) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 1)
            let postedB = try await Self.postRecado(
                app: app, bearer: membersB[0].token, text: "da outra casa", eventAt: eventAt, remindOffsetSeconds: 900
            )
            let foreign = try XCTUnwrap(postedB.dto?.id)

            let asked = [live, deleted, archived, cleared, pastFire, withoutReminder, foreign, UUID(), live]
            for bearer in [otherDevice.token, admin.token] {
                let result = try await Self.postActiveReminders(app: app, bearer: bearer, recadoIDs: asked)
                XCTAssertEqual(result.status, .ok)
                XCTAssertEqual(
                    result.response?.activeRecadoIDs, [live, pastFire],
                    "só recado da casa, existente, não arquivado e com lembrete — mesma resposta para qualquer papel, na ordem pedida, sem repetição"
                )
            }
        }
    }

    func testActiveRemindersRejectsListAboveTheCapWithTypedError() async throws {
        try await TestSupport.withApp { app in
            let (_, members) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 1)
            let bearer = members[0].token
            let tooMany = (0...ActiveReminderLookupRequest.maxRecadoIDs).map { _ in UUID() }

            let rejected = try await Self.postActiveReminders(app: app, bearer: bearer, recadoIDs: tooMany)
            XCTAssertEqual(rejected.status, .badRequest)
            XCTAssertEqual(rejected.error?.code, .validation)

            let atCap = try await Self.postActiveReminders(
                app: app, bearer: bearer, recadoIDs: Array(tooMany.prefix(ActiveReminderLookupRequest.maxRecadoIDs))
            )
            XCTAssertEqual(atCap.status, .ok)
            XCTAssertEqual(atCap.response?.activeRecadoIDs, [])
        }
    }

    func testActiveRemindersWithEmptyListAnswersEmpty() async throws {
        try await TestSupport.withApp { app in
            let (_, members) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 1)

            let result = try await Self.postActiveReminders(app: app, bearer: members[0].token, recadoIDs: [])

            XCTAssertEqual(result.status, .ok)
            XCTAssertEqual(result.response?.activeRecadoIDs, [])
        }
    }
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd backend && swift test --filter RecadoReminderTests`
Expected: FAIL na compilação, com `cannot find 'ActiveReminderLookupRequest' in scope`.

- [ ] **Step 3: Implementar os tipos em `Shared`**

No fim de `RecadoDTO.swift`, os dois tipos do bloco Interfaces, com doc-comment.
- O pedido: os ids de recado que ESTE aparelho tem com lembrete pendente; o servidor diz quais continuam vivos; `maxRecadoIDs` é o teto aplicado no servidor e respeitado pelo cliente (o próprio sistema limita as notificações pendentes de um app a 64).
- A resposta: só recado da casa, existente, não arquivado e com o par de lembrete, sem filtro de horário (um disparo já passado continua vivo, por causa do adiamento), na ordem do pedido e sem repetição.

Codable sintetizado: chave ausente no pedido é 400 do framework, como `PhotoDownloadURLsRequest`.

- [ ] **Step 4: Implementar a rota e o handler**

Em `boot`, logo depois de `scoped.put(":recadoID", "archive", use: archive)` (`:100`):

```swift
        // A10: o aparelho pergunta quais dos lembretes pendentes nele continuam vivos. Mesmo
        // molde de `POST photos/urls` (componentes constantes, sem disputa com `:recadoID`).
        scoped.post("reminders", "active", use: activeReminders)
```

Handler novo depois de `archivedList`:

```swift
    // MARK: POST /api/v1/recados/reminders/active

    /// A10 — dos ids pedidos, quais são recados desta casa que existem, não estão arquivados e
    /// têm o par de lembrete. Sem filtro de horário (o adiamento vive depois do disparo) e sem
    /// distinção de papel: apagado e arquivado respondem igual, então a rota não revela se um
    /// recado só foi arquivado. Teto de tamanho validado antes de qualquer consulta.
    @Sendable
    func activeReminders(req: Request) async throws -> Response {
        guard let context = req.householdContext else {
            throw Abort(.forbidden)
        }
        let body = try req.content.decode(ActiveReminderLookupRequest.self)
        guard body.recadoIDs.count <= ActiveReminderLookupRequest.maxRecadoIDs else {
            return try Self.errorResponse(
                code: .validation,
                message: "A lista de recados excede o tamanho máximo permitido.",
                status: .badRequest
            )
        }
        guard !body.recadoIDs.isEmpty else {
            return try Self.jsonResponse(ActiveReminderLookupResponse(activeRecadoIDs: []), status: .ok)
        }

        let rows = try await Recado.query(on: req.scopedDB)
            .filter(\.$household.$id == context.householdID)
            .filter(\.$id ~~ body.recadoIDs)
            .filter(\.$archivedAt == nil)
            .filter(\.$eventAt != nil)
            .filter(\.$remindOffsetSeconds != nil)
            .all()
        let active = Set(try rows.map { try $0.requireID() })
        var seen = Set<UUID>()
        let ordered = body.recadoIDs.filter { active.contains($0) && seen.insert($0).inserted }
        return try Self.jsonResponse(ActiveReminderLookupResponse(activeRecadoIDs: ordered), status: .ok)
    }
```

Atualizar o comentário de cabeçalho de `RecadoController` (`:24-30`) para citar a rota nova.

- [ ] **Step 5: Rodar e ver passar**

Run: `cd backend && swift test --filter RecadoReminderTests && swift test --filter RecadoControllerTests`
Expected: as duas execuções terminam com `Executed N tests, with 0 failures`.

- [ ] **Step 6: Commit**

```bash
git add Shared/Sources/FridgeMagnetShared/RecadoDTO.swift backend/Sources/App/Controllers/RecadoController.swift backend/Tests/AppTests/RecadoReminderTests.swift
git commit -F- <<'EOF'
feat(mural): servidor informa quais lembretes de recado continuam valendo

Em linguagem simples: o aplicativo passa a poder perguntar ao servidor quais avisos agendados no aparelho ainda correspondem a recados que existem, para apagar os de recados que foram removidos ou arquivados.

Rota POST /api/v1/recados/reminders/active com ActiveReminderLookupRequest (teto de 100 ids, 400 validation acima) e ActiveReminderLookupResponse. Devolve, na ordem pedida e sem repetição, os ids da casa que existem, não estão arquivados e têm o par de lembrete, sem filtro de horário e com a mesma resposta para qualquer papel. Parte do servidor do achado A10.
EOF
```

---

### Task 5: A10 — agendador lista e remove lembretes de recado pendentes

**Files:**
- Modify: `client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift:149-155` (identificador) e seção nova depois de `cancelReminder` (`:292-299`)
- Test: `client/FridgeMagnetTests/RecadoReminderSchedulerTests.swift` (seção nova `// MARK: - Poda pelo conjunto vivo (A10)` no fim da classe)

**Interfaces:**
- Consumes: nada de outra tarefa.
- Produces (todos em `RecadoReminderScheduler`, isolado no `@MainActor` como a classe):
  - `static func recadoID(fromRequestIdentifier identifier: String) -> UUID?`;
  - `func pendingReminderRecadoIDs() async -> [UUID]`, na ordem da lista do centro e sem repetição; vazio quando a autorização está `.notDetermined` ou `.denied`, e nunca pede permissão;
  - `func cancelReminders(recadoIDs: [UUID])`, que remove todos numa chamada e não chama nada com lista vazia.

  A Task 6 consome os três.

- [ ] **Step 0: Conferir a pré-condição do conteúdo do lembrete (só leitura)**

O `2026-11-29-correcoes-casa-e-avisos.md` deve rodar antes e tirar o trecho do recado do lembrete (decisão do Joel de 29/11/2026, item 3). Confira no código como estiver, sem editar nada:

Run: `awk '/private func schedule\(/,/^    }$/' client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift | grep -n -A3 'content.title'`
Expected: o título montado em `RecadoReminderScheduler.schedule(recado:eventAt:offset:fireDate:identifier:)` não usa mais `recado.text`. O adiado, em `handleActionResponse(...)`, reaproveita o título do aviso entregue, então segue o que `schedule(...)` montar. Se o comando não achar o trecho, porque o outro plano mudou a função, abra `schedule(...)` e leia a montagem de `content.title`.

Se o título ainda usar `recado.text`: não corrija nesta tarefa, porque é escopo do outro plano. Avise o orquestrador, com o trecho encontrado, e siga para o Step 1: nada desta tarefa depende do conteúdo do lembrete.

- [ ] **Step 1: Escrever os testes que falham**

```swift
    // MARK: - Poda pelo conjunto vivo (A10)

    func testRecadoIDFromRequestIdentifierRoundTripsAndRejectsForeignIdentifiers() {
        let id = UUID()

        XCTAssertEqual(
            RecadoReminderScheduler.recadoID(fromRequestIdentifier: RecadoReminderScheduler.requestIdentifier(for: id)), id
        )
        XCTAssertNil(RecadoReminderScheduler.recadoID(fromRequestIdentifier: "remedio-\(id.uuidString)-reminder"))
        XCTAssertNil(RecadoReminderScheduler.recadoID(fromRequestIdentifier: "recado-\(id.uuidString)"))
        XCTAssertNil(RecadoReminderScheduler.recadoID(fromRequestIdentifier: "recado-nao-e-um-id-reminder"))
        XCTAssertNil(RecadoReminderScheduler.recadoID(fromRequestIdentifier: "recado--reminder"))
        XCTAssertNil(RecadoReminderScheduler.recadoID(fromRequestIdentifier: ""))
    }

    func testPendingReminderRecadoIDsListsCalendarAndSnoozedRecadoRequestsOnly() async {
        let center = FakeNotificationCenter()
        let scheduled = UUID()
        let snoozed = UUID()
        center.pendingRequests = [
            pendingCalendarRequest(
                identifier: RecadoReminderScheduler.requestIdentifier(for: scheduled), fireDate: now.addingTimeInterval(3600)
            ),
            pendingSnoozedRequest(identifier: RecadoReminderScheduler.requestIdentifier(for: snoozed)),
            pendingSnoozedRequest(identifier: "remedio-\(UUID().uuidString)-dose"),
        ]
        let sut = makeScheduler(center: center)

        let ids = await sut.pendingReminderRecadoIDs()

        XCTAssertEqual(ids, [scheduled, snoozed], "agendado e adiado entram; identificador de outro módulo nunca entra na poda")
    }

    func testPendingReminderRecadoIDsWithoutPermissionReturnsNothingAndNeverAsks() async {
        for status in [UNAuthorizationStatus.notDetermined, .denied] {
            let center = FakeNotificationCenter()
            center.authorizationStatus = status
            center.pendingRequests = [pendingSnoozedRequest(identifier: RecadoReminderScheduler.requestIdentifier(for: UUID()))]
            let requester = FakeReminderAuthorizationRequester()
            let sut = makeScheduler(center: center, requester: requester)

            let ids = await sut.pendingReminderRecadoIDs()

            XCTAssertTrue(ids.isEmpty, "sem permissão nada toca, então não há o que podar (\(status.rawValue))")
            XCTAssertEqual(requester.requestCount, 0, "a poda nunca pede permissão")
        }
    }

    func testCancelRemindersRemovesExactlyTheGivenRecados() {
        let center = FakeNotificationCenter()
        let a = UUID(), b = UUID(), c = UUID()
        center.pendingRequests = [a, b, c].map {
            pendingSnoozedRequest(identifier: RecadoReminderScheduler.requestIdentifier(for: $0))
        }
        let sut = makeScheduler(center: center)

        sut.cancelReminders(recadoIDs: [a, c])
        sut.cancelReminders(recadoIDs: [])

        XCTAssertEqual(
            center.removedIdentifiers,
            [RecadoReminderScheduler.requestIdentifier(for: a), RecadoReminderScheduler.requestIdentifier(for: c)],
            "remove só os dados; lista vazia não remove nada"
        )
        XCTAssertEqual(center.pendingRequests.map(\.identifier), [RecadoReminderScheduler.requestIdentifier(for: b)])
    }
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/RecadoReminderSchedulerTests`
Expected: FAIL na compilação, com `type 'RecadoReminderScheduler' has no member 'recadoID'`.

- [ ] **Step 3: Implementar**

Identificador num ponto só: duas constantes privadas `private static let identifierPrefix = "recado-"` e `private static let identifierSuffix = "-reminder"`. `requestIdentifier(for:)` passa a montar `"\(identifierPrefix)\(recadoID.uuidString)\(identifierSuffix)"` (a mesma string de hoje). O inverso:

```swift
    /// Inverso de `requestIdentifier(for:)` — o ÚNICO ponto que lê o identificador de volta.
    /// Qualquer coisa que não seja exatamente `recado-<uuid>-reminder` (outro módulo, versão
    /// futura, malformado) devolve nulo e nunca entra na poda pelo conjunto vivo (A10).
    static func recadoID(fromRequestIdentifier identifier: String) -> UUID? {
        guard identifier.hasPrefix(identifierPrefix), identifier.hasSuffix(identifierSuffix) else { return nil }
        return UUID(uuidString: String(identifier.dropFirst(identifierPrefix.count).dropLast(identifierSuffix.count)))
    }
```

Seção nova `// MARK: - Poda pelo conjunto vivo do servidor (A10)` depois de `cancelReminder`:
- `pendingReminderRecadoIDs()` lê `center.readAuthorizationStatus()`; com `.notDetermined` ou `.denied`, devolve `[]` sem chamar `authorizationRequester`. Senão, mapeia `center.listPendingRequests()` por `recadoID(fromRequestIdentifier:)`, descarta nulos e repetidos e preserva a ordem.
- `cancelReminders(recadoIDs:)` faz `guard !recadoIDs.isEmpty`, e então um único `center.removePending(identifiers: recadoIDs.map(Self.requestIdentifier(for:)))`.
- O conteúdo do lembrete (título e corpo montados em `schedule(...)` e em `handleActionResponse(...)`) não muda nesta tarefa. Tirar dele o trecho do recado (decisão do Joel de 29/11/2026) é do `2026-11-29-correcoes-casa-e-avisos.md`, que roda antes e deixa o lembrete sem esse trecho; se o Step 0 achou o texto ainda lá, o orquestrador já foi avisado e esta tarefa continua sem tocar no conteúdo.

Atualizar dois comentários:
- em `reconcile`, o item "recados que **não** vieram no lote nunca são tocados" (`:227-229`) ganha: "a reconciliação do lote continua sem tocar em ausente; o único caminho que remove lembrete de recado ausente é a poda pelo conjunto vivo (`pendingReminderRecadoIDs` + `cancelReminders`, chamada por `MuralFeedViewModel.pruneOrphanReminders()` depois de cada carga do mural e quando o app volta para a frente), e só com a resposta do servidor";
- o de `cancelReminder` (`:294-296`) passa a citar a poda.

- [ ] **Step 4: Rodar e ver passar**

Run: `xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/RecadoReminderSchedulerTests`
Expected: `** TEST SUCCEEDED **`. Os testes de identificador determinístico existentes continuam verdes, porque a string não mudou.

- [ ] **Step 5: Commit**

```bash
git add client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift client/FridgeMagnetTests/RecadoReminderSchedulerTests.swift
git commit -F- <<'EOF'
feat(mural): o agendador de lembretes sabe listar e retirar os avisos de recado

Em linguagem simples: o aplicativo passa a conseguir ver quais avisos de recado estão agendados no aparelho e retirar só os escolhidos, sem tocar em avisos de outras partes do app e sem pedir permissão de notificação.

RecadoReminderScheduler ganha recadoID(fromRequestIdentifier:) (inverso do identificador, num ponto só), pendingReminderRecadoIDs() (vazio sem permissão, nunca pede) e cancelReminders(recadoIDs:). Base do cliente para o achado A10.
EOF
```

---

### Task 6: A10 — o feed poda os lembretes que o servidor não reconhece mais

**Files:**
- Modify: `client/FridgeMagnet/Core/Networking/APIClient.swift` (método novo depois de `photoDownloadURLs`, `:318-327`)
- Modify: `client/FridgeMagnet/Features/Mural/MuralFeedViewModel.swift:64-80` (comentário), `:84-106` (`load()`), propriedade `pruneTask` e método `pruneOrphanReminders()` novos depois de `fetchPhotoURLs` (`:132-144`)
- Modify: `client/FridgeMagnet/Features/Mural/MuralFeedView.swift` (só `@Environment(\.scenePhase)` e um `.onChange(of: scenePhase)` ao lado da `.task` que chama `viewModel.load()`, hoje em `:59-61`; localizar pelo símbolo, porque o Plano B pode ter migrado o arquivo)
- Test: `client/FridgeMagnetTests/MuralFeedViewModelTests.swift`:
  - rota nova no `MuralFeedStubTransport` (`:11-203`);
  - a mesma rota, respondida na hora com falha e fora da contagem, em `MuralFeedGatedTransport` (`:208-237`) e `MuralFeedArchiveGatedTransport` (`:337-381`);
  - quatro testes na seção `// MARK: Reconciliação do lembrete local` (`:1241-1336`).

**Interfaces:**
- Consumes:
  - da Task 4, `ActiveReminderLookupRequest(recadoIDs:)`, `ActiveReminderLookupRequest.maxRecadoIDs`, `ActiveReminderLookupResponse.activeRecadoIDs` e a rota `POST api/v1/recados/reminders/active`;
  - da Task 5, `pendingReminderRecadoIDs() async -> [UUID]` e `cancelReminders(recadoIDs:)`.
- Produces:
  - `func activeReminderRecadoIDs(_ recadoIDs: [UUID]) async throws -> Set<UUID>` em `APIClient`. Status diferente de 200 lança `APIClientError.http(status:)`; corpo inválido lança `.decoding`;
  - `func pruneOrphanReminders() async` em `MuralFeedViewModel`, interno (não privado), chamado por `load()` e por `MuralFeedView` na volta do app para a frente;
  - `@ObservationIgnored private(set) var pruneTask: Task<Void, Never>?` em `MuralFeedViewModel`, a poda em voo da última carga, para os testes aguardarem.

- [ ] **Step 1: Ensinar a rota nova aos transportes falsos**

Em `MuralFeedStubTransport`:

```swift
    /// Resposta simulada de `POST api/v1/recados/reminders/active` (A10). Padrão FALHA de
    /// propósito: um teste que não programa a rota nunca poda nada — e, como alguns testes
    /// usam o centro de notificações real, uma falha nunca remove lembrete real do aparelho
    /// de quem roda a suíte.
    enum ActiveRemindersOutcome {
        case success([UUID])
        case failure(status: Int)
    }
    private var activeRemindersOutcome: ActiveRemindersOutcome = .failure(status: 500)
    /// Um elemento por chamada, na ordem — os ids que o corpo daquela chamada pediu.
    private(set) var activeRemindersRequestedIDs: [[UUID]] = []

    func setActiveRemindersOutcome(_ outcome: ActiveRemindersOutcome) {
        activeRemindersOutcome = outcome
    }

    private func encodeActiveReminders(request: URLRequest, url: URL) throws -> (Data, HTTPURLResponse) {
        if let body = request.httpBody, let decoded = try? JSONDecoder().decode(ActiveReminderLookupRequest.self, from: body) {
            activeRemindersRequestedIDs.append(decoded.recadoIDs)
        }
        switch activeRemindersOutcome {
        case .success(let ids):
            let data = try ServerWire.encoder.encode(ActiveReminderLookupResponse(activeRecadoIDs: ids))
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        case .failure(let status):
            return (Data(), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }
```

No começo de `send(_:)`, antes de qualquer outro roteamento, entra `if url.path.hasSuffix("/reminders/active") { return try encodeActiveReminders(request: request, url: url) }`. Ele fica antes do fallback do feed, para não contar como chamada do feed em `callCount`.

Nos dois transportes que contam ou travam toda chamada que não reconhecem, `MuralFeedGatedTransport` e `MuralFeedArchiveGatedTransport`, a primeira linha de `send(_:)` passa a ser:

```swift
        // A10: a poda pelo conjunto vivo roda depois de toda carga e, nestes testes, sobre o
        // centro de notificações REAL (agendador padrão). Responde falha na hora, sem contar
        // como chamada do feed e sem travar — senão um lembrete de recado pendente no Mac de
        // quem roda a suíte viraria a "segunda chamada do feed" e o teste travaria só ali.
        if request.url!.path.hasSuffix("/reminders/active") {
            return (Data(), HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!)
        }
```

Sem isso, em `testArchiveSuccessRemovesCardLocallyBeforeReloadResolves` (`:1170-1199`) o POST da poda seria a segunda chamada de `MuralFeedArchiveGatedTransport` e ficaria travado à espera do `release()`; a recarga do arquivamento entraria depois e sobrescreveria a continuação guardada, e uma das duas nunca voltaria. Em `testInsertLocallyPutsNewRecadoFirstWithoutNetworkCall` (`:618-637`), a poda em segundo plano de `MuralFeedGatedTransport` poderia contar depois de `callCountBeforeInsert` e dar falha intermitente.

`MuralFeedConcurrencyGateTransport` e `MuralFeedReactionGatedTransport` não mudam: só travam a chamada com cursor ou a de reações, e a qualquer outra devolvem a página do feed com 200, que não decodifica como `ActiveReminderLookupResponse`. A poda recebe `.decoding` e não remove nada.

- [ ] **Step 2: Escrever os testes que falham**

Na seção de reconciliação de `MuralFeedViewModelTests`:

```swift
    // MARK: Poda pelo conjunto vivo (A10)

    /// Pendente com gatilho de calendário daqui a `seconds` — o lembrete que este aparelho
    /// agendou ao ver o recado num lote anterior.
    private func pendingReminder(for recadoID: UUID, firesIn seconds: TimeInterval = 86_400) -> UNNotificationRequest {
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: Date().addingTimeInterval(seconds)
        )
        return UNNotificationRequest(
            identifier: RecadoReminderScheduler.requestIdentifier(for: recadoID),
            content: UNMutableNotificationContent(),
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        )
    }

    func testLoadCancelsPendingReminderOfRecadoTheServerNoLongerReportsAndKeepsTheRest() async {
        let goneID = UUID()      // apagado ou arquivado em outro aparelho
        let offPageID = UUID()   // vivo, só não veio nesta página
        let inBatch = makeRecado(sequence: 2, eventAt: Date().addingTimeInterval(86_400), remindOffsetSeconds: 900)
        let transport = MuralFeedStubTransport(firstPage: .page(RecadoFeedPage(items: [inBatch], nextCursor: nil)))
        await transport.setActiveRemindersOutcome(.success([offPageID, inBatch.id]))
        let (sut, center) = makeReminderTestPair(transport: transport)
        center.pendingRequests = [pendingReminder(for: goneID), pendingReminder(for: offPageID)]

        await sut.load()
        await sut.pruneTask?.value

        XCTAssertEqual(
            center.removedIdentifiers, [RecadoReminderScheduler.requestIdentifier(for: goneID)],
            "só sai o lembrete do recado que o servidor não reconhece mais"
        )
        XCTAssertEqual(
            Set(center.pendingRequests.map(\.identifier)),
            Set([offPageID, inBatch.id].map(RecadoReminderScheduler.requestIdentifier(for:))),
            "o recado que só não veio nesta página continua com lembrete"
        )
        let asked = await transport.activeRemindersRequestedIDs
        XCTAssertEqual(asked.count, 1, "uma consulta por carga")
        XCTAssertEqual(Set(asked.first ?? []), Set([goneID, offPageID, inBatch.id]))
    }

    func testLoadKeepsEveryPendingReminderWhenTheLiveSetLookupFails() async {
        let goneID = UUID()
        let offPageID = UUID()
        let transport = MuralFeedStubTransport(firstPage: .page(RecadoFeedPage(items: [], nextCursor: nil)))
        // Sem programar a rota: o transporte responde 500.
        let (sut, center) = makeReminderTestPair(transport: transport)
        center.pendingRequests = [pendingReminder(for: goneID), pendingReminder(for: offPageID)]

        await sut.load()
        await sut.pruneTask?.value

        XCTAssertTrue(center.removedIdentifiers.isEmpty, "falha na consulta nunca apaga lembrete")
        XCTAssertEqual(
            Set(center.pendingRequests.map(\.identifier)),
            Set([goneID, offPageID].map(RecadoReminderScheduler.requestIdentifier(for:)))
        )
        guard case .loaded = sut.state else { return XCTFail("a falha da poda não põe o feed em erro") }
    }

    func testLoadWithoutPendingRemindersMakesNoLiveSetLookup() async {
        let transport = MuralFeedStubTransport(firstPage: .page(RecadoFeedPage(items: [makeRecado(sequence: 1)], nextCursor: nil)))
        await transport.setActiveRemindersOutcome(.success([]))
        let (sut, _) = makeReminderTestPair(transport: transport)

        await sut.load()
        await sut.pruneTask?.value

        let asked = await transport.activeRemindersRequestedIDs
        XCTAssertTrue(asked.isEmpty, "sem lembrete pendente não há consulta")
    }

    /// A entrada da volta do app para a frente (`MuralFeedView`, `scenePhase` → `.active`):
    /// só a poda, sem carga do feed.
    func testPruneOnItsOwnRemovesGoneReminderWithoutTouchingTheFeed() async {
        let goneID = UUID()
        let liveID = UUID()
        let transport = MuralFeedStubTransport(firstPage: .page(RecadoFeedPage(items: [], nextCursor: nil)))
        await transport.setActiveRemindersOutcome(.success([liveID]))
        let (sut, center) = makeReminderTestPair(transport: transport)
        center.pendingRequests = [pendingReminder(for: goneID), pendingReminder(for: liveID)]

        await sut.pruneOrphanReminders()

        XCTAssertEqual(center.removedIdentifiers, [RecadoReminderScheduler.requestIdentifier(for: goneID)])
        XCTAssertEqual(
            center.pendingRequests.map(\.identifier), [RecadoReminderScheduler.requestIdentifier(for: liveID)],
            "o recado vivo continua com lembrete"
        )
        let feedCalls = await transport.callCount
        XCTAssertEqual(feedCalls, 0, "a poda da volta ao app não recarrega o feed")
        let asked = await transport.activeRemindersRequestedIDs
        XCTAssertEqual(asked.count, 1)
    }
```

- [ ] **Step 3: Rodar e ver falhar**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/MuralFeedViewModelTests`
Expected: FAIL na compilação, com `value of type 'MuralFeedViewModel' has no member 'pruneTask'` e `value of type 'MuralFeedViewModel' has no member 'pruneOrphanReminders'`. Dos quatro testes, os que provam a correção são `testLoadCancelsPendingReminderOfRecadoTheServerNoLongerReportsAndKeepsTheRest` e `testPruneOnItsOwnRemovesGoneReminderWithoutTouchingTheFeed`; `testLoadKeepsEveryPendingReminderWhenTheLiveSetLookupFails` e `testLoadWithoutPendingRemindersMakesNoLiveSetLookup` são trava do comportamento seguro.

- [ ] **Step 4: Implementar o método do `APIClient`**

`activeReminderRecadoIDs(_:)` no molde de `photoDownloadURLs`:
- `Self.encoder.encode(ActiveReminderLookupRequest(recadoIDs: recadoIDs))`;
- `send(path: "api/v1/recados/reminders/active", method: "POST", body: body, requiresAuth: true)`;
- `guard response.statusCode == 200 else { throw APIClientError.http(status: response.statusCode) }`;
- `Set(try Self.decode(ActiveReminderLookupResponse.self, from: data).activeRecadoIDs)`.

O doc-comment diz que quem chama trata qualquer falha como "não sei" e não remove nada, e não cita nenhum detalhe de como o servidor decide.

- [ ] **Step 5: Ligar a poda em `MuralFeedViewModel.load()`**

Em `load()`, logo depois de `await reminderScheduler.reconcile(items + pinnedItems)` (`:105`), dentro do `do`:

```swift
            // Poda pelo conjunto vivo (A10) SEM segurar o retorno da carga: o indicador do
            // puxar para atualizar não espera a consulta extra. A referência fica guardada
            // para os testes aguardarem.
            pruneTask = Task { [weak self] in await self?.pruneOrphanReminders() }
```

Depois de `fetchPhotoURLs`, a propriedade e o método:

```swift
    /// Poda em voo disparada pela última carga (A10). Existe para os testes aguardarem
    /// (`await sut.pruneTask?.value`); a tela não lê, por isso fica fora da observação.
    @ObservationIgnored private(set) var pruneTask: Task<Void, Never>?

    /// Poda pelo conjunto vivo (A10): pergunta ao servidor quais dos lembretes pendentes
    /// NESTE aparelho continuam valendo e retira só os que ele não devolveu — recado apagado,
    /// arquivado ou que perdeu o lembrete em outro aparelho. Recado vivo fora desta página é
    /// devolvido pelo servidor e fica (a reconciliação do lote continua sem tocar em ausente).
    /// Qualquer falha da consulta não remove nada: na dúvida, o lembrete fica.
    ///
    /// Duas entradas: o fim de `load()` e a volta do app para a frente (`MuralFeedView`,
    /// `scenePhase` → `.active`), que não recarrega o feed. Duas podas ao mesmo tempo são
    /// inofensivas: cada uma só retira o que o servidor disse que não vale.
    func pruneOrphanReminders() async {
        let pending = Array(
            await reminderScheduler.pendingReminderRecadoIDs().prefix(ActiveReminderLookupRequest.maxRecadoIDs)
        )
        guard !pending.isEmpty else { return }
        guard let active = try? await apiClient.activeReminderRecadoIDs(pending) else { return }
        reminderScheduler.cancelReminders(recadoIDs: pending.filter { !active.contains($0) })
    }
```

O comentário de `reminderScheduler` (`:64-75`), que hoje diz "Quatro entradas de dado reconciliam … e NENHUMA quinta existe", passa a dizer que a carga inicial e a volta do app para a frente também podam pelo conjunto vivo do servidor. Também diz que essa poda é o único caminho que retira lembrete de recado ausente.

- [ ] **Step 6: Ligar a poda à volta do app para a frente em `MuralFeedView` (sem mudança visual)**

O arquivo pode já ter sido migrado pelo Plano B. Localize pelos símbolos, não pelas linhas.
- Nas propriedades da view, ao lado de `viewModel`: `@Environment(\.scenePhase) private var scenePhase`.
- Logo depois da `.task { await viewModel.load() }` do `body`:

```swift
        // A10: o app que volta para a frente com o Mural aberto não roda a `.task` de novo,
        // então a poda dos lembretes de recado apagado ou arquivado em outro aparelho também
        // roda aqui, sem recarregar o feed. Sem `initial: true`: na abertura, a `.task` acima
        // já carrega e poda.
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await viewModel.pruneOrphanReminders() }
            }
        }
```

Nada mais muda na tela: nenhum modificador visual, nenhum texto novo.

- [ ] **Step 7: Rodar e ver passar**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/MuralFeedViewModelTests`
Expected: `** TEST SUCCEEDED **`.
- Os quatro testes novos passam.
- Os testes de `callCount`, recarga e arquivamento seguem verdes, porque a rota nova não passa pelo contador do feed em nenhum dos transportes e responde falha por padrão.
- `testArchiveSuccessRemovesCardLocallyBeforeReloadResolves` e `testInsertLocallyPutsNewRecadoFirstWithoutNetworkCall` terminam sem travar, mesmo num Mac com notificação autorizada para o app.

A ligação de `MuralFeedView` não ganha teste automático neste plano: a lógica fica toda no view model, que é testado por `testPruneOnItsOwnRemovesGoneReminderWithoutTouchingTheFeed`, e a view só repassa a mudança de fase. Ela é coberta pela compilação desta execução e pela verificação humana, item 2.

- [ ] **Step 8: Commit**

```bash
git add client/FridgeMagnet/Core/Networking/APIClient.swift client/FridgeMagnet/Features/Mural/MuralFeedViewModel.swift client/FridgeMagnet/Features/Mural/MuralFeedView.swift client/FridgeMagnetTests/MuralFeedViewModelTests.swift
git commit -F- <<'EOF'
fix(mural): lembrete de recado apagado ou arquivado sai dos aparelhos dos outros

Em linguagem simples: quando alguém apaga ou arquiva um recado com lembrete, os outros membros deixam de receber o aviso dele quando abrem o mural ou voltam ao aplicativo, e nenhum aviso de recado que ainda existe é perdido.

Depois de cada carga do mural (sem segurar o retorno da carga) e quando o app volta a ficar ativo, o feed lê os lembretes de recado pendentes, consulta POST /api/v1/recados/reminders/active e retira só os que o servidor não devolveu; falha na consulta não remove nada. A reconciliação do lote continua sem tocar em recado ausente, o que resolve a contradição entre os dois critérios do lembrete. Os transportes de teste que travam respondem a rota nova na hora, fora da contagem do feed. Achado A10 (lado do cliente).
EOF
```

---

### Task 7: Verificação final do ramo

**Files:** nenhum arquivo novo.

- [ ] **Step 1: Suíte completa do backend**

Run: `cd backend && swift test`
Expected: última linha `Executed N tests, with 0 failures`, com N igual à contagem de antes (230, segundo a revisão) mais os 8 testes novos destas tarefas (1 da Task 1, que também amplia um existente; 4 da Task 2; 3 da Task 4).

- [ ] **Step 2: Suíte completa do cliente, com o build sem aviso novo**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E '\.swift:[0-9]+:[0-9]+: warning|\*\* TEST (SUCCEEDED|FAILED) \*\*'`
Expected: `** TEST SUCCEEDED **`, e nenhum aviso apontando para os arquivos tocados por este plano. Os 11 avisos já existentes, listados na revisão, podem aparecer, mas não em linha que este plano mudou.

- [ ] **Step 3: Conferir que nenhum log novo carrega dado sensível**

Run: `git diff main --unified=0 -- backend client Shared | grep -nE '^\+.*(logger|print\(|NSLog|os_log)'`
Expected: nenhuma linha.

- [ ] **Step 4: Escrever para o Joel o roteiro da "Verificação humana" abaixo e encerrar com `superpowers:finishing-a-development-branch`.** Nenhum item humano é marcado como feito sem o relato dele.

---

## Verificação humana (Joel)

Precisa de dois aparelhos com o app de teste, ou um aparelho e o Mac, com duas contas da mesma casa: A é o autor e admin, B é outro membro. O backend local precisa estar acessível aos dois. **Nada aqui é marcado como feito sem o seu relato.**

1. **Lembrete de recado apagado (A10).**
   1. Em A, poste "Teste lembrete apagado" com lembrete "na hora" para daqui a 10 minutos.
   2. Em B, abra o Mural e confirme que o recado aparece.
   3. Em A, apague o recado.
   4. Em B, puxe o Mural para atualizar.
   5. Espere passar a hora: B não pode tocar nenhum aviso.
2. **Lembrete de recado apagado com o app de B em segundo plano (A10).** É o uso mais comum e o caminho que o puxar para atualizar não cobre.
   1. Em A, poste "Teste segundo plano" com lembrete "na hora" para daqui a 10 minutos.
   2. Em B, abra o Mural, confirme que o recado aparece e mande o app para segundo plano com o Mural aberto: no iPhone, volte à tela inicial sem fechar o app; no Mac, esconda o app com Cmd+H ou minimize a janela.
   3. Em A, apague o recado.
   4. Em B, volte ao app e não puxe para atualizar.
   5. Espere passar a hora: B não pode tocar nenhum aviso.
   6. No Mac, diga também se trocar para outro app sem esconder a janela e voltar teve o mesmo efeito; o Desenho registra que pode não ter.
3. **Lembrete de recado arquivado pelo admin (A10).** Repita o item 1 com A arquivando, em vez de apagar, um recado postado por B (para provar que o admin arquiva recado alheio). Em B, puxe para atualizar. Nenhum aviso toca em B nem em A.
4. **Lembrete de recado que só está fora da tela (A10).**
   1. Em A, poste um recado com lembrete para daqui a 15 minutos.
   2. Em seguida, poste mais de 20 recados sem lembrete, para empurrar o primeiro para a segunda página.
   3. Em B, feche e abra o app; não role até o fim.
   4. O aviso do primeiro recado precisa tocar na hora em B.
5. **Lembrete adiado continua (A10).**
   1. Em B, quando um aviso de recado tocar, toque e segure e escolha "adiar 5 min".
   2. Abra o Mural e puxe para atualizar.
   3. O aviso adiado precisa tocar 5 minutos depois.
6. **Limitação a confirmar (A10).** Repita o item 1 sem abrir o app em B (nem trazê-lo de volta do segundo plano) depois de apagar em A. O aviso vai tocar em B. É a limitação descrita no Desenho; diga se ela é aceitável.
7. **Edição preserva as menções (A11).**
   1. Em A, poste "Reunião às 19h" marcando B e mais alguém.
   2. Em A, edite e mude para "Reunião às 19h30" sem abrir o seletor de marcar.
   3. Salve: o cartão, em A e em B, continua com as duas marcações.
   4. B não recebe um segundo aviso de menção.
   5. Abra a edição de novo: o seletor abre com as duas pessoas marcadas.
   6. Desmarque uma e salve: só ela some.
8. **Fotos do arquivado continuam no painel do admin (A9, regressão).** Este item não prova a correção: o recado arquivado já sumia do Mural antes dela, e o app não oferece como pedir os links de foto com o id antigo. A prova da correção é automática, `testPhotoURLsOfArchivedRecadoGoOnlyToAdmin` e `testArchivedRecadoIsNotFoundOnEveryRecadoRoute` (Task 1). O que este item confere é que a correção não tirou as fotos de quem ainda deve vê-las.
   1. Em A, arquive um recado com foto postado por B.
   2. Em B, a foto e o recado somem do Mural.
   3. Em A, a pasta de Arquivados mostra o recado com a foto.

**Perguntas para você responder junto com o relato** (as mesmas de "Perguntas abertas"):
- A10: o item 6 é aceitável?
- A11: ao mexer nas marcações de um recado antigo, a marcação de quem já saiu da casa pode sumir, ou deve ser preservada (Desenho, A11)?

A pergunta sobre o link de foto emitido antes do arquivamento saiu desta lista: você aceitou o risco em 29/11/2026 (Desenho, A9). O item 8 não testa esse link.

## Perguntas abertas

Continuam sem resposta do Joel. Para cada uma, o plano já implementa uma opção padrão, e nenhuma bloqueia a execução.

1. **Aparelho em que o app não é aberto pode ainda tocar o lembrete de um recado apagado? (A10)**
   - Padrão adotado: sim, fica como está. A poda roda na carga do Mural e na volta do app para a frente; um aparelho que não passa por nenhuma das duas até a hora do disparo ainda toca (Desenho, A10).
   - Como o Joel responde: verificação humana, item 6.
   - Se ele não aceitar, o caminho é push silencioso de cancelamento, que fica fora deste plano: depende de lembrete por push remoto, que o F2-04 deixa fora de escopo, e dos achados C1 e A1.
2. **Ao editar as marcações de um recado antigo, a marcação de quem já saiu da casa some ou é preservada? (A11)**
   - Padrão adotado: some, e só quando alguém mexe nas marcações. Salvar sem abrir o seletor preserva tudo, e o servidor aceita tanto manter quanto tirar (Desenho, A11).
   - Se o Joel pedir para preservar, entra uma tarefa pequena só no cliente, depois da Task 3: ao receber o resultado do seletor na edição, o compose mescla as menções iniciais cujo id não está na lista de membros que o seletor carregou.

Respondida e fora desta lista: o link de foto emitido antes do arquivamento continuar abrindo por até 1 h é risco aceito (decisão do Joel de 29/11/2026, Desenho A9).

## Cobertura do desenho

| Item | Tarefa |
|---|---|
| A9: presign, confirm e apagar foto com 404 para arquivado | Task 1 |
| A9: `downloadURLs` sem arquivado para quem não é admin; admin mantém | Task 1 |
| A9: rotas de foto no teste de "toda rota" | Task 1 |
| A10: conjunto vivo informado pelo servidor | Task 4 |
| A10: cliente reconcilia contra o conjunto, sem violar "nunca cancelar fora do lote" | Tasks 5 e 6 |
| A10: falha nunca apaga; sem pedido de permissão | Tasks 5 e 6 |
| A10: poda sem segurar a carga e também na volta do app para a frente | Task 6 |
| A10: transportes de teste com trava não contam a consulta da poda | Task 6 |
| A11: presença no tipo compartilhado e no servidor; validação só do acrescentado | Task 2 |
| A11: filtro explícito de casa no auxiliar de validação de menção | Task 2 |
| A11: pré-carga no modo edição e lista só quando mexeu | Task 3 |
| A9: link de foto já emitido vale até 1 h, risco aceito (decisão do Joel de 29/11/2026) | Desenho A9 e Review Focus 3; nenhuma tarefa |
| Aviso e lembrete sem trecho do recado (decisão do Joel de 29/11/2026) | `2026-11-29-correcoes-casa-e-avisos.md`, combinado para rodar antes; aqui, o Step 0 das Tasks 2 e 5 confere se ele já passou e avisa o orquestrador se não, e Global Constraints e as notas das Tasks 2 e 5 impedem que este plano mexa no texto |
| Perguntas abertas (A10 aparelho que não abre o app, A11 marcação de quem saiu) | Desenho, Perguntas abertas e Verificação humana |
| Verificação humana do F2-01, F2-03 e F2-04 ligada a estes achados | seção acima |

## Crítica não acatada

Nenhum item da crítica independente foi recusado: os nove procedem no código de `main` (`d6504f5`). Em dois deles o plano seguiu um caminho um pouco diferente do sugerido, e o motivo fica registrado:
- **Paralelismo.** A crítica sugere deixar só as tarefas de cliente em série e permitir que a parte de backend da 1, da 2 e da 4 corra ao lado delas. O plano é mais estrito: as Tasks 2 e 4 também editam `Shared/Sources/FridgeMagnetShared/RecadoDTO.swift` (`UpdateRecadoRequest` em `:399-496`; tipos novos no fim do arquivo), que o alvo de teste do cliente compila. Editar esse arquivo durante um `xcodebuild` de outra tarefa dá a mesma falha falsa que a crítica descreve. Só a Task 1, que não toca `Shared`, pode correr ao lado da Task 5.
- **Poda na volta do app.** A crítica dá como opções `MuralFeedView` ou `RootView`. O plano usa `MuralFeedView`, porque o view model é `@State` dessa tela (`MuralFeedView.swift:13`) e `RootView` não tem acesso a ele (`RootView.swift:89` só monta `MuralFeedView()` dentro do `TabView` de `InHouseholdView`).

Segunda conferência (veredito "pronto com correções", dois itens menores): os dois procedem e foram acatados, sem recusa.

- **Pré-condição do texto de aviso.** Procede: o `2026-11-29-correcoes-casa-e-avisos.md` não está em `.backup/review-fixes-2026-11-29/`, e em `main` (`d6504f5`) o título do lembrete ainda usa `recado.text` (`client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift:383-386`) e o aviso de menção de `update` ainda recebe `text: normalizedText` (`backend/Sources/App/Controllers/RecadoController.swift:452-460`). As notas deixaram de dar a decisão 3 como já valendo; as Tasks 2 e 5 ganharam um Step 0 de conferência só de leitura.
- **Atribuição no risco aceito do A9.** Procede: a decisão do Joel (item 8) só aceita o link durar até 1 h. Não apagar nem mover o objeto passou ao Descartado do A9 como decisão do planejador, e "antes de o admin arquivar" virou "antes de o recado ser arquivado", porque o autor também arquiva (`backend/Tests/AppTests/RecadoPinArchiveTests.swift:536`, o teste "toda rota" arquiva com o token do autor).
