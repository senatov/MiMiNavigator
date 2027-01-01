import AppKit
import SwiftUI
import FindFilesKit

// MARK: - Results Context Menu
extension FindFilesResultsView {
    // MARK: - Context Menu Dispatch
    /// Option+right-click (⌥R-Menu) shows the alternative grouping known from
    /// the file panels — File Ops versus File Type. Plain right-click keeps
    /// the standard menu.
    @ViewBuilder
    func resultContextMenu(selection: Set<FindFilesResult.ID>) -> some View {
        if NSEvent.modifierFlags.contains(.option) {
            resultAlternativeMenu(selection: selection)
        } else {
            resultStandardMenu(selection: selection)
        }
    }

    // MARK: - Effective Selection
    /// The table can hand over a stale subset after a programmatic Select All,
    /// while the toolbar counts the view model's full selection. When the
    /// handed-over selection is a subset of the view model's selection, the
    /// user sees the full set highlighted and expects actions to apply to all
    /// of it — so the view model's selection wins. A right-click outside the
    /// selection resets the table selection to the clicked row, which is not a
    /// subset, so the handed-over selection correctly wins in that case.
    func effectiveSelectionIDs(_ selection: Set<FindFilesResult.ID>) -> Set<FindFilesResult.ID> {
        let vm = viewModel.selectedResultIDs
        if selection.count != vm.count {
            log.warning("[FindFiles] menu selection=\(selection.count) differs from vmSelected=\(vm.count) results=\(viewModel.results.count)")
        }
        if selection.isEmpty { return vm }
        return selection.isSubset(of: vm) ? vm : selection
    }

    // MARK: - Primary & Keyboard Actions
    /// Double-click / Return opens actionable results directly. Results that
    /// cannot be opened (inside archives, password-protected, remote) fall back
    /// to Go to File in the panel when appState is available.
    func openSelectedResults(_ rawSelection: Set<FindFilesResult.ID>) {
        let selection = effectiveSelectionIDs(rawSelection)
        let selected = viewModel.results.filter { selection.contains($0.id) }
        let actionable = selected.filter { $0.fileURL.isFileURL && !$0.isInsideArchive && !$0.isPasswordProtected }
        if !actionable.isEmpty {
            viewModel.openResults(actionable)
            return
        }
        guard let state = appState, let first = selected.first else { return }
        viewModel.goToFile(result: first, appState: state)
    }

    func trashSelectedResults(_ rawSelection: Set<FindFilesResult.ID>) {
        let selection = effectiveSelectionIDs(rawSelection)
        let actionable = viewModel.results.filter {
            selection.contains($0.id) && $0.fileURL.isFileURL && !$0.isInsideArchive && !$0.isPasswordProtected
        }
        guard !actionable.isEmpty else { return }
        viewModel.trashResults(actionable)
    }

    // MARK: - Alternative Menu (⌥R-Menu)
    @ViewBuilder
    func resultAlternativeMenu(selection rawSelection: Set<FindFilesResult.ID>) -> some View {
        let selection = effectiveSelectionIDs(rawSelection)
        let selected = viewModel.results.filter { selection.contains($0.id) }
        let actionable = selected.filter { $0.fileURL.isFileURL && !$0.isInsideArchive && !$0.isPasswordProtected }
        Menu("File Ops") {
            Button { viewModel.copyResults(actionable) } label: {
                ContextMenuLabel(actionable.count == 1 ? "Copy to Folder…" : "Copy \(actionable.count) Items to Folder…", systemImage: "doc.on.doc")
            }
            .disabled(actionable.isEmpty)
            Button { viewModel.moveResults(actionable) } label: {
                ContextMenuLabel(actionable.count == 1 ? "Move to Folder…" : "Move \(actionable.count) Items to Folder…", systemImage: "arrow.right.doc.on.clipboard")
            }
            .disabled(actionable.isEmpty)
            Button(role: .destructive) { viewModel.trashResults(actionable) } label: {
                ContextMenuLabel(actionable.count == 1 ? "Move to Trash" : "Move \(actionable.count) Items to Trash", systemImage: "trash")
            }
            .disabled(actionable.isEmpty)
        }
        Menu("File Type") {
            Button { viewModel.openResults(actionable) } label: {
                ContextMenuLabel(actionable.count == 1 ? "Open" : "Open \(actionable.count) Items", systemImage: "arrow.up.right.square")
            }
            .disabled(actionable.isEmpty)
            Button {
                RevealInFinderService.shared.revealInFinder(actionable.map(\.fileURL))
            } label: {
                ContextMenuLabel("Reveal in Finder", systemImage: "folder")
            }
            .disabled(actionable.isEmpty)
            Button { viewModel.copyPaths(for: selected) } label: {
                ContextMenuLabel(selected.count == 1 ? "Copy Path" : "Copy \(selected.count) Paths", systemImage: "link")
            }
        }
        Divider()
        Button { viewModel.selectAllResults() } label: { ContextMenuLabel("Select All", systemImage: "checkmark.square") }
    }

    // MARK: - Standard Context Menu

    @ViewBuilder
    func resultStandardMenu(selection rawSelection: Set<FindFilesResult.ID>) -> some View {
        let selection = effectiveSelectionIDs(rawSelection)
        let selected = viewModel.results.filter { selection.contains($0.id) }
        let actionable = selected.filter { $0.fileURL.isFileURL && !$0.isInsideArchive && !$0.isPasswordProtected }
        if selected.count == 1, let result = selected.first {
            Button {
                if let state = appState { viewModel.goToFile(result: result, appState: state) }
            } label: {
                ContextMenuLabel("Go to File", systemImage: "scope")
            }
            .disabled(appState == nil)
            Button { viewModel.revealInFinder(result: result) } label: { ContextMenuLabel("Reveal in Finder", systemImage: "folder") }
                .disabled(!result.fileURL.isFileURL)
        } else if selected.count > 1 {
            Button {
                RevealInFinderService.shared.revealInFinder(actionable.map(\.fileURL))
            } label: {
                ContextMenuLabel("Reveal in Finder", systemImage: "folder")
            }
            .disabled(actionable.isEmpty)
        }
        Button {
            viewModel.openResults(actionable)
        } label: {
            ContextMenuLabel(actionable.count == 1 ? "Open" : "Open \(actionable.count) Items", systemImage: "arrow.up.right.square")
        }
        .disabled(actionable.isEmpty)
        Divider()
        Button {
            viewModel.copyResults(actionable)
        } label: {
            ContextMenuLabel(actionable.count == 1 ? "Copy to Folder…" : "Copy \(actionable.count) Items to Folder…", systemImage: "doc.on.doc")
        }
        .disabled(actionable.isEmpty)
        Button {
            viewModel.moveResults(actionable)
        } label: {
            ContextMenuLabel(actionable.count == 1 ? "Move to Folder…" : "Move \(actionable.count) Items to Folder…", systemImage: "arrow.right.doc.on.clipboard")
        }
        .disabled(actionable.isEmpty)
        Button(role: .destructive) {
            viewModel.trashResults(actionable)
        } label: {
            ContextMenuLabel(actionable.count == 1 ? "Move to Trash" : "Move \(actionable.count) Items to Trash", systemImage: "trash")
        }
        .disabled(actionable.isEmpty)
        Divider()
        Button {
            viewModel.copyPaths(for: selected)
        } label: {
            ContextMenuLabel(selected.count == 1 ? "Copy Path" : "Copy \(selected.count) Paths", systemImage: "link")
        }
        Divider()
        Button { viewModel.selectAllResults() } label: { ContextMenuLabel("Select All", systemImage: "checkmark.square") }
        Button { viewModel.copyResultPaths() } label: { ContextMenuLabel("Copy All Paths", systemImage: "doc.on.clipboard") }
            .disabled(viewModel.results.isEmpty)
        Button { viewModel.exportResults() } label: { ContextMenuLabel("Export Results…", systemImage: "square.and.arrow.up") }
            .disabled(viewModel.results.isEmpty)
    }

}
