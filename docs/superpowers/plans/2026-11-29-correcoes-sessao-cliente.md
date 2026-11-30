# Sessão do cliente: renovação única e tokens de terceiros (A3, A4) Implementation Plan

> **Nota do orquestrador (29/11/2026) — vale sobre o que o plano disser em contrário.**
> Este é o plano 5 de 6 das correções do code review de 06/11/2026, na ordem: push-e-sessao,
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

**Goal:** Duas telas com o token de acesso vencido fazem uma renovação só, para o app inteiro; a sessão encerrada em qualquer tela leva ao login; e o login com Microsoft não deixa token da Microsoft guardado no aparelho.

**Architecture:** A renovação em voo e os dois avisos de sessão (encerrada e estabelecida) saem de cada `APIClient` e passam a morar num `actor SessionCoordinator` com uma instância do app (`SessionCoordinator.shared`), que todo `APIClient()` usa; os pontos de chamada das telas não mudam. O `SessionStore` registra o aviso de sessão encerrada ao hidratar (só a instância que o `RootView` guarda) e trata a sessão encerrada de forma idempotente. O login com Microsoft passa a usar o SDK atrás de um protocolo, esvazia o cache do MSAL antes e depois do fluxo e é testado com um dublê.

**Tech Stack:** Swift 6 (modo de linguagem 6, concorrência estrita), SwiftUI multiplataforma (iOS 18, macOS 26), MSAL para iOS/macOS (SPM, `from: "2.14.1"`; resolvido hoje em 2.17.1/2.18.1), XCTest, `Synchronization` (`Mutex`, só no teste), XcodeGen.

**Spec:** `docs/superpowers/specs/code-review-2026-11-06.md` (achados A3 e A4) e o relatório bruto `.backup/code-review-2026-11-06/M1-autenticacao.md` ("A renovação única só vale dentro de cada instância de `APIClient`..." e "O MSAL guarda os tokens da Microsoft no aparelho..."). Restrições R1, R3, R4 e R7 e itens F1-01, F1-03 e F1-04 em `docs/superpowers/specs/prompts-reescritos.md`. **Depende de** `docs/superpowers/plans/2026-11-29-correcoes-push-e-sessao.md` já executado por inteiro. A Task 2 abaixo parte do `SessionStore` como as Tasks 5 e 7 dele o deixam: `SessionStore.init(apiClient:notificationClearer:devicePush:)`, o `devicePush?.resumeAfterSignIn()` em `signIn`, o `handleSessionExpired` que chama `devicePush?.signOutDevice()` e `endLocalSession()`, o `RootView` passando `devicePush: pushRegistrationService`, e os falsos `FakeAccountNotificationClearer` e `FakeDevicePushSession` de `SessionStoreTests.swift`. A seção "Desenho" abaixo é a autoridade sobre as escolhas.

## Desenho

### Causa raiz confirmada no código (main `d6504f5`; `git diff --stat e702361 HEAD -- client/FridgeMagnet` sai vazio, então as linhas do relatório valem hoje)

**A3.**
- O estado da renovação é da instância: `client/FridgeMagnet/Core/Networking/APIClient.swift:49-51` (`refreshTask`, `onSessionExpired`, `onSessionEstablished`). `performRefresh` (`:503-517`) só junta as renovações de quem chama a **mesma** instância.
- O app tem 18 ocorrências de `APIClient()` em 16 arquivos de `client/FridgeMagnet` (busca `grep -rn "APIClient()" client/FridgeMagnet`): o `AppDelegate` (`FridgeMagnetApp.swift:21`), parâmetros padrão de view models e telas, e prévias. Cada uma tem sua renovação, mas todas leem e gravam o mesmo item do Keychain.
- O servidor é estrito: reapresentar um token de renovação já trocado revoga a família inteira (`backend/Sources/App/Identity/SessionService.swift:62-77`; teste `RefreshTokenTests.swift:222` `testReusedRefreshTokenRevokesFamily`). Duas instâncias que recebem 401 juntas executam `doRefresh` (`APIClient.swift:519-539`), as duas leem o Keychain antes de uma delas gravar e mandam o mesmo token: a segunda revoga a família.
- Só a instância do `AppDelegate` tem os avisos: `SessionStore.swift:18-28` registra o de sessão encerrada no cliente que `RootView.swift:44` passa (o do `AppDelegate`), e `PushRegistrationService.swift:103-108`, o de sessão estabelecida. Numa instância de tela, a renovação recusada apaga o Keychain (`APIClient.swift:530`) e chama um aviso nulo (`:531`): o `SessionStore` continua em `.inHousehold`, sem sessão, e as telas dão erro até o app ser reaberto. A renovação que dá certo numa tela também não reenvia o aparelho, contra "registrado a cada login e renovação" (F1-04).
- O caminho sem sessão no Keychain lança `.sessionExpired` sem avisar ninguém (`APIClient.swift:520-522`), e `SessionStore.resolveHouseholdState` engole esse erro supondo que o aviso já veio (`SessionStore.swift:90-93`).
- `KeychainTokenStore.read()` devolve `nil` para qualquer status diferente de sucesso (`KeychainTokenStore.swift:53-54`): "não há item" (`errSecItemNotFound`) e "não deu para ler agora" (por exemplo `errSecInteractionNotAllowed`, item `AfterFirstUnlock` lido antes do primeiro desbloqueio depois de ligar o aparelho, `:41`) saem iguais. Hoje isso só faz a requisição falhar; se o caminho sem sessão passar a avisar, o segundo caso encerraria a sessão (desregistrar o aparelho, limpar lembretes) com a sessão ainda guardada.
- O aviso de sessão estabelecida roda hoje dentro da tarefa solta da renovação (`APIClient.swift:507`, `:537`), que não herda o cancelamento de quem pediu. O reenvio do aparelho que ele dispara faz até três tentativas com espera crescente (`PushRegistrationService.swift`, `performRegistration`), e a espera real ignora cancelamento (`RealPushBackoffSleeper`, `try? Task.sleep`): se o aviso rodasse no contexto de uma tela que o SwiftUI cancela, as três tentativas falhariam em milissegundos.
- O teste `client/FridgeMagnetTests/APIClientRefreshTests.swift:133-154` usa uma instância só e um `FakeTransport` que aceita o mesmo token de renovação quantas vezes vier (`:41-54`): passa com o defeito.
- Causa vizinha, no mesmo caminho: `SessionStore.init` registra o aviso num `Task` disparado no próprio `init` (`SessionStore.swift:24-28`). `RootView.init` cria um `SessionStore` a cada reconstrução da raiz e o `@State` guarda só o primeiro; qualquer instância descartada pode sobrescrever o aviso com um dono que já não existe. O mesmo bloco gera, no Swift 6.4 do Xcode desta máquina, o aviso de compilador "'weak' ownership of capture 'self' differs from implicitly-captured strong reference in outer scope" (reproduzido num rascunho fora do repositório com `swiftc -swift-version 6 -typecheck`).

**A4.**
- `client/FridgeMagnet/Core/Auth/MicrosoftSignInService.swift:86-105`: o comentário de `mapResult` promete `removeAccount(_:)`, mas o código só lê `result.idToken` e `result.account.username`; nenhum arquivo do cliente remove conta do MSAL (busca). O Google limpa (`GoogleSignInService.swift:106`, `GIDSignIn.sharedInstance.signOut()`).
- O MSAL grava id_token, token de acesso e token de renovação da Microsoft no Keychain do aparelho. O `client/project.yml:127-130` declara só o grupo do próprio app (`$(AppIdentifierPrefix)com.fridgemagnet.app`), com o comentário de que o cache do MSAL precisa dele. Mas o código não fixa `cacheConfig.keychainSharingGroup` (busca por `cacheConfig` e `keychainSharingGroup` em `client/` não acha nada), e pelo `MSALCacheConfig.h` do pacote resolvido (linhas 44 e 52) o grupo padrão do cache é `com.microsoft.adalcache` no iOS e `com.microsoft.identity.universalstorage` no macOS, que precisa estar declarado nos entitlements e não está. Então não está provado que o cache usa o grupo declarado: `allAccounts()` pode falhar hoje, e o `try?` do esvaziamento engole a falha em silêncio. Se um dia o grupo padrão, que é compartilhado, for declarado, a limpeza pode alcançar contas de outros apps do mesmo time. Pergunta aberta 3 e verificação humana 4.
- Não há costura de teste: a `MSALPublicClientApplication` nasce dentro de `signIn()` (`:54-61`), e `MSALAccount` não tem `init` público (`MSALAccount.h:123` e `:129`, `NS_UNAVAILABLE`, no pacote resolvido). Por isso o dublê fica atrás de um protocolo que não expõe tipos do SDK.
- Inativo hoje: sem `MicrosoftClientID` o serviço devolve `.configurationFailure` (standby de OAuth, F1-01).

### Correção escolhida

1. **A3, coordenador compartilhado** (decisão do planejador). Arquivo novo `client/FridgeMagnet/Core/Networking/SessionCoordinator.swift` com `actor SessionCoordinator` e `static let shared`. Ele guarda a renovação em voo e os dois avisos. `APIClient` perde esse estado e ganha `nonisolated let session: SessionCoordinator`:
   - `init()`, que o app usa em todo lugar, aponta para `.shared`;
   - `init(transport:baseURL:session:)` tem padrão `SessionCoordinator()` novo, para os testes: um teste nunca renova nem avisa pelo coordenador do app que hospeda a suíte, e os mais de cem `APIClient(transport:baseURL:)` dos testes não mudam;
   - nenhum ponto de chamada de tela muda (as telas estão sendo reescritas agora pela migração para o Material). A Task 1 confere por busca que nenhum código do app monta `APIClient(transport:`.
2. **Renovação no coordenador.** A tarefa única lê a sessão guardada, pede a renovação pelo `APIClient` que a criou (`requestRefresh`, só o pedido HTTP, devolvendo `.renewed(TokenPair)` ou `.rejected`) e grava ou apaga o par. A leitura usa `KeychainTokenStore.load()`, novo, que separa três casos: `.found(TokenPair)`, `.absent` (não há item, ou o item não decodifica mais) e `.unavailable` (qualquer outro status: o Keychain não pôde ser lido agora). `read()` passa a ser `load()` reduzido a "achou ou não", com o mesmo comportamento de hoje para quem já o usa. O coordenador recebe a leitura por parâmetro do `init` (padrão `KeychainTokenStore.load`), só para o teste simular o Keychain travado. Os quatro desfechos:
   - sem sessão guardada (`.absent`): aviso de sessão encerrada e `.sessionExpired`, sem chamar o servidor (fecha o caminho mudo de hoje);
   - Keychain ilegível agora (`.unavailable`): lança o erro novo `APIClientError.sessionUnavailable`, sem aviso, sem apagar nada e sem chamar o servidor. A sessão pode estar intacta; a requisição falha como uma falha de rede e a próxima tentativa lê de novo;
   - recusada: apaga o Keychain, avisa e lança `.sessionExpired`;
   - renovada: grava e devolve.
   Qualquer status diferente de 200 continua sendo "recusada", como hoje (o M7 fica fora). Nenhum código de `client/FridgeMagnet` faz `switch` em `APIClientError` (busca `grep -rn "case .sessionExpired" client/FridgeMagnet` vazia), então o caso novo cai nos `catch` genéricos das telas.
3. **Aviso de sessão estabelecida depois de soltar a renovação, numa tarefa própria, um por vez** (decisão do planejador).
   - Quem criou a renovação aguarda o aviso depois de limpar `refreshTask`; quem só esperou a renovação de outro não aguarda. Hoje o aviso roda dentro da renovação. Com o coordenador compartilhado, um 401 dentro do reenvio do aparelho esperaria a própria renovação para sempre e travaria todas as telas. Também não prende as outras telas no reenvio do aparelho (até cerca de 10 s com espera crescente, achado M4).
   - O aviso roda numa tarefa própria (`Task { await handler() }`) e quem criou a renovação só espera por ela (`await notify.value`). Uma tarefa não estruturada não herda o cancelamento de quem a cria: se a tela que disparou a renovação sumir e o SwiftUI cancelar o `.task` dela, o reenvio do aparelho continua (F1-04). Esperar pela tarefa mantém o tempo de `testSessionRenewalTriggersNewDeviceRegistration`: quem cria a renovação ainda termina depois do reenvio.
   - Trava de reentrada (`isNotifyingEstablished`): enquanto um aviso roda, outro não começa. Sem ela, um `/devices` que responde 401 mesmo com o token recém-renovado dispararia outra renovação, que dispararia outro reenvio, sem fim, girando tokens no servidor e prendendo a tela. Com ela, a renovação de dentro do reenvio só renova e devolve o par; a retentativa única de `send` (T-05-05) e as três tentativas de `performRegistration` limitam o total.
   - A trava vale também para o aviso do login (`sessionEstablished()`, chamado por `createSession`). Consequência aceita: renovação ou login que termina enquanto um reenvio já está em andamento não pede outro, porque o aparelho já está sendo reenviado. Depois de sair da conta, o token guardado some (`signOutDevice()` do plano push-e-sessao), e a conta nova registra o aparelho pelo caminho da Task 6 daquele plano (`refreshRemoteRegistration()` ao chegar a `.inHousehold`), não por este aviso.
4. **`SessionStore`** (decisão do planejador): o registro do aviso sai do `init` e vai para o começo de `hydrate()`, que só a instância guardada pelo `@State` do `RootView` executa (no `.task`). O `catch APIClientError.sessionExpired` de `resolveHouseholdState` passa a levar a `.signedOut` quando o aviso não levou, sem repetir quando já levou. Depois da Task 7 do plano push-e-sessao, `handleSessionExpired` também desregistra o aparelho (`devicePush?.signOutDevice()`): a condição `state != .signedOut` garante que isso acontece uma vez só, porque o aviso que já rodou deixou `.signedOut`. Um `catch APIClientError.sessionUnavailable` novo não muda o estado (a sessão continua guardada; nada prova que a casa mudou). Some também o aviso de compilador do `init`. Os parâmetros e as atribuições do `init` ficam como a Task 7 do plano push-e-sessao deixou: a Task 2 só remove o registro do aviso.
5. **A4, SDK atrás de protocolo** (decisão do planejador):
   - `protocol MicrosoftIdentityClient` com `acquireIdentity()` e `removeAllCachedAccounts()`, e `MicrosoftSignInService(makeClient:)`, com padrão `MSALIdentityClient.make`;
   - `signIn()` esvazia o cache antes de abrir o fluxo (sobra de quem entrou antes no aparelho não aparece no seletor) e depois de qualquer resultado, inclusive cancelado;
   - falha ao esvaziar não bloqueia o login, porque o token já está no cache e recusar o login não o apaga; a próxima tentativa esvazia de novo;
   - o adaptador real apaga toda conta de `allAccounts()`: o app nunca usa o cache do MSAL, então tudo o que estiver lá é sobra. O alcance dessa limpeza depende do grupo de Keychain do cache (causa raiz do A4, acima): com o grupo próprio do app, alcança só este app; com o grupo padrão compartilhado do MSAL, pode alcançar contas de outros apps do mesmo time. Este plano não fixa `config.cacheConfig.keychainSharingGroup`: é a pergunta aberta 3, do Joel.

### Alternativas descartadas

- **Uma instância única de `APIClient` injetada pelo ambiente em todos os view models** (sugestão do revisor). Mexe em 16 arquivos, quase todos em `client/FridgeMagnet/Features/`, que a migração para o Material está reescrevendo agora. Além disso, qualquer `= APIClient()` que sobrasse como parâmetro padrão recriaria o defeito em silêncio.
- **`APIClient.shared` trocando cada `APIClient()`:** a mesma troca nos arquivos de tela, sem ganho sobre o coordenador.
- **`SessionCoordinator` como padrão também no `init(transport:baseURL:)` dos testes:** os testes passariam a dividir os avisos com o app hospedeiro da suíte, que registra os dele no coordenador do app ao abrir.
- **Aviso de sessão estabelecida sem `await` nenhum (resolver o M4 inteiro):** quebra o tempo de `testSessionRenewalTriggersNewDeviceRegistration` e é outro achado.
- **Aviso de sessão estabelecida direto no contexto de quem criou a renovação (`await onSessionEstablished?()`):** herda o cancelamento da tela e perde o reenvio do aparelho quando a tela some; sem trava, entra em laço quando `/devices` responde 401.
- **Keychain ilegível tratado como "sem sessão":** encerraria a sessão (desregistro do aparelho, lembretes apagados) com a sessão válida guardada, só porque o aparelho ainda não foi desbloqueado depois de ligar.
- **Fixar `keychainSharingGroup` no adaptador do MSAL agora:** muda onde o MSAL grava e pede conferência com conta real e build assinado; a escolha do grupo é do Joel (pergunta aberta 3).
- **Remover só `result.account` no MSAL:** não alcança sobra de login anterior, e `MSALAccount` não se constrói em teste.
- **Recusar o login quando a remoção falha:** não apaga nada e só impede a pessoa de entrar.
- **`prefersEphemeralWebBrowserSession = true`:** muda a experiência (senha a cada login) e trata o cookie da página da Microsoft, não o cache de tokens do app. Fica como pergunta aberta 1.

### Risco residual aceito (para o Joel decidir se quer tratar depois)

- **Reenvio do aparelho em toda renovação, de qualquer tela.** É o que F1-04 pede; quem criou a renovação espera o reenvio, como o cliente do `AppDelegate` já esperava. Se o envio estiver falhando, essa tela espera as três tentativas (achado M4, fora deste plano).
- **Requisição em voo de uma conta repetida com a sessão de outra (pré-existente, não piora).** Se a pessoa sai e outra entra enquanto uma requisição antiga ainda está a caminho e volta com 401, a renovação usa o par que estiver no Keychain, que já é da conta nova, e a requisição antiga é repetida com ele. O servidor autoriza como a conta nova, na casa dela. Pergunta aberta 2.
- **Gravação e remoção do par no Keychain fora do coordenador (pré-existente; M3 e M8 fora do escopo).** O coordenador é o dono da renovação e dos avisos, não de toda escrita da sessão: `APIClient.createSession` grava o par do login e `APIClient.logout` apaga o Keychain direto, fora da serialização do coordenador. Dois casos:
  - saída da conta durante uma renovação em voo: o logout apaga o Keychain, e a resposta 200 da renovação grava um par novo depois. O aparelho volta a ter sessão depois de a pessoa sair, e a próxima abertura entra direto;
  - renovação recusada que chega depois de um login novo: a renovação apaga o par da conta nova e avisa, e a conta nova vai para o login.
  Antes do plano, os dois casos já existiam dentro de cada `APIClient`; o plano não os cria nem os piora (no segundo, a tela agora vai para o login em vez de ficar em erro). Pergunta aberta 2.
- **Várias janelas no macOS (pré-existente).** O `WindowGroup` de `FridgeMagnetApp.swift:170` permite abrir mais de uma janela no macOS. Cada janela cria um `RootView` com o próprio `SessionStore`, que hidrata e toma o aviso de sessão encerrada do coordenador: só a última janela recebe o fim da sessão. Se ela for fechada, o aviso fica sem dono (`self` fraco), e as outras janelas continuam em `.inHousehold`, com erro, contra a promessa "a sessão encerrada em qualquer tela leva ao login". Pergunta aberta 4.
  **Atualização da execução (correção da revisão da Task 2):** tirar "Nova Janela" do menu Arquivo (commit anterior do ramo, verificação visual 1.4 do Material) não bastava. Um link `fridgemagnet://` com o app aberto abria outra janela (reproduzido em teste hospedado no Mac), e as abas de janela davam outro caminho, pelo botão "+". Os dois foram fechados em `FridgeMagnetApp.swift`: `handlesExternalEvents(preferring: ["*"], allowing: ["*"])` no conteúdo da cena e `NSWindow.allowsAutomaticWindowTabbing = false` no `applicationWillFinishLaunching`. Teste: `AppSingleWindowTests`. Com isso o risco fica limitado a caminhos não conhecidos para uma segunda janela, conferidos no passo 6 da verificação humana.
- **Keychain ilegível na abertura do app (pré-existente).** `hydrate()` continua usando `KeychainTokenStore.read() != nil`: se o Keychain não puder ser lido na abertura, o app mostra a tela de entrar, sem apagar nada. A próxima abertura com o Keychain legível entra direto. O plano só impede que esse caso encerre a sessão a partir de uma tela.
- **Reenvio do aparelho que não se repete enquanto outro está em andamento.** Efeito da trava de reentrada (Desenho, item 3): uma segunda renovação, de qualquer tela, durante os até cerca de 10 s de um reenvio, não dispara outro reenvio.

### Perguntas abertas para o Joel

1. **Sessão da página da Microsoft no aparelho.** O cache de tokens do app fica vazio com este plano, mas a página de login da Microsoft guarda o cookie dela no navegador do sistema; num aparelho dividido, a próxima pessoa pode ver a conta anterior já escolhida na página. Ligar `prefersEphemeralWebBrowserSession` resolve isso e obriga a digitar a senha a cada login. Ligar (e no Google também), ou manter?
2. **Sessão que muda no meio de uma requisição** (dois riscos residuais acima: requisição antiga repetida com a conta nova, e Keychain gravado ou apagado fora do coordenador). Tratar ou manter, dado que exige sair (e às vezes entrar com outra conta) no meio de uma requisição? Se tratar, o caminho é o coordenador gravar e apagar o par só se o Keychain ainda tiver o token que a renovação apresentou (comparar antes de gravar ou apagar), com `createSession` e `logout` passando pelo coordenador e o `logout` esperando a renovação em voo.
3. **Grupo de Keychain do cache do MSAL.** Hoje o código não fixa o grupo, e o padrão do MSAL não está nos entitlements (Desenho, A4). O adaptador deve fixar `config.cacheConfig.keychainSharingGroup` no grupo próprio do app? O `MSALCacheConfig.h` (linha 46) orienta usar o identificador do pacote do app para desligar o compartilhamento. Isso restringe a limpeza a este app, mas muda onde o MSAL grava e precisa de conferência com conta real (verificação humana 3 e 4).
4. **Várias janelas no macOS** (risco residual acima): limitar o app a uma janela no macOS, ou trocar o aviso de sessão encerrada por uma lista de assinantes fracos, um por janela? Na execução, o app ficou com uma janela só, em linha com a escolha de janela única que já estava no ramo (verificação visual 1.4 do Material). Se o Joel quiser várias janelas, o caminho é a lista de assinantes, e as duas travas novas de `FridgeMagnetApp.swift` saem.

### Observação sobre o plano anterior

O plano `2026-11-29-correcoes-push-e-sessao.md` pede, no fim de cada tarefa de cliente, nenhum aviso de compilador em `SessionStore.swift`, mas mantém o `Task` do `init`, que já gera o aviso de captura de `self` citado acima. Se o executor daquele plano tiver parado nisso, a Task 2 deste plano remove a causa; a checagem de avisos deste plano compara antes e depois, em vez de exigir zero. O aviso aparece de fato quando o arquivo é compilado: os logs de build de macOS desta máquina de 29/11/2026 mostram `SessionStore.swift:25:59: warning: 'weak' ownership of capture 'self' differs from implicitly-captured strong reference in outer scope` e `MicrosoftSignInService.swift:74:33: warning: no 'async' operations occur within 'await' expression`. A checagem do plano anterior, se rodou em build incremental, pode não ter visto o primeiro.

---

## Global Constraints

- **O cliente nunca é confiável.** Toda autorização e toda regra ficam no backend, com RLS por `household_id`; casa, papel e usuário vêm do token verificado e do banco, nunca do corpo. Este plano não move nenhuma decisão para o cliente: o coordenador só decide quando renovar e quando ir para o login. Nenhum segredo, client ID, nome de tabela, policy ou detalhe de como a proteção do servidor funciona entra no código ou nos comentários do cliente.
- **Validação no servidor em toda escrita.** Este plano não cria rota nem escrita nova; o backend fica intocado.
- **Nenhum dado sensível em log:** nem token de acesso, nem de renovação, nem id_token, nem nome de conta da Microsoft. Nenhuma linha de log nova neste plano.
- **Tokens de terceiros nunca ficam no aparelho (R3, T04):** o id_token da Microsoft é usado uma vez na troca por sessão e o cache do MSAL é esvaziado (Task 3).
- **Migração nova nunca edita migração já aplicada.** Este plano não tem migração.
- **Commits** em português no formato do histórico: título `tipo(escopo): resumo`; linha em branco; `Em linguagem simples: <frase sem jargão, sem nome de arquivo, de função ou sigla sem explicação>`; linha em branco; detalhes técnicos; por último as linhas de autoria que o harness da sessão executora indicar. Os heredocs terminam com o marcador `<linha Co-Authored-By indicada pelo harness da sessão executora>`: **troque o marcador pela linha real antes de rodar o `git commit`**; nunca commite o marcador. Só os arquivos da tarefa. Push só com pedido do Joel.
- **Execução** no mesmo worktree em que o plano `2026-11-29-correcoes-push-e-sessao.md` foi executado (ou num novo, criado com `superpowers:using-git-worktrees` a partir do ramo dele), nunca na `main`. Antes do primeiro `xcodegen`: `[ -f client/Local.xcconfig ] || cp "$(git worktree list --porcelain | sed -n '1s/^worktree //p')/client/Local.xcconfig" client/Local.xcconfig` (cópia sem abrir; o arquivo é ignorado pelo git). Não ler `.env*`, `*.p8`, `*.pem`, `*.key` nem `client/Local.xcconfig`.
- **Testes do backend:** `cd backend && swift test` com Postgres local em `127.0.0.1:5432` e `FRIDGEMAGNET_APP_PASSWORD` e `FRIDGEMAGNET_OWNER_PASSWORD` no ambiente. Este plano não muda o backend; a suíte roda uma vez no fim (seção "Fim do plano").
- **Testes do cliente:** `xcodegen generate --spec client/project.yml` e depois `xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO`. Filtro: acrescentar `-only-testing:FridgeMagnetTests/<Classe>`. Sucesso: a linha `** TEST SUCCEEDED **`.
- **Nenhum aviso novo de compilador (R4).** Cada tarefa grava os avisos dos arquivos dela antes de mexer e compara depois, sem número de linha. **A comparação só enxerga arquivo recompilado** (o mesmo defeito que o commit `a122d13` corrigiu no plano do Material): num build incremental, um arquivo sem mudança não é recompilado e o aviso dele some do log. A linha de base de cada tarefa viria logo depois do build da tarefa anterior, com `SessionStore.swift` e `MicrosoftSignInService.swift` sem os avisos que já têm; depois da edição eles recompilam e os avisos antigos sairiam como novos. Por isso os dois `xcodebuild` da checagem rodam **do zero**, numa pasta de build nova (`-derivedDataPath`) apagada no fim. A pasta nova baixa de novo os pacotes Swift (MSAL, Google): precisa de rede e leva mais tempo. Antes, no Step 0 de cada tarefa (com `<ARQS>` = a lista da tarefa, por exemplo `SessionCoordinator|APIClient`):
  `D="$(mktemp -d)"; xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' -derivedDataPath "$D" test CODE_SIGNING_ALLOWED=NO > "${TMPDIR:-/tmp}/fm-antes.log" 2>&1; rm -rf "$D"; grep -E '\*\* TEST (SUCCEEDED|FAILED) \*\*' "${TMPDIR:-/tmp}/fm-antes.log"; grep -oE 'SwiftCompile normal arm64 /[^ ]*/(<ARQS>)\.swift' "${TMPDIR:-/tmp}/fm-antes.log" | sed -E 's#^.*/##' | sort -u; echo "fim-compilados"; grep -E '/(<ARQS>)\.swift:[0-9]+:[0-9]+: warning' "${TMPDIR:-/tmp}/fm-antes.log" | sed -E 's#^.*/##; s/:[0-9]+:[0-9]+:/:/' | sort -u > "${TMPDIR:-/tmp}/fm-avisos-antes.txt"; cat "${TMPDIR:-/tmp}/fm-avisos-antes.txt"; echo "fim-avisos-antes"`
  Esperado: `** TEST SUCCEEDED **`; antes de `fim-compilados`, o nome de cada arquivo da tarefa que já existe (prova de que ele foi compilado nesta rodada); e, antes de `fim-avisos-antes`, os avisos sabidos que o Step 0 da tarefa cita. Se um arquivo existente ou um aviso sabido faltar, a linha de base não vale: pare e relate.
  Depois, a mesma linha com `fm-depois.log`, `fm-avisos-depois.txt` e `fim-avisos-depois`, seguida de `comm -13 "${TMPDIR:-/tmp}/fm-avisos-antes.txt" "${TMPDIR:-/tmp}/fm-avisos-depois.txt" | wc -l`. Esperado: todos os arquivos da tarefa antes de `fim-compilados` (agora também os criados) e `0` no fim.
- **Nenhum teste faz requisição por `APIClient()` nem por `SessionCoordinator.shared`:** o app hospedeiro da suíte registra os avisos dele no coordenador do app ao abrir. Testes sempre usam `APIClient(transport:baseURL:)` (coordenador próprio) ou passam um `SessionCoordinator()` criado no teste.
- **Telas em reescrita.** `client/FridgeMagnet/Features/**` está sendo reescrito pela migração para o Material. Este plano não edita nenhum arquivo de lá. Toda conferência de ponto de chamada é por busca na hora (`grep`), nunca por número de linha.
- **Verificação que depende de aparelho físico, conta Apple, conta Microsoft real, segunda conta da família ou build assinado é do Joel** (R7): entra na seção "Verificação humana", com passo a passo, e nunca é marcada como feita por quem executa.
- **Fora do escopo deste plano** (outros grupos): qualquer status diferente de 200 na renovação apagar a sessão (M7), resposta de renovação perdida (M8), reenvio do aparelho dentro do login (M4), membro removido voltar ao gate na hora (M12), SDK chamado fora da thread principal (M6), logout que não revoga a família (M3).

## Review Focus

1. **Duas telas com o token vencido ao mesmo tempo.** Uma renovação só, o servidor nunca vê o mesmo token de renovação duas vezes e a pessoa continua dentro. Teste: Task 1 `testTwoScreensWithExpiredAccessTokenShareOneRenewal`. Controle que prova que o servidor falso enxerga o defeito: `testScreensWithSeparateCoordinatorsRenewTwiceAndTheServerEndsTheSession`.
2. **Sessão encerrada numa tela que não é a do `SessionStore`.** O app vai para o login, e as notificações locais são limpas e o aparelho é desregistrado uma vez só. Testes: Task 1 `testRejectedRenewalOnAnyScreenReachesTheOneSessionEndedHandler`; Task 2 `testSessionEndedOnAnotherScreenTakesTheAppToLogin` e `testHydrateWithEndedSessionSignsOutAndClearsOnce`. Sem aviso registrado, o `catch` leva ao login: Task 2 `testSessionEndingWithoutRegisteredHandlerStillGoesToLogin`.
3. **Sessão já apagada com requisição em voo** (saída da conta, ou outra tela viu a sessão acabar). Avisa e vai para o login sem chamar o servidor. Testes: Task 1 `testRenewalWithoutStoredSessionSignalsSessionEndedWithoutCallingServer`; Task 2 `testSessionAlreadyGoneOnAnotherScreenTakesTheAppToLoginWithoutCallingServer`. **Keychain ilegível não é sessão encerrada:** nem aviso, nem desregistro, nem chamada ao servidor. Testes: Task 1 `testUnreadableKeychainFailsTheRequestWithoutEndingTheSession`; Task 2 `testUnreadableKeychainKeepsTheAppSignedIn`.
4. **Quem recebe os avisos.** Um `SessionStore` descartado pela reconstrução da raiz não rouba o aviso, e os testes nunca tocam o coordenador do app. Testes: Task 2 `testSessionStoreThatNeverHydratesDoesNotTakeOverTheSessionHandler`; Task 1 `testAppClientsShareOneCoordinatorAndInjectedClientsDoNot`. Várias janelas no macOS: o app fica com uma janela só, também por link externo e por abas (`AppSingleWindowTests`; risco residual, pergunta aberta 4 e verificação humana 6).
5. **Reenvio do aparelho depois da renovação.** Continua quando a tela que criou a renovação é cancelada, e um 401 dentro do próprio reenvio não trava as telas nem entra em laço de renovações. Testes: Task 1 `testCancelledScreenDoesNotCancelTheDeviceResend` e `testRenewalInsideTheDeviceResendNeitherHangsNorLoops` (este também prova a ordem `refreshTask = nil` antes do aviso: na ordem inversa ele estoura o tempo limite).
6. **Login com Microsoft cancelado, com conta sobrando no aparelho ou com falha ao limpar o cache.** O cache fica vazio nos dois primeiros casos; no terceiro, o login segue e a limpeza é tentada antes e depois. Testes: Task 3 `testCancelledSignInAlsoLeavesCacheEmpty`, `testAccountLeftOnDeviceIsRemovedBeforeTheFlowOpens` e `testCacheRemovalFailureDoesNotBlockSignIn`.

Também para o revisor conferir no código, sem teste automático:
- `grep -rn "APIClient(transport" client/FridgeMagnet` não acha nada: nenhum código do app usa um coordenador próprio.
- `MSALIdentityClient.removeAllCachedAccounts()` alcança as contas do grupo de Keychain que o MSAL usa, e o código não fixa esse grupo (pergunta aberta 3; conferência com conta real no passo 4 da verificação humana).

---

## Mapa de arquivos

```text
client/FridgeMagnet/Core/Networking/SessionCoordinator.swift     Task 1 (cria)
client/FridgeMagnet/Core/Networking/APIClient.swift              Task 1
client/FridgeMagnet/Core/Auth/KeychainTokenStore.swift           Task 1 (`StoredSession` e `load()`)
client/FridgeMagnet/FridgeMagnetApp.swift                        Task 1 (só o comentário do AppDelegate), Task 2 (correção da revisão: janela única)
client/FridgeMagnetTests/AppSingleWindowTests.swift              Task 2 (correção da revisão, cria)
client/FridgeMagnet/Core/Push/PushRegistrationService.swift      Task 1 (comentários de `apiClient` e de `reregisterKnownDeviceTokenIfAny`), Task 2 (comentário do `init`)
client/FridgeMagnetTests/SessionCoordinatorTests.swift           Task 1 (cria), Task 2 (segunda classe)
client/FridgeMagnet/Core/Auth/SessionStore.swift                 Task 2
client/FridgeMagnet/Core/Auth/MicrosoftSignInService.swift       Task 3
client/FridgeMagnetTests/MicrosoftSignInServiceTests.swift       Task 3 (cria)
```

## Ordem

| Task | Achado | Depende de |
|---|---|---|
| 1 Coordenador de sessão compartilhado | A3 | plano push-e-sessao executado |
| 2 `SessionStore` recebe o aviso ao hidratar | A3 | 1, e as Tasks 5 e 7 do plano push-e-sessao |
| 3 Login com Microsoft sem cache no aparelho | A4 | — (sequencial por ser o mesmo alvo de teste) |

---

### Task 1: Coordenador de sessão compartilhado (A3)

**Files:**
- Create: `client/FridgeMagnet/Core/Networking/SessionCoordinator.swift`
- Modify: `client/FridgeMagnet/Core/Networking/APIClient.swift`: o comentário de documentação do `actor APIClient`, o `enum APIClientError` (um caso novo), as propriedades, o `init`, `setSessionExpiredHandler`, `setSessionEstablishedHandler`, a linha `await onSessionEstablished?()` de `createSession` e a seção `// MARK: - Núcleo` (`send`, `performRefresh`, `doRefresh`). `logout`, como o plano push-e-sessao deixou, não muda.
- Modify: `client/FridgeMagnet/Core/Auth/KeychainTokenStore.swift`: `read()` e o comentário dele; tipo e função novos logo acima.
- Modify: `client/FridgeMagnet/FridgeMagnetApp.swift`: só o bloco `///` logo acima de `@MainActor final class AppDelegate`.
- Modify: `client/FridgeMagnet/Core/Push/PushRegistrationService.swift`: só o bloco `///` logo acima de `let apiClient: APIClient` e o bloco `///` logo acima de `private func reregisterKnownDeviceTokenIfAny()`.
- Test: `client/FridgeMagnetTests/SessionCoordinatorTests.swift`

**Interfaces:**
- Consumes: `KeychainTokenStore.save(_:)/delete()`, `TokenPair` (`Equatable`), `APIClientError.sessionExpired`, `RefreshRequest`, `SessionResponse`, `HouseholdDTO`, `UserDTO(id:)`, `APIClient.send(path:method:body:requiresAuth:)` (interno, já usado por `APIClientRefreshTests`); nos testes, `Flag` (actor de `APIClientRefreshTests.swift`) e `ServerWire.encoder`.
- Produces:
  - `KeychainTokenStore.StoredSession: Sendable, Equatable { case found(TokenPair); case absent; case unavailable }` e `static func load() -> StoredSession`; `read()` com a mesma assinatura e o mesmo resultado de hoje.
  - `APIClientError.sessionUnavailable`.
  - `actor SessionCoordinator` com `static let shared`, `init(loadSession: @escaping @Sendable () -> KeychainTokenStore.StoredSession = { KeychainTokenStore.load() })`, `enum RefreshOutcome: Sendable { case renewed(TokenPair); case rejected }`, `func setSessionExpiredHandler(_: @escaping @Sendable () async -> Void)`, `func setSessionEstablishedHandler(_: @escaping @Sendable () async -> Void)`, `func sessionEstablished() async`, `func refresh(using: @escaping @Sendable (_ refreshToken: String) async throws -> RefreshOutcome) async throws -> TokenPair`.
  - `APIClient`: `nonisolated let session: SessionCoordinator`; `init()` (coordenador do app); `init(transport: APIClientTransport, baseURL: URL, session: SessionCoordinator = SessionCoordinator())`; `nonisolated func setSessionExpiredHandler(_:) async` e `nonisolated func setSessionEstablishedHandler(_:) async`, que repassam ao coordenador (quem chama continua usando `await`).
  - No arquivo de teste, `private actor RotatingRefreshTransport` e `private final class LockableKeychain` (a Task 2 reusa os dois).

- [ ] **Step 0: Linha de base**

Rode a linha "antes" da Global Constraint de avisos com `<ARQS>` = `SessionCoordinator|APIClient|KeychainTokenStore|PushRegistrationService|FridgeMagnetApp|SessionCoordinatorTests`.
Expected: `** TEST SUCCEEDED **` (a suíte do ramo está verde antes de começar; se não estiver, pare e relate); antes de `fim-compilados`, `APIClient.swift`, `FridgeMagnetApp.swift`, `KeychainTokenStore.swift` e `PushRegistrationService.swift`. Nenhum aviso sabido nesses arquivos: a lista de avisos pode vir vazia. Como prova extra de que houve compilação do zero, `grep -c "MicrosoftSignInService.swift:[0-9]*:[0-9]*: warning: no 'async' operations" "${TMPDIR:-/tmp}/fm-antes.log"` dá pelo menos `1`. Se der `0`, confira com `grep -n "await MSALWebviewParameters" client/FridgeMagnet/Core/Auth/MicrosoftSignInService.swift`: se a linha existir, a compilação não foi do zero, e a linha de base não vale.

- [ ] **Step 1: Escrever os testes que falham**

`client/FridgeMagnetTests/SessionCoordinatorTests.swift`:

```swift
import XCTest
import Synchronization
import FridgeMagnetShared
@testable import FridgeMagnet

/// Servidor falso com a regra real do token de renovação: cada um vale uma vez; reapresentar
/// um já trocado encerra a sessão inteira, e daí em diante nenhum token dela vale. O
/// `FakeTransport` de `APIClientRefreshTests` aceita o mesmo token de renovação quantas vezes
/// vier e por isso não enxerga o defeito de duas renovações em paralelo. Token de acesso já
/// emitido continua valendo até a sessão acabar, como o token de acesso do servidor, que só
/// vence pelo prazo.
///
/// `hold` segura a resposta da renovação: até N recusas de token de acesso vencido (as duas
/// telas já bateram no 401) ou até N pedidos de renovação (as duas renovações já chegaram).
/// `alwaysUnauthorizedPathSuffix` faz uma rota responder 401 mesmo com token válido (por
/// exemplo, o `/devices` do reenvio do aparelho), sem contar como recusa de token vencido.
private actor RotatingRefreshTransport: APIClientTransport {
    enum RefreshHold: Sendable {
        case immediately
        case untilStaleRejections(Int)
        case untilRefreshRequests(Int)
    }

    private var validRefreshToken: String
    private var acceptedAccessTokens: Set<String>
    private var generation = 0
    private let hold: RefreshHold
    private let alwaysUnauthorizedPathSuffix: String?
    private var heldRefreshes: [CheckedContinuation<Void, Never>] = []

    private(set) var refreshCallCount = 0
    private(set) var staleRejections = 0
    private(set) var sessionEnded = false

    init(
        validRefreshToken: String,
        acceptedAccessToken: String = "access-0",
        hold: RefreshHold = .immediately,
        alwaysUnauthorizedPathSuffix: String? = nil
    ) {
        self.validRefreshToken = validRefreshToken
        self.acceptedAccessTokens = [acceptedAccessToken]
        self.hold = hold
        self.alwaysUnauthorizedPathSuffix = alwaysUnauthorizedPathSuffix
    }

    /// A sessão acabou no servidor (por exemplo, revogada em outro lugar).
    func endSession() {
        sessionEnded = true
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = request.url!

        if url.path.hasSuffix("auth/refresh") {
            refreshCallCount += 1
            let presented = try JSONDecoder().decode(RefreshRequest.self, from: request.httpBody ?? Data()).refreshToken
            if holdIsReleased {
                releaseHeldRefreshes()
            } else {
                await withCheckedContinuation { heldRefreshes.append($0) }
            }
            guard !sessionEnded, presented == validRefreshToken else {
                // Token já trocado (ou sessão já encerrada): como o servidor, encerra tudo.
                sessionEnded = true
                return (Data(), Self.response(url, 401))
            }
            generation += 1
            validRefreshToken = "refresh-\(generation)"
            let newAccessToken = "access-\(generation)"
            acceptedAccessTokens.insert(newAccessToken)
            let session = SessionResponse(
                accessToken: newAccessToken,
                refreshToken: validRefreshToken,
                expiresIn: 900,
                user: UserDTO(id: UUID())
            )
            return (try ServerWire.encoder.encode(session), Self.response(url, 200))
        }

        if let suffix = alwaysUnauthorizedPathSuffix, url.path.hasSuffix(suffix) {
            return (Data(), Self.response(url, 401))
        }

        let bearer = request.value(forHTTPHeaderField: "Authorization")
        let presentedAccess = bearer.map { String($0.dropFirst("Bearer ".count)) }
        guard !sessionEnded, let presentedAccess, acceptedAccessTokens.contains(presentedAccess) else {
            staleRejections += 1
            if holdIsReleased { releaseHeldRefreshes() }
            return (Data(), Self.response(url, 401))
        }
        let household = HouseholdDTO(id: UUID(), name: "Casa Rotativa", memberCount: 2, myRole: .adulto)
        return (try ServerWire.encoder.encode(household), Self.response(url, 200))
    }

    private var holdIsReleased: Bool {
        switch hold {
        case .immediately: true
        case .untilStaleRejections(let count): staleRejections >= count
        case .untilRefreshRequests(let count): refreshCallCount >= count
        }
    }

    private func releaseHeldRefreshes() {
        let waiting = heldRefreshes
        heldRefreshes.removeAll()
        waiting.forEach { $0.resume() }
    }

    private static func response(_ url: URL, _ status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
    }
}

/// Leitura da sessão que o teste pode travar, como o Keychain antes do primeiro desbloqueio
/// do aparelho: travada, devolve `.unavailable`; destravada, lê o Keychain de verdade.
private final class LockableKeychain: Sendable {
    private let locked = Mutex(false)

    func lock() { locked.withLock { $0 = true } }

    func load() -> KeychainTokenStore.StoredSession {
        let isLocked = locked.withLock { $0 }
        return isLocked ? .unavailable : KeychainTokenStore.load()
    }
}

/// Contador seguro entre tarefas, para os avisos.
private actor CallCounter {
    private(set) var count = 0
    func increment() { count += 1 }
}

/// Achado A3 do code review de 06/11/2026: a renovação e os avisos de sessão valem para o app
/// inteiro, não para cada `APIClient`.
@MainActor
final class SessionCoordinatorTests: XCTestCase {
    override func setUp() {
        super.setUp()
        KeychainTokenStore.delete()
    }

    override func tearDown() {
        KeychainTokenStore.delete()
        super.tearDown()
    }

    private func url() -> URL { URL(string: "http://test.local")! }

    /// Quase determinístico. A segunda recusa solta a renovação presa; daí em diante, a segunda
    /// tela chegar ao coordenador corre contra a renovação terminar (decodificar, gravar,
    /// limpar `refreshTask`). A segunda tela tem menos saltos entre actors e quase sempre
    /// ganha. Se a renovação ganhar, a segunda tela faz uma renovação legítima com
    /// `refresh-1`: `refreshCount` dá 2, `sessionEnded` continua `false` e o Keychain fica com
    /// `access-2`, sem defeito nenhum. Por isso: falha só em `refreshCount` (2) e no Keychain,
    /// com `sessionEnded` `false`, roda de novo uma vez; falha de novo, ou `sessionEnded`
    /// `true`, é defeito.
    func testTwoScreensWithExpiredAccessTokenShareOneRenewal() async throws {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0", hold: .untilStaleRejections(2))
        let session = SessionCoordinator()
        let feedScreen = APIClient(transport: transport, baseURL: url(), session: session)
        let householdScreen = APIClient(transport: transport, baseURL: url(), session: session)
        let ended = Flag()
        await feedScreen.setSessionExpiredHandler { await ended.set() }

        async let fromFeed = feedScreen.currentHousehold()
        async let fromHousehold = householdScreen.currentHousehold()
        let households = try await [fromFeed, fromHousehold]

        XCTAssertEqual(households.map { $0?.name }, ["Casa Rotativa", "Casa Rotativa"])
        let refreshCount = await transport.refreshCallCount
        XCTAssertEqual(refreshCount, 1, "duas telas com o token vencido fazem UMA renovação")
        let sessionEnded = await transport.sessionEnded
        XCTAssertFalse(sessionEnded, "o servidor nunca vê o mesmo token de renovação duas vezes")
        XCTAssertEqual(KeychainTokenStore.read(), TokenPair(accessToken: "access-1", refreshToken: "refresh-1"))
        let endedFlag = await ended.value
        XCTAssertFalse(endedFlag, "ninguém foi mandado para o login")
    }

    /// Controle: o defeito do achado A3 (cada tela com a própria renovação). Prova que o
    /// servidor falso enxerga o reuso; nenhum código do app monta `APIClient` assim.
    func testScreensWithSeparateCoordinatorsRenewTwiceAndTheServerEndsTheSession() async {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0", hold: .untilRefreshRequests(2))
        let feedScreen = APIClient(transport: transport, baseURL: url(), session: SessionCoordinator())
        let householdScreen = APIClient(transport: transport, baseURL: url(), session: SessionCoordinator())

        async let fromFeed = try? feedScreen.currentHousehold()
        async let fromHousehold = try? householdScreen.currentHousehold()
        _ = await (fromFeed, fromHousehold)

        let refreshCount = await transport.refreshCallCount
        XCTAssertEqual(refreshCount, 2)
        let sessionEnded = await transport.sessionEnded
        XCTAssertTrue(sessionEnded, "o segundo uso do mesmo token de renovação encerra a sessão")
    }

    func testRejectedRenewalOnAnyScreenReachesTheOneSessionEndedHandler() async {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "refresh-ja-trocado"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let session = SessionCoordinator()
        let sessionOwner = APIClient(transport: transport, baseURL: url(), session: session)
        let screen = APIClient(transport: transport, baseURL: url(), session: session)
        let ended = Flag()
        await sessionOwner.setSessionExpiredHandler { await ended.set() }

        do {
            _ = try await screen.currentHousehold()
            XCTFail("esperava sessionExpired")
        } catch {
            XCTAssertEqual(error as? APIClientError, .sessionExpired)
        }

        XCTAssertNil(KeychainTokenStore.read(), "sessão recusada sai do Keychain")
        let endedFlag = await ended.value
        XCTAssertTrue(endedFlag, "a renovação recusada numa tela qualquer avisa quem leva ao login")
    }

    func testRenewalWithoutStoredSessionSignalsSessionEndedWithoutCallingServer() async {
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let client = APIClient(transport: transport, baseURL: url(), session: SessionCoordinator())
        let ended = Flag()
        await client.setSessionExpiredHandler { await ended.set() }

        do {
            _ = try await client.currentHousehold()
            XCTFail("esperava sessionExpired")
        } catch {
            XCTAssertEqual(error as? APIClientError, .sessionExpired)
        }

        let refreshCount = await transport.refreshCallCount
        XCTAssertEqual(refreshCount, 0, "sem sessão guardada não há o que renovar")
        let endedFlag = await ended.value
        XCTAssertTrue(endedFlag, "sessão já apagada também leva ao login")
    }

    func testRenewalOnAnyScreenReachesTheOneSessionEstablishedHandler() async throws {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let session = SessionCoordinator()
        let pushOwner = APIClient(transport: transport, baseURL: url(), session: session)
        let screen = APIClient(transport: transport, baseURL: url(), session: session)
        let established = Flag()
        await pushOwner.setSessionEstablishedHandler { await established.set() }

        _ = try await screen.currentHousehold()

        let establishedFlag = await established.value
        XCTAssertTrue(establishedFlag, "toda renovação, de qualquer tela, reenvia o aparelho (F1-04)")
    }

    /// O SwiftUI cancela o `.task` da tela que some. O reenvio do aparelho disparado pela
    /// renovação dessa tela não pode herdar o cancelamento: com ele, `URLSession` falha na
    /// hora e a espera entre tentativas volta na hora, e o reenvio se perde.
    func testCancelledScreenDoesNotCancelTheDeviceResend() async {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let session = SessionCoordinator()
        let pushOwner = APIClient(transport: transport, baseURL: url(), session: session)
        let screen = APIClient(transport: transport, baseURL: url(), session: session)
        let ran = Flag()
        let ranCancelled = Flag()
        await pushOwner.setSessionEstablishedHandler {
            await ran.set()
            if Task.isCancelled { await ranCancelled.set() }
        }

        // A tarefa da tela nasce no actor principal e só começa quando o teste suspende:
        // o cancelamento já está marcado quando a renovação e o aviso rodam.
        let screenTask = Task { try await screen.currentHousehold() }
        screenTask.cancel()
        _ = try? await screenTask.value

        let ranFlag = await ran.value
        XCTAssertTrue(ranFlag, "a renovação de uma tela cancelada ainda reenvia o aparelho")
        let ranCancelledFlag = await ranCancelled.value
        XCTAssertFalse(ranCancelledFlag, "o reenvio roda numa tarefa própria, sem o cancelamento da tela")
    }

    /// `/devices` responde 401 mesmo com o token recém-renovado. A renovação de dentro do
    /// reenvio não pode esperar a própria renovação (travaria todas as telas) nem avisar de
    /// novo (laço de renovações). Na ordem `aviso` antes de `refreshTask = nil`, ou sem a
    /// trava de reentrada, este teste estoura o tempo limite.
    func testRenewalInsideTheDeviceResendNeitherHangsNorLoops() async {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0", alwaysUnauthorizedPathSuffix: "devices")
        let session = SessionCoordinator()
        let pushOwner = APIClient(transport: transport, baseURL: url(), session: session)
        let screen = APIClient(transport: transport, baseURL: url(), session: session)
        let resends = CallCounter()
        await pushOwner.setSessionEstablishedHandler {
            await resends.increment()
            _ = try? await pushOwner.send(path: "api/v1/devices", method: "POST", body: nil, requiresAuth: true)
        }

        let finished = expectation(description: "a tela recebe a resposta")
        let screenTask = Task {
            let name = try? await screen.currentHousehold()?.name
            finished.fulfill()
            return name
        }
        await fulfillment(of: [finished], timeout: 5)

        let householdName = await screenTask.value
        XCTAssertEqual(householdName, "Casa Rotativa", "o token de acesso da primeira renovação ainda vale")
        let resendCount = await resends.count
        XCTAssertEqual(resendCount, 1, "a renovação de dentro do reenvio não reenvia de novo")
        let refreshCount = await transport.refreshCallCount
        XCTAssertEqual(refreshCount, 2, "a da tela e uma de dentro do reenvio; a retentativa única de send limita o resto")
        let sessionEnded = await transport.sessionEnded
        XCTAssertFalse(sessionEnded)
    }

    /// Keychain ilegível agora (aparelho ainda não desbloqueado desde que ligou) não é sessão
    /// encerrada: sem aviso, sem apagar nada e sem chamar o servidor.
    func testUnreadableKeychainFailsTheRequestWithoutEndingTheSession() async {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "refresh-0"))
        let keychain = LockableKeychain()
        keychain.lock()
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let session = SessionCoordinator(loadSession: { keychain.load() })
        let client = APIClient(transport: transport, baseURL: url(), session: session)
        let ended = Flag()
        await client.setSessionExpiredHandler { await ended.set() }

        do {
            _ = try await client.currentHousehold()
            XCTFail("esperava sessionUnavailable")
        } catch {
            XCTAssertEqual(error as? APIClientError, .sessionUnavailable)
        }

        let endedFlag = await ended.value
        XCTAssertFalse(endedFlag, "Keychain travado não leva ao login")
        let refreshCount = await transport.refreshCallCount
        XCTAssertEqual(refreshCount, 0)
        XCTAssertEqual(
            KeychainTokenStore.read(),
            TokenPair(accessToken: "stale-access", refreshToken: "refresh-0"),
            "a sessão guardada fica intacta"
        )
    }

    func testAppClientsShareOneCoordinatorAndInjectedClientsDoNot() {
        XCTAssertTrue(APIClient().session === SessionCoordinator.shared, "todo APIClient() do app usa o coordenador do app")
        XCTAssertTrue(APIClient().session === APIClient().session)
        let injected = APIClient(transport: RotatingRefreshTransport(validRefreshToken: "x"), baseURL: url())
        XCTAssertFalse(
            injected.session === SessionCoordinator.shared,
            "teste nunca renova nem avisa pelo coordenador do app hospedeiro"
        )
    }
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/SessionCoordinatorTests`
Expected: falha de compilação em `SessionCoordinatorTests.swift`: `cannot find 'SessionCoordinator' in scope`, `extra argument 'session' in call`, `value of type 'APIClient' has no member 'session'`, `'StoredSession' is not a member type of enum 'FridgeMagnet.KeychainTokenStore'` e `type 'APIClientError' has no member 'sessionUnavailable'`.

- [ ] **Step 3: Implementar**

`client/FridgeMagnet/Core/Networking/SessionCoordinator.swift`:

```swift
import Foundation

/// Dono da renovação de 401 em voo e dos dois avisos de sessão do app no cliente (achado A3
/// do code review de 06/11/2026). A gravação do par no login (`APIClient.createSession`) e a
/// remoção no logout (`APIClient.logout`) ainda ficam fora daqui (risco residual do plano).
///
/// Todo `APIClient()` do app usa `SessionCoordinator.shared`. As telas podem ter quantas
/// instâncias de `APIClient` quiserem: duas que recebem 401 ao mesmo tempo esperam a MESMA
/// renovação, porque um token de renovação vale uma vez só e o segundo uso encerraria a
/// sessão de quem não fez nada. Pelo mesmo motivo os avisos moram aqui: a renovação que
/// falha em qualquer tela leva o app ao login, e a que dá certo reenvia o aparelho.
///
/// Cada aviso tem um dono só (`SessionStore` para o de sessão encerrada,
/// `PushRegistrationService` para o de sessão estabelecida); registrar de novo substitui.
/// Nenhuma decisão de autorização é tomada aqui.
actor SessionCoordinator {
    static let shared = SessionCoordinator()

    /// Resposta do servidor ao pedido de renovação, já traduzida por `APIClient`.
    enum RefreshOutcome: Sendable {
        /// Par novo: vai para o Keychain e a requisição é repetida com ele.
        case renewed(TokenPair)
        /// A sessão acabou (token de renovação ausente, vencido ou revogado).
        case rejected
    }

    private let loadSession: @Sendable () -> KeychainTokenStore.StoredSession
    private var refreshTask: Task<TokenPair, Error>?
    private var onSessionExpired: (@Sendable () async -> Void)?
    private var onSessionEstablished: (@Sendable () async -> Void)?
    /// Ligado enquanto o aviso de sessão estabelecida roda: outro aviso não começa por cima.
    private var isNotifyingEstablished = false

    /// `loadSession` só muda em teste, para simular o Keychain que não pode ser lido agora.
    init(loadSession: @escaping @Sendable () -> KeychainTokenStore.StoredSession = { KeychainTokenStore.load() }) {
        self.loadSession = loadSession
    }

    func setSessionExpiredHandler(_ handler: @escaping @Sendable () async -> Void) {
        onSessionExpired = handler
    }

    func setSessionEstablishedHandler(_ handler: @escaping @Sendable () async -> Void) {
        onSessionEstablished = handler
    }

    /// Chamado por `APIClient.createSession` depois de gravar o par do login.
    func sessionEstablished() async {
        await notifySessionEstablished()
    }

    /// Uma renovação por vez para o app inteiro: a primeira chamada cria a tarefa; as que
    /// chegam enquanto ela está em voo esperam o mesmo resultado. `request` faz só o pedido
    /// HTTP com o token de renovação guardado; Keychain e avisos ficam aqui.
    ///
    /// O aviso de sessão estabelecida roda DEPOIS de soltar a tarefa e só para quem a criou:
    /// o reenvio do aparelho faz uma requisição autenticada, e um 401 nela, com a tarefa ainda
    /// presa, esperaria a própria renovação para sempre, travando todas as telas.
    func refresh(
        using request: @escaping @Sendable (_ refreshToken: String) async throws -> RefreshOutcome
    ) async throws -> TokenPair {
        if let existing = refreshTask {
            return try await existing.value
        }
        let task = Task { try await self.runRefresh(request) }
        refreshTask = task
        let pair: TokenPair
        do {
            pair = try await task.value
        } catch {
            refreshTask = nil
            throw error
        }
        refreshTask = nil
        await notifySessionEstablished()
        return pair
    }

    /// Roda o aviso de sessão estabelecida numa tarefa própria e espera por ela.
    /// - Tarefa própria: não herda o cancelamento de quem pediu. A tela que disparou a
    ///   renovação pode sumir (o SwiftUI cancela o `.task` dela) e o reenvio do aparelho
    ///   continua.
    /// - Um por vez: uma renovação que termina enquanto o aviso roda (por exemplo, um 401
    ///   dentro do próprio reenvio do aparelho) não avisa de novo. Sem isso, um `/devices` que
    ///   responde 401 entraria em laço de renovações.
    private func notifySessionEstablished() async {
        guard !isNotifyingEstablished, let handler = onSessionEstablished else { return }
        isNotifyingEstablished = true
        let notify = Task { await handler() }
        await notify.value
        isNotifyingEstablished = false
    }

    private func runRefresh(
        _ request: @Sendable (_ refreshToken: String) async throws -> RefreshOutcome
    ) async throws -> TokenPair {
        let current: TokenPair
        switch loadSession() {
        case .found(let pair):
            current = pair
        case .absent:
            // Sessão já apagada (saída da conta, ou outra tela que viu a sessão acabar): o
            // app vai para o login mesmo assim.
            await onSessionExpired?()
            throw APIClientError.sessionExpired
        case .unavailable:
            // O Keychain não pôde ser lido agora (por exemplo, o aparelho ainda não foi
            // desbloqueado desde que ligou). A sessão pode estar intacta: sem aviso, sem
            // apagar nada; a próxima requisição lê de novo.
            throw APIClientError.sessionUnavailable
        }
        switch try await request(current.refreshToken) {
        case .rejected:
            KeychainTokenStore.delete()
            await onSessionExpired?()
            throw APIClientError.sessionExpired
        case .renewed(let pair):
            KeychainTokenStore.save(pair)
            return pair
        }
    }
}
```

Em `KeychainTokenStore.swift`, `read()` e o comentário dele dão lugar a:

```swift
    /// O que a leitura da sessão achou. "Não há sessão" e "não deu para ler agora" são coisas
    /// diferentes: o item é `AfterFirstUnlock`, e antes do primeiro desbloqueio depois de
    /// ligar o aparelho a leitura falha com a sessão intacta.
    enum StoredSession: Sendable, Equatable {
        case found(TokenPair)
        /// Nada gravado, ou o valor gravado não decodifica mais como `TokenPair` (tratado como
        /// "sem sessão", nunca como crash).
        case absent
        /// O Keychain recusou a leitura agora (qualquer status além de sucesso e de item
        /// inexistente). A sessão pode estar guardada.
        case unavailable
    }

    static func load() -> StoredSession {
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data, let pair = try? JSONDecoder().decode(TokenPair.self, from: data) else {
                return .absent
            }
            return .found(pair)
        case errSecItemNotFound:
            return .absent
        default:
            return .unavailable
        }
    }

    /// Lê o par salvo, ou `nil` se não há sessão OU se o Keychain não pôde ser lido agora.
    /// Quem precisa separar os dois casos (a renovação, em `SessionCoordinator`) usa `load()`.
    static func read() -> TokenPair? {
        if case .found(let pair) = load() { return pair }
        return nil
    }
```

Em `APIClient.swift`, no `enum APIClientError`, logo depois do caso `sessionExpired`:

```swift
    /// O Keychain não pôde ser lido agora (por exemplo, aparelho ainda não desbloqueado desde
    /// que ligou). NÃO é sessão encerrada: a sessão pode estar guardada; quem chamou trata como
    /// falha passageira.
    case sessionUnavailable
```

Em `APIClient.swift`, o comentário de documentação do `actor APIClient` (o bloco `///` logo acima de `actor APIClient {`) passa a ser:

```swift
/// Cliente HTTP do FridgeMagnet (D-09, D-10, D-12). As telas criam quantas instâncias
/// quiserem: a renovação de 401 e os avisos de sessão não são estado da instância, moram em
/// `SessionCoordinator` (achado A3 do code review de 06/11/2026). Todo `APIClient()` do app
/// divide `SessionCoordinator.shared`, então dez requisições recusadas ao mesmo tempo, em
/// qualquer tela, produzem uma única chamada a `/auth/refresh` (F1-03, T-05-09).
///
/// Zero-trust do `.claude/CLAUDE.md`: este arquivo manda um token de provedor e recebe uma
/// sessão — nenhuma decisão de autorização é tomada aqui, e nenhum detalhe de arquitetura do
/// backend (nome de tabela, RLS, segredo) aparece em nenhuma linha abaixo.
```

As propriedades, o `init` e os dois registradores de aviso (de `private let transport` até o fim de `setSessionEstablishedHandler`) passam a ser:

```swift
    private let transport: APIClientTransport
    private let baseURL: URL
    /// Dono da renovação e dos avisos de sessão. `nonisolated` para os testes conferirem, sem
    /// `await`, que o app inteiro divide o mesmo.
    nonisolated let session: SessionCoordinator

    /// O que o app usa (telas, view models, `AppDelegate`): servidor real e o coordenador de
    /// sessão do app inteiro.
    init() {
        self.transport = URLSessionTransport()
        self.baseURL = APIConfiguration.baseURL
        self.session = .shared
    }

    /// Para testes: transporte falso e, por padrão, um coordenador só desta instância — um
    /// teste nunca renova nem avisa pelo coordenador do app que hospeda a suíte. Quem quer
    /// provar o compartilhamento passa o mesmo `session` para duas instâncias.
    init(transport: APIClientTransport, baseURL: URL, session: SessionCoordinator = SessionCoordinator()) {
        self.transport = transport
        self.baseURL = baseURL
        self.session = session
    }

    /// `SessionStore` registra aqui o que fazer quando a sessão acaba (renovação recusada ou
    /// sessão já apagada), em qualquer instância que divida o mesmo coordenador. `APIClient`
    /// nunca importa `SessionStore`: a dependência vai de networking para estado de app.
    nonisolated func setSessionExpiredHandler(_ handler: @escaping @Sendable () async -> Void) async {
        await session.setSessionExpiredHandler(handler)
    }

    /// `PushRegistrationService` registra aqui (plano 01-12, D-15): chamado a cada login
    /// (`createSession`) e a cada renovação bem-sucedida, de qualquer instância que divida o
    /// mesmo coordenador. Mesma direção de dependência do aviso acima.
    nonisolated func setSessionEstablishedHandler(_ handler: @escaping @Sendable () async -> Void) async {
        await session.setSessionEstablishedHandler(handler)
    }
```

Em `createSession`, a linha `await onSessionEstablished?()` passa a ser:

```swift
        await session.sessionEstablished()
```

Na seção `// MARK: - Núcleo: Bearer + renovação em 401 serializada`, o trecho de `send` que renova (do comentário `// Uma única retentativa (T-05-05)...` até o `return` da retentativa) passa a ser:

```swift
        // Uma única retentativa (T-05-05): se a renovação falhar, o erro sobe e o coordenador
        // já encerrou a sessão (ou, com o Keychain ilegível, não mexeu em nada). Se a
        // retentativa também vier 401, devolvemos essa resposta sem tentar de novo — evita
        // laço infinito.
        let newPair = try await session.refresh { refreshToken in
            try await self.requestRefresh(refreshToken: refreshToken)
        }
        let retryRequest = Self.buildRequest(baseURL: baseURL, path: path, method: method, body: body, accessToken: newPair.accessToken)
        return try await transport.send(retryRequest)
```

e `performRefresh()` e `doRefresh()` inteiros (com os comentários deles) dão lugar a:

```swift
    /// Só o pedido HTTP de renovação, para `SessionCoordinator.refresh(using:)`: Keychain,
    /// avisos e a garantia de uma renovação por vez ficam no coordenador.
    private func requestRefresh(refreshToken: String) async throws -> SessionCoordinator.RefreshOutcome {
        let body = try Self.encoder.encode(RefreshRequest(refreshToken: refreshToken))
        let request = Self.buildRequest(baseURL: baseURL, path: "api/v1/auth/refresh", method: "POST", body: body, accessToken: nil)
        let (data, response) = try await transport.send(request)
        // O servidor colapsa token inexistente/expirado/revogado no mesmo 401 — não há motivo
        // para diferenciar aqui. Qualquer resposta que não seja 200 significa "esta sessão
        // acabou".
        guard response.statusCode == 200 else {
            return .rejected
        }
        let renewed = try Self.decode(SessionResponse.self, from: data)
        return .renewed(TokenPair(accessToken: renewed.accessToken, refreshToken: renewed.refreshToken))
    }
```

Em `FridgeMagnetApp.swift`, o bloco `///` logo acima de `@MainActor final class AppDelegate` passa a ser:

```swift
/// Ponte entre o delegate de app do SO (única forma de receber
/// `didRegisterForRemoteNotificationsWithDeviceToken`/
/// `didFailToRegisterForRemoteNotificationsWithError`, plano 01-12, D-15) e
/// `PushRegistrationService`. Dona da única instância de `PushRegistrationService` do app
/// inteiro — `FridgeMagnetApp`/`RootView` leem a mesma instância via
/// `@UIApplicationDelegateAdaptor`/`@NSApplicationDelegateAdaptor` (`appDelegate.pushRegistrationService`),
/// nunca criam uma segunda. O `APIClient()` dela divide com todas as telas o coordenador de
/// sessão do app (`SessionCoordinator.shared`), e é por ele que o reregistro
/// (`setSessionEstablishedHandler`) vê os logins e as renovações de qualquer tela.
```

Em `PushRegistrationService.swift`, o bloco `///` logo acima de `let apiClient: APIClient` passa a ser:

```swift
    /// Exposto (não `private`) para `RootView` construir `SessionStore` sobre esta mesma
    /// instância. Não é mais isso que liga os dois: todo `APIClient()` divide o coordenador de
    /// sessão do app, e o reregistro (`setSessionEstablishedHandler`) vê os logins e as
    /// renovações de qualquer tela.
```

No mesmo arquivo, o bloco `///` logo acima de `private func reregisterKnownDeviceTokenIfAny()` (o que cita `doRefresh`) passa a ser:

```swift
    /// Handler registrado em `APIClient.setSessionEstablishedHandler` (o aviso mora em
    /// `SessionCoordinator`) — dispara a cada login (`createSession`) e a cada renovação de
    /// sessão bem-sucedida de qualquer tela (`SessionCoordinator.refresh(using:)`) (D-15),
    /// numa tarefa própria que não herda o cancelamento da tela. Sem device token conhecido
    /// ainda (ex.: permissão nunca concedida), não há nada a reenviar.
```

- [ ] **Step 4: Rodar e ver passar**

Run: o comando do Step 2.
Expected: `** TEST SUCCEEDED **`, `SessionCoordinatorTests` com 9 testes. Se só `testTwoScreensWithExpiredAccessTokenShareOneRenewal` falhar, siga o comentário dele (rodar de novo uma vez; falha repetida é defeito).
Run: `xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/APIClientRefreshTests -only-testing:FridgeMagnetTests/PushRegistrationServiceTests -only-testing:FridgeMagnetTests/KeychainTokenStoreTests`
Expected: `** TEST SUCCEEDED **`, sem mudar nenhuma linha desses três arquivos (os testes de antes valem com o coordenador próprio de cada `APIClient(transport:baseURL:)`, e `read()` devolve o mesmo de antes).
Run: `grep -n "doRefresh\|SessionStore.init" client/FridgeMagnet/Core/Push/PushRegistrationService.swift; echo "fim-comentarios: $?"`
Expected: uma linha só, a do comentário "Mesmo padrão já estabelecido por ..." no `init` (a Task 2 troca essa), e `fim-comentarios: 0`.
Run: `grep -rn "APIClient(transport" client/FridgeMagnet; echo "fim-instancias: $?"`
Expected: `fim-instancias: 1` (todo código do app usa `APIClient()` e, com ele, o coordenador do app; se a migração para o Material tiver criado algum `APIClient(transport:` numa tela, troque por `APIClient()` e rode de novo).
Run: `grep -n "refreshTask\|onSessionExpired\|onSessionEstablished\|performRefresh\|doRefresh" client/FridgeMagnet/Core/Networking/APIClient.swift; echo "fim-estado: $?"`
Expected: `fim-estado: 1`.
Run: a linha "depois" da Global Constraint de avisos, com o mesmo `<ARQS>` do Step 0.
Expected: `** TEST SUCCEEDED **`; antes de `fim-compilados`, os quatro arquivos do Step 0 mais `SessionCoordinator.swift` e `SessionCoordinatorTests.swift`; e `0`.

- [ ] **Step 5: Commit**

```bash
git add client/FridgeMagnet/Core/Networking/SessionCoordinator.swift client/FridgeMagnet/Core/Networking/APIClient.swift client/FridgeMagnet/Core/Auth/KeychainTokenStore.swift client/FridgeMagnet/FridgeMagnetApp.swift client/FridgeMagnet/Core/Push/PushRegistrationService.swift client/FridgeMagnetTests/SessionCoordinatorTests.swift
git commit -F- <<'EOF'
fix(sessao): uma renovação de sessão para o app inteiro

Em linguagem simples: quando duas telas do app precisam renovar o acesso ao mesmo tempo, agora elas esperam uma única renovação, e a pessoa não é mais jogada para fora da conta sem ter feito nada.

SessionCoordinator (actor, uma instância do app) guarda a renovação em voo e os avisos de
sessão encerrada e estabelecida; APIClient() usa SessionCoordinator.shared e
APIClient(transport:baseURL:session:) tem coordenador próprio por padrão, para os testes.
A renovação sem sessão guardada agora avisa; com o Keychain ilegível agora
(KeychainTokenStore.load() devolve .unavailable) lança sessionUnavailable sem avisar nem
apagar. O aviso de sessão estabelecida roda depois de soltar a renovação, só para quem a
criou, numa tarefa própria (não herda o cancelamento da tela) e um por vez (um 401 dentro do
reenvio do aparelho não entra em laço). Testes com servidor falso que recusa token de
renovação reutilizado. Achado A3.

<linha Co-Authored-By indicada pelo harness da sessão executora>
EOF
```

---

### Task 2: `SessionStore` recebe o aviso ao hidratar e trata a sessão encerrada uma vez (A3)

**Files:**
- Modify: `client/FridgeMagnet/Core/Auth/SessionStore.swift`: o `init` (só a remoção do registro do aviso), `hydrate()` e os ramos `catch` de `resolveHouseholdState`. Propriedades, parâmetros e atribuições do `init`, `signIn`, `signOut`, `handleSessionExpired` e `endLocalSession` ficam como a Task 7 do plano push-e-sessao deixou.
- Modify: `client/FridgeMagnet/Core/Push/PushRegistrationService.swift`: só o comentário de duas linhas logo acima de `let client = apiClient` no `init`.
- Test: `client/FridgeMagnetTests/SessionCoordinatorTests.swift` (segunda classe, no fim do arquivo)

**Interfaces:**
- Consumes: `SessionCoordinator`, `SessionCoordinator(loadSession:)`, `APIClientError.sessionUnavailable`, `RotatingRefreshTransport` e `LockableKeychain` (Task 1); do plano push-e-sessao, `SessionStore.init(apiClient: APIClient = APIClient(), notificationClearer: (any AccountNotificationClearing)? = nil, devicePush: (any DevicePushSession)? = nil)` e o `handleSessionExpired()` da Task 7 (chama `devicePush?.signOutDevice()` e depois `endLocalSession()`), `FakeAccountNotificationClearer` (`clearCount`, Task 5) e `FakeDevicePushSession` (`signOutCount`, Task 7), os dois em `client/FridgeMagnetTests/SessionStoreTests.swift`.
- Produces: `SessionStore.hydrate()` registra o aviso de sessão encerrada antes de qualquer outra coisa; o `init` não registra mais nada. Assinaturas públicas iguais.

- [ ] **Step 0: Pré-condição e linha de base**

Run: `grep -n "notificationClearer\|devicePush\|endLocalSession" client/FridgeMagnet/Core/Auth/SessionStore.swift; grep -n "final class FakeAccountNotificationClearer\|final class FakeDevicePushSession" client/FridgeMagnetTests/SessionStoreTests.swift; grep -n "devicePush: pushRegistrationService" client/FridgeMagnet/Features/RootView.swift`
Expected: a primeira busca acha `notificationClearer`, `devicePush` (propriedade, parâmetro do `init`, atribuição, `resumeAfterSignIn` e `signOutDevice`) e `endLocalSession`; a segunda acha as duas classes; a terceira acha uma linha. Se alguma vier vazia, as Tasks 5 e 7 do plano push-e-sessao não foram executadas: pare e relate.
Run: `grep -n "Task {" client/FridgeMagnet/Core/Auth/SessionStore.swift`
Expected: uma linha só, a do registro do aviso no `init` (é ela que o Step 3 remove). Se vier vazia ou com mais de uma, o `init` não está como a Task 7 do plano push-e-sessao o deixou: leia o arquivo e relate antes de seguir.
Run: a linha "antes" da Global Constraint de avisos com `<ARQS>` = `SessionStore|PushRegistrationService|SessionCoordinatorTests`.
Expected: `** TEST SUCCEEDED **`; antes de `fim-compilados`, os três arquivos; antes de `fim-avisos-antes`, o aviso sabido `SessionStore.swift: warning: 'weak' ownership of capture 'self' differs from implicitly-captured strong reference in outer scope` (do `Task` do `init`). Se ele não aparecer e a busca acima achou o `Task {`, a compilação não foi do zero: a linha de base não vale.

- [ ] **Step 1: Escrever os testes**

No fim de `client/FridgeMagnetTests/SessionCoordinatorTests.swift`, depois do `}` de `SessionCoordinatorTests`:

```swift
/// A3 de ponta a ponta: a sessão encerrada em qualquer tela leva o app ao login, uma vez.
@MainActor
final class SessionStoreSharedSessionTests: XCTestCase {
    override func setUp() {
        super.setUp()
        KeychainTokenStore.delete()
    }

    override func tearDown() {
        KeychainTokenStore.delete()
        super.tearDown()
    }

    private func url() -> URL { URL(string: "http://test.local")! }

    /// Toda sessão de teste recebe os falsos de limpeza e de push do aparelho: nenhum teste
    /// toca o centro de notificações nem o registro de avisos de verdade.
    private func makeStore(
        transport: RotatingRefreshTransport,
        session: SessionCoordinator
    ) -> (SessionStore, FakeAccountNotificationClearer, FakeDevicePushSession) {
        let clearer = FakeAccountNotificationClearer()
        let device = FakeDevicePushSession()
        let client = APIClient(transport: transport, baseURL: url(), session: session)
        let store = SessionStore(apiClient: client, notificationClearer: clearer, devicePush: device)
        return (store, clearer, device)
    }

    func testSessionStoreThatNeverHydratesDoesNotTakeOverTheSessionHandler() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access-0", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let session = SessionCoordinator()
        let (kept, keptClearer, keptDevice) = makeStore(transport: transport, session: session)
        await kept.hydrate()
        XCTAssertEqual(kept.state, .inHousehold)

        // Como o SwiftUI ao reconstruir a raiz: nasce outra instância, que nunca hidrata.
        let (discarded, discardedClearer, discardedDevice) = makeStore(transport: transport, session: session)
        await transport.endSession()
        let screen = APIClient(transport: transport, baseURL: url(), session: session)
        _ = try? await screen.currentHousehold()

        XCTAssertEqual(kept.state, .signedOut, "a instância que o app usa recebe o fim da sessão")
        XCTAssertEqual(keptClearer.clearCount, 1)
        XCTAssertEqual(keptDevice.signOutCount, 1)
        XCTAssertEqual(discarded.state, .loading, "a instância descartada não rouba o aviso")
        XCTAssertEqual(discardedClearer.clearCount, 0)
        XCTAssertEqual(discardedDevice.signOutCount, 0)
    }

    func testSessionEndedOnAnotherScreenTakesTheAppToLogin() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access-0", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let session = SessionCoordinator()
        let (store, clearer, device) = makeStore(transport: transport, session: session)
        await store.hydrate()
        XCTAssertEqual(store.state, .inHousehold)

        await transport.endSession()
        let screen = APIClient(transport: transport, baseURL: url(), session: session)
        do {
            _ = try await screen.currentHousehold()
            XCTFail("esperava sessionExpired")
        } catch {
            XCTAssertEqual(error as? APIClientError, .sessionExpired)
        }

        XCTAssertEqual(store.state, .signedOut, "a sessão encerrada numa tela leva o app ao login")
        XCTAssertEqual(clearer.clearCount, 1)
        XCTAssertEqual(device.signOutCount, 1, "o aparelho sai do sistema de avisos uma vez")
    }

    func testHydrateWithEndedSessionSignsOutAndClearsOnce() async {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "refresh-ja-trocado"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let (store, clearer, device) = makeStore(transport: transport, session: SessionCoordinator())

        await store.hydrate()

        XCTAssertEqual(store.state, .signedOut)
        XCTAssertEqual(clearer.clearCount, 1, "o aviso e o tratamento do erro não limpam duas vezes")
        XCTAssertEqual(device.signOutCount, 1, "o aviso e o tratamento do erro não desregistram duas vezes")
        XCTAssertNil(KeychainTokenStore.read())
    }

    func testSessionEndingWithoutRegisteredHandlerStillGoesToLogin() async {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "refresh-ja-trocado"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let (store, clearer, device) = makeStore(transport: transport, session: SessionCoordinator())

        // Sem `hydrate()`: ninguém registrou o aviso neste coordenador.
        await store.refreshHouseholdState()

        XCTAssertEqual(store.state, .signedOut, "sessão encerrada nunca deixa o app parado")
        XCTAssertEqual(clearer.clearCount, 1)
        XCTAssertEqual(device.signOutCount, 1)
    }

    /// Sessão já apagada (por exemplo, pela saída da conta) com uma tela ainda pedindo dados:
    /// o app vai para o login sem chamar o servidor.
    func testSessionAlreadyGoneOnAnotherScreenTakesTheAppToLoginWithoutCallingServer() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access-0", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let session = SessionCoordinator()
        let (store, clearer, device) = makeStore(transport: transport, session: session)
        await store.hydrate()
        XCTAssertEqual(store.state, .inHousehold)

        KeychainTokenStore.delete()
        let screen = APIClient(transport: transport, baseURL: url(), session: session)
        do {
            _ = try await screen.currentHousehold()
            XCTFail("esperava sessionExpired")
        } catch {
            XCTAssertEqual(error as? APIClientError, .sessionExpired)
        }

        XCTAssertEqual(store.state, .signedOut)
        XCTAssertEqual(clearer.clearCount, 1)
        XCTAssertEqual(device.signOutCount, 1)
        let refreshCount = await transport.refreshCallCount
        XCTAssertEqual(refreshCount, 0, "sem sessão guardada não há o que renovar")
    }

    /// Keychain ilegível agora não é sessão encerrada: o app continua onde está, sem limpar
    /// lembretes nem desregistrar o aparelho.
    func testUnreadableKeychainKeepsTheAppSignedIn() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access-0", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let keychain = LockableKeychain()
        let (store, clearer, device) = makeStore(
            transport: transport,
            session: SessionCoordinator(loadSession: { keychain.load() })
        )
        await store.hydrate()
        XCTAssertEqual(store.state, .inHousehold)

        // Daqui em diante o servidor recusa o token de acesso e o Keychain não pode ser lido.
        keychain.lock()
        await transport.endSession()
        await store.refreshHouseholdState()

        XCTAssertEqual(store.state, .inHousehold, "nada prova que a sessão ou a casa mudou")
        XCTAssertEqual(clearer.clearCount, 0)
        XCTAssertEqual(device.signOutCount, 0)
        let refreshCount = await transport.refreshCallCount
        XCTAssertEqual(refreshCount, 0)
        XCTAssertNotNil(KeychainTokenStore.read(), "a sessão guardada fica intacta")
    }
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/SessionStoreSharedSessionTests`
Expected: dois FAIL.
- `testSessionStoreThatNeverHydratesDoesNotTakeOverTheSessionHandler`, com `("inHousehold") is not equal to ("signedOut")`: o `init` de hoje registra o aviso, e a instância descartada fica com ele. Se ele passar aqui, é agendamento: a tarefa do `init` da instância descartada ainda não tinha rodado. Rode de novo uma vez; se passar de novo, relate antes de seguir.
- `testUnreadableKeychainKeepsTheAppSignedIn`, com `("needsHousehold") is not equal to ("inHousehold")`: hoje `sessionUnavailable` cai no `catch` genérico, que trata como falha de rede e leva ao gate de casa.

Os outros quatro normalmente **já passam** antes da mudança. São testes de guarda: o `init` de hoje registra o aviso, então o fim da sessão já chega por ele. Eles precisam continuar passando depois, quando o aviso passa a vir de `hydrate()` e do `catch`.

- [ ] **Step 3: Implementar**

Em `SessionStore.swift`, no `init`, apague só o registro do aviso: a linha `let client = apiClient`, o comentário logo abaixo dela (o que fala do `self` fraco e do ciclo de retenção) e o bloco `Task { await client.setSessionExpiredHandler { [weak self] in ... } }` inteiro. Os parâmetros do `init` (`apiClient`, `notificationClearer`, `devicePush`) e as três atribuições (`self.apiClient`, `self.notificationClearer`, `self.devicePush`) ficam exatamente como a Task 7 do plano push-e-sessao os deixou: não reescreva o `init` a partir de um texto fixo. O `RootView` continua passando `devicePush: pushRegistrationService` e não muda.

`hydrate()`, com o comentário:

```swift
    /// Chamado uma vez, no `.task` de `RootView`. Antes de tudo, esta instância passa a receber
    /// o aviso de sessão encerrada de TODAS as telas (o aviso mora no coordenador de sessão,
    /// dividido por todo `APIClient()` do app). O registro fica aqui, e não no `init`, de
    /// propósito: o SwiftUI pode criar e descartar um `SessionStore` a cada reconstrução de
    /// `RootView`, e só a instância que o `@State` guarda chega a hidratar. `self` fraco: o
    /// coordenador vive o app inteiro.
    ///
    /// Sem sessão salva → `.signedOut` direto, sem tocar a rede. Com sessão salva, reconfirma
    /// casa/papel no servidor — se o token de acesso estiver vencido, a renovação acontece
    /// sozinha (D-09); se ela falhar, o aviso já levou a `.signedOut` antes do erro subir.
    func hydrate() async {
        await apiClient.setSessionExpiredHandler { [weak self] in
            await self?.handleSessionExpired()
        }
        guard KeychainTokenStore.read() != nil else {
            state = .signedOut
            return
        }
        await resolveHouseholdState(fallbackHadHousehold: false)
    }
```

Em `resolveHouseholdState`, o ramo `catch APIClientError.sessionExpired` inteiro dá lugar a dois ramos (o `catch` genérico de falha de rede, logo depois, não muda):

```swift
        } catch APIClientError.sessionExpired {
            // Normalmente o aviso do coordenador já levou a `.signedOut` antes deste erro
            // subir. Se não levou (nenhum `SessionStore` hidratado registrou o aviso), leva
            // agora — sem repetir a limpeza e o desregistro do aparelho quando o aviso já fez
            // o trabalho.
            if state != .signedOut {
                await handleSessionExpired()
            }
        } catch APIClientError.sessionUnavailable {
            // O Keychain não pôde ser lido agora (aparelho ainda não desbloqueado desde que
            // ligou): a sessão continua guardada e nada prova que a casa mudou. O estado fica
            // como está; a próxima tentativa lê de novo. Não cai no ramo de falha de rede
            // abaixo, que levaria ao gate de casa.
            return
        }
```

Em `PushRegistrationService.swift`, no `init`, o comentário de duas linhas logo acima de `let client = apiClient` (o que começa com "Mesmo padrão já estabelecido por `SessionStore.init`") passa a ser:

```swift
        // O registro fica no `init` porque esta classe tem uma instância só no app, a do
        // `AppDelegate` (o `SessionStore`, que o SwiftUI pode recriar, registra o aviso dele
        // em `hydrate()`). O aviso mora no coordenador de sessão, um `actor`: a gravação só
        // acontece de dentro de um contexto assíncrono.
```

- [ ] **Step 4: Rodar e ver passar**

Run: o comando do Step 2, com mais `-only-testing:FridgeMagnetTests/SessionStoreTests -only-testing:FridgeMagnetTests/HouseholdViewModelTests -only-testing:FridgeMagnetTests/PushRegistrationServiceTests`.
Expected: `** TEST SUCCEEDED **`, `SessionStoreSharedSessionTests` com 6 testes, e os testes do plano push-e-sessao em `SessionStoreTests` sem mudança.
Run: `grep -n "Task {" client/FridgeMagnet/Core/Auth/SessionStore.swift; echo "fim-task-init: $?"`
Expected: `fim-task-init: 1`.
Run: `grep -n "devicePush" client/FridgeMagnet/Core/Auth/SessionStore.swift`
Expected: as mesmas linhas do Step 0 (propriedade, parâmetro, atribuição, `resumeAfterSignIn`, `signOutDevice`).
Run: `grep -n "SessionStore.init\|doRefresh" client/FridgeMagnet/Core/Push/PushRegistrationService.swift; echo "fim-comentarios: $?"`
Expected: `fim-comentarios: 1`.
Run (o ramo iOS compila com o `init` sem o `Task`): `xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E 'BUILD (SUCCEEDED|FAILED)'`
Expected: `** BUILD SUCCEEDED **`.
Run: a linha "depois" da Global Constraint de avisos, com o mesmo `<ARQS>` do Step 0.
Expected: `** TEST SUCCEEDED **`; os três arquivos antes de `fim-compilados`; e `0`. O aviso de captura de `self` que o `init` gerava some da lista.

- [ ] **Step 5: Commit**

```bash
git add client/FridgeMagnet/Core/Auth/SessionStore.swift client/FridgeMagnet/Core/Push/PushRegistrationService.swift client/FridgeMagnetTests/SessionCoordinatorTests.swift
git commit -F- <<'EOF'
fix(sessao): fim da sessão em qualquer tela leva ao login

Em linguagem simples: se a sessão acabar enquanto a pessoa usa qualquer tela, o app agora volta para a tela de entrar, em vez de ficar mostrando erro até ser fechado e aberto de novo.

SessionStore registra o aviso de sessão encerrada no começo de hydrate(), e não mais num
Task do init (uma instância descartada pela reconstrução da raiz sobrescrevia o aviso). O
catch de sessionExpired em resolveHouseholdState leva a .signedOut quando o aviso não levou,
sem limpar nem desregistrar o aparelho duas vezes; sessionUnavailable (Keychain ilegível
agora) mantém o estado. Parâmetros do init iguais aos do plano anterior. Achado A3.

<linha Co-Authored-By indicada pelo harness da sessão executora>
EOF
```

---

### Task 3: Login com Microsoft sem cache de tokens no aparelho (A4)

**Files:**
- Modify: `client/FridgeMagnet/Core/Auth/MicrosoftSignInService.swift` (arquivo inteiro abaixo; `MicrosoftSignInResult`, `MicrosoftSignInError` e `MicrosoftSignInServiceProtocol` ficam iguais)
- Test: `client/FridgeMagnetTests/MicrosoftSignInServiceTests.swift`

**Interfaces:**
- Consumes: `MicrosoftSignInResult`, `MicrosoftSignInError`, `MicrosoftSignInServiceProtocol` (iguais); `LoginViewModel` continua criando `MicrosoftSignInService()` sem argumento.
- Produces:
  - `protocol MicrosoftIdentityClient { func acquireIdentity() async -> Result<MicrosoftSignInResult, MicrosoftSignInError>; func removeAllCachedAccounts() throws }`.
  - `MicrosoftSignInService.init(makeClient: @escaping ClientFactory = MSALIdentityClient.make)`, com `typealias ClientFactory = @Sendable () async -> Result<any MicrosoftIdentityClient, MicrosoftSignInError>`.
  - `struct MSALIdentityClient: MicrosoftIdentityClient` com `static func make() async -> Result<any MicrosoftIdentityClient, MicrosoftSignInError>`.

- [ ] **Step 0: Linha de base**

Run: a linha "antes" da Global Constraint de avisos com `<ARQS>` = `MicrosoftSignInService|MicrosoftSignInServiceTests`.
Expected: `** TEST SUCCEEDED **`; antes de `fim-compilados`, `MicrosoftSignInService.swift`; antes de `fim-avisos-antes`, o aviso sabido `MicrosoftSignInService.swift: warning: no 'async' operations occur within 'await' expression [#UnnecessaryEffectMarker]` (do `await MSALWebviewParameters(...)` do ramo macOS). Se ele faltar e `grep -n "await MSALWebviewParameters" client/FridgeMagnet/Core/Auth/MicrosoftSignInService.swift` achar a linha, a compilação não foi do zero: a linha de base não vale. O arquivo novo mantém esse `await`, então o mesmo aviso continua depois, com o mesmo texto, e não conta como novo. Outros avisos do arquivo (achado M6) entram na linha de base do mesmo jeito.

- [ ] **Step 1: Escrever os testes que falham**

`client/FridgeMagnetTests/MicrosoftSignInServiceTests.swift`:

```swift
import XCTest
import Synchronization
@testable import FridgeMagnet

private struct FakeCacheFailure: Error {}

/// Dublê do SDK da Microsoft: guarda "contas" em memória como o MSAL guarda no Keychain — o
/// login bem-sucedido deixa a conta dele no cache, e só `removeAllCachedAccounts()` apaga.
/// Nenhum teste abre janela nem toca o Keychain.
private final class FakeMicrosoftIdentityClient: MicrosoftIdentityClient, Sendable {
    private struct State: Sendable {
        var cachedAccounts: [String]
        var accountsSeenWhenFlowOpened: [String]?
        var removeAllCalls = 0
    }

    private let state: Mutex<State>
    private let outcome: Result<MicrosoftSignInResult, MicrosoftSignInError>
    private let removalFails: Bool

    init(
        leftoverAccounts: [String] = [],
        outcome: Result<MicrosoftSignInResult, MicrosoftSignInError>,
        removalFails: Bool = false
    ) {
        self.state = Mutex(State(cachedAccounts: leftoverAccounts))
        self.outcome = outcome
        self.removalFails = removalFails
    }

    var cachedAccounts: [String] { state.withLock { $0.cachedAccounts } }
    var accountsSeenWhenFlowOpened: [String]? { state.withLock { $0.accountsSeenWhenFlowOpened } }
    var removeAllCalls: Int { state.withLock { $0.removeAllCalls } }

    func acquireIdentity() async -> Result<MicrosoftSignInResult, MicrosoftSignInError> {
        let succeeded: Bool
        if case .success = outcome { succeeded = true } else { succeeded = false }
        state.withLock { current in
            current.accountsSeenWhenFlowOpened = current.cachedAccounts
            if succeeded { current.cachedAccounts.append("conta-deste-login") }
        }
        return outcome
    }

    func removeAllCachedAccounts() throws {
        let fails = removalFails
        try state.withLock { current in
            current.removeAllCalls += 1
            if fails { throw FakeCacheFailure() }
            current.cachedAccounts.removeAll()
        }
    }
}

/// Achado A4 do code review de 06/11/2026: o token da Microsoft é usado uma vez na troca por
/// sessão e não fica no aparelho (R3, T04), como o Google já fazia.
final class MicrosoftSignInServiceTests: XCTestCase {
    private let signedIn = MicrosoftSignInResult(identityToken: "ms-id-token", displayName: "Ana")

    func testSuccessfulSignInLeavesNoMicrosoftAccountOnDevice() async {
        let sdk = FakeMicrosoftIdentityClient(outcome: .success(signedIn))
        let service = MicrosoftSignInService(makeClient: { .success(sdk) })

        let result = await service.signIn()

        XCTAssertEqual(try? result.get().identityToken, "ms-id-token")
        XCTAssertEqual(sdk.cachedAccounts, [], "o token da Microsoft cumpriu o papel e não fica no aparelho")
    }

    func testAccountLeftOnDeviceIsRemovedBeforeTheFlowOpens() async {
        let sdk = FakeMicrosoftIdentityClient(leftoverAccounts: ["conta-anterior"], outcome: .success(signedIn))
        let service = MicrosoftSignInService(makeClient: { .success(sdk) })

        _ = await service.signIn()

        XCTAssertEqual(sdk.accountsSeenWhenFlowOpened, [], "quem entrou antes neste aparelho não aparece no fluxo")
        XCTAssertEqual(sdk.cachedAccounts, [])
    }

    func testCancelledSignInAlsoLeavesCacheEmpty() async {
        let sdk = FakeMicrosoftIdentityClient(leftoverAccounts: ["conta-anterior"], outcome: .failure(.cancelled))
        let service = MicrosoftSignInService(makeClient: { .success(sdk) })

        let result = await service.signIn()

        XCTAssertThrowsError(try result.get()) { error in
            XCTAssertEqual(error as? MicrosoftSignInError, .cancelled)
        }
        XCTAssertEqual(sdk.cachedAccounts, [])
    }

    func testCacheRemovalFailureDoesNotBlockSignIn() async {
        let sdk = FakeMicrosoftIdentityClient(outcome: .success(signedIn), removalFails: true)
        let service = MicrosoftSignInService(makeClient: { .success(sdk) })

        let result = await service.signIn()

        XCTAssertEqual(try? result.get().identityToken, "ms-id-token", "recusar o login não apagaria nada")
        XCTAssertEqual(sdk.removeAllCalls, 2, "tenta esvaziar antes e depois do fluxo")
    }

    /// Sem client ID a fábrica não cria cliente, então não existe fluxo a abrir: o teste
    /// confere só que o erro chega como `configurationFailure` (standby de OAuth, F1-01).
    func testMissingConfigurationIsReportedAsConfigurationFailure() async {
        let service = MicrosoftSignInService(makeClient: { .failure(.configurationFailure) })

        let result = await service.signIn()

        XCTAssertThrowsError(try result.get()) { error in
            XCTAssertEqual(error as? MicrosoftSignInError, .configurationFailure)
        }
    }
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `xcodegen generate --spec client/project.yml && xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO -only-testing:FridgeMagnetTests/MicrosoftSignInServiceTests`
Expected: falha de compilação em `MicrosoftSignInServiceTests.swift`: `cannot find type 'MicrosoftIdentityClient' in scope` e `argument passed to call that takes no arguments` (ou `extra argument 'makeClient' in call`).

- [ ] **Step 3: Implementar**

`client/FridgeMagnet/Core/Auth/MicrosoftSignInService.swift` inteiro:

```swift
import Foundation
import MSAL

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Resultado do fluxo real do MSAL na autoridade `common`: o id_token assinado (D-12, usado
/// uma única vez para trocar por sessão no backend e descartado) e o nome de exibição, lido
/// da conta MSAL quando disponível.
struct MicrosoftSignInResult: Sendable {
    var identityToken: String
    var displayName: String?
}

enum MicrosoftSignInError: Error, Equatable {
    case cancelled
    case missingPresentingSurface
    case missingIdentityToken
    case configurationFailure
    case other(String)
}

protocol MicrosoftSignInServiceProtocol: Sendable {
    func signIn() async -> Result<MicrosoftSignInResult, MicrosoftSignInError>
}

/// O pedaço do SDK da Microsoft que o login usa, atrás de um protocolo (achado A4 do code
/// review de 06/11/2026): o teste troca o SDK por um dublê e confere que nenhuma conta fica
/// guardada no aparelho.
protocol MicrosoftIdentityClient {
    /// Abre o fluxo interativo e devolve o id_token e o nome, ou o erro já traduzido.
    func acquireIdentity() async -> Result<MicrosoftSignInResult, MicrosoftSignInError>
    /// Apaga do cache local do SDK toda conta guardada neste aparelho, com os tokens dela.
    func removeAllCachedAccounts() throws
}

/// Ponte entre o MSAL e o contrato de domínio do FridgeMagnet — mesma forma de
/// `AppleSignInService`/`GoogleSignInService`: devolve `(identityToken, displayName?)`.
///
/// Token de terceiro nunca fica no aparelho (D-12, R3): o cache do MSAL é esvaziado antes de
/// abrir o fluxo (sobra de quem entrou antes neste aparelho não aparece) e depois de qualquer
/// resultado, como o Google faz com `signOut()`. Falha ao esvaziar não bloqueia o login: o
/// token já estaria no cache de qualquer jeito, e a próxima tentativa esvazia de novo.
struct MicrosoftSignInService: MicrosoftSignInServiceProtocol {
    typealias ClientFactory = @Sendable () async -> Result<any MicrosoftIdentityClient, MicrosoftSignInError>

    private let makeClient: ClientFactory

    init(makeClient: @escaping ClientFactory = MSALIdentityClient.make) {
        self.makeClient = makeClient
    }

    func signIn() async -> Result<MicrosoftSignInResult, MicrosoftSignInError> {
        let client: any MicrosoftIdentityClient
        switch await makeClient() {
        case .failure(let error):
            return .failure(error)
        case .success(let made):
            client = made
        }
        Self.clearCache(of: client)
        let result = await client.acquireIdentity()
        Self.clearCache(of: client)
        return result
    }

    private static func clearCache(of client: any MicrosoftIdentityClient) {
        try? client.removeAllCachedAccounts()
    }
}

/// Adaptador real do MSAL. A autoridade é sempre `common` — multi-tenant + contas pessoais
/// (D-01, o mesmo requisito que levou `MicrosoftTokenVerifier` a nunca fixar um `iss` literal
/// no backend). A `MSALPublicClientApplication` é recriada a cada login porque o client ID só
/// existe em runtime (lido do `Info.plist`); uma instância guardada não traria benefício e
/// seria um segundo ponto de estado global.
struct MSALIdentityClient: MicrosoftIdentityClient {
    private let application: MSALPublicClientApplication
    private let webviewParameters: MSALWebviewParameters

    /// Lido do `Info.plist` (`MICROSOFT_CLIENT_ID`, substituído pelo XcodeGen a partir do
    /// ambiente no momento de `xcodegen generate` — mesmo padrão de `GIDClientID`).
    private static var clientID: String? {
        Bundle.main.object(forInfoDictionaryKey: "MicrosoftClientID") as? String
    }

    static func make() async -> Result<any MicrosoftIdentityClient, MicrosoftSignInError> {
        guard let clientID = Self.clientID, !clientID.isEmpty else {
            return .failure(.configurationFailure)
        }

        guard let authorityURL = URL(string: "https://login.microsoftonline.com/common") else {
            return .failure(.configurationFailure)
        }

        let application: MSALPublicClientApplication
        do {
            let authority = try MSALAADAuthority(url: authorityURL)
            let config = MSALPublicClientApplicationConfig(clientId: clientID, redirectUri: nil, authority: authority)
            application = try MSALPublicClientApplication(configuration: config)
        } catch {
            return .failure(.configurationFailure)
        }

        #if os(iOS)
        guard let presenter = await Self.topmostViewController() else {
            return .failure(.missingPresentingSurface)
        }
        let webviewParameters = await MSALWebviewParameters(authPresentationViewController: presenter)
        #elseif os(macOS)
        // MSALViewController é NSViewController no macOS — não NSWindow diretamente
        // (MSALWebviewParameters.h) — a janela precisa ter um `contentViewController`.
        guard let presenter = await Self.keyWindow()?.contentViewController else {
            return .failure(.missingPresentingSurface)
        }
        let webviewParameters = await MSALWebviewParameters(authPresentationViewController: presenter)
        #endif

        return .success(MSALIdentityClient(application: application, webviewParameters: webviewParameters))
    }

    func acquireIdentity() async -> Result<MicrosoftSignInResult, MicrosoftSignInError> {
        let interactiveParameters = MSALInteractiveTokenParameters(
            scopes: ["openid", "profile", "email"],
            webviewParameters: webviewParameters
        )
        return await withCheckedContinuation { continuation in
            application.acquireToken(with: interactiveParameters) { result, error in
                continuation.resume(returning: Self.mapResult(result, error))
            }
        }
    }

    /// O app nunca usa o cache do MSAL (o id_token vale uma troca só), então toda conta que
    /// estiver lá é sobra: apaga todas as que o SDK lista para este client ID.
    func removeAllCachedAccounts() throws {
        for account in try application.allAccounts() {
            try application.remove(account)
        }
    }

    private static func mapResult(
        _ result: MSALResult?,
        _ error: Error?
    ) -> Result<MicrosoftSignInResult, MicrosoftSignInError> {
        if let error {
            let nsError = error as NSError
            if nsError.domain == MSALErrorDomain, nsError.code == MSALError.userCanceled.rawValue {
                return .failure(.cancelled)
            }
            return .failure(.other(error.localizedDescription))
        }
        guard let result, let idToken = result.idToken else {
            return .failure(.missingIdentityToken)
        }
        let displayName = result.account.username
        return .success(MicrosoftSignInResult(identityToken: idToken, displayName: displayName))
    }

    #if os(iOS)
    @MainActor
    private static func topmostViewController() -> UIViewController? {
        guard
            let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
            let root = scene.windows.first(where: \.isKeyWindow)?.rootViewController
        else {
            return nil
        }
        var top = root
        while let presented = top.presentedViewController {
            top = presented
        }
        return top
    }
    #elseif os(macOS)
    @MainActor
    private static func keyWindow() -> NSWindow? {
        NSApplication.shared.keyWindow ?? NSApplication.shared.windows.first
    }
    #endif
}
```

Os nomes Swift `allAccounts()` e `remove(_:)` vêm de `allAccounts:` e `removeAccount:error:` em `MSALPublicClientApplication.h` (linhas 104 e 200 no pacote resolvido em 2.18.1). Se o compilador não os achar, confira essas duas declarações no cabeçalho do pacote resolvido no worktree e use o nome que o Xcode mostrar no "Jump to Definition"; não mude a lógica.

- [ ] **Step 4: Rodar e ver passar**

Run: o comando do Step 2, com mais `-only-testing:FridgeMagnetTests/LoginViewModelTests`.
Expected: `** TEST SUCCEEDED **`, `MicrosoftSignInServiceTests` com 5 testes e `LoginViewModelTests` sem mudança.
Run: `grep -rn "removeAccount\|remove(account)" client/FridgeMagnet/Core/Auth/MicrosoftSignInService.swift`
Expected: só a linha `try application.remove(account)` (o comentário antigo que prometia a remoção sumiu).
Run: a linha "depois" da Global Constraint de avisos, com o mesmo `<ARQS>` do Step 0.
Expected: `** TEST SUCCEEDED **` e `0`.

- [ ] **Step 5: Commit**

```bash
git add client/FridgeMagnet/Core/Auth/MicrosoftSignInService.swift client/FridgeMagnetTests/MicrosoftSignInServiceTests.swift
git commit -F- <<'EOF'
fix(auth): login com Microsoft não deixa token da Microsoft no aparelho

Em linguagem simples: depois de entrar com a conta da Microsoft, o aparelho apaga o que a Microsoft tinha guardado sobre essa conta, para que ninguém que pegue o aparelho depois consiga usar esse acesso.

MicrosoftSignInService passa a usar o SDK atrás do protocolo MicrosoftIdentityClient
(adaptador MSALIdentityClient) e esvazia o cache do MSAL antes de abrir o fluxo e depois de
qualquer resultado, removendo toda conta de allAccounts(). Falha ao esvaziar não bloqueia o
login. Testes com dublê do SDK. Achado A4.

<linha Co-Authored-By indicada pelo harness da sessão executora>
EOF
```

---

## Fim do plano

- [ ] Run: `cd backend && swift test`. Expected: `Executed N tests, with 0 failures` (o backend não mudou neste plano; a suíte confirma o ramo inteiro).
- [ ] Run: a suíte inteira do cliente (Global Constraints). Expected: `** TEST SUCCEEDED **`.
- [ ] Encerrar com `superpowers:finishing-a-development-branch`; o Joel escolhe entre merge, PR, manter ou descartar.

## Verificação humana (do Joel — nunca marcar como feita sem o relato dele)

Pré-requisitos: backend local rodando (`cd backend && swift run`, com o banco local) e o app no Mac ou no Simulador, apontado para o backend local, com login pela Apple.

1. **Renovação depois do acesso vencido, sem regressão (A3).** Este passo só confere que a renovação continua funcionando no app real. Ações em sequência não provocam duas renovações ao mesmo tempo, e o código antigo também passaria; a renovação simultânea de duas telas é provada pelos testes automáticos da Task 1. Entre, abra o Mural e deixe o app parado por 16 minutos (o token de acesso dura 15). Volte e, em seguida, role o mural, toque num recado e troque para a aba Casa. Esperado: o app continua dentro da conta. No terminal do backend, nesse momento, há **uma** linha `POST /api/v1/auth/refresh` e nenhuma mensagem "refresh token reapresentado após rotação — revogando família".
2. **Sessão encerrada no servidor leva ao login (A3).** Com o app aberto na aba Casa, rode no terminal `psql -h 127.0.0.1 -U fridgemagnet_owner -d fridgemagnet_dev -c "UPDATE refresh_tokens SET revoked_at = now() WHERE revoked_at IS NULL;"` (pede a senha do papel dono do banco local). Espere 16 minutos e toque num recado ou troque para a aba Mural. Esperado: o app vai para a tela de entrar, sem ficar preso em mensagem de erro.
3. **Login real com Microsoft (A4, só quando o standby de OAuth acabar).** Com o client ID da Microsoft configurado, entre com uma conta Microsoft. Esperado: o login termina e a casa aparece, como antes da mudança.
4. **Cache da Microsoft vazio e grupo de Keychain (A4 + pergunta aberta 3; técnico).** Logo depois do passo 3, rodando pelo Xcode, pause o app (Debug > Pause) e no console do depurador rode `expr -l Swift -- import MSAL` e depois `expr -l Swift -- do { let app = try MSALPublicClientApplication(clientId: Bundle.main.object(forInfoDictionaryKey: "MicrosoftClientID") as! String); print(try app.allAccounts().count) } catch { print(error) }`. Esperado: `0`. Se sair um erro em vez de número (por exemplo, falta de permissão no Keychain), o cache do MSAL não está usando o grupo declarado no app: a limpeza deste plano falha em silêncio, e a pergunta aberta 3 precisa de decisão antes de dar o A4 por fechado. Relate a saída exata, sem colar nenhum token. Se houver no mesmo aparelho outro app seu com login da Microsoft, confira que ele continua com a conta dele.
5. **Aparelho dividido (A4 + pergunta aberta 1).** Saia da conta (botão do plano push-e-sessao) e toque de novo em "Continuar com Microsoft". Relate se a página da Microsoft já mostra a conta anterior escolhida: é o cookie da página, não o cache do app, e a resposta orienta a pergunta aberta 1.
6. **Uma janela só no Mac (pergunta aberta 4).** No Mac, com o app aberto e dentro da conta:
   - no Terminal, rode `open "fridgemagnet://join/TESTE"`. Esperado: nenhuma janela nova; o link vai para a janela aberta;
   - abra o menu Visualizar. Esperado: sem "Mostrar Barra de Abas" e sem "Mostrar Todas as Abas"; o menu Janela também não oferece juntar janelas nem mover aba;
   - o menu Arquivo continua sem "Nova Janela", e Command N abre um recado novo;
   - feche a janela e clique no ícone do app no Dock. Esperado: volta uma janela, uma só.
   Se algum caminho abrir uma segunda janela, relate qual: nela, repita o passo 2 depois de fechar a outra. Esperado com uma janela só: o app vai para a tela de entrar.

---

## Self-review

- **Cobertura:** A3 → Task 1 (renovação única, aviso em qualquer tela, caminho sem sessão, Keychain ilegível sem fim de sessão, reenvio do aparelho em qualquer renovação, reenvio que sobrevive ao cancelamento da tela, 401 dentro do reenvio sem trava nem laço) e Task 2 (login de ponta a ponta, registro só na instância guardada, uma limpeza e um desregistro só, sessão já apagada sem chamar o servidor, Keychain ilegível mantendo o estado). A4 → Task 3 (cache vazio no sucesso, no cancelamento e com sobra; falha ao esvaziar não bloqueia). Conferência com conta real e grupo de Keychain do MSAL → verificação humana 3 a 5; várias janelas → `AppSingleWindowTests` (link externo e abas) e verificação humana 6.
- **Tipos:** `SessionCoordinator(loadSession:)`, `SessionCoordinator.refresh(using:)`, `RefreshOutcome.renewed/.rejected`, `sessionEstablished()`, `KeychainTokenStore.StoredSession`/`load()`, `APIClientError.sessionUnavailable`, `APIClient.session`, `init(transport:baseURL:session:)`, `MicrosoftIdentityClient.acquireIdentity()/removeAllCachedAccounts()`, `MicrosoftSignInService(makeClient:)` e `MSALIdentityClient.make()` são iguais em Interfaces, código e testes. `SessionStore(apiClient:notificationClearer:devicePush:)`, `FakeAccountNotificationClearer` e `FakeDevicePushSession` vêm das Tasks 5 e 7 do plano anterior, conferidos no Step 0 da Task 2.
- **Nomes de teste sem colisão:** `RotatingRefreshTransport`, `LockableKeychain`, `CallCounter`, `FakeMicrosoftIdentityClient` e `FakeCacheFailure` são `private`; `Flag`, `ServerWire`, `FakeAccountNotificationClearer` e `FakeDevicePushSession` já existem e são reusados; nenhum novo tipo interno repete `FakeTransport`, `SignalGate`, `SessionStubTransport` ou os falsos do plano anterior.
- **Testes que passam antes da correção (guarda):** na Task 2, `testSessionEndedOnAnotherScreenTakesTheAppToLogin`, `testHydrateWithEndedSessionSignsOutAndClearsOnce`, `testSessionEndingWithoutRegisteredHandlerStillGoesToLogin` e `testSessionAlreadyGoneOnAnotherScreenTakesTheAppToLoginWithoutCallingServer`; o Step 2 diz isso. Na Task 1, o controle `testScreensWithSeparateCoordinatorsRenewTwiceAndTheServerEndsTheSession` reproduz o defeito de propósito.
- **Teste quase determinístico:** `testTwoScreensWithExpiredAccessTokenShareOneRenewal` tem uma janela de corrida sem defeito (comentário do teste); a orientação de rodar de novo uma vez está no comentário e no Step 4 da Task 1.
- **Checagem de avisos do zero:** os dois `xcodebuild` de cada checagem usam uma pasta de build nova, e a linha de base só vale com a prova de compilação (arquivos da tarefa em `SwiftCompile` e os avisos sabidos de `SessionStore.swift` e `MicrosoftSignInService.swift`).
- **Nenhum teste toca o app hospedeiro nem o sistema:** todo `APIClient` de teste tem coordenador próprio ou criado no teste (`testAppClientsShareOneCoordinatorAndInjectedClientsDoNot`); todo `SessionStore` de teste recebe `FakeAccountNotificationClearer` e `FakeDevicePushSession`; o MSAL real nunca é criado em teste.
- **Telas:** nenhum arquivo de `client/FridgeMagnet/Features/**` é editado; a conferência de pontos de chamada é por `grep` (Task 1, Step 4).
- **Proporção:** o código dos três arquivos de produção e dos dois de teste está inteiro porque o pedido do grupo exige código completo; não há outra cópia dele no plano. Os trechos de `KeychainTokenStore.swift`, `SessionStore.swift` e `PushRegistrationService.swift` são só os blocos que mudam; o `init` do `SessionStore` é descrito como remoção, porque o texto dele vem do plano anterior.

---

## Crítica não acatada

Nenhum item da crítica independente de 29/11/2026 ficou sem correção; todos foram conferidos no código. Onde a crítica oferecia duas saídas, ficou registrada a escolha:
- **Teste das duas telas** (`testTwoScreensWithExpiredAccessTokenShareOneRenewal`): comentário "quase determinístico" com a regra de rodar de novo uma vez, em vez de um gancho de teste no coordenador. O gancho seria código de produção só para teste, e a corrida que sobra não esconde defeito: o resultado ruim (`sessionEnded`) falha sempre.
- **Keychain gravado e apagado fora do coordenador:** registrado em "Risco residual" e na pergunta aberta 2, com o caminho de correção descrito, em vez de corrigido aqui (M3 e M8 estão fora do escopo; `APIClient.swift:464-468` e `:93`).
- **Keychain ilegível:** corrigido no plano (leitura com status, erro `sessionUnavailable` sem aviso), em vez de só registrado, porque é o próprio plano que passa a avisar no caminho sem sessão.
- **Grupo de Keychain do MSAL e várias janelas no macOS:** só registrados (perguntas abertas 3 e 4), como a crítica pediu: são decisões do Joel. Atualização da execução: a revisão da Task 2 mostrou que a janela única que o ramo já adotava tinha dois caminhos abertos (link externo e abas), e eles foram fechados; a escolha entre janela única e lista de assinantes continua na pergunta aberta 4.
- **Prova de compilação na linha de base:** além dos avisos sabidos que a crítica sugeriu, o plano exige o `SwiftCompile` de cada arquivo da tarefa no log. Os avisos sabidos foram conferidos nos logs de build de macOS desta máquina (`SessionStore.swift:25:59` e `MicrosoftSignInService.swift:74:33`, 29/11/2026). Nos mesmos logs, `PushRegistrationService.swift` não tem aviso de captura fraca, porque a tarefa externa dele já captura `[weak self]` (`PushRegistrationService.swift:104`). Por isso a Task 1 não exige aviso sabido nos arquivos dela e usa o de `MicrosoftSignInService.swift` como prova extra.

---

## Nota da execução do plano de push e sessão

Escrita em 30/11/2026, depois dos commits `888ca9a` e `3b1d8ea` do ramo `fix/review-critico-altos`, que corrigiram um achado da revisão final do plano `2026-11-29-correcoes-push-e-sessao.md`: com rede fraca, a renovação que já estava na rede gravava a sessão de volta depois de "Sair da conta". **A pergunta aberta 2 foi respondida: tratar** (decisão do orquestrador). Uma parte dela já está no código. O executor deste plano reaproveita o que segue e não cria uma segunda guarda.

**O que já existe**

- `KeychainTokenStore` (`client/FridgeMagnet/Core/Auth/KeychainTokenStore.swift`) tem uma trava única do processo, `private static let lock = Mutex(())`, do módulo `Synchronization` da biblioteca padrão. Toda operação pública passa por ela: `save`, `read` e `delete`, como antes, e mais três operações atômicas:
  - `take() -> TokenPair?`: lê e apaga numa vez só (sair da conta);
  - `replace(ifRefreshTokenIs:with:) -> Bool`: grava o par só se a sessão guardada ainda tiver aquele refresh token;
  - `delete(ifRefreshTokenIs:) -> Bool`: apaga só nas mesmas condições.

  O acesso direto ao Keychain fica em `unlockedSave`, `unlockedRead` e `unlockedDelete`, que são privados e só rodam com a trava tomada. A trava é síncrona e não tem espera dentro, por isso nada de outro ator (outra instância de `APIClient`, o `SessionStore` no ator principal) intercala entre comparar e gravar. Um ator global faria o mesmo, mas obrigaria a pôr `await` em toda leitura da sessão.
- `APIClient.doRefresh` compara antes de gravar. A renovação guarda o par lido no começo (`current`). Na recusa, chama `delete(ifRefreshTokenIs: current.refreshToken)` e só chama `onSessionExpired` se apagou de fato. No 200, chama `replace(ifRefreshTokenIs: current.refreshToken, with: pair)`. Se a sessão mudou ou sumiu, o par novo é descartado, `onSessionEstablished` não é chamado, a requisição termina em `APIClientError.sessionExpired` e `revokeDiscardedSession(_:)` (privado) manda o par descartado para `POST /auth/logout`. O envio é em melhor esforço, sem token de push e sem ninguém esperar.
- `APIClient.beginLogout(apnsToken:) -> Task<Void, Never>?` substituiu o antigo `logout` (o Mapa e a Task 1 deste plano ainda falam em `logout`). Ele usa `take()`.
- `SessionStore` tem `private var sessionGeneration`, que muda em `signIn` (logo depois de `createSession`) e em `markSignedOut`. `resolveHouseholdState` só aplica o resultado se o contador ainda for o mesmo de quando a chamada saiu.
- Testes: `client/FridgeMagnetTests/SessionRaceTests.swift` tem `HeldResponseTransport` (interno: segura a primeira chamada de cada rota marcada até o teste responder), `raceTestBaseURL` (interno) e `APIClientSessionRaceTests`. `client/FridgeMagnetTests/SessionStoreHouseholdRaceTests.swift` tem `SessionStoreHouseholdRaceTests`. Mais três testes em `KeychainTokenStoreTests`. Os nomes novos deste plano não podem repetir esses.

**O que muda na execução deste plano**

- No `SessionCoordinator.runRefresh` da Task 1, troque `KeychainTokenStore.delete()` por `delete(ifRefreshTokenIs: current.refreshToken)`, com o aviso só quando ele devolver `true`. Troque `KeychainTokenStore.save(pair)` por `replace(ifRefreshTokenIs: current.refreshToken, with: pair)`; quando ele devolver `false`, revogue o par descartado e lance `sessionExpired` sem chamar `sessionEstablished`. Leve `revokeDiscardedSession` para onde a renovação passar a morar. Com o trecho do plano como está, `APIClientSessionRaceTests` volta a falhar.
- `KeychainTokenStore.load()` precisa passar pela mesma trava: o corpo do plano vira o `unlockedLoad()` privado, e `load()` vira `lock.withLock { _ in unlockedLoad() }`. `unlockedRead()` e as comparações podem partir dele. Se o Keychain estiver ilegível na hora de comparar (`.unavailable`), a comparação conta como "mudou": o par é descartado e revogado, porque a gravação falharia do mesmo jeito.
- Com a comparação, a renovação atrasada se descarta sozinha. O "`logout` esperando a renovação em voo", que a pergunta aberta 2 previa, deixa de ser necessário.
- **Task 2, ramo `catch APIClientError.sessionExpired` de `resolveHouseholdState`: o trecho do plano, como está, volta a derrubar a sessão nova.** A correção mudou um contrato: agora a renovação lança `sessionExpired` **sem** chamar o aviso de sessão encerrada em dois casos de propósito, quando a sessão guardada mudou durante a renovação (o par é descartado) e quando a recusa chega de uma sessão que já não é a guardada (`delete(ifRefreshTokenIs:)` devolve `false`). Com o `if state != .signedOut { await handleSessionExpired() }` do Step 3, um `hydrate` antigo cuja renovação é descartada depois de um login novo encontra `.inHousehold` e encerra a conta nova: tela de entrar, aparelho fora dos avisos e lembretes apagados, com a sessão nova ainda no Keychain. O ramo novo precisa começar por `guard generation == sessionGeneration else { return }` (o `generation` que `resolveHouseholdState` já guarda no começo), e só depois o `if state != .signedOut`. Sem isso, `APIClientSessionRaceTests.testRefusedRenewalOfPreviousSessionDoesNotSignNewAccountOut` falha com `("signedOut") is not equal to ("inHousehold")`, `signOutCount` 1 e `clearCount` 1. Isso foi conferido em 30/11/2026, aplicando o trecho do plano de forma temporária. Com a guarda, `APIClientSessionRaceTests`, `SessionStoreHouseholdRaceTests` e `SessionStoreTests` passam. O teste não pode ser afrouxado: ele é a prova do defeito. O comentário desse `catch` no código de hoje já explica os dois casos. A guarda não cobre a renovação dupla entre instâncias, em que uma é recusada depois de a outra gravar sem que o contador mude. Esse caso deixa de existir com o coordenador da Task 1, que faz uma renovação só por vez.
- **Logout no servidor com refresh token já rotacionado** (commit da rodada 2 deste achado, em `SessionService.revoke`): na corrida de rede fraca, a renovação com R0 chega ao servidor antes do logout com o mesmo R0 e o token do aparelho. O servidor agora trata esse R0 rotacionado e não vencido como o fim daquele login: revoga a família inteira, incluindo o par que a renovação acabou de emitir, devolve o `user_id` e desliga o aparelho. Isso vale mesmo se o app fechar antes de a resposta da renovação chegar. Um token revogado pelo próprio logout (`replaced_by_id` nulo) continua sem valer. O contrato HTTP não mudou. `revokeDiscardedSession` continua sem o token de push, porque o desligamento já vai com o logout. O coordenador deste plano não precisa guardar o token de push.

**O que continua aberto na pergunta 2**

- Uma requisição antiga pode ser repetida com a conta nova. Se a requisição saiu com o access token da conta anterior e volta com 401 depois de um login novo, a renovação lê o par que estiver guardado (o da conta nova), renova, e a requisição é repetida como a conta nova. A comparação de hoje não pega esse caso, porque a renovação começa já com o par novo. Um caminho possível: `KeychainTokenStore` ganha um número de sessão que muda em `save` (login), `take` e `delete`, mas não em `replace`. `send` guarda esse número quando a requisição sai e, no 401, só renova se ele não tiver mudado. Se mudou, a requisição termina em `sessionExpired`, sem aviso.
