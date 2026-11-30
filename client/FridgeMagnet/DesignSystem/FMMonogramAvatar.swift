import MaterialDesign
import SwiftUI

/// Avatar de monograma (círculo com a inicial) da linha de membro da Casa e da linha de
/// comentário — tokens de avatar de item de lista do Material: círculo de 40 em
/// `primaryContainer`, inicial em `titleMedium` sobre `onPrimaryContainer`.
struct FMMonogramAvatar: View {
    let initial: String

    static let size: CGFloat = MDListItemMetrics.leadingAvatarSize

    init(initial: String) {
        self.initial = initial
    }

    /// Inicial do membro na lista da Casa: primeira letra do nome sem espaços nas pontas,
    /// maiúscula; `?` quando o nome é nulo ou em branco (a Apple só manda o nome na primeira vez).
    static func memberInitial(_ displayName: String?) -> String {
        displayName?.trimmingCharacters(in: .whitespaces).first.map(String.init)?.uppercased() ?? "?"
    }

    /// Inicial do autor de um comentário: primeira letra do nome, maiúscula; sem nome, a do
    /// texto "Sem nome" (`S`).
    static func commentInitial(_ authorDisplayName: String?) -> String {
        String((authorDisplayName ?? FMCopy.householdUnnamedMember).prefix(1)).uppercased()
    }

    var body: some View {
        Text(initial)
            .mdTypography(.titleMedium)
            .foregroundStyle(.md(.onPrimaryContainer))
            .frame(width: Self.size, height: Self.size)
            .background(MDRoleStyle(.primaryContainer), in: Circle())
    }
}
