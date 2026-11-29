# Catálogo de prompts reescritos — FridgeMagnet

> Migração do GSD para o Superpowers, 06/11/2026. Cada item abaixo reescreve **uma intenção** do
> Joel (não uma mensagem) no formato que o Superpowers consome: skill de entrada, objetivo,
> contexto mínimo, restrições, fora de escopo, critérios de aceite verificáveis e o que é
> verificação humana.
>
> - **Item entregue** não é para refazer: a reescrita serve de spec de referência para o code
>   review e para qualquer mudança futura.
> - **Item parcial ou pendente** é backlog: entra por `superpowers:brainstorming` (algo novo ou
>   ainda ambíguo), `superpowers:writing-plans` (desenho já decidido) ou
>   `superpowers:systematic-debugging` (defeito).
> - **Números P01–P26** apontam para o inventário bruto, que guarda o texto original e fica só no
>   backup local da migração, fora do repositório.

## Restrições que valem para todo item

Cada item cita as que se aplicam a ele, além das específicas.

| Código | Restrição |
|---|---|
| **R1** | **Zero-trust do cliente.** Autorização, regra de negócio e controle de acesso são decididos no backend. O cliente pode esconder um botão por conveniência, mas a defesa é a resposta do servidor. Nenhum segredo, chave de API ou detalhe de como as proteções funcionam no código do cliente. |
| **R2** | **Isolamento por casa.** Toda tabela com dado da casa carrega `household_id` e tem Row-Level Security ligada e forçada; o contexto entra por `SET LOCAL` dentro da transação da requisição. Papel, casa e autor vêm do token verificado mais o banco, nunca do corpo da requisição. |
| **R3** | **Dado sensível** (saúde, financeiro, crianças). Validação no servidor em toda escrita; tokens de terceiros (Google, Microsoft, Open Finance) só no backend, cifrados; nada sensível em log, em cache sem necessidade ou no texto de notificação que aparece na tela bloqueada. |
| **R4** | **Plataforma.** Um único target SwiftUI para iOS e macOS; Swift 6 sem aviso novo de concorrência; dependências só por SPM; pacote novo só depois da verificação de legitimidade feita pelo Joel. |
| **R5** | **Texto visível** em português do Brasil, nos componentes de cópia e de design que já existem. |
| **R6** | **Processo.** brainstorming → writing-plans → subagent-driven-development em worktree; Sonnet implementa com esforço alto, Opus revisa com esforço máximo; TDD; nada é dado como pronto sem verification-before-completion. |
| **R7** | **Verificação humana é do Joel.** Teste que depende de aparelho físico, conta Apple, segunda conta da família ou build assinado: passo a passo escrito, pedido ao Joel, e o item só vira feito quando ele relatar o resultado. |

## Resumo

| Item | Intenção | Status | Prompts |
|---|---|---|---|
| T01 | Base do produto: super-app familiar nativo, casa isolada, dogfooding | entregue | P01 |
| T02 | Pesquisa de mercado e técnica antes de detalhar módulos | entregue | P01 |
| T03 | Sonnet implementa, Opus revisa | entregue | P02, P26 |
| T04 | Zero-trust do cliente como regra de todo o projeto | entregue | P03 |
| T05 | Painéis de acompanhamento (blueprint, dashboard, fluxograma, mapa mental) | substituído | P05, P06, P26 |
| T06 | Ambiente local: pasta Pessoal, clone e workspaces do VS Code | entregue | P19, P20 |
| T07 | Itens de inicialização do Mac com nome próprio | entregue | P22 |
| T08 | Repositório pronto para ser público | entregue | P23 |
| T09 | Renomear o projeto para FridgeMagnet | parcial | P24 |
| T10 | Avaliar SDD e manter o GSD | substituído | P21 |
| T11 | SDD adaptado ao GSD + revisão geral | substituído | P25 |
| T12 | Migração para o Superpowers em 5 etapas | parcial | P26 |
| F1-01 | Login multi-provedor e conta única | parcial | P01, P04 |
| F1-02 | Casa, convite e papéis | parcial | P01, P04 |
| F1-03 | Sessão segura e revogável | entregue | P04 |
| F1-04 | Push e pedido de permissão na hora certa | parcial | P04, P18 |
| F1-05 | Perfil: gênero opcional e nome de exibição editável | entregue | P04, P13 |
| F1-06 | Correções que o uso real mostrou | entregue | P13 |
| F11-01 | Autenticação de dois fatores (TOTP) | adiado | P07, P08, P14, P26 |
| F2-01 | Mural: post, fotos, menção, reações, comentários, feed | parcial | P01, P09, P10 |
| F2-02 | Data da foto e localização no recado | entregue | P11 |
| F2-03 | Compose estilo Instagram, fixar e arquivar | parcial | P12 |
| F2-04 | Lembrete com data e hora no recado | parcial | P15, P18 |
| F3-01 | Agenda in-app (pessoal e da casa) | pendente | P01, P17 |
| F3-02 | Sincronizar Google Calendar e Outlook | adiado | P01, P16 |
| F4 | Remédios e saúde | pendente | P01 |
| F5 | Datas comemorativas e eventos surpresa | pendente | P01 |
| F6 | Financeiro | pendente | P01 |
| F7 | Ponto | pendente | P01 |
| F8 | Controle parental | pendente | P01 |
| F9 | Tema visual | pendente | P01, P04 |
| F10 | Assinatura e lançamento na App Store | pendente | P01 |

**Contagem:** 32 intenções — 11 entregues, 8 parciais, 8 pendentes, 3 substituídas, 2 adiadas pelo
Joel. Todo item parcial está nesse status só por verificação humana pendente ou por uma pendência
externa ao código, dita no próprio item.

## Conflitos entre fontes

Vale a decisão mais recente do Joel.

| Tema | Uma fonte dizia | Decisão que vale |
|---|---|---|
| Unificar contas | A pesquisa desaconselhava unir contas pelo e-mail | Unir automaticamente quando o e-mail é **verificado** pelos dois provedores (P04) |
| Convite | A pesquisa sugeria uso único e validade de 24–72 h, com aprovação do admin | Código de 6 caracteres, 7 dias, reutilizável até lotar (P04) — endurecer antes de abrir para outras famílias (F10) |
| Moderação do mural | A recomendação era o admin poder apagar recado de outro membro | Só o autor edita ou apaga (P09); o admin ganhou depois fixar e arquivar, não editar nem apagar (P12) |
| Ordem dos adendos da Fase 2 | Numeração dos planos punha EXIF e localização antes | Compose, fixar e arquivar executaram primeiro (P12) |
| 2FA | Inserida como fase urgente (P07) | Adiada até o Joel liberar (P14, P26) |
| Método de desenvolvimento | Manter o GSD (P21, 21/09); adaptar o SDD ao GSD (P25) | Tirar o GSD e usar o Superpowers (P26) |
| Decisões da Agenda | O estado do GSD citava D3-1 a D3-7 | O arquivo de decisões tem D3-1 a D3-15, todas abertas (P26) |

---

## Transversais

### T01 — Base do produto

- **Prompts:** P01 · **Status:** entregue — fundação construída e em uso nas Fases 1 e 2.
- **Skill de entrada:** referência; mudança de base entra por `brainstorming`.
- **Objetivo:** um super-app familiar nativo para iOS e macOS que centraliza a vida da casa (até 10
  pessoas), primeiro com a família do Joel e depois na App Store por assinatura.
- **Contexto mínimo:** backend próprio (Vapor + Postgres) como fonte de verdade de tudo o que é da
  casa; CloudKit só para dado pessoal de um único dono; um target SwiftUI para as duas plataformas.
- **Restrições:** R1, R2, R4.
- **Fora de escopo:** Android e Windows, Samsung Health, substituir o projeto financeiro pessoal já
  existente (os dois convivem).
- **Critérios de aceite:** a casa nunca passa de 10 membros (barrado no servidor); nenhum dado de uma
  casa aparece para outra; o mesmo código roda em iOS e macOS.

### T02 — Pesquisa antes de detalhar módulos

- **Prompts:** P01 · **Status:** entregue — pesquisa de stack, arquitetura, funcionalidades e
  armadilhas em 15/08, mais pesquisa própria em cada fase.
- **Skill de entrada:** dentro de `brainstorming` de cada fase nova (oferecer a pesquisa antes de
  propor desenho).
- **Objetivo:** cada módulo nasce de padrões atuais de mercado e de documentação oficial,
  principalmente onde há API externa ou regra de loja.
- **Critérios de aceite:** a spec de cada fase cita fontes atuais para API externa, prazo de
  aprovação e regra da App Store, e marca o que precisa ser reverificado na hora de construir.

### T03 — Sonnet implementa, Opus revisa

- **Prompts:** P02, P26 · **Status:** entregue — regra no `.claude/CLAUDE.md`, seção "Processo de
  desenvolvimento".
- **Objetivo:** qualidade de processo: construção em Claude Sonnet com esforço alto, revisão em
  Claude Opus com esforço máximo.
- **Critérios de aceite:** todo despacho de subagente informa modelo e esforço; implementadores em
  `sonnet`/`high`; revisores de tarefa, re-revisão e revisão final em `opus`/`max`.

### T04 — Zero-trust do cliente

- **Prompts:** P03 · **Status:** entregue como regra; a conformidade do código é conferida no code
  review de 06/11.
- **Objetivo:** o app nunca é a linha de defesa; o backend decide tudo o que é autorização e regra.
- **Restrições:** R1, R2, R3.
- **Critérios de aceite:** nenhuma rota aceita papel, casa ou autor vindos do corpo; toda tabela da
  casa tem RLS forçada; nenhum segredo ou chave no bundle do cliente; nenhum DTO devolve token de
  terceiro; dado financeiro e de saúde nunca em log.

### T05 — Painéis de acompanhamento

- **Prompts:** P05, P06, P26 · **Status:** substituído — os painéis de 16/08 (documento consolidado,
  JSON, dashboard, fluxograma e mapa mental) ficaram no backup; o papel de painel vivo passou para
  `estado-do-projeto-2026-11-06.md`.

### T06 — Ambiente local

- **Prompts:** P19, P20 · **Status:** entregue — o projeto vive na pasta Pessoal. Os workspaces do
  VS Code ficam fora do repositório e não foram conferidos nesta migração.

### T07 — Itens de inicialização com nome próprio

- **Prompts:** P22 · **Status:** entregue como regra global do Joel (nome `<Projeto> - <Função>`,
  lançador próprio, conferência no registro do sistema). Hoje este projeto não tem nenhum item de
  inicialização (conferido em 06/11).
- **Critérios de aceite:** um futuro servidor local do backend aparece como
  `FridgeMagnet - <Função>`, nunca como `bash` ou `node`.

### T08 — Repositório pronto para ser público

- **Prompts:** P23 · **Status:** entregue — senhas locais só por variável de ambiente, `.gitignore`
  cobrindo segredos, certificados e perfis, e histórico sem os documentos de planejamento.
- **Critérios de aceite:** `git ls-files` não lista chave, certificado, `.env` nem configuração
  local; nenhum commit do histórico contém planejamento; `docs/` não traz e-mail, Apple ID, Team ID,
  Key ID, nome de bucket, token nem senha.

### T09 — Renomear para FridgeMagnet

- **Prompts:** P24 · **Status:** parcial — código, módulos, identificador do app e papéis do banco
  renomeados em 01/10. Falta o que fica fora do repositório.
- **Skill de entrada:** `systematic-debugging` se algo falhar no aparelho; senão, checklist.
- **Pendências:** as capacidades (Sign in with Apple, Push, Time Sensitive) foram habilitadas para o
  identificador **antigo** do app; o backend usa audience e topic lidos do ambiente local, que podem
  ainda ter o valor antigo.
- **Critérios de aceite:** o identificador novo tem as três capacidades no portal da Apple; o
  backend aceita o token de login emitido para o identificador novo; push e lembrete Time Sensitive
  funcionam com o identificador novo.
- **Verificação humana (Joel):** conferir o portal e o ambiente do backend; login Apple real e um
  push real com o app novo instalado.

### T10 — Avaliar SDD e manter o GSD

- **Prompts:** P21 · **Status:** substituído pela decisão de 06/11 (P26).

### T11 — SDD adaptado ao GSD e revisão geral

- **Prompts:** P25 · **Status:** substituído — o trabalho foi parado a pedido do Joel e trocado pela
  migração completa (P26). O rascunho daquela adaptação ficou arquivado no backup.

### T12 — Migração para o Superpowers

- **Prompts:** P26 · **Status:** parcial — Etapas 1 e 2 concluídas, Etapa 3 neste catálogo; code
  review (Etapa 4) e retomada do desenvolvimento (Etapa 5) pendentes.
- **Critérios de aceite:** código de `backend/`, `client/`, `Shared/`, `scripts/` e `.vscode/` igual
  ao de antes até o fim da Etapa 4, provado por hash; nada apagado sem cópia conferida; nenhum
  identificador pessoal em `docs/`.

---

## Fase 1 — Identidade, casa e notificações

### F1-01 — Login multi-provedor e conta única

- **Prompts:** P01, P04 · **Status:** parcial — Sign in with Apple entregue e verificado pelo Joel no
  Simulator; Google e Microsoft implementados e testados contra provedores falsos, com login real
  adiado pelo standby de OAuth (F3-02).
- **Skill de entrada:** `writing-plans` quando o standby acabar (o desenho está decidido).
- **Restrições:** R1, R2, R3.
- **Fora de escopo:** IAM terceirizado.
- **Critérios de aceite:**
  - Botões na ordem Apple, Google, Microsoft.
  - O backend verifica a assinatura pelo JWKS do provedor e confere `iss`, `aud` e `exp`.
  - Um segundo provedor com o mesmo e-mail **verificado** pelos dois cai na mesma conta interna; e-mail não verificado nunca une contas.
  - Membro da casa ligado ao id interno do usuário, nunca ao identificador do provedor.
  - Botão de provedor sem configuração mostra erro tratado, sem travar o app.
- **Verificação humana (Joel):** login real com Google e com Microsoft quando o standby acabar.

### F1-02 — Casa, convite e papéis

- **Prompts:** P01, P04 · **Status:** parcial — código entregue; a verificação entre duas contas
  depende de uma segunda identidade (standby de OAuth ou segundo Apple ID).
- **Restrições:** R1, R2.
- **Fora de escopo:** aprovação do admin para cada entrada (reavaliar antes de abrir para outras
  famílias, F10).
- **Critérios de aceite:**
  - Sem casa, o app só oferece "Criar casa" ou "Entrar com código".
  - Quem cria vira admin.
  - Convite com código de 6 caracteres gerado por CSPRNG, mais link que abre o app; vale 7 dias e serve para várias pessoas até lotar.
  - Quem entra por convite vira adulto; só o admin promove ou rebaixa.
  - A 11ª entrada é recusada com mensagem clara, sob lock transacional (duas entradas simultâneas não passam de 10).
  - A casa nunca fica sem admin.
  - Membro removido perde o acesso na requisição seguinte, mesmo com token de acesso válido.
- **Verificação humana (Joel):** convite entre duas contas com o link aberto na segunda sessão;
  remover membro por gesto e ver a segunda sessão cair na tela de casa; sair como não admin; tentar
  sair como único admin e ver o bloqueio.

### F1-03 — Sessão segura e revogável

- **Prompts:** P04 · **Status:** entregue.
- **Restrições:** R1, R3.
- **Critérios de aceite:**
  - Token de acesso de 15 min; token de renovação de 30 dias guardado só como hash, trocado a cada uso; reapresentar um token já trocado revoga a família inteira de tokens.
  - Sessão no Keychain, nunca em UserDefaults.
  - Sair revoga no servidor.
  - Dez chamadas recusadas ao mesmo tempo disparam uma única renovação.

### F1-04 — Push e pedido de permissão na hora certa

- **Prompts:** P04, P18 · **Status:** parcial — infraestrutura entregue e push real provado em 22/08;
  falta o fluxo de permissão num aparelho que nunca respondeu ao pedido.
- **Restrições:** R2, R3.
- **Critérios de aceite:**
  - O pedido de permissão aparece só depois de criar ou entrar na casa, com o motivo dito.
  - Recusar não bloqueia nada e dá para reativar depois.
  - O token do aparelho é registrado a cada login e renovação, com nova tentativa e espera crescente.
  - O ambiente de push vem do tipo de build e é corrigido pelo servidor quando a Apple recusa o token.
  - Tokens de aparelho ficam escopados por casa sob RLS.
  - A rota de push de teste só existe em desenvolvimento.
- **Verificação humana (Joel):** aparelho em estado virgem — primer no momento certo, ativar pelo
  primer, depois repetir recusando.

### F1-05 — Perfil: gênero opcional e nome de exibição editável

- **Prompts:** P04, P13 · **Status:** entregue.
- **Critérios de aceite:** gênero opcional, usado só pelo tema (F9); cada um edita só o próprio nome
  de exibição; ninguém aparece como "Sem nome" quando o nome foi informado.

### F1-06 — Correções que o uso real mostrou

- **Prompts:** P13 · **Status:** entregue (correções de 17 e 18/08).
- **Skill de entrada para casos parecidos:** `systematic-debugging`.
- **Critérios de aceite (para o review):**
  - Datas trafegam no formato que o backend usa.
  - Foto ainda em envio não trava o botão de postar.
  - Login Apple funciona no Simulator.
  - O time de desenvolvedor sobrevive à regeneração do projeto Xcode por um arquivo local ignorado pelo git.
  - Cada correção tem um teste que falharia sem ela.

---

## Fase 01.1 — Autenticação de dois fatores

### F11-01 — 2FA com TOTP

- **Prompts:** P07, P08, P14, P26 · **Status:** adiado pelo Joel. O motivo original (build assinado
  sem conta de desenvolvedor) deixou de existir em 22/08; a fase continua adiada até ele liberar.
- **Skill de entrada:** `brainstorming` (faltam recuperação e experiência de cadastro) e depois
  `writing-plans`.
- **Objetivo:** uma segunda etapa opcional depois do login federado, nativa no backend, sem IAM
  terceirizado.
- **Restrições:** R1, R3.
- **Fora de escopo:** Logto ou outro provedor de identidade (decisão fechada); bloqueio de acesso por
  falta de 2FA.
- **Critérios de aceite:**
  - TOTP padrão RFC 6238, aceito por qualquer app autenticador.
  - "Obrigatório para admin" significa só aviso, nunca bloqueio.
  - Códigos de recuperação de uso único, guardados só como hash.
  - O código é pedido ao criar sessão, não a cada renovação.
  - O segredo nunca vai para log.
  - A validação do código acontece só no servidor.

---

## Fase 2 — Mural de recados

### F2-01 — Mural: post, fotos, menção, reações, comentários e feed

- **Prompts:** P01, P09, P10 · **Status:** parcial — código entregue; verificação humana pendente
  nos itens listados no estado do projeto.
- **Restrições:** R1, R2, R3, R5.
- **Fora de escopo:** moderação do admin sobre recado alheio; menção como tarefa com estado; push
  por curtida ou comentário sem menção.
- **Critérios de aceite:**
  - Recado com texto, fotos ou os dois; até 10 fotos, e a 11ª é recusada no servidor; texto sem limite rígido.
  - Só o autor edita ou apaga; outro membro, admin inclusive, recebe 403.
  - Menção por seletor da lista de membros (id, nunca texto), várias pessoas por recado.
  - Push só para quem foi mencionado, em recado ou comentário, disparado depois do commit; um token inválido não impede os outros.
  - Reações de um conjunto fechado, uma ativa por pessoa, trocar substitui.
  - Comentários em lista plana.
  - Feed cronológico por cursor: um recado novo entre duas páginas não duplica nem some.
  - Fotos em armazenamento privado: o link assinado só sai depois de o servidor conferir a casa; a confirmação do envio verifica que o arquivo chegou; link assinado nunca em log.
- **Verificação humana (Joel):** menu de editar e apagar, "ver mais" em texto longo, rolagem com mais
  de 25 recados, puxar para atualizar e erro com o backend parado; seletor de menção e push de
  menção entre aparelhos (precisa de segunda conta); trocar e remover reação, desfazer em falha de
  rede, comentar com e sem menção, link "Ver todos os N comentários".

### F2-02 — Data da foto e localização no recado

- **Prompts:** P11 · **Status:** entregue.
- **Restrições:** R1, R2.
- **Fora de escopo:** pedir permissão de Fotos ou de localização; localização em comentário.
- **Critérios de aceite:**
  - A data de captura sai do metadado da própria foto, sem permissão nova.
  - Sem metadado, o servidor devolve a data de envio.
  - A legenda "Tirada em" só aparece quando o dia difere do post.
  - A localização é texto mais coordenada escolhida por busca de endereço, sem permissão de localização.
  - O servidor confere a faixa de latitude e longitude.
  - O cartão mostra um trecho de mapa não interativo.
  - A data de captura é só exibição, nunca critério de ordem ou acesso.

### F2-03 — Compose estilo Instagram, fixar e arquivar

- **Prompts:** P12 · **Status:** parcial — código entregue; verificação humana pendente.
- **Restrições:** R1, R2, R5.
- **Fora de escopo:** teto de quantidade de recados fixados (indefinido por decisão do Joel).
- **Critérios de aceite:**
  - Compose em tela cheia: fotos primeiro, legenda que cresce sem teto de linhas, demais opções em linhas separadas, edição na mesma tela.
  - Fixar e desafixar: o autor no próprio recado, o admin em qualquer um.
  - Vários fixados, o mais recente primeiro, com selo, num bloco fora da paginação.
  - Arquivar: o autor no próprio, o admin em qualquer um; o arquivado some do mural de todos.
  - A pasta de Arquivados fica no painel do admin, e só o admin a vê e desarquiva — um autor não admin não recupera o próprio post (decisão do Joel).
  - Desarquivar devolve o recado à posição cronológica.
- **Verificação humana (Joel):** desafixar; arquivar com confirmação; remoção animada; painel de
  Arquivados só para admin; desarquivar; texto longo crescendo com rolagem; edição em tela cheia;
  paridade no macOS; falha de envio de foto com o backend parado mantendo a tela aberta.

### F2-04 — Lembrete com data e hora no recado

- **Prompts:** P15, P18 · **Status:** parcial — código entregue e entrega pontual provada no
  Simulator; falta a confirmação visual do banner.
- **Restrições:** R1, R2, R3, R5.
- **Fora de escopo:** lembrete por push remoto (cada aparelho agenda o próprio); quem nunca abre o
  app até a hora do disparo não recebe naquele aparelho (limitação aceita).
- **Critérios de aceite:**
  - O autor define data e hora do evento e uma antecedência do conjunto fechado: na hora, 5 min, 15 min, 30 min, 1 h ou 1 dia.
  - Cada aparelho da casa agenda uma notificação local com identificador derivado do recado, autor inclusive; disparo que já passou é pulado.
  - A reconciliação nunca cancela o lembrete de um recado que só não veio nesta página.
  - Arquivar, apagar ou remover o lembrete cancela no aparelho.
  - O banner traz adiar 5, 10, 15 e 20 min, reagendando a partir de agora, individual por aparelho; nível Time Sensitive.
  - Nenhum segundo pedido de permissão além do primer da Fase 1.
  - Na edição, campo ausente preserva, nulo remove e par novo revalida.
- **Ponto para o review:** o texto do lembrete na tela bloqueada pode expor assunto sensível (R3).
- **Verificação humana (Joel):** banner persistente, passagem pelo modo Foco, toque longo mostrando
  as quatro opções de adiar.

---

## Fase 3 — Agenda

### F3-01 — Agenda in-app

- **Prompts:** P01, P17 · **Status:** pendente — pesquisa, mapa de dependências e rascunho de
  interface prontos; nenhuma das 15 decisões respondida; nenhuma implementação iniciada (instrução do
  Joel).
- **Skill de entrada:** `brainstorming`, a partir de `fase-03-agenda-entrada.md`, começando pelas
  decisões D3-1 a D3-15.
- **Objetivo:** cada membro cria compromissos só dele ou da casa, e os da casa aparecem para todos
  (AGENDA-01 e AGENDA-04).
- **Restrições:** R1, R2, R5.
- **Fora de escopo (até decidir):** sincronização externa (F3-02), calendário nativo da Apple,
  lembrete de compromisso.
- **Critérios de aceite (rascunho, dependem das decisões):**
  - Compromisso pessoal é invisível para outro membro da **mesma** casa por RLS, com a cláusula de usuário dentro da mesma policy da casa.
  - O da casa aparece para todos.
  - Dia inteiro é guardado como data civil e não muda de dia por fuso.
  - O servidor recusa fim antes do início.
  - Quem edita e apaga segue a decisão D3-11.

### F3-02 — Sincronizar Google Calendar e Outlook

- **Prompts:** P01, P16 · **Status:** adiado pelo Joel — OAuth de Google e Microsoft em standby até o
  MVP fechar; o MVP segue só com Apple/iCloud.
- **Skill de entrada:** `brainstorming` no dia em que o standby acabar (D3-1, D3-4, D3-7 e D3-9 mudam
  o desenho).
- **Restrições:** R1, R2, R3.
- **Critérios de aceite:**
  - Tokens de calendário só no backend, cifrados em repouso, nunca devolvidos em DTO nem logados.
  - Google conecta por código de servidor de uso único trocado na hora.
  - Microsoft conecta por fluxo web no backend com `state` de uso único.
  - Sincronização incremental por polling: token expirado faz sincronização completa, sem erro silencioso.
  - Conta que perde o acesso vira "reconectar", sem nova tentativa em laço.
  - Escopo mínimo de leitura se D3-1 for só leitura.
- **Dependência externa:** a verificação de escopo sensível do Google leva de 2 a 4 semanas e deve ser
  pedida no mesmo dia em que o standby acabar.

---

## Fases 4 a 10 — backlog do pedido inicial

Todos pendentes, com entrada por `superpowers:brainstorming`. Os critérios abaixo são o mínimo que o
pedido e a pesquisa já fixaram; o restante sai do brainstorming de cada fase.

### F4 — Remédios e saúde

- **Prompts:** P01.
- **Objetivo:** MED-01 a MED-04 e HEALTH-01 a HEALTH-02, no modelo do app Medicamentos da Apple.
- **Restrições:** R1, R3, R4.
- **Fora de escopo:** escrever no HealthKit; Critical Alerts; base de interações medicamentosas.
- **Critérios de aceite:**
  - A notificação local é a fonte da hora; dose marcada como tomada ou pulada; lembrete de dose perdida.
  - Dado do HealthKit lido ao vivo no aparelho, nunca guardado no backend nem no CloudKit.
  - Esquema próprio de remédio, com a dúvida sobre a regra 5.1.3 da loja confirmada com a Apple antes de fechar.
  - Texto genérico na tela bloqueada.
- **Verificação humana (Joel):** aparelho físico com HealthKit; lembrete que dispara depois de fechar o
  app à força e esperar 24 h.

### F5 — Datas comemorativas e eventos surpresa

- **Prompts:** P01.
- **Restrições:** R1, R2.
- **Critérios de aceite:** o homenageado nunca recebe o conteúdo — nem no mural, nem em notificação,
  nem em busca —, com filtro no servidor e no envio de push; mecanismo separado do controle
  parental.

### F6 — Financeiro

- **Prompts:** P01.
- **Restrições:** R1, R3.
- **Fora de escopo:** iniciar pagamento; conexão direta com banco sem agregador regulado.
- **Critérios de aceite:**
  - Lançamento manual primeiro, com resumo consolidado.
  - Open Finance só por agregador regulado e depois de cotação real.
  - Credencial bancária nunca passa pelo app.
  - Nada financeiro em log ou cache sem necessidade.

### F7 — Ponto

- **Prompts:** P01.
- **Restrições:** R1, R2.
- **Fora de escopo:** conformidade de registrador oficial de ponto.
- **Critérios de aceite:**
  - Entrada e saída, almoço fixo sem batida, horário por pessoa, saldo inicial de horas extras e saldo calculado.
  - Cada membro só vê e controla o próprio ponto, por regra no banco.

### F8 — Controle parental

- **Prompts:** P01.
- **Restrições:** R1, R3.
- **Critérios de aceite:**
  - Usa os frameworks nativos da Apple.
  - Tela de transparência para a criança dizendo o que é supervisionado.
  - Consentimento dos pais separado dos termos gerais.
  - Depende de a criança ter Apple ID supervisionado no Compartilhamento Familiar.

### F9 — Tema visual

- **Prompts:** P01, P04 (o gênero já é coletado).
- **Critérios de aceite:** tema padrão pelo gênero informado no cadastro (rosa ou azul-escuro
  translúcido, materiais nativos); troca manual a qualquer momento nas configurações.

### F10 — Assinatura e lançamento

- **Prompts:** P01.
- **Restrições:** R1, R3.
- **Critérios de aceite:**
  - Assinatura via StoreKit 2 cobrindo a casa toda, propagada pelo backend a partir das notificações do servidor da App Store.
  - Revisão de LGPD com relatório de impacto antes de abrir para outras famílias.
  - Convite endurecido: uso único, validade curta e aviso ao admin.
  - Botão de restaurar compras visível.
