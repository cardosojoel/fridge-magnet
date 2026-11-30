import Fluent
import FluentSQL
import Foundation
import FridgeMagnetShared
import Vapor

/// `POST /api/v1/devices` — registro de device token de push (IDENT-05, IDENT-06).
///
/// A rota de push de teste (`POST /api/v1/dev/push-test`) **não** é registrada por
/// `boot(routes:)`: ela só existe quando `configure.swift` chama `registerDevRoutes(_:)`, e
/// só fora de `.testing`/produção — ausência de rota, não checagem em runtime (T-11-04).
struct DeviceController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let devices = routes.grouped("api", "v1", "devices")
        let authenticated = devices.grouped(SessionAuthenticator(), User.guardMiddleware())
        // Fora de `HouseholdContextMiddleware` de propósito: quem ainda não tem casa também
        // precisa tirar este aparelho da conta anterior (achado C1). O contexto é aplicado
        // dentro do próprio handler, com a mesma consulta do middleware.
        authenticated.post(use: register)
    }

    // MARK: POST /api/v1/devices

    @Sendable
    func register(req: Request) async throws -> Response {
        let user = try req.auth.require(User.self)
        let userID = try user.requireID()

        let body = try req.content.decode(DeviceRegistrationRequest.self)
        let trimmedToken = body.apnsToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedToken.isEmpty else {
            return try Self.errorResponse(code: .validation, message: "apnsToken inválido.", status: .badRequest)
        }
        let platform = body.platform.rawValue
        let environment = body.environment.rawValue

        // Usuário e casa vêm do JWT verificado e de `household_members` — nunca do corpo
        // (`DeviceRegistrationRequest` nem carrega esses campos, IDENT-06). A resolução de casa
        // é a de `HouseholdContextMiddleware.membership(of:on:)`, o mesmo helper do middleware,
        // que falha fechado se a pessoa tiver mais de uma filiação.
        // `claim_device_token` (migração `AddDeviceTokenClaim`) faz o upsert pelo token, ou
        // apaga a linha quando não há casa. Nenhum log aqui leva o token.
        let outcome = try await req.db.transaction { transactionDB -> String in
            guard let sql = transactionDB as? SQLDatabase else {
                fatalError("DeviceController.register exige um SQLDatabase (FluentSQL escape hatch)")
            }
            try await HouseholdContextMiddleware.applyCurrentUserContext(userID: userID, on: transactionDB)
            if let membership = try await HouseholdContextMiddleware.membership(of: userID, on: transactionDB) {
                try await HouseholdContextMiddleware.applyCurrentHouseholdContext(
                    householdID: membership.$household.id,
                    on: transactionDB
                )
            }
            guard let row = try await sql.raw("""
                SELECT claim_device_token(\(bind: trimmedToken), \(bind: platform), \(bind: environment)) AS outcome
                """).first()
            else {
                throw Abort(.internalServerError)
            }
            return try row.decode(column: "outcome", as: String.self)
        }

        switch outcome {
        case "created":
            return Response(status: .created)
        case "updated":
            return Response(status: .ok)
        case "released":
            // Sem casa, a linha da conta anterior foi apagada e não há onde guardar o
            // aparelho — mesmo 403 do `HouseholdContextMiddleware`.
            return try Self.errorResponse(
                code: .forbidden,
                message: "Você ainda não pertence a uma casa.",
                status: .forbidden
            )
        default:
            // Resultado que a função não devolve hoje: nunca vira sucesso nem 403 por engano.
            req.logger.error("Registro de aparelho: resultado inesperado da transferência")
            throw Abort(.internalServerError)
        }
    }

    // MARK: POST /api/v1/dev/push-test (só development, ver `registerDevRoutes`)

    /// Registrada só por `configure.swift`, e só quando `app.environment == .development` —
    /// ausência de rota, não checagem em runtime (T-11-04). `DeviceTokenTests` chama esta
    /// função diretamente sobre uma `Application` de teste (`.testing`) para exercitar o
    /// comportamento admin-only da rota sem precisar de credenciais reais de APNs; o próprio
    /// gate de ambiente (chamar isto só em `.development`) é verificado por inspeção de
    /// código em `configure.swift`, não repetido aqui via boot real em `.production`.
    static func registerDevRoutes(_ app: Application) throws {
        let devRoutes = app.routes.grouped("api", "v1", "dev")
        let authenticated = devRoutes.grouped(SessionAuthenticator(), User.guardMiddleware())
        let scoped = authenticated.grouped(HouseholdContextMiddleware())
        let adminScoped = scoped.grouped(RequireRoleMiddleware([.admin]))
        adminScoped.post("push-test", use: pushTest)
    }

    @Sendable
    static func pushTest(req: Request) async throws -> Response {
        guard let context = req.householdContext else {
            throw Abort(.forbidden)
        }
        let user = try req.auth.require(User.self)
        let userID = try user.requireID()

        let tokens = try await DeviceToken.query(on: req.scopedDB)
            .filter(\.$user.$id == userID)
            .filter(\.$household.$id == context.householdID)
            .all()

        for token in tokens {
            try await req.application.pushService.send(
                to: token,
                title: "FridgeMagnet",
                body: "Notificação de teste.",
                on: req.scopedDB
            )
        }

        return Response(status: .ok)
    }

    private static func errorResponse(code: APIErrorCode, message: String, status: HTTPStatus) throws -> Response {
        try Self.jsonResponse(APIErrorResponse(code: code, message: message), status: status)
    }

    private static func jsonResponse(_ body: some Encodable, status: HTTPStatus) throws -> Response {
        let response = Response(status: status)
        try response.content.encode(body, as: .json)
        return response
    }
}
