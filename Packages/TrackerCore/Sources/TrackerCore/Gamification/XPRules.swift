import Foundation

public enum XPRules {
    public static let topLevelTask = 10
    public static let subtask = 5
    public static let lateOrRescued = 15
    public static let checkIn = 5
    public static let ringBonus = 20
    public static let project = 50

    /// Late or rescued tasks earn the higher amount, at any level.
    public static func taskXP(isSubtask: Bool, wasLate: Bool, rescued: Bool) -> Int {
        if wasLate || rescued { return lateOrRescued }
        return isSubtask ? subtask : topLevelTask
    }
}
