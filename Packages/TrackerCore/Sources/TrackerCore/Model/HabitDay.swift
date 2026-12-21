import Foundation
import SwiftData

@Model
public final class HabitDay {
    public var id: UUID = UUID()
    public var habit: Habit?
    public var dayKey: Int = 0
    public var count: Int = 0

    public init() {}
}
