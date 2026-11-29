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
