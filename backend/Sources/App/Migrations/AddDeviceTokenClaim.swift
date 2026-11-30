import Fluent
import FluentSQL

/// Migration da correção C1 do code review de 06/11/2026 — o aparelho que passa para outra
/// conta (de outra casa, ou ainda sem casa) deixa de ficar preso à conta anterior.
///
/// Nenhuma migration já aplicada é editada: `CreateDeviceTokens` continua igual, com a RLS
/// `ENABLE`+`FORCE` e a policy `household_isolation`.
///
/// Por que uma policy nova, e não só `SECURITY DEFINER` como `resolve_invite`: a tabela de
/// convites não tem `FORCE`, então o dono enxerga tudo; `device_tokens` tem `FORCE`, e o dono
/// (quem a função roda como) continua preso à policy — a linha de outra pessoa em outra casa
/// segue invisível. A policy `device_token_claim` vale só para o papel que roda esta
/// migration (`CURRENT_USER`, o dono) e só para a linha cujo `apns_token` é igual ao ajuste
/// local `app.device_claim_token`, que só `claim_device_token` liga e desliga dentro da
/// própria execução. O papel de runtime `fridgemagnet_app` não é alcançado por ela, mesmo que
/// ligue o ajuste (teste `testClaimPolicyGivesRuntimeRoleNothing`).
///
/// A função lê usuário e casa de `app.current_user_id`/`app.current_household_id`, que o
/// servidor grava a partir do JWT verificado e de `household_members` — nunca de parâmetro
/// vindo do cliente — e ainda confere, com a casa e a filiação travadas (`FOR SHARE`, na
/// mesma ordem de `removeMember`/`leaveHousehold`), que a pessoa é membro daquela casa: um
/// registro concorrente com a remoção nunca deixa o removido com aparelho na casa. Sem casa
/// no contexto, apaga a linha do token (a conta anterior perde o aparelho, a atual não tem
/// casa para recebê-lo). `search_path` termina em `pg_temp`, como o Postgres recomenda para
/// `SECURITY DEFINER`, para nenhuma tabela temporária sombrear `household_members`.
struct AddDeviceTokenClaim: AsyncMigration {
    func prepare(on database: Database) async throws {
        guard let sql = database as? SQLDatabase else {
            fatalError("AddDeviceTokenClaim exige um SQLDatabase (FluentSQL escape hatch)")
        }

        try await sql.raw("""
            CREATE POLICY device_token_claim ON device_tokens
            AS PERMISSIVE FOR ALL TO CURRENT_USER
            USING (apns_token = NULLIF(current_setting('app.device_claim_token', true), ''))
            WITH CHECK (
                apns_token = NULLIF(current_setting('app.device_claim_token', true), '')
                AND user_id = NULLIF(current_setting('app.current_user_id', true), '')::uuid
                AND household_id = NULLIF(current_setting('app.current_household_id', true), '')::uuid
            )
            """).run()

        try await sql.raw("""
            CREATE FUNCTION claim_device_token(p_token text, p_platform text, p_environment text)
            RETURNS text
            LANGUAGE plpgsql VOLATILE SECURITY DEFINER
            SET search_path = public, pg_temp
            AS $$
            DECLARE
                v_user uuid := NULLIF(current_setting('app.current_user_id', true), '')::uuid;
                v_household uuid := NULLIF(current_setting('app.current_household_id', true), '')::uuid;
                v_created boolean;
            BEGIN
                IF v_user IS NULL THEN
                    RAISE EXCEPTION 'claim_device_token sem usuário no contexto' USING ERRCODE = '42501';
                END IF;
                IF p_token IS NULL OR length(p_token) = 0 THEN
                    RAISE EXCEPTION 'claim_device_token com token vazio' USING ERRCODE = '22023';
                END IF;
                IF v_household IS NOT NULL THEN
                    -- Corrida com removeMember/leaveHousehold: as duas travas, nesta ordem (casa,
                    -- depois filiação), são as mesmas da remoção (casa com FOR UPDATE, depois
                    -- o DELETE do membro). Se o registro chega primeiro, a remoção espera e o
                    -- DELETE de device_tokens dela, com snapshot novo, apaga a linha gravada
                    -- aqui; se a remoção chega primeiro, este registro espera e a consulta de
                    -- filiação, com snapshot novo, não acha a linha e recusa. Travar só a
                    -- filiação dá impasse com a chave estrangeira de device_tokens.household_id.
                    PERFORM 1 FROM households WHERE id = v_household FOR SHARE;
                    PERFORM 1 FROM household_members
                    WHERE user_id = v_user AND household_id = v_household
                    FOR SHARE;
                    IF NOT FOUND THEN
                        RAISE EXCEPTION 'claim_device_token fora da casa do requisitante' USING ERRCODE = '42501';
                    END IF;
                END IF;

                PERFORM set_config('app.device_claim_token', p_token, true);

                IF v_household IS NULL THEN
                    DELETE FROM device_tokens WHERE apns_token = p_token;
                    PERFORM set_config('app.device_claim_token', '', true);
                    RETURN 'released';
                END IF;

                -- xmax = 0 só na linha recém-inserida; no ramo DO UPDATE ele carrega a
                -- transação que travou a linha. O resultado sai do próprio upsert, sem
                -- SELECT EXISTS separado (dois registros simultâneos não dão os dois 'created').
                INSERT INTO device_tokens
                    (id, user_id, household_id, apns_token, platform, environment, created_at, updated_at)
                VALUES
                    (gen_random_uuid(), v_user, v_household, p_token, p_platform, p_environment, now(), now())
                ON CONFLICT (apns_token) DO UPDATE SET
                    user_id = EXCLUDED.user_id,
                    household_id = EXCLUDED.household_id,
                    platform = EXCLUDED.platform,
                    environment = EXCLUDED.environment,
                    updated_at = now()
                RETURNING (xmax = 0) INTO v_created;

                PERFORM set_config('app.device_claim_token', '', true);
                RETURN CASE WHEN v_created THEN 'created' ELSE 'updated' END;
            END
            $$
            """).run()

        // Função nova nasce executável por PUBLIC no Postgres — só o papel de runtime chama.
        try await sql.raw("REVOKE ALL ON FUNCTION claim_device_token(text, text, text) FROM PUBLIC").run()
        try await sql.raw("GRANT EXECUTE ON FUNCTION claim_device_token(text, text, text) TO fridgemagnet_app").run()
    }

    func revert(on database: Database) async throws {
        guard let sql = database as? SQLDatabase else {
            fatalError("AddDeviceTokenClaim exige um SQLDatabase (FluentSQL escape hatch)")
        }
        try await sql.raw("DROP FUNCTION IF EXISTS claim_device_token(text, text, text)").run()
        try await sql.raw("DROP POLICY IF EXISTS device_token_claim ON device_tokens").run()
    }
}
