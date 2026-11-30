// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/latest/sass/_md-comp-list.scss:32,36,38,40,62,66,72,76,98,100,106,108,136,224,232,258,342 (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt). Contêiner do item selecionado: secondary-container (_md-comp-list.scss:136).
import SwiftUI

/// Quantas linhas o item de lista ocupa (de uma a três), o que define a altura mínima.
public enum MDListItemLines: Int, Sendable {
    case one = 1, two, three

    /// Altura mínima: 56, 72 ou 88.
    public var minHeight: CGFloat {
        switch self {
        case .one: 56
        case .two: 72
        case .three: 88
        }
    }

    /// 1 (título) + overline + texto de apoio (no máximo 2 linhas), com teto de 3.
    public static func resolve(hasOverline: Bool, hasSupporting: Bool, supportingLineLimit: Int) -> MDListItemLines {
        let total = 1 + (hasOverline ? 1 : 0) + (hasSupporting ? min(max(supportingLineLimit, 1), 2) : 0)
        return MDListItemLines(rawValue: min(total, 3)) ?? .three
    }
}

extension MDListItemLines {
    /// Limite de linhas do título e do overline: uma só no tamanho de letra normal, sem limite nos tamanhos de
    /// acessibilidade, para o texto quebrar em vez de ser cortado. A altura de 56/72/88 continua sendo só mínima.
    public static func headlineLineLimit(for size: DynamicTypeSize) -> Int? {
        size.isAccessibilitySize ? nil : 1
    }
}

/// Medidas e papéis tipográficos do item de lista.
public enum MDListItemMetrics {
    public static let leadingSpace: CGFloat = 16
    public static let trailingSpace: CGFloat = 16
    public static let verticalSpace: CGFloat = 10
    public static let betweenSpace: CGFloat = 12
    public static let leadingIconSize: CGFloat = 24
    public static let leadingAvatarSize: CGFloat = 40
    public static let headline: MDTypeRole = .bodyLarge
    public static let supporting: MDTypeRole = .bodyMedium
    public static let overline: MDTypeRole = .labelSmall
}

/// Papéis de cor do item de lista.
public struct MDListItemColors: Equatable, Sendable {
    /// `nil` quando o item não tem fundo próprio (a lista já tem).
    public let container: MDColorRole?
    public let headline: MDColorRole
    public let supporting: MDColorRole
    public let overline: MDColorRole
    public let leadingIcon: MDColorRole

    public init(container: MDColorRole?, headline: MDColorRole, supporting: MDColorRole, overline: MDColorRole, leadingIcon: MDColorRole) {
        self.container = container
        self.headline = headline
        self.supporting = supporting
        self.overline = overline
        self.leadingIcon = leadingIcon
    }

    public static func resolve(isSelected: Bool) -> MDListItemColors {
        if isSelected {
            MDListItemColors(
                container: .secondaryContainer, headline: .onSecondaryContainer, supporting: .onSecondaryContainer,
                overline: .onSecondaryContainer, leadingIcon: .onSecondaryContainer
            )
        } else {
            MDListItemColors(
                container: nil, headline: .onSurface, supporting: .onSurfaceVariant,
                overline: .onSurfaceVariant, leadingIcon: .onSurfaceVariant
            )
        }
    }
}

/// Linha de lista do Material: elemento inicial, overline, título, texto de apoio e elemento final.
/// A altura de 56/72/88 é mínima, nunca fixa. Não é interativa; envolva em `Button` quando precisar.
public struct MDListItem<Leading: View, Trailing: View>: View {
    private let headline: String
    private let supporting: String?
    private let overline: String?
    private let supportingLineLimit: Int
    private let isSelected: Bool
    private let leading: Leading
    private let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        headline: String,
        supporting: String? = nil,
        overline: String? = nil,
        supportingLineLimit: Int = 1,
        isSelected: Bool = false,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.headline = headline
        self.supporting = supporting
        self.overline = overline
        self.supportingLineLimit = supportingLineLimit
        self.isSelected = isSelected
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        let colors = MDListItemColors.resolve(isSelected: isSelected)
        let lines = MDListItemLines.resolve(
            hasOverline: overline != nil, hasSupporting: supporting != nil, supportingLineLimit: supportingLineLimit
        )
        HStack(spacing: MDListItemMetrics.betweenSpace) {
            leading
                .foregroundStyle(MDRoleStyle(colors.leadingIcon))
            VStack(alignment: .leading, spacing: 0) {
                if let overline {
                    Text(overline)
                        .mdTypography(MDListItemMetrics.overline)
                        .foregroundStyle(MDRoleStyle(colors.overline))
                        .lineLimit(MDListItemLines.headlineLineLimit(for: dynamicTypeSize))
                }
                Text(headline)
                    .mdTypography(MDListItemMetrics.headline)
                    .foregroundStyle(MDRoleStyle(colors.headline))
                    .lineLimit(MDListItemLines.headlineLineLimit(for: dynamicTypeSize))
                    .fixedSize(horizontal: false, vertical: true)
                if let supporting {
                    Text(supporting)
                        .mdTypography(MDListItemMetrics.supporting)
                        .foregroundStyle(MDRoleStyle(colors.supporting))
                        .lineLimit(min(max(supportingLineLimit, 1), 2))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
                .foregroundStyle(MDRoleStyle(colors.supporting))
        }
        .padding(.leading, MDListItemMetrics.leadingSpace)
        .padding(.trailing, MDListItemMetrics.trailingSpace)
        .padding(.vertical, MDListItemMetrics.verticalSpace)
        .frame(minHeight: lines.minHeight)
        .background {
            if let container = colors.container {
                MDRoundedShape(.large).fill(MDRoleStyle(container))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension MDListItem where Leading == EmptyView, Trailing == EmptyView {
    public init(
        headline: String,
        supporting: String? = nil,
        overline: String? = nil,
        supportingLineLimit: Int = 1,
        isSelected: Bool = false
    ) {
        self.init(
            headline: headline, supporting: supporting, overline: overline,
            supportingLineLimit: supportingLineLimit, isSelected: isSelected,
            leading: { EmptyView() }, trailing: { EmptyView() }
        )
    }
}

extension MDListItem where Trailing == EmptyView {
    public init(
        headline: String,
        supporting: String? = nil,
        overline: String? = nil,
        supportingLineLimit: Int = 1,
        isSelected: Bool = false,
        @ViewBuilder leading: () -> Leading
    ) {
        self.init(
            headline: headline, supporting: supporting, overline: overline,
            supportingLineLimit: supportingLineLimit, isSelected: isSelected,
            leading: leading, trailing: { EmptyView() }
        )
    }
}
