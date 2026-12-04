import SwiftUI

struct TraceabilityView: View {
    @EnvironmentObject private var api: APIService
    @State private var selectedBatchID: UUID?
    @State private var selectedCustomerID: UUID?
    @State private var batchHistory: BatchHistoryResponse?
    @State private var customerHistory: CustomerTraceabilityResponse?
    @State private var isLoadingBatch = false
    @State private var isLoadingCustomer = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Прослеживаемость").font(.title2.bold())
                    Text("История движения каждой партии и сведения об отгрузках выбранному получателю.")
                        .foregroundStyle(.secondary)
                }
                GroupBox("История партии — прямая прослеживаемость") {
                    VStack(alignment: .leading, spacing: 12) {
                        Picker("Партия", selection: $selectedBatchID) {
                            Text("Выберите партию").tag(nil as UUID?)
                            ForEach(api.batches) { batch in
                                Text(batch.batchNumber).tag(Optional(batch.id))
                            }
                        }
                        Button {
                            loadBatchHistory()
                        } label: {
                            if isLoadingBatch { ProgressView() } else { Text("Показать историю партии") }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(selectedBatchID == nil || isLoadingBatch)
                        if let history = batchHistory {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Партия \(history.batchNumber) · \(history.productName)").font(.headline)
                                Text("Поставщик: \(history.supplierName ?? "Не указан")")
                                Text("Принято: \(history.initialQuantity) шт. · Остаток: \(history.remainingQuantity) шт.")
                                Text("Дата приёмки: \(history.receivedAt.formatted(date: .abbreviated, time: .omitted))")
                                Text("Срок годности: \(history.expiresAt.formatted(date: .abbreviated, time: .omitted))")
                                Divider()
                                Text("Операции с партией").font(.headline)
                                if history.movements.isEmpty {
                                    Text("Операций пока нет.").foregroundStyle(.secondary)
                                } else {
                                    ForEach(history.movements) { movement in
                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack {
                                                Text(operationTitle(movement.operationType)).fontWeight(.semibold)
                                                Spacer()
                                                Text("\(movement.quantity) шт.")
                                            }
                                            Text(movement.createdAt.formatted(date: .abbreviated, time: .shortened))
                                                .font(.caption).foregroundStyle(.secondary)
                                            if let from = movement.fromLocationCode, let to = movement.toLocationCode {
                                                Text("Перемещение: \(from) → \(to)").font(.caption)
                                            }
                                            if let customer = movement.customerName { Text("Получатель: \(customer)").font(.caption) }
                                            if let user = movement.userEmail { Text("Ответственный: \(user)").font(.caption) }
                                            if let reason = movement.reason { Text("Причина: \(reason)").font(.caption) }
                                        }
                                        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                                        .background(.quaternary.opacity(0.25)).clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                }
                            }.padding(.top, 8)
                        }
                    }.padding(.vertical, 6)
                }
                GroupBox("История получателя — обратная прослеживаемость") {
                    VStack(alignment: .leading, spacing: 12) {
                        Picker("Получатель", selection: $selectedCustomerID) {
                            Text("Выберите получателя").tag(nil as UUID?)
                            ForEach(api.customers) { customer in
                                Text(customer.name).tag(Optional(customer.id))
                            }
                        }
                        Button {
                            loadCustomerHistory()
                        } label: {
                            if isLoadingCustomer { ProgressView() } else { Text("Показать отгрузки получателю") }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(selectedCustomerID == nil || isLoadingCustomer)
                        if let history = customerHistory {
                            Text(history.customerName).font(.headline)
                            if let contact = history.contactInfo { Text("Контакты: \(contact)") }
                            if history.shipments.isEmpty {
                                Text("Отгрузок этому получателю пока нет.").foregroundStyle(.secondary)
                            } else {
                                ForEach(history.shipments) { shipment in
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text("\(shipment.productName) · партия \(shipment.batchNumber)").fontWeight(.semibold)
                                            Spacer()
                                            Text("\(shipment.quantity) шт.")
                                        }
                                        Text("Отгружено: \(shipment.shippedAt.formatted(date: .abbreviated, time: .shortened))")
                                            .font(.caption).foregroundStyle(.secondary)
                                        Text("Срок годности партии: \(shipment.expiresAt.formatted(date: .abbreviated, time: .omitted))")
                                            .font(.caption)
                                        if let location = shipment.fromLocationCode { Text("Складская ячейка: \(location)").font(.caption) }
                                        if let user = shipment.userEmail { Text("Ответственный: \(user)").font(.caption) }
                                    }
                                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                                    .background(.quaternary.opacity(0.25)).clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                            }
                        }
                    }.padding(.vertical, 6)
                }
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                }
            }.padding(20).frame(maxWidth: 900, alignment: .leading)
        }
        .onAppear {
            if selectedBatchID == nil { selectedBatchID = api.batches.first?.id }
            if selectedCustomerID == nil { selectedCustomerID = api.customers.first?.id }
        }
    }

    private func loadBatchHistory() {
        guard let id = selectedBatchID else { return }
        isLoadingBatch = true
        errorMessage = nil
        Task {
            do { batchHistory = try await api.batchHistory(id: id) }
            catch { errorMessage = error.localizedDescription }
            isLoadingBatch = false
        }
    }

    private func loadCustomerHistory() {
        guard let id = selectedCustomerID else { return }
        isLoadingCustomer = true
        errorMessage = nil
        Task {
            do { customerHistory = try await api.customerTraceability(id: id) }
            catch { errorMessage = error.localizedDescription }
            isLoadingCustomer = false
        }
    }

    private func operationTitle(_ value: String) -> String {
        switch value {
        case "receiving": return "Приёмка"
        case "shipment": return "Отгрузка"
        case "write_off": return "Списание"
        case "movement": return "Перемещение"
        default: return value
        }
    }
}
