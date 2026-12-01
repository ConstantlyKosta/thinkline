import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

enum UnixSocket {
    /// `sun_path` holds 104 bytes on macOS and 108 on Linux, including the
    /// trailing NUL. 103 fits both.
    static let maxPathLength = 103

    static func ignoreBrokenPipes() {
        signal(SIGPIPE, SIG_IGN)
    }

    static func bindAndListen(at url: URL) throws -> Int32 {
        ignoreBrokenPipes()
        let path = url.path
        guard path.utf8.count < maxPathLength else {
            throw IPCError.pathTooLong
        }
        if FileManager.default.fileExists(atPath: path) {
            try FileManager.default.removeItem(at: url)
        }
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let fd = socket(AF_UNIX, streamSocket, 0)
        guard fd >= 0 else {
            throw IPCError.failed(errno)
        }
        do {
            var address = try unixAddress(path)
            let bound = withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sock in
                    bind(fd, sock, socklen_t(MemoryLayout<sockaddr_un>.size))
                }
            }
            guard bound == 0 else {
                throw IPCError.failed(errno)
            }
            guard listen(fd, 16) == 0 else {
                throw IPCError.failed(errno)
            }
            try protect(fd)
            chmod(path, 0o600)
            return fd
        } catch {
            _ = close(fd)
            throw error
        }
    }

    static func connectSocket(to url: URL) throws -> Int32 {
        ignoreBrokenPipes()
        let path = url.path
        guard path.utf8.count < maxPathLength else {
            throw IPCError.pathTooLong
        }
        let fd = socket(AF_UNIX, streamSocket, 0)
        guard fd >= 0 else {
            throw IPCError.failed(errno)
        }
        do {
            var address = try unixAddress(path)
            let connected = withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sock in
                    connect(fd, sock, socklen_t(MemoryLayout<sockaddr_un>.size))
                }
            }
            guard connected == 0 else {
                if errno == ECONNREFUSED || errno == ENOENT {
                    throw IPCError.coreNotRunning
                }
                throw IPCError.failed(errno)
            }
            try protect(fd)
            return fd
        } catch {
            _ = close(fd)
            throw error
        }
    }

    static func readFrame(_ fd: Int32) throws -> Data {
        var buffer = Data()
        while true {
            if let body = try IPCFrame.take(from: &buffer) {
                return body
            }
            var chunk = [UInt8](repeating: 0, count: 4096)
            let count = chunk.withUnsafeMutableBytes { raw in
                read(fd, raw.baseAddress, raw.count)
            }
            if count == 0 {
                throw IPCError.connectionClosed
            }
            if count < 0 {
                if errno == EINTR {
                    continue
                }
                throw IPCError.failed(errno)
            }
            buffer.append(contentsOf: chunk.prefix(Int(count)))
        }
    }

    static func writeFrame(_ fd: Int32, _ body: Data) throws {
        let encoded = try IPCFrame.encode(body)
        var sent = 0
        try encoded.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else {
                return
            }
            while sent < raw.count {
                let count = send(fd, base.advanced(by: sent), raw.count - sent, sendFlags)
                if count < 0 {
                    if errno == EINTR {
                        continue
                    }
                    throw IPCError.failed(errno)
                }
                sent += count
            }
        }
    }

    private static func protect(_ fd: Int32) throws {
        var timeout = timeval()
        timeout.tv_sec = 2
        timeout.tv_usec = 0
        guard setsockopt(
            fd,
            SOL_SOCKET,
            SO_RCVTIMEO,
            &timeout,
            socklen_t(MemoryLayout<timeval>.size)
        ) == 0 else {
            throw IPCError.failed(errno)
        }
        #if canImport(Darwin)
        var yes: Int32 = 1
        guard setsockopt(
            fd,
            SOL_SOCKET,
            SO_NOSIGPIPE,
            &yes,
            socklen_t(MemoryLayout<Int32>.size)
        ) == 0 else {
            throw IPCError.failed(errno)
        }
        #endif
    }

    private static func unixAddress(_ path: String) throws -> sockaddr_un {
        var address = sockaddr_un()
        #if canImport(Darwin)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        #endif
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8) + [0]
        guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else {
            throw IPCError.pathTooLong
        }
        withUnsafeMutableBytes(of: &address.sun_path) { raw in
            raw.copyBytes(from: bytes)
        }
        return address
    }
}

#if canImport(Darwin)
private let sendFlags: Int32 = 0
private let streamSocket: Int32 = SOCK_STREAM
#elseif canImport(Glibc)
private let sendFlags: Int32 = Int32(MSG_NOSIGNAL)
private let streamSocket: Int32 = Int32(SOCK_STREAM.rawValue)
#endif
