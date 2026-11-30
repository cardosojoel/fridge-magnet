import MaterialDesign
import SwiftUI

/// Medidas do esqueleto de carregamento do feed e das listas.
enum FMSkeleton {
    /// Quantos cartões de esqueleto aparecem enquanto a lista carrega.
    static let rowCount = 3
    /// Altura de um cartão de esqueleto: a linha mínima de membro mais o recuo do cartão nos
    /// dois lados (56 + 2 × 16 = 88), a mesma pegada do cartão vazio de antes.
    static let feedCardHeight: CGFloat = FMAppMetrics.memberRowMinHeight + 2 * MDCardMetrics.padding
}

/// Bloco de esqueleto com a forma do cartão, pulsando; escondido do VoiceOver (a região que o
/// contém é quem diz "carregando").
struct FMSkeletonCard: View {
    let height: CGFloat

    init(height: CGFloat) {
        self.height = height
    }

    var body: some View {
        MDSkeletonBlock(height: height, corner: MDCardMetrics.corner)
            .mdSkeleton(isActive: true)
    }
}

/// Retângulo de esqueleto no lugar de uma foto que ainda está carregando; ocupa o espaço que
/// o pai der.
struct FMPhotoPlaceholder: View {
    init() {}

    var body: some View {
        Rectangle()
            .fill(MDRoleStyle(MDSkeleton.fill))
            .mdSkeleton(isActive: true)
    }
}
