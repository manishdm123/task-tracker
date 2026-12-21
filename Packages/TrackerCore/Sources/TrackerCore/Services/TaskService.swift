import Foundation
import SwiftData

public enum TaskServiceError: Error, Equatable {
    case cannotDeleteDefault
}

@MainActor
public final class TaskService {
    let context: ModelContext
    let clock: Clock
    let calendar: Calendar

    public init(context: ModelContext, clock: Clock, calendar: Calendar) {
        self.context = context
        self.clock = clock
        self.calendar = calendar
    }

    // MARK: Projects

    @discardableResult
    public func ensureDefaultProject() throws -> Project {
        let defaults = try context.fetch(FetchDescriptor<Project>()).filter { $0.isDefault }
        guard !defaults.isEmpty else {
            let p = Project()
            p.name = "General"
            p.icon = "tray"
            p.isDefault = true
            p.createdAt = clock.now
            context.insert(p)
            try context.save()
            return p
        }
        let sorted = defaults.sorted {
            if $0.createdAt != $1.createdAt { return $0.createdAt < $1.createdAt }
            return $0.id.uuidString < $1.id.uuidString
        }
        let keeper = sorted[0]
        for dup in sorted.dropFirst() {
            for task in dup.tasks ?? [] { task.project = keeper }
            context.delete(dup)
        }
        if sorted.count > 1 { try context.save() }
        return keeper
    }

    public func createProject(name: String, icon: String, colorHex: String) throws -> Project {
        let all = try context.fetch(FetchDescriptor<Project>())
        let p = Project()
        p.name = name
        p.icon = icon
        p.colorHex = colorHex
        p.createdAt = clock.now
        p.sortOrder = (all.map(\.sortOrder).max() ?? 0) + 1
        context.insert(p)
        try context.save()
        return p
    }

    public func projects(includeArchived: Bool = false) throws -> [Project] {
        try context.fetch(FetchDescriptor<Project>())
            .filter { includeArchived || !$0.archived }
            .sorted {
                if $0.isDefault != $1.isDefault { return $0.isDefault }
                if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
                return $0.createdAt < $1.createdAt
            }
    }

    public func renameProject(_ p: Project, to name: String) throws {
        p.name = name
        try context.save()
    }

    public func deleteProject(_ p: Project) throws {
        if p.isDefault { throw TaskServiceError.cannotDeleteDefault }
        let general = try ensureDefaultProject()
        let tasks = p.tasks ?? []
        for t in tasks where !t.isCompleted { t.project = general }
        if tasks.contains(where: { $0.isCompleted }) {
            p.archived = true
        } else {
            context.delete(p)
        }
        try context.save()
    }
}
