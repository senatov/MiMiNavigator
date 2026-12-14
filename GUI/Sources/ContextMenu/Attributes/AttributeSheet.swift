import FileModelKit
import SwiftUI

// MARK: - Attribute sheet
extension CntMenuCoord {
    // MARK: - Present selection
    func presentAttributes(_ files: [CustomFile], panel: FavPanelSide, appState: AppState) {
        guard let parent = NSApp.keyWindow ?? NSApp.mainWindow else { return }
        guard !appState.isRemotePanel(panel), !appState.archiveState(for: panel).isInsideArchive,
              files.allSatisfy({ !$0.isFromArchiveSearch && !$0.isParentEntry && $0.urlValue.isFileURL }) else {
            ErrorAlertService.show(title: "Attributes Unavailable", message: "Select files outside archives and remote sessions.")
            return
        }
        let urls = files.map(\.urlValue)
        let sheet = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        sheet.title = "Attributes"
        sheet.contentViewController = NSHostingController(rootView: AttributeEditor(urls: urls) { [weak sheet] in
            if let sheet { sheet.sheetParent?.endSheet(sheet) }
        })
        parent.beginSheet(sheet) { result in
            Task { @MainActor in
                await appState.scanner.clearCooldown(for: panel)
                await appState.refreshFiles(for: panel, force: true)
            }
        }
    }
}

// MARK: - Administrator unlock
enum AttributeUnlock {
    // MARK: - Authorize only user-immutable flag removal
    @MainActor static func authorize(_ items: [AttributeTarget]) throws {
        guard !items.isEmpty else { return }
        var descriptors = [Int32]()
        defer { for fd in descriptors { close(fd) } }
        for item in items {
            guard item.canUnlock && item.needsAdmin else { throw POSIXError(.EPERM) }
            try AttributeTarget.withItem(item.url) { current, fd in
                guard current.volumePath == item.volumePath, current.canUnlock else { throw POSIXError(.ESTALE) }
                let pin = fcntl(fd, F_DUPFD_CLOEXEC, 0)
                guard pin >= 0 else { throw AttributeTarget.failure }
                descriptors.append(pin)
            }
        }
        // Only numeric volume and inode IDs reach the shell. Keep each inode pinned during authorization.
        let paths = items.map(\.volumePath).joined(separator: " ")
        let source = """
        do shell script "/usr/bin/chflags -h nouchg \(paths)" with administrator privileges with prompt "Unlock \(items.count) selected item(s) in MiMiNavigator."
        """
        guard let script = NSAppleScript(source: source) else { throw POSIXError(.EINVAL) }
        var error: NSDictionary?
        script.executeAndReturnError(&error)
        if let error {
            throw NSError(domain: "AttributeUnlock", code: -1, userInfo: [
                NSLocalizedDescriptionKey: error[NSAppleScript.errorMessage] as? String ?? "Unlock failed."
            ])
        }
    }
}
