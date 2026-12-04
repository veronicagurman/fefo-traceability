import Vapor
import Fluent

struct CreateCustomerRequest: Content {
    let name: String
    let contactInfo: String?
}

struct CustomerResponse: Content {
    let id: UUID
    let name: String
    let contactInfo: String?

    init(customer: Customer) throws {
        guard let id = customer.id else {
            throw Abort(.internalServerError, reason: "Customer ID is missing")
        }
        self.id = id
        self.name = customer.name
        self.contactInfo = customer.contactInfo
    }
}

struct CustomerController {
    func index(req: Request) async throws -> [CustomerResponse] {
        let customers = try await Customer.query(on: req.db)
            .sort(\.$name)
            .all()
        return try customers.map { try CustomerResponse(customer: $0) }
    }

    func create(req: Request) async throws -> Response {
        let input = try req.content.decode(CreateCustomerRequest.self)
        let name = input.name.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !name.isEmpty else {
            throw Abort(.badRequest, reason: "Customer name is required")
        }

        let customer = Customer(name: name, contactInfo: input.contactInfo)
        try await customer.save(on: req.db)

        return try await CustomerResponse(customer: customer)
            .encodeResponse(status: .created, for: req)
    }
}
