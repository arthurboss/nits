import Foundation

public enum IdentityResolver {
    /// Keys that map to more than one currently connected display.
    ///
    /// Identical panels without distinct serials must not have settings applied
    /// automatically; callers surface these as ambiguous instead.
    public static func ambiguousKeys(for identities: [DisplayIdentity]) -> Set<String> {
        var counts: [String: Int] = [:]
        for identity in identities {
            counts[identity.persistenceKey, default: 0] += 1
        }
        return Set(counts.compactMap { $0.value > 1 ? $0.key : nil })
    }

    public static func isAmbiguous(_ identity: DisplayIdentity, among identities: [DisplayIdentity]) -> Bool {
        ambiguousKeys(for: identities).contains(identity.persistenceKey)
    }
}
