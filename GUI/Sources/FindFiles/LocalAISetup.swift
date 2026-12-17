import SwiftUI

// MARK: - Optional Local Model Setup
@MainActor @Observable
final class LocalAISetup {
    static let shared = LocalAISetup()
    var status = ""
    var busy = false
    var offerInstall = false
    var revision: LocalModelUpdate.Revision?
    var checkedID: String?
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
    func present(_ providers: [any LocalAIProvider], over parent: NSWindow? = nil) {
        if let window, window.isVisible { window.makeKeyAndOrderFront(nil); return }
        if !busy {
            status = ""
            revision = nil
            checkedID = nil
            offerInstall = !providers.contains { $0.id != "apple" }
        }
        let controller = NSHostingController(rootView: LocalAISetupView(providers: providers))
        let panel = NSPanel(contentViewController: controller)
        panel.title = "Optional Local AI"
        panel.isReleasedWhenClosed = false
        panel.styleMask = [.titled, .closable]
        WindowPresentationPolicy.apply(.modalDecision, to: panel)
        if let parent, parent.isVisible, let screen = parent.screen {
            let frame = NSRect(x: parent.frame.midX - panel.frame.width / 2,
                               y: parent.frame.midY - panel.frame.height / 2,
                               width: panel.frame.width, height: panel.frame.height)
            panel.setFrame(panel.constrainFrameRect(frame, to: screen), display: false)
        } else {
            panel.center()
        }
        window = panel
        panel.makeKeyAndOrderFront(nil)
    }

    // MARK: - Test Before Changing Preferences
    func start(_ provider: (any LocalAIProvider)?) {
        guard !busy, AIWorkload.allowed(background: false) else { status = "Wait for memory or thermal pressure to subside."; return }
        busy = true
        status = provider == nil ? "Preparing llama.cpp and verifying the model download…" : "Testing the selected model…"
        installation = Task {
            var stage = "Model test"
            defer { busy = false; installation = nil }
            do {
                if provider == nil {
                    guard Self.eligible else { throw CocoaError(.fileWriteOutOfSpace) }
                    stage = "Qwen3 installation"
                    try await ManagedQwen.install()
                    stage = "Offline Qwen3 test"
                    status = "Testing Qwen3 offline…"
                }
                let chosen = provider ?? ManagedQwen()
                guard try await LocalAIService.test(chosen) else { throw URLError(.badServerResponse) }
                try Task.checkCancellation()
                LocalAIService.selection = chosen.id
                offerInstall = false
                status = "Ready · \(chosen.title). New reviews will use this model."
            } catch {
                offerInstall = true
                if Task.isCancelled { status = "Cancelled. Completed installations remain on disk." }
                else {
                    let failure = error as NSError
                    let reason = (error as? QwenSetupError)?.errorDescription ?? failure.localizedDescription
                    status = "\(stage) failed. \(reason) Your AI selection is unchanged."
                    log.error("[LocalAI] \(stage) failed: \(failure.domain) \(failure.code) \((error as? QwenSetupError)?.errorDescription ?? "")")
                }
            }
        }
    }

    // MARK: - Check or Apply a Specific Weight Revision
    func update(_ provider: any LocalAIProvider, install: Bool) {
        guard !busy, let target = LocalModelUpdate(provider) else { return }
        let pending = checkedID == provider.id ? revision : nil
        guard !install || pending?.current == false else { return }
        busy = true
        status = install ? "Downloading, verifying and testing \(provider.title)…" : "Comparing local weights with \(target.repository) on Hugging Face…"
        revision = nil
        checkedID = nil
        installation = Task {
            defer { busy = false; installation = nil }
            do {
                if install, let pending {
                    try await target.apply(pending)
                    status = "Updated \(provider.title). Previous weights saved as \(target.filename).previous."
                    if provider is QwenHelper { status += " Restart the shared helper when idle to load the new weights." }
                } else {
                    let result = try await target.check()
                    try Task.checkCancellation()
                    revision = result
                    checkedID = provider.id
                    status = result.summary
                }
            } catch {
                if Task.isCancelled { status = "Update cancelled." }
                else if (error as? CocoaError)?.code == .fileWriteOutOfSpace { status = "Free space for the new weights plus 1 GB, then check again." }
                else { status = "Could not \(install ? "update" : "check") \(provider.title). \(error.localizedDescription) The installed model is unchanged." }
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

    private var provider: (any LocalAIProvider)? { providers.first { $0.id == selected } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Optional local AI for Cleanup").font(.title2.bold())
            Text("Review possible leftovers from uninstalled apps using entry names and categories. You can also ask for a second opinion on memory and database statistics. AI never deletes files or runs SQL.")
            Text("All installed models can use both AI features. Choose one for new requests. Standard checks work without AI.")
            Text("Automatic tries Apple first, then managed Qwen, then the shared helper. Off stops new AI reviews. Set either option in Cleanup → Local AI.").font(.callout)
            if !providers.isEmpty {
                Picker("Existing model", selection: $selected) {
                    Text("Choose a model").tag("")
                    ForEach(providers, id: \.id) { Text($0.title).tag($0.id) }
                }
                .disabled(setup.busy)
                if let provider {
                    Text(provider.connectionDetails).font(.callout).textSelection(.enabled)
                    Text("Test and Use sends a sample without filenames. A successful reply selects this model.").font(.caption)
                    HStack {
                        Button("Test and Use") { setup.start(provider) }
                        if let target = LocalModelUpdate(provider) {
                            Button("Check for Updates") { setup.update(provider, install: false) }
                                .help("Compare the installed file with the same model on Hugging Face. No weights are downloaded.")
                            if setup.checkedID == selected, setup.revision?.current == false {
                                Button("Download and Update") { setup.update(provider, install: true) }
                                    .help("Replace only " + target.filename + " after verification and a local test.")
                            }
                        }
                    }
                    .disabled(setup.busy)
                    if let target = LocalModelUpdate(provider) {
                        Text(target.path.path).font(.caption).textSelection(.enabled)
                        Text("Updates keep the same model size and save one previous copy. Shared weights also change for other apps.").font(.caption)
                    }
                }
            }
            if ManagedQwen.installed {
                Text("MiMiNavigator’s own Qwen3 is installed. Select it above to check for updates.").font(.caption)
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
            if !setup.status.isEmpty { Text(setup.status).font(.callout).textSelection(.enabled) }
            HStack {
                if setup.busy {
                    ProgressView().controlSize(.small)
                    Button("Cancel") { setup.cancel() }
                }
                Spacer()
                Button(setup.busy ? "Hide" : setup.status.isEmpty ? "Skip Setup" : "Close") { setup.close() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(22)
        .frame(width: 550)
        .onAppear {
            let current = LocalAIService.selection
            selected = providers.first { $0.id == current }?.id ?? providers.first?.id ?? ""
        }
        .onChange(of: selected) { old, _ in
            if !old.isEmpty && !setup.busy { setup.status = "" }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
