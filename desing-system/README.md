# MaterialDesign

Design system Material 3 em SwiftUI para iOS 18 e macOS 26, no módulo `MaterialDesign` (pasta `desing-system`), usado pelo app FridgeMagnet.

## Origem

Os valores de token vêm do `material-components/material-web` (commit `875a8b6b8827de2efdd51fc0c387c90b9954404a`) e as constantes de cor foram calculadas com a `material-color-utilities` (commit `0f07b68759989d4e065b806229daba6ad000695d`). A atribuição completa e a licença Apache 2.0 estão no arquivo `NOTICE`.

## Como testar

Rode os três comandos a partir da raiz do repositório, antes de qualquer commit.

1. Testes do pacote. A última linha deve ser `Test run with N tests in M suites passed`, sem falha.

   ```bash
   cd desing-system && swift test
   ```

2. Compilação limpa, sem aviso nem erro. Nenhuma linha deve aparecer antes de `fim: 1`.

   ```bash
   cd desing-system && swift package clean && swift build 2>&1 | grep -E '\.swift:[0-9]+:[0-9]+: (warning|error)'; echo "fim: $?"
   ```

3. Compilação para iOS. Só `** BUILD SUCCEEDED **` deve aparecer.

   ```bash
   cd desing-system && xcodebuild -scheme MaterialDesign -destination 'generic/platform=iOS Simulator' build 2>&1 | grep -E '\.swift:[0-9]+:[0-9]+: (warning|error)|BUILD (SUCCEEDED|FAILED)'
   ```

## Regras do pacote

- **Sem texto visível.** Títulos, rótulos e textos de acessibilidade entram como parâmetro `String`. A única exceção é `MDCatalogView` (`#if DEBUG`), que mostra nomes de token.
- **Interação sobre `Button`.** Todo componente interativo é feito sobre `Button` (ou `Toggle`/`Picker`), nunca sobre `onTapGesture`. Seleção usa `.accessibilityAddTraits(.isSelected)`; título de barra e de folha usa `.isHeader`.
- **Sem material translúcido.** Nada de `Material`, `.ultraThinMaterial`, `.regularMaterial` nem `.thickMaterial`: as superfícies são opacas, definidas por papel de cor.
- **Tipografia sem tamanho fixo.** `Font.system(size:weight:)` só aparece dentro do modificador `mdTypography`, com o tamanho vindo de `@ScaledMetric`. Espaçamento entre letras 0, o da fonte do sistema.
- **Alturas são mínimos.** As alturas de componente (32, 40, 56, 64, 72, 88) são `frame(minHeight:)`, nunca altura fixa de contêiner com texto.
- **Alvo de toque.** Mínimo de 48 no iOS e iPadOS e de 36 no macOS; o desenho não muda, só a área tocável.
- **Movimento reduzido.** Toda animação passa por `MDMotionSpec.resolved(_:reduceMotion:)` ou `mdAnimation(_:value:)` e vira troca instantânea (ou esmaecimento, onde o plano disser) quando "Reduzir movimento" está ligado.
- **Desvio deliberado de contorno.** O contorno de controle interativo (botão outlined, botão de ícone outlined, chips interativos, campo outlined, segmentado) usa o papel `outline`, não `outline-variant`, para cumprir o mínimo de 3:1 do desenho (`outline-variant` dá 1,62:1 no baseline). `outline-variant` fica só para divisor, cartão outlined e chip estático. O contorno desabilitado de qualquer controle é `onSurface` a 0,12.

## Cores geradas

`Sources/MaterialDesign/Color/MDColorScheme+Generated.swift` é gerado: 8 esquemas (azul e rosa; claro e escuro; contraste padrão e "Aumentar contraste") com os 34 papéis de cor cada, como inteiros `0xRRGGBB`. `MDColorScheme.resolve(theme:dark:highContrast:)` escolhe um deles. Não edite os valores à mão: regenere.

Parâmetros:

- Biblioteca `material-foundation/material-color-utilities`, commit `0f07b68759989d4e065b806229daba6ad000695d`, implementação Swift (`swift/Sources/MaterialColorUtilities`), compilada em modo Swift 5.
- Variante fidelity (`SchemeFidelity`), especificação de cor de 2021 (a única que a implementação Swift tem).
- Nível de contraste 0,0 (padrão) e 1,0 ("Aumentar contraste"), claro e escuro.
- Sementes: azul `#0D47A1` e rosa `#E91E63` (as de `MDTheme.seed`).

O que a variante fidelity garante no contêiner primário (contraste padrão): o matiz da semente, a saturação dela até onde o sRGB permite, e o tom (claridade L*) dela, salvo quando esse tom cai entre 50 e 59, faixa que a biblioteca evita para cor de fundo. A semente azul tem tom 32, e o contêiner primário é a própria semente (`0x0D47A1`) no claro e no escuro. A semente rosa tem tom 50,9: o contêiner vai a tom 49 no claro (`0xE2165F`) e a 60 no escuro (`0xFF4E7C`), com o mesmo matiz. No alto contraste, a biblioteca escurece ou clareia o contêiner para atingir o contraste pedido.

### Como regenerar

Nada da biblioteca entra neste repositório. Ela é baixada, auditada, compilada e executada numa pasta descartável fora dele, e a pasta é apagada no fim. Variáveis de shell não passam de uma chamada para outra: comece cada passo com `REPO="<raiz do repositório>"; GEN="<pasta descartável>"`.

1. Baixar a biblioteca no commit fixado:

   ```bash
   REPO="$(git rev-parse --show-toplevel)"
   GEN="$(mktemp -d)"
   git init -q "$GEN/mcu"
   git -C "$GEN/mcu" fetch -q --depth 1 https://github.com/material-foundation/material-color-utilities.git 0f07b68759989d4e065b806229daba6ad000695d
   git -C "$GEN/mcu" checkout -q FETCH_HEAD
   git -C "$GEN/mcu" rev-parse HEAD   # deve imprimir 0f07b68759989d4e065b806229daba6ad000695d
   ```

2. Auditar os fontes antes de compilar. A primeira linha deve imprimir só `import Foundation`; a segunda, só `fim`. Qualquer outra saída: pare e não compile.

   ```bash
   grep -rhoE '^[[:space:]]*import +[A-Za-z_]+' "$GEN/mcu/swift/Sources" | sed 's/^[[:space:]]*//' | sort -u
   grep -rnwE 'Process|URLSession|FileManager|dlopen|NSTask|posix_spawn|popen' "$GEN/mcu/swift/Sources"; grep -rn 'system(' "$GEN/mcu/swift/Sources"; echo "fim"
   ```

3. Montar o gerador na pasta descartável (o `Package.swift` da biblioteca não é usado).

   `$GEN/Package.swift`:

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

   `$GEN/Sources/GerarCores/main.swift`:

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

4. Gerar o arquivo. O comando roda na pasta descartável e grava a saída direto no arquivo do pacote: 8 blocos `static let … = MDColorScheme(` com 34 linhas `papel: 0xRRGGBB` cada.

   ```bash
   cd "$GEN" && swift run -c release GerarCores > "$REPO/desing-system/Sources/MaterialDesign/Color/MDColorScheme+Generated.swift"
   ```

5. Apagar a pasta descartável e rodar os testes do pacote (seção "Como testar"). A matriz de contraste confere 4,5:1 para texto e pares "on" (7:1 no alto contraste) e 3:1 para o contorno de controle; se algum par falhar, não afrouxe a meta nem edite constante à mão.

   ```bash
   rm -rf "$GEN"
   ```

Trocar de variante (por exemplo, de fidelity para tonal spot) ou de semente custa mudar o `main.swift`, regenerar e ajustar o teste `seedTonesExplainThePrimaryContainers`, que fixa de propósito o que vale para as sementes de hoje (a azul fora da faixa de tom 50 a 59 e igual ao contêiner; a rosa dentro da faixa). O resto do pacote lê os papéis e não muda. O teste `fidelityKeepsSeedFamilyInPrimaryContainer` já aceita qualquer semente: se o tom dela cair entre 50 e 59, ele espera o ajuste para 49 ou 60. Regenerar é rodar de novo código de terceiros: só com autorização do Joel.

## Componentes

Todo texto, rótulo e texto de acessibilidade entra como parâmetro `String`: o pacote não cria texto visível. Cor vem sempre de um papel do Material (`MDRoleStyle`), nunca de uma constante solta.

| Grupo | Tipos públicos | Uso básico |
|---|---|---|
| Cor e tema | `MDColorRole`, `MDColorScheme`, `MDTheme`, `MDRoleStyle`, `MDContrast` | `.foregroundStyle(.md(.onSurface))`, `.mdTheme(.blue)` na raiz, `.mdBackground()` |
| Tipografia | `MDTypeRole`, `MDTypeStyle`, `MDFontWeight` | `Text(titulo).mdTypography(.titleLarge)` |
| Forma, espaço, sombra, movimento, toque | `MDCorner`, `MDRoundedShape`, `MDSpacing`, `MDElevation`, `MDDuration`, `MDEasing`, `MDMotionSpec`, `MDTouchTarget` | `MDRoundedShape(.medium)`, `.mdShadow(.level1)`, `.mdAnimation(.indicator, value: x)`, `.mdTouchTarget()` |
| Estado | `MDStateLayer`, `MDInteractionState`, `MDComponentColors`, `MDInteractiveSurface` | base dos controles; use direto só para criar um controle novo |
| Ações | `MDButtonStyle`, `MDButtonLabel`, `MDIconButton`, `MDIconButtonStyle`, `MDFAB`, `MDExtendedFAB` | `Button { } label: { MDButtonLabel(title: t) }.buttonStyle(.md(.filled))` |
| Contêineres | `MDCard`, `MDListItem`, `MDDivider`, `MDSheetHeader` | `MDCard(.filled) { ... }`, `.sheet { ... .mdSheetStyle() }` |
| Entrada | `MDTextField`, `MDChip`, `MDInputChip`, `MDStaticChip`, `MDChipFlow`, `MDSegmentedButton` | `MDTextField(text: $t, placeholder: p, label: l)`, `MDChip(t, kind: .filter, isSelected: s) { }` |
| Navegação | `MDNavigationDestination`, `MDNavigationBar`, `MDNavigationRail`, `MDNavigationContainer`, `MDTopAppBar` | `MDNavigationContainer(selection: $s, destinations: d) { id in ... }` |
| Retorno | `MDCircularProgressStyle`, `MDSkeletonBlock`, `.mdSkeleton(isActive:)` | `ProgressView().progressViewStyle(.mdCircular)` (ou `.mdCircular(indicator: .inverseOnSurface)` sobre um fundo fora do esquema, como o botão preto e branco da Apple), `lista.mdSkeleton(isActive: carregando)` |

Exemplos de uso:

```swift
import MaterialDesign

struct Exemplo: View {
    var body: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s16) {
            Text(titulo)
                .mdTypography(.titleLarge)
                .foregroundStyle(.md(.onSurface))
            Button { salvar() } label: { MDButtonLabel(title: rotulo, systemImage: "checkmark") }
                .buttonStyle(.md(.filled))
        }
        .mdBackground()
        .mdTheme(.blue)
    }
}
```

`.tint(.md(...))` não compila (o parâmetro é opcional): use `.tint(MDRoleStyle(.primary))`, ou `.mdTheme(_:)`, que já faz isso.

## Catálogo de depuração

`MDCatalogView()` mostra todos os tokens e componentes, em quatro painéis por seção (azul e rosa, claro e escuro), com uma alternância de alto contraste no topo. O tipo só existe em build Debug (`#if DEBUG`) e some em Release; o `#Preview` do arquivo abre a tela no Xcode. O Plano B abre o catálogo pela tela da Casa. Os textos do catálogo são nomes de token, a única exceção à regra de que o pacote não cria texto visível. O catálogo não inclui o `MDNavigationContainer`, que depende da largura da tela inteira; ele se confere no app.

## Desvios deliberados

O pacote segue o Material 3 e se afasta dele nestes pontos, de propósito:

- **Contorno de controle em `outline`**, não em `outline-variant`, para cumprir 3:1 de contraste (ver "Regras do pacote").
- **Uma sombra por nível de elevação**: a ambiente do par do Material (opacidade 0,15), porque o SwiftUI não tem espalhamento e a ambiente é a que cresce a cada nível.
- **Tracking 0 e fonte do sistema**: a escala é a do Material (tamanho, altura de linha e peso) sobre a fonte do sistema, sem espaçamento entre letras próprio.
- **Alturas são mínimos** (`minHeight`), para a letra grande nunca cortar texto.
- **Sem ripple e sem comportamentos Expressive**: só a camada de estado; sem molas, sem troca de forma ao pressionar, sem progresso ondulado.
- **Alvo de toque de 36 no Mac** (48 no iOS e iPadOS); o desenho não muda, só a área tocável.
- **Folhas com a alça do sistema**: `mdSheetStyle()` usa o indicador de arraste do sistema, e onde o sistema impuser vidro ou raio próprio, vale o do sistema.
- **`emphasized` = `standard`**: a curva emphasized repete a standard, como a aproximação da web.
- **Estilo de texto da Apple que rege cada escala**: o Material não define como o tamanho cresce com a letra grande; a escolha de `Font.TextStyle` por papel é decisão deste pacote (`MDTypeRole.style.textStyle`).
- **Valores sem token, com a origem**: espaço interno do cartão 16 e distância entre cartões 8 (Material Components Android, `docs/components/Card.md`); recuo do título da barra superior sem ícone 16 (`MDSpacing.s16`, decisão do pacote); arco do progresso indeterminado (um quarto da volta) e período de uma volta (`extraLong4`), decisão do pacote; pulso do esqueleto (opacidade de 1,0 a 0,5, `extraLong4` com a curva standard), decisão do pacote, já que o Material não tem esqueleto.
- **Esqueleto com o cinza de placeholder do sistema.** `.mdSkeleton(isActive:)` usa `.redacted(reason: .placeholder)`, e o SwiftUI desenha o placeholder com cerca de 16% de opacidade do estilo de primeiro plano. Os blocos de texto e de imagem feitos por ele ficam, portanto, com o cinza do sistema e não com `MDSkeleton.fill` (`surfaceContainerHighest`): tingir o conteúdo com esse papel, que já é claro, o deixaria quase invisível sobre a superfície. Só `MDSkeletonBlock` usa `MDSkeleton.fill`; use-o onde a cor do papel importar.
- **Barra de navegação sem sombra.** O token da barra pede elevação de nível 2; o pacote não a desenha, porque o desenho reserva sombra ao botão flutuante, ao cartão elevated e à barra superior ao rolar. A barra se distingue da tela pelo contêiner `surfaceContainer`.
- **Rótulo do `ProgressView` ignorado.** `MDCircularProgressStyle` desenha só o círculo; o texto do rótulo do `ProgressView` não aparece. O valor e o rótulo continuam indo para a acessibilidade, que vem do próprio `ProgressView`. O indicador usa `primary`; para outro fundo, `.mdCircular(indicator:)` troca o papel do arco.
- **Contorno desabilitado do botão de ícone outlined.** Desligado e desabilitado, o contorno é `onSurface` a 0,12, abaixo do 3:1 que o contorno ativo cumpre (controle desabilitado é isento do critério de contraste de componente da WCAG). Ligado e desabilitado, o contêiner `inverseSurface` vira `onSurface` a 0,10, sem contorno.
- **Campo de texto: altura de 56 fixa na vertical.** O campo só cresce com `axis: .vertical` (mais linhas) e nunca ocupa a altura que recebe do contêiner; fora de `ScrollView` ele continua com a altura do desenho.
