// Origem: composição deste pacote sobre os tokens de estado (MDStateLayer, MDDisabledOpacity) e de elevação (MDElevation); não vem de token do material-web.
import Foundation

/// Cores, contorno e elevação de um controle em repouso, como papéis do Material.
/// `disabled(containerOpacity:containerRole:elevation:)` devolve a versão desabilitada: conteúdo e contorno seguem o mesmo
/// padrão em todo componente, e o contêiner, o papel e a elevação são parâmetros para os que fogem dele (o cartão, o campo de texto).
public struct MDComponentColors: Equatable, Sendable {
    public var container: MDRoleStyle?
    public var content: MDRoleStyle
    public var outline: MDRoleStyle?
    /// Papel da camada de estado (hover, foco, pressionado).
    public var stateLayer: MDColorRole
    public var elevation: MDElevation
    /// Elevação com o ponteiro em cima; `nil` quando passar o ponteiro não eleva.
    public var hoveredElevation: MDElevation?

    public init(
        container: MDRoleStyle?,
        content: MDRoleStyle,
        outline: MDRoleStyle?,
        stateLayer: MDColorRole,
        elevation: MDElevation,
        hoveredElevation: MDElevation? = nil
    ) {
        self.container = container
        self.content = content
        self.outline = outline
        self.stateLayer = stateLayer
        self.elevation = elevation
        self.hoveredElevation = hoveredElevation
    }

    /// Versão desabilitada: contêiner (se houver) no papel `containerRole` (padrão `onSurface`) na opacidade do
    /// componente, conteúdo em `onSurface` a 0,38, contorno (se houver) em `onSurface` a 0,12, elevação
    /// `elevation` (padrão nível 0) e sem elevação no hover. Só o cartão foge do padrão: o elevated mantém
    /// `surface` e nível 1, o filled usa `surfaceVariant` (`_md-comp-{elevated,filled}-card.scss` L25, L41, L43).
    public func disabled(
        containerOpacity: Double = MDDisabledOpacity.buttonContainer,
        containerRole: MDColorRole = .onSurface,
        elevation: MDElevation = .level0
    ) -> MDComponentColors {
        MDComponentColors(
            container: container == nil ? nil : MDRoleStyle(containerRole, opacity: containerOpacity),
            content: MDRoleStyle(.onSurface, opacity: MDDisabledOpacity.content),
            outline: outline == nil ? nil : MDRoleStyle(.onSurface, opacity: MDDisabledOpacity.outline),
            stateLayer: stateLayer,
            elevation: elevation,
            hoveredElevation: nil
        )
    }

    /// Elevação que vale agora: a do hover quando definida e o ponteiro está em cima; senão a de repouso.
    public func elevation(isHovered: Bool) -> MDElevation {
        isHovered ? (hoveredElevation ?? elevation) : elevation
    }
}
