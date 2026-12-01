import TLAI
import TLModel

public struct ExtractionRequest: Equatable, Sendable {
    public static let schemaName = "thinkline.extraction.v1"

    public var entryID: RecordID
    public var language: Language
    public var text: String
    public var schemaName: String

    public init(entryID: RecordID, language: Language, text: String) {
        self.entryID = entryID
        self.language = language
        self.text = text
        self.schemaName = Self.schemaName
    }
}

public struct ExtractionJob: Equatable, Sendable {
    public var request: ExtractionRequest
    public var sensitivity: DataSensitivity
    public var cloudDecision: CloudSendDecision
}

public enum ExtractionPlanner {
    public static func plan(
        request: ExtractionRequest,
        sensitivity: DataSensitivity,
        jobAllowsCloud: Bool
    ) -> ExtractionJob {
        ExtractionJob(
            request: request,
            sensitivity: sensitivity,
            cloudDecision: PrivacyGuard.decideCloudSend(
                sensitivity: sensitivity,
                jobAllowsCloud: jobAllowsCloud
            )
        )
    }
}
