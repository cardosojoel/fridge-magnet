import Fluent
import FluentSQL
import Foundation
import FridgeMagnetShared
import Vapor

/// `POST /api/v1/households`, `GET /api/v1/households/current` (plano 01-02) e as rotas de
/// convite/papel do plano 01-06.
///
/// `POST /households` e `POST /households/join` **não** rodam atrás de
/// `HouseholdContextMiddleware`: ambas existem exatamente para o momento em que o usuário
/// ainda não tem casa (ou está prestes a ganhar uma), então gerenciam sua própria
/// transação/contexto RLS em vez de depender de um contexto que, por definição, ainda não
/// existe. Toda outra rota deste controller já pressupõe uma casa e roda atrás de
/// `HouseholdContextMiddleware`; as rotas admin-only (criar, listar e revogar convite; trocar
/// papel e remover membro) rodam também atrás de `RequireRoleMiddleware([.admin])`.
///
/// Uma casa por pessoa (A5, decisão do Joel de 29/11/2026, item 1): `create` e `join` recusam
/// quem já pertence a uma casa com o mesmo 409 `alreadyMember`. Na corrida em que as duas
/// leituras ainda não enxergam a outra filiação (dois pedidos da mesma pessoa para casas
/// diferentes, ou criar e entrar juntos), quem barra é o índice único de
/// `AddOneHouseholdPerUser`, e a recusa dele vira o mesmo 409, fora da transação.
struct HouseholdController: RouteCollection {
    /// Hard cap do nome da casa — 01-UI-SPEC.md, vale independentemente do que o cliente
    /// permita digitar.
    static let maxHouseholdNameLength = 40

    /// Limite de membros por casa (D-08, IDENT-04).
    static let maxHouseholdMembers = 10

    /// Validade de um convite recém-criado (D-06).
    static let inviteLifetime: TimeInterval = 7 * 24 * 60 * 60

    /// Tentativas de gerar um código único antes de desistir — uma colisão real com um
    /// alfabeto de 31^6 possibilidades é astronomicamente improvável; o limite existe só
    /// para nunca travar o request num laço infinito se algo estiver errado.
    static let maxInviteCodeAttempts = 5

    func boot(routes: any RoutesBuilder) throws {
        let households = routes.grouped("api", "v1", "households")
        let authenticated = households.grouped(SessionAuthenticator(), User.guardMiddleware())

        authenticated.post(use: create)
        authenticated.post("join", use: join)

        let scoped = authenticated.grouped(HouseholdContextMiddleware())
        scoped.get("current", use: current)
        scoped.get("current", "members", use: members)
        // Auto-serviço (plano 01-10): qualquer papel pode sair, sem `RequireRoleMiddleware`.
        // Caminho deliberadamente separado da rota admin-only abaixo — nunca um ramo
        // "a menos que seja você mesmo" dentro dela (T-10-04/T-10-06).
        scoped.delete("current", "membership", use: leaveHousehold)

        let adminScoped = scoped.grouped(RequireRoleMiddleware([.admin]))
        adminScoped.post("current", "invites", use: createInvite)
        adminScoped.get("current", "invites", use: listInvites)
        adminScoped.delete("current", "invites", use: revokeInvites)
        adminScoped.patch("current", "members", ":memberID", "role", use: updateMemberRole)
        adminScoped.delete("current", "members", ":memberID", use: removeMember)
    }

    @Sendable
    func create(req: Request) async throws -> Response {
        let user = try req.auth.require(User.self)
        let userID = try user.requireID()

        let body = try req.content.decode(CreateHouseholdRequest.self)
        let trimmedName = body.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, trimmedName.count <= Self.maxHouseholdNameLength else {
            return try Self.errorResponse(
                code: .validation,
                message: "O nome da casa deve ter entre 1 e \(Self.maxHouseholdNameLength) caracteres.",
                status: .badRequest
            )
        }

        do {
            return try await req.db.transaction { transactionDB in
                // Bootstrap: sem isso, a policy de household_members não encontraria a própria
                // linha do usuário para o 409 abaixo — ver comentário em CreateHouseholdSchema.
                try await HouseholdContextMiddleware.applyCurrentUserContext(userID: userID, on: transactionDB)

                let existingMembership = try await HouseholdContextMiddleware.membership(of: userID, on: transactionDB)
                guard existingMembership == nil else {
                    return try Self.alreadyMemberResponse()
                }

                // Gerado no servidor, aplicado como contexto ANTES do insert — é o que satisfaz
                // a policy `household_isolation` (`id = app.current_household_id`) para a
                // própria linha que estamos criando.
                let householdID = UUID()
                try await HouseholdContextMiddleware.applyCurrentHouseholdContext(
                    householdID: householdID,
                    on: transactionDB
                )

                let household = Household(id: householdID, name: trimmedName)
                try await household.save(on: transactionDB)

                // Papel do criador: sempre .admin, decidido aqui — nunca lido de
                // CreateHouseholdRequest, que nem carrega esse campo (T-02-03).
                let member = HouseholdMember(
                    householdID: householdID,
                    userID: userID,
                    role: MemberRole.admin.rawValue
                )
                try await Self.saveMembership(member, on: transactionDB)

                let dto = HouseholdDTO(id: householdID, name: trimmedName, memberCount: 1, myRole: .admin)
                return try Self.jsonResponse(dto, status: .created)
            }
        } catch is AlreadyInAHouseholdError {
            // A5: o índice barrou a filiação (outro `create` ou um `join` da mesma pessoa ao
            // mesmo tempo). Fora da transação de propósito: o ROLLBACK já levou a linha de
            // `households` gravada acima quando o erro chegou aqui.
            return try Self.alreadyMemberResponse()
        }
    }

    @Sendable
    func current(req: Request) async throws -> Response {
        guard let context = req.householdContext else {
            // HouseholdContextMiddleware já responde 403 quando não há contexto — este
            // guard é só defesa contra o caso impossível de a rota rodar sem o middleware.
            throw Abort(.forbidden)
        }

        guard let household = try await Household.find(context.householdID, on: req.scopedDB) else {
            throw Abort(.internalServerError)
        }

        let memberCount = try await HouseholdMember.query(on: req.scopedDB)
            .filter(\.$household.$id == context.householdID)
            .count()

        let dto = HouseholdDTO(
            id: context.householdID,
            name: household.name,
            memberCount: memberCount,
            myRole: context.role
        )
        return try Self.jsonResponse(dto, status: .ok)
    }

    // MARK: POST /api/v1/households/current/invites

    @Sendable
    func createInvite(req: Request) async throws -> Response {
        guard let context = req.householdContext else {
            throw Abort(.forbidden)
        }
        let user = try req.auth.require(User.self)
        let userID = try user.requireID()
        guard let sql = req.scopedDB as? SQLDatabase else {
            fatalError("HouseholdController.createInvite exige um SQLDatabase (FluentSQL escape hatch)")
        }

        // A6: mesmo lock de `join`, `removeMember`, `revokeInvites` e `updateMemberRole`,
        // segurado até o commit da transação do middleware. O middleware leu a filiação e o
        // papel de quem pede ANTES deste ponto. Se outro admin o removeu (ou rebaixou)
        // enquanto este pedido esperava, a revogação de `removeMember` já foi confirmada sem
        // alcançar este convite, que ainda não existia, e quem foi removido sairia com um
        // código vivo. Por isso a linha é lida de novo aqui, já com o lock: comando novo,
        // retrato novo em READ COMMITTED, sob a RLS. Se a remoção ainda não pegou o lock, este
        // INSERT é confirmado antes e o UPDATE dela o alcança.
        guard try await Self.lockHouseholdRow(householdID: context.householdID, on: sql) != nil else {
            // Trava nula: a casa foi apagada enquanto este pedido esperava. O 403 de quem não
            // tem casa, nunca 500.
            return try Self.notInAHouseholdResponse()
        }
        guard try await Self.requesterIsStillAdmin(householdID: context.householdID, userID: userID, on: req.scopedDB) else {
            return try Self.notAllowedResponse()
        }

        let expiresAt = Date().addingTimeInterval(Self.inviteLifetime)

        for attempt in 1...Self.maxInviteCodeAttempts {
            let code = InviteCodeGenerator.generate()
            let invite = HouseholdInvite(
                householdID: context.householdID,
                code: code,
                createdByUserID: userID,
                expiresAt: expiresAt
            )
            do {
                try await invite.save(on: req.scopedDB)
                let dto = InviteDTO(code: code, url: "fridgemagnet://join/\(code)", expiresAt: expiresAt)
                return try Self.jsonResponse(dto, status: .created)
            } catch let error as any DatabaseError where error.isConstraintFailure {
                // Colisão de código (índice único em `code`) — nunca sobrescreve a linha
                // existente; gera de novo (T-06-01).
                req.logger.warning("Colisão de código de convite na tentativa \(attempt) de \(Self.maxInviteCodeAttempts)")
                continue
            }
        }
        req.logger.error("InviteCodeGenerator não produziu um código único após \(Self.maxInviteCodeAttempts) tentativas")
        throw Abort(.internalServerError)
    }

    // MARK: GET /api/v1/households/current/invites

    @Sendable
    func listInvites(req: Request) async throws -> Response {
        guard let context = req.householdContext else {
            throw Abort(.forbidden)
        }

        // Só convite vivo (A7): não revogado e com validade no futuro. Sem nenhum vivo a
        // lista vem vazia, e é isso que faz a folha do cliente gerar um código novo em vez
        // de mostrar para sempre um que já venceu.
        let invites = try await HouseholdInvite.query(on: req.scopedDB)
            .filter(\.$household.$id == context.householdID)
            .filter(\.$revokedAt == nil)
            .filter(\.$expiresAt > Date())
            .sort(\.$createdAt, .descending)
            .all()

        let dtos = invites.map { invite in
            InviteDTO(code: invite.code, url: "fridgemagnet://join/\(invite.code)", expiresAt: invite.expiresAt)
        }
        return try Self.jsonResponse(dtos, status: .ok)
    }

    // MARK: DELETE /api/v1/households/current/invites

    /// Admin-only (A6) — invalida todo convite ainda não revogado da casa, de qualquer admin
    /// que o tenha criado. Sem corpo e sem alvo de propósito: nenhum código viaja na URL (o
    /// log de acesso registra o caminho), e a folha do cliente mostra um código por vez, então
    /// "trocar o código" é revogar todos e criar um; o app pede confirmação antes. Idempotente:
    /// sem convite vivo, 204 do mesmo jeito.
    @Sendable
    func revokeInvites(req: Request) async throws -> Response {
        guard let context = req.householdContext else {
            throw Abort(.forbidden)
        }
        let requester = try req.auth.require(User.self)
        let requesterID = try requester.requireID()
        guard let sql = req.scopedDB as? SQLDatabase else {
            fatalError("HouseholdController.revokeInvites exige um SQLDatabase (FluentSQL escape hatch)")
        }

        // Mesmo lock de `join`, segurado até o commit da transação do middleware. Um `join`
        // que já passou pela primeira leitura do código ou termina antes desta revogação, ou
        // espera o lock e enxerga `revoked_at` na segunda leitura. Sem ele, o admin recebe 204
        // e um `join` em andamento ainda grava depois.
        guard try await Self.lockHouseholdRow(householdID: context.householdID, on: sql) != nil else {
            // Trava nula: a casa foi apagada enquanto este pedido esperava. O 403 de quem não
            // tem casa, nunca 500.
            return try Self.notInAHouseholdResponse()
        }
        guard try await Self.requesterIsStillAdmin(householdID: context.householdID, userID: requesterID, on: req.scopedDB) else {
            return try Self.notAllowedResponse()
        }
        try await Self.revokeLiveInvites(householdID: context.householdID, on: req.scopedDB)
        return Response(status: .noContent)
    }

    /// `UPDATE household_invites SET revoked_at = agora` em todos os convites não revogados
    /// da casa, sem filtro por quem os criou, sob a policy `household_isolation` (o papel de
    /// runtime não é dono da tabela). Usado pela rota acima e por `removeMember`, na transação
    /// do `HouseholdContextMiddleware`. Fica `static` sem `private`, como
    /// `wouldLeaveHouseholdWithoutAdmin`, para qualquer outro caminho que precise invalidar os
    /// convites da casa usar esta função, nunca uma cópia. Quem chama precisa já segurar
    /// `lockHouseholdRow` na mesma transação: é o que ordena a revogação com um `join` ou um
    /// `createInvite` concorrente. Como `lockHouseholdRow` é `private`, isso só se cumpre
    /// dentro deste tipo (por exemplo, em `leaveHousehold`); chamar daqui de fora sem o lock
    /// reabre a corrida.
    static func revokeLiveInvites(householdID: UUID, on database: any Database) async throws {
        try await HouseholdInvite.query(on: database)
            .filter(\.$household.$id == householdID)
            .filter(\.$revokedAt == nil)
            .set(\.$revokedAt, to: Date())
            .update()
    }

    // MARK: POST /api/v1/households/join

    @Sendable
    func join(req: Request) async throws -> Response {
        let user = try req.auth.require(User.self)
        let userID = try user.requireID()

        let body = try req.content.decode(JoinHouseholdRequest.self)
        let normalizedCode = body.code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !normalizedCode.isEmpty else {
            return try Self.errorResponse(code: .inviteInvalid, message: "Código de convite inválido.", status: .notFound)
        }

        do {
            return try await req.db.transaction { transactionDB in
                guard let sql = transactionDB as? SQLDatabase else {
                    fatalError("HouseholdController.join exige um SQLDatabase (FluentSQL escape hatch)")
                }

                // Bootstrap: sem isso, a policy de household_members não encontraria a própria
                // linha do usuário para o caso "já é membro" abaixo — mesmo raciocínio do 409 de
                // `create`.
                try await HouseholdContextMiddleware.applyCurrentUserContext(userID: userID, on: transactionDB)

                // A5: a filiação atual da pessoa, em qualquer casa (decisão do Joel de
                // 29/11/2026, item 1: quem já tem casa não entra em outra).
                let currentMembership = try await HouseholdContextMiddleware.membership(of: userID, on: transactionDB)

                // `resolve_invite` roda como o dono da tabela (SECURITY DEFINER) — funciona
                // mesmo sem nenhum contexto de casa aplicado ainda. Devolve `nil` tanto para
                // código inexistente quanto expirado/revogado.
                guard let householdID = try await Self.resolveInviteHouseholdID(code: normalizedCode, on: sql) else {
                    // Segundo caminho, igualmente confinado (`invite_exists`), só para decidir
                    // entre "nunca existiu" e "existiu mas venceu/foi revogado" — sem conceder
                    // um SELECT direto na tabela (T-06-06).
                    let codeExisted = try await Self.inviteCodeExists(code: normalizedCode, on: sql)
                    if codeExisted {
                        return try Self.inviteExpiredResponse()
                    }
                    return try Self.errorResponse(
                        code: .inviteInvalid,
                        message: "Código de convite inválido.",
                        status: .notFound
                    )
                }

                if let currentMembership, currentMembership.$household.id != householdID {
                    return try Self.alreadyMemberResponse()
                }

                try await HouseholdContextMiddleware.applyCurrentHouseholdContext(
                    householdID: householdID,
                    on: transactionDB
                )

                // A8: a casa pode ter sido apagada entre a resolução do código e aqui.
                guard let household = try await Household.find(householdID, on: transactionDB) else {
                    return try Self.inviteExpiredResponse()
                }

                // Já é membro desta casa? 200 idempotente, nunca uma segunda linha.
                if let currentMembership {
                    return try await Self.alreadyInThisHouseholdResponse(
                        household: household,
                        membership: currentMembership,
                        on: transactionDB
                    )
                }

                // Trava a linha da casa — é este lock que fecha a corrida do cap de 10 (T-06-02,
                // 01-RESEARCH.md Pitfall 3). Contagem e INSERT acontecem dentro da mesma
                // transação que segura este lock.
                guard try await Self.lockHouseholdRow(householdID: householdID, on: sql) != nil else {
                    // A8: apagada pelo último membro enquanto este join esperava a trava.
                    return try Self.inviteExpiredResponse()
                }

                // A6: segunda leitura do convite, já com o lock da casa. O Postgres está em READ
                // COMMITTED: cada comando enxerga o que foi confirmado antes dele começar.
                // `removeMember` e `revokeInvites` revogam segurando este mesmo lock até o commit,
                // então uma revogação que terminou enquanto este `join` esperava aparece aqui. Sem
                // isto, quem passou pela primeira leitura antes da revogação (inclusive o membro que
                // acabou de ser removido) entraria com o código já revogado.
                guard try await Self.resolveInviteHouseholdID(code: normalizedCode, on: sql) == householdID else {
                    return try Self.inviteExpiredResponse()
                }

                // A5/B9: a filiação de novo, já com a trava. Outro join da mesma pessoa para
                // esta casa que terminou enquanto este esperava aparece aqui (200 idempotente);
                // um para outra casa não pega esta trava, e quem o barra é o índice, na gravação.
                if let raced = try await HouseholdContextMiddleware.membership(of: userID, on: transactionDB) {
                    guard raced.$household.id == householdID else {
                        return try Self.alreadyMemberResponse()
                    }
                    return try await Self.alreadyInThisHouseholdResponse(
                        household: household,
                        membership: raced,
                        on: transactionDB
                    )
                }

                let memberCount = try await HouseholdMember.query(on: transactionDB)
                    .filter(\.$household.$id == householdID)
                    .count()
                guard memberCount < Self.maxHouseholdMembers else {
                    return try Self.errorResponse(
                        code: .householdFull,
                        message: "Esta casa já atingiu o limite de \(Self.maxHouseholdMembers) membros.",
                        status: .conflict
                    )
                }

                // Papel de quem entra por convite: sempre .adulto, decidido aqui — nunca lido de
                // JoinHouseholdRequest, que nem carrega esse campo (D-07).
                let member = HouseholdMember(
                    householdID: householdID,
                    userID: userID,
                    role: MemberRole.adulto.rawValue
                )
                try await Self.saveMembership(member, on: transactionDB)

                let dto = HouseholdDTO(
                    id: householdID,
                    name: household.name,
                    memberCount: memberCount + 1,
                    myRole: .adulto
                )
                return try Self.jsonResponse(dto, status: .ok)
            }
        } catch is AlreadyInAHouseholdError {
            // A5: o índice barrou a segunda filiação (outra casa, ao mesmo tempo). Fora da
            // transação de propósito: ela já foi desfeita quando o erro chegou aqui.
            return try Self.alreadyMemberResponse()
        }
    }

    // MARK: GET /api/v1/households/current/members

    @Sendable
    func members(req: Request) async throws -> Response {
        guard let context = req.householdContext else {
            throw Abort(.forbidden)
        }
        let user = try req.auth.require(User.self)
        let userID = try user.requireID()

        let memberships = try await HouseholdMember.query(on: req.scopedDB)
            .filter(\.$household.$id == context.householdID)
            .with(\.$user)
            .sort(\.$createdAt, .ascending)
            .all()

        let dtos = try memberships.map { membership -> MemberDTO in
            MemberDTO(
                id: try membership.requireID(),
                // Plano 02-06: distinto de `id` acima (linha de `household_members`) — este é
                // o `user.id` real que o seletor de menção estruturado precisa enviar em
                // `mentionedUserIDs` (D-06).
                userID: membership.$user.id,
                displayName: membership.user.displayName,
                role: MemberRole(knownRawValue: membership.role) ?? .adulto,
                joinedAt: membership.createdAt ?? Date(),
                // Computado no servidor, nunca inferido no cliente (plano 01-10) —
                // `HouseholdViewModel.canRemove(_:)` usa isto para esconder a ação de
                // remover na própria linha.
                isSelf: membership.$user.id == userID
            )
        }
        return try Self.jsonResponse(dtos, status: .ok)
    }

    // MARK: PATCH /api/v1/households/current/members/:memberID/role

    @Sendable
    func updateMemberRole(req: Request) async throws -> Response {
        guard let context = req.householdContext else {
            throw Abort(.forbidden)
        }
        let requester = try req.auth.require(User.self)
        let requesterID = try requester.requireID()
        guard
            let memberIDRaw = req.parameters.get("memberID"),
            let memberID = UUID(uuidString: memberIDRaw)
        else {
            return try Self.errorResponse(code: .validation, message: "memberID inválido.", status: .badRequest)
        }
        guard let sql = req.scopedDB as? SQLDatabase else {
            fatalError("HouseholdController.updateMemberRole exige um SQLDatabase (FluentSQL escape hatch)")
        }

        let body = try req.content.decode(UpdateMemberRoleRequest.self)

        // Sob RLS, um memberID de outra casa simplesmente não existe nesta consulta — 404,
        // nunca 403 (a rota já provou "você não é admin desta casa" antes de chegar aqui; um
        // memberID estrangeiro não é um problema de permissão, é um recurso que não existe
        // do ponto de vista deste requisitante).
        guard let member = try await HouseholdMember.query(on: req.scopedDB)
            .filter(\.$id == memberID)
            .filter(\.$household.$id == context.householdID)
            .with(\.$user)
            .first()
        else {
            throw Abort(.notFound)
        }

        // Trava a linha da casa — mesmo lock/mecanismo usado pelo cap de 10 membros em
        // `join` — para a checagem de invariante de último admin ficar serializada com
        // qualquer outra escrita concorrente nesta casa.
        guard try await Self.lockHouseholdRow(householdID: context.householdID, on: sql) != nil else {
            // Trava nula: a casa foi apagada enquanto este pedido esperava. O 403 de quem não
            // tem casa, nunca 500.
            return try Self.notInAHouseholdResponse()
        }
        guard try await Self.requesterIsStillAdmin(householdID: context.householdID, userID: requesterID, on: req.scopedDB) else {
            return try Self.notAllowedResponse()
        }

        let isDemotingTheOnlyAdmin = member.role == MemberRole.admin.rawValue && body.role != .admin
        if isDemotingTheOnlyAdmin {
            let wouldOrphanHousehold = try await Self.wouldLeaveHouseholdWithoutAdmin(
                householdID: context.householdID,
                excludingMemberID: memberID,
                on: req.scopedDB
            )
            guard !wouldOrphanHousehold else {
                return try Self.errorResponse(
                    code: .lastAdmin,
                    message: "A casa precisa de pelo menos um admin.",
                    status: .conflict
                )
            }
        }

        member.role = body.role.rawValue
        try await member.save(on: req.scopedDB)

        let dto = MemberDTO(
            id: try member.requireID(),
            userID: member.$user.id,
            displayName: member.user.displayName,
            role: body.role,
            joinedAt: member.createdAt ?? Date(),
            isSelf: member.$user.id == requesterID
        )
        return try Self.jsonResponse(dto, status: .ok)
    }

    // MARK: DELETE /api/v1/households/current/members/:memberID

    /// Admin-only (`RequireRoleMiddleware([.admin])`, boot()) — remove outro membro da casa.
    /// IDENT-06 aplicado a uma segunda ação (a primeira foi gerar convite, plano 01-06), sem
    /// caminho paralelo de autorização.
    @Sendable
    func removeMember(req: Request) async throws -> Response {
        guard let context = req.householdContext else {
            throw Abort(.forbidden)
        }
        let requester = try req.auth.require(User.self)
        let requesterID = try requester.requireID()
        guard
            let memberIDRaw = req.parameters.get("memberID"),
            let memberID = UUID(uuidString: memberIDRaw)
        else {
            return try Self.errorResponse(code: .validation, message: "memberID inválido.", status: .badRequest)
        }
        guard let sql = req.scopedDB as? SQLDatabase else {
            fatalError("HouseholdController.removeMember exige um SQLDatabase (FluentSQL escape hatch)")
        }

        // Sob RLS, um memberID de outra casa simplesmente não existe nesta consulta — 404,
        // nunca 403 (mesmo raciocínio de updateMemberRole, T-06-05/T-10-05): o handler não
        // pode confirmar a existência de um membro alheio.
        guard let member = try await HouseholdMember.query(on: req.scopedDB)
            .filter(\.$id == memberID)
            .filter(\.$household.$id == context.householdID)
            .first()
        else {
            throw Abort(.notFound)
        }

        // Remover a si mesmo por esta rota admin-only é sempre recusado — sair tem rota
        // própria (`DELETE .../membership`), que aplica a invariante de último admin em vez
        // de escapar dela (T-10-06).
        guard member.$user.id != requesterID else {
            return try Self.errorResponse(
                code: .cannotRemoveSelf,
                message: "Use a opção Sair da casa para deixar a casa.",
                status: .conflict
            )
        }

        // `SELECT ... FOR UPDATE` na linha da casa — mesmo lock reaproveitado pelo cap de 10
        // (join) e pelo rebaixamento de papel (updateMemberRole), agora também contra a
        // corrida simétrica de duas remoções/saídas concorrentes (T-10-01).
        guard try await Self.lockHouseholdRow(householdID: context.householdID, on: sql) != nil else {
            // Trava nula: a casa foi apagada enquanto este pedido esperava. O 403 de quem não
            // tem casa, nunca 500.
            return try Self.notInAHouseholdResponse()
        }
        guard try await Self.requesterIsStillAdmin(householdID: context.householdID, userID: requesterID, on: req.scopedDB) else {
            return try Self.notAllowedResponse()
        }

        let wouldOrphanHousehold = try await Self.wouldLeaveHouseholdWithoutAdmin(
            householdID: context.householdID,
            excludingMemberID: memberID,
            on: req.scopedDB
        )
        guard !wouldOrphanHousehold else {
            return try Self.errorResponse(
                code: .lastAdmin,
                message: "A casa precisa de pelo menos um admin.",
                status: .conflict
            )
        }

        try await member.delete(on: req.scopedDB)
        // O aparelho de quem foi removido deixa de receber avisos desta casa (achado A1).
        // Mesma transação e mesma RLS da remoção. Fica depois de `lockHouseholdRow` e do
        // DELETE da filiação de propósito: um registro concorrente da mesma pessoa ou já
        // terminou (e este comando, com snapshot novo, apaga a linha dele) ou espera a trava
        // da casa e é recusado por `claim_device_token`.
        try await DeviceToken.query(on: req.scopedDB)
            .filter(\.$user.$id == member.$user.id)
            .filter(\.$household.$id == context.householdID)
            .delete()
        // A6: o removido não pode voltar pelo mesmo código. Revoga todo convite vivo da casa,
        // de qualquer admin, na mesma transação e ainda sob o lock da casa pego acima — se a
        // revogação falhar, a remoção desfaz junto, e um `join` concorrente só segue depois do
        // commit, quando a segunda leitura do código já vê `revoked_at`. Sair por conta própria
        // (`leaveHousehold`) não revoga: quem sai escolheu sair.
        try await Self.revokeLiveInvites(householdID: context.householdID, on: req.scopedDB)
        return Response(status: .noContent)
    }

    // MARK: DELETE /api/v1/households/current/membership

    /// Auto-serviço (boot() não coloca `RequireRoleMiddleware` nesta rota) — qualquer papel
    /// pode sair da própria casa. Nunca aceita um alvo: opera só sobre a linha do próprio
    /// requisitante (T-10-04), o que também é o que mantém esta rota fora do alcance de
    /// `RequireRoleMiddleware([.admin])` sem abrir um segundo caminho de remoção de terceiros.
    ///
    /// A8 (decisão do Joel de 29/11/2026, item 2): o último membro sai apagando a casa e tudo o
    /// que há nela, mas só com a confirmação no corpo (`LeaveHouseholdRequest`) nomeando a casa
    /// dele, conferida sob a trava. Sem ela, 409 `householdDeletionNotConfirmed` e nada sai.
    /// Confirmação que nomeia outra casa dá o mesmo 409 em qualquer caso, sem tirar a pessoa da
    /// casa atual. Com outros membros a confirmação desta casa é ignorada (nunca apaga a casa), e
    /// quem é o único admin continua barrado (`lastAdmin`).
    @Sendable
    func leaveHousehold(req: Request) async throws -> Response {
        guard let context = req.householdContext else {
            throw Abort(.forbidden)
        }
        let user = try req.auth.require(User.self)
        let userID = try user.requireID()
        guard let sql = req.scopedDB as? SQLDatabase else {
            fatalError("HouseholdController.leaveHousehold exige um SQLDatabase (FluentSQL escape hatch)")
        }
        let confirmedHouseholdID = try Self.leaveConfirmedHouseholdID(req)

        // `SELECT ... FOR UPDATE` na linha da casa — mesmo lock de `removeMember`/
        // `updateMemberRole`/`join`. É o que serializa dois admins tocando "Sair" no mesmo
        // segundo: sem ele, os dois passariam pela contagem antes de qualquer um deletar sua
        // própria linha, e a casa ficaria órfã (T-10-01). Trava nula: a casa foi apagada (por
        // outro aparelho da mesma pessoa) enquanto este pedido esperava.
        guard try await Self.lockHouseholdRow(householdID: context.householdID, on: sql) != nil else {
            return try Self.notInAHouseholdResponse()
        }

        // Os membros são lidos só agora, já com a trava: o que o middleware leu antes dela pode
        // ter mudado enquanto este pedido esperava.
        let members = try await HouseholdMember.query(on: req.scopedDB)
            .filter(\.$household.$id == context.householdID)
            .all()
        guard let membership = members.first(where: { $0.$user.id == userID }) else {
            // Removido enquanto esperava a trava: a mesma resposta do middleware.
            return try Self.notInAHouseholdResponse()
        }

        // Confirmação que nomeia outra casa: o diálogo era de uma casa que a pessoa já não tem
        // (tela parada noutro aparelho). Ela pediu para apagar aquela, não para sair desta, então
        // nada sai, tenha a casa atual um membro ou vários.
        if let confirmedHouseholdID, confirmedHouseholdID != context.householdID {
            return try Self.deletionNotConfirmedResponse(
                message: "A confirmação é de outra casa. Nada foi apagado e você continua na casa atual."
            )
        }

        if members.count == 1 {
            // Na corrida de dois admins saindo juntos, o segundo chega aqui sozinho e sem corpo,
            // e recebe este 409; o app reabre o diálogo de apagar. O id do corpo só restringe:
            // a casa apagada é sempre a do contexto.
            guard confirmedHouseholdID == context.householdID else {
                return try Self.deletionNotConfirmedResponse(
                    message: "Você é a única pessoa da casa. Para sair, confirme que a casa e tudo o que há nela serão apagados."
                )
            }
            return try await Self.deleteHousehold(householdID: context.householdID, req: req)
        }

        let wouldOrphanHousehold = try await Self.wouldLeaveHouseholdWithoutAdmin(
            householdID: context.householdID,
            excludingMemberID: try membership.requireID(),
            on: req.scopedDB
        )
        guard !wouldOrphanHousehold else {
            return try Self.errorResponse(
                code: .lastAdmin,
                message: "Você é o único admin da casa. Promova outra pessoa a admin antes de sair.",
                status: .conflict
            )
        }

        try await membership.delete(on: req.scopedDB)
        // Quem sai da casa deixa de receber avisos dela em todos os seus aparelhos (achado A1).
        // Mesma ordem de `removeMember` (trava da casa, filiação, aparelhos): ver o comentário lá.
        try await DeviceToken.query(on: req.scopedDB)
            .filter(\.$user.$id == userID)
            .filter(\.$household.$id == context.householdID)
            .delete()
        return Response(status: .noContent)
    }

    /// A8 — o 409 de saída sem confirmação válida para a casa atual: sem corpo quando a pessoa
    /// é a única, ou com a confirmação de outra casa em qualquer caso. O código é o mesmo nos
    /// dois; o app decide pelo que mandou (ver `HouseholdViewModel.leaveHousehold`).
    private static func deletionNotConfirmedResponse(message: String) throws -> Response {
        try Self.errorResponse(code: .householdDeletionNotConfirmed, message: message, status: .conflict)
    }

    /// A8 — a casa que a pessoa confirmou apagar, lida do corpo. Sem corpo (app antigo, saída
    /// comum) é `nil`; corpo malformado lança e a rota responde 400 antes de qualquer leitura.
    /// O id só restringe: quem decide a casa é o contexto, e um id diferente não apaga nada.
    private static func leaveConfirmedHouseholdID(_ req: Request) throws -> UUID? {
        guard let body = req.body.data, body.readableBytes > 0 else { return nil }
        return try req.content.decode(LeaveHouseholdRequest.self).confirmsDeletionOfHouseholdID
    }

    /// A8 — apaga a casa de quem é o último membro (decisão do Joel de 29/11/2026, item 2).
    /// Pré-condição: a transação do middleware segura `lockHouseholdRow` (FOR UPDATE) e, já com
    /// a trava, o requisitante foi conferido como único membro e confirmou no corpo esta casa.
    ///
    /// Ordem: fotos no armazenamento, depois o banco. Se o armazenamento falhar (503), nenhuma
    /// linha foi apagada, mas os lotes anteriores ao que falhou já saíram do armazenamento.
    /// Se o DELETE abaixo falhar (500; por exemplo, impasse com uma escrita concorrente do
    /// próprio dono que já segurava a linha de um recado), as linhas ficam sem parte dos
    /// arquivos. Nos dois casos a nova tentativa termina: apagar chave inexistente é sucesso,
    /// e nada aqui depende de o arquivo ainda existir. O FOR UPDATE da trava
    /// conflita com o FOR KEY SHARE que todo INSERT nas tabelas da casa pega para a chave
    /// estrangeira: um `confirm` de foto em voo terminou antes desta leitura ou espera e falha
    /// depois. Trocar a trava por FOR NO KEY UPDATE (B7) quebra isso e deixa arquivo órfão.
    /// O DELETE em `households` leva o resto pelas chaves estrangeiras em cascata (a ação
    /// referencial roda como dono da tabela filha, fora da RLS).
    private static func deleteHousehold(householdID: UUID, req: Request) async throws -> Response {
        let objectKeys = try await RecadoPhoto.query(on: req.scopedDB)
            .filter(\.$household.$id == householdID)
            .all()
            .map(\.objectKey)
        do {
            try await req.application.objectStorageClient.deleteObjects(keys: objectKeys)
        } catch {
            // Só a contagem: nada de chave, id ou erro cru no log.
            req.logger.error("exclusão de casa: o armazenamento não apagou as fotos (\(objectKeys.count)); a casa não foi apagada")
            return try Self.errorResponse(
                code: .internalError,
                message: "Não foi possível apagar a casa agora. Tente de novo.",
                status: .serviceUnavailable
            )
        }
        guard let household = try await Household.find(householdID, on: req.scopedDB) else {
            return try Self.notInAHouseholdResponse()
        }
        try await household.delete(on: req.scopedDB)
        return Response(status: .noContent)
    }

    /// Quem pede ainda é admin desta casa? `RequireRoleMiddleware` leu o papel antes da trava;
    /// se outro admin o removeu ou rebaixou enquanto o pedido esperava, essa leitura já não vale.
    /// Por isso as rotas admin-only que gravam sob a trava (`createInvite`, `revokeInvites`,
    /// `updateMemberRole`, `removeMember`) chamam esta função logo depois de
    /// `lockHouseholdRow`: comando novo, retrato novo em READ COMMITTED, sob a RLS.
    private static func requesterIsStillAdmin(
        householdID: UUID,
        userID: UUID,
        on database: any Database
    ) async throws -> Bool {
        try await HouseholdMember.query(on: database)
            .filter(\.$household.$id == householdID)
            .filter(\.$user.$id == userID)
            .filter(\.$role == MemberRole.admin.rawValue)
            .first() != nil
    }

    /// O 403 de quem perdeu o papel de admin no meio do pedido: a mesma resposta de
    /// `RequireRoleMiddleware`.
    private static func notAllowedResponse() throws -> Response {
        try Self.errorResponse(code: .forbidden, message: "Você não tem permissão para esta ação.", status: .forbidden)
    }

    /// O 403 de quem não pertence mais a esta casa: a mesma resposta de
    /// `HouseholdContextMiddleware` quando não acha a filiação.
    private static func notInAHouseholdResponse() throws -> Response {
        try Self.errorResponse(code: .forbidden, message: "Você ainda não pertence a uma casa.", status: .forbidden)
    }

    /// Verdadeiro se remover, rebaixar **ou** deixar sair `excludingMemberID` deixaria a casa
    /// sem nenhum admin restante. Chamada sempre depois de `lockHouseholdRow` travar a linha
    /// da casa — nasceu no plano 01-06 com um único consumidor (`updateMemberRole`) e o plano
    /// 01-10 reusa exatamente esta função em `removeMember`/`leaveHousehold`, nunca uma cópia
    /// adaptada: três implementações divergentes desta checagem é exatamente como uma casa
    /// acaba órfã de admin.
    static func wouldLeaveHouseholdWithoutAdmin(
        householdID: UUID,
        excludingMemberID: UUID,
        on database: any Database
    ) async throws -> Bool {
        let remainingAdmins = try await HouseholdMember.query(on: database)
            .filter(\.$household.$id == householdID)
            .filter(\.$role == MemberRole.admin.rawValue)
            .filter(\.$id != excludingMemberID)
            .count()
        return remainingAdmins == 0
    }

    /// `SELECT ... FOR UPDATE` na linha da casa — mesmo lock reaproveitado pelo cap de 10
    /// membros (`join`) e pela invariante de último admin (`updateMemberRole`). Serializa
    /// qualquer escrita concorrente que dependa de contar membros/admins da mesma casa.
    private static func lockHouseholdRow(householdID: UUID, on sql: any SQLDatabase) async throws -> UUID? {
        guard let row = try await sql.raw("""
            SELECT id FROM households WHERE id = \(bind: householdID) FOR UPDATE
            """).first()
        else {
            return nil
        }
        return try row.decode(column: "id", as: UUID.self)
    }

    /// `resolve_invite(p_code)` — ver `CreateHouseholdInvites`. `nil` cobre código
    /// inexistente, expirado e revogado, sem distinguir os três nesta chamada.
    private static func resolveInviteHouseholdID(code: String, on sql: any SQLDatabase) async throws -> UUID? {
        guard let row = try await sql.raw("SELECT resolve_invite(\(bind: code)) AS household_id").first() else {
            return nil
        }
        return try row.decode(column: "household_id", as: UUID?.self)
    }

    /// `invite_exists(p_code)` — ver `CreateHouseholdInvites`. Só chamada quando
    /// `resolveInviteHouseholdID` já devolveu `nil`, para decidir entre `inviteInvalid` e
    /// `inviteExpired` sem um SELECT direto na tabela.
    private static func inviteCodeExists(code: String, on sql: any SQLDatabase) async throws -> Bool {
        guard let row = try await sql.raw("SELECT invite_exists(\(bind: code)) AS exists_flag").first() else {
            return false
        }
        return try row.decode(column: "exists_flag", as: Bool.self)
    }

    private static func errorResponse(code: APIErrorCode, message: String, status: HTTPStatus) throws -> Response {
        try Self.jsonResponse(APIErrorResponse(code: code, message: message), status: status)
    }

    /// A5 — a mesma resposta de `create` e `join` para quem já tem casa (decisão do Joel de
    /// 29/11/2026, item 1).
    private static func alreadyMemberResponse() throws -> Response {
        try Self.errorResponse(code: .alreadyMember, message: "Você já pertence a uma casa.", status: .conflict)
    }

    /// O 410 de `join` para convite vencido ou revogado, e também para a casa que sumiu no
    /// meio do pedido (A8): o convite morreu com ela.
    private static func inviteExpiredResponse() throws -> Response {
        try Self.errorResponse(code: .inviteExpired, message: "Este convite expirou.", status: .gone)
    }

    /// O 200 idempotente de `join` para quem já é membro da casa do convite: nenhuma segunda
    /// linha, o mesmo `HouseholdDTO` de quem acabou de entrar, com o papel que a pessoa tem.
    private static func alreadyInThisHouseholdResponse(
        household: Household,
        membership: HouseholdMember,
        on database: any Database
    ) async throws -> Response {
        let householdID = try household.requireID()
        let memberCount = try await HouseholdMember.query(on: database)
            .filter(\.$household.$id == householdID)
            .count()
        let dto = HouseholdDTO(
            id: householdID,
            name: household.name,
            memberCount: memberCount,
            myRole: MemberRole(knownRawValue: membership.role) ?? .adulto
        )
        return try Self.jsonResponse(dto, status: .ok)
    }

    /// Grava a filiação. Violação de restrição aqui é sempre a segunda casa da mesma pessoa
    /// (índice de `AddOneHouseholdPerUser`), porque a mesma casa já foi conferida sob a trava;
    /// vira `AlreadyInAHouseholdError` para quem chama responder 409 fora da transação.
    private static func saveMembership(_ member: HouseholdMember, on database: any Database) async throws {
        do {
            try await member.save(on: database)
        } catch let error as any DatabaseError where error.isConstraintFailure {
            throw AlreadyInAHouseholdError()
        }
    }

    private static func jsonResponse(_ body: some Encodable, status: HTTPStatus) throws -> Response {
        let response = Response(status: status)
        try response.content.encode(body, as: .json)
        return response
    }
}

/// A5 — o banco recusou a filiação porque a pessoa já tem outra casa. Sai da transação (que
/// então desfaz tudo) e vira 409 `alreadyMember` em `create` e `join`.
private struct AlreadyInAHouseholdError: Error {}
