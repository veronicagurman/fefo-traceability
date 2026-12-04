import Vapor
import Fluent

struct BatchHistoryMovement: Content {
    let id: UUID
    let operationType: String
    let quantity: Int
    let customerName: String?
    let userEmail: String?
    let fromLocationCode: String?
    let toLocationCode: String?
    let reason: String?
    let createdAt: Date
}

struct BatchHistoryResponse: Content {
    let batchID: UUID
    let batchNumber: String
    let productName: String
    let supplierName: String?
    let initialQuantity: Int
    let remainingQuantity: Int
    let receivedAt: Date
    let expiresAt: Date
    let movements: [BatchHistoryMovement]
}

struct CustomerShipmentRecord: Content {
    let movementID: UUID
    let batchID: UUID
    let batchNumber: String
    let productName: String
    let quantity: Int
    let expiresAt: Date
    let fromLocationCode: String?
    let userEmail: String?
    let shippedAt: Date
}

struct CustomerTraceabilityResponse: Content {
    let customerID: UUID
    let customerName: String
    let contactInfo: String?
    let shipments: [CustomerShipmentRecord]
}

struct TraceabilityController {
    func batchHistory(req: Request) async throws -> BatchHistoryResponse {
        guard let batchID = req.parameters.get("id", as: UUID.self) else {
            throw Abort(.badRequest, reason: "Invalid batch ID")
        }

        guard let batch = try await Batch.find(batchID, on: req.db),
              let actualBatchID = batch.id else {
            throw Abort(.notFound, reason: "Batch not found")
        }

        guard let product = try await Product.find(batch.$product.id, on: req.db) else {
            throw Abort(.notFound, reason: "Product not found")
        }

        let supplier: Supplier?
        if let supplierID = batch.$supplier.id {
            supplier = try await Supplier.find(supplierID, on: req.db)
        } else {
            supplier = nil
        }

        let movements = try await StockMovement.query(on: req.db)
            .filter(\.$batch.$id == actualBatchID)
            .sort(\.$createdAt)
            .all()

        let users = try await AppUser.query(on: req.db).all()
        let customers = try await Customer.query(on: req.db).all()
        let locations = try await StorageLocation.query(on: req.db).all()

        let usersByID = Dictionary(
            uniqueKeysWithValues: users.compactMap { user in
                user.id.map { ($0, user) }
            }
        )
        let customersByID = Dictionary(
            uniqueKeysWithValues: customers.compactMap { customer in
                customer.id.map { ($0, customer) }
            }
        )
        let locationsByID = Dictionary(
            uniqueKeysWithValues: locations.compactMap { location in
                location.id.map { ($0, location) }
            }
        )

        let history = try movements.map { movement -> BatchHistoryMovement in
            guard let movementID = movement.id else {
                throw Abort(.internalServerError, reason: "Movement ID is missing")
            }

            let customer = movement.$customer.id.flatMap { customersByID[$0] }
            let user = movement.$user.id.flatMap { usersByID[$0] }
            let fromLocation = movement.$fromLocation.id.flatMap { locationsByID[$0] }
            let toLocation = movement.$toLocation.id.flatMap { locationsByID[$0] }

            return BatchHistoryMovement(
                id: movementID,
                operationType: movement.operationType,
                quantity: movement.quantity,
                customerName: customer?.name,
                userEmail: user?.email,
                fromLocationCode: fromLocation?.code,
                toLocationCode: toLocation?.code,
                reason: movement.reason,
                createdAt: movement.createdAt
            )
        }

        return BatchHistoryResponse(
            batchID: actualBatchID,
            batchNumber: batch.batchNumber,
            productName: product.name,
            supplierName: supplier?.name,
            initialQuantity: batch.quantity,
            remainingQuantity: batch.remainingQuantity,
            receivedAt: batch.receivedAt,
            expiresAt: batch.expiresAt,
            movements: history
        )
    }

    func customerHistory(req: Request) async throws -> CustomerTraceabilityResponse {
        guard let customerID = req.parameters.get("id", as: UUID.self) else {
            throw Abort(.badRequest, reason: "Invalid customer ID")
        }

        guard let customer = try await Customer.find(customerID, on: req.db),
              let actualCustomerID = customer.id else {
            throw Abort(.notFound, reason: "Customer not found")
        }

        let movements = try await StockMovement.query(on: req.db)
            .filter(\.$customer.$id == actualCustomerID)
            .sort(\.$createdAt, .descending)
            .all()

        let shipments = movements.filter { $0.operationType == "shipment" }
        let batches = try await Batch.query(on: req.db).all()
        let products = try await Product.query(on: req.db).all()
        let users = try await AppUser.query(on: req.db).all()
        let locations = try await StorageLocation.query(on: req.db).all()

        let batchesByID = Dictionary(
            uniqueKeysWithValues: batches.compactMap { batch in
                batch.id.map { ($0, batch) }
            }
        )
        let productsByID = Dictionary(
            uniqueKeysWithValues: products.compactMap { product in
                product.id.map { ($0, product) }
            }
        )
        let usersByID = Dictionary(
            uniqueKeysWithValues: users.compactMap { user in
                user.id.map { ($0, user) }
            }
        )
        let locationsByID = Dictionary(
            uniqueKeysWithValues: locations.compactMap { location in
                location.id.map { ($0, location) }
            }
        )

        let records = try shipments.map { movement -> CustomerShipmentRecord in
            guard let movementID = movement.id,
                  let batch = batchesByID[movement.$batch.id],
                  let batchID = batch.id,
                  let product = productsByID[batch.$product.id] else {
                throw Abort(.internalServerError, reason: "Shipment batch data is missing")
            }

            let fromLocation = movement.$fromLocation.id.flatMap { locationsByID[$0] }
            let user = movement.$user.id.flatMap { usersByID[$0] }

            return CustomerShipmentRecord(
                movementID: movementID,
                batchID: batchID,
                batchNumber: batch.batchNumber,
                productName: product.name,
                quantity: movement.quantity,
                expiresAt: batch.expiresAt,
                fromLocationCode: fromLocation?.code,
                userEmail: user?.email,
                shippedAt: movement.createdAt
            )
        }

        return CustomerTraceabilityResponse(
            customerID: actualCustomerID,
            customerName: customer.name,
            contactInfo: customer.contactInfo,
            shipments: records
        )
    }
}
