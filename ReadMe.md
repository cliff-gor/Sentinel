# Sentinel

<p align="center">
    <a href="https://swiftpackageindex.com/cliff-gor/Sentinel">
        <img src="https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fcliff-gor%2FSentinel%2Fbadge%3Ftype%3Dswift-versions&style=flat" alt="Swift Package Index Versions">
    </a>
    <a href="https://swiftpackageindex.com/cliff-gor/Sentinel">
        <img src="https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fcliff-gor%2FSentinel%2Fbadge%3Ftype%3Dplatforms&style=flat" alt="Swift Package Index Platforms">
    </a>
    <a href="https://github.com/cliff-gor/Sentinel/releases">
        <img src="https://img.shields.io/github/v/release/cliff-gor/Sentinel?color=blue&style=flat" alt="Latest Release">
    </a>
</p>

**Sentinel** lets you see every network request your iOS app makes, right on the phone, and pretend your server is broken with one switch, so you can check that your app copes. It is a small Swift Package with no dependencies.

<p align="center">
  <img src="docs/images/1-your-app.png" width="200" alt="A demo app showing a list of coffee orders">
  &nbsp;
  <img src="docs/images/2-network-log.png" width="200" alt="Sentinel's network log listing GET and POST requests with status codes 200, 201 and 404">
  &nbsp;
  <img src="docs/images/3-chaos-error-screen.png" width="200" alt="The demo app showing its error screen because Chaos Mode is on">
  &nbsp;
  <img src="docs/images/4-chaos-network-log.png" width="200" alt="Sentinel's network log with Chaos Mode switched on and a request marked CHAOS returning 503">
</p>
<p align="center"><sub>Your app · Sentinel's network log · Chaos Mode on: your error screen · the simulated 503 in the log</sub></p>

---

## What is Sentinel, in plain words?

Most apps talk to a server: they load a list of orders, sign the user in, or send a payment. Each of those conversations is a **network request**, and the server answers with a **status code**: `200` means "OK", `404` means "not found", `500` or `503` mean "the server has a problem".

Two things are hard when you build an app like that:

1. **You can't see the requests.** When a screen stays empty, is it your code, or did the server answer with an error? Normally you would need extra tools on your Mac to find out.
2. **You can't easily test failures.** Your app should show a friendly message when the server is down or the phone is offline. But your test server almost never fails on demand, so that error screen rarely gets tested, and users are the ones who find the bugs.

Sentinel fixes both:

| | What it does | How it helps you |
|---|---|---|
| 🔍 **Network log** | A ready-made screen that lists every request your app makes: method (`GET`, `POST`…), address, status code, time, and errors. | Open it on your phone or simulator and see immediately what your app asked for and what the server said. Testers can use it too, no Mac needed. |
| 💥 **Chaos Mode** | A switch that makes every request fail on purpose, with the failure you choose: server down (`503`), offline, timeout, `401`, and more. | Check your error screens, retry buttons and loading states in seconds, without touching the real server. |
| 🔒 **Safe by default** | Works only in Debug builds, hides passwords and tokens in the log, and keeps memory use small. | You can leave it in your project without it ever reaching App Store users. |

---

## Requirements

- An app that targets **iOS 16+** (or macOS 13+)
- **Xcode 16** or newer (Swift 6)
- Your networking code uses `URLSession`'s `data(for:)` method, the most common way to make requests in Swift. If you use a third-party library such as Alamofire, see [the FAQ](#frequently-asked-questions).

---

## How to use it: step by step

This takes about five minutes. Each step says what to do, then why.

### Step 1: Add Sentinel to your project

1. Open your app in Xcode.
2. In the menu bar, choose **File › Add Package Dependencies…**
3. Paste this address into the search box at the top right:
   ```
   https://github.com/cliff-gor/Sentinel.git
   ```
4. Leave **Dependency Rule** at "Up to Next Major Version" and click **Add Package**.
5. In the next window, make sure your app target is selected next to **Sentinel**, then click **Add Package** again.

Xcode downloads Sentinel and you can now write `import Sentinel` in any Swift file.

<details>
<summary>Using a <code>Package.swift</code> file instead of an Xcode project?</summary>

```swift
dependencies: [
    .package(url: "https://github.com/cliff-gor/Sentinel.git", from: "2.0.0")
],
targets: [
    .target(name: "YourApp", dependencies: ["Sentinel"])
]
```
</details>

### Step 2: Send your requests through Sentinel

Find the place where your app makes requests. It usually looks like `URLSession.shared.data(for: request)`. Replace `URLSession.shared` with `Sentinel.network`:

```swift
import Foundation
import Sentinel

final class OrderService {
    // Before:  let session = URLSession.shared
    let session: NetworkEngine = Sentinel.network

    func fetchOrders() async throws -> [Order] {
        let request = URLRequest(url: URL(string: "https://api.example.com/v1/orders")!)

        // Exactly the same call as before. Sentinel records it, then passes it on to URLSession.
        let (data, _) = try await session.data(for: request)
        return try JSONDecoder().decode([Order].self, from: data)
    }
}
```

**Why this works:** `Sentinel.network` behaves exactly like `URLSession`. It hands your request to `URLSession`, waits for the answer, writes both into the log, and gives you the answer back. Nothing else in your code changes.

> **Tip:** declaring the property as `NetworkEngine` (a protocol) rather than a concrete type means you can also pass in a fake engine in your unit tests. See [Testing](#testing).

### Step 3: Add a button that opens the network log

Sentinel comes with the screen shown above, called `SentinelListView`. Show it from anywhere, for example a toolbar button:

```swift
import SwiftUI
import Sentinel

struct HomeView: View {
    @State private var showNetworkLog = false

    var body: some View {
        NavigationStack {
            OrdersList()
                .toolbar {
                    #if DEBUG
                    Button("Network log", systemImage: "ladybug") {
                        showNetworkLog = true
                    }
                    #endif
                }
                .sheet(isPresented: $showNetworkLog) {
                    SentinelListView()
                }
        }
    }
}
```

The `#if DEBUG` lines hide the button in App Store builds. Prefer something hidden? Open the sheet from a long press, a triple tap, or a shake gesture instead.

### Step 4: Run your app and look

Run the app (**⌘R**), use it for a moment, then tap the ladybug. Each row is one request:

- **Blue badge:** the method. `GET` reads data, `POST` sends data.
- **Number on the right:** the status code. Green is success (`2xx`), orange is a redirect (`3xx`), red is an error (`4xx`/`5xx`). A spinner means the answer hasn't arrived yet; **ERROR** means there was no answer at all (for example, offline).
- **Address and time** underneath.

Tap **Clear** to empty the list.

### Step 5: Break things on purpose with Chaos Mode

Flip the **Chaos Mode** switch in the network log, close it, and use your app again. Every request now fails with `503 Service Unavailable` without reaching your server, and is marked **CHAOS** in the log. That's the third and fourth screenshot at the top: the demo app shows its "Couldn't load your orders" screen, and the log shows why.

Things worth checking while Chaos Mode is on:
- Does every screen show a clear message instead of staying blank or spinning forever?
- Does **Try Again** or pull-to-refresh work once you switch Chaos Mode off?
- Does the app avoid crashing, logging the user out, or losing what they typed?

Switch Chaos Mode off and everything goes back to normal immediately. To simulate something other than a `503` (offline, timeout, expired login…), see [Chaos Mode](#chaos-mode) below.

### Try it without writing any code

The [`Examples/SentinelDemo`](Examples/SentinelDemo) folder holds the small coffee-order app from the screenshots. It runs offline with a pretend server, so you can explore Sentinel in a couple of minutes. Setup steps are in [its README](Examples/SentinelDemo/README.md).

---

## Frequently asked questions

**Will this end up in my App Store app?**
The package is compiled in, but Sentinel switches itself **off** in Release builds: requests go straight to `URLSession`, nothing is recorded, and Chaos Mode can't fire. Wrap your button in `#if DEBUG` (as in Step 3) so users never see it either. To use Sentinel in a TestFlight or staging build, see [Privacy & Release Builds](#privacy--release-builds).

**Does it slow my app down?**
No noticeably. It adds a quick bookkeeping step to each request and keeps at most 500 entries in memory.

**Are passwords and tokens visible in the log?**
No. Headers such as `Authorization` and `Cookie` are stored as `<redacted>`. Your server still receives the real values.

**Does Chaos Mode affect my real server or other users?**
No. Requests are stopped inside your app, on your device. Your server never sees them.

**I use Alamofire / Moya / my own API client. Can I use Sentinel?**
Sentinel wraps anything that conforms to its one-method `NetworkEngine` protocol (`data(for:) async throws -> (Data, URLResponse)`). If your client can send a `URLRequest` that way, write a small adapter that conforms to `NetworkEngine` and wrap it: `SentinelInterceptor(innerEngine: YourAdapter(), inspector: Sentinel.inspector)`.

**Nothing shows up in the log.**
Check that the request really goes through `Sentinel.network` and not `URLSession.shared`, and that you're running a Debug build (or have called `Sentinel.configure` with `isEnabled: true`).

---

## Chaos Mode

While Chaos Mode is on, every intercepted request skips the network and returns the configured outcome instead. Turn it on from the debug screen or in code:

```swift
await Sentinel.enableChaosMode(true)           // active for the very next request
await Sentinel.setChaosConfiguration(.offline) // choose what to simulate
```

| Preset | Result |
|---|---|
| `.serviceUnavailable` (default) | HTTP `503` response |
| `.internalServerError` | HTTP `500` response |
| `.gatewayTimeout` | HTTP `504` response |
| `.paymentRequired` | HTTP `402` response |
| `.unauthorized` | HTTP `401` response |
| `.offline` | throws `URLError(.notConnectedToInternet)` |
| `.timeout` | waits 10 s, then throws `URLError(.timedOut)` |

Or build your own:

```swift
await Sentinel.setChaosConfiguration(ChaosConfiguration(
    outcome: .httpResponse(statusCode: 429, body: Data(#"{"error":"rate_limited"}"#.utf8)),
    latency: .seconds(2)
))
```

HTTP outcomes arrive exactly as a real server error would: no error is thrown and you get an `HTTPURLResponse`, which carries an `X-Sentinel-Chaos: true` header. Transport outcomes throw a `URLError`, just as `URLSession` does.

---

## Privacy & Release Builds

Sentinel captures request and response data, so it is careful by default:

- **Off in release builds.** `SentinelConfiguration.isEnabled` defaults to `true` only when the package is compiled with `DEBUG`. When disabled, the interceptor is a pure pass-through: nothing is logged and Chaos Mode never fires.
- **Credentials are redacted** before they are stored: `Authorization`, `Proxy-Authorization`, `Cookie`, `Set-Cookie`, `X-API-Key` and `X-Auth-Token`. Your app still receives the original, unmodified request and response.
- **Bounded memory:** at most 500 transactions are kept, oldest dropped first.

To enable Sentinel in a release-configured Staging build, or to change these limits:

```swift
await Sentinel.configure(SentinelConfiguration(
    isEnabled: true,
    maxTransactions: 200,
    capturesResponseBodies: false,
    redactedHeaderFields: SentinelConfiguration.defaultRedactedHeaderFields.union(["X-Session-Id"])
))
```

---

## Architecture

- **`NetworkEngine` protocol:** dependency inversion; `URLSession` conforms out of the box.
- **`SentinelInterceptor`:** wraps any `NetworkEngine`, records each transaction (including failures) and applies Chaos Mode.
- **`SentinelInspector` actor:** thread-safe storage without locks or dispatch queues. `transactionStream` gives every listener its own `AsyncStream`, buffering only the latest snapshot.
- **`SentinelListView` / `SentinelViewModel`:** SwiftUI UI that subscribes to the stream and releases it when dismissed.

---

## Testing

Sentinel is unit-tested with Swift Testing:

```sh
swift test
```

or open `Package.swift` in Xcode and press **⌘U**.

In your own tests, create a `SentinelInspector` and wrap a stub engine, so nothing hits a live server:

```swift
struct StubEngine: NetworkEngine {
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        (Data(), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
}

let inspector = SentinelInspector(configuration: SentinelConfiguration(isEnabled: true))
let engine = SentinelInterceptor(innerEngine: StubEngine(), inspector: inspector)
```

---

## Versioning & releases

Sentinel follows [Semantic Versioning](https://semver.org). Releases are automatic: on every push to `main`, once the build and tests pass, CI reads the commit messages since the last release ([Conventional Commits](https://www.conventionalcommits.org)) and publishes a new tag and GitHub Release with notes:

| Commit message | Release |
|---|---|
| `feat!: …`, or a `BREAKING CHANGE: …` line in the body | major (`2.0.0` → `3.0.0`) |
| `feat: …` | minor (`2.0.0` → `2.1.0`) |
| `fix: …`, `perf: …` | patch (`2.0.0` → `2.0.1`) |
| `docs:`, `chore:`, `test:`, `ci:`, `refactor:`, `style:` | no release on their own |

Preview the next release locally with `bash .github/scripts/release.sh --dry-run`.

---

## Migrating from 1.x

- `Sentinel.enableChaosMode(_:)` is now `async`; the synchronous form is deprecated because it could apply after your next request.
- Chaos Mode returns a configurable outcome (default HTTP `503`) instead of throwing `NSError(domain: "Sentinel.Sendy.Chaos", code: 402)`. Use `.paymentRequired` for a 402.
- Sentinel is disabled in release builds unless you call `Sentinel.configure(_:)`.
- `SentinelViewModel.transactions` and `isChaosModeEnabled` are now read-only; use `setChaosMode(_:)` / `toggleChaosMode()`.
- Requires Swift 6.0 (Xcode 16).
