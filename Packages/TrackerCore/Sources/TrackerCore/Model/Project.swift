import Foundation
import SwiftData

@Model
public final class Project {
    public var id: UUID = UUID()
    public var name: String = ""
    public var icon: String = "folder"
    public var colorHex: String = "#958f86"
    public var notes: String = ""
    public var notesUpdatedAt: Date?
    public var deadlineKey: Int?
    public var isDefault: Bool = false
    public var createdAt: Date = Date.distantPast
    public var completedAt: Date?
    public var archived: Bool = false
    public var earnedXP: Int = 0
    public var sortOrder: Int = 0
    @Relationship(deleteRule: .nullify, inverse: \TaskItem.project)
    public var tasks: [TaskItem]? = []

    public init() {}
}
