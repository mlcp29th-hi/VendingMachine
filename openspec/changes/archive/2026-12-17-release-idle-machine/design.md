# Design

## Context

See `proposal.md` for the motivation and `specs/` for the required behavior. These facts shape the approach:

- `AppFeature.State` is an enum with one case per screen, and has no room for data shared between screens.
- `AppFeature` already closes the link on request: it stops listening to machine events first, then calls `machineClient.disconnect()`, so that its own disconnect is not reported as a lost connection.
- `ShopFeature.State.isPurchaseInProgress` covers both waiting for the reply and dispensing. The machine answers within 2 seconds or the link closes, and the dispensing message lasts 4 seconds, so a purchase ends within about 6 seconds.
- The app declares no Bluetooth background mode. iOS suspends it shortly after it goes to the background unless it asks for extra time, which is typically about 30 seconds.

## Goals / Non-Goals

**Goals:**
- Release the machine through one path, whatever the reason.
- Test every timing rule without waiting and without UIKit.

**Non-Goals:**
- Staying connected or exchanging data in the background beyond the few seconds needed to finish.
- Warning the user before an idle disconnect. The message afterwards and one tap to reconnect are enough.

## Decisions

### One release path in `AppFeature`

A private helper replaces the current code for `disconnectRequested`. It sets the state to `.connect` with an optional notice, cancels the event subscription and the balance checks, and calls `disconnect()`. Four callers use it:

| Reason | Notice |
|---|---|
| User taps Disconnect | None |
| User logs out | None |
| Login screen idle | "Disconnected because the login screen was not used." |
| App in the background | "Disconnected because you left the app." |

`ConnectFeature.Notice` gains `.releasedWhenIdle` and `.releasedInBackground(purchaseMessage: String?)`. The second puts the shop's `purchaseMessage` in front of its own text. Without it, a refund that arrived in the background would disappear with the shop screen.

Logging out during a purchase stays allowed. `LOGOUT` is sent only after the purchase is answered, and the app already ignored refunds after a logout. The balance after the next login is correct either way.

### The login screen owns its idle timer

`LoginFeature` starts a 30-second `continuousClock` sleep when the screen appears, and restarts it on every binding change and every refused attempt. Submitting cancels it, so a pending request is never cut off. When it ends, it sends a new delegate action, `idleTimedOut`, and `AppFeature` releases the machine. `AppFeature` cancels the timer whenever it leaves the login screen, as it already does for the shop's balance checks.

The shop screen needs no timer of its own. The machine logs an idle user out after 2 minutes, the next balance check notices, and the login screen's timer then applies.

*Alternative considered:* a timer on the shop screen. It would duplicate the machine's rule and could disagree with it.

### Background release is a repeated check

`AppView` observes `scenePhase` and sends `enteredBackground` for `.background` and `becameActive` for `.active`. It ignores `.inactive`, which also occurs for Control Center and incoming calls.

`enteredBackground` starts one effect that waits 5 seconds and then sends `releaseCheck` every second. `becameActive` cancels it. Each check looks at the current screen:

```mermaid
flowchart TD
    Check[releaseCheck] --> Screen{Screen}
    Screen -->|connect, not connecting| Stop[Stop checking]
    Screen -->|connect, connecting| Wait[Check again in 1 s]
    Screen -->|shop, purchase in progress| Wait
    Screen -->|login, or shop without a purchase| Release[Release, then stop]
```

Reading the state at each check means that no "in background" flag is needed, so `AppFeature.State` stays an enum. It also covers a connection that completes in the background. The loop always ends: connecting gives up after 10 seconds and a purchase ends in about 6.

No effect starts on the connection screen when nothing is being connected.

*Alternative considered:* reacting to each event that ends a purchase or a connection while in the background. It would be exact to the moment, but every such event would need to know about the background.

### `BackgroundTimeClient` keeps the app running

A new dependency with one endpoint wraps iOS's request for background time:

```swift
var hold: @Sendable (_ operation: @escaping @Sendable () async -> Void) async -> Void
```

The live value calls `UIApplication.beginBackgroundTask`, runs the operation, and always calls `endBackgroundTask`, including on cancellation and in the expiration handler. The preview value just runs the operation. Tests use a version that runs it and records that it was used.

The check loop runs inside `hold`. On release, `disconnect()` finishes before the loop is cancelled, so the time is not given back too early.

*Alternative considered:* the `bluetooth-central` background mode. It wakes the app for Bluetooth events, not timers, and suggests a background feature that the app does not have.

### How it is tested

- **Reducers:** `TestStore` with a `TestClock`, a recording `machineClient.disconnect` and the test version of `hold`. "Still connected" means that `disconnect` was not called and the screen did not change.
- **Messages and the hint:** computed in state (`Notice.message`, `ConnectFeature.State.searchHint`), so they are checked without SwiftUI.
- **`scenePhase` wiring and the live `hold`:** by hand in the Simulator with the simulated machine, then on an iPhone with the real one.

Two groups of existing tests change. Tests that expect the login screen after logout follow the changed requirement. Login tests with a refused attempt need a `TestClock`, because a refusal now restarts the timer. What they check stays the same.

## Risks / Trade-offs

- [iOS grants less background time than needed, or none] → The app is suspended and may stay connected. If it runs again, the check releases the machine, unless the user has come back. The machine still logs the user out after 2 minutes, so the account is safe, but the machine stays blocked. Check on a real iPhone.
- [A quick look at another app takes longer than 5 seconds] → The user must connect and log in again. The delay is one constant.
- [The app is killed or crashes while connected] → iOS is expected to close the link. Include it in the hardware check.
- [The module takes a moment to advertise again] → The connection screen keeps searching, so the machine appears when it is ready.
- [A user who reads slowly is disconnected after 30 seconds on the login screen] → The notice explains it and one tap reconnects. The limit is one constant.
