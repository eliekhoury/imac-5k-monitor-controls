import XCTest
@testable import DDC

final class ProtocolTests: XCTestCase {
    private func reply(result: UInt8 = 0, code: UInt8 = 0x10, current: UInt8 = 50) -> [UInt8] {
        let body: [UInt8] = [0x6E, 0x88, 0x02, result, code, 0, 0, 100, 0, current]
        return body + [body.reduce(0x50, ^)]
    }

    func testReadPacket() { XCTAssertEqual(Packet.read(0x10), [0x82, 0x01, 0x10, 0xAC]) }
    func testWritePacket() { XCTAssertEqual(Packet.write(0x10, value: 20), [0x84, 0x03, 0x10, 0, 20, 0xBC]) }
    func testParsesReply() { XCTAssertEqual(Packet.parse(reply(), for: 0x10), Reading(current: 50, max: 100)) }

    func testRejectsBadReplies() {
        var corrupt = reply()
        corrupt[9] = 51
        XCTAssertNil(Packet.parse(corrupt, for: 0x10))
        XCTAssertNil(Packet.parse(reply(code: 0x12), for: 0x10), "reply to another setting")
        XCTAssertNil(Packet.parse(reply(result: 1), for: 0x10), "unsupported setting")
        XCTAssertNil(Packet.parse([], for: 0x10))
    }

    func testFollowKeepsDistanceAndClamps() {
        let offset = Follow.offset(own: 50, studio: 80)
        XCTAssertEqual(Follow.target(studio: 60, offset: offset), 30)
        XCTAssertEqual(Follow.target(studio: 10, offset: offset), 0)
        XCTAssertEqual(Follow.target(studio: 80, offset: offset), 50)
        XCTAssertEqual(Follow.target(studio: 90, offset: 40), 100)
    }

    func testColorTrim() {
        let none = ColorTrim().gains
        XCTAssertEqual([none.red, none.green, none.blue], [1, 1, 1])
        let cool = ColorTrim(warmth: -10).gains
        XCTAssertEqual(cool.blue, 1)
        XCTAssertTrue(cool.red < cool.green && cool.green < cool.blue)
        let pink = ColorTrim(tint: 10).gains
        XCTAssertTrue(pink.green < pink.red && pink.red == pink.blue)
    }

    func testPresetsSaveReplaceAndSurviveStorage() throws {
        let match = Look(brightness: nil, followOffset: -5, contrast: 50, color: ColorTrim(warmth: -6, tint: 2))
        var presets: [Preset] = []
        presets.save(Preset(name: "Match", look: match))
        presets.save(Preset(name: "Night", look: Look(brightness: 20, followOffset: nil, contrast: 45, color: ColorTrim())))
        XCTAssertEqual(try JSONDecoder().decode([Preset].self, from: JSONEncoder().encode(presets)), presets)
        presets.save(Preset(name: "Match", look: presets[1].look))
        XCTAssertEqual(presets.map(\.name), ["Match", "Night"])
        XCTAssertEqual(presets[0].look, presets[1].look)
    }
}
