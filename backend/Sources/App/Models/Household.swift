import Fluent
import Foundation

/// Uma "casa" do FridgeMagnet — o raiz do tenant. Toda tabela de domínio das Fases 2 a 10 escopa
/// por `household_id`; esta é a tabela que esse `household_id` referencia.
final class Household: Model, @unchecked Sendable {
    static let schema = "households"

    @ID(key: .id)
    var id: UUID?

    @Field(key: "name")
    var name: String

    @Timestamp(key: "created_at", on: .create)
    var createdAt: Date?

    @Timestamp(key: "updated_at", on: .update)
    var updatedAt: Date?

    init() {}

    init(id: UUID? = nil, name: String) {
        self.id = id
        self.name = name
    }
}

/// Vínculo entre um `User` e uma `Household`, com o papel (`role`) desse membro nela
/// (IDENT-06). Uma pessoa pertence a no máximo uma casa no total: quem garante é o índice
/// único `household_members_one_household_per_user` em `user_id` (`AddOneHouseholdPerUser`,
/// A5), não o 409 de `HouseholdController.create`, que roda antes de qualquer trava.
/// `unique(household_id, user_id)` do schema original só impedia a mesma casa duas vezes.
final class HouseholdMember: Model, @unchecked Sendable {
    static let schema = "household_members"

    @ID(key: .id)
    var id: UUID?

    @Parent(key: "household_id")
    var household: Household

    @Parent(key: "user_id")
    var user: User

    /// "admin" | "adulto" | "crianca" — espelha `MemberRole` do contrato compartilhado.
    /// Decidido sempre no servidor (T-02-03): nunca lido de um campo de request.
    @Field(key: "role")
    var role: String

    @Timestamp(key: "created_at", on: .create)
    var createdAt: Date?

    init() {}

    init(
        id: UUID? = nil,
        householdID: Household.IDValue,
        userID: User.IDValue,
        role: String
    ) {
        self.id = id
        self.$household.id = householdID
        self.$user.id = userID
        self.role = role
    }
}
