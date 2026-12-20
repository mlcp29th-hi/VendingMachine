# Design

## Context

See `proposal.md` for the motivation and `specs/` for the required behavior. These facts shape the approach:

- iOS reports beacons through Core Location, not Core Bluetooth, and does not say which Bluetooth peripheral a beacon belongs to.
- With "Always" location access, iOS starts a closed app in the background when a monitored beacon appears. The app then has only a few seconds to act.
- The HM-10 normally stops advertising while connected, so every connection looks like the user leaving and arriving again.
- `AppFeature.State` is an enum with one case per screen. The connection screen starts scanning when it appears, and `DiscoveredMachine` carries the machine's name.
- This change is built after `release-idle-machine`, which adds one release path in `AppFeature`.

The real module was tested with the current app. It supports iBeacon, the app's scan for `FFE0` still finds it in that mode, and the app can connect again after a disconnect. It is listed as `VM-07`.

A temporary test on an iPhone on 2026-12-17, switching the machine off and on, showed:

| App before the test | Arriving and leaving reported | Reports per event in the log |
|---|---|---|
| Open | Yes | 1 |
| In the background | Yes | 1 at first, 2 when repeated |
| Stopped from Xcode | Yes, iOS started the app | 2, in the same second |
| Closed from the app switcher | Yes, iOS started the app | 2, in the same second |

In the last two cases iOS started the app to report leaving, and the same process then received the arrival. Why events can come twice is unknown, so the app must expect it in any state. The author later checked how long iOS takes to report a change, and how soon the beacon returns after a session. The figures were not recorded here.

## Goals / Non-Goals

**Goals:**
- Keep every decision (when to alert, when to connect) in code that is tested without a beacon.
- Keep all IDs in one place.

**Non-Goals:**
- Instant or distance-based detection. iOS decides when a beacon counts as arrived or gone.
- Removing an alert when the user walks away without opening it.

## Decisions

### The app's own code posts the notification

`CLMonitor` reports the arrival, the app checks the repeat limit, and then posts a local notification. This needs "Always" access.

*Alternative considered:* `UNLocationNotificationTrigger`, where iOS shows the notification without running the app. It needs only "While Using" access. But no app code runs, so the app could not stop an alert right after a purchase, and whether the trigger works reliably with beacon regions was not confirmed.

### IDs live in one value

`MachineBeacon.vm07` holds the UUID, major, minor and machine name. The monitor, the notification and the search after the tap all read it. The name is the link between the beacon and the Bluetooth connection.

### Two thin clients around iOS

Both are `@DependencyClient` structs. Their live values make no decisions.

| Client | Endpoints | Live implementation |
|---|---|---|
| `BeaconClient` | `events`, `authorization`, `stop` | `CLMonitor` with a `BeaconIdentityCondition`, and a `CLServiceSession` that requires "Always" |
| `NotificationClient` | `requestAuthorization`, `isAuthorized`, `post`, `taps`, `isAppActive` | `UNUserNotificationCenter` and its delegate |

- `events` is a stream of `.arrived` and `.left`. Subscribing opens the monitor and the session, which also asks for location access if needed.
- `taps` buffers, because a tap that starts the app arrives before any reducer listens. The delegate is therefore set in the app's initializer.
- All alerts use one notification identifier, so a new alert replaces the old one.
- In the Simulator and in previews, `events` stays silent.

*Alternative considered:* `CLLocationManager` region monitoring, the older API. It is marked as to be deprecated, but remains the fallback behind the same `BeaconClient` if `CLMonitor` proves unreliable.

### `AppFeature` listens from the moment the process starts

The app's initializer creates the store and sends `appLaunched`. It cannot wait for a view, because iOS may start the app in the background without showing one. `appLaunched` subscribes to taps, and to beacon events if alerts are on. The subscriptions do not depend on the current screen.

`AppFeature` is the only owner of the beacon subscription. When the user changes the switch, `AlertSettingsFeature` reports it through a delegate action, which `ConnectFeature` passes on. `AppFeature` then subscribes, or cancels the subscription and calls `stop`.

```mermaid
sequenceDiagram
    participant I as iOS
    participant A as AppFeature
    participant C as ConnectFeature
    I->>A: arrived (app started in the background)
    A->>A: alerts on, app not active, limit passed?
    A->>I: post notification
    I->>A: tap
    A->>C: look for VM-07
    C->>C: scan finds VM-07
    C->>C: connect as if it had been selected
```

### A pure policy decides about repeats

`NearbyAlertPolicy` takes the current date, the start of the quiet period and the limit, and returns whether to alert. The quiet period starts again when an alert is posted, when a connection is made, and whenever a connection ends, for any reason. The start counts too, because an app that is closed from the app switcher while connected cannot record the end. One stored date is enough, because the later event always overwrites the earlier one.

The date, the limit and the on/off choice are stored with `@Shared(.appStorage)`, which comes with TCA and is isolated in tests. The limit is applied when the beacon arrives, not when the alert was shown, so changing it takes effect at once. Even with no limit, an arrival within 5 seconds of the stored date is ignored, because iOS was seen to report one arrival twice. A stored date in the future, after the clock was changed, is treated as no quiet period.

### The search after a tap belongs to `ConnectFeature`

`ConnectFeature.State` gains an optional `target` name. When a scan result contains it, the reducer clears it and runs the same code as a tap on the list. A 10-second timer, a tap on any machine, unavailable Bluetooth, or the app going to the background also clear it. The timer adds the notice "VM-07 was not found. Someone else may be using it."

Clearing it in the background matters because `release-idle-machine` starts its release checks only if a connection exists or is being made when the user leaves. A search that went on could connect later and keep the machine from everyone else. `AppFeature` clears the target when it handles `enteredBackground`.

A tap on the alert replaces an older notice on the connection screen. It is ignored when a connection exists or is being made.

### Settings are a sheet on the connection screen

`AlertSettingsFeature` is presented from `ConnectFeature`. It has the toggle, the repeat limit and the permission message, which is computed in state. Permissions are read again when the app becomes active, since the user may return from the Settings app. The repeat limit is visible to every user rather than hidden in debug builds, because the demo may run a release build.

### How it is tested

- **Policy:** plain tests with fixed dates.
- **Reducers:** `TestStore` with a `TestClock`, a fixed `date`, in-memory app storage, and streams the test controls for beacon events and taps. A recording `post` proves that an alert was or was not shown, and a `connect` that fails the test proves that nothing connected.
- **Live clients:** by hand on an iPhone with the real machine, or with a second device simulating the beacon.

## Risks / Trade-offs

- [iOS reports the beacon too slowly for a demo] → Measure it in group 1 and plan the demo around it.
- [`CLMonitor` does not always start the closed app; developers have reported such problems on recent iOS versions] → It worked in the first test, which tried each case once. Check it again in group 9. Fall back to region monitoring behind `BeaconClient`.
- [The user grants only "While Using" access] → Alerts cannot work while the app is closed. The settings screen says so, and the app works as before.
- [iOS offers "Always" only in a second prompt, or later] → Set it in the Settings app before a demo.
- [A phone that was next to the machine all along gets no alert] → For a demo, turn the beacon off until iOS reports that it is gone, then on again. The time this takes must be measured on the demo phone.
- [Someone else connects between the alert and the tap] → The search ends after 10 seconds with a message.
- [iOS remembers the module's old name after it is renamed] → The app already prefers the advertised name. If that name is missing in iBeacon mode, `VM-07` may not be recognized, so check this on each demo phone. The test phone lists it as `VM-07`.
- [The phone was restarted and not yet unlocked] → Stored settings may be unavailable and no alert is shown. Accepted.
