import Foundation
import SwiftData

@Model
public final class NoteEntry {
    public var id: UUID = UUID()
    public var task: TaskItem?
    public var body: String = ""
    public var createdAt: Date = Date.distantPast
    public var editedAt: Date?
    public var authorRaw: String = "owner"

    public init() {}
}
