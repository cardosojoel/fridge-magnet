import MaterialDesign

/// Papéis de cor do arco de progresso quando o fundo atrás dele não é a superfície do esquema.
/// O estilo circular da raiz pinta o arco com `primary` e ignora `.tint`; sobre foto
/// escurecida, botão preto e branco ou botão de cor cheia, cada lugar escolhe o papel que
/// contrasta com o seu fundo (cada par é conferido em `FMProgressRolesTests`).
enum FMProgressRoles {
    /// Disco de superfície inversa sobre a foto em envio (o véu escuro não garante contraste).
    static let onPhotoDisc: (background: MDColorRole, indicator: MDColorRole) = (.inverseSurface, .inverseOnSurface)
    /// Botão da Apple: preto no claro, branco no escuro (cores da Apple, fora do esquema).
    static let onAppleButton: MDColorRole = .inverseOnSurface
    /// Botões de cor cheia (`accentColor`, que o tema da raiz aponta para `primary`).
    static let onAccentButton: (background: MDColorRole, indicator: MDColorRole) = (.primary, .onPrimary)
}
