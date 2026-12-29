import SwiftUI
import Combine
import DeclaredAgeRange
import CloudKit
import StoreKit

@main
struct AgeRangeProbeApp: App {
    var body: some Scene {
        WindowGroup { Probe() }
    }
}

private struct Field: Identifiable {
    let id: String
    let value: String
    init(_ title: String, _ value: String) {
        self.id = title
        self.value = value
    }
}

@MainActor
private final class ScreenState: ObservableObject {
    @Published var response: [Field] = []
    @Published var context: [Field] = []
    @Published var cloud: [Field] = []
    @Published var store: [Field] = []
    @Published var checkingCloud = false
    @Published var checkingStore = false
    @Published var running = false
    var cloudTask: Task<Void, Never>?
    var storeTask: Task<Void, Never>?
    @Published var generation = 0
}

private struct Probe: View {
    @Environment(\.requestAgeRange) private var requestAgeRange
    @Environment(\.scenePhase) private var phase
    @StateObject private var state = ScreenState()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button(action: run) {
                        HStack {
                            if state.running { ProgressView() }
                            Text(state.running ? "Checking..." : "Check age range")
                        }
                        .frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(state.running)
                } header: {
                    Text("requestAgeRange(ageGates: 18)").textCase(nil).font(.system(.footnote, design: .monospaced))
                } footer: {
                    Text("Results stay in memory until you clear them or leave the app. Apple may remember a sharing choice.")
                }
                if !state.response.isEmpty { fields("Apple response", state.response) }
                if !state.context.isEmpty { fields("Separate eligibility checks", state.context) }

                Section {
                    Button(state.checkingCloud ? "Checking iCloud..." : "Check iCloud status", action: checkCloud)
                        .disabled(state.checkingCloud)
                } header: {
                    Text("CloudKit")
                } footer: {
                    Text("Checks iCloud availability for this probe only. No records are read.")
                }
                if !state.cloud.isEmpty { fields("CloudKit response", state.cloud) }

                Section {
                    Button(state.checkingStore ? "Checking StoreKit..." : "Check StoreKit", action: checkStore)
                        .disabled(state.checkingStore)
                } header: {
                    Text("StoreKit")
                } footer: {
                    Text("Only this app's transactions. An empty result cannot establish which account is signed in or whether a different app has an active subscription.")
                }
                if !state.store.isEmpty { fields("StoreKit response", state.store) }
            }
            .navigationTitle("Age Range Probe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Clear") { clear() }
                    .disabled(!state.running && !state.checkingCloud && !state.checkingStore &&
                              state.response.isEmpty && state.context.isEmpty && state.cloud.isEmpty && state.store.isEmpty)
            }
        }
        .privacySensitive()
        .overlay {
            if phase != .active { Color(uiColor: .systemBackground).ignoresSafeArea() }
        }
        .onChange(of: phase) { _, next in
            if next == .background { clear() }
        }
    }

    private func fields(_ title: String, _ rows: [Field]) -> some View {
        Section(title) {
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: row.id).font(.caption).foregroundStyle(.secondary)
                    Text(verbatim: row.value).font(.system(.body, design: .monospaced))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func clear() {
        state.generation += 1
        state.cloudTask?.cancel()
        state.storeTask?.cancel()
        state.cloudTask = nil
        state.storeTask = nil
        state.checkingCloud = false
        state.checkingStore = false
        state.cloud = []
        state.store = []
        state.response = []
        state.context = []
    }

    private func details(_ error: any Error) -> String {
        let ns = error as NSError
        return "\(String(describing: error))\n\(ns.domain) (\(ns.code))\n\(ns.localizedDescription)"
    }

    private func run() {
        guard !state.running else { return }
        state.response = []
        state.context = []
        state.running = true
        let current = state.generation
        Task { @MainActor in
            defer { state.running = false }
            do {
                let answer = try await requestAgeRange(ageGates: 18)
                guard current == state.generation else { return }
                switch answer {
                case let .sharing(range):
                    let controls = range.activeParentalControls
                    state.response = [
                        Field("Response", ".sharing"),
                        Field("lowerBound", range.lowerBound.map(String.init) ?? "nil"),
                        Field("upperBound", range.upperBound.map(String.init) ?? "nil"),
                        Field("ageRangeDeclaration", range.ageRangeDeclaration.map { String(describing: $0) } ?? "nil"),
                        Field("activeParentalControls", "\(controls) (rawValue: \(controls.rawValue))"),
                        Field("communicationLimits", String(controls.contains(.communicationLimits)))
                    ]
                case .declinedSharing:
                    state.response = [Field("Response", ".declinedSharing"), Field("Age range", "No range returned")]
                @unknown default:
                    state.response = [Field("Response", "Unrecognised response")]
                }
            } catch {
                guard current == state.generation else { return }
                state.response = [Field("Request error", details(error))]
            }

            // Neither query affects whether we make the age request or how we display it.
            let service = AgeRangeService.shared
            let eligible: String
            do { eligible = String(try await service.isEligibleForAgeFeatures) }
            catch { eligible = details(error) }
            guard current == state.generation else { return }
            state.context = [Field("isEligibleForAgeFeatures", eligible)]
            let features: String
            do {
                let set = try await service.requiredRegulatoryFeatures
                features = "[" + set.map { String(describing: $0) }.sorted().joined(separator: ", ") + "]"
            } catch { features = details(error) }
            guard current == state.generation else { return }
            state.context.append(Field("requiredRegulatoryFeatures", features))
        }
    }
}

private extension Probe {
    func checkCloud() {
        guard !state.checkingCloud, phase == .active else { return }
        state.cloud = [Field("Probe bundle", ProbeSigning.bundleID)]
        guard !ProbeSigning.bundleID.isEmpty,
              let url = Bundle.main.executableURL,
              let entitlements = ProbeSigning.entitlements(at: url),
              let environment = ProbeSigning.environment(in: entitlements) else {
            state.cloud += [
                Field("Signed environment", "Unavailable"),
                Field("Account status", "Skipped. This optional check requires CloudKit with only \(ProbeSigning.containerID) and a readable signed environment.")
            ]
            return
        }

        state.cloud += [Field("Container", ProbeSigning.containerID),
                        Field("Environment from app signature", environment)]
        let current = state.generation
        state.checkingCloud = true
        state.cloudTask = Task { @MainActor in
            let result: Field
            do {
                let status = try await CKContainer(identifier: ProbeSigning.containerID).accountStatus()
                let label: String = switch status {
                case .available: ".available"
                case .noAccount: ".noAccount"
                case .restricted: ".restricted"
                case .temporarilyUnavailable: ".temporarilyUnavailable"
                case .couldNotDetermine: ".couldNotDetermine"
                @unknown default: "Unknown status (\(status.rawValue))"
                }
                result = Field("Account status", label)
            } catch {
                result = Field("Account status error", serviceError(error))
            }
            guard current == state.generation, !Task.isCancelled else { return }
            state.cloud.append(result)
            state.checkingCloud = false
            state.cloudTask = nil
        }
    }

    func serviceError(_ error: any Error) -> String {
        let ns = error as NSError
        return "\(ns.domain) (\(ns.code))"
    }

    func checkStore() {
        guard !state.checkingStore, phase == .active else { return }
        let current = state.generation
        state.store = [Field("Probe bundle", ProbeSigning.bundleID)]
        state.checkingStore = true
        state.storeTask = Task { @MainActor in
            let app: String
            do {
                switch try await AppTransaction.shared {
                case .verified(let transaction) where transaction.bundleID == ProbeSigning.bundleID:
                    app = "Verified: \(transaction.environment.rawValue)"
                case .verified: app = "Different bundle. Ignored."
                case .unverified: app = "Unverified. Environment withheld."
                }
            } catch {
                app = "Unavailable: \(serviceError(error))"
            }
            guard current == state.generation, !Task.isCancelled else { return }
            state.store.append(Field("App transaction environment", app))
            let currentSummary = await summary(StoreKit.Transaction.currentEntitlements)
            guard current == state.generation, !Task.isCancelled else { return }
            state.store.append(Field("Current IAP entitlements", currentSummary))
            let history = await summary(StoreKit.Transaction.all)
            guard current == state.generation, !Task.isCancelled else { return }
            state.store.append(Field("IAP history (includes inactive transactions)", history))
            state.checkingStore = false
            state.storeTask = nil
        }
    }

    func summary(_ sequence: StoreKit.Transaction.Transactions) async -> String {
        var counts: [String: Int] = [:]
        var unverified = 0
        var other = 0
        for await result in sequence {
            if Task.isCancelled { return "" }
            switch result {
            case .verified(let transaction) where transaction.appBundleID == ProbeSigning.bundleID:
                counts[transaction.environment.rawValue, default: 0] += 1
            case .verified: other += 1
            case .unverified: unverified += 1
            }
        }
        var lines = counts.keys.sorted().map { "\($0): \(counts[$0, default: 0]) verified" }
        if unverified > 0 { lines.append("Unverified: \(unverified) ignored") }
        if other > 0 { lines.append("Other bundle: \(other) ignored") }
        if counts.isEmpty { lines.append("No verified probe transactions. Environment unknown.") }
        return lines.joined(separator: "\n")
    }
}
