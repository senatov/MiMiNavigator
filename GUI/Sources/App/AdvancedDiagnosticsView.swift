import SwiftUI

// MARK: - Advanced Diagnostics
struct AdvancedDiagnosticsView: View {
    let appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var sample: ResourceDiagnostics?
    @State private var cpuPercent: Double?

    // MARK: - Body
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "waveform.path.ecg").foregroundStyle(.tint)
                Text("Advanced Diagnostics").font(.headline)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Close diagnostics"))
                .keyboardShortcut(.cancelAction)
            }
            if let sample {
                DiagnosticsReadings(sample: sample, cpuPercent: cpuPercent,
                                    left: appState.displayedLeftFiles.count, right: appState.displayedRightFiles.count,
                                    sessions: RemoteConnectionManager.shared.connections.filter { $0.protocolType == .sftp && $0.provider.isConnected }.count,
                                    delays: ResponsivenessDiagnostics.shared.reportedDelayCount)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            Divider()
            Label { Text("Updates every second while open") } icon: { Image(systemName: "clock") }
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(18)
        .frame(width: 388)
        .task {
            while !Task.isCancelled, !appState.isTerminating, let scanner = appState.scanner {
                let next = await ResourceDiagnostics.read(scanner: scanner)
                guard !Task.isCancelled else { return }
                cpuPercent = next.cpu?.percent(since: sample?.cpu)
                sample = next
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
        }
    }
}

// MARK: - Diagnostics Readings
private struct DiagnosticsReadings: View {
    let sample: ResourceDiagnostics
    let cpuPercent: Double?
    let left: Int
    let right: Int
    let sessions: Int
    let delays: Int

    // MARK: - Body
    var body: some View {
        VStack(spacing: 8) {
            DiagnosticRow("Physical footprint", value: memory(sample.memory.footprintBytes))
            DiagnosticRow("Resident memory", value: memory(sample.memory.residentBytes))
            DiagnosticRow("Compressed memory", value: memory(sample.memory.compressedBytes))
            Divider()
            DiagnosticRow("CPU", value: cpuPercent.map { String(format: "%.1f%%", $0) } ?? "—")
                .help(Text("100% corresponds to one CPU core."))
            DiagnosticRow("Threads", value: String(sample.threads))
            DiagnosticRow("Main queue delays", value: String(delays)).help(Text("Reported since launch"))
            DiagnosticRow("Child processes", value: String(sample.children.count))
            if !sample.children.isEmpty {
                ScrollView {
                    Text(sample.children.joined(separator: "\n")).font(.caption.monospaced())
                        .frame(maxWidth: .infinity, alignment: .trailing).textSelection(.enabled)
                }
                .frame(height: min(80, CGFloat(sample.children.count) * 17))
            }
            Divider()
            DiagnosticRow("Active scans", value: String(sample.scans))
            DiagnosticRow("Directory watchers", value: String(sample.watchers))
            DiagnosticRow("SFTP sessions", value: String(sessions))
            Grid(alignment: .trailing, horizontalSpacing: 16, verticalSpacing: 6) {
                GridRow {
                    Color.clear.frame(height: 1)
                    Text("Left")
                    Text("Right")
                }.font(.caption).foregroundStyle(.secondary)
                GridRow {
                    Text("Panel entries").gridColumnAlignment(.leading)
                    Text(left, format: .number)
                    Text(right, format: .number)
                }
                GridRow {
                    Text("File cache entries")
                    Text(sample.cachedLeft, format: .number)
                    Text(sample.cachedRight, format: .number)
                }
            }
        }
        .monospacedDigit()
    }

    // MARK: - Binary Memory Units
    private func memory(_ bytes: UInt64) -> String {
        String(format: "%.1f MiB", Double(bytes) / 1_048_576)
    }
}

// MARK: - Diagnostic Row
private struct DiagnosticRow: View {
    let label: LocalizedStringKey
    let value: String

    init(_ label: LocalizedStringKey, value: String) {
        self.label = label
        self.value = value
    }

    // MARK: - Body
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Text(value).fontWeight(.medium)
        }
        .accessibilityElement(children: .combine)
    }
}
