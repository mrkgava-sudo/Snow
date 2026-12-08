# Snow ❄️

A jailbreak-free, per-app winter overlay for iOS. Snow is built as an injectable dynamic library for apps you own or are authorized to modify, including workflows based on E-Sign and LiveContainer.

> **Scope:** iOS does not provide third-party apps with a supported global overlay API. Snow renders only inside the host app process after the library is injected. It does not overlay SpringBoard or unrelated apps.

## Features

- Transparent, touch-through overlay window attached to the host app's active scene.
- Procedural snow particles with varied size, drift, rotation, wind, and inertial response.
- Motion-aware gravity using Core Motion when available.
- Small animated snowman that peeks from the lower-right corner, pauses, and retreats.
- Gradually thickening snow caps on standard navigation, tab, toolbar, and search bars.
- Touch-through overlay window so normal app controls remain interactive.
- Runtime-safe lifecycle: scene/window discovery, duplicate prevention, and display-link cleanup.
- GitHub Actions build for an arm64 iOS dynamic library.

## Build

Pushes to `main` and manual workflow dispatch run the iOS build on GitHub Actions. The workflow compiles an arm64 device dylib using the Xcode iPhoneOS SDK and uploads `Snow.dylib` as an artifact.

## Injection

Inject the built `Snow.dylib` into a compatible app bundle during a signing workflow. The host app must be re-signed after modification. Compatibility depends on the target app, iOS version, signing method, and injection tool. LiveContainer and E-Sign workflows are not identical; this repository produces the library, not a universal installer.

## Project layout

- `Sources/Snow/SnowEntry.m` — library entry point and host-app lifecycle.
- `Sources/Snow/SnowOverlayView.m` — transparent overlay, particle simulation, motion, and snowman animation.
- `Sources/Snow/SnowOverlayView.h` — overlay interface.
- `Sources/Snow/SnowSettings.h/.m` — runtime settings API backed by `NSUserDefaults`.
- `.github/workflows/build.yml` — reproducible device build.

## License

MIT. See [LICENSE](LICENSE).


## Runtime settings API

Import `SnowSettings.h` from code in the host app or an authorized companion component:

- `[SnowSettings setIntensity:1.35]` — snow density, clamped to 0.25–2.0.
- `[SnowSettings setWindStrength:0.8]` — wind and tilt response, clamped to 0.0–2.0.
- `[SnowSettings setSnowmanEnabled:NO]` — hide the snowman.
- `[SnowSettings setAccumulationEnabled:NO]` — disable snow caps on bars.

Defaults are persisted through the host app's standard user defaults. No preferences screen is included yet.
