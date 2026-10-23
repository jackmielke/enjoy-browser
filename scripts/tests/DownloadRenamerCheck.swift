// Licensed under GPL-3.0. See LICENSE.
// swiftc -parse-as-library Nook/Managers/DownloadManager/DownloadRenamer.swift scripts/tests/DownloadRenamerCheck.swift -o /tmp/renamer && /tmp/renamer

@main @MainActor
struct DownloadRenamerCheck {
    static func main() {
        for name in ["IMG_2041.jpg", "download.pdf", "download (3).pdf", "PXL_20260412_183012345.jpg",
                     "3f2a9c1e8b7d4a6f9e0c1b2a3d4e5f60.png", "file.zip",
                     "123456.mp4"] {
            precondition(DownloadRenamer.looksUnhelpful(name), "should rename \(name)")
        }
        for name in ["Quarterly Report.pdf", "golden-gate-bridge.jpg", "invoice-acme.pdf", "SwiftUI Cheatsheet v2.pdf"] {
            precondition(!DownloadRenamer.looksUnhelpful(name), "should keep \(name)")
        }
        precondition(DownloadRenamer.cleaned("\"Golden Gate at Dusk\"\nextra") == "Golden Gate at Dusk")
        precondition(DownloadRenamer.cleaned("a/b:c") == "a b c")
        precondition(DownloadRenamer.cleaned("   ") == nil)
        print("DownloadRenamerCheck passed")
    }
}
