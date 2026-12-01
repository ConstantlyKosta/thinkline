import Foundation

public enum MediaNameError: Error, Equatable {
    case invalidHash
    case invalidExtension
}

public enum MediaName {
    /// Recordings are stored by the SHA-256 of their bytes, so the same audio is kept once.
    public static func fileName(sha256: String, fileExtension: String) throws -> String {
        let hash = sha256.lowercased()
        guard hash.count == 64, hash.allSatisfy(isHexadecimal) else {
            throw MediaNameError.invalidHash
        }
        let ext = fileExtension.trimmingCharacters(in: CharacterSet(charactersIn: " .")).lowercased()
        guard !ext.isEmpty, ext.allSatisfy({ $0.isLetter || $0.isNumber }) else {
            throw MediaNameError.invalidExtension
        }
        return "\(hash).\(ext)"
    }

    private static func isHexadecimal(_ character: Character) -> Bool {
        guard character.unicodeScalars.count == 1, let scalar = character.unicodeScalars.first else {
            return false
        }
        return CharacterSet(charactersIn: "0123456789abcdef").contains(scalar)
    }
}
