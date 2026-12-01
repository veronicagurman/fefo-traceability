import Fluent

struct AddReasonToStockMovement: AsyncMigration {
    func prepare(on database: Database) async throws {
        try await database.schema("stock_movements")
            .field("reason", .string)
            .update()
    }

    func revert(on database: Database) async throws {
        try await database.schema("stock_movements")
            .deleteField("reason")
            .update()
    }
}
