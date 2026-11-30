# Decisões do Joel sobre os achados do code review — 29/11/2026

Respostas dele, dadas em conversa, às oito perguntas levantadas pelo code review de 06/11/2026 e
pelos planos de correção. Valem como decisão de produto: nos planos, entram como
"decisão do Joel de 29/11/2026", não como decisão do planejador.

| # | Assunto | Achado | Decisão do Joel |
|---|---|---|---|
| 1 | Uma casa por pessoa | A5 | **Sim.** Quem já pertence a uma casa não entra em outra (mesma recusa que criar casa já dá), e o banco garante uma casa por pessoa. |
| 2 | Último membro sai da casa | A8 | **Apagar a casa, com confirmação.** Quem está sozinho consegue sair; a saída apaga a casa e o que há nela, depois de uma confirmação explícita no app. |
| 3 | Texto do recado na tela bloqueada | A15 | **Texto genérico.** O aviso não leva trecho do recado (por exemplo, "Fulano marcou você num recado"). Vale para a menção e para o lembrete. |
| 4 | Sair da conta sem rede | A1/A2 | **Desregistrar o aparelho ao sair.** Ao sair da conta, o app desregistra o aparelho no sistema de avisos, para ele parar de receber os avisos da conta anterior mesmo que o servidor não tenha sido avisado. |
| 5 | Onde fica "Sair da conta" | A2 | **Nas duas telas:** na aba Casa e na tela de quem ainda não tem casa (criar casa ou entrar com código). |
| 6 | Remover um membro | A6 | **Revogar todos os convites vivos da casa.** |
| 7 | Gerar novo código de convite | A6/A7 | **Com confirmação, revogando todos os códigos vivos da casa.** |
| 8 | Foto de recado arquivado | A9 | **Aceito** que um link de foto emitido antes do arquivamento continue abrindo por até 1 hora. |

Continuam sem resposta (cada plano deve manter em "Perguntas abertas", com a opção que o plano
adotou por padrão):

- Quem sai da casa por conta própria pode voltar com o mesmo código enquanto ele valer?
- Ao editar as marcações de um recado antigo, a marcação de quem já saiu da casa some ou é
  preservada?
- Aparelho em que o app não é aberto pode ainda tocar o lembrete de um recado apagado?
