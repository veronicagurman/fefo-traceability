import Fluent
import Vapor

final class StockMovement: Model, Content, @unchecked Sendable {
    static let schema = "stock_movements"

    @ID(key: .id)
    var id: UUID?

    @Parent(key: "batch_id")
    var batch: Batch

    @OptionalParent(key: "user_id")
    var user: AppUser?

    @OptionalParent(key: "from_location_id")
    var fromLocation: StorageLocation?

    @OptionalParent(key: "to_location_id")
    var toLocation: StorageLocation?

    @OptionalParent(key: "customer_id")
    var customer: Customer?

    @Field(key: "quantity")
    var quantity: Int

    @Field(key: "operation_type")
    var operationType: String

    @OptionalField(key: "reason")
    var reason: String?

    @Field(key: "created_at")
    var createdAt: Date

    init() {}

    init(
        id: UUID? = nil,
        batchID: UUID,
        userID: UUID? = nil,
        fromLocationID: UUID? = nil,
        toLocationID: UUID? = nil,
        quantity: Int,
        operationType: String,
        reason: String? = nil,
        createdAt: Date = Date(),
        customerID: UUID? = nil
    ) {
        self.id = id
        self.$batch.id = batchID
        self.$user.id = userID
        self.$fromLocation.id = fromLocationID
        self.$toLocation.id = toLocationID
        self.$customer.id = customerID
        self.quantity = quantity
        self.operationType = operationType
        self.reason = reason
        self.createdAt = createdAt
    }
}
