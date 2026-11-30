import Foundation

/// Vocabulário de erro de toda a API do FridgeMagnet.
///
/// Arquivo próprio (separado de `AuthDTO.swift`) porque este é o conjunto de códigos de
/// erro consumido por planos de várias ondas — não é específico do fluxo de identidade.
///
/// Os cinco caminhos de rejeição de token da Task 2 (chave errada, `aud` errado, `iss`
/// errado, `exp` vencido, token forjado) devolvem todos `.invalidToken` — nunca uma
/// mensagem que diferencie o motivo, para não entregar a um atacante um oráculo sobre o
/// estado do JWKS ou sobre quais tokens já existiram.
public enum APIErrorCode: String, Codable, Sendable {
    case unauthorized
    case forbidden
    case invalidToken
    case householdFull
    case inviteInvalid
    case inviteExpired
    case validation
    case internalError
    /// `POST /api/v1/households` e `POST /api/v1/households/join` quando o usuário já pertence
    /// a uma casa (409) — plano 01-02; `join` desde o achado A5 (decisão do Joel de 29/11/2026,
    /// item 1).
    case alreadyMember
    /// `PATCH /api/v1/households/current/members/:memberID/role` (409) — rebaixar este
    /// membro deixaria a casa sem nenhum admin. Plano 01-06; reaproveitado pelo plano 01-10
    /// nas rotas de remoção e saída, que podem violar a mesma invariante.
    case lastAdmin
    /// `DELETE /api/v1/households/current/members/:memberID` (409) — o admin tentou remover
    /// a si mesmo por esta rota. Sair tem rota própria (`DELETE .../membership`), que aplica
    /// a invariante de último admin em vez de escapar dela (plano 01-10).
    case cannotRemoveSelf
    /// `PATCH /api/v1/recados/:id`, `DELETE /api/v1/recados/:id` (403) — quem não é o autor
    /// tentou editar/apagar. Plano 02-01, D-03: sem exceção de moderação para admin.
    case notAuthor
    /// Corpo de `POST /api/v1/recados` ou `POST .../comments` que @menciona um `user_id` que
    /// não é membro da casa do requisitante (422). Plano 02-02.
    case notHouseholdMember
    /// `POST /api/v1/recados/:id/photos/presign` além de 10 fotos no carrossel (400).
    /// Plano 02-04, D-02.
    case photoLimitExceeded
    /// `POST /api/v1/recados/:id/photos/confirm` nomeando um objeto que ainda não existe no
    /// bucket (409) — o confirm faz `HEAD` contra o armazenamento antes de gravar a linha.
    /// Plano 02-04, 02-RESEARCH.md Pitfall 3.
    case photoNotUploaded
    /// `DELETE /api/v1/households/current/membership` (409) — quem sai é o único membro da
    /// casa e não confirmou apagá-la, ou confirmou apagar outra casa (`LeaveHouseholdRequest`).
    /// Nada é apagado; o app recarrega a casa e pede a confirmação. Achado A8, decisão do Joel
    /// de 29/11/2026, item 2.
    case householdDeletionNotConfirmed
}

/// Corpo de erro padrão devolvido por qualquer rota da API.
///
/// `message` é sempre um texto seguro para exibir ao usuário — nunca vaza detalhe interno
/// (stack trace, motivo específico de rejeição, nome de coluna, etc.).
public struct APIErrorResponse: Codable, Sendable {
    public var code: APIErrorCode
    public var message: String

    public init(code: APIErrorCode, message: String) {
        self.code = code
        self.message = message
    }
}
