import SwiftUI

struct WriteOffView: View {
    @EnvironmentObject private var api: APIService

    @State private var selectedItemID: String?
    @State private var quantityText = ""
    @State private var selectedReason = "Истёк срок годности"
    @State private var isSubmitting = false
    @State private var resultMessage: String?
    @State private var isSuccess = false

    private let reasons = [
        "Истёк срок годности",
        "Порча товара",
        "Повреждение упаковки",
        "Недостача",
        "Другое"
    ]

    private var items: [FEFOItem] {
        api.fefo?.items ?? []
    }

    private var selectedItem: FEFOItem? {
        items.first(where: { $0.id == selectedItemID })
    }

    private var quantity: Int? {
        Int(quantityText.trimmingCharacters(in: .whitespaces))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Списание товара")
                        .font(.title2.bold())

                    Text("Укажите партию, ячейку хранения, количество и причину списания. Операция будет сохранена в истории.")
                        .foregroundStyle(.secondary)
                }

                GroupBox("Позиция на складе") {
                    VStack(alignment: .leading, spacing: 12) {
                        Picker("Партия и ячейка", selection: $selectedItemID) {
                            Text("Выберите позицию").tag(nil as String?)

                            ForEach(items) { item in
                                let location = api.locations.first(where: {
                                    $0.id == item.storageLocationID
                                })?.code ?? "Неизвестная ячейка"

                                Text("\(item.productName) · \(item.batchNumber) · \(location) · \(item.quantity) шт.")
                                    .tag(Optional(item.id))
                            }
                        }

                        if let item = selectedItem {
                            LabeledContent("Товар", value: item.productName)
                            LabeledContent("Номер партии", value: item.batchNumber)
                            LabeledContent(
                                "Ячейка",
                                value: api.locations.first(where: {
                                    $0.id == item.storageLocationID
                                })?.code ?? "Неизвестная ячейка"
                            )
                            LabeledContent("Доступно в ячейке", value: "\(item.quantity) шт.")
                            LabeledContent(
                                "Срок годности",
                                value: item.expiresAt.formatted(
                                    date: .abbreviated,
                                    time: .omitted
                                )
                            )

                            Text(item.isExpired ? "Срок годности истёк" : "Срок годности не истёк")
                                .font(.caption.bold())
                                .foregroundStyle(item.isExpired ? .red : .secondary)
                        }
                    }
                    .padding(.vertical, 6)
                }

                GroupBox("Параметры списания") {
                    VStack(alignment: .leading, spacing: 14) {
                        TextField("Количество, шт.", text: $quantityText)

                        Picker("Причина", selection: $selectedReason) {
                            ForEach(reasons, id: \.self) { reason in
                                Text(reason).tag(reason)
                            }
                        }
                    }
                    .padding(.vertical, 6)
                }

                if items.isEmpty {
                    ContentUnavailableView(
                        "Нет доступных позиций",
                        systemImage: "shippingbox",
                        description: Text("На складе нет размещённых партий для списания.")
                    )
                }

                Button {
                    submitWriteOff()
                } label: {
                    HStack {
                        if isSubmitting {
                            ProgressView()
                                .controlSize(.small)
                        }
                        Text("Подтвердить списание")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(
                    isSubmitting ||
                    selectedItem == nil ||
                    quantity == nil ||
                    quantity! <= 0 ||
                    (selectedItem.map { quantity! > $0.quantity } ?? true)
                )

                if let resultMessage {
                    Text(resultMessage)
                        .font(.callout)
                        .foregroundStyle(isSuccess ? .green : .red)
                        .textSelection(.enabled)
                }
            }
            .padding(24)
            .frame(maxWidth: 720, alignment: .leading)
        }
        .onAppear {
            if selectedItemID == nil {
                selectedItemID = items.first?.id
            }
        }
        .onChange(of: items.count) { _, _ in
            if selectedItemID == nil {
                selectedItemID = items.first?.id
            }
        }
    }

    private func submitWriteOff() {
        guard let item = selectedItem,
              let quantity,
              quantity > 0,
              quantity <= item.quantity else {
            resultMessage = "Проверьте выбранную позицию и количество. Оно не должно превышать остаток в ячейке."
            isSuccess = false
            return
        }

        isSubmitting = true
        resultMessage = nil

        Task {
            do {
                try await api.writeOff(
                    batchID: item.batchID,
                    storageLocationID: item.storageLocationID,
                    quantity: quantity,
                    reason: selectedReason
                )

                resultMessage = "Списание успешно выполнено. Остатки и история операций обновлены."
                isSuccess = true
                quantityText = ""
            } catch {
                resultMessage = error.localizedDescription
                isSuccess = false
            }

            isSubmitting = false
        }
    }
}
