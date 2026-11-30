import FluentSQL
import Foundation

/// O que o próprio Postgres diz do papel com que o processo serve requisições (A17). Cada
/// campo é uma forma de a Row-Level Security deixar de valer para esse papel.
struct RuntimeRolePrivileges: Equatable, Sendable {
    var roleName: String
    var isSuperuser: Bool
    var bypassesRLS: Bool
    /// `CREATEROLE`. Até o Postgres 15 ele deixa o papel se dar a filiação em qualquer papel
    /// que não seja superusuário, inclusive o dono do schema, e depois fazer `SET ROLE`.
    var canCreateRoles: Bool
    /// Membro (direto, herdado ou por `SET ROLE`) do dono de alguma tabela de `public`. O
    /// Postgres trata quem tem os privilégios do dono como dono: escapa da policy de tabela
    /// sem `FORCE` (`household_invites`) e pode desligar a RLS com `ALTER TABLE`.
    var canActAsTableOwner: Bool
    /// Membro de algum papel superusuário ou com `BYPASSRLS` — basta um `SET ROLE`.
    var canAssumePrivilegedRole: Bool
}

enum RuntimeRoleViolation: String, Equatable, Sendable {
    case ownerRoleName
    case superuser
    case bypassRLS
    case createRole
    case tableOwner
    case privilegedMembership

    var reason: String {
        switch self {
        case .ownerRoleName: "é o papel dono do schema"
        case .superuser: "é superusuário"
        case .bypassRLS: "tem BYPASSRLS"
        case .createRole: "pode criar e conceder papéis"
        case .tableOwner: "pode agir como dono das tabelas"
        case .privilegedMembership: "pode assumir um papel superusuário ou com BYPASSRLS"
        }
    }
}

struct UnsafeRuntimeRoleError: Error, CustomStringConvertible {
    var roleName: String
    var violations: [RuntimeRoleViolation]

    var description: String {
        "Backend recusando subir: o papel de banco de runtime \(roleName) "
            + violations.map(\.reason).joined(separator: "; ")
            + " — a Row-Level Security deixaria de isolar as casas"
    }
}

enum RuntimeRoleCheckError: Error, CustomStringConvertible {
    case roleRowMissing

    var description: String { "pg_roles não devolveu a linha do current_user" }
}

/// Trava de boot (A17, R2/T04): roda em todo ambiente, inclusive `.testing`, para que uma
/// suíte apontada por engano para um papel privilegiado falhe em vez de passar os testes
/// de isolamento sem isolar nada.
enum RuntimeDatabaseRoleGuard {
    static let schemaOwnerRoleName = "fridgemagnet_owner"

    static func violations(of privileges: RuntimeRolePrivileges) -> [RuntimeRoleViolation] {
        var found: [RuntimeRoleViolation] = []
        if privileges.roleName == schemaOwnerRoleName { found.append(.ownerRoleName) }
        if privileges.isSuperuser { found.append(.superuser) }
        if privileges.bypassesRLS { found.append(.bypassRLS) }
        if privileges.canCreateRoles { found.append(.createRole) }
        if privileges.canActAsTableOwner { found.append(.tableOwner) }
        if privileges.canAssumePrivilegedRole { found.append(.privilegedMembership) }
        return found
    }

    static func fetchPrivileges(on sql: any SQLDatabase) async throws -> RuntimeRolePrivileges {
        guard let row = try await sql.raw("""
            SELECT r.rolname::text AS role_name,
                   r.rolsuper AS is_superuser,
                   r.rolbypassrls AS bypasses_rls,
                   r.rolcreaterole AS can_create_roles,
                   EXISTS (
                       SELECT 1
                       FROM pg_catalog.pg_class c
                       JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
                       WHERE n.nspname = 'public'
                         AND c.relkind IN ('r', 'p')
                         AND pg_catalog.pg_has_role(r.oid, c.relowner, 'MEMBER')
                   ) AS can_act_as_table_owner,
                   EXISTS (
                       SELECT 1
                       FROM pg_catalog.pg_roles p
                       WHERE p.oid <> r.oid
                         AND (p.rolsuper OR p.rolbypassrls)
                         AND pg_catalog.pg_has_role(r.oid, p.oid, 'MEMBER')
                   ) AS can_assume_privileged_role
            FROM pg_catalog.pg_roles r
            WHERE r.rolname = current_user
            """).first()
        else {
            throw RuntimeRoleCheckError.roleRowMissing
        }
        return RuntimeRolePrivileges(
            roleName: try row.decode(column: "role_name", as: String.self),
            isSuperuser: try row.decode(column: "is_superuser", as: Bool.self),
            bypassesRLS: try row.decode(column: "bypasses_rls", as: Bool.self),
            canCreateRoles: try row.decode(column: "can_create_roles", as: Bool.self),
            canActAsTableOwner: try row.decode(column: "can_act_as_table_owner", as: Bool.self),
            canAssumePrivilegedRole: try row.decode(column: "can_assume_privileged_role", as: Bool.self)
        )
    }

    static func enforce(on sql: any SQLDatabase) async throws {
        let privileges = try await fetchPrivileges(on: sql)
        let found = violations(of: privileges)
        guard found.isEmpty else {
            throw UnsafeRuntimeRoleError(roleName: privileges.roleName, violations: found)
        }
    }
}
