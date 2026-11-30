# Estado do projeto — FridgeMagnet, 06/11/2026

> Retrato do projeto no dia da migração do GSD para o Superpowers. Substitui o painel e o estado
> que o GSD mantinha. O histórico completo do planejamento (pesquisas, decisões, planos,
> resumos e o registro de pendências) fica no backup local da migração, fora do repositório,
> e o texto original dos pedidos do Joel também. Os itens citados como F1-01, F2-03 e assim por
> diante estão em `prompts-reescritos.md`.

## Visão

FridgeMagnet é um super-app familiar nativo para iOS e macOS Tahoe, com visual inspirado no
Instagram, que centraliza a vida doméstica de uma família de até 10 pessoas: mural de recados,
agenda, remédios, saúde, financeiro, ponto, controle parental e eventos surpresa. A família do Joel
é a primeira casa (dogfooding); depois o app vai para a App Store por assinatura. O projeto se
chamava JK Lar até 01/10/2026.

**Core value:** a família inteira entra com a própria conta (Microsoft, Gmail ou iCloud), forma a
"casa" e se coordena num único lugar confiável no dia a dia — recados, agenda e remédios — sem
depender de vários apps soltos.

## Constraints

- **Plataforma:** só iOS e macOS Tahoe, nativo em Swift/SwiftUI, um único target.
- **Autenticação:** Microsoft, Gmail e iCloud (Sign in with Apple).
- **Saúde:** só Apple HealthKit no MVP.
- **Financeiro:** Open Finance Brasil, por agregador regulado.
- **Negócio:** assinatura pela App Store, casas de até 10 membros.
- **Processo:** Sonnet implementa com esforço alto, Opus revisa com esforço máximo; Superpowers como
  método (seção "Processo de desenvolvimento" do `.claude/CLAUDE.md`).
- **Segurança (zero-trust do cliente):** autorização, regra de negócio e controle de acesso sempre no
  backend, com RLS por `household_id`. Nada de segredo, chave ou detalhe de proteção no cliente.
  Tokens de terceiros nunca no aparelho. Nada financeiro ou de saúde em log ou cache sem
  necessidade.

## Código e testes

- **Ramo** `main` no commit `e702361`, igual ao remoto. O backend é Vapor + Postgres com RLS; o
  cliente é SwiftUI; os tipos compartilhados ficam em `Shared/`.
- **Testes de 06/11/2026, madrugada:**
  - Backend: 230 testes, 0 falhas, contra um Postgres local descartável.
  - Cliente: 201 testes, 0 falhas no macOS.
  - O compilador do cliente deu 11 avisos distintos no código do projeto, a maioria de concorrência do Swift 6.

## Fases

| Fase | Situação | Requisitos |
|---|---|---|
| 1 — Identidade, casa e notificações | 12 de 12 planos no `main`. Fechamento formal depende da verificação humana abaixo | IDENT-01 a IDENT-06 |
| 01.1 — Autenticação de dois fatores (TOTP) | **Adiada pelo Joel.** Só a discussão de contexto existe; nenhum plano | sem ID |
| 2 — Mural de recados | 15 de 15 planos no `main`, incluindo os 3 adendos (data da foto e localização; compose, fixar e arquivar; lembrete). Fechamento formal depende da verificação humana abaixo | MURAL-01 a MURAL-05 |
| 3 — Agenda | Pesquisa, mapa de dependências e rascunho de interface prontos. **15 decisões abertas** (D3-1 a D3-15). Nenhum plano; nenhuma implementação iniciada, por instrução do Joel | AGENDA-01 a AGENDA-04 |
| 4 — Remédios e saúde | Não iniciada | MED-01 a MED-04, HEALTH-01 a HEALTH-02 |
| 5 — Eventos surpresa | Não iniciada | EVENT-01 a EVENT-04 |
| 6 — Financeiro | Não iniciada. Depende de cotação de agregador Open Finance | FIN-01 a FIN-03 |
| 7 — Ponto | Não iniciada | PONTO-01 a PONTO-06 |
| 8 — Controle parental | Não iniciada. Depende de as crianças terem Apple ID supervisionado | PARENT-01 a PARENT-03 |
| 9 — Tema visual | Não iniciada (o gênero já é coletado no cadastro) | THEME-01 a THEME-02 |
| 10 — Assinatura e lançamento | Não iniciada | SUB-01 a SUB-02 |

## Verificação humana pendente

Tudo abaixo depende do Joel (aparelho físico, conta Apple, segunda conta da família ou build
assinado). Nada aqui conta como feito até ele relatar o resultado.

### Fase 1

| # | O que falta verificar | Bloqueio atual |
|---|---|---|
| 1 | Login real com Google e com Microsoft (F1-01) | Standby de OAuth |
| 2 | Convite entre duas contas: abrir o link na segunda sessão e ver a lista com 2 membros e os selos (F1-02) | Segunda conta |
| 3 | Remover membro por gesto, segunda sessão caindo na tela de casa; sair como não admin; tentar sair como único admin e ver o bloqueio (F1-02) | Segunda conta |
| 4 | Fluxo de permissão em aparelho virgem: primer na hora certa, ativar pelo primer, depois repetir recusando (F1-04) | Aparelho sem permissão prévia |

### Fase 2

| # | O que falta verificar | Bloqueio atual |
|---|---|---|
| 5 | Menu de editar e apagar, "ver mais" em texto longo, rolagem com 25+ recados, puxar para atualizar, erro com o backend parado (F2-01) | Nenhum |
| 6 | Seletor de menção no app e push de menção entre aparelhos (F2-01) | Segunda conta para o push |
| 7 | Trocar e remover reação, desfazer em falha de rede, comentar com e sem menção, "Ver todos os N comentários", push de menção em comentário (F2-01) | Segunda conta para o push |
| 8 | Desafixar, arquivar com confirmação, remoção animada, painel de Arquivados só para admin, desarquivar voltando à posição (F2-03) | Nenhum |
| 9 | Texto longo crescendo com a tela, edição em tela cheia, paridade no macOS, falha de envio de foto com o backend parado (F2-03) | Nenhum |
| 10 | Banner do lembrete: persistência, passagem pelo modo Foco, toque longo mostrando adiar 5/10/15/20 min (F2-04) | Nenhum |

**Já verificados pelo Joel** (só para registro):
- login Apple real no Simulator, com criação da casa e o selo de admin;
- foto real no armazenamento de produção, exibida no feed;
- reação com emoji e fixar;
- push real entregue pela Apple;
- lembrete disparado na hora certa duas vezes.

## Decisões que seguram o andamento

- **2FA (Fase 01.1) adiada.** Foi inserida como urgente em 17/08 (TOTP nativo no backend, sem
  provedor de identidade terceirizado; obrigatória só para admin, e "obrigatória" quer dizer só
  aviso, nunca bloqueio). Depois foi adiada pelo Joel até haver build assinado. Esse bloqueio deixou
  de existir em 22/08, quando as capacidades do app foram habilitadas na conta de desenvolvedor, mas
  a fase continua adiada até ele liberar.
- **Standby de OAuth.** Desde 19/08, o login e a agenda de Google e Microsoft ficam para depois de o
  MVP fechar; o MVP segue só com Apple/iCloud. Consequências:
  - os botões de Google e Microsoft mostram erro tratado;
  - a sincronização externa da Agenda (AGENDA-02 e AGENDA-03) está parada;
  - os testes entre duas contas dependem de um segundo Apple ID;
  - a verificação do Google (2 a 4 semanas) só começa quando o standby acabar.
- **Fase 3 sem implementação** até as decisões D3-1 a D3-15 serem respondidas (ver
  `fase-03-agenda-entrada.md`).

## Pendências fora do código

- **Troca de nome:** o identificador novo do app precisa das capacidades Sign in with Apple, Push e
  Time Sensitive no portal da Apple, e o ambiente do backend precisa do audience e do topic novos
  (T09). Os testes automatizados não cobrem isso.
- **Fase 4:** confirmar com a Apple que o esquema próprio de remédio pode ficar no CloudKit antes de
  fechar o desenho.
- **Fase 6:** cotação real de agregador Open Finance antes de planejar.
- **Fase 8:** confirmar a configuração de Compartilhamento Familiar das crianças.
- **Antes de abrir para outras famílias:** revisão de LGPD, consentimento parental separado e convite
  endurecido.

## Onde está cada coisa

| O quê | Onde |
|---|---|
| Método de trabalho e regras do projeto | `.claude/CLAUDE.md` (local, fora do git) |
| Catálogo de intenções reescritas | `docs/superpowers/specs/prompts-reescritos.md` |
| Entrada para o brainstorming da Agenda | `docs/superpowers/specs/fase-03-agenda-entrada.md` |
| Specs e planos novos | `docs/superpowers/specs/` e `docs/superpowers/plans/` |
| Histórico completo do GSD e texto original dos pedidos | backup local da migração (ignorado pelo git) |
