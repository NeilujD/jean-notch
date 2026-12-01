import Foundation
import Testing
@testable import JeanNotchCore

// Ported from Jean's `src/lib/usage-pace.test.ts` (v1.0.19).

private let window = 5 * UsagePace.hourSeconds
private let now = Date(timeIntervalSince1970: 1_800_000_000)

/// Reset time (Unix seconds) for a window with `elapsedHours` already passed.
private func resetsAfter(_ elapsedHours: Double) -> UInt64 {
    UInt64(now.timeIntervalSince1970 + (5 - elapsedHours) * 3600)
}

private func paceAt(_ usedPercent: Double, _ resetsAt: UInt64) throws -> UsagePace {
    try #require(UsagePace(usedPercent: usedPercent, resetsAt: resetsAt, windowSeconds: window, now: now))
}

@Test func paceIsNilWithoutResetTimeOrWindowLength() {
    #expect(UsagePace(usedPercent: 20, resetsAt: nil, windowSeconds: window, now: now) == nil)
    #expect(UsagePace(usedPercent: 20, resetsAt: resetsAfter(1), windowSeconds: nil, now: now) == nil)
}

@Test func paceIsNilOnceTheWindowHasReset() {
    let justReset = UInt64(now.timeIntervalSince1970) - 60
    #expect(UsagePace(usedPercent: 20, resetsAt: justReset, windowSeconds: window, now: now) == nil)
}

@Test func paceProjectsUsageAtResetFromTheAverageRate() throws {
    let pace = try paceAt(20, resetsAfter(2.5))
    #expect(abs(pace.elapsed - 0.5) < 0.001)
    #expect(abs(pace.expectedPercent - 50) < 0.01)
    #expect(abs(try #require(pace.projectedPercent) - 40) < 0.01)
    #expect(pace.limitAt == nil)
    #expect(pace.status == .under)
}

@Test func paceReportsWhenTheLimitIsHitBeforeReset() throws {
    let pace = try paceAt(50, resetsAfter(1))
    #expect(pace.status == .over)
    #expect(abs(try #require(pace.projectedPercent) - 250) < 0.01)
    // 50% per hour: the remaining 50% runs out in one hour.
    let limitAt = try #require(pace.limitAt)
    #expect(abs(limitAt.timeIntervalSince(now) - 3600) < 0.001)
}

@Test func paceTreatsUsageNearEvenPaceAsOnPace() throws {
    #expect(try paceAt(52, resetsAfter(2.5)).status == .onPace)
}

@Test func paceDoesNotProjectEarlyInTheWindow() throws {
    let pace = try paceAt(3, resetsAfter(0.1))
    #expect(pace.projectedPercent == nil)
    #expect(pace.limitAt == nil)
}

@Test func paceHasNoLimitTimeOnceTheLimitIsReached() throws {
    let pace = try paceAt(100, resetsAfter(1))
    #expect(pace.status == .over)
    #expect(pace.limitAt == nil)
}

@Test func paceAcceptsResetTimesInMilliseconds() throws {
    #expect(abs(try paceAt(20, resetsAfter(2.5) * 1000).elapsed - 0.5) < 0.001)
}

@Test func limitUsesTheDefaultWindowLengthForThePace() throws {
    // Claude sends no window length: 5 hours for the session, a week for the weekly limit.
    let usage = ProviderUsage(
        session: UsageWindow(usedPercent: 50, resetsAt: resetsAfter(1)),
        weekly: UsageWindow(usedPercent: 10, resetsAt: UInt64(now.timeIntervalSince1970) + 3 * 86_400),
        sonnetWeekly: nil)
    let limits = usage.limits(for: .claude)
    #expect(limits.map(\.windowSeconds) == [18_000, 604_800])
    #expect(abs(try #require(limits[0].limitAt(now: now)).timeIntervalSince(now) - 3600) < 0.001)
    #expect(limits[1].limitAt(now: now) == nil)
}
