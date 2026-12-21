import Foundation
import SwiftData

@Model
public final class TaskItem {
    public var id: UUID = UUID()
    public var title: String = ""
    public var project: Project?
    public var parent: TaskItem?
    @Relationship(deleteRule: .nullify, inverse: \TaskItem.parent)
    public var children: [TaskItem]? = []
    public var scheduleKindRaw: String = "none"
    public var scheduleDayKey: Int?
    public var createdAt: Date = Date.distantPast
    public var completedAt: Date?
    public var completedByRaw: String?
    public var rescued: Bool = false
    public var archived: Bool = false
    public var earnedXP: Int = 0
    public var sortOrder: Int = 0
    @Relationship(deleteRule: .cascade, inverse: \NoteEntry.task)
    public var notes: [NoteEntry]? = []

    public init() {}

    public var schedule: Schedule {
        get {
            Schedule(kind: ScheduleKind(rawValue: scheduleKindRaw) ?? .none,
                     anchor: scheduleDayKey.flatMap(Day.init(key:)))
        }
        set {
            scheduleKindRaw = newValue.kind.rawValue
            scheduleDayKey = newValue.anchor?.key
        }
    }

    public var isCompleted: Bool { completedAt != nil }
}
