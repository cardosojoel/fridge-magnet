# Pacote MaterialDesign (Plano A) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Criar em `desing-system/` o pacote SwiftPM local `MaterialDesign`, com os tokens e os componentes do Material 3 que o app usa, testado por `swift test` e documentado, pronto para o Plano B aplicá-lo às telas.

**Architecture:** Tokens são dados puros (`UInt32` para cor, `CGFloat`/`Double` para medidas) e funções puras testáveis; os papéis de cor chegam às telas como um `ShapeStyle` (`MDRoleStyle`) que se resolve pelo ambiente (tema, claro/escuro, contraste). Todo componente interativo é um `ButtonStyle`/`View` sobre `Button`, apoiado numa superfície comum (`MDInteractiveSurface`) que desenha contêiner, contorno, camada de estado e sombra a partir de um `MDComponentColors` puro. As constantes de cor são geradas uma única vez com a `material-color-utilities` numa pasta descartável fora do repositório.

**Tech Stack:** Swift 6 (modo de linguagem 6, concorrência estrita), SwiftUI, SwiftPM (`swift-tools-version:6.2`), Swift Testing (`import Testing`), Xcode 27.2 / Swift 6.4.2. Sem dependências.

**Spec:** `docs/superpowers/specs/2026-11-29-material-design-system-design.md` (o desenho aprovado; é a autoridade). Base factual: `.backup/material-recon-2026-11-29/` (`m3-tokens.md`, `m3-componentes.md`, `org-material.md`, `integracao.md`, `recon.json`, `critica-do-desenho.json`).

## Global Constraints

- Pasta `desing-system/` (com essa grafia), alvo/produto/módulo `MaterialDesign`, alvo de teste `MaterialDesignTests`, prefixo `MD` em todo tipo público.
- Manifesto: `// swift-tools-version:6.2` na linha 1; `platforms: [.iOS(.v18), .macOS(.v26)]`; `swiftLanguageModes: [.v6]`; nenhuma dependência; nenhum recurso (sem `Resources/`, `.xcassets`, fontes ou imagens).
- Nada fora de `desing-system/` muda neste plano, salvo o próprio arquivo de plano: `client/`, `backend/` e `Shared/` ficam intocados (o cliente é o Plano B). Este plano não roda `xcodegen`, então `client/Local.xcconfig` não é necessário.
- Não ler `.env*`, `*.p8`, `*.pem`, `*.key` nem `client/Local.xcconfig`. Nenhum segredo no pacote.
- Swift 6 com concorrência estrita e **zero aviso**: tipos de token são `Sendable`; testes que criam `View` são `@MainActor`.
- **Nenhum texto visível nasce no pacote.** Títulos, rótulos e textos de acessibilidade entram como parâmetro `String`. Única exceção: `MDCatalogView` (`#if DEBUG`), que mostra nomes de token.
- Todo componente interativo é feito sobre `Button` (ou `Toggle`/`Picker`), nunca sobre `onTapGesture`. Seleção usa `.accessibilityAddTraits(.isSelected)`; título de barra e de folha usa `.isHeader`.
- Nenhum material translúcido (`Material`, `.ultraThinMaterial`, `.regularMaterial`, `.thickMaterial`) no pacote: superfícies são opacas, por papel de cor.
- Tipografia nunca com tamanho fixo: `Font.system(size:weight:)` só dentro do modificador `mdTypography`, com o tamanho vindo de `@ScaledMetric`. Tracking 0 (o da fonte do sistema).
- Alturas de componente (32, 40, 56, 64, 72, 88) são **mínimos** (`frame(minHeight:)`), nunca altura fixa de contêiner com texto.
- Alvo de toque mínimo: 48 no iOS/iPadOS, 36 no macOS; o desenho não muda, só a área tocável.
- Fora de escopo: ripple, molas, troca de forma ao pressionar, progresso ondulado, tamanhos de botão além do `button-small`, estilos tipográficos "emphasized", papéis `*-fixed`, `background`/`onBackground` e `surfaceTint`.
- "Reduzir movimento": toda animação do pacote passa por `MDMotionSpec.resolved(_:reduceMotion:)` / `mdAnimation(_:value:)` e vira troca instantânea (ou esmaecimento, onde o plano disser).
- Sombra só na forma de fundo, nunca no conteúdo; uma sombra por nível (a ambiente do par do Material, Task 5).
- **Desvio deliberado de contorno:** contorno de controle interativo (botão outlined, botão de ícone outlined, chips interativos, campo outlined, segmentado) usa o papel `outline`, não `outline-variant`, para cumprir o mínimo de 3:1 do desenho (`outline-variant` dá 1,62:1 no baseline). `outline-variant` fica só para divisor, cartão outlined e chip estático. Contorno desabilitado de qualquer controle: `onSurface` a 0,12.
- Origem dos valores: `material-components/material-web`, commit `875a8b6b8827de2efdd51fc0c387c90b9954404a`, `tokens/versions/latest/sass/` (Material 3, versão 34.0.21), Apache-2.0; conjunto novo quando a geração traz dois (`button-small`, `icon-button-small`, `fab`, `extended-fab`, `nav-bar` + `nav-bar-item-vertical`, `nav-rail-collapsed` + `nav-rail-item*`, `app-bar*`); botão segmentado de `tokens/versions/v0_192/_md-comp-outlined-segmented-button.scss`. Correções dos conferentes aplicadas: foco e pressionado 0,10 (não 0,12); contêiner de botão desabilitado 0,10 (`md.comp.button.*`); contêiner de chip desabilitado 0,12; campo filled desabilitado 0,04; `on-*-container` vem do gerador. Cada arquivo de token abre com o cabeçalho `// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, <arquivo>:<linhas> (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt).` com o arquivo e as linhas da tarefa. Valor que não vem de token traz no comentário a origem dada na tarefa.
- Testes: Swift Testing, `@testable import MaterialDesign`, um arquivo de teste por tarefa em `desing-system/Tests/MaterialDesignTests/`. Comparação de `Double`/`CGFloat` com tolerância `abs(a - b) < 0.0005` salvo indicação.
- **Verificação do pacote** (toda tarefa roda os três antes do commit):
  1. `cd desing-system && swift test` → última linha `Test run with N tests in M suites passed`, sem falha.
  2. `cd desing-system && swift package clean && swift build 2>&1 | grep -E '\.swift:[0-9]+:[0-9]+: (warning|error)'; echo "fim: $?"` → nenhuma linha antes de `fim: 1`.
  3. `cd desing-system && xcodebuild -scheme MaterialDesign -destination 'generic/platform=iOS Simulator' build 2>&1 | grep -E '\.swift:[0-9]+:[0-9]+: (warning|error)|BUILD (SUCCEEDED|FAILED)'` → só `** BUILD SUCCEEDED **`.
- Commits em português no formato do histórico: título `tipo(escopo): resumo`; linha em branco; `Em linguagem simples: <frase>` (sem nome de arquivo, de tipo ou sigla sem explicação); linha em branco; detalhes técnicos; por último as linhas de autoria que o harness da sessão executora indicar. Commit só dos arquivos da tarefa, num worktree, nunca na `main`.

## Review Focus

1. **Seleção mostrada só por cor.** Botão de ícone de alternância, chip de filtro e segmento selecionado precisam de um sinal além da cor (contêiner que aparece/some, contorno que some, marca de seleção) e do traço `.isSelected`. Testes: Task 8 `outlinedToggleSignalsSelectionByShape`; Task 10 `filterChipSelectionAddsCheckmark` e `segmentSelectionAddsCheckmark`.
2. **Letra grande (Dynamic Type).** Tamanho e entrelinha crescem na mesma proporção e nenhum contêiner com texto tem altura fixa. Teste: Task 4 `scaledMetricsKeepProportion`; alturas como mínimo ficam para o revisor e o catálogo.
3. **Entrada fora do domínio.** Seleção que não está entre os destinos ou segmentos, fração de progresso negativa, maior que 1 ou `NaN`, chip mais largo que a linha. O esperado: primeiro destino visível, nenhum segmento marcado, fração presa em 0…1 (`NaN` vira 0), chip sozinho na própria linha, sem travar. Testes: Task 11 `visibleDestinationFallsBackToFirst`; Task 10 `unknownSelectionMarksNoSegment` e `flowPutsOversizeChipAlone`; Task 12 `fractionIsClamped`.
4. **Alto contraste, escuro e rosa sobre contêineres.** A biblioteca garante contraste contra a superfície mais alta, não contra cada contêiner; texto em `surfaceContainerHighest` (cartão, campo filled) e em `surfaceContainerLow` (folha) é onde falha primeiro. Teste: Task 3 `textOnSurfacesMeetsMinimum` (8 esquemas × 4 papéis de texto × 4 superfícies).
5. **Controle desabilitado com cara de ativo.** Todo botão, botão de ícone e chip desabilitado tem conteúdo em `onSurface` a 0,38, contêiner a 0,10 (botões e botões de ícone) ou 0,12 (chips) e nível 0. Testes: Task 7 `disabledColorsUseOnSurface` e `disabledOpacitiesPerComponent`; Task 8 `disabledButtonLooksDisabled`; Task 10 `disabledChipUsesChipContainerOpacity`.

---

## Mapa de arquivos

```text
desing-system/
  Package.swift                      Task 1
  NOTICE                             Task 1
  README.md                          Task 1 (cria), Task 3 (seção "Cores geradas"), Task 13 (seções finais)
  Sources/MaterialDesign/
    MDSource.swift, MDPlatform.swift                               Task 1
    Color/MDColorRole.swift, MDColorScheme.swift, MDTheme.swift,
          MDContrast.swift, Color+MDHex.swift                       Task 2
    Color/MDColorScheme+Generated.swift (gerado), MDColorScheme+Resolve.swift   Task 3
    Tokens/MDTypography.swift                                       Task 4
    Tokens/MDShape.swift, MDSpacing.swift, MDElevation.swift,
           MDMotion.swift, MDTouchTarget.swift                      Task 5
    Theme/MDEnvironment.swift, MDRoleStyle.swift, MDThemeModifiers.swift        Task 6
    State/MDStateLayer.swift, MDComponentColors.swift, MDInteractiveSurface.swift Task 7
    Components/Actions/MDButton.swift, MDIconButton.swift, MDFloatingActionButton.swift   Task 8
    Components/Containers/MDCard.swift, MDListItem.swift, MDDivider.swift, MDSheet.swift  Task 9
    Components/Input/MDTextField.swift, MDChip.swift, MDSegmentedButton.swift            Task 10
    Components/Navigation/MDNavigationDestination.swift, MDNavigationBar.swift,
          MDNavigationRail.swift, MDTopAppBar.swift, MDNavigationContainer.swift         Task 11
    Components/Feedback/MDCircularProgress.swift, MDSkeleton.swift                       Task 12
    Catalog/MDCatalogView.swift                                     Task 13
  Tests/MaterialDesignTests/
    SourceTests.swift (1), ColorFoundationTests.swift (2), ColorSchemeGeneratedTests.swift (3),
    TypographyTests.swift (4), TokenTests.swift (5), ThemeEnvironmentTests.swift (6),
    StateLayerTests.swift (7), ActionsTests.swift (8), ContainersTests.swift (9),
    InputTests.swift (10), NavigationTests.swift (11), FeedbackTests.swift (12), CatalogTests.swift (13)
```

## Ordem e paralelismo

| Task | Depende de | Grupo paralelo |
|---|---|---|
| 1 Manifesto e esqueleto | — | — |
| 2 Cor: tipos e contraste | 1 | `fundacao` |
| 4 Tipografia | 1 | `fundacao` |
| 5 Forma, espaço, elevação, movimento, toque | 1 | `fundacao` |
| 3 Geração das cores e matriz de contraste | 2 | — (pode correr junto de 4 e 5) |
| 6 Tema no ambiente | 3 | — |
| 7 Camada de estado | 5, 6 | — |
| 8 Ações | 4, 7 | `componentes` |
| 9 Contêineres | 4, 7 | `componentes` |
| 10 Entrada | 4, 7 | `componentes` |
| 11 Navegação | 4, 7 | `componentes` |
| 12 Retorno | 5, 6 | `componentes` |
| 13 Catálogo e documentação | 8–12 | — |

Tarefas do mesmo grupo só criam arquivos próprios (fontes e teste); nenhuma edita arquivo de outra.

---

### Task 1: Manifesto, esqueleto, NOTICE e README

**Depende de:** nada. **Paralelo:** não.

**Files:**
- Create: `desing-system/Package.swift`
- Create: `desing-system/Sources/MaterialDesign/MDSource.swift`
- Create: `desing-system/Sources/MaterialDesign/MDPlatform.swift`
- Create: `desing-system/NOTICE`
- Create: `desing-system/README.md`
- Test: `desing-system/Tests/MaterialDesignTests/SourceTests.swift`

**Interfaces:**
- Consumes: nada.
- Produces:
  - `public enum MDSource { static let materialWebRepository: String; static let materialWebCommit: String; static let tokenVersion: String; static let segmentedButtonTokenVersion: String; static let colorUtilitiesRepository: String; static let colorUtilitiesCommit: String }` (todos `public`).
  - `public enum MDPlatform: Sendable, Equatable { case iOS, macOS; public static var current: MDPlatform }` (`#if os(macOS)` → `.macOS`, senão `.iOS`).

- [ ] **Step 1: Escrever o manifesto e o teste que falha**

`Package.swift`: tools 6.2 na linha 1, `name: "MaterialDesign"`, `platforms: [.iOS(.v18), .macOS(.v26)]`, `products: [.library(name: "MaterialDesign", targets: ["MaterialDesign"])]`, `targets: [.target(name: "MaterialDesign"), .testTarget(name: "MaterialDesignTests", dependencies: ["MaterialDesign"])]`, `swiftLanguageModes: [.v6]`. Sem `resources:`.

```swift
import Testing
@testable import MaterialDesign

@Suite struct SourceTests {
    @Test func materialWebOriginIsPinned() {
        #expect(MDSource.materialWebRepository == "https://github.com/material-components/material-web")
        #expect(MDSource.materialWebCommit == "875a8b6b8827de2efdd51fc0c387c90b9954404a")
        #expect(MDSource.tokenVersion == "34.0.21")
        #expect(MDSource.segmentedButtonTokenVersion == "v0.192")
    }
    @Test func colorUtilitiesOriginIsPinned() {
        #expect(MDSource.colorUtilitiesRepository == "https://github.com/material-foundation/material-color-utilities")
        #expect(MDSource.colorUtilitiesCommit == "0f07b68759989d4e065b806229daba6ad000695d")
    }
    @Test func swiftTestRunsOnMacOS() {
        #expect(MDPlatform.current == .macOS)
    }
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd desing-system && swift test --filter SourceTests`
Expected: FAIL (alvo sem fontes ou `cannot find 'MDSource' in scope`).

- [ ] **Step 3: Implementar `MDSource` e `MDPlatform`** com os valores do teste.

- [ ] **Step 4: Escrever `NOTICE`** com este texto exato:

```
MaterialDesign (pasta desing-system do FridgeMagnet)

Implementação própria, em SwiftUI, que segue a especificação do Material Design 3.
Este pacote não contém código de terceiros.

Os valores de token (cor por papel, tipografia, forma, elevação, estado, movimento e medidas de
componente) foram convertidos para Swift a partir de:
  material-components/material-web - https://github.com/material-components/material-web
  commit 875a8b6b8827de2efdd51fc0c387c90b9954404a
  tokens/versions/latest/sass/ (Google Material 3, versão 34.0.21) e
  tokens/versions/v0_192/_md-comp-outlined-segmented-button.scss (versão v0.192)
  Copyright 2023 e 2026 Google LLC. Licença Apache 2.0: https://www.apache.org/licenses/LICENSE-2.0

As constantes de cor foram calculadas com:
  material-foundation/material-color-utilities - https://github.com/material-foundation/material-color-utilities
  commit 0f07b68759989d4e065b806229daba6ad000695d, implementação Swift (pasta swift/),
  executada fora deste repositório. Copyright 2023 Google LLC. Licença Apache 2.0.
Nenhuma linha da material-color-utilities está neste repositório; só os valores que ela calculou.

"Material Design" e "Google" são marcas do Google LLC e aparecem aqui só para indicar a origem.
```

- [ ] **Step 5: Escrever `README.md`** com as seções `# MaterialDesign` (uma frase: design system Material 3 em SwiftUI para iOS 18 e macOS 26, módulo `MaterialDesign`, pasta `desing-system`), `## Origem` (aponta o `NOTICE` e os dois commits), `## Como testar` (os três comandos da Verificação do pacote) e `## Regras do pacote` (os itens de Global Constraints sobre texto, `Button`, material translúcido, tipografia, alturas mínimas, alvo de toque, movimento e o desvio de contorno).

- [ ] **Step 6: Rodar a Verificação do pacote**

Expected: `Test run with 3 tests in 1 suite passed`; nenhum aviso; `** BUILD SUCCEEDED **`.

- [ ] **Step 7: Commit**

```bash
git add desing-system/Package.swift desing-system/Sources desing-system/Tests desing-system/NOTICE desing-system/README.md
git commit -F- <<'EOF'
feat(design-system): pacote MaterialDesign na pasta desing-system

Em linguagem simples: nasce a pasta do novo visual do app, ainda sem telas, com o registro de onde vêm as regras do Material Design e de como conferir que está tudo certo.

Pacote SwiftPM local (tools 6.2, iOS 18, macOS 26, modo Swift 6), módulo MaterialDesign, sem
dependências. MDSource fixa os commits de origem; MDPlatform separa iOS e macOS. NOTICE com a
atribuição Apache-2.0 do material-web e da material-color-utilities.
EOF
```

---

### Task 2: Cor — papéis, esquema, tema e contraste

**Depende de:** Task 1. **Paralelo:** grupo `fundacao` (com Tasks 4 e 5).

**Files:**
- Create: `desing-system/Sources/MaterialDesign/Color/MDColorRole.swift`
- Create: `desing-system/Sources/MaterialDesign/Color/MDColorScheme.swift`
- Create: `desing-system/Sources/MaterialDesign/Color/MDTheme.swift`
- Create: `desing-system/Sources/MaterialDesign/Color/MDContrast.swift`
- Create: `desing-system/Sources/MaterialDesign/Color/Color+MDHex.swift`
- Test: `desing-system/Tests/MaterialDesignTests/ColorFoundationTests.swift`

**Interfaces:**
- Consumes: nada.
- Produces:
  - `public enum MDColorRole: String, CaseIterable, Sendable` com 34 casos nesta ordem: `primary, onPrimary, primaryContainer, onPrimaryContainer, secondary, onSecondary, secondaryContainer, onSecondaryContainer, tertiary, onTertiary, tertiaryContainer, onTertiaryContainer, error, onError, errorContainer, onErrorContainer, surface, surfaceDim, surfaceBright, surfaceContainerLowest, surfaceContainerLow, surfaceContainer, surfaceContainerHigh, surfaceContainerHighest, onSurface, surfaceVariant, onSurfaceVariant, outline, outlineVariant, inverseSurface, inverseOnSurface, inversePrimary, scrim, shadow`.
  - `public struct MDColorScheme: Sendable, Hashable` com 34 `public let <papel>: UInt32` (0xRRGGBB, sem alfa) declarados **na mesma ordem e com os mesmos nomes** dos casos acima (o inicializador memberwise interno é o que o arquivo gerado da Task 3 chama); `public subscript(role: MDColorRole) -> UInt32`.
  - `public enum MDTheme: String, CaseIterable, Sendable, Identifiable { case blue, pink; public static let defaultTheme: MDTheme /* .blue */; public var id: String; public var seed: UInt32 }` — `blue.seed == 0x0D47A1`, `pink.seed == 0xE91E63`.
  - `public enum MDContrast { static func relativeLuminance(_ hex: UInt32) -> Double; static func ratio(_ a: UInt32, _ b: UInt32) -> Double; static let textMinimum: Double /* 4.5 */; static let textMinimumHighContrast: Double /* 7.0 */; static let controlOutlineMinimum: Double /* 3.0 */ }` (todos `public`). Luminância relativa da WCAG 2.x: canal/255, linear = c ≤ 0,04045 ? c/12,92 : ((c+0,055)/1,055)^2,4; L = 0,2126 R + 0,7152 G + 0,0722 B; razão = (Lmaior + 0,05)/(Lmenor + 0,05).
  - `extension Color { public init(mdHex: UInt32, opacity: Double = 1) }` — `Color(.sRGB, red:green:blue:opacity:)` com cada canal/255.

- [ ] **Step 1: Escrever o teste que falha**

```swift
import Testing
import SwiftUI
@testable import MaterialDesign

extension MDColorScheme {
    /// Papel de índice i vale UInt32(i + 1), na ordem de MDColorRole.allCases.
    static func fixtureNumberedByRole() -> MDColorScheme { /* escreva os 34 argumentos: MDColorScheme(primary: 1, onPrimary: 2, …, shadow: 34) */ }
}

@Suite struct ColorFoundationTests {
    @Test func thereAreThirtyFourRolesInOrder() {
        #expect(MDColorRole.allCases.count == 34)
        #expect(MDColorRole.allCases.first == .primary)
        #expect(MDColorRole.allCases.last == .shadow)
        #expect(MDColorRole.onSurfaceVariant.rawValue == "onSurfaceVariant")
    }
    @Test func subscriptReturnsEachRolesOwnValue() {
        let scheme = MDColorScheme.fixtureNumberedByRole()
        for (index, role) in MDColorRole.allCases.enumerated() {
            #expect(scheme[role] == UInt32(index + 1), "\(role)")
        }
    }
    @Test func luminanceExtremes() {
        #expect(abs(MDContrast.relativeLuminance(0xFFFFFF) - 1) < 0.0005)
        #expect(MDContrast.relativeLuminance(0x000000) == 0)
    }
    static let wcagRows: [(a: UInt32, b: UInt32, ratio: Double)] = [
        (0xFFFFFF, 0x000000, 21.0), (0x777777, 0xFFFFFF, 4.4781), (0x6750A4, 0xFFFFFF, 6.4412),
        (0xCAC4D0, 0xFEF7FF, 1.6206), (0x1D1B20, 0xFEF7FF, 16.2313),
    ]
    @Test(arguments: wcagRows) func ratioMatchesWCAG(row: (a: UInt32, b: UInt32, ratio: Double)) {
        #expect(abs(MDContrast.ratio(row.a, row.b) - row.ratio) < 0.0005)
        #expect(MDContrast.ratio(row.a, row.b) == MDContrast.ratio(row.b, row.a))
    }
    @Test func ratioOfSameColorIsOne() { #expect(MDContrast.ratio(0x0D47A1, 0x0D47A1) == 1) }
    @Test func thresholdsFollowTheDesign() {
        #expect(MDContrast.textMinimum == 4.5)
        #expect(MDContrast.textMinimumHighContrast == 7.0)
        #expect(MDContrast.controlOutlineMinimum == 3.0)
    }
    @Test func hexBecomesSRGBColor() {
        let c = Color(mdHex: 0x336699, opacity: 0.5).resolve(in: EnvironmentValues()).cgColor.components!
        #expect(abs(c[0] - 0.2) < 0.002 && abs(c[1] - 0.4) < 0.002 && abs(c[2] - 0.6) < 0.002 && abs(c[3] - 0.5) < 0.002)
    }
    @Test func themesCarryTheirSeeds() {
        #expect(MDTheme.allCases == [.blue, .pink])
        #expect(MDTheme.blue.seed == 0x0D47A1 && MDTheme.pink.seed == 0xE91E63)
        #expect(MDTheme.defaultTheme == .blue && MDTheme.pink.rawValue == "pink")
    }
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd desing-system && swift test --filter ColorFoundationTests`
Expected: FAIL, `cannot find 'MDContrast' in scope` (e afins).

- [ ] **Step 3: Implementar os cinco arquivos** com as assinaturas de Interfaces. `MDColorScheme` sem nenhuma constante ainda (elas chegam na Task 3).

- [ ] **Step 4: Rodar e ver passar**

Run: `cd desing-system && swift test --filter ColorFoundationTests` → `passed`.

- [ ] **Step 5: Verificação do pacote** (três comandos) → como em Global Constraints.

- [ ] **Step 6: Commit**

```bash
git add desing-system/Sources/MaterialDesign/Color desing-system/Tests/MaterialDesignTests/ColorFoundationTests.swift
git commit -F- <<'EOF'
feat(design-system): papéis de cor e cálculo de contraste

Em linguagem simples: o novo visual ganha a lista de cores com função definida (fundo, texto, destaque, erro) e uma conta que mede se um texto fica legível sobre o fundo.

MDColorRole (34 papéis do Material 3), MDColorScheme (hex UInt32 por papel), MDTheme (azul
#0D47A1 e rosa #E91E63, padrão azul), MDContrast (luminância e razão da WCAG 2.x) e
Color(mdHex:).
EOF
```

---

### Task 3: Geração dos esquemas azul e rosa e matriz de contraste

**Depende de:** Task 2. **Paralelo:** não com a 2; pode correr junto das Tasks 4 e 5 (arquivos disjuntos).

**Files:**
- Create (gerado): `desing-system/Sources/MaterialDesign/Color/MDColorScheme+Generated.swift`
- Create: `desing-system/Sources/MaterialDesign/Color/MDColorScheme+Resolve.swift`
- Modify: `desing-system/README.md` (acrescenta a seção `## Cores geradas`)
- Test: `desing-system/Tests/MaterialDesignTests/ColorSchemeGeneratedTests.swift`

**Interfaces:**
- Consumes: `MDColorScheme` (memberwise interno, 34 rótulos), `MDColorRole`, `MDTheme`, `MDContrast` (Task 2).
- Produces:
  - `extension MDColorScheme { static let blueLight, blueDark, blueLightHighContrast, blueDarkHighContrast, pinkLight, pinkDark, pinkLightHighContrast, pinkDarkHighContrast: MDColorScheme }` (internos, gerados).
  - `extension MDColorScheme { public static func resolve(theme: MDTheme, dark: Bool, highContrast: Bool) -> MDColorScheme }`.

- [ ] **Step 1: Escrever o teste que falha**

```swift
import Foundation
import Testing
@testable import MaterialDesign

struct SchemeCase: Sendable, CustomTestStringConvertible {
    let name: String; let scheme: MDColorScheme; let theme: MDTheme; let dark: Bool; let highContrast: Bool
    var testDescription: String { name }
}
let allSchemeCases: [SchemeCase] = [
    .init(name: "blueLight", scheme: .blueLight, theme: .blue, dark: false, highContrast: false),
    .init(name: "blueDark", scheme: .blueDark, theme: .blue, dark: true, highContrast: false),
    .init(name: "blueLightHighContrast", scheme: .blueLightHighContrast, theme: .blue, dark: false, highContrast: true),
    .init(name: "blueDarkHighContrast", scheme: .blueDarkHighContrast, theme: .blue, dark: true, highContrast: true),
    .init(name: "pinkLight", scheme: .pinkLight, theme: .pink, dark: false, highContrast: false),
    .init(name: "pinkDark", scheme: .pinkDark, theme: .pink, dark: true, highContrast: false),
    .init(name: "pinkLightHighContrast", scheme: .pinkLightHighContrast, theme: .pink, dark: false, highContrast: true),
    .init(name: "pinkDarkHighContrast", scheme: .pinkDarkHighContrast, theme: .pink, dark: true, highContrast: true),
]
let usedSurfaces: [MDColorRole] = [.surface, .surfaceContainerLow, .surfaceContainer, .surfaceContainerHighest]
let textOnSurfacePairs: [(MDColorRole, MDColorRole)] =
    [MDColorRole.onSurface, .onSurfaceVariant, .primary, .error].flatMap { t in usedSurfaces.map { (t, $0) } }
    + [(.secondary, .surface), (.secondary, .surfaceContainer)]
let onColorPairs: [(MDColorRole, MDColorRole)] = [
    (.onPrimary, .primary), (.onPrimaryContainer, .primaryContainer), (.onSecondary, .secondary),
    (.onSecondaryContainer, .secondaryContainer), (.onTertiary, .tertiary), (.onTertiaryContainer, .tertiaryContainer),
    (.onError, .error), (.onErrorContainer, .errorContainer), (.inverseOnSurface, .inverseSurface),
    (.onSurfaceVariant, .surfaceVariant),
]

/// Faixa de tom que a biblioteca de cor evita para cor de fundo (`DynamicColor.swift`, "awkward zone").
let avoidedToneBand: Range<Double> = 50..<60

/// Claridade L* (0 a 100) e matiz em graus no CIELAB, branco D65. O "tom" do espaço de cor HCT
/// do Material é o L* do CIELAB.
func cielab(_ hex: UInt32) -> (lightness: Double, hue: Double) {
    func linear(_ shift: UInt32) -> Double {
        let channel = Double((hex >> shift) & 0xFF) / 255
        return channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }
    func f(_ t: Double) -> Double { t > 216.0 / 24389 ? cbrt(t) : (24389.0 / 27 * t + 16) / 116 }
    let r = linear(16), g = linear(8), b = linear(0)
    let x = (0.41233895 * r + 0.35762064 * g + 0.18051042 * b) / 0.95047
    let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
    let z = (0.01932141 * r + 0.11916382 * g + 0.95034478 * b) / 1.08883
    let hue = atan2(200 * (f(y) - f(z)), 500 * (f(x) - f(y))) * 180 / .pi
    return (116 * f(y) - 16, hue < 0 ? hue + 360 : hue)
}

/// Distância angular entre dois matizes, de 0 a 180 graus.
func hueDistance(_ a: Double, _ b: Double) -> Double {
    let d = abs(a - b).truncatingRemainder(dividingBy: 360)
    return min(d, 360 - d)
}

@Suite struct ColorSchemeGeneratedTests {
    @Test func eightSchemesAreDistinct() { #expect(Set(allSchemeCases.map(\.scheme)).count == 8) }

    @Test(arguments: allSchemeCases) func resolvePicksMatchingScheme(c: SchemeCase) {
        #expect(MDColorScheme.resolve(theme: c.theme, dark: c.dark, highContrast: c.highContrast) == c.scheme)
    }
    @Test(arguments: allSchemeCases) func scrimAndShadowAreBlack(c: SchemeCase) {
        #expect(c.scheme.scrim == 0x000000 && c.scheme.shadow == 0x000000)
    }
    /// Na variante fidelity, o contêiner primário do contraste padrão tem o matiz da semente e o tom
    /// (L*) dela, salvo quando esse tom cai entre 50 e 59: a biblioteca evita essa faixa em cor de
    /// fundo e leva o tom a 49 no claro e a 60 no escuro.
    @Test(arguments: allSchemeCases.filter { !$0.highContrast })
    func fidelityKeepsSeedFamilyInPrimaryContainer(c: SchemeCase) {
        let seed = cielab(c.theme.seed)
        let container = cielab(c.scheme.primaryContainer)
        let expectedTone = avoidedToneBand.contains(seed.lightness) ? (c.dark ? 60 : 49) : seed.lightness
        #expect(abs(container.lightness - expectedTone) < 0.5, "\(c.name): L* \(container.lightness), esperado \(expectedTone)")
        #expect(hueDistance(container.hue, seed.hue) < 2, "\(c.name): matiz \(container.hue), semente \(seed.hue)")
    }
    @Test func seedTonesExplainThePrimaryContainers() {
        #expect(!avoidedToneBand.contains(cielab(MDTheme.blue.seed).lightness))
        #expect(avoidedToneBand.contains(cielab(MDTheme.pink.seed).lightness))
        #expect(MDColorScheme.blueLight.primaryContainer == MDTheme.blue.seed)
        #expect(MDColorScheme.blueDark.primaryContainer == MDTheme.blue.seed)
    }
    @Test(arguments: allSchemeCases) func textOnSurfacesMeetsMinimum(c: SchemeCase) {
        let minimum = c.highContrast ? MDContrast.textMinimumHighContrast : MDContrast.textMinimum
        for (text, surface) in textOnSurfacePairs {
            let r = MDContrast.ratio(c.scheme[text], c.scheme[surface])
            #expect(r >= minimum, "\(c.name): \(text) sobre \(surface) = \(r)")
        }
    }
    @Test(arguments: allSchemeCases) func onColorsOnTheirContainersMeetMinimum(c: SchemeCase) {
        let minimum = c.highContrast ? MDContrast.textMinimumHighContrast : MDContrast.textMinimum
        for (text, surface) in onColorPairs {
            let r = MDContrast.ratio(c.scheme[text], c.scheme[surface])
            #expect(r >= minimum, "\(c.name): \(text) sobre \(surface) = \(r)")
        }
    }
    @Test(arguments: allSchemeCases) func controlOutlineMeetsMinimum(c: SchemeCase) {
        for surface in usedSurfaces {
            let r = MDContrast.ratio(c.scheme.outline, c.scheme[surface])
            #expect(r >= MDContrast.controlOutlineMinimum, "\(c.name): outline sobre \(surface) = \(r)")
        }
    }
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd desing-system && swift test --filter ColorSchemeGeneratedTests`
Expected: FAIL, `type 'MDColorScheme' has no member 'blueLight'`.

- [ ] **Step 3: Baixar a biblioteca numa pasta descartável fora do repositório**

Variáveis de shell não sobrevivem entre chamadas: depois deste passo, comece cada chamada dos Steps 4 a 6 e 10 com `REPO="<caminho do worktree>"; GEN="<caminho anotado aqui>"`.

```bash
REPO="$(git rev-parse --show-toplevel)"
GEN="$(mktemp -d)"            # fora do repositório; anote o caminho
git init -q "$GEN/mcu"
git -C "$GEN/mcu" fetch -q --depth 1 https://github.com/material-foundation/material-color-utilities.git 0f07b68759989d4e065b806229daba6ad000695d
git -C "$GEN/mcu" checkout -q FETCH_HEAD
git -C "$GEN/mcu" rev-parse HEAD
```
Expected: `0f07b68759989d4e065b806229daba6ad000695d`.

- [ ] **Step 4: Auditar os fontes antes de compilar**

```bash
grep -rhoE '^[[:space:]]*import +[A-Za-z_]+' "$GEN/mcu/swift/Sources" | sed 's/^[[:space:]]*//' | sort -u
grep -rnwE 'Process|URLSession|FileManager|dlopen|NSTask|posix_spawn|popen' "$GEN/mcu/swift/Sources"; grep -rn 'system(' "$GEN/mcu/swift/Sources"; echo "fim"
```
Expected: a primeira linha imprime só `import Foundation`; a segunda imprime só `fim`. Qualquer outra saída: **pare**, não compile, e relate ao coordenador o que apareceu.

- [ ] **Step 5: Montar o gerador (só na pasta descartável)**

`$GEN/Package.swift` (tools 5.10 na linha 1, modo Swift 5; o `Package.swift` da biblioteca não é usado):

```swift
// swift-tools-version:5.10
import PackageDescription
let package = Package(
    name: "GerarCores",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "MaterialColorUtilities", path: "mcu/swift/Sources/MaterialColorUtilities"),
        .executableTarget(name: "GerarCores", dependencies: ["MaterialColorUtilities"], path: "Sources/GerarCores"),
    ],
    swiftLanguageVersions: [.v5]
)
```

`$GEN/Sources/GerarCores/main.swift` (formato de saída fixo; os nomes dos papéis são os da `DynamicScheme` e os da Task 2):

```swift
import Foundation
import MaterialColorUtilities

let commit = "0f07b68759989d4e065b806229daba6ad000695d"
let seeds: [(name: String, argb: Int)] = [("blue", 0xFF0D47A1), ("pink", 0xFFE91E63)]
let modes: [(suffix: String, isDark: Bool, contrast: Double)] = [
    ("Light", false, 0.0), ("Dark", true, 0.0), ("LightHighContrast", false, 1.0), ("DarkHighContrast", true, 1.0),
]
let roles: [(String, KeyPath<DynamicScheme, Int>)] = [
    ("primary", \.primary), ("onPrimary", \.onPrimary), ("primaryContainer", \.primaryContainer), ("onPrimaryContainer", \.onPrimaryContainer),
    ("secondary", \.secondary), ("onSecondary", \.onSecondary), ("secondaryContainer", \.secondaryContainer), ("onSecondaryContainer", \.onSecondaryContainer),
    ("tertiary", \.tertiary), ("onTertiary", \.onTertiary), ("tertiaryContainer", \.tertiaryContainer), ("onTertiaryContainer", \.onTertiaryContainer),
    ("error", \.error), ("onError", \.onError), ("errorContainer", \.errorContainer), ("onErrorContainer", \.onErrorContainer),
    ("surface", \.surface), ("surfaceDim", \.surfaceDim), ("surfaceBright", \.surfaceBright),
    ("surfaceContainerLowest", \.surfaceContainerLowest), ("surfaceContainerLow", \.surfaceContainerLow),
    ("surfaceContainer", \.surfaceContainer), ("surfaceContainerHigh", \.surfaceContainerHigh),
    ("surfaceContainerHighest", \.surfaceContainerHighest), ("onSurface", \.onSurface), ("surfaceVariant", \.surfaceVariant),
    ("onSurfaceVariant", \.onSurfaceVariant), ("outline", \.outline), ("outlineVariant", \.outlineVariant),
    ("inverseSurface", \.inverseSurface), ("inverseOnSurface", \.inverseOnSurface), ("inversePrimary", \.inversePrimary),
    ("scrim", \.scrim), ("shadow", \.shadow),
]
func hex6(_ argb: Int) -> String { String(format: "0x%06X", argb & 0xFFFFFF) }

print("""
// MDColorScheme+Generated.swift - ARQUIVO GERADO. Não edite à mão; regenere (README, seção "Cores geradas").
// Origem: https://github.com/material-foundation/material-color-utilities (Apache-2.0), commit \(commit),
//   implementação swift/Sources/MaterialColorUtilities, compilada em modo Swift 5 numa pasta fora do repositório.
// Parâmetros: SchemeFidelity (variante fidelity), especificação de cor 2021 (a única da implementação Swift),
//   contrastLevel 0.0 (padrão) e 1.0 ("Aumentar contraste"), claro e escuro.
// Sementes: azul #0D47A1, rosa #E91E63.
// Comando: na pasta do gerador, swift run -c release GerarCores > <raiz do repositório>/desing-system/Sources/MaterialDesign/Color/MDColorScheme+Generated.swift

extension MDColorScheme {
""")
for seed in seeds {
    for mode in modes {
        let scheme: DynamicScheme = SchemeFidelity(sourceColorHct: Hct.fromInt(seed.argb), isDark: mode.isDark, contrastLevel: mode.contrast)
        print("    static let \(seed.name)\(mode.suffix) = MDColorScheme(")
        print(roles.map { "        \($0.0): \(hex6(scheme[keyPath: $0.1]))" }.joined(separator: ",\n"))
        print("    )")
    }
}
print("}")
```

- [ ] **Step 6: Gerar o arquivo de constantes**

Run: `cd "$GEN" && swift run -c release GerarCores > "$REPO/desing-system/Sources/MaterialDesign/Color/MDColorScheme+Generated.swift"`
Expected: compila e grava 8 blocos `static let … = MDColorScheme(` com 34 linhas `papel: 0xRRGGBB` cada. Se a biblioteca não compilar, **pare** e relate o erro; não altere os fontes dela.

- [ ] **Step 7: Implementar `MDColorScheme.resolve(theme:dark:highContrast:)`** em `MDColorScheme+Resolve.swift` (escolhe uma das 8 constantes).

- [ ] **Step 8: Rodar e ver passar**

Run: `cd desing-system && swift test --filter ColorSchemeGeneratedTests` → `passed`.
A fidelidade não exige o contêiner primário igual à semente: a biblioteca evita a faixa de tom 50 a 59 e leva o contêiner a 49 (claro) ou 60 (escuro). Por isso o azul `#0D47A1` (tom 32) sai exato e o rosa `#E91E63` (tom 50,9) sai deslocado, com o mesmo matiz (`fidelityKeepsSeedFamilyInPrimaryContainer`). Se o Joel quiser o rosa exato, o caminho é uma semente rosa com tom fora de 50 a 59, regenerada pelo orquestrador.
Se um par de contraste ou outra checagem de fidelidade falhar: **não** afrouxe a meta, não edite constante à mão, não troque variante nem semente. Use `superpowers:systematic-debugging` para achar a causa (parâmetro, papel, mapeamento de nomes) e relate ao coordenador os pares que falharam com as razões medidas.

- [ ] **Step 9: Acrescentar ao `README.md` a seção `## Cores geradas`**: o que é gerado (8 esquemas × 34 papéis), os parâmetros (variante fidelity, especificação 2021, contraste 0 e 1,0, sementes), os Steps 3 a 6 desta tarefa como procedimento de regeneração (com o `Package.swift` e o `main.swift` do gerador em blocos de código, para quem regenerar), a regra de que a pasta descartável é apagada e nenhuma linha da biblioteca entra no repositório, e que trocar de variante custa só regenerar.

- [ ] **Step 10: Apagar a pasta descartável e rodar a Verificação do pacote**

Run: `rm -rf "$GEN"` e os três comandos. Expected: como em Global Constraints.

- [ ] **Step 11: Commit**

```bash
git add desing-system/Sources/MaterialDesign/Color/MDColorScheme+Generated.swift desing-system/Sources/MaterialDesign/Color/MDColorScheme+Resolve.swift desing-system/Tests/MaterialDesignTests/ColorSchemeGeneratedTests.swift desing-system/README.md
git commit -F- <<'EOF'
feat(design-system): esquemas azul e rosa gerados pela biblioteca de cor do Google

Em linguagem simples: as cores azul-escuro e rosa do app foram calculadas com a ferramenta oficial do Google para o modo claro, o escuro e o de alto contraste, e um teste confere que todo texto fica legível sobre o fundo em que aparece.

material-color-utilities (Swift, commit 0f07b687, modo Swift 5) rodada fora do repositório
depois de auditar os imports; SchemeFidelity, especificação 2021, contraste 0 e 1.0, sementes
#0D47A1 e #E91E63. Matriz de contraste: 4,5:1 (7:1 no alto contraste) para texto e pares "on",
3:1 para contorno de controle.
EOF
```

---

### Task 4: Tipografia — escala do Material sobre a fonte do sistema

> **Nota do orquestrador (29/11/2026, depois da execução):** a revisão desta tarefa mostrou que a
> fórmula de entrelinha do plano (`lineHeight − size`) deixava o passo entre linhas de 3 a 7 pt acima
> do token do Material, porque a fonte do sistema já tem altura natural maior que o tamanho. O código
> entregue calcula `max(0, tamanho escalado × lineHeight ÷ size − altura natural da fonte)` por
> `metrics(scaledSize:naturalLineHeight:)` e não tem mais `MDTypeStyle.lineSpacing`. Onde as
> Interfaces e o Step 1 abaixo divergem disso, vale o código. Nenhuma outra tarefa consome o que mudou.


**Depende de:** Task 1. **Paralelo:** grupo `fundacao` (com Tasks 2 e 5).

**Files:**
- Create: `desing-system/Sources/MaterialDesign/Tokens/MDTypography.swift` (cabeçalho de origem: `tokens/versions/latest/sass/_md-sys-typescale.scss:20-451` e `_md-ref-typeface.scss:23-27`)
- Test: `desing-system/Tests/MaterialDesignTests/TypographyTests.swift`

**Interfaces:**
- Consumes: nada.
- Produces:
  - `public enum MDFontWeight: Int, CaseIterable, Sendable { case regular = 400, medium = 500, bold = 700; public var fontWeight: Font.Weight }`.
  - `public struct MDTypeMetrics: Equatable, Sendable { public let size: CGFloat; public let lineSpacing: CGFloat }`.
  - `public struct MDTypeStyle: Equatable, Sendable { public let size: CGFloat; public let lineHeight: CGFloat; public let weight: MDFontWeight; public let textStyle: Font.TextStyle; public var lineSpacing: CGFloat /* lineHeight - size */; public func metrics(scaledSize: CGFloat) -> MDTypeMetrics /* lineSpacing = scaledSize * lineHeight / size - scaledSize */ }`.
  - `public enum MDTypeRole: String, CaseIterable, Sendable` com os 15 casos da tabela, `public var style: MDTypeStyle`.
  - `extension View { public func mdTypography(_ role: MDTypeRole) -> some View }` — `ViewModifier` privado com `@ScaledMetric` iniciado no `init` (`ScaledMetric(wrappedValue: style.size, relativeTo: style.textStyle)`), aplica `.font(.system(size: scaled, weight: style.weight.fontWeight))` e `.lineSpacing(metrics.lineSpacing)`; sem `tracking`/`kerning`. No macOS o `@ScaledMetric` devolve o tamanho base, aceito pelo desenho.

Tabela (tamanho/altura de linha/peso dos tokens; o estilo de texto da Apple que rege a escala é decisão desta tarefa, aproximada por papel e tamanho, e vale exatamente como está na tabela, que o teste fixa):

| Papel | size | lineHeight | weight | textStyle |
|---|---|---|---|---|
| displayLarge | 57 | 64 | regular | .largeTitle |
| displayMedium | 45 | 52 | regular | .largeTitle |
| displaySmall | 36 | 44 | regular | .largeTitle |
| headlineLarge | 32 | 40 | regular | .largeTitle |
| headlineMedium | 28 | 36 | regular | .title |
| headlineSmall | 24 | 32 | regular | .title2 |
| titleLarge | 22 | 28 | regular | .title2 |
| titleMedium | 16 | 24 | medium | .headline |
| titleSmall | 14 | 20 | medium | .subheadline |
| bodyLarge | 16 | 24 | regular | .body |
| bodyMedium | 14 | 20 | regular | .subheadline |
| bodySmall | 12 | 16 | regular | .footnote |
| labelLarge | 14 | 20 | medium | .subheadline |
| labelMedium | 12 | 16 | medium | .footnote |
| labelSmall | 11 | 16 | medium | .caption |

- [ ] **Step 1: Escrever o teste que falha**

```swift
import Testing
import SwiftUI
@testable import MaterialDesign

@Suite struct TypographyTests {
    static let rows: [(role: MDTypeRole, size: CGFloat, lineHeight: CGFloat, weight: MDFontWeight, textStyle: Font.TextStyle)] = [
        (.displayLarge, 57, 64, .regular, .largeTitle), (.displayMedium, 45, 52, .regular, .largeTitle),
        (.displaySmall, 36, 44, .regular, .largeTitle), (.headlineLarge, 32, 40, .regular, .largeTitle),
        (.headlineMedium, 28, 36, .regular, .title), (.headlineSmall, 24, 32, .regular, .title2),
        (.titleLarge, 22, 28, .regular, .title2), (.titleMedium, 16, 24, .medium, .headline),
        (.titleSmall, 14, 20, .medium, .subheadline), (.bodyLarge, 16, 24, .regular, .body),
        (.bodyMedium, 14, 20, .regular, .subheadline), (.bodySmall, 12, 16, .regular, .footnote),
        (.labelLarge, 14, 20, .medium, .subheadline), (.labelMedium, 12, 16, .medium, .footnote),
        (.labelSmall, 11, 16, .medium, .caption),
    ]
    @Test func fifteenRoles() { #expect(MDTypeRole.allCases.count == 15) }
    @Test(arguments: rows) func typeScaleMatchesMaterial(row: (role: MDTypeRole, size: CGFloat, lineHeight: CGFloat, weight: MDFontWeight, textStyle: Font.TextStyle)) {
        let s = row.role.style
        #expect(s.size == row.size && s.lineHeight == row.lineHeight && s.weight == row.weight && s.textStyle == row.textStyle)
    }
    @Test func weightsAreMaterialNumbers() {
        #expect(MDFontWeight.regular.rawValue == 400 && MDFontWeight.medium.rawValue == 500 && MDFontWeight.bold.rawValue == 700)
        #expect(MDFontWeight.medium.fontWeight == .medium)
    }
    @Test func lineSpacingIsLineHeightMinusSize() {
        #expect(MDTypeRole.bodyLarge.style.lineSpacing == 8)
        #expect(MDTypeRole.labelSmall.style.lineSpacing == 5)
    }
    @Test func scaledMetricsKeepProportion() {   // Review Focus 2
        #expect(MDTypeRole.bodyLarge.style.metrics(scaledSize: 16) == MDTypeMetrics(size: 16, lineSpacing: 8))
        #expect(MDTypeRole.bodyLarge.style.metrics(scaledSize: 32) == MDTypeMetrics(size: 32, lineSpacing: 16))
        #expect(MDTypeRole.labelSmall.style.metrics(scaledSize: 22) == MDTypeMetrics(size: 22, lineSpacing: 10))
    }
    @MainActor @Test func modifierAppliesToAnyView() { _ = Text(verbatim: "x").mdTypography(.labelLarge) }
}
```

- [ ] **Step 2: Rodar e ver falhar** — `cd desing-system && swift test --filter TypographyTests` → FAIL, `cannot find type 'MDTypeRole'`.
- [ ] **Step 3: Implementar** `MDTypography.swift` com as assinaturas e a tabela.
- [ ] **Step 4: Rodar e ver passar** — mesmo comando → `passed`.
- [ ] **Step 5: Verificação do pacote.**
- [ ] **Step 6: Commit**

```bash
git add desing-system/Sources/MaterialDesign/Tokens/MDTypography.swift desing-system/Tests/MaterialDesignTests/TypographyTests.swift
git commit -F- <<'EOF'
feat(design-system): escala tipográfica do Material sobre a fonte do sistema

Em linguagem simples: os quinze tamanhos de letra do Material entram no novo visual e crescem junto com o tamanho de letra que cada pessoa escolhe no aparelho.

MDTypeRole com tamanho, altura de linha e peso dos tokens 34.0.21; modificador mdTypography com
@ScaledMetric relativo a um estilo de texto da Apple, entrelinha proporcional e tracking 0.
EOF
```

---

### Task 5: Forma, espaço, elevação, movimento e alvo de toque

**Depende de:** Task 1. **Paralelo:** grupo `fundacao` (com Tasks 2 e 4).

**Files:**
- Create: `desing-system/Sources/MaterialDesign/Tokens/MDShape.swift` (origem `_md-sys-shape.scss:18-67`)
- Create: `desing-system/Sources/MaterialDesign/Tokens/MDSpacing.swift` (origem: grade de 4 do desenho)
- Create: `desing-system/Sources/MaterialDesign/Tokens/MDElevation.swift` (origem `_md-sys-elevation.scss:20-31` e `elevation/internal/_elevation.scss:110-115,174`)
- Create: `desing-system/Sources/MaterialDesign/Tokens/MDMotion.swift` (origem `_md-sys-motion.scss:19-67,107`)
- Create: `desing-system/Sources/MaterialDesign/Tokens/MDTouchTarget.swift`
- Test: `desing-system/Tests/MaterialDesignTests/TokenTests.swift`

**Interfaces:**
- Consumes: `MDPlatform` (Task 1).
- Produces:
  - `public enum MDCorner: String, CaseIterable, Sendable { case none, extraSmall, small, medium, large, largeIncreased, extraLarge, extraLargeIncreased, extraExtraLarge, full; public var radius: CGFloat? /* full → nil */; public func resolvedRadius(in size: CGSize) -> CGFloat /* full → min(w,h)/2; demais → min(radius, min(w,h)/2) */ }`.
  - `public enum MDCornerEdges: Sendable { case all, top }`; `public struct MDRoundedShape: InsettableShape { public init(_ corner: MDCorner, edges: MDCornerEdges = .all) }` (`.top` arredonda só os cantos de cima; estilo `.continuous`; `InsettableShape` porque a Task 7 usa `strokeBorder`).
  - `public enum MDSpacing { public static let s4: CGFloat = 4, s8 = 8, s12 = 12, s16 = 16, s24 = 24, s32 = 32, s48 = 48, s64 = 64; public static let scale: [CGFloat] }`.
  - `public struct MDShadow: Equatable, Sendable { public let y: CGFloat; public let radius: CGFloat; public let opacity: Double }`; `public enum MDElevation: Int, CaseIterable, Sendable { case level0, level1, level2, level3, level4, level5; public var dp: CGFloat; public var shadow: MDShadow? }`; `extension View { public func mdShadow(_ elevation: MDElevation) -> some View }` (`.shadow(color: Color(.sRGB, red: 0, green: 0, blue: 0, opacity: shadow.opacity), radius:, x: 0, y:)`: o papel `shadow` é preto em todos os esquemas, o que a Task 3 testa; `Color(mdHex:)` é da Task 2, que corre em paralelo); nível 0 não aplica sombra.
  - `public enum MDDuration: String, CaseIterable, Sendable { case short1, short2, short3, short4, medium1, medium2, medium3, medium4, long1, long2, long3, long4, extraLong1, extraLong2, extraLong3, extraLong4; public var seconds: Double }`.
  - `public struct MDEasing: Equatable, Sendable { public let x1, y1, x2, y2: Double; public init(x1: Double, y1: Double, x2: Double, y2: Double); public static let standard, standardAccelerate, standardDecelerate, emphasized, emphasizedAccelerate, emphasizedDecelerate, legacy, legacyAccelerate, legacyDecelerate, linear: MDEasing }`.
  - `public struct MDMotionSpec: Equatable, Sendable { public let duration: MDDuration; public let easing: MDEasing; public init(duration:easing:); public var animation: Animation /* .timingCurve(x1,y1,x2,y2, duration:) */; public static let stateLayer: MDMotionSpec /* short2 + standard */; public static let indicator: MDMotionSpec /* medium2 + emphasizedDecelerate */; public static func resolved(_ spec: MDMotionSpec, reduceMotion: Bool) -> MDMotionSpec? /* reduce → nil */ }`; `extension View { public func mdAnimation<V: Equatable>(_ spec: MDMotionSpec, value: V) -> some View }` (lê `accessibilityReduceMotion`; com ele ligado usa `.animation(nil, value:)`).
  - `public enum MDTouchTarget { public static func minimum(for platform: MDPlatform) -> CGFloat /* iOS 48, macOS 36 */; public static var minimum: CGFloat }`; `extension View { public func mdTouchTarget() -> some View }` (`frame(minWidth: m, minHeight: m)` + `contentShape(Rectangle())`, aplicado por fora do desenho).

Valores (todos dos arquivos citados):

- Cantos: none 0, extraSmall 4, small 8, medium 12, large 16, largeIncreased 20, extraLarge 28, extraLargeIncreased 32, extraExtraLarge 48, full = cápsula.
- Elevação dp: 0, 1, 3, 6, 8, 12. Sombra: **a ambiente** do par do material-web (opacidade 0,15; o espalhamento é descartado porque o SwiftUI não o tem; raio SwiftUI = desfoque CSS ÷ 2). Escolhida porque cresce a cada nível; a principal repete `0 1 2 0` nos níveis 1 e 2. level1 (y 1, raio 1,5), level2 (2, 3), level3 (4, 4), level4 (6, 5), level5 (8, 6).
- Durações (s): short 0,05/0,10/0,15/0,20; medium 0,25/0,30/0,35/0,40; long 0,45/0,50/0,55/0,60; extraLong 0,70/0,80/0,90/1,00.
- Curvas: standard (0,2, 0, 0, 1); standardAccelerate (0,3, 0, 1, 1); standardDecelerate (0, 0, 0, 1); emphasized = standard (aproximação da web, linha 107); emphasizedAccelerate (0,3, 0, 0,8, 0,15); emphasizedDecelerate (0,05, 0,7, 0,1, 1); legacy (0,4, 0, 0,2, 1); legacyAccelerate (0,4, 0, 1, 1); legacyDecelerate (0, 0, 0,2, 1); linear (0, 0, 1, 1).

- [ ] **Step 1: Escrever o teste que falha**

```swift
import Testing
import SwiftUI
@testable import MaterialDesign

@Suite struct TokenTests {
    @Test func cornerScale() {
        let expected: [MDCorner: CGFloat] = [.none: 0, .extraSmall: 4, .small: 8, .medium: 12, .large: 16,
            .largeIncreased: 20, .extraLarge: 28, .extraLargeIncreased: 32, .extraExtraLarge: 48]
        #expect(MDCorner.allCases.count == 10)
        for (corner, r) in expected { #expect(corner.radius == r, "\(corner)") }
        #expect(MDCorner.full.radius == nil)
    }
    @Test func resolvedRadiusClampsToHalfTheShortSide() {
        #expect(MDCorner.full.resolvedRadius(in: CGSize(width: 100, height: 40)) == 20)
        #expect(MDCorner.medium.resolvedRadius(in: CGSize(width: 10, height: 10)) == 5)
        #expect(MDCorner.large.resolvedRadius(in: CGSize(width: 100, height: 100)) == 16)
    }
    @Test func topEdgesLeaveBottomCornersSquare() {
        let path = MDRoundedShape(.extraSmall, edges: .top).path(in: CGRect(x: 0, y: 0, width: 100, height: 56))
        #expect(path.contains(CGPoint(x: 0.5, y: 55.5)))
        #expect(!path.contains(CGPoint(x: 0.5, y: 0.5)))
    }
    @Test func spacingGrid() { #expect(MDSpacing.scale == [4, 8, 12, 16, 24, 32, 48, 64]) }
    @Test func elevationLevels() {
        #expect(MDElevation.allCases.map(\.dp) == [0, 1, 3, 6, 8, 12])
        #expect(MDElevation.level0.shadow == nil)
        #expect(MDElevation.level1.shadow == MDShadow(y: 1, radius: 1.5, opacity: 0.15))
        #expect(MDElevation.level3.shadow == MDShadow(y: 4, radius: 4, opacity: 0.15))
        #expect(MDElevation.level5.shadow == MDShadow(y: 8, radius: 6, opacity: 0.15))
        let shadows = MDElevation.allCases.compactMap(\.shadow)
        #expect(zip(shadows, shadows.dropFirst()).allSatisfy { $0.y < $1.y && $0.radius < $1.radius })
    }
    @Test func durations() {
        #expect(MDDuration.allCases.map(\.seconds) == [0.05, 0.1, 0.15, 0.2, 0.25, 0.3, 0.35, 0.4, 0.45, 0.5, 0.55, 0.6, 0.7, 0.8, 0.9, 1.0])
    }
    @Test func easingCurves() {
        #expect(MDEasing.standard == MDEasing(x1: 0.2, y1: 0, x2: 0, y2: 1))
        #expect(MDEasing.emphasized == MDEasing.standard)
        #expect(MDEasing.emphasizedAccelerate == MDEasing(x1: 0.3, y1: 0, x2: 0.8, y2: 0.15))
        #expect(MDEasing.emphasizedDecelerate == MDEasing(x1: 0.05, y1: 0.7, x2: 0.1, y2: 1))
        #expect(MDEasing.legacy == MDEasing(x1: 0.4, y1: 0, x2: 0.2, y2: 1))
        #expect(MDEasing.linear == MDEasing(x1: 0, y1: 0, x2: 1, y2: 1))
    }
    @Test func reduceMotionTurnsAnimationOff() {
        #expect(MDMotionSpec.stateLayer == MDMotionSpec(duration: .short2, easing: .standard))
        #expect(MDMotionSpec.indicator == MDMotionSpec(duration: .medium2, easing: .emphasizedDecelerate))
        #expect(MDMotionSpec.resolved(.indicator, reduceMotion: true) == nil)
        #expect(MDMotionSpec.resolved(.indicator, reduceMotion: false) == .indicator)
    }
    @Test func touchTargetPerPlatform() {
        #expect(MDTouchTarget.minimum(for: .iOS) == 48)
        #expect(MDTouchTarget.minimum(for: .macOS) == 36)
        #expect(MDTouchTarget.minimum == 36)
    }
    @MainActor @Test func modifiersCompose() {
        _ = Text(verbatim: "x").mdShadow(.level3).mdTouchTarget().mdAnimation(.stateLayer, value: 1)
    }
}
```

- [ ] **Step 2: Rodar e ver falhar** — `cd desing-system && swift test --filter TokenTests` → FAIL, `cannot find 'MDCorner'`.
- [ ] **Step 3: Implementar** os cinco arquivos.
- [ ] **Step 4: Rodar e ver passar** — mesmo comando → `passed`.
- [ ] **Step 5: Verificação do pacote.**
- [ ] **Step 6: Commit**

```bash
git add desing-system/Sources/MaterialDesign/Tokens/MDShape.swift desing-system/Sources/MaterialDesign/Tokens/MDSpacing.swift desing-system/Sources/MaterialDesign/Tokens/MDElevation.swift desing-system/Sources/MaterialDesign/Tokens/MDMotion.swift desing-system/Sources/MaterialDesign/Tokens/MDTouchTarget.swift desing-system/Tests/MaterialDesignTests/TokenTests.swift
git commit -F- <<'EOF'
feat(design-system): tokens de forma, espaço, elevação, movimento e toque

Em linguagem simples: ficam definidos os cantos arredondados, os espaçamentos, as sombras, as animações e o tamanho mínimo de toque do novo visual, com as animações desligadas para quem pede menos movimento no aparelho.

Escala de cantos 34.0.21 (10 degraus), grade de 4, níveis de elevação com a sombra ambiente
(uma por nível), durações e curvas do Material, MDMotionSpec com resolved(reduceMotion:) e alvo
de toque de 48 (iOS) e 36 (macOS).
EOF
```

---

### Task 6: Tema no ambiente e papéis de cor como ShapeStyle

**Depende de:** Task 3. **Paralelo:** não.

**Files:**
- Create: `desing-system/Sources/MaterialDesign/Theme/MDEnvironment.swift`
- Create: `desing-system/Sources/MaterialDesign/Theme/MDRoleStyle.swift`
- Create: `desing-system/Sources/MaterialDesign/Theme/MDThemeModifiers.swift`
- Test: `desing-system/Tests/MaterialDesignTests/ThemeEnvironmentTests.swift`

**Interfaces:**
- Consumes: `MDColorScheme.resolve(theme:dark:highContrast:)`, `MDColorScheme[role:]`, `MDTheme`, `MDColorRole`, `Color(mdHex:opacity:)`.
- Produces:
  - `extension EnvironmentValues { @Entry public var mdTheme: MDTheme = .defaultTheme; @Entry public var mdHighContrastOverride: Bool? = nil }` (`colorSchemeContrast` é só leitura; o catálogo e os testes forçam o contraste por aqui).
  - `extension MDColorScheme { public static func resolve(in environment: EnvironmentValues) -> MDColorScheme }` — tema = `mdTheme`; escuro = `colorScheme == .dark`; alto contraste = `mdHighContrastOverride ?? (colorSchemeContrast == .increased)`.
  - `public struct MDRoleStyle: ShapeStyle, Equatable, Sendable { public let role: MDColorRole; public let opacity: Double; public init(_ role: MDColorRole, opacity: Double = 1); public func resolve(in environment: EnvironmentValues) -> Color }`.
  - `extension ShapeStyle where Self == MDRoleStyle { public static func md(_ role: MDColorRole, opacity: Double = 1) -> MDRoleStyle }` → telas escrevem `.foregroundStyle(.md(.onSurfaceVariant))`. Atenção: `.tint(.md(...))` não compila (parâmetro opcional); use `.tint(MDRoleStyle(.primary))`.
  - `extension View { public func mdTheme(_ theme: MDTheme) -> some View /* .tint(MDRoleStyle(.primary)) por dentro, .environment(\.mdTheme, theme) por fora */; public func mdBackground(_ role: MDColorRole = .surface) -> some View /* .background(MDRoleStyle(role), ignoresSafeAreaEdges: .all) */ }`.

- [ ] **Step 1: Escrever o teste que falha**

```swift
import Testing
import SwiftUI
@testable import MaterialDesign

func hex(_ style: MDRoleStyle, in env: EnvironmentValues) -> UInt32 {
    let c = style.resolve(in: env).resolve(in: env).cgColor.components!
    return (UInt32((c[0] * 255).rounded()) << 16) | (UInt32((c[1] * 255).rounded()) << 8) | UInt32((c[2] * 255).rounded())
}

@Suite struct ThemeEnvironmentTests {
    @Test func defaultEnvironmentIsBlueLightStandard() {
        #expect(MDColorScheme.resolve(in: EnvironmentValues()) == .blueLight)
        #expect(hex(MDRoleStyle(.primary), in: EnvironmentValues()) == MDColorScheme.blueLight.primary)
    }
    @Test(arguments: allSchemeCases) func environmentPicksSchemeForEveryRole(c: SchemeCase) {
        var env = EnvironmentValues()
        env.mdTheme = c.theme
        env.colorScheme = c.dark ? .dark : .light
        env.mdHighContrastOverride = c.highContrast
        for role in MDColorRole.allCases { #expect(hex(MDRoleStyle(role), in: env) == c.scheme[role], "\(c.name) \(role)") }
    }
    @Test func nilOverrideFallsBackToSystemContrast() {
        var env = EnvironmentValues(); env.mdTheme = .pink; env.mdHighContrastOverride = nil
        #expect(MDColorScheme.resolve(in: env) == .pinkLight)
    }
    @Test func opacityTravelsToResolvedColor() {
        let alpha = MDRoleStyle(.onSurface, opacity: 0.38).resolve(in: EnvironmentValues()).resolve(in: EnvironmentValues()).opacity
        #expect(abs(Double(alpha) - 0.38) < 0.002)
    }
    @Test func shorthandBuildsRoleStyle() {
        let s: MDRoleStyle = .md(.error, opacity: 0.5)
        #expect(s == MDRoleStyle(.error, opacity: 0.5))
    }
    @MainActor @Test func themeModifiersCompose() { _ = Text(verbatim: "x").foregroundStyle(.md(.onSurface)).mdTheme(.pink).mdBackground() }
}
```
(`allSchemeCases`/`SchemeCase` vêm de `ColorSchemeGeneratedTests.swift`, Task 3, no mesmo alvo de teste.)

- [ ] **Step 2: Rodar e ver falhar** — `cd desing-system && swift test --filter ThemeEnvironmentTests` → FAIL, `value of type 'EnvironmentValues' has no member 'mdTheme'`.
- [ ] **Step 3: Implementar** os três arquivos.
- [ ] **Step 4: Rodar e ver passar** — mesmo comando → `passed`.
- [ ] **Step 5: Verificação do pacote.**
- [ ] **Step 6: Commit**

```bash
git add desing-system/Sources/MaterialDesign/Theme desing-system/Tests/MaterialDesignTests/ThemeEnvironmentTests.swift
git commit -F- <<'EOF'
feat(design-system): tema no ambiente e cores que se resolvem sozinhas

Em linguagem simples: cada tela pode pedir uma cor pelo nome da função, e o app entrega o tom certo do tema escolhido, do modo claro ou escuro e do ajuste de contraste do aparelho, sem cada tela precisar saber qual tema está valendo.

EnvironmentValues.mdTheme e mdHighContrastOverride; MDRoleStyle (ShapeStyle) com .md(_:opacity:);
modificadores mdTheme(_:) e mdBackground(_:).
EOF
```

---

### Task 7: Camada de estado e superfície interativa comum

**Depende de:** Tasks 5 e 6. **Paralelo:** não.

**Files:**
- Create: `desing-system/Sources/MaterialDesign/State/MDStateLayer.swift` (origem `_md-sys-state.scss:19-27`; desabilitado `_md-comp-button.scss:29-33`, `_md-comp-elevated-card.scss:25`, `_md-comp-filled-text-field.scss:35`, `_md-comp-outlined-text-field.scss:34`, e 0,12 dos chips em `_md-comp-{assist,filter,input,suggestion}-chip.scss`, conferido na varredura dos 177 arquivos de componente registrada em `recon.json`)
- Create: `desing-system/Sources/MaterialDesign/State/MDComponentColors.swift`
- Create: `desing-system/Sources/MaterialDesign/State/MDInteractiveSurface.swift`
- Test: `desing-system/Tests/MaterialDesignTests/StateLayerTests.swift`

**Interfaces:**
- Consumes: `MDRoleStyle`, `MDColorRole`, `MDElevation`, `mdShadow`, `MDRoundedShape`, `mdTouchTarget`, `MDMotionSpec.stateLayer`, `mdAnimation`.
- Produces:
  - `public struct MDInteractionState: Equatable, Sendable { public var isEnabled, isHovered, isFocused, isPressed, isDragged: Bool; public init(isEnabled: Bool = true, isHovered: Bool = false, isFocused: Bool = false, isPressed: Bool = false, isDragged: Bool = false) }`.
  - `public enum MDStateLayer { public static let hoverOpacity = 0.08, focusOpacity = 0.10, pressedOpacity = 0.10, draggedOpacity = 0.16; public static func opacity(for state: MDInteractionState) -> Double }` — precedência: desabilitado → 0; arrastando 0,16; pressionado 0,10; foco 0,10; hover 0,08; repouso 0.
  - `public enum MDDisabledOpacity { public static let content = 0.38, buttonContainer = 0.10, chipContainer = 0.12, outline = 0.12, filledFieldContainer = 0.04, cardContainer = 0.38 }` (`buttonContainer` vale para botões e botões de ícone; `chipContainer` para os quatro chips).
  - `public struct MDComponentColors: Equatable, Sendable { public var container: MDRoleStyle?; public var content: MDRoleStyle; public var outline: MDRoleStyle?; public var stateLayer: MDColorRole; public var elevation: MDElevation; public var hoveredElevation: MDElevation?; public init(container: MDRoleStyle?, content: MDRoleStyle, outline: MDRoleStyle?, stateLayer: MDColorRole, elevation: MDElevation, hoveredElevation: MDElevation? = nil); public func disabled(containerOpacity: Double = MDDisabledOpacity.buttonContainer, containerRole: MDColorRole = .onSurface, elevation: MDElevation = .level0) -> MDComponentColors; public func elevation(isHovered: Bool) -> MDElevation }` — `disabled`: contêiner presente vira `containerRole` (padrão `onSurface`) a `containerOpacity`; conteúdo `onSurface` a 0,38; contorno presente vira `onSurface` a 0,12; nível `elevation` (padrão 0); `hoveredElevation` nil. Cartão desabilitado foge do padrão: elevated usa `containerRole: .surface, elevation: .level1`; filled usa `.surfaceVariant` e nível 0 (`_md-comp-{elevated,filled}-card.scss` L25, L41, L43).
  - `public struct MDInteractiveSurface<Label: View>: View { public init(colors: MDComponentColors, shape: MDRoundedShape, outlineWidth: CGFloat = 1, disabledContainerOpacity: Double = MDDisabledOpacity.buttonContainer, disabledContainerRole: MDColorRole = .onSurface, disabledElevation: MDElevation = .level0, isPressed: Bool, @ViewBuilder label: () -> Label) }` — lê `\.isEnabled` e `\.isFocused`, hover por `.onHover`; aplica `colors.disabled(containerOpacity: disabledContainerOpacity, containerRole: disabledContainerRole, elevation: disabledElevation)` quando desabilitado; ordem: rótulo (já com espaço interno e altura mínima, dado pelo chamador) → `foregroundStyle(content)` → fundo `shape.fill(container)` com `mdShadow(elevation(isHovered:))` só na forma de fundo → camada `shape.fill(MDRoleStyle(stateLayer, opacity: MDStateLayer.opacity(for:)))` → `shape.strokeBorder(outline, lineWidth:)` → `mdAnimation(.stateLayer, value: state)` → `mdTouchTarget()` por fora. Mantém o anel de foco do sistema (não chama `focusEffectDisabled`), sem ripple.

- [ ] **Step 1: Escrever o teste que falha**

```swift
import Testing
import SwiftUI
@testable import MaterialDesign

@Suite struct StateLayerTests {
    @Test func systemOpacitiesMatch34021() {
        #expect(MDStateLayer.hoverOpacity == 0.08 && MDStateLayer.focusOpacity == 0.10)
        #expect(MDStateLayer.pressedOpacity == 0.10 && MDStateLayer.draggedOpacity == 0.16)
    }
    static let precedence: [(state: MDInteractionState, opacity: Double)] = [
        (MDInteractionState(), 0), (MDInteractionState(isHovered: true), 0.08),
        (MDInteractionState(isFocused: true), 0.10), (MDInteractionState(isPressed: true), 0.10),
        (MDInteractionState(isHovered: true, isPressed: true), 0.10), (MDInteractionState(isHovered: true, isFocused: true), 0.10),
        (MDInteractionState(isPressed: true, isDragged: true), 0.16),
        (MDInteractionState(isEnabled: false, isPressed: true), 0), (MDInteractionState(isEnabled: false, isHovered: true), 0),
    ]
    @Test(arguments: precedence) func opacityFollowsPrecedence(row: (state: MDInteractionState, opacity: Double)) {
        #expect(MDStateLayer.opacity(for: row.state) == row.opacity)
    }
    @Test func disabledOpacitiesPerComponent() {
        #expect(MDDisabledOpacity.content == 0.38 && MDDisabledOpacity.buttonContainer == 0.10 && MDDisabledOpacity.outline == 0.12)
        #expect(MDDisabledOpacity.filledFieldContainer == 0.04 && MDDisabledOpacity.cardContainer == 0.38)
        #expect(MDDisabledOpacity.chipContainer == 0.12)
    }
    @Test func disabledColorsUseOnSurface() {   // Review Focus 5
        let d = MDComponentColors(container: .md(.primary), content: .md(.onPrimary), outline: .md(.outline),
                                  stateLayer: .onPrimary, elevation: .level1, hoveredElevation: .level2).disabled()
        #expect(d.container == MDRoleStyle(.onSurface, opacity: 0.10))
        #expect(d.content == MDRoleStyle(.onSurface, opacity: 0.38))
        #expect(d.outline == MDRoleStyle(.onSurface, opacity: 0.12))
        #expect(d.elevation == .level0 && d.hoveredElevation == nil)
    }
    @Test func disabledKeepsAbsentPartsAbsent() {
        let d = MDComponentColors(container: nil, content: .md(.primary), outline: nil, stateLayer: .primary, elevation: .level0).disabled()
        #expect(d.container == nil && d.outline == nil)
    }
    @Test func disabledAcceptsComponentContainerOpacity() {   // chips: onSurface a 0,12
        let d = MDComponentColors(container: .md(.secondaryContainer), content: .md(.onSecondaryContainer), outline: nil, stateLayer: .onSecondaryContainer, elevation: .level0)
            .disabled(containerOpacity: MDDisabledOpacity.chipContainer)
        #expect(d.container == MDRoleStyle(.onSurface, opacity: 0.12))
    }
    @Test func disabledElevatedCardKeepsSurfaceAndLevel1() {   // _md-comp-elevated-card.scss L25, L41, L43
        let d = MDComponentColors(container: .md(.surfaceContainerLow), content: .md(.onSurface), outline: nil, stateLayer: .onSurface,
                                  elevation: .level1, hoveredElevation: .level2)
            .disabled(containerOpacity: MDDisabledOpacity.cardContainer, containerRole: .surface, elevation: .level1)
        #expect(d.container == MDRoleStyle(.surface, opacity: 0.38))
        #expect(d.elevation == .level1 && d.hoveredElevation == nil)
        #expect(d.content == MDRoleStyle(.onSurface, opacity: 0.38))
    }
    @Test func disabledFilledCardUsesSurfaceVariantAtLevel0() {   // _md-comp-filled-card.scss L25, L41, L43
        let d = MDComponentColors(container: .md(.surfaceContainerHighest), content: .md(.onSurface), outline: nil, stateLayer: .onSurface,
                                  elevation: .level0, hoveredElevation: .level1)
            .disabled(containerOpacity: MDDisabledOpacity.cardContainer, containerRole: .surfaceVariant)
        #expect(d.container == MDRoleStyle(.surfaceVariant, opacity: 0.38))
        #expect(d.elevation == .level0)
    }
    @Test func disabledDefaultsStayOnSurfaceAtLevel0() {
        let d = MDComponentColors(container: .md(.primary), content: .md(.onPrimary), outline: nil, stateLayer: .onPrimary, elevation: .level3).disabled()
        #expect(d.container?.role == .onSurface && d.elevation == .level0)
    }
    @Test func hoverRaisesElevationOnlyWhenDefined() {
        let fab = MDComponentColors(container: .md(.primaryContainer), content: .md(.onPrimaryContainer), outline: nil, stateLayer: .onPrimaryContainer, elevation: .level3, hoveredElevation: .level4)
        #expect(fab.elevation(isHovered: true) == .level4 && fab.elevation(isHovered: false) == .level3)
        let flat = MDComponentColors(container: nil, content: .md(.primary), outline: nil, stateLayer: .primary, elevation: .level0)
        #expect(flat.elevation(isHovered: true) == .level0)
    }
    @MainActor @Test func surfaceBuilds() {
        _ = MDInteractiveSurface(colors: .init(container: .md(.primary), content: .md(.onPrimary), outline: nil, stateLayer: .onPrimary, elevation: .level0),
                                 shape: MDRoundedShape(.full), isPressed: false) { Text(verbatim: "x") }
    }
}
```

- [ ] **Step 2: Rodar e ver falhar** — `cd desing-system && swift test --filter StateLayerTests` → FAIL, `cannot find 'MDStateLayer'`.
- [ ] **Step 3: Implementar** os três arquivos.
- [ ] **Step 4: Rodar e ver passar** — mesmo comando → `passed`.
- [ ] **Step 5: Verificação do pacote.**
- [ ] **Step 6: Commit**

```bash
git add desing-system/Sources/MaterialDesign/State desing-system/Tests/MaterialDesignTests/StateLayerTests.swift
git commit -F- <<'EOF'
feat(design-system): camada de estado comum dos controles

Em linguagem simples: botões e controles passam a reagir do mesmo jeito ao toque, ao ponteiro e ao teclado, e um controle desativado passa a parecer desativado.

MDStateLayer (hover 0,08, foco 0,10, pressionado 0,10, arrastando 0,16, sem ripple),
MDDisabledOpacity por componente, MDComponentColors com disabled(), e MDInteractiveSurface, que
desenha contêiner, sombra na forma de fundo, camada de estado e contorno, com área de toque mínima.
EOF
```

---

### Task 8: Ações — botões, botões de ícone, FAB e FAB estendido

**Depende de:** Tasks 4 e 7. **Paralelo:** grupo `componentes` (com Tasks 9 a 12).

**Files:**
- Create: `desing-system/Sources/MaterialDesign/Components/Actions/MDButton.swift` (origem `_md-comp-button-small.scss:23-35,49`, `_md-comp-button-{filled,tonal,outlined,text,elevated}.scss`)
- Create: `desing-system/Sources/MaterialDesign/Components/Actions/MDIconButton.swift` (origem `_md-comp-icon-button-small.scss:22,24,28,40`, `_md-comp-icon-button-{standard,filled,tonal,outlined}.scss`)
- Create: `desing-system/Sources/MaterialDesign/Components/Actions/MDFloatingActionButton.swift` (origem `_md-comp-fab.scss:21-27`, `_md-comp-fab-primary-container.scss:23-37`, `_md-comp-extended-fab.scss:22-34`; margem de 16 da documentação Android `FloatingActionButton.md:231`)
- Test: `desing-system/Tests/MaterialDesignTests/ActionsTests.swift`

**Interfaces:**
- Consumes: `MDComponentColors`, `MDInteractiveSurface`, `MDRoundedShape`, `MDCorner`, `MDTypeRole`, `mdTypography`, `MDRoleStyle`.
- Produces:
  - `public enum MDButtonVariant: String, CaseIterable, Sendable { case filled, tonal, outlined, text, elevated; public var colors: MDComponentColors }`.
  - `public enum MDButtonMetrics { public static let containerHeight: CGFloat = 40, leadingSpace = 16, trailingSpace = 16, iconSize = 20, iconLabelSpace = 8, outlineWidth = 1; public static let corner: MDCorner = .full; public static let label: MDTypeRole = .labelLarge }`.
  - `public struct MDButtonStyle: ButtonStyle { public init(_ variant: MDButtonVariant, fullWidth: Bool = false) }`; `extension ButtonStyle where Self == MDButtonStyle { public static func md(_ variant: MDButtonVariant, fullWidth: Bool = false) -> MDButtonStyle }` → `.buttonStyle(.md(.filled))`.
  - `public struct MDButtonLabel: View { public init(title: String, systemImage: String? = nil) }` (ícone de 20, espaço 8).
  - `public enum MDIconButtonVariant: String, CaseIterable, Sendable { case standard, filled, tonal, outlined; public func colors(isSelected: Bool?) -> MDComponentColors }` (`nil` = botão comum; `true`/`false` = alternância).
  - `public enum MDIconButtonMetrics { public static let containerSize: CGFloat = 40, iconSize = 24; public static let corner: MDCorner = .full }`.
  - `public struct MDIconButtonStyle: ButtonStyle { public init(_ variant: MDIconButtonVariant = .standard, isSelected: Bool? = nil) }`.
  - `public struct MDIconButton<Icon: View>: View { public init(accessibilityLabel: String, variant: MDIconButtonVariant = .standard, isSelected: Bool? = nil, action: @escaping () -> Void, @ViewBuilder icon: () -> Icon) }` e `extension MDIconButton where Icon == Image { public init(systemImage: String, accessibilityLabel: String, variant: MDIconButtonVariant = .standard, isSelected: Bool? = nil, action: @escaping () -> Void) }`; `isSelected == true` acrescenta `.isSelected`. O ícone pode ser emoji (reações).
  - `public enum MDFABMetrics { public static let size: CGFloat = 56, iconSize = 24, extendedHeight = 56, extendedLeadingSpace = 16, extendedTrailingSpace = 20, extendedIconLabelSpace = 12, screenMargin = 16; public static let corner: MDCorner = .large; public static let extendedLabel: MDTypeRole = .labelLarge }`; `public enum MDFABColors { public static let standard: MDComponentColors }`.
  - `public struct MDFAB: View { public init(systemImage: String, accessibilityLabel: String, action: @escaping () -> Void) }`; `public struct MDExtendedFAB: View { public init(title: String, systemImage: String, action: @escaping () -> Void) }`; `extension View { public func mdFloatingActionButton<FAB: View>(@ViewBuilder _ fab: () -> FAB) -> some View }` (sobreposição no canto inferior final com margem 16).

Cores (34.0.21; contorno com o desvio de Global Constraints):

| Botão | contêiner | conteúdo | contorno | camada | nível |
|---|---|---|---|---|---|
| filled | primary | onPrimary | — | onPrimary | 0 |
| tonal | secondaryContainer | onSecondaryContainer | — | onSecondaryContainer | 0 |
| outlined | — | onSurfaceVariant | outline | onSurfaceVariant | 0 |
| text | — | primary | — | primary | 0 |
| elevated | surfaceContainerLow | primary | — | primary | 1 |

| Botão de ícone | isSelected | contêiner | conteúdo | contorno | camada |
|---|---|---|---|---|---|
| standard | nil / false | — | onSurfaceVariant | — | onSurfaceVariant |
| standard | true | — | primary | — | primary |
| filled | nil / true | primary | onPrimary | — | onPrimary |
| filled | false | surfaceContainer | onSurfaceVariant | — | onSurfaceVariant |
| tonal | nil / false | secondaryContainer | onSecondaryContainer | — | onSecondaryContainer |
| tonal | true | secondary | onSecondary | — | onSecondary |
| outlined | nil / false | — | onSurfaceVariant | outline | onSurfaceVariant |
| outlined | true | inverseSurface | inverseOnSurface | — | inverseOnSurface |

Todos os botões de ícone em nível 0. FAB: primaryContainer / onPrimaryContainer / sem contorno / camada onPrimaryContainer / nível 3, hover nível 4. O que só se confere olhando (anel de foco, hover, sombra do FAB, emoji centrado em 40 com área 48) vai para o catálogo (Task 13).

- [ ] **Step 1: Escrever o teste que falha**

```swift
import Testing
import SwiftUI
@testable import MaterialDesign

typealias ColorRow = (container: MDColorRole?, content: MDColorRole, outline: MDColorRole?, stateLayer: MDColorRole)
func matches(_ c: MDComponentColors, _ r: ColorRow) -> Bool {
    c.container == r.container.map { MDRoleStyle($0) } && c.content == MDRoleStyle(r.content)
        && c.outline == r.outline.map { MDRoleStyle($0) } && c.stateLayer == r.stateLayer
}

@Suite struct ActionsTests {
    @Test func buttonMetricsMatchButtonSmall() {
        #expect(MDButtonMetrics.containerHeight == 40 && MDButtonMetrics.leadingSpace == 16 && MDButtonMetrics.trailingSpace == 16)
        #expect(MDButtonMetrics.iconSize == 20 && MDButtonMetrics.iconLabelSpace == 8 && MDButtonMetrics.outlineWidth == 1)
        #expect(MDButtonMetrics.corner == .full && MDButtonMetrics.label == .labelLarge)
    }
    static let buttonRows: [(variant: MDButtonVariant, colors: ColorRow, elevation: MDElevation)] = [
        (.filled, (.primary, .onPrimary, nil, .onPrimary), .level0),
        (.tonal, (.secondaryContainer, .onSecondaryContainer, nil, .onSecondaryContainer), .level0),
        (.outlined, (nil, .onSurfaceVariant, .outline, .onSurfaceVariant), .level0),
        (.text, (nil, .primary, nil, .primary), .level0),
        (.elevated, (.surfaceContainerLow, .primary, nil, .primary), .level1),
    ]
    @Test(arguments: buttonRows) func buttonColorsFollowTokens(row: (variant: MDButtonVariant, colors: ColorRow, elevation: MDElevation)) {
        #expect(matches(row.variant.colors, row.colors) && row.variant.colors.elevation == row.elevation)
    }
    @Test(arguments: MDButtonVariant.allCases) func disabledButtonLooksDisabled(variant: MDButtonVariant) {   // Review Focus 5
        let d = variant.colors.disabled()
        #expect(d.content == MDRoleStyle(.onSurface, opacity: 0.38) && d.elevation == .level0)
        if variant.colors.container != nil { #expect(d.container == MDRoleStyle(.onSurface, opacity: 0.10)) }
    }
    @Test func iconButtonMetrics() {
        #expect(MDIconButtonMetrics.containerSize == 40 && MDIconButtonMetrics.iconSize == 24 && MDIconButtonMetrics.corner == .full)
    }
    static let iconRows: [(variant: MDIconButtonVariant, selected: Bool?, colors: ColorRow)] = [
        (.standard, nil, (nil, .onSurfaceVariant, nil, .onSurfaceVariant)), (.standard, false, (nil, .onSurfaceVariant, nil, .onSurfaceVariant)),
        (.standard, true, (nil, .primary, nil, .primary)),
        (.filled, nil, (.primary, .onPrimary, nil, .onPrimary)), (.filled, true, (.primary, .onPrimary, nil, .onPrimary)),
        (.filled, false, (.surfaceContainer, .onSurfaceVariant, nil, .onSurfaceVariant)),
        (.tonal, nil, (.secondaryContainer, .onSecondaryContainer, nil, .onSecondaryContainer)),
        (.tonal, false, (.secondaryContainer, .onSecondaryContainer, nil, .onSecondaryContainer)),
        (.tonal, true, (.secondary, .onSecondary, nil, .onSecondary)),
        (.outlined, nil, (nil, .onSurfaceVariant, .outline, .onSurfaceVariant)), (.outlined, false, (nil, .onSurfaceVariant, .outline, .onSurfaceVariant)),
        (.outlined, true, (.inverseSurface, .inverseOnSurface, nil, .inverseOnSurface)),
    ]
    @Test(arguments: iconRows) func iconButtonColorsFollowTokens(row: (variant: MDIconButtonVariant, selected: Bool?, colors: ColorRow)) {
        let c = row.variant.colors(isSelected: row.selected)
        #expect(matches(c, row.colors) && c.elevation == .level0)
    }
    @Test func outlinedToggleSignalsSelectionByShape() {   // Review Focus 1
        let off = MDIconButtonVariant.outlined.colors(isSelected: false), on = MDIconButtonVariant.outlined.colors(isSelected: true)
        #expect(off.outline != nil && off.container == nil)
        #expect(on.outline == nil && on.container != nil)
    }
    @Test func fabMetricsAndColors() {
        #expect(MDFABMetrics.size == 56 && MDFABMetrics.iconSize == 24 && MDFABMetrics.corner == .large)
        #expect(MDFABMetrics.extendedHeight == 56 && MDFABMetrics.extendedLeadingSpace == 16 && MDFABMetrics.extendedTrailingSpace == 20)
        #expect(MDFABMetrics.extendedIconLabelSpace == 12 && MDFABMetrics.screenMargin == 16 && MDFABMetrics.extendedLabel == .labelLarge)
        #expect(MDFABColors.standard == MDComponentColors(container: .md(.primaryContainer), content: .md(.onPrimaryContainer), outline: nil,
                                                          stateLayer: .onPrimaryContainer, elevation: .level3, hoveredElevation: .level4))
    }
    @MainActor @Test func actionViewsBuild() {
        _ = Button(action: {}) { MDButtonLabel(title: "x", systemImage: "plus") }.buttonStyle(.md(.filled, fullWidth: true))
        _ = MDIconButton(systemImage: "heart", accessibilityLabel: "x", variant: .outlined, isSelected: true) {}
        _ = MDIconButton(accessibilityLabel: "x", variant: .outlined, isSelected: false, action: {}) { Text(verbatim: "👍") }
        _ = Text(verbatim: "x").mdFloatingActionButton { MDFAB(systemImage: "plus", accessibilityLabel: "x") {} }
        _ = MDExtendedFAB(title: "x", systemImage: "plus") {}
    }
}
```

- [ ] **Step 2: Rodar e ver falhar** — `cd desing-system && swift test --filter ActionsTests` → FAIL, `cannot find 'MDButtonMetrics'`.
- [ ] **Step 3: Implementar** os três arquivos; os estilos usam `MDInteractiveSurface` com `configuration.isPressed`; rótulo com `mdTypography(MDButtonMetrics.label)`, `frame(minHeight:)` (40 ou 56) e o espaço lateral; `fullWidth` estica com `maxWidth: .infinity`.
- [ ] **Step 4: Rodar e ver passar** — mesmo comando → `passed`.
- [ ] **Step 5: Verificação do pacote.**
- [ ] **Step 6: Commit**

```bash
git add desing-system/Sources/MaterialDesign/Components/Actions desing-system/Tests/MaterialDesignTests/ActionsTests.swift
git commit -F- <<'EOF'
feat(design-system): botões, botões de ícone e botão flutuante

Em linguagem simples: o novo visual ganha os cinco tipos de botão do Material, os botões redondos só com ícone (que também servem para ligar e desligar, como as reações) e o botão flutuante de criar.

MDButtonStyle (filled, tonal, outlined, text, elevated; altura mínima 40), MDIconButton e
MDIconButtonStyle (4 variantes, alternância com traço de selecionado), MDFAB e MDExtendedFAB
(56, nível 3), com cores dos tokens 34.0.21 e contorno outline nos controles.
EOF
```

---

### Task 9: Contêineres — cartão, item de lista, divisor e folha

**Depende de:** Tasks 4 e 7. **Paralelo:** grupo `componentes`.

**Files:**
- Create: `desing-system/Sources/MaterialDesign/Components/Containers/MDCard.swift` (origem `_md-comp-{elevated,filled,outlined}-card.scss`; espaço interno 16 de `material-components-android/docs/components/Card.md:198`, distância 8 de `Card.md:56`)
- Create: `desing-system/Sources/MaterialDesign/Components/Containers/MDListItem.swift` (origem `_md-comp-list.scss:32,36,38,40,62,66,72,76,98,100,106,108,136,224,232,258,342`)
- Create: `desing-system/Sources/MaterialDesign/Components/Containers/MDDivider.swift` (origem `_md-comp-divider.scss:21,23`)
- Create: `desing-system/Sources/MaterialDesign/Components/Containers/MDSheet.swift` (origem `_md-comp-sheet-bottom.scss:32,34`, `_md-comp-scrim.scss:21,23`; espaço 24 de `material-web dialog/internal/_dialog.scss:110-111`)
- Test: `desing-system/Tests/MaterialDesignTests/ContainersTests.swift`

**Interfaces:**
- Consumes: `MDRoleStyle`, `MDColorRole`, `MDElevation`, `mdShadow`, `MDRoundedShape`, `MDCorner`, `MDTypeRole`, `mdTypography`, `MDSpacing`.
- Produces:
  - `public enum MDCardVariant: String, CaseIterable, Sendable { case elevated, filled, outlined; public var container: MDColorRole; public var elevation: MDElevation; public var outline: MDColorRole? }`; `public enum MDCardMetrics { public static let padding: CGFloat = 16, outlineWidth = 1, spacingBetweenCards = 8; public static let corner: MDCorner = .medium }`; `public struct MDCard<Content: View>: View { public init(_ variant: MDCardVariant = .filled, padding: CGFloat = MDCardMetrics.padding, @ViewBuilder content: () -> Content) }` (`padding: 0` para foto de borda a borda).
  - `public enum MDListItemLines: Int, Sendable { case one = 1, two, three; public var minHeight: CGFloat /* 56, 72, 88 */; public static func resolve(hasOverline: Bool, hasSupporting: Bool, supportingLineLimit: Int) -> MDListItemLines }` — linhas = 1 + (overline ? 1 : 0) + (supporting ? min(max(limit, 1), 2) : 0), teto 3.
  - `public enum MDListItemMetrics { public static let leadingSpace: CGFloat = 16, trailingSpace = 16, verticalSpace = 10, betweenSpace = 12, leadingIconSize = 24, leadingAvatarSize = 40; public static let headline: MDTypeRole = .bodyLarge, supporting: MDTypeRole = .bodyMedium, overline: MDTypeRole = .labelSmall }`.
  - `public struct MDListItemColors: Equatable, Sendable { public let container: MDColorRole?; public let headline, supporting, overline, leadingIcon: MDColorRole; public init(container: MDColorRole?, headline: MDColorRole, supporting: MDColorRole, overline: MDColorRole, leadingIcon: MDColorRole); public static func resolve(isSelected: Bool) -> MDListItemColors }` — não selecionado: sem contêiner (a lista já tem fundo), onSurface, onSurfaceVariant, onSurfaceVariant, onSurfaceVariant; selecionado: secondaryContainer, onSecondaryContainer nos quatro.
  - `public struct MDListItem<Leading: View, Trailing: View>: View { public init(headline: String, supporting: String? = nil, overline: String? = nil, supportingLineLimit: Int = 1, isSelected: Bool = false, @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) }` + `extension MDListItem where Leading == EmptyView, Trailing == EmptyView { public init(headline:supporting:overline:supportingLineLimit:isSelected:) }` + `extension MDListItem where Trailing == EmptyView { public init(headline:supporting:overline:supportingLineLimit:isSelected:leading:) }`, ambos com os mesmos valores padrão do `init` principal (`nil`, `nil`, `1`, `false`), porque os testes e o Plano B chamam `MDListItem(headline: "x") { Image(...) }`; `isSelected` acrescenta `.isSelected`.
  - `public enum MDDividerMetrics { public static let thickness: CGFloat = 1, listInset = 16; public static let color: MDColorRole = .outlineVariant }`; `public struct MDDivider: View { public init(leadingInset: CGFloat = 0, trailingInset: CGFloat = 0) }`.
  - `public enum MDSheetMetrics { public static let container: MDColorRole = .surfaceContainerLow; public static let corner: MDCorner = .extraLarge; public static let headerTitle: MDTypeRole = .titleLarge; public static let headerPadding: CGFloat = 24 }`; `extension View { public func mdSheetStyle() -> some View }` (`presentationBackground(MDRoleStyle(.surfaceContainerLow))`; no iOS também `presentationCornerRadius(28)` e `presentationDragIndicator(.visible)`, a alça do sistema; onde o sistema impuser vidro ou raio, vale o dele); `public struct MDSheetHeader: View { public init(title: String) }` (titleLarge, onSurface, `.isHeader`, espaço 24, sem papel de navegação).
  - `public enum MDScrimMetrics { public static let color: MDColorRole = .scrim; public static let opacity: Double = 0.32 }` (origem `_md-comp-scrim.scss:21,23`; véu sobre conteúdo, usado pelo app no envio de foto).

| Cartão | contêiner | nível | contorno |
|---|---|---|---|
| elevated | surfaceContainerLow | 1 | — |
| filled | surfaceContainerHighest | 0 | — |
| outlined | surface | 0 | outlineVariant (1) |

- [ ] **Step 1: Escrever o teste que falha**

```swift
import Testing
import SwiftUI
@testable import MaterialDesign

@Suite struct ContainersTests {
    static let cardRows: [(variant: MDCardVariant, container: MDColorRole, elevation: MDElevation, outline: MDColorRole?)] = [
        (.elevated, .surfaceContainerLow, .level1, nil), (.filled, .surfaceContainerHighest, .level0, nil), (.outlined, .surface, .level0, .outlineVariant),
    ]
    @Test(arguments: cardRows) func cardVariantFollowsTokens(row: (variant: MDCardVariant, container: MDColorRole, elevation: MDElevation, outline: MDColorRole?)) {
        #expect(row.variant.container == row.container && row.variant.elevation == row.elevation && row.variant.outline == row.outline)
    }
    @Test func cardMetrics() {
        #expect(MDCardMetrics.corner == .medium && MDCardMetrics.padding == 16 && MDCardMetrics.outlineWidth == 1 && MDCardMetrics.spacingBetweenCards == 8)
    }
    static let lineRows: [(overline: Bool, supporting: Bool, limit: Int, lines: MDListItemLines)] = [
        (false, false, 1, .one), (false, true, 1, .two), (false, true, 2, .three), (true, true, 1, .three),
        (true, false, 1, .two), (true, true, 2, .three), (false, true, 0, .two),
    ]
    @Test(arguments: lineRows) func listItemLines(row: (overline: Bool, supporting: Bool, limit: Int, lines: MDListItemLines)) {
        #expect(MDListItemLines.resolve(hasOverline: row.overline, hasSupporting: row.supporting, supportingLineLimit: row.limit) == row.lines)
    }
    @Test func listItemMinHeights() {
        #expect(MDListItemLines.one.minHeight == 56 && MDListItemLines.two.minHeight == 72 && MDListItemLines.three.minHeight == 88)
    }
    @Test func listItemMetricsAndColors() {
        #expect(MDListItemMetrics.leadingSpace == 16 && MDListItemMetrics.trailingSpace == 16 && MDListItemMetrics.verticalSpace == 10)
        #expect(MDListItemMetrics.betweenSpace == 12 && MDListItemMetrics.leadingIconSize == 24 && MDListItemMetrics.leadingAvatarSize == 40)
        #expect(MDListItemMetrics.headline == .bodyLarge && MDListItemMetrics.supporting == .bodyMedium && MDListItemMetrics.overline == .labelSmall)
        #expect(MDListItemColors.resolve(isSelected: false) == MDListItemColors(container: nil, headline: .onSurface, supporting: .onSurfaceVariant, overline: .onSurfaceVariant, leadingIcon: .onSurfaceVariant))
        #expect(MDListItemColors.resolve(isSelected: true) == MDListItemColors(container: .secondaryContainer, headline: .onSecondaryContainer, supporting: .onSecondaryContainer, overline: .onSecondaryContainer, leadingIcon: .onSecondaryContainer))
    }
    @Test func dividerAndSheetTokens() {
        #expect(MDDividerMetrics.thickness == 1 && MDDividerMetrics.color == .outlineVariant && MDDividerMetrics.listInset == 16)
        #expect(MDSheetMetrics.container == .surfaceContainerLow && MDSheetMetrics.corner == .extraLarge)
        #expect(MDSheetMetrics.headerTitle == .titleLarge && MDSheetMetrics.headerPadding == 24)
        #expect(MDScrimMetrics.color == .scrim && MDScrimMetrics.opacity == 0.32)
    }
    @MainActor @Test func containerViewsBuild() {
        _ = MDCard(.outlined) { Text(verbatim: "x") }
        _ = MDCard(.filled, padding: 0) { Text(verbatim: "x") }
        _ = MDListItem(headline: "x", supporting: "y", isSelected: true)
        _ = MDListItem(headline: "x") { Image(systemName: "person") }
        _ = MDDivider(leadingInset: MDDividerMetrics.listInset)
        _ = MDSheetHeader(title: "x").mdSheetStyle()
    }
}
```

- [ ] **Step 2: Rodar e ver falhar** — `cd desing-system && swift test --filter ContainersTests` → FAIL, `cannot find 'MDCardVariant'`.
- [ ] **Step 3: Implementar** os quatro arquivos (cartão: fundo `MDRoundedShape(.medium)` com `mdShadow` só na forma; item de lista: `frame(minHeight: lines.minHeight)`).
- [ ] **Step 4: Rodar e ver passar** — mesmo comando → `passed`.
- [ ] **Step 5: Verificação do pacote.**
- [ ] **Step 6: Commit**

```bash
git add desing-system/Sources/MaterialDesign/Components/Containers desing-system/Tests/MaterialDesignTests/ContainersTests.swift
git commit -F- <<'EOF'
feat(design-system): cartões, itens de lista, divisor e folhas

Em linguagem simples: o novo visual ganha os cartões opacos do Material, as linhas de lista de uma a três linhas, o traço divisor e o jeito padrão de as folhas que sobem na tela aparecerem, com um cabeçalho de título.

MDCard (elevated, filled, outlined; raio 12; espaço 16), MDListItem (56/72/88 como mínimo),
MDDivider (1, outlineVariant), mdSheetStyle (surfaceContainerLow, raio 28 no iOS, alça do sistema),
MDSheetHeader e o véu MDScrimMetrics (scrim a 0,32).
EOF
```

---

### Task 10: Entrada — campo de texto, chips e botão segmentado

**Depende de:** Tasks 4 e 7. **Paralelo:** grupo `componentes`.

**Files:**
- Create: `desing-system/Sources/MaterialDesign/Components/Input/MDTextField.swift` (origem `_md-comp-filled-text-field.scss:25,35,47,55,59,61,119,125,137,155`, `_md-comp-outlined-text-field.scss:34,42,44,54,120,124,178`; espaços de `material-web tokens/_md-comp-filled-field.scss:136,143,248,251-265` e `tokens/_md-comp-outlined-field.scss:222-240`)
- Create: `desing-system/Sources/MaterialDesign/Components/Input/MDChip.swift` (origem `_md-comp-{assist,filter,input,suggestion}-chip.scss`; espaços de `tokens/_md-comp-assist-chip.scss:103-106`, `tokens/_md-comp-filter-chip.scss:145-150`; distância 8 de `chips/internal/_chip-set.scss:10`)
- Create: `desing-system/Sources/MaterialDesign/Components/Input/MDSegmentedButton.swift` (origem `tokens/versions/v0_192/_md-comp-outlined-segmented-button.scss:34,36-40,65,66,69-70,93,104,113`; espaço 12 de `labs/segmentedbutton/internal/_outlined-segmented-button.scss:22-23`, ícone + 8 de `labs/segmentedbutton/internal/_shared.scss:104`)
- Test: `desing-system/Tests/MaterialDesignTests/InputTests.swift`

**Interfaces:**
- Consumes: `MDComponentColors`, `MDInteractiveSurface`, `MDRoleStyle`, `MDColorRole`, `MDRoundedShape`, `MDCorner`, `MDTypeRole`, `mdTypography`, `MDMotionSpec.indicator`, `mdAnimation`, `MDDisabledOpacity`.
- Produces:
  - `public enum MDTextFieldVariant: String, CaseIterable, Sendable { case filled, outlined }`.
  - `public struct MDTextFieldAppearance: Equatable, Sendable { public let container: MDRoleStyle?; public let indicator: MDRoleStyle; public let indicatorWidth: CGFloat; public let label: MDRoleStyle; public let supporting: MDRoleStyle; public let input: MDRoleStyle; public let labelIsFloating: Bool; public let placeholderVisible: Bool; public init(container: MDRoleStyle?, indicator: MDRoleStyle, indicatorWidth: CGFloat, label: MDRoleStyle, supporting: MDRoleStyle, input: MDRoleStyle, labelIsFloating: Bool, placeholderVisible: Bool); public static func resolve(variant: MDTextFieldVariant, isFocused: Bool, isError: Bool, isEnabled: Bool, isPopulated: Bool, hasLabel: Bool) -> MDTextFieldAppearance }` — regras: `labelIsFloating = hasLabel && (isFocused || isPopulated)`; `placeholderVisible = !isPopulated && (!hasLabel || isFocused)`; indicador = linha inferior no filled, contorno no outlined; desabilitado vence erro, erro vence foco na cor.
  - `public enum MDTextFieldMetrics { public static let minHeight: CGFloat = 56, horizontalPadding = 16, iconSidePadding = 12, verticalPaddingWithLabel = 8, verticalPaddingWithoutLabel = 16, iconSize = 24, iconTextSpace = 16, supportingTopSpace = 4, supportingHorizontalPadding = 16, outlinedLabelGap = 4; public static let corner: MDCorner = .extraSmall; public static let input: MDTypeRole = .bodyLarge, label: MDTypeRole = .bodyLarge, floatingLabel: MDTypeRole = .bodySmall, supporting: MDTypeRole = .bodySmall }` (filled usa `MDRoundedShape(.extraSmall, edges: .top)`).
  - `public struct MDTextField<Trailing: View>: View { public init(text: Binding<String>, placeholder: String, label: String? = nil, variant: MDTextFieldVariant = .filled, supportingText: String? = nil, errorText: String? = nil, leadingSystemImage: String? = nil, axis: Axis = .horizontal, focus: FocusState<Bool>.Binding? = nil, @ViewBuilder trailing: () -> Trailing) }` + `extension MDTextField where Trailing == EmptyView { mesmo init sem trailing }`. Por dentro: `TextField` nativo com `.textFieldStyle(.plain)`, `prompt` vazio enquanto o rótulo ocupa o lugar do texto de exemplo; o rótulo desenhado fica `.accessibilityHidden(true)` e o rótulo de acessibilidade do campo é `label ?? placeholder`; erro vira `.accessibilityHint(errorText)` e é anunciado com `AccessibilityNotification.Announcement(errorText).post()` quando aparece (o tipo é do framework `Accessibility` do sistema, que o SwiftUI não reexporta: o arquivo faz `import Accessibility`, que não é dependência nova); flutuação do rótulo com `mdAnimation(.indicator, value:)`; `axis: .vertical` mantém o `TextField` (nunca `TextEditor`); sem `onTapGesture`. O tremor do código (app) não mora aqui.
  - `public enum MDChipKind: String, CaseIterable, Sendable { case assist, filter, input, suggestion; public func colors(isSelected: Bool) -> MDComponentColors; public func leadingIconColor(isSelected: Bool) -> MDColorRole; public func showsCheckmark(isSelected: Bool) -> Bool /* só filter selecionado */ }`.
  - `public enum MDChipMetrics { public static let height: CGFloat = 32, iconSize = 18, avatarSize = 24, horizontalPadding = 16, iconSidePadding = 8, iconLabelSpace = 8, outlineWidth = 1, spacing = 8; public static let disabledContainerOpacity: Double = MDDisabledOpacity.chipContainer; public static let corner: MDCorner = .small; public static let label: MDTypeRole = .labelLarge }`. Todo chip interativo passa `disabledContainerOpacity: MDChipMetrics.disabledContainerOpacity` ao `MDInteractiveSurface`.
  - `public struct MDChip: View { public init(_ title: String, kind: MDChipKind = .assist, systemImage: String? = nil, isSelected: Bool = false, action: @escaping () -> Void) }` (filter selecionado mostra `checkmark` e `.isSelected`).
  - `public struct MDInputChip: View { public init(_ title: String, systemImage: String? = nil); public init(_ title: String, systemImage: String? = nil, removeAccessibilityLabel: String, onRemove: @escaping () -> Void) }` (o primeiro só mostra; o segundo tem botão de remover `xmark` com o rótulo dado).
  - `public struct MDStaticChip: View { public init(_ title: String, systemImage: String? = nil); public static let colors: MDComponentColors }` — selo não interativo: sem contêiner, onSurface, contorno outlineVariant, camada onSurface, nível 0; ícone primary.
  - `public struct MDChipFlow: Layout { public init(spacing: CGFloat = MDChipMetrics.spacing); public static func rows(widths: [CGFloat], maxWidth: CGFloat, spacing: CGFloat) -> [[Int]] }` (quebra de linha gulosa; item mais largo que a linha fica sozinho na dele).
  - `public struct MDSegment<Value: Hashable & Sendable>: Identifiable { public let value: Value; public let title: String; public let systemImage: String?; public var id: Value { value }; public init(_ value: Value, title: String, systemImage: String? = nil) }`.
  - `public enum MDSegmentedSelection { public static func index<Value: Equatable>(of selection: Value, in values: [Value]) -> Int? }`.
  - `public enum MDSegmentedButtonColors { public static func colors(isSelected: Bool) -> MDComponentColors; public static func showsCheckmark(isSelected: Bool) -> Bool }`; `public enum MDSegmentedButtonMetrics { public static let height: CGFloat = 40, outlineWidth = 1, iconSize = 18, horizontalPadding = 12, iconLabelSpace = 8; public static let corner: MDCorner = .full; public static let label: MDTypeRole = .labelLarge }`.
  - `public struct MDSegmentedButton<Value: Hashable & Sendable>: View { public init(selection: Binding<Value>, segments: [MDSegment<Value>], accessibilityLabel: String) }` — um `Button` por segmento, selecionado com `checkmark` e `.isSelected`, contêiner `.accessibilityElement(children: .contain)` com o rótulo dado.

Cores dos chips (34.0.21; contorno interativo `outline`):

| Chip | isSelected | contêiner | conteúdo | contorno | camada | ícone inicial |
|---|---|---|---|---|---|---|
| assist | — | — | onSurface | outline | onSurface | primary |
| suggestion | — | — | onSurfaceVariant | outline | onSurfaceVariant | primary |
| filter | false | — | onSurfaceVariant | outline | onSurfaceVariant | primary |
| filter | true | secondaryContainer | onSecondaryContainer | — | onSecondaryContainer | onSecondaryContainer |
| input | false | — | onSurfaceVariant | outline | onSurfaceVariant | onSurfaceVariant |
| input | true | secondaryContainer | onSecondaryContainer | — | onSecondaryContainer | primary |

Segmentado: selecionado secondaryContainer / onSecondaryContainer / outline / onSecondaryContainer; não selecionado — / onSurface / outline / onSurface; nível 0. Para assist e suggestion `isSelected` é ignorado.

Campo de texto (tabela que o teste fixa):

| # | variante | foco | erro | ativo | preenchido | rótulo | contêiner | indicador (largura) | rótulo cor | apoio | flutua | exemplo visível |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | filled | não | não | sim | não | sim | surfaceContainerHighest | onSurfaceVariant (1) | onSurfaceVariant | onSurfaceVariant | não | não |
| 2 | filled | sim | não | sim | não | sim | surfaceContainerHighest | primary (2) | primary | onSurfaceVariant | sim | sim |
| 3 | filled | não | sim | sim | sim | sim | surfaceContainerHighest | error (1) | error | error | sim | não |
| 4 | filled | sim | sim | sim | sim | sim | surfaceContainerHighest | error (2) | error | error | sim | não |
| 5 | filled | não | sim | não | sim | sim | onSurface@0,04 | onSurface@0,38 (1) | onSurface@0,38 | onSurface@0,38 | sim | não |
| 6 | outlined | não | não | sim | não | sim | — | outline (1) | onSurfaceVariant | onSurfaceVariant | não | não |
| 7 | outlined | sim | não | sim | não | sim | — | primary (3) | primary | onSurfaceVariant | sim | sim |
| 8 | outlined | sim | sim | sim | não | sim | — | error (3) | error | error | sim | sim |
| 9 | outlined | não | não | não | não | sim | — | onSurface@0,12 (1) | onSurface@0,38 | onSurface@0,38 | não | não |
| 10 | filled | não | não | sim | não | não | surfaceContainerHighest | onSurfaceVariant (1) | onSurfaceVariant | onSurfaceVariant | não | sim |
| 11 | filled | não | não | sim | sim | não | surfaceContainerHighest | onSurfaceVariant (1) | onSurfaceVariant | onSurfaceVariant | não | não |

Texto digitado: onSurface (ativo) e onSurface@0,38 (desabilitado).

- [ ] **Step 1: Escrever o teste que falha**

```swift
import Testing
import SwiftUI
@testable import MaterialDesign

// Helpers próprios (a Task 8, paralela, tem os seus com outro nome no mesmo alvo de teste).
typealias InputColorRow = (container: MDColorRole?, content: MDColorRole, outline: MDColorRole?, stateLayer: MDColorRole)
func inputMatches(_ c: MDComponentColors, _ r: InputColorRow) -> Bool {
    c.container == r.container.map { MDRoleStyle($0) } && c.content == MDRoleStyle(r.content)
        && c.outline == r.outline.map { MDRoleStyle($0) } && c.stateLayer == r.stateLayer
}

@Suite struct InputTests {
    typealias FieldIn = (variant: MDTextFieldVariant, focused: Bool, error: Bool, enabled: Bool, populated: Bool, hasLabel: Bool)
    static let fieldRows: [(input: FieldIn, expected: MDTextFieldAppearance)] = [
        // 1
        ((.filled, false, false, true, false, true),
         MDTextFieldAppearance(container: .md(.surfaceContainerHighest), indicator: .md(.onSurfaceVariant), indicatorWidth: 1,
             label: .md(.onSurfaceVariant), supporting: .md(.onSurfaceVariant), input: .md(.onSurface),
             labelIsFloating: false, placeholderVisible: false)),
        // 2
        ((.filled, true, false, true, false, true),
         MDTextFieldAppearance(container: .md(.surfaceContainerHighest), indicator: .md(.primary), indicatorWidth: 2,
             label: .md(.primary), supporting: .md(.onSurfaceVariant), input: .md(.onSurface),
             labelIsFloating: true, placeholderVisible: true)),
        // 3
        ((.filled, false, true, true, true, true),
         MDTextFieldAppearance(container: .md(.surfaceContainerHighest), indicator: .md(.error), indicatorWidth: 1,
             label: .md(.error), supporting: .md(.error), input: .md(.onSurface),
             labelIsFloating: true, placeholderVisible: false)),
        // 4
        ((.filled, true, true, true, true, true),
         MDTextFieldAppearance(container: .md(.surfaceContainerHighest), indicator: .md(.error), indicatorWidth: 2,
             label: .md(.error), supporting: .md(.error), input: .md(.onSurface),
             labelIsFloating: true, placeholderVisible: false)),
        // 5
        ((.filled, false, true, false, true, true),
         MDTextFieldAppearance(container: .md(.onSurface, opacity: 0.04), indicator: .md(.onSurface, opacity: 0.38), indicatorWidth: 1,
             label: .md(.onSurface, opacity: 0.38), supporting: .md(.onSurface, opacity: 0.38), input: .md(.onSurface, opacity: 0.38),
             labelIsFloating: true, placeholderVisible: false)),
        // 6
        ((.outlined, false, false, true, false, true),
         MDTextFieldAppearance(container: nil, indicator: .md(.outline), indicatorWidth: 1,
             label: .md(.onSurfaceVariant), supporting: .md(.onSurfaceVariant), input: .md(.onSurface),
             labelIsFloating: false, placeholderVisible: false)),
        // 7
        ((.outlined, true, false, true, false, true),
         MDTextFieldAppearance(container: nil, indicator: .md(.primary), indicatorWidth: 3,
             label: .md(.primary), supporting: .md(.onSurfaceVariant), input: .md(.onSurface),
             labelIsFloating: true, placeholderVisible: true)),
        // 8
        ((.outlined, true, true, true, false, true),
         MDTextFieldAppearance(container: nil, indicator: .md(.error), indicatorWidth: 3,
             label: .md(.error), supporting: .md(.error), input: .md(.onSurface),
             labelIsFloating: true, placeholderVisible: true)),
        // 9
        ((.outlined, false, false, false, false, true),
         MDTextFieldAppearance(container: nil, indicator: .md(.onSurface, opacity: 0.12), indicatorWidth: 1,
             label: .md(.onSurface, opacity: 0.38), supporting: .md(.onSurface, opacity: 0.38), input: .md(.onSurface, opacity: 0.38),
             labelIsFloating: false, placeholderVisible: false)),
        // 10
        ((.filled, false, false, true, false, false),
         MDTextFieldAppearance(container: .md(.surfaceContainerHighest), indicator: .md(.onSurfaceVariant), indicatorWidth: 1,
             label: .md(.onSurfaceVariant), supporting: .md(.onSurfaceVariant), input: .md(.onSurface),
             labelIsFloating: false, placeholderVisible: true)),
        // 11
        ((.filled, false, false, true, true, false),
         MDTextFieldAppearance(container: .md(.surfaceContainerHighest), indicator: .md(.onSurfaceVariant), indicatorWidth: 1,
             label: .md(.onSurfaceVariant), supporting: .md(.onSurfaceVariant), input: .md(.onSurface),
             labelIsFloating: false, placeholderVisible: false)),
    ]
    @Test(arguments: fieldRows) func textFieldAppearanceFollowsTokens(row: (input: FieldIn, expected: MDTextFieldAppearance)) {
        let i = row.input
        #expect(MDTextFieldAppearance.resolve(variant: i.variant, isFocused: i.focused, isError: i.error, isEnabled: i.enabled,
                                              isPopulated: i.populated, hasLabel: i.hasLabel) == row.expected)
    }
    @Test func textFieldMetrics() {
        #expect(MDTextFieldMetrics.minHeight == 56 && MDTextFieldMetrics.horizontalPadding == 16 && MDTextFieldMetrics.iconSidePadding == 12)
        #expect(MDTextFieldMetrics.verticalPaddingWithLabel == 8 && MDTextFieldMetrics.verticalPaddingWithoutLabel == 16)
        #expect(MDTextFieldMetrics.iconSize == 24 && MDTextFieldMetrics.iconTextSpace == 16 && MDTextFieldMetrics.supportingTopSpace == 4)
        #expect(MDTextFieldMetrics.supportingHorizontalPadding == 16 && MDTextFieldMetrics.outlinedLabelGap == 4 && MDTextFieldMetrics.corner == .extraSmall)
        #expect(MDTextFieldMetrics.input == .bodyLarge && MDTextFieldMetrics.floatingLabel == .bodySmall && MDTextFieldMetrics.supporting == .bodySmall)
    }
    static let chipRows: [(kind: MDChipKind, selected: Bool, colors: InputColorRow, icon: MDColorRole)] = [
        (.assist, false, (nil, .onSurface, .outline, .onSurface), .primary),
        (.suggestion, false, (nil, .onSurfaceVariant, .outline, .onSurfaceVariant), .primary),
        (.filter, false, (nil, .onSurfaceVariant, .outline, .onSurfaceVariant), .primary),
        (.filter, true, (.secondaryContainer, .onSecondaryContainer, nil, .onSecondaryContainer), .onSecondaryContainer),
        (.input, false, (nil, .onSurfaceVariant, .outline, .onSurfaceVariant), .onSurfaceVariant),
        (.input, true, (.secondaryContainer, .onSecondaryContainer, nil, .onSecondaryContainer), .primary),
    ]
    @Test(arguments: chipRows) func chipColorsFollowTokens(row: (kind: MDChipKind, selected: Bool, colors: InputColorRow, icon: MDColorRole)) {
        #expect(inputMatches(row.kind.colors(isSelected: row.selected), row.colors))
        #expect(row.kind.leadingIconColor(isSelected: row.selected) == row.icon)
    }
    @Test func filterChipSelectionAddsCheckmark() {   // Review Focus 1
        #expect(MDChipKind.filter.showsCheckmark(isSelected: true))
        #expect(!MDChipKind.filter.showsCheckmark(isSelected: false) && !MDChipKind.assist.showsCheckmark(isSelected: true))
    }
    @MainActor @Test func staticChipIsDecorative() {   // MDStaticChip é View: o static let é isolado no MainActor
        #expect(inputMatches(MDStaticChip.colors, (nil, .onSurface, .outlineVariant, .onSurface)))
    }
    @Test func disabledChipUsesChipContainerOpacity() {   // Review Focus 5
        #expect(MDChipMetrics.disabledContainerOpacity == 0.12)
        let d = MDChipKind.filter.colors(isSelected: true).disabled(containerOpacity: MDChipMetrics.disabledContainerOpacity)
        #expect(d.container == MDRoleStyle(.onSurface, opacity: 0.12) && d.content == MDRoleStyle(.onSurface, opacity: 0.38))
    }
    @Test func chipMetrics() {
        #expect(MDChipMetrics.height == 32 && MDChipMetrics.corner == .small && MDChipMetrics.iconSize == 18 && MDChipMetrics.avatarSize == 24)
        #expect(MDChipMetrics.horizontalPadding == 16 && MDChipMetrics.iconSidePadding == 8 && MDChipMetrics.iconLabelSpace == 8)
        #expect(MDChipMetrics.outlineWidth == 1 && MDChipMetrics.spacing == 8 && MDChipMetrics.label == .labelLarge)
    }
    @Test func flowWrapsGreedily() {
        #expect(MDChipFlow.rows(widths: [50, 50, 50], maxWidth: 160, spacing: 8) == [[0, 1], [2]])
        #expect(MDChipFlow.rows(widths: [40, 40], maxWidth: 88, spacing: 8) == [[0, 1]])
        #expect(MDChipFlow.rows(widths: [], maxWidth: 100, spacing: 8) == [])
    }
    @Test func flowPutsOversizeChipAlone() {   // Review Focus 3
        #expect(MDChipFlow.rows(widths: [30, 200, 30], maxWidth: 100, spacing: 8) == [[0], [1], [2]])
    }
    @Test func segmentedColorsAndMetrics() {
        #expect(inputMatches(MDSegmentedButtonColors.colors(isSelected: true), (.secondaryContainer, .onSecondaryContainer, .outline, .onSecondaryContainer)))
        #expect(inputMatches(MDSegmentedButtonColors.colors(isSelected: false), (nil, .onSurface, .outline, .onSurface)))
        #expect(MDSegmentedButtonMetrics.height == 40 && MDSegmentedButtonMetrics.outlineWidth == 1 && MDSegmentedButtonMetrics.iconSize == 18)
        #expect(MDSegmentedButtonMetrics.horizontalPadding == 12 && MDSegmentedButtonMetrics.iconLabelSpace == 8)
        #expect(MDSegmentedButtonMetrics.corner == .full && MDSegmentedButtonMetrics.label == .labelLarge)
    }
    @Test func segmentSelectionAddsCheckmark() {   // Review Focus 1
        #expect(MDSegmentedButtonColors.showsCheckmark(isSelected: true) && !MDSegmentedButtonColors.showsCheckmark(isSelected: false))
    }
    @Test func unknownSelectionMarksNoSegment() {   // Review Focus 3
        #expect(MDSegmentedSelection.index(of: "b", in: ["a", "b"]) == 1)
        #expect(MDSegmentedSelection.index(of: "z", in: ["a", "b"]) == nil)
        #expect(MDSegmentedSelection.index(of: "a", in: [String]()) == nil)
    }
    @MainActor @Test func inputViewsBuild() {
        _ = MDTextField(text: .constant(""), placeholder: "x", label: "y", variant: .outlined, errorText: "z")
        _ = MDTextField(text: .constant(""), placeholder: "x", axis: .vertical) { Image(systemName: "xmark") }
        _ = MDChip("x", kind: .filter, isSelected: true) {}
        _ = MDInputChip("x", removeAccessibilityLabel: "y") {}
        _ = MDStaticChip("x", systemImage: "pin.fill")
        _ = MDChipFlow { Text(verbatim: "a"); Text(verbatim: "b") }
        _ = MDSegmentedButton(selection: .constant(1), segments: [MDSegment(1, title: "a"), MDSegment(2, title: "b")], accessibilityLabel: "x")
    }
}
```

- [ ] **Step 2: Rodar e ver falhar** — `cd desing-system && swift test --filter InputTests` → FAIL, `cannot find 'MDTextFieldAppearance'`.
- [ ] **Step 3: Implementar** os três arquivos.
- [ ] **Step 4: Rodar e ver passar** — mesmo comando → `passed`.
- [ ] **Step 5: Verificação do pacote.**
- [ ] **Step 6: Commit**

```bash
git add desing-system/Sources/MaterialDesign/Components/Input desing-system/Tests/MaterialDesignTests/InputTests.swift
git commit -F- <<'EOF'
feat(design-system): campo de texto, chips e botão segmentado

Em linguagem simples: o novo visual ganha o campo de digitar do Material, com rótulo que sobe quando se escreve e mensagem de erro anunciada ao leitor de tela, as etiquetas clicáveis e o seletor de opções lado a lado.

MDTextField (filled e outlined, rótulo opcional, apoio e erro), MDChip/MDInputChip/MDStaticChip
com MDChipFlow, MDSegmentedButton (tokens v0.192) com marca de seleção; cores 34.0.21 e contorno
outline nos controles.
EOF
```

---

### Task 11: Navegação — barra, trilho, barra superior e contêiner adaptável

**Depende de:** Tasks 4 e 7. **Paralelo:** grupo `componentes`.

**Files:**
- Create: `desing-system/Sources/MaterialDesign/Components/Navigation/MDNavigationDestination.swift` (inclui `MDNavigationLayout`)
- Create: `desing-system/Sources/MaterialDesign/Components/Navigation/MDNavigationBar.swift` (origem `_md-comp-nav-bar.scss:24,26,30,32,40,50,52,54,64,66`, `_md-comp-nav-bar-item-vertical.scss:21-29`)
- Create: `desing-system/Sources/MaterialDesign/Components/Navigation/MDNavigationRail.swift` (origem `_md-comp-nav-rail-collapsed.scss:23,25,29,31`, `_md-comp-nav-rail-item.scss:27,33`, `_md-comp-nav-rail-item-vertical.scss:21,23,25,31`, `_md-comp-nav-rail.scss:30-46`)
- Create: `desing-system/Sources/MaterialDesign/Components/Navigation/MDTopAppBar.swift` (origem `_md-comp-app-bar.scss:29,35,37,39,43,45,47,57,59`, `_md-comp-app-bar-small.scss:22,40`)
- Create: `desing-system/Sources/MaterialDesign/Components/Navigation/MDNavigationContainer.swift`
- Test: `desing-system/Tests/MaterialDesignTests/NavigationTests.swift`

**Interfaces:**
- Consumes: `MDPlatform`, `MDInteractiveSurface`/`MDStateLayer`, `MDRoleStyle`, `MDColorRole`, `MDElevation`, `mdShadow`, `MDTypeRole`, `mdTypography`, `MDMotionSpec.indicator`, `mdAnimation`, `mdTouchTarget`.
- Produces:
  - `public struct MDNavigationDestination<ID: Hashable & Sendable>: Identifiable { public let id: ID; public let title: String; public let systemImage: String; public let selectedSystemImage: String?; public init(_ id: ID, title: String, systemImage: String, selectedSystemImage: String? = nil) }`.
  - `public enum MDNavigationVariant: Sendable { case bar, rail }`; `public struct MDDestinationVisibility: Equatable, Sendable { public let opacity: Double; public let allowsHitTesting: Bool; public let accessibilityHidden: Bool; /* desliga os controles do destino oculto (.disabled): sem isso um atalho de teclado ou o Tab ainda alcançaria o botão escondido */ public let controlsDisabled: Bool; public init(opacity: Double, allowsHitTesting: Bool, accessibilityHidden: Bool, controlsDisabled: Bool = false) }`.
  - `public enum MDNavigationLayout { public static func variant(horizontalSizeClass: UserInterfaceSizeClass?, platform: MDPlatform) -> MDNavigationVariant /* macOS → rail; .regular → rail; .compact ou nil → bar */; public static func shortcutKey(forIndex index: Int) -> Character? /* 0…8 → "1"…"9" */; public static func visibleID<ID: Equatable>(selection: ID, ids: [ID]) -> ID? /* seleção se existir, senão o primeiro, senão nil */; public static func visibility(isVisible: Bool) -> MDDestinationVisibility /* (1, true, false, controlsDisabled: false) ou (0, false, true, controlsDisabled: true) */ }`.
  - `public struct MDNavigationItemColors: Equatable, Sendable { public let icon: MDColorRole; public let label: MDColorRole; public let indicator: MDColorRole?; public init(icon: MDColorRole, label: MDColorRole, indicator: MDColorRole?); public static let stateLayer: MDColorRole /* onSecondaryContainer */; public static func resolve(isSelected: Bool) -> MDNavigationItemColors }` — selecionado: onSecondaryContainer, secondary, secondaryContainer; não: onSurfaceVariant, onSurfaceVariant, nil.
  - `public enum MDNavigationBarMetrics { public static let height: CGFloat = 64, indicatorWidth = 56, indicatorHeight = 32, iconSize = 24, indicatorLabelSpace = 4, itemVerticalPadding = 6; public static let container: MDColorRole = .surfaceContainer; public static let label: MDTypeRole = .labelMedium }` (sem sombra: o desenho reserva sombra ao FAB, cartão elevated e barra superior ao rolar).
  - `public enum MDNavigationRailMetrics { public static let width: CGFloat = 96, topSpace = 44, itemHeight = 64, itemVerticalSpace = 4, indicatorWidth = 56, indicatorHeight = 32, iconSize = 24, iconLabelSpace = 4; public static let container: MDColorRole = .surface; public static let label: MDTypeRole = .labelMedium }`.
  - `public struct MDNavigationBar<ID: Hashable & Sendable>: View { public init(selection: Binding<ID>, destinations: [MDNavigationDestination<ID>]) }` e `public struct MDNavigationRail<ID: Hashable & Sendable>: View { mesmo init }` — cada item é `Button` com `.isSelected` no ativo, indicador em cápsula animado com `mdAnimation(.indicator, …)`, atalho `.keyboardShortcut(MDNavigationLayout.shortcutKey(forIndex: índice).map { KeyboardShortcut(KeyEquivalent($0), modifiers: .command) })` (a variante de `KeyboardShortcut?`, que não põe atalho além do nono), altura mínima (64), área de toque mínima; a barra põe os itens acima da área segura inferior, estende o fundo `surfaceContainer` por baixo dela (`background(_:ignoresSafeAreaEdges: .bottom)`) e leva `.accessibilityAddTraits(.isTabBar)`; o trilho estende o fundo `surface` nas bordas de cima, de baixo e da lateral (`MDNavigationRailMetrics.backgroundSafeAreaEdges`, para cobrir o entalhe do iPhone deitado).
  - `public struct MDTopAppBarAppearance: Equatable, Sendable { public let container: MDColorRole; public let elevation: MDElevation; public init(container: MDColorRole, elevation: MDElevation); public static func resolve(isScrolled: Bool) -> MDTopAppBarAppearance /* false → surface, level0; true → surfaceContainer, level2 */ }`; `public enum MDTopAppBarMetrics { public static let height: CGFloat = 64, leadingSpace = 4, trailingSpace = 4, titleInsetWithoutLeading = 16; public static let title: MDTypeRole = .titleLarge; public static let titleColor: MDColorRole = .onSurface, leadingIconColor: MDColorRole = .onSurface, trailingIconColor: MDColorRole = .onSurfaceVariant }` (`titleInsetWithoutLeading` não tem token: decisão desta tarefa, `MDSpacing.s16`).
  - `public struct MDTopAppBar<Leading: View, Trailing: View>: View { public init(title: String, isScrolled: Bool = false, @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) }` + `extension MDTopAppBar where Leading == EmptyView, Trailing == EmptyView { init(title:isScrolled:) }` + `extension MDTopAppBar where Leading == EmptyView { init(title:isScrolled:trailing:) }` — título com `.isHeader`, altura mínima 64, sombra só ao rolar e só na forma de fundo; o fundo da barra (cor de `resolve(isScrolled:)`) se estende sob a área segura de cima (`background(_:ignoresSafeAreaEdges: .top)`), para o conteúdo rolado não aparecer entre a barra de status e a barra. Só para as telas raiz (o desenho deixa as empilhadas com a barra do sistema).
  - `public struct MDNavigationContainer<ID: Hashable & Sendable, Content: View>: View { public init(selection: Binding<ID>, destinations: [MDNavigationDestination<ID>], @ViewBuilder content: @escaping (ID) -> Content) }` — todos os destinos vivos num `ZStack`, cada um com `opacity`/`allowsHitTesting`/`accessibilityHidden` de `visibility(isVisible:)` e `zIndex` maior no visível; variante por `variant(horizontalSizeClass:platform:)` (no iOS lê `\.horizontalSizeClass` dentro de `#if os(iOS)`; no macOS passa `nil`); barra por `.safeAreaInset(edge: .bottom)` com `.ignoresSafeArea(.keyboard, edges: .bottom)` no contêiner; trilho num `HStack` à esquerda.

- [ ] **Step 1: Escrever o teste que falha**

```swift
import Testing
import SwiftUI
@testable import MaterialDesign

enum NavTab: Hashable, Sendable { case mural, casa }

@Suite struct NavigationTests {
    @Test func barOrRailRule() {
        #expect(MDNavigationLayout.variant(horizontalSizeClass: .compact, platform: .iOS) == .bar)
        #expect(MDNavigationLayout.variant(horizontalSizeClass: nil, platform: .iOS) == .bar)
        #expect(MDNavigationLayout.variant(horizontalSizeClass: .regular, platform: .iOS) == .rail)
        #expect(MDNavigationLayout.variant(horizontalSizeClass: .compact, platform: .macOS) == .rail)
        #expect(MDNavigationLayout.variant(horizontalSizeClass: nil, platform: .macOS) == .rail)
    }
    @Test func shortcutKeys() {
        #expect(MDNavigationLayout.shortcutKey(forIndex: 0) == "1" && MDNavigationLayout.shortcutKey(forIndex: 1) == "2")
        #expect(MDNavigationLayout.shortcutKey(forIndex: 8) == "9")
        #expect(MDNavigationLayout.shortcutKey(forIndex: 9) == nil && MDNavigationLayout.shortcutKey(forIndex: -1) == nil)
    }
    @Test func visibleDestinationFallsBackToFirst() {   // Review Focus 3
        #expect(MDNavigationLayout.visibleID(selection: NavTab.casa, ids: [.mural, .casa]) == .casa)
        #expect(MDNavigationLayout.visibleID(selection: NavTab.casa, ids: [.mural]) == .mural)
        #expect(MDNavigationLayout.visibleID(selection: NavTab.casa, ids: []) == nil)
    }
    @Test func hiddenDestinationsStayAliveButSilent() {
        #expect(MDNavigationLayout.visibility(isVisible: true) == MDDestinationVisibility(opacity: 1, allowsHitTesting: true, accessibilityHidden: false, controlsDisabled: false))
        #expect(MDNavigationLayout.visibility(isVisible: false) == MDDestinationVisibility(opacity: 0, allowsHitTesting: false, accessibilityHidden: true, controlsDisabled: true))
    }
    @Test func itemColors() {
        #expect(MDNavigationItemColors.resolve(isSelected: true) == MDNavigationItemColors(icon: .onSecondaryContainer, label: .secondary, indicator: .secondaryContainer))
        #expect(MDNavigationItemColors.resolve(isSelected: false) == MDNavigationItemColors(icon: .onSurfaceVariant, label: .onSurfaceVariant, indicator: nil))
        #expect(MDNavigationItemColors.stateLayer == .onSecondaryContainer)
    }
    @Test func barAndRailMetrics() {
        #expect(MDNavigationBarMetrics.height == 64 && MDNavigationBarMetrics.indicatorWidth == 56 && MDNavigationBarMetrics.indicatorHeight == 32)
        #expect(MDNavigationBarMetrics.iconSize == 24 && MDNavigationBarMetrics.indicatorLabelSpace == 4 && MDNavigationBarMetrics.itemVerticalPadding == 6)
        #expect(MDNavigationBarMetrics.container == .surfaceContainer && MDNavigationBarMetrics.label == .labelMedium)
        #expect(MDNavigationRailMetrics.width == 96 && MDNavigationRailMetrics.topSpace == 44 && MDNavigationRailMetrics.itemHeight == 64)
        #expect(MDNavigationRailMetrics.itemVerticalSpace == 4 && MDNavigationRailMetrics.indicatorWidth == 56 && MDNavigationRailMetrics.indicatorHeight == 32)
        #expect(MDNavigationRailMetrics.iconLabelSpace == 4 && MDNavigationRailMetrics.container == .surface && MDNavigationRailMetrics.label == .labelMedium)
    }
    @Test func topAppBarTokens() {
        #expect(MDTopAppBarAppearance.resolve(isScrolled: false) == MDTopAppBarAppearance(container: .surface, elevation: .level0))
        #expect(MDTopAppBarAppearance.resolve(isScrolled: true) == MDTopAppBarAppearance(container: .surfaceContainer, elevation: .level2))
        #expect(MDTopAppBarMetrics.height == 64 && MDTopAppBarMetrics.leadingSpace == 4 && MDTopAppBarMetrics.trailingSpace == 4)
        #expect(MDTopAppBarMetrics.titleInsetWithoutLeading == 16 && MDTopAppBarMetrics.title == .titleLarge)
        #expect(MDTopAppBarMetrics.titleColor == .onSurface && MDTopAppBarMetrics.leadingIconColor == .onSurface && MDTopAppBarMetrics.trailingIconColor == .onSurfaceVariant)
    }
    @MainActor @Test func navigationViewsBuild() {
        let d = [MDNavigationDestination(NavTab.mural, title: "a", systemImage: "house"), MDNavigationDestination(NavTab.casa, title: "b", systemImage: "person.2")]
        _ = MDNavigationContainer(selection: .constant(NavTab.mural), destinations: d) { tab in Text(verbatim: "\(tab)") }
        _ = MDNavigationBar(selection: .constant(NavTab.casa), destinations: d)
        _ = MDNavigationRail(selection: .constant(NavTab.casa), destinations: d)
        _ = MDTopAppBar(title: "x", isScrolled: true) { Image(systemName: "xmark") } trailing: { Image(systemName: "plus") }
        _ = MDTopAppBar(title: "x")
    }
}
```

- [ ] **Step 2: Rodar e ver falhar** — `cd desing-system && swift test --filter NavigationTests` → FAIL, `cannot find 'MDNavigationLayout'`.
- [ ] **Step 3: Implementar** os cinco arquivos.
- [ ] **Step 4: Rodar e ver passar** — mesmo comando → `passed`.
- [ ] **Step 5: Verificação do pacote** (o build de iOS é o que compila o ramo `#if os(iOS)` do tamanho de classe).
- [ ] **Step 6: Commit**

```bash
git add desing-system/Sources/MaterialDesign/Components/Navigation desing-system/Tests/MaterialDesignTests/NavigationTests.swift
git commit -F- <<'EOF'
feat(design-system): barra e trilho de navegação, barra superior e contêiner adaptável

Em linguagem simples: o novo visual ganha a barra de abas do Material embaixo no celular e a coluna de abas na lateral no Mac e no iPad largo, com atalhos de teclado, e trocar de aba não recarrega nem perde a posição da tela.

MDNavigationBar (64, indicador 56×32), MDNavigationRail (96), MDTopAppBar (64, surface e
surfaceContainer com nível 2 ao rolar), MDNavigationContainer com todos os destinos vivos num
ZStack e regra barra × trilho por classe de tamanho e plataforma; ⌘1…⌘9.
EOF
```

---

### Task 12: Retorno — progresso circular e esqueleto de carregamento

**Depende de:** Tasks 5 e 6. **Paralelo:** grupo `componentes`.

**Files:**
- Create: `desing-system/Sources/MaterialDesign/Components/Feedback/MDCircularProgress.swift` (origem `_md-comp-progress-indicator.scss:38,40,46,48`, `_md-comp-progress-indicator-circular.scss:19,25,43,45`)
- Create: `desing-system/Sources/MaterialDesign/Components/Feedback/MDSkeleton.swift`
- Test: `desing-system/Tests/MaterialDesignTests/FeedbackTests.swift`

**Interfaces:**
- Consumes: `MDRoleStyle`, `MDColorRole`, `MDDuration`, `MDEasing`, `MDMotionSpec`, `MDCorner`, `MDRoundedShape`.
- Produces:
  - `public enum MDCircularProgressMetrics { public static let size: CGFloat = 40, thickness = 4, trackGap = 4; public static let indicator: MDColorRole = .primary, track: MDColorRole = .secondaryContainer; public static let indeterminateSweep: Double = 0.25; public static let rotationPeriod: MDDuration = .extraLong4 }` (`indeterminateSweep` e `rotationPeriod` não têm token: decisão desta tarefa).
  - `public struct MDProgressSegments: Equatable, Sendable { public let indicator: ClosedRange<Double>?; public let track: ClosedRange<Double>? }`; `public enum MDCircularProgressGeometry { public static func gapFraction(size: CGFloat, thickness: CGFloat, gap: CGFloat) -> Double /* (gap + thickness) / (π × (size − thickness)), pontas redondas */; public static func segments(fraction: Double, size: CGFloat = 40, thickness: CGFloat = 4, gap: CGFloat = 4) -> MDProgressSegments }` — fração presa em 0…1 e `NaN` → 0; 0 → (nil, 0…1); 1 → (0…1, nil); senão indicador 0…f e trilha (f+g)…(1−g) se f+g < 1−g, senão nil.
  - `public struct MDCircularProgressStyle: ProgressViewStyle { public let indicator: MDColorRole; public init(indicator: MDColorRole = .primary) }`; `extension ProgressViewStyle where Self == MDCircularProgressStyle { public static var mdCircular: MDCircularProgressStyle; public static func mdCircular(indicator: MDColorRole) -> MDCircularProgressStyle }` (o papel do arco entrou na revisão final, para o indicador aparecer sobre fundo que não é superfície) — determinado desenha `segments`; indeterminado gira um arco de `indeterminateSweep` a cada `rotationPeriod` (linear); com "Reduzir movimento" o arco fica parado e esmaece entre 1 e 0,38 a cada `extraLong4`. Acessibilidade vem do `ProgressView`.
  - `public enum MDSkeleton { public static let fill: MDColorRole = .surfaceContainerHighest; public static let pulseOpacities: (from: Double, to: Double) = (1.0, 0.5); public static let pulse: MDMotionSpec /* extraLong4 + standard */; public static func pulse(reduceMotion: Bool) -> MDMotionSpec? /* reduce → nil, pulso parado */ }` (valores de pulso: decisão desta tarefa sobre os tokens de movimento; o Material não tem token de esqueleto).
  - `extension View { public func mdSkeleton(isActive: Bool) -> some View }` — ativo: `.redacted(reason: .placeholder)` (os blocos de texto e imagem têm o cinza de placeholder do sistema, não `MDSkeleton.fill`: o SwiftUI desenha o placeholder com ~16% de opacidade do primeiro plano, e tingir com `surfaceContainerHighest` o deixa quase invisível; só `MDSkeletonBlock` usa `MDSkeleton.fill`; limitação a registrar no README da Task 13), pulso de opacidade, `.accessibilityHidden(true)` (o app põe o rótulo de "carregando" na região); inativo: conteúdo intacto. `public struct MDSkeletonBlock: View { public init(width: CGFloat? = nil, height: CGFloat, corner: MDCorner = .small) }`.

- [ ] **Step 1: Escrever o teste que falha**

```swift
import Testing
import SwiftUI
@testable import MaterialDesign

func close(_ a: ClosedRange<Double>?, _ b: ClosedRange<Double>?) -> Bool {
    switch (a, b) {
    case (nil, nil): true
    case let (x?, y?): abs(x.lowerBound - y.lowerBound) < 1e-6 && abs(x.upperBound - y.upperBound) < 1e-6
    default: false
    }
}

@Suite struct FeedbackTests {
    @Test func circularMetrics() {
        #expect(MDCircularProgressMetrics.size == 40 && MDCircularProgressMetrics.thickness == 4 && MDCircularProgressMetrics.trackGap == 4)
        #expect(MDCircularProgressMetrics.indicator == .primary && MDCircularProgressMetrics.track == .secondaryContainer)
        #expect(MDCircularProgressMetrics.indeterminateSweep == 0.25 && MDCircularProgressMetrics.rotationPeriod == .extraLong4)
    }
    @Test func gapFractionAccountsForRoundCaps() {
        #expect(abs(MDCircularProgressGeometry.gapFraction(size: 40, thickness: 4, gap: 4) - 0.0707355) < 1e-6)
    }
    @Test func segmentsAtKeyFractions() {
        let g = MDCircularProgressGeometry.gapFraction(size: 40, thickness: 4, gap: 4)
        let zero = MDCircularProgressGeometry.segments(fraction: 0)
        #expect(zero.indicator == nil && close(zero.track, 0...1))
        let full = MDCircularProgressGeometry.segments(fraction: 1)
        #expect(close(full.indicator, 0...1) && full.track == nil)
        let half = MDCircularProgressGeometry.segments(fraction: 0.5)
        #expect(close(half.indicator, 0...0.5) && close(half.track, (0.5 + g)...(1 - g)))
        let almost = MDCircularProgressGeometry.segments(fraction: 0.95)
        #expect(close(almost.indicator, 0...0.95) && almost.track == nil)
    }
    @Test func fractionIsClamped() {   // Review Focus 3
        #expect(MDCircularProgressGeometry.segments(fraction: -0.2) == MDCircularProgressGeometry.segments(fraction: 0))
        #expect(MDCircularProgressGeometry.segments(fraction: 1.7) == MDCircularProgressGeometry.segments(fraction: 1))
        #expect(MDCircularProgressGeometry.segments(fraction: .nan) == MDCircularProgressGeometry.segments(fraction: 0))
    }
    @Test func skeletonTokens() {
        #expect(MDSkeleton.fill == .surfaceContainerHighest)
        #expect(MDSkeleton.pulseOpacities.from == 1.0 && MDSkeleton.pulseOpacities.to == 0.5)
        #expect(MDSkeleton.pulse == MDMotionSpec(duration: .extraLong4, easing: .standard))
        #expect(MDSkeleton.pulse(reduceMotion: true) == nil && MDSkeleton.pulse(reduceMotion: false) == MDSkeleton.pulse)
    }
    @MainActor @Test func feedbackViewsBuild() {
        _ = ProgressView().progressViewStyle(.mdCircular)
        _ = ProgressView(value: 0.4).progressViewStyle(.mdCircular)
        _ = Text(verbatim: "x").mdSkeleton(isActive: true)
        _ = MDSkeletonBlock(height: 16)
    }
}
```

- [ ] **Step 2: Rodar e ver falhar** — `cd desing-system && swift test --filter FeedbackTests` → FAIL, `cannot find 'MDCircularProgressMetrics'`.
- [ ] **Step 3: Implementar** os dois arquivos (arcos com `trim(from:to:)`, `lineCap: .round`, começando no topo).
- [ ] **Step 4: Rodar e ver passar** — mesmo comando → `passed`.
- [ ] **Step 5: Verificação do pacote.**
- [ ] **Step 6: Commit**

```bash
git add desing-system/Sources/MaterialDesign/Components/Feedback desing-system/Tests/MaterialDesignTests/FeedbackTests.swift
git commit -F- <<'EOF'
feat(design-system): indicador de progresso circular e esqueleto de carregamento

Em linguagem simples: o novo visual ganha o círculo de carregamento do Material e os blocos cinzentos que ocupam o lugar do conteúdo enquanto ele chega, ambos parados para quem pede menos movimento.

MDCircularProgressStyle (40, traço 4, folga 4, primary sobre secondaryContainer, fração presa
em 0…1) e mdSkeleton(isActive:) com pulso de opacidade que some com Reduzir movimento.
EOF
```

---

### Task 13: Catálogo de depuração e documentação final

**Depende de:** Tasks 8 a 12. **Paralelo:** não.

**Files:**
- Create: `desing-system/Sources/MaterialDesign/Catalog/MDCatalogView.swift` (todo o arquivo dentro de `#if DEBUG`)
- Modify: `desing-system/README.md` (acrescenta `## Componentes`, `## Catálogo de depuração` e `## Desvios deliberados`)
- Test: `desing-system/Tests/MaterialDesignTests/CatalogTests.swift`

**Interfaces:**
- Consumes: toda a superfície pública das Tasks 2 a 12.
- Produces (só em `DEBUG`):
  - `public enum MDCatalogVariant: String, CaseIterable, Sendable { case blueLight, blueDark, pinkLight, pinkDark; public var theme: MDTheme; public var colorScheme: ColorScheme }`.
  - `public enum MDCatalogSection: String, CaseIterable, Sendable { case colors, typography, shape, spacing, elevation, motion, actions, containers, input, navigation, feedback }`.
  - `public struct MDCatalogView: View { public init() }` — no topo, uma alternância de alto contraste (escreve `mdHighContrastOverride`); para cada seção, quatro painéis, um por `MDCatalogVariant`, cada um com `.environment(\.mdTheme, …)`, `.environment(\.colorScheme, …)` e `mdBackground()`. Cores: os 34 papéis com nome e hex resolvido; tipografia: os 15 estilos com o nome; forma, espaço, elevação e movimento: amostras com o nome do token; componentes: cada variante e estado (inclusive desabilitado com `.disabled(true)`, alternâncias ligadas e desligadas, campo com erro, chip estático, segmentado, barra, trilho, barra superior com e sem rolagem, FAB, progresso determinado e indeterminado, esqueleto). Os textos são nomes de token (exceção do desenho). Um `#Preview` com a tela.

- [ ] **Step 1: Escrever o teste que falha**

```swift
#if DEBUG
import Testing
import SwiftUI
@testable import MaterialDesign

@Suite struct CatalogTests {
    @Test func fourVariantsCoverBothThemesInLightAndDark() {
        let pairs = MDCatalogVariant.allCases.map { "\($0.theme)-\($0.colorScheme == .dark)" }
        #expect(Set(pairs) == ["blue-false", "blue-true", "pink-false", "pink-true"])
    }
    @Test func sectionsCoverTokensAndEveryComponentGroup() {
        #expect(MDCatalogSection.allCases == [.colors, .typography, .shape, .spacing, .elevation, .motion,
                                             .actions, .containers, .input, .navigation, .feedback])
    }
    @MainActor @Test func catalogBuilds() { _ = MDCatalogView() }
}
#endif
```

- [ ] **Step 2: Rodar e ver falhar** — `cd desing-system && swift test --filter CatalogTests` → FAIL, `cannot find 'MDCatalogVariant'`.
- [ ] **Step 3: Implementar** `MDCatalogView.swift`.
- [ ] **Step 4: Rodar e ver passar** — mesmo comando → `passed`.
- [ ] **Step 5: Completar o `README.md`**: `## Componentes` (tabela grupo → tipos públicos e o uso básico de cada um, com um exemplo de `.foregroundStyle(.md(.onSurface))`, `.buttonStyle(.md(.filled))` e `mdTypography`); `## Catálogo de depuração` (`MDCatalogView()` só existe em build Debug; o Plano B abre pela tela da Casa); `## Desvios deliberados` (contorno `outline` em controle; sombra ambiente única por nível; tracking 0 e fonte do sistema; alturas como mínimo; sem ripple e sem comportamentos Expressive; alvo de 36 no Mac; folhas com alça do sistema; `emphasized` = `standard`; estilo de texto da Apple que rege cada escala; valores sem token com a origem: espaço do cartão 16, recuo do título da barra 16, arco e período do progresso, pulso do esqueleto).
- [ ] **Step 6: Verificação final do pacote**

Rode a Verificação do pacote e, além dela:

```bash
cd desing-system
swift build -c release 2>&1 | tail -1                      # o catálogo some em Release sem quebrar nada
grep -rnE 'onTapGesture|(ultraThin|thin|regular|thick|ultraThick)Material|: Material\b|Material\(' Sources; echo "fim1"
grep -rn 'Text("' Sources | grep -v '^Sources/MaterialDesign/Catalog/'; echo "fim2"
grep -rnE 'system\(size' Sources | grep -v 'Tokens/MDTypography.swift'; echo "fim3"
cd .. && git diff --stat main -- client backend Shared; echo "fim4"
```
Expected: `Build complete!`; cada `grep` imprime só a sua linha `fimN`; o `git diff` não lista nada antes de `fim4`.

- [ ] **Step 7: Commit**

```bash
git add desing-system/Sources/MaterialDesign/Catalog desing-system/Tests/MaterialDesignTests/CatalogTests.swift desing-system/README.md
git commit -F- <<'EOF'
feat(design-system): catálogo de depuração e documentação do pacote

Em linguagem simples: existe agora uma tela de conferência, só nas versões de teste do app, que mostra todas as cores, letras e peças do novo visual nos temas azul e rosa, claro e escuro, e o guia do pacote explica como usar cada peça e onde o desenho se afasta do Material de propósito.

MDCatalogView (#if DEBUG) com quatro painéis por seção e alternância de alto contraste; README
com componentes, catálogo e desvios deliberados; conferência final por grep (sem gesto solto,
sem material translúcido, sem texto fora do catálogo, sem tamanho de fonte fixo).
EOF
```

---

## Cobertura do desenho

| Item do desenho | Task |
|---|---|
| Pasta `desing-system`, módulo `MaterialDesign`, prefixo `MD`, Swift 6, iOS 18/macOS 26, sem dependências, `NOTICE` e README | 1, 13 |
| Papéis de cor completos, claro/escuro/alto contraste, sementes, variante fidelity, constantes geradas fora do repositório, contraste 4,5/7/3 | 2, 3 |
| Papéis como estilo que se resolve pelo ambiente; tema padrão azul; troca de tema sem cada tela ler o tema | 6 (a linha "Tema deste aparelho" e o armazenamento são do Plano B) |
| Superfícies opacas e elevação 0/1/3/6/8/12 com uma sombra na forma de fundo | 5, 7, 9, 11 |
| 15 estilos sobre a fonte do sistema com Dynamic Type, tracking 0, alturas como mínimo | 4, 8–12 |
| Forma, espaço, alvo 48/36, camada de estado sem ripple, desabilitado visível, movimento com Reduzir movimento | 5, 7 |
| Componentes: ações, contêineres, entrada, navegação, retorno | 8, 9, 10, 11, 12 |
| Catálogo de depuração nos dois esquemas, claro e escuro | 13 |
| Nenhum texto visível no pacote; `Button` em todo interativo; selecionado e cabeçalho com traços | Global Constraints, 8–13 |
