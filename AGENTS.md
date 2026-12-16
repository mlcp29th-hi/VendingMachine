# Project conventions

These apply to all work in this repository. Rules specific to OpenSpec are in `openspec/config.yaml`.

## Test-driven development

1. **Red:** write a test for the new behavior and watch it fail on its expectation. A compile error does not count, so add a minimal stub if a type or method is missing.
2. **Green:** write only enough code to pass the test, then run all unit tests.
3. **Refactor:** clean up without changing behavior, keeping all unit tests passing.

- To fix a bug, first add a test that reproduces it.
- Never weaken, skip or delete a test to get a pass. If a test is wrong, explain why and fix it as its own step.
- Project settings, assets and pure layout need no failing test first, but say how you checked them.
- Put business logic in types that can be tested without SwiftUI or a persistent store.
- Write unit tests with Swift Testing (`@Test`, `#expect`) in `Features/Tests/FeaturesTests`, using TCA's `TestStore` for reducers. Use XCTest only for UI tests in `VendingMachineUITests`.

## Running unit tests

The `Features` package is iOS-only, so `swift test` and macOS destinations do not work. Run the tests on an iOS Simulator. `-skipMacroValidation` is needed because TCA's macros have not been trusted in Xcode.

```bash
R="$(mktemp -d)/unit.xcresult"
cd Features && xcodebuild test -scheme Features \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -skipMacroValidation -resultBundlePath "$R" -quiet
xcrun xcresulttool get test-results summary --path "$R"
```

`xcodebuild` does not print why a test failed. Read `failureText` in the summary instead.

## Commits

- Make several small commits, one per behavior, never one large commit at the end.
- Keep a test and the code that passes it in the same commit, so that every commit passes all unit tests. Commit refactors separately.
- Write titles as Conventional Commits without a scope, in at most 50 characters including the type: `feat: reject unsupported coins`, not `feat(coins): reject unsupported coins`.

## Branches and pull requests

Every change reaches `develop` through a pull request. Never commit or merge to `develop` or `main` directly, and do not open a pull request into `main` unless the user asks for one.

1. Create a branch from `develop`, named `<type>/<short-description>` with the same types as commits, except that features use `feature/`: `feature/coin-insertion`, `fix/change-rounding`.
2. Commit the work to that branch and open a pull request into `develop`. GitHub suggests `main`, so set the base yourself: `gh pr create --base develop`.
3. If the work is an OpenSpec change, archive it on the same branch before the pull request is merged, so that `develop` gets the code and the updated specs together.
4. Merge the pull request once all unit tests pass.
