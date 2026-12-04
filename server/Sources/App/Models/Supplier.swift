import Fluent
import Vapor

final class Supplier: Model, Content, @unchecked Sendable {
    static let schema = "suppliers"

    @ID(key: .id)
    var id: UUID?

    @Field(key: "name")
    var name: String

    @OptionalField(key: "contact_info")
    var contactInfo: String?

    init() {}

    init(id: UUID? = nil, name: String, contactInfo: String? = nil) {
        self.id = id
        self.name = name
        self.contactInfo = contactInfo
    }
}
