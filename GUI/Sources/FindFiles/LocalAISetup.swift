import SwiftUI

// MARK: - Optional Local Model Setup
@MainActor @Observable
final class LocalAISetup {
    static let shared = LocalAISetup()
    var status = ""
    var busy = false
    var offerInstall = false
    private var installation: Task<Void, Never>?
    private var window: NSWindow?

    // MARK: - First Install Only
    func firstRun() {
        guard MiMiDefaults.shared.isNewProfile, NSClassFromString("XCTestCase") == nil else { return }
        Task {
            try? await Task.sleep(for: .seconds(4))
            guard Self.eligible, LocalAIService.selection != LocalAIService.disabled else { return }
            if JunkAIReviewer.isAvailable, (try? await LocalAIService.test(JunkAIReviewer())) == true { return }
            let providers = await LocalAIService.discover().filter { $0.id != "apple" }
            guard Self.eligible else { return }
            present(providers)
        }
    }

    static var eligible: Bool {
        #if arch(arm64)
        let disk = try? URL.applicationSupportDirectory.resourceValues(forKeys: [.volumeAvailableCapacityKey])
        return fits(memory: ProcessInfo.processInfo.physicalMemory, disk: disk?.volumeAvailableCapacity ?? 0)
            && AIWorkload.allowed(background: false)
        #else
        return false
        #endif
    }

    static func fits(memory: UInt64, disk: Int) -> Bool {
        memory >= 8 * 1_073_741_824 && disk >= 3_000_000_000
    }

    // MARK: - Present Without Blocking Startup
    func present(_ providers: [any LocalAIProvider]) {
        if let window, window.isVisible { window.makeKeyAndOrderFront(nil); return }
        if !busy {
            status = ""
            offerInstall = !providers.contains { $0.id != "apple" }
        }
        let controller = NSHostingController(rootView: LocalAISetupView(providers: providers))
        let panel = NSWindow(contentViewController: controller)
        panel.title = "Optional Local AI"
        panel.isReleasedWhenClosed = false
        panel.styleMask = [.titled, .closable]
        panel.center()
        window = panel
        panel.makeKeyAndOrderFront(nil)
    }

    // MARK: - Test Before Changing Preferences
    func start(_ provider: (any LocalAIProvider)?) {
        guard !busy, AIWorkload.allowed(background: false) else { status = "Wait for memory or thermal pressure to subside."; return }
        busy = true
        status = provider == nil ? "Preparing llama.cpp and verifying the model download…" : "Testing the selected model…"
        installation = Task {
            defer { busy = false; installation = nil }
            do {
                if provider == nil {
                    guard Self.eligible else { throw CocoaError(.fileWriteOutOfSpace) }
                    try await ManagedQwen.install()
                }
                let chosen = provider ?? ManagedQwen()
                guard try await LocalAIService.test(chosen) else { throw URLError(.badServerResponse) }
                try Task.checkCancellation()
                LocalAIService.selection = chosen.id
                offerInstall = false
                status = "Ready · \(chosen.title). New reviews will use this model."
            } catch {
                offerInstall = true
                status = Task.isCancelled ? "Cancelled. Completed installations remain on disk." : "Setup failed. Check the runtime, model and connection. Your AI selection is unchanged."
            }
        }
    }

    func cancel() { installation?.cancel() }
    func close() { window?.close() }
}

// MARK: - Installation Consent
struct LocalAISetupView: View {
    let providers: [any LocalAIProvider]
    @State private var selected = ""
    private let setup = LocalAISetup.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Optional local AI for Cleanup").font(.title2.bold())
            Text("Review possible leftovers from uninstalled apps using entry names and categories. You can also ask for a second opinion on memory and database statistics. AI never deletes files or runs SQL.")
            Text("All standard checks work without AI. You can set this up later in Find Files → Cleanup.")
            if !providers.isEmpty {
                Picker("Existing model", selection: $selected) {
                    Text("Choose a trusted model").tag("")
                    ForEach(providers, id: \.id) { Text($0.title).tag($0.id) }
                }
                Text("A local server may forward requests. Only use providers you trust.").font(.caption)
                Button("Test and Use") { setup.start(providers.first { $0.id == selected }) }
                    .disabled(selected.isEmpty || setup.busy)
            }
            if ManagedQwen.installed {
                Text("The managed Qwen3 model is installed. Select it above to test it.")
            } else if !setup.offerInstall {
                Button("No usable model? Show installation options") { setup.offerInstall = true }
                    .disabled(setup.busy)
            } else if !LocalAISetup.eligible {
                Text("Installation requires Apple silicon, 8 GB of memory, 3 GB free and normal system conditions.")
            } else if !FileManager.default.isExecutableFile(atPath: ManagedQwen.executable.path) && !FileManager.default.isExecutableFile(atPath: ManagedQwen.brew.path) {
                Text("To install Qwen3, first install Homebrew or llama.cpp under /opt/homebrew.")
            } else {
                Text("If no existing model works, download Qwen3 1.7B from Unsloth on Hugging Face (1.11 GB). If needed, Homebrew will also install llama.cpp and its dependencies. Inference runs offline on this Mac.")
                Button("Install and Test Qwen3") { setup.start(nil) }.disabled(setup.busy)
            }
            if !setup.status.isEmpty { Text(setup.status).font(.callout) }
            HStack {
                if setup.busy {
                    ProgressView().controlSize(.small)
                    Button("Cancel Setup") { setup.cancel() }
                }
                Spacer()
                Button(setup.busy ? "Hide" : setup.status.isEmpty ? "Skip Setup" : "Close") { setup.close() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(22)
        .frame(width: 490)
        .fixedSize(horizontal: false, vertical: true)
    }
}
