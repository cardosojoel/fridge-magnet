// Catálogo de depuração do pacote: só existe em build Debug. Mostra tokens e componentes em quatro painéis
// (azul e rosa, claro e escuro) para conferir a olho. Os textos daqui são nomes de token: é a única exceção
// à regra de que o pacote não cria texto visível. Nada neste arquivo vem de token do material-web.
#if DEBUG
import SwiftUI

/// Os quatro painéis de cada seção: tema azul ou rosa, em claro ou escuro.
public enum MDCatalogVariant: String, CaseIterable, Sendable {
    case blueLight, blueDark, pinkLight, pinkDark

    public var theme: MDTheme {
        switch self {
        case .blueLight, .blueDark: .blue
        case .pinkLight, .pinkDark: .pink
        }
    }

    public var colorScheme: ColorScheme {
        switch self {
        case .blueLight, .pinkLight: .light
        case .blueDark, .pinkDark: .dark
        }
    }
}

/// As seções do catálogo: os tokens e cada grupo de componentes.
public enum MDCatalogSection: String, CaseIterable, Sendable {
    case colors, typography, shape, spacing, elevation, motion
    case actions, containers, input, navigation, feedback
}

/// Tela de conferência do pacote. No topo, uma alternância de alto contraste; depois, para cada seção,
/// um painel por variante, cada um com o próprio tema, esquema claro/escuro e fundo.
public struct MDCatalogView: View {
    @State private var highContrast = false

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MDSpacing.s24) {
                Toggle("mdHighContrastOverride", isOn: $highContrast)
                    .font(.headline)
                ForEach(MDCatalogSection.allCases, id: \.self) { section in
                    VStack(alignment: .leading, spacing: MDSpacing.s12) {
                        Text(section.rawValue)
                            .font(.title2.bold())
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 320), spacing: MDSpacing.s16, alignment: .top)],
                            alignment: .leading, spacing: MDSpacing.s16
                        ) {
                            ForEach(MDCatalogVariant.allCases, id: \.self) { variant in
                                // Desligada, a alternância não força nada: o catálogo segue o "Aumentar contraste" do sistema.
                                MDCatalogPanel(variant: variant, section: section, highContrast: highContrast ? true : nil)
                            }
                        }
                    }
                }
            }
            .padding(MDSpacing.s16)
        }
    }
}

#Preview("Catálogo") {
    MDCatalogView()
}

// MARK: - Painel

struct MDCatalogPanel: View {
    let variant: MDCatalogVariant
    let section: MDCatalogSection
    /// `nil` segue o contraste do sistema; `true` e `false` forçam.
    let highContrast: Bool?

    var body: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s12) {
            Text(variant.rawValue)
                .mdTypography(.labelMedium)
                .foregroundStyle(.md(.onSurfaceVariant))
            content
        }
        .padding(MDSpacing.s16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        // O fundo e o recorte vêm antes dos `.environment`: um modificador de ambiente só vale para o que ele
        // envolve, e o fundo precisa se resolver com o tema, o esquema e o contraste do próprio painel.
        .mdBackground()
        .clipShape(MDRoundedShape(.medium))
        .mdCatalogEnvironment(variant, highContrast: highContrast)
    }

    @ViewBuilder private var content: some View {
        switch section {
        case .colors: MDCatalogColors()
        case .typography: MDCatalogTypography()
        case .shape: MDCatalogShapes()
        case .spacing: MDCatalogSpacing()
        case .elevation: MDCatalogElevation()
        case .motion: MDCatalogMotion()
        case .actions: MDCatalogActions()
        case .containers: MDCatalogContainers(variant: variant, highContrast: highContrast)
        case .input: MDCatalogInput()
        case .navigation: MDCatalogNavigation()
        case .feedback: MDCatalogFeedback()
        }
    }
}

extension View {
    /// Tema, esquema claro/escuro e contraste de uma variante do catálogo. A folha do catálogo usa o mesmo, porque
    /// uma folha é apresentada fora da árvore do painel e não herda o ambiente dele.
    func mdCatalogEnvironment(_ variant: MDCatalogVariant, highContrast: Bool?) -> some View {
        environment(\.mdTheme, variant.theme)
            .environment(\.colorScheme, variant.colorScheme)
            .environment(\.mdHighContrastOverride, highContrast)
    }
}

/// Nome de um exemplo, em letra pequena, acima dele.
private struct MDCatalogSample<Content: View>: View {
    let name: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s4) {
            Text(name)
                .mdTypography(.labelSmall)
                .foregroundStyle(.md(.onSurfaceVariant))
            content
        }
    }
}

/// Linha de exemplos que quebra de linha quando não cabe.
private struct MDCatalogRow<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        MDChipFlow(spacing: MDSpacing.s8) { content }
    }
}

// MARK: - Tokens

private struct MDCatalogColors: View {
    @Environment(\.self) private var environment

    var body: some View {
        let scheme = MDColorScheme.resolve(in: environment)
        VStack(alignment: .leading, spacing: MDSpacing.s4) {
            ForEach(MDColorRole.allCases, id: \.self) { role in
                HStack(spacing: MDSpacing.s8) {
                    MDRoundedShape(.extraSmall)
                        .fill(MDRoleStyle(role))
                        .overlay { MDRoundedShape(.extraSmall).strokeBorder(.md(.outlineVariant), lineWidth: 1) }
                        .frame(width: 32, height: 20)
                    Text(role.rawValue)
                        .mdTypography(.bodySmall)
                        .foregroundStyle(.md(.onSurface))
                    Spacer(minLength: MDSpacing.s8)
                    Text(String(format: "#%06X", scheme[role]))
                        .mdTypography(.labelSmall)
                        .foregroundStyle(.md(.onSurfaceVariant))
                }
            }
        }
    }
}

private struct MDCatalogTypography: View {
    var body: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s8) {
            ForEach(MDTypeRole.allCases, id: \.self) { role in
                Text(role.rawValue)
                    .mdTypography(role)
                    .foregroundStyle(.md(.onSurface))
            }
        }
    }
}

private struct MDCatalogShapes: View {
    var body: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s8) {
            ForEach(MDCorner.allCases, id: \.self) { corner in
                HStack(spacing: MDSpacing.s12) {
                    MDRoundedShape(corner)
                        .fill(.md(.primaryContainer))
                        .frame(width: 80, height: 48)
                    Text(corner.rawValue)
                        .mdTypography(.bodySmall)
                        .foregroundStyle(.md(.onSurface))
                }
            }
            HStack(spacing: MDSpacing.s12) {
                MDRoundedShape(.extraLarge, edges: .top)
                    .fill(.md(.surfaceContainerLow))
                    .overlay { MDRoundedShape(.extraLarge, edges: .top).strokeBorder(.md(.outlineVariant), lineWidth: 1) }
                    .frame(width: 80, height: 48)
                Text("extraLarge, edges: top")
                    .mdTypography(.bodySmall)
                    .foregroundStyle(.md(.onSurface))
            }
        }
    }
}

private struct MDCatalogSpacing: View {
    var body: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s8) {
            ForEach(MDSpacing.scale, id: \.self) { value in
                HStack(spacing: MDSpacing.s12) {
                    Rectangle()
                        .fill(.md(.primary))
                        .frame(width: value, height: 12)
                    Text("s\(Int(value))")
                        .mdTypography(.bodySmall)
                        .foregroundStyle(.md(.onSurface))
                }
            }
        }
    }
}

private struct MDCatalogElevation: View {
    var body: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s24) {
            ForEach(MDElevation.allCases, id: \.self) { level in
                HStack(spacing: MDSpacing.s16) {
                    MDRoundedShape(.medium)
                        .fill(.md(.surfaceContainerLow))
                        .mdShadow(level)
                        .frame(width: 80, height: 48)
                    Text("\(String(describing: level)), \(Int(level.dp)) dp")
                        .mdTypography(.bodySmall)
                        .foregroundStyle(.md(.onSurface))
                }
            }
        }
        .padding(.bottom, MDSpacing.s8)
    }
}

private struct MDCatalogMotion: View {
    @State private var moved = false
    private let easings: [(String, MDEasing)] = [
        ("standard", .standard), ("standardAccelerate", .standardAccelerate), ("standardDecelerate", .standardDecelerate),
        ("emphasized", .emphasized), ("emphasizedAccelerate", .emphasizedAccelerate),
        ("emphasizedDecelerate", .emphasizedDecelerate), ("legacy", .legacy),
        ("legacyAccelerate", .legacyAccelerate), ("legacyDecelerate", .legacyDecelerate), ("linear", .linear),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s12) {
            MDCatalogSample(name: "MDMotionSpec.indicator (Reduzir movimento: troca instantânea)") {
                VStack(alignment: .leading, spacing: MDSpacing.s8) {
                    Button { moved.toggle() } label: { MDButtonLabel(title: "mdAnimation") }
                        .buttonStyle(.md(.tonal))
                    Circle()
                        .fill(.md(.primary))
                        .frame(width: 24, height: 24)
                        .offset(x: moved ? 160 : 0)
                        .mdAnimation(.indicator, value: moved)
                }
            }
            MDCatalogSample(name: "MDDuration") {
                VStack(alignment: .leading, spacing: MDSpacing.s4) {
                    ForEach(MDDuration.allCases, id: \.self) { duration in
                        Text("\(duration.rawValue): \(duration.seconds, format: .number.precision(.fractionLength(2))) s")
                            .mdTypography(.bodySmall)
                            .foregroundStyle(.md(.onSurface))
                    }
                }
            }
            MDCatalogSample(name: "MDEasing") {
                VStack(alignment: .leading, spacing: MDSpacing.s4) {
                    ForEach(easings, id: \.0) { name, easing in
                        Text("\(name): \(easing.x1), \(easing.y1), \(easing.x2), \(easing.y2)")
                            .mdTypography(.bodySmall)
                            .foregroundStyle(.md(.onSurface))
                    }
                }
            }
        }
    }
}

// MARK: - Ações

private struct MDCatalogActions: View {
    var body: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s16) {
            ForEach(MDButtonVariant.allCases, id: \.self) { variant in
                MDCatalogSample(name: "MDButtonStyle \(variant.rawValue)") {
                    MDCatalogRow {
                        Button {} label: { MDButtonLabel(title: "repouso") }
                            .buttonStyle(.md(variant))
                        Button {} label: { MDButtonLabel(title: "com ícone", systemImage: "plus") }
                            .buttonStyle(.md(variant))
                        Button {} label: { MDButtonLabel(title: "desabilitado") }
                            .buttonStyle(.md(variant))
                            .disabled(true)
                    }
                }
            }
            MDCatalogSample(name: "MDButtonStyle fullWidth") {
                Button {} label: { MDButtonLabel(title: "largura total") }
                    .buttonStyle(.md(.filled, fullWidth: true))
            }
            ForEach(MDIconButtonVariant.allCases, id: \.self) { variant in
                MDCatalogSample(name: "MDIconButton \(variant.rawValue): comum, desligado, ligado, desabilitado") {
                    MDCatalogRow {
                        MDIconButton(systemImage: "heart", accessibilityLabel: "comum", variant: variant) {}
                        MDIconButton(systemImage: "heart", accessibilityLabel: "desligado", variant: variant, isSelected: false) {}
                        MDIconButton(systemImage: "heart.fill", accessibilityLabel: "ligado", variant: variant, isSelected: true) {}
                        MDIconButton(systemImage: "heart", accessibilityLabel: "desabilitado", variant: variant) {}
                            .disabled(true)
                    }
                }
            }
            MDCatalogSample(name: "MDFAB, MDExtendedFAB e desabilitado") {
                MDCatalogRow {
                    MDFAB(systemImage: "plus", accessibilityLabel: "fab") {}
                    MDExtendedFAB(title: "extended", systemImage: "plus") {}
                    MDFAB(systemImage: "plus", accessibilityLabel: "fab desabilitado") {}
                        .disabled(true)
                    MDExtendedFAB(title: "desabilitado", systemImage: "plus") {}
                        .disabled(true)
                }
            }
        }
    }
}

// MARK: - Contêineres

private struct MDCatalogContainers: View {
    let variant: MDCatalogVariant
    let highContrast: Bool?
    @State private var showsSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s16) {
            MDCatalogSample(name: "MDCard") {
                VStack(spacing: MDCardMetrics.spacingBetweenCards) {
                    ForEach(MDCardVariant.allCases, id: \.self) { cardVariant in
                        MDCard(cardVariant) {
                            Text(cardVariant.rawValue)
                                .mdTypography(.bodyMedium)
                                .foregroundStyle(.md(.onSurface))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(.bottom, MDSpacing.s4)
            }
            MDCatalogSample(name: "MDListItem: uma, duas e três linhas, selecionado, com elementos") {
                VStack(spacing: 0) {
                    MDListItem(headline: "uma linha")
                    MDDivider(leadingInset: MDDividerMetrics.listInset)
                    MDListItem(headline: "duas linhas", supporting: "texto de apoio")
                    MDDivider(leadingInset: MDDividerMetrics.listInset)
                    MDListItem(headline: "três linhas", supporting: "texto de apoio", overline: "overline")
                    MDDivider(leadingInset: MDDividerMetrics.listInset)
                    MDListItem(headline: "selecionado", supporting: "texto de apoio", isSelected: true) {
                        Image(systemName: "person")
                    }
                    MDDivider(leadingInset: MDDividerMetrics.listInset)
                    MDListItem(headline: "início e fim", supporting: "texto de apoio") {
                        Image(systemName: "pills")
                    } trailing: {
                        Image(systemName: "chevron.right")
                    }
                }
            }
            MDCatalogSample(name: "MDSheetHeader, mdSheetStyle e véu (scrim 0,32)") {
                VStack(alignment: .leading, spacing: MDSpacing.s8) {
                    MDSheetHeader(title: "MDSheetHeader")
                        .background(.md(.surfaceContainerLow))
                    Button { showsSheet = true } label: { MDButtonLabel(title: "folha") }
                        .buttonStyle(.md(.tonal))
                    MDRoundedShape(.medium)
                        .fill(MDRoleStyle(MDScrimMetrics.color, opacity: MDScrimMetrics.opacity))
                        .frame(height: 40)
                }
            }
        }
        .sheet(isPresented: $showsSheet) {
            VStack(alignment: .leading) {
                MDSheetHeader(title: "mdSheetStyle")
                Button { showsSheet = false } label: { MDButtonLabel(title: "fechar") }
                    .buttonStyle(.md(.text))
                    .padding(.horizontal, MDSpacing.s16)
                Spacer()
            }
            .mdSheetStyle()
            .mdCatalogEnvironment(variant, highContrast: highContrast)
        }
    }
}

// MARK: - Entrada

private struct MDCatalogInput: View {
    @State private var empty = ""
    @State private var filled = "texto digitado"
    @State private var segment = 1
    @State private var filterOn = true

    var body: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s16) {
            ForEach(MDTextFieldVariant.allCases, id: \.self) { fieldVariant in
                MDCatalogSample(name: "MDTextField \(fieldVariant.rawValue)") {
                    VStack(spacing: MDSpacing.s12) {
                        MDTextField(text: $empty, placeholder: "placeholder", variant: fieldVariant)
                        MDTextField(text: $empty, placeholder: "placeholder", label: "vazio com rótulo", variant: fieldVariant)
                        MDTextField(
                            text: $filled, placeholder: "placeholder", label: "preenchido", variant: fieldVariant,
                            supportingText: "texto de apoio", leadingSystemImage: "magnifyingglass"
                        ) {
                            Image(systemName: "xmark.circle")
                        }
                        MDTextField(
                            text: $filled, placeholder: "placeholder", label: "com erro", variant: fieldVariant,
                            errorText: "texto de erro"
                        )
                        MDTextField(text: $filled, placeholder: "placeholder", label: "desabilitado", variant: fieldVariant)
                            .disabled(true)
                    }
                }
            }
            ForEach(MDChipKind.allCases, id: \.self) { kind in
                MDCatalogSample(name: "MDChip \(kind.rawValue): repouso, selecionado, desabilitado") {
                    MDCatalogRow {
                        MDChip("repouso", kind: kind, systemImage: "tag") {}
                        MDChip("selecionado", kind: kind, systemImage: "tag", isSelected: true) {}
                        MDChip("desabilitado", kind: kind, systemImage: "tag") {}
                            .disabled(true)
                    }
                }
            }
            MDCatalogSample(name: "MDChip filter alternando") {
                MDChip("filtro", kind: .filter, isSelected: filterOn) { filterOn.toggle() }
            }
            MDCatalogSample(name: "MDInputChip, removível, desabilitado e MDStaticChip") {
                MDCatalogRow {
                    MDInputChip("só mostra", systemImage: "person")
                    MDInputChip("removível", systemImage: "person", removeAccessibilityLabel: "remover") {}
                    MDInputChip("desabilitado", removeAccessibilityLabel: "remover") {}
                        .disabled(true)
                    MDStaticChip("estático", systemImage: "pin")
                }
            }
            MDCatalogSample(name: "MDSegmentedButton e desabilitado") {
                VStack(alignment: .leading, spacing: MDSpacing.s8) {
                    MDSegmentedButton(selection: $segment, segments: segments, accessibilityLabel: "segmentado")
                    MDSegmentedButton(selection: $segment, segments: segments, accessibilityLabel: "segmentado desabilitado")
                        .disabled(true)
                }
            }
        }
    }

    private var segments: [MDSegment<Int>] {
        [MDSegment(0, title: "dia"), MDSegment(1, title: "semana"), MDSegment(2, title: "mês")]
    }
}

// MARK: - Navegação

private struct MDCatalogNavigation: View {
    @State private var barSelection = 0
    @State private var railSelection = 1

    private var destinations: [MDNavigationDestination<Int>] {
        [
            MDNavigationDestination(0, title: "mural", systemImage: "house", selectedSystemImage: "house.fill"),
            MDNavigationDestination(1, title: "agenda", systemImage: "calendar"),
            MDNavigationDestination(2, title: "remédios", systemImage: "pills", selectedSystemImage: "pills.fill"),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s16) {
            MDCatalogSample(name: "MDNavigationBar") {
                MDNavigationBar(selection: $barSelection, destinations: destinations)
            }
            MDCatalogSample(name: "MDNavigationRail") {
                MDNavigationRail(selection: $railSelection, destinations: destinations)
                    .frame(height: 280)
            }
            MDCatalogSample(name: "MDTopAppBar parada") {
                MDTopAppBar(title: "barra superior")
            }
            MDCatalogSample(name: "MDTopAppBar com conteúdo rolado, início e ações") {
                MDTopAppBar(title: "barra rolada", isScrolled: true) {
                    MDIconButton(systemImage: "chevron.left", accessibilityLabel: "voltar") {}
                } trailing: {
                    MDIconButton(systemImage: "ellipsis", accessibilityLabel: "mais") {}
                }
            }
        }
    }
}

// MARK: - Retorno

private struct MDCatalogFeedback: View {
    var body: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s16) {
            MDCatalogSample(name: "MDCircularProgressStyle determinado: 0, 0,25, 0,5, 1") {
                MDCatalogRow {
                    ForEach([0.0, 0.25, 0.5, 1.0], id: \.self) { value in
                        ProgressView(value: value)
                            .progressViewStyle(.mdCircular)
                    }
                }
            }
            MDCatalogSample(name: "MDCircularProgressStyle indeterminado") {
                ProgressView()
                    .progressViewStyle(.mdCircular)
            }
            MDCatalogSample(name: "mdSkeleton ativo e MDSkeletonBlock") {
                VStack(alignment: .leading, spacing: MDSpacing.s8) {
                    skeletonContent.mdSkeleton(isActive: true)
                    MDSkeletonBlock(height: 48, corner: .medium)
                }
            }
            MDCatalogSample(name: "mdSkeleton inativo") {
                skeletonContent.mdSkeleton(isActive: false)
            }
        }
    }

    private var skeletonContent: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s4) {
            Text("título do conteúdo")
                .mdTypography(.titleMedium)
                .foregroundStyle(.md(.onSurface))
            Text("texto de apoio do conteúdo")
                .mdTypography(.bodyMedium)
                .foregroundStyle(.md(.onSurfaceVariant))
        }
    }
}
#endif
