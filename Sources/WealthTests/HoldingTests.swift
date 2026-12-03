import Foundation
import Testing
@testable import Wealth

private func tx(_ kind: Transaction.Kind, _ token: String, _ amount: Double, _ usdt: Double, day: Int) -> Transaction {
    Transaction(date: Date(timeIntervalSince1970: Double(day) * 86_400), kind: kind, token: token, amount: amount, usdt: usdt)
}

@Test func movingAverageCostAndRealizedProfit() {
    let txs = [
        tx(.buy, "BTC", 1, 100, day: 1),
        tx(.buy, "BTC", 1, 300, day: 2),     // avg 200
        tx(.sell, "BTC", 0.5, 150, day: 3),  // realized 150 - 100 = 50; held 1.5, cost 300
        tx(.buy, "BTC", 0.5, 500, day: 4),   // held 2, cost 800, avg 400
        tx(.buy, "ETH", 10, 50, day: 1),
        tx(.sell, "ETH", 10, 80, day: 5),    // fully sold: realized 30, held 0
        tx(.buy, "SOL", 2, 40, day: 6),
        tx(.sell, "SOL", 1, 30, day: 0),     // dated before its buy: nothing to average, snaps sane
    ]
    let holdings = Holding.compute(txs, prices: ["BTC": 450, "SOL": 25])
    let by = Dictionary(uniqueKeysWithValues: holdings.map { ($0.token, $0) })

    #expect(holdings.map(\.token) == ["BTC", "SOL", "ETH"])
    #expect(by["BTC"]!.held == 2)
    #expect(by["BTC"]!.avgBuy == 400)
    #expect(by["BTC"]!.realized == 50)
    #expect(by["BTC"]!.value == 900)
    #expect(by["BTC"]!.unrealized == 100)
    #expect(by["ETH"]!.held == 0)
    #expect(by["ETH"]!.realized == 30)
    #expect(by["ETH"]!.price == nil && by["ETH"]!.unrealized == nil)
    #expect(by["SOL"]!.held == 2 && by["SOL"]!.realized == 30)
}

@Test func netInvestedSeriesRunsForwardToNow() {
    let series = Holding.netInvestedSeries([tx(.sell, "BTC", 1, 40, day: 2), tx(.buy, "BTC", 1, 100, day: 1)])
    #expect(series.map(\.total) == [100, 60, 60])
    #expect(series.last!.date > series[1].date)
}
