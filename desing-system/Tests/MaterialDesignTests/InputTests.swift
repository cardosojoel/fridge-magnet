import Testing
import SwiftUI
@testable import MaterialDesign

// Helpers próprios (a Task 8, paralela, tem os seus com outro nome no mesmo alvo de teste).
typealias InputColorRow = (container: MDColorRole?, content: MDColorRole, outline: MDColorRole?, stateLayer: MDColorRole)
func inputMatches(_ c: MDComponentColors, _ r: InputColorRow) -> Bool {
    c.container == r.container.map { MDRoleStyle($0) } && c.content == MDRoleStyle(r.content)
        && c.outline == r.outline.map { MDRoleStyle($0) } && c.stateLayer == r.stateLayer
}

@Suite struct InputTests {
    typealias FieldIn = (variant: MDTextFieldVariant, focused: Bool, error: Bool, enabled: Bool, populated: Bool, hasLabel: Bool)
    static let fieldRows: [(input: FieldIn, expected: MDTextFieldAppearance)] = [
        // 1
        ((.filled, false, false, true, false, true),
         MDTextFieldAppearance(container: .md(.surfaceContainerHighest), indicator: .md(.onSurfaceVariant), indicatorWidth: 1,
             label: .md(.onSurfaceVariant), supporting: .md(.onSurfaceVariant), input: .md(.onSurface),
             labelIsFloating: false, placeholderVisible: false)),
        // 2
        ((.filled, true, false, true, false, true),
         MDTextFieldAppearance(container: .md(.surfaceContainerHighest), indicator: .md(.primary), indicatorWidth: 2,
             label: .md(.primary), supporting: .md(.onSurfaceVariant), input: .md(.onSurface),
             labelIsFloating: true, placeholderVisible: true)),
        // 3
        ((.filled, false, true, true, true, true),
         MDTextFieldAppearance(container: .md(.surfaceContainerHighest), indicator: .md(.error), indicatorWidth: 1,
             label: .md(.error), supporting: .md(.error), input: .md(.onSurface),
             labelIsFloating: true, placeholderVisible: false)),
        // 4
        ((.filled, true, true, true, true, true),
         MDTextFieldAppearance(container: .md(.surfaceContainerHighest), indicator: .md(.error), indicatorWidth: 2,
             label: .md(.error), supporting: .md(.error), input: .md(.onSurface),
             labelIsFloating: true, placeholderVisible: false)),
        // 5
        ((.filled, false, true, false, true, true),
         MDTextFieldAppearance(container: .md(.onSurface, opacity: 0.04), indicator: .md(.onSurface, opacity: 0.38), indicatorWidth: 1,
             label: .md(.onSurface, opacity: 0.38), supporting: .md(.onSurface, opacity: 0.38), input: .md(.onSurface, opacity: 0.38),
             placeholder: .md(.onSurface, opacity: 0.38), labelIsFloating: true, placeholderVisible: false)),
        // 6
        ((.outlined, false, false, true, false, true),
         MDTextFieldAppearance(container: nil, indicator: .md(.outline), indicatorWidth: 1,
             label: .md(.onSurfaceVariant), supporting: .md(.onSurfaceVariant), input: .md(.onSurface),
             labelIsFloating: false, placeholderVisible: false)),
        // 7
        ((.outlined, true, false, true, false, true),
         MDTextFieldAppearance(container: nil, indicator: .md(.primary), indicatorWidth: 3,
             label: .md(.primary), supporting: .md(.onSurfaceVariant), input: .md(.onSurface),
             labelIsFloating: true, placeholderVisible: true)),
        // 8
        ((.outlined, true, true, true, false, true),
         MDTextFieldAppearance(container: nil, indicator: .md(.error), indicatorWidth: 3,
             label: .md(.error), supporting: .md(.error), input: .md(.onSurface),
             labelIsFloating: true, placeholderVisible: true)),
        // 9
        ((.outlined, false, false, false, false, true),
         MDTextFieldAppearance(container: nil, indicator: .md(.onSurface, opacity: 0.12), indicatorWidth: 1,
             label: .md(.onSurface, opacity: 0.38), supporting: .md(.onSurface, opacity: 0.38), input: .md(.onSurface, opacity: 0.38),
             placeholder: .md(.onSurface, opacity: 0.38), labelIsFloating: false, placeholderVisible: false)),
        // 10
        ((.filled, false, false, true, false, false),
         MDTextFieldAppearance(container: .md(.surfaceContainerHighest), indicator: .md(.onSurfaceVariant), indicatorWidth: 1,
             label: .md(.onSurfaceVariant), supporting: .md(.onSurfaceVariant), input: .md(.onSurface),
             labelIsFloating: false, placeholderVisible: true)),
        // 11
        ((.filled, false, false, true, true, false),
         MDTextFieldAppearance(container: .md(.surfaceContainerHighest), indicator: .md(.onSurfaceVariant), indicatorWidth: 1,
             label: .md(.onSurfaceVariant), supporting: .md(.onSurfaceVariant), input: .md(.onSurface),
             labelIsFloating: false, placeholderVisible: false)),
    ]
    @Test(arguments: fieldRows) func textFieldAppearanceFollowsTokens(row: (input: FieldIn, expected: MDTextFieldAppearance)) {
        let i = row.input
        #expect(MDTextFieldAppearance.resolve(variant: i.variant, isFocused: i.focused, isError: i.error, isEnabled: i.enabled,
                                              isPopulated: i.populated, hasLabel: i.hasLabel) == row.expected)
    }
    @Test func textFieldMetrics() {
        #expect(MDTextFieldMetrics.minHeight == 56 && MDTextFieldMetrics.horizontalPadding == 16 && MDTextFieldMetrics.iconSidePadding == 12)
        #expect(MDTextFieldMetrics.verticalPaddingWithLabel == 8 && MDTextFieldMetrics.verticalPaddingWithoutLabel == 16)
        #expect(MDTextFieldMetrics.iconSize == 24 && MDTextFieldMetrics.iconTextSpace == 16 && MDTextFieldMetrics.supportingTopSpace == 4)
        #expect(MDTextFieldMetrics.supportingHorizontalPadding == 16 && MDTextFieldMetrics.outlinedLabelGap == 4 && MDTextFieldMetrics.corner == .extraSmall)
        #expect(MDTextFieldMetrics.input == .bodyLarge && MDTextFieldMetrics.floatingLabel == .bodySmall && MDTextFieldMetrics.supporting == .bodySmall)
    }
    static let chipRows: [(kind: MDChipKind, selected: Bool, colors: InputColorRow, icon: MDColorRole)] = [
        (.assist, false, (nil, .onSurface, .outline, .onSurface), .primary),
        (.suggestion, false, (nil, .onSurfaceVariant, .outline, .onSurfaceVariant), .primary),
        (.filter, false, (nil, .onSurfaceVariant, .outline, .onSurfaceVariant), .primary),
        (.filter, true, (.secondaryContainer, .onSecondaryContainer, nil, .onSecondaryContainer), .onSecondaryContainer),
        (.input, false, (nil, .onSurfaceVariant, .outline, .onSurfaceVariant), .onSurfaceVariant),
        (.input, true, (.secondaryContainer, .onSecondaryContainer, nil, .onSecondaryContainer), .primary),
    ]
    @Test(arguments: chipRows) func chipColorsFollowTokens(row: (kind: MDChipKind, selected: Bool, colors: InputColorRow, icon: MDColorRole)) {
        #expect(inputMatches(row.kind.colors(isSelected: row.selected), row.colors))
        #expect(row.kind.leadingIconColor(isSelected: row.selected) == row.icon)
    }
    @Test func filterChipSelectionAddsCheckmark() {   // Review Focus 1
        #expect(MDChipKind.filter.showsCheckmark(isSelected: true))
        #expect(!MDChipKind.filter.showsCheckmark(isSelected: false) && !MDChipKind.assist.showsCheckmark(isSelected: true))
    }
    @MainActor @Test func staticChipIsDecorative() {   // MDStaticChip é View: o static let é isolado no MainActor
        #expect(inputMatches(MDStaticChip.colors, (nil, .onSurface, .outlineVariant, .onSurface)))
    }
    @Test func disabledChipUsesChipContainerOpacity() {   // Review Focus 5
        #expect(MDChipMetrics.disabledContainerOpacity == 0.12)
        let d = MDChipKind.filter.colors(isSelected: true).disabled(containerOpacity: MDChipMetrics.disabledContainerOpacity)
        #expect(d.container == MDRoleStyle(.onSurface, opacity: 0.12) && d.content == MDRoleStyle(.onSurface, opacity: 0.38))
    }
    @Test func chipMetrics() {
        #expect(MDChipMetrics.height == 32 && MDChipMetrics.corner == .small && MDChipMetrics.iconSize == 18 && MDChipMetrics.avatarSize == 24)
        #expect(MDChipMetrics.horizontalPadding == 16 && MDChipMetrics.iconSidePadding == 8 && MDChipMetrics.iconLabelSpace == 8)
        #expect(MDChipMetrics.outlineWidth == 1 && MDChipMetrics.spacing == 8 && MDChipMetrics.label == .labelLarge)
    }
    @Test func flowWrapsGreedily() {
        #expect(MDChipFlow.rows(widths: [50, 50, 50], maxWidth: 160, spacing: 8) == [[0, 1], [2]])
        #expect(MDChipFlow.rows(widths: [40, 40], maxWidth: 88, spacing: 8) == [[0, 1]])
        #expect(MDChipFlow.rows(widths: [], maxWidth: 100, spacing: 8) == [])
    }
    @Test func flowPutsOversizeChipAlone() {   // Review Focus 3
        #expect(MDChipFlow.rows(widths: [30, 200, 30], maxWidth: 100, spacing: 8) == [[0], [1], [2]])
    }
    @Test func segmentedColorsAndMetrics() {
        #expect(inputMatches(MDSegmentedButtonColors.colors(isSelected: true), (.secondaryContainer, .onSecondaryContainer, .outline, .onSecondaryContainer)))
        #expect(inputMatches(MDSegmentedButtonColors.colors(isSelected: false), (nil, .onSurface, .outline, .onSurface)))
        #expect(MDSegmentedButtonMetrics.height == 40 && MDSegmentedButtonMetrics.outlineWidth == 1 && MDSegmentedButtonMetrics.iconSize == 18)
        #expect(MDSegmentedButtonMetrics.horizontalPadding == 12 && MDSegmentedButtonMetrics.iconLabelSpace == 8)
        #expect(MDSegmentedButtonMetrics.corner == .full && MDSegmentedButtonMetrics.label == .labelLarge)
    }
    @Test func segmentSelectionAddsCheckmark() {   // Review Focus 1
        #expect(MDSegmentedButtonColors.showsCheckmark(isSelected: true) && !MDSegmentedButtonColors.showsCheckmark(isSelected: false))
    }
    @Test func unknownSelectionMarksNoSegment() {   // Review Focus 3
        #expect(MDSegmentedSelection.index(of: "b", in: ["a", "b"]) == 1)
        #expect(MDSegmentedSelection.index(of: "z", in: ["a", "b"]) == nil)
        #expect(MDSegmentedSelection.index(of: "a", in: [String]()) == nil)
    }
    @MainActor @Test func inputViewsBuild() {
        _ = MDTextField(text: .constant(""), placeholder: "x", label: "y", variant: .outlined, errorText: "z")
        _ = MDTextField(text: .constant(""), placeholder: "x", axis: .vertical) { Image(systemName: "xmark") }
        _ = MDChip("x", kind: .filter, isSelected: true) {}
        _ = MDInputChip("x", removeAccessibilityLabel: "y") {}
        _ = MDStaticChip("x", systemImage: "pin.fill")
        _ = MDChipFlow { Text(verbatim: "a"); Text(verbatim: "b") }
        _ = MDSegmentedButton(selection: .constant(1), segments: [MDSegment(1, title: "a"), MDSegment(2, title: "b")], accessibilityLabel: "x")
    }
}

// Correção — rodada 1
#if canImport(AppKit)
import AppKit
#endif

@Suite struct InputTouchTargetTests {
    @Test func hitOutsetsGrowOnlyWhatIsBelowTheMinimum() {
        let o = MDTouchTarget.hitOutsets(for: CGSize(width: 40, height: 32), minimum: 48)
        #expect(o.width == 4 && o.height == 8)
        let big = MDTouchTarget.hitOutsets(for: CGSize(width: 120, height: 56), minimum: 48)
        #expect(big.width == 0 && big.height == 0)
        let mac = MDTouchTarget.hitOutsets(for: CGSize(width: 80, height: 32), minimum: 36)
        #expect(mac.width == 0 && mac.height == 2)
    }

    #if canImport(AppKit)
    /// O alvo de toque do chip não pode inflar o layout: o desenho e a distância entre linhas são os de 32.
    @MainActor @Test func chipKeepsItsDesignHeightInLayout() {
        for kind in MDChipKind.allCases {
            let host = NSHostingView(rootView: MDChip("Etiqueta", kind: kind) {})
            #expect(host.fittingSize.height == MDChipMetrics.height)
        }
    }
    /// O campo não pode crescer até a altura que recebe: fora de uma lista rolável (barra de comentário, formulário), a
    /// altura flexível do `TextField` subia até o contêiner e o campo tomava a folha inteira.
    @MainActor @Test func textFieldKeepsItsDesignHeightUnderALargeProposal() {
        func height(of view: some View) -> CGFloat {
            NSHostingController(rootView: view).sizeThatFits(in: CGSize(width: 320, height: 800)).height
        }
        for variant in MDTextFieldVariant.allCases {
            let field = MDTextField(text: .constant(""), placeholder: "Escreva", variant: variant)
            let labeled = MDTextField(text: .constant(""), placeholder: "Escreva", label: "Recado", variant: variant)
            #expect(height(of: field) == MDTextFieldMetrics.minHeight)
            #expect(height(of: labeled) == MDTextFieldMetrics.minHeight)
            // Um irmão de altura fixa revela quanto o campo tomou: a soma só fecha se ele ficou nos 56.
            #expect(height(of: VStack(spacing: 0) { field; Color.clear.frame(height: 44) }) == MDTextFieldMetrics.minHeight + 44)
            #expect(height(of: VStack(spacing: 0) { Color.clear.frame(height: 44); field }) == MDTextFieldMetrics.minHeight + 44)
        }
    }
    @MainActor @Test func multilineTextFieldStillGrowsWithItsLines() {
        func height(_ text: String) -> CGFloat {
            NSHostingController(rootView: MDTextField(text: .constant(text), placeholder: "x", axis: .vertical))
                .sizeThatFits(in: CGSize(width: 320, height: 800)).height
        }
        let one = height("a")
        let three = height("a\nb\nc")
        #expect(one == MDTextFieldMetrics.minHeight)
        #expect(three > one)
    }
    @MainActor @Test func chipFlowRowsStayEightApart() {
        let host = NSHostingView(rootView: MDChipFlow {
            MDChip("Primeira etiqueta comprida", kind: .assist) {}
            MDChip("Segunda etiqueta comprida", kind: .assist) {}
        }.frame(width: 120))
        #expect(host.fittingSize.height == 2 * MDChipMetrics.height + MDChipMetrics.spacing)
    }
    #endif
}
