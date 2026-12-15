# Proposal

## Why

VendingMachine is still Xcode's SwiftData app template, with no structure for real features yet. Before the first vending-machine behavior is built, the project should adopt the structure proven in the Archery app. Under it, a thin app target links a local `Features` Swift package built with The Composable Architecture (TCA). Each feature is then a reducer that can be tested with `TestStore`, without SwiftUI or a persistent store, as `AGENTS.md` requires.

## What Changes

- Add a local Swift package at `Features/` that targets iOS 26 only. It holds a `Features` library and a `FeaturesTests` test target, and depends on TCA 1.26.0, pinned exactly.
- Add an empty root feature, `AppFeature` with `AppView`, as the place where later features attach. Add one `TestStore` smoke test that proves the package, TCA and the test target are wired together.
- Move the `@main` app entry point into the package, and link the package into the `VendingMachine` app target.
- **BREAKING** Remove the SwiftData template code: `ContentView.swift`, `Item.swift` and the SwiftData-based `VendingMachineApp.swift` in the app target.
- **BREAKING** Make every target iOS-only by dropping macOS and visionOS support.
- **BREAKING** Move unit tests from `VendingMachineTests` to `Features/Tests/FeaturesTests`, run on an iOS Simulator instead of macOS. Rewrite the unit-test sections of `AGENTS.md` to match.
- Not in scope: persistence (SQLiteData or SwiftData) and any vending-machine behavior. Each comes in a later change, when it is first needed.

## Capabilities

### New Capabilities

None. This change restructures the project and adds no behavior, so it sets `skip_specs: true`.

### Modified Capabilities

None.

## Impact

- **Code:** adds the `Features/` package. Removes the template sources in `VendingMachine/`. `VendingMachineTests` and `VendingMachineUITests` are left as they are.
- **Project:** `VendingMachine.xcodeproj/project.pbxproj` gets a local package reference and the iOS-only build settings. A new `Package.resolved` is committed under `VendingMachine.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/`.
- **Dependencies:** `swift-composable-architecture` 1.26.0 and the packages it depends on.
- **Workflow:** the unit test command in `AGENTS.md` changes, and running tests now needs an iOS Simulator.
