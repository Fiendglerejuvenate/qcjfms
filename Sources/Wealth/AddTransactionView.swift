import SwiftUI

struct AddTransactionView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var kind = Transaction.Kind.buy
    @State private var token: String
    @State private var amount: Double?
    @State private var usdt: Double?
    @State private var date = Date()

    init(token: String = "") {
        _token = State(initialValue: token)
    }

    private var symbol: String { token.trimmingCharacters(in: .whitespaces).uppercased() }
    private var held: Double { store.holdings.first { $0.token == symbol }?.held ?? 0 }

    private var rate: Double? {
        guard let amount, let usdt, amount > 0, usdt > 0 else { return nil }
        return usdt / amount
    }

    private var valid: Bool {
        !symbol.isEmpty
            && (amount ?? 0) > 0
            && (usdt ?? 0) > 0
            && (kind == .buy || amount! <= held)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Picker("Type", selection: $kind) {
                    ForEach(Transaction.Kind.allCases, id: \.self) { Text($0.label) }
                }
                .pickerStyle(.segmented)
                LabeledContent("Token") {
                    HStack {
                        TextField("Token", text: $token, prompt: Text("BTC"))
                            .labelsHidden()
                            .autocorrectionDisabled()
                        TokenIcon(token: symbol, logo: store.logo(for: symbol), size: 18)
                    }
                }
                TextField("Amount", value: $amount, format: .qty, prompt: Text("0"))
                if kind == .sell {
                    LabeledContent("Available") { Text(held, format: .qty) }
                }
                TextField(kind == .buy ? "USDT spent" : "USDT received", value: $usdt, format: .usdt, prompt: Text("0.00"))
                DatePicker("Date", selection: $date, displayedComponents: .date)
                LabeledContent("Rate") {
                    if let rate {
                        Text("\(rate, format: .price) USDT")
                    } else {
                        Text("—").foregroundStyle(.tertiary)
                    }
                }
            }
            .formStyle(.grouped)
            .monospacedDigit()

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(kind == .buy ? "Add Buy" : "Add Sell") {
                    store.add(Transaction(date: date, kind: kind, token: symbol, amount: amount ?? 0, usdt: usdt ?? 0))
                    dismiss()
                    Task { await store.refreshPrices() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!valid)
            }
            .padding()
        }
        .frame(width: 400)
    }
}
