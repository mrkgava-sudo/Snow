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

Pushes to `main` and manual workflow dispatch run the iOS build on GitHub Actions. The workflow compiles an arm64 device dylib using the Xcode iPhoneOS SDK, packages it as `Snow_1.0.0_iphoneos-arm.deb`, and uploads both files as artifacts.

## Injection

**Jailbreak:** install `Snow_1.0.0_iphoneos-arm.deb` with a package manager such as Sileo or Zebra on a jailbroken device with ElleKit or MobileSubstrate. The package installs the library and its injection filter under `/Library/MobileSubstrate/DynamicLibraries`.

**Non-jailbreak signing:** the `.deb` is not an IPA and cannot grant a jailed app permission to load an arbitrary system tweak. If iSign offers a Debian-package installer, it can only install the package in an environment where tweak injection and the required substrate are already supported. Otherwise, use the `Snow.dylib` artifact and an app-injection/signing workflow for a compatible app. Compatibility depends on the target app, iOS version, signing method, and injection tool.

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
