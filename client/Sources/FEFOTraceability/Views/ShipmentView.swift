import SwiftUI

struct ShipmentView: View {
    @EnvironmentObject private var api: APIService

    @State private var selectedProductID: UUID?
    @State private var selectedCustomerID: UUID?
    @State private var newCustomerName = ""
    @State private var newCustomerContact = ""
    @State private var quantityText = "1"
    @State private var isSubmitting = false
    @State private var isAddingCustomer = false
    @State private var resultMessage: String?
    @State private var errorMessage: String?

    private var canManageCustomers: Bool {
        ["admin", "warehouse_manager", "sales_manager"].contains(api.userRole)
    }

    private var products: [ShipmentProductOption] {
        let grouped = Dictionary(grouping: api.fefo?.items ?? [], by: \.productID)

        return grouped.compactMap { productID, positions in
            guard let first = positions.first else { return nil }

            let available = positions
                .filter { !$0.isExpired }
                .reduce(0) { $0 + $1.quantity }

            return ShipmentProductOption(
                id: productID,
                name: first.productName,
                sku: first.sku,
                availableQuantity: available
            )
        }.sorted { $0.name < $1.name }
    }

    private var selectedProduct: ShipmentProductOption? {
        products.first { $0.id == selectedProductID }
    }

    private var availablePositions: [FEFOItem] {
        (api.fefo?.items ?? [])
            .filter { $0.productID == selectedProductID && !$0.isExpired }
            .sorted { $0.expiresAt < $1.expiresAt }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Отгрузка товаров")
                        .font(.title2.bold())

                    Text("Отгрузка выполняется автоматически с соблюдением принципа FEFO. Получатель фиксируется в истории партии.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                GroupBox("Параметры отгрузки") {
                    VStack(alignment: .leading, spacing: 14) {
                        Picker("Товар", selection: $selectedProductID) {
                            Text("Выберите товар").tag(UUID?.none)

                            ForEach(products) { product in
                                Text("\(product.name) · \(product.sku)")
                                    .tag(Optional(product.id))
                            }
                        }
                        .disabled(products.isEmpty)

                        if let product = selectedProduct {
                            HStack {
                                Text("Доступно к отгрузке")
                                    .foregroundStyle(.secondary)

                                Spacer()

                                Text("\(product.availableQuantity) шт.")
                                    .fontWeight(.semibold)
                            }
                        }

                        Picker("Получатель", selection: $selectedCustomerID) {
                            Text("Не указан").tag(nil as UUID?)

                            ForEach(api.customers) { customer in
                                Text(customer.name).tag(Optional(customer.id))
                            }
                        }

                        if api.customers.isEmpty {
                            Text("Список получателей пока пуст.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        if canManageCustomers {
                            Divider()

                            Text("Добавить получателя")
                                .font(.subheadline.weight(.semibold))

                            TextField("Название получателя", text: $newCustomerName)

                            TextField(
                                "Контактная информация (необязательно)",
                                text: $newCustomerContact
                            )

                            Button {
                                Task {
                                    await addCustomer()
                                }
                            } label: {
                                HStack {
                                    if isAddingCustomer {
                                        ProgressView()
                                            .controlSize(.small)
                                    }

                                    Label("Добавить получателя", systemImage: "person.badge.plus")
                                }
                            }
                            .disabled(
                                isAddingCustomer ||
                                newCustomerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            )
                        }

                        HStack {
                            Text("Количество")
                            Spacer()

                            TextField("Количество", text: $quantityText)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 110)
                        }

                        Button {
                            Task {
                                await submitShipment()
                            }
                        } label: {
                            HStack {
                                if isSubmitting {
                                    ProgressView().controlSize(.small)
                                }

                                Label("Выполнить отгрузку", systemImage: "shippingbox")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(
                            isSubmitting ||
                            selectedProductID == nil ||
                            (Int(quantityText) ?? 0) <= 0
                        )
                    }
                    .padding(.vertical, 5)
                }

                if let resultMessage {
                    Label(resultMessage, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .padding(.vertical, 4)
                }

                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .padding(.vertical, 4)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Доступные позиции FEFO")
                        .font(.headline)

                    Text("Доступные для отгрузки партии выбранного товара в порядке FEFO.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if selectedProductID == nil {
                        ContentUnavailableView(
                            "Выберите товар",
                            systemImage: "shippingbox",
                            description: Text("После выбора здесь появятся доступные партии.")
                        )
                    } else if availablePositions.isEmpty {
                        ContentUnavailableView(
                            "Нет доступных партий",
                            systemImage: "tray",
                            description: Text("Для выбранного товара нет размещённых непросроченных остатков.")
                        )
                    } else {
                        ForEach(availablePositions) { item in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(item.batchNumber)
                                        .font(.headline)

                                    Spacer()

                                    Text("\(item.quantity) шт.")
                                        .fontWeight(.semibold)
                                }

                                Text("Годен до: \(item.expiresAt.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.subheadline)

                                Text("Ячейка: \(api.locations.first(where: { $0.id == item.storageLocationID })?.code ?? "Неизвестная ячейка")")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)

                                Text(
                                    item.daysUntilExpiration == 0
                                    ? "Истекает сегодня"
                                    : "Осталось дней: \(item.daysUntilExpiration)"
                                )
                                .font(.caption)
                                .foregroundStyle(item.daysUntilExpiration <= 7 ? .orange : .secondary)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.quaternary.opacity(0.3))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
            }
            .padding(20)
        }
        .onChange(of: api.fefo?.items.count ?? 0) { _, _ in
            if selectedProductID == nil {
                selectedProductID = products.first?.id
            }
        }
        .onChange(of: selectedProductID) { _, _ in
            resultMessage = nil
            errorMessage = nil
        }
    }

    @MainActor
    private func addCustomer() async {
        let name = newCustomerName.trimmingCharacters(in: .whitespacesAndNewlines)
        let contact = newCustomerContact.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !name.isEmpty else {
            errorMessage = "Укажите название получателя."
            return
        }

        isAddingCustomer = true
        resultMessage = nil
        errorMessage = nil

        defer {
            isAddingCustomer = false
        }

        do {
            try await api.createCustomer(
                name: name,
                contactInfo: contact.isEmpty ? nil : contact
            )

            selectedCustomerID = api.customers.first {
                $0.name == name
            }?.id

            newCustomerName = ""
            newCustomerContact = ""
            resultMessage = "Получатель успешно добавлен."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func submitShipment() async {
        guard let productID = selectedProductID,
              let quantity = Int(quantityText),
              quantity > 0 else {
            errorMessage = "Укажите товар и корректное количество."
            return
        }

        isSubmitting = true
        resultMessage = nil
        errorMessage = nil

        defer {
            isSubmitting = false
        }

        do {
            try await api.createShipment(
                productID: productID,
                quantity: quantity,
                customerID: selectedCustomerID
            )

            resultMessage = "Отгрузка выполнена. Остатки обновлены, получатель сохранён в истории."
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct ShipmentProductOption: Identifiable {
    let id: UUID
    let name: String
    let sku: String
    let availableQuantity: Int
}
