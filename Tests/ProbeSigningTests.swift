import Foundation

@main
struct ProbeSigningTests {
    static func main() {
        let services = "com.apple.developer.icloud-services"
        let containers = "com.apple.developer.icloud-container-identifiers"
        let route = "com.apple.developer.icloud-container-environment"
        let bundle = "org.example.CommunityProbe"
        precondition(ProbeSigning.bundleID == bundle)
        let values: [String: Any] = [
            services: ["CloudKit"],
            containers: ["iCloud." + bundle],
            route: "Development"
        ]
        precondition(ProbeSigning.environment(in: values) == "Development")
        var production = values
        production[route] = "Production"
        precondition(ProbeSigning.environment(in: production) == "Production")
        let rejected: [[String: Any]] = [
            [:], [services: ["NotCloudKit"]], [containers: ["iCloud.org.example.Other"]],
            [containers: ["iCloud." + bundle, "iCloud.org.example.Other"]],
            [route: "Sandbox"], [route: 1], [containers: "iCloud." + bundle]
        ]
        for change in rejected {
            let fixture = change.isEmpty ? [:] : values.merging(change) { _, v in v }
            precondition(ProbeSigning.environment(in: fixture) == nil)
        }
        let source = URL(fileURLWithPath: #filePath)
        precondition(ProbeSigning.entitlements(at: source) == nil)
        print("Passed bundle identity, both CloudKit routes, seven rejection cases and non-executable input.")
    }
}
