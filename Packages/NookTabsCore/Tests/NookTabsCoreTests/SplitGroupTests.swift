// Licensed under GPL-3.0. See LICENSE.
import Foundation
import Testing
@testable import NookTabsCore

struct SplitGroupTests {
    @Test func groupsAddAndRemovePanes() throws {
        let (a, b, c) = (UUID(), UUID(), UUID())
        let pair = SplitRecord(leftItemID: a, rightItemID: b, fraction: 0.3)
        let group = try #require(pair.with(itemIDs: [a, b, c]))
        #expect(group.itemIDs == [a, b, c])
        #expect(group.fraction == 0.5)
        #expect(group.removing(b)?.itemIDs == [a, c])
        #expect(pair.removing(a) == nil)
    }

    @Test func pairsEncodeAsBeforeAndGroupsRoundTrip() throws {
        let (a, b, c) = (UUID(), UUID(), UUID())
        let pair = SplitRecord(leftItemID: a, rightItemID: b, fraction: 0.5)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(pair)) as! [String: Any]
        #expect(Set(json.keys) == ["leftItemID", "rightItemID", "fraction"])

        var group = try #require(pair.with(itemIDs: [a, b, c]))
        group.vertical = true
        #expect(try JSONDecoder().decode(SplitRecord.self, from: JSONEncoder().encode(group)) == group)
    }
}
