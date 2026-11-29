# Fase 3 — Agenda: entrada para o brainstorming

> Insumo para `superpowers:brainstorming` da Agenda, montado em 06/11/2026 a partir da pesquisa
> (18/08), do mapa de dependências (19/08), do rascunho de interface (22/08) e da lista de decisões
> pendentes. **Nenhuma das 15 decisões foi respondida.** As recomendações abaixo são da pesquisa,
> não do Joel. Itens relacionados no catálogo: F3-01 e F3-02 (`prompts-reescritos.md`).

## O que a fase precisa entregar

| Requisito | Texto |
|---|---|
| AGENDA-01 | Membro cria compromissos pessoais e compromissos compartilhados com a casa |
| AGENDA-02 | Membro conecta a conta do Google Calendar e vê e sincroniza os próprios eventos dentro do app |
| AGENDA-03 | O mesmo para o Outlook Calendar |
| AGENDA-04 | Compromissos compartilhados aparecem para todos os membros com acesso |

**Situação que molda a fase:** o OAuth de Google e Microsoft está em standby desde 19/08, até o MVP
fechar. AGENDA-01 e AGENDA-04 não dependem de nada travado; AGENDA-02 e AGENDA-03 dependem do
standby.

## Resumo da pesquisa

**Metade in-app (AGENDA-01 e AGENDA-04)** — repete os padrões já provados nas Fases 1 e 2.
- Uma tabela de compromissos com o mesmo RLS da casa, mais uma cláusula de usuário: compromisso
  pessoal só aparece para quem criou.
- A cláusula de usuário precisa estar **dentro** da mesma policy, ligada por E. Duas policies
  separadas se combinam por OU no Postgres e abririam o acesso em vez de fechar.
- Visibilidade e recorrência como enums fechados, recusados pelo servidor quando vêm fora do
  conjunto.
- Dia inteiro guardado como data civil, sem fuso. Converter para meia-noite UTC faz um aniversário
  aparecer um dia antes no Brasil.
- Evento com hora guardado como instante UTC mais o fuso de criação.

**Metade externa (AGENDA-02 e AGENDA-03)** — é a primeira vez que o backend guarda credencial OAuth
de terceiros.
- **Google:** o app pede o escopo de calendário pelo login do Google com um código de servidor de
  uso único; o backend troca esse código na hora, guarda o token de renovação cifrado e o app sai da
  conta logo em seguida. Nada do Google fica no aparelho.
- **Microsoft:** o login do app não serve para calendário. A conexão é um fluxo web inteiro no
  backend, aberto numa sessão web do sistema, com `state` de uso único contra CSRF, e volta ao app
  por deep link.
- **Sincronização:** polling incremental no próprio backend, sem fila nem pacote novo; webhooks
  ficam fora porque exigem domínio público verificado. O Google usa token de sincronização, e o
  Graph usa delta sobre uma janela de datas. Token expirado faz uma sincronização completa
  (idempotente). Eventos recorrentes externos já chegam expandidos pelas próprias APIs.
- **Cuidados:**
  - Com a tela de consentimento do Google em modo de teste, o token de renovação expira em 7 dias; publicar "em produção" antes do uso real e pedir a verificação em paralelo.
  - O Google pode não reenviar o token de renovação numa reconexão; revogar ao desconectar e nunca sobrescrever um token bom com vazio.
  - Conta que perde o acesso vira "reconectar", sem tentativa em laço.
  - Nunca logar token, código ou URL de retorno.
- **Dependências:** nenhum pacote novo no backend nem no cliente. Variáveis novas no backend: chave
  de cifra dos tokens, client Web do Google com o segredo, e segredo Web da Microsoft com a URL de
  retorno.
- **Verificação do Google:** o escopo de leitura de eventos é sensível. A verificação leva de 2 a 4
  semanas, exige política de privacidade pública, justificativa e vídeo, e começa no dia em que o
  standby acabar.

## Mapa de dependências

| Bloco | Conteúdo | Depende de | Travado por |
|---|---|---|---|
| 1 | Tabela de compromissos com RLS da casa e privacidade pessoal | padrões da Fase 2 | D3-2, D3-3 |
| 2 | Criar, editar, apagar e listar por intervalo | bloco 1 | D3-2, D3-3, D3-11 |
| 3 | Aba Agenda: lista e formulário | bloco 2 | D3-2, D3-3, D3-10, D3-12, D3-15 e a interface aprovada |
| 4 | Contas conectadas com tokens cifrados | bloco 1 | D3-7 |
| 5 | Conexão Google no backend | bloco 4 | standby de OAuth, D3-1 |
| 6 | Conexão Microsoft no backend | bloco 4 | standby de OAuth, D3-1 |
| 7 | Laço de sincronização incremental | blocos 4 a 6 | D3-4 e o standby |
| 8 | Exibição de eventos externos | blocos 3 e 7 | D3-1, D3-14 |
| 9 | Lembrete de compromisso (reaproveita o do mural) | bloco 2 | D3-6 |
| 10 | Escrever no Calendário nativo da Apple | bloco 2 | D3-5 |

Os blocos 1 a 3 (e o 9, se entrar) fecham AGENDA-01 e AGENDA-04 sem tocar em nada travado. Os blocos
4 a 8 fecham AGENDA-02 e AGENDA-03 e esperam o fim do standby.

## Rascunho de interface (resumo)

O rascunho é pré-decisão. Separa o que vale em qualquer resposta do que muda conforme a decisão, e
**não pode ser usado como contrato** antes das respostas.

**Vale em qualquer resposta:**
- **Navegação:** terceira aba, entre Mural e Casa (uso diário à esquerda, administração à direita).
  Botão flutuante de criar, no mesmo molde do mural.
- **Lista:** cronológica, agrupada por dia, com "Hoje" e "Amanhã". Cada compromisso num cartão, com
  horário ou "Dia inteiro" à esquerda. Estados de vazio, carregando e erro no molde do mural.
- **Formulário:** título obrigatório, dia inteiro, início, fim (fim antes do início dá dica inline e
  bloqueia o envio), notas que crescem sem teto. As linhas que dependem de decisão ficam num bloco
  entre "Fim" e "Notas".
- **Selos neutros**, sem cor de destaque: "Só você" ou "Casa" para visibilidade; "Google" ou
  "Outlook" para origem. Evento externo nunca mostra selo de visibilidade, porque é sempre só do
  dono.
- **Agendas conectadas:** linha na aba Casa, visível para todos (conectar a própria agenda não é ação
  de admin). Seis estados por provedor, entre eles "indisponível nesta versão", que é o estado
  durante o standby — sem botão morto.
- **Design:** zero token novo de cor, espaçamento ou tipografia; reaproveita os componentes das
  Fases 1 e 2.

## Decisões abertas

Formato: pergunta → opções → recomendação da pesquisa → custo de adiar a resposta.

### D3-1 — A sincronização externa só lê ou também escreve?

| Opção | Descrição |
|---|---|
| **A. Só leitura** (recomendada) | Eventos do Google e do Outlook aparecem no app; compromissos criados no app ficam só no app. Escopos só de leitura, verificação mais leve, sem conflito de edição, metade do código. |
| B. Bidirecional | O compromisso criado no app também vai para a agenda externa. Mais valor, mas quase dobra a superfície: escrita, mapeamento de ids, conflito de edição, escopo de escrita. |

Escolha também o escopo pedido nos consoles do Google e da Microsoft.

### D3-2 — Compartilhamento: binário ou com participantes?

| Opção | Descrição |
|---|---|
| **A. Pessoal ou casa** (recomendada) | Uma chave no formulário: "Só eu" ou "A casa toda". RLS simples, formulário enxuto. Tabela desenhada para aceitar B depois sem migração destrutiva. |
| B. Participantes explícitos | Seletor de membros por compromisso (como a menção do mural). Mais flexível; exige tabela de participantes, policy mais complexa e interface extra. |

Também em aberto: o padrão inicial do campo. O rascunho sugere abrir em "Só eu".

### D3-3 — Compromisso criado no app pode repetir?

| Opção | Descrição |
|---|---|
| A. Sem recorrência | Mais simples; consulta mensal vira recriação manual. |
| **B. Conjunto fechado** (recomendada) | Diária, semanal, quinzenal, mensal, anual, com data de fim opcional. Mesmo padrão do lembrete do mural. |
| C. Regra livre (RRULE) | Poder máximo; expansão com exceções e horário de verão é fonte clássica de erro. A pesquisa desaconselha. |

Eventos externos recorrentes chegam expandidos de qualquer forma.

### D3-4 — De quanto em quanto tempo o backend busca novidades nas agendas conectadas?

| Opção | Descrição |
|---|---|
| A. 5 min | Quase tempo real, mais chamadas. |
| **B. 15 min** (recomendada) | Agenda doméstica não muda a cada minuto; com sincronização incremental cada rodada é barata. Valor em variável de ambiente para ajustar sem novo deploy. |
| C. 60 min | Carga mínima; um compromisso criado às 13h só aparece às 14h. |

Muda também o texto de "sincronizado há…".

### D3-5 — Compromissos do app também aparecem no Calendário nativo da Apple?

| Opção | Descrição |
|---|---|
| A. Incluir já | Conveniência real, mas um pedido de permissão a mais e uma sincronização a mais. |
| **B. Adiar** (recomendada) | Fase enxuta; volta à pauta se a família sentir falta. |

### D3-6 — Compromisso da agenda dispara lembrete, como o do mural?

| Opção | Descrição |
|---|---|
| A. Incluir já | O lembrete do mural é reaproveitável quase inteiro; custo moderado. Não está nos requisitos da Agenda. |
| **B. Adiar para um adendo** (recomendada) | Fecha os 4 requisitos primeiro; o lembrete entra quando a família pedir. |

A pesquisa marca esta como a decisão mais "sua": se a família vai querer lembrete de consulta desde o
primeiro dia, A economiza um ciclo.

### D3-7 — Um membro pode conectar duas contas do mesmo provedor (pessoal e trabalho)?

| Opção | Descrição |
|---|---|
| **A. Uma por provedor** (recomendada) | Modelo simples, cobre o caso típico; o teto pode subir depois. |
| B. Várias por provedor | Flexível; complica conectar, desconectar e atribuir eventos. |

### D3-8 — Fatiar a fase por causa do standby de OAuth?

| Opção | Descrição |
|---|---|
| **A. Fazer agora a metade in-app** (recomendada) | AGENDA-01 e AGENDA-04 já, sincronização externa depois do standby. A fase fica aberta mais tempo. |
| B. Segurar a fase inteira até o standby acabar | Sem recarregar contexto depois, mas o roadmap fica parado por um bloqueio controlado pelo próprio Joel. |
| C. Trocar a ordem do roadmap (ex.: Remédios antes) | Aproveita o tempo, mas a Fase 4 tem bloqueios próprios de aparelho físico. |

Custo de adiar: alto — define o conteúdo da primeira entrega.

### D3-9 — A tela de agendas conectadas entra na fase durante o standby?

| Opção | Descrição |
|---|---|
| A. Entra, em estado "indisponível nesta versão" | Tela pronta e testada; fica sem função real por semanas. |
| **B. Não entra; vira adendo quando o standby acabar** (recomendada se D3-8 = A) | Fase menor e totalmente funcional; AGENDA-02 e AGENDA-03 não fecham nesta fase. |

### D3-10 — Só lista ou também grade de mês?

| Opção | Descrição |
|---|---|
| **A. Só lista agrupada por dia** (recomendada) | Padrão já dominado no mural. |
| B. Lista e grade de mês | Não há grade nativa que sirva a iOS e macOS; seria um componente próprio, com navegação e acessibilidade. |

Custo de adiar: baixo — a lista é pré-requisito da grade.

### D3-11 — Quem edita ou apaga um compromisso da casa criado por outro membro?

| Opção | Descrição |
|---|---|
| **A. Autor e admin** (recomendada) | Espelha o mural; reaproveita a mesma checagem do servidor. |
| B. Qualquer adulto | Alteração sem rastro gera conflito doméstico. |
| C. Só o autor | Compromisso órfão quando o autor sai da casa. |

Custo de adiar: médio — é regra de autorização da primeira entrega.

### D3-12 — Compromisso de vários dias aparece em qual dia da lista?

| Opção | Descrição |
|---|---|
| **A. Em cada dia do intervalo** (recomendada) | Com "Continua" nos dias do meio; uma viagem de 10 dias ocupa 10 seções. |
| B. Só no primeiro dia, com selo de duração | Lista limpa; o compromisso "some" dos dias do meio. |

### D3-13 — Com recorrência (só se D3-3 = B): editar uma ocorrência muda a série inteira?

| Opção | Descrição |
|---|---|
| **A. Só a série inteira** (recomendada) | Simples; "só essa semana é às 15h" obriga a apagar e recriar. |
| B. "Só esta" ou "Todas" | Exige tabela de exceções, a parte mais cara de recorrência. |

### D3-14 — Evento externo pode virar compromisso da casa?

| Opção | Descrição |
|---|---|
| **A. Não, por enquanto** (recomendada) | Fluxo manual: recriar como compromisso da casa. |
| B. Sim, com "compartilhar com a casa" | Copia o evento; risco de a cópia divergir do original sem aviso. |

### D3-15 — Quanto do passado a agenda mostra?

| Opção | Descrição |
|---|---|
| **A. De hoje em diante, com "ver anteriores" sob demanda** (recomendada) | Consultar o histórico custa um toque a mais. |
| B. Passado navegável livremente | Paginação nos dois sentidos. |

## Já resolvido pela pesquisa (não é decisão de produto)

- Tokens de terceiros só no backend, pelos fluxos descritos acima.
- Dia inteiro como data civil.
- Eventos externos expandidos pelas próprias APIs.
- Polling em vez de webhooks no MVP.
- Nenhum pacote novo.

## Riscos a confirmar na construção

- A assinatura exata da chamada de login do Google com escopo adicional na versão do SDK usada.
- Se a expansão de recorrência do Google convive com o token de sincronização incremental.
- Se adicionar permissão de calendário ao registro da Microsoft exige verificação de publicador para
  contas pessoais.
- A conexão Microsoft em aparelho físico exige backend com HTTPS público (deploy ou túnel); no
  Simulator e no macOS funciona contra o backend local.
