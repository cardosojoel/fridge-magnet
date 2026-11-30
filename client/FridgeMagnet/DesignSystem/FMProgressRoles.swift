import MaterialDesign

/// Papel de cor do arco de progresso quando o fundo atrás dele não é a superfície do esquema.
/// O estilo circular da raiz pinta o arco com `primary` e ignora `.tint`; sobre a foto em envio o
/// véu escuro não garante contraste, então o disco de superfície inversa leva o seu próprio papel
/// (o par é conferido em `FMProgressRolesTests`).
///
/// Cuidado: `.tint` não muda a cor de destaque do sistema, só `.fill(.tint)` e os controles
/// nativos. Essa cor continua sendo a do sistema, nunca o `primary` do tema.
enum FMProgressRoles {
    /// Disco de superfície inversa sobre a foto em envio (o véu escuro não garante contraste).
    static let onPhotoDisc: (background: MDColorRole, indicator: MDColorRole) = (.inverseSurface, .inverseOnSurface)
}
