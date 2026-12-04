import Fluent

struct CreateCustomer: AsyncMigration {
    func prepare(on database: Database) async throws {
        try await database.schema("customers")
            .id()
            .field("name", .string, .required)
            .field("contact_info", .string)
            .create()
    }

    func revert(on database: Database) async throws {
        try await database.schema("customers").delete()
    }
}
