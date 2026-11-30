# Design system Material Design 3 — desenho

> Spec de 29/11/2026. O Joel pediu uma pasta `desing-system` na raiz com o design system do
> Material Design (apontando https://github.com/material-components), aplicado depois ao que já
> está entregue. Ele dispensou as perguntas e deixou o desenho com o Claude: **toda decisão abaixo
> marcada "decisão do Claude" é escolha do Claude, não algo que o Joel respondeu.** A base factual
> é um reconhecimento de 8 levantamentos com conferência independente, guardado no backup local
> (`.backup/material-recon-2026-11-29/`).

## Intenção

O app deixa o visual próprio "vidro translúcido da Apple" e passa a seguir o Material Design 3:
cores por papéis gerados de uma cor-semente, superfícies tonais opacas com elevação, escala
tipográfica, formas e componentes do Material. O design system vira um pacote Swift reutilizável,
separado do app, para que as próximas fases (Agenda em diante) já nasçam nele.

## Fatos que moldam o desenho (conferidos na fonte)

- A organização `material-components` não tem nada instalável num app SwiftUI para iOS e macOS.
  O único repositório Apple (`material-components-ios`) é Objective-C/UIKit, só iOS, só CocoaPods,
  arquivado, e o próprio README manda seguir a Apple. Não existe biblioteca oficial do Google de
  Material 3 para SwiftUI.
- O que a organização oferece e serve é a **especificação**: os tokens do Material 3 em
  `material-web/tokens` (Apache-2.0). "Implementar o design system" significa, portanto, escrever
  em SwiftUI um design system próprio que segue essa especificação.
- Há duas gerações de tokens no repositório: a de 2023 (v0.192) e a corrente (34.0.21, que inclui
  o Material 3 Expressive e já está em produção no Android estável).
- O código Swift oficial de cor (`material-foundation/material-color-utilities`, pasta `swift/`)
  não entra como dependência por URL (manifesto fora da raiz, sem tags) e só compila no modo
  Swift 5.
- O design system atual são dois arquivos dentro do app (1.191 linhas, tipos internos), sem
  catálogo de assets, sem cor de marca (o destaque é o do sistema), sem sombra, com superfícies de
  material translúcido. `FMCopy` (130 textos em pt-BR) mora no arquivo de tema, e vários
  componentes dependem de tipos do pacote `Shared` e do MapKit.
- As telas têm cerca de 190 pontos de troca (99 controles nativos, 49 usos de componente próprio,
  75 estilos soltos) e 262 referências a tokens.
- Um pacote local com pasta `desing-system` e módulo de outro nome funciona: foi conferido com um
  pacote e um app descartáveis (build e testes no macOS, compilação para iOS Simulator).

## Objetivos

1. Pasta `desing-system/` na raiz: pacote SwiftPM local, módulo `MaterialDesign`, com os tokens e
   os componentes do Material 3 que o app usa, testado e documentado.
2. Todas as telas entregues (login, criar/entrar na casa, casa e membros, convite, primer de
   notificação, mural, detalhe, compose, folhas de seleção, arquivados) passam a usar o pacote.
3. Nenhuma mudança de comportamento, de contrato com o backend ou de texto. Só aparência e
   estrutura de apresentação.
4. As suítes continuam verdes: backend intocado; cliente com os testes atualizados onde fixavam
   valores do design system antigo.

## Fora de escopo

- Corrigir achados do code review (vem em seguida, em planos próprios).
- Fase 9 completa: escolher o tema automaticamente pelo gênero (THEME-01) continua na Fase 9.
- Comportamentos do Expressive: molas, mudança de forma ao pressionar, progresso ondulado.
- Componentes que o app não usa hoje: snackbar, diálogo próprio, date/time picker do Material,
  search, tooltip, side sheet, carrossel multi-browse, switch, checkbox, radio, selo de contagem
  e progresso linear. Entram quando uma fase precisar deles.
- Teste automático de interface (auditoria de acessibilidade por XCUITest): o projeto não tem
  alvo de teste de interface, e criar um é trabalho à parte.
- Embutir fontes ou ícones de terceiros; qualquer dependência nova.

## Anti-objetivos (fariam o trabalho falhar mesmo "funcionando")

- Perder Dynamic Type, VoiceOver ou a regra de que cor nunca é o único sinal.
- Mover decisão de autorização para o cliente: o design system só desenha; quem vê cada ação
  continua vindo dos sinais do servidor.
- O pacote depender do app, do `Shared` ou do backend; ou o backend depender do pacote.
- Trocar o botão "Iniciar sessão com a Apple" por um botão Material (regra da loja).

## Decisões de desenho

Todas são **decisão do Claude**, salvo indicação.

### Pasta, pacote e nomes

- **Pasta `desing-system/`, com a grafia do pedido** (o Joel escreveu assim duas vezes). Se for
  erro de digitação, renomear depois custa uma linha no `client/project.yml` e um `git mv`.
- Módulo `MaterialDesign`, prefixo `MD` em todos os tipos públicos. Swift 6, iOS 18 e macOS 26,
  sem dependências.
- O pacote contém só o genérico: tokens, tema, componentes. Ficam **no app**
  (`client/FridgeMagnet/DesignSystem/`): `FMCopy`, em arquivo próprio, e os componentes
  compostos que recebem dados do app (barra de reações, linha de comentário, chips de menção,
  carrossel de fotos, prévia de localização, selos), reescritos sobre o pacote.
- A fachada antiga de tokens (`FMSpacing`, `FMTypography`, `FMColor`, `FMLayout`) é removida; as
  telas passam a usar os tokens `MD` diretamente. As medidas que são do app e não do Material
  (folha do compose no Mac, convite de foto, prévia de mapa, miniatura, linha de membro) vão para
  um `FMAppMetrics` no app, e os testes de design do app passam a fixar só essas.
- **Nenhum texto visível nasce dentro do pacote.** Rótulos e textos de acessibilidade entram por
  parâmetro, e o app os passa a partir de `FMCopy`. A única exceção é o catálogo de depuração.

### Geração do Material

- **Material 3, tokens da geração 34.0.21** de `material-web` (a corrente), para os tokens de
  sistema e as medidas de componente, no commit `875a8b6b` do repositório. O arquivo de cada
  token registra a origem (repositório, commit, arquivo). Os comportamentos do Expressive ficam
  de fora.
- Onde a geração traz dois conjuntos de medidas para o mesmo componente, vale o conjunto novo:
  barra de navegação de 64 com itens verticais (`nav-bar`), trilho recolhido de 96 (`nav-rail`),
  botão de altura 40 com forma redonda fixa (`button-small`), FAB de 56 e FAB estendido. O botão
  segmentado tem os mesmos valores nas duas gerações.

### Cor

- Papéis de cor do Material 3 completos (primary, secondary, tertiary, error e seus pares "on" e
  "container"; superfícies e os cinco contêineres; outline; inverse; scrim; shadow), claro e
  escuro, mais as variantes de **alto contraste** ligadas ao ajuste "Aumentar contraste".
- **Dois esquemas, das cores que o Joel já tinha escolhido para o tema** (rosa e azul-escuro):
  semente rosa `#E91E63` e semente azul-escuro `#0D47A1`. As sementes são escolha do Claude: o
  Joel tinha dito "rosa" e "azul-escuro", sem valores.
- **Variante "fidelity"**, e não "tonal spot". A "tonal spot" rebaixa a saturação de qualquer
  semente e deixaria o rosa apagado e o azul-escuro num azul médio; a "fidelity" mantém o matiz e,
  até onde o sRGB permite, o croma da semente na paleta primária e no contêiner primário. O tom (L\*) do contêiner
  primário é o da semente, com uma exceção: a biblioteca evita a faixa de tom de 50 a 59 em cor
  de fundo e leva o contêiner a 49 no claro ou a 60 no escuro. O azul `#0D47A1` (L\* 32) fica
  fora da faixa e aparece exato no contêiner; o rosa `#E91E63` (L\* 50,9) cai nela e aparece
  um pouco deslocado (`#E2165F` no claro, `#FF4E7C` no escuro), com o mesmo matiz. Este desvio
  foi encontrado na Task 3. **Decisão do Claude (29/11/2026), dentro do desenho que o Joel
  delegou: o rosa deslocado fica.** É o comportamento normal da biblioteca, o matiz é o mesmo e
  a diferença para `#E91E63` é pequena. O Joel confere as duas cores no roteiro de verificação
  visual; se ele quiser o rosa exato no contêiner, o caminho é escolher uma semente rosa com
  L\* fora de 50 a 59, regenerar as constantes (nova execução da biblioteca, que pede nova
  autorização dele) e trocar à mão, no teste das sementes, a checagem "a semente rosa está na
  faixa" pela igualdade entre o contêiner e a semente, como já existe para o azul. Trocar de
  variante ou de semente custa regenerar e ajustar esse teste, e o catálogo mostra o resultado
  antes de qualquer tela ser tocada.
- Os esquemas são **constantes geradas uma vez** com a biblioteca oficial de cor do Google
  (`material-color-utilities`, implementação em Swift, commit fixado), rodada fora do app numa
  pasta descartável, depois de conferir que o código só importa `Foundation` e não abre rede,
  arquivo nem processo. Nenhuma linha dela entra no repositório. Parâmetros: especificação de
  cor de 2021, nível de contraste 0 para o padrão e 1,0 para "Aumentar contraste". Versão,
  parâmetros e comando ficam no cabeçalho do arquivo gerado e no README do pacote. As constantes
  são inteiros hexadecimais puros, para que valor e contraste sejam testáveis sem desenhar nada.
- As telas usam os papéis como estilo que se resolve pelo ambiente (tema escolhido, claro ou
  escuro, contraste), sem cada tela precisar ler o tema. Consequência: o app troca entre esquemas prontos,
  não gera esquema de cor livre em tempo de execução. Se a Fase 9 pedir cor livre, a saída é
  trazer a biblioteca como pacote local.
- **Padrão: azul-escuro para todos, até a Fase 9.** Isso adia, por escolha, o padrão por gênero
  que o Joel pediu. A tela da Casa ganha uma linha "Tema deste aparelho" (Azul ou Rosa). Só a
  escolha explícita é guardada no aparelho; sem escolha, vale o padrão, e a Fase 9 pode passar a
  resolver esse padrão pelo gênero sem mexer em quem já escolheu. É a única função nova deste
  trabalho: sem ela o segundo esquema não seria visível nem verificável.

### Superfície e elevação

- **Superfícies tonais opacas e elevação do Material substituem o vidro translúcido** no conteúdo
  do app (fundo, cartões, folhas, campos). Isso substitui a direção anterior ("translúcido,
  materiais nativos", THEME-01 e seção de stack do `CLAUDE.md`), por ser o pedido mais recente do
  Joel. O que o sistema desenha sozinho (barras e folhas do iOS 26) segue como o sistema fizer.
- Elevação nos seis níveis do Material (0, 1, 3, 6, 8 e 12), como sombra mais o papel de
  contêiner de superfície correspondente. A sombra vai só na forma de fundo, uma por nível (a
  mais visível do par do Material), para não pesar na rolagem. O cartão do recado é nível 0, sem
  sombra; sombra só nos componentes elevados (FAB, cartão elevated, botão elevated) e na barra
  superior ao rolar.
- Texto sobre foto (legenda de data, rótulo de falha) usa contêiner opaco de superfície inversa,
  que dá contraste alto sobre qualquer foto.

### Tipografia e ícones

- **Escala tipográfica do Material 3 (os 15 estilos) sobre a fonte do sistema**, acompanhando o
  Dynamic Type. Não se embute Roboto: o Material trata o tipo de letra como referência
  substituível, e a fonte do sistema preserva acessibilidade e dispensa arquivos e licença.
- Cada estilo é um dado puro (tamanho, altura de linha, peso e o estilo de texto da Apple que
  rege a escala) aplicado por um modificador que escala o tamanho com o ajuste de letra do
  usuário. No tamanho padrão os valores são os do Material; o espaçamento entre letras fica o da
  fonte do sistema, porque os valores do Material foram feitos para a Roboto. Alturas de
  componente (40, 56, 64) viram mínimos, para o texto grande não cortar.
- **SF Symbols continuam** como biblioteca de ícones.

### Forma, espaço, estado e movimento

- Escala de forma do Material (0, 4, 8, 12, 16, 20, 28, 32, 48 e total). Os raios atuais (12, 16
  e 28) já são degraus dela.
- Espaçamento na grade de 4: 4, 8, 12, 16, 24, 32, 48 e 64.
- **Alvo de toque mínimo de 48 no iPhone e no iPad**, que atende ao Material e à Apple (44). No
  Mac, com ponteiro, a área mínima é 36. O desenho dos componentes é o mesmo; só a área tocável
  muda.
- Camada de estado do Material (hover, foco, pressionado; opacidades de desabilitado), **sem a
  onda (ripple)**. A opacidade de cada estado sai de uma função pura, testada. Botão desabilitado
  passa a parecer desabilitado, o que hoje não acontece.
- Curvas e durações de movimento do Material como tokens. Com "Reduzir movimento" ligado, toda
  animação do pacote vira troca instantânea ou esmaecimento, e o tremor do campo de código sai.
- Todo componente interativo é feito sobre `Button`, `Toggle` ou `Picker`, nunca sobre gesto de
  toque solto, para manter VoiceOver e teclado. Seleção usa o traço de selecionado; título de
  barra usa o traço de cabeçalho.

### Componentes do pacote

Só o que o app usa hoje, mais a navegação:

| Grupo | Componentes |
|---|---|
| Ações | botão (filled, tonal, outlined, text, elevated), botão de ícone (4 variantes), FAB e FAB estendido |
| Contêineres | cartão (elevated, filled, outlined), item de lista (1 a 3 linhas), divisor, estilo de folha |
| Entrada | campo de texto (filled e outlined; rótulo flutuante opcional; texto de apoio e de erro), chips (assist, filter, input, suggestion), botão segmentado |
| Navegação | barra de navegação inferior com indicador em pílula, trilho de navegação, barra superior pequena, e um contêiner adaptável: barra em largura compacta, trilho em largura regular (iPad, iPhone grande deitado) e sempre no Mac |
| Retorno | indicador de progresso circular, esqueleto de carregamento |
| Catálogo | uma tela que mostra todos os tokens e componentes nos dois esquemas, claro e escuro, só em build de depuração; aberta por uma linha de depuração na tela da Casa |

O campo de texto com rótulo flutuante é só para formulários (nome da casa, código do convite),
usando o texto que já existe. Compose, comentário e buscas usam o campo sem rótulo, só com o
texto de exemplo atual.

### O que continua nativo (desvios deliberados)

- Alertas e diálogos de confirmação do sistema (confirmação destrutiva com comportamento e
  acessibilidade do sistema).
- Menus, seletor de data e hora, seletor de fotos, mapa, puxar para atualizar, deslizar para
  agir: nativos, tingidos com a cor primária.
- Apresentação de folhas: a do sistema, com a superfície do Material e a alça do sistema. O raio
  de 28 entra onde o sistema aceitar; onde o iOS 26 impuser o próprio vidro ou raio, vale o do
  sistema. As folhas que já têm título ganham um cabeçalho com ele, sem papel de navegação; as
  que não têm (detalhe do recado, recusa do aviso de notificações) ficam sem, para não criar
  texto novo.
- Telas empilhadas (Arquivados) usam a barra de navegação do sistema, tingida com a superfície do
  Material, para preservar o botão e o gesto de voltar.
- O botão da Apple no login não é nativo nem Material: é o botão próprio que já existe, no padrão
  que a Apple exige, e fica como está, só com a altura igualada aos outros (48). Google e
  Microsoft viram botões outlined do Material, só com texto. Os logotipos oficiais deles ficam
  para quando o standby de OAuth acabar.

### Aplicação nas telas

- Abas: o `TabView` dá lugar ao contêiner de navegação do pacote (Mural e Casa hoje; a Agenda
  entra como terceiro destino na Fase 3). O Material pede de 3 a 5 destinos; os 2 de hoje são um
  desvio aceito até a Agenda. Os destinos ficam todos vivos e só o selecionado aparece e recebe
  toque e leitura de tela, de modo que trocar de aba não recarrega o mural nem perde a rolagem.
  No Mac, ⌘1 e ⌘2 trocam de destino.
- **Barra superior pequena do Material só na tela raiz de cada destino** (Mural e Casa) e no
  cabeçalho de tela cheia do compose. O título deixa de rolar com a lista.
- Mural: cartão do recado vira cartão filled; o botão de criar vira FAB (com ⌘N no Mac); menções
  viram input chips; selos de fixado e de papel viram chips estáticos; compose vira diálogo de
  tela cheia do Material no iPhone e folha no Mac, como hoje.
- **Reações continuam sendo seis botões de ícone de alternância**, não filter chips: seis chips
  com contagem não cabem na largura do menor iPhone. Cada botão tem desenho de 40 e área de 48,
  ganha o traço de selecionado e um rótulo de leitura de tela em português.
- Textos novos, todos em `FMCopy`: a linha "Tema deste aparelho" com as duas opções e os rótulos
  de leitura de tela dos componentes. São a exceção ao objetivo 3.
- Regras do contrato antigo que continuam valendo: ordem do conteúdo do cartão, erro sempre
  inline, nenhum texto fora de `FMCopy`, cancelar sem diálogo de descarte.
- A regra antiga "destaque só em poucos lugares" dá lugar aos papéis de cor do Material.

### macOS

Mesmos tokens e componentes; trilho de navegação no lugar da barra inferior; estados de hover
ativos; área mínima de clique de 36; atalhos ⌘1, ⌘2 e ⌘N; anel de foco do sistema. Sem outro
ajuste de densidade nesta rodada.

## Restrições

- R1 a R7 do catálogo (`prompts-reescritos.md`) continuam valendo. Em especial R4 (Swift 6 sem
  aviso novo de concorrência, um target, só SwiftPM) e R5 (texto em pt-BR nos componentes de
  cópia).
- Atribuição: os valores de token vêm de `material-web` (Apache-2.0). O pacote leva um `NOTICE`
  com a origem e a licença.
- Trabalho em worktree, nunca direto na `main`; TDD nos tokens e na lógica de estado dos
  componentes.

## Como saber que deu certo

- `swift test` na pasta `desing-system/` passa no macOS. O pacote testa dados e funções puras:
  valores dos tokens contra a especificação, opacidades de estado, a regra de barra ou trilho e
  o contraste. Contraste: cada papel de texto contra cada superfície em que aparece, com no
  mínimo 4,5:1 no padrão e 7:1 no alto contraste; contorno de controle contra o fundo com no
  mínimo 3:1; nos dois esquemas, claro e escuro. Se um par não atingir a meta, investiga-se a
  geração; a meta não é afrouxada em silêncio.
- O pacote e o app compilam para iOS Simulator (`swift test` no macOS não compila os ramos de
  iOS) e para macOS sem aviso novo. Os testes do pacote entram no comando de teste do cliente; a
  suíte do cliente passa; a do backend não muda.
- Nenhuma tela usa mais material translúcido, `FMSpacing`, `FMTypography`, `FMColor` ou
  `FMLayout`; nenhum texto visível fora de `FMCopy`.
- O catálogo de depuração mostra todos os componentes nos dois esquemas, claro e escuro.

## Verificação humana (do Joel)

A aparência só se confere olhando. Ao fim, o Claude entrega um roteiro: cada tela nos dois
esquemas, claro e escuro, no iPhone e no Mac, com tamanho de letra grande e com "Aumentar
contraste". As dez verificações humanas pendentes das fases 1 e 2 passam por telas redesenhadas
e devem ser feitas já no visual novo.

## Deixado para quem constrói

Nomes internos, divisão em arquivos, a forma exata das APIs dos componentes e a ordem das
tarefas. Onde a especificação não der um valor (espaço interno de cartão e de campo, por
exemplo), usar o valor da implementação de referência do Material e registrar a origem.
