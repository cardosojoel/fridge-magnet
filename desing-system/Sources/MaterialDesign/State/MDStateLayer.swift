// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/latest/sass/_md-sys-state.scss:19-27; desabilitado: _md-comp-button.scss:29-33, _md-comp-elevated-card.scss:25, _md-comp-filled-text-field.scss:35, _md-comp-outlined-text-field.scss:34 e, para os chips (0,12), _md-comp-{assist,filter,input,suggestion}-chip.scss (varredura dos 177 arquivos de componente registrada em recon.json) (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt).
import Foundation

/// O que está acontecendo com um controle neste momento.
public struct MDInteractionState: Equatable, Sendable {
    public var isEnabled: Bool
    public var isHovered: Bool
    public var isFocused: Bool
    public var isPressed: Bool
    public var isDragged: Bool

    public init(
        isEnabled: Bool = true,
        isHovered: Bool = false,
        isFocused: Bool = false,
        isPressed: Bool = false,
        isDragged: Bool = false
    ) {
        self.isEnabled = isEnabled
        self.isHovered = isHovered
        self.isFocused = isFocused
        self.isPressed = isPressed
        self.isDragged = isDragged
    }
}

/// Opacidade da camada de estado (`md.sys.state.*`). Sem ripple: só a camada.
public enum MDStateLayer {
    public static let hoverOpacity = 0.08
    public static let focusOpacity = 0.10
    public static let pressedOpacity = 0.10
    public static let draggedOpacity = 0.16

    /// Opacidade que vale no estado: desabilitado 0; depois arrastando, pressionado, foco, hover; repouso 0.
    public static func opacity(for state: MDInteractionState) -> Double {
        guard state.isEnabled else { return 0 }
        if state.isDragged { return draggedOpacity }
        if state.isPressed { return pressedOpacity }
        if state.isFocused { return focusOpacity }
        if state.isHovered { return hoverOpacity }
        return 0
    }
}

/// Opacidades de um controle desabilitado, sobre o papel `onSurface`.
public enum MDDisabledOpacity {
    /// Texto e ícone de qualquer controle desabilitado.
    public static let content = 0.38
    /// Contêiner de botão e de botão de ícone.
    public static let buttonContainer = 0.10
    /// Contêiner dos quatro chips.
    public static let chipContainer = 0.12
    /// Contorno de qualquer controle desabilitado.
    public static let outline = 0.12
    /// Contêiner do campo de texto filled.
    public static let filledFieldContainer = 0.04
    /// Contêiner dos cartões elevated e filled. Vale sobre `surface` (elevated) ou `surfaceVariant` (filled),
    /// não sobre `onSurface`: passe o papel em `MDComponentColors.disabled(containerOpacity:containerRole:elevation:)`.
    public static let cardContainer = 0.38
}
