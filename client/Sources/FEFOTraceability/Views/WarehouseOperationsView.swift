import SwiftUI

struct WarehouseOperationsView: View {
    @State private var selectedOperation = 0

    var body: some View {
        VStack(spacing: 16) {
            Text("Складские операции")
                .font(.title2.bold())
                .frame(maxWidth: .infinity, alignment: .leading)

            Picker("Операция", selection: $selectedOperation) {
                Text("Отгрузка").tag(0)
                Text("Приёмка").tag(1)
                Text("Списание").tag(2)
            }
            .pickerStyle(.segmented)

            Group {
                switch selectedOperation {
                case 0:
                    ShipmentView()
                case 1:
                    ReceivingView()
                default:
                    WriteOffView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(20)
    }
}
