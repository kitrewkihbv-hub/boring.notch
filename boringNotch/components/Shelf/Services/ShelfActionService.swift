//
//  ShelfActionService.swift
//  boringNotch
//
//  Created by Alexander on 2025-10-07.
//

import AppKit
import Foundation

/// A service providing common actions for `ShelfItem`s, such as opening, revealing, or copying paths.
@MainActor
enum ShelfActionService {

    static func open(_ item: ShelfItem) {
        switch item.kind {
        case .file(let bookmark):
            handleBookmarkedFile(bookmark) { url in
                NSWorkspace.shared.open(url)
            }
        case .link(let url):
            NSWorkspace.shared.open(url)
        case .text(let string):
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(string, forType: .string)
        }
    }

    static func reveal(_ item: ShelfItem) {
        guard case .file(let bookmark) = item.kind else { return }
        handleBookmarkedFile(bookmark) { url in
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    static func copyPath(_ item: ShelfItem) {
        guard case .file(let bookmark) = item.kind else { return }
        handleBookmarkedFile(bookmark) { url in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(url.path, forType: .string)
        }
    }

    static func remove(_ item: ShelfItem) {
        ShelfStateViewModel.shared.remove(item)
    }

    /// Move actual bookmarked files to the macOS Trash, not just off the Shelf.
    /// Keep security-scoped access alive until Finder reports completion, and
    /// only remove a Shelf item when its own move succeeded.
    static func trash(_ items: [ShelfItem],
                      recycle: (URL) async -> (Bool, String?) = recycleFile) async -> [String] {
        var failures: [String] = []
        for item in items {
            guard case .file(let data) = item.kind else { continue }
            guard let url = Bookmark(data: data).resolveURL(), url.isFileURL else {
                failures.append("A file could not be found or accessed.")
                continue
            }
            let accessing = url.startAccessingSecurityScopedResource()
            let result = await recycle(url)
            if accessing { url.stopAccessingSecurityScopedResource() }
            if result.0 {
                ShelfStateViewModel.shared.remove(item)
                ShelfSelectionModel.shared.removeSelection(ids: [item.id])
            } else {
                failures.append("\(url.lastPathComponent): \(result.1 ?? "macOS did not confirm the move.")")
            }
        }
        return failures
    }

    private static func recycleFile(_ url: URL) async -> (Bool, String?) {
        await withCheckedContinuation { continuation in
            NSWorkspace.shared.recycle([url]) { returnedURLs, error in
                let mappings: [URL: URL]? = returnedURLs
                let moved = mappings?.keys.contains(where: { $0.standardizedFileURL == url.standardizedFileURL }) == true
                continuation.resume(returning: (moved, error?.localizedDescription))
            }
        }
    }

    private static func handleBookmarkedFile(_ bookmarkData: Data, action: @escaping @Sendable (URL) -> Void) {
        Task {
            let bookmark = Bookmark(data: bookmarkData)
            if let url = bookmark.resolveURL() {
                url.accessSecurityScopedResource { accessibleURL in
                    action(accessibleURL)
                }
            }
        }
    }
}

