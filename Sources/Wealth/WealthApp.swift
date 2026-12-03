import SwiftUI

@main
struct WealthApp: App {
    @State private var store = Store()

    var body: some Scene {
        Window("Wealth", id: "main") {
            ContentView()
                .environment(store)
        }
        .defaultSize(width: 920, height: 760)
        .commands {
            CommandGroup(replacing: .importExport) {
                Button("Export Backup…") { store.exportBackup() }
                Button("Import Backup…") { store.importBackup() }
                Divider()
                Button("Show Data File in Finder") { store.revealDataFile() }
            }
        }

        Settings {
            SettingsView()
        }
    }
}

struct SettingsView: View {
    @AppStorage("cmcKey") private var key = ""

    var body: some View {
        Form {
            SecureField("CoinMarketCap API key", text: $key)
            Link("Get a free key at coinmarketcap.com/api", destination: URL(string: "https://coinmarketcap.com/api/")!)
                .font(.callout)
        }
        .formStyle(.grouped)
        .frame(width: 460)
    }
}
