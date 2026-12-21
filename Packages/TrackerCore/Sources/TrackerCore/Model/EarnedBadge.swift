import Foundation
import SwiftData

@Model
public final class EarnedBadge {
    public var id: UUID = UUID()
    public var badgeId: String = ""
    public var earnedAt: Date = Date.distantPast

    public init() {}
}
