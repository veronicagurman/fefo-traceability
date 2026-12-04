import Fluent

struct AddCustomerToStockMovement: AsyncMigration {
    func prepare(on database: Database) async throws {
        try await database.schema("stock_movements")
            .field(
                "customer_id",
                .uuid,
                .references("customers", "id", onDelete: .setNull)
            )
            .update()
    }

    func revert(on database: Database) async throws {
        try await database.schema("stock_movements")
            .deleteField("customer_id")
            .update()
    }
}
