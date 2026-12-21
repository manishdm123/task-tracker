import Foundation

public enum Author: Equatable, Sendable {
    case owner
    case agent(String)

    public var raw: String {
        switch self {
        case .owner: return "owner"
        case .agent(let name): return "agent:\(name)"
        }
    }

    public init(raw: String) {
        if raw.hasPrefix("agent:") {
            self = .agent(String(raw.dropFirst("agent:".count)))
        } else {
            self = .owner
        }
    }
}
