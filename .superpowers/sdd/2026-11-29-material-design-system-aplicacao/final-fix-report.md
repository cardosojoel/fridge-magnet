# Relatório da onda de correção final (Plano B)

BASE: 961646baa0319e3b301b2151fa22babcca9df433 (ramo feat/material-design-system)

## Achados

| Achado | Resultado |
|---|---|
| [important] Botão de nova tentativa da foto pequeno (~28 pt) | Corrigido. Novo `FMOnPhotoButtonLabel` (FMBadges.swift) = `FMOnPhotoLabel` + `.mdTouchTarget()` (48 no iPhone/iPad, 36 no Mac), usado no rótulo do Button em ComposeRecadoView. Teste `testRetryLabelMeetsMinimumTouchTarget` renderiza os dois rótulos e prova que a legenda sozinha fica abaixo do mínimo e o rótulo novo o atinge. |
| Command N com compose/detalhe abertos | Corrigido: `MuralFeedView.canStartCompose(isComposePresented:hasOpenDetail:)` e guard na ação do FAB. Teste `testComposeShortcutDoesNothingWhileComposeOrDetailIsOpen`. |
| Espaço do FAB embaixo da lista | Corrigido: `.contentMargins(.bottom, Self.fabClearance, for: .scrollContent)` com `fabClearance = MDFABMetrics.size + 2*screenMargin` (88). Teste `testFeedReservesRoomForFloatingButton`. |
| FMReminderField desabilitado + sino escalável | Corrigido: lê `isEnabled`; `FMReminderField.roles(isEnabled:)` devolve os papéis do campo desabilitado do pacote (onSurface a 0,38 para ícone/texto, 0,04 para o fundo); sino com `@ScaledMetric(relativeTo: .body)` de 24. Teste `testReminderFieldUsesDimmedRolesWhenDisabled`. |
| Texto "Tema deste aparelho" escondido do leitor | Corrigido (`accessibilityHidden(true)` no Text; o seletor já leva o mesmo texto como rótulo). Sem teste (atributo de acessibilidade). |
| Traço de selecionado no Button de memberRow | Corrigido (`accessibilityAddTraits(isSelected ? .isSelected : [])`). Sem teste. |
| `accessibilityHidden` no pino do Local e no ícone do FMOnPhotoLabel | Corrigido. Sem teste. |
| Indicador de envio do comentário | Corrigido: `RecadoDetailView.sendIndicatorSize = max(MDTouchTarget.minimum, MDIconButtonMetrics.containerSize)`. Teste `testCommentSendIndicatorTakesTheButtonSpace`. |
| Comentários desatualizados | Atualizados: RecadoCard (`.secondary` -> `onSurfaceVariant`; `.body` -> `bodyLarge`), LocationSearchView (altura "mínima" -> mesma linha `MDListItem`), ComposeRecadoView (pino de destaque -> neutro), FMComposeFields (pino neutro; "espelho" -> vizinho desenhado à mão), ArchivedRecadosView (quebra de linha), DesignTokenTests (descrição das medidas do app). Os números de linha do achado não batem com o código atual; apliquei pelo sentido de cada comentário. |
| Registrar Nova Janela, Command N e base de 7 avisos | Registrado em "Notas da integração final" no fim do plano. |

Nenhum achado precisou de mudança em `desing-system/`; nenhum foi recusado.

## Desvios

- Os números de linha do brief estavam deslocados; localizei cada trecho pelo conteúdo.
- Foi criado um tipo novo (`FMOnPhotoButtonLabel`) em vez de editar o rótulo no lugar, para a regra poder ser testada sem montar a tela inteira.

## Verificação (V do zero, derivedData temporário, apagado no fim)

- `** TEST SUCCEEDED **`; `Executed 249 tests, with 0 failures` (244 anteriores + 5 novos); pacote: `Test run with 118 tests in 14 suites passed`.
- iOS Simulator: `** BUILD SUCCEEDED **`.
- Avisos: nada antes de `fim-avisos`. Dos 8 da linha de base, 7 aparecem; o de `FMStyles.swift` (função não-Sendable) sumiu junto com o arquivo, apagado na Task 11, então a base agora tem 7.
- Checagem C (tokens antigos) nos arquivos alterados: `fim-C: 1`.
