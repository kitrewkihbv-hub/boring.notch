//
//  ShelfItemView.swift
//  boringNotch
//
//  Created by Alexander on 2025-09-24.
//

import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ShelfView: View {
    var isIslandStyle = false
    @EnvironmentObject var vm: BoringViewModel
    @StateObject var tvm = ShelfStateViewModel.shared
    @StateObject var selection = ShelfSelectionModel.shared
    @StateObject private var quickLookService = QuickLookService()
    @State private var isTrashTargeted = false
    @State private var isTrashing = false
    private let spacing: CGFloat = 8

    var body: some View {
        HStack(spacing: 12) {
            if isIslandStyle {
                FileShareView(isIslandStyle: true)
                    .frame(width: 72)
                    .environmentObject(vm)
            } else {
                FileShareView()
                    .aspectRatio(1, contentMode: .fit)
                    .environmentObject(vm)
            }
            panel
                .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], isTargeted: $vm.dragDetectorTargeting) { providers in
                    handleDrop(providers: providers)
                }
            trashTarget
                .frame(width: isIslandStyle ? 46 : 60)
        }
        // Bind Quick Look to shelf selection
        .onChange(of: selection.selectedIDs) {
            updateQuickLookSelection()
        }
        .quickLookPresenter(using: quickLookService)
    }
    
    private var trashTarget: some View {
        VStack(spacing: 6) {
            if isTrashing {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: isTrashTargeted ? "trash.fill" : "trash")
                    .font(.system(size: isIslandStyle ? 19 : 22, weight: .medium))
            }
            Text("Trash").font(.system(size: 10, weight: .medium))
        }
        .foregroundStyle(isTrashTargeted ? Color.red : Color.white.opacity(0.7))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.opacity(isTrashTargeted ? 0.14 : 0.06), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(isTrashTargeted ? Color.red.opacity(0.8) : Color.white.opacity(0.1), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .help("Drop files here to move the originals to macOS Trash")
        .accessibilityLabel("Trash: drop files to move the originals to macOS Trash")
        .onDrop(of: [UTType.fileURL], delegate: ShelfTrashDropDelegate(
            selection: selection, shelf: tvm, targeted: $isTrashTargeted,
            isTrashing: isTrashing, perform: trashFiles, performExternal: trashExternalFiles
        ))
    }

    private func trashFiles(_ items: [ShelfItem]) {
        // Mark synchronously: the drag session can end before Finder finishes.
        // Otherwise auto-remove-on-drag could discard failed items prematurely.
        selection.markTrashDrop()
        isTrashing = true
        Task { @MainActor in
            let failures = await ShelfActionService.trash(items)
            isTrashing = false
            showTrashErrors(failures)
        }
    }

    private func trashExternalFiles(_ providers: [NSItemProvider]) {
        isTrashing = true
        let group = DispatchGroup()
        let lock = NSLock()
        var loaded: [(URL, Bool)] = []
        var loadFailures = 0

        // Start every load inside performDrop: providers may expire as soon as
        // the drop callback returns. Never load a temporary file representation.
        for provider in providers {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { value, _ in
                let url = ShelfActionService.droppedFileURL(from: value)
                let accessing = url?.startAccessingSecurityScopedResource() ?? false
                lock.lock()
                if let url { loaded.append((url, accessing)) } else { loadFailures += 1 }
                lock.unlock()
                group.leave()
            }
        }
        group.notify(queue: .main) {
            Task { @MainActor in
                defer {
                    for (url, accessing) in loaded where accessing { url.stopAccessingSecurityScopedResource() }
                    isTrashing = false
                }
                var failures = await ShelfActionService.trashExternal(loaded.map(\.0))
                if loadFailures > 0 { failures.append("\(loadFailures) dropped item(s) could not be read as file URLs.") }
                showTrashErrors(failures)
            }
        }
    }

    private func showTrashErrors(_ failures: [String]) {
        guard !failures.isEmpty else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Some files could not be moved to Trash"
        alert.informativeText = failures.joined(separator: "\n") + "\n\nCheck their location and permissions. Unconfirmed Shelf items remain on the Shelf."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard !selection.isDragging else { return false }
        vm.dropEvent = true
        ShelfStateViewModel.shared.load(providers)
        return true
    }
    
    private func updateQuickLookSelection() {
        guard quickLookService.isQuickLookOpen && !selection.selectedIDs.isEmpty else { return }
        
        let selectedItems = selection.selectedItems(in: tvm.items)
        let urls: [URL] = selectedItems.compactMap { item in
            if let fileURL = item.fileURL {
                return fileURL
            }
            if case .link(let url) = item.kind {
                return url
            }
            return nil
        }
        
        if !urls.isEmpty {
            quickLookService.updateSelection(urls: urls)
        }
    }

    var panel: some View {
        RoundedRectangle(cornerRadius: isIslandStyle ? 18 : 16, style: .continuous)
            .fill(isIslandStyle ? Color.white.opacity(0.06) : .clear)
            .overlay {
                RoundedRectangle(cornerRadius: isIslandStyle ? 18 : 16, style: .continuous)
                    .stroke(
                        vm.dragDetectorTargeting ? Color.accentColor.opacity(0.9) : Color.white.opacity(isIslandStyle ? 0.1 : 0.1),
                        style: StrokeStyle(lineWidth: isIslandStyle ? 1 : 3, lineCap: .round, dash: isIslandStyle ? [] : [10])
                    )
            }
            .overlay {
                content.padding(isIslandStyle ? 7 : 16)
            }
            .transaction { transaction in
                transaction.animation = vm.animation
            }
            .contentShape(Rectangle())
            .onTapGesture { selection.clear() }
    }

    var content: some View {
        Group {
            if tvm.isEmpty {
                VStack(spacing: isIslandStyle ? 6 : 10) {
                    Image(systemName: "tray.and.arrow.down")
                        .symbolVariant(.fill)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.white, .gray)
                        .imageScale(.large)
                    
                    Text("Drop files here")
                        .foregroundStyle(.gray)
                        .font(isIslandStyle ? .system(size: 13, weight: .medium) : .system(.title3, design: .rounded))
                        .fontWeight(.medium)
                }
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: spacing) {
                        ForEach(tvm.items) { item in
                            ShelfItemView(item: item)
                                .environmentObject(quickLookService)
                        }
                    }
                }
                .padding(-spacing)
                .scrollIndicators(.never)
                .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], isTargeted: $vm.dragDetectorTargeting) { providers in
                    handleDrop(providers: providers)
                }
            }
        }
        .onAppear {
            ShelfStateViewModel.shared.cleanupInvalidItems()
        }
    }
}

/// Shelf drags use a stable snapshot; external drags must provide file URLs.
/// Text, web links and promised-file copies are never treated as original files.
private struct ShelfTrashDropDelegate: DropDelegate {
    let selection: ShelfSelectionModel
    let shelf: ShelfStateViewModel
    @Binding var targeted: Bool
    let isTrashing: Bool
    let perform: ([ShelfItem]) -> Void
    let performExternal: ([NSItemProvider]) -> Void

    private var draggedFiles: [ShelfItem]? {
        guard selection.isDragging, !selection.draggedIDs.isEmpty, !isTrashing else { return nil }
        let items = shelf.items.filter { selection.draggedIDs.contains($0.id) }
        guard items.count == selection.draggedIDs.count,
              items.allSatisfy({ if case .file = $0.kind { return true }; return false }) else { return nil }
        return items
    }

    private func canAccept(_ info: DropInfo) -> Bool {
        guard !isTrashing else { return false }
        if selection.isDragging { return draggedFiles != nil }
        return info.hasItemsConforming(to: [UTType.fileURL])
    }

    func validateDrop(info: DropInfo) -> Bool { canAccept(info) }
    func dropEntered(info: DropInfo) { targeted = canAccept(info) }
    func dropExited(info: DropInfo) { targeted = false }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: canAccept(info) ? .copy : .cancel)
    }
    func performDrop(info: DropInfo) -> Bool {
        targeted = false
        guard canAccept(info) else { return false }
        if selection.isDragging {
            guard let items = draggedFiles else { return false }
            perform(items)
        } else {
            let providers = info.itemProviders(for: [UTType.fileURL])
            guard !providers.isEmpty else { return false }
            performExternal(providers)
        }
        return true
    }
}
