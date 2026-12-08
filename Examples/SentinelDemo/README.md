# Sentinel Demo

A tiny coffee-order app that shows Sentinel in action. It talks to a pretend server built into the app (`DemoBackend.swift`), so it works offline and needs no accounts or API keys.

| File | What it shows |
|---|---|
| `SentinelDemoApp.swift` | **Step 2** of the main README: the networking code gets a Sentinel-wrapped engine. |
| `OrdersView.swift` | **Step 3**: the ladybug button that opens `SentinelListView`, and an error screen to try Chaos Mode on. |
| `OrderStore.swift` | Ordinary networking code. It only knows about `NetworkEngine`, nothing Sentinel-specific. |
| `DemoBackend.swift` | The pretend server. In a real app you'd use `Sentinel.network`, which wraps `URLSession`. |

## Run it (about 2 minutes)

1. Clone or download this repository.
2. In Xcode choose **File › New › Project… › iOS › App**. Name it `SentinelDemo`, set **Interface** to SwiftUI, and save it anywhere.
3. Choose **File › Add Package Dependencies… › Add Local…** and select the cloned `Sentinel` folder. Add the **Sentinel** library to the `SentinelDemo` target.
4. In the Project navigator, delete the `ContentView.swift` and `SentinelDemoApp.swift` files Xcode generated (**Move to Trash**).
5. Drag the four `.swift` files from this folder into the project. Tick **Copy items if needed** and the `SentinelDemo` target.
6. Pick an iPhone simulator (or your own iPhone) and press **⌘R**.

## Things to try

1. Tap the **ladybug** (top left). You'll see the requests the app made on launch: orders (`200`), profile (`200`) and promotions (`404`).
2. Close the log and tap **+** to place an order. Open the log again: there's a new `POST` with status `201`.
3. In the log, switch **Chaos Mode** on. Close it and pull down on the orders list to refresh. The app shows its "Couldn't load your orders" screen, and the log shows the request marked **CHAOS** with a `503`.
4. Switch Chaos Mode off and tap **Try Again**. The orders come back.
