public struct CorrelationAssessment: Equatable, Sendable {
    public var sampleCount: Int
    /// Nil when there are not enough samples to report a number.
    public var coefficient: Double?
    /// Always false. A correlation is not a cause.
    public var statesCause: Bool
    public var note: String
}

public enum Correlation {
    public static let minimumSamples = 8

    public static func assess(sampleCount: Int, coefficient: Double) -> CorrelationAssessment {
        if sampleCount < minimumSamples {
            return CorrelationAssessment(
                sampleCount: sampleCount,
                coefficient: nil,
                statesCause: false,
                note: "Not enough data to measure a correlation."
            )
        }
        return CorrelationAssessment(
            sampleCount: sampleCount,
            coefficient: coefficient,
            statesCause: false,
            note: "This is a correlation, not a cause."
        )
    }
}
