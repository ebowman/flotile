import XCTest
import FloTileCore
@testable import FloTile

final class SelfTestReportTests: XCTestCase {
    func testShapeAndSortedKeysWithIntegers() {
        let json = SelfTestReport.json(
            app: "com.apple.TextEdit", outcome: "tiled:2",
            screen: CGRect(x: 0, y: 25, width: 1440, height: 875),
            frames: [CGRect(x: 0, y: 25, width: 720, height: 875), CGRect(x: 720, y: 25, width: 720, height: 875)],
            ignored: [CGRect(x: 10, y: 20, width: 30, height: 40)])
        XCTAssertEqual(json, """
        {"app":"com.apple.TextEdit","frames":[[0,25,720,875],[720,25,720,875]],"ignored":[[10,20,30,40]],\
        "outcome":"tiled:2","screen":{"h":875,"w":1440,"x":0,"y":25}}
        """)
        XCTAssertFalse(json.contains("\n"))
    }

    func testFractionalNumbersKeepDecimals() {
        let json = SelfTestReport.json(app: "x.y", outcome: "noWindows", screen: CGRect(x: 0, y: 0, width: 10.5, height: 20),
                                       frames: [], ignored: [])
        XCTAssertTrue(json.contains("\"w\":10.5"), json)
        XCTAssertTrue(json.contains("\"frames\":[]"), json)
        XCTAssertTrue(json.contains("\"app\":\"x.y\""), json)
    }

    private func parse(_ json: String) throws -> [String: Any] {
        XCTAssertFalse(json.contains("\n"))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    func testStatusItemJSONVisible() throws {
        let signals = StatusItemSignals(
            hasButton: true, windowFrame: CGRect(x: 1200, y: 875, width: 24, height: 25),
            windowIsVisibleOnScreen: true, screenFrames: [CGRect(x: 0, y: 0, width: 1440, height: 900)])
        let d = try parse(SelfTestReport.statusItemJSON(signals: signals, verdict: .visible, itemIsVisibleFlag: true))
        XCTAssertEqual(d["hasButton"] as? Bool, true)
        XCTAssertEqual(d["windowFrame"] as? [Int], [1200, 875, 24, 25])
        XCTAssertEqual(d["windowIsVisibleOnScreen"] as? Bool, true)
        XCTAssertEqual(d["screenFrames"] as? [[Int]], [[0, 0, 1440, 900]])
        XCTAssertEqual(d["itemIsVisibleFlag"] as? Bool, true)
        XCTAssertEqual(d["verdict"] as? String, "visible")
        XCTAssertTrue(d["reason"] is NSNull)
    }

    func testStatusItemJSONHiddenNoWindow() throws {
        let signals = StatusItemSignals(
            hasButton: true, windowFrame: nil, windowIsVisibleOnScreen: false, screenFrames: [])
        let d = try parse(SelfTestReport.statusItemJSON(signals: signals, verdict: .hidden(.noWindow), itemIsVisibleFlag: false))
        XCTAssertEqual(d["hasButton"] as? Bool, true)
        XCTAssertTrue(d["windowFrame"] is NSNull)
        XCTAssertEqual(d["windowIsVisibleOnScreen"] as? Bool, false)
        XCTAssertEqual((d["screenFrames"] as? [Any])?.count, 0)
        XCTAssertEqual(d["itemIsVisibleFlag"] as? Bool, false)
        XCTAssertEqual(d["verdict"] as? String, "hidden")
        XCTAssertEqual(d["reason"] as? String, "noWindow")
    }

    func testErrorJSON() {
        XCTAssertEqual(SelfTestReport.errorJSON("bad"), "{\"error\":\"bad\"}")
    }

    func testUndoJSONHasBothPhasesWithSortedKeys() {
        let json = SelfTestReport.undoJSON(
            first: ("tiled:2", [CGRect(x: 0, y: 25, width: 720, height: 875)]),
            second: ("restored:2", [CGRect(x: 120, y: 140, width: 600, height: 400)]),
            screen: CGRect(x: 0, y: 25, width: 1440, height: 875), app: "com.apple.TextEdit")
        XCTAssertEqual(json, """
        {"app":"com.apple.TextEdit","first":{"frames":[[0,25,720,875]],"outcome":"tiled:2"},\
        "screen":{"h":875,"w":1440,"x":0,"y":25},\
        "second":{"frames":[[120,140,600,400]],"outcome":"restored:2"}}
        """)
        XCTAssertFalse(json.contains("\n"))
    }

    func testUndoJSONEmptyFramesAndFractions() {
        let json = SelfTestReport.undoJSON(first: ("noWindows", []), second: ("noWindows", []),
                                           screen: CGRect(x: 0, y: 0, width: 10.5, height: 20), app: "x.y")
        XCTAssertTrue(json.contains("\"app\":\"x.y\""), json)
        XCTAssertTrue(json.contains("\"first\":{\"frames\":[],\"outcome\":\"noWindows\"}"), json)
        XCTAssertTrue(json.contains("\"w\":10.5"), json)
    }

    func testCycleJSONShapeAndOrder() {
        let screen = CGRect(x: 0, y: 25, width: 1440, height: 875)
        let json = SelfTestReport.cycleJSON(
            first: ("tiled:2", [CGRect(x: 0, y: 25, width: 720, height: 875)], [42, 7]),
            second: ("maximized:2", [screen], [42, 7]),
            third: ("restored:2", [CGRect(x: 120, y: 140, width: 600, height: 400)], [42, 7]),
            screen: screen, app: "com.apple.TextEdit")
        XCTAssertEqual(json, """
        {"app":"com.apple.TextEdit",\
        "first":{"frames":[[0,25,720,875]],"order":[42,7],"outcome":"tiled:2"},\
        "screen":{"h":875,"w":1440,"x":0,"y":25},\
        "second":{"frames":[[0,25,1440,875]],"order":[42,7],"outcome":"maximized:2"},\
        "third":{"frames":[[120,140,600,400]],"order":[42,7],"outcome":"restored:2"}}
        """)
        XCTAssertFalse(json.contains("\n"))
    }

    func testCycleJSONEmptyOrderAllowed() {
        let json = SelfTestReport.cycleJSON(
            first: ("noWindows", [], []), second: ("noWindows", [], []), third: ("noWindows", [], []),
            screen: CGRect(x: 0, y: 0, width: 10.5, height: 20), app: "x.y")
        XCTAssertTrue(json.contains("\"first\":{\"frames\":[],\"order\":[],\"outcome\":\"noWindows\"}"), json)
        XCTAssertTrue(json.contains("\"third\":{\"frames\":[],\"order\":[],\"outcome\":\"noWindows\"}"), json)
        XCTAssertTrue(json.contains("\"w\":10.5"), json)
    }
}
