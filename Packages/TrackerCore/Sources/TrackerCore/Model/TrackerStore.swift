import Foundation
import SwiftData

public enum TrackerStore {
    public static let schema = Schema([Project.self, TaskItem.self, NoteEntry.self])

    public static func makeContainer(inMemory: Bool, cloudKitContainerID: String?) throws -> ModelContainer {
        let database: ModelConfiguration.CloudKitDatabase =
            cloudKitContainerID.map { .private($0) } ?? .none
        let config = ModelConfiguration(schema: schema,
                                        isStoredInMemoryOnly: inMemory,
                                        cloudKitDatabase: database)
        return try ModelContainer(for: schema, configurations: [config])
    }
}
