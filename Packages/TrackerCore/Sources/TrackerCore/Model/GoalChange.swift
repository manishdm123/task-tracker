import Foundation
import SwiftData

@Model
public final class GoalChange {
    public var id: UUID = UUID()
    public var effectiveDayKey: Int = 0
    public var goal: Int = 3
    public var createdAt: Date = Date.distantPast

    public init() {}
}
