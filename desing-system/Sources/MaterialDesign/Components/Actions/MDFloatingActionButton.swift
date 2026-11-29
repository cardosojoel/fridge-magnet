// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/latest/sass/_md-comp-fab.scss:21-27, _md-comp-fab-primary-container.scss:23-37 e _md-comp-extended-fab.scss:22-34 (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt). A margem de 16 vem da documentação Android (material-components-android, docs/components/FloatingActionButton.md:231).
import SwiftUI

/// Medidas do botão flutuante (56) e da versão estendida.
public enum MDFABMetrics {
    public static let size: CGFloat = 56
    public static let iconSize: CGFloat = 24
    /// Altura mínima do botão estendido: cresce com a letra grande.
    public static let extendedHeight: CGFloat = 56
    public static let extendedLeadingSpace: CGFloat = 16
    public static let extendedTrailingSpace: CGFloat = 20
    public static let extendedIconLabelSpace: CGFloat = 12
    /// Distância até a borda da tela (documentação Android).
    public static let screenMargin: CGFloat = 16
    public static let corner: MDCorner = .large
    public static let extendedLabel: MDTypeRole = .labelLarge
}

/// Cores do botão flutuante: contêiner primário, nível 3 e nível 4 com o ponteiro em cima.
public enum MDFABColors {
    public static let standard = MDComponentColors(
        container: MDRoleStyle(.primaryContainer), content: MDRoleStyle(.onPrimaryContainer), outline: nil,
        stateLayer: .onPrimaryContainer, elevation: .level3, hoveredElevation: .level4
    )
}

private struct MDFABButtonStyle: ButtonStyle {
    let extended: Bool

    func makeBody(configuration: Configuration) -> some View {
        MDInteractiveSurface(
            colors: MDFABColors.standard,
            shape: MDRoundedShape(MDFABMetrics.corner),
            isPressed: configuration.isPressed
        ) {
            if extended {
                configuration.label
                    .mdTypography(MDFABMetrics.extendedLabel)
                    .padding(.leading, MDFABMetrics.extendedLeadingSpace)
                    .padding(.trailing, MDFABMetrics.extendedTrailingSpace)
                    .frame(minHeight: MDFABMetrics.extendedHeight)
            } else {
                configuration.label
                    .frame(width: MDFABMetrics.size, height: MDFABMetrics.size)
            }
        }
    }
}

/// Botão flutuante de ação, só com ícone (56 × 56, canto 16, nível 3).
public struct MDFAB: View {
    private let systemImage: String
    private let accessibilityLabel: String
    private let action: () -> Void

    public init(systemImage: String, accessibilityLabel: String, action: @escaping () -> Void) {
        self.systemImage = systemImage
        self.accessibilityLabel = accessibilityLabel
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .resizable()
                .scaledToFit()
                .frame(width: MDFABMetrics.iconSize, height: MDFABMetrics.iconSize)
        }
        .buttonStyle(MDFABButtonStyle(extended: false))
        .accessibilityLabel(accessibilityLabel)
    }
}

/// Botão flutuante estendido: ícone de 24, espaço de 12 e rótulo em label-large; o texto entra como parâmetro.
public struct MDExtendedFAB: View {
    private let title: String
    private let systemImage: String
    private let action: () -> Void
    @ScaledMetric(relativeTo: .subheadline) private var iconSize = MDFABMetrics.iconSize

    public init(title: String, systemImage: String, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: MDFABMetrics.extendedIconLabelSpace) {
                Image(systemName: systemImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: iconSize, height: iconSize)
                    .accessibilityHidden(true)
                Text(verbatim: title)
            }
        }
        .buttonStyle(MDFABButtonStyle(extended: true))
    }
}

extension View {
    /// Sobrepõe o botão flutuante no canto inferior final (o do fim da leitura), a 16 da borda da área segura.
    public func mdFloatingActionButton<FAB: View>(@ViewBuilder _ fab: () -> FAB) -> some View {
        overlay(alignment: .bottomTrailing) {
            fab().padding(MDFABMetrics.screenMargin)
        }
    }
}
