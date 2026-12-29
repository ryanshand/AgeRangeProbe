# Setting up and testing Age Range Probe

## Configure the target

The sample uses automatic signing and a placeholder bundle identifier. Select your team, a unique bundle ID and a connected iPhone running iOS 26.4 or later. Check that the signed profile includes [Declared Age Range](https://developer.apple.com/documentation/declaredagerange). If signing fails, check the selected team, App ID and capabilities before debugging the API. Never commit signing identities, profiles, account details or private keys.

### Optional iCloud check

For this check alone, add iCloud in Signing & Capabilities, enable CloudKit and select a single dedicated container named `iCloud.<your bundle identifier>`. For example, bundle ID `org.example.MyProbe` pairs with `iCloud.org.example.MyProbe`. Rebuild with your team’s profile. No database schema or iCloud records are needed.

[ProbeSigning.swift](../ProbeSigning.swift) looks for the XML entitlements in the running app’s thin 64-bit Mach-O executable. It checks for CloudKit, a single matching container and an explicit Development or Production value. If any piece is missing, including an unreadable or DER-only signature, the UI reports a skipped check. This diagnostic does not verify the authenticity of a signature. Never use it to authorise access.

### Optional StoreKit check

The StoreKit button reads the app transaction, current entitlements and history separately. Only verified transactions matching the running bundle ID contribute environment values. History may overlap active entitlements. Leave the scheme’s StoreKit Configuration at None when comparing Apple environments. You do not need to buy anything. A TestFlight comparison requires your own App Store Connect app, matching App ID, distribution signing and tester access.

## Reproduce a comparison

1. On a physical test device, note the OS, installation method, app version, bundle identifier and selected test scenario. Omit names, account identifiers and credentials.
2. Run a development build. Tap **Check age range** and record the response type, any bounds, declaration, parental control flags and the two separate eligibility results. Observe whether the system presented a prompt.
3. Repeat with a different age scenario and, where the system offers it, decline sharing. A declined response should display no range. An error should appear separately. Treat unexpected results as observations and avoid inferring which account Apple consulted.
4. Tap **Clear**. Background and return to the app during a check. Confirm old fields do not reappear. This does not clear Apple’s own choices.
5. With the default target, **Check iCloud status** should skip. Configure the optional container above to check availability. Exercise **Check StoreKit** separately. Neither of these checks should replace an age result.
6. If comparing a TestFlight copy, repeat on the same device with the same threshold and record the differences. Do not infer that an age test override was active from a StoreKit sandbox label. This probe cannot prove how another bundle handled its own request.

## Local checks on macOS

From the project root run the following with Xcode selected.

```sh
./Tests/check.sh
```

This builds Debug and Release for generic iOS with signing disabled and runs local tests of the container and environment checks. No accounts, phone or external services are used. These tests cannot exercise a real Apple consent prompt, App Store transaction or signed iCloud account check. Use the device procedure above for those.

The project is a diagnostic example. It implements neither a parental approval workflow nor an age verification or compliance guarantee.
