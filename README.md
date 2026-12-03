> 📡 **free trading signals — daily picks** · [open →](https://194-242-56-10.sslip.io/m/gh)

# Wealth

[![CI](https://github.com/Muvon/wealth/actions/workflows/ci.yml/badge.svg)](https://github.com/Muvon/wealth/actions/workflows/ci.yml)
[![License](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

A small native macOS app for tracking a crypto portfolio. Record what you buy and sell in USDT, and Wealth shows your holdings, average cost, unrealized and realized profit, and allocation, with live prices from CoinMarketCap.

Everything is kept in a single JSON file on your Mac. No accounts, no sync, no telemetry.

<img src="assets/screenshot.png" width="880" alt="Wealth main window: portfolio summary, allocation and net-invested charts, holdings table">

## Features

- **Buys and sells** — token, amount, USDT spent or received, date
- **Holdings** — held amount, average buy price, current price, value, unrealized and realized profit per token
- **Moving-average cost** — sells are valued at the average price paid up to that date, so realized profit stays correct even when you buy again after selling
- **Charts** — allocation donut and net-invested-over-time chart, both hoverable
- **Token logos and brand colours** — fetched from CoinMarketCap once a token has a price
- **History per position** — select one or more positions (shift- or ⌘-click; ⌘A for all) to see their transactions; Esc hides them
- **Backup** — File → Export Backup / Import Backup, or open the data file in Finder

## Requirements

- macOS 14.0 or later
- Xcode 16 or later to build

## Build from source

```bash
git clone https://github.com/Muvon/wealth.git
cd wealth
./build.sh --dev     # debug build, ad-hoc signed → dist/Wealth.app
swift test           # run tests
./build.sh           # release build, Developer ID signed, DMG
```

`build.sh` signs with Muvon's Developer ID. To ship your own build, change `SIGN_IDENTITY` at the top of the script, or use `--dev` for a local ad-hoc build.

## Prices

Wealth uses the CoinMarketCap API, which needs a free key from [coinmarketcap.com/api](https://coinmarketcap.com/api/). Paste it into Settings (⌘,). Prices refresh on launch, after adding a transaction, and with ⌘R. Without a key the app still works, but shows no prices, values, or logos.

## Data and backup

Transactions live in `~/Library/Application Support/Wealth/wealth.json`, pretty-printed with ISO dates:

```json
[
  {
    "amount" : 0.25,
    "date" : "2026-05-02T10:00:00Z",
    "id" : "…",
    "kind" : "buy",
    "token" : "BTC",
    "usdt" : 24000
  }
]
```

`kind` is `buy` or `sell`; `usdt` is what you spent or received. Back it up with File → Export Backup, or copy the file. Import replaces all current transactions after confirmation.

## License

Apache License 2.0. See [LICENSE](LICENSE).

## Contributing

Issues and pull requests are welcome. Keep changes small and add a test when it makes sense.

---

### 📡 Follow

free trading signals — daily picks → https://194-242-56-10.sslip.io/m/gh
