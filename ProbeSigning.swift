import Foundation
import MachO

enum ProbeSigning {
    static let bundleID = Bundle.main.bundleIdentifier ?? ""
    static let containerID = "iCloud." + bundleID

    // A provisioning profile describes permissions the signature MAY include.
    // Inspect only the built probe's own signature. Never infer from Debug or StoreKit.
    static func environment(in entitlements: [String: Any]) -> String? {
        guard !bundleID.isEmpty,
              let services = entitlements["com.apple.developer.icloud-services"] as? [String],
              services.contains("CloudKit"),
              let containers = entitlements["com.apple.developer.icloud-container-identifiers"] as? [String],
              containers == [containerID],
              let name = entitlements["com.apple.developer.icloud-container-environment"] as? String,
              name == "Development" || name == "Production" else { return nil }
        return name
    }

    // Local diagnostic for this thin, arm64 iPhone target only. Read the XML mirror
    // of the code-signing entitlements. This is not a signature verifier. Unknown
    // formats (including DER-only signatures) must skip CloudKit before CKContainer.init.
    static func entitlements(at url: URL) -> [String: Any]? {
        guard let bytes = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        func word(_ offset: Int) -> UInt32 {
            bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
        }
        func big(_ offset: Int) -> Int { Int(UInt32(bigEndian: word(offset))) }

        var command = MemoryLayout<mach_header_64>.size
        guard bytes.count >= command, word(0) == MH_MAGIC_64 else { return nil }
        let end = command + Int(word(20)) // sizeofcmds
        guard end <= bytes.count else { return nil }
        while command + 8 <= end {
            let size = Int(word(command + 4))
            guard size >= 8, command + size <= end else { return nil }
            defer { command += size }
            guard word(command) == LC_CODE_SIGNATURE else { continue }
            guard size >= 16 else { return nil }
            let start = Int(word(command + 8))
            let length = Int(word(command + 12))
            guard length >= 12, start + length <= bytes.count,
                  big(start) == 0xfade0cc0 else { return nil } // embedded signature
            let limit = start + big(start + 4)
            let count = big(start + 8)
            guard limit <= start + length, start + 12 + count * 8 <= limit else { return nil }
            for index in 0..<count {
                let entry = start + 12 + index * 8
                guard big(entry) == 5 else { continue } // CSSLOT_ENTITLEMENTS
                let blob = start + big(entry + 4)
                guard blob + 8 <= limit, big(blob) == 0xfade7171 else { return nil }
                let finish = blob + big(blob + 4)
                guard finish > blob + 8, finish <= limit else { return nil }
                let xml = bytes.subdata(in: (blob + 8)..<finish)
                return try? PropertyListSerialization.propertyList(from: xml, format: nil) as? [String: Any]
            }
            return nil
        }
        return nil
    }
}
