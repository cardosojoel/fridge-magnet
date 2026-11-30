import Fluent
import FluentSQL

/// A5 — uma casa por pessoa (decisão do Joel de 29/11/2026, item 1): índice único em
/// `household_members.user_id`. `unique(household_id, user_id)` de `CreateHouseholdSchema`
/// só impedia a mesma casa duas vezes.
///
/// Se já existir alguém em duas casas, a migração **se recusa** e não apaga nada: o bloco
/// `DO` é um comando só, a construção do índice enxerga todas as linhas (não passa pela RLS,
/// ao contrário de um `SELECT` do dono sob `FORCE`), e a duplicata é resolvida por uma
/// pessoa, nunca aqui. Roda no banco owner, como as demais.
struct AddOneHouseholdPerUser: AsyncMigration {
    static let indexName = "household_members_one_household_per_user"

    /// Separado de `prepare` para o teste rodar a mesma recusa numa transação que desfaz tudo.
    static func createUniqueIndex(on sql: any SQLDatabase) async throws {
        try await sql.raw("""
            DO $$
            BEGIN
                CREATE UNIQUE INDEX \(unsafeRaw: indexName) ON household_members (user_id);
            EXCEPTION WHEN unique_violation THEN
                RAISE EXCEPTION 'Há pessoa em mais de uma casa: a regra de uma casa por pessoa não foi aplicada e nada foi apagado.'
                    USING ERRCODE = 'unique_violation',
                          HINT = 'Como superusuário: SELECT user_id, count(*) FROM household_members GROUP BY user_id HAVING count(*) > 1; decida qual filiação fica e rode as migrações de novo.';
            END
            $$
            """).run()
    }

    func prepare(on database: Database) async throws {
        guard let sql = database as? SQLDatabase else {
            fatalError("AddOneHouseholdPerUser exige um SQLDatabase (FluentSQL escape hatch)")
        }
        try await Self.createUniqueIndex(on: sql)
    }

    func revert(on database: Database) async throws {
        guard let sql = database as? SQLDatabase else {
            fatalError("AddOneHouseholdPerUser exige um SQLDatabase (FluentSQL escape hatch)")
        }
        try await sql.raw("DROP INDEX IF EXISTS \(unsafeRaw: Self.indexName)").run()
    }
}
