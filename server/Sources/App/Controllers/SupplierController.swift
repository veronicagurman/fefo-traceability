import Vapor
import Fluent

struct CreateSupplierRequest: Content {
    let name: String
    let contactInfo: String?
}

struct SupplierResponse: Content {
    let id: UUID
    let name: String
    let contactInfo: String?

    init(supplier: Supplier) throws {
        guard let id = supplier.id else {
            throw Abort(.internalServerError, reason: "Supplier ID is missing")
        }
        self.id = id
        self.name = supplier.name
        self.contactInfo = supplier.contactInfo
    }
}

struct SupplierController {
    func index(req: Request) async throws -> [SupplierResponse] {
        let suppliers = try await Supplier.query(on: req.db)
            .sort(\.$name)
            .all()
        return try suppliers.map { try SupplierResponse(supplier: $0) }
    }

    func create(req: Request) async throws -> Response {
        let input = try req.content.decode(CreateSupplierRequest.self)
        let name = input.name.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !name.isEmpty else {
            throw Abort(.badRequest, reason: "Supplier name is required")
        }

        let supplier = Supplier(name: name, contactInfo: input.contactInfo)
        try await supplier.save(on: req.db)

        return try await SupplierResponse(supplier: supplier)
            .encodeResponse(status: .created, for: req)
    }
}
