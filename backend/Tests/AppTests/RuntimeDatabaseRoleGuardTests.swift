@testable import App
import FluentSQL
import Foundation
import Vapor
import XCTVapor

/// A17 — a trava de boot mede o privilégio do papel de runtime, não o nome. A matriz pura
/// cobre cada privilégio perigoso sozinho; os testes de banco provam a consulta ao catálogo
/// contra os dois papéis reais de `scripts/dev-db.sh`; o último prova que `configure` recusa.
final class RuntimeDatabaseRoleGuardTests: XCTestCase {
    private static let safe = RuntimeRolePrivileges(
        roleName: "fridgemagnet_app",
        sessionRoleName: "fridgemagnet_app",
        isSuperuser: false,
        bypassesRLS: false,
        canCreateRoles: false,
        canReplicate: false,
        canActAsTableOwner: false,
        canAssumePrivilegedRole: false
    )

    func testSafeRuntimeRoleHasNoViolation() {
        XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: Self.safe), [])
    }

    func testEachDangerousPrivilegeIsAViolationOnItsOwn() {
        var named = Self.safe
        named.roleName = "fridgemagnet_owner"
        var superuser = Self.safe
        superuser.isSuperuser = true
        var bypass = Self.safe
        bypass.bypassesRLS = true
        var sessionNamed = Self.safe
        sessionNamed.sessionRoleName = "fridgemagnet_owner"
        var creator = Self.safe
        creator.canCreateRoles = true
        var replicator = Self.safe
        replicator.canReplicate = true
        var owner = Self.safe
        owner.canActAsTableOwner = true
        var member = Self.safe
        member.canAssumePrivilegedRole = true

        XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: named), [.ownerRoleName])
        XCTAssertEqual(
            RuntimeDatabaseRoleGuard.violations(of: sessionNamed), [.ownerRoleName],
            "a sessão aberta como dono volta a ele com RESET ROLE"
        )
        XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: superuser), [.superuser])
        XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: bypass), [.bypassRLS])
        XCTAssertEqual(
            RuntimeDatabaseRoleGuard.violations(of: creator), [.createRole],
            "até o Postgres 15, CREATEROLE basta para se dar a filiação no dono"
        )
        XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: replicator), [.replication])
        XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: owner), [.tableOwner])
        XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: member), [.privilegedMembership])
    }

    func testManagedAdministrativeRolesWithAnyNameAreRefused() {
        var managed = Self.safe
        managed.roleName = "postgres"
        managed.isSuperuser = true
        managed.bypassesRLS = true
        XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: managed), [.superuser, .bypassRLS])

        // O administrador que muitos provedores entregam não é superusuário, mas cria papéis.
        var providerAdmin = Self.safe
        providerAdmin.roleName = "admin_do_provedor"
        providerAdmin.canCreateRoles = true
        XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: providerAdmin), [.createRole])
    }

    func testRuntimeConnectionOfTheTestSuiteIsSafe() async throws {
        try await TestSupport.withApp { app in
            let sql = try XCTUnwrap(app.db(.psql) as? any SQLDatabase)
            let privileges = try await RuntimeDatabaseRoleGuard.fetchPrivileges(on: sql)
            XCTAssertEqual(privileges.roleName, "fridgemagnet_app")
            XCTAssertEqual(privileges.sessionRoleName, "fridgemagnet_app")
            XCTAssertEqual(RuntimeDatabaseRoleGuard.violations(of: privileges), [])
        }
    }

    /// A sessão do dono troca de papel para `pg_database_owner` (o dono do banco é membro
    /// implícito dele). Esse papel corrente, sozinho, não tem privilégio nenhum que a trava
    /// meça: não é superusuário, não é dono de tabela e não tem o nome do dono. É o caso de
    /// um DSN privilegiado com `ALTER ROLE ... SET role = <papel inocente>`. Medindo só o
    /// `current_user`, a trava deixaria subir; o `session_user` continua sendo o dono, que
    /// volta a si mesmo com `RESET ROLE`.
    func testSessionRoleIsMeasuredWhenTheSessionSwitchedToAnInnocentRole() async throws {
        try await TestSupport.withApp { app in
            let privileges = try await app.db(.owner).transaction { transactionDB in
                let sql = try XCTUnwrap(transactionDB as? any SQLDatabase)
                try await sql.raw("SET LOCAL ROLE pg_database_owner").run()
                return try await RuntimeDatabaseRoleGuard.fetchPrivileges(on: sql)
            }
            XCTAssertEqual(privileges.roleName, "pg_database_owner")
            XCTAssertEqual(privileges.sessionRoleName, "fridgemagnet_owner")
            let found = RuntimeDatabaseRoleGuard.violations(of: privileges)
            XCTAssertTrue(found.contains(.ownerRoleName), "o nome da sessão é o do dono")
            XCTAssertTrue(found.contains(.tableOwner), "o papel da sessão é dono das tabelas de public")
        }
    }

    func testRefusalNamesTheSessionRoleOnlyWhenItDiffers() {
        let sameRole = UnsafeRuntimeRoleError(roleName: "fridgemagnet_owner", sessionRoleName: nil, violations: [.ownerRoleName])
        XCTAssertFalse(sameRole.description.contains("sessão aberta como"))
        let switched = UnsafeRuntimeRoleError(
            roleName: "pg_database_owner", sessionRoleName: "fridgemagnet_owner", violations: [.ownerRoleName]
        )
        XCTAssertTrue(switched.description.contains("pg_database_owner (sessão aberta como fridgemagnet_owner)"))
    }

    func testSchemaOwnerConnectionIsSeenAsTableOwner() async throws {
        try await TestSupport.withApp { app in
            let sql = try XCTUnwrap(app.db(.owner) as? any SQLDatabase)
            let privileges = try await RuntimeDatabaseRoleGuard.fetchPrivileges(on: sql)
            XCTAssertEqual(privileges.roleName, "fridgemagnet_owner")
            XCTAssertTrue(privileges.canActAsTableOwner, "o dono do schema é dono das tabelas de public")
            let found = RuntimeDatabaseRoleGuard.violations(of: privileges)
            XCTAssertTrue(found.contains(.ownerRoleName))
            XCTAssertTrue(found.contains(.tableOwner))
        }
    }

    func testConfigureRefusesToBootWhenRuntimeConnectionIsTheSchemaOwner() async throws {
        // Este teste troca o DSN de runtime do processo pelo do dono. Os valores anteriores
        // voltam no `defer`, para nenhum teste seguinte (nem um futuro que suba o
        // `Application` sem `TestSupport.makeApp`) herdar a conexão do dono sem perceber.
        let previousRuntimeURL = getenv("DATABASE_URL").map { String(cString: $0) }
        let previousOwnerURL = getenv("DATABASE_OWNER_URL").map { String(cString: $0) }
        defer {
            if let previousRuntimeURL {
                setenv("DATABASE_URL", previousRuntimeURL, 1)
            } else {
                unsetenv("DATABASE_URL")
            }
            if let previousOwnerURL {
                setenv("DATABASE_OWNER_URL", previousOwnerURL, 1)
            } else {
                unsetenv("DATABASE_OWNER_URL")
            }
        }

        let ownerDSN = "postgres://fridgemagnet_owner:\(TestSupport.dbPassword("FRIDGEMAGNET_OWNER_PASSWORD"))@127.0.0.1:\(TestSupport.dbPort)/fridgemagnet_test?sslmode=disable"
        setenv("DATABASE_URL", ownerDSN, 1)
        setenv("DATABASE_OWNER_URL", ownerDSN, 1)
        let app = try await Application.make(.testing)
        app.clients.use { appInstance in
            ProviderJWKSStubClient(eventLoop: appInstance.eventLoopGroup.any())
        }

        var caught: (any Error)?
        do {
            try await configure(app)
        } catch {
            caught = error
        }
        try await app.asyncShutdown()

        let refusal = try XCTUnwrap(caught as? UnsafeRuntimeRoleError, "configure precisa recusar subir com o dono como papel de runtime")
        XCTAssertEqual(refusal.roleName, "fridgemagnet_owner")
        XCTAssertTrue(refusal.violations.contains(.tableOwner))
        XCTAssertFalse(refusal.description.contains("postgres://"), "a mensagem de recusa nunca carrega a DSN")
    }
}
