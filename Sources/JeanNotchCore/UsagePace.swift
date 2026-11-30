import Foundation

/// Usage compared with an even burn rate across a plan window. Port of Jean's
/// `computeUsagePace` (`src/lib/usage-pace.ts`). Backends report only the current percent
/// and the reset time, so the projection uses the average rate since the window started.
public struct UsagePace: Equatable, Sendable {
    public static let hourSeconds: UInt64 = 3600
    public static let weekSeconds: UInt64 = 7 * 24 * hourSeconds

    /// Below this share of the window, the burn rate is too noisy to project.
    static let minProjectionElapsed = 0.05
    /// Usage within this many points of even pace counts as on pace.
    static let onPaceTolerance = 5.0

    public enum Status: Sendable { case under, onPace, over }

    public let start: Date
    public let end: Date
    /// Share of the window that has passed, 0...1.
    public let elapsed: Double
    /// Usage at an even burn rate for the elapsed time, 0...100.
    public let expectedPercent: Double
    /// Usage at reset if the average rate so far continues; nil too early in the window.
    public let projectedPercent: Double?
    /// When the limit is hit at the average rate, if before the reset.
    public let limitAt: Date?
    public let status: Status

    /// Nil without a reset time or window length, or once the window has reset.
    /// `resetsAt` is in Unix seconds or milliseconds, like Jean's `toEpochMs`.
    public init?(usedPercent: Double, resetsAt: UInt64?, windowSeconds: UInt64?, now: Date) {
        guard let resetsAt, resetsAt > 0, let windowSeconds, windowSeconds > 0 else { return nil }
        let endSeconds = resetsAt < 1_000_000_000_000 ? Double(resetsAt) : Double(resetsAt) / 1000
        let window = Double(windowSeconds)
        end = Date(timeIntervalSince1970: endSeconds)
        start = end.addingTimeInterval(-window)
        guard now < end else { return nil }

        let used = min(100, max(0, usedPercent))
        let sinceStart = now.timeIntervalSince(start)
        elapsed = min(1, max(0, sinceStart / window))
        expectedPercent = elapsed * 100
        projectedPercent = elapsed >= Self.minProjectionElapsed ? used / elapsed : nil

        if let projectedPercent, projectedPercent > 100, used < 100 {
            let ratePerSecond = used / sinceStart
            limitAt = now.addingTimeInterval((100 - used) / ratePerSecond)
        } else {
            limitAt = nil
        }

        status = if used >= 100 || used > expectedPercent + Self.onPaceTolerance {
            .over
        } else if used < expectedPercent - Self.onPaceTolerance {
            .under
        } else {
            .onPace
        }
    }
}
