// Licensed under GPL-3.0. See LICENSE.
import Foundation

/// State that belongs to this Mac only and never syncs.
public struct DeviceState: Codable, Equatable, Sendable {
    public static let closedLimit = 50

    public var openFolders: Set<UUID> = []
    /// Live pages of synced tabs (pinned and favorites), by item id.
    public var openPages: [UUID: OpenPage] = [:]
    public var windows: [WindowRecord] = []
    /// Newest last.
    public var closed: [ClosedEntry] = []
    public var firstLaunchCompleted = false
    /// Pages the person removed from a live folder, by folder id, so a refresh leaves them out.
    /// Optional because files written before live folders have no such key.
    public var liveDismissed: [UUID: Set<URL>]?

    public init() {}

    public mutating func pushClosed(_ entry: ClosedEntry) {
        closed.append(entry)
        if closed.count > Self.closedLimit { closed.removeFirst(closed.count - Self.closedLimit) }
    }

    /// Drops references to items and spaces that no longer exist.
    public mutating func prune(against tree: TabTree) {
        openFolders = openFolders.filter { tree.item($0)?.isFolder == true || tree.hasChildren($0) }
        openPages = openPages.filter { tree.item($0.key) != nil && tree.scope(of: $0.key) == .synced }
        liveDismissed = liveDismissed?.filter { tree.item($0.key)?.live != nil }
        for i in windows.indices {
            if let spaceID = windows[i].spaceID, tree.space(spaceID) == nil { windows[i].spaceID = nil }
            windows[i].selectedItemBySpace = windows[i].selectedItemBySpace.filter { tree.space($0.key) != nil && tree.item($0.value) != nil }
            windows[i].splits = windows[i].splits.compactMap { split in
                split.itemIDs.filter { tree.item($0) == nil }.reduce(Optional(split)) { $0?.removing($1) }
            }
        }
    }
}

public struct OpenPage: Codable, Hashable, Sendable {
    public var url: URL
    public var title: String

    public init(url: URL, title: String) {
        self.url = url
        self.title = title
    }
}

public struct WindowRecord: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var spaceID: UUID?
    public var selectedItemBySpace: [UUID: UUID]
    public var splits: [SplitRecord]
    /// `NSStringFromRect` of the window frame, restored by the app.
    public var frame: String?

    public init(id: UUID = UUID(), spaceID: UUID? = nil, selectedItemBySpace: [UUID: UUID] = [:], splits: [SplitRecord] = [], frame: String? = nil) {
        self.id = id
        self.spaceID = spaceID
        self.selectedItemBySpace = selectedItemBySpace
        self.splits = splits
        self.frame = frame
    }

    private enum CodingKeys: String, CodingKey { case id, spaceID, selectedItemBySpace, splits, split, frame }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        spaceID = try c.decodeIfPresent(UUID.self, forKey: .spaceID)
        selectedItemBySpace = try c.decodeIfPresent([UUID: UUID].self, forKey: .selectedItemBySpace) ?? [:]
        // Files before multiple splits saved one optional `split`.
        if let list = try c.decodeIfPresent([SplitRecord].self, forKey: .splits) {
            splits = list
        } else {
            splits = (try c.decodeIfPresent(SplitRecord.self, forKey: .split)).map { [$0] } ?? []
        }
        frame = try c.decodeIfPresent(String.self, forKey: .frame)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encodeIfPresent(spaceID, forKey: .spaceID)
        try c.encode(selectedItemBySpace, forKey: .selectedItemBySpace)
        try c.encode(splits, forKey: .splits)
        try c.encodeIfPresent(frame, forKey: .frame)
    }
}

public struct SplitRecord: Codable, Hashable, Sendable {
    /// The first pane: left side by side, top when stacked.
    public var leftItemID: UUID
    /// The second pane: right side by side, bottom when stacked.
    public var rightItemID: UUID
    /// The first pane's share of the width (or height when stacked).
    public var fraction: Double
    /// Stacked top and bottom instead of side by side.
    public var vertical: Bool
    /// Panes after the second, in order, for a group of three or more.
    public var moreItemIDs: [UUID] = []

    /// The most panes one group holds.
    public static let maxPanes = 4

    /// Every pane's item, first to last.
    public var itemIDs: [UUID] { [leftItemID, rightItemID] + moreItemIDs }

    public func contains(_ itemID: UUID?) -> Bool {
        guard let itemID else { return false }
        return itemIDs.contains(itemID)
    }

    /// The group with `itemIDs` in this order. Nil for fewer than two.
    public func with(itemIDs ids: [UUID]) -> SplitRecord? {
        guard ids.count >= 2 else { return nil }
        var copy = self
        copy.leftItemID = ids[0]
        copy.rightItemID = ids[1]
        copy.moreItemIDs = Array(ids.dropFirst(2))
        if ids.count != itemIDs.count { copy.fraction = 0.5 }
        return copy
    }

    /// The group without `itemID`; nil when that leaves one pane.
    public func removing(_ itemID: UUID) -> SplitRecord? {
        with(itemIDs: itemIDs.filter { $0 != itemID })
    }

    public init(leftItemID: UUID, rightItemID: UUID, fraction: Double, vertical: Bool = false) {
        self.leftItemID = leftItemID
        self.rightItemID = rightItemID
        self.fraction = fraction
        self.vertical = vertical
    }

    private enum CodingKeys: String, CodingKey { case leftItemID, rightItemID, fraction, vertical, moreItemIDs }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        leftItemID = try c.decode(UUID.self, forKey: .leftItemID)
        rightItemID = try c.decode(UUID.self, forKey: .rightItemID)
        fraction = try c.decode(Double.self, forKey: .fraction)
        // Files before stacked splits have no `vertical`.
        vertical = try c.decodeIfPresent(Bool.self, forKey: .vertical) ?? false
        moreItemIDs = try c.decodeIfPresent([UUID].self, forKey: .moreItemIDs) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(leftItemID, forKey: .leftItemID)
        try c.encode(rightItemID, forKey: .rightItemID)
        try c.encode(fraction, forKey: .fraction)
        // Written only when set, so a side-by-side pair stays byte-identical for older builds.
        if vertical { try c.encode(vertical, forKey: .vertical) }
        // An older build reads a group as its first two panes.
        if !moreItemIDs.isEmpty { try c.encode(moreItemIDs, forKey: .moreItemIDs) }
    }
}
