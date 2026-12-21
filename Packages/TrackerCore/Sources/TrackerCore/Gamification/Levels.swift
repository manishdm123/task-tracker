import Foundation

public struct LevelProgress: Equatable, Sendable {
    public let level: Int
    public let xp: Int
    public let floor: Int
    public let next: Int

    public init(level: Int, xp: Int, floor: Int, next: Int) {
        self.level = level
        self.xp = xp
        self.floor = floor
        self.next = next
    }
}

public enum Levels {
    /// XP needed to leave level `n` (reach level n+1): 50, 150, 300, 500, 750 …
    public static func threshold(_ n: Int) -> Int { 25 * n * (n + 1) }

    public static func progress(forXP xp: Int) -> LevelProgress {
        let xp = max(0, xp)
        var level = 1
        while threshold(level) <= xp { level += 1 }
        return LevelProgress(level: level, xp: xp,
                             floor: level == 1 ? 0 : threshold(level - 1),
                             next: threshold(level))
    }
}
