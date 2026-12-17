import SwiftUI

// MARK: - Cleanup AI Controls
struct LocalAIControls: View {
    @State private var selection = LocalAIService.selection
    @State private var providers: [any LocalAIProvider] = []
    @State private var result = ""
    @State private var operation: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("Local AI", selection: $selection) {
                Text("Off").tag(LocalAIService.disabled)
                Text("Automatic (Apple → Qwen)").tag(LocalAIService.automatic)
                ForEach(providers, id: \.id) { provider in
                    Text(provider.title).tag(provider.id)
                }
                if selection != LocalAIService.disabled && selection != LocalAIService.automatic && !providers.contains(where: { $0.id == selection }) {
                    Text(selection == "apple" ? "Apple Intelligence" : "Unavailable · \(selection)").tag(selection)
                }
            }
            .onChange(of: selection) {
                LocalAIService.selection = selection
                result = ""
            }
            HStack {
                Button("Setup") { LocalAISetup.shared.present(providers, over: FindFilesCoordinator.shared.sheetWindow) }
                Button("Discover") { discover() }
                Button("Test Connection") { test() }
                    .disabled(selection == LocalAIService.disabled)
            }
            HStack {
                if operation != nil { ProgressView().controlSize(.small) }
                Text(result.isEmpty ? hint : result)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(width: 290)
        .disabled(operation != nil)
        .onAppear { discover() }
        .onChange(of: LocalAISetup.shared.busy) { _, busy in
            if !busy { selection = LocalAIService.selection; discover() }
        }
        .onDisappear {
            operation?.cancel()
            operation = nil
        }
    }

    private var hint: String {
        switch selection {
        case "apple": JunkAIReviewer.statusText
        case LocalAIService.disabled: "New AI reviews are disabled."
        case LocalAIService.automatic: "Use Apple Intelligence when ready, then managed Qwen or the local-qwen helper."
        default: "All AI features enabled. Open Setup for connection details and model updates."
        }
    }

    // MARK: - Refresh Available Providers
    private func discover() {
        operation = Task {
            let found = await LocalAIService.discover()
            guard !Task.isCancelled else { return }
            providers = found
            result = ""
            operation = nil
        }
    }

    // MARK: - Test Without File Metadata
    private func test() {
        result = "Checking model response…"
        operation = Task {
            do {
                guard let provider = try await LocalAIService.resolve(selection),
                      try await LocalAIService.test(provider) else { throw URLError(.badServerResponse) }
                guard !Task.isCancelled else { return }
                result = "Ready · \(provider.title)"
            } catch {
                guard !Task.isCancelled else { return }
                result = "Test failed. Check model availability and access."
            }
            operation = nil
        }
    }
}
