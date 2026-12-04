import Fluent
import Vapor

final class Batch: Model, Content, @unchecked Sendable {
    static let schema = "batches"

    @ID(key: .id) var id: UUID?
    @Parent(key: "product_id") var product: Product
    @OptionalParent(key: "supplier_id") var supplier: Supplier?
    @Field(key: "batch_number") var batchNumber: String
    @Field(key: "quantity") var quantity: Int
    @Field(key: "remaining_quantity") var remainingQuantity: Int
    @Field(key: "received_at") var receivedAt: Date
    @Field(key: "expires_at") var expiresAt: Date

    init() {}

    init(
        id: UUID? = nil,
        productID: UUID,
        batchNumber: String,
        quantity: Int,
        receivedAt: Date,
        expiresAt: Date,
        supplierID: UUID? = nil
    ) {
        self.id = id
        self.$product.id = productID
        self.$supplier.id = supplierID
        self.batchNumber = batchNumber
        self.quantity = quantity
        self.remainingQuantity = quantity
        self.receivedAt = receivedAt
        self.expiresAt = expiresAt
    }
}
