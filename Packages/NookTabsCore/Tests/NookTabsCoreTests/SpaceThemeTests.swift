// Licensed under GPL-3.0. See LICENSE.
import Foundation
import Testing
@testable import NookTabsCore

struct SpaceThemeTests {
    @Test func themeRoundTripsAndOldRecordsDecode() throws {
        var space = SpaceRecord(name: "A", icon: "star.fill", accentHex: "#112233", order: OrderKey("m"))
        space.theme = SpaceTheme(secondHex: "#445566", intensity: 0.7, angle: 90)
        let data = try JSONEncoder().encode(space)
        #expect(try JSONDecoder().decode(SpaceRecord.self, from: data) == space)

        // A record written before themes existed has no `theme` key.
        var json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        json.removeValue(forKey: "theme")
        let old = try JSONDecoder().decode(SpaceRecord.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.theme == nil)
    }

    @Test func setThemeRecordsAChange() throws {
        var f = Fixture()
        let change = try f.tree.setSpaceTheme(f.spaceA, theme: SpaceTheme(secondHex: "#000000"))
        #expect(!change.isEmpty)
        #expect(f.tree.space(f.spaceA)?.theme?.secondHex == "#000000")
        #expect(try f.tree.setSpaceTheme(f.spaceA, theme: SpaceTheme(secondHex: "#000000")).isEmpty)
    }

    @Test func genericIconIsNotChosen() {
        #expect(SpaceRecord(name: "A", icon: SpaceRecord.genericIcon, accentHex: "#000000", order: OrderKey("m")).chosenIcon == nil)
        #expect(SpaceRecord(name: "A", icon: "🌊", accentHex: "#000000", order: OrderKey("m")).chosenIcon == "🌊")
    }
}
