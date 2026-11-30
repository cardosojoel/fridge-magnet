import FridgeMagnetShared
import Vapor

/// Autorização por papel (IDENT-06), resolvida sempre do banco — nunca de cabeçalho, query
/// string, corpo do request ou claim customizada do JWT. Roda **depois** de
/// `HouseholdContextMiddleware`: o papel já está em `req.householdContext?.role`, lido da
/// linha real de `household_members` do usuário autenticado dentro da mesma transação. Um
/// JWT emitido antes de um rebaixamento não pode continuar valendo como admin até expirar —
/// o papel é sempre relido a cada request, nunca cacheado no token.
///
/// Registrada por `HouseholdController` nas rotas admin-only (criar, listar e revogar
/// convites; trocar o papel de um membro; remover um membro): `RequireRoleMiddleware([.admin])`.
///
/// O papel que esta checagem vê foi lido no começo da transação, antes de qualquer trava da
/// casa. Por isso as rotas admin-only que gravam (`createInvite`, `revokeInvites`,
/// `updateMemberRole` e `removeMember`) não se apoiam só nela: depois de pegar a trava, releem
/// a filiação de quem pede como admin e respondem 403 sem gravar se outro admin o removeu ou
/// rebaixou enquanto ele esperava (A6), ou se a casa foi apagada nesse meio tempo (A8). Papel
/// que esta versão do servidor não conhece nunca chega aqui: o middleware de contexto já
/// responde 500 para ele.
struct RequireRoleMiddleware: AsyncMiddleware {
    let allowedRoles: Set<MemberRole>

    init(_ allowedRoles: [MemberRole]) {
        self.allowedRoles = Set(allowedRoles)
    }

    func respond(to req: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        guard let context = req.householdContext else {
            // Sempre roda atrás de HouseholdContextMiddleware, que já responde 403 sem
            // contexto — este guard é só defesa contra o caso impossível de rodar sem ele.
            throw Abort(.forbidden)
        }

        guard allowedRoles.contains(context.role) else {
            let response = Response(status: .forbidden)
            try response.content.encode(
                APIErrorResponse(code: .forbidden, message: "Você não tem permissão para esta ação."),
                as: .json
            )
            return response
        }

        return try await next.respond(to: req)
    }
}
