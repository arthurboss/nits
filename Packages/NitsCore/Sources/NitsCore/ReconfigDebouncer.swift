import Foundation

/// Pure debounce state for display reconfiguration bursts.
///
/// Time is supplied by the caller so the logic stays testable without clocks. The
/// platform monitor feeds it every end-of-configuration callback and fires once the
/// last event has been quiet for the debounce interval.
public struct ReconfigDebouncer: Sendable, Equatable {
    public var debounce: TimeInterval
    private var deadline: TimeInterval?

    public init(debounce: TimeInterval = 0.4) {
        self.debounce = debounce
    }

    public mutating func noteEvent(at now: TimeInterval) {
        deadline = now + debounce
    }

    public mutating func cancel() {
        deadline = nil
    }

    public func isPending(at now: TimeInterval) -> Bool {
        guard let deadline else { return false }
        return now < deadline
    }

    /// Returns true exactly once per burst, when the quiet interval has elapsed.
    public mutating func takeDue(at now: TimeInterval) -> Bool {
        guard let deadline, now >= deadline else { return false }
        self.deadline = nil
        return true
    }

    public var scheduledAt: TimeInterval? { deadline }
}

/// The reconfiguration events that deserve a reaction. Begin callbacks carry no
/// useful information: acting on them sees a half-applied configuration.
public enum DisplayConfigurationChange: String, CaseIterable, Sendable, Codable {
    case added
    case removed
    case enabled
    case disabled
    case moved
    case modeChanged
    case mainChanged
}

public enum ConfigurationEventPolicy {
    public static let actionable: Set<DisplayConfigurationChange> = [
        .added, .removed, .enabled, .disabled, .moved, .modeChanged, .mainChanged,
    ]

    public static func shouldReact(to changes: Set<DisplayConfigurationChange>) -> Bool {
        !changes.intersection(actionable).isEmpty
    }
}

/// Bounded retry around a reconfiguration reaction: a display can be reported online
/// before its mode list is populated or before it turns active.
public struct ReconfigurationRetryPolicy: Sendable, Equatable {
    public var attempts: Int
    public var interval: TimeInterval
    public var commitTimeout: TimeInterval

    public init(attempts: Int, interval: TimeInterval, commitTimeout: TimeInterval) {
        self.attempts = attempts
        self.interval = interval
        self.commitTimeout = commitTimeout
    }

    /// Three checks over about 2.4 s after the first immediate look.
    public static let standard = ReconfigurationRetryPolicy(
        attempts: 3,
        interval: 1.2,
        commitTimeout: 10
    )

    /// For displays that negotiate a link slowly (DisplayLink, DSC panels).
    public static let slow = ReconfigurationRetryPolicy(
        attempts: 3,
        interval: 1.8,
        commitTimeout: 10
    )
}
