import Foundation

public enum TranscriptScore {
    /// Word error rate the fixture clips must meet. This is just above the worst published
    /// ivrit.ai large-v3-turbo score (18.1%), so a clean clip has a little room.
    public static let maximumWordErrorRate = 0.20

    public static func wordErrorRate(hypothesis: String, reference: String) -> Double {
        let heard = tokens(hypothesis)
        let expected = tokens(reference)
        if expected.isEmpty {
            return heard.isEmpty ? 0 : 1
        }
        return Double(editDistance(heard, expected)) / Double(expected.count)
    }

    public static func tokens(_ text: String) -> [String] {
        var words: [String] = []
        var current = ""
        for character in text.lowercased() {
            if character.isLetter || character.isNumber {
                current.append(character)
            } else if !current.isEmpty {
                words.append(current)
                current = ""
            }
        }
        if !current.isEmpty {
            words.append(current)
        }
        return words
    }

    private static func editDistance(_ left: [String], _ right: [String]) -> Int {
        var previous = Array(0...right.count)
        for (row, leftWord) in left.enumerated() {
            var current = [row + 1]
            for (column, rightWord) in right.enumerated() {
                let cost = leftWord == rightWord ? 0 : 1
                current.append(min(
                    current[column] + 1,
                    previous[column + 1] + 1,
                    previous[column] + cost
                ))
            }
            previous = current
        }
        return previous[right.count]
    }
}
