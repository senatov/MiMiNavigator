// FileConflictDialog.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 23.01.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: File conflict dialog with per-file actions and "for all" batch reuse.

import SwiftUI

// MARK: - File Conflict Dialog

struct FileConflictDialog: View {
    let conflict: FileConflictInfo
    /// how many conflicting files remain in the batch (including this one)
    let remainingCount: Int
    let onResolve: (BatchConflictDecision) -> Void

    @State private var applyToAll = false


    var body: some View {
        VStack(spacing: 0) {
            headerSection
            Divider()
            contentSection
            if remainingCount > 1 {
                Divider()
                applyToAllSection
            }
            Divider()
            buttonSection
        }
        .keyboardFocusSection()
        .frame(width: 720)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}


// MARK: - Sections

private extension FileConflictDialog {

    var headerSection: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 28))
                .foregroundStyle(.yellow)
            VStack(alignment: .leading, spacing: 2) {
                Text("File already exists")
                    .font(.system(size: 14, weight: .semibold))
                Text("A file named \"\(conflict.targetName)\" already exists in the destination.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.clear)
    }


    var contentSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose how to handle the incoming file.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 12) {
                FileInfoRow(
                    title: "Existing in destination",
                    url: conflict.targetURL,
                    name: conflict.targetName,
                    size: conflict.targetSize,
                    date: conflict.targetDate
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                transferArrow
                FileInfoRow(
                    title: "Incoming from source",
                    url: conflict.sourceURL,
                    name: conflict.sourceName,
                    size: conflict.sourceSize,
                    date: conflict.sourceDate
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            comparisonBadge
            Text("Save as Copy keeps the destination file and writes the incoming file under a new name.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .padding(16)
    }

    var transferArrow: some View {
        Image(systemName: "arrow.left")
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(width: 24, height: 54)
            .padding(.top, 18)
    }


    /// shows which file is newer/bigger
    var comparisonBadge: some View {
        HStack(spacing: 16) {
            if conflict.contentsMatch == true {
                contentComparisonBadge(icon: "checkmark.circle.fill", text: "File contents are identical", iconColor: .blue)
            } else if conflict.contentsMatch == false {
                contentComparisonBadge(icon: "exclamationmark.circle.fill", text: "File contents are different", iconColor: .orange)
            }
            if conflict.contentsMatch != true, let srcDate = conflict.sourceDate, let tgtDate = conflict.targetDate {
                comparisonChip(
                    icon: "clock",
                    text: modificationComparisonText(source: srcDate, target: tgtDate),
                    color: srcDate > tgtDate ? .blue : .orange
                )
            }
            if conflict.sourceSize != conflict.targetSize {
                comparisonChip(
                    icon: "doc",
                    text: sizeDiffText,
                    color: .gray
                )
            }
        }
    }


    /// Batch reuse checkbox on its own row — a plain checkbox, not a fake button.
    /// Only meaningful when further conflicts remain after this one.
    var applyToAllSection: some View {
        HStack(spacing: 8) {
            Toggle(isOn: $applyToAll) {
                Text("Apply to all remaining conflicts (\(remainingCount - 1) more)")
                    .font(.system(size: 13))
            }
            .toggleStyle(.checkbox)
            .help("Use the selected action for all remaining conflicts without showing this dialog again.")
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    var buttonSection: some View {
        HStack(spacing: 8) {
            ConflictButton(title: "Cancel", systemImage: "xmark", iconTint: .red, action: { resolve(.stop) })
                .keyboardShortcut(.cancelAction)
            Spacer()
            ConflictButton(title: "Skip Incoming", systemImage: "arrow.right", iconTint: .purple, action: { resolve(.skip) })
            ConflictButton(title: "Save as Copy", systemImage: "doc.on.doc", iconTint: .blue, action: { resolve(.keepBoth) })
            ConflictButton(title: "Replace Existing", systemImage: "arrow.clockwise", iconTint: .red, isPrimary: true, action: { resolve(.replace) })
                .keyboardShortcut(.defaultAction)
        }
        .padding(12)
        .background(.clear)
    }
}


// MARK: - Helpers

private extension FileConflictDialog {

    func resolve(_ resolution: ConflictResolution) {
        let shouldApplyToAll = resolution == .stop ? false : applyToAll
        onResolve(BatchConflictDecision(resolution: resolution, applyToAll: shouldApplyToAll))
    }


    func comparisonChip(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
            Text(text)
                .font(.system(size: 13, weight: .semibold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(color.opacity(0.1))
        .clipShape(Capsule())
    }


    func contentComparisonBadge(icon: String, text: String, iconColor: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(iconColor)
            Text(text)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.72), lineWidth: 0.8)
        }
    }


    var sizeDiffText: String {
        let diff = abs(conflict.sourceSize - conflict.targetSize)
        let formatted = ByteCountFormatter.string(fromByteCount: diff, countStyle: .file)
        return conflict.sourceSize > conflict.targetSize
            ? "Source is \(formatted) larger"
            : "Target is \(formatted) larger"
    }


    func modificationComparisonText(source: Date, target: Date) -> String {
        let difference = source.timeIntervalSince(target)
        if abs(difference) < 1 { return "Same modification time" }
        return difference > 0 ? "Source is newer" : "Target is newer"
    }
}


// MARK: - Preview

#Preview {
    FileConflictDialog(
        conflict: FileConflictInfo(
            source: URL(fileURLWithPath: "/Users/senat/Downloads/test.mp4"),
            target: URL(fileURLWithPath: "/private/tmp/test.mp4")
        ),
        remainingCount: 5,
        onResolve: { decision in
            log.debug("[FileConflict] resolved: \(decision)")
        }
    )
    .padding(40)
    .background(Color.gray.opacity(0.3))
}
