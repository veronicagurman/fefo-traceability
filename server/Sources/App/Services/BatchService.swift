import Fluent
import Vapor

struct BatchService {
    func all(on db: Database) async throws -> [Batch] {
        try await Batch.query(on: db)
            .sort(\.$expiresAt)
            .all()
    }

    func create(
        productID: UUID,
        batchNumber: String,
        quantity: Int,
        receivedAt: Date,
        expiresAt: Date,
        supplierID: UUID?,
        on db: Database
    ) async throws -> Batch {
        guard quantity > 0 else {
            throw Abort(.badRequest, reason: "Quantity must be greater than zero")
        }

        guard expiresAt > receivedAt else {
            throw Abort(.badRequest, reason: "Expiration must be after receipt")
        }

        guard try await Product.find(productID, on: db) != nil else {
            throw Abort(.notFound, reason: "Product not found")
        }

        if let supplierID {
            guard try await Supplier.find(supplierID, on: db) != nil else {
                throw Abort(.notFound, reason: "Supplier not found")
            }
        }

        let normalizedNumber = batchNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedNumber.isEmpty else {
            throw Abort(.badRequest, reason: "Batch number is required")
        }

        let batch = Batch(
            productID: productID,
            batchNumber: normalizedNumber,
            quantity: quantity,
            receivedAt: receivedAt,
            expiresAt: expiresAt,
            supplierID: supplierID
        )

        try await batch.save(on: db)
        return batch
    }
}
