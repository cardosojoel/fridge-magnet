import MaterialDesign
import SwiftUI

/// Papel de um membro da casa. Só usado para escolher o SF Symbol e o rótulo de `FMRoleBadge`;
/// o modelo de domínio de rede (`MemberRole`) é um tipo separado.
enum FMHouseholdRole {
    case admin
    case adult
    case child
    /// Papel que esta versão do app não conhece (A18): aparece como "Membro"; a permissão
    /// é decidida no servidor.
    case member

    var symbolName: String {
        switch self {
        case .admin: "crown.fill"
        case .adult: "person.fill"
        case .child: "figure.child"
        case .member: "person.crop.circle"
        }
    }

    var label: String {
        switch self {
        case .admin: FMCopy.householdRoleAdmin
        case .adult: FMCopy.householdRoleAdult
        case .child: FMCopy.householdRoleChild
        case .member: FMCopy.householdRoleMember
        }
    }
}

/// Selo de papel (Admin/Adulto/Criança, ou "Membro" para um papel que esta versão do app não
/// conhece, A18). Deliberadamente sem cor semântica — a diferenciação é só por SF Symbol, para
/// continuar legível em daltonismo. O selo só mostra; o que cada papel pode fazer é decidido no
/// servidor.
struct FMRoleBadge: View {
    let role: FMHouseholdRole

    var body: some View {
        MDStaticChip(role.label, systemImage: role.symbolName)
    }
}

/// Selo de recado fixado (D-14, plano 02-12) — `pin.fill` + "Fixado". Estado só de leitura.
/// Rótulo de acessibilidade igual à cópia do selo, por contrato ("the badge reads 'Fixado'").
struct FMPinnedBadge: View {
    var body: some View {
        MDStaticChip(FMCopy.muralRecadoPinnedBadgeLabel, systemImage: "pin.fill")
            .accessibilityLabel(FMCopy.muralRecadoPinnedBadgeLabel)
    }
}

/// Legenda sobre uma foto (data de captura, "Falha no envio"): contêiner opaco de superfície
/// inversa, que mantém o contraste mínimo sobre foto clara ou escura em todos os esquemas.
struct FMOnPhotoLabel: View {
    let text: String
    let systemImage: String?

    static let container: MDColorRole = .inverseSurface
    static let content: MDColorRole = .inverseOnSurface

    init(_ text: String, systemImage: String? = nil) {
        self.text = text
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(spacing: MDSpacing.s4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .accessibilityHidden(true)
            }
            Text(text)
        }
        .mdTypography(.bodyMedium)
        .foregroundStyle(MDRoleStyle(Self.content))
        .padding(.horizontal, MDSpacing.s8)
        .padding(.vertical, MDSpacing.s4)
        .background(MDRoleStyle(Self.container), in: MDRoundedShape(.full))
    }
}

/// Rótulo de um botão que mora sobre a foto (o "tentar de novo" da foto que falhou): a mesma
/// legenda de `FMOnPhotoLabel`, com a área tocável mínima do pacote (48 no iPhone e no iPad,
/// 36 no Mac). Sozinha, a legenda tem cerca de 28 de altura, pequena demais para o dedo, e esse
/// toque é o único caminho para recuperar uma foto que não subiu.
struct FMOnPhotoButtonLabel: View {
    let text: String
    let systemImage: String?

    init(_ text: String, systemImage: String? = nil) {
        self.text = text
        self.systemImage = systemImage
    }

    var body: some View {
        FMOnPhotoLabel(text, systemImage: systemImage)
            .mdTouchTarget()
    }
}

/// Legenda de data de captura sobre uma foto de carrossel (D-11, plano 02-09) — renderizada
/// **somente** quando o dia de calendário da captura difere do dia do post (o caso da foto de
/// exame tirada em outro dia); no caso comum — mesmo dia, ou foto sem metadado — a view não
/// desenha nada, e quem usa pode posicionar a legenda incondicionalmente.
///
/// Ancoragem: quem usa põe a `FMPhotoDateBadge` em `alignment: .bottomLeading` com recuo de
/// `MDSpacing.s8` dos dois lados — o centro inferior é território do indicador de página do
/// `FMPhotoCarousel`, e sobrepor as duas ancoragens num carrossel de 2+ fotos é o erro
/// esperado aqui.
struct FMPhotoDateBadge: View {
    let capturedAt: Date
    let postedAt: Date

    /// A **única** materialização da regra de D-11 em todo o cliente — os três carrosséis
    /// (compose, cartão do feed, detalhe) chamam este ponto; nenhuma view reimplementa a
    /// comparação de dia. `Calendar.current`: o dia relevante é o do fuso do aparelho.
    static func shouldDisplay(capturedAt: Date, postedAt: Date) -> Bool {
        !Calendar.current.isDate(capturedAt, inSameDayAs: postedAt)
    }

    var body: some View {
        if Self.shouldDisplay(capturedAt: capturedAt, postedAt: postedAt) {
            FMOnPhotoLabel(FMCopy.muralPhotoCapturedAtCaption(capturedAt))
        }
    }
}
