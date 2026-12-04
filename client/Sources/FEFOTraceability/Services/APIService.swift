import Foundation
import Combine

struct AuthenticatedUser: Decodable {
    let role: String
}

struct LoginResponse: Decodable {
    let token: String?
    let accessToken: String?
    let user: AuthenticatedUser?
    var accessTokenValue: String { token ?? accessToken ?? "" }
}

struct AnalyticsResponse: Decodable {
    let totalProducts: Int
    let totalBatches: Int
    let totalQuantity: Int
    let expiredPositions: Int
    let expiringWithinSevenDays: Int
    let activeLocations: Int
    let recentMovements: Int
}

struct FEFOItem: Decodable, Identifiable {
    let batchID: UUID
    let batchNumber: String
    let productID: UUID
    let productName: String
    let sku: String
    let storageLocationID: UUID
    let quantity: Int
    let expiresAt: Date
    let daysUntilExpiration: Int
    let isExpired: Bool
    var id: String { "\(batchID.uuidString)-\(storageLocationID.uuidString)" }
}

struct FEFOResponse: Decodable {
    let generatedAt: Date
    let totalPositions: Int
    let totalQuantity: Int
    let expiredPositions: Int
    let expiringWithinSevenDays: Int
    let items: [FEFOItem]
}

struct LocationItem: Decodable, Identifiable {
    let id: UUID
    let code: String
    let zone: String
    let details: String
}

struct ProductItem: Decodable, Identifiable {
    let id: UUID
    let name: String
    let sku: String
}

struct SupplierItem: Decodable, Identifiable {
    let id: UUID
    let name: String
    let contactInfo: String?
}

struct CustomerItem: Decodable, Identifiable {
    let id: UUID
    let name: String
    let contactInfo: String?
}

struct BatchItem: Decodable, Identifiable {
    let id: UUID
    let productID: UUID
    let supplierID: UUID?
    let batchNumber: String
    let quantity: Int
    let receivedAt: Date
    let expiresAt: Date
}

private struct CreatedBatchResponse: Decodable { let id: UUID }

private struct CreateBatchPayload: Encodable {
    let productID: UUID
    let batchNumber: String
    let quantity: Int
    let receivedAt: Date
    let expiresAt: Date
    let supplierID: UUID?
}

private struct CreateBatchPlacementPayload: Encodable {
    let batchID: UUID
    let storageLocationID: UUID
    let quantity: Int
}

private struct CreateStockWriteOffPayload: Encodable {
    let batchID: UUID
    let storageLocationID: UUID
    let quantity: Int
    let reason: String
}

private struct CreateReferencePayload: Encodable {
    let name: String
    let contactInfo: String?
}

struct StockMovementItem: Decodable, Identifiable {
    let id: UUID
    let batchID: UUID
    let userID: UUID?
    let userEmail: String?
    let fromLocationID: UUID?
    let toLocationID: UUID?
    let customerID: UUID?
    let customerName: String?
    let quantity: Int
    let operationType: String
    let reason: String?
    let createdAt: Date
}

struct BatchHistoryMovement: Decodable, Identifiable {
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

struct BatchHistoryResponse: Decodable {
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

struct CustomerShipmentRecord: Decodable, Identifiable {
    let movementID: UUID
    let batchID: UUID
    let batchNumber: String
    let productName: String
    let quantity: Int
    let expiresAt: Date
    let fromLocationCode: String?
    let userEmail: String?
    let shippedAt: Date
    var id: UUID { movementID }
}

struct CustomerTraceabilityResponse: Decodable {
    let customerID: UUID
    let customerName: String
    let contactInfo: String?
    let shipments: [CustomerShipmentRecord]
}

enum APIError: LocalizedError {
    case invalidResponse
    case server(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse: return "Не удалось прочитать ответ сервера."
        case .server(let message): return message
        }
    }
}

@MainActor
final class APIService: ObservableObject {
    @Published var token: String?
    @Published var userRole: String?
    @Published var analytics: AnalyticsResponse?
    @Published var fefo: FEFOResponse?
    @Published var locations: [LocationItem] = []
    @Published var products: [ProductItem] = []
    @Published var batches: [BatchItem] = []
    @Published var suppliers: [SupplierItem] = []
    @Published var customers: [CustomerItem] = []
    @Published var movements: [StockMovementItem] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var business: BusinessAnalyticsResponse?

    private let baseURL: URL = {
        let environmentURL = ProcessInfo.processInfo.environment["FEFO_API_BASE_URL"]
        let bundleURL = Bundle.main.object(forInfoDictionaryKey: "FEFOAPIBaseURL") as? String
        let configuredURL = environmentURL ?? bundleURL ?? "http://192.168.10.79:8080/api"
        guard let url = URL(string: configuredURL), let scheme = url.scheme,
              let host = url.host, !host.isEmpty else {
            fatalError("Некорректный адрес сервера FEFO_API_BASE_URL: \(configuredURL)")
        }
        return url
    }()

    private var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    func login(email: String, password: String) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let url = baseURL.appendingPathComponent("auth/login")
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: ["email": email, "password": password])
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
            guard (200..<300).contains(http.statusCode) else {
                throw APIError.server((try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["reason"] as? String ?? "Ошибка входа: HTTP \(http.statusCode)")
            }
            let result = try decoder.decode(LoginResponse.self, from: data)
            guard !result.accessTokenValue.isEmpty else { throw APIError.server("Сервер не вернул токен авторизации.") }
            token = result.accessTokenValue
            userRole = result.user?.role
            await refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func refresh() async {
        guard let token else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            async let analyticsRequest: AnalyticsResponse = get("analytics", token: token)
            async let fefoRequest: FEFOResponse = get("fefo", token: token)
            async let locationsRequest: [LocationItem] = get("storage-locations", token: token)
            async let productsRequest: [ProductItem] = get("products", token: token)
            async let batchesRequest: [BatchItem] = get("batches", token: token)
            async let suppliersRequest: [SupplierItem] = get("suppliers", token: token)
            async let customersRequest: [CustomerItem] = get("customers", token: token)
            async let movementsRequest: [StockMovementItem] = get("stock-movements", token: token)
            async let businessRequest: BusinessAnalyticsResponse = get("analytics/business", token: token)
            let (newAnalytics, newFEFO, newLocations, newProducts, newBatches, newSuppliers, newCustomers, newMovements, newBusiness) = try await (
                analyticsRequest, fefoRequest, locationsRequest, productsRequest, batchesRequest,
                suppliersRequest, customersRequest, movementsRequest, businessRequest
            )
            analytics = newAnalytics
            fefo = newFEFO
            locations = newLocations
            products = newProducts
            batches = newBatches
            suppliers = newSuppliers
            customers = newCustomers
            movements = newMovements
            business = newBusiness
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func moveStock(batchID: UUID, fromLocationID: UUID, toLocationID: UUID, quantity: Int) async throws {
        guard let token else { throw APIError.server("Сначала войдите в систему.") }
        guard quantity > 0 else { throw APIError.server("Количество должно быть больше нуля.") }
        guard fromLocationID != toLocationID else { throw APIError.server("Выберите разные ячейки.") }
        let url = baseURL.appendingPathComponent("stock-movements")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "batchID": batchID.uuidString, "fromLocationID": fromLocationID.uuidString,
            "toLocationID": toLocationID.uuidString, "quantity": quantity
        ])
        try await perform(request, fallback: "Не удалось переместить товар")
        await refresh()
    }

    func createShipment(productID: UUID, quantity: Int, customerID: UUID? = nil) async throws {
        guard let token else { throw APIError.server("Сначала войдите в систему.") }
        guard quantity > 0 else { throw APIError.server("Количество должно быть больше нуля.") }
        let url = baseURL.appendingPathComponent("shipments")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        var payload: [String: Any] = ["productID": productID.uuidString, "quantity": quantity]
        if let customerID { payload["customerID"] = customerID.uuidString }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        try await perform(request, fallback: "Не удалось выполнить отгрузку")
        await refresh()
    }

    func writeOff(batchID: UUID, storageLocationID: UUID, quantity: Int, reason: String) async throws {
        guard let token else { throw APIError.server("Сначала войдите в систему.") }
        guard quantity > 0 else { throw APIError.server("Количество должно быть больше нуля.") }
        let normalizedReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedReason.isEmpty else { throw APIError.server("Укажите причину списания.") }
        let payload = CreateStockWriteOffPayload(batchID: batchID, storageLocationID: storageLocationID, quantity: quantity, reason: normalizedReason)
        _ = try await post("stock-write-offs", body: payload, token: token)
        await refresh()
    }

    func createReceiving(productID: UUID, batchNumber: String, quantity: Int, receivedAt: Date,
                         expiresAt: Date, storageLocationID: UUID, supplierID: UUID? = nil) async throws {
        guard let token else { throw APIError.server("Сначала войдите в систему.") }
        guard quantity > 0 else { throw APIError.server("Количество должно быть больше нуля.") }
        let normalizedNumber = batchNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedNumber.isEmpty else { throw APIError.server("Укажите номер партии.") }
        guard expiresAt > receivedAt else { throw APIError.server("Срок годности должен быть позже даты приёмки.") }
        let batchPayload = CreateBatchPayload(productID: productID, batchNumber: normalizedNumber, quantity: quantity,
                                              receivedAt: receivedAt, expiresAt: expiresAt, supplierID: supplierID)
        let batchData = try await post("batches", body: batchPayload, token: token)
        let createdBatch: CreatedBatchResponse
        do { createdBatch = try decoder.decode(CreatedBatchResponse.self, from: batchData) }
        catch { throw APIError.server("Партия создана, но сервер вернул неожиданный ответ. Проверьте список партий.") }
        let placementPayload = CreateBatchPlacementPayload(batchID: createdBatch.id, storageLocationID: storageLocationID, quantity: quantity)
        do { _ = try await post("batch-placements", body: placementPayload, token: token) }
        catch {
            throw APIError.server("Партия «\(normalizedNumber)» создана, но не размещена в ячейке. Не создавайте её повторно. Ошибка размещения: \(error.localizedDescription)")
        }
        await refresh()
    }

    func createSupplier(name: String, contactInfo: String?) async throws {
        guard let token else { throw APIError.server("Сначала войдите в систему.") }
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { throw APIError.server("Укажите название поставщика.") }
        _ = try await post("suppliers", body: CreateReferencePayload(name: normalized, contactInfo: contactInfo), token: token)
        await refresh()
    }

    func createCustomer(name: String, contactInfo: String?) async throws {
        guard let token else { throw APIError.server("Сначала войдите в систему.") }
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { throw APIError.server("Укажите название получателя.") }
        _ = try await post("customers", body: CreateReferencePayload(name: normalized, contactInfo: contactInfo), token: token)
        await refresh()
    }

    func batchHistory(id: UUID) async throws -> BatchHistoryResponse {
        guard let token else { throw APIError.server("Сначала войдите в систему.") }
        return try await get("batches/\(id.uuidString)/history", token: token)
    }

    func customerTraceability(id: UUID) async throws -> CustomerTraceabilityResponse {
        guard let token else { throw APIError.server("Сначала войдите в систему.") }
        return try await get("customers/\(id.uuidString)/traceability", token: token)
    }

    private func perform(_ request: URLRequest, fallback: String) async throws {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["reason"] as? String
                ?? "\(fallback): HTTP \(http.statusCode)"
            throw APIError.server(message)
        }
    }

    private func post<T: Encodable>(_ path: String, body: T, token: String) async throws -> Data {
        let url = baseURL.appendingPathComponent(path)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        request.httpBody = try encoder.encode(body)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["reason"] as? String
                ?? "Ошибка API \(path): HTTP \(http.statusCode)"
            throw APIError.server(message)
        }
        return data
    }

    private func get<T: Decodable>(_ path: String, token: String) async throws -> T {
        let url = baseURL.appendingPathComponent(path)
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.server("Ошибка API \(path): HTTP \(http.statusCode)")
        }
        return try decoder.decode(T.self, from: data)
    }
}
