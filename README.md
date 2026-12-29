# Age Range Probe

A small SwiftUI app for answering a practical question on a real iPhone. When you ask Apple for an age range at the 18 threshold, what does your app actually receive?

Tap **Check age range** to inspect the shared bounds, declaration and active parental controls. A refusal, an error and a shared range appear as separate outcomes. The probe also displays two independent eligibility queries. It makes no access decision for you.

## Run it on your iPhone

1. Open [AgeRangeProbe.xcodeproj](AgeRangeProbe.xcodeproj) in Xcode with an SDK that supports the included APIs. This project targets iPhone running iOS 26.4 or later, uses Swift 6 and was compiled with Xcode 27.3 (27C47).
2. Select the **AgeRangeProbe** target. Under **Signing & Capabilities**, select your own development team and replace `com.example.AgeRangeProbe` with a unique bundle identifier. Keep automatic signing on.
3. Confirm that [Declared Age Range](https://developer.apple.com/documentation/declaredagerange) is enabled for your target and provisioning profile. The included entitlements file requests only that capability.
4. Select a physical iPhone, run the app and tap **Check age range**. CloudKit setup, purchases and a separate server are unnecessary for this check.

No third-party dependencies, API keys or credentials are bundled. Signing requires your own Apple developer access. See [setup and testing](docs/TESTING.md) for optional CloudKit configuration and a comparison procedure.

## Reading a result

For example, these two shared ranges are possible observations. The system can omit a bound.

| lowerBound | upperBound | What the probe received |
| --- | --- | --- |
| 0 | 12 | A range ending at age 12 |
| 18 | nil | A range starting at age 18 with no upper bound supplied |

A declined request or failure gives you no usable age range. The API does not disclose an exact birthday. The displayed `communicationLimits` is the result of testing membership in an option set. It is independent of the age bounds.

## Try the same request inside your app

Enable the capability in your own target. The relevant SwiftUI code in [AgeRangeProbe.swift](AgeRangeProbe.swift) is:

```swift
@Environment(\.requestAgeRange) private var requestAgeRange

// Inside the async task started by the button, within do/catch
let answer = try await requestAgeRange(ageGates: 18)
```

Follow `run()` for the full switch, error handling and separate eligibility checks. Use the check in your own app when comparing results. This standalone probe has its own identity and sharing history.

## What the other buttons tell you

- **Check iCloud status** checks account availability for a dedicated container when configured. Otherwise the probe skips the request. It never reads CloudKit records.
- **Check StoreKit** displays verified signing environments for this app and counts its transactions. It makes no purchases. An empty history cannot establish the signed-in account.
- **Clear** empties the displayed results. Backgrounding the app also clears them. Apple may retain its own sharing choice. The probe has no analytics, persistent results log or export. Apple services may use the network.

A StoreKit sandbox transaction, a production CloudKit environment and an age response can coexist. None of those fields identifies the Apple account behind the age response. Avoid publishing unredacted device screenshots or error details.

## Licence

[MIT](LICENSE) © 2026 Ryan Shand. Keep the copyright and licence notice when reusing the code.
