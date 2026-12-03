import Foundation

struct Transaction: Codable, Identifiable, Hashable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        case buy, sell
        var label: String { self == .buy ? "Buy" : "Sell" }
    }

    var id = UUID()
    var date = Date()
    var kind = Kind.buy
    var token = ""
    /// Token quantity bought or sold.
    var amount = 0.0
    /// USDT spent (buy) or received (sell).
    var usdt = 0.0

    var rate: Double? { amount > 0 && usdt > 0 ? usdt / amount : nil }
}

struct Holding: Identifiable, Sendable {
    var id: String { token }
    let token: String
    let held: Double
    /// USDT paid for what is still held (moving-average cost basis).
    let cost: Double
    /// Σ over sells of (USDT received − amount × average cost at that time).
    let realized: Double
    let price: Double?

    var avgBuy: Double { held > 0 ? cost / held : 0 }
    var value: Double? { price.map { $0 * held } }
    var unrealized: Double? { value.map { $0 - cost } }

    static func compute(_ transactions: [Transaction], prices: [String: Double]) -> [Holding] {
        struct Acc { var held = 0.0, cost = 0.0, realized = 0.0 }
        var acc: [String: Acc] = [:]
        for tx in transactions.sorted(by: { $0.date < $1.date }) {
            var a = acc[tx.token, default: Acc()]
            switch tx.kind {
            case .buy:
                a.held += tx.amount
                a.cost += tx.usdt
            case .sell:
                let avg = a.held > 0 ? a.cost / a.held : 0
                a.realized += tx.usdt - tx.amount * avg
                a.cost -= tx.amount * avg
                a.held -= tx.amount
                // ponytail: selling everything leaves float dust (or a sell dated before its buy); snap to zero.
                if a.held < 1e-9 { a.held = 0; a.cost = 0 }
            }
            acc[tx.token] = a
        }
        return acc.map { token, a in
            Holding(token: token, held: a.held, cost: a.cost, realized: a.realized, price: prices[token])
        }
        .sorted { a, b in
            // Biggest positions first; unpriced ones sink below priced and rank by cost.
            let ka = (a.value ?? -1, a.cost), kb = (b.value ?? -1, b.cost)
            return ka == kb ? a.token < b.token : ka > kb
        }
    }

    /// Running net USDT put in (buys add, sells subtract what came back), extended to now.
    static func netInvestedSeries(_ transactions: [Transaction]) -> [(date: Date, total: Double)] {
        var total = 0.0
        var series: [(date: Date, total: Double)] = transactions.sorted { $0.date < $1.date }.map { tx in
            total += tx.kind == .buy ? tx.usdt : -tx.usdt
            return (tx.date, total)
        }
        if let last = series.last, last.date < .now { series.append((.now, last.total)) }
        return series
    }
}

extension FormatStyle where Self == FloatingPointFormatStyle<Double> {
    static var usdt: Self { .number.precision(.fractionLength(2)) }
    static var signedUSDT: Self { .number.precision(.fractionLength(2)).sign(strategy: .always()) }
    /// Rates: small-cap tokens need more decimals than money does.
    static var price: Self { .number.precision(.fractionLength(2...6)) }
    static var qty: Self { .number.precision(.fractionLength(0...8)) }
}
