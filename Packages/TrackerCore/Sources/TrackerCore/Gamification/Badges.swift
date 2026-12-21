import Foundation

public enum BadgeID: String, CaseIterable, Sendable {
    case firstTask, tasks100, tasks500, tasks1000
    case firstProject, projects5
    case streak7, streak30, streak100
    case zeroLate, firstRing, ringRun4, late5Seen

    /// Hidden badges are stored but never announced or listed.
    public var isHidden: Bool { self == .late5Seen }
}

public struct BadgeInfo: Sendable {
    public let id: BadgeID
    public let title: String
    public let hint: String
    public let symbol: String

    /// Visible badges only, in declaration order.
    public static let catalogue: [BadgeInfo] = [
        BadgeInfo(id: .firstTask, title: "First step", hint: "Complete your first task", symbol: "checkmark.seal.fill"),
        BadgeInfo(id: .tasks100, title: "Century", hint: "Complete 100 tasks", symbol: "100.circle.fill"),
        BadgeInfo(id: .tasks500, title: "Workhorse", hint: "Complete 500 tasks", symbol: "hammer.fill"),
        BadgeInfo(id: .tasks1000, title: "Thousand club", hint: "Complete 1,000 tasks", symbol: "trophy.fill"),
        BadgeInfo(id: .firstProject, title: "Finisher", hint: "Complete your first project", symbol: "folder.fill.badge.plus"),
        BadgeInfo(id: .projects5, title: "Project pro", hint: "Complete 5 projects", symbol: "folder.fill"),
        BadgeInfo(id: .streak7, title: "One week", hint: "Reach a 7-day streak", symbol: "flame.fill"),
        BadgeInfo(id: .streak30, title: "One month", hint: "Reach a 30-day streak", symbol: "flame.circle.fill"),
        BadgeInfo(id: .streak100, title: "Unstoppable", hint: "Reach a 100-day streak", symbol: "star.circle.fill"),
        BadgeInfo(id: .zeroLate, title: "Clean slate", hint: "Clear every late task after falling behind", symbol: "sparkles"),
        BadgeInfo(id: .firstRing, title: "Ring closed", hint: "Fill a habit ring for the first time", symbol: "circle.circle.fill"),
        BadgeInfo(id: .ringRun4, title: "Ring run", hint: "Fill a habit ring 4 periods in a row", symbol: "target"),
    ]
}

public struct BadgeStats: Sendable {
    public var completedTasks: Int
    public var completedProjects: Int
    public var currentStreak: Int
    public var totalLate: Int
    public var anyRingFilled: Bool
    public var longestRingRun: Int
    public var earned: Set<BadgeID>

    public init(completedTasks: Int = 0, completedProjects: Int = 0, currentStreak: Int = 0,
                totalLate: Int = 0, anyRingFilled: Bool = false, longestRingRun: Int = 0,
                earned: Set<BadgeID> = []) {
        self.completedTasks = completedTasks
        self.completedProjects = completedProjects
        self.currentStreak = currentStreak
        self.totalLate = totalLate
        self.anyRingFilled = anyRingFilled
        self.longestRingRun = longestRingRun
        self.earned = earned
    }
}

/// Badges the stats qualify for that are not yet earned, in `BadgeID` order.
public func newlyEarned(_ s: BadgeStats) -> [BadgeID] {
    BadgeID.allCases.filter { id in
        guard !s.earned.contains(id) else { return false }
        switch id {
        case .firstTask: return s.completedTasks >= 1
        case .tasks100: return s.completedTasks >= 100
        case .tasks500: return s.completedTasks >= 500
        case .tasks1000: return s.completedTasks >= 1000
        case .firstProject: return s.completedProjects >= 1
        case .projects5: return s.completedProjects >= 5
        case .streak7: return s.currentStreak >= 7
        case .streak30: return s.currentStreak >= 30
        case .streak100: return s.currentStreak >= 100
        case .late5Seen: return s.totalLate >= 5
        case .zeroLate: return s.earned.contains(.late5Seen) && s.totalLate == 0
        case .firstRing: return s.anyRingFilled
        case .ringRun4: return s.longestRingRun >= 4
        }
    }
}
