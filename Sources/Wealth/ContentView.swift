import AppKit
import Charts
import SwiftUI

struct ContentView: View {
    @Environment(Store.self) private var store
    @AppStorage("cmcKey") private var key = ""
    @State private var showingAdd = false
    @State private var selectedTokens = Set<String>()

    var body: some View {
        Group {
            if store.transactions.isEmpty {
                ContentUnavailableView {
                    Label("No holdings yet", systemImage: "chart.line.uptrend.xyaxis")
                } description: {
                    Text("Add your first buy to start tracking.")
                } actions: {
                    Button("Add Buy") { showingAdd = true }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                VSplitView {
                    VStack(spacing: 0) {
                        SummaryView()
                        ChartsRow()
                        HoldingsTable(selection: $selectedTokens)
                        if selectedTokens.isEmpty {
                            Text("Select a position to see its history")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .padding(.vertical, 6)
                        }
                    }
                    .frame(minHeight: 380)
                    let tokens = selectedTokens.filter { t in store.holdings.contains { $0.token == t } }
                    if !tokens.isEmpty {
                        TransactionsTable(tokens: tokens) { selectedTokens = [] }
                            .frame(minHeight: 160)
                    }
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add", systemImage: "plus") { showingAdd = true }
                    .keyboardShortcut("n")
                    .help("Add transaction (⌘N)")
            }
            ToolbarItem {
                Button("Refresh Prices", systemImage: "arrow.clockwise") {
                    Task { await store.refreshPrices() }
                }
                .keyboardShortcut("r")
                .help("Refresh prices (⌘R)")
            }
        }
        .onExitCommand { selectedTokens = [] }
        .onCommand(#selector(NSResponder.selectAll(_:))) { selectedTokens = Set(store.holdings.map(\.id)) }
        .sheet(isPresented: $showingAdd) {
            AddTransactionView(token: selectedTokens.count == 1 ? selectedTokens.first! : "")
        }
        .task { await store.refreshPrices() }
        .onChange(of: key) { Task { await store.refreshPrices() } }
        .alert(
            "Something went wrong",
            isPresented: Binding(get: { store.ioError != nil }, set: { if !$0 { store.ioError = nil } })
        ) {
            Button("OK") {}
        } message: {
            Text(store.ioError ?? "")
        }
    }
}

struct SummaryView: View {
    @Environment(Store.self) private var store
    @Environment(\.openSettings) private var openSettings
    @AppStorage("cmcKey") private var key = ""

    var body: some View {
        let holdings = store.holdings
        let priced = holdings.filter { $0.price != nil }
        let value = priced.compactMap(\.value).reduce(0, +)
        let cost = holdings.map(\.cost).reduce(0, +)
        let pricedCost = priced.map(\.cost).reduce(0, +)
        let unrealized = value - pricedCost
        let realized = holdings.map(\.realized).reduce(0, +)
        let unpriced = holdings.count - priced.count

        HStack(alignment: .firstTextBaseline, spacing: 36) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Total value").font(.callout).foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if priced.isEmpty {
                        Text("—").foregroundStyle(.tertiary)
                    } else {
                        Text(value, format: .usdt).contentTransition(.numericText())
                    }
                    Text("USDT").font(.title3).foregroundStyle(.secondary)
                }
                .font(.system(.largeTitle, design: .rounded, weight: .semibold))
            }
            Stat("Cost", cost, format: .usdt)
            Stat("Unrealized", unrealized, format: .signedUSDT, percentOf: pricedCost, colored: true)
            Stat("Realized", realized, format: .signedUSDT, colored: true)
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                if let error = store.priceError {
                    Text(error).foregroundStyle(.red).multilineTextAlignment(.trailing)
                    if key.isEmpty {
                        Button("Open Settings…") { openSettings() }.controlSize(.small)
                    }
                } else if let date = store.pricesUpdated {
                    Text("Prices as of \(date, format: .dateTime.hour().minute())").foregroundStyle(.secondary)
                    if unpriced > 0 {
                        Text("^[\(unpriced) token](inflect: true) without a price").foregroundStyle(.secondary)
                    }
                }
            }
            .font(.caption)
            .frame(maxWidth: 260)
        }
        .monospacedDigit()
        .padding()
        .animation(.default, value: value)
    }
}

private struct Stat: View {
    let title: String
    let value: Double
    let format: FloatingPointFormatStyle<Double>
    var percentOf: Double? = nil
    var colored = false

    init(_ title: String, _ value: Double, format: FloatingPointFormatStyle<Double>, percentOf: Double? = nil, colored: Bool = false) {
        self.title = title
        self.value = value
        self.format = format
        self.percentOf = percentOf
        self.colored = colored
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.callout).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value, format: format)
                if let base = percentOf, base > 0 {
                    Text(value / base, format: .percent.precision(.fractionLength(1)).sign(strategy: .always()))
                        .font(.callout)
                }
            }
            .font(.title2)
            .foregroundStyle(colored ? (value >= 0 ? .green : .red) : .primary)
        }
    }
}

struct ChartsRow: View {
    @Environment(Store.self) private var store

    var body: some View {
        HStack(spacing: 16) {
            GroupBox("Allocation") {
                AllocationChart(positions: store.holdings.filter { $0.held > 0 }).padding(4)
            }
            GroupBox("Net invested") {
                InvestedChart(series: Holding.netInvestedSeries(store.transactions)).padding(4)
            }
        }
        .frame(height: 170)
        .padding(.horizontal)
        .padding(.bottom, 12)
    }
}

private struct AllocationChart: View {
    @Environment(Store.self) private var store
    let positions: [Holding]
    @State private var selectedAngle: Double?
    @State private var hoveredToken: String?

    private static let palette: [Color] = [.blue, .green, .orange, .purple, .red, .teal, .pink, .yellow, .indigo, .mint, .brown, .cyan]
    private var colors: [Color] {
        positions.enumerated().map { i, h in store.logoColor(for: h.token) ?? Self.palette[i % Self.palette.count] }
    }

    // ponytail: unpriced tokens fall back to cost so the chart never goes empty.
    private func share(_ h: Holding) -> Double { h.value ?? h.cost }
    private var total: Double { positions.map(share).reduce(0, +) }

    /// Legend hover wins; otherwise sectors are laid out in array order, so walk cumulative shares.
    private var selected: Holding? {
        if let hoveredToken { return positions.first { $0.token == hoveredToken } }
        guard let angle = selectedAngle else { return nil }
        var end = 0.0
        return positions.first { end += share($0); return angle <= end }
    }

    private func dimmed(_ h: Holding) -> Bool { selected != nil && selected?.id != h.id }

    var body: some View {
        HStack(spacing: 12) {
            Chart(positions) { h in
                SectorMark(
                    angle: .value("Share", share(h)),
                    innerRadius: .ratio(0.62),
                    outerRadius: .ratio(dimmed(h) ? 0.92 : 1),
                    angularInset: 1.5
                )
                .cornerRadius(3)
                .foregroundStyle(by: .value("Token", h.token))
                .opacity(dimmed(h) ? 0.4 : 1)
            }
            .chartForegroundStyleScale(domain: positions.map(\.token), range: colors)
            .chartAngleSelection(value: $selectedAngle)
            .chartLegend(.hidden)
            .chartBackground { proxy in
                GeometryReader { geo in
                    if let plot = proxy.plotFrame {
                        let frame = geo[plot]
                        VStack(spacing: 1) {
                            if let h = selected {
                                Text(h.token).font(.headline)
                                Text(share(h) / total, format: .percent.precision(.fractionLength(1)))
                                    .font(.caption).foregroundStyle(.secondary)
                                Text(share(h), format: .usdt)
                                    .font(.caption2).foregroundStyle(.secondary)
                            } else {
                                Text("^[\(positions.count) token](inflect: true)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .monospacedDigit()
                        .position(x: frame.midX, y: frame.midY)
                    }
                }
            }
            if positions.count > 6 {
                ScrollView(.vertical) { legend }.scrollIndicators(.hidden)
                    .fixedSize(horizontal: true, vertical: false)
            } else {
                legend
            }
        }
        .animation(.snappy(duration: 0.15), value: selected?.id)
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(positions) { h in
                HStack(spacing: 6) {
                    TokenIcon(token: h.token, logo: store.logo(for: h.token), size: 18)
                    Text(h.token)
                }
                .opacity(dimmed(h) ? 0.5 : 1)
                .onHover { hoveredToken = $0 ? h.token : nil }
            }
        }
        .padding(.trailing, 8)
    }
}

private struct InvestedChart: View {
    let series: [(date: Date, total: Double)]
    @State private var selectedDate: Date?

    var body: some View {
        Chart {
            ForEach(series.indices, id: \.self) { i in
                AreaMark(x: .value("Date", series[i].date), y: .value("USDT", series[i].total))
                    .interpolationMethod(.stepEnd)
                    .foregroundStyle(.linearGradient(
                        colors: [Color.accentColor.opacity(0.35), Color.accentColor.opacity(0.02)],
                        startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Date", series[i].date), y: .value("USDT", series[i].total))
                    .interpolationMethod(.stepEnd)
                    .foregroundStyle(Color.accentColor)
            }
            if let selectedDate, let point = series.last(where: { $0.date <= selectedDate }) {
                RuleMark(x: .value("Date", selectedDate))
                    .foregroundStyle(.secondary.opacity(0.5))
                    .annotation(
                        position: .top, alignment: .center,
                        overflowResolution: .init(x: .fit(to: .chart), y: .disabled)
                    ) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(selectedDate, format: .dateTime.day().month().year()).foregroundStyle(.secondary)
                            Text("\(point.total, format: .usdt) USDT")
                        }
                        .font(.caption)
                        .monospacedDigit()
                        .padding(6)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
                    }
                PointMark(x: .value("Date", selectedDate), y: .value("USDT", point.total))
                    .foregroundStyle(Color.accentColor)
                    .symbolSize(40)
            }
        }
        .chartXSelection(value: $selectedDate)
        .chartYScale(domain: .automatic(includesZero: true))
        .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) }
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
    }
}

struct HoldingsTable: View {
    @Environment(Store.self) private var store
    @Binding var selection: Set<String>

    var body: some View {
        Table(store.holdings, selection: $selection) {
            TableColumn("Token") { TokenLabel(token: $0.token, logo: store.logo(for: $0.token)) }.width(min: 80, ideal: 100)
            TableColumn("Held") { Num($0.held, .qty) }
            TableColumn("Avg buy") { Num($0.avgBuy, .price) }
            TableColumn("Price") { Num($0.price, .price) }
            TableColumn("Value") { Num($0.value, .usdt) }
            TableColumn("Unrealized") { Num($0.unrealized, .signedUSDT, colored: true) }
            TableColumn("Realized") { Num($0.realized, .signedUSDT, colored: true) }
        }
    }
}

struct TransactionsTable: View {
    @Environment(Store.self) private var store
    let tokens: Set<String>
    let onClose: () -> Void
    @State private var selection = Set<Transaction.ID>()
    @State private var pendingDelete = Set<Transaction.ID>()

    var body: some View {
        let rows = store.transactions.filter { tokens.contains($0.token) }.sorted { $0.date > $1.date }
        let sorted = tokens.sorted()
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if sorted.count == 1 {
                    TokenLabel(token: sorted[0], logo: store.logo(for: sorted[0]), size: 18).font(.headline)
                } else {
                    HStack(spacing: 2) {
                        ForEach(sorted, id: \.self) { TokenIcon(token: $0, logo: store.logo(for: $0), size: 18) }
                    }
                    Text("^[\(sorted.count) position](inflect: true)").font(.headline)
                }
                Text("^[\(rows.count) transaction](inflect: true)").foregroundStyle(.secondary)
                Spacer()
                Button("Hide history", systemImage: "xmark.circle.fill", action: onClose)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Hide history (Esc)")
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            Table(rows, selection: $selection) {
                TableColumn("Date") { Text($0.date, format: .dateTime.year().month().day()) }.width(min: 90, ideal: 110)
                TableColumn("Type") { Text($0.kind.label).foregroundStyle($0.kind == .sell ? .orange : .primary) }.width(50)
                TableColumn("Token") { TokenLabel(token: $0.token, logo: store.logo(for: $0.token), size: 16) }.width(min: 80, ideal: 100)
                TableColumn("Amount") { Num($0.amount, .qty) }
                TableColumn("USDT") { Num($0.usdt, .usdt) }
                TableColumn("Rate") { Num($0.rate, .price) }
            }
        }
        .onDeleteCommand { pendingDelete = selection }
        .contextMenu(forSelectionType: Transaction.ID.self) { ids in
            Button("Delete", role: .destructive) { pendingDelete = ids }
        }
        .confirmationDialog(
            "Delete ^[\(pendingDelete.count) transaction](inflect: true)?",
            isPresented: Binding(get: { !pendingDelete.isEmpty }, set: { if !$0 { pendingDelete = [] } })
        ) {
            Button("Delete", role: .destructive) {
                store.remove(pendingDelete)
                selection.subtract(pendingDelete)
            }
        }
    }
}

/// Coin logo from CoinMarketCap when the token has been priced; otherwise a two-letter badge.
/// Takes the image rather than reading the store: macOS Table cells don't receive environment objects.
struct TokenIcon: View {
    let token: String
    let logo: NSImage?
    var size: CGFloat = 20

    var body: some View {
        Group {
            if let logo {
                Image(nsImage: logo).resizable()
            } else {
                Circle()
                    .fill(.quaternary)
                    .overlay {
                        Text(token.prefix(2))
                            .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

struct TokenLabel: View {
    let token: String
    let logo: NSImage?
    var size: CGFloat = 20

    var body: some View {
        HStack(spacing: 6) {
            TokenIcon(token: token, logo: logo, size: size)
            Text(token)
        }
    }
}

/// Right-aligned numeric cell; nil renders as a dash.
struct Num<F: FormatStyle>: View where F.FormatInput == Double, F.FormatOutput == String {
    let value: Double?
    let format: F
    var colored = false

    init(_ value: Double?, _ format: F, colored: Bool = false) {
        self.value = value
        self.format = format
        self.colored = colored
    }

    var body: some View {
        Group {
            if let value {
                Text(value, format: format)
                    .foregroundStyle(colored ? (value >= 0 ? .green : .red) : .primary)
            } else {
                Text("—").foregroundStyle(.tertiary)
            }
        }
        .monospacedDigit()
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
