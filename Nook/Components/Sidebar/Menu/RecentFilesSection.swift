// Licensed under GPL-3.0. See LICENSE.
//
//  RecentFilesSection.swift
//  Nook
//
//  Newest files in the screenshot folder and ~/Downloads, shown above browser downloads,
//  so a fresh screenshot is one click away. Folder changes are watched, not polled.
//

import AppKit
import QuickLookThumbnailing
import SwiftUI
import NookDesign
import UniformTypeIdentifiers

@MainActor
@Observable
final class RecentFilesWatcher {
    private(set) var files: [URL] = []
    private var sources: [DispatchSourceFileSystemObject] = []
    private let limit = 8

    /// The screenshot folder macOS is set to (default Desktop), plus Downloads.
    nonisolated static var folders: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let screenshots = (UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location"))
            .map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
            ?? home.appendingPathComponent("Desktop")
        let downloads = home.appendingPathComponent("Downloads")
        return screenshots == downloads ? [downloads] : [screenshots, downloads]
    }

    func start() {
        reload()
        guard sources.isEmpty else { return }
        for folder in Self.folders {
            let fd = open(folder.path, O_EVTONLY)
            guard fd >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
            source.setEventHandler { [weak self] in self?.reload() }
            source.setCancelHandler { close(fd) }
            source.resume()
            sources.append(source)
        }
    }

    func stop() {
        sources.forEach { $0.cancel() }
        sources = []
    }

    private func reload() {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isRegularFileKey]
        let limit = limit
        Task.detached(priority: .utility) {
            var all: [(URL, Date)] = []
            for folder in RecentFilesWatcher.folders {
                let urls = (try? FileManager.default.contentsOfDirectory(
                    at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
                for url in urls {
                    let values = try? url.resourceValues(forKeys: Set(keys))
                    // Skip partial downloads and folders.
                    guard values?.isRegularFile == true, url.pathExtension != "download",
                          url.pathExtension != "crdownload" else { continue }
                    all.append((url, values?.contentModificationDate ?? .distantPast))
                }
            }
            let newest = all.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0)
            await MainActor.run { self.files = newest }
        }
    }
}

struct RecentFilesSection: View {
    @State private var watcher = RecentFilesWatcher()

    var body: some View {
        VStack(alignment: .leading, spacing: NookDesign.Spacing.rowGap) {
            if !watcher.files.isEmpty {
                Text("Recent Files")
                    .font(NookDesign.Font.secondary)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, NookDesign.Spacing.sm)
                ForEach(watcher.files, id: \.self) { url in
                    RecentFileRow(url: url)
                }
            }
        }
        .onAppear { watcher.start() }
        .onDisappear { watcher.stop() }
    }
}

private struct RecentFileRow: View {
    let url: URL
    @State private var thumbnail: NSImage?
    @State private var isHovering = false

    private let iconSize: CGFloat = 24

    var body: some View {
        HStack(spacing: NookDesign.Spacing.md) {
            Image(nsImage: thumbnail ?? NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .scaledToFit()
                .frame(width: iconSize, height: iconSize)
            Text(url.lastPathComponent)
                .font(NookDesign.Font.body)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, NookDesign.Spacing.sm)
        .frame(height: NookDesign.Size.row)
        .background(NookDesign.Radius.shape(NookDesign.Radius.md).fill(isHovering ? NookDesign.Surface.fill : Color.clear))
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onTapGesture { NSWorkspace.shared.open(url) }
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .contextMenu {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }
        .task(id: url) {
            let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 48, height: 48),
                                                       scale: 2, representationTypes: .thumbnail)
            thumbnail = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
        }
    }
}
