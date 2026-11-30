# Roteiro de verificação visual — design system Material, 29/11/2026

> Para o Joel. Tudo aqui depende de olhar o app rodando, e por isso nenhum item conta como feito
> até ele relatar o resultado. Os testes automáticos (249 do app, 118 do pacote) e a compilação
> para iPhone passam; este roteiro cobre o que eles não enxergam.

## Como abrir

1. No ramo `feat/material-design-system`, gere o projeto (`xcodegen generate --spec client/project.yml`)
   e abra `client/FridgeMagnet.xcodeproj` no Xcode.
2. Suba o backend local como de costume e rode o app no simulador de iPhone e no Mac.
3. O **catálogo** de peças do visual novo abre em Casa → "Catálogo do design system" (só em
   versão de depuração). Ele mostra tudo sem depender de dados.

Faça cada bloco nos dois temas (Casa → "Tema deste aparelho": Azul e Rosa), em claro e escuro.
Ao relatar, basta o número do item e o que você viu.

## 1. Decisões de desenho tomadas no seu lugar

Você delegou o desenho; estas escolhas são do Claude e esperam o seu olhar.

- [ ] **1.1 Rosa do destaque.** A ferramenta de cores do Google desloca o rosa de partida
  (`#E91E63`): no claro sai `#E2165F`, no escuro `#FF4E7C`. O azul sai exato. No catálogo, tema
  Rosa, veja se o rosa agrada. Se quiser o rosa exato, é preciso escolher outro rosa de partida e
  rodar a ferramenta de novo (pede nova autorização sua).
- [ ] **1.2 Superfícies opacas.** O vidro translúcido saiu; os fundos são cores cheias do tema.
- [ ] **1.3 Navegação própria.** No iPhone, barra embaixo com Mural e Casa; no Mac e no iPad
  largo, trilho na lateral esquerda no lugar das abas nativas.
- [ ] **1.4 Uma janela só no Mac.** O menu Arquivo não tem mais "Nova Janela" (Command N abre um
  recado novo). Com a janela fechada, ela volta pelo ícone no Dock.
- [ ] **1.5 Tema por aparelho.** A escolha Azul/Rosa vale só para o aparelho; sem escolha, abre azul.

## 2. Tema

- [ ] **2.1** Trocar Azul/Rosa muda o app inteiro na hora, inclusive dentro das folhas (convite,
  aviso de notificações, marcar pessoa, local, lembrete, detalhe do recado) e na tela de novo recado.
- [ ] **2.2** O seletor de data, o menu de antecedência do lembrete, o menu "..." do cartão e as
  ações de deslizar ficam na cor do tema.
- [ ] **2.3** Fechar e reabrir o app: o tema continua.

## 3. Entrada e casa

- [ ] **3.1 Login** (iPhone e Mac): os três botões têm a mesma altura; o botão da Apple continua
  preto ou branco, e a rodinha de espera aparece dentro dele.
- [ ] **3.2 Criar casa:** o seletor "Criar casa / Entrar com código" troca de modo; o rótulo do
  nome sobe ao digitar; um erro aparece embaixo, em vermelho.
- [ ] **3.3 Código inválido:** o campo fica vermelho, mostra a mensagem e treme. Com "Reduzir
  movimento" ligado, não treme.
- [ ] **3.4 Casa:** a barra "Casa" fica parada no topo e só muda de cor quando a lista rola por
  baixo dela, não ao puxar para atualizar. O lápis edita o nome; deslizar remove um membro (no
  Mac, menu de contexto); "Sair da casa" pede confirmação; "Convidar" abre código, validade e
  Compartilhar.
- [ ] **3.5 Arquivados:** abre com o título na barra e o botão de voltar; o gesto de voltar pela
  borda funciona; tocar de novo na aba Casa volta à lista (no Mac, Command 2).
- [ ] **3.6 Aviso de notificações** (instalação nova): aparece com título; "Agora não" mostra a
  mensagem e a folha fecha sozinha.

## 4. Mural

- [ ] **4.1** A barra "Mural" fica parada; puxar para atualizar funciona; o botão "+" fica acima
  da barra de abas no iPhone.
- [ ] **4.2** Role até o fim: o último recado sai inteiro de baixo do botão "+" (a última reação
  não fica coberta).
- [ ] **4.3 Cartão:** a foto vai até a borda em cima; numa foto clara, a legenda de data continua
  legível; a reação escolhida ganha fundo próprio; no menor iPhone, as seis reações cabem numa linha.
- [ ] **4.4 Detalhe:** enquanto os comentários carregam aparecem círculos coloridos pulsando
  entre barras cinza — diga se incomoda. Ao enviar um comentário no Mac, o campo não muda de largura.
- [ ] **4.5 Novo recado:** a foto em envio mostra a rodinha dentro de um disco escuro. Numa foto
  que falhou, "Falha no envio" é fácil de acertar com o dedo e tenta de novo. Durante o envio, os
  campos de local e de lembrete parecem desabilitados.
- [ ] **4.6 Folhas:** em "Marcar alguém", a pessoa escolhida ganha fundo e marca; na busca de
  local, os resultados ficam alinhados com o campo; no lembrete, "Concluir" fica desabilitado com
  a dica quando o horário já passou.
- [ ] **4.7 Troca de aba:** role o mural, vá para Casa e volte: a posição é a mesma e nada
  recarrega. No Mac, Command 1 e Command 2.
- [ ] **4.8 Subir ao topo (iPhone):** tocar na barra de status volta ao topo do mural. As duas
  abas ficam vivas ao mesmo tempo, e isso pode desligar esse gesto; se não funcionar, avise.
- [ ] **4.9 iPad com teclado:** com um recado aberto em edição, Command N não muda nada.

## 5. Acessibilidade

- [ ] **5.1 Letra grande** (maior tamanho de acessibilidade): títulos das barras, linhas de
  lista, botões. O emoji das reações e a inicial do avatar não crescem — diga se atrapalha.
- [ ] **5.2 Aumentar contraste:** as telas e o catálogo ficam com as cores de alto contraste.
- [ ] **5.3 VoiceOver:** as reações dizem "Amei", "Haha", "Uau", "Triste", "Curti" e "Obrigado",
  e a escolhida diz "selecionado"; "Tema deste aparelho" é lido uma vez só; o erro do código de
  convite é anunciado; tocar no ícone à esquerda de um campo foca o campo.
- [ ] **5.4 iPhone deitado:** o trilho lateral cobre também a área do entalhe.

## 6. Verificações que já estavam pendentes

As dez verificações das fases 1 e 2 (lista em `estado-do-projeto-2026-11-06.md`, seção
"Verificação humana pendente") continuam valendo e agora são feitas no visual novo.
