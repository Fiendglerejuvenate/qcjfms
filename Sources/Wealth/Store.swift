import AppKit
import Observation
import SwiftUI
import UniformTypeIdentifiers

@Observable @MainActor
final class Store {
    static let file = URL.applicationSupportDirectory.appending(path: "Wealth/wealth.json")

    private(set) var transactions: [Transaction] = []
    private(set) var quotes: [String: CoinMarketCap.Quote] = [:]
    private(set) var logos: [String: NSImage] = [:]
    private(set) var logoColors: [String: Color] = [:]
    private(set) var pricesUpdated: Date?
    private(set) var priceError: String?
    var ioError: String?

    var holdings: [Holding] { Holding.compute(transactions, prices: quotes.mapValues(\.price)) }

    func logo(for token: String) -> NSImage? { logos[token] }
    func logoColor(for token: String) -> Color? { logoColors[token] }

    init() {
        guard let data = try? Data(contentsOf: Self.file) else { return }
        do {
            transactions = try Self.decoder.decode([Transaction].self, from: data)
        } catch {
            ioError = "Could not read \(Self.file.path): \(error.localizedDescription)"
        }
    }

    func add(_ transaction: Transaction) {
        var tx = transaction
        tx.token = tx.token.trimmingCharacters(in: .whitespaces).uppercased()
        transactions.append(tx)
        save()
    }

    func remove(_ ids: Set<Transaction.ID>) {
        transactions.removeAll { ids.contains($0.id) }
        save()
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(
                at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Self.encoder.encode(transactions).write(to: Self.file, options: .atomic)
        } catch {
            ioError = "Could not save: \(error.localizedDescription)"
        }
    }

    // MARK: - Backup

    func exportBackup() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "wealth-backup-\(Date.now.formatted(.iso8601.year().month().day())).json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Self.encoder.encode(transactions).write(to: url)
        } catch {
            ioError = "Could not export: \(error.localizedDescription)"
        }
    }

    func importBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.message = "Importing replaces all current transactions."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let imported = try Self.decoder.decode([Transaction].self, from: Data(contentsOf: url))
            let alert = NSAlert()
            alert.messageText = "Replace \(transactions.count) transactions with \(imported.count) from the backup?"
            alert.informativeText = "This cannot be undone."
            alert.addButton(withTitle: "Replace")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            transactions = imported
            save()
        } catch {
            ioError = "Could not import: \(error.localizedDescription)"
        }
    }

    func revealDataFile() {
        NSWorkspace.shared.activateFileViewerSelecting([Self.file])
    }

    // MARK: - Prices

    func refreshPrices() async {
        let key = UserDefaults.standard.string(forKey: "cmcKey") ?? ""
        guard !key.isEmpty else {
            priceError = "Add your CoinMarketCap API key in Settings to see prices."
            return
        }
        let symbols = Set(transactions.map(\.token)).sorted()
        guard !symbols.isEmpty else { return }
        do {
            quotes = try await CoinMarketCap.quotes(for: symbols, key: key)
            pricesUpdated = .now
            priceError = nil
            for (token, quote) in quotes where logos[token] == nil {
                Task { await loadLogo(token, from: quote.logoURL) }
            }
        } catch {
            priceError = error.localizedDescription
        }
    }

    private func loadLogo(_ token: String, from url: URL) async {
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let image = NSImage(data: data) else { return }
        logos[token] = image
        if let color = image.dominantColor { logoColors[token] = Color(nsColor: color) }
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

private extension NSImage {
    /// Most common vivid colour in the image, used to tint chart sectors like the token's brand.
    /// Near-black, near-white and grey pixels are ignored; monochrome logos return nil.
    var dominantColor: NSColor? {
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let side = 32
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }
        var buckets: [Int: (count: Int, r: Int, g: Int, b: Int)] = [:]
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Int(pixels[i]), g = Int(pixels[i + 1]), b = Int(pixels[i + 2]), a = Int(pixels[i + 3])
            guard a > 200 else { continue }
            let hi = max(r, g, b), lo = min(r, g, b)
            guard hi > 40, hi - lo > 40 else { continue }
            let key = (r >> 5) << 6 | (g >> 5) << 3 | (b >> 5)
            var bucket = buckets[key, default: (0, 0, 0, 0)]
            bucket.count += 1; bucket.r += r; bucket.g += g; bucket.b += b
            buckets[key] = bucket
        }
        guard let best = buckets.values.max(by: { $0.count < $1.count }) else { return nil }
        let n = CGFloat(best.count)
        return NSColor(red: CGFloat(best.r) / n / 255, green: CGFloat(best.g) / n / 255, blue: CGFloat(best.b) / n / 255, alpha: 1)
    }
}
