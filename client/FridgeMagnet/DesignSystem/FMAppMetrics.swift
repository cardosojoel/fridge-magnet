import CoreGraphics

/// Medidas que são do app e não do Material (as do Material moram no pacote `MaterialDesign`).
/// Dimensões de componente declaradas, não valores da escala de espaçamento.
enum FMAppMetrics {
    /// Altura mínima de linha da lista de membros da casa, para caber avatar + nome +
    /// selo de papel sem violar o alvo de toque mínimo na área de toque da linha.
    static let memberRowMinHeight: CGFloat = 56
    /// Lado da miniatura de foto em preparo no compose; tamanho adotado por conveniência de
    /// leiaute (02-UI-SPEC.md só descreve o carrossel publicado, não a miniatura em edição).
    static let stagedPhotoThumbnailSize: CGFloat = 96
    /// Largura mínima da folha grande de compose no macOS (02-UI-SPEC.md § Addendum 2, D-13
    /// "Presentation": 560×640pt).
    static let composeSheetMinWidth: CGFloat = 560
    /// Altura mínima da folha grande de compose no macOS (mesma linha do contrato acima).
    static let composeSheetMinHeight: CGFloat = 640
    /// Altura mínima do convite de foto vazio do compose (02-UI-SPEC.md § Addendum 2, D-13).
    static let composePhotoInviteMinHeight: CGFloat = 200
    /// Altura fixa do trecho de mapa da localização de um recado (02-UI-SPEC.md § Native
    /// Materials, Addendum D-12: "fixed 120pt height").
    static let locationPreviewHeight: CGFloat = 120
    /// Altura mínima igualada dos botões de login (Apple, Google, Microsoft), do desenho do
    /// design system Material.
    static let loginButtonMinHeight: CGFloat = 48
}
