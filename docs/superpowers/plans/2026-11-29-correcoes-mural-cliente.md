# Mural no cliente: compose e primeiro comentário (A12, A13, A14) Implementation Plan

> **Nota do orquestrador (29/11/2026) — vale sobre o que o plano disser em contrário.**
> Este é o plano 6 de 6 das correções do code review de 06/11/2026, na ordem: push-e-sessao,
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

**Goal:** Fechar três falhas altas do mural no cliente: a tela de novo recado deixa de fechar e jogar fora o recado quando a dica de lembrete vencido bloqueia o envio (A12), tocar de novo depois de uma falha de foto passa a reenviar só as fotos do mesmo recado, sem criar outro e sem subir de novo foto que já chegou, e foto sem link vira falha visível em vez de girar para sempre (A13), e todo cartão ganha um botão "Comentar" sempre visível, que abre o detalhe onde se escreve o primeiro comentário (A14).

**Architecture:** Só cliente. A decisão de fechar sai da tela e vai para o view model: `ComposeRecadoViewModel.submit` devolve um `SubmitOutcome` e chama `closeCompose` só em `.published`. Depois que o recado existe (`lastKnownRecadoID`), `submit` entra no caminho "só fotos" do mesmo recado: confirma de novo, com a mesma chave, a foto cujo confirm falhou, devolve as outras falhas para a fila, pede links, envia e confirma, sem nova criação ou edição e sem novo `onSuccess`. Uma foto só conta como enviada depois do confirm, e foto já publicada ou em voo não sai da tela (`canRemovePhoto(id:)`). As fotos sem link ficam `.failed`. O cartão ganha uma regra pura `RecadoCard.commentAffordances(commentCount:)` e um botão de texto "Comentar" ligado ao `onOpenDetail` que já existe. As telas só repassam sinais do view model e são localizadas pelo símbolo, porque estão sendo migradas para o `MaterialDesign` em paralelo.

**Tech Stack:** Swift 6 (modo 6, concorrência estrita), SwiftUI multiplataforma (`client/`), pacote `FridgeMagnetShared` (`Shared/`, só consumido), pacote local `MaterialDesign` (`desing-system/`, só consumido, quando já ligado), XCTest no cliente, XcodeGen.

**Spec:** `docs/superpowers/specs/code-review-2026-11-06.md` (achados A12, A13, A14); critérios de `docs/superpowers/specs/prompts-reescritos.md` F2-01, F2-03, F2-04 e regras R1 a R7. Relatório bruto: `.backup/code-review-2026-11-06/M4b-mural-cliente.md`. Planos que rodam antes e por baixo deste: `docs/superpowers/plans/2026-11-29-correcoes-mural-servidor.md` (A11 mexe em `ComposeRecadoViewModel`) e `docs/superpowers/plans/2026-11-29-material-design-system-aplicacao.md` (Plano B, Tasks 8 e 9 reescrevem as telas do mural).

---

## Desenho

O código de `main` (`d6504f5`) é igual ao da revisão (`e702361`) em `client/`, `Shared/` e `backend/`: `git diff --stat e702361 d6504f5 -- client Shared backend` sai vazio. As linhas abaixo são as de hoje em `main`; nas tarefas, as telas são localizadas pelo símbolo.

### A12: a dica de lembrete vencido fecha o compose

**Causa confirmada.**
- `ComposeRecadoViewModel.submit` (`client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift:286-290`): quando o disparo calculado já passou, preenche só `reminderInvalidHint` e retorna. `errorMessage` continua `nil`.
- `ComposeRecadoView.submitButton` (`client/FridgeMagnet/Features/Mural/ComposeRecadoView.swift:175-183`): depois do `await`, decide fechar só por `viewModel.errorMessage == nil` (`:180`) e chama `dismiss()`. O compose fecha com texto, fotos, menções, localização e lembrete, e nada foi publicado.
- O contrato "fecha quando não há `errorMessage`" também está escrito nos comentários da tela (`:36-43`, `:164-169`). O teste `testSubmitWithReminderWhoseFireTimePassedWhileComposingIsBlockedWithoutNetworkCall` (`client/FridgeMagnetTests/ComposeRecadoViewModelTests.swift:950-966`) diz "a tela continua aberta", mas só confere que `onSuccess` não rodou. Quem fecha é a tela, e o teste não passa por ela.

**Correção.**
- `submit` passa a devolver `SubmitOutcome` (`@discardableResult`): `.alreadyInFlight`, `.blockedByReminder`, `.failed`, `.publishedWithPhotoFailures`, `.published`.
- Ganha o parâmetro `closeCompose: () -> Void = {}`, chamado **só** em `.published`. A tela passa `{ dismiss() }` e não decide mais nada.
- O teste exercita o fechamento pelo contador de `closeCompose`.
- *Decisão do planejador:* fechar por callback do view model, e não por `if outcome == .published` na tela. Assim a regra inteira fica no lugar testado, e a tela vira uma linha de ligação que o Plano B pode reestilizar sem risco.

**Descartado.**
- Só acrescentar `reminderInvalidHint == nil` à condição da tela: a regra continuaria implícita, espalhada por dois arquivos e sem teste, e o próximo estado de bloqueio repetiria o defeito.
- Fazer a dica preencher `errorMessage`: o contrato de interface manda a dica sob a linha de lembrete, e não no rodapé de erro.

### A13: Postar de novo cria recados duplicados; foto sem link gira para sempre

**Causa confirmada.**
- O recado é criado ou salvo antes das fotos (`ComposeRecadoViewModel.swift:296-325`), e `onSuccess` roda mesmo com falha de foto (`:327`). No modo novo, `MuralFeedView.composeSheet` liga `onSuccess` a `insertLocally`, que insere sem deduplicar (`client/FridgeMagnet/Features/Mural/MuralFeedViewModel.swift:191-195`).
- Com falha de foto a tela fica aberta (por `errorMessage`), e `mode` continua `.new`. Um segundo toque em Postar chama `createRecado` de novo (`:303`). No modo edição, chama `updateRecado` de novo.
- Presign recusado (`:377-384`, os dois `catch`) retorna sem mudar o estado das fotos. Elas ficam `.pending`, que a tela desenha com o mesmo indicador de "enviando" (`ComposeRecadoView.swift:359-362`).
  - `retryUpload` só aceita `.failed` (`:341`), e `canSubmit` conta `.pending` como aproveitável (`:141-146`).
  - Sobra só o caminho de criar outro recado.
- **Causa a mais, que o relatório não cita:** presign que devolve menos links do que fotos deixa as que sobraram em `.pending` para sempre, porque `zip(pending, presigned.uploads)` (`:391`) corta em silêncio.
- **Causa a mais:** num recado só de foto em que todas falharam, `canSubmit` fica falso (`:138-148`). O teste `testCanSubmitFalseWithEmptyTextWhenAllPhotosFailed` (`ComposeRecadoViewModelTests.swift:451-469`) trava esse comportamento. Com a correção, ele muda de sentido (Task 2).
- **Corridas que a correção abriria:**
  - `retryUpload` só marca `.uploading` depois do presign (`:345-350`). Enquanto o link da retentativa não volta, a foto continua `.failed`, `canSubmit` continua verdadeiro e o novo "enviar fotos" do Postar pegaria a mesma foto, que subiria duas vezes.
  - `retryUpload` marca `.uploaded(objectKey:)` (`:352`) **antes** do confirm (`:355`). Durante o `await` do confirm, `hasUploadInFlight` e `isSubmitting` são falsos, `canSubmit` é verdadeiro e o rótulo novo já seria "Concluir". Um toque ali rodaria `finishPublication`, fecharia a tela e devolveria `.published` com o confirm em voo; se ele falhasse, o `catch` (`:362-364`) marcaria `.failed` num view model que ninguém mais vê, e a foto sumiria sem aviso.
- **Remover foto depois de publicar engana:** `removePhoto(id:)` só tira a foto da lista local (`:231-233`), e o "x" (`removeStagedPhotoButton`, `ComposeRecadoView.swift:388-397`) aparece em toda página do carrossel (`:329`). Com a tela que agora fica aberta depois de publicar, tirar uma foto `.uploaded` (já confirmada no servidor) e tocar em "Concluir" faria a pessoa achar que o recado ficou sem ela. Tirar uma `.uploading` deixaria um envio em voo sem dono na tela.
- **Confirm que falhou vira foto em dobro:** quando o confirm do lote falha, `markFailed(keys:)` (`:419`, `:429-435`) volta a foto a `.failed` e esquece a chave, embora os bytes já estejam no armazenamento. Se o servidor gravou e só a resposta se perdeu, a foto já está no recado. A retentativa pede link novo, ganha chave nova e confirma de novo; o servidor ignora chave repetida (`backend/Sources/App/Controllers/RecadoPhotoController.swift:203-208`, `existingKeys`/`newKeys`), mas não tem como reconhecer uma chave nova como a mesma foto, e o recado fica com ela duas vezes. `retryUpload` já tinha o defeito; o caminho "só fotos" o levaria para o botão principal.

**Correção.**
- **O recado existe:** com `lastKnownRecadoID` preenchido, `submit` não cria nem salva de novo.
  - Primeiro confirma de novo, com a mesma chave, cada foto cujo confirm tinha falhado (Task 3). Depois devolve as outras fotos `.failed` para `.pending`, roda `uploadPendingPhotos(recadoID:)` no mesmo recado e termina pela mesma regra de fechamento do A12.
  - Não chama `onSuccess` de novo, para o feed não duplicar o cartão.
  - Não revalida o lembrete: o servidor já aceitou o par.
- **Sem link, a foto falha:**
  - presign recusado (teto, tipo, servidor fora) marca como `.failed` todas as fotos daquele pedido;
  - resposta com menos links marca as que sobraram;
  - as mensagens de hoje continuam.
- **Botão depois de publicar:**
  - `canSubmit` fica verdadeiro sempre que não há envio em voo;
  - o rótulo sai de `submitLabel` e mostra "Postar" ou "Salvar" antes de publicar, "Enviar fotos" quando há foto pendente ou falhada e "Concluir" quando não sobra nada; neste último caso o toque só fecha;
  - textos novos em `FMCopy`.
- **Conteúdo travado depois de publicar** (*decisão do planejador*): a legenda e as linhas de menção, local e lembrete ficam desabilitadas quando `isRecadoPublished` é verdadeiro. Sem isso, a pessoa mudaria o texto depois da publicação, tocaria em "Enviar fotos" e a mudança se perderia em silêncio. Nas fotos continuam valendo adicionar e tentar de novo; remover só vale para foto que ainda não está no recado (regra abaixo).
- **Foto publicada não sai da tela** (*decisão do planejador*, pedida pela crítica): `canRemovePhoto(id:)` diz, no view model, se a foto pode sair.
  - Antes de publicar, toda foto sai (é rascunho).
  - Depois de publicar, só sai foto `.pending` ou `.failed`, e a partir da Task 3 só `.failed` sem chave à espera de confirm, porque essa pode já estar no recado.
  - `removePhoto(id:)` ignora os outros casos, e a tela esconde o "x" quando a regra nega.
  - Quando a remoção deixa o recado publicado sem foto `.pending` ou `.failed`, `removePhoto` limpa `errorMessage`: o rótulo vira "Concluir", e a mensagem antiga de falha parcial não pode continuar no rodapé.
- **Foto só conta como enviada depois do confirm** (Task 2): em `retryUpload`, a foto fica `.uploading` desde o pedido do link até o confirm voltar com sucesso, e só então vira `.uploaded`.
- **Confirm que falhou é refeito com a mesma chave** (Task 3):
  - a foto guarda a chave (`StagedPhoto.unconfirmedObjectKey`) quando os bytes subiram e o confirm falhou por motivo que não seja "a foto não chegou";
  - no reenvio (botão principal ou retentativa por foto), essa foto é confirmada de novo com a mesma chave, uma por pedido, antes de qualquer link novo;
  - se o servidor responde que a foto não chegou ao armazenamento (`.photoNotUploaded`), ele não gravou nada (a checagem de chegada roda inteira antes de gravar, `RecadoPhotoController.swift:240-251` antes de `:253`), e a foto volta a subir do zero.
- **Sem corrida:**
  - `retryUpload` marca `.uploading` antes do presign, só marca `.uploaded` depois do confirm e não roda com `submit` em voo;
  - `submit` não roda com envio de foto em voo (devolve `.alreadyInFlight`), o que agora cobre também o confirm da retentativa.

**Descartado.**
- Chave de idempotência na criação (o cliente manda um id, o servidor deduplica): exige coluna, índice único e migração para um defeito que é só do fluxo do cliente. Recado duplicado pelo próprio autor não fura autorização nem isolamento. Fica como reforço possível, se o Joel quiser (perguntas).
- Fechar a tela depois de publicar e deixar as falhas só no feed: a pessoa perderia as fotos que falharam, que só existem na memória do compose.
- Chamar `onSuccess` de novo depois de reenviar as fotos: `insertLocally` duplicaria o cartão. Mostrar as fotos novas no cartão é o achado médio "Recado recém-postado com foto aparece sem a foto", fora deste grupo.
- Deixar remover foto já publicada e apagá-la no servidor: exige rota de apagar foto, que não existe, e é mudança de backend fora deste grupo.
- Reconfirmar em lote as fotos com chave guardada: se uma das chaves faltasse no armazenamento, o servidor recusaria o lote inteiro com `.photoNotUploaded`, e o cliente não saberia quais das outras já estavam gravadas. Um pedido por foto (no máximo 10, só no caminho raro de confirm falhado) deixa a resposta sem ambiguidade.

### A14: não há como escrever o primeiro comentário

**Causa confirmada.**
- O detalhe (`RecadoDetailView`), único lugar com campo de comentário, abre só por `RecadoCard.onOpenDetail` (`client/FridgeMagnet/Features/Mural/RecadoCard.swift:54-56`, ligado em `MuralFeedView.swift:214`).
- O cartão chama `onOpenDetail` só em `commentSummarySection` (`RecadoCard.swift:196-198`), que só é desenhado com `recado.commentCount > 0` (`:93-96`).
- O comentário de `:192-195` fala em "ícone `bubble.right`", mas esse ícone só existe no link de contagem, a partir de 3 comentários.
- O detalhe em si já serve recado sem comentário: estado vazio "Seja o primeiro a comentar" (`FMCopy.muralCommentEmptyState`) e campo fixo no rodapé (`RecadoDetailView.swift:59`). Não precisa mudar.

**Correção** (*decisão do planejador*):
- botão de texto "Comentar", com o símbolo `bubble.right`, sempre visível no cartão, logo depois da barra de reações e antes da prévia de comentários;
- liga em `onOpenDetail`, sem mudar `MuralFeedView`;
- o botão é desenhado sem condição no `body`; o que depende da contagem (prévia com 1 ou mais, link a partir de 3) vira a função pura `RecadoCard.commentAffordances(commentCount:)`, coberta por teste;
- o teste prova só a regra da prévia e do link. Que o cartão desenha o botão e que ele chama `onOpenDetail` é conferido por leitura do código na Task 5 (checagem com `grep`) e, de verdade, na Verificação humana, item 3. Não há teste de interface do cartão neste projeto, e este plano não cria um.

**Acessibilidade:**
- o texto visível é o rótulo do leitor de tela, e o ícone fica oculto para ele;
- dica falada em `FMCopy`;
- área de toque no mínimo da plataforma (`mdTouchTarget()` quando a tela já usa o pacote, `FMLayout.minTapTarget` antes disso).

**Descartado.**
- **Toque no cartão inteiro:**
  - compete com os controles de dentro (seis reações, menu, "ver mais", carrossel que desliza);
  - dentro de `List`, um toque no cartão pode disparar outro botão da linha;
  - o leitor de tela não anuncia o cartão como botão sem uma ação extra;
  - no Mac, clicar em qualquer ponto e abrir uma folha surpreende.
- **Ícone `MDIconButton` ao lado das reações:** o Plano B fixa as seis reações em 48 pt cada, ou seja 288 pt. A sobra no menor iPhone é 375 − 4 × 16 = 311 pt (`testSixReactionsFitSmallestPhone`). Um sétimo botão de 48 pt dá 336 pt e não cabe na linha.
- **Ícone no cabeçalho, ao lado do menu:** não é onde se procura comentar, e o ícone sozinho depende só do rótulo de acessibilidade.

### Fora deste grupo (registrado, não corrigido aqui)

- Recado recém-postado ou editado com foto aparece sem a foto até a próxima recarga. É o achado médio do relatório bruto e vale também depois de "Enviar fotos".
- Recado só de foto cujas fotos falharam todas, quando a pessoa cancela: o cartão fica vazio no mural da casa. Ver perguntas.
- Apagar, pela tela de compose, uma foto que já entrou no recado: precisa de rota nova no servidor. Este grupo só impede que a tela finja que a tirou. Ver perguntas.
- Formato de foto fora da lista do servidor (GIF, WebP...) recusa o lote inteiro. Depois desta correção a falha aparece e não duplica, mas a conversão no cliente continua sendo o achado médio próprio.

---

## Global Constraints

- **O cliente nunca é confiável.** Autorização e regra de negócio ficam no backend, com RLS por `household_id`. O cliente só reflete o que o servidor responde. Nenhum segredo e nenhum detalhe de proteção (tabela, policy, papel do banco) em código ou comentário do cliente. Este plano não decide autorização no cliente: travar campos e trocar o rótulo do botão é conforto de interface.
- **Validação no servidor em toda escrita.** As rotas de recado e de foto continuam validando teto, tipo, tamanho e casa. Nada deste plano afrouxa ou duplica validação no lugar do servidor.
- **Nenhum dado sensível em log.** Nada de texto de recado, id de foto, chave de objeto, URL assinada nem id de recado em `print`, `Logger` ou `os_log` novos. Este plano não cria log.
- **Migração nova nunca edita migração já aplicada.** Este grupo não tem migração nem mudança de backend ou de `Shared/`. Se uma tarefa descobrir que precisa, para e relata.
- **Pré-requisito:** o `2026-11-29-correcoes-mural-servidor.md` já foi executado neste ramo.
  - Conferir com `grep -n "mentionsTouched" client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift`: precisa sair ao menos a declaração e o uso em `submit`.
  - Se não sair, pare e relate.
  - Este plano preserva o que aquele fez: `initialMentions`, `mentionsTouched` e `mentionedUserIDs: mentionsTouched ? mentionedUserIDs : nil` na edição.
- **Telas em migração.** `ComposeRecadoView.swift`, `RecadoCard.swift`, `MuralFeedView.swift` e `RecadoDetailView.swift` podem já ter sido reescritas pelo Plano B (Tasks 8 e 9).
  - Leia o arquivo como estiver na hora e localize pelo símbolo (`submitButton`, `ctaLabel`, `optionRows`, `$viewModel.text`, `removeStagedPhotoButton` ou `viewModel.removePhoto(id:`, `reactionSection`, `commentSummarySection`, `onOpenDetail`), nunca pela linha.
  - Não mude modificador visual que não esteja nesta tarefa.
  - `MuralFeedView.swift` e `RecadoDetailView.swift` não são tocados.
- **Texto visível novo só em `FMCopy`** (R5), no arquivo onde `enum FMCopy` estiver. Hoje é `client/FridgeMagnet/DesignSystem/FMTheme.swift`; depois do Plano B Task 1, `client/FridgeMagnet/DesignSystem/FMCopy.swift`. Ache com `grep -rln "^enum FMCopy" client/FridgeMagnet`.
- **Swift 6 sem aviso novo** de concorrência nem de valor não usado. Parâmetro novo sempre com valor padrão: as chamadas `await sut.submit { _ in }` dos testes existentes continuam compilando.
- **Testes do backend:** `cd backend && swift test`, com Postgres local em 127.0.0.1:5432 e `FRIDGEMAGNET_APP_PASSWORD` e `FRIDGEMAGNET_OWNER_PASSWORD` no ambiente. Este plano não muda o backend; a Task 6 prova isso pelo diff.
- **Testes do cliente:** `xcodegen generate --spec client/project.yml` e depois `xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO`.
  - Uma classe só: `-only-testing:FridgeMagnetTests/<Classe>`.
  - Passou quando a saída tem `** TEST SUCCEEDED **`.
  - No worktree, se faltar `client/Local.xcconfig`, copie do checkout principal sem ler, como no Plano B: `MAIN="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"; [ -f client/Local.xcconfig ] || cp "$MAIN/client/Local.xcconfig" client/Local.xcconfig`.
- **Commits** em português, no formato `tipo(escopo): resumo`; linha em branco; `Em linguagem simples: <frase sem nome de arquivo, de tipo ou de regra e sem sigla sem explicação>`; linha em branco; detalhes técnicos; linha em branco; por último, as linhas de autoria que o harness da sessão executora indicar.
  - Toda mensagem pronta deste plano termina com a linha marcadora `<linhas de autoria do harness>`. Antes de rodar o `git commit`, troque essa linha pelas linhas de autoria que o harness da sua sessão indicou. O passo de commit confere depois que o marcador não ficou na mensagem.
  - Só os arquivos da tarefa, num worktree, nunca na `main`.
  - Push só com pedido do Joel.
- **Verificação humana é do Joel** (R7). O que depende de aparelho físico, conta Apple, segunda conta da família ou build assinado fica na seção "Verificação humana" com passo a passo e nunca é marcado como feito por quem executa.
- Não ler `.env*`, `*.p8`, `*.pem`, `*.key` nem `client/Local.xcconfig`.

## Review Focus

1. **Lembrete que venceu entre a escolha e o Postar.**
   - Esperado: a tela fica aberta com a dica, sem rede, e não perde texto, fotos nem marcações.
   - Testes: Task 1 `testSubmitWithReminderWhoseFireTimePassedWhileComposingIsBlockedWithoutNetworkCall` (reescrito: conta `closeCompose` e confere texto, foto e marcação) e Task 2 `testPhotoRetryPathSkipsReminderRevalidation`. Este segundo garante que o lembrete não bloqueia o reenvio de foto de um recado já publicado.
2. **Segundo toque depois de falha de foto, no modo novo e na edição, inclusive com uma retentativa por foto em voo (no link ou no confirm) e com confirm que falhou depois de a foto subir.**
   - Esperado: nunca um segundo `POST /api/v1/recados` nem um segundo `PATCH`; `onSuccess` uma vez só; nenhuma foto enviada duas vezes; foto que já subiu é confirmada de novo com a mesma chave, sem link novo; a tela nunca fecha com confirm em voo.
   - Testes: Task 2 `testSecondTapAfterPhotoFailureSendsPhotosToTheSameRecadoAndNeverCreatesAnother`, `testEditSecondTapAfterPhotoFailureNeverPatchesAgainAndIgnoresLaterEdits`, `testSubmitWhilePerPhotoRetryIsInFlightDoesNothing` e `testSubmitWhilePerPhotoRetryConfirmIsInFlightDoesNothing`; Task 3 `testSecondTapReconfirmsTheSameKeyInsteadOfUploadingAgain`, `testReconfirmAnsweredAsNotUploadedFallsBackToAFreshUpload` e `testPerPhotoRetryAlsoReconfirmsTheSameKey`.
3. **Pedido de links recusado (tipo de arquivo, teto, servidor fora) ou respondido com menos links do que fotos.**
   - Esperado: nenhuma foto fica com indicador de envio sem envio em voo; todas viram "Falha no envio" com retentativa; a mensagem específica do teto continua.
   - Testes: Task 2 `testPresignFailureMarksEveryPendingPhotoFailedInsteadOfSpinning`, `testPhotoLimitRejectionAlsoMarksPhotosFailed` e `testPresignWithFewerLinksThanPhotosMarksTheLeftoverFailed`.
4. **Recado só de foto em que todas as fotos falharam, e remoção de foto depois de publicar.**
   - Esperado: o botão continua disponível como "Enviar fotos"; remover a foto falhada troca para "Concluir", limpa a mensagem de falha do rodapé, e o toque fecha sem rede; foto já publicada, em voo ou à espera de novo confirm não sai da tela.
   - Testes: Task 2 `testCanSubmitStaysTrueAfterPublishEvenWhenEveryPhotoFailed`, `testSubmitLabelFollowsPublicationState` e `testAfterPublishOnlyPendingOrFailedPhotosCanBeRemoved`; Task 3 `testSecondTapReconfirmsTheSameKeyInsteadOfUploadingAgain` (foto à espera de confirm não sai).
5. **Recado sem nenhum comentário, no iPhone pequeno, com leitor de tela e no Mac.**
   - Esperado: o botão "Comentar" aparece sempre e abre o detalhe; tocar nele não dispara reação nem menu da mesma linha da lista (estilo de botão nunca automático); área de toque no mínimo da plataforma; o leitor de tela fala "Comentar" com a dica.
   - Testes: Task 5 `testRecadoWithoutCommentsShowsNeitherPreviewNorCountLink` e `testPreviewAndCountLinkKeepTheirRules` provam só a regra da prévia e do link. Que o botão é desenhado e chama `onOpenDetail` fica na checagem de leitura da Task 5, Step 5, e na Verificação humana, item 3.

---

## Mapa de arquivos

```text
client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift   Tasks 1, 2, 3
client/FridgeMagnetTests/ComposeRecadoViewModelTests.swift        Tasks 1, 2, 3
client/FridgeMagnet/DesignSystem/FMTheme.swift ou FMCopy.swift    Tasks 2, 5 (onde estiver enum FMCopy)
client/FridgeMagnet/Features/Mural/ComposeRecadoView.swift        Task 4 (só ligação, pelo símbolo)
client/FridgeMagnet/Features/Mural/RecadoCard.swift               Task 5 (regra pura + botão, pelo símbolo)
client/FridgeMagnetTests/RecadoCardCommentEntryTests.swift        Task 5 (novo)
```

## Ordem e paralelismo

Tudo em série, num worktree só: 1, 2, 3, 4, 5, 6.
- As Tasks 1, 2 e 3 reescrevem o mesmo `submit` e o mesmo envio de fotos.
- As Tasks 2 e 5 tocam o arquivo de `FMCopy`.
- A Task 4 usa `canRemovePhoto(id:)` com a regra final, que a Task 3 fecha.
- Toda tarefa roda `xcodegen` e `xcodebuild` na mesma DerivedData; duas ao mesmo tempo travam o banco de build.

| Task | Depende de | Sugestão de modelo (o orquestrador decide) |
|---|---|---|
| 1 A12 resultado do envio e fechamento | plano-mural-servidor executado | leve |
| 2 A13 caminho "só fotos" do mesmo recado, remoção e confirm da retentativa | 1 | capaz (máquina de estados, corrida) |
| 3 A13 confirm que falhou é refeito com a mesma chave | 2 | capaz (estado da foto, idempotência) |
| 4 Ligação na tela de compose | 3 | leve |
| 5 A14 botão Comentar | — (em série depois da 4) | leve |
| 6 Verificação final | 1-5 | leve |

---

### Task 1: A12 — `submit` devolve o resultado e só pede para fechar quando publicou

**Files:**
- Modify: `client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift` (enum novo `SubmitOutcome` depois de `SelectedReminder`; `submit(onSuccess:)` inteiro; dois auxiliares privados novos antes de `// MARK: - Envio de fotos (privado)`)
- Test: `client/FridgeMagnetTests/ComposeRecadoViewModelTests.swift` (seção `// MARK: Lembrete (plano 02-15, D-16)` e uma seção nova no fim da classe; três chamadas existentes a `Task { await sut.submit … }`)

**Interfaces:**
- Consumes: `mentionsTouched` e `UpdateRecadoRequest(text:mentionedUserIDs: [UUID]?, location:reminder:)` do plano-mural-servidor.
- Produces:
  - `enum ComposeRecadoViewModel.SubmitOutcome: Equatable, Sendable { case alreadyInFlight, blockedByReminder, failed, publishedWithPhotoFailures, published }`;
  - `@discardableResult func submit(onSuccess: (RecadoDTO) -> Void, closeCompose: () -> Void = {}) async -> SubmitOutcome`.

- [ ] **Step 0: Conferir o pré-requisito e guardar a base**

Run:

```bash
grep -n "mentionsTouched" client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift \
  && GITDIR="$(git rev-parse --git-dir)" \
  && git rev-parse HEAD > "$GITDIR/fm-mural-cliente-base" \
  && grep -rc 'func test' client/FridgeMagnetTests | awk -F: '{s+=$2} END {print s}' > "$GITDIR/fm-mural-cliente-base-tests" \
  && echo "base: $(cat "$GITDIR/fm-mural-cliente-base") testes: $(cat "$GITDIR/fm-mural-cliente-base-tests")"
```

Expected: ao menos duas linhas com `mentionsTouched` (declaração e uso no ramo `.editing` de `submit`) e uma linha `base: <commit> testes: <número>`. Sem as linhas de `mentionsTouched`, pare e relate. O número de testes guardado é o que a Task 6 compara.

- [ ] **Step 1: Escrever os testes que falham**

Em `testSubmitWithReminderWhoseFireTimePassedWhileComposingIsBlockedWithoutNetworkCall`, troque da linha `var completed = false` até o fim do teste por (as linhas de cima, com `sut.text = "Consulta"` e o `setReminder` vencido, ficam):

```swift
        sut.addPhotos([makeInput()])
        let mentionID = UUID()
        sut.setMentions([MentionDTO(userID: mentionID, displayName: "Ana")])

        var completed = false
        var closeCount = 0
        let outcome = await sut.submit(onSuccess: { _ in completed = true }, closeCompose: { closeCount += 1 })

        let callCount = await recorder.callCount
        XCTAssertEqual(outcome, .blockedByReminder)
        XCTAssertEqual(callCount, 0, "nenhuma chamada de rede acontece")
        XCTAssertEqual(closeCount, 0, "a tela continua aberta — antes ela fechava sozinha e jogava o recado fora (A12)")
        XCTAssertFalse(completed, "o sucesso nunca dispara")
        XCTAssertEqual(sut.text, "Consulta", "o texto nunca se perde")
        XCTAssertEqual(sut.stagedPhotos.count, 1, "a foto anexada continua na tela")
        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .pending, "e nada foi enviado")
        XCTAssertEqual(sut.selectedMentions.map(\.userID), [mentionID], "a marcação continua")
        XCTAssertEqual(sut.reminderInvalidHint, FMCopy.muralComposeReminderInvalidHint, "a dica inline aparece")
        XCTAssertNil(sut.errorMessage, "a dica é orientação sob a linha de lembrete, não o erro genérico do rodapé")
    }
```

`makeInput` é o auxiliar privado da própria classe (seção `// MARK: addPhotos(_:)`), visível de qualquer teste dela. O sut deste teste não recebe `photoUploadService`: o envio é barrado antes da rede, então o serviço padrão nunca é usado.

No fim da classe `ComposeRecadoViewModelTests`, antes do `}` que a fecha:

```swift
    // MARK: Fechamento da tela (A12)

    func testPublishWithoutPhotosClosesComposeExactlyOnce() async {
        let created = makeRecado(text: "Fecha")
        let transport = ComposeStubTransport(outcome: .success(created, status: 201))
        let sut = ComposeRecadoViewModel(mode: .new, apiClient: APIClient(transport: transport, baseURL: url()))
        sut.text = "Fecha"
        var closeCount = 0
        var completed: [UUID] = []

        let outcome = await sut.submit(onSuccess: { completed.append($0.id) }, closeCompose: { closeCount += 1 })

        XCTAssertEqual(outcome, .published)
        XCTAssertEqual(closeCount, 1, "publicado e sem foto pendente: a tela fecha uma vez")
        XCTAssertEqual(completed, [created.id])
    }

    func testPublishFailureNeverClosesCompose() async {
        var closeCount = 0
        let failing = ComposeStubTransport(outcome: .failure(status: 500))
        let newSut = ComposeRecadoViewModel(mode: .new, apiClient: APIClient(transport: failing, baseURL: url()))
        newSut.text = "Não pode sumir"
        let newOutcome = await newSut.submit(onSuccess: { _ in }, closeCompose: { closeCount += 1 })

        let notAuthor = ComposeStubTransport(outcome: .apiError(.notAuthor, status: 403))
        let editSut = ComposeRecadoViewModel(
            mode: .editing(recadoID: UUID()), initialText: "Editando",
            apiClient: APIClient(transport: notAuthor, baseURL: url())
        )
        let editOutcome = await editSut.submit(onSuccess: { _ in }, closeCompose: { closeCount += 1 })

        XCTAssertEqual(newOutcome, .failed)
        XCTAssertEqual(editOutcome, .failed)
        XCTAssertEqual(closeCount, 0, "falha ao publicar ou salvar nunca fecha a tela")
        XCTAssertEqual(newSut.text, "Não pode sumir")
    }

    func testPhotoFailureAfterPublishKeepsComposeOpen() async {
        let created = makeRecado(text: "Com foto")
        let transport = ComposeStubTransport(outcome: .success(created, status: 201))
        let uploadTransport = PhotoUploadOutcomeTransport(failingObjectKeys: ["key-0"])
        let sut = ComposeRecadoViewModel(
            mode: .new,
            apiClient: APIClient(transport: transport, baseURL: url()),
            photoUploadService: PhotoUploadService(transport: uploadTransport)
        )
        sut.text = "Com foto"
        sut.addPhotos([makeInput()])
        var closeCount = 0
        var completedCount = 0

        let outcome = await sut.submit(onSuccess: { _ in completedCount += 1 }, closeCompose: { closeCount += 1 })

        XCTAssertEqual(outcome, .publishedWithPhotoFailures)
        XCTAssertEqual(completedCount, 1, "o recado existe: quem apresentou a tela fica sabendo uma vez")
        XCTAssertEqual(closeCount, 0, "a foto que falhou continua visível para reenviar")
    }
```

Com `submit` devolvendo valor, `Task { await sut.submit { _ in } }` passa a ser `Task<SubmitOutcome, Never>`. Nas três esperas que hoje são instrução solta, use `_ =` para não gerar aviso de valor não usado:
- em `testCanSubmitFalseWhileSubmittingInFlight`, `await submitTask.value` vira `_ = await submitTask.value`;
- em `testConcurrentSubmitCallsTriggerExactlyOneNetworkCall`, `await task1.value` e `await task2.value` (as duas linhas depois de `await gated.release()`) viram `_ = await task1.value` e `_ = await task2.value`.

- [ ] **Step 2: Rodar e ver falhar**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/ComposeRecadoViewModelTests`
Expected: FAIL na compilação, com `extra argument 'closeCompose' in call`.

- [ ] **Step 3: Implementar no view model**

Logo depois de `struct SelectedReminder`:

```swift
    /// Resultado de um toque em Postar/Salvar (A12). A tela só fecha em `.published`, e
    /// quem decide é este view model, chamando `closeCompose`. Antes a tela fechava ao ver
    /// `errorMessage == nil`, e o bloqueio pela dica de lembrete (que não preenche
    /// `errorMessage`) fechava a tela e descartava o recado.
    enum SubmitOutcome: Equatable, Sendable {
        /// Outro envio já estava em voo; este toque não fez nada.
        case alreadyInFlight
        /// A revalidação do lembrete barrou o envio antes da rede; a dica está visível.
        case blockedByReminder
        /// Criar ou salvar o recado falhou; nada foi publicado nesta tentativa.
        case failed
        /// O recado existe, mas alguma foto não chegou; a tela fica aberta.
        case publishedWithPhotoFailures
        /// Tudo publicado; `closeCompose` foi chamado.
        case published
    }
```

`submit` inteiro passa a ser (o comentário de doc acima dele ganha, no fim: "Devolve o `SubmitOutcome`; `closeCompose` só roda em `.published` (A12)."):

```swift
    @discardableResult
    func submit(onSuccess: (RecadoDTO) -> Void, closeCompose: () -> Void = {}) async -> SubmitOutcome {
        guard !isSubmitting else { return .alreadyInFlight }

        // (comentário de hoje sobre a revalidação do lembrete, sem mudança)
        if reminderTouched, let reminder = selectedReminder,
           reminder.eventAt.addingTimeInterval(-TimeInterval(reminder.remindOffsetSeconds)) <= Date() {
            reminderInvalidHint = FMCopy.muralComposeReminderInvalidHint
            return .blockedByReminder
        }

        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        let recado: RecadoDTO
        do {
            recado = try await createOrUpdateRecado()
        } catch APIClientError.apiError(.notAuthor) {
            errorMessage = FMCopy.muralComposeNotAuthorError
            return .failed
        } catch {
            errorMessage = FMCopy.muralComposeGenericPublishError
            return .failed
        }
        lastKnownRecadoID = recado.id

        await uploadPendingPhotos(recadoID: recado.id)

        onSuccess(recado)
        return finishPublication(closeCompose: closeCompose)
    }
```

Antes de `// MARK: - Envio de fotos (privado)`, dois auxiliares:
- `private func createOrUpdateRecado() async throws -> RecadoDTO` recebe o `switch mode` que hoje está dentro do `do` de `submit`, sem mudar nada: `.new` monta o `CreateRecadoRequest` de hoje; `.editing` monta o `UpdateRecadoRequest` com `mentionedUserIDs: mentionsTouched ? mentionedUserIDs : nil`, como o plano-mural-servidor deixou. Os comentários dos dois ramos vão junto.
- `private func finishPublication(closeCompose: () -> Void) -> SubmitOutcome`: se alguma foto em `stagedPhotos` não está `.uploaded` (`switch photo.uploadState { case .uploaded: true; case .pending, .uploading, .failed: false }` dentro de `allSatisfy`), devolve `.publishedWithPhotoFailures`. Senão chama `closeCompose()` e devolve `.published`.

O comportamento de hoje fica igual, menos no bloqueio pelo lembrete: falha de foto, incluindo presign recusado com fotos ainda `.pending`, continua sem fechar, como antes fazia o `errorMessage`.

- [ ] **Step 4: Rodar e ver passar**

Run: `xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/ComposeRecadoViewModelTests`
Expected: `** TEST SUCCEEDED **`, com os testes de menção do plano-mural-servidor (`testEditSaveWithUntouchedMentionsOmitsMentionKey` e os vizinhos) ainda verdes. A tela ainda compila: `await viewModel.submit { recado in … }` continua válido por causa do valor padrão de `closeCompose` e do `@discardableResult`.

- [ ] **Step 5: Commit**

Troque a última linha da mensagem (`<linhas de autoria do harness>`) pelas linhas de autoria que o harness da sua sessão indicou, e só então rode:

```bash
git add client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift client/FridgeMagnetTests/ComposeRecadoViewModelTests.swift
git commit -F- <<'EOF'
fix(mural): o envio do recado informa se publicou e só então pede para fechar a tela

Em linguagem simples: quando o horário do lembrete já passou, o recado deixa de ser jogado fora; a tela de escrever só fecha quando o recado foi publicado de verdade.

ComposeRecadoViewModel.submit devolve SubmitOutcome (@discardableResult) e recebe closeCompose, chamado só em .published. createOrUpdateRecado e finishPublication saem de submit sem mudar a criação nem a edição (mentionsTouched preservado). O teste do lembrete vencido passa a contar o fechamento e confere texto, foto e marcação. A tela ainda decide pelo errorMessage até a ligação da tela de compose. Achado A12.

<linhas de autoria do harness>
EOF
git log -1 --format=%B | grep -c 'linhas de autoria do harness'
```

Expected: o commit é criado e o `grep -c` imprime `0`. Se imprimir `1`, o marcador foi para o histórico: corrija com `git commit --amend` (o commit ainda não foi publicado) trocando a linha pelas de autoria.

---

### Task 2: A13 — depois que o recado existe, o botão só cuida das fotos do mesmo recado

**Files:**
- Modify: `client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift` (`canSubmit`; propriedades novas `isRecadoPublished`, `submitLabel`, `hasPhotosToSend`; `canRemovePhoto(id:)` novo; `removePhoto(id:)`; início de `submit`; `retryUpload(photoID:)`; `uploadPendingPhotos(recadoID:)`; auxiliares `requeueFailedPhotos()` e `markFailed(photoIDs:)`)
- Modify: o arquivo de `enum FMCopy` (dois textos, logo depois de `muralComposeSubmitCTAEditing`)
- Test: `client/FridgeMagnetTests/ComposeRecadoViewModelTests.swift` (caso novo em `ComposeStubTransport.PresignOutcome`, transporte novo `ComposePhotoGateTransport`, `testCanSubmitFalseWithEmptyTextWhenAllPhotosFailed` reescrito, seção nova)

**Interfaces:**
- Consumes: `SubmitOutcome`, `submit(onSuccess:closeCompose:)`, `finishPublication(closeCompose:)` da Task 1.
- Produces:
  - `var isRecadoPublished: Bool` (`lastKnownRecadoID != nil`);
  - `var submitLabel: String`;
  - `func canRemovePhoto(id: UUID) -> Bool`;
  - `FMCopy.muralComposeRetryPhotosCTA` ("Enviar fotos");
  - `FMCopy.muralComposeDoneCTA` ("Concluir");
  - no teste, `ComposePhotoGateTransport(recado:gatedPresignCall:gatedConfirmCall:)`, que a Task 3 estende.

- [ ] **Step 1: Escrever os testes que falham**

Em `ComposeStubTransport.PresignOutcome`, acrescente o caso e trate-o em `encodePresign`:

```swift
        /// Devolve no máximo `maxUploads` links, mesmo que o pedido tenha mais fotos (A13).
        case truncated(maxUploads: Int)
```

```swift
        case .truncated(let maxUploads):
            let body = try JSONDecoder().decode(PresignPhotoUploadRequest.self, from: request.httpBody ?? Data())
            let uploads = body.slots.indices.prefix(maxUploads).map { index in
                PresignedPhotoUploadDTO(
                    objectKey: "key-\(index)",
                    uploadURL: URL(string: "https://storage.example.com/key-\(index)")!,
                    expiresAt: Date().addingTimeInterval(600)
                )
            }
            let data = try ServerWire.encoder.encode(PresignPhotoUploadResponse(uploads: uploads))
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
```

Depois de `ComposeGatedTransport`, um transporte novo no mesmo molde:

```swift
/// Segura o N-ésimo pedido de links de foto ou o N-ésimo confirm até `release()` (A13).
/// Prova que, com uma retentativa por foto em voo (esperando o link ou o confirm), o botão
/// de enviar não manda a mesma foto de novo nem fecha a tela. Use um portão por teste.
private actor ComposePhotoGateTransport: APIClientTransport {
    private let recado: RecadoDTO
    private let gatedPresignCall: Int?
    private let gatedConfirmCall: Int?
    private var continuation: CheckedContinuation<Void, Never>?
    private var released = false
    private(set) var isWaiting = false
    private(set) var presignCount = 0
    private(set) var confirmCount = 0
    private(set) var createCount = 0
    /// Chaves de cada corpo de confirm, na ordem das chamadas.
    private(set) var confirmedKeyBatches: [[String]] = []

    init(recado: RecadoDTO, gatedPresignCall: Int? = nil, gatedConfirmCall: Int? = nil) {
        self.recado = recado
        self.gatedPresignCall = gatedPresignCall
        self.gatedConfirmCall = gatedConfirmCall
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = request.url!
        if url.path.hasSuffix("/photos/presign") {
            presignCount += 1
            if presignCount == gatedPresignCall { await waitUntilReleased() }
            let body = try JSONDecoder().decode(PresignPhotoUploadRequest.self, from: request.httpBody ?? Data())
            let uploads = body.slots.indices.map { index in
                PresignedPhotoUploadDTO(
                    objectKey: "key-\(index)",
                    uploadURL: URL(string: "https://storage.example.com/key-\(index)")!,
                    expiresAt: Date().addingTimeInterval(600)
                )
            }
            let data = try ServerWire.encoder.encode(PresignPhotoUploadResponse(uploads: uploads))
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        if url.path.hasSuffix("/photos/confirm") {
            confirmCount += 1
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let body = try decoder.decode(ConfirmPhotoUploadRequest.self, from: request.httpBody ?? Data())
            confirmedKeyBatches.append(body.photos.map(\.objectKey))
            if confirmCount == gatedConfirmCall { await waitUntilReleased() }
            let dtos = body.photos.enumerated().map { index, item in
                ConfirmedPhotoDTO(id: UUID(), position: index, capturedAt: item.capturedAt ?? Date())
            }
            return (try ServerWire.encoder.encode(dtos), HTTPURLResponse(url: url, statusCode: 201, httpVersion: nil, headerFields: nil)!)
        }
        if url.path.hasSuffix("/api/v1/recados") { createCount += 1 }
        return (try ServerWire.encoder.encode(recado), HTTPURLResponse(url: url, statusCode: 201, httpVersion: nil, headerFields: nil)!)
    }

    func release() {
        released = true
        continuation?.resume()
        continuation = nil
    }

    private func waitUntilReleased() async {
        if released { return }
        isWaiting = true
        await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }
}
```

Troque o teste `testCanSubmitFalseWithEmptyTextWhenAllPhotosFailed` inteiro por (mesma montagem; muda o nome e as duas últimas asserções):

```swift
    func testCanSubmitStaysTrueAfterPublishEvenWhenEveryPhotoFailed() async {
        let recorder = CallRecorder()
        let created = makeRecado(text: "")
        let transport = ComposeStubTransport(outcome: .success(created, status: 201), recorder: recorder)
        let uploadTransport = PhotoUploadOutcomeTransport(failingObjectKeys: ["key-0"])
        let sut = ComposeRecadoViewModel(
            mode: .new,
            apiClient: APIClient(transport: transport, baseURL: url()),
            photoUploadService: PhotoUploadService(transport: uploadTransport)
        )
        sut.text = ""
        sut.addPhotos([makeInput()])

        await sut.submit { _ in }

        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .failed)
        XCTAssertTrue(sut.canSubmit, "recado só de foto já publicado: o botão reenvia a foto — antes travava e só restava cancelar com um cartão vazio no mural (A13)")
        XCTAssertEqual(sut.submitLabel, FMCopy.muralComposeRetryPhotosCTA)
    }
```

No fim da classe, depois da seção da Task 1:

```swift
    // MARK: Fotos depois de publicado (A13)

    private func makePhotoSut(
        mode: ComposeRecadoViewModel.Mode = .new,
        initialText: String = "",
        transport: some APIClientTransport,
        uploadTransport: PhotoUploadOutcomeTransport
    ) -> ComposeRecadoViewModel {
        ComposeRecadoViewModel(
            mode: mode,
            initialText: initialText,
            apiClient: APIClient(transport: transport, baseURL: url()),
            photoUploadService: PhotoUploadService(transport: uploadTransport)
        )
    }

    func testSecondTapAfterPhotoFailureSendsPhotosToTheSameRecadoAndNeverCreatesAnother() async {
        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(text: "Aniversário"), status: 201), recorder: recorder)
        let sut = makePhotoSut(
            initialText: "Aniversário", transport: transport,
            uploadTransport: PhotoUploadOutcomeTransport(failingObjectKeys: ["key-0"], failOnlyOnce: true)
        )
        sut.addPhotos([makeInput()])
        var completedCount = 0
        var closeCount = 0

        let first = await sut.submit(onSuccess: { _ in completedCount += 1 }, closeCompose: { closeCount += 1 })
        XCTAssertEqual(first, .publishedWithPhotoFailures)
        XCTAssertTrue(sut.isRecadoPublished)

        let second = await sut.submit(onSuccess: { _ in completedCount += 1 }, closeCompose: { closeCount += 1 })

        XCTAssertEqual(second, .published)
        let createCalls = await recorder.count(forSuffix: "/api/v1/recados")
        let presignCalls = await recorder.count(forSuffix: "/photos/presign")
        let confirmCalls = await recorder.count(forSuffix: "/photos/confirm")
        XCTAssertEqual(createCalls, 1, "o segundo toque nunca cria outro recado")
        XCTAssertEqual(presignCalls, 2, "o segundo toque pede link só para a foto que faltou")
        XCTAssertEqual(confirmCalls, 1)
        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .uploaded(objectKey: "key-0"))
        XCTAssertEqual(completedCount, 1, "o feed recebe o recado uma vez só — inserir de novo duplicaria o cartão")
        XCTAssertEqual(closeCount, 1)
        XCTAssertNil(sut.errorMessage)
    }

    func testEditSecondTapAfterPhotoFailureNeverPatchesAgainAndIgnoresLaterEdits() async {
        let recadoID = UUID()
        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(id: recadoID, text: "Reunião"), status: 200), recorder: recorder)
        let sut = makePhotoSut(
            mode: .editing(recadoID: recadoID), initialText: "Reunião", transport: transport,
            uploadTransport: PhotoUploadOutcomeTransport(failingObjectKeys: ["key-0"], failOnlyOnce: true)
        )
        sut.addPhotos([makeInput()])

        await sut.submit { _ in }
        sut.text = "Reunião mudada depois de salvar"
        let second = await sut.submit { _ in }

        XCTAssertEqual(second, .published)
        let patchCalls = await recorder.count(forSuffix: "/api/v1/recados/\(recadoID.uuidString)")
        XCTAssertEqual(patchCalls, 1, "o segundo toque só cuida das fotos; o recado não é salvo de novo")
        let lastPath = await recorder.lastPath
        XCTAssertEqual(lastPath, "/api/v1/recados/\(recadoID.uuidString)/photos/confirm")
    }

    func testPresignFailureMarksEveryPendingPhotoFailedInsteadOfSpinning() async {
        let transport = ComposeStubTransport(
            outcome: .success(makeRecado(text: "GIF"), status: 201),
            presignOutcome: .apiError(.validation, status: 400)
        )
        let uploadTransport = PhotoUploadOutcomeTransport()
        let sut = makePhotoSut(initialText: "GIF", transport: transport, uploadTransport: uploadTransport)
        sut.addPhotos([makeInput(contentType: "image/gif"), makeInput()])

        let outcome = await sut.submit { _ in }

        XCTAssertEqual(outcome, .publishedWithPhotoFailures)
        XCTAssertEqual(sut.stagedPhotos.map(\.uploadState), [.failed, .failed], "sem link não há envio — nenhuma foto fica girando")
        XCTAssertEqual(sut.errorMessage, FMCopy.muralComposePhotoUploadPartialFailure)
        let uploadCallCount = await uploadTransport.callCount
        XCTAssertEqual(uploadCallCount, 0)
        XCTAssertTrue(sut.canSubmit, "o botão continua disponível para reenviar")
    }

    func testPhotoLimitRejectionAlsoMarksPhotosFailed() async {
        let transport = ComposeStubTransport(
            outcome: .success(makeRecado(text: "Cheio"), status: 201),
            presignOutcome: .apiError(.photoLimitExceeded, status: 400)
        )
        let sut = makePhotoSut(initialText: "Cheio", transport: transport, uploadTransport: PhotoUploadOutcomeTransport())
        sut.addPhotos([makeInput()])

        let outcome = await sut.submit { _ in }

        XCTAssertEqual(outcome, .publishedWithPhotoFailures)
        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .failed)
        XCTAssertEqual(sut.errorMessage, FMCopy.muralComposePhotoCapReached, "a mensagem específica do teto continua")
    }

    func testPresignWithFewerLinksThanPhotosMarksTheLeftoverFailed() async {
        let transport = ComposeStubTransport(
            outcome: .success(makeRecado(text: "Três"), status: 201),
            presignOutcome: .truncated(maxUploads: 2)
        )
        let sut = makePhotoSut(initialText: "Três", transport: transport, uploadTransport: PhotoUploadOutcomeTransport())
        sut.addPhotos([makeInput(), makeInput(), makeInput()])

        let outcome = await sut.submit { _ in }

        XCTAssertEqual(outcome, .publishedWithPhotoFailures)
        XCTAssertEqual(
            sut.stagedPhotos.map(\.uploadState),
            [.uploaded(objectKey: "key-0"), .uploaded(objectKey: "key-1"), .failed],
            "a foto que ficou sem link vira falha, nunca fica pendente para sempre"
        )
        XCTAssertEqual(sut.errorMessage, FMCopy.muralComposePhotoUploadPartialFailure)
    }

    func testSubmitLabelFollowsPublicationState() async throws {
        let editing = ComposeRecadoViewModel(
            mode: .editing(recadoID: UUID()),
            apiClient: APIClient(transport: ComposeStubTransport(outcome: .failure(status: 500)), baseURL: url())
        )
        XCTAssertEqual(editing.submitLabel, FMCopy.muralComposeSubmitCTAEditing)

        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(text: "Rótulo"), status: 201), recorder: recorder)
        let sut = makePhotoSut(
            initialText: "Rótulo", transport: transport,
            uploadTransport: PhotoUploadOutcomeTransport(failingObjectKeys: ["key-0"])
        )
        sut.addPhotos([makeInput()])
        XCTAssertEqual(sut.submitLabel, FMCopy.muralComposeSubmitCTANew)
        XCTAssertFalse(sut.isRecadoPublished)

        await sut.submit { _ in }
        XCTAssertEqual(sut.submitLabel, FMCopy.muralComposeRetryPhotosCTA)
        XCTAssertEqual(sut.errorMessage, FMCopy.muralComposePhotoUploadPartialFailure)

        let failedID = try XCTUnwrap(sut.stagedPhotos.first?.id)
        sut.removePhoto(id: failedID)
        XCTAssertEqual(sut.submitLabel, FMCopy.muralComposeDoneCTA)
        XCTAssertNil(sut.errorMessage, "\"Concluir\" e a mensagem de falha parcial nunca aparecem juntos")

        var closeCount = 0
        let outcome = await sut.submit(onSuccess: { _ in }, closeCompose: { closeCount += 1 })
        XCTAssertEqual(outcome, .published)
        XCTAssertEqual(closeCount, 1)
        let createCalls = await recorder.count(forSuffix: "/api/v1/recados")
        let presignCalls = await recorder.count(forSuffix: "/photos/presign")
        XCTAssertEqual(createCalls, 1)
        XCTAssertEqual(presignCalls, 1, "nada sobrou para enviar: concluir não chama a rede")
    }

    func testPhotoRetryPathSkipsReminderRevalidation() async {
        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(text: "Consulta"), status: 201), recorder: recorder)
        let sut = makePhotoSut(
            initialText: "Consulta", transport: transport,
            uploadTransport: PhotoUploadOutcomeTransport(failingObjectKeys: ["key-0"], failOnlyOnce: true)
        )
        sut.setReminder(eventAt: Date().addingTimeInterval(86_400), remindOffsetSeconds: 900)
        sut.addPhotos([makeInput()])
        await sut.submit { _ in }

        // Depois de publicado, o par passa a cair no passado (o tempo correu ou algo mexeu nele).
        sut.setReminder(eventAt: Date().addingTimeInterval(60), remindOffsetSeconds: 86_400)
        let outcome = await sut.submit { _ in }

        XCTAssertEqual(outcome, .published, "o servidor já aceitou o lembrete; reenviar foto não revalida")
        XCTAssertNil(sut.reminderInvalidHint)
        let createCalls = await recorder.count(forSuffix: "/api/v1/recados")
        XCTAssertEqual(createCalls, 1)
    }

    func testSubmitWhilePerPhotoRetryIsInFlightDoesNothing() async {
        let gated = ComposePhotoGateTransport(recado: makeRecado(text: "Corrida"), gatedPresignCall: 2)
        let sut = ComposeRecadoViewModel(
            mode: .new,
            apiClient: APIClient(transport: gated, baseURL: url()),
            photoUploadService: PhotoUploadService(
                transport: PhotoUploadOutcomeTransport(failingObjectKeys: ["key-0"], failOnlyOnce: true)
            )
        )
        sut.text = "Corrida"
        sut.addPhotos([makeInput()])
        await sut.submit { _ in }
        guard let photoID = sut.stagedPhotos.first?.id, sut.stagedPhotos.first?.uploadState == .failed else {
            return XCTFail("pré-condição: esperava a foto em failed depois do primeiro envio")
        }

        let retry = Task { await sut.retryUpload(photoID: photoID) }
        while await !gated.isWaiting {
            await Task.yield()
        }

        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .uploading, "a retentativa já conta como envio em voo enquanto espera o link")
        XCTAssertFalse(sut.canSubmit)
        var closeCount = 0
        let outcome = await sut.submit(onSuccess: { _ in }, closeCompose: { closeCount += 1 })
        XCTAssertEqual(outcome, .alreadyInFlight)
        XCTAssertEqual(closeCount, 0)

        await gated.release()
        await retry.value

        let presignCount = await gated.presignCount
        let createCount = await gated.createCount
        XCTAssertEqual(presignCount, 2, "a mesma foto nunca é pedida duas vezes ao mesmo tempo")
        XCTAssertEqual(createCount, 1)
        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .uploaded(objectKey: "key-0"))
    }

    func testSubmitWhilePerPhotoRetryConfirmIsInFlightDoesNothing() async {
        // O primeiro envio falha no PUT, então não há confirm nele: o confirm nº 1 é o da
        // retentativa, e é esse que fica preso.
        let gated = ComposePhotoGateTransport(recado: makeRecado(text: "Confirm"), gatedConfirmCall: 1)
        let sut = ComposeRecadoViewModel(
            mode: .new,
            apiClient: APIClient(transport: gated, baseURL: url()),
            photoUploadService: PhotoUploadService(
                transport: PhotoUploadOutcomeTransport(failingObjectKeys: ["key-0"], failOnlyOnce: true)
            )
        )
        sut.text = "Confirm"
        sut.addPhotos([makeInput()])
        await sut.submit { _ in }
        guard let photoID = sut.stagedPhotos.first?.id, sut.stagedPhotos.first?.uploadState == .failed else {
            return XCTFail("pré-condição: esperava a foto em failed depois do primeiro envio")
        }

        let retry = Task { await sut.retryUpload(photoID: photoID) }
        while await !gated.isWaiting {
            await Task.yield()
        }

        XCTAssertEqual(
            sut.stagedPhotos.first?.uploadState, .uploading,
            "os bytes subiram, mas a foto só conta como enviada depois do confirm — antes ela já aparecia enviada e a tela podia fechar com o confirm em voo (A13)"
        )
        XCTAssertFalse(sut.canSubmit)
        XCTAssertFalse(sut.canRemovePhoto(id: photoID), "foto em voo não sai da tela")
        var closeCount = 0
        let outcome = await sut.submit(onSuccess: { _ in }, closeCompose: { closeCount += 1 })
        XCTAssertEqual(outcome, .alreadyInFlight)
        XCTAssertEqual(closeCount, 0, "a tela nunca fecha com o confirm da retentativa em voo")

        await gated.release()
        await retry.value

        let confirmCount = await gated.confirmCount
        let createCount = await gated.createCount
        XCTAssertEqual(confirmCount, 1)
        XCTAssertEqual(createCount, 1)
        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .uploaded(objectKey: "key-0"))
        XCTAssertEqual(sut.submitLabel, FMCopy.muralComposeDoneCTA)
    }

    func testAfterPublishOnlyPendingOrFailedPhotosCanBeRemoved() async throws {
        let sut = makePhotoSut(
            initialText: "Duas",
            transport: ComposeStubTransport(outcome: .success(makeRecado(text: "Duas"), status: 201)),
            uploadTransport: PhotoUploadOutcomeTransport(failingObjectKeys: ["key-1"])
        )
        sut.addPhotos([makeInput(), makeInput()])
        let draftID = try XCTUnwrap(sut.stagedPhotos.first?.id)
        XCTAssertTrue(sut.canRemovePhoto(id: draftID), "antes de publicar, toda foto é rascunho e sai")

        await sut.submit { _ in }
        let uploaded = try XCTUnwrap(sut.stagedPhotos.first)
        let failed = try XCTUnwrap(sut.stagedPhotos.last)
        XCTAssertEqual(uploaded.uploadState, .uploaded(objectKey: "key-0"))
        XCTAssertEqual(failed.uploadState, .failed)

        XCTAssertFalse(sut.canRemovePhoto(id: uploaded.id))
        sut.removePhoto(id: uploaded.id)
        XCTAssertEqual(
            sut.stagedPhotos.map(\.id), [uploaded.id, failed.id],
            "foto já confirmada continua no recado; tirá-la só da tela faria a pessoa achar que saiu"
        )

        XCTAssertTrue(sut.canRemovePhoto(id: failed.id))
        sut.removePhoto(id: failed.id)
        XCTAssertEqual(sut.stagedPhotos.map(\.id), [uploaded.id])
        XCTAssertEqual(sut.submitLabel, FMCopy.muralComposeDoneCTA)
        XCTAssertNil(sut.errorMessage, "não sobrou foto para enviar: a mensagem de falha sai junto")
    }
```

Dois pontos da montagem que o executor precisa saber:
- em `testAfterPublishOnlyPendingOrFailedPhotosCanBeRemoved`, o stub de presign devolve `key-0` e `key-1` na ordem das fotos, e `PhotoUploadOutcomeTransport` falha só a `key-1`; o confirm da `key-0` dá certo, e `anyUploadFailed` preenche a mensagem de falha parcial;
- em `testSubmitWhilePerPhotoRetryConfirmIsInFlightDoesNothing`, o portão fica dentro de `send`, depois de contar e registrar o corpo, então `isWaiting` só vira verdadeiro com o PUT da retentativa já feito.

- [ ] **Step 2: Rodar e ver falhar**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/ComposeRecadoViewModelTests`
Expected: FAIL na compilação, com `value of type 'ComposeRecadoViewModel' has no member 'isRecadoPublished'`, `... has no member 'submitLabel'`, `... has no member 'canRemovePhoto'` e `type 'FMCopy' has no member 'muralComposeRetryPhotosCTA'`.

- [ ] **Step 3: Textos novos em `FMCopy`**

Logo depois de `muralComposeSubmitCTAEditing`:

```swift
    /// Rótulo do botão de enviar depois que o recado já foi publicado e alguma foto ficou
    /// para trás (A13): o toque só reenvia as fotos deste mesmo recado, nunca cria outro.
    static let muralComposeRetryPhotosCTA = "Enviar fotos"
    /// Rótulo do botão de enviar quando o recado já foi publicado e não sobrou foto para
    /// enviar (A13): o toque só fecha a tela.
    static let muralComposeDoneCTA = "Concluir"
```

- [ ] **Step 4: Implementar no view model**

Propriedades novas, perto de `canSubmit`:
- `var isRecadoPublished: Bool { lastKnownRecadoID != nil }`, com doc: "O recado desta tela já existe no servidor (criado ou salvo nesta sessão). A partir daqui o botão só cuida das fotos deste recado, e a tela trava o resto do conteúdo (A13)."
- `private var hasPhotosToSend: Bool`: alguma foto `.pending` ou `.failed`.
- `var submitLabel: String`: sem `isRecadoPublished`, o rótulo por modo de hoje (`muralComposeSubmitCTANew` ou `muralComposeSubmitCTAEditing`); com ele, `hasPhotosToSend ? FMCopy.muralComposeRetryPhotosCTA : FMCopy.muralComposeDoneCTA`.

`canSubmit`: logo depois do `guard !isSubmitting, !hasUploadInFlight`, acrescente `if isRecadoPublished { return true }`, com um comentário de uma linha: depois de publicado, o botão reenvia ou conclui e nunca trava, mesmo num recado só de foto com todas falhadas. O doc de `canSubmit` ganha a mesma frase.

Remoção de foto, logo acima de `removePhoto(id:)`:

```swift
    /// Se a foto pode sair da tela (A13). Antes de publicar, toda foto é rascunho e sai.
    /// Depois de publicar, só sai foto que ainda não está no recado: `.pending` ou `.failed`.
    /// Uma `.uploaded` já foi confirmada no servidor e continua no recado; tirá-la só daqui
    /// faria a pessoa achar que ela saiu. Uma `.uploading` está em voo.
    func canRemovePhoto(id: UUID) -> Bool {
        guard let photo = stagedPhotos.first(where: { $0.id == id }) else { return false }
        guard isRecadoPublished else { return true }
        switch photo.uploadState {
        case .pending, .failed: return true
        case .uploading, .uploaded: return false
        }
    }
```

`removePhoto(id:)` passa a ser:

```swift
    func removePhoto(id: UUID) {
        guard canRemovePhoto(id: id) else { return }
        stagedPhotos.removeAll { $0.id == id }
        // Recado publicado e nada mais para enviar: o rótulo vira "Concluir", e a mensagem
        // de falha parcial de antes não pode continuar no rodapé (A13).
        if isRecadoPublished, !hasPhotosToSend {
            errorMessage = nil
        }
    }
```

`submit`: o primeiro `guard` vira `guard !isSubmitting, !hasUploadInFlight else { return .alreadyInFlight }`, e logo abaixo, **antes** da revalidação do lembrete:

```swift
        // A13: o recado desta tela já existe. Tocar de novo nunca cria nem salva outra vez:
        // devolve as fotos que falharam para a fila e as envia para o MESMO recado. Não chama
        // `onSuccess` de novo (o feed já recebeu o recado; inserir de novo duplicaria o
        // cartão) e não revalida o lembrete, que o servidor já aceitou.
        if let recadoID = lastKnownRecadoID {
            isSubmitting = true
            errorMessage = nil
            defer { isSubmitting = false }
            requeueFailedPhotos()
            await uploadPendingPhotos(recadoID: recadoID)
            return finishPublication(closeCompose: closeCompose)
        }
```

`retryUpload(photoID:)`:
- primeiro `guard` novo: `guard !isSubmitting else { return }`;
- `setUploadState(photoID: photo.id, to: .uploading)` sobe para **antes** do presign, logo depois de `let photo = stagedPhotos[index]`, com o comentário "Em voo desde o pedido do link até o confirm voltar (A13): sem isso, o botão de enviar pegaria a mesma foto ainda marcada como falha e ela subiria duas vezes, ou fecharia a tela com o confirm em voo.";
- a linha `setUploadState(photoID: photo.id, to: .uploading)` que hoje fica depois do presign sai;
- `guard let upload = presigned.uploads.first else { return }` vira `guard let upload = presigned.uploads.first else { setUploadState(photoID: photo.id, to: .failed); return }`;
- a linha `setUploadState(photoID: photo.id, to: .uploaded(objectKey: upload.objectKey))`, que hoje fica entre o envio e o confirm, desce para **depois** do `_ = try await apiClient.confirmPhotoUploads(...)` e antes do `if !stagedPhotos.contains(where: { $0.uploadState == .failed })`. O comentário de D-11 sobre a data de captura continua junto do confirm;
- o `catch` continua marcando `.failed`, e agora cobre também o confirm com a foto ainda `.uploading`.

O corpo do `do` fica, nesta ordem: presign; `guard let upload`; envio dos bytes; confirm; `.uploaded(objectKey:)`; limpeza de `errorMessage` quando não sobra foto `.failed`.

`uploadPendingPhotos(recadoID:)`:
- nos dois `catch` do presign, `markFailed(photoIDs: pending.map(\.id))` antes de preencher `errorMessage`; as mensagens não mudam. O comentário "Nenhum envio é tentado quando o presign já recusa o lote inteiro." ganha: "e as fotos do pedido viram falha, nunca ficam pendentes girando (A13)";
- logo depois do `do/catch` do presign, antes do laço:

```swift
        // Resposta com menos links do que fotos (A13): `zip` abaixo cortaria em silêncio e as
        // que sobram ficariam pendentes para sempre. Viram falha, com retentativa.
        markFailed(photoIDs: pending.dropFirst(presigned.uploads.count).map(\.id))
```

O resto de `uploadPendingPhotos` não muda: `anyUploadFailed` já conta as que sobraram.

Auxiliares privados novos, ao lado de `markFailed(keys:)`:
- `private func requeueFailedPhotos()`: toda foto `.failed` volta a `.pending`;
- `private func markFailed(photoIDs: [UUID])`: toda foto cujo id está na lista vira `.failed`.

No doc de `submit`, depois da frase de A12, acrescente: "Depois que o recado existe nesta sessão, Postar só envia as fotos pendentes ou falhadas desse recado (A13)."

- [ ] **Step 5: Rodar e ver passar**

Run: `xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/ComposeRecadoViewModelTests`
Expected: `** TEST SUCCEEDED **`. `testRetryUploadOnFailedPhotoRedoesPresignAndUploadForThatPhotoOnly`, `testRetryUploadSendsThatPhotosOwnCapturedAtNotAnotherPhotos`, `testPresignRejectedWithPhotoLimitExceededShowsCapMessageAndAttemptsNoUpload` e `testEditSaveAfterChangingDateSendsNewPairAndRevalidates` continuam verdes. No último, o primeiro envio é bloqueado e não publica, então o segundo ainda é uma edição completa.

- [ ] **Step 6: Commit**

Troque a última linha da mensagem (`<linhas de autoria do harness>`) pelas linhas de autoria que o harness da sua sessão indicou, e só então rode:

```bash
FMCOPY="$(grep -rln '^enum FMCopy' client/FridgeMagnet)"
git add client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift client/FridgeMagnetTests/ComposeRecadoViewModelTests.swift "$FMCOPY"
git commit -F- <<'EOF'
fix(mural): tentar de novo envia só as fotos do recado já publicado

Em linguagem simples: se as fotos não sobem, tocar de novo no botão tenta enviar só as fotos do recado que já foi publicado, sem criar uma cópia dele; uma foto recusada mostra que falhou em vez de ficar carregando para sempre; e uma foto que já entrou no recado não pode mais ser tirada da tela como se saísse dele.

Com lastKnownRecadoID preenchido, submit devolve as fotos failed para pending e roda uploadPendingPhotos no mesmo recado, sem POST/PATCH, sem novo onSuccess e sem revalidar o lembrete. Presign recusado e resposta com menos links marcam as fotos como failed. canSubmit fica verdadeiro depois de publicado; submitLabel troca para "Enviar fotos" ou "Concluir" (FMCopy). canRemovePhoto só libera pending ou failed depois de publicado, e removePhoto limpa errorMessage quando não sobra nada para enviar. retryUpload marca uploading antes do presign, só marca uploaded depois do confirm e não roda com submit em voo; submit devolve alreadyInFlight com envio de foto em voo, inclusive o confirm da retentativa. O teste que travava o botão num recado só de foto passa a afirmar o contrário. Achado A13.

<linhas de autoria do harness>
EOF
git log -1 --format=%B | grep -c 'linhas de autoria do harness'
```

Expected: o commit é criado e o `grep -c` imprime `0`. Se imprimir `1`, corrija com `git commit --amend` trocando a linha pelas de autoria.

---

### Task 3: A13 — foto cujo confirm falhou é confirmada de novo com a mesma chave

**Files:**
- Modify: `client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift` (`StagedPhoto` ganha `unconfirmedObjectKey`; `setUploadState(photoID:to:)`; `markFailed(keys:)` vira `markFailed(keys:keepKeyForReconfirm:)`; o `catch` do confirm em `uploadPendingPhotos(recadoID:)`; `retryUpload(photoID:)`; o caminho "só fotos" de `submit`; `requeueFailedPhotos()`; `canRemovePhoto(id:)`; auxiliares novos `reconfirmUnconfirmedPhotos(recadoID:onlyPhotoID:)` e `markConfirmFailed(photoID:objectKey:)`)
- Test: `client/FridgeMagnetTests/ComposeRecadoViewModelTests.swift` (`ComposePhotoGateTransport` ganha falhas de confirm programadas; três testes novos no fim da seção `// MARK: Fotos depois de publicado (A13)`)

**Interfaces:**
- Consumes: `isRecadoPublished`, `canRemovePhoto(id:)`, `requeueFailedPhotos()`, o caminho "só fotos" de `submit` e `ComposePhotoGateTransport`, todos da Task 2.
- Produces: `StagedPhoto.unconfirmedObjectKey: String?`, um `var` com valor padrão `nil`. Fora do view model ele só é lido, porque `stagedPhotos` já é `private(set)` (`ComposeRecadoViewModel.swift:77`).

Por que esta tarefa existe: se o servidor gravou a foto e só a resposta do confirm se perdeu, pedir link novo gera chave nova, e o recado fica com a foto duas vezes. O confirm do servidor ignora chave já gravada (`backend/Sources/App/Controllers/RecadoPhotoController.swift:203-208`), então confirmar de novo a **mesma** chave nunca duplica. Quando a resposta é "a foto não chegou" (`.photoNotUploaded`), nada foi gravado: a checagem de chegada de todas as chaves novas (`:240-251`) roda antes de gravar qualquer uma (`:253`). Aí a chave deixa de valer e a foto sobe do zero.

- [ ] **Step 1: Escrever os testes que falham**

Em `ComposePhotoGateTransport` (Task 2), acrescente falhas de confirm programadas por número de chamada:

```swift
    /// Como o N-ésimo confirm falha (A13, Task 3): servidor fora (500 sem corpo, motivo
    /// desconhecido, então a foto pode já ter sido gravada) ou "a foto não chegou".
    enum ConfirmFailure: Sendable {
        case serverDown
        case notUploaded
    }
```

- propriedade `private let confirmFailures: [Int: ConfirmFailure]`;
- `init` ganha o parâmetro `confirmFailures: [Int: ConfirmFailure] = [:]` no fim, guardado na propriedade;
- no ramo `/photos/confirm`, logo depois da linha do portão (`if confirmCount == gatedConfirmCall ...`):

```swift
            switch confirmFailures[confirmCount] {
            case .serverDown:
                return (Data(), HTTPURLResponse(url: url, statusCode: 500, httpVersion: nil, headerFields: nil)!)
            case .notUploaded:
                let data = try ServerWire.encoder.encode(APIErrorResponse(code: .photoNotUploaded, message: "erro de teste"))
                return (data, HTTPURLResponse(url: url, statusCode: 409, httpVersion: nil, headerFields: nil)!)
            case nil:
                break
            }
```

No fim da seção `// MARK: Fotos depois de publicado (A13)`:

```swift
    private func makeGatedPhotoSut(
        _ gated: ComposePhotoGateTransport, uploadTransport: PhotoUploadOutcomeTransport
    ) -> ComposeRecadoViewModel {
        let sut = ComposeRecadoViewModel(
            mode: .new,
            apiClient: APIClient(transport: gated, baseURL: url()),
            photoUploadService: PhotoUploadService(transport: uploadTransport)
        )
        sut.text = "Confirm perdido"
        return sut
    }

    func testSecondTapReconfirmsTheSameKeyInsteadOfUploadingAgain() async throws {
        let gated = ComposePhotoGateTransport(recado: makeRecado(text: "Confirm perdido"), confirmFailures: [1: .serverDown])
        let uploadTransport = PhotoUploadOutcomeTransport()
        let sut = makeGatedPhotoSut(gated, uploadTransport: uploadTransport)
        sut.addPhotos([makeInput()])

        let first = await sut.submit { _ in }
        XCTAssertEqual(first, .publishedWithPhotoFailures)
        let photo = try XCTUnwrap(sut.stagedPhotos.first)
        XCTAssertEqual(photo.uploadState, .failed)
        XCTAssertEqual(photo.unconfirmedObjectKey, "key-0", "os bytes subiram; a chave fica guardada para confirmar de novo")
        XCTAssertFalse(sut.canRemovePhoto(id: photo.id), "a foto pode já estar no recado; tirá-la da tela enganaria a pessoa")
        XCTAssertEqual(sut.submitLabel, FMCopy.muralComposeRetryPhotosCTA)

        var closeCount = 0
        let second = await sut.submit(onSuccess: { _ in }, closeCompose: { closeCount += 1 })

        XCTAssertEqual(second, .published)
        XCTAssertEqual(closeCount, 1)
        let presignCount = await gated.presignCount
        let uploadCount = await uploadTransport.callCount
        let batches = await gated.confirmedKeyBatches
        XCTAssertEqual(presignCount, 1, "nenhum link novo: link novo daria chave nova, e o recado ficaria com a foto em dobro")
        XCTAssertEqual(uploadCount, 1, "os bytes nunca sobem de novo")
        XCTAssertEqual(batches, [["key-0"], ["key-0"]], "o segundo confirm repete a mesma chave, que o servidor ignora se já gravou")
        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .uploaded(objectKey: "key-0"))
        XCTAssertNil(sut.stagedPhotos.first?.unconfirmedObjectKey)
        XCTAssertNil(sut.errorMessage)
    }

    func testReconfirmAnsweredAsNotUploadedFallsBackToAFreshUpload() async {
        let gated = ComposePhotoGateTransport(
            recado: makeRecado(text: "Confirm perdido"),
            confirmFailures: [1: .serverDown, 2: .notUploaded]
        )
        let uploadTransport = PhotoUploadOutcomeTransport()
        let sut = makeGatedPhotoSut(gated, uploadTransport: uploadTransport)
        sut.addPhotos([makeInput()])

        await sut.submit { _ in }
        let second = await sut.submit { _ in }

        XCTAssertEqual(second, .published, "a foto não estava no armazenamento: sobe do zero no mesmo toque")
        let presignCount = await gated.presignCount
        let confirmCount = await gated.confirmCount
        let uploadCount = await uploadTransport.callCount
        let createCount = await gated.createCount
        XCTAssertEqual(presignCount, 2)
        XCTAssertEqual(confirmCount, 3, "confirm perdido, confirm de novo recusado e confirm da foto nova")
        XCTAssertEqual(uploadCount, 2)
        XCTAssertEqual(createCount, 1)
        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .uploaded(objectKey: "key-0"))
    }

    func testPerPhotoRetryAlsoReconfirmsTheSameKey() async throws {
        let gated = ComposePhotoGateTransport(recado: makeRecado(text: "Confirm perdido"), confirmFailures: [1: .serverDown])
        let uploadTransport = PhotoUploadOutcomeTransport()
        let sut = makeGatedPhotoSut(gated, uploadTransport: uploadTransport)
        sut.addPhotos([makeInput()])
        await sut.submit { _ in }
        let photoID = try XCTUnwrap(sut.stagedPhotos.first?.id)

        await sut.retryUpload(photoID: photoID)

        let presignCount = await gated.presignCount
        let uploadCount = await uploadTransport.callCount
        let batches = await gated.confirmedKeyBatches
        XCTAssertEqual(presignCount, 1, "a retentativa por foto também confirma a mesma chave antes de pedir link")
        XCTAssertEqual(uploadCount, 1)
        XCTAssertEqual(batches, [["key-0"], ["key-0"]])
        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .uploaded(objectKey: "key-0"))
        XCTAssertNil(sut.errorMessage)
    }
```

O teste existente `testConfirmRejectedWithPhotoNotUploadedMarksThoseFilesFailedAndShowsPartialFailure` continua como está: o confirm recusado como "não chegou" deixa a foto `.failed` **sem** chave, e ele só olha `uploadState` e `errorMessage`.

- [ ] **Step 2: Rodar e ver falhar**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/ComposeRecadoViewModelTests`
Expected: FAIL na compilação, com `value of type 'ComposeRecadoViewModel.StagedPhoto' has no member 'unconfirmedObjectKey'`.

- [ ] **Step 3: Implementar no view model**

Em `StagedPhoto`, depois de `var uploadState: UploadState`:

```swift
        /// Chave de uma foto cujos bytes já subiram, mas cujo confirm falhou por motivo
        /// desconhecido (A13). Só vale com `uploadState == .failed`. Enquanto preenchida, o
        /// reenvio confirma de novo esta chave, nunca pede link novo: o servidor ignora chave
        /// já gravada, mas não reconheceria uma chave nova como a mesma foto.
        var unconfirmedObjectKey: String? = nil
```

O `init` explícito de `StagedPhoto` não muda: o valor padrão da propriedade cobre a construção em `addPhotos`.

`setUploadState(photoID:to:)` ganha, depois da atribuição, `if state != .failed { stagedPhotos[index].unconfirmedObjectKey = nil }`, com o comentário "A chave à espera de confirm só vale em `.failed`; qualquer outro estado a apaga." Assim `.uploading` e `.uploaded` limpam a chave sozinhos.

Auxiliar novo, ao lado de `setUploadState`:

```swift
    /// Foto que subiu e não foi confirmada (A13): volta a `.failed` guardando a chave para
    /// confirmar de novo, ou sem chave (`nil`) quando o servidor disse que ela não chegou.
    private func markConfirmFailed(photoID: UUID, objectKey: String?) {
        guard let index = stagedPhotos.firstIndex(where: { $0.id == photoID }) else { return }
        stagedPhotos[index].uploadState = .failed
        stagedPhotos[index].unconfirmedObjectKey = objectKey
    }
```

`markFailed(keys:)` vira `markFailed(keys: [String], keepKeyForReconfirm: Bool)`: além de pôr `.failed`, grava `unconfirmedObjectKey = keepKeyForReconfirm ? key : nil`.

Em `uploadPendingPhotos(recadoID:)`, o `catch` único do confirm vira dois, com a mesma mensagem nos dois:

```swift
        } catch APIClientError.apiError(.photoNotUploaded) {
            // Confirm recusado porque os bytes não chegaram (T-02-45): o servidor não gravou
            // nada, então a chave não serve mais e a foto volta a subir do zero.
            markFailed(keys: uploadedItems.map(\.objectKey), keepKeyForReconfirm: false)
            errorMessage = FMCopy.muralComposePhotoUploadPartialFailure
        } catch {
            // Motivo desconhecido (rede caiu, servidor fora): o servidor pode ter gravado e só
            // a resposta se perdido. A chave fica guardada para confirmar de novo (A13).
            markFailed(keys: uploadedItems.map(\.objectKey), keepKeyForReconfirm: true)
            errorMessage = FMCopy.muralComposePhotoUploadPartialFailure
        }
```

Auxiliar novo, antes de `uploadPendingPhotos`:

```swift
    /// Confirma de novo, com a mesma chave, cada foto `.failed` que guardou chave (A13). Um
    /// pedido por foto: num lote, uma chave faltando faria o servidor recusar todas, e não
    /// daria para saber quais das outras já estavam gravadas. `onlyPhotoID` restringe a uma
    /// foto (retentativa por foto); `nil` cobre todas (botão principal).
    private func reconfirmUnconfirmedPhotos(recadoID: UUID, onlyPhotoID: UUID? = nil) async {
        let targets = stagedPhotos.filter { photo in
            photo.uploadState == .failed && photo.unconfirmedObjectKey != nil
                && (onlyPhotoID == nil || photo.id == onlyPhotoID)
        }
        for photo in targets {
            guard let key = photo.unconfirmedObjectKey else { continue }
            setUploadState(photoID: photo.id, to: .uploading)
            do {
                _ = try await apiClient.confirmPhotoUploads(
                    recadoID: recadoID,
                    photos: [ConfirmPhotoUploadItem(objectKey: key, capturedAt: photo.capturedAt)]
                )
                setUploadState(photoID: photo.id, to: .uploaded(objectKey: key))
            } catch APIClientError.apiError(.photoNotUploaded) {
                markConfirmFailed(photoID: photo.id, objectKey: nil)
            } catch {
                markConfirmFailed(photoID: photo.id, objectKey: key)
                errorMessage = FMCopy.muralComposePhotoUploadPartialFailure
            }
        }
    }
```

A data de captura vai da própria `StagedPhoto` (D-11), como nos outros confirms.

No caminho "só fotos" de `submit` (o `if let recadoID = lastKnownRecadoID` da Task 2), a primeira linha depois de `defer { isSubmitting = false }` passa a ser `await reconfirmUnconfirmedPhotos(recadoID: recadoID)`, antes de `requeueFailedPhotos()`. O comentário do bloco ganha: "Foto que subiu e não foi confirmada é confirmada de novo com a mesma chave antes de tudo."

`requeueFailedPhotos()`: só volta a `.pending` a foto `.failed` com `unconfirmedObjectKey == nil`. Uma que continua com chave (o confirm de novo falhou por motivo desconhecido) fica `.failed`, e `finishPublication` devolve `.publishedWithPhotoFailures` com a mensagem de falha parcial que `reconfirmUnconfirmedPhotos` preencheu.

`canRemovePhoto(id:)`: o caso `.failed` passa a devolver `photo.unconfirmedObjectKey == nil`; `.pending` continua `true`. O doc ganha: "Uma `.failed` com chave à espera de confirm pode já estar no recado, então também não sai."

`retryUpload(photoID:)`:
- logo depois do `guard stagedPhotos[index].uploadState == .failed`, antes de `let photo = stagedPhotos[index]`:

```swift
        // A13: os bytes desta foto já subiram e só o confirm falhou. Confirma de novo a mesma
        // chave; link novo só se o servidor disser que ela não chegou.
        if stagedPhotos[index].unconfirmedObjectKey != nil {
            await reconfirmUnconfirmedPhotos(recadoID: recadoID, onlyPhotoID: photoID)
            guard let after = stagedPhotos.first(where: { $0.id == photoID }),
                  after.uploadState == .failed, after.unconfirmedObjectKey == nil else {
                if !stagedPhotos.contains(where: { $0.uploadState == .failed }) {
                    errorMessage = nil
                }
                return
            }
        }
```

- a linha `let photo = stagedPhotos[index]` vira `guard let photo = stagedPhotos.first(where: { $0.id == photoID }) else { return }`: `stagedPhotos` pode ter mudado durante o `await` de cima, e o `index` antigo deixaria de valer. O `index` do começo da função continua só nas duas checagens antes do bloco;
- o fluxo depois do bloco: reconfirmar deu certo (foto `.uploaded`) ou falhou de novo por motivo desconhecido (foto `.failed` com chave) encerra a função; o servidor disse que a foto não chegou (foto `.failed` sem chave) segue para o link novo, como uma retentativa comum;
- no `do`, guarde `var uploadedKey: String?` antes dele e preencha `uploadedKey = upload.objectKey` logo depois do envio dos bytes, antes do confirm;
- o `catch` único vira:

```swift
        } catch APIClientError.apiError(.photoNotUploaded) {
            setUploadState(photoID: photo.id, to: .failed)
        } catch {
            // Se os bytes já subiram, a falha foi no confirm: guarda a chave (A13).
            markConfirmFailed(photoID: photo.id, objectKey: uploadedKey)
        }
```

- [ ] **Step 4: Rodar e ver passar**

Run: `xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/ComposeRecadoViewModelTests`
Expected: `** TEST SUCCEEDED **`, com os testes da Task 2 e `testConfirmRejectedWithPhotoNotUploadedMarksThoseFilesFailedAndShowsPartialFailure` ainda verdes.

- [ ] **Step 5: Commit**

Troque a última linha da mensagem (`<linhas de autoria do harness>`) pelas linhas de autoria que o harness da sua sessão indicou, e só então rode:

```bash
git add client/FridgeMagnet/Features/Mural/ComposeRecadoViewModel.swift client/FridgeMagnetTests/ComposeRecadoViewModelTests.swift
git commit -F- <<'EOF'
fix(mural): foto que subiu mas não foi confirmada não entra duas vezes no recado

Em linguagem simples: quando uma foto chega ao servidor mas a resposta se perde no caminho, tentar de novo só confirma aquela mesma foto, em vez de mandá-la outra vez e fazer o recado mostrar a foto repetida.

StagedPhoto guarda unconfirmedObjectKey quando o confirm falha por motivo desconhecido; com photoNotUploaded a chave é descartada, porque o servidor checa a chegada de todas as chaves antes de gravar. reconfirmUnconfirmedPhotos confirma de novo, uma por pedido, antes de requeueFailedPhotos no botão principal e antes do presign em retryUpload. requeueFailedPhotos e canRemovePhoto deixam de fora a foto com chave à espera de confirm. Achado A13.

<linhas de autoria do harness>
EOF
git log -1 --format=%B | grep -c 'linhas de autoria do harness'
```

Expected: o commit é criado e o `grep -c` imprime `0`. Se imprimir `1`, corrija com `git commit --amend` trocando a linha pelas de autoria.

---

### Task 4: Ligação na tela de compose (fechamento, rótulo, conteúdo travado e remoção de foto)

**Files:**
- Modify: `client/FridgeMagnet/Features/Mural/ComposeRecadoView.swift`, pelos símbolos `submitButton`, `ctaLabel`, o campo de legenda ligado a `$viewModel.text`, o uso de `optionRows` no `body`, a chamada de `removeStagedPhotoButton` (ou, se o Plano B renomeou, o botão que chama `viewModel.removePhoto(id:`) e os comentários de doc de `onSuccess`, de `submitButton` e de `removeStagedPhotoButton`

**Interfaces:**
- Consumes: `submit(onSuccess:closeCompose:)` (Task 1); `submitLabel`, `isRecadoPublished` e `canRemovePhoto(id:)` (Task 2, regra fechada na Task 3).
- Produces: nada novo; a tela só repassa.

O arquivo pode já ter sido migrado pelo Plano B Task 9 (barra `MDTopAppBar`, legenda em `MDTextField`, linhas de opção em `MDChip`). Leia-o como estiver e mude só o que está abaixo.

O botão da esquerda da barra (`FMCopy.cancelButtonLabel`, "Cancelar") **não muda** nesta tarefa, mesmo depois de publicar. É o padrão adotado até o Joel responder a pergunta "Cancelar ou Fechar depois de publicar" (Perguntas para você). Não troque o texto sem a resposta.

- [ ] **Step 1: Ver a regra antiga no arquivo (checagem que falha)**

Run: `grep -nE 'errorMessage == nil|closeCompose:|isRecadoPublished|submitLabel|canRemovePhoto' client/FridgeMagnet/Features/Mural/ComposeRecadoView.swift; echo "fim: $?"`
Expected: antes da mudança, ao menos uma linha com `errorMessage == nil` e nenhuma com `closeCompose:`, `isRecadoPublished`, `submitLabel` ou `canRemovePhoto`.

- [ ] **Step 2: Mudar a tela**

- `submitButton`: a ação do botão, hoje `Task { await viewModel.submit { recado in onSuccess(recado) }; if viewModel.errorMessage == nil { dismiss() } }`, vira:

```swift
                Task {
                    // Quem decide fechar é o view model (A12): só quando tudo foi publicado.
                    await viewModel.submit(onSuccess: { recado in onSuccess(recado) }, closeCompose: { dismiss() })
                }
```

  A regra de habilitar continua exatamente `.disabled(!viewModel.canSubmit)`, e o rótulo continua `Text(ctaLabel)` com o estilo que estiver.
- `ctaLabel`: o corpo vira `viewModel.submitLabel`. O `switch viewModel.mode` sai dali: o rótulo por modo agora mora no view model.
- Conteúdo travado depois de publicar: no campo de legenda ligado a `$viewModel.text` (`TextField` ou `MDTextField`, conforme o arquivo estiver) e na chamada de `optionRows` dentro do `body`, acrescente `.disabled(viewModel.isRecadoPublished)`. A seção de fotos (`photoSection`) não recebe esse modificador, porque adicionar e tentar de novo continuam valendo, e remover segue a regra do item abaixo. O `.disabled(viewModel.isSubmitting)` do `ScrollView` fica como está.
- Remoção de foto: na página do carrossel (`stagedPhotoPage`, ou o equivalente do Plano B), a chamada `removeStagedPhotoButton(photo)` passa a ficar dentro de `if viewModel.canRemovePhoto(id: photo.id) { ... }`. O "x" some quando a regra nega: foto já publicada, em voo ou à espera de novo confirm. Ocultar, e não só desabilitar, evita um controle morto no canto de cada foto já enviada. O doc de `removeStagedPhotoButton` troca "remover uma foto ainda não publicada é uma edição desfazível" por "só aparece quando `canRemovePhoto(id:)` deixa (A13): foto que já está no recado não sai pela tela".
- Comentários de doc:
  - o de `onSuccess` passa a dizer que ele é chamado uma vez, quando o recado é criado ou salvo; que reenviar fotos depois não o chama de novo; e que a tela fecha só quando o view model chama `closeCompose` (resultado `.published`);
  - o de `submitButton` troca "A tela só se fecha sozinha quando `submit()` não deixou nenhum `errorMessage`" por "A tela só fecha quando o view model pede (`closeCompose`, resultado `.published`); bloqueio pela dica de lembrete e falha de foto mantêm a tela aberta (A12, A13)".

- [ ] **Step 3: Conferir e rodar a suíte do cliente**

Run: `grep -nE 'errorMessage == nil|closeCompose:|isRecadoPublished|submitLabel|canRemovePhoto' client/FridgeMagnet/Features/Mural/ComposeRecadoView.swift; xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E '\*\* TEST (SUCCEEDED|FAILED) \*\*'`
Expected (contagens mínimas, porque o Plano B pode ter dividido `optionRows` em chips ou citado os símbolos em comentário):
- nenhuma linha com `errorMessage == nil`;
- ao menos uma linha com `closeCompose:`, ao menos duas com `isRecadoPublished`, ao menos uma com `submitLabel` e ao menos uma com `canRemovePhoto`;
- `** TEST SUCCEEDED **`, inclusive `ComposeScreensTests` se o Plano B já tiver rodado.

- [ ] **Step 4: Commit**

Troque a última linha da mensagem (`<linhas de autoria do harness>`) pelas linhas de autoria que o harness da sua sessão indicou, e só então rode:

```bash
git add client/FridgeMagnet/Features/Mural/ComposeRecadoView.swift
git commit -F- <<'EOF'
fix(mural): a tela de novo recado obedece ao resultado do envio

Em linguagem simples: a tela de escrever recado só fecha quando tudo foi publicado; depois de publicar, o botão passa a dizer "Enviar fotos" ou "Concluir", o texto que já foi enviado fica travado para não se perder uma mudança que não seria salva, e a foto que já entrou no recado perde o botão de tirar.

submitButton passa closeCompose: { dismiss() } a submit e deixa de olhar errorMessage. ctaLabel lê viewModel.submitLabel. Legenda e optionRows recebem .disabled(viewModel.isRecadoPublished). O botão de remover foto só aparece quando viewModel.canRemovePhoto(id:) deixa. O botão Cancelar fica como está, à espera de decisão. Achados A12 e A13 (lado da tela).

<linhas de autoria do harness>
EOF
git log -1 --format=%B | grep -c 'linhas de autoria do harness'
```

Expected: o commit é criado e o `grep -c` imprime `0`. Se imprimir `1`, corrija com `git commit --amend` trocando a linha pelas de autoria.

---

### Task 5: A14 — botão "Comentar" sempre visível no cartão

**Files:**
- Modify: o arquivo de `enum FMCopy` (dois textos, logo depois de `muralFeedCommentCountLink`)
- Modify: `client/FridgeMagnet/Features/Mural/RecadoCard.swift`, pelos símbolos: tipo e função estática novos, propriedade privada nova `commentButton`, o trecho do `body` que hoje desenha `commentSummarySection` sob `recado.commentCount > 0`, a condição `recado.commentCount >= 3` dentro de `commentSummarySection`, e os comentários de doc do tipo, de `onOpenDetail` e de `commentSummarySection`
- Create: `client/FridgeMagnetTests/RecadoCardCommentEntryTests.swift`

**Interfaces:**
- Consumes: `RecadoCard.onOpenDetail` (já ligado por `MuralFeedView` a `selectedRecado = recado`; não muda).
- Produces:
  - `struct RecadoCard.CommentAffordances: Equatable { let showsPreview: Bool; let showsCountLink: Bool }`;
  - `static func RecadoCard.commentAffordances(commentCount: Int) -> CommentAffordances`;
  - `FMCopy.muralRecadoCommentAction` ("Comentar");
  - `FMCopy.muralRecadoCommentAccessibilityHint`.

O que o teste prova e o que não prova: os testes abaixo cobrem só a regra pura da prévia e do link, e os textos. O botão "Comentar" é desenhado sem condição no `body`, então não há regra dele para testar. Que ele aparece no cartão e chama `onOpenDetail` fica na checagem de leitura do Step 5 e, de verdade, na Verificação humana, item 3.

- [ ] **Step 1: Escrever o teste que falha**

```swift
import XCTest
@testable import FridgeMagnet

/// A14: todo recado nasce sem comentário. O botão "Comentar" é desenhado sempre, sem regra;
/// estes testes cobrem só o que depende da contagem (prévia e link).
@MainActor
final class RecadoCardCommentEntryTests: XCTestCase {
    func testRecadoWithoutCommentsShowsNeitherPreviewNorCountLink() {
        let none = RecadoCard.commentAffordances(commentCount: 0)
        XCTAssertFalse(none.showsPreview, "sem comentário não há prévia: o único caminho para o primeiro é o botão")
        XCTAssertFalse(none.showsCountLink)
    }

    func testPreviewAndCountLinkKeepTheirRules() {
        XCTAssertEqual(
            RecadoCard.commentAffordances(commentCount: 1),
            .init(showsPreview: true, showsCountLink: false)
        )
        XCTAssertEqual(
            RecadoCard.commentAffordances(commentCount: 2),
            .init(showsPreview: true, showsCountLink: false)
        )
        XCTAssertEqual(
            RecadoCard.commentAffordances(commentCount: 3),
            .init(showsPreview: true, showsCountLink: true)
        )
    }

    func testCommentButtonCopyIsPortuguese() {
        XCTAssertEqual(FMCopy.muralRecadoCommentAction, "Comentar")
        XCTAssertEqual(FMCopy.muralRecadoCommentAccessibilityHint, "Abre o recado para ler e escrever comentários.")
    }
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/RecadoCardCommentEntryTests`
Expected: FAIL na compilação, com `type 'RecadoCard' has no member 'commentAffordances'`.

- [ ] **Step 3: Textos em `FMCopy`**

Logo depois de `muralFeedCommentCountLink`:

```swift
    /// Botão sempre visível no cartão do recado que abre o detalhe, onde se lê e se escreve
    /// comentário (A14) — sem ele, recado sem comentário não tinha como receber o primeiro.
    static let muralRecadoCommentAction = "Comentar"
    /// Dica falada pelo leitor de tela no botão acima.
    static let muralRecadoCommentAccessibilityHint = "Abre o recado para ler e escrever comentários."
```

- [ ] **Step 4: Implementar no cartão**

Em `RecadoCard`, perto de `commentSummarySection`:

```swift
    /// O que o cartão mostra sobre comentários e depende da contagem (A14), como regra pura e
    /// testável. O botão "Comentar" não entra aqui: é desenhado sempre, porque é o único
    /// caminho para o primeiro comentário, e a prévia só existe quando já há comentário.
    struct CommentAffordances: Equatable {
        /// Prévia dos dois comentários mais recentes; o toque nela também abre o detalhe.
        let showsPreview: Bool
        /// Link "Ver todos os N comentários", a partir de 3.
        let showsCountLink: Bool
    }

    static func commentAffordances(commentCount: Int) -> CommentAffordances {
        CommentAffordances(showsPreview: commentCount > 0, showsCountLink: commentCount >= 3)
    }
```

No `body`, o trecho `if recado.commentCount > 0 { commentSummarySection … }` vira:

```swift
                commentButton
                if Self.commentAffordances(commentCount: recado.commentCount).showsPreview {
                    commentSummarySection
                        .padding(.top, FMSpacing.sm)
                }
```

Se o arquivo já foi migrado, o recuo da prévia é o que estiver lá (`MDSpacing.s8` no Plano B): mantenha o valor do arquivo e troque só a condição.

Dentro de `commentSummarySection`, `if recado.commentCount >= 3` vira `if Self.commentAffordances(commentCount: recado.commentCount).showsCountLink`.

`private var commentButton: some View`, ligado a `onOpenDetail()`, no estilo do arquivo como estiver.

Se o arquivo já tem `import MaterialDesign` (Plano B Task 8 rodou):

```swift
    private var commentButton: some View {
        Button {
            onOpenDetail()
        } label: {
            MDButtonLabel(title: FMCopy.muralRecadoCommentAction, systemImage: "bubble.right")
        }
        .buttonStyle(.md(.text))
        .mdTouchTarget()
        .accessibilityHint(FMCopy.muralRecadoCommentAccessibilityHint)
    }
```

Se não tem:

```swift
    private var commentButton: some View {
        Button {
            onOpenDetail()
        } label: {
            Label(FMCopy.muralRecadoCommentAction, systemImage: "bubble.right")
                .font(FMTypography.label)
                .foregroundStyle(FMColor.jkAccent)
                .frame(minHeight: FMLayout.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityHint(FMCopy.muralRecadoCommentAccessibilityHint)
    }
```

O estilo de botão nunca fica no automático. O cartão é linha de `List`, e um botão com o estilo padrão faz o toque em qualquer ponto da linha disparar a ação. O texto visível é o rótulo do leitor de tela; o ícone já fica oculto para ele (`MDButtonLabel`) ou é lido como parte do `Label`.

Comentários de doc:
- o do tipo `RecadoCard` acrescenta "botão Comentar (sempre)" na ordem do corpo, entre a barra de reações e a prévia;
- o de `onOpenDetail` troca "único caminho de navegação pra comentários além da prévia de 2" por "aberto pelo botão Comentar, sempre visível (A14), e pela prévia de comentários";
- o de `commentSummarySection` tira a frase sobre o "ícone `bubble.right`" e passa a citar `commentAffordances`.

- [ ] **Step 5: Rodar e ver passar, e conferir a ligação do botão**

Run:

```bash
F=client/FridgeMagnet/Features/Mural/RecadoCard.swift
echo "botão no body: $(grep -cE '^[[:space:]]*commentButton[[:space:]]*$' "$F")"
echo "botão chama o detalhe: $(grep -A4 'private var commentButton' "$F" | grep -c 'onOpenDetail()')"
xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E '\*\* TEST (SUCCEEDED|FAILED) \*\*'
```

Expected:
- `botão no body: 1` (ou mais) e `botão chama o detalhe: 1`. É checagem de leitura: mostra que o `body` desenha `commentButton` sem condição em volta e que a ação dele é `onOpenDetail()`. Que o botão aparece e abre o detalhe de verdade só a Verificação humana, item 3, prova;
- `** TEST SUCCEEDED **`, inclusive `MuralFeedScreensTests` se o Plano B já tiver rodado.

- [ ] **Step 6: Commit**

Troque a última linha da mensagem (`<linhas de autoria do harness>`) pelas linhas de autoria que o harness da sua sessão indicou, e só então rode:

```bash
FMCOPY="$(grep -rln '^enum FMCopy' client/FridgeMagnet)"
git add client/FridgeMagnet/Features/Mural/RecadoCard.swift client/FridgeMagnetTests/RecadoCardCommentEntryTests.swift "$FMCOPY"
git commit -F- <<'EOF'
fix(mural): botão Comentar sempre visível no cartão do recado

Em linguagem simples: todo recado do mural ganha um botão para comentar, então agora dá para escrever o primeiro comentário de um recado novo.

O botão de texto com bubble.right é desenhado sempre e chama onOpenDetail; RecadoCard.commentAffordances(commentCount:) decide só a prévia (1 ou mais) e o link de contagem (3 ou mais). Rótulo e dica em FMCopy, área mínima de toque e estilo de botão explícito (linha de List). MuralFeedView e RecadoDetailView sem mudança. Achado A14.

<linhas de autoria do harness>
EOF
git log -1 --format=%B | grep -c 'linhas de autoria do harness'
```

Expected: o commit é criado e o `grep -c` imprime `0`. Se imprimir `1`, corrija com `git commit --amend` trocando a linha pelas de autoria.

---

### Task 6: Verificação final do ramo

**Files:** nenhum.

- [ ] **Step 1: Suíte completa do cliente, no Mac e com build de iOS**

Run:

```bash
GITDIR="$(git rev-parse --git-dir)"
BASE_TESTS="$(cat "$GITDIR/fm-mural-cliente-base-tests")"
NOW_TESTS="$(grep -rc 'func test' client/FridgeMagnetTests | awk -F: '{s+=$2} END {print s}')"
echo "testes antes: $BASE_TESTS agora: $NOW_TESTS diferença: $((NOW_TESTS - BASE_TESTS))"
xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E '\.swift:[0-9]+:[0-9]+: warning|\*\* TEST (SUCCEEDED|FAILED) \*\*|Executed [0-9]+ tests'
xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E '\*\* BUILD (SUCCEEDED|FAILED) \*\*'
```

Expected:
- `diferença: 19`: 3 da Task 1, 10 da Task 2 (o teste reescrito não conta), 3 da Task 3 e 3 da Task 5. O número de antes é o que a Task 1, Step 0, guardou;
- `** TEST SUCCEEDED **` e `Executed N tests, with 0 failures`;
- `** BUILD SUCCEEDED **`;
- nenhum aviso apontando para linha que este plano mudou.

- [ ] **Step 2: O backend e o pacote compartilhado não mudaram**

Run: `git diff --stat "$(cat "$(git rev-parse --git-dir)/fm-mural-cliente-base")" -- backend Shared desing-system; echo "fim-diff"`
Expected: só `fim-diff`. Por isso a suíte do backend não precisa rodar para este grupo. Se aparecer arquivo, rode `cd backend && swift test` e relate por que mudou.

- [ ] **Step 3: Nenhum log novo**

Run: `git diff "$(cat "$(git rev-parse --git-dir)/fm-mural-cliente-base")" --unified=0 -- client | grep -nE '^\+.*(logger|Logger|print\(|NSLog|os_log)'; echo "fim-log"`
Expected: só `fim-log`.

- [ ] **Step 4: Entregar ao Joel o roteiro da "Verificação humana" abaixo e encerrar com `superpowers:finishing-a-development-branch`.** Nenhum item humano é marcado como feito sem o relato dele.

---

## Verificação humana (Joel)

Precisa de um aparelho ou do Mac com o app de teste, ligado ao backend local com o armazenamento de fotos funcionando. Uma segunda conta da mesma casa é opcional e ajuda nos itens 2.7 e 3.6. **Nada aqui é marcado como feito sem o seu relato.**

1. **Lembrete vencido não fecha a tela (A12).**
   1. Toque em criar recado e escreva um texto de algumas linhas.
   2. Em lembrete, escolha um evento daqui a 2 minutos com antecedência "na hora".
   3. Espere 3 minutos sem fechar a tela e toque em Postar.
   4. A tela continua aberta, o texto está intacto e a dica "Esse lembrete cairia no passado..." aparece sob o lembrete.
   5. Ajuste o lembrete para amanhã e toque em Postar: a tela fecha, e o recado aparece uma vez no mural.
2. **Foto recusada não duplica o recado (A13).** Uma foto GIF faz o servidor recusar o pedido de links do lote inteiro, o que reproduz a falha sem derrubar nada.
   1. Crie um recado "Teste fotos" com uma foto JPEG e uma GIF e toque em Postar.
   2. As duas mostram "Falha no envio", e nenhuma fica com o indicador girando.
   3. O botão passa a dizer "Enviar fotos", e o texto e as linhas de marcar, local e lembrete ficam desabilitados. O botão da esquerda continua "Cancelar" (ver pergunta). As duas fotos ainda mostram o "x", porque falharam e não estão no recado.
   4. Toque em "Enviar fotos": as duas falham de novo.
   5. Tire a GIF (o "x" no canto) e toque em "Enviar fotos": a JPEG sobe e a tela fecha.
   6. Puxe o mural para atualizar: existe um único "Teste fotos", com a JPEG.
   7. Com segunda conta: se você marcou alguém no passo 1, essa pessoa recebe um único aviso de menção.
   8. Crie outro recado, "Só GIF", só com uma foto GIF, e toque em Postar. Ela falha. Tire a GIF: o botão vira "Concluir" e a mensagem de falha some do rodapé ao mesmo tempo. Toque em "Concluir": a tela fecha sem nova chamada. O recado fica publicado sem foto (ver a primeira pergunta abaixo).
3. **Primeiro comentário (A14).**
   1. Num recado novo, sem comentários, o cartão mostra o botão "Comentar".
   2. Toque nele: abre o detalhe com "Nenhum comentário ainda. Seja o primeiro a comentar." e o campo de comentário.
   3. Escreva e envie; feche o detalhe: o cartão mostra a prévia com o seu comentário.
   4. No iPhone com VoiceOver: o botão é lido como "Comentar, botão" com a dica, e tocar nele não aciona nenhuma reação.
   5. No Mac: clique no botão; com acesso total ao teclado ligado, chegue nele pelo Tab e abra com espaço.
   6. Com segunda conta: a outra pessoa comenta o seu recado novo pelo mesmo botão.

**Perguntas para você responder junto com o relato:**
- **A13, recado só de foto em que tudo falhou e a pessoa cancela:** o recado fica publicado sem foto, um cartão vazio para a casa. Prefere aceitar como está, apagar esse recado ao cancelar ou fazer o servidor exigir texto ou foto confirmada? A terceira opção mexe na ordem "cria o recado, depois as fotos" e é um trabalho à parte.
- **A13, reforço no servidor:** quer uma chave de idempotência na criação de recado (o servidor ignora a segunda criação idêntica)? Exige migração. Este plano não faz, porque a duplicação era do fluxo do cliente.
- **Textos novos:** "Enviar fotos", "Concluir", "Comentar" e a dica "Abre o recado para ler e escrever comentários." estão bons?
- **"Cancelar" depois de publicar:** com o recado já publicado e a tela aberta por falha de foto, o botão da esquerda continua "Cancelar". Ao lado de "Enviar fotos", ele pode dar a entender que tocar ali desfaz o recado, o que não acontece: só fecha a tela, e o recado fica no mural. Prefere manter "Cancelar" ou trocar por "Fechar" quando o recado já foi publicado? **Padrão adotado neste plano: manter "Cancelar".** A troca é uma linha na tela e um texto novo em `FMCopy`, e só entra com a sua resposta.
- **Foto já enviada sem o "x":** depois de publicar, a foto que já entrou no recado perde o botão de tirar, porque tirá-la só da tela não a tira do recado. Apagar foto de recado publicado precisa de uma função nova no servidor. Quer isso como trabalho à parte?
- **Edição com foto reenviada:** depois de "Enviar fotos" na edição, o cartão só mostra a foto nova na próxima atualização do mural. É o achado médio "recado com foto aparece sem a foto"; quer puxá-lo para logo depois deste grupo?

## Cobertura do desenho

| Item | Tarefa |
|---|---|
| A12: resultado explícito do envio; fechar só em publicado | Task 1 (view model), Task 4 (tela) |
| A12: teste que exerce o fechamento (contador de `closeCompose`) e confere texto, foto e marcação | Task 1 |
| A13: segundo toque reenvia fotos do mesmo recado, sem POST/PATCH e sem novo `onSuccess` | Task 2 |
| A13: presign recusado e resposta curta marcam falha | Task 2 |
| A13: botão disponível e rotulado depois de publicar; conteúdo travado | Task 2 (regra), Task 4 (tela) |
| A13: sem corrida entre retentativa por foto e o botão, no link e no confirm | Task 2 |
| A13: foto publicada, em voo ou à espera de confirm não sai da tela; remover a última falha limpa a mensagem | Task 2 e Task 3 (regra), Task 4 (tela) |
| A13: confirm que falhou é refeito com a mesma chave, sem foto em dobro | Task 3 |
| A14: botão Comentar sempre visível, acessível, ligado ao detalhe | Task 5 (regra, textos e checagem de leitura); Verificação humana, item 3 (desenho e toque) |
| Nenhuma mudança em backend, `Shared` ou policy | Task 6 |
| Verificação humana de F2-01 (comentar), F2-03 (falha de foto mantém a tela aberta) e F2-04 (revalidação do lembrete) ligada a estes achados | seção acima |

## Crítica não acatada

Nenhum item da crítica independente foi rejeitado: os dez procedem no código de `main` (`d6504f5`). Três foram acatados com ajuste, registrado aqui para o revisor:

- **Remoção depois de publicar (item 2):** a regra pedida (só `.pending` ou `.failed` saem) ganhou um caso a mais na Task 3. Uma `.failed` com chave à espera de confirm também não sai, porque pode já estar no recado (o servidor pode ter gravado e só a resposta se perdeu), e removê-la repetiria a perda silenciosa que o item quer fechar. O "x" fica oculto, e não só desabilitado, quando a regra nega.
- **Chave do confirm falhado (item 3):** acatado dentro do grupo, como Task 3 própria, e não em "Fora deste grupo". Diferença do que a crítica sugeriu: o novo confirm é feito uma foto por pedido, não em lote. Num lote, uma chave ausente do armazenamento faria o servidor recusar todas com `.photoNotUploaded` (`backend/Sources/App/Controllers/RecadoPhotoController.swift:240-251`), e o cliente não saberia quais das outras já estavam gravadas. Quando o confirm falha com `.photoNotUploaded`, a chave não é guardada, porque o servidor verifica todas as chaves novas antes de gravar a primeira (`:253`).
- **Botão Comentar (item 8):** escolhida a segunda saída da crítica: `showsCommentButton` sai do tipo, o botão é desenhado sem condição, e o teste cobre só prévia e link. A ligação com `onOpenDetail` ganhou uma checagem de leitura (Task 5, Step 5), deixada explícita como checagem de leitura, e a prova de verdade continua na Verificação humana, item 3.
