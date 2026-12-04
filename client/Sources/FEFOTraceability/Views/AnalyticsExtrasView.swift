import SwiftUI
import Charts
import AppKit
import UniformTypeIdentifiers

struct AnalyticsExtrasView: View {
    @EnvironmentObject private var api: APIService
    @StateObject private var viewModel: AnalyticsExtrasViewModel
    @State private var showAllMovements = false

    init(api: APIService, repository: any FEFORepository) {
        _viewModel = StateObject(
            wrappedValue: AnalyticsExtrasViewModel(repository: repository)
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Аналитика склада")
                        .font(.title2.bold())

                    Text("Загрузка из базы данных склада")
                        .foregroundStyle(.secondary)
                }

                HStack {
                    if api.userRole != "sales_manager" {
                        Button {
                            viewModel.showingMoveSheet = true
                        } label: {
                            Label(
                                "Переместить товар",
                                systemImage: "arrow.left.arrow.right"
                            )
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(
                            (api.fefo?.items.isEmpty ?? true)
                                || api.locations.count < 2
                        )
                    }

                    Spacer()

                    Button {
                        Task {
                            await viewModel.refresh()
                        }
                    } label: {
                        Label(
                            "Обновить данные",
                            systemImage: "arrow.clockwise"
                        )
                    }
                    .disabled(api.isLoading)
                }

                heatMapSection
                movementSection
                movementTable
                reportSection
            }
            .padding(20)
        }
        .sheet(isPresented: $viewModel.showingMoveSheet) {
            MoveStockSheet()
                .environmentObject(api)
        }
    }

    private var heatMapSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Тепловая карта склада")
                .font(.headline)

            Text("Цвет показывает срочность по сроку годности партий.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Picker("Зона", selection: $viewModel.selectedZone) {
                ForEach(viewModel.zones, id: \.self) { zone in
                    Text(zone).tag(zone)
                }
            }
            .frame(maxWidth: 260)

            if viewModel.filteredLocations.isEmpty {
                ContentUnavailableView(
                    "Нет ячеек",
                    systemImage: "square.grid.3x3",
                    description: Text("Добавьте ячейки хранения и обновите данные.")
                )
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 145), spacing: 10)],
                    alignment: .leading,
                    spacing: 10
                ) {
                    ForEach(viewModel.filteredLocations) { location in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(location.code)
                                .font(.headline)

                            Text(location.zone)
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            let items = viewModel.items(in: location.id)

                            if items.isEmpty {
                                Text("Пусто")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                ForEach(items) { item in
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(item.batchNumber)
                                            .font(.caption.bold())
                                            .lineLimit(1)

                                        Text("\(item.quantity) шт.")
                                            .font(.caption)

                                        Text(expiryDescription(item))
                                            .font(.caption2)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(8)
                                    .background(
                                        expiryColor(item).opacity(0.16),
                                        in: RoundedRectangle(cornerRadius: 7)
                                    )
                                    .overlay(alignment: .leading) {
                                        RoundedRectangle(cornerRadius: 2)
                                            .fill(expiryColor(item))
                                            .frame(width: 4)
                                    }
                                }
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.quaternary.opacity(0.35))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }

            HStack(spacing: 16) {
                legendItem(color: .red, title: "Просрочено")
                legendItem(color: .orange, title: "До 7 дней")
                legendItem(color: .green, title: "Более 7 дней")
                legendItem(color: .gray, title: "Нет данных")
            }
            .font(.caption)
        }
        .padding(16)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var movementSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Динамика перемещений")
                .font(.headline)

            Text("Количество перемещённых единиц по дням.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if viewModel.movementDays.isEmpty {
                ContentUnavailableView(
                    "Нет перемещений",
                    systemImage: "chart.bar",
                    description: Text("После выполнения перемещений график появится здесь.")
                )
                .frame(height: 180)
            } else {
                Chart(viewModel.movementDays) { day in
                    BarMark(
                        x: .value("Дата", day.date, unit: .day),
                        y: .value("Количество", day.quantity)
                    )
                    .foregroundStyle(.blue.gradient)
                    .position(by: .value("Показатель", "Количество"))
                }
                .frame(height: 230)
                .chartYAxisLabel("Единиц")
                .chartXAxisLabel("Дата")
            }

            HStack(spacing: 16) {
                summaryCard(
                    title: "Операций",
                    value: "\(viewModel.movementOperationsCount)",
                    symbol: "arrow.left.arrow.right"
                )

                summaryCard(
                    title: "Перемещено",
                    value: "\(viewModel.totalMovementQuantity) шт.",
                    symbol: "shippingbox"
                )
            }
        }
        .padding(16)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var movementTable: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("История складских операций")
                .font(.headline)

            if api.movements.isEmpty {
                Text("Записи о перемещениях отсутствуют.")
                    .foregroundStyle(.secondary)
            } else {
                let movements = viewModel.recentMovements
                let displayedMovements = showAllMovements
                    ? movements
                    : Array(movements.prefix(3))

                ForEach(displayedMovements) { movement in
                    let batchNumber = api.fefo?.items.first(where: {
                        $0.batchID == movement.batchID
                    })?.batchNumber ?? movement.batchID.uuidString

                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Партия: \(batchNumber)")
                            Text("Количество: \(movement.quantity) шт.")
                            Text("Тип операции: \(operationTitle(movement.operationType))")
                            Text("Пользователь: \(movement.userEmail ?? "Не указан")")

                            if movement.operationType == "write_off" {
                                Text("Списано из: \(viewModel.locationName(movement.fromLocationID))")
                            } else {
                                Text("Откуда: \(viewModel.locationName(movement.fromLocationID))")
                                Text("Куда: \(viewModel.locationName(movement.toLocationID))")
                            }

                            if let reason = movement.reason {
                                Text("Причина: \(reason)")
                            }

                            Text(
                                "Дата: \(movement.createdAt.formatted(date: .long, time: .shortened))"
                            )
                            .foregroundStyle(.secondary)
                        }
                        .font(.subheadline)
                        .padding(.top, 8)
                        .textSelection(.enabled)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(movement.quantity) шт.")
                                    .font(.headline)

                                Text("Партия: \(batchNumber)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)

                                Text(
                                    movement.createdAt.formatted(
                                        date: .abbreviated,
                                        time: .shortened
                                    )
                                )
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Text(operationTitle(movement.operationType))
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.blue.opacity(0.12))
                                .clipShape(Capsule())
                        }
                    }
                    .padding(12)
                    .background(.quaternary.opacity(0.35))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                if movements.count > 3 {
                    Button {
                        withAnimation {
                            showAllMovements.toggle()
                        }
                    } label: {
                        HStack {
                            Text(
                                showAllMovements
                                    ? "Свернуть список"
                                    : "Показать все операции (\(movements.count))"
                            )

                            Spacer()

                            Image(
                                systemName: showAllMovements
                                    ? "chevron.up"
                                    : "chevron.down"
                            )
                        }
                    }
                    .buttonStyle(.bordered)
                }
            }

            Button {
                exportMovementsPDF()
            } label: {
                Label(
                    "Экспортировать операции в PDF",
                    systemImage: "doc.richtext"
                )
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(16)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var reportSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Отчёт по остаткам")
                .font(.headline)

            Picker("Категория", selection: $viewModel.reportFilter) {
                Text("Все позиции").tag("Все позиции")
                Text("Просроченные").tag("Просроченные")
                Text("Скоро истекают").tag("Скоро истекают")
                Text("Без просрочки").tag("Без просрочки")
            }
            .pickerStyle(.menu)
            .frame(maxWidth: 260)

            HStack {
                Label(
                    "Позиций: \(viewModel.filteredFEFOItems.count)",
                    systemImage: "shippingbox"
                )

                Spacer()

                Text(
                    "Количество: \(viewModel.filteredFEFOItems.reduce(0) { $0 + $1.quantity })"
                )
            }
            .font(.subheadline)

            if viewModel.filteredFEFOItems.isEmpty {
                Text("Нет позиций, соответствующих фильтру.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(viewModel.filteredFEFOItems) { item in
                    HStack(alignment: .top, spacing: 10) {
                        Circle()
                            .fill(expiryColor(item))
                            .frame(width: 9, height: 9)
                            .padding(.top, 5)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(item.productName) — \(item.batchNumber)")
                                .font(.subheadline.bold())

                            Text("SKU: \(item.sku)")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Text("Ячейка: \(viewModel.locationName(item.storageLocationID))")
                                .font(.caption)

                            Text("Количество: \(item.quantity) шт.")
                                .font(.caption)

                            Text(
                                "Годен до: \(item.expiresAt.formatted(date: .numeric, time: .omitted))"
                            )
                            .font(.caption)

                            Text(expiryDescription(item))
                                .font(.caption)
                                .foregroundStyle(expiryColor(item))
                        }

                        Spacer()
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary.opacity(0.25))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }

            Button {
                exportCSV()
            } label: {
                Label("Экспортировать CSV", systemImage: "square.and.arrow.down")
            }
            .buttonStyle(.borderedProminent)

            if let exportMessage = viewModel.exportMessage {
                Text(exportMessage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .padding(16)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func exportMovementsPDF() {
        let panel = NSSavePanel()
        panel.title = "Экспорт складских операций"
        panel.nameFieldStringValue = "warehouse_operations.pdf"
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }

        let pageSize = CGSize(width: 595, height: 842)
        var mediaBox = CGRect(origin: .zero, size: pageSize)

        guard let context = CGContext(
            url as CFURL,
            mediaBox: &mediaBox,
            nil
        ) else {
            viewModel.exportFailed(
                error: NSError(
                    domain: "PDFExport",
                    code: 1,
                    userInfo: [
                        NSLocalizedDescriptionKey: "Не удалось создать PDF-файл."
                    ]
                )
            )
            return
        }

        let margin: CGFloat = 40
        let contentWidth = pageSize.width - margin * 2
        var currentY: CGFloat = 0

        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.boldSystemFont(ofSize: 18),
            .foregroundColor: NSColor.black
        ]

        let bodyAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10),
            .foregroundColor: NSColor.black
        ]

        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .long
        dateFormatter.timeStyle = .short

        func beginPage() {
            context.beginPDFPage(nil)

            let graphicsContext = NSGraphicsContext(
                cgContext: context,
                flipped: false
            )

            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = graphicsContext

            let title = NSAttributedString(
                string: "История складских операций",
                attributes: titleAttributes
            )

            let titleHeight: CGFloat = 30

            title.draw(
                in: CGRect(
                    x: margin,
                    y: pageSize.height - margin - titleHeight,
                    width: contentWidth,
                    height: titleHeight
                )
            )

            currentY = margin + 45
        }

        func endPage() {
            NSGraphicsContext.restoreGraphicsState()
            context.endPDFPage()
        }

        beginPage()

        for (index, movement) in viewModel.recentMovements.enumerated() {
            let batchNumber = api.fefo?.items.first(where: {
                $0.batchID == movement.batchID
            })?.batchNumber ?? movement.batchID.uuidString

            var details = [
                "Операция №\(index + 1)",
                "Тип: \(operationTitle(movement.operationType))",
                "Партия: \(batchNumber)",
                "Количество: \(movement.quantity) шт.",
                "Пользователь: \(movement.userEmail ?? "Не указан")"
            ]

            if movement.operationType == "write_off" {
                details.append(
                    "Списано из: \(viewModel.locationName(movement.fromLocationID))"
                )
            } else {
                details.append(
                    "Откуда: \(viewModel.locationName(movement.fromLocationID))"
                )

                details.append(
                    "Куда: \(viewModel.locationName(movement.toLocationID))"
                )
            }

            if let reason = movement.reason {
                details.append("Причина: \(reason)")
            }

            details.append(
                "Дата: \(dateFormatter.string(from: movement.createdAt))"
            )

            let attributedText = NSAttributedString(
                string: details.joined(separator: "\n"),
                attributes: bodyAttributes
            )

            let textHeight = attributedText.boundingRect(
                with: NSSize(
                    width: contentWidth,
                    height: .greatestFiniteMagnitude
                ),
                options: [.usesLineFragmentOrigin, .usesFontLeading]
            ).height

            let blockHeight = textHeight + 20

            if currentY + blockHeight > pageSize.height - margin {
                endPage()
                beginPage()
            }

            attributedText.draw(
                in: CGRect(
                    x: margin,
                    y: pageSize.height - currentY - textHeight,
                    width: contentWidth,
                    height: textHeight + 5
                )
            )

            currentY += blockHeight
        }

        endPage()
        context.closePDF()

        viewModel.exportSucceeded(fileName: url.lastPathComponent)
    }

    private func operationTitle(_ operationType: String) -> String {
        switch operationType {
        case "move":
            return "Перемещение"
        case "shipment":
            return "Отгрузка"
        case "write_off":
            return "Списание"
        default:
            return operationType
        }
    }

    private func expiryColor(_ item: FEFOItem) -> Color {
        if item.isExpired {
            return .red
        }

        if item.daysUntilExpiration >= 0
            && item.daysUntilExpiration <= 7 {
            return .orange
        }

        return .green
    }

    private func expiryDescription(_ item: FEFOItem) -> String {
        if item.isExpired {
            return "Срок годности истёк"
        }

        if item.daysUntilExpiration == 0 {
            return "Истекает сегодня"
        }

        return "Осталось дней: \(item.daysUntilExpiration)"
    }

    private func legendItem(color: Color, title: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)

            Text(title)
        }
    }

    private func summaryCard(
        title: String,
        value: String,
        symbol: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.blue)

            Text(value)
                .font(.title2.bold())

            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.quaternary.opacity(0.35))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func csvField(_ value: String) -> String {
        "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
    }

    private func exportCSV() {
        let panel = NSSavePanel()
        panel.title = "Экспорт отчёта по остаткам"
        panel.nameFieldStringValue = "warehouse_report.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.canCreateDirectories = true

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }

        let header = [
            "Product",
            "SKU",
            "Batch",
            "Location",
            "Quantity",
            "ExpiresAt",
            "DaysUntilExpiration",
            "Expired"
        ]

        var rows = [header.map(csvField).joined(separator: ",")]

        for item in viewModel.filteredFEFOItems {
            let values = [
                item.productName,
                item.sku,
                item.batchNumber,
                viewModel.locationName(item.storageLocationID),
                String(item.quantity),
                ISO8601DateFormatter().string(from: item.expiresAt),
                String(item.daysUntilExpiration),
                item.isExpired ? "Да" : "Нет"
            ]

            rows.append(values.map(csvField).joined(separator: ","))
        }

        let csv = "\u{FEFF}" + rows.joined(separator: "\n")

        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
            viewModel.exportSucceeded(fileName: url.lastPathComponent)
        } catch {
            viewModel.exportFailed(error: error)
        }
    }
}
