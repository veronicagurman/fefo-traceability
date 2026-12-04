import SwiftUI

struct ReceivingView: View {
    @EnvironmentObject private var api: APIService
    @State private var selectedProductID: UUID?
    @State private var selectedLocationID: UUID?
    @State private var selectedSupplierID: UUID?
    @State private var newSupplierName = ""
    @State private var newSupplierContact = ""
    @State private var batchNumber = ""
    @State private var quantityText = ""
    @State private var receivedAt = Date()
    @State private var expiresAt = Calendar.current.date(byAdding: .month, value: 3, to: Date()) ?? Date()
    @State private var isSubmitting = false
    @State private var resultMessage: String?
    @State private var isSuccess = false

    private var quantity: Int? { Int(quantityText.trimmingCharacters(in: .whitespaces)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Приёмка товара").font(.title2.bold())
                    Text("Создание новой партии, фиксация поставщика и размещение товара в ячейке склада.")
                        .foregroundStyle(.secondary)
                }
                GroupBox("Информация о товаре") {
                    VStack(alignment: .leading, spacing: 14) {
                        Picker("Товар", selection: $selectedProductID) {
                            Text("Выберите товар").tag(nil as UUID?)
                            ForEach(api.products) { product in
                                Text("\(product.name) · \(product.sku)").tag(Optional(product.id))
                            }
                        }
                        TextField("Номер партии", text: $batchNumber)
                        TextField("Количество, шт.", text: $quantityText)
                    }.padding(.vertical, 6)
                }
                GroupBox("Поставщик") {
                    VStack(alignment: .leading, spacing: 12) {
                        Picker("Поставщик", selection: $selectedSupplierID) {
                            Text("Не указан").tag(nil as UUID?)
                            ForEach(api.suppliers) { supplier in
                                Text(supplier.name).tag(Optional(supplier.id))
                            }
                        }
                        if api.userRole == "admin" || api.userRole == "warehouse_manager" {
                            Divider()
                            Text("Добавить поставщика").font(.subheadline.weight(.semibold))
                            TextField("Название поставщика", text: $newSupplierName)
                            TextField("Контактная информация (необязательно)", text: $newSupplierContact)
                            Button("Добавить поставщика") { addSupplier() }
                                .disabled(newSupplierName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }.padding(.vertical, 6)
                }
                GroupBox("Даты партии") {
                    VStack(alignment: .leading, spacing: 14) {
                        DatePicker("Дата приёмки", selection: $receivedAt, displayedComponents: .date)
                        DatePicker("Срок годности", selection: $expiresAt, in: receivedAt..., displayedComponents: .date)
                    }.padding(.vertical, 6)
                }
                GroupBox("Размещение на складе") {
                    Picker("Ячейка хранения", selection: $selectedLocationID) {
                        Text("Выберите ячейку").tag(nil as UUID?)
                        ForEach(api.locations) { location in
                            Text("\(location.code) · \(location.zone)").tag(Optional(location.id))
                        }
                    }.padding(.vertical, 6)
                }
                if api.products.isEmpty || api.locations.isEmpty {
                    ContentUnavailableView("Нет данных для приёмки", systemImage: "shippingbox",
                                           description: Text("Проверьте подключение к серверу и наличие товаров и ячеек."))
                }
                Button(action: submitReceiving) {
                    HStack {
                        if isSubmitting { ProgressView().controlSize(.small) }
                        Text("Подтвердить приёмку")
                    }.frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(isSubmitting || selectedProductID == nil || selectedLocationID == nil ||
                          batchNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                          quantity == nil || quantity! <= 0 || expiresAt <= receivedAt)
                if let resultMessage {
                    Text(resultMessage).font(.callout).foregroundStyle(isSuccess ? .green : .red).textSelection(.enabled)
                }
            }
            .padding(24)
            .frame(maxWidth: 720, alignment: .leading)
        }
        .onAppear {
            if selectedProductID == nil { selectedProductID = api.products.first?.id }
            if selectedLocationID == nil { selectedLocationID = api.locations.first?.id }
        }
        .onChange(of: api.products.count) { _, _ in
            if selectedProductID == nil { selectedProductID = api.products.first?.id }
        }
        .onChange(of: api.locations.count) { _, _ in
            if selectedLocationID == nil { selectedLocationID = api.locations.first?.id }
        }
    }

    private func addSupplier() {
        Task {
            do {
                try await api.createSupplier(name: newSupplierName, contactInfo: newSupplierContact.isEmpty ? nil : newSupplierContact)
                selectedSupplierID = api.suppliers.first(where: { $0.name == newSupplierName.trimmingCharacters(in: .whitespacesAndNewlines) })?.id
                newSupplierName = ""
                newSupplierContact = ""
                resultMessage = "Поставщик добавлен."
                isSuccess = true
            } catch {
                resultMessage = error.localizedDescription
                isSuccess = false
            }
        }
    }

    private func submitReceiving() {
        guard let productID = selectedProductID, let locationID = selectedLocationID,
              let quantity, quantity > 0 else {
            resultMessage = "Заполните все поля корректно."
            isSuccess = false
            return
        }
        isSubmitting = true
        resultMessage = nil
        Task {
            do {
                try await api.createReceiving(productID: productID, batchNumber: batchNumber, quantity: quantity,
                                              receivedAt: receivedAt, expiresAt: expiresAt,
                                              storageLocationID: locationID, supplierID: selectedSupplierID)
                resultMessage = "Приёмка успешно выполнена. Партия, поставщик и размещение сохранены."
                isSuccess = true
                batchNumber = ""
                quantityText = ""
                receivedAt = Date()
            } catch {
                resultMessage = error.localizedDescription
                isSuccess = false
            }
            isSubmitting = false
        }
    }
}
