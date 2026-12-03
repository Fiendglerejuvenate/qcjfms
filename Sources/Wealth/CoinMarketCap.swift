import Foundation

enum CoinMarketCap {
    struct Quote: Sendable {
        let id: Int
        let price: Double
        /// CMC's public logo CDN needs no API key, only the coin id.
        var logoURL: URL { URL(string: "https://s2.coinmarketcap.com/static/img/coins/64x64/\(id).png")! }
    }

    struct APIError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private struct Response: Decodable {
        struct Status: Decodable { let error_message: String? }
        struct Coin: Decodable {
            struct Price: Decodable { let price: Double? }
            let id: Int
            let quote: [String: Price]
        }
        let status: Status
        let data: [String: [Coin]]?
    }

    /// Latest USDT quote per symbol. Symbols CMC doesn't know are omitted.
    static func quotes(for symbols: [String], key: String) async throws -> [String: Quote] {
        var components = URLComponents(string: "https://pro-api.coinmarketcap.com/v2/cryptocurrency/quotes/latest")!
        components.queryItems = [
            .init(name: "symbol", value: symbols.joined(separator: ",")),
            .init(name: "convert", value: "USDT"),
            .init(name: "skip_invalid", value: "true"),
        ]
        var request = URLRequest(url: components.url!)
        request.setValue(key, forHTTPHeaderField: "X-CMC_PRO_API_KEY")
        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(Response.self, from: data)
        if let message = response.status.error_message, !message.isEmpty {
            throw APIError(message: message)
        }
        var result: [String: Quote] = [:]
        for (symbol, coins) in response.data ?? [:] {
            // ponytail: several coins can share a symbol; CMC lists the top-ranked one first.
            if let coin = coins.first, let price = coin.quote["USDT"]?.price {
                result[symbol] = Quote(id: coin.id, price: price)
            }
        }
        return result
    }
}
