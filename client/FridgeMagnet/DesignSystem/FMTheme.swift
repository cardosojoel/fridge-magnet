import Foundation
import SwiftUI

/// Escala de espaçamento do 01-UI-SPEC.md (§ Spacing Scale). Múltiplos de 4pt — nenhuma view
/// em `client/FridgeMagnet/Features` usa um número de espaçamento fora desta escala.
enum FMSpacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32
    static let xxl: CGFloat = 48
    static let xxxl: CGFloat = 64
}

/// Métricas de layout do 01-UI-SPEC.md (§ Spacing Scale exceptions, § Native Materials &
/// Translucency corner radius table).
enum FMLayout {
    /// 44×44pt mínimo de área tocável — requisito rígido do HIG para qualquer controle
    /// icon-only.
    static let minTapTarget: CGFloat = 44
    /// Altura mínima de linha da lista de membros da casa, para caber avatar + nome +
    /// `FMRoleBadge` sem violar `minTapTarget` na área de toque da linha.
    static let memberRowMinHeight: CGFloat = 56
    /// Lado da miniatura de foto anexada no compose (plano 02-06) — não fixado pelo
    /// `02-UI-SPEC.md` (só descreve o carrossel publicado, não o tamanho da miniatura em
    /// edição); tamanho adotado por conveniência de leiaute até uma fase futura de
    /// design revisar, mesmo raciocínio já documentado para `FMCopy.appName`.
    static let stagedPhotoThumbnailSize: CGFloat = 96
    /// Largura mínima da folha grande de compose no macOS (02-UI-SPEC.md § Addendum 2, D-13
    /// "Presentation": "macOS ... large `sheet` with a declared minimum content size of
    /// **560×640pt**") — dimensão de componente declarada, mesma categoria de exceção dos
    /// 44pt/56pt/96pt acima, não um valor da escala de espaçamento.
    static let composeSheetMinWidth: CGFloat = 560
    /// Altura mínima da folha grande de compose no macOS — mesma linha do contrato acima
    /// (02-UI-SPEC.md § Addendum 2, D-13 "Presentation", 560×640pt); dimensão de componente
    /// declarada, não valor da escala de espaçamento.
    static let composeSheetMinHeight: CGFloat = 640
    /// Altura mínima do convite de foto do compose sem nenhuma foto anexada (02-UI-SPEC.md §
    /// Addendum 2, D-13 corpo item 1: "minimum height **200pt** (component dimension)") —
    /// dimensão de componente declarada, não valor da escala de espaçamento. Consumido pela
    /// Task 2 do plano 02-13; declarado junto dos irmãos para o arquivo de tokens ser tocado
    /// uma vez só.
    static let composePhotoInviteMinHeight: CGFloat = 200
    /// Altura fixa do trecho de mapa da localização de um recado (02-UI-SPEC.md § Native
    /// Materials, Addendum D-12: "fixed 120pt height") — dimensão de componente declarada,
    /// no molde de `stagedPhotoThumbnailSize`, não valor da escala de espaçamento.
    static let locationPreviewHeight: CGFloat = 120
    static let cardCornerRadius: CGFloat = 16
    static let controlCornerRadius: CGFloat = 12
    static let sheetCornerRadius: CGFloat = 28

    static let cardShape = RoundedRectangle(cornerRadius: cardCornerRadius, style: .continuous)
    static let controlShape = RoundedRectangle(cornerRadius: controlCornerRadius, style: .continuous)
    static let sheetShape = RoundedRectangle(cornerRadius: sheetCornerRadius, style: .continuous)
}

/// Tipografia do 01-UI-SPEC.md (§ Typography) — sempre por estilo semântico do Dynamic
/// Type, nunca por tamanho fixo em pontos. Exatamente 2 pesos (Regular/Semibold) por design;
/// não introduzir Bold como um terceiro peso.
enum FMTypography {
    static let body: Font = .body
    static let label: Font = .footnote
    static let heading: Font = .title3.weight(.semibold)
    static let display: Font = .largeTitle.weight(.semibold)
}

/// Cor do 01-UI-SPEC.md (§ Color) — Fase 1 usa o conjunto neutro. A Fase 9 troca os valores
/// por trás destes mesmos nomes de token pelas variantes rosa/azul-escuro translúcido; até
/// lá, nenhuma view referencia `Color` ou `UIColor`/`NSColor` diretamente.
///
/// `jkScreenBackgroundBase` e `jkCardSurfaceBase` divergem entre iOS e macOS porque
/// `UIColor.systemGroupedBackground`/`.secondarySystemBackground` (as cores exatas citadas
/// no 01-UI-SPEC.md) só existem no UIKit — não há equivalente com esse nome no AppKit. O
/// analógo mais próximo no macOS é `NSColor.windowBackgroundColor` (fundo de tela) e
/// `NSColor.controlBackgroundColor` (superfície de cartão elevada), que resolvem para o
/// mesmo papel visual descrito na tabela Color do UI-SPEC. Isto é o único ponto desta
/// camada de tokens com divergência de plataforma — cada view continua referenciando só o
/// nome do token, nunca a cor concreta.
enum FMColor {
    static let jkAccent = Color.accentColor
    static let jkDestructive = Color.red

    static var jkScreenBackgroundBase: Color {
        #if os(iOS)
        Color(.systemGroupedBackground)
        #elseif os(macOS)
        Color(.windowBackgroundColor)
        #endif
    }

    static var jkCardSurfaceBase: Color {
        #if os(iOS)
        Color(.secondarySystemBackground)
        #elseif os(macOS)
        Color(.controlBackgroundColor)
        #endif
    }
}
