import FluentSQL
import Foundation

/// O que o próprio Postgres diz dos papéis com que o processo serve requisições (A17). Cada
/// campo booleano é uma forma de a Row-Level Security deixar de valer, e vale se valer para
/// qualquer um dos dois papéis medidos: o `current_user` e o `session_user`. Os dois só
/// diferem quando a sessão trocou de papel (`ALTER ROLE ... SET role`, `SET ROLE`); nesse caso
/// quem abriu a conexão pode voltar ao próprio papel com `RESET ROLE`, então o papel da sessão
/// conta tanto quanto o papel corrente.
struct RuntimeRolePrivileges: Equatable, Sendable {
    /// `current_user`.
    var roleName: String
    /// `session_user`, o papel que autenticou a conexão.
    var sessionRoleName: String
    var isSuperuser: Bool
    var bypassesRLS: Bool
    /// `CREATEROLE`. Até o Postgres 15 ele deixa o papel se dar a filiação em qualquer papel
    /// que não seja superusuário, inclusive o dono do schema, e depois fazer `SET ROLE`.
    var canCreateRoles: Bool
    /// `REPLICATION`. A credencial abre conexão de replicação, que copia os dados sem passar
    /// pela RLS; o papel de runtime nunca precisa disso.
    var canReplicate: Bool
    /// Membro (direto, herdado ou por `SET ROLE`) do dono de alguma tabela de `public`. O
    /// Postgres trata quem tem os privilégios do dono como dono: escapa da policy de tabela
    /// sem `FORCE` (`household_invites`) e pode desligar a RLS com `ALTER TABLE`.
    var canActAsTableOwner: Bool
    /// Membro de algum papel superusuário, com `BYPASSRLS` ou com `CREATEROLE` — basta um
    /// `SET ROLE`. `REPLICATION` não entra aqui: o Postgres confere esse atributo no papel que
    /// autentica a conexão de replicação, e `SET ROLE` não o empresta.
    var canAssumePrivilegedRole: Bool
}

enum RuntimeRoleViolation: String, Equatable, Sendable {
    case ownerRoleName
    case superuser
    case bypassRLS
    case createRole
    case replication
    case tableOwner
    case privilegedMembership

    var reason: String {
        switch self {
        case .ownerRoleName: "é o papel dono do schema"
        case .superuser: "é superusuário"
        case .bypassRLS: "tem BYPASSRLS"
        case .createRole: "pode criar e conceder papéis"
        case .replication: "pode abrir conexão de replicação, que lê os dados sem Row-Level Security"
        case .tableOwner: "pode agir como dono das tabelas"
        case .privilegedMembership: "pode assumir um papel superusuário, com BYPASSRLS ou que cria papéis"
        }
    }
}

struct UnsafeRuntimeRoleError: Error, CustomStringConvertible {
    var roleName: String
    /// Papel que autenticou a conexão, só quando difere de `roleName`.
    var sessionRoleName: String?
    var violations: [RuntimeRoleViolation]

    var description: String {
        let session = sessionRoleName.map { " (sessão aberta como \($0))" } ?? ""
        return "Backend recusando subir: o papel de banco de runtime \(roleName)\(session) "
            + violations.map(\.reason).joined(separator: "; ")
            + " — a Row-Level Security deixaria de isolar as casas"
    }
}

enum RuntimeRoleCheckError: Error, CustomStringConvertible {
    case roleRowMissing

    var description: String { "pg_roles não devolveu a linha do current_user ou do session_user" }
}

/// Trava de boot (A17, R2/T04): roda em todo ambiente, inclusive `.testing`, para que uma
/// suíte apontada por engano para um papel privilegiado falhe em vez de passar os testes
/// de isolamento sem isolar nada.
enum RuntimeDatabaseRoleGuard {
    static let schemaOwnerRoleName = "fridgemagnet_owner"

    static func violations(of privileges: RuntimeRolePrivileges) -> [RuntimeRoleViolation] {
        var found: [RuntimeRoleViolation] = []
        if privileges.roleName == schemaOwnerRoleName || privileges.sessionRoleName == schemaOwnerRoleName {
            found.append(.ownerRoleName)
        }
        if privileges.isSuperuser { found.append(.superuser) }
        if privileges.bypassesRLS { found.append(.bypassRLS) }
        if privileges.canCreateRoles { found.append(.createRole) }
        if privileges.canReplicate { found.append(.replication) }
        if privileges.canActAsTableOwner { found.append(.tableOwner) }
        if privileges.canAssumePrivilegedRole { found.append(.privilegedMembership) }
        return found
    }

    /// Uma consulta só ao catálogo, medindo o `current_user` e o `session_user` (um papel só,
    /// quando são o mesmo). `found_every_role` falso quer dizer que algum dos dois não voltou
    /// de `pg_roles`, e a trava recusa em vez de medir pela metade.
    static func fetchPrivileges(on sql: any SQLDatabase) async throws -> RuntimeRolePrivileges {
        guard let row = try await sql.raw("""
            WITH measured AS (
                SELECT r.rolsuper,
                       r.rolbypassrls,
                       r.rolcreaterole,
                       r.rolreplication,
                       EXISTS (
                           SELECT 1
                           FROM pg_catalog.pg_class c
                           JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
                           WHERE n.nspname = 'public'
                             AND c.relkind IN ('r', 'p')
                             AND pg_catalog.pg_has_role(r.oid, c.relowner, 'MEMBER')
                       ) AS acts_as_table_owner,
                       EXISTS (
                           SELECT 1
                           FROM pg_catalog.pg_roles p
                           WHERE p.oid <> r.oid
                             AND (p.rolsuper OR p.rolbypassrls OR p.rolcreaterole)
                             AND pg_catalog.pg_has_role(r.oid, p.oid, 'MEMBER')
                       ) AS assumes_privileged_role
                FROM pg_catalog.pg_roles r
                WHERE r.rolname IN (current_user, session_user)
            )
            SELECT current_user::text AS role_name,
                   session_user::text AS session_role_name,
                   count(*) = CASE WHEN current_user = session_user THEN 1 ELSE 2 END AS found_every_role,
                   COALESCE(bool_or(rolsuper), false) AS is_superuser,
                   COALESCE(bool_or(rolbypassrls), false) AS bypasses_rls,
                   COALESCE(bool_or(rolcreaterole), false) AS can_create_roles,
                   COALESCE(bool_or(rolreplication), false) AS can_replicate,
                   COALESCE(bool_or(acts_as_table_owner), false) AS can_act_as_table_owner,
                   COALESCE(bool_or(assumes_privileged_role), false) AS can_assume_privileged_role
            FROM measured
            """).first(),
            try row.decode(column: "found_every_role", as: Bool.self)
        else {
            throw RuntimeRoleCheckError.roleRowMissing
        }
        return RuntimeRolePrivileges(
            roleName: try row.decode(column: "role_name", as: String.self),
            sessionRoleName: try row.decode(column: "session_role_name", as: String.self),
            isSuperuser: try row.decode(column: "is_superuser", as: Bool.self),
            bypassesRLS: try row.decode(column: "bypasses_rls", as: Bool.self),
            canCreateRoles: try row.decode(column: "can_create_roles", as: Bool.self),
            canReplicate: try row.decode(column: "can_replicate", as: Bool.self),
            canActAsTableOwner: try row.decode(column: "can_act_as_table_owner", as: Bool.self),
            canAssumePrivilegedRole: try row.decode(column: "can_assume_privileged_role", as: Bool.self)
        )
    }

    static func enforce(on sql: any SQLDatabase) async throws {
        let privileges = try await fetchPrivileges(on: sql)
        let found = violations(of: privileges)
        guard found.isEmpty else {
            throw UnsafeRuntimeRoleError(
                roleName: privileges.roleName,
                sessionRoleName: privileges.sessionRoleName == privileges.roleName ? nil : privileges.sessionRoleName,
                violations: found
            )
        }
    }
}
