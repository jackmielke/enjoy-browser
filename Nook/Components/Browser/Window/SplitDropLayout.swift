// Licensed under GPL-3.0. See LICENSE.
//
//  SplitDropLayout.swift
//  Nook
//
//  Where the four drop cards sit while a tab is dragged over the page: tall cards at the left
//  and right edges for a side-by-side split, wide ones along the top and bottom for a stacked
//  one. The overlay draws them and the capture view hit-tests them from this one layout.
//

import CoreGraphics

enum SplitDropLayout {
    static let padding: CGFloat = 20
    private static let sideWidth: CGFloat = 237
    private static let sideMaxHeight: CGFloat = 394
    private static let bandMaxHeight: CGFloat = 120
    private static let bandMaxWidth: CGFloat = 420
    /// How far outside a card the pointer still counts as over it.
    static let magnetMargin: CGFloat = 40

    /// Card frames in a container of `size`, top-left origin.
    static func frames(in size: CGSize) -> [(edge: SplitViewManager.DropEdge, rect: CGRect)] {
        let band = min(bandMaxHeight, size.height * 0.18)
        let bandWidth = min(bandMaxWidth, size.width - 2 * (sideWidth + 2 * padding))
        let sideHeight = max(band, min(sideMaxHeight, size.height - 2 * padding))
        var frames: [(SplitViewManager.DropEdge, CGRect)] = [
            (.left, CGRect(x: padding, y: (size.height - sideHeight) / 2, width: sideWidth, height: sideHeight)),
            (.right, CGRect(x: size.width - padding - sideWidth, y: (size.height - sideHeight) / 2, width: sideWidth, height: sideHeight)),
        ]
        // Only when the window is wide enough to hold them between the side cards.
        if bandWidth >= sideWidth {
            let x = (size.width - bandWidth) / 2
            frames.append((.top, CGRect(x: x, y: padding, width: bandWidth, height: band)))
            frames.append((.bottom, CGRect(x: x, y: size.height - padding - band, width: bandWidth, height: band)))
        }
        return frames.map { (edge: $0.0, rect: $0.1) }
    }

    /// The card under `point` (top-left origin), counting a margin around each, nearest first.
    static func edge(at point: CGPoint, in size: CGSize) -> SplitViewManager.DropEdge? {
        frames(in: size)
            .filter { $0.rect.insetBy(dx: -magnetMargin, dy: -magnetMargin).contains(point) }
            .min { distance(point, $0.rect) < distance(point, $1.rect) }?
            .edge
    }

    private static func distance(_ point: CGPoint, _ rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return dx * dx + dy * dy
    }
}
