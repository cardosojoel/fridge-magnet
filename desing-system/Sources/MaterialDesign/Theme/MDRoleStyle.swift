import SwiftUI

/// Um papel de cor do Material como `ShapeStyle`: a cor final sai do ambiente (tema, claro/escuro, contraste).
public struct MDRoleStyle: ShapeStyle, Equatable, Sendable {
    public let role: MDColorRole
    public let opacity: Double

    public init(_ role: MDColorRole, opacity: Double = 1) {
        self.role = role
        self.opacity = opacity
    }

    public func resolve(in environment: EnvironmentValues) -> Color {
        Color(mdHex: MDColorScheme.resolve(in: environment)[role], opacity: opacity)
    }
}

extension ShapeStyle where Self == MDRoleStyle {
    /// Atalho para telas: `.foregroundStyle(.md(.onSurfaceVariant))`.
    /// `.tint(.md(...))` não compila (o parâmetro é opcional); use `.tint(MDRoleStyle(.primary))`.
    public static func md(_ role: MDColorRole, opacity: Double = 1) -> MDRoleStyle {
        MDRoleStyle(role, opacity: opacity)
    }
}
