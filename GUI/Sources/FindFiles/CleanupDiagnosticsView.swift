import SwiftUI

// MARK: - Local Cleanup Diagnostics
struct CleanupDiagnosticsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var memory = ""
    @State private var metrics = ""
    @State private var services: [String] = []
    @State private var status = ""
    @State private var busy = false
    @State private var action: Task<Void, Never>?
    @State private var lastRun = AIWorkload.lastRun
    @State private var confirm = false
    let excluded: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Cleanup Diagnostics").font(.title2.bold())
                Spacer()
                Button("Refresh") { run(.refresh) }.disabled(busy)
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Application memory").font(.headline)
                    Text(memory)
                    Text("Changes include other concurrent activity. Confirm suspected retention with Instruments.").foregroundStyle(.secondary)
                    Text("Cleanup database").font(.headline)
                    Text(metrics)
                    Button("Maintain Cache…") { confirm = true }.disabled(busy || metrics.isEmpty)
                    Text("Launch services with missing executables").font(.headline)
                    Text("Read-only check of accessible user and system launch items. A missing path can be temporary. Services may be shared.")
                    if services.isEmpty { Text("No missing targets found in checked items.").foregroundStyle(.secondary) }
                    ForEach(services, id: \.self) { Text($0).textSelection(.enabled) }
                    Text("Local AI").font(.headline)
                    Text(lastRun)
                    Text("Review sends only the memory and database figures above and the service count to the selected provider. It cannot change anything.")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Button("Review Statistics with AI") { run(.review) }
                    .disabled(busy || metrics.isEmpty || LocalAIService.selection == LocalAIService.disabled)
                if busy { ProgressView().controlSize(.small) }
                Text(status).font(.callout)
            }
        }
        .padding(20)
        .frame(width: 640, height: 550)
        .onAppear { run(.refresh) }
        .onDisappear { action?.cancel() }
        .alert("Maintain Cleanup.sqlite?", isPresented: $confirm) {
            Button("Maintain") { run(.maintain) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Remove up to 500 cached hashes older than 30 days and request a passive WAL checkpoint. No user files are changed.")
        }
    }

    private enum Operation { case refresh, review, maintain }

    // MARK: - Separate User Actions From Model Advice
    private func run(_ operation: Operation) {
        guard !busy else { return }
        status = ""
        busy = true
        action = Task {
            defer { busy = false; lastRun = AIWorkload.lastRun }
            do {
                if operation == .review {
                    let input = "\(memory)\n\(metrics)\nMissing service targets: \(services.count)"
                    let instructions = "Consider aggregate app diagnostics. Suggest REVIEW if memory increases substantially without more rows, the WAL is large relative to the database, expired hashes accumulate, or service targets are missing. Otherwise KEEP."
                    guard let provider = try await LocalAIService.resolve(LocalAIService.selection),
                          let flag = try await AIWorkload.classify(provider, instructions: instructions, input: input, background: false)
                    else { status = "AI unavailable or paused by resource limits."; return }
                    status = flag ? "AI suggests inspecting these readings." : "AI found no clear concern in these readings."
                    return
                }
                if operation == .maintain {
                    let count = try await JunkScanDatabase.shared.maintainCache()
                    status = "Expired hashes removed: \(count)."
                }
                let snapshot = await AIWorkload.sample()
                let summary = "Current footprint \(snapshot.footprint / 1_048_576) MiB · cached panel rows \(snapshot.rows)"
                let warnings = AIWorkload.growth.sorted().map { "Check retained memory after \($0.lowercased())." }
                memory = ([summary] + AIWorkload.measurements.values.sorted() + warnings).joined(separator: "\n")
                metrics = try await JunkScanDatabase.shared.cacheMetrics()
                if operation == .refresh { services = try await ServiceAudit.report(excluded: excluded) }
            } catch {
                status = "Could not complete this check. No automatic cleanup was requested by AI."
            }
        }
    }
}
