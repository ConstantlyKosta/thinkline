import Foundation

public enum IPCError: Error, Equatable, Sendable {
    case readersCannotWrite
    case frameTooLarge
    case pathTooLong
    case connectionClosed
    case coreNotRunning
    case rejected(String)
    case failed(Int32)
}

/// A length-prefixed message. The first four bytes are the body size, big-endian.
public enum IPCFrame {
    public static let headerLength = 4
    public static let maxBodyLength = 1_048_576

    public static func encode(_ body: Data) throws -> Data {
        guard body.count <= maxBodyLength else {
            throw IPCError.frameTooLarge
        }
        var encoded = Data(count: headerLength + body.count)
        let length = UInt32(body.count).bigEndian
        withUnsafeBytes(of: length) { bytes in
            encoded.replaceSubrange(0..<headerLength, with: bytes)
        }
        encoded.replaceSubrange(headerLength..., with: body)
        return encoded
    }

    /// Removes one frame from the front of `buffer`, or returns nil if the frame is not complete yet.
    public static func take(from buffer: inout Data) throws -> Data? {
        guard buffer.count >= headerLength else {
            return nil
        }
        let length = buffer.prefix(headerLength).withUnsafeBytes { bytes in
            UInt32(bigEndian: bytes.loadUnaligned(as: UInt32.self))
        }
        guard length <= maxBodyLength else {
            throw IPCError.frameTooLarge
        }
        let total = headerLength + Int(length)
        guard buffer.count >= total else {
            return nil
        }
        let body = buffer.subdata(in: headerLength..<total)
        buffer.removeSubrange(0..<total)
        return body
    }
}
