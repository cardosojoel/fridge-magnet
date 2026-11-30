import Foundation

/// Cópia dos pushes de @menção do mural (D-05, D-09). O título segue o `02-UI-SPEC.md`
/// §Copywriting Contract ("Push — @mention in recado" / "Push — @mention in comment"); os
/// corpos não: o contrato previa um trecho do recado depois do nome do autor, e a decisão do
/// Joel de 29/11/2026 (achado A15) tirou esse trecho. Este arquivo é a ÚNICA cópia destas
/// strings, no backend e no cliente: nenhuma view do app as duplica, porque o push é
/// renderizado pelo APNs na tela bloqueada do aparelho, não pelo app.
enum MuralPushCopy {
    /// Título de todo push de @menção — recado ou comentário, mesmo texto nos dois casos.
    static let mentionTitle = "Você foi mencionado"

    /// Texto genérico por decisão do Joel de 29/11/2026 (achado A15, R3): o aviso aparece na
    /// tela bloqueada e nunca leva trecho do recado ou do comentário. Nenhum parâmetro aqui
    /// recebe o texto, de propósito.
    static func recadoMentionBody(author: String) -> String {
        "\(author) marcou você num recado"
    }

    /// Mesma infraestrutura de fan-out do recado (D-09), corpo de cópia diferente. Também
    /// sem trecho do comentário (A15).
    static func commentMentionBody(author: String) -> String {
        "\(author) marcou você num comentário"
    }
}
