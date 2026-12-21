import Foundation
import SwiftData

public enum HabitPeriod: String, Codable, Sendable { case day, week, month }

public struct TargetChange: Codable, Hashable, Sendable {
    public var effectiveDayKey: Int
    public var target: Int
    public init(effectiveDayKey: Int, target: Int) {
        self.effectiveDayKey = effectiveDayKey
        self.target = target
    }
}

/// Both ends inclusive. `endKey == nil` while the habit is paused.
public struct PauseRange: Codable, Hashable, Sendable {
    public var startKey: Int
    public var endKey: Int?
    public init(startKey: Int, endKey: Int?) {
        self.startKey = startKey
        self.endKey = endKey
    }
}

@Model
public final class Habit {
    public var id: UUID = UUID()
    public var name: String = ""
    public var icon: String = "checkmark.circle"
    public var colorHex: String = "#7c5cff"
    public var periodRaw: String = "week"
    public var targetChangesData: Data?
    public var pauseRangesData: Data?
    public var archived: Bool = false
    public var createdAt: Date = Date.distantPast
    public var sortOrder: Int = 0
    @Relationship(deleteRule: .cascade, inverse: \HabitDay.habit)
    public var days: [HabitDay]? = []

    public init() {}

    public var period: HabitPeriod {
        get { HabitPeriod(rawValue: periodRaw) ?? .week }
        set { periodRaw = newValue.rawValue }
    }

    public var targetChanges: [TargetChange] {
        get { Self.decode(targetChangesData) }
        set { targetChangesData = Self.encode(newValue) }
    }

    public var pauseRanges: [PauseRange] {
        get { Self.decode(pauseRangesData) }
        set { pauseRangesData = Self.encode(newValue) }
    }

    // A bad blob must never crash the store: decode failure falls back to [].
    private static func decode<T: Decodable>(_ data: Data?) -> [T] {
        guard let data else { return [] }
        do {
            return try JSONDecoder().decode([T].self, from: data)
        } catch {
            return []
        }
    }

    private static func encode<T: Encodable>(_ values: [T]) -> Data? {
        do {
            return try JSONEncoder().encode(values)
        } catch {
            assertionFailure("Habit encode failed: \(error)")
            return nil
        }
    }
}
