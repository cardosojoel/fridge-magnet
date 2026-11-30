# Aplicação do MaterialDesign nas telas (Plano B) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ligar o pacote `MaterialDesign` (pasta `desing-system/`, Plano A) ao app e migrar todas as telas entregues para ele, em degraus com a suíte do cliente verde a cada tarefa, terminando com a remoção da fachada antiga (`FMSpacing`, `FMTypography`, `FMColor`, `FMLayout`) e de todo material translúcido.

**Architecture:** O app consome o pacote como dependência SwiftPM local declarada no `client/project.yml` (mesmo molde do `Shared/`), e os testes do pacote entram no scheme do cliente. O tema (azul ou rosa) é resolvido uma vez na raiz (`RootView`) a partir da escolha guardada no aparelho e desce pelo ambiente; as telas só usam papéis (`.md(...)`), `mdTypography` e componentes `MD*`. Os componentes compostos que recebem dados do app (reações, comentário, menções, selos, carrossel, mapa, campos do compose, esqueleto) continuam em `client/FridgeMagnet/DesignSystem/` com os mesmos nomes e inicializadores, reescritos sobre o pacote, para as telas migrarem uma a uma.

**Tech Stack:** Swift 6 (modo 6, concorrência estrita), SwiftUI, XcodeGen 2.46, Xcode 27.2, XCTest no cliente; pacote local `MaterialDesign` (Plano A). Nenhuma dependência nova.

**Spec:** `docs/superpowers/specs/2026-11-29-material-design-system-design.md` (autoridade). Superfície pública do pacote: `docs/superpowers/plans/2026-11-29-material-design-system-pacote.md` (Plano A) — use só os nomes de lá. Pontos de troca por arquivo: `.backup/material-recon-2026-11-29/uso-casca.md`, `uso-mural.md`, `ds-atual.md`.

## Global Constraints

- **Pré-requisito:** o Plano A está concluído no mesmo ramo (`desing-system/` existe e `cd desing-system && swift test` passa). Este plano não edita nada em `desing-system/`, `backend/` nem `Shared/`; se faltar API no pacote, pare e relate (não invente).
- Escopo: só `client/` e este arquivo de plano. Não ler `.env*`, `*.p8`, `*.pem`, `*.key` nem `client/Local.xcconfig` (só copiá-lo, Task 1). Nenhum segredo, nenhuma dependência nova.
- **Nenhuma mudança de comportamento, de contrato com o backend ou de texto**, salvo o que o desenho lista: os textos novos de `FMCopy` da Task 1; a barra superior do Material nas raízes (Mural, Casa) e no compose; o título de Arquivados indo para a barra do sistema; o contêiner de navegação no lugar do `TabView` (efeito aceito: a Casa passa a carregar já na abertura); o tremor do código desligado com "Reduzir movimento"; controle desabilitado com cara de desabilitado. Regras do contrato antigo que seguem: ordem do conteúdo do cartão, erro sempre inline, nenhum texto fora de `FMCopy`, cancelar sem diálogo de descarte. Toda decisão de quem vê cada ação continua vindo dos sinais do servidor (`isMine`, `canPin`, `canArchive`, `myRole`).
- Swift 6 com **zero aviso novo** (conferido pela Verificação do cliente). Arquivo que usa o pacote faz `import MaterialDesign`. Lógica pura nova é `static` (funções sem estado); tipos do pacote que não são `Sendable` (`MDSegment`, `MDNavigationDestination`) nunca ficam em `static let`: use `static var` calculada. Classe de teste nova: `@MainActor final class …Tests: XCTestCase`, com `@testable import FridgeMagnet` e `import MaterialDesign`.
- **Em arquivo migrado não sobra:** `FMSpacing`, `FMTypography`, `FMColor`, `FMLayout`, `FMCard`, `.jkPrimary`, `jkGlassBackground`, `jkShimmerPlaceholder`, material translúcido, `.font(` (tipografia só por `mdTypography`), cor de sistema (`.secondary`, `.primary`, `.white`, `Color.red`, `Color.accentColor`, `Color.black.opacity`, `Color(.secondarySystemBackground)`, `Color(.controlBackgroundColor)`). Exceções: `Color.clear`; o preto e branco do botão da Apple no login. Comentários que citam token antigo passam a citar o novo.
- **Equivalências** (valem para todas as tarefas; o desenho não fixa outro valor):

| Antigo | Novo |
|---|---|
| `FMSpacing.xs/sm/md/lg/xl/xxl/xxxl` | `MDSpacing.s4/s8/s16/s24/s32/s48/s64` |
| `FMTypography.display` | `.mdTypography(.headlineMedium)`; exceções: nome do app no login e código do convite `.displaySmall` |
| `FMTypography.heading` | `.mdTypography(.titleLarge)` (título de folha: `MDSheetHeader`) |
| `FMTypography.body` | `.mdTypography(.bodyLarge)` |
| `FMTypography.body.weight(.semibold)` | `.mdTypography(.titleMedium)` |
| `FMTypography.label` | `.mdTypography(.bodyMedium)` |
| `FMTypography.label.weight(.semibold)` | `.mdTypography(.labelLarge)` |
| texto de apoio (`.secondary`) | `.foregroundStyle(.md(.onSurfaceVariant))` |
| texto padrão, `Color.primary` | `.foregroundStyle(.md(.onSurface))` |
| `FMColor.jkAccent` em texto ou ícone | `.foregroundStyle(.md(.primary))` |
| `FMColor.jkDestructive` em texto | `.foregroundStyle(.md(.error))` |
| `FMColor.jkCardSurfaceBase`, `Color(.secondarySystemBackground)`, `Color(.controlBackgroundColor)` | `MDRoleStyle(.surfaceContainerHighest)` |
| véu `Color.black.opacity(0.35)` | `MDRoleStyle(MDScrimMetrics.color, opacity: MDScrimMetrics.opacity)` (0,32, token do Material, Plano A Task 9) |
| texto branco sobre foto | `FMOnPhotoLabel` (Task 3) |
| `jkGlassBackground()` | sai; fundo `.mdBackground()` na raiz (Task 2) e na raiz de cada tela de destino |
| `.thickMaterial` + `presentationCornerRadius` de folha | `.mdSheetStyle()` (mantém `presentationDetents` onde já existe) |
| `FMCard` | `MDCard(.filled)` (recado, membro); `MDCard(.outlined)` (formulários do onboarding) |
| `FMLayout.cardShape` / `cardCornerRadius` | `MDRoundedShape(MDCardMetrics.corner)` (12) |
| `FMLayout.controlShape` | `MDRoundedShape(.medium)` (12) |
| `FMLayout.minTapTarget` | `.mdTouchTarget()` ou `MDTouchTarget.minimum` |
| `FMLayout.memberRowMinHeight`, medidas do compose e do mapa | `FMAppMetrics.*` (Task 1) |
| `.jkPrimary` | `.buttonStyle(.md(.filled, fullWidth: true))` |
| botão de texto sem estilo ("Tentar de novo", "Agora não", "Cancelar" de folha) | `.buttonStyle(.md(.text))`; `.md(.text, fullWidth: true)` onde havia `.frame(maxWidth: .infinity)` |
| `.borderedProminent` + `tint` | `.buttonStyle(.md(.filled))` com `MDButtonLabel(title:systemImage:)` |
| botão só de ícone (`.plain` + 44) | `MDIconButton(systemImage:accessibilityLabel:action:)` |
| `TextField` | `MDTextField`; rótulo flutuante só no nome da casa e no código (texto atual como `label`, `placeholder: ""`) |
| `Picker(.segmented)` | `MDSegmentedButton` |
| `Divider()` | `MDDivider()` |
| `ProgressView()` | continua; o estilo `.mdCircular` vem da raiz (Task 2) |

- Continuam nativos, tingidos pelo `mdTheme` da raiz: `Picker(.menu)`, `DatePicker`, `Menu`, `confirmationDialog`, `alert`, `swipeActions`, `contextMenu`, `PhotosPicker`, a folha do `ShareLink`, `.refreshable`, `Map`, `NavigationStack`. O botão "Continuar com a Apple" fica próprio (não é Material).
- **Checagem de migração (C)**, com os arquivos da tarefa no lugar de `<arquivos>`:

```bash
grep -nE '\bFM(Spacing|Typography|Color|Layout)\b|\bFMCard\b|jkPrimary|jkGlassBackground|jkShimmerPlaceholder|(ultraThin|thin|regular|thick|ultraThick)Material|\.font\(|\.foregroundStyle\(\.(secondary|primary|white)\)|\.tint\(\.white\)|Color\.(secondary|primary|red|accentColor)|Color\.black\.opacity|secondarySystemBackground|controlBackgroundColor' <arquivos>; echo "fim-C: $?"
```
Antes da migração imprime ocorrências; depois, só `fim-C: 1`.

- **Verificação do cliente (V)**, da raiz do worktree (toda tarefa roda antes do commit):

```bash
G="$(git rev-parse --git-dir)"; MAIN="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
[ -f client/Local.xcconfig ] || cp "$MAIN/client/Local.xcconfig" client/Local.xcconfig   # cópia sem ler; ignorado pelo git
xcodegen generate --spec client/project.yml
xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'platform=macOS,arch=arm64' test CODE_SIGNING_ALLOWED=NO > "$G/fm-mac.log" 2>&1
grep -E '\*\* TEST (SUCCEEDED|FAILED) \*\*|Executed [0-9]+ tests?, with [0-9]+ failures?|Test run with [0-9]+ tests?.*(passed|failed)' "$G/fm-mac.log" | tail -n 4
xcodebuild -project client/FridgeMagnet.xcodeproj -scheme FridgeMagnet -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO > "$G/fm-ios.log" 2>&1
grep -E '\*\* BUILD (SUCCEEDED|FAILED) \*\*' "$G/fm-ios.log"
cat "$G/fm-mac.log" "$G/fm-ios.log" | grep -oE '(client/FridgeMagnet[A-Za-z]*|desing-system)/[^:]+\.swift:[0-9]+:[0-9]+: warning: .*' | sed -E 's/:[0-9]+:[0-9]+:/:/' | sort -u > "$G/fm-warn-now.txt"
comm -23 "$G/fm-warn-now.txt" "$G/fm-warn-base.txt"; echo "fim-avisos"
```
Esperado: `** TEST SUCCEEDED **`; `Executed N tests, with 0 failures` (N = contagem da tarefa anterior + testes novos desta); a partir da Task 1, uma linha `Test run with … passed` dos testes do pacote; `** BUILD SUCCEEDED **`; e nada antes de `fim-avisos`. Se o `cp` falhar (o checkout principal não tem o arquivo), pare e relate. **A comparação de avisos só enxerga arquivo recompilado** (achado da Task 1: num build incremental sem mudança de código, um aviso antigo some do log e a checagem dá falso "limpo"). Por isso a integração de cada grupo, a Task 11 e a conferência final rodam a V **do zero**: os dois `xcodebuild` ganham `-derivedDataPath "$(mktemp -d)"` (pasta apagada no fim), e a V só vale se os avisos da linha de base continuarem aparecendo (sinal de que houve compilação). Um aviso que já existia e só mudou de arquivo junto com o código que o gerava (os quatro do item B28 do code review) não é aviso novo: relate-o no fim da tarefa, sem corrigir o resto do B28.
- Commits: título `tipo(escopo): resumo`; linha em branco; `Em linguagem simples: <frase>`; linha em branco; detalhes técnicos; por último as linhas de autoria que o harness da sessão executora indicar. Só os arquivos da tarefa, no worktree, nunca na `main`.

## Review Focus

1. **Tema guardado ausente ou ilegível** (primeira abertura, valor antigo ou estranho no armazenamento do aparelho): o app abre azul e não trava. Teste: Task 2 `testNoChoiceFallsBackToBlue` e `testUnreadableStoredValueFallsBackToBlue`.
2. **Nome de membro ou autor nulo ou em branco** (Apple só manda o nome na primeira vez): chip vira `@Sem nome`, inicial vira `?` na Casa e `S` no comentário, como hoje. Testes: Task 3 `testInitialsForMissingOrBlankNames` e `testMentionChipFallsBackToUnnamed`.
3. **Menor iPhone suportado (375 de largura)**: as seis reações com área de 48 cabem numa linha dentro do cartão. Teste: Task 3 `testSixReactionsFitSmallestPhone`.
4. **Texto sobre foto clara** (legenda de data, "Falha no envio"): contêiner de superfície inversa, com contraste mínimo em todos os esquemas. Teste: Task 3 `testTextOnPhotoUsesInverseSurface`.
5. **Rolagem negativa** (puxar para atualizar, recuo de área segura): a barra superior não acende a sombra de "rolado" sem conteúdo por baixo dela. Teste: Task 5 `testTopBarScrollIgnoresBounceAndInsets`.

---

## Mapa de arquivos

```text
client/project.yml                                            Task 1
client/FridgeMagnet/DesignSystem/
  FMCopy.swift (movido de FMTheme.swift + textos novos)       Task 1
  FMAppMetrics.swift                                          Task 1
  FMThemePreference.swift                                     Task 2
  FMReactionBar.swift, FMCommentRow.swift, FMMonogramAvatar.swift,
  FMMentionChipRow.swift, FMBadges.swift                      Task 3
  FMPhotoCarousel.swift, FMLocationPreview.swift,
  FMComposeFields.swift, FMSkeleton.swift                     Task 4
  FMTopBarScroll.swift                                        Task 5
  FMTheme.swift, FMStyles.swift                               Tasks 1, 3, 4 (encolhem); Task 11 (apagados)
client/FridgeMagnet/Features/
  RootView.swift                                              Tasks 2, 5
  FMAppTab.swift                                              Task 5
  Onboarding/LoginView.swift, OnboardingView.swift, JoinByCodeView.swift      Task 6
  Household/DeviceThemeRow.swift, DebugCatalogRow.swift      Task 2
  Household/HouseholdView.swift                               Tasks 2 (duas linhas), 7
  Household/InviteSheet.swift, NotificationPrimerView.swift   Task 7
  Mural/MuralFeedView.swift, RecadoCard.swift                 Task 8
  Mural/RecadoDetailView.swift, ComposeRecadoView.swift       Task 9
  Mural/MentionPickerView.swift, LocationSearchView.swift,
  ReminderConfigView.swift, ArchivedRecadosView.swift         Task 10
client/FridgeMagnetTests/
  DesignTokenTests.swift                                      Tasks 1, 11
  FMCopyDesignSystemTests.swift (1), FMThemePreferenceTests.swift (2),
  RecadoComponentsTests.swift (3), MediaComponentsTests.swift (4),
  NavigationShellTests.swift (5), OnboardingScreensTests.swift (6),
  HouseholdScreensTests.swift (7), MuralFeedScreensTests.swift (8),
  ComposeScreensTests.swift (9), MuralSheetsTests.swift (10)
```

## Ordem e paralelismo

| Task | Depende de | Grupo paralelo |
|---|---|---|
| 1 Pacote no projeto, FMCopy, textos novos, FMAppMetrics | Plano A | — |
| 2 Tema do aparelho na raiz e linhas da Casa | 1 | `fundacao` (com 3) |
| 3 Componentes do recado | 1 | `fundacao` (com 2) |
| 4 Componentes de mídia, campos e esqueleto | 3 (mesmo `FMStyles.swift`) | `infra` (com 5) |
| 5 Contêiner de navegação e barra superior ao rolar | 2 (mesmo `RootView.swift`) | `infra` (com 4) |
| 6 Login, criar casa, entrar com código | 2–5 | `telas` |
| 7 Casa, convite, primer | 2–5 | `telas` |
| 8 Mural: feed e cartão | 2–5 | `telas` |
| 9 Mural: detalhe e compose | 2–5 | `telas` |
| 10 Mural: folhas e Arquivados | 2–5 | `telas` |
| 11 Remoção da fachada antiga | 6–10 | — |

Tarefas do mesmo grupo têm arquivos disjuntos (o mapa acima é a prova). As telas da casca (6, 7) e as do Mural (8, 9, 10) podem correr em paralelo entre si. Nenhuma tarefa de tela edita `FMCopy.swift`, `FMAppMetrics.swift` nem os componentes de `DesignSystem/`: tudo o que elas precisam nasce nas Tasks 1 a 5.

---

### Task 1: Pacote no projeto, FMCopy em arquivo próprio, textos novos e FMAppMetrics

**Depende de:** Plano A. **Paralelo:** não.

**Files:**
- Modify: `client/project.yml:21-41` (packages), `:48-52` (dependências do app), `:131-133` (scheme), `:139-141` (dependências dos testes)
- Create: `client/FridgeMagnet/DesignSystem/FMCopy.swift`
- Modify: `client/FridgeMagnet/DesignSystem/FMTheme.swift:1-3,101-625`
- Create: `client/FridgeMagnet/DesignSystem/FMAppMetrics.swift`
- Modify: `client/FridgeMagnetTests/DesignTokenTests.swift`
- Test: `client/FridgeMagnetTests/FMCopyDesignSystemTests.swift`

**Interfaces:**
- Consumes: produto `MaterialDesign` e alvo de teste `MaterialDesignTests` do Plano A; `MDSpacing.s16`, `MDTheme.defaultTheme`.
- Produces:
  - `enum FMAppMetrics { static let composeSheetMinWidth: CGFloat = 560; static let composeSheetMinHeight: CGFloat = 640; static let composePhotoInviteMinHeight: CGFloat = 200; static let locationPreviewHeight: CGFloat = 120; static let stagedPhotoThumbnailSize: CGFloat = 96; static let memberRowMinHeight: CGFloat = 56; static let loginButtonMinHeight: CGFloat = 48 }` (os seis primeiros vêm de `FMLayout`, com os comentários de origem de lá; 48 é a altura igualada dos botões de login do desenho). A opacidade do véu (0,32) é token do Material e mora no pacote (`MDScrimMetrics`), não aqui: o desenho põe em `FMAppMetrics` só as medidas que são do app.
  - `FMCopy` igual ao de hoje, mais, numa seção `// MARK: - Design system Material (2026-11-29)` no fim do enum:
    `static let deviceThemeRowLabel = "Tema deste aparelho"`, `deviceThemeBlue = "Azul"`, `deviceThemePink = "Rosa"`, `debugCatalogRowLabel = "Catálogo do design system"`, `householdRoleAdmin = "Admin"`, `householdRoleAdult = "Adulto"`, `householdRoleChild = "Criança"` (movidos de `FMStyles.swift:78-80`), `muralComposeRemovePhotoAccessibilityLabel = "Remover foto"`, `onboardingModeAccessibilityLabel = "Criar casa ou entrar com código"`, `static func muralMentionChipLabel(_ displayName: String) -> String` (`"@\(displayName)"`, movido de `FMStyles.swift:165`), `static func muralReactionAccessibilityLabel(_ kind: ReactionKind) -> String` (love "Amei", laugh "Haha", wow "Uau", sad "Triste", like "Curti", thanks "Obrigado").
  - `client/project.yml`: pacote local de chave `DesignSystem` (`path: ../desing-system`), produto `MaterialDesign` no app e nos testes, e `DesignSystem/MaterialDesignTests` no scheme.

- [ ] **Step 0: Linha de base de avisos, com a árvore ainda intocada**

Rode a Verificação do cliente até o `xcodebuild` de iOS e, **na mesma chamada de shell** (variáveis como `$G` não sobrevivem entre chamadas), grave a base de avisos em vez de comparar e o commit em que o Plano A terminou (a Task 11 prova contra ele que `desing-system/` não mudou):

```bash
git rev-parse HEAD > "$G/fm-planoA-head.txt"
cat "$G/fm-mac.log" "$G/fm-ios.log" | grep -oE '(client/FridgeMagnet[A-Za-z]*|desing-system)/[^:]+\.swift:[0-9]+:[0-9]+: warning: .*' | sed -E 's/:[0-9]+:[0-9]+:/:/' | sort -u > "$G/fm-warn-base.txt"; wc -l < "$G/fm-warn-base.txt"
```
Expected: `** TEST SUCCEEDED **`, `** BUILD SUCCEEDED **`; anote o N de `Executed N tests` e o número de avisos da base (os do item B28).

- [ ] **Step 1: Escrever os testes que falham**

Acrescente a `DesignTokenTests.swift` (sem tirar nada ainda; `import MaterialDesign` no topo):

```swift
func testAppMetricsMatchUISpec() {
    XCTAssertEqual(FMAppMetrics.composeSheetMinWidth, 560)
    XCTAssertEqual(FMAppMetrics.composeSheetMinHeight, 640)
    XCTAssertEqual(FMAppMetrics.composePhotoInviteMinHeight, 200)
    XCTAssertEqual(FMAppMetrics.locationPreviewHeight, 120)
    XCTAssertEqual(FMAppMetrics.stagedPhotoThumbnailSize, 96)
    XCTAssertEqual(FMAppMetrics.memberRowMinHeight, 56)
    XCTAssertEqual(FMAppMetrics.loginButtonMinHeight, 48)
}

func testMaterialDesignPackageIsLinked() {
    XCTAssertEqual(MDSpacing.s16, 16)
    XCTAssertEqual(MDTheme.defaultTheme, .blue)
}
```

`FMCopyDesignSystemTests.swift`:

```swift
import XCTest
import FridgeMagnetShared
@testable import FridgeMagnet

@MainActor
final class FMCopyDesignSystemTests: XCTestCase {
    func testDeviceThemeCopy() {
        XCTAssertEqual(FMCopy.deviceThemeRowLabel, "Tema deste aparelho")
        XCTAssertEqual(FMCopy.deviceThemeBlue, "Azul")
        XCTAssertEqual(FMCopy.deviceThemePink, "Rosa")
        XCTAssertEqual(FMCopy.debugCatalogRowLabel, "Catálogo do design system")
    }
    func testRoleLabelsMovedVerbatim() {
        XCTAssertEqual(FMCopy.householdRoleAdmin, "Admin")
        XCTAssertEqual(FMCopy.householdRoleAdult, "Adulto")
        XCTAssertEqual(FMCopy.householdRoleChild, "Criança")
    }
    func testMentionChipLabel() {
        XCTAssertEqual(FMCopy.muralMentionChipLabel("Ana"), "@Ana")
    }
    func testReactionAccessibilityLabelsArePortuguese() {
        let expected: [ReactionKind: String] = [.love: "Amei", .laugh: "Haha", .wow: "Uau", .sad: "Triste", .like: "Curti", .thanks: "Obrigado"]
        for kind in ReactionKind.allCases {
            XCTAssertEqual(FMCopy.muralReactionAccessibilityLabel(kind), expected[kind], "\(kind)")
        }
    }
    func testNewAccessibilityCopy() {
        XCTAssertEqual(FMCopy.muralComposeRemovePhotoAccessibilityLabel, "Remover foto")
        XCTAssertEqual(FMCopy.onboardingModeAccessibilityLabel, "Criar casa ou entrar com código")
    }
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: a Verificação do cliente. Expected: `** TEST FAILED **` com `no such module 'MaterialDesign'` ou `cannot find 'FMAppMetrics' in scope`.

- [ ] **Step 3: Ligar o pacote no `client/project.yml`**

Acrescente, preservando os comentários existentes (forma conferida por sonda em `integracao.md` §1.2 e §3.2):

```yaml
packages:
  # Design system Material 3 (Plano A) — pacote local; a chave difere do produto, por isso `product:`.
  DesignSystem:
    path: ../desing-system
targets:
  FridgeMagnet:
    dependencies:
      - package: DesignSystem
        product: MaterialDesign
    scheme:
      testTargets:
        - FridgeMagnetTests
        - package: DesignSystem/MaterialDesignTests
  FridgeMagnetTests:
    dependencies:
      - package: DesignSystem
        product: MaterialDesign
```

- [ ] **Step 4: Mover `FMCopy` para `FMCopy.swift`**

`FMCopy.swift`: linha 1 `import Foundation`, linha 2 `import FridgeMagnetShared`, linha 3 em branco, linhas 4–526 = `FMTheme.swift:102-624` sem nenhuma alteração; depois a seção nova da Interface; por fim `}`. Em `FMTheme.swift`, apague as linhas 101–625 e o `import FridgeMagnetShared`, que deixa de ser usado. Confira o movimento:

```bash
diff <(git show HEAD:client/FridgeMagnet/DesignSystem/FMTheme.swift | sed -n '102,624p') <(sed -n '4,526p' client/FridgeMagnet/DesignSystem/FMCopy.swift); echo "fim-diff: $?"
```
Expected: só `fim-diff: 0`.

- [ ] **Step 5: Criar `FMAppMetrics.swift`** com os valores da Interface (`import CoreGraphics`).

- [ ] **Step 6: Rodar e ver passar**

Run: a Verificação do cliente e `grep -c 'MaterialDesignTests' "$G/fm-mac.log"`. Expected: como em Global Constraints, com N + 7 testes XCTest, a linha `Test run with … passed` e contagem de `MaterialDesignTests` maior que 0.

- [ ] **Step 7: Commit**

```bash
git add client/project.yml client/FridgeMagnet/DesignSystem/FMCopy.swift client/FridgeMagnet/DesignSystem/FMTheme.swift client/FridgeMagnet/DesignSystem/FMAppMetrics.swift client/FridgeMagnetTests/DesignTokenTests.swift client/FridgeMagnetTests/FMCopyDesignSystemTests.swift
git commit -F- <<'EOF'
build(cliente): app passa a usar o pacote do design system Material

Em linguagem simples: o app agora carrega o novo pacote de visual e roda os testes dele junto com os seus, os textos do app ganharam arquivo próprio e entram os poucos textos novos que o novo visual precisa, como o nome da escolha de tema e os nomes das reações lidos em voz alta.

project.yml: pacote local DesignSystem (../desing-system), produto MaterialDesign no app e nos
testes, MaterialDesignTests no scheme. FMCopy movido sem alteração para FMCopy.swift, com os
textos novos do desenho. FMAppMetrics com as medidas que são do app (560, 640, 200, 120, 96, 56
e 48).
EOF
```

---

### Task 2: Tema do aparelho na raiz, linha "Tema deste aparelho" e entrada do catálogo

**Depende de:** Task 1. **Paralelo:** grupo `fundacao` (com Task 3).

**Files:**
- Create: `client/FridgeMagnet/DesignSystem/FMThemePreference.swift`
- Create: `client/FridgeMagnet/Features/Household/DeviceThemeRow.swift`
- Create: `client/FridgeMagnet/Features/Household/DebugCatalogRow.swift` (arquivo inteiro em `#if DEBUG`)
- Modify: `client/FridgeMagnet/Features/RootView.swift:29-78`
- Modify: `client/FridgeMagnet/Features/Household/HouseholdView.swift:55-63` (só a inserção de duas linhas)
- Test: `client/FridgeMagnetTests/FMThemePreferenceTests.swift`

**Interfaces:**
- Consumes: `MDTheme` (`.blue`, `.pink`, `defaultTheme`, `init?(rawValue:)`), `MDSegment(_:title:)`, `MDSegmentedButton(selection:segments:accessibilityLabel:)`, `View.mdTheme(_:)`, `View.mdBackground(_:)`, `ProgressViewStyle.mdCircular`, `MDCatalogView()` (só em `DEBUG`), `mdTypography`, `.md(_:)`, `MDSpacing`; `FMCopy.deviceTheme*`, `FMCopy.debugCatalogRowLabel`.
- Produces:
  - `enum FMThemePreference { static let storageKey = "fm.deviceTheme"; static func resolvedTheme(_ stored: MDTheme?) -> MDTheme /* stored ?? .defaultTheme */; static var segments: [MDSegment<MDTheme>] /* [blue: FMCopy.deviceThemeBlue, pink: FMCopy.deviceThemePink] */ }`. Só a escolha explícita é gravada; sem escolha, vale o padrão (a Fase 9 troca o padrão sem tocar em quem escolheu).
  - `struct DeviceThemeRow: View { init() }` — `@AppStorage(FMThemePreference.storageKey) private var storedTheme: MDTheme?`; rótulo `FMCopy.deviceThemeRowLabel` em `.bodyLarge`/`.onSurface` sobre um `MDSegmentedButton` cuja seleção lê `resolvedTheme(storedTheme)` e grava `storedTheme = novo`; `accessibilityLabel: FMCopy.deviceThemeRowLabel`; espaço `MDSpacing.s8`.
  - `#if DEBUG struct DebugCatalogRow: View { init() } #endif` — `NavigationLink { MDCatalogView() } label: { Label(FMCopy.debugCatalogRowLabel, systemImage: "paintpalette") }`.
  - `RootView`: `@AppStorage(FMThemePreference.storageKey) private var storedTheme: MDTheme?`; o `body` termina com `.progressViewStyle(.mdCircular).mdBackground().mdTheme(FMThemePreference.resolvedTheme(storedTheme))`, `mdTheme` por último, para o primer (folha) e tudo o que as telas apresentam herdar tema, tinta e estilo de progresso.
  - `HouseholdView`: logo antes do botão "Sair da casa", `DeviceThemeRow().plainRow()` e, em `#if DEBUG`, `DebugCatalogRow().plainRow()`.

- [ ] **Step 1: Escrever o teste que falha**

```swift
import XCTest
import MaterialDesign
@testable import FridgeMagnet

@MainActor
final class FMThemePreferenceTests: XCTestCase {
    func testNoChoiceFallsBackToBlue() {   // Review Focus 1
        XCTAssertEqual(FMThemePreference.resolvedTheme(nil), .blue)
    }
    func testExplicitChoiceWins() {
        XCTAssertEqual(FMThemePreference.resolvedTheme(.pink), .pink)
        XCTAssertEqual(FMThemePreference.resolvedTheme(.blue), .blue)
    }
    func testUnreadableStoredValueFallsBackToBlue() {   // Review Focus 1
        XCTAssertEqual(FMThemePreference.resolvedTheme(MDTheme(rawValue: "verde")), .blue)
    }
    func testStorageKeyIsPinned() {
        XCTAssertEqual(FMThemePreference.storageKey, "fm.deviceTheme")
    }
    func testSegmentsOfferBlueThenPinkWithCopy() {
        XCTAssertEqual(FMThemePreference.segments.map(\.value), [.blue, .pink])
        XCTAssertEqual(FMThemePreference.segments.map(\.title), [FMCopy.deviceThemeBlue, FMCopy.deviceThemePink])
    }
    func testRowsBuild() {
        _ = DeviceThemeRow()
        #if DEBUG
        _ = DebugCatalogRow()
        #endif
    }
}
```

- [ ] **Step 2: Rodar e ver falhar** — Verificação do cliente → `** TEST FAILED **`, `cannot find 'FMThemePreference' in scope`.
- [ ] **Step 3: Implementar** os três arquivos novos e as duas edições da Interface. Nada mais muda em `HouseholdView` nesta tarefa (a migração dela é a Task 7).
- [ ] **Step 4: Rodar e ver passar** — Verificação do cliente → como em Global Constraints (N + 6).
- [ ] **Step 5: Commit**

```bash
git add client/FridgeMagnet/DesignSystem/FMThemePreference.swift client/FridgeMagnet/Features/Household/DeviceThemeRow.swift client/FridgeMagnet/Features/Household/DebugCatalogRow.swift client/FridgeMagnet/Features/RootView.swift client/FridgeMagnet/Features/Household/HouseholdView.swift client/FridgeMagnetTests/FMThemePreferenceTests.swift
git commit -F- <<'EOF'
feat(tema): tema azul ou rosa escolhido por aparelho

Em linguagem simples: a tela da casa ganha a opção de deixar este aparelho com o tema azul ou rosa, o app inteiro passa a pintar as cores pelo tema escolhido (azul quando ninguém escolheu) e, só nas versões de teste, aparece um atalho para a tela que mostra todas as peças do novo visual.

FMThemePreference (chave fm.deviceTheme; só a escolha explícita é gravada; padrão azul).
RootView aplica mdBackground, progresso circular do Material e mdTheme por último. Linhas
DeviceThemeRow e DebugCatalogRow (#if DEBUG, abre MDCatalogView) na Casa.
EOF
```

---

### Task 3: Componentes do recado sobre o pacote — reações, comentário, menções, avatar e selos

**Depende de:** Task 1. **Paralelo:** grupo `fundacao` (com Task 2).

**Files:**
- Create: `client/FridgeMagnet/DesignSystem/FMReactionBar.swift`
- Create: `client/FridgeMagnet/DesignSystem/FMCommentRow.swift`
- Create: `client/FridgeMagnet/DesignSystem/FMMonogramAvatar.swift`
- Create: `client/FridgeMagnet/DesignSystem/FMMentionChipRow.swift`
- Create: `client/FridgeMagnet/DesignSystem/FMBadges.swift` (`FMHouseholdRole`, `FMRoleBadge`, `FMPinnedBadge`, `FMOnPhotoLabel`, `FMPhotoDateBadge`)
- Modify: `client/FridgeMagnet/DesignSystem/FMStyles.swift` — apaga `FMHouseholdRole` e `FMRoleBadge` (`:61-98`), `FMMentionChip`, `FMMentionChipRow`, `FMFlowLayout`, `FMReactionBar`, `FMCommentRow` (`:157-341`), `FMPhotoDateBadge` (`:395-427`) e `FMPinnedBadge` (`:551-566`)
- Test: `client/FridgeMagnetTests/RecadoComponentsTests.swift`

**Interfaces:**
- Consumes: `MDIconButton(accessibilityLabel:variant:isSelected:action:icon:)`, `MDIconButtonVariant` (`.standard`, `.tonal`, `colors(isSelected:)`), `MDTouchTarget.minimum(for:)`, `MDPlatform`, `MDChipFlow(spacing:)`, `MDChipMetrics.spacing`, `MDInputChip(_:)`, `MDStaticChip(_:systemImage:)`, `MDListItemMetrics.leadingAvatarSize/betweenSpace`, `MDRoundedShape(.full)`, `MDColorRole`, `MDRoleStyle`, `MDColorScheme.resolve(theme:dark:highContrast:)`, `MDContrast.ratio`, `mdTypography`, `.md(_:)`, `MDSpacing`; `FMCopy.muralReactionAccessibilityLabel`, `muralMentionChipLabel`, `householdRole*`, `householdUnnamedMember`, `muralRecadoPinnedBadgeLabel`, `muralPhotoCapturedAtCaption`; `FMAppMetrics.memberRowMinHeight`.
- Produces (nomes e inicializadores de hoje mantidos, para as telas compilarem sem mudar):
  - `struct FMReactionBar: View { init(reactions: [ReactionCountDTO], myReaction: ReactionKind?, onTap: @escaping (ReactionKind) -> Void); static func buttonAppearance(isSelected: Bool) -> (variant: MDIconButtonVariant, isSelected: Bool) /* false → (.standard, false); true → (.tonal, true) */; static func minimumWidth(for platform: MDPlatform) -> CGFloat /* allCases.count × MDTouchTarget.minimum(for:) */ }` — seis `MDIconButton` num `HStack(spacing: 0)`, ícone `Text(kind.glyph).mdTypography(.titleLarge)`, rótulo `FMCopy.muralReactionAccessibilityLabel(kind)`; linha de contagem como hoje (só com total > 0), números por `Text(String(entry.count))` em `.bodyMedium`, `.md(.primary)` na reação do próprio, `.md(.onSurfaceVariant)` nas outras.
  - `struct FMMonogramAvatar: View { init(initial: String); static let size: CGFloat /* MDListItemMetrics.leadingAvatarSize, 40 */; static func memberInitial(_ displayName: String?) -> String /* regra de HouseholdView.swift:275, verbatim */; static func commentInitial(_ authorDisplayName: String?) -> String /* regra de FMStyles.swift:339, verbatim */ }` — círculo `primaryContainer`, inicial `.titleMedium` em `onPrimaryContainer` (tokens de avatar de item de lista do Material).
  - `struct FMCommentRow: View { init(comment: CommentDTO) }` — avatar `FMMonogramAvatar(initial: .commentInitial(...))`, espaço `MDListItemMetrics.betweenSpace`; nome `.titleMedium`/`.onSurface` em 1 linha; horário relativo `.bodyMedium`/`.onSurfaceVariant`; texto `.bodyLarge`/`.onSurface`; menções; altura mínima `FMAppMetrics.memberRowMinHeight`.
  - `struct FMMentionChipRow: View { init(mentions: [MentionDTO]); static func label(for mention: MentionDTO) -> String /* FMCopy.muralMentionChipLabel(displayName ?? FMCopy.householdUnnamedMember) */ }` — `MDChipFlow(spacing: MDChipMetrics.spacing)` de `MDInputChip(label(for:))` só de leitura (remover continua sendo pela folha de menção).
  - `enum FMHouseholdRole { case admin, adult, child; var symbolName: String /* crown.fill, person.fill, figure.child */; var label: String /* FMCopy.householdRole* */ }`; `struct FMRoleBadge: View { init(role: FMHouseholdRole) }` → `MDStaticChip(role.label, systemImage: role.symbolName)`; `struct FMPinnedBadge: View { init() }` → `MDStaticChip(FMCopy.muralRecadoPinnedBadgeLabel, systemImage: "pin.fill")` com o mesmo `accessibilityLabel` de hoje.
  - `struct FMOnPhotoLabel: View { init(_ text: String, systemImage: String? = nil); static let container: MDColorRole = .inverseSurface; static let content: MDColorRole = .inverseOnSurface }` — `.bodyMedium`, espaço `s8`×`s4`, fundo opaco `MDRoleStyle(container)` em `MDRoundedShape(.full)`.
  - `struct FMPhotoDateBadge: View { init(capturedAt: Date, postedAt: Date); static func shouldDisplay(capturedAt: Date, postedAt: Date) -> Bool }` — regra verbatim de `FMStyles.swift:413-415` (pode ser `nonisolated`); desenha `FMOnPhotoLabel(FMCopy.muralPhotoCapturedAtCaption(capturedAt))` só quando `shouldDisplay`.

- [ ] **Step 1: Escrever o teste que falha**

```swift
import XCTest
import FridgeMagnetShared
import MaterialDesign
@testable import FridgeMagnet

@MainActor
final class RecadoComponentsTests: XCTestCase {
    func testReactionSelectionShowsContainerNotJustColor() {
        let off = FMReactionBar.buttonAppearance(isSelected: false)
        let on = FMReactionBar.buttonAppearance(isSelected: true)
        XCTAssertEqual(off.variant, .standard); XCTAssertFalse(off.isSelected)
        XCTAssertEqual(on.variant, .tonal); XCTAssertTrue(on.isSelected)
        XCTAssertNil(off.variant.colors(isSelected: off.isSelected).container)
        XCTAssertNotNil(on.variant.colors(isSelected: on.isSelected).container)
    }
    func testSixReactionsFitSmallestPhone() {   // Review Focus 3
        XCTAssertEqual(FMReactionBar.minimumWidth(for: .iOS), 288)
        // 375 menos o recuo do cartão e o da linha da lista (16 de cada lado, cada um)
        XCTAssertLessThanOrEqual(FMReactionBar.minimumWidth(for: .iOS), 375 - 4 * MDSpacing.s16)
    }
    func testInitialsForMissingOrBlankNames() {   // Review Focus 2
        XCTAssertEqual(FMMonogramAvatar.memberInitial(nil), "?")
        XCTAssertEqual(FMMonogramAvatar.memberInitial("   "), "?")
        XCTAssertEqual(FMMonogramAvatar.memberInitial("  ana"), "A")
        XCTAssertEqual(FMMonogramAvatar.commentInitial(nil), "S")
        XCTAssertEqual(FMMonogramAvatar.commentInitial("bruno"), "B")
        XCTAssertEqual(FMMonogramAvatar.size, 40)
    }
    func testMentionChipFallsBackToUnnamed() {   // Review Focus 2
        XCTAssertEqual(FMMentionChipRow.label(for: MentionDTO(userID: UUID(), displayName: nil)), "@Sem nome")
        XCTAssertEqual(FMMentionChipRow.label(for: MentionDTO(userID: UUID(), displayName: "Ana")), "@Ana")
    }
    func testRoleBadgeUsesCopyAndSymbols() {
        XCTAssertEqual([FMHouseholdRole.admin, .adult, .child].map(\.label), ["Admin", "Adulto", "Criança"])
        XCTAssertEqual([FMHouseholdRole.admin, .adult, .child].map(\.symbolName), ["crown.fill", "person.fill", "figure.child"])
    }
    func testTextOnPhotoUsesInverseSurface() {   // Review Focus 4
        XCTAssertEqual(FMOnPhotoLabel.container, .inverseSurface)
        XCTAssertEqual(FMOnPhotoLabel.content, .inverseOnSurface)
        for theme in MDTheme.allCases { for dark in [false, true] { for high in [false, true] {
            let s = MDColorScheme.resolve(theme: theme, dark: dark, highContrast: high)
            XCTAssertGreaterThanOrEqual(MDContrast.ratio(s[FMOnPhotoLabel.content], s[FMOnPhotoLabel.container]), high ? 7 : 4.5)
        } } }
    }
    func testComponentsBuild() {
        let mention = MentionDTO(userID: UUID(), displayName: "Ana")
        let comment = CommentDTO(id: UUID(), authorID: UUID(), authorDisplayName: nil, text: "x",
                                 mentions: [mention], createdAt: .now, isMine: false)
        _ = FMReactionBar(reactions: [ReactionCountDTO(kind: .love, count: 2)], myReaction: .love) { _ in }
        _ = FMCommentRow(comment: comment)
        _ = FMMentionChipRow(mentions: [mention])
        _ = FMMonogramAvatar(initial: "A")
        _ = FMRoleBadge(role: .admin)
        _ = FMPinnedBadge()
        _ = FMOnPhotoLabel("x", systemImage: "pin")
        _ = FMPhotoDateBadge(capturedAt: .distantPast, postedAt: .now)
    }
}
```

- [ ] **Step 2: Rodar e ver falhar** — Verificação do cliente → `** TEST FAILED **`, `type 'FMReactionBar' has no member 'buttonAppearance'`.
- [ ] **Step 3: Implementar** os cinco arquivos e apagar os trechos de `FMStyles.swift`. Os componentes novos já usam só tokens `MD` e `FMAppMetrics`; nenhum usa `FMSpacing`, `FMTypography`, `FMColor` ou `FMLayout`.
- [ ] **Step 4: Rodar e ver passar** — Verificação do cliente (N + 7) e Checagem C sobre os cinco arquivos novos → só `fim-C: 1`.
- [ ] **Step 5: Commit**

```bash
git add client/FridgeMagnet/DesignSystem/FMReactionBar.swift client/FridgeMagnet/DesignSystem/FMCommentRow.swift client/FridgeMagnet/DesignSystem/FMMonogramAvatar.swift client/FridgeMagnet/DesignSystem/FMMentionChipRow.swift client/FridgeMagnet/DesignSystem/FMBadges.swift client/FridgeMagnet/DesignSystem/FMStyles.swift client/FridgeMagnetTests/RecadoComponentsTests.swift
git commit -F- <<'EOF'
refactor(design-system): peças do recado redesenhadas no Material

Em linguagem simples: as reações, os comentários, as marcações de pessoas e os selos do recado passam a ter o visual do Material; a reação escolhida ganha um fundo próprio, não só uma cor, e o leitor de tela fala o nome de cada reação em português.

FMReactionBar com seis MDIconButton de alternância (standard → tonal selecionado, área 48,
traço de selecionado, rótulo de FMCopy). FMCommentRow e FMMonogramAvatar (40, primaryContainer).
Menções em MDInputChip sobre MDChipFlow. Selos de papel e de fixado em MDStaticChip. Legenda
sobre foto em superfície inversa opaca (FMOnPhotoLabel). Nomes e inicializadores mantidos.
EOF
```

---

### Task 4: Componentes de mídia, campos do compose e esqueleto

**Depende de:** Task 3 (mesmo `FMStyles.swift`). **Paralelo:** grupo `infra` (com Task 5).

**Files:**
- Create: `client/FridgeMagnet/DesignSystem/FMPhotoCarousel.swift`
- Create: `client/FridgeMagnet/DesignSystem/FMLocationPreview.swift`
- Create: `client/FridgeMagnet/DesignSystem/FMComposeFields.swift` (`FMLocationField`, `FMReminderField`)
- Create: `client/FridgeMagnet/DesignSystem/FMSkeleton.swift` (`FMSkeleton`, `FMSkeletonCard`, `FMPhotoPlaceholder`)
- Modify: `client/FridgeMagnet/DesignSystem/FMStyles.swift` — apaga `FMPhotoCarousel`, `FMLocationPreview`, `FMLocationField`, `FMReminderField` e os `import MapKit` e `import FridgeMagnetShared` que sobrarem sem uso. Ficam só `FMGlassBackground`/`jkGlassBackground`, `FMCard`, `FMPrimaryButtonStyle`/`.jkPrimary`, `FMShimmerPlaceholder`/`jkShimmerPlaceholder` (a fachada, que sai na Task 11).
- Test: `client/FridgeMagnetTests/MediaComponentsTests.swift`

**Interfaces:**
- Consumes: `MDTextField(text:placeholder:leadingSystemImage:trailing:)`, `MDTextFieldMetrics.minHeight/horizontalPadding/corner`, `MDIconButton(systemImage:accessibilityLabel:action:)`, `MDRoundedShape(_:edges:)`, `MDCorner`, `MDCardMetrics.corner/padding`, `MDSkeletonBlock(height:corner:)`, `View.mdSkeleton(isActive:)`, `MDSkeleton.fill`, `MDRoleStyle`, `mdTypography`, `.md(_:)`, `MDSpacing`; `FMAppMetrics.locationPreviewHeight/memberRowMinHeight`; `FMCopy.muralComposeLocationPlaceholder`, `muralComposeRemoveLocationAccessibilityLabel`, `muralComposeRemoveReminderAccessibilityLabel`.
- Produces:
  - `struct FMPhotoCarousel<Item: Identifiable, ItemContent: View>: View { init(items: [Item], @ViewBuilder content: @escaping (Item) -> ItemContent) }` — mesmo comportamento de `FMStyles.swift:111-155`; ponto ativo `.md(.primary)`, inativo `MDRoleStyle(.onSurfaceVariant, opacity: 0.5)`, espaço `s4`, recuo inferior `s8`.
  - `enum FMPhotoCarouselRules { static let dotDiameter: CGFloat = 6; static func showsPageIndicator(itemCount: Int) -> Bool /* itemCount > 1 */ }` (fora do tipo genérico, para ser chamável).
  - `struct FMLocationPreview: View { init(lat: Double, lng: Double); static let height: CGFloat /* FMAppMetrics.locationPreviewHeight */; static let corner: MDCorner = .medium }` — mesmo mapa, sem toque, recorte `MDRoundedShape(corner)`.
  - `struct FMLocationField: View { init(text: String, onTextChange: @escaping @MainActor (String) -> Void, onClear: @escaping () -> Void) }` → `MDTextField(text: Binding(get:set:), placeholder: FMCopy.muralComposeLocationPlaceholder, leadingSystemImage: "mappin.circle.fill") { MDIconButton(systemImage: "xmark.circle.fill", accessibilityLabel: FMCopy.muralComposeRemoveLocationAccessibilityLabel, action: onClear) }`. O `@MainActor` no fechamento é o que tira o aviso de envio do B28 sem mudar comportamento.
  - `struct FMReminderField: View { init(summary: String, onTapSummary: @escaping () -> Void, onClear: @escaping () -> Void) }` — resumo como `Button(.plain)` com a cara de campo filled (sino `.md(.primary)`, texto `.bodyLarge`/`.onSurface` em 1 linha, recuo `MDTextFieldMetrics.horizontalPadding`, altura mínima `MDTextFieldMetrics.minHeight`, fundo `MDRoleStyle(.surfaceContainerHighest)` em `MDRoundedShape(MDTextFieldMetrics.corner, edges: .top)`), mais `MDIconButton` de limpar com `FMCopy.muralComposeRemoveReminderAccessibilityLabel`.
  - `enum FMSkeleton { static let rowCount = 3; static let feedCardHeight: CGFloat /* FMAppMetrics.memberRowMinHeight + 2 × MDCardMetrics.padding = 88 */ }`; `struct FMSkeletonCard: View { init(height: CGFloat) }` → `MDSkeletonBlock(height: height, corner: MDCardMetrics.corner).mdSkeleton(isActive: true)`; `struct FMPhotoPlaceholder: View { init() }` → `Rectangle().fill(MDRoleStyle(MDSkeleton.fill)).mdSkeleton(isActive: true)`.

- [ ] **Step 1: Escrever o teste que falha**

```swift
import XCTest
import MaterialDesign
@testable import FridgeMagnet

@MainActor
final class MediaComponentsTests: XCTestCase {
    private struct Page: Identifiable { let id: Int }

    func testPageIndicatorOnlyWithTwoOrMorePhotos() {
        XCTAssertFalse(FMPhotoCarouselRules.showsPageIndicator(itemCount: 0))
        XCTAssertFalse(FMPhotoCarouselRules.showsPageIndicator(itemCount: 1))
        XCTAssertTrue(FMPhotoCarouselRules.showsPageIndicator(itemCount: 2))
        XCTAssertTrue(FMPhotoCarouselRules.showsPageIndicator(itemCount: 10))
        XCTAssertEqual(FMPhotoCarouselRules.dotDiameter, 6)
    }
    func testLocationPreviewKeepsAppHeight() {
        XCTAssertEqual(FMLocationPreview.height, 120)
        XCTAssertEqual(FMLocationPreview.corner, .medium)
    }
    func testSkeletonKeepsOldCardFootprint() {
        XCTAssertEqual(FMSkeleton.feedCardHeight, 88)
        XCTAssertEqual(FMSkeleton.rowCount, 3)
    }
    func testComponentsBuild() {
        _ = FMPhotoCarousel(items: [Page(id: 1), Page(id: 2)]) { page in Text(verbatim: "\(page.id)") }
        _ = FMLocationPreview(lat: -23.5, lng: -46.6)
        _ = FMLocationField(text: "x", onTextChange: { _ in }, onClear: {})
        _ = FMReminderField(summary: "x", onTapSummary: {}, onClear: {})
        _ = FMSkeletonCard(height: FMSkeleton.feedCardHeight)
        _ = FMPhotoPlaceholder()
    }
}
```

- [ ] **Step 2: Rodar e ver falhar** — Verificação do cliente → `cannot find 'FMPhotoCarouselRules' in scope`.
- [ ] **Step 3: Implementar** os quatro arquivos e apagar os trechos de `FMStyles.swift`.
- [ ] **Step 4: Rodar e ver passar** — Verificação do cliente (N + 4) e Checagem C sobre os quatro arquivos novos → só `fim-C: 1`.
- [ ] **Step 5: Commit**

```bash
git add client/FridgeMagnet/DesignSystem/FMPhotoCarousel.swift client/FridgeMagnet/DesignSystem/FMLocationPreview.swift client/FridgeMagnet/DesignSystem/FMComposeFields.swift client/FridgeMagnet/DesignSystem/FMSkeleton.swift client/FridgeMagnet/DesignSystem/FMStyles.swift client/FridgeMagnetTests/MediaComponentsTests.swift
git commit -F- <<'EOF'
refactor(design-system): carrossel, mapa, campos do recado e esqueleto no Material

Em linguagem simples: o carrossel de fotos, o mapinha do local, os campos de local e de lembrete do novo recado e os blocos que aparecem enquanto a tela carrega passam a usar o visual do Material, sem mudar o que cada um faz.

FMPhotoCarousel (pontos só com 2 ou mais fotos), FMLocationPreview (120, raio 12),
FMLocationField sobre MDTextField, FMReminderField com cara de campo filled, FMSkeletonCard e
FMPhotoPlaceholder sobre mdSkeleton. Fechamento de texto do campo de local isolado no
MainActor, o que tira um dos avisos antigos do compilador.
EOF
```

---

### Task 5: Contêiner de navegação e barra superior ao rolar

**Depende de:** Task 2 (mesmo `RootView.swift`). **Paralelo:** grupo `infra` (com Task 4).

**Files:**
- Create: `client/FridgeMagnet/Features/FMAppTab.swift`
- Create: `client/FridgeMagnet/DesignSystem/FMTopBarScroll.swift`
- Modify: `client/FridgeMagnet/Features/RootView.swift:81-100` (`InHouseholdView`)
- Test: `client/FridgeMagnetTests/NavigationShellTests.swift`

**Interfaces:**
- Consumes: `MDNavigationContainer(selection:destinations:content:)`, `MDNavigationDestination(_:title:systemImage:)`, `MDNavigationLayout.shortcutKey(forIndex:)`; `FMCopy.muralTabLabel`, `householdTabLabel`.
- Produces:
  - `enum FMAppTab: Hashable, Sendable, CaseIterable { case mural, casa; static var destinations: [MDNavigationDestination<FMAppTab>] }` — Mural (`FMCopy.muralTabLabel`, `"rectangle.stack"`) e Casa (`FMCopy.householdTabLabel`, `"house.fill"`), nessa ordem (os símbolos de hoje).
  - `InHouseholdView`: `@State private var selection: FMAppTab = .mural`; `MDNavigationContainer(selection: $selection, destinations: FMAppTab.destinations) { tab in switch tab { case .mural: MuralFeedView(); case .casa: HouseholdView() } }`. Barra no compacto, trilho no regular e no Mac, ⌘1/⌘2 e destinos vivos vêm do pacote.
  - `enum FMTopBarScroll { static func isScrolled(contentOffsetY: CGFloat, topInset: CGFloat) -> Bool /* contentOffsetY + topInset > 0.5 */ }` e `extension View { func fmTracksTopBarScroll(_ isScrolled: Binding<Bool>) -> some View }` → `onScrollGeometryChange(for: Bool.self, of: { FMTopBarScroll.isScrolled(contentOffsetY: $0.contentOffset.y, topInset: $0.contentInsets.top) }, action: { isScrolled.wrappedValue = $1 })`. Usado pelas Tasks 7, 8 e 9 com `MDTopAppBar(title:isScrolled:)`.

- [ ] **Step 1: Escrever o teste que falha**

```swift
import XCTest
import MaterialDesign
@testable import FridgeMagnet

@MainActor
final class NavigationShellTests: XCTestCase {
    func testTabsAreMuralThenCasaWithCopyAndSymbols() {
        XCTAssertEqual(FMAppTab.destinations.map(\.id), [.mural, .casa])
        XCTAssertEqual(FMAppTab.destinations.map(\.title), [FMCopy.muralTabLabel, FMCopy.householdTabLabel])
        XCTAssertEqual(FMAppTab.destinations.map(\.systemImage), ["rectangle.stack", "house.fill"])
    }
    func testTabsGetCommandOneAndTwo() {
        let keys: [Character?] = FMAppTab.destinations.indices.map { MDNavigationLayout.shortcutKey(forIndex: $0) }
        XCTAssertEqual(keys, ["1", "2"])
    }
    func testTopBarScrollIgnoresBounceAndInsets() {   // Review Focus 5
        XCTAssertFalse(FMTopBarScroll.isScrolled(contentOffsetY: 0, topInset: 0))
        XCTAssertFalse(FMTopBarScroll.isScrolled(contentOffsetY: -64, topInset: 64))
        XCTAssertFalse(FMTopBarScroll.isScrolled(contentOffsetY: -120, topInset: 64))   // puxar para atualizar
        XCTAssertTrue(FMTopBarScroll.isScrolled(contentOffsetY: -60, topInset: 64))
        XCTAssertTrue(FMTopBarScroll.isScrolled(contentOffsetY: 10, topInset: 0))
    }
}
```

- [ ] **Step 2: Rodar e ver falhar** — Verificação do cliente → `cannot find 'FMAppTab' in scope`.
- [ ] **Step 3: Implementar** os dois arquivos e trocar o `TabView` de `InHouseholdView` pelo contêiner. O comentário de `RootView.swift:81-85` passa a dizer que os destinos ficam vivos e que a Agenda entra como terceiro destino.
- [ ] **Step 4: Rodar e ver passar** — Verificação do cliente (N + 3). Checagem C sobre `RootView.swift` e `FMAppTab.swift` → só `fim-C: 1`.
- [ ] **Step 5: Commit**

```bash
git add client/FridgeMagnet/Features/FMAppTab.swift client/FridgeMagnet/DesignSystem/FMTopBarScroll.swift client/FridgeMagnet/Features/RootView.swift client/FridgeMagnetTests/NavigationShellTests.swift
git commit -F- <<'EOF'
feat(navegacao): abas do Mural e da Casa no contêiner do Material

Em linguagem simples: as abas Mural e Casa passam a ser a barra de abas do Material embaixo no celular e uma coluna na lateral no Mac e no iPad largo, com Command 1 e Command 2 no teclado, e trocar de aba não recarrega nem perde a posição da tela.

FMAppTab (mural, casa) com os rótulos e símbolos de hoje; MDNavigationContainer no lugar do
TabView, com os destinos vivos (efeito aceito: a Casa carrega já na abertura). FMTopBarScroll e
fmTracksTopBarScroll para a barra superior mudar de cor só quando há conteúdo por baixo.
EOF
```

---

### Task 6: Login, criar casa e entrar com código

**Depende de:** Tasks 2–5. **Paralelo:** grupo `telas` (com Tasks 7–10).

**Files:**
- Modify: `client/FridgeMagnet/Features/Onboarding/LoginView.swift:24-134`
- Modify: `client/FridgeMagnet/Features/Onboarding/OnboardingView.swift:13-102`
- Modify: `client/FridgeMagnet/Features/Onboarding/JoinByCodeView.swift:13-83`
- Test: `client/FridgeMagnetTests/OnboardingScreensTests.swift`

**Interfaces:**
- Consumes: `.md(.outlined/.filled/.text, fullWidth:)`, `MDTextField(text:placeholder:label:errorText:)`, `MDCard(.outlined)`, `MDSegmentedButton`, `MDSegment`, `MDRoundedShape(.medium)`, `mdTypography`, `.md(_:)`, `MDSpacing`; `FMAppMetrics.loginButtonMinHeight`; `FMCopy.onboardingModeAccessibilityLabel`; `JoinByCodeViewModel.SubmitError` (`.invalidOrExpired`, `.householdFull`, `.generic`).
- Produces:
  - `JoinByCodeView.shouldShake(after error: JoinByCodeViewModel.SubmitError?, reduceMotion: Bool) -> Bool` (static; `true` só com `.invalidOrExpired` e sem "Reduzir movimento").
  - `JoinByCodeView.fieldErrorText(for error: JoinByCodeViewModel.SubmitError?, message: String?) -> String?` (static; a mensagem só com `.invalidOrExpired`, senão `nil`).

O que muda em cada tela (o resto segue as Equivalências):
- **Login:** nome do app `.displaySmall`/`.onSurface`; slogan `.bodyLarge`/`.onSurfaceVariant`; erro `.bodyMedium`/`.error` com "Tentar de novo" `.md(.text)`. Botão da Apple: continua próprio, com o mesmo preto e branco por esquema, `.titleMedium`, altura mínima `FMAppMetrics.loginButtonMinHeight`, forma `MDRoundedShape(.medium)` (o `ProgressView` dele com a mesma moldura e com `.progressViewStyle(.mdCircular(indicator: .inverseOnSurface))`: o estilo da raiz pinta o arco com `primary`, que some sobre o preto e o branco deste botão — achado da revisão final do pacote). Google e Microsoft: `.buttonStyle(.md(.outlined, fullWidth: true))`, só texto, rótulo com `.frame(minHeight: FMAppMetrics.loginButtonMinHeight)`; regras de `.disabled` iguais. Nos dois, remova o `.progressViewStyle(.mdCircular(indicator: FMProgressRoles.onAccentButton))` que a Task 2 pôs no `ProgressView` de espera (fica só `ProgressView()`): o contornado não tem contêiner, o fundo é a superfície da raiz e o `primary` do estilo da raiz já contrasta com ela; o `onPrimary` sobre a superfície fica perto de 1:1 e o círculo some (premissa conferida em `FMProgressRolesTests.testOutlinedButtonWaitUsesRootPrimaryNotOnPrimary`). O botão da Apple usa `.inverseOnSurface` direto, como acima; depois desta tarefa o `LoginView` não cita `FMProgressRoles`. Sai o `jkGlassBackground` (a raiz pinta o fundo).
- **Criar casa:** `MDSegmentedButton(selection: $mode, segments: [MDSegment(.create, title: FMCopy.onboardingToggleCreate), MDSegment(.join, title: FMCopy.onboardingToggleJoin)], accessibilityLabel: FMCopy.onboardingModeAccessibilityLabel)` no lugar do `Picker` (o `Mode` privado passa a `Hashable, Sendable`); formulário em `MDCard(.outlined)`; título `.titleLarge`; `MDTextField(text: $viewModel.houseName, placeholder: "", label: FMCopy.onboardingHouseNamePlaceholder)`; o `Picker(.menu)` de gênero continua nativo; CTA `.md(.filled, fullWidth: true)`.
- **Entrar com código:** `MDCard(.outlined)`; `MDTextField(text: $viewModel.code, placeholder: "", label: FMCopy.onboardingCodeFieldPlaceholder, errorText: Self.fieldErrorText(for: viewModel.submitError, message: viewModel.errorMessage))` com os mesmos `.disabled`, `.autocorrectionDisabled()`, maiúsculas no iOS e `FMShakeEffect`; sai a moldura vermelha sobreposta (o estado de erro do campo a substitui); o bloco de erro abaixo só aparece quando `fieldErrorText` é `nil` (casa lotada e erro genérico, com o detalhe de casa lotada como hoje). `@Environment(\.accessibilityReduceMotion)`; o `onChange` só treme quando `shouldShake` devolve `true`.

- [ ] **Step 1: Rodar a Checagem C nos três arquivos e ver falhar** — imprime as ocorrências de hoje (`FMSpacing`, `.font(`, `jkPrimary`…).
- [ ] **Step 2: Escrever o teste que falha**

```swift
import XCTest
@testable import FridgeMagnet

@MainActor
final class OnboardingScreensTests: XCTestCase {
    func testCodeFieldShakesOnlyForInvalidCodeAndNeverWithReduceMotion() {
        XCTAssertTrue(JoinByCodeView.shouldShake(after: .invalidOrExpired, reduceMotion: false))
        XCTAssertFalse(JoinByCodeView.shouldShake(after: .invalidOrExpired, reduceMotion: true))
        XCTAssertFalse(JoinByCodeView.shouldShake(after: .householdFull, reduceMotion: false))
        XCTAssertFalse(JoinByCodeView.shouldShake(after: .generic, reduceMotion: false))
        XCTAssertFalse(JoinByCodeView.shouldShake(after: nil, reduceMotion: false))
    }
    func testCodeFieldShowsErrorOnlyForInvalidCode() {
        XCTAssertEqual(JoinByCodeView.fieldErrorText(for: .invalidOrExpired, message: "m"), "m")
        XCTAssertNil(JoinByCodeView.fieldErrorText(for: .householdFull, message: "m"))
        XCTAssertNil(JoinByCodeView.fieldErrorText(for: .generic, message: "m"))
        XCTAssertNil(JoinByCodeView.fieldErrorText(for: nil, message: nil))
    }
    func testScreensBuild() {
        _ = LoginView()
        _ = OnboardingView()
        _ = JoinByCodeView(viewModel: JoinByCodeViewModel())
    }
}
```

- [ ] **Step 3: Rodar e ver falhar** — Verificação do cliente → `type 'JoinByCodeView' has no member 'shouldShake'`.
- [ ] **Step 4: Migrar as três telas** como descrito.
- [ ] **Step 5: Rodar e ver passar** — Checagem C nos três arquivos → só `fim-C: 1`; `grep -n 'FMProgressRoles' client/FridgeMagnet/Features/Onboarding/LoginView.swift; echo "fim-papeis: $?"` → só `fim-papeis: 1` (a Checagem C não pega o arco `onPrimary` esquecido nos botões contornados); Verificação do cliente (N + 3).
- [ ] **Step 6: Commit**

```bash
git add client/FridgeMagnet/Features/Onboarding/LoginView.swift client/FridgeMagnet/Features/Onboarding/OnboardingView.swift client/FridgeMagnet/Features/Onboarding/JoinByCodeView.swift client/FridgeMagnetTests/OnboardingScreensTests.swift
git commit -F- <<'EOF'
feat(onboarding): login, criar casa e entrar com código no Material

Em linguagem simples: as telas de entrada no app, de criar a casa e de entrar com código ganham o visual do Material; o botão da Apple continua como a Apple exige, os de Google e Microsoft viram botões contornados, e o campo do código para de tremer para quem pediu menos movimento no aparelho.

Google e Microsoft em .md(.outlined), Apple própria com altura 48 e raio 12; MDSegmentedButton no
lugar do Picker segmentado; MDTextField com rótulo flutuante no nome da casa e no código; erro do
código como estado de erro do campo; tremor condicionado a Reduzir movimento.
EOF
```

---

### Task 7: Casa, convite e primer de notificação

**Depende de:** Tasks 2–5. **Paralelo:** grupo `telas`.

**Files:**
- Modify: `client/FridgeMagnet/Features/Household/HouseholdView.swift` (arquivo inteiro, mantendo as duas linhas da Task 2)
- Modify: `client/FridgeMagnet/Features/Household/InviteSheet.swift:12-77`
- Modify: `client/FridgeMagnet/Features/Household/NotificationPrimerView.swift:24-75`
- Test: `client/FridgeMagnetTests/HouseholdScreensTests.swift`

**Interfaces:**
- Consumes: `MDTopAppBar(title:isScrolled:)`, `fmTracksTopBarScroll(_:)`, `MDCard(.filled)`, `MDListItem(headline:leading:)`, `MDIconButton`, `MDButtonLabel`, `.md(...)` de botão, `View.mdSheetStyle()`, `MDSheetHeader(title:)`, `View.mdBackground()`, `FMSkeletonCard`, `FMSkeleton.rowCount`, `FMMonogramAvatar(initial:)` + `.memberInitial`, `FMRoleBadge`, `FMAppMetrics.memberRowMinHeight`.
- Produces: `HouseholdView.topBarTitle: String` (static, `FMCopy.householdTabLabel`).

O que muda:
- **Casa:** dentro do `NavigationStack`, a `List` ganha `.safeAreaInset(edge: .top, spacing: 0) { MDTopAppBar(title: Self.topBarTitle, isScrolled: isScrolled) }`, `.fmTracksTopBarScroll($isScrolled)`, `.mdBackground()` e, só no iOS, `.toolbarVisibility(.hidden, for: .navigationBar)` (nome do iOS 18; o antigo `.toolbar(_:for:)` está marcado para troca) (a barra do sistema volta sozinha em Arquivados, com o voltar e o gesto). Esqueleto: `FMSkeleton.rowCount` × `FMSkeletonCard(height: FMAppMetrics.memberRowMinHeight)`. Cabeçalho: nome `.headlineMedium`; Convidar `Button { … } label: { MDButtonLabel(title: FMCopy.householdInviteCTA, systemImage: "person.badge.plus") }.buttonStyle(.md(.filled))`. Linha de membro: `MDCard(.filled)` com `FMMonogramAvatar(initial: FMMonogramAvatar.memberInitial(member.displayName))`, nome `.bodyLarge`, lápis `MDIconButton(systemImage: "pencil", accessibilityLabel: FMCopy.householdEditNameAction)`, `FMRoleBadge`; o `monogram(for:)` local sai. Linha "Arquivados": rótulo do `NavigationLink` vira `MDListItem(headline: FMCopy.householdArchivedRowLabel) { Image(systemName: "archivebox") }`. "Sair da casa": continua `Button(role: .destructive)`, rótulo `.labelLarge` com `.foregroundStyle(.md(.error))` no lugar do `tint`. Diálogos, alerta, deslize e menu de contexto ficam como estão.
- **Convite:** `VStack(spacing: 0) { MDSheetHeader(title: FMCopy.inviteSheetHeading); conteúdo com recuo s24 nas laterais e embaixo }`, `.mdSheetStyle()`, `.presentationDetents([.medium])`. Código `.displaySmall`/`.md(.primary)` com o `.tracking(4)` de hoje; validade `.bodyMedium`/`.onSurfaceVariant`; `ShareLink` com `MDButtonLabel(title: FMCopy.inviteSheetShareCTA, systemImage: "square.and.arrow.up")` e `.buttonStyle(.md(.filled, fullWidth: true))`.
- **Primer:** mesma moldura de folha; `MDSheetHeader(title: FMCopy.notificationPrimerHeading)` fica dentro de `promptContent` (o estado de recusa continua sem título, como hoje); corpo `.bodyLarge`/`.onSurfaceVariant`; "Ativar notificações" `.md(.filled, fullWidth: true)`; "Agora não" `.md(.text, fullWidth: true)`; o fechamento depois de 1,5 s fica igual.

- [ ] **Step 1: Rodar a Checagem C nos três arquivos e ver falhar.**
- [ ] **Step 2: Escrever o teste que falha**

```swift
import XCTest
@testable import FridgeMagnet

@MainActor
final class HouseholdScreensTests: XCTestCase {
    func testCasaTopBarUsesTabLabel() {
        XCTAssertEqual(HouseholdView.topBarTitle, FMCopy.householdTabLabel)
    }
    func testScreensBuild() {
        _ = HouseholdView()
        _ = InviteSheet()
        _ = NotificationPrimerView(pushRegistrationService: PushRegistrationService(apiClient: APIClient()))
    }
}
```

- [ ] **Step 3: Rodar e ver falhar** — `type 'HouseholdView' has no member 'topBarTitle'`.
- [ ] **Step 4: Migrar as três telas** como descrito.
- [ ] **Step 5: Rodar e ver passar** — Checagem C → só `fim-C: 1`; Verificação do cliente (N + 2).
- [ ] **Step 6: Commit**

```bash
git add client/FridgeMagnet/Features/Household/HouseholdView.swift client/FridgeMagnet/Features/Household/InviteSheet.swift client/FridgeMagnet/Features/Household/NotificationPrimerView.swift client/FridgeMagnetTests/HouseholdScreensTests.swift
git commit -F- <<'EOF'
feat(casa): tela da casa, convite e aviso de notificações no Material

Em linguagem simples: a tela da casa ganha a barra de título do Material, que fica parada no topo, e a lista de membros, o convite e o pedido para ligar as notificações passam a usar os cartões, botões e folhas do novo visual, sem mudar quem pode fazer o quê.

Casa: MDTopAppBar na raiz (barra do sistema escondida só ali no iOS), membros em MDCard filled
com FMMonogramAvatar e MDIconButton de editar, Arquivados como MDListItem. Convite e primer com
mdSheetStyle e MDSheetHeader; botões filled e text.
EOF
```

---

### Task 8: Mural — feed e cartão do recado

**Depende de:** Tasks 2–5. **Paralelo:** grupo `telas`.

**Files:**
- Modify: `client/FridgeMagnet/Features/Mural/MuralFeedView.swift:32-276`
- Modify: `client/FridgeMagnet/Features/Mural/RecadoCard.swift:62-362`
- Test: `client/FridgeMagnetTests/MuralFeedScreensTests.swift`

**Interfaces:**
- Consumes: `MDTopAppBar`, `fmTracksTopBarScroll`, `View.mdFloatingActionButton(_:)`, `MDFAB(systemImage:accessibilityLabel:action:)`, `MDCard`, `MDCardVariant`, `MDCardMetrics.padding/corner`, `MDRoundedShape(_:edges: .top)`, `MDIconButtonMetrics.containerSize`, `mdTouchTarget()`, `.md(.text)`, `FMSkeletonCard`, `FMSkeleton`, `FMPhotoPlaceholder`, `FMPhotoCarousel`, `FMPhotoDateBadge`, `FMReactionBar`, `FMCommentRow`, `FMMentionChipRow`, `FMPinnedBadge`, `FMLocationPreview`.
- Produces: `MuralFeedView.composeShortcutKey: KeyEquivalent` (static, `"n"`); `RecadoCard.cardVariant: MDCardVariant` (static, `.filled`); `RecadoCard.photoBleed: CGFloat` (static, `MDCardMetrics.padding`).

O que muda:
- **Feed:** sai a linha de título da lista; entram `.safeAreaInset(edge: .top, spacing: 0) { MDTopAppBar(title: FMCopy.muralFeedTitle, isScrolled: isScrolled) }`, `.fmTracksTopBarScroll($isScrolled)` e `.mdBackground()`. Esqueleto: `FMSkeleton.rowCount` × `FMSkeletonCard(height: FMSkeleton.feedCardHeight)`. Vazio: título `.titleLarge`, corpo `.bodyMedium`/`.onSurfaceVariant`, recuo superior `s48`. Erros com "Tentar de novo" `.md(.text)`. O botão de criar vira `.mdFloatingActionButton { MDFAB(systemImage: "plus", accessibilityLabel: FMCopy.muralComposeAccessibilityLabel) { editingRecado = nil; isComposePresented = true }.keyboardShortcut(Self.composeShortcutKey, modifiers: .command) }`. Puxar para atualizar, rolagem infinita, animação de remoção, apresentação do compose e do detalhe ficam iguais.
- **Cartão:** `MDCard(Self.cardVariant)` com a mesma ordem de conteúdo; espaços `s8`, reações com recuo superior `s16`, comentários `s8`. Cabeçalho: nome `.titleMedium`, horário `.bodyMedium`/`.onSurfaceVariant`; o rótulo do `Menu` vira `Image(systemName: "ellipsis")` em `.md(.onSurfaceVariant)`, moldura `MDIconButtonMetrics.containerSize` e `.mdTouchTarget()` (o `Menu` e seus itens continuam nativos). Fotos: recorte `MDRoundedShape(MDCardMetrics.corner, edges: .top)`, recuos negativos de `Self.photoBleed` em cima e nas laterais; foto carregando `FMPhotoPlaceholder()`. Linhas de evento e de local `.bodyMedium`/`.onSurfaceVariant`. "ver mais" `.md(.text)`. Link de contagem de comentários `.bodyMedium`/`.md(.primary)`. Erro inline `.bodyMedium`/`.md(.error)`.

- [ ] **Step 1: Rodar a Checagem C nos dois arquivos e ver falhar.**
- [ ] **Step 2: Escrever o teste que falha**

```swift
import XCTest
import SwiftUI
import MaterialDesign
@testable import FridgeMagnet

@MainActor
final class MuralFeedScreensTests: XCTestCase {
    func testComposeShortcutIsCommandN() {
        XCTAssertEqual(MuralFeedView.composeShortcutKey, KeyEquivalent("n"))
    }
    func testCardIsFilledAndPhotoBleedsToCardEdge() {
        XCTAssertEqual(RecadoCard.cardVariant, .filled)
        XCTAssertEqual(RecadoCard.photoBleed, MDCardMetrics.padding)
    }
    func testFeedBuilds() { _ = MuralFeedView() }
}
```

- [ ] **Step 3: Rodar e ver falhar** — `type 'MuralFeedView' has no member 'composeShortcutKey'`.
- [ ] **Step 4: Migrar** os dois arquivos como descrito.
- [ ] **Step 5: Rodar e ver passar** — Checagem C → só `fim-C: 1`; Verificação do cliente (N + 3).
- [ ] **Step 6: Commit**

```bash
git add client/FridgeMagnet/Features/Mural/MuralFeedView.swift client/FridgeMagnet/Features/Mural/RecadoCard.swift client/FridgeMagnetTests/MuralFeedScreensTests.swift
git commit -F- <<'EOF'
feat(mural): feed e cartão do recado no Material

Em linguagem simples: o mural ganha a barra de título parada no topo, o botão redondo de criar recado (com Command N no Mac) e cartões opacos do Material, mantendo a mesma ordem do conteúdo de cada recado.

MuralFeedView: MDTopAppBar, MDFAB por mdFloatingActionButton com ⌘N, esqueleto FMSkeletonCard.
RecadoCard: MDCard filled, foto até a borda com recorte de raio 12 só em cima, menu nativo com
rótulo no tamanho de botão de ícone.
EOF
```

---

### Task 9: Mural — detalhe do recado e compose

**Depende de:** Tasks 2–5. **Paralelo:** grupo `telas`.

**Files:**
- Modify: `client/FridgeMagnet/Features/Mural/RecadoDetailView.swift:27-270`
- Modify: `client/FridgeMagnet/Features/Mural/ComposeRecadoView.swift:59-497`
- Test: `client/FridgeMagnetTests/ComposeScreensTests.swift`

**Interfaces:**
- Consumes: `View.mdSheetStyle()`, `MDDivider()`, `MDTextField`, `MDIconButton(systemImage:accessibilityLabel:variant:action:)`, `MDTopAppBar(title:isScrolled:leading:trailing:)`, `fmTracksTopBarScroll`, `View.mdBackground(_:)`, `MDChip(_:kind: .assist, systemImage:action:)`, `MDButtonLabel`, `.md(.text/.outlined)`, `MDTouchTarget.minimum`, `MDRoundedShape(.medium)`, `MDRoleStyle`; `FMOnPhotoLabel`, `FMPhotoCarousel`, `FMPhotoDateBadge`, `FMReactionBar`, `FMCommentRow`, `FMMentionChipRow`, `FMLocationField`, `FMReminderField`, `FMLocationPreview`; `FMAppMetrics.composeSheetMinWidth/MinHeight/composePhotoInviteMinHeight`, `MDScrimMetrics.color/opacity`; `FMCopy.muralComposeRemovePhotoAccessibilityLabel`.
- Produces:
  - `enum StagedPhotoOverlay: Equatable { case none, progress, failed }` (aninhado em `ComposeRecadoView`) e `static func stagedPhotoOverlay(for state: ComposeRecadoViewModel.StagedPhoto.UploadState) -> StagedPhotoOverlay` — `.pending`/`.uploading` → `.progress`; `.failed` → `.failed`; `.uploaded` → `.none`.

O que muda:
- **Detalhe:** `.mdSheetStyle()` no lugar de `.thickMaterial` + raio (sem título, como hoje); recuo s24, espaço s16; foto com recorte `MDRoundedShape(.medium)` e fundo de carregamento `MDRoleStyle(.surfaceContainerHighest)`; `Divider()` → `MDDivider()`; comentários carregando: `FMCommentRow(comment: Self.placeholderComment).mdSkeleton(isActive: true)`; vazio `.bodyMedium`/`.onSurfaceVariant`; "Tentar de novo" `.md(.text)`. Barra de comentário: fundo `MDRoleStyle(.surfaceContainer)` com `MDDivider()` em cima; marcar alguém `MDIconButton(systemImage: "person.crop.circle.badge.plus", accessibilityLabel: FMCopy.muralMentionPickerTitle)`; campo `MDTextField(text: $viewModel.commentText, placeholder: FMCopy.muralCommentInputPlaceholder)` com o mesmo `.disabled`; enviar `MDIconButton(systemImage: "paperplane.fill", accessibilityLabel: FMCopy.muralCommentSendAccessibilityLabel, variant: .filled)` com o mesmo `.disabled(!viewModel.canSubmitComment)`; o progresso de envio ocupa `MDTouchTarget.minimum` × `MDTouchTarget.minimum`.
- **Compose:** a barra feita à mão vira `MDTopAppBar(title: title, isScrolled: isScrolled) { Button(FMCopy.cancelButtonLabel) { dismiss() }.buttonStyle(.md(.text)).disabled(viewModel.isSubmitting) } trailing: { submitButton }` (cancelar continua texto e continua fechando na hora, sem diálogo); enviar `Text(ctaLabel)` com `.buttonStyle(.md(.text))` e a mesma regra `!viewModel.canSubmit`; `ScrollView` com `.fmTracksTopBarScroll($isScrolled)`; fundo `.mdBackground(.surface)`; tamanho mínimo do Mac por `FMAppMetrics`. Legenda `MDTextField(text: $viewModel.text, placeholder: FMCopy.muralComposeTextPlaceholder, axis: .vertical)` (nada de `TextEditor`, sem limite de linhas). Convite de foto: o mesmo `PhotosPicker`, rótulo com ícone `.titleLarge` e texto `.bodyLarge` em `.md(.onSurfaceVariant)`, altura mínima `FMAppMetrics.composePhotoInviteMinHeight`, fundo `MDRoleStyle(.surfaceContainerHighest)` em `MDRoundedShape(.medium)`. "Adicionar fotos" compacto: `MDButtonLabel(title: FMCopy.muralComposeAddPhotosCTA, systemImage: "photo.badge.plus")` com `.buttonStyle(.md(.outlined))`. Carrossel com recorte `MDRoundedShape(.medium)`; foto que não decodifica: `Rectangle().fill(MDRoleStyle(.surfaceContainerHighest))` nas duas plataformas. Sobreposição por `stagedPhotoOverlay(for:)`: `.progress` → véu `MDRoleStyle(MDScrimMetrics.color, opacity: MDScrimMetrics.opacity)` + `ProgressView()` num disco de superfície inversa, mantendo o que a Task 2 já fez (`FMProgressRoles.onPhotoDisc`: `.progressViewStyle(.mdCircular(indicator: FMProgressRoles.onPhotoDisc.indicator))` com `.background(MDRoleStyle(FMProgressRoles.onPhotoDisc.background), in: Circle())`); o arco `primary` da raiz sobre a foto escurecida não contrasta e é o defeito que a Task 2 corrigiu, então não o restaure; `.failed` → véu + `Button { retry } label: { FMOnPhotoLabel(FMCopy.muralComposePhotoUploadFailedLabel, systemImage: "arrow.clockwise.circle.fill") }.buttonStyle(.plain)`. Remover foto: `MDIconButton(systemImage: "xmark", accessibilityLabel: FMCopy.muralComposeRemovePhotoAccessibilityLabel, variant: .tonal)`. Linhas de opção: `MDChip(FMCopy.muralComposeMentionPickerTrigger, kind: .assist, systemImage: "person.crop.circle.badge.plus") { … }` e iguais para local (`"mappin.and.ellipse"`) e lembrete (`"bell"`), com as mesmas ações. Contador, avisos e dica `.bodyMedium`/`.onSurfaceVariant`; erro de publicação `.bodyMedium`/`.md(.error)`. As três folhas aninhadas ficam como estão.

- [ ] **Step 1: Rodar a Checagem C nos dois arquivos e ver falhar.**
- [ ] **Step 2: Escrever o teste que falha**

```swift
import XCTest
@testable import FridgeMagnet

@MainActor
final class ComposeScreensTests: XCTestCase {
    func testEveryUploadStateHasItsOverlay() {
        XCTAssertEqual(ComposeRecadoView.stagedPhotoOverlay(for: .pending), .progress)
        XCTAssertEqual(ComposeRecadoView.stagedPhotoOverlay(for: .uploading), .progress)
        XCTAssertEqual(ComposeRecadoView.stagedPhotoOverlay(for: .failed), .failed)
        XCTAssertEqual(ComposeRecadoView.stagedPhotoOverlay(for: .uploaded(objectKey: "k")), .none)
    }
    func testComposeBuildsInBothModes() {
        _ = ComposeRecadoView(mode: .new) { _ in }
        _ = ComposeRecadoView(mode: .editing(recadoID: UUID()), initialText: "x") { _ in }
    }
}
```
(Ajuste os rótulos dos inicializadores aos de `ComposeRecadoView.swift:36-57`, sem mudá-los.)

- [ ] **Step 3: Rodar e ver falhar** — `type 'ComposeRecadoView' has no member 'stagedPhotoOverlay'`.
- [ ] **Step 4: Migrar** os dois arquivos como descrito.
- [ ] **Step 5: Rodar e ver passar** — Checagem C → só `fim-C: 1`; Verificação do cliente (N + 2).
- [ ] **Step 6: Commit**

```bash
git add client/FridgeMagnet/Features/Mural/RecadoDetailView.swift client/FridgeMagnet/Features/Mural/ComposeRecadoView.swift client/FridgeMagnetTests/ComposeScreensTests.swift
git commit -F- <<'EOF'
feat(mural): detalhe do recado e tela de novo recado no Material

Em linguagem simples: a folha de detalhe com os comentários e a tela de escrever recado passam a usar o visual do Material; o aviso de foto que falhou fica legível sobre qualquer foto, e cancelar continua fechando na hora.

Detalhe: mdSheetStyle, MDDivider, barra de comentário em surfaceContainer com MDTextField e
MDIconButton. Compose: MDTopAppBar como cabeçalho de diálogo de tela cheia (folha no Mac),
legenda em MDTextField vertical, opções em assist chips, véu scrim 0,32 e falha em FMOnPhotoLabel.
EOF
```

---

### Task 10: Mural — folhas de menção, local e lembrete, e Arquivados

**Depende de:** Tasks 2–5. **Paralelo:** grupo `telas`.

**Files:**
- Modify: `client/FridgeMagnet/Features/Mural/MentionPickerView.swift:95-202`
- Modify: `client/FridgeMagnet/Features/Mural/LocationSearchView.swift:24-104`
- Modify: `client/FridgeMagnet/Features/Mural/ReminderConfigView.swift:38-80`
- Modify: `client/FridgeMagnet/Features/Mural/ArchivedRecadosView.swift:26-215`
- Test: `client/FridgeMagnetTests/MuralSheetsTests.swift`

**Interfaces:**
- Consumes: `View.mdSheetStyle()`, `MDSheetHeader(title:)`, `MDTextField(text:placeholder:leadingSystemImage:)`, `MDListItem(headline:supporting:isSelected:leading:trailing:)`, `.md(.filled/.text, fullWidth:)`, `MDButtonLabel`, `MDCard(.filled)`, `MDCardMetrics`, `MDRoundedShape`, `View.mdBackground()`, `MDRoleStyle`; `FMSkeletonCard`, `FMSkeleton`, `FMPhotoPlaceholder`, `FMPhotoCarousel`.
- Produces: `ArchivedRecadosView.navigationTitleText: String` (static, `FMCopy.muralArchivedTitle`).

O que muda:
- **As três folhas:** `VStack(spacing: 0) { MDSheetHeader(title: <título atual>); conteúdo com recuo s24 nas laterais e embaixo }` e `.mdSheetStyle()` (o Lembrete mantém `.presentationDetents([.medium])` e o `frame(maxHeight: .infinity, alignment: .top)`). Mensagens `.bodyMedium` em `.error` ou `.onSurfaceVariant`; "Tentar de novo" `.md(.text)`; "Cancelar" `.md(.text, fullWidth: true)`; "Concluir" `.md(.filled, fullWidth: true)` com o mesmo `.disabled` do Lembrete.
- **Menção:** busca `MDTextField(text: $searchText, placeholder: FMCopy.muralMentionPickerSearchPlaceholder)`; cada linha continua `Button { viewModel.toggle(member) }.buttonStyle(.plain)`, com rótulo `MDListItem(headline: <nome atual>, isSelected: isSelected, leading: { EmptyView() }, trailing: { if isSelected { Image(systemName: "checkmark") } })` (a marca continua, além do contêiner e do traço de selecionado).
- **Local:** busca `MDTextField(text: $query, placeholder: FMCopy.muralLocationSearchPlaceholder, leadingSystemImage: "magnifyingglass")`, levando os modificadores que hoje estão no `TextField` (`LocationSearchView.swift:58-65`); cada resultado é o mesmo `Button(.plain)` com rótulo `MDListItem(headline:supporting:leading: { Image(systemName: "mappin.circle.fill") })`, `supporting` com a mesma condição de hoje para o subtítulo; separadores nativos e `listRowBackground(Color.clear)` como hoje.
- **Lembrete:** `DatePicker` e `Picker(.menu)` nativos com `.mdTypography(.bodyLarge)`.
- **Arquivados:** sai a linha de título da lista; a `List` ganha `.navigationTitle(Self.navigationTitleText)`, `.mdBackground()` e, no iOS, `.toolbarBackground(MDRoleStyle(.surface), for: .navigationBar)` com `.toolbarBackgroundVisibility(.visible, for: .navigationBar)` (nome do iOS 18; o antigo `.toolbarBackground(_: Visibility, for:)` está marcado para troca) (barra do sistema, com voltar e gesto). Esqueleto, vazio e erro como no feed (Task 8); cartão `MDCard(.filled)`; foto como no cartão do feed (recorte de cima, recuo negativo `MDCardMetrics.padding`, carregando `FMPhotoPlaceholder()`); texto `.bodyLarge` com `lineLimit(5)`; desarquivar `Button { … } label: { MDButtonLabel(title: FMCopy.muralArchivedUnarchiveCTA, systemImage: "arrow.uturn.backward") }.buttonStyle(.md(.text))`, com a mesma ação e o mesmo estado de hoje.

- [ ] **Step 1: Rodar a Checagem C nos quatro arquivos e ver falhar.**
- [ ] **Step 2: Escrever o teste que falha**

```swift
import XCTest
@testable import FridgeMagnet

@MainActor
final class MuralSheetsTests: XCTestCase {
    func testArchivedTitleMovesToSystemBar() {
        XCTAssertEqual(ArchivedRecadosView.navigationTitleText, FMCopy.muralArchivedTitle)
    }
    func testSheetsBuild() {
        _ = MentionPickerView(initiallySelected: []) { _ in }
        _ = LocationSearchView { _ in }
        _ = ReminderConfigView(initialEventAt: nil, initialOffset: nil) { _, _ in }
        _ = ArchivedRecadosView()
    }
}
```
(Ajuste os rótulos aos inicializadores atuais, sem mudá-los.)

- [ ] **Step 3: Rodar e ver falhar** — `type 'ArchivedRecadosView' has no member 'navigationTitleText'`.
- [ ] **Step 4: Migrar** os quatro arquivos como descrito.
- [ ] **Step 5: Rodar e ver passar** — Checagem C → só `fim-C: 1`; Verificação do cliente (N + 2).
- [ ] **Step 6: Commit**

```bash
git add client/FridgeMagnet/Features/Mural/MentionPickerView.swift client/FridgeMagnet/Features/Mural/LocationSearchView.swift client/FridgeMagnet/Features/Mural/ReminderConfigView.swift client/FridgeMagnet/Features/Mural/ArchivedRecadosView.swift client/FridgeMagnetTests/MuralSheetsTests.swift
git commit -F- <<'EOF'
feat(mural): folhas de marcar pessoa, local e lembrete, e arquivados no Material

Em linguagem simples: as janelinhas de marcar alguém, de buscar um local e de configurar o lembrete, e a lista de recados arquivados, passam a usar o visual do Material; os arquivados mostram o título na barra de cima, com o botão de voltar de sempre.

Folhas com mdSheetStyle e MDSheetHeader; buscas em MDTextField; linhas em MDListItem (seleção com
contêiner, traço e marca). Arquivados: navigationTitle na barra do sistema tingida de surface,
cartões MDCard filled, desarquivar em .md(.text).
EOF
```

---

### Task 11: Remoção da fachada antiga e prova por grep

**Depende de:** Tasks 6–10. **Paralelo:** não.

**Files:**
- Delete: `client/FridgeMagnet/DesignSystem/FMTheme.swift`
- Delete: `client/FridgeMagnet/DesignSystem/FMStyles.swift`
- Modify: `client/FridgeMagnetTests/DesignTokenTests.swift` (apaga `testSpacingScaleMatchesUISpec`, `testLayoutMetricsMatchUISpec` e `testComposeFullScreenDimensionsMatchUISpec`; ficam `testAppMetricsMatchUISpec` e `testMaterialDesignPackageIsLinked`; o comentário do arquivo passa a dizer que o pacote testa os tokens do Material e este arquivo só as medidas do app, sem citar os nomes antigos, que a prova do Step 1 procura também nos testes)
- Modify: `client/FridgeMagnet/DesignSystem/FMProgressRoles.swift` (saem `onAppleButton` e `onAccentButton` com os comentários deles; fica só `onPhotoDisc`; o comentário do tipo deixa de citar por nome os símbolos que a Checagem C e a prova `fim1` procuram — escreva "a cor de destaque do sistema" no lugar do nome do símbolo)
- Modify: `client/FridgeMagnetTests/FMProgressRolesTests.swift` (saem `testAccentButtonIndicatorContrastsWithSystemBlueOnIOS` e `testAppleButtonIndicatorContrastsWithBlackAndWhiteButton`; o contraste do arco do botão da Apple já é testado no pacote)

**Interfaces:**
- Consumes: nada novo.
- Produces: `client/FridgeMagnet/DesignSystem/` só com `FMCopy`, `FMAppMetrics`, `FMThemePreference`, `FMProgressRoles` (só `onPhotoDisc`), `FMTopBarScroll` e os componentes das Tasks 3 e 4.
- `FMProgressRoles` (nascido na Task 2): depois da Task 6 os botões Google, Microsoft e Apple deixam de usar `onAccentButton` e `onAppleButton`; remova os dois papéis e o teste do botão de cor cheia e do botão da Apple, e mantenha só `onPhotoDisc` (usado pelo compose, Task 9); os testes `testPhotoDiscIndicatorContrastsWithDiscInEveryScheme`, `testOutlinedButtonWaitUsesRootPrimaryNotOnPrimary` e `testRootDefaultRoleWouldNotContrastWithPhotoDisc` ficam (não citam os papéis removidos). `Color.accentColor` não segue o `.tint` do tema: nunca o use esperando `primary`.

- [ ] **Step 1: Rodar a prova e ver falhar**

```bash
grep -rnE '\bFM(Spacing|Typography|Color|Layout)\b|\bFMCard\b|FMPrimaryButtonStyle|jkPrimary|jkGlassBackground|FMGlassBackground|jkShimmerPlaceholder|FMShimmerPlaceholder|jk(Accent|Destructive|ScreenBackgroundBase|CardSurfaceBase)' client/FridgeMagnet client/FridgeMagnetTests; echo "fim1: $?"
grep -rnE '(ultraThin|thin|regular|thick|ultraThick)Material|: Material\b|Material\(' client/FridgeMagnet; echo "fim2: $?"
grep -rnE '\.font\(' client/FridgeMagnet/Features client/FridgeMagnet/DesignSystem; echo "fim3: $?"
grep -rnE '(Text|Label|Button|TextField|SecureField|Toggle|Picker|Menu|Link|ShareLink|NavigationLink|MD[A-Za-z]+)\("[^"]|(navigationTitle|accessibilityLabel|accessibilityHint|accessibilityValue|help|confirmationDialog|alert)\("[^"]|(title|placeholder|label|message|prompt|subject|accessibilityLabel|removeAccessibilityLabel|supportingText|errorText):[[:space:]]*"[^"]' client/FridgeMagnet | grep -v 'DesignSystem/FMCopy.swift'; echo "fim4: $?"
grep -rn 'onTapGesture' client/FridgeMagnet/Features client/FridgeMagnet/DesignSystem; echo "fim5: $?"
```
Expected agora: `fim1` imprime as definições em `FMTheme.swift`, `FMStyles.swift` e os testes antigos de `DesignTokenTests.swift`.

- [ ] **Step 2: Apagar os dois arquivos e os três testes antigos de `DesignTokenTests`; tirar de `FMProgressRoles.swift` os dois papéis transitórios e de `FMProgressRolesTests.swift` os dois testes deles** (antes, confirme com `grep -rn 'onAppleButton\|onAccentButton' client/FridgeMagnet` que nenhuma tela ainda os usa; se usar, pare e relate).

- [ ] **Step 3: Rodar a prova e ver passar**

Expected: só `fim1: 1`, `fim2: 1`, `fim3: 1`, `fim4: 1`, `fim5: 1`, cada um sem nenhuma linha antes. Além disso:

```bash
G="$(git rev-parse --git-dir)"
git diff --stat main -- backend Shared; git diff --stat "$(cat "$G/fm-planoA-head.txt")" -- desing-system; echo "fim6"
```
(`desing-system/` não existe na `main`: compará-lo com ela listaria o Plano A inteiro; a base é o commit gravado no Step 0 da Task 1.)
Expected: nada antes de `fim6`.

- [ ] **Step 4: Verificação do cliente** — N − 5 testes XCTest (3 de `DesignTokenTests` e 2 de `FMProgressRolesTests`), `** TEST SUCCEEDED **`, `** BUILD SUCCEEDED **`, nada antes de `fim-avisos`; e também `cd desing-system && swift test` → `Test run with … passed` (o pacote continua verde sozinho).

- [ ] **Step 5: Commit**

```bash
git add -A client/FridgeMagnet/DesignSystem client/FridgeMagnetTests/DesignTokenTests.swift client/FridgeMagnetTests/FMProgressRolesTests.swift
git commit -F- <<'EOF'
refactor(design-system): sai o visual antigo de vidro translúcido

Em linguagem simples: as peças do visual antigo, de vidro translúcido, saem do app; agora todas as telas usam só o novo visual do Material, e uma busca no código confirma que não sobrou nenhum resto do antigo.

Apagados FMTheme.swift (FMSpacing, FMTypography, FMColor, FMLayout) e FMStyles.swift
(jkGlassBackground, FMCard, jkPrimary, jkShimmerPlaceholder). DesignTokenTests fixa só as medidas
do app; os tokens do Material são testados no pacote. Prova por grep: sem token antigo, sem
material translúcido, sem .font, sem texto literal fora de FMCopy, sem gesto de toque solto.
EOF
```

---

## Cobertura do desenho

| Item do desenho (seção "Aplicação nas telas" e afins) | Task |
|---|---|
| Pacote no build do app; testes do pacote no comando do cliente | 1 |
| `FMCopy` em arquivo próprio; textos novos (tema, rótulos de leitura de tela) em `FMCopy` | 1 |
| Medidas do app em `FMAppMetrics`; testes de design do app só com elas | 1, 11 |
| Padrão azul, escolha explícita guardada no aparelho, linha "Tema deste aparelho" na Casa | 2 |
| Papéis resolvidos pelo ambiente; menus, seletores e progresso tingidos pela raiz | 2 |
| Catálogo aberto por linha de depuração na Casa | 2 |
| Reações como seis botões de ícone de alternância (40/48, traço, rótulo pt-BR) | 3 |
| Menções em input chips; selos em chips estáticos; texto sobre foto em superfície inversa | 3 |
| Componentes compostos reescritos no app sobre o pacote | 3, 4 |
| Contêiner de navegação no lugar do `TabView`, destinos vivos, ⌘1/⌘2 | 5 |
| Barra superior pequena só nas raízes e no compose; título deixa de rolar | 5, 7, 8, 9 |
| Login: Apple própria com altura 48; Google e Microsoft outlined só texto | 6 |
| Rótulo flutuante só no nome da casa e no código; tremor some com Reduzir movimento | 6 |
| Cartão filled; FAB com ⌘N; compose como diálogo de tela cheia no iPhone e folha no Mac | 8, 9 |
| Folhas com superfície do Material, alça do sistema e cabeçalho com título | 7, 9, 10 |
| Arquivados com a barra do sistema tingida | 10 |
| Nativos deliberados (alertas, diálogos, menus, seletores, fotos, mapa, puxar, deslizar) | Global Constraints |
| Nenhuma tela com material translúcido, `FMSpacing`/`FMTypography`/`FMColor`/`FMLayout`, texto fora de `FMCopy` | 11 |

## Roteiro para o Joel (verificação humana, depois da Task 11)

Cada item nos dois temas (Casa → "Tema deste aparelho"), claro e escuro, no iPhone e no Mac, com letra grande e com "Aumentar contraste": login (três botões da mesma altura), criar casa e código inválido (com e sem "Reduzir movimento"), Casa (barra parada, lápis, deslizar para remover, Arquivados com voltar e gesto de borda), convite, primer, mural (rolar com a barra mudando de cor, puxar para atualizar, FAB acima da barra de abas, ⌘N no Mac), cartão com fotos claras (legenda legível), reações no menor iPhone, detalhe e comentário, compose (foto com falha, cancelar), as três folhas, troca de aba sem recarregar nem perder a rolagem, ⌘1/⌘2 no Mac, catálogo de depuração. As dez verificações pendentes das fases 1 e 2 entram já neste visual.

## Notas da integração final

- **Nova Janela e Command N (Mac):** a `WindowGroup` põe "Nova Janela" em Command N no menu Arquivo, o mesmo atalho do botão de criar recado. O app é de janela única, então o item sai do menu (`CommandGroup(replacing: .newItem) {}` em `FridgeMagnetApp.swift`) e Command N fica só do compose; `MuralFeedScreensTests.testMenuBarHasNoCommandNItemSoComposeShortcutIsFree` trava isso. O atalho é da janela e continua vivo com o compose ou o detalhe abertos, por isso a ação do botão só começa um compose novo quando nenhum dos dois está aberto (`MuralFeedView.canStartCompose`).
- **Base de avisos:** a linha de base da Task 1 tinha 8 avisos; o aviso de `FMStyles.swift` (conversão de função não-Sendable) sumiu junto com o arquivo, apagado na Task 11, e a base agora tem 7. A V do zero da onda de correção final confirma os 7 e nenhum aviso novo.
