import Foundation
import TLModel

public enum ThinklineLink: Equatable, Sendable {
    case entry(RecordID)
    case person(RecordID)
    case task(RecordID)
    case project(RecordID)
}

public enum ThinklineLinks {
    public static let scheme = "thinkline"

    public static func url(for link: ThinklineLink) -> URL {
        let (kind, identifier) = parts(of: link)
        return URL(string: "\(scheme)://\(kind)/\(identifier.rawValue)")!
    }

    public static func parse(_ url: URL) -> ThinklineLink? {
        guard url.scheme?.lowercased() == scheme else {
            return nil
        }
        guard let kind = url.host?.lowercased(), !kind.isEmpty else {
            return nil
        }
        let identifier = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !identifier.isEmpty, !identifier.contains("/") else {
            return nil
        }
        let recordID = RecordID(identifier)
        switch kind {
        case "entry":
            return .entry(recordID)
        case "person":
            return .person(recordID)
        case "task":
            return .task(recordID)
        case "project":
            return .project(recordID)
        default:
            return nil
        }
    }

    private static func parts(of link: ThinklineLink) -> (String, RecordID) {
        switch link {
        case .entry(let identifier):
            return ("entry", identifier)
        case .person(let identifier):
            return ("person", identifier)
        case .task(let identifier):
            return ("task", identifier)
        case .project(let identifier):
            return ("project", identifier)
        }
    }
}
