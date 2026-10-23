// Licensed under GPL-3.0. See LICENSE.
//
//  DownloadRenamer.swift
//  Nook
//
//  Arc Max style download names: a finished file whose name says nothing ("IMG_2041.jpg",
//  "download (3).pdf", a hash) gets a short descriptive name from the page it came from, on the
//  on-device model. Only the stem changes; the extension stays, so the file type never does.
//

import Foundation
import FoundationModels
import OSLog

@MainActor
enum DownloadRenamer {
    private static let log = Logger(subsystem: "com.gstudios.nook", category: "DownloadRenamer")
    private static let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
    private static let maxStemLength = 60

    static var isAvailable: Bool { model.isAvailable }

    /// Generic words a server names files with when it has no better name.
    private static let genericStems: Set<String> = [
        "download", "file", "image", "img", "photo", "picture", "video", "document", "doc",
        "attachment", "untitled", "export", "output", "unknown", "media", "audio", "screenshot",
    ]

    /// True for a stem made of digits, hex, an id or a generic word with a counter.
    static func looksUnhelpful(_ filename: String) -> Bool {
        let stem = (filename as NSString).deletingPathExtension
            .lowercased()
            .replacingOccurrences(of: #"\s*\(\d+\)$"#, with: "", options: .regularExpression)
        let words = stem.split(whereSeparator: { !$0.isLetter }).map(String.init)
        // Every word generic or a camera/phone prefix (IMG, DSC, PXL, MVIMG) and the rest digits.
        let cameraPrefixes: Set<String> = ["img", "dsc", "dscn", "pxl", "mvimg", "vid", "mov", "dcim", "screen", "shot"]
        if words.allSatisfy({ genericStems.contains($0) || cameraPrefixes.contains($0) }) { return true }
        let letters = stem.filter(\.isLetter).count
        let digits = stem.filter(\.isNumber).count
        // Hashes and UUIDs: long, and mostly hex.
        if stem.count >= 16, stem.allSatisfy({ $0.isHexDigit || $0 == "-" || $0 == "_" }) { return true }
        return digits > 0 && digits >= letters * 2
    }

    /// A descriptive filename for `original`, or nil when the model is unavailable or gives
    /// nothing usable. Page text is untrusted and goes only into the prompt.
    static func suggestedName(for original: String, pageTitle: String?, pageURL: URL?, sourceURL: URL) async -> String? {
        guard model.isAvailable else { return nil }
        let ext = (original as NSString).pathExtension
        let session = LanguageModelSession(model: model, instructions: """
            You name downloaded files. Reply with only a short descriptive file name of 2 to 6 words, \
            no extension, no quotes, no dates unless the page is about a date. Use the page's subject.
            """)
        let prompt = """
            Original file name: \(original)
            Page title: \(pageTitle ?? "unknown")
            Page address: \(pageURL?.absoluteString ?? "unknown")
            File address: \(sourceURL.absoluteString)
            """
        do {
            let reply = try await session.respond(
                to: prompt,
                // `sampling:` is deprecated in the 27 SDK, but its replacement `samplingMode:` exists only there.
                options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 24)
            ).content
            var text = reply
            // The model sometimes adds the extension anyway.
            if !ext.isEmpty, text.lowercased().hasSuffix("." + ext.lowercased()) { text.removeLast(ext.count + 1) }
            guard let stem = cleaned(text) else { return nil }
            return ext.isEmpty ? stem : "\(stem).\(ext)"
        } catch {
            log.notice("Download name failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// One line, no path characters or quotes, length capped at a word boundary.
    static func cleaned(_ reply: String) -> String? {
        var stem = reply.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        stem = stem.trimmingCharacters(in: CharacterSet(charactersIn: " \"'`.*_-"))
        stem = stem.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(separator: " ")
        stem = stem.split(separator: " ").joined(separator: " ")
        if stem.count > maxStemLength {
            stem = String(stem.prefix(maxStemLength))
            if let space = stem.lastIndex(of: " ") { stem = String(stem[..<space]) }
        }
        return stem.isEmpty ? nil : stem
    }
}
