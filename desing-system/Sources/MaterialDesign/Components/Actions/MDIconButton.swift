// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/latest/sass/_md-comp-icon-button-small.scss:22,24,28,40 e _md-comp-icon-button-{standard,filled,tonal,outlined}.scss (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt). Contorno com o papel `outline` (desvio deliberado do plano: 3:1 de contraste).
import SwiftUI

/// Os quatro tipos de botão de ícone do Material 3.
public enum MDIconButtonVariant: String, CaseIterable, Sendable {
    case standard, filled, tonal, outlined

    /// Cores do botão de ícone. `isSelected == nil` é botão comum (usa as cores do estado "desligado",
    /// menos no filled, que é preenchido); `true`/`false` é botão de alternância.
    /// No outlined, ligado troca o contorno por um contêiner `inverseSurface`: a seleção aparece na forma, não só na cor.
    ///
    /// Atenção, alternância no standard, filled e tonal: a diferença entre ligado e desligado é só de cor
    /// (no standard nem há contêiner). Para haver um sinal além da cor, quem usa troca o símbolo pela versão
    /// `.fill` quando ligado (`heart` para `heart.fill`). Emoji ignora a cor do conteúdo, então uma reação com
    /// emoji deve usar `.outlined` (o contêiner aparece ao ligar) ou outro sinal de forma.
    public func colors(isSelected: Bool?) -> MDComponentColors {
        switch self {
        case .standard:
            isSelected == true
                ? Self.make(nil, .primary, nil, .primary)
                : Self.make(nil, .onSurfaceVariant, nil, .onSurfaceVariant)
        case .filled:
            isSelected == false
                ? Self.make(.surfaceContainer, .onSurfaceVariant, nil, .onSurfaceVariant)
                : Self.make(.primary, .onPrimary, nil, .onPrimary)
        case .tonal:
            isSelected == true
                ? Self.make(.secondary, .onSecondary, nil, .onSecondary)
                : Self.make(.secondaryContainer, .onSecondaryContainer, nil, .onSecondaryContainer)
        case .outlined:
            isSelected == true
                ? Self.make(.inverseSurface, .inverseOnSurface, nil, .inverseOnSurface)
                : Self.make(nil, .onSurfaceVariant, .outline, .onSurfaceVariant)
        }
    }

    private static func make(_ container: MDColorRole?, _ content: MDColorRole, _ outline: MDColorRole?, _ layer: MDColorRole) -> MDComponentColors {
        MDComponentColors(container: container.map { MDRoleStyle($0) }, content: MDRoleStyle(content),
                          outline: outline.map { MDRoleStyle($0) }, stateLayer: layer, elevation: .level0)
    }
}

/// Medidas do botão de ícone no tamanho small (`md.comp.icon-button.small.*`).
public enum MDIconButtonMetrics {
    public static let containerSize: CGFloat = 40
    public static let iconSize: CGFloat = 24
    public static let corner: MDCorner = .full
}

/// Estilo do botão de ícone: ícone de 24 (imagem redimensionável cabe nele) centrado num contêiner de 40; a área de toque de 48 vem da superfície.
/// Com `isSelected == true` acrescenta o traço `.isSelected`, também para quem usa o estilo direto num `Button`.
public struct MDIconButtonStyle: ButtonStyle {
    private let variant: MDIconButtonVariant
    private let isSelected: Bool?

    public init(_ variant: MDIconButtonVariant = .standard, isSelected: Bool? = nil) {
        self.variant = variant
        self.isSelected = isSelected
    }

    /// Traço de acessibilidade da alternância: só `true` anuncia "selecionado"; `false` e `nil` não acrescentam nada.
    static func selectionTraits(isSelected: Bool?) -> AccessibilityTraits {
        isSelected == true ? .isSelected : []
    }

    public func makeBody(configuration: Configuration) -> some View {
        MDInteractiveSurface(
            colors: variant.colors(isSelected: isSelected),
            shape: MDRoundedShape(MDIconButtonMetrics.corner),
            isPressed: configuration.isPressed
        ) {
            configuration.label
                .scaledToFit()
                // Emoji ou texto como ícone não é redimensionável: encolhe para caber no quadro de 24 em vez de vazar dele.
                .lineLimit(1)
                .minimumScaleFactor(0.1)
                .frame(width: MDIconButtonMetrics.iconSize, height: MDIconButtonMetrics.iconSize)
                .frame(width: MDIconButtonMetrics.containerSize, height: MDIconButtonMetrics.containerSize)
        }
        .accessibilityAddTraits(Self.selectionTraits(isSelected: isSelected))
    }
}

/// Botão de ícone pronto: `Button` com o estilo do Material e texto de acessibilidade. O traço de selecionado vem do estilo.
/// O ícone pode ser qualquer view, inclusive um emoji.
///
/// Numa alternância (`isSelected` diferente de `nil`), quem usa deve dar um sinal além da cor: troque o símbolo
/// pela versão `.fill` quando ligado (`heart` para `heart.fill`). Um emoji não muda de cor, então reação com
/// emoji usa a variante `.outlined`, em que o contêiner aparece ao ligar. Ver `MDIconButtonVariant.colors(isSelected:)`.
public struct MDIconButton<Icon: View>: View {
    private let accessibilityLabel: String
    private let variant: MDIconButtonVariant
    private let isSelected: Bool?
    private let action: () -> Void
    private let icon: Icon

    public init(
        accessibilityLabel: String,
        variant: MDIconButtonVariant = .standard,
        isSelected: Bool? = nil,
        action: @escaping () -> Void,
        @ViewBuilder icon: () -> Icon
    ) {
        self.accessibilityLabel = accessibilityLabel
        self.variant = variant
        self.isSelected = isSelected
        self.action = action
        self.icon = icon()
    }

    public var body: some View {
        Button(action: action) { icon }
            .buttonStyle(MDIconButtonStyle(variant, isSelected: isSelected))
            .accessibilityLabel(accessibilityLabel)
    }
}

extension MDIconButton where Icon == Image {
    /// Botão de ícone com um símbolo do sistema, desenhado em 24 × 24.
    public init(
        systemImage: String,
        accessibilityLabel: String,
        variant: MDIconButtonVariant = .standard,
        isSelected: Bool? = nil,
        action: @escaping () -> Void
    ) {
        self.init(accessibilityLabel: accessibilityLabel, variant: variant, isSelected: isSelected, action: action) {
            Image(systemName: systemImage).resizable()
        }
    }
}
