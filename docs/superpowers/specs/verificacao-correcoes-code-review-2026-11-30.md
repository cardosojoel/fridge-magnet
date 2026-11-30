# Roteiro de verificação das correções do code review — 30/11/2026

> Para o Joel. Tudo aqui depende de aparelho, de conta real ou de olhar o app rodando, e por isso
> nenhum item conta como feito até ele relatar o resultado. Os testes automáticos passam (319 do
> backend, 391 do app, 118 do pacote de design) e o app compila para iPhone; este roteiro cobre o
> que eles não enxergam.

Cobre o ramo `fix/review-critico-altos`, que corrige o achado crítico e os 18 altos do code review
de 06/11/2026 (`code-review-2026-11-06.md`). As decisões de produto usadas estão em
`decisoes-code-review-2026-11-29.md`. A verificação do visual novo tem roteiro próprio
(`verificacao-visual-material-2026-11-29.md`) e pode ser feita na mesma sessão.

## Como usar

- **Contas:** A (admin de uma casa de teste) e B (segunda pessoa, na mesma casa). Uma terceira
  conta, C, só aparece em itens marcados como opcionais. Alguns itens tiram B da casa (2.1, 2.5,
  2.8 e 2.9) ou pedem uma conta sem casa (1.6, 2.5 e 2.7). Antes dos blocos 3 a 7, confira que
  A e B estão de novo na mesma casa: B entra com um código novo de A.
- **Aparelhos:** um iPhone físico para tudo que envolve aviso na tela bloqueada, e o Mac para
  os itens que citam o Mac. Quando um item usa duas contas ao mesmo tempo, deixe uma no iPhone
  e a outra no Mac ou no simulador. O que não cita aparelho pode ser feito no simulador.
- **Ordem:** o bloco 0 vem antes de qualquer outro. No bloco 2, siga a ordem dos itens: 2.2
  começa com B fora da casa, como 2.1 termina, e 2.6 depende de 2.5. O 9.2 vem logo depois do
  9.1. Os outros blocos podem ser feitos em qualquer ordem.
- **Lembretes:** um lembrete só fica agendado num aparelho depois que o recado apareceu no
  Mural desse aparelho. Por isso vários itens pedem para abrir o Mural antes do passo seguinte.
- **Relato:** basta o número do item e o que você viu. Em nenhum relato cole token, senha ou
  nome de arquivo do armazenamento.

## 0. Antes de subir o servidor com este ramo

- [ ] **0.1 Ninguém em duas casas.** O ramo cria a regra "uma casa por pessoa" no banco, e o
  servidor se recusa a subir, sem apagar nada, se já houver alguém em duas casas. No Terminal,
  como o seu usuário do Mac (o superusuário do Postgres local, o único que enxerga todas as
  linhas), rode no banco de desenvolvimento do FridgeMagnet:
  `psql -d fridgemagnet_dev -c "SELECT count(*) AS pessoas_em_duas_casas FROM (SELECT user_id FROM household_members GROUP BY user_id HAVING count(*) > 1) d;"`
  Não acrescente `-U` com um papel do app: o isolamento por casa esconde as linhas desses
  papéis, e o resultado sai 0 mesmo com duplicata. Com 0, siga. Com mais que 0, decida qual
  casa de cada pessoa fica antes de subir. Neste Mac a porta 5432 pode ser do Postgres de outra
  ferramenta: confira que o comando foi para o banco do projeto.
- [ ] **0.2 Servidor antes do app.** Suba o servidor deste ramo antes de instalar o app deste
  ramo. O app novo contra o servidor antigo apaga as marcações ao editar um recado.

## 1. Conta e sessão

- [ ] **1.1 Troca de conta no mesmo iPhone** (iPhone e Mac). No Mac, entre com B. No iPhone,
  entre com A e permita as notificações. No Mac, como B, marque A num recado: o aviso chega no
  iPhone. No iPhone, na aba Casa, toque em "Sair da conta" e cancele: nada muda. Toque de novo
  e confirme. Entre com B no iPhone e espere o Mural carregar. No iPhone, como B, poste um
  recado marcando A: nenhum aviso chega no iPhone. No Mac, saia de B, entre com A e marque B
  num recado: o aviso chega no iPhone. Se não chegar em um minuto, mande o app do iPhone para o
  fundo, traga de volta e peça outra marcação; se ainda não chegar, feche o app, abra de novo e
  peça outra. Relate o que resolveu.
- [ ] **1.2 Sair em modo avião.** No iPhone, com A, ligue o modo avião, toque em "Sair da
  conta" e confirme: a tela de entrar aparece na hora. Tire o modo avião e não entre com
  ninguém. Peça três marcações de A, com alguns minutos entre elas: nenhuma chega. Entre de
  novo com A e peça mais uma: essa chega.
- [ ] **1.3 Opcional, com C: sair sem rede e outra conta entra** (iPhone e Mac). É o caminho
  do achado crítico, com contas de casas diferentes. C fica fora da casa de A (sem casa ou em
  outra casa). No iPhone, com A, ligue o modo avião, toque em "Sair da conta" e confirme. Tire
  o modo avião e entre com C no iPhone. No Mac, com B, marque A três vezes, com alguns minutos
  entre elas: nenhum aviso chega no iPhone. Se chegar, relate quantos.
- [ ] **1.4 Sair com rede ruim.** Em Ajustes > Desenvolvedor > Network Link Conditioner, ligue
  "Very Bad Network" ou "100% Loss". Toque em "Sair da conta" e confirme: a tela de entrar
  aparece na hora, sem esperar a rede. Anote o tempo. Entre de novo com A, toque em "Sair da
  conta", confirme e logo em seguida feche o app pelo seletor de apps. Abra de novo: o app
  mostra a tela de entrar, e não a conta de A. Relate os tempos e o que apareceu.
- [ ] **1.5 Lembretes somem ao sair da conta.** Crie um recado com lembrete para daqui a 10
  minutos e saia da conta. A Central de Notificações fica sem avisos do app, e o lembrete não
  toca na hora marcada.
- [ ] **1.6 "Sair da conta" na tela sem casa** (iPhone e Mac). Use B fora da casa (por exemplo,
  logo depois de 2.1) ou C. O botão aparece em "Criar casa" e em "Entrar com código", com a
  mesma confirmação da aba Casa. Cancele: nada muda. Confirme: tela de entrar. Para ver o botão
  indisponível, ligue "Very Bad Network" como em 1.4 e toque em "Criar casa" ou "Entrar":
  enquanto o pedido anda, "Sair da conta" fica desabilitado.
- [ ] **1.7 Ligar os avisos depois de recusar.** Num aparelho limpo, entre numa casa. No aviso
  "Ative as notificações", toque em "Ativar notificações" e, na janela do sistema que abre em
  seguida, toque em "Não permitir". Não use "Agora não": por esse caminho o app não aparece
  nos Ajustes. Ligue em Ajustes > Notificações > FridgeMagnet, volte ao app e peça uma
  marcação: o aviso chega. No Mac, faça o mesmo pelos Ajustes do Sistema e volte clicando na
  janela do app. Se não chegar, esconda com Command H e volte pelo Dock; depois tente Command Q
  e abrir de novo. Relate o que resolveu.
- [ ] **1.8 Mac.** Repita 1.1 e 1.2 trocando os papéis do iPhone e do Mac. Se nenhum aviso
  chegar no Mac nem antes de sair, é um problema conhecido de avisos no Mac, fora deste ramo:
  relate e siga.
- [ ] **1.9 Sessão que continua depois de 16 minutos.** Entre, abra o Mural e deixe o app
  parado por 16 minutos. Depois role o mural, abra um recado e troque para a aba Casa. Você
  continua dentro da conta. No terminal do servidor aparece uma única linha
  `POST /api/v1/auth/refresh` e nenhuma linha com "refresh token reapresentado após rotação".
- [ ] **1.10 Sessão encerrada no servidor leva à tela de entrar.** Poste um recado com lembrete
  para daqui a 30 minutos: ele precisa cair depois da espera abaixo. Rode o comando do passo 2
  da seção "Verificação humana" de
  `docs/superpowers/plans/2026-11-29-correcoes-sessao-cliente.md`, só no banco de
  desenvolvimento do projeto. Ele encerra a sessão de todas as contas em todos os aparelhos
  ligados a esse servidor. Espere 16 minutos e toque num recado. O app vai para a tela de
  entrar, sem ficar preso em mensagem de erro, e o lembrete não toca na hora marcada.

## 2. Casa e convites

- [ ] **2.1 Quem foi removido não volta.** Em A, abra Casa > Convidar e anote o código. Em B,
  entre na casa com ele. Em A, remova B: a confirmação termina com "Os códigos de convite da
  casa também deixam de funcionar.". Em B, feche e abra o app, digite o mesmo código em "Entrar
  com código" e toque em "Entrar": aparece "Esse código não é válido ou expirou…". Feche e abra
  o app de novo, toque no link do convite (ele só preenche o código) e toque em "Entrar": a
  mesma mensagem, e B continua fora. Em A, abra Convidar de novo: o código é outro.
- [ ] **2.2 Gerar novo código.** Em A, em Convidar, confira o texto embaixo do botão ("Ao gerar
  um novo código, todos os códigos de convite da casa deixam de funcionar, inclusive os que já
  foram enviados."). Toque em "Gerar novo código" e cancele: o código não muda. Toque de novo e
  confirme: aparece um código novo. Em B, fora da casa, o código antigo é recusado e o novo
  funciona.
- **2.3 Dois admins (sem verificação manual por enquanto).** O app ainda não tem a ação de
  promover alguém a admin, então não dá para conferir à mão que o código gerado por um admin
  deixa de valer quando outro admin gera um novo. Os testes automáticos do servidor cobrem essa
  regra.
- [ ] **2.4 Aparência da folha Convidar.** No iPhone e no Mac, em claro e escuro: o botão
  "Gerar novo código" e o texto embaixo aparecem legíveis e sem corte. Com a folha aberta e o
  código na tela, desligue a rede, toque em "Gerar novo código" e confirme no diálogo: aparece
  "Não foi possível trocar o código." com "Tentar de novo".
- [ ] **2.5 Apagar a casa estando sozinho** (iPhone e Mac; uma conta basta: B fora da casa de
  A, ou C). Crie uma casa de teste, poste um recado com foto e um lembrete para daqui a 5
  minutos. Abra o painel do armazenamento de fotos e anote para você qual pasta recebeu a foto
  (não ponha isso no relato). Na aba Casa, toque em "Sair da casa": o título é "Apagar a
  casa?". Cancele: nada muda. Toque de novo e confirme em "Apagar a casa e sair": o app vai
  para a tela de criar casa ou entrar com código. Se o mesmo diálogo reabrir, relate. Espere a
  hora do lembrete: ele não toca.
- [ ] **2.6 Fotos da casa apagada.** Depois de 2.5, volte ao painel do armazenamento: a pasta
  anotada sumiu ou está vazia. Se sobrar arquivo, relate quantos, sem copiar nomes.
- [ ] **2.7 Dois aparelhos da mesma conta.** Com a conta de 2.5, crie outra casa de teste e
  entre com essa conta no iPhone e no Mac. Com a aba Casa aberta no Mac, apague a casa pelo
  iPhone. No Mac, sem reabrir o app, toque em "Sair da casa" e confirme: o Mac vai para a tela
  sem casa, sem erro que se repita.
- [ ] **2.8 Uma casa por pessoa** (iPhone). Prepare: B sai da casa de A, cria a própria casa
  e, em Convidar, anota o código. No iPhone com A, feche o app por completo, ligue o modo avião
  e abra o app: ele mostra a tela de criar casa ou entrar com código (defeito conhecido, fora
  deste ramo; se o app abrir direto na casa, relate e pule para o último passo). Desligue o
  modo avião sem fechar o app, toque em "Entrar com código", digite o código de B e toque em
  "Entrar": o app volta para a casa de A, sem entrar na de B. A mensagem "Você já pertence a
  uma casa." pode passar rápido demais para ler; o que conta é voltar para a própria casa.
  Repita o modo avião e, com a rede de volta, abra o link do convite de B (ele só preenche o
  código) e toque em "Entrar": mesmo resultado. Último passo: B sai
  da casa dela (confirme "Apagar a casa e sair") e volta para a casa de A com um código novo de
  A. Em A, toque em "Sair da casa": aparece o diálogo de saída comum, não "Apagar a casa?", e,
  ao confirmar, o bloqueio "Você é o único admin da casa…".
- [ ] **2.9 Sair da casa ou ser removido tira os lembretes.** B cria um recado com lembrete
  para daqui a 10 minutos e toca em "Sair da casa": o lembrete não toca. B volta para a casa
  com um código novo de A e cria outro recado com lembrete para daqui a 10 minutos. A remove B
  por outro aparelho. No aparelho de B, feche e abra o app: o lembrete não toca. Relate também
  se, sem reabrir o app, o lembrete tocou, e se chegou algum aviso da casa depois da remoção.

## 3. Avisos na tela bloqueada

- [ ] **3.1 Marcação sem o texto do recado** (iPhone físico, com B). Com o iPhone bloqueado e
  as pré-visualizações em "Sempre" (Ajustes > Notificações), peça a B que marque você num
  recado com texto, num recado só de foto e num comentário. Nos três aparece "Você foi
  mencionado" e "(nome de B) marcou você num recado" (ou "num comentário"), sem nada do texto.
- [ ] **3.2 Lembrete sem o texto do recado** (iPhone e Mac). Poste um recado com o texto
  "teste sigiloso" e lembrete "Na hora" para daqui a 2 minutos e bloqueie o aparelho. O título
  é "Lembrete do recado de (seu nome)", com a hora no corpo e sem o texto. Toque e segure o
  aviso e escolha "Adiar 5 min": o lembrete adiado tem o mesmo título.
- [ ] **3.3 Opcional, aparelho com a versão antiga do app.** Agende nele um lembrete para daqui
  a 30 minutos, instale este build sem apagar o app, abra uma vez e espere: o título é
  "Lembrete de um recado", sem nome e sem o texto (o lembrete antigo não guardou quem
  escreveu). Avisos que já estavam na Central de Notificações antes da atualização continuam
  com o texto antigo; isso é limitação aceita, não falha.

## 4. Lembretes de recado

Todos com A (admin) e B na mesma casa.

- [ ] **4.1 Recado apagado.** Em A, poste um recado com lembrete "Na hora" para daqui a 10
  minutos. Em B, abra o Mural e veja o recado. Em A, apague. Em B, puxe o Mural para atualizar.
  Passada a hora, B não recebeu aviso.
- [ ] **4.2 Volta do segundo plano.** Repita 4.1, mas em B mande o app para o fundo com o Mural
  aberto antes de A apagar. Volte ao app em B sem puxar para atualizar: nenhum aviso toca. No
  Mac, diga se trocar para outro app sem esconder a janela e voltar teve o mesmo efeito.
- [ ] **4.3 Recado arquivado.** Em B, poste um recado com lembrete "Na hora" para daqui a 10
  minutos. Em A, puxe o Mural para atualizar e arquive o recado. Em B, puxe para atualizar.
  Passada a hora, nenhum aviso tocou, nem em B nem em A.
- [ ] **4.4 Recado desarquivado volta a avisar.** Em B, crie um recado com lembrete "Na hora"
  para daqui a 15 minutos. Em A, puxe o Mural para atualizar e arquive o recado. Em B, mande o
  app para o fundo com o Mural aberto e traga de volta. Em A, na aba Casa > "Arquivados", toque
  em "Desarquivar". Em B, puxe o Mural para atualizar. O lembrete toca na hora marcada. (A
  corrida em que uma conferência atrasada com o servidor apagaria esse lembrete não dá para
  provocar à mão; quem a prova é o teste automático.)
- [ ] **4.5 Recado fora da tela continua valendo.** Em A, poste um recado com lembrete "Na
  hora" para daqui a 20 minutos. Em B, abra o Mural e confira que o recado aparece. Depois, em
  A, poste mais de 20 recados sem lembrete. Em B, feche e abra o app sem rolar até o fim. O
  aviso do primeiro recado toca na hora em B.
- [ ] **4.6 Lembrete adiado continua.** Em B, quando um aviso de recado tocar, toque e segure o
  aviso e escolha "Adiar 5 min"; abra o Mural e puxe para atualizar. O aviso adiado toca 5
  minutos depois.
- [ ] **4.7 Avisos desligados e religados.** Em A, poste um recado com lembrete "Na hora" para
  daqui a 10 minutos. Em B, abra o Mural, confira que o recado aparece e deixe o Mural aberto.
  Em B, desligue os avisos do app em Ajustes. Em A, apague o recado. Em B, religue os avisos e
  volte ao app, ainda no Mural, sem puxar para atualizar. Passada a hora, não toca. No Mac,
  faça o mesmo voltando pela janela sem esconder o app e diga se tocou; se tocar, repita
  escondendo o app com Command H antes de religar os avisos e voltando pelo Dock.
- [ ] **4.8 Fotos do arquivado só para o admin.** Em A, arquive um recado com foto postado por
  B. Em B, o recado e a foto somem do Mural. Em A, na aba Casa, abra "Arquivados": o recado
  aparece com a foto.

## 5. Marcações na edição

- [ ] **5.1 Editar o texto preserva as marcações.** Em A, poste "Reunião às 19h" marcando B e
  a própria A (a lista de marcar inclui você). Edite para "Reunião às 19h30" sem abrir o
  seletor de marcar e salve. O cartão continua com as duas marcações, em A e em B, e B não
  recebe um segundo aviso. Abra a edição de novo: o seletor abre com as duas pessoas marcadas.
  Desmarque uma, toque em "Concluir" e salve: só ela some.
- [ ] **5.2 Lista de pessoas ainda carregando.** Edite um recado que marca duas pessoas (como o
  de 5.1) e toque em "Marcar alguém" com a rede desligada ou bem lenta. Enquanto a lista
  carrega ou mostra erro, "Concluir" fica desabilitado. Toque em "Cancelar", religue a rede e
  toque em "Salvar": a tela fecha e as duas marcações continuam no cartão.

## 6. Novo recado e fotos

Precisa do armazenamento de fotos funcionando no servidor local. Uma foto GIF faz o servidor
recusar o lote inteiro, o que reproduz a falha sem derrubar nada. Se a GIF subir normalmente
(o seletor de fotos pode convertê-la), relate e use o item 6.4 no lugar.

- [ ] **6.1 Lembrete vencido não fecha a tela.** Toque em novo recado, escreva algumas linhas,
  escolha um lembrete para daqui a 2 minutos com "Lembrar" em "Na hora", espere 3 minutos e
  toque em "Postar". A tela continua aberta, o texto está inteiro e a dica "Esse lembrete
  cairia no passado…" aparece sob o lembrete. Ajuste o lembrete para amanhã e poste: a tela
  fecha e o recado aparece uma vez só.
- [ ] **6.2 Foto recusada não duplica o recado.** Crie "Teste fotos" com uma JPEG e uma GIF e
  toque em "Postar". As duas mostram "Falha no envio". O botão vira "Enviar fotos", e o texto
  e as linhas de marcar, local e lembrete ficam desabilitados. Toque em "Enviar fotos": as
  duas falham de novo. Tire a GIF pelo "x" e toque em "Enviar fotos": a JPEG sobe e a tela
  fecha. Puxe o mural para atualizar: existe um único "Teste fotos", com a JPEG. Se você
  marcou B no recado, B recebeu um único aviso.
- [ ] **6.3 Recado só de foto.** Toque em novo recado, não escreva nada, adicione só uma GIF e
  toque em "Postar". Ela falha. Tire a GIF pelo "x": o botão vira "Concluir" e a mensagem de
  falha some do rodapé ao mesmo tempo. Toque em "Concluir": a tela fecha e o recado fica
  publicado, vazio e sem foto.
- [ ] **6.4 Rede caindo no meio do envio.** Crie um recado com 3 fotos, toque em "Postar" e
  desligue o Wi-Fi enquanto as fotos sobem. Religue e toque em "Enviar fotos" até a tela
  fechar. Puxe o mural para atualizar e abra o recado: cada foto aparece uma vez só.

## 7. Primeiro comentário

- [ ] **7.1** Num recado novo, sem comentários, o cartão mostra o botão "Comentar". Toque nele:
  abre o detalhe com "Nenhum comentário ainda. Seja o primeiro a comentar." e o campo de
  comentário. Escreva, envie e feche o detalhe (no iPhone, puxe para baixo; no Mac, tecla
  Esc): o cartão mostra a prévia com o seu comentário.
- [ ] **7.2 VoiceOver (iPhone).** O botão é lido como "Comentar, botão", com a dica "Abre o
  recado para ler e escrever comentários.", e tocar nele não aciona nenhuma reação.
- [ ] **7.3 Mac.** Clique no botão. Com o acesso total ao teclado ligado, chegue nele pelo Tab
  e abra com espaço.
- [ ] **7.4 Com B.** B comenta o seu recado novo pelo mesmo botão.

## 8. Uma janela só no Mac

Com o app aberto e dentro da conta. Se algum caminho abrir uma segunda janela, relate qual.

- [ ] **8.1** No Terminal, rode `open "fridgemagnet://join/TESTE"`: nenhuma janela nova. O
  código fica guardado; se o app mostrar a tela sem casa antes de ser fechado, ela abre em
  "Entrar com código" com TESTE preenchido, o que é esperado.
- [ ] **8.2** O menu Visualizar não tem "Mostrar Barra de Abas". O menu Arquivo não tem "Nova
  Janela" e, com a aba Mural aberta, Command N abre um recado novo. O menu do ícone no Dock
  não tem "Nova Janela".
- [ ] **8.3** Com a janela aberta, clique num aviso ou lembrete do app na Central de
  Notificações: nenhuma segunda janela.
- [ ] **8.4** Feche a janela e clique no ícone do Dock: volta uma janela só. Saia com Command Q
  com a janela aberta e abra de novo: uma janela só.
- [ ] **8.5 Se o app for instalado num iPad.** Toque e segure o ícone do app: não há opção de
  abrir uma segunda janela.

## 9. Login com Microsoft (quando o OAuth voltar a ser configurado)

A correção do achado A4 só fica provada com estes itens: o cache vazio depende de conta real e
build assinado.

- [ ] **9.1** Entre com uma conta Microsoft: o login termina e a casa aparece.
- [ ] **9.2 Cache da Microsoft vazio.** Logo depois de 9.1, siga o passo 4 da seção
  "Verificação humana" de `docs/superpowers/plans/2026-11-29-correcoes-sessao-cliente.md`, no
  depurador do Xcode. O esperado é `0`. Se sair um erro em vez de número, a limpeza está
  falhando em silêncio e a pergunta 12.9 precisa de decisão. Se sair um número maior que 0,
  relate o número.
- [ ] **9.3 Aparelho dividido.** Saia da conta e toque de novo em "Continuar com a Microsoft".
  Relate se a página da Microsoft já mostra a conta anterior escolhida (orienta a pergunta
  12.8).

## 10. Servidor hospedado (antes do primeiro deploy)

- [ ] **10.1 Trava de boot.** O servidor usa dois usuários de banco: o dono, que roda as
  migrações (`DATABASE_OWNER_URL`), e o do app (`DATABASE_URL`). No provedor escolhido, antes
  da primeira subida, crie o usuário do app com o nome exato `fridgemagnet_app`: as migrações
  dão as permissões de tabela a esse nome, e sem ele o servidor para com outro erro. Ele
  precisa de login e não pode ser superusuário, ter BYPASSRLS, CREATEROLE ou REPLICATION, nem
  ser membro de outro papel. Com todas as variáveis de produção definidas, suba primeiro com
  `DATABASE_URL` apontando para o usuário administrativo que o provedor entrega: o servidor
  para na subida com uma mensagem que contém "o papel de banco de runtime", seguida dos
  motivos. Uma segunda linha começando com "Fatal error: Error raised at top level", com o
  mesmo texto, é normal. Qualquer outra mensagem indica uma variável faltando antes da trava.
  Depois aponte `DATABASE_URL` para `fridgemagnet_app` e suba de novo: `GET /health` responde
  200. Abra o app contra esse servidor e confira que o Mural carrega, porque o `/health` não
  toca em tabela nenhuma.
- [ ] **10.2** Anote a versão do Postgres do provedor.
- [ ] **10.3 Apagar a casa contra o servidor hospedado.** Repita 2.5. Se a cada confirmação
  aparecer "Não foi possível apagar a casa agora. Tente de novo." e a casa continuar, relate
  sem apagar a casa por outro meio.
- [ ] **10.4 App antigo com valor novo.** Só quando o servidor ganhar a primeira reação ou o
  primeiro papel novo: num aparelho com o app deste ramo (ou posterior), instalado antes da
  mudança do servidor, o Mural e a aba Casa carregam, sem a reação nova e com o papel novo
  aparecendo como "Membro". Uma versão anterior a este ramo não sabe ler valor novo e não
  serve para este teste.

## 11. Limitações conhecidas (não são falha deste ramo)

- Aparelho em que o app não é aberto ainda toca o lembrete de um recado apagado ou arquivado.
- No Mac, se a sessão acabar com a janela fechada e o app ainda aberto, os lembretes da conta
  antiga continuam agendados.
- Depois de publicar, uma foto adicionada à tela de novo recado aparece com o indicador de
  envio até você tocar em "Enviar fotos".
- Se outra pessoa arquivar o recado enquanto você reenvia uma foto dele, a foto fica presa na
  tela com "Falha no envio"; a saída é "Cancelar". O recado não perde nada.
- Um envio de foto que nunca foi confirmado deixa o arquivo no armazenamento, mesmo depois de
  a casa ser apagada.
- Recado recém-postado ou editado com foto aparece sem a foto até o mural recarregar.

## 12. Perguntas para você

Cada uma traz o que o ramo faz hoje; responda só as que quiser mudar.

1. **Quem sai da casa por conta própria** pode voltar com o mesmo código enquanto ele valer?
   Hoje: pode.
2. **Marcação de quem já saiu da casa**, ao confirmar o seletor de marcar ("Concluir") num
   recado antigo: some ou fica? Abrir o seletor e cancelar não mexe nela. Hoje: some.
3. **Lembrete de recado apagado em aparelho que não abre o app:** aceitável? Fechar isso pede
   um aviso silencioso do servidor para cada aparelho. Hoje: o lembrete toca.
4. **Recado só de foto em que todas as fotos falharam e a pessoa cancela:** fica publicado
   vazio. Prefere aceitar, apagar o recado ao cancelar ou fazer o servidor exigir texto ou
   foto confirmada? Hoje: fica vazio.
5. **"Cancelar" depois de publicar:** com o recado já no mural e a tela aberta por falha de
   foto, o botão da esquerda continua "Cancelar", o que pode sugerir que ele desfaz o recado.
   Trocar por "Fechar"? Hoje: "Cancelar".
6. **Tirar foto de recado já publicado:** depois de publicar, a foto que entrou no recado perde
   o "x". O servidor já sabe apagar foto de recado (só quem escreveu pode), mas o app ainda
   não usa essa função nesta tela. Quer isso como trabalho à parte?
7. **Textos novos:** "Enviar fotos", "Concluir", "Comentar" e a dica "Abre o recado para ler e
   escrever comentários." estão bons?
8. **Página da Microsoft lembrar a conta anterior** num aparelho dividido: aceitar ou forçar a
   escolha de conta a cada login? Depende do que você vir em 9.3.
9. **Chaveiro usado pela biblioteca da Microsoft:** o app não declara o grupo padrão dela. Só
   precisa de decisão se 9.2 der erro.
10. **Reforço no servidor contra recado duplicado** (o servidor ignora uma segunda criação
    idêntica): quer? Pede mudança no banco. Hoje: não tem, porque a duplicação vinha do app.
11. **Versão do Postgres de produção:** ainda não escolhida (item 10.2).
12. **Nome de quem escreveu na tela bloqueada:** o aviso mostra o nome de quem escreveu; no
    login com Microsoft, esse nome pode ser o e-mail da conta. Aceitar? Hoje: aparece.
13. **Hora do evento no lembrete da tela bloqueada:** o corpo mostra a hora do evento. Manter
    ou trocar por um texto sem hora? Hoje: mantém.
14. **Fotos nunca confirmadas no armazenamento:** ficam lá. Aceitar, limpar em segundo plano
    ou fazer uma varredura periódica? Hoje: ficam.
15. **Foto reenviada só aparece quando o mural recarrega:** quer corrigir isso logo depois
    deste ramo? Hoje: fica para depois.
16. **Janelas no Mac:** o app ficou com uma janela só, porque o fim de sessão depende disso.
    Quer poder abrir várias? Hoje: uma só.
17. **Antecedência nova de lembrete:** se o servidor um dia aceitar uma antecedência que esta
    versão do app não conhece, o aparelho com o app antigo deixa de lembrar, sem aviso. Tratar
    agora ou quando a primeira antecedência nova existir? Hoje: fica de fora.
