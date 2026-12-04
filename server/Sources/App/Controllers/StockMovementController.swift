import Vapor
import Fluent

struct CreateStockMovementRequest: Content {
    let batchID: UUID
    let fromLocationID: UUID
    let toLocationID: UUID
    let quantity: Int
}

struct CreateShipmentRequest: Content {
    let productID: UUID
    let quantity: Int
    let customerID: UUID?
}

struct CreateStockWriteOffRequest: Content {
    let batchID: UUID
    let storageLocationID: UUID
    let quantity: Int
    let reason: String
}

struct StockMovementResponse: Content {
    let id: UUID
    let batchID: UUID
    let userID: UUID?
    let userEmail: String?
    let customerID: UUID?
    let customerName: String?
    let fromLocationID: UUID?
    let toLocationID: UUID?
    let quantity: Int
    let operationType: String
    let reason: String?
    let createdAt: Date

    init(
        movement: StockMovement,
        userEmail: String? = nil,
        customerName: String? = nil
    ) throws {
        guard let id = movement.id else {
            throw Abort(.internalServerError, reason: "Movement ID is missing")
        }

        self.id = id
        self.batchID = movement.$batch.id
        self.userID = movement.$user.id
        self.userEmail = userEmail
        self.customerID = movement.$customer.id
        self.customerName = customerName
        self.fromLocationID = movement.$fromLocation.id
        self.toLocationID = movement.$toLocation.id
        self.quantity = movement.quantity
        self.operationType = movement.operationType
        self.reason = movement.reason
        self.createdAt = movement.createdAt
    }
}

struct StockMovementController {
    private let service = StockMovementService()

    func index(req: Request) async throws -> [StockMovementResponse] {
        let movements = try await service.all(on: req.db)
        let usersByID = try await service.usersByID(on: req.db)
        let customers = try await Customer.query(on: req.db).all()
        let customersByID = Dictionary(
            uniqueKeysWithValues: customers.compactMap { customer in
                customer.id.map { ($0, customer) }
            }
        )

        return try movements.map { movement in
            let user = movement.$user.id.flatMap { usersByID[$0] }
            let customer = movement.$customer.id.flatMap { customersByID[$0] }

            return try StockMovementResponse(
                movement: movement,
                userEmail: user?.email,
                customerName: customer?.name
            )
        }
    }

    func create(req: Request) async throws -> Response {
        let input = try req.content.decode(CreateStockMovementRequest.self)

        guard let currentUser = req.auth.get(AppUser.self),
              let currentUserID = currentUser.id else {
            throw Abort(.unauthorized, reason: "Authentication required")
        }

        let movement = try await service.create(
            batchID: input.batchID,
            fromLocationID: input.fromLocationID,
            toLocationID: input.toLocationID,
            quantity: input.quantity,
            userID: currentUserID,
            on: req.db
        )

        return try await StockMovementResponse(
            movement: movement,
            userEmail: currentUser.email
        ).encodeResponse(status: .created, for: req)
    }

    func createShipment(req: Request) async throws -> Response {
        let input = try req.content.decode(CreateShipmentRequest.self)

        guard let currentUser = req.auth.get(AppUser.self),
              let currentUserID = currentUser.id else {
            throw Abort(.unauthorized, reason: "Authentication required")
        }

        let movements = try await service.createShipment(
            productID: input.productID,
            quantity: input.quantity,
            customerID: input.customerID,
            userID: currentUserID,
            on: req.db
        )

        let customerName: String?
        if let customerID = input.customerID {
            customerName = try await Customer.find(customerID, on: req.db)?.name
        } else {
            customerName = nil
        }

        let response = try movements.map {
            try StockMovementResponse(
                movement: $0,
                userEmail: currentUser.email,
                customerName: customerName
            )
        }

        return try await response.encodeResponse(status: .created, for: req)
    }

    func createWriteOff(req: Request) async throws -> Response {
        let input = try req.content.decode(CreateStockWriteOffRequest.self)

        guard let currentUser = req.auth.get(AppUser.self),
              let currentUserID = currentUser.id else {
            throw Abort(.unauthorized, reason: "Authentication required")
        }

        let movement = try await service.createWriteOff(
            batchID: input.batchID,
            storageLocationID: input.storageLocationID,
            quantity: input.quantity,
            reason: input.reason,
            userID: currentUserID,
            on: req.db
        )

        return try await StockMovementResponse(
            movement: movement,
            userEmail: currentUser.email
        ).encodeResponse(status: .created, for: req)
    }
}
