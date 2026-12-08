# MetaRouter iOS SDK

[![Swift Package Manager](https://img.shields.io/badge/SPM-compatible-brightgreen.svg)](https://swift.org/package-manager/)
[![Platform](https://img.shields.io/badge/platform-iOS%20%7C%20macOS-lightgrey.svg)](https://github.com/metarouterio/ios-sdk)
[![MIT License](https://img.shields.io/badge/license-MIT-blue.svg)](./LICENSE)

A lightweight iOS analytics SDK that transmits events to your MetaRouter cluster.

## Table of Contents

- [Installation](#installation)
- [Usage](#usage)
  - [Basic Setup](#basic-setup)
  - [SwiftUI Usage](#swiftui-usage)
  - [UIKit Usage](#uikit-usage)
  - [Direct Usage](#direct-usage)
- [API Reference](#api-reference)
- [Features](#features)
- [Compatibility](#-compatibility)
- [Debugging](#debugging)
- [Identity Persistence](#identity-persistence)
- [Lifecycle Events](#lifecycle-events)
- [Session Tracking](#session-tracking)
- [Consent](#consent)
- [Provider Context](#provider-context)
- [WebView Bridge](#webview-bridge)
- [Event Queue Persistence](#event-queue-persistence)
- [Advertising ID (IDFA)](#advertising-id-idfa)
- [Using the alias() Method](#using-the-alias-method)
- [License](#license)

## Installation

### Swift Package Manager

Add the following dependency to your `Package.swift`:

```swift
.package(url: "https://github.com/metarouterio/ios-sdk.git", from: "1.12.0")
```

Or add it via Xcode: **File → Add Package Dependencies → Enter repository URL**

## Usage

### Basic Setup

```swift
import MetaRouter

// Initialize the analytics client
let options = InitOptions(
    writeKey: "your-write-key",
    ingestionHost: "https://your-ingestion-endpoint.com",
    flushIntervalSeconds: 30, // Optional: flush events every 30 seconds
    debug: true, // Optional: enable debug mode
    maxQueueEvents: 2000 // Optional: max events in memory queue
)

let analytics = MetaRouter.Analytics.initialize(with: options)
```

### SwiftUI Usage

```swift
import SwiftUI
import MetaRouter

@main
struct MyApp: App {
    @StateObject private var analyticsManager = AnalyticsManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(analyticsManager)
                .onAppear {
                    analyticsManager.initialize()
                }
        }
    }
}

class AnalyticsManager: ObservableObject {
    private var analytics: AnalyticsInterface?

    func initialize() {
        let options = InitOptions(
            writeKey: "your-write-key",
            ingestionHost: "https://your-ingestion-endpoint.com"
        )
        analytics = MetaRouter.Analytics.initialize(with: options)
    }

    func track(_ event: String, properties: [String: Any]? = nil) {
        analytics?.track(event, properties: properties)
    }

    func identify(_ userId: String, traits: [String: Any]? = nil) {
        analytics?.identify(userId, traits: traits)
    }

    func screen(_ name: String, properties: [String: Any]? = nil) {
        analytics?.screen(name, properties: properties)
    }
}

// Use analytics in any view
struct ContentView: View {
    @EnvironmentObject var analyticsManager: AnalyticsManager

    var body: some View {
        Button("Submit") {
            analyticsManager.track("Button Pressed", properties: [
                "buttonName": "submit",
                "timestamp": Date().timeIntervalSince1970
            ])
        }
    }
}
```

### UIKit Usage

```swift
import UIKit
import MetaRouter

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    var analytics: AnalyticsInterface!

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Initialize the analytics client
        let options = InitOptions(
            writeKey: "your-write-key",
            ingestionHost: "https://your-ingestion-endpoint.com",
            debug: true
        )
        analytics = MetaRouter.Analytics.initialize(with: options)

        return true
    }
}
```

### Direct Usage

```swift
import MetaRouter

// Initialize the client (or use `initializeAndWait` in tests). You can use it at
// any time, with events transmitted when the client is ready.
let analytics = MetaRouter.Analytics.initialize(with: options)

// Track events
analytics.track("User Action", properties: [
    "action": "button_click",
    "screen": "home"
])

// Identify users
analytics.identify("user123", traits: [
    "name": "John Doe",
    "email": "john@example.com"
])

// Track screen views
analytics.screen("Home Screen", properties: [
    "category": "navigation"
])

// Track page views
analytics.page("Home Page", properties: [
    "url": "/home",
    "referrer": "/landing"
])

// Group users
analytics.group("company123", traits: [
    "name": "Acme Corp",
    "industry": "technology"
])

// Flush events immediately
analytics.flush()

// Reset analytics on logout (see Resetting Identity for what it does)
analytics.reset()
```

## API Reference

### MetaRouter.Analytics.initialize(with:)

Initializes the analytics client and returns a **live proxy** to the client instance.

⚠️ `initialize()` returns immediately, but you **do not** need to wait before using analytics methods.

Calls to `track`, `identify`, etc. are **buffered in-memory** by the proxy and replayed **in order** once the client is fully initialized. The pre-initialize buffer holds the most recent 20 calls; older ones are dropped.

Call `initialize` once per launch. A second call without `MetaRouter.Analytics.reset()` first is ignored with a warning.

**Options:**

- `writeKey` (String, required): Your write key
- `ingestionHost` (String or URL, required): Your MetaRouter ingestor host. Whitespace and a trailing slash are trimmed; must be `http(s)` (plain `http` logs a warning outside localhost)
- `flushIntervalSeconds` (Int, optional): Interval in seconds to flush events (default `10`)
- `debug` (Bool, optional): Enable debug mode
- `maxQueueEvents` (Int, optional): Maximum events buffered in the in-memory queue (default `2000`; values < 1 are treated as 1)
- `maxDiskEvents` (Int, optional): Maximum events retained on disk across crash-safety snapshots and extended-offline overflow (default `10000`). Set to `0` to **disable disk persistence entirely** — the SDK then runs as a purely in-memory pipeline (oldest events dropped when memory is full; nothing recovered across app launches).
- `trackLifecycleEvents` (Bool, optional): Emit `Application *` lifecycle events (default `false`). See [Lifecycle Events](#lifecycle-events)
- `sessionTimeoutMinutes` (Int, optional): Session inactivity window (default `30`). See [Session Tracking](#session-tracking)
- `fireSessionStarted` (Bool, optional): Emit a `Session Started` event per new session (default `false`)
- `onConfigError` (closure, optional): Called synchronously by `initialize` when the options are invalid (empty `writeKey`, non-`http(s)` `ingestionHost`). The SDK then logs an error and stays inert for the session instead of crashing; debug builds assert at construction

**Proxy behavior (quick notes):**

- The proxy buffer is **in-memory only** (not persisted). Calls made before the client is ready are lost if the process exits. Once the client is initialized, events in the main queue are disk-backed (see [Event Queue Persistence](#event-queue-persistence)).
- Ordering is preserved relative to other buffered calls; normal FIFO + batching applies after ready.
- On fatal config errors (`401/403/404`), the client enters **disabled** state and drops subsequent calls until it is reset or initialized again.
- `sentAt` is stamped when the batch is prepared for sending. Each event's `timestamp` is set when the SDK processes the call, normally within milliseconds of it (for calls made before `initialize`, when the client becomes ready), so it records when the event happened even if the send goes out later.

### MetaRouter.Analytics.shared

Property-style accessor for the live proxy, matching Apple SDK convention (`URLSession.shared`, `UserDefaults.standard`, etc.). Returns the same proxy that `initialize(with:)` returns — call it from anywhere in your app once the SDK has been initialized:

```swift
// Initialize once at app launch
MetaRouter.Analytics.initialize(with: options)

// Use anywhere — no need to thread the proxy through your code
MetaRouter.Analytics.shared.track("Button Tapped")
MetaRouter.Analytics.shared.identify("user123")
```

`.shared` is safe to call before `initialize(with:)` — the proxy buffers calls until binding completes (same FIFO + replay-on-ready semantics described above). Use the proxy returned from `initialize(with:)` if you prefer dependency-injection style; both refer to the same underlying instance.

> **Note:** `MetaRouter.Analytics.client()` is deprecated since v1.5.0 and will be removed in v2.0; use `.shared` instead. Existing call sites will continue to work (with a yellow deprecation warning) until the next major version.

### Analytics Interface

The analytics client provides the following methods:

- `track(_ event: String, properties: [String: Any]?)`: Track custom events
- `identify(_ userId: String, traits: [String: Any]?)`: Identify users
- `group(_ groupId: String, traits: [String: Any]?)`: Group users
- `screen(_ name: String, properties: [String: Any]?)`: Track screen views
- `page(_ name: String, properties: [String: Any]?)`: Track page views
- `alias(_ newUserId: String)`: Connect anonymous users to known user IDs. See [Using the alias() Method](#using-the-alias-method) for details
- `setAdvertisingId(_ advertisingId: String?)`: Set the advertising identifier (IDFA) for ad tracking. See [Advertising ID](#advertising-id-idfa) section for usage and compliance requirements
- `clearAdvertisingId()`: Clear the advertising identifier from storage and context. Useful for GDPR/CCPA compliance when users opt out of ad tracking
- `getAnonymousId() async -> String`: Retrieve the device's anonymous ID. Awaits initialization internally, so on any initialized session the returned value is always valid. It waits until a client is bound: if `initialize` is never called (or after `MetaRouter.Analytics.reset()` without a new `initialize`), it does not return. Returns `""` only when initialization was refused over invalid config (the degraded, never-hanging answer — see `onConfigError`)
- `setAnonymousId(_ anonymousId: String) -> Bool`: Replace the anonymous ID with one the host already has, such as the web SDK's id from the app's WebViews. Persisted, usable before `initialize`, stamped from the next event on. Returns `false` when rejected (discardable). See [Setting the anonymousId](#setting-the-anonymousid)
- `getSessionId() async -> String?`: The current analytics session id, or `nil` before the first event of the process. Reading it never starts or extends a session. See [Session Tracking](#session-tracking)
- `flush()`: Flush events immediately
- `reset()`: Reset analytics state on logout: clears identity (user, anonymous and group ids, advertising ID) and the event queue. Consent and provider context are **not** cleared; see `clearConsent()`. The client stays usable, with limits; see [Resetting Identity](#resetting-identity)
- `enableDebugLogging()`: Enable debug logging
- `getDebugInfo() async`: Get current debug information
- `setTracing(_ enabled: Bool)`: Enable or disable tracing headers on API requests. When enabled, adds a `Trace: true` header to requests sent from the in-memory queue (not to events sent from disk after a restart or offline period) for backend debugging and diagnostics
- `recordOpenedURL(_ url: URL, sourceApplication: String?)`: Forward an inbound deep-link URL so the next `Application Opened` event carries `url` and `referring_application` properties. Mirrors UIKit's `application(_:open:options:)` shape. See [Lifecycle Events](#lifecycle-events) for wiring
- `attachWebView(_ webView: WKWebView, allowedOrigins: [String])`: Capture track/page events emitted by pages inside a host-owned WebView. Origins are exact (`https://www.example.com`) or subdomain wildcards (`https://*.example.com`). Main-actor-isolated. See [WebView Bridge](#webview-bridge) for wiring details
- `registerConsentCategories(_ categories: [ConsentCategory])`: Register the consent categories the pipeline gates on and each one's default posture. Call on `MetaRouter.Analytics.shared` before `initialize`. See [Consent](#consent)
- `setConsent(_ consent: Consent) -> Bool`: Push the user's consent into the SDK. Reconciled against the registered categories, persisted across launches, stamped on every subsequent event as `context.consent`. Usable before `initialize`. Returns `false` when the snapshot was ignored as stale (discardable)
- `getConsent() -> Consent`: The current reconciled consent. Never nil: the implicit default (`explicit: false`, registered defaults) until the first `setConsent`
- `clearConsent()`: Consent withdrawal — back to the implicit default, persisted state (timestamp history included) wiped. `reset()` does **not** do this
- `subscribeToConsent(_ handler: @escaping @MainActor @Sendable (Consent) -> Void) -> ConsentSubscription`: Observe consent changes on the main actor; the first delivery is the current value, on the next main-queue turn. Keep the returned subscription and call `cancel()` to stop; it conforms to Combine's `Cancellable`
- `setProviderContext(_ provider: String, key: String, value: Any?) -> Bool`: Stamp a value at `context.providers.<provider>.<key>` on every event. Persisted, survives `reset()`, usable before `initialize`. `nil` removes the key. Returns `false` when the write is rejected (discardable). See [Provider Context](#provider-context)
- `getProviderContext()`, `clearProviderContext(_ provider: String)`, `clearAllProviderContext()`: Read, remove one provider's block, remove everything

### Static methods

- `MetaRouter.Analytics.reset()`: Tears down the current client so `initialize` can be called again. It does **not** clear identity; don't use it alone for logout (see [Resetting Identity](#resetting-identity))
- `MetaRouter.Analytics.setDebugLogging(_ enabled: Bool)`: Turn SDK debug logging on or off

### Testing APIs

For tests that require synchronous initialization:

```swift
// Wait for initialization to complete
let analytics = await MetaRouter.Analytics.initializeAndWait(with: options)

// Wait for reset to complete
await MetaRouter.Analytics.resetAndWait()
```

⚠️ **Use these only in tests** — they block until initialization/reset completes.

## Features

- 🎯 **Custom Endpoints**: Send events to your own ingestion endpoints
- 📱 **iOS & macOS**: Native Swift SDK for Apple platforms
- 🔧 **Type-Safe**: Full Swift type safety with automatic `Any` conversion
- 🚀 **Lightweight**: Minimal overhead and zero external dependencies
- 🧵 **Thread-Safe**: Built on Swift actors and concurrency
- 🔄 **Reset Capability**: Easily reset analytics state for testing or logout scenarios
- 🐛 **Debug Support**: Built-in debugging tools for troubleshooting
- 💾 **Persistent Identity**: Anonymous ID and user identity stored in UserDefaults
- 💿 **Disk-Backed Queue**: Events survive app termination and are rehydrated on next launch
- 🔌 **Circuit Breaker**: Intelligent retry logic with exponential backoff
- ⚡ **Batching**: Automatic event batching for network efficiency
- 📲 **Lifecycle Events** (opt-in): Automatic `Application Installed` / `Updated` / `Opened` / `Backgrounded` tracking with deep-link attribution support
- ✅ **Consent**: Push CMP consent (OneTrust adapter included) into the SDK; every event carries `context.consent` in the web SDK's shape so the cluster enforces it per integration

## ✅ Compatibility

| Component | Supported Versions |
| --------- | ------------------ |
| iOS       | >= 15.0            |
| macOS     | >= 12.0            |
| Swift     | >= 6.1             |
| Xcode     | >= 16.3            |

## Debugging

If you're not seeing API calls being made, here are some steps to troubleshoot:

### 1. Enable Debug Logging

```swift
// Initialize with debug enabled
let options = InitOptions(
    writeKey: "your-write-key",
    ingestionHost: "https://your-ingestion-endpoint.com",
    debug: true // This enables detailed logging
)
let analytics = MetaRouter.Analytics.initialize(with: options)

// Or enable debug logging after initialization
analytics.enableDebugLogging()
```

### 2. Check Debug Information

```swift
// Get current state information
let debugInfo = await analytics.getDebugInfo()
print("Analytics debug info:", debugInfo)

// Debug info includes:
// - lifecycle: Current SDK state (idle/initializing/ready/resetting/disabled)
// - queueLength: Number of events waiting to be sent
// - writeKey: Masked write key (last 4 chars)
// - ingestionHost: Your ingestion endpoint
// - flushIntervalSeconds: Flush interval configuration
// - maxQueueEvents: Queue capacity
// - circuitState: Circuit breaker state (closed/halfOpen/open)
// - circuitRemainingMs: Cooldown time remaining
// - flushInFlight: Whether a flush is currently in progress
// - networkStatus: Current network status
// - anonymousId: Device anonymous ID (if available)
// - userId: Current user ID (if identified)
// - groupId: Current group ID (if grouped)
// - sessionId / sessionCount: Current session (once an event has started one)
// - consent: Current consent block
// - providerContext: Provider names and key names (values omitted)
// - proxy: true when no client is bound yet
```

### 3. Enable Tracing

When working with MetaRouter support or debugging event delivery issues, you can enable tracing to add a `Trace: true` header to all API requests:

```swift
// Enable tracing for detailed backend diagnostics
analytics.setTracing(true)

// Send events - they'll now include the Trace header
analytics.track("Debug Event", properties: ["test": true])

// Disable tracing when done
analytics.setTracing(false)
```

This helps backend engineers trace your events through the ingestion pipeline and identify delivery issues.

### 4. Force Flush Events

```swift
// Manually flush events to see if they're being sent
analytics.flush()
```

### 5. Common Issues

- **Network Access**: On sandboxed macOS apps, enable the Outgoing Connections (Client) entitlement; on iOS, use an `https` ingestion host (App Transport Security)
- **UserDefaults**: The SDK uses UserDefaults for identity persistence (anonymousId, userId, groupId, advertisingId)
- **Endpoint URL**: Verify your ingestion endpoint is correct and accessible
- **Write Key**: Ensure your write key is valid

### Delivery & Backoff (How events flow under failures)

**Queue capacity:** The SDK keeps up to `maxQueueEvents` (default 2,000) events or 5 MB in memory. When either is reached, memory is written to disk (see `maxDiskEvents`). With `maxDiskEvents: 0`, the oldest in-memory event is dropped instead.

**Batching:** A network flush starts automatically when 20 events are queued, as well as every `flushIntervalSeconds`. Events are POSTed to `/v1/batch` in batches of up to 100, with an 8-second request timeout.

This SDK uses a circuit breaker around network I/O. It keeps ordering stable, avoids tight retry loops, and backs off cleanly when your cluster is unhealthy or throttling.

**Queueing during backoff:** While the breaker is OPEN, new events are accepted and appended to the in-memory queue; nothing is sent until the cooldown elapses.

**Ordering (FIFO):** If a batch fails with a retryable error, that batch is requeued at the front (original order preserved). New events go to the tail. After cooldown, we try again; on success we continue draining in order.

**Half-open probe:** After cooldown, one probe is allowed.
Success → breaker CLOSED (keep flushing).
Failure → breaker OPEN again with longer cooldown.

**sentAt semantics:** `sentAt` is stamped when the batch is prepared for transmission. If the client is backing off, the actual transmit may be later; `sentAt` reflects when the batch was assembled for sending.

| Status / Failure                    | Action                                                               | Breaker | Queue effect                   |
| ----------------------------------- | -------------------------------------------------------------------- | ------- | ------------------------------ |
| `2xx`                               | Success                                                              | close   | Batch removed                  |
| `5xx`                               | Retry: requeue **front**, wait = `Retry-After` if present, else cooldown | open↑   | Requeued (front)               |
| `408` (timeout)                     | Retry: requeue **front**, wait = `Retry-After` if present, else cooldown | open↑   | Requeued (front)               |
| `429` (throttle)                    | Retry: requeue **front**, wait = `max(Retry-After, breaker, 1000ms)` | open↑   | Requeued (front)               |
| `413` (payload too large)           | Halve `maxBatchSize`; requeue and retry; if already `1`, **drop**. On subsequent `2xx`, batch size recovers (`maxBatchSize * 2` up to `initialMaxBatchSize`). | —       | Requeued or dropped (`size=1`) |
| `400`, `422`, other non-fatal `4xx` | **Drop** bad batch, continue                                         | —       | Dropped                        |
| `401`, `403`, `404`                 | **Disable** client, clear the memory and disk queue                  | —       | Cleared                        |
| Network error / Timeout             | Retry: requeue **front**, schedule after cooldown                    | open↑   | Requeued (front)               |
| Reset during flush                  | A batch in flight when `reset()` runs may still be sent if its request is retried | —       | May be requeued                |

`—` means the breaker state is unchanged. Every retry also waits at least 1 s, doubling per consecutive retry up to 8 s.

**Defaults:** `failureThreshold=3`, `cooldownMs=10s`, `maxCooldownMs=120s`, `jitter=±20%`, `halfOpenMaxConcurrent=1`.

**Identifiers:**

- `anonymousId` is a stable, persisted UUID for the device/user before identify; it does **not** include timestamps.
- `messageId` is generated as `<epochMillis>-<uuid>` (e.g., `1734691572843-6f0c7e85-...`) to aid debugging.

## Identity Persistence

The MetaRouter iOS SDK automatically manages and persists user identifiers across app sessions using UserDefaults. This ensures consistent user tracking even after app restarts.

### The Four Identity Fields

#### 1. userId (Common User ID)

The `userId` is set when you identify a user and represents their unique identifier in your system (e.g., database ID, email, employee ID).

**How to set:**

```swift
analytics.identify("user123", traits: [
    "name": "John Doe",
    "email": "john@example.com",
    "role": "Sales Associate"
])
```

**Behavior:**

- Persisted to UserDefaults (key: `metarouter:user_id`)
- Automatically loaded on app restart
- Automatically included in **all** subsequent events (`track`, `page`, `screen`, `group`)
- Remains set until `reset()` is called or app is uninstalled

**Example flow:**

```swift
// Day 1: User logs in
analytics.identify("employeeID", traits: ["name": "Jane"])
analytics.track("Product Viewed", properties: ["sku": "ABC123"])
// Event includes: userId: "employeeID"

// App restarts...

// Day 2: User opens app
analytics.track("App Opened")
// Event STILL includes: userId: "employeeID" (auto-loaded from storage)
```

#### 2. anonymousId

The `anonymousId` is a unique identifier automatically generated for each device/installation before a user is identified.

**How it's set:**

- **Automatically** generated as a UUID on first SDK initialization
- Or by the host with `setAnonymousId(_:)` (see below)

**Behavior:**

- Persisted to UserDefaults (key: `metarouter:anonymous_id`)
- Automatically loaded on app restart
- Automatically included in **all** events
- Remains stable across app sessions until `reset()` is called
- Cleared on `reset()` and a **new** UUID is generated with the next event

**Use case:**
Track user behavior before they log in or create an account, then connect pre-login and post-login activity using the `alias()` method.

##### Setting the anonymousId

In a hybrid app, the web SDK running in the app's WebViews already has an anonymousId, often one with history behind it. Hand it to the native SDK so native and web events from the same user share one id.

For example, reading the web SDK's `ajs_anonymous_id` cookie from the WebView cookie store:

```swift
// The data store your WebViews use (`.default()` unless configured otherwise)
let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
if let raw = cookies.first(where: { $0.name == "ajs_anonymous_id" })?.value {
    // The web SDK stores the id JSON-encoded, usually percent-encoded too:
    // %22a1b2c3d4-...%22 → "a1b2c3d4-..." → a1b2c3d4-...
    let decoded = raw.removingPercentEncoding ?? raw
    let webAnonymousId = decoded.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
    MetaRouter.Analytics.shared.setAnonymousId(webAnonymousId)
}
MetaRouter.Analytics.initialize(with: options)
```

> **Pass the id exactly as the web SDK sends it.** The SDK only trims whitespace and stores everything else as given. A raw cookie value (`%22a1b2c3d4-...%22`) is accepted, and native events then carry an id that never matches the web events. Compare the value with the `anonymousId` on a web event before shipping. The cookie's name, domain and encoding depend on the web SDK's configuration.

- **Call it before `initialize` when the id is available.** The launch's first events (`Application Opened`, …) then carry it too. It also works any time later.
- Applies to every event enriched after the call: native calls, lifecycle events and [WebView Bridge](#webview-bridge) events. Enrichment is asynchronous, so events tracked just before the call (or queued before `initialize`) may carry the new id too.
- Persisted across launches, like the generated id. `reset()` discards it and a new UUID is generated. An id set after calling `reset()` is kept, so a logout flow can call `reset()` and then hand over the web SDK's new id.
- No format is required (a UUID is not enforced). Empty values and values over 256 UTF-8 bytes are rejected: the call returns `false`, logs a warning, and the anonymousId is unchanged.
- Setting an id before the first `initialize` on a new install still reports `Application Installed`.
- The session is not affected.

#### 3. groupId

The `groupId` associates a user with an organization, team, account, or other group entity.

**How to set:**

```swift
analytics.group("company123", traits: [
    "name": "Acme Corp",
    "plan": "Enterprise",
    "industry": "Technology"
])
```

**Behavior:**

- Persisted to UserDefaults (key: `metarouter:group_id`)
- Automatically loaded on app restart
- Automatically included in **all** subsequent events after being set
- Remains set until `reset()` is called

**Example use case:**

```swift
// User logs into their company account
analytics.identify("user123", traits: ["name": "Jane"])
analytics.group("acme-corp", traits: ["name": "Acme Corp"])

// All future events include both userId and groupId
analytics.track("Report Generated")
// Event includes: userId: "user123", groupId: "acme-corp"
```

#### 4. advertisingId (Optional)

The `advertisingId` is used for ad tracking and attribution (IDFA on iOS). See the [Advertising ID](#advertising-id-idfa) section below for detailed usage and compliance requirements.

### Persistence Summary

| Field             | Set By                 | Storage Key                 | Auto-Attached        | Cleared By                          |
| ----------------- | ---------------------- | --------------------------- | -------------------- | ----------------------------------- |
| **userId**        | `identify(userId)`     | `metarouter:user_id`        | All events           | `reset()`                           |
| **anonymousId**   | Auto-generated (UUID) or `setAnonymousId(id)` | `metarouter:anonymous_id`   | All events           | `reset()` (new ID generated on next event)|
| **groupId**       | `group(groupId)`       | `metarouter:group_id`       | All events after set | `reset()`                           |
| **advertisingId** | `setAdvertisingId(id)` | `metarouter:advertising_id` | Event context        | `clearAdvertisingId()`, `reset()`   |
| **consent**       | `setConsent(consent)`  | `metarouter:consent:state`  | All events (`context.consent`) | `clearConsent()` only (survives `reset()`) |
| **provider context** | `setProviderContext(…)` | `metarouter:providers:context` | All events (`context.providers`) | `clearProviderContext`, `clearAllProviderContext` (survives `reset()`) |

### Event Enrichment Flow

Every event you send (track, page, screen, group) is automatically enriched with persisted identity information:

```swift
// You call:
analytics.track("Button Clicked", properties: ["buttonName": "Submit"])

// SDK automatically adds:
{
  "type": "track",
  "event": "Button Clicked",
  "properties": { "buttonName": "Submit" },
  "userId": "employeeID",        // ← Auto-added from storage
  "anonymousId": "a1b2c3d4-...", // ← Auto-added from storage
  "groupId": "company123",       // ← Auto-added from storage (if set)
  "timestamp": "2025-10-23T...",
  "context": {
    "device": {
      "advertisingId": "..."     // ← Auto-added from storage (if set)
    }
  }
}
```

### Resetting Identity

Call the instance method `reset()` to clear identity data when a user logs out. This is the recommended logout call on iOS:

```swift
analytics.reset()
```

**What `reset()` does:**

- Clears `userId`, `anonymousId`, `groupId`, and `advertisingId` from memory and UserDefaults
- Clears the event queue (memory and disk)
- Keeps consent and provider context
- The next event generates a **new** `anonymousId`

**After `reset()`:** the client stays usable for tracking, but the periodic flush does not restart. Events are sent when 20 are queued, on `flush()`, or when the app backgrounds. WebView bridge events are answered `not_ready`, and `setAdvertisingId` is ignored, until the SDK is initialized again (`MetaRouter.Analytics.reset()` then `initialize`).

`MetaRouter.Analytics.reset()` (static) tears down the client but does **not** clear identity, so don't use it alone for logout.

> **Note:** Reset behavior will be unified in a future major version.

**Common logout flow:**

```swift
// User logs out
analytics.reset()

// User is now tracked with a new anonymousId (auto-generated on next event)
// No userId or groupId until they log in again
```

### Best Practices

1. **On Login:** Call `identify()` immediately after successful authentication
2. **On Logout:** Call `reset()` to clear user identity
3. **Cross-Session Tracking:** The SDK handles this automatically - no action needed
4. **Group Associations:** Set `groupId` after determining the user's organization/team
5. **Pre-Login Tracking:** Events are tracked with `anonymousId` before login
6. **Connecting Sessions:** Use `alias()` to connect pre-login and post-login activity

### Example: Complete User Journey

```swift
// App starts - SDK initializes
let analytics = MetaRouter.Analytics.initialize(with: options)
// anonymousId: "abc-123" (auto-generated and persisted)

// User browses before login
analytics.track("Product Viewed", properties: ["sku": "XYZ"])
// Includes: anonymousId: "abc-123"

// User logs in
analytics.identify("user456", traits: ["name": "John", "email": "john@example.com"])
// userId: "user456" is now persisted

// User performs actions
analytics.track("Added to Cart", properties: ["sku": "XYZ"])
// Includes: userId: "user456", anonymousId: "abc-123"

// App closes and reopens...

// SDK auto-loads userId from storage
analytics.track("App Reopened")
// STILL includes: userId: "user456", anonymousId: "abc-123"

// User logs out
analytics.reset()
// All IDs cleared, new anonymousId will be generated with the next event
```

### Storage Location

All identity data is stored in **UserDefaults**, which provides:

- Persistent storage across app sessions
- Storage inside the app container, protected by iOS Data Protection (not stored in the Keychain)
- Identity fields are cleared on app uninstall or `reset()`

### App Lifecycle Handling

The SDK automatically handles app lifecycle events:

- **App Foreground**: Starts periodic flush loop and immediately flushes any queued events
- **App Background**: Attempts a network flush first, then snapshots any remaining events to disk, stops flush loop, and cancels any scheduled retries
- **App Termination**: Best-effort, same steps as background (`Application Backgrounded` if lifecycle events are on, network flush, disk snapshot); not guaranteed — process may exit before completion
- **Identity Persistence**: Anonymous ID, user ID, group ID, and advertising ID are persisted across app launches

## Lifecycle Events

When `trackLifecycleEvents` is enabled (default `false` — opt-in), the SDK automatically emits four canonical lifecycle events. They flow through the same enrichment + dispatch pipeline as any other event, so they pick up `anonymousId`, `userId`, `groupId`, device context, and timestamps.

### The Four Events

| Event | Fires when | Properties |
| ----- | ---------- | ---------- |
| `Application Installed` | First launch on a device — no prior identity, no prior `(version, build)` persisted | `version`, `build` |
| `Application Updated`   | App `(version, build)` changed since last launch, **or** lifecycle tracking is being enabled for the first time on an existing user (no install spike for the upgraded population) | `version`, `build`, `previous_version`, `previous_build`. **Note:** for the upgrade-from-pre-lifecycle case, `previous_version` and `previous_build` are emitted as the literal string `"unknown"` since the SDK had no prior persisted values. |
| `Application Opened`    | After cold launch (process foregrounded) and on every `background → active` resume | `from_background` (Bool), `version`, `build`, optional `url`, optional `referring_application` |
| `Application Backgrounded` | App enters background. Emitted **before** the dispatcher's flush-to-disk so the event is captured in the same drain | _(none)_ |

### Cold Launch Sequencing

On a cold launch with `trackLifecycleEvents: true`, the SDK emits in this order once initialization completes:

1. `Application Installed` **or** `Application Updated` (or neither, if version/build hasn't changed)
2. `Application Opened` with `from_background: false`

If the process was woken in the background (silent push, background fetch, location update), the cold-launch `Application Opened` is **suppressed**. The next true `background → active` transition emits `Application Opened` with `from_background: false` as the cold-launch bridge.

### Resume vs. inactive

Only `background → active` transitions emit `Application Opened`. Brief `inactive` states (Control Center, FaceID prompt, system alert) do **not** emit — they're not real foregrounds.

### Enabling

Lifecycle tracking is **opt-in** — set `trackLifecycleEvents: true` in `InitOptions` to turn it on. When disabled (the default), no lifecycle events are emitted; calls to `recordOpenedURL` are silent no-ops for event emission but log a warning so misconfiguration ("I'm calling `recordOpenedURL` but no events fire!") is diagnosable from logs.

```swift
let options = InitOptions(
    writeKey: "YOUR_WRITE_KEY",
    ingestionHost: "https://your-ingestion-host.com",
    trackLifecycleEvents: true
)
```

### Deep Link Attribution

Forward inbound deep-link URLs to the SDK so the next `Application Opened` event carries `url` and `referring_application` properties. This is a one-shot buffer — the next Opened consumes and clears it.

**`UIScene` (iOS 13+, recommended):**

```swift
import UIKit
import MetaRouter

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    // Cold-launch deep link arrives here in connectionOptions
    func scene(_ scene: UIScene,
               willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {

        if let urlContext = connectionOptions.urlContexts.first {
            MetaRouter.Analytics.shared.recordOpenedURL(
                urlContext.url,
                sourceApplication: urlContext.options.sourceApplication
            )
        }
    }

    // Resume deep link arrives here on background → active
    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        guard let urlContext = URLContexts.first else { return }
        MetaRouter.Analytics.shared.recordOpenedURL(
            urlContext.url,
            sourceApplication: urlContext.options.sourceApplication
        )
    }
}
```

**`UIApplicationDelegate` (legacy, single-scene apps):**

For apps that launch on a deep link in the legacy single-scene model, the URL is delivered through `launchOptions` in `application(_:didFinishLaunchingWithOptions:)`, **not** through `application(_:open:options:)`. Forward both:

```swift
import UIKit
import MetaRouter

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {

    // Cold-launch deep link arrives here via launchOptions
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        if let url = launchOptions?[.url] as? URL {
            MetaRouter.Analytics.shared.recordOpenedURL(
                url,
                sourceApplication: launchOptions?[.sourceApplication] as? String
            )
        }
        return true
    }

    // Resume deep link arrives here on background → active
    func application(_ app: UIApplication,
                     open url: URL,
                     options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        MetaRouter.Analytics.shared.recordOpenedURL(
            url,
            sourceApplication: options[.sourceApplication] as? String
        )
        return true
    }
}
```

**Universal Links** are delivered through `NSUserActivity`, not the `openURL` callback. Pull the `webpageURL` out yourself and forward it the same way. Universal Links carry no source-application identifier (they originate from Safari or another system handler), so always pass `sourceApplication: nil`.

```swift
func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
    guard userActivity.activityType == NSUserActivityTypeBrowsingWeb,
          let url = userActivity.webpageURL else { return }
    MetaRouter.Analytics.shared.recordOpenedURL(url, sourceApplication: nil)
}
```

#### Buffer Semantics

`recordOpenedURL` stores **one** URL until the next `Application Opened` emits. Practical implications:

- **Calling twice before an Opened**: only the most recent URL is attached. No queue.
- **Calling without an Opened ever firing**: the URL sits in the buffer until the next Opened, whenever that is.
- **After emit**: the buffer is cleared. Subsequent Opened events get no URL unless `recordOpenedURL` is called again.

This shape matches how iOS delivers URLs — at one moment, correlated with one Opened.

#### Privacy

Deep-link URLs frequently carry sensitive data — auth tokens, password reset codes, magic-link secrets, OTPs. **The host app is responsible for sanitizing URLs before forwarding them.** Strip query parameters that shouldn't leave the device:

```swift
func sanitized(_ url: URL) -> URL {
    guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
        return url
    }
    // Replace with your project's actual deny-list. This is illustrative.
    let denied: Set<String> = ["token", "code", "otp", "secret",
                               "access_token", "id_token", "auth", "key", "password"]
    components.queryItems = components.queryItems?.filter { !denied.contains($0.name.lowercased()) }
    return components.url ?? url
}

MetaRouter.Analytics.shared.recordOpenedURL(
    sanitized(incomingURL),
    sourceApplication: nil
)
```

The SDK does not auto-instrument deep-link capture (no method swizzling, no `UIApplicationDelegate` proxy). Manual forwarding keeps integration explicit, avoids conflicts with other SDKs that swizzle (Firebase, Adjust, AppsFlyer, Branch), and gives the host control over what data is captured.

## Session Tracking

Every event carries the analytics session it belongs to, stamped at enrichment as:

```json
"context": {
  "providers": {
    "metarouter": {
      "sessionID": "1757400000000",
      "sessionCount": 3
    }
  }
}
```

This is the same path and shape the web SDK's MetaRouter session sync produces, so pipeline mappings (e.g. GA4 `session_id` / `session_number`) read one field from both platforms. `sessionID` is the epoch-millisecond timestamp of the session's first activity, as a string; `sessionCount` is the lifetime session ordinal for the install.

Session stamping is **always on** — there is nothing to enable and no network cost. A session is minted lazily by the first event and ends after `sessionTimeoutMinutes` (default 30) of inactivity; the window slides, so steady activity keeps one session alive indefinitely. Any tracked, lifecycle, or webview-bridge event counts as activity. Sessions survive process restarts that happen inside the window, and survive `reset()` — a logout mid-session does not fragment the session.

### Session Started event

Optionally, the SDK emits a `Session Started` track event (no properties, matching web) each time a new session is minted:

```swift
let options = InitOptions(
    writeKey: "YOUR_WRITE_KEY",
    ingestionHost: "https://your-ingestion-host.com",
    sessionTimeoutMinutes: 30,     // default
    fireSessionStarted: true       // default false
)
```

`fireSessionStarted` is off by default so upgrading the SDK never changes an app's event volume. Turn it on when a downstream destination needs an explicit session-start signal (GA4's `session_start`, for example).

## Consent

The host app owns consent acquisition — a CMP SDK callback, a cookie read out of a WebView, your own preference screen. The SDK owns storage, reconciliation, observation, and putting consent on the wire. Every event carries the current consent at `context.consent`, in the same shape the web SDK emits, so the cluster enforces one set of per-integration rules for web and mobile:

```json
"context": {
  "consent": {
    "explicit": true,
    "optOut": {
      "c0001": false,
      "c0002": false,
      "c0004": true
    }
  }
}
```

- `explicit` — `true` when the user made an explicit choice, `false` for an implicit or regional default. You set it; the SDK cannot infer it.
- `optOut` — a flat map with **opt-out** semantics: `true` means blocked. Keys are lowercase and pass through from your CMP (`c0001`…, `analytics`, `advertising`, …). `setConsent` canonicalizes the keys you pass (`C0004` → `c0004`); when two keys collapse to one, opted-out wins.

Consent never gates delivery. Events send immediately and the server gates per integration, so there is no buffering, no init flag, and nothing to wait for.

### 1. Register categories — before `initialize`

Register the category set your pipeline gates on, with each category's default posture. Default is opt-out (`defaultOptOut: true`): a category is opted *in* deliberately, and the absence of a signal never opts a user in.

```swift
// Consent calls never wait for a client, so register first…
MetaRouter.Analytics.shared.registerConsentCategories([
    ConsentCategory(key: "c0001", defaultOptOut: false), // strictly necessary — always on
    ConsentCategory(key: "c0002"),                        // performance
    ConsentCategory(key: "c0004"),                        // targeting
])

// …then initialize.
let analytics = MetaRouter.Analytics.initialize(with: options)
```

Order matters. The registry is not persisted, and until it is registered the implicit default has an empty `optOut`, which the cluster reads as nothing blocked. `initialize` can emit `Application Opened` / `Session Started` on its init task, so registering afterwards races those events on every launch where the user has not yet set consent.

Registration is what lets the SDK complete a sparse CMP payload into a full block: known keys keep their value, unknown keys are dropped, missing categories take their registered default. Re-registering replaces the set and recomputes the view of any stored consent against it — the stored snapshot itself is kept whole, so a category one build drops and the next re-adds comes back with the user's original choice.

### 2. Push consent whenever it changes

```swift
analytics.setConsent(Consent(
    explicit: true,
    optOut: ["c0002": false, "c0004": true]
))
```

`setConsent` fully replaces the previous state, persists it across launches, and takes effect immediately — no await. Events are stamped when they are enriched, which happens on a background task right after `track()` returns, so set consent *before* tracking the events it should cover; `track(); setConsent()` on adjacent lines can stamp the new state on that event. Before the client is ready, calls are queued and enriched when it binds, so every queued event carries the consent current at bind, not at its call. It is safe to call before `initialize` (CMP callbacks often fire first), and the state survives both `analytics.reset()` and `MetaRouter.Analytics.reset()` + re-initialize: consent is a compliance record scoped to the device and person, not to the analytics identity, so a logout must not resurrect tracking the user opted out of. Only `clearConsent()` removes it.

Each `Consent` carries an optional epoch-millisecond `timestamp`. If you supply timestamps (for example from the CMP's own record), a snapshot older than the newest timestamp you have supplied is ignored, so a CMP replaying a cached choice cannot overwrite a fresher one; `setConsent` returns `false` when that happens. `clearConsent()` resets that history, so after a clear any snapshot applies — do not re-push one from before the clear. Use one unit: a single millisecond timestamp followed by seconds rejects every seconds call until the next clear. A call without a timestamp is always applied as the user's current choice; the SDK stamps the device clock for information only and never compares it with yours. The timestamp never goes on the wire.

Before the first `setConsent`, `getConsent()` and every outbound event carry the **implicit default** — `explicit: false` with every registered category at its default — which the cluster gates exactly like an implicit-consent web visitor. There is no "unknown" state.

### OneTrust

`OneTrustAdapter` translates OneTrust's opt-in statuses into the canonical shape: category IDs lowercased (`C0004` → `c0004`), values inverted to opt-out semantics. It is a pure function with no dependency on the OneTrust SDK — read OneTrust however you already do and hand the raw result over. Reconciliation against your registered categories happens in `setConsent`, so you can pass everything OneTrust reports.

```swift
// From the OneTrust SDK's category statuses
let statuses: [String: Any] = ["C0001": 1, "C0002": 1, "C0004": 0]
analytics.setConsent(OneTrustAdapter.normalize(statuses, explicit: true))

// From the OptanonConsent cookie's `groups` parameter (e.g. read out of a WebView).
// Percent-encoded values and the whole cookie value are both accepted.
analytics.setConsent(OneTrustAdapter.normalize(groups: "C0001%3A1%2CC0002%3A1%2CC0004%3A0", explicit: true))
```

Pass `explicit: true` from the banner-interaction callback and `explicit: false` when applying a regional default — the payload does not say which it was; your code does. Re-run the two lines on every OneTrust consent-changed callback. If the cookie is absent, do not call `setConsent`: `normalize(groups: "", explicit: true)` carries no category statuses, so every registered category falls back to its `defaultOptOut` while the snapshot says `explicit: true`. That records a decision the user never made, and an explicit opt-in for any category registered with `defaultOptOut: false`. Any other CMP (or your own preference screen) can build a `Consent` directly: adapters are a convenience, not a requirement.

### Observing and withdrawing

```swift
// From a @MainActor context (a view controller, SwiftUI view, or app delegate):
let subscription = analytics.subscribeToConsent { consent in
    // The handler is @MainActor @Sendable: UI and main-actor objects are safe to
    // touch directly. It fires once with the current value (asynchronously, on the
    // next main-queue turn), then on every real change.
    thirdPartySDK.setEnabled(consent.optOut["c0004"] == false)
}
// Keep `subscription`: dropping it does not stop delivery. Later, on the main actor —
// nothing is delivered after this returns, even if already queued:
subscription.cancel()
// Combine: AnyCancellable(subscription).store(in: &cancellables)

analytics.clearConsent() // back to the implicit default; persisted state wiped
```

A `setConsent` whose values equal the current state does not notify subscribers, even with a fresher timestamp — handlers react to decisions, not clocks.

## Provider Context

Some destinations will not accept an event unless it carries a vendor's own identifier — one the native app can read but a web page cannot. GA4's app streams, for example, reject app event data without a genuine Firebase app instance id. On the web, sync injectors write values like this into `context.providers`; on mobile, `setProviderContext` is how the app puts them there.

Set a value once and the SDK stamps it onto **every** outbound event — native calls, lifecycle events, and WebView-bridge events alike:

```swift
import FirebaseAnalytics

// On every launch, after `FirebaseApp.configure()` and before `initialize`, so the
// launch's first events carry it. Called before `configure()`, appInstanceID()
// returns nil, which removes the id saved by the previous launch.
// Synchronous on iOS. nil while Firebase Analytics collection is disabled, and a
// nil value removes the key, so a stale id from an earlier launch never lingers.
MetaRouter.Analytics.shared.setProviderContext(
    "googleFirebase", key: "appInstanceId", value: FirebaseAnalytics.Analytics.appInstanceID()
)
```

Every event then carries:

```json
"context": {
  "providers": {
    "googleFirebase": {
      "appInstanceId": "c0ffee1234567890abcdef"
    },
    "metarouter": {
      "sessionID": "1757400000000",
      "sessionCount": 3
    }
  }
}
```

The provider namespace and key are **wire paths, stamped verbatim** apart from trimming surrounding whitespace — no casing or separator normalisation — because pipeline mappings match them exactly. `googleFirebase` / `appInstanceId` above is one worked example, not a special case: the API is agnostic, and any provider and key your pipeline reads will do.

```swift
// Several keys under one provider, and several providers, are all fine.
analytics.setProviderContext("googleFirebase", key: "nonPersonalizedAds", value: false)
analytics.setProviderContext("adjust", key: "adid", value: adjustAdid)

analytics.getProviderContext()              // everything you have set
analytics.setProviderContext("adjust", key: "adid", value: nil)  // remove one key
analytics.clearProviderContext("adjust")    // remove one provider's block
analytics.clearAllProviderContext()         // remove everything

// A rejected write (oversize, not JSON, over a cap) returns false and logs.
if !analytics.setProviderContext("adjust", key: "attribution", value: attribution) {
    // too big to stamp on every event — send a smaller id instead
}
```

### Lifetime and timing

- **Usable before `initialize`**, and immediately effective — an event tracked on the next line carries the value. Values never wait for a bind, and are never dropped by the pre-initialize call queue. The value is read when the event is enriched, just after `track()` returns, not at the call: `track("Logged Out")` followed by `clearProviderContext(…)` on the next line can send that event without it — the same rule as consent.
- **Persisted across launches**, so a value set in one launch is already on the wire for the next launch's first event.
- **Survives `reset()`**. These are install-scoped vendor identifiers, not user state; a logout must not quietly stop events being forwardable. Use `clearProviderContext` to remove one deliberately. Note that `reset()` clears the advertising ID but leaves an IDFA-shaped value you put under a provider alone.

**Set values on every launch, and clear the ones that rotate.** The persisted value is stamped on every event until you overwrite it, so an id that changes underneath you — Firebase after `resetAnalyticsData()`, an advertising id the user resets — goes out stale with nothing to flag it. Re-set each value on launch, and call `clearProviderContext` on logout or ad-id reset for privacy-sensitive values.

Set each value as early as you have it, ideally before `initialize`. Values are stamped from the moment they are set, and `initialize` emits `Application Opened` (and can mint the first session) on its own init task — so a value that first resolves after that point misses those few events on the install launch. From the next launch onward the persisted value covers them. Firebase's id is synchronous on iOS, so it can always be set first.

### Limits

Because this map rides on every event, it is bounded by size, not count: **2 KiB** (2,048 bytes) per encoded value (as JSON), **16 KiB** (16,384 bytes) for everything you set, encoded as JSON with names included, and **64 bytes** per name (UTF-8). There is no limit on the number of providers or keys. A write that would grow the map past 16 KiB is rejected; overwriting a key with a value of the same or smaller size, or removing one, is always allowed. The SDK's own `metarouter` session block is added at enrichment and does not count against your budget. Names are trimmed, and must not be blank. The `metarouter` provider is reserved for the SDK's own session block, in any casing or with separators (`Meta_Router`). Values must be JSON-representable all the way down: a dictionary holding a `Date` is rejected whole.

A write that breaks one of these rules is **ignored**: `setProviderContext` returns `false` and logs a warning, and prior state stays untouched. It never traps, even in debug builds, because these values often come from third-party SDKs you do not control. Nothing is silently truncated: a trimmed vendor id looks valid and matches nothing downstream, which is worse than an absent one. `getDebugInfo()` reports the shape (providers and their key names) without the values, since these are device identifiers and debug info lands in host logs.

## WebView Bridge

Hybrid apps render some screens as web content inside a WebView. Without extra work that activity is invisible to MetaRouter — or worse, double-tracked by an in-page analytics setup on a separate identity. The webview bridge captures events fired by page JavaScript and delivers them through the native SDK, so webview and native activity arrive at your cluster as **one user, one pipeline**: native identity, device context, and the page's own facts on every event.

### Attaching

The SDK never discovers WebViews on its own — the host attaches each one explicitly, at creation time, **before** `load(_:)` (the registrations only affect page loads that start afterwards). `attachWebView` is main-actor-isolated, so call it where you configure the WebView:

```swift
let webView = WKWebView()
MetaRouter.Analytics.shared.attachWebView(webView, allowedOrigins: ["https://www.example.com"])
webView.load(URLRequest(url: URL(string: "https://www.example.com/checkout")!))
```

Each origin is either an exact `scheme://host[:port]` rule or a subdomain wildcard `scheme://*.domain[:port]` — no paths or trailing slashes:

```swift
MetaRouter.Analytics.shared.attachWebView(webView, allowedOrigins: [
    "https://example.com",    // the bare domain itself
    "https://*.example.com",  // www.example.com, pay.uat.example.com, …
])
```

A wildcard matches subdomains at any depth but never the bare domain (list it separately if pages load from it), and only on a label boundary: `https://*.example.com` does not match `https://badexample.com`. Scheme and port must match exactly, as for exact rules. A bare `*`, a `*` anywhere but the leading label (`https://www.*`), and a wildcard over a single label (`https://*.com`) are invalid. Only use a wildcard for a domain you control, and only when you trust **every** subdomain under it: a wildcard also admits subdomains that serve user content or that could be taken over (a dangling DNS record), and the SDK does not know which multi-label suffixes are shared, so a rule like `https://*.co.uk` or `https://*.github.io` would be accepted and let unrelated sites' pages send events.

A few format details:
- Write internationalized domains in punycode: `https://*.xn--bcher-kva.de`, not `https://*.bücher.de` (a non-ASCII rule is invalid and the whole call is ignored).
- Hostnames with an underscore (`https://a_b.example.com`) are not supported: they never match a wildcard and are invalid as exact rules, on every MetaRouter SDK.
- Ports are written without leading zeros (`:8443`, not `:08443`); a rule without a port matches the scheme's default port only.

If **any** rule is invalid, the whole `attachWebView` call is ignored with a warning, so nothing is bridged — check the SDK logs for `attachWebView rejects invalid origin rules`.

Origin scoping is the bridge's security boundary: it is what keeps arbitrary pages (ads, redirects) loaded in the same WebView from injecting events into your event stream. WebKit does not scope message channels to origins the way Android's platform API does, so the SDK enforces the allowlist itself, with the same matching rules in two places: the injected wrapper defines nothing on non-allowlisted pages, and the native handler independently checks every message's frame origin — a message from a non-allowlisted frame is ignored without a reply.

### What the page sees

Pages loaded from an allowed origin get a `window.metarouterBridge` object with two methods. Properties may be a plain object or a JSON string of one:

```js
window.metarouterBridge.page('page_view', { section: 'checkout' });
window.metarouterBridge.track('product_viewed', JSON.stringify({ sku: 'SKU-123' }));
```

A typical integration is a small shim in the page's tag manager, branching page views to `page()` and everything else to `track()`:

```js
function logEvent(name, params) {
  var value = JSON.stringify(params);
  if (!window.metarouterBridge) return; // origin not allowed, or attached after load
  if (name === 'page_view') {
    window.metarouterBridge.page(name, value);
  } else {
    window.metarouterBridge.track(name, value);
  }
}
```

The page-visible surface is identical across the MetaRouter mobile SDKs, so one tag-manager integration serves both platforms.

### What arrives at the cluster

Bridged events go through the same enrichment as native events. The page contributes only what native cannot know; native contributes everything durable:

| From the page (stamped at call time) | From the SDK (merged at receipt) |
|---|---|
| event type (`track`/`page`), name, properties | `anonymousId` / `userId`, device + app context |
| `context.page` — url, path, search, title, referrer | `messageId`, `timestamp`, `context.consent`, session (`context.providers.metarouter`), and any [provider context](#provider-context) the app has set |

A `page` event also carries the page facts and its name in `properties`, as the web SDK sends them; properties the page passed win over the facts.

Each bridge message carries a producer-minted ID used to drop duplicate deliveries (bounded window). The page receives an ack or a coded error for every message on the underlying channel — malformed input is rejected, never silently dropped, and events arriving while the SDK cannot accept them are answered `not_ready` rather than acked.

### Lifecycle

Attachment registers on the WebView's configuration (its `WKUserContentController`) and lives as long as that configuration does:

- Attaching before SDK initialization completes is safe — registration happens immediately, so the first page load is captured.
- `MetaRouter.Analytics.reset()` + re-initialization does **not** require re-attaching: an attached WebView keeps delivering to whichever client is currently bound. (The instance method `analytics.reset()` keeps the attachment, but bridged events are answered `not_ready` until the SDK is initialized again with `MetaRouter.Analytics.reset()` then `initialize`; see [Resetting Identity](#resetting-identity).)
- A page loaded *before* attach is never captured — that page's JS world has no bridge. Attach first, then load.
- **WebViews sharing one `WKWebViewConfiguration` share one bridge registration — and one origin allowlist.** The first attach wins: a second `attachWebView` on a sibling WebView is refused with a warning, and the sibling is bridged under the first attach's origins. Origin scoping is the security boundary, and sharing a configuration shares it — give each WebView its own configuration if they need different allowlists.
- Destroying the WebView (and with it the configuration) tears everything down; there is no detach API — matching the bridge's behavior across the MetaRouter mobile SDKs.

### Debugging

- SDK logs (enable with `debug: true` or `enableDebugLogging()`) show attach confirmations, rejected messages with their error codes, and duplicate drops — the primary debugging surface.
- From Safari's Develop menu (device or simulator → your app's WebView), check `typeof window.metarouterBridge` to verify injection, and read the native replies live with `window.__metaRouterNativeChannel.onmessage = e => console.log(e.data)`.
- To exercise the bridge against a local test page without hosting it, load the HTML with `loadHTMLString(_:baseURL:)` and an https `baseURL` — WebKit gives the document that base URL's security origin, so the allowlist behaves exactly as it does against a production domain.

### Why no auto-attach?

- **The host owns the WebView.** Auto-discovering WebViews would require instrumentation the SDK deliberately avoids, and would capture WebViews (login pages, third-party content) the host never intended to track.
- **Origins are a policy decision.** Only the host knows which origins are its own content; a default allowlist would be either useless or unsafe.
- **Timing is load-bearing.** Registrations only affect subsequent page loads, so the attach point must sit in the host's WebView-creation path — exactly where an explicit call naturally lives.

## Event Queue Persistence

Unsent events are automatically persisted to disk and recovered across app launches. This prevents event loss when the app is backgrounded, terminated, or encounters network issues.

**How it works:**

- Events are queued **in memory** during normal operation (no disk I/O on the hot path)
- The in-memory queue is **snapshotted to disk** when:
  - The app enters background (after attempting a network flush)
  - The app is about to terminate (best-effort)
  - The in-memory queue crosses 500 events or 2 MB (not configurable), or hits the memory cap (`maxQueueEvents` or 5 MB)
- On the next launch, once online, events on disk are sent straight from disk in batches, separately from the in-memory queue
- Events older than **7 days** are dropped when read back from disk to prevent stale data from being sent after extended offline periods
- The disk file is replaced as it drains; unsent events are written back if sending fails

**Storage details:**

- Location: `~/Library/Application Support/metarouter/disk-queue/queue.v1.json`
- Excluded from iCloud backup
- Atomic writes (no partial corruption)
- Resilient decoding: individual corrupt events are skipped rather than losing the entire snapshot

**Disk cap (`maxDiskEvents`):**

- Default `10000`. When the cap is exceeded, the oldest events on disk are dropped first (FIFO).
- Negative values are treated as `0` (persistence disabled), with a warning.
- Set `maxDiskEvents: 0` to **disable disk persistence entirely**. The SDK then runs as a purely in-memory pipeline:
  - No background flush to disk (events in memory at app-background or app-kill are **lost**)
  - No overflow writes while offline (memory cap is the only buffer)
  - No recovery across app launches
  - `maxQueueEvents` still applies — when the in-memory queue is full, the oldest event is dropped to make room (ring buffer)
  - On retry-after-failure, requeued events are inserted at the front; if that overflows the cap, the **newest** entries are dropped from the back so the retry events survive
- Disabling persistence is appropriate for apps that never want events to survive a process restart (e.g. strict privacy requirements or short-lived sessions). In all other cases, the default is recommended.

**`sentAt` semantics:** `sentAt` is stamped when the batch is prepared for sending. Each event's `timestamp` is set when the SDK processes the call, normally within milliseconds of it (for calls made before `initialize`, when the client becomes ready), so it records when the event happened even if the send goes out later. Events sent from disk receive a fresh `sentAt` on their next send attempt.

## Using the alias() Method

The `alias()` method connects an **anonymous user** (tracked by `anonymousId`) to a **known user ID**. It's used to link pre-login activity to post-login identity.

### When to Use alias()

Use `alias()` when a user **signs up** or **logs in for the first time**, and you want to connect their pre-login browsing activity to their new account.

**Primary use case:** Connecting anonymous browsing sessions to newly created user accounts.

### How It Works

```swift
analytics.alias(newUserId)
```

This sends an `alias` event to your analytics backend linking the current `anonymousId` to `newUserId`, telling it: "This anonymousId and this userId are the same person".

It does **not** set the `userId` on later events: call `identify()` too.

### Example: User Sign-Up Flow

```swift
// App starts - user is anonymous
let analytics = MetaRouter.Analytics.initialize(with: options)
// anonymousId: "abc-123" (auto-generated)

// User browses anonymously
analytics.track("Product Viewed", properties: ["productId": "XYZ"])
analytics.track("Add to Cart", properties: ["productId": "XYZ"])
// Both events tracked with anonymousId: "abc-123"

// User creates an account / signs up
analytics.alias("user-456")
// Sends alias event connecting: anonymousId "abc-123" → userId "user-456"

// Set the userId (and optionally traits) for later events
analytics.identify("user-456", traits: [
    "name": "John Doe",
    "email": "john@example.com"
])

// Future events now tracked as authenticated user
analytics.track("Purchase Complete", properties: ["orderId": "789"])
// Event includes: userId: "user-456", anonymousId: "abc-123"
```

### alias() vs identify()

| Method           | When to Use                                                     | What It Does                                                   |
| ---------------- | --------------------------------------------------------------- | -------------------------------------------------------------- |
| **`alias()`**    | **First-time sign-up/login** when connecting anonymous activity | Sends `alias` event to link anonymousId → userId (does not set userId) |
| **`identify()`** | Subsequent logins or updating user traits                       | Sets userId + sends `identify` event with user traits          |

### Best Practices

1. **First-time sign-up:** Call `alias()` to connect anonymous activity to the new account
2. **Subsequent logins:** Use `identify()` - no need to alias again
3. **Backend support:** Ensure your analytics backend supports alias events for merging user profiles
4. **One-time operation:** You typically only need `alias()` once per user - when they first create an account

### Real-World Example: E-Commerce App

```swift
// Day 1: Anonymous browsing
analytics.track("App Opened")
analytics.track("Product Viewed", properties: ["sku": "SHOE-123"])
analytics.track("Product Viewed", properties: ["sku": "SHIRT-456"])
// All tracked with anonymousId: "anon-xyz"

// User signs up
analytics.alias("user-789")
analytics.identify("user-789", traits: [
    "name": "Jane Doe",
    "email": "jane@example.com"
])

// User continues shopping (now authenticated)
analytics.track("Added to Cart", properties: ["sku": "SHIRT-456"])
analytics.track("Purchase", properties: ["total": 49.99])

// Your analytics platform can now show the complete customer journey:
// - Pre-signup activity (anonymous product views)
// - Post-signup activity (cart additions, purchase)
// - Full conversion funnel from anonymous → identified → converted
```

## Advertising ID (IDFA)

The SDK supports including advertising identifiers (IDFA - Identifier for Advertisers) in event context for ad tracking and attribution purposes.

### Usage

The MetaRouter SDK supports including the IDFA in your analytics events for ad tracking and attribution purposes. This is useful for marketing analytics, ad campaign measurement, and user acquisition tracking.

#### Prerequisites

1. **iOS 14.5+**: App Tracking Transparency (ATT) is required
2. **Info.plist**: Add `NSUserTrackingUsageDescription` to explain why you need tracking permission
3. **Frameworks**: Import `AppTrackingTransparency` and `AdSupport`

#### 1. Update Info.plist

Add the tracking usage description to your `Info.plist`:

```xml
<key>NSUserTrackingUsageDescription</key>
<string>We use your advertising identifier to measure ad campaign effectiveness and provide personalized experiences.</string>
```

#### 2. Request Tracking Authorization

Request permission before accessing the IDFA:

**Note**: The `setAdvertisingId()` method can be called any time while the SDK is initializing or running, even immediately after initialization. It is ignored after `reset()` (until the SDK is initialized again) or after a 401/403/404 disables the client. If called during initialization, the SDK will queue the operation and apply it once ready. The advertising ID is persisted to UserDefaults and will be automatically restored on subsequent app launches.

```swift
import AppTrackingTransparency
import AdSupport
import MetaRouter

// Request tracking authorization (typically in AppDelegate or SceneDelegate)
func requestTrackingPermission() {
    // Initialize MetaRouter first
    let options = InitOptions(
        writeKey: "your-write-key",
        ingestionHost: "https://your-ingestion-endpoint.com"
    )
    let analytics = MetaRouter.Analytics.initialize(with: options)

    ATTrackingManager.requestTrackingAuthorization { status in
        switch status {
        case .authorized:
            // Permission granted - get IDFA and set it
            let advertisingId = ASIdentifierManager.shared().advertisingIdentifier.uuidString
            analytics.setAdvertisingId(advertisingId)
        case .denied, .restricted, .notDetermined:
            // Permission not granted - don't include IDFA
            analytics.setAdvertisingId(nil)
        @unknown default:
            analytics.setAdvertisingId(nil)
        }
    }
}
```

#### 3. SwiftUI Example

```swift
import SwiftUI
import AppTrackingTransparency
import AdSupport
import MetaRouter

@main
struct MyApp: App {
    @StateObject private var analyticsManager = AnalyticsManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(analyticsManager)
                .onAppear {
                    // Request tracking permission after a brief delay
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                        requestTrackingAndInitialize()
                    }
                }
        }
    }

    func requestTrackingAndInitialize() {
        // Initialize analytics first
        analyticsManager.initialize()

        // Then request tracking permission and set IDFA
        ATTrackingManager.requestTrackingAuthorization { status in
            let advertisingId = status == .authorized
                ? ASIdentifierManager.shared().advertisingIdentifier.uuidString
                : nil
            analyticsManager.setAdvertisingId(advertisingId)
        }
    }
}

class AnalyticsManager: ObservableObject {
    private var analytics: AnalyticsInterface?

    func initialize() {
        let options = InitOptions(
            writeKey: "your-write-key",
            ingestionHost: "https://your-ingestion-endpoint.com"
        )
        analytics = MetaRouter.Analytics.initialize(with: options)
    }

    func setAdvertisingId(_ advertisingId: String?) {
        analytics?.setAdvertisingId(advertisingId)
    }

    func track(_ event: String, properties: [String: Any]? = nil) {
        analytics?.track(event, properties: properties)
    }
}
```

Once set, the `advertisingId` will be automatically included in the device context of all subsequent events:

```json
{
  "context": {
    "device": {
      "advertisingId": "your-advertising-id",
      "manufacturer": "Apple",
      "model": "iPhone15,2",
      ...
    }
  }
}
```

### Privacy & Compliance

⚠️ **Important**: Advertising identifiers are Personally Identifiable Information (PII). Before collecting advertising IDs, you must:

1. **Obtain User Consent**: Request explicit permission from users before tracking
2. **Comply with Regulations**: Follow GDPR, CCPA, and other applicable privacy laws
3. **App Store Requirements**:
   - iOS: Follow Apple's [App Tracking Transparency (ATT)](https://developer.apple.com/documentation/apptrackingtransparency) framework
   - Accurately declare data usage in your App Privacy details in App Store Connect

#### GDPR Compliance: Clearing Advertising ID

When users withdraw consent for advertising tracking (e.g., in response to a GDPR data subject request), you must stop collecting their IDFA. Use the `clearAdvertisingId()` method:

```swift
// User withdraws consent for advertising tracking
analytics.clearAdvertisingId()

// Analytics continues to work without IDFA
// Only anonymous ID and user ID will be included in events
analytics.track("checkout_completed", properties: ["order_id": "12345"])
```

**When to clear advertising ID:**

- User opts out of advertising tracking in your app settings
- User revokes ATT permission in iOS Settings
- Responding to GDPR "right to erasure" requests
- User unsubscribes from personalized advertising

**Note:** The `reset()` method also clears the advertising ID along with the other identity fields.

#### Best Practices

1. **Request permission contextually**: Explain the benefits before showing the ATT prompt
2. **Respect user choice**: Don't repeatedly ask if denied
3. **Update privacy policy**: Clearly state IDFA collection and usage
4. **App Store privacy label**: Declare IDFA under "Identifiers" in App Store Connect
5. **Handle nil gracefully**: Your analytics should work with or without IDFA
6. **Provide opt-out**: Give users an in-app way to withdraw consent and clear their advertising ID

#### Checking ATT Status

```swift
import AppTrackingTransparency

func checkTrackingStatus() -> ATTrackingManager.AuthorizationStatus {
    ATTrackingManager.trackingAuthorizationStatus
}
```

### Validation

The SDK validates advertising IDs before setting them:

- Must be a valid UUID format (parsed via `UUID(uuidString:)`), e.g. `"123E4567-E89B-12D3-A456-426614174000"`
- Invalid values are rejected and logged as warnings

## License

MIT
