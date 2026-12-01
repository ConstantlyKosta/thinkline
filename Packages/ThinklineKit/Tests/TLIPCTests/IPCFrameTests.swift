import XCTest
@testable import TLIPC

final class IPCFrameTests: XCTestCase {
    func testAFrameRoundTripsAndWaitsForTheRestOfTheBytes() throws {
        let encoded = try IPCFrame.encode(Data("hello".utf8))
        var buffer = Data(encoded.prefix(3))
        XCTAssertNil(try IPCFrame.take(from: &buffer))
        XCTAssertEqual(buffer.count, 3)

        buffer.append(encoded.dropFirst(3))
        let second = try IPCFrame.encode(Data("again".utf8))
        buffer.append(second)

        let firstBody = try IPCFrame.take(from: &buffer)
        let secondBody = try IPCFrame.take(from: &buffer)
        XCTAssertEqual(firstBody, Data("hello".utf8))
        XCTAssertEqual(secondBody, Data("again".utf8))
        XCTAssertTrue(buffer.isEmpty)
        XCTAssertNil(try IPCFrame.take(from: &buffer))
    }

    func testAnOversizedFrameIsRejected() throws {
        var header = Data(count: IPCFrame.headerLength)
        let length = UInt32(IPCFrame.maxBodyLength + 1).bigEndian
        withUnsafeBytes(of: length) { bytes in
            header.replaceSubrange(0..<IPCFrame.headerLength, with: bytes)
        }
        var buffer = header
        XCTAssertThrowsError(try IPCFrame.take(from: &buffer)) { error in
            XCTAssertEqual(error as? IPCError, .frameTooLarge)
        }
        XCTAssertThrowsError(try IPCFrame.encode(Data(count: IPCFrame.maxBodyLength + 1))) { error in
            XCTAssertEqual(error as? IPCError, .frameTooLarge)
        }
    }
}
