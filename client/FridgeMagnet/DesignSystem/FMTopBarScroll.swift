import SwiftUI

/// Quando a barra superior do Material (`MDTopAppBar`) deve aparecer "rolada": só quando há
/// conteúdo por baixo dela.
enum FMTopBarScroll {
    /// O deslocamento é medido a partir do recuo de cima (área segura, barra): puxar para
    /// atualizar e o repique no topo dão deslocamento negativo além do recuo e não contam.
    static func isScrolled(contentOffsetY: CGFloat, topInset: CGFloat) -> Bool {
        contentOffsetY + topInset > 0.5
    }
}

extension View {
    /// Acompanha a rolagem desta lista e grava em `isScrolled` se há conteúdo por baixo da
    /// barra superior, para usar com `MDTopAppBar(title:isScrolled:)`.
    func fmTracksTopBarScroll(_ isScrolled: Binding<Bool>) -> some View {
        onScrollGeometryChange(
            for: Bool.self,
            of: { FMTopBarScroll.isScrolled(contentOffsetY: $0.contentOffset.y, topInset: $0.contentInsets.top) },
            action: { isScrolled.wrappedValue = $1 }
        )
    }
}
