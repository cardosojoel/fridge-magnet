# Push e sessão do aparelho (C1, A1, A16, A2) Implementation Plan

> **Nota do orquestrador (29/11/2026) — vale sobre o que o plano disser em contrário.**
> Este é o plano 1 de 6 das correções do code review de 06/11/2026, na ordem: push-e-sessao,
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

**Goal:** Fazer o aviso de push seguir a conta que está de fato no aparelho: o aparelho que passa para outra conta (de outra casa ou sem casa) deixa de receber os avisos da anterior; sair da conta, sair da casa ou ser removido desliga o push e apaga os lembretes locais; sair da conta (ou perder a sessão) também desregistra o aparelho no sistema de avisos, com ou sem rede; quem ativa as notificações em Ajustes volta a receber push; e "Sair da conta" aparece na aba Casa e na tela de quem ainda não tem casa.

**Architecture:** O registro do aparelho passa por uma função de banco `claim_device_token` (`SECURITY DEFINER`) que lê usuário e casa do contexto da transação, nunca do corpo, e faz o upsert pelo `apns_token`; como `device_tokens` tem RLS forçada, a função só enxerga a linha de outra conta por uma policy nova restrita ao papel dono e a um ajuste local que só ela liga e desliga. Logout, remoção e saída apagam as linhas do aparelho ou da pessoa naquela casa, no servidor; o cliente só manda o token do próprio aparelho no logout, limpa as notificações locais quando a sessão acaba ou o servidor confirma que não há casa, pede um token novo ao sistema a cada abertura com permissão concedida, desregistra o aparelho no sistema (e esquece o token guardado) quando a conta sai, sem aceitar nenhum registro até a próxima conta entrar, e mostra o botão de sair nas duas telas.

**Tech Stack:** Swift 6 (modo de linguagem 6), Vapor 4 + Fluent + FluentSQL sobre Postgres (PL/pgSQL na migração), SwiftUI multiplataforma (iOS 18, macOS 26), UserNotifications, XCTest/XCTVapor, XcodeGen.

**Spec:** `docs/superpowers/specs/code-review-2026-11-06.md` (achados C1, A1, A2, A16; relacionados M3, M4, M12, M15, M16, M19, M22) e o relatório bruto `.backup/code-review-2026-11-06/M3-push.md` (achados 1, 2, 5, 6). Restrições R1 a R7 e itens F1-03, F1-04, F2-04 em `docs/superpowers/specs/prompts-reescritos.md`. Decisões de produto: `docs/superpowers/specs/decisoes-code-review-2026-11-29.md` (decisões 4 e 5 valem para este plano). A seção "Desenho" abaixo é a autoridade sobre as escolhas.

## Desenho

### Causa raiz confirmada no código (main `d6504f5`; nenhum arquivo de código mudou desde o commit revisado `e702361`)

- **C1.** `backend/Sources/App/Controllers/DeviceController.swift:41-43` procura a linha pelo `apns_token` em `req.scopedDB`, sob a policy de `device_tokens` (`backend/Sources/App/Migrations/CreateDeviceTokens.swift:49-55`: `household_id = casa atual OR user_id = usuário atual`). A linha de outra pessoa em outra casa é invisível; o INSERT (`:63`) bate no `unique(apns_token)` (`CreateDeviceTokens.swift:20`) e a rota devolve 409 (`:64-73`). A linha continua com a conta e a casa antigas e o fan-out da casa antiga (`RecadoController.swift:1251-1253`) a encontra. Segundo caminho, não citado no relatório consolidado: a rota está atrás de `HouseholdContextMiddleware` (`DeviceController.swift:16`), então quem ainda não tem casa recebe 403 em `HouseholdContextMiddleware.swift:58-63` antes do handler, e a linha antiga também fica.
- **A1.** `AuthController.swift:111-116` só revoga o refresh token; não existe caminho que apague `device_tokens`. `HouseholdController.swift:472` (remover) e `:524` (sair) apagam só a linha de `household_members`. No cliente, `SessionStore.swift:58-70` (`signOut`/`handleSessionExpired`) não toca nas notificações locais, e `HouseholdViewModel.swift:105-115` só reconfirma o estado.
- **A16.** `PushRegistrationService.swift:128-147`: o único caminho até `registerForRemoteNotifications()` é a resposta "permitir" de `requestAuthorization()`. A cada abertura, `FridgeMagnetApp.swift:84, 105` só reenvia o token guardado em UserDefaults (`resumePendingRegistrationIfNeeded`), que não existe para quem recusou e ligou depois em Ajustes.
- **A2.** `SessionStore.signOut()` (`SessionStore.swift:58-61`) não tem chamador em `client/FridgeMagnet` (conferido por busca), nem na aba Casa nem no gate sem casa (`OnboardingView`). Enquanto não houver C1 e A1, sair da conta abre exatamente o caminho de C1; por isso A2 vem por último.
- **Desregistro no sistema.** Nenhum caminho do cliente chama `unregisterForRemoteNotifications()` (conferido por busca); o único acesso ao registro remoto é `PushRegistrationService.beginRemoteRegistration()` (`PushRegistrationService.swift:141-147`). `PushDeviceTokenStore` (`:40-50`) só tem `save` e `read`. `SessionStore.signIn` (`SessionStore.swift:46-55`) é o único chamador de `APIClient.createSession` (conferido por busca).

### Correção escolhida

1. **C1, policy restrita ao dono + função de transferência** (decisão do planejador). Migração nova `AddDeviceTokenClaim`:
   - policy permissiva `device_token_claim` em `device_tokens`, `FOR ALL TO CURRENT_USER` (o papel dono que roda a migração), que só vale para a linha cujo `apns_token` é igual ao ajuste local `app.device_claim_token`; o `WITH CHECK` exige que a linha gravada seja do usuário e da casa do contexto;
   - função `claim_device_token(p_token text, p_platform text, p_environment text) RETURNS text`, `SECURITY DEFINER` com `SET search_path = public, pg_temp` (forma recomendada pelo Postgres para `SECURITY DEFINER`: sem `pg_temp` no fim, ele é buscado primeiro para tabelas e um papel com `TEMP` poderia sombrear `household_members`), que lê `app.current_user_id` e `app.current_household_id` (gravados pelo servidor a partir do JWT e de `household_members`), trava a linha da casa com `FOR SHARE` e, depois, a linha de filiação com `FOR SHARE` (recusa com `42501` se ela não existir), liga o ajuste, faz `INSERT ... ON CONFLICT (apns_token) DO UPDATE ... RETURNING (xmax = 0)` (ou, sem casa, apaga a linha do token), desliga o ajuste e devolve `created`, `updated` ou `released`. O `created`/`updated` sai do próprio upsert, sem `SELECT EXISTS` separado: dois registros simultâneos do mesmo token não devolvem os dois `created`;
   - `REVOKE ALL ... FROM PUBLIC` e `GRANT EXECUTE ... TO fridgemagnet_app`.
   - **Corrida com remover ou sair da casa** (decisão do planejador, depois da crítica do plano). Sem trava, o registro lia a filiação num `SELECT` simples; se `removeMember`/`leaveHousehold` apagasse a filiação e os aparelhos enquanto o registro do mesmo membro estava em andamento, o `INSERT` esperava pelo índice único e gravava a linha com a casa antiga depois do commit da remoção, e o removido voltava a ter aparelho na casa. A Task 6 deixa isso mais provável (registro a cada volta ao primeiro plano). Com as duas travas: se o registro chega primeiro, a remoção espera em `lockHouseholdRow` (`HouseholdController.swift:550-558`, `SELECT ... FOR UPDATE` em `households`) até o registro terminar, e o `DELETE` de `device_tokens` da Task 3, num comando novo e com snapshot novo, apaga a linha recém-gravada; se a remoção chega primeiro, o registro espera na trava da casa e, quando ela termina, a consulta de filiação (comando novo, snapshot novo) não acha a linha e a função recusa. A trava da casa vem **antes** da trava da filiação de propósito, na mesma ordem da remoção (casa, depois membro): travar só a filiação, como a crítica sugeria, dá impasse (`40P01`), porque a remoção segura a casa com `FOR UPDATE` e espera a filiação, e o `INSERT` do registro precisa de `FOR KEY SHARE` na casa para a chave estrangeira `device_tokens.household_id` (`CreateDeviceTokens.swift:14`). Custo: registros da mesma casa passam a esperar entrar alguém na casa, mudar papel, remover ou sair (todos com `FOR UPDATE` na casa); são operações de milissegundos. Sem teste concorrente: o comentário na função e o Review Focus cobrem.
   O `DeviceController.register` sai de trás do `HouseholdContextMiddleware`, aplica o mesmo contexto dentro da própria transação e chama a função; `released` vira o mesmo 403 de "ainda não pertence a uma casa".
2. **Sem casa, o aparelho é liberado** (decisão do planejador): quem está logado e sem casa e apresenta um token conhecido apaga a linha antiga. Depois da decisão 4 (item 7) este deixa de ser o caminho principal do logout sem rede, porque o cliente esquece o token ao sair e a conta seguinte só registra o aparelho quando chega a uma casa; continua valendo para o token que chega ao servidor de quem já saiu da casa e segue logado (retomada no lançamento, resposta atrasada do sistema) e para versões antigas do app.
3. **A1 no servidor** (decisão do planejador): `LogoutRequest` ganha `apnsToken` opcional; o logout revoga primeiro (como hoje, sempre 204) e, só se o refresh token apresentado estava válido, apaga a linha daquele `apns_token` **e** daquele usuário, sob a RLS com `app.current_user_id` do dono do refresh token. Só o aparelho que saiu; os outros aparelhos da pessoa seguem recebendo. `removeMember` e `leaveHousehold` apagam, na mesma transação, as linhas da pessoa naquela casa.
4. **A1 no cliente** (decisão do planejador): o logout manda o token guardado do aparelho; `SessionStore` limpa os lembretes de recado pendentes e todas as notificações entregues ao sair da conta, quando a sessão expira e quando o servidor confirma que não há casa (403 em `currentHousehold()`), o que cobre sair da casa e, no próximo carregamento, ter sido removido. **Não limpa** no caminho de falha de rede do `resolveHouseholdState` (que hoje cai em `.needsHousehold` mesmo para quem tem casa, M1). O que acontece com o token guardado do aparelho no logout é do item 7: a Task 5 só o lê e o manda; a Task 7 passa a apagá-lo junto com o desregistro.
5. **A16** (decisão do planejador): `PushRegistrationService.refreshRemoteRegistration()` lê o status de permissão e, com `.authorized`, `.provisional` ou `.ephemeral`, pede ao sistema um token novo (`registerForRemoteNotifications()`); o token chega pelo delegate e segue o registro de hoje. `RootView` chama a função ao entrar em `.inHousehold` e a cada volta do app para `.active` com casa. O acesso ao sistema passa por um protocolo injetável, para os testes contarem as chamadas. Com status indeterminado nada acontece: o primer continua sendo o único caminho até o pedido do sistema.
6. **A2.** "Sair da conta" aparece **nas duas telas**: na aba Casa e na tela de quem ainda não tem casa (`OnboardingView`, criar casa ou entrar com código), **decisão do Joel de 29/11/2026** (decisão 5). Nas duas, a mesma confirmação e os mesmos textos de `FMCopy`, num único modificador de diálogo compartilhado (`signOutConfirmation`), e a ação chama `sessionStore.signOut()` (decisão do planejador: o modificador único e os textos). Na aba Casa, linha neutra logo depois de "Sair da casa" (Task 8); no gate, botão de texto neutro abaixo do conteúdo, desabilitado enquanto a criação da casa ou a entrada com código estão em andamento (Task 9; decisão do planejador: o lugar e o bloqueio).
7. **Desregistrar o aparelho ao sair da conta: decisão do Joel de 29/11/2026** (decisão 4). Ao sair da conta, o app desregistra o aparelho no sistema de avisos (`unregisterForRemoteNotifications()`, atrás do mesmo protocolo injetável de registro da Task 6), com ou sem rede, e ainda pede ao servidor que apague a linha (Task 5). Fecha o logout sem rede e o registro em voo do antigo risco residual. O resto é decisão do planejador (Task 7):
   - **Comportamento documentado da Apple** (conferido em 29/11/2026 na documentação oficial): a página de `UIApplication.unregisterForRemoteNotifications()` diz para chamar o método quando o app não precisa mais receber push, e cita como primeiro exemplo "alguém sai de uma conta associada às notificações push"; "apps desregistrados por este método sempre podem se registrar de novo chamando `registerForRemoteNotifications()`". A página de `NSApplication` (macOS) ainda diz para usar o método "só em circunstâncias raras" e também garante que o app pode se registrar de novo. "Registering your app with APNs" diz: "nunca guarde device tokens em armazenamento local" e "você recebe um token atualizado cada vez que pede o token ao sistema". Nenhuma página diz se o token depois de um novo registro é igual ao de antes ou outro. O desregistro não mexe na permissão de notificação (que é do centro de notificações), e por isso não afeta os lembretes locais.
   - **(i) O token guardado deixa de valer e é apagado.** `PushRegistrationService.signOutDevice()` lê o token guardado (para o logout levar ao servidor), apaga-o de `PushDeviceTokenStore`, desregistra o aparelho e devolve o token lido. Motivo: a Apple não garante o mesmo token depois do novo registro e manda pedir o token ao sistema em vez de guardá-lo; reenviar o token velho no login (`reregisterKnownDeviceTokenIfAny`) ou no lançamento (`resumePendingRegistrationIfNeeded`) poderia registrar um token morto, e os dois agora não acham nada. A frase antiga "o token é do aparelho, a próxima conta o usa para tomá-lo" deixa de valer. **O registro volta sozinho com a próxima conta:** `SessionStore.signIn`, logo depois de `createSession` dar certo, chama `resumeAfterSignIn()`; quando o estado chega a `.inHousehold`, o `.onChange` da Task 6 chama `refreshRemoteRegistration()`, que, com a permissão concedida (o desregistro não a tira), pede o token ao sistema; ele chega pelo delegate e segue o registro de sempre, que transfere a linha pela Task 2 se o sistema devolver o mesmo token. Conta sem casa não registra o aparelho até criar ou entrar numa casa (não há o que receber). O primer continua aparecendo uma vez por instalação, não por conta.
   - **(ii) Sessão vencida ou revogada também desregistra.** O cenário de falha de A1 é o mesmo: o aparelho fica na tela de login e não consegue mais se autenticar para apagar a própria linha. `SessionStore.handleSessionExpired()` chama `signOutDevice()` (o token devolvido é descartado: não há sessão para o logout). **Gatilho:** o desregistro segue o mesmo gatilho de `handleSessionExpired` de hoje, sem mudança: `APIClient.doRefresh` (`client/FridgeMagnet/Core/Networking/APIClient.swift:519-538`) apaga o Keychain e chama `onSessionExpired` para **qualquer** resposta diferente de 200 em `/auth/refresh`, inclusive erro passageiro do servidor (5xx durante um deploy, 429); só a falha de transporte (sem rede) não dispara. Hoje esse caso já desloga a pessoa; com a Task 7 ele também desregistra o aparelho e apaga o token guardado. Corrigir o gatilho (separar "sessão acabou" de "servidor indisponível") fica fora deste plano; o aparelho volta a se registrar no próximo login, pelo caminho do item (i). Sair da casa ou ser removido (403 confirmado em `currentHousehold()`) **não** desregistra: a pessoa continua logada, o servidor já apagou as linhas (Task 3) e ela pode entrar em outra casa em seguida.
   - **(iii) Corrida entre registro em voo e logout.** `signOutDevice()` roda **antes** da chamada de rede do logout, de forma síncrona, e liga um estado "conta fora do aparelho" que só `resumeAfterSignIn()` desliga (de propósito não é a renovação de sessão: uma renovação concorrente com o logout não reabre o registro). Com ele ligado: o token que o sistema entregar por um pedido anterior é descartado (nem guardado, nem enviado); `refreshRemoteRegistration()` confere o estado antes e depois de ler a permissão; a resposta "permitir" do primer não pede token; e uma rodada de tentativas com backoff que começou antes para na próxima volta (um contador de geração muda a cada saída). O `POST /devices` que já estava na rede quando a pessoa tocou "Sair da conta" não tem como ser chamado de volta: se ele chegar ao servidor depois do logout e recriar a linha, ela aponta para um token desregistrado (risco residual abaixo).

### Alternativas descartadas

- **Só `SECURITY DEFINER`, como `resolve_invite`:** não funciona. `household_invites` não tem `FORCE` (`CreateHouseholdInvites.swift:32-40`), por isso a função do dono enxerga tudo; `device_tokens` tem `FORCE` (`CreateDeviceTokens.swift:32`) e o dono continua preso à policy.
- **Terceira cláusula na policy existente (`OR apns_token = ajuste`) para o papel de runtime:** o papel `fridgemagnet_app` poderia ligar o ajuste em qualquer consulta e ler `user_id`/`household_id` de outra casa.
- **Tirar o `FORCE` de `device_tokens` ou criar papel com `BYPASSRLS`:** o primeiro tira a defesa da tabela inteira; o segundo exige `CREATEROLE`, que o dono não tem (`scripts/dev-db.sh:54`), e muda a infraestrutura de produção.
- **`DELETE /api/v1/devices/{token}` chamado pelo cliente antes do logout:** não cobre o logout sem rede nem a sessão vencida; a transferência no registro continua necessária de qualquer jeito.
- **FK composta `(household_id, user_id)` → `household_members` com `ON DELETE CASCADE`:** muda o schema e a ordem de escrita do registro; o `DELETE` explícito na mesma transação faz o mesmo com teste direto.
- **Registrar no sistema qualquer que seja a permissão** (sugestão do revisor no relatório bruto): o pedido deste grupo é "com permissão concedida"; registrar sem permissão também não mostra nada e aumenta POSTs inúteis.
- **Logout pendente no Keychain, reenviado na próxima abertura com rede** (antiga opção (a) da pergunta aberta 1): descartado pela decisão do Joel de 29/11/2026 (decisão 4), que escolheu desregistrar o aparelho. Além disso, só fechava o caso quando o app voltava a ser aberto.
- **Manter o token guardado depois do desregistro** (o que o plano fazia antes da decisão 4): descartado pelo planejador. A Apple não garante o mesmo token depois de um novo registro e pede que o token não fique guardado; o pedido ao sistema depois do login já entrega o token certo.
- **Desligar o estado "conta fora do aparelho" na renovação de sessão** (o gancho de `setSessionEstablishedHandler`, que dispara no login e na renovação): descartado pelo planejador. Uma renovação disparada por outra chamada durante o logout religaria o registro antes da hora; o desligamento fica só em `SessionStore.signIn`.
- **Desregistrar também quando o servidor confirma que não há casa:** descartado pelo planejador. A pessoa continua logada, o servidor já apagou as linhas dela naquela casa, e desregistrar obrigaria um novo pedido ao sistema logo depois, ao entrar em outra casa.

### Risco residual aceito (para o Joel decidir se quer tratar depois)

- **A linha antiga fica no servidor depois do logout sem rede.** Com a decisão 4, quem toca "Sair da conta" em modo avião sai de verdade no aparelho (Keychain apagado, notificações locais limpas, aparelho desregistrado no sistema, token esquecido), mas o `POST /auth/logout` não chega e a linha do aparelho continua no servidor com a conta que saiu. Os envios para ela vão para um token desregistrado; a Apple não documenta se o desregistro vale sem rede nem quanto tempo o serviço de push leva para recusar o token antigo, e isso é confirmado no aparelho (verificação humana 2b, no iPhone e no Mac). A linha só some quando o envio falhar e ela for limpa (achado M22, fora deste plano) ou quando outra conta tomar o aparelho.
- **Registro que já estava na rede quando a pessoa saiu.** O logout não revoga o access token. Um `POST /devices` que saiu do aparelho antes de "Sair da conta" pode chegar ao servidor depois do logout e recriar a linha com a conta que saiu. Ela aponta para o token que acabou de ser desregistrado, e o mesmo vale do item acima. Tudo o que ainda estava no aparelho (resposta do sistema atrasada, tentativa no backoff, pedido de token esperando a leitura da permissão) é barrado pela Task 7.
- **O sistema pode devolver o mesmo token no novo registro e o envio da conta nova falhar.** Se a próxima conta chega a uma casa, o aparelho é registrado de novo e o sistema devolve o mesmo token, mas o `POST /devices` falha nas três tentativas, a linha antiga (da conta que saiu sem rede) volta a valer para aquele aparelho até a próxima tentativa (lançamento, login, renovação ou volta ao primeiro plano com casa) transferi-la. Janela curta, a mesma de qualquer falha de registro de hoje.
- **Sessão vencida ou revogada com o app fechado.** O aparelho só percebe que a sessão acabou quando o app tenta falar com o servidor; até lá, continua registrado e recebe os avisos da mesma pessoa, dona da sessão que acabou. Quando o app percebe, desregistra (item 7 (ii)).
- **Erro passageiro do servidor na renovação também desloga e desregistra.** O gatilho do item 7 (ii) é o de hoje: qualquer resposta diferente de 200 em `/auth/refresh` (`APIClient.swift:526-532`), inclusive 5xx ou 429. Um 502 durante um deploy já tira a pessoa da conta hoje; com a Task 7 também desregistra o aparelho e esquece o token guardado. Pela Task 5, o mesmo caminho (`handleSessionExpired`) também apaga os lembretes de recado pendentes deste aparelho, inclusive os que a pessoa adiou, e limpa as notificações já entregues da Central de Notificações. Quando a pessoa entra de novo e o mural carrega, os lembretes com disparo ainda no futuro voltam a ser agendados; o adiado não volta (o disparo original já passou e a reconciliação pula disparo no passado), e as notificações entregues não voltam. A pessoa entra de novo e o aparelho volta a se registrar ao chegar à casa. Separar "sessão acabou" de "servidor indisponível" fica fora deste plano.
- **A Apple não documenta em quanto tempo o novo registro acontece depois do desregistro.** As páginas de `UIApplication` e `NSApplication` só garantem que o app "pode se registrar de novo"; não dizem se o token chega pelo delegate no mesmo processo, logo depois, nem se é preciso relançar o app. O plano pede o token ao chegar à casa e a cada volta ao primeiro plano (Task 6); se o sistema só entregar depois de um relançamento, o aviso da próxima conta atrasa até lá. A verificação humana 1 (e a 7, no Mac) separa esse caso de defeito do plano.
- Quem conhece o `apns_token` de um aparelho alheio e tem uma sessão válida pode tomá-lo ou liberá-lo. O token só existe no aparelho e no servidor; é o mesmo modelo de "posse do token = o aparelho é seu" de hoje.

### Perguntas abertas para o Joel

Nenhuma pergunta deste plano continua aberta: as duas que havia (logout sem rede e registro em voo; onde fica "Sair da conta") foram respondidas pelas decisões 4 e 5 do Joel de 29/11/2026 e viraram as Tasks 7 e 9.

As três perguntas que seguem sem resposta no arquivo de decisões não dependem deste plano, e ele não adota opção sobre nenhuma delas:

- Quem sai da casa por conta própria pode voltar com o mesmo código enquanto ele valer? (convites; outro plano)
- Ao editar as marcações de um recado antigo, a marcação de quem já saiu da casa some ou é preservada? (mural; outro plano)
- Aparelho em que o app não é aberto pode ainda tocar o lembrete de um recado apagado? Este plano só apaga os lembretes locais quando a conta sai, a sessão acaba ou o servidor confirma que não há casa; o lembrete de um recado apagado continua dependendo do app ser aberto, como hoje.

---

## Global Constraints

- **O cliente nunca é confiável.** Toda autorização e toda regra ficam no backend, com RLS por `household_id`; usuário e casa vêm do JWT verificado e de `household_members`, nunca do corpo. Nenhum segredo, nome de tabela, nome de função de banco, policy ou detalhe de como a proteção funciona entra no código ou nos comentários do cliente.
- **Validação no servidor em toda escrita.** `apnsToken` vazio ou só espaços é recusado no registro (400, como hoje) e ignorado no logout.
- **Nenhum dado sensível em log:** nem token de push, nem refresh token, nem texto de recado. As mensagens de `RAISE` da função não levam o token.
- **Migração nova nunca edita migração já aplicada.** `CreateDeviceTokens` e as demais ficam intocadas; a mudança entra em `AddDeviceTokenClaim`, registrada por último em `configure.swift`, rodando no banco `.owner`.
- **Commits** em português no formato do histórico: título `tipo(escopo): resumo`; linha em branco; `Em linguagem simples: <frase sem jargão, sem nome de arquivo, de função ou sigla sem explicação>`; linha em branco; detalhes técnicos; por último as linhas de autoria que o harness da sessão executora indicar. Os heredocs das Tasks 1 a 9 terminam com o marcador `<linha Co-Authored-By indicada pelo harness da sessão executora>`: **troque o marcador pela linha real antes de rodar o `git commit`**; nunca commite o marcador. Só os arquivos da tarefa. Push só com pedido do Joel.
- **Execução** num worktree criado com `superpowers:using-git-worktrees` a partir da `main`, nunca na `main`. No worktree, antes do primeiro `xcodegen`: `[ -f client/Local.xcconfig ] || cp "$(git worktree list --porcelain | sed -n '1s/^worktree //p')/client/Local.xcconfig" client/Local.xcconfig` (cópia sem abrir; o arquivo é ignorado pelo git). Não ler `.env*`, `*.p8`, `*.pem`, `*.key` nem `client/Local.xcconfig`.
- **Testes do backend:** `cd backend && swift test` com Postgres local em `127.0.0.1:5432` e `FRIDGEMAGNET_APP_PASSWORD` e `FRIDGEMAGNET_OWNER_PASSWORD` no ambiente. Filtro de uma tarefa: `cd backend && swift test --filter '<Classe>/<prefixo do teste>'`. Fim de toda tarefa de backend: a suíte inteira, `Executed N tests, with 0 failures`.
- **Testes do cliente:** `xcodegen generate --spec client/project.yml` e depois `xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO`. Filtro: acrescentar `-only-testing:FridgeMagnetTests/<Classe>`. Fim de toda tarefa de cliente: a suíte inteira com `** TEST SUCCEEDED **`, e nenhum aviso novo nos arquivos tocados (Swift 6, R4): `xcodebuild ... test CODE_SIGNING_ALLOWED=NO 2>&1 | tee "${TMPDIR:-/tmp}/fm-cliente.log" | tail -3; grep -E '(SessionStore|APIClient|PushRegistrationService|RecadoReminderScheduler|RootView|HouseholdView|OnboardingView|SignOutConfirmation|FMCopy|FMTheme|FridgeMagnetApp)\.swift:[0-9]+:[0-9]+: warning' "${TMPDIR:-/tmp}/fm-cliente.log"; echo "fim-avisos: $?"` deve terminar em `fim-avisos: 1`.
- **Verificação que depende de aparelho físico, conta Apple, segunda conta da família ou build assinado é do Joel** (R7): entra na seção "Verificação humana" com passo a passo e nunca é marcada como feita por quem executa.
- **Texto visível** só em `FMCopy` (R5), em português do Brasil. O `FMCopy` pode estar em `client/FridgeMagnet/DesignSystem/FMTheme.swift` (hoje) ou em `client/FridgeMagnet/DesignSystem/FMCopy.swift` (depois da Task 1 do plano `docs/superpowers/plans/2026-11-29-material-design-system-aplicacao.md`): edite onde ele estiver.
- **Convivência com a migração para o Material.** `RootView.swift`, `HouseholdView.swift`, `OnboardingView.swift` e `FMCopy` estão no mapa do plano de aplicação do Material (Tasks 1, 2, 5, 6 e 7 dele). Leia esses arquivos como estiverem no worktree antes de editar e descreva a mudança pelo símbolo (tipo, propriedade, ação), nunca por número de linha; nas Tasks 6, 7, 8 e 9 deste plano o ponto exato de inserção é fixado na execução, e as telas usam os componentes `MD*` e o papel de cor do Material se a tela já tiver migrado.
- **Fora do escopo deste plano** (outros grupos): revogar a família no logout (M3), registro fora do caminho do login e sem repetir 4xx (M4), membro removido voltar ao gate na hora (M12), entitlement de push no macOS (M15), pedido de permissão fora do primer (M16), formato e limite de tokens (M19), token morto e ambiente corrigido (M22), `join` em segunda casa (A5), texto do recado na tela bloqueada (A15).

## Review Focus

1. **Logout sem rede.** Quem toca "Sair da conta" sem rede sai mesmo (Keychain apagado, notificações locais limpas) e o aparelho é desregistrado no sistema e esquece o token antes da chamada de rede (decisão do Joel de 29/11/2026). Testes: Task 5 `testSignOutOfflineStillEndsSessionAndClearsLocalNotifications`; Task 7 `testOfflineSignOutStillTurnsDevicePushOff`, `testSignOutTurnsDevicePushOffBeforeTellingServer` e `testSignOutDeviceUnregistersForgetsTokenAndReturnsIt`; Task 2 `testDeviceReusedByAccountOfAnotherHouseholdStopsReceivingOldHouseholdMentions` (a próxima conta toma o aparelho se o sistema devolver o mesmo token). O efeito do desregistro no serviço de push sem rede só se prova no aparelho (verificação humana 2b). **Rede fraca (revisão final do plano):** o aparelho também sai na hora quando o servidor demora a responder: a sessão salva é apagada antes de qualquer espera e a tela volta ao login antes do logout ir para a rede, e os trechos das Tasks 5 e 7 abaixo que esperam o logout antes de encerrar a sessão local ficaram superados pelo código. Teste: `testSignOutEndsLocalSessionBeforeServerAnswers` (inclui o segundo toque e o login feito durante o logout pendente).
2. **Registro em voo x logout.** Resposta do sistema que chega depois da saída, tentativa no meio do backoff e pedido de token esperando a leitura da permissão não registram o aparelho na conta que saiu. Testes: Task 7 `testTokenArrivingAfterSignOutIsNeitherSavedNorSent`, `testSignOutDuringBackoffStopsRemainingAttempts`, `testSignOutWhileReadingPermissionDoesNotAskSystemForToken` e `testPermissionGrantedAfterSignOutDoesNotAskSystemForToken`. O `POST` que já estava na rede fica no risco residual.
3. **A próxima conta volta a receber.** Depois do desregistro, o login religa o registro e a chegada à casa pede ao sistema um token novo, sem reenviar o token velho. Testes: Task 7 `testNextSignInAsksSystemForFreshTokenAndNeverResendsTheOldOne` (o login não reenvia porque `signOutDevice()` já apagou o token guardado; depois de `resumeAfterSignIn()`, a retomada do lançamento e a renovação de sessão não acham o token velho, o que prova o esquecimento) e `testSignInResumesDevicePush`; o encadeamento até `refreshRemoteRegistration()` é o `.onChange` da Task 6 (verificação humana 1).
4. **Sessão vencida desregistra; sair da casa não.** Testes: Task 7 `testSessionExpiryTurnsDevicePushOff` e `testServerConfirmingNoHouseholdKeepsDevicePushOn`. O gatilho é o de `handleSessionExpired` de hoje, sem mudança: qualquer resposta diferente de 200 em `/auth/refresh`, inclusive erro passageiro do servidor (Desenho item 7 (ii) e risco residual); conferir que a Task 7 não mexe em `APIClient.doRefresh`.
5. **Registro x remoção ou saída da casa ao mesmo tempo.** `claim_device_token` trava a casa e depois a filiação com `FOR SHARE`, na mesma ordem de `removeMember`/`leaveHousehold` (casa com `FOR UPDATE`, depois membro): conferir que a ordem é essa e que nenhuma das duas rotas apaga a filiação antes de travar a casa (impasse `40P01` se a ordem inverter). Sem teste concorrente; o comentário na função explica.
6. **Abrir o app sem rede não apaga os lembretes de quem ainda está na casa** (o caminho de falha de `resolveHouseholdState` cai em `.needsHousehold` hoje, M1). Teste: Task 5 `testNetworkFailureWhileConfirmingHouseholdKeepsLocalNotifications`.
7. **O logout nunca desliga o aparelho de outra pessoa**, nem com refresh token já revogado. Testes: Task 4 `testLogoutNeverTurnsOffAnotherUsersDevice` e `testLogoutWithAlreadyRevokedSessionKeepsDevice`.
8. **A policy nova não abre nada para o papel de runtime, a função não fica executável por qualquer papel e o ajuste não sobra na transação.** Testes: Task 1 `testClaimPolicyGivesRuntimeRoleNothing` e `testClaimFunctionIsClosedToPublicAndLeavesNoSetting`; mais `testClaimFunctionRefusesHouseholdTheRequesterIsNotIn`.
9. **Permissão ainda não decidida:** abrir o app não pede permissão nem registra (não piora o M16). Teste: Task 6 `testUndecidedPermissionNeitherRegistersNorPrompts`.
10. **Sair da conta pelo gate sem casa** funciona sem casa e não corre com a criação ou a entrada em andamento. Testes: Task 9 `testSignOutFromNoHouseholdGateEndsSession` e `testSignOutIsUnavailableWhileCreatingOrJoining` (este prova só a função pura `isSignOutDisabled`). Que o botão do gate usa de fato a função, com os dois `isSubmitting`, é provado pelo grep do Task 9 Step 4: `grep -c 'isSignOutDisabled(isCreating: viewModel.isSubmitting, isJoining: joinViewModel.isSubmitting)' client/FridgeMagnet/Features/Onboarding/OnboardingView.swift` igual a `1` (e `0` no Step 2).

Também para o revisor conferir no código: a resolução de casa em `DeviceController.register` usa a mesma consulta `.first()` do `HouseholdContextMiddleware` (se o A5 mudar a regra, as duas mudam juntas); remover um membro não apaga o token de outro (Task 3 `testRemovingMemberKeepsOtherMembersDevices`); dois toques em "Sair da conta" não quebram nada (o segundo logout acha o token revogado e não apaga nada; o segundo desregistro não tem efeito); **o `init` de `RootView` passa o `PushRegistrationService` do app como `devicePush` do `SessionStore`** (Task 7, sem teste unitário: com `devicePush` nulo a sessão não desregistra nada, e a verificação humana 2b falha); a aba Casa e o gate usam o mesmo `signOutConfirmation` (Tasks 8 e 9).

---

## Mapa de arquivos

```text
backend/Sources/App/Migrations/AddDeviceTokenClaim.swift        Task 1 (cria)
backend/Sources/App/configure.swift                            Task 1 (uma linha)
backend/Sources/App/Controllers/DeviceController.swift         Task 2
backend/Sources/App/Controllers/HouseholdController.swift      Task 3
Shared/Sources/FridgeMagnetShared/AuthDTO.swift                Task 4 (LogoutRequest)
backend/Sources/App/Identity/SessionService.swift              Task 4 (revoke)
backend/Sources/App/Controllers/AuthController.swift           Task 4 (logout)
backend/Tests/AppTests/DeviceTokenTests.swift                  Tasks 1, 2, 3, 4
client/FridgeMagnet/Core/Networking/APIClient.swift            Task 5 (logout)
client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift  Task 5
client/FridgeMagnet/Core/Auth/SessionStore.swift               Tasks 5 e 7
client/FridgeMagnetTests/SessionStoreTests.swift               Task 5 (cria), Tasks 7 e 9
client/FridgeMagnetTests/RecadoReminderSchedulerTests.swift    Task 5
client/FridgeMagnetTests/ComposeRecadoViewModelTests.swift     Task 5 (fake ganha um método)
client/FridgeMagnetTests/MuralFeedViewModelTests.swift         Task 5 (fake ganha um método)
client/FridgeMagnetTests/HouseholdViewModelTests.swift         Task 5 (SessionStore com limpador falso)
client/FridgeMagnet/Core/Push/PushRegistrationService.swift    Tasks 6 e 7
client/FridgeMagnet/Features/RootView.swift                    Tasks 6 e 7
client/FridgeMagnetTests/PushRegistrationServiceTests.swift    Tasks 5 (SessionStore com limpador falso), 6 e 7
FMCopy (FMTheme.swift ou FMCopy.swift)                         Task 8
client/FridgeMagnet/Features/Session/SignOutConfirmation.swift Task 8 (cria)
client/FridgeMagnet/Features/Household/HouseholdView.swift     Task 8
client/FridgeMagnetTests/FMCopySessionTests.swift              Task 8 (cria)
client/FridgeMagnet/Features/Onboarding/OnboardingView.swift   Task 9
client/FridgeMagnetTests/OnboardingSignOutTests.swift          Task 9 (cria)
```

## Ordem

| Task | Achado | Depende de |
|---|---|---|
| 1 Função e policy de transferência do aparelho | C1 | — |
| 2 Registro do aparelho usa a transferência | C1 | 1 |
| 3 Remover e sair da casa apagam os aparelhos | A1 | 2 |
| 4 Logout desliga o aparelho que saiu | A1 | 2 |
| 5 Cliente: logout com o aparelho e limpeza local | A1 | 4 |
| 6 Cliente: pedir token a cada abertura | A16 | 5 |
| 7 Cliente: desregistrar o aparelho ao sair da conta ou perder a sessão | A1 (decisão 4) | 5, 6 |
| 8 Cliente: "Sair da conta" na aba Casa | A2 | 1–7 |
| 9 Cliente: "Sair da conta" na tela sem casa | A2 (decisão 5) | 8 |

Sequencial: as Tasks 1–4 mexem em `DeviceTokenTests.swift`; a 7 estende o protocolo de registro da 6 e os testes da 5; as Tasks 8 e 9 só podem existir depois das outras (A2 sem C1 e A1 abre o C1, e o botão sem o desregistro deixa o logout sem rede aberto), e a 9 usa o diálogo compartilhado e os textos que a 8 cria.

---

### Task 1: Função e policy de transferência do aparelho (C1)

**Files:**
- Create: `backend/Sources/App/Migrations/AddDeviceTokenClaim.swift`
- Modify: `backend/Sources/App/configure.swift:113` (nova linha logo depois de `AddRecadoEventReminder`)
- Test: `backend/Tests/AppTests/DeviceTokenTests.swift` (nova seção no fim da classe, antes do `}` que fecha `DeviceTokenTests`)

**Interfaces:**
- Consumes: `TestSupport.withAppRoleConnection(app:householdID:userID:_:)`, os helpers privados de `DeviceTokenTests` (`makeUserAndToken`, `postHousehold`, `postDevice`, `fetchDeviceTokenRow`, `countDeviceTokenRows`).
- Produces:
  - SQL `claim_device_token(p_token text, p_platform text, p_environment text) RETURNS text` → `'created' | 'updated' | 'released'`; lança `42501` sem `app.current_user_id` ou com casa de que a pessoa não é membro; `22023` com token vazio. Com casa no contexto, trava `households` e depois `household_members` com `FOR SHARE` (mesma ordem de `removeMember`/`leaveHousehold`).
  - Policy `device_token_claim` em `device_tokens` (só o papel dono, só a linha do ajuste `app.device_claim_token`).
  - `struct AddDeviceTokenClaim: AsyncMigration`.

- [ ] **Step 1: Escrever os testes que falham**

No topo de `DeviceTokenTests.swift`, junto dos outros `import`, acrescente `import PostgresNIO` (o tipo `PSQLError` do teste de recusa vem dele; o módulo já chega ao alvo de testes pelo `App`, do mesmo jeito que `TestSupport.swift:3` importa `CryptoExtras` sem declarar no `Package.swift`).

No fim de `DeviceTokenTests` (antes do `}` da classe):

```swift
    // MARK: C1 — transferência do aparelho entre contas (migração AddDeviceTokenClaim)

    private static func claimViaSQL(
        app: Application,
        householdID: UUID?,
        userID: UUID,
        token: String
    ) async throws -> String {
        try await TestSupport.withAppRoleConnection(app: app, householdID: householdID, userID: userID) { sql in
            let row = try await sql.raw(
                "SELECT claim_device_token(\(bind: token), 'ios', 'sandbox') AS outcome"
            ).first()
            return try XCTUnwrap(row).decode(column: "outcome", as: String.self)
        }
    }

    func testClaimFunctionMovesDeviceOfAnotherHouseholdToRequester() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let householdA = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa A")
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            let householdB = try await Self.postHousehold(app: app, bearer: bruno.token, name: "Casa B")
            let token = "device-token-claim-sql"
            let registered = try await Self.postDevice(
                app: app, bearer: ana.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )
            XCTAssertEqual(registered.status, .created)

            let outcome = try await Self.claimViaSQL(app: app, householdID: householdB.id, userID: bruno.id, token: token)
            XCTAssertEqual(outcome, "updated")

            let fetched = try await Self.fetchDeviceTokenRow(app: app, householdID: householdB.id, apnsToken: token)
            let row = try XCTUnwrap(fetched, "a linha passa para a casa B")
            XCTAssertEqual(row.userID, bruno.id)
            XCTAssertEqual(row.householdID, householdB.id)
            let underA = try await Self.countDeviceTokenRows(
                app: app, householdID: householdA.id, userID: ana.id, apnsToken: token
            )
            XCTAssertEqual(underA, 0, "a casa A e a Ana não enxergam mais o aparelho")

            let fresh = try await Self.claimViaSQL(
                app: app, householdID: householdB.id, userID: bruno.id, token: "device-token-claim-new"
            )
            XCTAssertEqual(fresh, "created")
        }
    }

    func testClaimFunctionWithoutHouseholdReleasesDevice() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let householdA = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa A")
            let carla = try await Self.makeUserAndToken(app: app, displayName: "Carla")
            let token = "device-token-release-sql"
            _ = try await Self.postDevice(
                app: app, bearer: ana.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )

            let outcome = try await Self.claimViaSQL(app: app, householdID: nil, userID: carla.id, token: token)
            XCTAssertEqual(outcome, "released")

            let underA = try await Self.countDeviceTokenRows(
                app: app, householdID: householdA.id, userID: ana.id, apnsToken: token
            )
            XCTAssertEqual(underA, 0, "conta sem casa no aparelho apaga a linha da conta anterior")
        }
    }

    func testClaimFunctionRefusesHouseholdTheRequesterIsNotIn() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let householdA = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa A")
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            _ = try await Self.postHousehold(app: app, bearer: bruno.token, name: "Casa B")
            let token = "device-token-wrong-household"
            _ = try await Self.postDevice(
                app: app, bearer: ana.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )

            do {
                _ = try await Self.claimViaSQL(app: app, householdID: householdA.id, userID: bruno.id, token: token)
                XCTFail("contexto com casa de que o Bruno não é membro precisa ser recusado")
            } catch let error as PSQLError {
                // Só a recusa por filiação conta: antes da migração o erro é 42883 (função
                // inexistente) e este teste precisa falhar.
                XCTAssertEqual(error.serverInfo?[.sqlState], "42501", "a recusa é por filiação, não outro erro")
            } catch {
                XCTFail("erro inesperado, não veio do Postgres: \(String(reflecting: error))")
            }

            let underA = try await Self.countDeviceTokenRows(
                app: app, householdID: householdA.id, userID: ana.id, apnsToken: token
            )
            XCTAssertEqual(underA, 1, "a recusa não mexe na linha da Ana")
        }
    }

    func testClaimPolicyGivesRuntimeRoleNothing() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            _ = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa A")
            let token = "device-token-policy-probe"
            _ = try await Self.postDevice(
                app: app, bearer: ana.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )

            let visible = try await TestSupport.withAppRoleConnection(app: app) { sql in
                try await sql.raw("SELECT set_config('app.device_claim_token', \(bind: token), true)").run()
                return try await sql.raw(
                    "SELECT * FROM device_tokens WHERE apns_token = \(bind: token)"
                ).all().count
            }
            XCTAssertEqual(visible, 0, "ligar o ajuste direto no papel de runtime não abre a linha de ninguém")
        }
    }

    func testClaimFunctionIsClosedToPublicAndLeavesNoSetting() async throws {
        try await TestSupport.withApp { app in
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            let householdB = try await Self.postHousehold(app: app, bearer: bruno.token, name: "Casa B")

            let privileges = try await TestSupport.withAppRoleConnection(app: app) { sql in
                let row = try await sql.raw("""
                    SELECT
                        has_function_privilege('public', 'claim_device_token(text, text, text)', 'EXECUTE') AS public_can,
                        has_function_privilege('fridgemagnet_app', 'claim_device_token(text, text, text)', 'EXECUTE') AS app_can
                    """).first()
                let unwrapped = try XCTUnwrap(row)
                return (
                    try unwrapped.decode(column: "public_can", as: Bool.self),
                    try unwrapped.decode(column: "app_can", as: Bool.self)
                )
            }
            XCTAssertFalse(privileges.0, "a função não fica executável por qualquer papel")
            XCTAssertTrue(privileges.1)

            let leftover = try await TestSupport.withAppRoleConnection(
                app: app, householdID: householdB.id, userID: bruno.id
            ) { sql in
                try await sql.raw("SELECT claim_device_token('device-token-leftover', 'ios', 'sandbox')").run()
                let row = try await sql.raw(
                    "SELECT current_setting('app.device_claim_token', true) AS leftover"
                ).first()
                return try row?.decode(column: "leftover", as: String?.self) ?? nil
            }
            XCTAssertEqual(leftover ?? "", "", "o ajuste da transferência não sobra ligado na transação")
        }
    }
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd backend && swift test --filter 'DeviceTokenTests/testClaim'`
Expected: FAIL em quatro dos cinco testes. `testClaimFunctionMovesDeviceOfAnotherHouseholdToRequester`, `testClaimFunctionWithoutHouseholdReleasesDevice` e `testClaimFunctionIsClosedToPublicAndLeavesNoSetting` caem com `function claim_device_token(...) does not exist` (o texto do Postgres pode trazer `unknown, unknown, unknown` ou `text, text, text`); `testClaimFunctionRefusesHouseholdTheRequesterIsNotIn` falha em `("Optional("42883")") is not equal to ("Optional("42501")")`. `testClaimPolicyGivesRuntimeRoleNothing` **já passa** antes da migração: é teste de guarda (sem a policy nova a linha já é invisível ao papel de runtime) e precisa continuar passando depois dela, como `testRemovingMemberKeepsOtherMembersDevices` na Task 3. Se ele falhar aqui, o problema é do ambiente, não da tarefa.

- [ ] **Step 3: Implementar a migração**

`backend/Sources/App/Migrations/AddDeviceTokenClaim.swift`:

```swift
import Fluent
import FluentSQL

/// Migration da correção C1 do code review de 06/11/2026 — o aparelho que passa para outra
/// conta (de outra casa, ou ainda sem casa) deixa de ficar preso à conta anterior.
///
/// Nenhuma migration já aplicada é editada: `CreateDeviceTokens` continua igual, com a RLS
/// `ENABLE`+`FORCE` e a policy `household_isolation`.
///
/// Por que uma policy nova, e não só `SECURITY DEFINER` como `resolve_invite`: a tabela de
/// convites não tem `FORCE`, então o dono enxerga tudo; `device_tokens` tem `FORCE`, e o dono
/// (quem a função roda como) continua preso à policy — a linha de outra pessoa em outra casa
/// segue invisível. A policy `device_token_claim` vale só para o papel que roda esta
/// migration (`CURRENT_USER`, o dono) e só para a linha cujo `apns_token` é igual ao ajuste
/// local `app.device_claim_token`, que só `claim_device_token` liga e desliga dentro da
/// própria execução. O papel de runtime `fridgemagnet_app` não é alcançado por ela, mesmo que
/// ligue o ajuste (teste `testClaimPolicyGivesRuntimeRoleNothing`).
///
/// A função lê usuário e casa de `app.current_user_id`/`app.current_household_id`, que o
/// servidor grava a partir do JWT verificado e de `household_members` — nunca de parâmetro
/// vindo do cliente — e ainda confere, com a casa e a filiação travadas (`FOR SHARE`, na
/// mesma ordem de `removeMember`/`leaveHousehold`), que a pessoa é membro daquela casa: um
/// registro concorrente com a remoção nunca deixa o removido com aparelho na casa. Sem casa
/// no contexto, apaga a linha do token (a conta anterior perde o aparelho, a atual não tem
/// casa para recebê-lo). `search_path` termina em `pg_temp`, como o Postgres recomenda para
/// `SECURITY DEFINER`, para nenhuma tabela temporária sombrear `household_members`.
struct AddDeviceTokenClaim: AsyncMigration {
    func prepare(on database: Database) async throws {
        guard let sql = database as? SQLDatabase else {
            fatalError("AddDeviceTokenClaim exige um SQLDatabase (FluentSQL escape hatch)")
        }

        try await sql.raw("""
            CREATE POLICY device_token_claim ON device_tokens
            AS PERMISSIVE FOR ALL TO CURRENT_USER
            USING (apns_token = NULLIF(current_setting('app.device_claim_token', true), ''))
            WITH CHECK (
                apns_token = NULLIF(current_setting('app.device_claim_token', true), '')
                AND user_id = NULLIF(current_setting('app.current_user_id', true), '')::uuid
                AND household_id = NULLIF(current_setting('app.current_household_id', true), '')::uuid
            )
            """).run()

        try await sql.raw("""
            CREATE FUNCTION claim_device_token(p_token text, p_platform text, p_environment text)
            RETURNS text
            LANGUAGE plpgsql VOLATILE SECURITY DEFINER
            SET search_path = public, pg_temp
            AS $$
            DECLARE
                v_user uuid := NULLIF(current_setting('app.current_user_id', true), '')::uuid;
                v_household uuid := NULLIF(current_setting('app.current_household_id', true), '')::uuid;
                v_created boolean;
            BEGIN
                IF v_user IS NULL THEN
                    RAISE EXCEPTION 'claim_device_token sem usuário no contexto' USING ERRCODE = '42501';
                END IF;
                IF p_token IS NULL OR length(p_token) = 0 THEN
                    RAISE EXCEPTION 'claim_device_token com token vazio' USING ERRCODE = '22023';
                END IF;
                IF v_household IS NOT NULL THEN
                    -- Corrida com removeMember/leaveHousehold: as duas travas, nesta ordem (casa,
                    -- depois filiação), são as mesmas da remoção (casa com FOR UPDATE, depois
                    -- o DELETE do membro). Se o registro chega primeiro, a remoção espera e o
                    -- DELETE de device_tokens dela, com snapshot novo, apaga a linha gravada
                    -- aqui; se a remoção chega primeiro, este registro espera e a consulta de
                    -- filiação, com snapshot novo, não acha a linha e recusa. Travar só a
                    -- filiação dá impasse com a chave estrangeira de device_tokens.household_id.
                    PERFORM 1 FROM households WHERE id = v_household FOR SHARE;
                    PERFORM 1 FROM household_members
                    WHERE user_id = v_user AND household_id = v_household
                    FOR SHARE;
                    IF NOT FOUND THEN
                        RAISE EXCEPTION 'claim_device_token fora da casa do requisitante' USING ERRCODE = '42501';
                    END IF;
                END IF;

                PERFORM set_config('app.device_claim_token', p_token, true);

                IF v_household IS NULL THEN
                    DELETE FROM device_tokens WHERE apns_token = p_token;
                    PERFORM set_config('app.device_claim_token', '', true);
                    RETURN 'released';
                END IF;

                -- xmax = 0 só na linha recém-inserida; no ramo DO UPDATE ele carrega a
                -- transação que travou a linha. O resultado sai do próprio upsert, sem
                -- SELECT EXISTS separado (dois registros simultâneos não dão os dois 'created').
                INSERT INTO device_tokens
                    (id, user_id, household_id, apns_token, platform, environment, created_at, updated_at)
                VALUES
                    (gen_random_uuid(), v_user, v_household, p_token, p_platform, p_environment, now(), now())
                ON CONFLICT (apns_token) DO UPDATE SET
                    user_id = EXCLUDED.user_id,
                    household_id = EXCLUDED.household_id,
                    platform = EXCLUDED.platform,
                    environment = EXCLUDED.environment,
                    updated_at = now()
                RETURNING (xmax = 0) INTO v_created;

                PERFORM set_config('app.device_claim_token', '', true);
                RETURN CASE WHEN v_created THEN 'created' ELSE 'updated' END;
            END
            $$
            """).run()

        // Função nova nasce executável por PUBLIC no Postgres — só o papel de runtime chama.
        try await sql.raw("REVOKE ALL ON FUNCTION claim_device_token(text, text, text) FROM PUBLIC").run()
        try await sql.raw("GRANT EXECUTE ON FUNCTION claim_device_token(text, text, text) TO fridgemagnet_app").run()
    }

    func revert(on database: Database) async throws {
        guard let sql = database as? SQLDatabase else {
            fatalError("AddDeviceTokenClaim exige um SQLDatabase (FluentSQL escape hatch)")
        }
        try await sql.raw("DROP FUNCTION IF EXISTS claim_device_token(text, text, text)").run()
        try await sql.raw("DROP POLICY IF EXISTS device_token_claim ON device_tokens").run()
    }
}
```

Em `configure.swift`, logo depois de `app.migrations.add(AddRecadoEventReminder(), to: .owner)`:

```swift
    app.migrations.add(AddDeviceTokenClaim(), to: .owner)
```

- [ ] **Step 4: Rodar e ver passar**

Run: `cd backend && swift test --filter 'DeviceTokenTests/testClaim'`
Expected: `Executed 5 tests, with 0 failures`.
Run: `cd backend && swift test`
Expected: `Executed N tests, with 0 failures` (N = contagem anterior + 5; nenhuma regressão).

- [ ] **Step 5: Commit**

```bash
git add backend/Sources/App/Migrations/AddDeviceTokenClaim.swift backend/Sources/App/configure.swift backend/Tests/AppTests/DeviceTokenTests.swift
git commit -F- <<'EOF'
fix(push): banco ganha a transferência do aparelho entre contas

Em linguagem simples: o servidor passa a saber trocar o dono de um aparelho quando outra pessoa entra nele, sem abrir os dados de uma casa para a outra.

Migração nova AddDeviceTokenClaim: policy device_token_claim (só o papel dono, só a linha do
ajuste local app.device_claim_token) e função claim_device_token, SECURITY DEFINER, que lê
usuário e casa do contexto da transação, trava casa e filiação (FOR SHARE, mesma ordem da
remoção de membro), confere a filiação e faz o upsert pelo apns_token com RETURNING
(xmax = 0) (ou apaga a linha quando não há casa). search_path = public, pg_temp. EXECUTE
revogado de PUBLIC. Achado C1.

<linha Co-Authored-By indicada pelo harness da sessão executora>
EOF
```

---

### Task 2: Registro do aparelho usa a transferência (C1)

**Files:**
- Modify: `backend/Sources/App/Controllers/DeviceController.swift:13-76` (`boot(routes:)` e `register(req:)`; `registerDevRoutes`, `pushTest` e os helpers de resposta ficam iguais)
- Test: `backend/Tests/AppTests/DeviceTokenTests.swift`

**Interfaces:**
- Consumes: `claim_device_token` (Task 1); `HouseholdContextMiddleware.applyCurrentUserContext(userID:on:)` e `applyCurrentHouseholdContext(householdID:on:)`; `FakePushClient` e `PushService(client:)`.
- Produces: `POST /api/v1/devices` agora só atrás de `SessionAuthenticator` + `User.guardMiddleware()`. Respostas: 201 (aparelho novo), 200 (já existia, de quem for), 403 `APIErrorResponse(code: .forbidden, message: "Você ainda não pertence a uma casa.")` (sem casa; a linha antiga foi apagada), 400 `.validation` (token vazio). O 409 deixa de existir.

- [ ] **Step 1: Escrever os testes que falham**

Helper novo, junto dos helpers privados do topo:

```swift
    private static func postMentionRecado(
        app: Application,
        bearer: String,
        mentionedUserIDs: [UUID]
    ) async throws -> HTTPStatus {
        var capturedStatus: HTTPStatus = .internalServerError
        try await app.testable().test(
            .POST, "/api/v1/recados",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(
                    CreateRecadoRequest(text: "Reunião da escola amanhã", mentionedUserIDs: mentionedUserIDs),
                    as: .json
                )
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
            }
        )
        return capturedStatus
    }
```

Testes, na seção `// MARK: C1` da Task 1:

```swift
    func testDeviceReusedByAccountOfAnotherHouseholdStopsReceivingOldHouseholdMentions() async throws {
        try await TestSupport.withApp { app in
            let fakeClient = FakePushClient()
            app.pushService = PushService(client: fakeClient)

            let (householdA, membersA) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 2)
            let mentioner = membersA[0]
            let ana = membersA[1]
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            let householdB = try await Self.postHousehold(app: app, bearer: bruno.token, name: "Casa B")
            let token = "device-token-shared-ipad"

            let anaRegister = try await Self.postDevice(
                app: app, bearer: ana.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )
            XCTAssertEqual(anaRegister.status, .created)

            // Controle: antes da troca, a menção à Ana chega no aparelho.
            let firstMention = try await Self.postMentionRecado(app: app, bearer: mentioner.token, mentionedUserIDs: [ana.userID])
            XCTAssertEqual(firstMention, .created)
            let sentBeforeAll = await fakeClient.sentNotifications
            XCTAssertEqual(sentBeforeAll.filter { $0.token == token }.count, 1)

            let brunoRegister = try await Self.postDevice(
                app: app, bearer: bruno.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )
            XCTAssertEqual(brunoRegister.status, .ok, "o aparelho passa para o Bruno, sem 409")

            let fetched = try await Self.fetchDeviceTokenRow(app: app, householdID: householdB.id, apnsToken: token)
            let row = try XCTUnwrap(fetched)
            XCTAssertEqual(row.userID, bruno.id)
            XCTAssertEqual(row.householdID, householdB.id)
            let underA = try await Self.countDeviceTokenRows(app: app, householdID: householdA.id, apnsToken: token)
            XCTAssertEqual(underA, 0)

            let secondMention = try await Self.postMentionRecado(app: app, bearer: mentioner.token, mentionedUserIDs: [ana.userID])
            XCTAssertEqual(secondMention, .created)
            let sentAfterAll = await fakeClient.sentNotifications
            XCTAssertEqual(
                sentAfterAll.filter { $0.token == token }.count, 1,
                "a menção à Ana não chega mais no aparelho que agora é do Bruno"
            )
        }
    }

    func testAccountWithoutHouseholdRegisteringKnownDeviceReleasesIt() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let householdA = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa A")
            let carla = try await Self.makeUserAndToken(app: app, displayName: "Carla")
            let token = "device-token-no-household"
            _ = try await Self.postDevice(
                app: app, bearer: ana.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )

            let carlaRegister = try await Self.postDevice(
                app: app, bearer: carla.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )
            XCTAssertEqual(carlaRegister.status, .forbidden)
            XCTAssertEqual(carlaRegister.error?.code, .forbidden)

            let underA = try await Self.countDeviceTokenRows(
                app: app, householdID: householdA.id, userID: ana.id, apnsToken: token
            )
            XCTAssertEqual(underA, 0, "a conta anterior perde o aparelho mesmo quando a atual não tem casa")
        }
    }
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd backend && swift test --filter 'DeviceTokenTests/(testDeviceReused|testAccountWithoutHousehold)'`
Expected: FAIL — o primeiro com `("409 Conflict") is not equal to ("200 OK")`; o segundo com `("1") is not equal to ("0")`.

- [ ] **Step 3: Implementar**

Em `DeviceController.swift`, `boot(routes:)` passa a registrar `register` fora do contexto de casa (a rota de push de teste continua com o próprio grupo em `registerDevRoutes`):

```swift
    func boot(routes: any RoutesBuilder) throws {
        let devices = routes.grouped("api", "v1", "devices")
        let authenticated = devices.grouped(SessionAuthenticator(), User.guardMiddleware())
        // Fora de `HouseholdContextMiddleware` de propósito: quem ainda não tem casa também
        // precisa tirar este aparelho da conta anterior (achado C1). O contexto é aplicado
        // dentro do próprio handler, com a mesma consulta do middleware.
        authenticated.post(use: register)
    }
```

e `register(req:)` inteiro:

```swift
    @Sendable
    func register(req: Request) async throws -> Response {
        let user = try req.auth.require(User.self)
        let userID = try user.requireID()

        let body = try req.content.decode(DeviceRegistrationRequest.self)
        let trimmedToken = body.apnsToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedToken.isEmpty else {
            return try Self.errorResponse(code: .validation, message: "apnsToken inválido.", status: .badRequest)
        }
        let platform = body.platform.rawValue
        let environment = body.environment.rawValue

        // Usuário e casa vêm do JWT verificado e de `household_members` — nunca do corpo
        // (`DeviceRegistrationRequest` nem carrega esses campos, IDENT-06). A resolução de casa
        // é a mesma de `HouseholdContextMiddleware.respond`: se uma muda, a outra muda junto.
        // `claim_device_token` (migração `AddDeviceTokenClaim`) faz o upsert pelo token, ou
        // apaga a linha quando não há casa. Nenhum log aqui leva o token.
        let outcome = try await req.db.transaction { transactionDB -> String in
            guard let sql = transactionDB as? SQLDatabase else {
                fatalError("DeviceController.register exige um SQLDatabase (FluentSQL escape hatch)")
            }
            try await HouseholdContextMiddleware.applyCurrentUserContext(userID: userID, on: transactionDB)
            if let membership = try await HouseholdMember.query(on: transactionDB)
                .filter(\.$user.$id == userID)
                .first()
            {
                try await HouseholdContextMiddleware.applyCurrentHouseholdContext(
                    householdID: membership.$household.id,
                    on: transactionDB
                )
            }
            guard let row = try await sql.raw("""
                SELECT claim_device_token(\(bind: trimmedToken), \(bind: platform), \(bind: environment)) AS outcome
                """).first()
            else {
                throw Abort(.internalServerError)
            }
            return try row.decode(column: "outcome", as: String.self)
        }

        switch outcome {
        case "created":
            return Response(status: .created)
        case "updated":
            return Response(status: .ok)
        default:
            // "released": sem casa, a linha da conta anterior foi apagada e não há onde
            // guardar o aparelho — mesmo 403 do `HouseholdContextMiddleware`.
            return try Self.errorResponse(
                code: .forbidden,
                message: "Você ainda não pertence a uma casa.",
                status: .forbidden
            )
        }
    }
```

Apague o comentário antigo das linhas 36-40 e o bloco `do/catch` do 409 (as linhas 41-75 de hoje são substituídas pelo código acima).

- [ ] **Step 4: Rodar e ver passar**

Run: `cd backend && swift test --filter DeviceTokenTests`
Expected: `Executed N tests, with 0 failures` (inclui os testes antigos de registro, reregistro e troca de casa, que continuam valendo).
Run: `cd backend && swift test`
Expected: `Executed N tests, with 0 failures`.

- [ ] **Step 5: Commit**

```bash
git add backend/Sources/App/Controllers/DeviceController.swift backend/Tests/AppTests/DeviceTokenTests.swift
git commit -F- <<'EOF'
fix(push): aparelho que muda de conta deixa de receber os avisos da anterior

Em linguagem simples: quando outra pessoa entra no mesmo aparelho, os avisos de quem estava antes param de chegar nele, mesmo que a pessoa nova ainda não tenha casa.

POST /api/v1/devices sai do HouseholdContextMiddleware, aplica o contexto na própria
transação e chama claim_device_token: 201 novo, 200 já existia, 403 sem casa (linha antiga
apagada). Fim do 409. Testes com menção real na casa antiga depois da troca. Achado C1.

<linha Co-Authored-By indicada pelo harness da sessão executora>
EOF
```

---

### Task 3: Remover e sair da casa apagam os aparelhos (A1)

**Files:**
- Modify: `backend/Sources/App/Controllers/HouseholdController.swift:472` (`removeMember`) e `:524` (`leaveHousehold`)
- Test: `backend/Tests/AppTests/DeviceTokenTests.swift`

**Interfaces:**
- Consumes: `TestSupport.makeHouseholdWithMembers(app:count:)`, `GET /api/v1/households/current/members` (`[MemberDTO]`, `id` = linha de membro, `userID` = usuário), as rotas `DELETE .../members/:memberID` e `DELETE .../membership`.
- Produces: nenhuma interface nova; as duas rotas apagam `device_tokens` da pessoa naquela casa na mesma transação.

- [ ] **Step 1: Escrever os testes que falham**

Helpers novos (mesmo molde de `MembershipTests`):

```swift
    private static func fetchMembers(app: Application, bearer: String) async throws -> [MemberDTO] {
        var captured: [MemberDTO]?
        try await app.testable().test(
            .GET, "/api/v1/households/current/members",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .ok)
                captured = try res.content.decode([MemberDTO].self)
            }
        )
        return try XCTUnwrap(captured)
    }

    private static func deleteRequest(app: Application, bearer: String, path: String) async throws -> HTTPStatus {
        var capturedStatus: HTTPStatus = .internalServerError
        try await app.testable().test(
            .DELETE, path,
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
            }
        )
        return capturedStatus
    }
```

Testes (seção nova `// MARK: A1 — saída e remoção desligam o aparelho`):

```swift
    func testRemovingMemberDeletesTheirDevicesInThatHousehold() async throws {
        try await TestSupport.withApp { app in
            let (household, members) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 2)
            let admin = members[0]
            let maria = members[1]
            let token = "device-token-removed-member"
            let registered = try await Self.postDevice(
                app: app, bearer: maria.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )
            XCTAssertEqual(registered.status, .created)

            let list = try await Self.fetchMembers(app: app, bearer: admin.token)
            let mariaMembership = try XCTUnwrap(list.first { $0.userID == maria.userID })
            let status = try await Self.deleteRequest(
                app: app, bearer: admin.token,
                path: "/api/v1/households/current/members/\(mariaMembership.id.uuidString)"
            )
            XCTAssertEqual(status, .noContent)

            let underHousehold = try await Self.countDeviceTokenRows(app: app, householdID: household.id, apnsToken: token)
            XCTAssertEqual(underHousehold, 0, "a casa não guarda o aparelho de quem foi removido")
            let underMaria = try await Self.countDeviceTokenRows(
                app: app, householdID: nil, userID: maria.userID, apnsToken: token
            )
            XCTAssertEqual(underMaria, 0, "a linha foi apagada, não só escondida")
        }
    }

    func testRemovingMemberKeepsOtherMembersDevices() async throws {
        try await TestSupport.withApp { app in
            let (household, members) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 2)
            let admin = members[0]
            let maria = members[1]
            let adminToken = "device-token-admin-stays"
            _ = try await Self.postDevice(
                app: app, bearer: admin.token,
                body: DeviceRegistrationRequest(apnsToken: adminToken, platform: .ios, environment: .sandbox)
            )

            let list = try await Self.fetchMembers(app: app, bearer: admin.token)
            let mariaMembership = try XCTUnwrap(list.first { $0.userID == maria.userID })
            _ = try await Self.deleteRequest(
                app: app, bearer: admin.token,
                path: "/api/v1/households/current/members/\(mariaMembership.id.uuidString)"
            )

            let adminRows = try await Self.countDeviceTokenRows(app: app, householdID: household.id, apnsToken: adminToken)
            XCTAssertEqual(adminRows, 1)
        }
    }

    func testLeavingHouseholdDeletesOwnDevicesInThatHousehold() async throws {
        try await TestSupport.withApp { app in
            let (household, members) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 2)
            let maria = members[1]
            let token = "device-token-left-household"
            _ = try await Self.postDevice(
                app: app, bearer: maria.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )

            let status = try await Self.deleteRequest(
                app: app, bearer: maria.token, path: "/api/v1/households/current/membership"
            )
            XCTAssertEqual(status, .noContent)

            let underHousehold = try await Self.countDeviceTokenRows(app: app, householdID: household.id, apnsToken: token)
            XCTAssertEqual(underHousehold, 0)
            let underMaria = try await Self.countDeviceTokenRows(
                app: app, householdID: nil, userID: maria.userID, apnsToken: token
            )
            XCTAssertEqual(underMaria, 0)
        }
    }
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd backend && swift test --filter 'DeviceTokenTests/(testRemovingMember|testLeavingHousehold)'`
Expected: FAIL em `testRemovingMemberDeletesTheirDevicesInThatHousehold` e `testLeavingHouseholdDeletesOwnDevicesInThatHousehold` com `("1") is not equal to ("0")`; `testRemovingMemberKeepsOtherMembersDevices` já passa (é a guarda contra apagar demais).

- [ ] **Step 3: Implementar**

Em `removeMember`, logo depois de `try await member.delete(on: req.scopedDB)`:

```swift
        // O aparelho de quem foi removido deixa de receber avisos desta casa (achado A1).
        // Mesma transação e mesma RLS da remoção. Fica depois de `lockHouseholdRow` e do
        // DELETE da filiação de propósito: um registro concorrente da mesma pessoa ou já
        // terminou (e este comando, com snapshot novo, apaga a linha dele) ou espera a trava
        // da casa e é recusado por `claim_device_token`.
        try await DeviceToken.query(on: req.scopedDB)
            .filter(\.$user.$id == member.$user.id)
            .filter(\.$household.$id == context.householdID)
            .delete()
```

Em `leaveHousehold`, logo depois de `try await membership.delete(on: req.scopedDB)`:

```swift
        // Quem sai da casa deixa de receber avisos dela em todos os seus aparelhos (achado A1).
        // Mesma ordem de `removeMember` (trava da casa, filiação, aparelhos): ver o comentário lá.
        try await DeviceToken.query(on: req.scopedDB)
            .filter(\.$user.$id == userID)
            .filter(\.$household.$id == context.householdID)
            .delete()
```

- [ ] **Step 4: Rodar e ver passar**

Run: `cd backend && swift test --filter 'DeviceTokenTests/(testRemovingMember|testLeavingHousehold)'`
Expected: `Executed 3 tests, with 0 failures`.
Run: `cd backend && swift test`
Expected: `Executed N tests, with 0 failures`.

- [ ] **Step 5: Commit**

```bash
git add backend/Sources/App/Controllers/HouseholdController.swift backend/Tests/AppTests/DeviceTokenTests.swift
git commit -F- <<'EOF'
fix(casa): quem sai ou é removido da casa para de receber os avisos dela

Em linguagem simples: ao sair de uma casa, ou ao ser tirado dela, a pessoa deixa de receber nos seus aparelhos os avisos daquela casa.

removeMember e leaveHousehold apagam device_tokens do usuário naquela casa na mesma
transação, sob a RLS da casa. Teste de guarda: o aparelho dos outros membros fica. Achado A1.

<linha Co-Authored-By indicada pelo harness da sessão executora>
EOF
```

---

### Task 4: Logout desliga o aparelho que saiu (A1)

**Files:**
- Modify: `Shared/Sources/FridgeMagnetShared/AuthDTO.swift:73-81` (`LogoutRequest`)
- Modify: `backend/Sources/App/Identity/SessionService.swift:111-123` (`revoke`)
- Modify: `backend/Sources/App/Controllers/AuthController.swift:108-116` (`logout`)
- Test: `backend/Tests/AppTests/DeviceTokenTests.swift`

**Interfaces:**
- Consumes: `TestSupport.makeAppleIdentityToken(subject:)`, `POST /api/v1/auth/session`.
- Produces:
  - `public struct LogoutRequest { public var refreshToken: String; public var apnsToken: String?; public init(refreshToken: String, apnsToken: String? = nil) }` (campo ausente no JSON = `nil`; clientes antigos continuam funcionando).
  - `@discardableResult func revoke(presentedToken: String, on database: any Database) async throws -> UUID?` — revoga como hoje e devolve o `user_id` só se o token estava vivo (não revogado e não vencido).
  - `POST /api/v1/auth/logout` continua sempre 204.

- [ ] **Step 1: Escrever os testes que falham**

Helpers novos:

```swift
    private static func loginWithApple(app: Application) async throws -> SessionResponse {
        let identityToken = try await TestSupport.makeAppleIdentityToken(subject: UUID().uuidString)
        var captured: SessionResponse?
        try await app.testable().test(
            .POST, "/api/v1/auth/session",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                try req.content.encode(SessionRequest(provider: .apple, identityToken: identityToken), as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .ok)
                captured = try res.content.decode(SessionResponse.self)
            }
        )
        return try XCTUnwrap(captured)
    }

    private static func postLogout(app: Application, refreshToken: String, apnsToken: String?) async throws -> HTTPStatus {
        var capturedStatus: HTTPStatus = .internalServerError
        try await app.testable().test(
            .POST, "/api/v1/auth/logout",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                try req.content.encode(LogoutRequest(refreshToken: refreshToken, apnsToken: apnsToken), as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
            }
        )
        return capturedStatus
    }
```

Testes (seção `// MARK: A1 — logout desliga o aparelho`):

```swift
    func testLogoutWithDeviceTokenTurnsOffThatDeviceOnly() async throws {
        try await TestSupport.withApp { app in
            let session = try await Self.loginWithApple(app: app)
            let household = try await Self.postHousehold(app: app, bearer: session.accessToken)
            let ipad = "device-token-logout-ipad"
            let iphone = "device-token-logout-iphone"
            for token in [ipad, iphone] {
                let registered = try await Self.postDevice(
                    app: app, bearer: session.accessToken,
                    body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
                )
                XCTAssertEqual(registered.status, .created)
            }

            let status = try await Self.postLogout(app: app, refreshToken: session.refreshToken, apnsToken: ipad)
            XCTAssertEqual(status, .noContent)

            let ipadRows = try await Self.countDeviceTokenRows(app: app, householdID: household.id, apnsToken: ipad)
            XCTAssertEqual(ipadRows, 0, "o aparelho que saiu da conta para de receber avisos")
            let iphoneRows = try await Self.countDeviceTokenRows(app: app, householdID: household.id, apnsToken: iphone)
            XCTAssertEqual(iphoneRows, 1, "os outros aparelhos da pessoa continuam recebendo")
        }
    }

    func testLogoutNeverTurnsOffAnotherUsersDevice() async throws {
        try await TestSupport.withApp { app in
            let session = try await Self.loginWithApple(app: app)
            _ = try await Self.postHousehold(app: app, bearer: session.accessToken, name: "Casa X")
            let other = try await Self.makeUserAndToken(app: app, displayName: "Outra pessoa")
            let otherHousehold = try await Self.postHousehold(app: app, bearer: other.token, name: "Casa Y")
            let otherToken = "device-token-someone-else"
            _ = try await Self.postDevice(
                app: app, bearer: other.token,
                body: DeviceRegistrationRequest(apnsToken: otherToken, platform: .ios, environment: .sandbox)
            )

            let status = try await Self.postLogout(app: app, refreshToken: session.refreshToken, apnsToken: otherToken)
            XCTAssertEqual(status, .noContent)

            let rows = try await Self.countDeviceTokenRows(app: app, householdID: otherHousehold.id, apnsToken: otherToken)
            XCTAssertEqual(rows, 1, "o logout de uma conta nunca desliga o aparelho de outra")
        }
    }

    func testLogoutWithAlreadyRevokedSessionKeepsDevice() async throws {
        try await TestSupport.withApp { app in
            let session = try await Self.loginWithApple(app: app)
            let household = try await Self.postHousehold(app: app, bearer: session.accessToken)
            let token = "device-token-revoked-session"
            _ = try await Self.postDevice(
                app: app, bearer: session.accessToken,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )

            let first = try await Self.postLogout(app: app, refreshToken: session.refreshToken, apnsToken: nil)
            XCTAssertEqual(first, .noContent)
            let second = try await Self.postLogout(app: app, refreshToken: session.refreshToken, apnsToken: token)
            XCTAssertEqual(second, .noContent)

            let rows = try await Self.countDeviceTokenRows(app: app, householdID: household.id, apnsToken: token)
            XCTAssertEqual(rows, 1, "refresh token já revogado não é credencial para desligar aparelho")
        }
    }
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd backend && swift test --filter 'DeviceTokenTests/testLogout'`
Expected: FAIL de compilação, `extra argument 'apnsToken' in call` em `LogoutRequest(refreshToken:apnsToken:)`.

- [ ] **Step 3: Implementar**

`AuthDTO.swift`, `LogoutRequest` inteiro:

```swift
/// Corpo de `POST /api/v1/auth/logout` (plano 01-04) — marca o refresh token como
/// revogado no servidor (D-11), não só no dispositivo. `apnsToken` é o token de push deste
/// aparelho, quando o app conhece um: o servidor desliga os avisos dele para a conta que
/// saiu. Opcional — ausente no JSON vira `nil`, e o logout só revoga.
public struct LogoutRequest: Codable, Sendable {
    public var refreshToken: String
    public var apnsToken: String?

    public init(refreshToken: String, apnsToken: String? = nil) {
        self.refreshToken = refreshToken
        self.apnsToken = apnsToken
    }
}
```

`SessionService.revoke` inteiro:

```swift
    /// Marca `revoked_at` da linha correspondente. Idempotente e silencioso para quem chama a
    /// rota — exista o token ou não, a resposta HTTP é a mesma. Devolve o `user_id` só quando
    /// o token apresentado estava vivo (não revogado e não vencido): é a única credencial que
    /// o logout aceita para desligar o aparelho de alguém (achado A1).
    @discardableResult
    func revoke(presentedToken: String, on database: any Database) async throws -> UUID? {
        let tokenHash = Self.hash(presentedToken)
        guard let sql = database as? SQLDatabase else {
            fatalError("SessionService.revoke exige um SQLDatabase (FluentSQL escape hatch)")
        }
        guard let row = try await sql.raw("""
            UPDATE refresh_tokens SET revoked_at = now()
            WHERE token_hash = \(bind: tokenHash) AND revoked_at IS NULL
            RETURNING user_id, (expires_at > now()) AS still_valid
            """).first()
        else {
            return nil
        }
        guard try row.decode(column: "still_valid", as: Bool.self) else {
            return nil
        }
        return try row.decode(column: "user_id", as: UUID.self)
    }
```

`AuthController.logout` inteiro:

```swift
    /// `POST /api/v1/auth/logout` — revoga o refresh token no servidor (D-11). Sempre 204,
    /// exista o token ou não (idempotente, sem oráculo de existência). Com `apnsToken` e um
    /// refresh token vivo, apaga a linha daquele aparelho daquele usuário (achado A1). A
    /// revogação acontece antes e fora da transação do aparelho: uma falha ao apagar o
    /// aparelho nunca desfaz o logout. Nenhum dos dois tokens vai para o log.
    @Sendable
    func logout(req: Request) async throws -> Response {
        let body = try req.content.decode(LogoutRequest.self)
        let sessionService = SessionService(app: req.application)
        let revokedUserID = try await sessionService.revoke(presentedToken: body.refreshToken, on: req.db)

        let deviceToken = body.apnsToken?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let userID = revokedUserID, !deviceToken.isEmpty {
            try await req.db.transaction { transactionDB in
                // Só a cláusula de usuário da policy de `device_tokens` vale aqui: a linha de
                // outra pessoa continua invisível, e o filtro por `user_id` repete a regra.
                try await HouseholdContextMiddleware.applyCurrentUserContext(userID: userID, on: transactionDB)
                try await DeviceToken.query(on: transactionDB)
                    .filter(\.$apnsToken == deviceToken)
                    .filter(\.$user.$id == userID)
                    .delete()
            }
        }
        return Response(status: .noContent)
    }
```

- [ ] **Step 4: Rodar e ver passar**

Run: `cd backend && swift test --filter 'DeviceTokenTests/testLogout'`
Expected: `Executed 3 tests, with 0 failures`.
Run: `cd backend && swift test --filter RefreshTokenTests`
Expected: `0 failures` (o logout antigo, sem `apnsToken`, segue igual).
Run: `cd backend && swift test`
Expected: `Executed N tests, with 0 failures`.

- [ ] **Step 5: Commit**

```bash
git add Shared/Sources/FridgeMagnetShared/AuthDTO.swift backend/Sources/App/Identity/SessionService.swift backend/Sources/App/Controllers/AuthController.swift backend/Tests/AppTests/DeviceTokenTests.swift
git commit -F- <<'EOF'
fix(sessao): sair da conta desliga os avisos daquele aparelho

Em linguagem simples: quando alguém sai da conta num aparelho, os avisos dessa pessoa param de chegar nele, e os outros aparelhos dela continuam funcionando.

LogoutRequest ganha apnsToken opcional. SessionService.revoke devolve o user_id quando o
refresh token estava vivo; o logout apaga a linha daquele token daquele usuário sob a RLS
de usuário, numa transação separada da revogação. Sempre 204. Achado A1.

<linha Co-Authored-By indicada pelo harness da sessão executora>
EOF
```

---

### Task 5: Cliente — logout com o aparelho e limpeza das notificações locais (A1)

**Files:**
- Modify: `client/FridgeMagnet/Core/Networking/APIClient.swift:460-468` (`logout`)
- Modify: `client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift:21-54` (protocolo e encaminhamento) e nova seção depois de `cancelReminder` (`:297-299`)
- Modify: `client/FridgeMagnet/Core/Auth/SessionStore.swift:16-29` (dependência), `:57-70` (`signOut`, `handleSessionExpired`), `:86-89` (ramo sem casa)
- Create: `client/FridgeMagnetTests/SessionStoreTests.swift`
- Modify: `client/FridgeMagnetTests/RecadoReminderSchedulerTests.swift` (fake + teste), `client/FridgeMagnetTests/ComposeRecadoViewModelTests.swift:1108-1137` e `client/FridgeMagnetTests/MuralFeedViewModelTests.swift:389-413` (os fakes ganham `clearDelivered()`). Antes de editar, rode `grep -rln "LocalNotificationScheduling" client/FridgeMagnetTests` e acrescente `clearDelivered()` em todo fake que aparecer (o plano do Material pode ter criado outro).
- Modify: `client/FridgeMagnetTests/HouseholdViewModelTests.swift` (as quatro chamadas `SessionStore(apiClient: client)`, hoje nas linhas 94, 111, 130 e 158) e `client/FridgeMagnetTests/PushRegistrationServiceTests.swift` (a chamada de `testRootViewStateRemainsInHouseholdAfterPrimerDecline`, hoje na linha 270): todas passam `notificationClearer: FakeAccountNotificationClearer()`. Sem isso, `testLeaveHouseholdSuccessClearsCachedHouseholdAndMovesSessionToNeedsHousehold` passa pelo 403 de `currentHousehold()` e chama o centro de notificações real dentro do app hospedeiro dos testes, apagando as notificações de verdade do app no Mac de quem roda a suíte; e o `init` padrão já cria `RecadoReminderScheduler()` com `UNUserNotificationCenter.current()`. Antes de editar, rode `grep -rn 'SessionStore(apiClient' client/FridgeMagnetTests` e troque **toda** chamada que aparecer (o plano do Material pode ter criado outra); no fim, o mesmo `grep` só pode listar linhas com `notificationClearer:`.

**Interfaces:**
- Consumes: `LogoutRequest(refreshToken:apnsToken:)` (Task 4); `PushDeviceTokenStore.read()`; `RecadoReminderScheduler.requestIdentifier(for:)`.
- Produces:
  - `func logout(apnsToken: String? = nil) async` em `APIClient`.
  - `LocalNotificationScheduling` ganha `func clearDelivered()`; o centro real encaminha para `removeAllDeliveredNotifications()`.
  - `@MainActor protocol AccountNotificationClearing: AnyObject { func clearAccountNotifications() async }`, em `RecadoReminderScheduler.swift`; `RecadoReminderScheduler` conforma.
  - `nonisolated static func isReminderIdentifier(_ identifier: String) -> Bool` em `RecadoReminderScheduler`.
  - `SessionStore.init(apiClient: APIClient = APIClient(), notificationClearer: (any AccountNotificationClearing)? = nil)` (nulo → `RecadoReminderScheduler()`).

- [ ] **Step 1: Escrever os testes que falham**

`client/FridgeMagnetTests/SessionStoreTests.swift`:

```swift
import XCTest
import FridgeMagnetShared
@testable import FridgeMagnet

/// Limpador falso — conta quantas vezes a sessão pediu para apagar as notificações locais.
/// Interno (não `private`): `HouseholdViewModelTests` e `PushRegistrationServiceTests` também
/// o injetam, para nenhum teste tocar no centro de notificações real.
@MainActor
final class FakeAccountNotificationClearer: AccountNotificationClearing {
    private(set) var clearCount = 0

    func clearAccountNotifications() async {
        clearCount += 1
    }
}

/// Transporte deste arquivo: logout (204 ou sem rede) e a casa atual (200, 403 ou sem rede).
private actor SessionStubTransport: APIClientTransport {
    enum HouseholdReply: Sendable {
        case household
        case noHousehold
        case networkFailure
    }

    private let householdReply: HouseholdReply
    private let logoutFails: Bool
    private(set) var recordedRequests: [URLRequest] = []

    init(householdReply: HouseholdReply = .household, logoutFails: Bool = false) {
        self.householdReply = householdReply
        self.logoutFails = logoutFails
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        recordedRequests.append(request)
        let url = request.url!
        let path = url.path
        if path.hasSuffix("auth/logout") {
            if logoutFails { throw URLError(.notConnectedToInternet) }
            return (Data(), Self.response(url, 204))
        }
        if path.hasSuffix("households/current") {
            switch householdReply {
            case .household:
                let dto = HouseholdDTO(id: UUID(), name: "Casa Teste", memberCount: 2, myRole: .adulto)
                return (try ServerWire.encoder.encode(dto), Self.response(url, 200))
            case .noHousehold:
                return (Data(), Self.response(url, 403))
            case .networkFailure:
                throw URLError(.notConnectedToInternet)
            }
        }
        fatalError("rota não esperada no teste: \(path)")
    }

    func logoutBodies() -> [LogoutRequest] {
        recordedRequests
            .filter { ($0.url?.path ?? "").hasSuffix("auth/logout") }
            .compactMap(\.httpBody)
            .compactMap { try? JSONDecoder().decode(LogoutRequest.self, from: $0) }
    }

    private static func response(_ url: URL, _ status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
    }
}

@MainActor
final class SessionStoreTests: XCTestCase {
    private let pushTokenKey = "com.fridgemagnet.push.lastKnownApnsTokenHex"

    // O app hospedeiro dos testes pode já ter guardado um token de push ou uma sessão naquele
    // Mac: cada teste começa sem os dois (`testSignOutWithoutKnownDeviceTokenSendsNone`
    // depende disso).
    override func setUp() {
        super.setUp()
        KeychainTokenStore.delete()
        UserDefaults.standard.removeObject(forKey: pushTokenKey)
    }

    override func tearDown() {
        KeychainTokenStore.delete()
        UserDefaults.standard.removeObject(forKey: pushTokenKey)
        super.tearDown()
    }

    private func makeStore(transport: SessionStubTransport) -> (SessionStore, FakeAccountNotificationClearer) {
        let clearer = FakeAccountNotificationClearer()
        let client = APIClient(transport: transport, baseURL: URL(string: "http://test.local")!)
        return (SessionStore(apiClient: client, notificationClearer: clearer), clearer)
    }

    func testSignOutTellsServerWhichDeviceToTurnOffAndClearsLocalNotifications() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-1"))
        PushDeviceTokenStore.save("aabbccdd")
        let transport = SessionStubTransport()
        let (store, clearer) = makeStore(transport: transport)

        await store.signOut()

        let bodies = await transport.logoutBodies()
        XCTAssertEqual(bodies.count, 1)
        XCTAssertEqual(bodies.first?.refreshToken, "refresh-1")
        XCTAssertEqual(bodies.first?.apnsToken, "aabbccdd")
        XCTAssertEqual(store.state, .signedOut)
        XCTAssertNil(KeychainTokenStore.read())
        XCTAssertEqual(clearer.clearCount, 1)
    }

    func testSignOutWithoutKnownDeviceTokenSendsNone() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-2"))
        let transport = SessionStubTransport()
        let (store, _) = makeStore(transport: transport)

        await store.signOut()

        let bodies = await transport.logoutBodies()
        XCTAssertEqual(bodies.count, 1)
        XCTAssertNil(bodies.first?.apnsToken)
    }

    func testSignOutOfflineStillEndsSessionAndClearsLocalNotifications() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-3"))
        PushDeviceTokenStore.save("aabbccdd")
        let transport = SessionStubTransport(logoutFails: true)
        let (store, clearer) = makeStore(transport: transport)

        await store.signOut()

        XCTAssertEqual(store.state, .signedOut)
        XCTAssertNil(KeychainTokenStore.read())
        XCTAssertEqual(clearer.clearCount, 1)
    }

    func testSessionExpiryClearsLocalNotifications() async {
        let (store, clearer) = makeStore(transport: SessionStubTransport())

        await store.handleSessionExpired()

        XCTAssertEqual(store.state, .signedOut)
        XCTAssertEqual(clearer.clearCount, 1)
    }

    func testServerConfirmingNoHouseholdClearsLocalNotifications() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-4"))
        let (store, clearer) = makeStore(transport: SessionStubTransport(householdReply: .noHousehold))

        await store.hydrate()

        XCTAssertEqual(store.state, .needsHousehold)
        XCTAssertEqual(clearer.clearCount, 1, "saiu ou foi removido: os lembretes da casa não tocam mais aqui")
    }

    func testNetworkFailureWhileConfirmingHouseholdKeepsLocalNotifications() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-5"))
        let (store, clearer) = makeStore(transport: SessionStubTransport(householdReply: .networkFailure))

        await store.hydrate()

        XCTAssertEqual(clearer.clearCount, 0, "sem rede não é prova de que a pessoa saiu da casa")
    }

    func testStayingInHouseholdKeepsLocalNotifications() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-6"))
        let (store, clearer) = makeStore(transport: SessionStubTransport(householdReply: .household))

        await store.hydrate()

        XCTAssertEqual(store.state, .inHousehold)
        XCTAssertEqual(clearer.clearCount, 0)
    }
}
```

Em `RecadoReminderSchedulerTests.swift`, o `FakeNotificationCenter` ganha:

```swift
    private(set) var clearDeliveredCount = 0

    func clearDelivered() {
        clearDeliveredCount += 1
    }
```

e o teste novo, no fim da classe:

```swift
    func testClearAccountNotificationsRemovesEveryRecadoReminderAndDeliveredNotifications() async {
        let center = FakeNotificationCenter()
        let requester = FakeReminderAuthorizationRequester()
        let scheduled = RecadoReminderScheduler.requestIdentifier(for: UUID())
        let snoozed = RecadoReminderScheduler.requestIdentifier(for: UUID())
        center.pendingRequests = [
            pendingCalendarRequest(identifier: scheduled, fireDate: now.addingTimeInterval(3600)),
            pendingSnoozedRequest(identifier: snoozed),
            UNNotificationRequest(identifier: "outro-aviso", content: UNMutableNotificationContent(), trigger: nil),
        ]
        let scheduler = makeScheduler(center: center, requester: requester)

        await scheduler.clearAccountNotifications()

        XCTAssertEqual(Set(center.removedIdentifiers), [scheduled, snoozed], "lembrete agendado e adiado saem")
        XCTAssertEqual(center.pendingRequests.map(\.identifier), ["outro-aviso"], "o que não é lembrete de recado fica")
        XCTAssertEqual(center.clearDeliveredCount, 1, "a Central de Notificações é limpa")
        XCTAssertEqual(requester.requestCount, 0, "limpar nunca pede permissão")
    }
```

Em `ComposeRecadoViewModelTests.swift` (`ComposeFakeNotificationCenter`):

```swift
    func clearDelivered() {
        XCTFail("o compose nunca limpa notificações entregues")
    }
```

Em `MuralFeedViewModelTests.swift` (`MuralFeedFakeNotificationCenter`):

```swift
    func clearDelivered() {}
```

Em `HouseholdViewModelTests.swift`, cada `SessionStore(apiClient: client)` passa a ser:

```swift
        let sessionStore = SessionStore(apiClient: client, notificationClearer: FakeAccountNotificationClearer())
```

e, em `testLeaveHouseholdSuccessClearsCachedHouseholdAndMovesSessionToNeedsHousehold`, o limpador fica numa constante e o teste ganha uma asserção no fim (prova que a saída confirmada limpa, e só pelo falso):

```swift
        let clearer = FakeAccountNotificationClearer()
        let sessionStore = SessionStore(apiClient: client, notificationClearer: clearer)
        // ... (resto do teste igual)
        XCTAssertEqual(clearer.clearCount, 1, "a saída confirmada pelo servidor limpa os lembretes da casa")
```

Em `PushRegistrationServiceTests.swift`, `testRootViewStateRemainsInHouseholdAfterPrimerDecline`:

```swift
        let sessionStore = SessionStore(apiClient: client, notificationClearer: FakeAccountNotificationClearer())
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/SessionStoreTests -only-testing:FridgeMagnetTests/RecadoReminderSchedulerTests`
Expected: falha de compilação (`cannot find type 'AccountNotificationClearing' in scope`, `extra argument 'notificationClearer' in call`, `value of type 'RecadoReminderScheduler' has no member 'clearAccountNotifications'`).

- [ ] **Step 3: Implementar**

`APIClient.logout` inteiro:

```swift
    /// `POST /api/v1/auth/logout` — D-11: o logout do servidor é o que vale. Leva o token de
    /// push deste aparelho, quando há um, para o servidor parar de mandar avisos da conta que
    /// saiu. Sempre apaga o Keychain local, mesmo que a chamada de rede falhe (o dispositivo
    /// não deve continuar achando que está logado só porque a rede caiu no momento do logout).
    func logout(apnsToken: String? = nil) async {
        guard let pair = KeychainTokenStore.read() else { return }
        let body = try? Self.encoder.encode(LogoutRequest(refreshToken: pair.refreshToken, apnsToken: apnsToken))
        _ = try? await send(path: "api/v1/auth/logout", method: "POST", body: body, requiresAuth: false)
        KeychainTokenStore.delete()
    }
```

`RecadoReminderScheduler.swift`: no protocolo `LocalNotificationScheduling`, depois de `readAuthorizationStatus()`:

```swift
    func clearDelivered()
```

no encaminhamento `extension UNUserNotificationCenter: LocalNotificationScheduling`:

```swift
    func clearDelivered() {
        removeAllDeliveredNotifications()
    }
```

depois de `NotificationAuthorizationGatewayRequester`, o protocolo novo:

```swift
/// O que a sessão pede quando a conta deixa de valer neste aparelho (saiu, venceu, ou o
/// servidor confirmou que não há mais casa): nenhum lembrete de recado daquela conta pode
/// continuar tocando aqui, nem ficar na Central de Notificações.
@MainActor
protocol AccountNotificationClearing: AnyObject {
    func clearAccountNotifications() async
}

extension RecadoReminderScheduler: AccountNotificationClearing {}
```

e, na classe, depois de `cancelReminder(recadoID:)`:

```swift
    // MARK: - Fim da conta neste aparelho

    /// Tira todo lembrete de recado pendente (agendado ou adiado, mesmo identificador) e
    /// limpa as notificações já entregues. Nunca pede permissão.
    func clearAccountNotifications() async {
        let reminderIDs = await center.listPendingRequests()
            .map(\.identifier)
            .filter { Self.isReminderIdentifier($0) }
        if !reminderIDs.isEmpty {
            center.removePending(identifiers: reminderIDs)
        }
        center.clearDelivered()
    }

    /// Reconhece o identificador montado por `requestIdentifier(for:)`.
    nonisolated static func isReminderIdentifier(_ identifier: String) -> Bool {
        identifier.hasPrefix("recado-") && identifier.hasSuffix("-reminder")
    }
```

`SessionStore.swift`: propriedade e `init`:

```swift
    private let apiClient: APIClient
    private let notificationClearer: any AccountNotificationClearing

    init(apiClient: APIClient = APIClient(), notificationClearer: (any AccountNotificationClearing)? = nil) {
        self.apiClient = apiClient
        self.notificationClearer = notificationClearer ?? RecadoReminderScheduler()
        let client = apiClient
        // (comentário e Task do handler de sessão vencida ficam iguais)
        Task {
            await client.setSessionExpiredHandler { [weak self] in
                await self?.handleSessionExpired()
            }
        }
    }
```

`signOut` e `handleSessionExpired`:

```swift
    /// D-11: o servidor decide o logout. Leva o token de push deste aparelho para o servidor
    /// parar de mandar avisos para cá, quando o aparelho conhece um.
    func signOut() async {
        await apiClient.logout(apnsToken: PushDeviceTokenStore.read())
        await handleSessionExpired()
    }

    /// Sinalizado por `APIClient` quando uma renovação de 401 falha, e chamado por
    /// `signOut()`. A conta deixou de valer aqui: some também tudo o que ela tinha na
    /// Central de Notificações e nos lembretes pendentes.
    func handleSessionExpired() async {
        currentUser = nil
        household = nil
        state = .signedOut
        await notificationClearer.clearAccountNotifications()
    }
```

Em `resolveHouseholdState`, o ramo `else` do `if let household`:

```swift
            } else {
                // O servidor confirmou que não há casa (saiu ou foi removido): os lembretes
                // da casa antiga não podem continuar tocando. O ramo de falha de rede abaixo
                // NÃO limpa — sem rede não é prova de nada.
                self.household = nil
                state = .needsHousehold
                await notificationClearer.clearAccountNotifications()
            }
```

- [ ] **Step 4: Rodar e ver passar**

Run: o comando do Step 2, com mais `-only-testing:FridgeMagnetTests/HouseholdViewModelTests -only-testing:FridgeMagnetTests/PushRegistrationServiceTests`.
Expected: `** TEST SUCCEEDED **`, `SessionStoreTests` com 7 testes, o teste novo do agendador passando e `HouseholdViewModelTests`/`PushRegistrationServiceTests` verdes com o limpador falso.
Run: `grep -rn 'SessionStore(apiClient' client/FridgeMagnetTests | grep -v 'notificationClearer:'; echo "fim-sessionstore: $?"`
Expected: `fim-sessionstore: 1` (nenhum teste cria a sessão com o limpador real).
Run: Testes do cliente completos + checagem de avisos (Global Constraints).
Expected: `** TEST SUCCEEDED **`; `fim-avisos: 1`.

- [ ] **Step 5: Commit**

```bash
git add client/FridgeMagnet/Core/Networking/APIClient.swift client/FridgeMagnet/Core/Notifications/RecadoReminderScheduler.swift client/FridgeMagnet/Core/Auth/SessionStore.swift client/FridgeMagnetTests/SessionStoreTests.swift client/FridgeMagnetTests/RecadoReminderSchedulerTests.swift client/FridgeMagnetTests/ComposeRecadoViewModelTests.swift client/FridgeMagnetTests/MuralFeedViewModelTests.swift client/FridgeMagnetTests/HouseholdViewModelTests.swift client/FridgeMagnetTests/PushRegistrationServiceTests.swift
git commit -F- <<'EOF'
fix(sessao): app avisa qual aparelho saiu e apaga os lembretes da conta

Em linguagem simples: ao sair da conta, quando a sessão vence ou quando a pessoa já não está na casa, o aparelho apaga os lembretes e avisos daquela conta e pede ao servidor para parar de mandar avisos para ele.

APIClient.logout(apnsToken:) leva o token guardado. SessionStore limpa as notificações em
signOut, handleSessionExpired e no 403 confirmado de currentHousehold (não no fallback de
rede). RecadoReminderScheduler.clearAccountNotifications tira os lembretes de recado
pendentes e limpa as entregues. Achado A1.

<linha Co-Authored-By indicada pelo harness da sessão executora>
EOF
```

---

### Task 6: Cliente — pedir um token novo ao sistema a cada abertura (A16)

**Files:**
- Modify: `client/FridgeMagnet/Core/Push/PushRegistrationService.swift:12-21` (protocolo), `:82-109` (dependência e `init`), `:141-147` (`beginRemoteRegistration`), nova função depois de `resumePendingRegistrationIfNeeded` (`:174-177`)
- Modify: `client/FridgeMagnet/Features/RootView.swift` (o `body` de `RootView`; ponto exato fixado na execução, ver Step 3)
- Test: `client/FridgeMagnetTests/PushRegistrationServiceTests.swift`

**Interfaces:**
- Consumes: `SessionStore.state` (`FMAppState.inHousehold`), `PushRegistrationService.registerDeviceToken(_:)` (sem mudança).
- Produces:
  - `PushAuthorizationRequesting` ganha `func pushAuthorizationStatus() async -> UNAuthorizationStatus`.
  - `@MainActor protocol RemoteNotificationRegistering { func registerForRemoteNotifications() }` e `struct SystemRemoteNotificationRegistrar: RemoteNotificationRegistering`.
  - `PushRegistrationService.init(apiClient:notificationCenter:sleeper:remoteRegistrar:)`, último parâmetro `any RemoteNotificationRegistering = SystemRemoteNotificationRegistrar()`.
  - `func refreshRemoteRegistration() async` e `static func allowsRemoteRegistration(_ status: UNAuthorizationStatus) -> Bool`.

- [ ] **Step 1: Escrever os testes que falham**

Em `PushRegistrationServiceTests.swift`, `FakeAuthorizationRequester` passa a ser:

```swift
actor FakeAuthorizationRequester: PushAuthorizationRequesting {
    private var result: Result<Bool, Error>
    private let status: UNAuthorizationStatus
    private(set) var requestCount = 0

    init(result: Result<Bool, Error> = .success(true), status: UNAuthorizationStatus = .notDetermined) {
        self.result = result
        self.status = status
    }

    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool {
        requestCount += 1
        return try result.get()
    }

    func pushAuthorizationStatus() async -> UNAuthorizationStatus {
        status
    }
}

/// Registro remoto falso — conta quantas vezes o app pediu um token ao sistema.
@MainActor
final class FakeRemoteNotificationRegistrar: RemoteNotificationRegistering {
    private(set) var registerCount = 0

    func registerForRemoteNotifications() {
        registerCount += 1
    }
}
```

`makeService` ganha dois parâmetros e passa sempre um registrar falso (nenhum teste chama o sistema de verdade):

```swift
    private func makeService(
        transport: PushTestTransport,
        authorizationResult: Result<Bool, Error> = .success(true),
        authorizationStatus: UNAuthorizationStatus = .notDetermined,
        remoteRegistrar: FakeRemoteNotificationRegistrar? = nil
    ) -> (PushRegistrationService, APIClient, FakeAuthorizationRequester, FakeBackoffSleeper) {
        let client = APIClient(transport: transport, baseURL: url())
        let requester = FakeAuthorizationRequester(result: authorizationResult, status: authorizationStatus)
        let sleeper = FakeBackoffSleeper()
        let service = PushRegistrationService(
            apiClient: client,
            notificationCenter: requester,
            sleeper: sleeper,
            remoteRegistrar: remoteRegistrar ?? FakeRemoteNotificationRegistrar()
        )
        return (service, client, requester, sleeper)
    }
```

A classe ganha um `setUp`, logo antes do `tearDown` que já existe, com a mesma limpeza dele. Hoje `PushRegistrationServiceTests` só limpa no fim de cada teste; o app hospedeiro usa o mesmo `UserDefaults` e o mesmo Keychain do app de verdade no Mac de quem roda a suíte, e um teste rodado sozinho (`-only-testing:.../<teste>`) num Mac onde o app já guardou um token ou já mostrou o primer começaria sujo (`testUndecidedPermissionNeitherRegistersNorPrompts` afirma `hasShownPrimer == false`; `testSignOutDeviceWithoutKnownTokenStillUnregisters`, da Task 7, afirma que não há token). Mesmo padrão do `setUp` de `SessionStoreTests` (Task 5):

```swift
    override func setUp() {
        super.setUp()
        KeychainTokenStore.delete()
        UserDefaults.standard.removeObject(forKey: "com.fridgemagnet.push.lastKnownApnsTokenHex")
        UserDefaults.standard.removeObject(forKey: "com.fridgemagnet.push.primerShown")
    }
```

Testes novos (seção `// MARK: - A16: token novo a cada abertura`):

```swift
    func testOpeningWithGrantedPermissionAsksSystemForToken() async {
        let registrar = FakeRemoteNotificationRegistrar()
        let (service, _, requester, _) = makeService(
            transport: PushTestTransport(), authorizationStatus: .authorized, remoteRegistrar: registrar
        )

        await service.refreshRemoteRegistration()

        XCTAssertEqual(registrar.registerCount, 1)
        let prompts = await requester.requestCount
        XCTAssertEqual(prompts, 0, "abrir o app nunca mostra o pedido de permissão")
    }

    func testPermissionTurnedOnInSettingsAfterDenialRegistersOnNextOpening() async {
        let deniedRegistrar = FakeRemoteNotificationRegistrar()
        let (deniedService, _, _, _) = makeService(
            transport: PushTestTransport(), authorizationStatus: .denied, remoteRegistrar: deniedRegistrar
        )
        await deniedService.refreshRemoteRegistration()
        XCTAssertEqual(deniedRegistrar.registerCount, 0, "recusado: nada a pedir ao sistema")

        // A pessoa ligou em Ajustes e voltou ao app.
        let grantedRegistrar = FakeRemoteNotificationRegistrar()
        let (grantedService, _, _, _) = makeService(
            transport: PushTestTransport(), authorizationStatus: .authorized, remoteRegistrar: grantedRegistrar
        )
        await grantedService.refreshRemoteRegistration()
        XCTAssertEqual(grantedRegistrar.registerCount, 1)
    }

    func testProvisionalPermissionRegisters() async {
        let registrar = FakeRemoteNotificationRegistrar()
        let (service, _, _, _) = makeService(
            transport: PushTestTransport(), authorizationStatus: .provisional, remoteRegistrar: registrar
        )

        await service.refreshRemoteRegistration()

        XCTAssertEqual(registrar.registerCount, 1)
    }

    func testUndecidedPermissionNeitherRegistersNorPrompts() async {
        let registrar = FakeRemoteNotificationRegistrar()
        let (service, _, requester, _) = makeService(
            transport: PushTestTransport(), authorizationStatus: .notDetermined, remoteRegistrar: registrar
        )

        await service.refreshRemoteRegistration()

        XCTAssertEqual(registrar.registerCount, 0)
        let prompts = await requester.requestCount
        XCTAssertEqual(prompts, 0, "o primer continua sendo o único caminho até o pedido do sistema")
        XCTAssertFalse(service.hasShownPrimer)
    }

    func testEveryOpeningAsksAgain() async {
        let registrar = FakeRemoteNotificationRegistrar()
        let (service, _, _, _) = makeService(
            transport: PushTestTransport(), authorizationStatus: .authorized, remoteRegistrar: registrar
        )

        await service.refreshRemoteRegistration()
        await service.refreshRemoteRegistration()

        XCTAssertEqual(registrar.registerCount, 2, "o token pode mudar; cada abertura pede o atual")
    }

    func testGrantInPrimerAsksSystemForTokenAndDenialDoesNot() async {
        let grantRegistrar = FakeRemoteNotificationRegistrar()
        let (grantService, _, _, _) = makeService(
            transport: PushTestTransport(), authorizationResult: .success(true), remoteRegistrar: grantRegistrar
        )
        _ = await grantService.requestAuthorization()
        XCTAssertEqual(grantRegistrar.registerCount, 1)

        UserDefaults.standard.removeObject(forKey: "com.fridgemagnet.push.primerShown")
        let denyRegistrar = FakeRemoteNotificationRegistrar()
        let (denyService, _, _, _) = makeService(
            transport: PushTestTransport(), authorizationResult: .success(false), remoteRegistrar: denyRegistrar
        )
        _ = await denyService.requestAuthorization()
        XCTAssertEqual(denyRegistrar.registerCount, 0)
    }
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/PushRegistrationServiceTests`
Expected: falha de compilação (`cannot find type 'RemoteNotificationRegistering' in scope`, `extra argument 'remoteRegistrar' in call`).

- [ ] **Step 3: Implementar**

`PushRegistrationService.swift`, protocolo e conformidade do centro real:

```swift
protocol PushAuthorizationRequesting: Sendable {
    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool
    /// Estado atual da permissão de notificação, sem mostrar nada à pessoa.
    func pushAuthorizationStatus() async -> UNAuthorizationStatus
}

extension UNUserNotificationCenter: @retroactive @unchecked Sendable {}
extension UNUserNotificationCenter: PushAuthorizationRequesting {
    func pushAuthorizationStatus() async -> UNAuthorizationStatus {
        await notificationSettings().authorizationStatus
    }
}

/// Pedido de token ao sistema — injetável para os testes contarem as chamadas sem tocar no
/// sistema de verdade.
@MainActor
protocol RemoteNotificationRegistering {
    func registerForRemoteNotifications()
}

struct SystemRemoteNotificationRegistrar: RemoteNotificationRegistering {
    func registerForRemoteNotifications() {
        #if os(iOS)
        UIApplication.shared.registerForRemoteNotifications()
        #elseif os(macOS)
        NSApplication.shared.registerForRemoteNotifications()
        #endif
    }
}
```

Na classe: `private let remoteRegistrar: any RemoteNotificationRegistering`; o `init` ganha o último parâmetro `remoteRegistrar: any RemoteNotificationRegistering = SystemRemoteNotificationRegistrar()` e grava `self.remoteRegistrar = remoteRegistrar` (o resto do `init` fica igual). `beginRemoteRegistration()` passa a ser:

```swift
    private func beginRemoteRegistration() {
        remoteRegistrar.registerForRemoteNotifications()
    }
```

Depois de `resumePendingRegistrationIfNeeded()`:

```swift
    // MARK: - A cada abertura com casa (achado A16)

    /// Chamado por `RootView` ao chegar à casa e a cada volta do app para o primeiro plano.
    /// Com permissão concedida (inclusive a que a pessoa ligou depois em Ajustes), pede ao
    /// sistema o token atual — ele chega por `registerDeviceToken(_:)` e segue o registro de
    /// sempre. Sem permissão decidida, não faz nada: o pedido do sistema só sai pelo primer.
    func refreshRemoteRegistration() async {
        let status = await notificationCenter.pushAuthorizationStatus()
        guard Self.allowsRemoteRegistration(status) else { return }
        remoteRegistrar.registerForRemoteNotifications()
    }

    static func allowsRemoteRegistration(_ status: UNAuthorizationStatus) -> Bool {
        switch status {
        case .authorized, .provisional:
            return true
        #if os(iOS)
        case .ephemeral:
            return true
        #endif
        default:
            return false
        }
    }
```

`RootView.swift` (leia o arquivo como estiver; se o plano do Material já mexeu no `body`, mantenha a ordem dos modificadores dele e acrescente os dois pontos abaixo):

- propriedade nova `@Environment(\.scenePhase) private var scenePhase`;
- no `.onChange(of: sessionStore.state)` que já existe, depois do bloco do primer:

```swift
            if newState == .inHousehold {
                Task { await pushRegistrationService.refreshRemoteRegistration() }
            }
```

- modificador novo, logo depois desse `.onChange`:

```swift
        .onChange(of: scenePhase) { _, phase in
            // Quem ligou as notificações em Ajustes volta para o app e já sai com token novo.
            guard phase == .active, sessionStore.state == .inHousehold else { return }
            Task { await pushRegistrationService.refreshRemoteRegistration() }
        }
```

- [ ] **Step 4: Rodar e ver passar**

Run: o comando do Step 2.
Expected: `** TEST SUCCEEDED **` com os 6 testes novos e os antigos de `PushRegistrationServiceTests`.
Run: Testes do cliente completos + checagem de avisos (Global Constraints).
Expected: `** TEST SUCCEEDED **`; `fim-avisos: 1`.

- [ ] **Step 5: Commit**

```bash
git add client/FridgeMagnet/Core/Push/PushRegistrationService.swift client/FridgeMagnet/Features/RootView.swift client/FridgeMagnetTests/PushRegistrationServiceTests.swift
git commit -F- <<'EOF'
fix(push): quem liga as notificações em Ajustes volta a receber avisos

Em linguagem simples: se a pessoa recusou as notificações e depois ligou nos Ajustes do aparelho, o app passa a receber os avisos de novo assim que ela volta para ele.

PushRegistrationService.refreshRemoteRegistration lê o status e, com permissão concedida,
provisória ou efêmera, pede o token ao sistema. RootView chama ao entrar na casa e a cada
volta para o primeiro plano com casa. Registro remoto atrás de protocolo injetável; status
indeterminado não registra nem pergunta. Os testes do push passam a começar sem token,
sessão nem primer guardados (setUp). Achado A16.

<linha Co-Authored-By indicada pelo harness da sessão executora>
EOF
```

---

### Task 7: Cliente — desregistrar o aparelho ao sair da conta ou perder a sessão (A1, decisão 4)

> Decisão do Joel de 29/11/2026 (decisão 4): ao sair da conta, o app desregistra o aparelho no sistema de avisos. Itens (i), (ii) e (iii) do Desenho, item 7, são decisões do planejador.

**Files:**
- Modify: `client/FridgeMagnet/Core/Push/PushRegistrationService.swift` — `PushDeviceTokenStore` (ganha `clear()`); `RemoteNotificationRegistering` e `SystemRemoteNotificationRegistrar` da Task 6 (ganham o desregistro); protocolo novo `DevicePushSession`, logo depois deles; na classe, duas propriedades novas, guardas em `requestAuthorization()`, `registerDeviceToken(_:)`, `performRegistration(hexToken:)` e `refreshRemoteRegistration()` (Task 6), e seção nova depois de `refreshRemoteRegistration()`.
- Modify: `client/FridgeMagnet/Core/Auth/SessionStore.swift` — propriedade e `init`, `signIn`, `signOut` e `handleSessionExpired`, como a Task 5 os deixou.
- Modify: `client/FridgeMagnet/Features/RootView.swift` — só a construção de `SessionStore` no `init` de `RootView` (leia o arquivo como estiver; o plano do Material pode ter mexido no `body`, não no `init`).
- Test: `client/FridgeMagnetTests/PushRegistrationServiceTests.swift` (os falsos da Task 6 ganham o desregistro e um gancho na leitura da permissão; dois auxiliares; seção nova) e `client/FridgeMagnetTests/SessionStoreTests.swift` (falso novo, rota de login no transporte, parâmetro em `makeStore`, um teste reescrito e cinco novos).

**Interfaces:**
- Consumes: `RemoteNotificationRegistering`, `SystemRemoteNotificationRegistrar`, `FakeRemoteNotificationRegistrar`, `FakeAuthorizationRequester(result:status:)`, `makeService(transport:authorizationResult:authorizationStatus:remoteRegistrar:)`, `refreshRemoteRegistration()` e o `.onChange(of: sessionStore.state)` de `RootView` que chama `refreshRemoteRegistration()` ao chegar a `.inHousehold` (Task 6); `SessionStore.init(apiClient:notificationClearer:)`, `FakeAccountNotificationClearer`, `SessionStubTransport` e `makeStore(transport:)` (Task 5); `APIClient.logout(apnsToken:)` (Task 5).
- Produces:
  - `RemoteNotificationRegistering` ganha `func unregisterForRemoteNotifications()`.
  - `PushDeviceTokenStore.clear()`.
  - `@MainActor protocol DevicePushSession: AnyObject { func signOutDevice() -> String?; func resumeAfterSignIn() }`, em `PushRegistrationService.swift`; `PushRegistrationService` conforma. `signOutDevice()` devolve o token que o aparelho conhecia (ou `nil`), apaga-o, para todo registro em andamento e desregistra o aparelho no sistema; `resumeAfterSignIn()` volta a aceitar registro.
  - `SessionStore.init(apiClient: APIClient = APIClient(), notificationClearer: (any AccountNotificationClearing)? = nil, devicePush: (any DevicePushSession)? = nil)`. Nulo só em previews e em testes que não exercitam push; no app, `RootView` passa o `PushRegistrationService` do `AppDelegate`.

- [ ] **Step 1: Escrever os testes que falham**

Em `PushRegistrationServiceTests.swift`, `FakeAuthorizationRequester` (como a Task 6 o deixou) passa a ser:

```swift
actor FakeAuthorizationRequester: PushAuthorizationRequesting {
    private var result: Result<Bool, Error>
    private let status: UNAuthorizationStatus
    /// Roda dentro da leitura da permissão — simula algo acontecendo enquanto o status é lido.
    private let onStatusRead: (@MainActor @Sendable () -> Void)?
    private(set) var requestCount = 0

    init(
        result: Result<Bool, Error> = .success(true),
        status: UNAuthorizationStatus = .notDetermined,
        onStatusRead: (@MainActor @Sendable () -> Void)? = nil
    ) {
        self.result = result
        self.status = status
        self.onStatusRead = onStatusRead
    }

    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool {
        requestCount += 1
        return try result.get()
    }

    func pushAuthorizationStatus() async -> UNAuthorizationStatus {
        if let onStatusRead {
            await onStatusRead()
        }
        return status
    }
}
```

`FakeRemoteNotificationRegistrar` passa a ser:

```swift
/// Registro remoto falso — conta quantas vezes o app pediu um token ao sistema e quantas
/// vezes desregistrou o aparelho.
@MainActor
final class FakeRemoteNotificationRegistrar: RemoteNotificationRegistering {
    private(set) var registerCount = 0
    private(set) var unregisterCount = 0

    func registerForRemoteNotifications() {
        registerCount += 1
    }

    func unregisterForRemoteNotifications() {
        unregisterCount += 1
    }
}
```

Auxiliares novos, logo depois de `FakeBackoffSleeper`:

```swift
/// Dispara a saída da conta de dentro de uma espera do serviço — a pessoa tocando "Sair da
/// conta" no meio de um registro em andamento.
@MainActor
final class SignOutTrigger {
    weak var service: PushRegistrationService?

    func fire() {
        _ = service?.signOutDevice()
    }
}

/// Espera do backoff que roda uma ação em vez de esperar.
struct ActionBackoffSleeper: PushBackoffSleeping {
    let action: @MainActor @Sendable () -> Void

    func sleep(seconds: Double) async {
        await action()
    }
}
```

Testes novos, no fim da classe (seção `// MARK: - Decisão 4: desregistrar ao sair da conta`):

```swift
    func testSignOutDeviceUnregistersForgetsTokenAndReturnsIt() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh"))
        let registrar = FakeRemoteNotificationRegistrar()
        let (service, _, _, _) = makeService(transport: PushTestTransport(), remoteRegistrar: registrar)
        await service.registerDeviceToken(Data([0xAA, 0xBB]))
        XCTAssertEqual(PushDeviceTokenStore.read(), "aabb")

        let returned = service.signOutDevice()

        XCTAssertEqual(returned, "aabb", "o logout leva ao servidor o token que o aparelho conhecia")
        XCTAssertNil(PushDeviceTokenStore.read(), "depois do desregistro o token guardado não vale mais")
        XCTAssertEqual(registrar.unregisterCount, 1)
    }

    func testSignOutDeviceWithoutKnownTokenStillUnregisters() {
        // O app hospedeiro usa o mesmo UserDefaults do app de verdade neste Mac; o `setUp` da
        // classe (Task 6) já limpa, e a linha abaixo deixa a premissa explícita no teste.
        UserDefaults.standard.removeObject(forKey: "com.fridgemagnet.push.lastKnownApnsTokenHex")
        let registrar = FakeRemoteNotificationRegistrar()
        let (service, _, _, _) = makeService(transport: PushTestTransport(), remoteRegistrar: registrar)

        XCTAssertNil(service.signOutDevice())
        XCTAssertEqual(registrar.unregisterCount, 1, "um pedido de token ainda sem resposta também perde o efeito")
    }

    func testTokenArrivingAfterSignOutIsNeitherSavedNorSent() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh"))
        let transport = PushTestTransport()
        let (service, _, _, _) = makeService(transport: transport)
        _ = service.signOutDevice()

        // Resposta do sistema a um pedido feito antes da saída, chegando depois dela.
        await service.registerDeviceToken(Data([0x01, 0x02]))

        let attempts = await transport.requestCount(pathSuffix: "api/v1/devices")
        XCTAssertEqual(attempts, 0, "o aparelho não volta para a conta que saiu")
        XCTAssertNil(PushDeviceTokenStore.read())
    }

    func testSignOutDuringBackoffStopsRemainingAttempts() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh"))
        let transport = PushTestTransport(deviceRegistrationAlwaysFails: true)
        let trigger = SignOutTrigger()
        let service = PushRegistrationService(
            apiClient: APIClient(transport: transport, baseURL: url()),
            notificationCenter: FakeAuthorizationRequester(),
            sleeper: ActionBackoffSleeper { trigger.fire() },
            remoteRegistrar: FakeRemoteNotificationRegistrar()
        )
        trigger.service = service

        await service.registerDeviceToken(Data([0xAA, 0xBB]))

        let attempts = await transport.requestCount(pathSuffix: "api/v1/devices")
        XCTAssertEqual(attempts, 1, "a saída no meio do intervalo cancela as tentativas seguintes")
    }

    func testSignOutWhileReadingPermissionDoesNotAskSystemForToken() async {
        let registrar = FakeRemoteNotificationRegistrar()
        let trigger = SignOutTrigger()
        let service = PushRegistrationService(
            apiClient: APIClient(transport: PushTestTransport(), baseURL: url()),
            notificationCenter: FakeAuthorizationRequester(status: .authorized, onStatusRead: { trigger.fire() }),
            sleeper: FakeBackoffSleeper(),
            remoteRegistrar: registrar
        )
        trigger.service = service

        await service.refreshRemoteRegistration()

        XCTAssertEqual(registrar.registerCount, 0, "a conta saiu enquanto a permissão era lida: nada de token novo")
        XCTAssertEqual(registrar.unregisterCount, 1)
    }

    func testPermissionGrantedAfterSignOutDoesNotAskSystemForToken() async {
        let registrar = FakeRemoteNotificationRegistrar()
        let (service, _, _, _) = makeService(
            transport: PushTestTransport(), authorizationResult: .success(true), remoteRegistrar: registrar
        )
        _ = service.signOutDevice()

        let granted = await service.requestAuthorization()

        XCTAssertTrue(granted)
        XCTAssertEqual(registrar.registerCount, 0, "sem conta no aparelho, o \"permitir\" não pede token")
    }

    func testNextSignInAsksSystemForFreshTokenAndNeverResendsTheOldOne() async throws {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh"))
        let transport = PushTestTransport()
        let registrar = FakeRemoteNotificationRegistrar()
        let (service, client, _, _) = makeService(
            transport: transport, authorizationStatus: .authorized, remoteRegistrar: registrar
        )
        await service.registerDeviceToken(Data([0xAA, 0xBB]))
        _ = service.signOutDevice()

        await service.refreshRemoteRegistration()
        XCTAssertEqual(registrar.registerCount, 0, "sem conta no aparelho, nada de token")

        _ = try await client.createSession(provider: .apple, identityToken: "tok", displayName: nil, gender: nil)
        let afterLogin = await transport.requestCount(pathSuffix: "api/v1/devices")
        // `createSession` dispara o reenvio do token guardado antes de `resumeAfterSignIn()`;
        // quem barra aqui é o estado "conta fora do aparelho", não o esquecimento do token.
        XCTAssertEqual(
            afterLogin, 1,
            "o login não reenvia nada enquanto a conta está fora do aparelho (estado ligado por signOutDevice)"
        )

        service.resumeAfterSignIn()
        // Com o registro religado, os dois caminhos que reenviam o token guardado (retomada no
        // lançamento e renovação de sessão) não podem achar o token de antes do desregistro.
        await service.resumePendingRegistrationIfNeeded()
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "old-refresh"))
        _ = try? await client.send(path: "api/v1/generic", method: "GET", body: nil, requiresAuth: true)
        let afterResume = await transport.requestCount(pathSuffix: "api/v1/devices")
        XCTAssertEqual(afterResume, 1, "o token de antes do desregistro foi esquecido: lançamento e renovação não o reenviam")

        await service.refreshRemoteRegistration()
        XCTAssertEqual(registrar.registerCount, 1, "a próxima conta, ao chegar à casa, pede ao sistema um token novo")

        await service.registerDeviceToken(Data([0xCC, 0xDD]))
        let bodies = await transport.deviceRegistrationBodies()
        XCTAssertEqual(bodies.map(\.apnsToken), ["aabb", "ccdd"])
        XCTAssertEqual(PushDeviceTokenStore.read(), "ccdd")
    }
```

Em `SessionStoreTests.swift`, falso novo logo depois de `FakeAccountNotificationClearer`:

```swift
/// Push do aparelho falso — conta as saídas e as voltas de conta que a sessão pediu e anota
/// se a sessão ainda estava salva na hora da saída (prova que a saída vem antes do logout,
/// que apaga a sessão no fim).
@MainActor
final class FakeDevicePushSession: DevicePushSession {
    private let knownToken: String?
    private(set) var signOutCount = 0
    private(set) var resumeCount = 0
    private(set) var sessionWasSavedAtSignOut: [Bool] = []

    init(knownToken: String? = nil) {
        self.knownToken = knownToken
    }

    func signOutDevice() -> String? {
        signOutCount += 1
        sessionWasSavedAtSignOut.append(KeychainTokenStore.read() != nil)
        return knownToken
    }

    func resumeAfterSignIn() {
        resumeCount += 1
    }
}
```

Em `SessionStubTransport.send`, antes do `fatalError`, a rota de login:

```swift
        if path.hasSuffix("auth/session") {
            let session = SessionResponse(
                accessToken: "access", refreshToken: "refresh", expiresIn: 900, user: UserDTO(id: UUID())
            )
            return (try ServerWire.encoder.encode(session), Self.response(url, 200))
        }
```

`makeStore` passa a ser (os testes da Task 5 que não pedem o falso continuam iguais e ganham um falso padrão, para nenhum teste tocar o sistema):

```swift
    private func makeStore(
        transport: SessionStubTransport,
        devicePush: FakeDevicePushSession? = nil
    ) -> (SessionStore, FakeAccountNotificationClearer) {
        let clearer = FakeAccountNotificationClearer()
        let client = APIClient(transport: transport, baseURL: URL(string: "http://test.local")!)
        let store = SessionStore(
            apiClient: client,
            notificationClearer: clearer,
            devicePush: devicePush ?? FakeDevicePushSession()
        )
        return (store, clearer)
    }
```

`testSignOutTellsServerWhichDeviceToTurnOffAndClearsLocalNotifications` passa a ser (o token vem do push do aparelho, não mais da leitura direta):

```swift
    func testSignOutTellsServerWhichDeviceToTurnOffAndClearsLocalNotifications() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-1"))
        let transport = SessionStubTransport()
        let (store, clearer) = makeStore(transport: transport, devicePush: FakeDevicePushSession(knownToken: "aabbccdd"))

        await store.signOut()

        let bodies = await transport.logoutBodies()
        XCTAssertEqual(bodies.count, 1)
        XCTAssertEqual(bodies.first?.refreshToken, "refresh-1")
        XCTAssertEqual(bodies.first?.apnsToken, "aabbccdd")
        XCTAssertEqual(store.state, .signedOut)
        XCTAssertNil(KeychainTokenStore.read())
        XCTAssertEqual(clearer.clearCount, 1)
    }
```

Testes novos, no fim da classe:

```swift
    func testSignOutTurnsDevicePushOffBeforeTellingServer() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-7"))
        let device = FakeDevicePushSession(knownToken: "aabbccdd")
        let (store, _) = makeStore(transport: SessionStubTransport(), devicePush: device)

        await store.signOut()

        XCTAssertEqual(device.signOutCount, 1)
        XCTAssertEqual(
            device.sessionWasSavedAtSignOut, [true],
            "o aparelho sai do sistema de avisos antes do logout, com ou sem rede"
        )
    }

    func testOfflineSignOutStillTurnsDevicePushOff() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-8"))
        let device = FakeDevicePushSession(knownToken: "aabbccdd")
        let (store, _) = makeStore(transport: SessionStubTransport(logoutFails: true), devicePush: device)

        await store.signOut()

        XCTAssertEqual(device.signOutCount, 1, "sem rede o servidor não fica sabendo; o aparelho sai mesmo assim")
        XCTAssertEqual(store.state, .signedOut)
    }

    func testSessionExpiryTurnsDevicePushOff() async {
        let device = FakeDevicePushSession()
        let (store, _) = makeStore(transport: SessionStubTransport(), devicePush: device)

        await store.handleSessionExpired()

        XCTAssertEqual(device.signOutCount, 1, "sessão que acabou: o aparelho não recebe mais avisos dela")
    }

    func testServerConfirmingNoHouseholdKeepsDevicePushOn() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-9"))
        let device = FakeDevicePushSession()
        let (store, _) = makeStore(transport: SessionStubTransport(householdReply: .noHousehold), devicePush: device)

        await store.hydrate()

        XCTAssertEqual(store.state, .needsHousehold)
        XCTAssertEqual(device.signOutCount, 0, "quem saiu da casa continua logado e pode entrar em outra")
    }

    func testSignInResumesDevicePush() async throws {
        let device = FakeDevicePushSession()
        let (store, _) = makeStore(transport: SessionStubTransport(householdReply: .household), devicePush: device)

        try await store.signIn(provider: .apple, identityToken: "tok", displayName: nil, gender: nil)

        XCTAssertEqual(store.state, .inHousehold)
        XCTAssertEqual(device.resumeCount, 1, "a conta que entra volta a poder registrar o aparelho")
        XCTAssertEqual(device.signOutCount, 0)
    }
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/PushRegistrationServiceTests -only-testing:FridgeMagnetTests/SessionStoreTests`
Expected: falha de compilação (`cannot find type 'DevicePushSession' in scope`, `value of type 'PushRegistrationService' has no member 'signOutDevice'`, `extra argument 'devicePush' in call`).

- [ ] **Step 3: Implementar**

`PushRegistrationService.swift`, em `PushDeviceTokenStore`:

```swift
    /// Chamado quando o aparelho é desregistrado: depois disso o valor guardado não vale
    /// mais, e o próximo token vem do sistema.
    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
```

No protocolo `RemoteNotificationRegistering` da Task 6, depois de `registerForRemoteNotifications()`:

```swift
    func unregisterForRemoteNotifications()
```

Em `SystemRemoteNotificationRegistrar`:

```swift
    func unregisterForRemoteNotifications() {
        #if os(iOS)
        UIApplication.shared.unregisterForRemoteNotifications()
        #elseif os(macOS)
        NSApplication.shared.unregisterForRemoteNotifications()
        #endif
    }
```

Protocolo novo, logo depois de `SystemRemoteNotificationRegistrar`:

```swift
/// O que a sessão pede ao push do aparelho quando a conta sai daqui (logout ou sessão que
/// acabou) e quando a próxima conta entra.
@MainActor
protocol DevicePushSession: AnyObject {
    /// Devolve o token que o aparelho conhecia (para o logout levar), apaga-o, para todo
    /// registro em andamento e desregistra o aparelho no sistema de avisos.
    func signOutDevice() -> String?
    /// A próxima conta entrou: o aparelho volta a poder ser registrado.
    func resumeAfterSignIn()
}

extension PushRegistrationService: DevicePushSession {}
```

Na classe, junto de `remoteRegistrar`:

```swift
    /// Ligado por `signOutDevice()`, desligado só por `resumeAfterSignIn()`: entre a saída de
    /// uma conta e a entrada da próxima, nenhum token é guardado, enviado ou pedido ao sistema.
    private var isSignedOutOnDevice = false
    /// Muda a cada saída: uma rodada de tentativas que começou antes para na volta seguinte.
    private var registrationGeneration = 0
```

`requestAuthorization()`: o `if granted` passa a ser `if granted, !isSignedOutOnDevice`.

`registerDeviceToken(_:)` começa com:

```swift
        // Resposta do sistema a um pedido feito antes da saída da conta: nem guardada, nem enviada.
        guard !isSignedOutOnDevice else { return }
```

`performRegistration(hexToken:)`: antes do `while`, `let generation = registrationGeneration`; primeira linha dentro do `while`:

```swift
            guard generation == registrationGeneration, !isSignedOutOnDevice else { return }
```

`refreshRemoteRegistration()` (Task 6) inteiro:

```swift
    func refreshRemoteRegistration() async {
        guard !isSignedOutOnDevice else { return }
        let status = await notificationCenter.pushAuthorizationStatus()
        // A conta pode ter saído enquanto a permissão era lida.
        guard Self.allowsRemoteRegistration(status), !isSignedOutOnDevice else { return }
        remoteRegistrar.registerForRemoteNotifications()
    }
```

Seção nova, depois de `allowsRemoteRegistration(_:)`:

```swift
    // MARK: - Conta sai e entra neste aparelho
    // Desregistrar ao sair: decisão do Joel de 29/11/2026; token esquecido, sessão vencida e
    // guardas: decisão do planejador.

    /// Chamado pela sessão antes do logout ir para a rede e quando a sessão acaba. A Apple
    /// garante que o app pode se registrar de novo depois do desregistro, mas não que o token
    /// será o mesmo: por isso o guardado é apagado, e a próxima conta pede o token ao sistema
    /// quando chegar à casa.
    func signOutDevice() -> String? {
        let knownToken = PushDeviceTokenStore.read()
        PushDeviceTokenStore.clear()
        isSignedOutOnDevice = true
        registrationGeneration += 1
        remoteRegistrar.unregisterForRemoteNotifications()
        return knownToken
    }

    /// Chamado pela sessão logo depois de um login que deu certo. De propósito não é o gancho
    /// de sessão estabelecida: ele também dispara na renovação, que pode acontecer durante um
    /// logout e reabriria o registro antes da hora.
    func resumeAfterSignIn() {
        isSignedOutOnDevice = false
    }
```

`SessionStore.swift`, propriedade e `init`:

```swift
    private let apiClient: APIClient
    private let notificationClearer: any AccountNotificationClearing
    /// Push do aparelho. Nulo só em previews e testes; no app, `RootView` passa o serviço de
    /// push do `AppDelegate`.
    private let devicePush: (any DevicePushSession)?

    init(
        apiClient: APIClient = APIClient(),
        notificationClearer: (any AccountNotificationClearing)? = nil,
        devicePush: (any DevicePushSession)? = nil
    ) {
        self.apiClient = apiClient
        self.notificationClearer = notificationClearer ?? RecadoReminderScheduler()
        self.devicePush = devicePush
        // (resto do init igual ao da Task 5)
    }
```

Em `signIn`, logo depois do `let response = try await apiClient.createSession(...)` e antes de `currentUser = response.user`:

```swift
        devicePush?.resumeAfterSignIn()
```

`signOut`, `handleSessionExpired` e o auxiliar novo (o corpo da `handleSessionExpired` da Task 5 vira `endLocalSession`):

```swift
    /// D-11: o servidor decide o logout. Antes da chamada de rede, o aparelho sai do sistema
    /// de avisos e esquece o token (com ou sem rede, decisão do Joel de 29/11/2026); o token
    /// vai no logout para o servidor parar de mandar avisos para este aparelho.
    func signOut() async {
        let deviceToken = devicePush?.signOutDevice()
        await apiClient.logout(apnsToken: deviceToken)
        await endLocalSession()
    }

    /// Sinalizado por `APIClient` quando uma renovação de 401 falha. O aparelho também sai do
    /// sistema de avisos: sem sessão, não há como avisar o servidor.
    func handleSessionExpired() async {
        _ = devicePush?.signOutDevice()
        await endLocalSession()
    }

    /// A conta deixou de valer aqui: some também tudo o que ela tinha na Central de
    /// Notificações e nos lembretes pendentes.
    private func endLocalSession() async {
        currentUser = nil
        household = nil
        state = .signedOut
        await notificationClearer.clearAccountNotifications()
    }
```

`RootView.swift`, no `init` de `RootView`, a construção da sessão passa a levar o push do aparelho:

```swift
        _sessionStore = State(initialValue: SessionStore(
            apiClient: pushRegistrationService.apiClient,
            devicePush: pushRegistrationService
        ))
```

- [ ] **Step 4: Rodar e ver passar**

Run: o comando do Step 2.
Expected: `** TEST SUCCEEDED **`, com os 7 testes novos de `PushRegistrationServiceTests` e `SessionStoreTests` com 12 testes.
Run: `grep -rn 'unregisterForRemoteNotifications()' client/FridgeMagnet | grep -v 'func unregisterForRemoteNotifications'`
Expected: só as duas linhas de `SystemRemoteNotificationRegistrar` (`UIApplication.shared` e `NSApplication.shared`) e a de `signOutDevice()`.
Run: Testes do cliente completos + checagem de avisos (Global Constraints).
Expected: `** TEST SUCCEEDED **`; `fim-avisos: 1`.
Run (o ramo iOS do desregistro compila): `xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E 'BUILD (SUCCEEDED|FAILED)'`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add client/FridgeMagnet/Core/Push/PushRegistrationService.swift client/FridgeMagnet/Core/Auth/SessionStore.swift client/FridgeMagnet/Features/RootView.swift client/FridgeMagnetTests/PushRegistrationServiceTests.swift client/FridgeMagnetTests/SessionStoreTests.swift
git commit -F- <<'EOF'
fix(push): sair da conta desliga o aparelho no sistema de avisos

Em linguagem simples: ao sair da conta, ou quando a sessão acaba, o aparelho deixa de receber os avisos daquela conta mesmo sem internet, e volta a receber quando alguém entra de novo numa casa.

PushRegistrationService.signOutDevice lê e apaga o token guardado, desregistra o aparelho
(unregisterForRemoteNotifications atrás de RemoteNotificationRegistering) e barra até o
próximo login a resposta atrasada do sistema, o backoff em andamento e o pedido de token
que esperava a permissão. SessionStore chama antes do logout ir para a rede e quando a
sessão expira; resumeAfterSignIn religa no login. RootView passa o serviço de push à sessão.
Desregistrar ao sair: decisão do Joel de 29/11/2026; sessão vencida e token esquecido:
decisão do planejador. Achado A1.

<linha Co-Authored-By indicada pelo harness da sessão executora>
EOF
```

---

### Task 8: Cliente — botão "Sair da conta" na aba Casa (A2)

> O diálogo e os textos criados aqui são os mesmos da tela sem casa (Task 9): "Sair da conta" nas duas telas é decisão do Joel de 29/11/2026 (decisão 5).

**Files:**
- Modify: `FMCopy` (em `client/FridgeMagnet/DesignSystem/FMCopy.swift` se existir, senão em `client/FridgeMagnet/DesignSystem/FMTheme.swift`), logo depois de `householdLeaveConfirmButton`
- Create: `client/FridgeMagnet/Features/Session/SignOutConfirmation.swift`
- Modify: `client/FridgeMagnet/Features/Household/HouseholdView.swift` (ponto exato fixado na execução, ver Step 3)
- Create: `client/FridgeMagnetTests/FMCopySessionTests.swift`

**Interfaces:**
- Consumes: `SessionStore.signOut()` (Tasks 5 e 7), já no ambiente de `HouseholdView` (`@Environment(SessionStore.self) private var sessionStore`); `FMCopy.cancelButtonLabel`.
- Produces:
  - `FMCopy.sessionSignOutLabel`, `FMCopy.sessionSignOutConfirmMessage`, `FMCopy.sessionSignOutConfirmButton`.
  - `extension View { func signOutConfirmation(isPresented: Binding<Bool>, onConfirm: @escaping () -> Void) -> some View }`, em `SignOutConfirmation.swift`.

- [ ] **Step 1: Escrever o teste que falha**

`client/FridgeMagnetTests/FMCopySessionTests.swift`:

```swift
import SwiftUI
import XCTest
@testable import FridgeMagnet

@MainActor
final class FMCopySessionTests: XCTestCase {
    func testSignOutCopy() {
        XCTAssertEqual(FMCopy.sessionSignOutLabel, "Sair da conta")
        XCTAssertEqual(FMCopy.sessionSignOutConfirmButton, "Sair da conta")
        XCTAssertEqual(
            FMCopy.sessionSignOutConfirmMessage,
            "Sair da conta neste aparelho? Os avisos e lembretes da sua conta deixam de aparecer aqui até você entrar de novo."
        )
    }

    /// Prova de compilação: constrói o modificador e a tela sem avaliar `body`. Não prova que a
    /// linha aparece na tela; isso fica com a verificação humana 1 e 6.
    func testSignOutConfirmationCompiles() {
        _ = Text(FMCopy.sessionSignOutLabel).signOutConfirmation(isPresented: .constant(false)) {}
        _ = HouseholdView()
    }
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/FMCopySessionTests`
Expected: falha de compilação, `type 'FMCopy' has no member 'sessionSignOutLabel'` e `value of type 'Text' has no member 'signOutConfirmation'`.

- [ ] **Step 3: Implementar**

`FMCopy`, logo depois de `householdLeaveConfirmButton`:

```swift
    /// "Sair da conta" da aba Casa e da tela de quem ainda não tem casa (achado A2 do code
    /// review de 06/11/2026; as duas telas são decisão do Joel de 29/11/2026). Rótulo da ação,
    /// título do diálogo, mensagem e botão de confirmar. Texto decidido pelo planejador; o
    /// Joel pode trocar.
    static let sessionSignOutLabel = "Sair da conta"
    static let sessionSignOutConfirmMessage = "Sair da conta neste aparelho? Os avisos e lembretes da sua conta deixam de aparecer aqui até você entrar de novo."
    static let sessionSignOutConfirmButton = "Sair da conta"
```

`client/FridgeMagnet/Features/Session/SignOutConfirmation.swift`:

```swift
import SwiftUI

extension View {
    /// Diálogo de confirmação de "Sair da conta" — o mesmo na aba Casa e na tela de quem
    /// ainda não tem casa (decisão do Joel de 29/11/2026). Quem decide o fim da sessão é o
    /// servidor (`SessionStore.signOut`); este diálogo só pede a confirmação.
    func signOutConfirmation(isPresented: Binding<Bool>, onConfirm: @escaping () -> Void) -> some View {
        confirmationDialog(FMCopy.sessionSignOutLabel, isPresented: isPresented, titleVisibility: .visible) {
            Button(FMCopy.sessionSignOutConfirmButton, role: .destructive, action: onConfirm)
            Button(FMCopy.cancelButtonLabel, role: .cancel) {}
        } message: {
            Text(FMCopy.sessionSignOutConfirmMessage)
        }
    }
}
```

`HouseholdView.swift` — leia o arquivo como estiver (a Task 7 do plano de aplicação do Material pode já ter migrado a tela) e faça três inserções:

1. `@State private var isSignOutConfirmationPresented = false`, junto de `isLeaveConfirmationPresented`.
2. **A linha**, imediatamente depois da linha "Sair da casa", dentro da mesma `List`, para qualquer papel (não depende de `myRole`): um `Button { isSignOutConfirmationPresented = true } label: { Text(FMCopy.sessionSignOutLabel) }` **sem** `role: .destructive`. Aparência: a mesma tipografia e o mesmo modificador de linha da linha "Sair da casa" como estiverem no arquivo (hoje `.plainRow()`; depois do Material, rótulo `.labelLarge`), com cor neutra no lugar da cor de erro (`.md(.primary)` se a tela já usa os papéis do Material; senão, sem `tint`).
3. **O diálogo**, junto dos outros `.confirmationDialog`:

```swift
        .signOutConfirmation(isPresented: $isSignOutConfirmationPresented) {
            Task { await sessionStore.signOut() }
        }
```

O cabeçalho de comentário da `HouseholdView` ganha uma frase: "Sair da conta (achado A2): linha neutra logo depois de Sair da casa, com o mesmo diálogo da tela sem casa (`signOutConfirmation`); quem decide o fim da sessão é o servidor (`SessionStore.signOut`)."

- [ ] **Step 4: Rodar e ver passar**

Run: o comando do Step 2.
Expected: `** TEST SUCCEEDED **`. `testSignOutCopy` prova os textos; `testSignOutConfirmationCompiles` só prova que o diálogo e a tela compilam (não avalia `body`). Que a linha "Sair da conta" aparece na aba Casa e abre a confirmação é da verificação humana 1 e 6.
Run: `grep -c 'signOutConfirmation(isPresented: \$isSignOutConfirmationPresented)' client/FridgeMagnet/Features/Household/HouseholdView.swift`
Expected: `1` (o diálogo está preso à tela).
Run: Testes do cliente completos + checagem de avisos (Global Constraints).
Expected: `** TEST SUCCEEDED **`; `fim-avisos: 1`.
Run (macOS e iOS compilam a tela): `xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E 'BUILD (SUCCEEDED|FAILED)'`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add client/FridgeMagnet/DesignSystem client/FridgeMagnet/Features/Session/SignOutConfirmation.swift client/FridgeMagnet/Features/Household/HouseholdView.swift client/FridgeMagnetTests/FMCopySessionTests.swift
git commit -F- <<'EOF'
feat(sessao): aba Casa ganha o botão Sair da conta

Em linguagem simples: agora dá para sair da conta pelo app, sem precisar apagá-lo, e quem pega o aparelho emprestado não recebe os avisos de quem saiu.

Linha "Sair da conta" depois de "Sair da casa", com o diálogo compartilhado
signOutConfirmation, chamando SessionStore.signOut (que já leva o token do aparelho,
desregistra o aparelho e limpa as notificações locais). Textos novos em FMCopy. Achado A2;
só depois de C1 e A1.

<linha Co-Authored-By indicada pelo harness da sessão executora>
EOF
```

---

### Task 9: Cliente — botão "Sair da conta" na tela de quem ainda não tem casa (A2, decisão 5)

> Decisão do Joel de 29/11/2026 (decisão 5): "Sair da conta" também na tela de quem ainda não tem casa (criar casa ou entrar com código), com a mesma confirmação e os mesmos textos da aba Casa. O lugar na tela e o bloqueio durante a criação ou a entrada são decisões do planejador.

**Files:**
- Modify: `client/FridgeMagnet/Features/Onboarding/OnboardingView.swift` (ponto exato fixado na execução, ver Step 3; a Task 6 do plano de aplicação do Material pode já ter migrado a tela)
- Create: `client/FridgeMagnetTests/OnboardingSignOutTests.swift`
- Test: `client/FridgeMagnetTests/SessionStoreTests.swift` (um teste de guarda)

**Interfaces:**
- Consumes: `View.signOutConfirmation(isPresented:onConfirm:)` e `FMCopy.sessionSignOutLabel` (Task 8); `SessionStore.signOut()` (Tasks 5 e 7), já no ambiente de `OnboardingView` (`@Environment(SessionStore.self) private var sessionStore`); `OnboardingViewModel.isSubmitting` e `JoinByCodeViewModel.isSubmitting` (as duas instâncias que `OnboardingView` já guarda em `@State`: `viewModel` e `joinViewModel`); `makeStore(transport:devicePush:)` e `FakeDevicePushSession` (Task 7).
- Produces: `static func isSignOutDisabled(isCreating: Bool, isJoining: Bool) -> Bool` em `OnboardingView` (interno; `true` quando qualquer um dos dois é `true`).

- [ ] **Step 1: Escrever os testes**

`client/FridgeMagnetTests/OnboardingSignOutTests.swift`:

```swift
import XCTest
@testable import FridgeMagnet

@MainActor
final class OnboardingSignOutTests: XCTestCase {
    func testSignOutIsUnavailableWhileCreatingOrJoining() {
        XCTAssertFalse(OnboardingView.isSignOutDisabled(isCreating: false, isJoining: false))
        XCTAssertTrue(OnboardingView.isSignOutDisabled(isCreating: true, isJoining: false))
        XCTAssertTrue(OnboardingView.isSignOutDisabled(isCreating: false, isJoining: true))
        XCTAssertTrue(OnboardingView.isSignOutDisabled(isCreating: true, isJoining: true))
    }
}
```

Em `SessionStoreTests.swift`, no fim da classe (teste de guarda: o que a tela sem casa chama já funciona sem casa):

```swift
    func testSignOutFromNoHouseholdGateEndsSession() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-10"))
        let device = FakeDevicePushSession()
        let transport = SessionStubTransport(householdReply: .noHousehold)
        let (store, clearer) = makeStore(transport: transport, devicePush: device)
        await store.hydrate()
        XCTAssertEqual(store.state, .needsHousehold)

        await store.signOut()

        XCTAssertEqual(store.state, .signedOut)
        XCTAssertNil(KeychainTokenStore.read())
        let bodies = await transport.logoutBodies()
        XCTAssertEqual(bodies.count, 1, "o servidor fica sabendo do logout também de quem não tem casa")
        XCTAssertEqual(device.signOutCount, 1)
        XCTAssertEqual(clearer.clearCount, 2, "uma limpeza pela casa que não existe, outra pela saída")
    }
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `grep -c 'signOutConfirmation' client/FridgeMagnet/Features/Onboarding/OnboardingView.swift`
Expected: `0` (a tela sem casa ainda não tem a ação).
Run: `grep -c 'isSignOutDisabled(isCreating: viewModel.isSubmitting, isJoining: joinViewModel.isSubmitting)' client/FridgeMagnet/Features/Onboarding/OnboardingView.swift`
Expected: `0` (o botão ainda não existe, nem o bloqueio dele).
Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/OnboardingSignOutTests -only-testing:FridgeMagnetTests/SessionStoreTests`
Expected: falha de compilação, `type 'OnboardingView' has no member 'isSignOutDisabled'`. `testSignOutFromNoHouseholdGateEndsSession` é teste de guarda: depois do Step 3 ele passa sem mudança em `SessionStore` (as Tasks 5 e 7 já cobrem o caminho); se falhar, o defeito é delas.

- [ ] **Step 3: Implementar**

`OnboardingView.swift` — leia o arquivo como estiver e faça quatro inserções:

1. `@State private var isSignOutConfirmationPresented = false`, junto dos outros `@State`.
2. **O botão**, como último elemento do contêiner principal do `body` (hoje o `VStack` cujo penúltimo elemento é o `Spacer()`), fora do `switch mode`, para aparecer nos dois modos (criar casa e entrar com código): `Button(FMCopy.sessionSignOutLabel) { isSignOutConfirmationPresented = true }`, **sem** `role: .destructive`, com `.disabled(Self.isSignOutDisabled(isCreating: viewModel.isSubmitting, isJoining: joinViewModel.isSubmitting))`. Aparência: botão de texto neutro, `.buttonStyle(.md(.text))` se a tela já migrou para o Material; senão `.buttonStyle(.borderless)`.
3. **O diálogo**, no mesmo contêiner, junto dos outros modificadores (`.task`, `.onChange`):

```swift
        .signOutConfirmation(isPresented: $isSignOutConfirmationPresented) {
            Task { await sessionStore.signOut() }
        }
```

4. A função estática, no fim do tipo:

```swift
    /// "Sair da conta" fica indisponível enquanto a criação da casa ou a entrada com código
    /// estão em andamento — a resposta do servidor chegaria a uma sessão que já saiu.
    static func isSignOutDisabled(isCreating: Bool, isJoining: Bool) -> Bool {
        isCreating || isJoining
    }
```

O cabeçalho de comentário da `OnboardingView` ganha uma frase: "Sair da conta (achado A2; decisão do Joel de 29/11/2026): botão de texto neutro abaixo do conteúdo, nos dois modos, com o mesmo diálogo da aba Casa (`signOutConfirmation`)."

- [ ] **Step 4: Rodar e ver passar**

Run: `grep -c 'signOutConfirmation' client/FridgeMagnet/Features/Onboarding/OnboardingView.swift`
Expected: `1`.
Run: `grep -c 'isSignOutDisabled(isCreating: viewModel.isSubmitting, isJoining: joinViewModel.isSubmitting)' client/FridgeMagnet/Features/Onboarding/OnboardingView.swift`
Expected: `1` (o `.disabled` do botão usa a função testada, com os dois `isSubmitting`; `testSignOutIsUnavailableWhileCreatingOrJoining` só prova a função pura). Escreva a chamada numa linha só, como no Step 3, para o grep achar; se as instâncias de `OnboardingView` tiverem outro nome na hora da execução, ajuste o grep e registre no relatório da tarefa.
Run: o comando de teste do Step 2.
Expected: `** TEST SUCCEEDED **`, `SessionStoreTests` com 13 testes.
Run: Testes do cliente completos + checagem de avisos (Global Constraints).
Expected: `** TEST SUCCEEDED **`; `fim-avisos: 1`.
Run (macOS e iOS compilam a tela): `xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E 'BUILD (SUCCEEDED|FAILED)'`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add client/FridgeMagnet/Features/Onboarding/OnboardingView.swift client/FridgeMagnetTests/OnboardingSignOutTests.swift client/FridgeMagnetTests/SessionStoreTests.swift
git commit -F- <<'EOF'
feat(sessao): tela de quem ainda não tem casa ganha o botão Sair da conta

Em linguagem simples: quem entrou no app mas ainda não criou nem entrou numa casa também consegue sair da conta, com a mesma confirmação da aba Casa.

Botão de texto "Sair da conta" no gate sem casa, nos dois modos, com o diálogo
compartilhado signOutConfirmation e indisponível durante a criação ou a entrada com
código. Teste de guarda do logout a partir do gate. Decisão do Joel de 29/11/2026; achado A2.

<linha Co-Authored-By indicada pelo harness da sessão executora>
EOF
```

---

## Verificação humana (do Joel — nunca marcar como feita sem o relato dele)

Pré-requisitos: build assinado no iPhone e no Mac, backend local acessível pelos aparelhos, duas contas de login em casas diferentes (conta 1 na casa A com mais um membro; conta 2 na casa B) e uma terceira conta sem casa.

1. **Troca de conta no mesmo aparelho (C1 + A2 + decisão 4).** No iPhone, entre com a conta 1, ative as notificações pelo primer. Peça a alguém da casa A para marcar a conta 1 num recado: o aviso chega. Na aba Casa, toque "Sair da conta": aparece a confirmação; toque "Cancelar" e confira que nada muda; toque de novo e confirme: o app volta ao login. Entre com a conta 2. Peça de novo para marcarem a conta 1 na casa A: **nada chega no iPhone**. Marquem a conta 2 na casa B: **chega** (prova que, depois do desregistro, o aparelho se registrou de novo sozinho ao chegar à casa; o primeiro aviso pode levar alguns segundos depois de a tela da casa aparecer). **Se o aviso da conta 2 não chegar em cerca de um minuto:** mande o app para o fundo e traga de volta (a volta ao primeiro plano com casa pede o token de novo ao sistema) e peça outra marcação; se ainda não chegar, feche o app de vez, abra de novo e peça outra. Relate qual dos dois resolveu, ou se nenhum resolveu. A Apple não documenta em quanto tempo o novo registro acontece depois do desregistro: se só a reabertura resolver, é demora do sistema (risco residual); se nem ela resolver, é defeito (por exemplo, o app não pediu o token ao chegar à casa).
2. **Sair da conta sem rede (decisão 4).** Repita o passo 1 com o iPhone em modo avião no momento de "Sair da conta"; tire o modo avião e entre com a conta sem casa. Marquem a conta 1 na casa A: nada chega.
   - **2b. Sem rede e ninguém entra depois.** Entre com a conta 1, ative o modo avião, toque "Sair da conta" e confirme; tire o modo avião e **não entre** com nenhuma conta (o app fica na tela de login). Espere um minuto e peça para marcarem a conta 1 na casa A, três vezes, com alguns minutos entre elas. O esperado com este plano é que **nada chegue**. Se algum aviso chegar, é defeito (o desregistro não valeu sem rede, ou o `init` de `RootView` não passou o push do aparelho à sessão): relate quantos chegaram e depois de quanto tempo pararam.
   - **2c. A mesma conta volta.** Depois do 2b, entre de novo com a conta 1 e peça uma marcação: o aviso chega.
3. **Lembretes somem ao sair (A1).** Com a conta 1, crie um recado com lembrete para daqui a 10 minutos. Saia da conta: a Central de Notificações fica vazia de avisos do app e o lembrete não toca na hora.
4. **Sair da casa e ser removido (A1).** Com um membro adulto, crie recado com lembrete para daqui a 10 minutos e toque "Sair da casa": o lembrete não toca. Repita com o admin removendo esse membro por outro aparelho; no aparelho do removido, feche e abra o app (a tela só volta ao gate depois de reabrir — achado M12, fora deste plano): o lembrete não toca e nenhuma menção da casa chega.
5. **Ativar em Ajustes depois de recusar (A16).** Num aparelho limpo, entre numa casa e, no pedido do sistema que o primer abre, toque "Não permitir". Vá em Ajustes → Notificações → FridgeMagnet e ative. Volte ao app. Peça para marcarem você: o aviso chega.
6. **Sair da conta na tela sem casa (decisão 5).** No iPhone, entre com a conta sem casa: o gate de criar casa ou entrar com código mostra "Sair da conta" nos dois modos (troque entre "Criar casa" e "Entrar com código"). Toque, confira que a confirmação tem o mesmo título, a mesma mensagem e os mesmos botões da aba Casa; cancele e confira que nada muda; toque de novo e confirme: o app volta ao login. Repita no Mac.
7. **Mac.** Repita os passos 1, 2b e 2c no Mac. A documentação da Apple para o macOS ainda recomenda o desregistro só em casos raros: relate se o aviso volta a chegar depois do novo login (2c). Se o aviso não chegar em cerca de um minuto no passo 1 ou no 2c, faça como no passo 1: mande o app para o fundo e traga de volta (no Mac, esconda o app com Command-H e clique no ícone dele no Dock), depois, se preciso, feche com Command-Q e abra de novo, e relate qual dos dois resolveu. Se nenhum aviso chegar nem com a conta certa antes de qualquer saída, é o achado M15 (permissão de push do macOS), fora deste plano: relate e siga.

Sessão vencida ou revogada não tem passo manual: não há como provocá-la pelo app sem mexer no servidor, e o desregistro nesse caminho está coberto por `testSessionExpiryTurnsDevicePushOff` (Task 7).

---

## Self-review

- **Cobertura:** C1 → Tasks 1–2 (com casa e sem casa); A1 → Tasks 3 (remover, sair), 4 (logout no servidor), 5 (cliente) e 7 (desregistro no sistema, decisão 4); A16 → Task 6; A2 → Tasks 8 (aba Casa) e 9 (tela sem casa, decisão 5), por último.
- **Decisões do Joel de 29/11/2026:** decisão 4 → Desenho item 7, Task 7, risco residual reescrito, Review Focus 1 a 4, verificação humana 1, 2b, 2c e 7; decisão 5 → Desenho item 6, Tasks 8 e 9, Review Focus 10, verificação humana 6. As perguntas abertas 1 e 2 antigas saíram.
- **Tipos:** `claim_device_token(text, text, text)` igual na migração, no controller e nos testes; `LogoutRequest(refreshToken:apnsToken:)` igual no Shared, no backend e no cliente; `AccountNotificationClearing.clearAccountNotifications()`, `LocalNotificationScheduling.clearDelivered()`, `PushRegistrationService.refreshRemoteRegistration()`, `RemoteNotificationRegistering.registerForRemoteNotifications()`/`unregisterForRemoteNotifications()`, `DevicePushSession.signOutDevice()`/`resumeAfterSignIn()`, `SessionStore.init(apiClient:notificationClearer:devicePush:)`, `PushDeviceTokenStore.clear()`, `FMCopy.sessionSignOut*`, `View.signOutConfirmation(isPresented:onConfirm:)` e `OnboardingView.isSignOutDisabled(isCreating:isJoining:)` iguais entre Interfaces, código e testes.
- **Review Focus:** todos os itens têm teste na tarefa dona, menos o 5 (corrida registro x remoção), coberto pela ordem das travas e pelo comentário na função, sem teste concorrente; o que só se prova no aparelho (desregistro sem rede, macOS, encadeamento do `.onChange` depois do login) está na verificação humana.
- **Testes que passam antes da correção (guarda):** `testClaimPolicyGivesRuntimeRoleNothing` (Task 1), `testRemovingMemberKeepsOtherMembersDevices` (Task 3) e `testSignOutFromNoHouseholdGateEndsSession` (Task 9); os Steps 2 dizem isso.
- **Nenhum teste toca o sistema:** todo `SessionStore(apiClient:)` dos testes recebe `FakeAccountNotificationClearer` (Task 5, conferido por `grep`) e, em `SessionStoreTests`, `FakeDevicePushSession` (Task 7; nos outros arquivos `devicePush` fica nulo e não faz nada); todo `PushRegistrationService` dos testes recebe `FakeRemoteNotificationRegistrar` (Tasks 6 e 7), e por isso nenhum teste desregistra o app de verdade; `SessionStoreTests` (Task 5) e `PushRegistrationServiceTests` (`setUp` novo da Task 6) limpam Keychain e token de push no `setUp` e no `tearDown`, e por isso cada teste começa limpo também quando roda sozinho.
- **Provas que não são de comportamento, ditas como tal:** `testSignOutConfirmationCompiles` (Task 8) só prova compilação; o uso de `isSignOutDisabled` no botão do gate é provado por grep (Task 9 Step 4), não por teste; a presença dos botões na tela fica com a verificação humana 1 e 6.

---

## Crítica não acatada

Todos os itens da crítica de 29/11/2026 procederam no código e foram aplicados. Dois foram aplicados com ajuste, registrado aqui:

- **Corrida registro x remoção (item 2), forma literal "só `FOR SHARE` em `household_members`".** Não adotada como estava: travar só a filiação dá impasse com a remoção. `removeMember` e `leaveHousehold` seguram a casa com `SELECT ... FOR UPDATE` (`backend/Sources/App/Controllers/HouseholdController.swift:455` e `:507`, helper em `:550-558`) antes de apagar a filiação (`:472`, `:524`); o `INSERT` em `device_tokens` precisa de `FOR KEY SHARE` na mesma casa por causa da chave estrangeira `household_id` (`backend/Sources/App/Migrations/CreateDeviceTokens.swift:14`), e `FOR UPDATE` bloqueia `FOR KEY SHARE`. Com a filiação travada pelo registro e a casa travada pela remoção, cada um espera o outro (`40P01`). O plano trava a casa com `FOR SHARE` antes da filiação, na mesma ordem da remoção; o efeito pedido pela crítica (remoção espera o registro, ou o registro recusa) fica igual.
- **Logout sem rede (item 3) e registro em voo depois do logout (item 8).** Na primeira versão o planejador não escolheu sozinho entre (a) logout pendente e (b) desregistrar o aparelho: a crítica pedia que a escolha fosse do Joel. Ele escolheu (b) em 29/11/2026 (decisão 4), e o plano implementa na Task 7, com as escolhas do planejador sobre o token guardado, a sessão vencida e a corrida marcadas no Desenho, item 7. A ressalva antiga "a Apple recomenda usar só em casos raros" foi corrigida pela documentação atual: a página do iOS cita sair da conta como caso de uso; só a do macOS mantém a ressalva (verificação humana 7).

### Conferência independente de 29/11/2026 (veredito: pronto com correções)

Os oito itens procederam no código e foram aplicados. Nenhum ficou de fora. Registro do que foi conferido e dos ajustes:

- **Task 7, `testNextSignInAsksSystemForFreshTokenAndNeverResendsTheOldOne`.** Procede: `APIClient.createSession` dispara `onSessionEstablished` (`client/FridgeMagnet/Core/Networking/APIClient.swift:94`), que chega a `reregisterKnownDeviceTokenIfAny` (`client/FridgeMagnet/Core/Push/PushRegistrationService.swift:182-185`) antes de `resumeAfterSignIn()`, e o guard de estado da Task 7 barra o envio. Aplicado com os dois caminhos sugeridos, não só um: `resumePendingRegistrationIfNeeded()` e uma renovação com bearer velho (mesmo padrão de `testSessionRenewalTriggersNewDeviceRegistration`, `client/FridgeMagnetTests/PushRegistrationServiceTests.swift:218-233`), os dois logo depois de `resumeAfterSignIn()`, com `POST api/v1/devices` ainda igual a 1. A mensagem de `afterLogin` agora diz que vale pelo estado "conta fora do aparelho".
- **Task 9, grep do `.disabled`.** Procede: o teste só cobre a função pura. Grep acrescentado no Step 2 (`0`) e no Step 4 (`1`) e citado no Review Focus 10. Com o mesmo raciocínio, a Task 8 Step 4 ganhou o grep do `signOutConfirmation(isPresented: $isSignOutConfirmationPresented)` em `HouseholdView`.
- **Gatilho do desregistro na sessão vencida.** Procede: `doRefresh` chama `onSessionExpired` para qualquer resposta diferente de 200 (`APIClient.swift:526-532`); a falha de transporte não chega lá porque `transport.send` lança antes (`:525`). Escrito no Desenho item 7 (ii), no risco residual e no Review Focus 4, com a correção do gatilho fora do plano.
- **Tempo do novo registro depois do desregistro.** Procede: as páginas da Apple só garantem que o app pode se registrar de novo. Passos 1 e 7 da verificação humana ganharam o roteiro "fundo e volta, depois fechar e abrir" e o pedido de relatar qual resolveu; o risco residual ganhou a falta de documentação. O caso `.active` usado no roteiro é o `.onChange(of: scenePhase)` da Task 6, que só pede o token com a sessão em `.inHousehold`.
- **Comentários de `SessionStore.signOut` e `handleSessionExpired`.** Procede (Global Constraint "nada sobre a proteção do servidor nos comentários do cliente"). Trocados pela forma neutra pedida.
- **MARK e commit da Task 7.** Procede: a decisão 4 do arquivo de decisões é só "desregistrar o aparelho ao sair". MARK e commit agora separam a decisão do Joel das escolhas do planejador.
- **`testSignOutDeviceWithoutKnownTokenStillUnregisters` e o `UserDefaults` do app hospedeiro.** Procede: a classe só limpa no `tearDown` (`PushRegistrationServiceTests.swift:123-128`). Aplicado com ajuste: a linha de limpeza entrou no teste, como sugerido, e a classe ganhou um `setUp` igual ao `tearDown` já na Task 6. Motivo do ajuste: `testUndecidedPermissionNeitherRegistersNorPrompts` (Task 6) afirma `hasShownPrimer == false` e falha do mesmo jeito quando roda sozinho num Mac onde o app já mostrou o primer.
- **`testSignOutConfirmationBuilds`.** Procede: o teste não avalia `body`. Renomeado para `testSignOutConfirmationCompiles`, com comentário e Step 4 dizendo que é prova de compilação; a presença do botão fica com a verificação humana 1 e 6 (também anotado no Self-review).
