import Fluent

struct AddSupplierToBatch: AsyncMigration {
    func prepare(on database: Database) async throws {
        try await database.schema("batches")
            .field(
                "supplier_id",
                .uuid,
                .references("suppliers", "id", onDelete: .setNull)
            )
            .update()
    }

    func revert(on database: Database) async throws {
        try await database.schema("batches")
            .deleteField("supplier_id")
            .update()
    }
}
