import MaterialDesign

/// Papéis de cor do arco de progresso quando o fundo atrás dele não é a superfície do esquema.
/// O estilo circular da raiz pinta o arco com `primary` e ignora `.tint`; sobre foto
/// escurecida, botão preto e branco ou botão de cor cheia, cada lugar escolhe o papel que
/// contrasta com o seu fundo (cada par é conferido em `FMProgressRolesTests`).
///
/// Cuidado: `.tint` não muda `Color.accentColor`, só `.fill(.tint)` e os controles nativos.
/// `Color.accentColor` continua sendo a cor de destaque do sistema, nunca o `primary` do tema.
enum FMProgressRoles {
    /// Disco de superfície inversa sobre a foto em envio (o véu escuro não garante contraste).
    static let onPhotoDisc: (background: MDColorRole, indicator: MDColorRole) = (.inverseSurface, .inverseOnSurface)
    /// Botão da Apple: preto no claro, branco no escuro (cores da Apple, fora do esquema).
    static let onAppleButton: MDColorRole = .inverseOnSurface
    /// Botões Google e Microsoft de hoje: o fundo vem de `FMColor.jkAccent` (`Color.accentColor`), que
    /// NÃO segue o tema (o projeto não tem asset AccentColor): é o azul do sistema no iOS e a cor de
    /// destaque escolhida nos Ajustes no Mac. `onPrimary` (branco no claro) só contrasta com o azul do
    /// sistema do iOS (`FMProgressRolesTests`); no Mac, com destaque amarelo ou laranja, o arco fica
    /// fraco. Transitório: a Task 6 troca esses botões para `.outlined` (fundo de superfície, onde o
    /// `primary` da raiz já contrasta) e a Task 11 remove este papel.
    static let onAccentButton: MDColorRole = .onPrimary
}
