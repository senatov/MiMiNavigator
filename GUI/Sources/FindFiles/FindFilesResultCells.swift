import AppKit
import FindFilesKit
import SwiftUI

// MARK: - Result Cell Style
struct FindFilesResultCellStyle {
    let theme: ColorTheme
    let isSelected: Bool
    let isWindowKey: Bool

    func foreground(_ base: Color, for result: FindFilesResult) -> Color {
        if isSelected {
            return isWindowKey ? Color(nsColor: .alternateSelectedControlTextColor) : Color(nsColor: .controlTextColor)
        }
        return result.isPasswordProtected ? .red : base
    }

    func background(for result: FindFilesResult) -> Color {
        result.isPasswordProtected && !isSelected ? Color.red.opacity(0.18) : .clear
    }
}

// MARK: - Result Cell Background
extension View {
    func findFilesResultBackground(_ result: FindFilesResult, style: FindFilesResultCellStyle) -> some View {
        background(style.background(for: result))
    }
}

// MARK: - Result Number Cell
struct FindFilesResultNumberCell: View {
    let result: FindFilesResult
    let number: Int?
    let style: FindFilesResultCellStyle

    var body: some View {
        Text(number.map { "\($0)" } ?? "–")
            .font(DesignTokens.Typography.tableMono)
            .foregroundStyle(style.foreground(.secondary, for: result))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .findFilesResultBackground(result, style: style)
    }
}

// MARK: - Result Name Cell
struct FindFilesResultNameCell: View {
    let result: FindFilesResult
    let style: FindFilesResultCellStyle

    var body: some View {
        HStack(spacing: 6) {
            Image(nsImage: SmartIconService.icon(
                for: result.fileURL,
                size: NSSize(width: DesignTokens.Row.iconSize, height: DesignTokens.Row.iconSize)
            ))
            .resizable()
            .interpolation(.high)
            .frame(width: DesignTokens.Row.iconSize, height: DesignTokens.Row.iconSize)
            .opacity(result.isInsideArchive ? 0.75 : 1.0)
            .accessibilityHidden(true)
            Text(result.fileName)
                .font(DesignTokens.Typography.tableCell)
                .foregroundStyle(style.foreground(
                    result.isInsideArchive ? style.theme.archivePathColor : style.theme.columnNameColor,
                    for: result
                ))
                .lineLimit(1)
                .truncationMode(.middle)
                .help(result.fileName)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay {
                    FindFilesResultOverflow(
                        result: result,
                        text: result.fileName,
                        selected: style.isSelected,
                        isWindowKey: style.isWindowKey,
                        isName: true
                    )
                }
        }
        .accessibilityElement(children: .combine)
        .findFilesResultBackground(result, style: style)
    }
}

// MARK: - Result Location Cell
struct FindFilesResultLocationCell: View {
    let result: FindFilesResult
    let style: FindFilesResultCellStyle

    var body: some View {
        Text(FindFilesResultsSizing.displayedLocation(for: result))
            .font(DesignTokens.Typography.tableCell)
            .foregroundStyle(style.foreground(
                result.isInsideArchive ? style.theme.archivePathColor : style.theme.columnDateColor,
                for: result
            ))
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay {
                FindFilesResultOverflow(
                    result: result,
                    text: FindFilesResultsSizing.displayedLocation(for: result),
                    selected: style.isSelected,
                    isWindowKey: style.isWindowKey,
                    isName: false
                )
            }
            .help(FindFilesResultsSizing.detailText(for: result))
            .accessibilityLabel(FindFilesResultsSizing.detailText(for: result))
            .findFilesResultBackground(result, style: style)
    }
}

// MARK: - Result Date Cell
struct FindFilesResultDateCell: View {
    let result: FindFilesResult
    let style: FindFilesResultCellStyle

    var body: some View {
        Text(FindFilesResultsSizing.formatDate(result.modifiedDate))
            .font(DesignTokens.Typography.tableMono)
            .foregroundStyle(style.foreground(style.theme.columnDateColor, for: result))
            .frame(maxWidth: .infinity, alignment: .leading)
            .findFilesResultBackground(result, style: style)
    }
}

// MARK: - Result Size Cell
struct FindFilesResultSizeCell: View {
    let result: FindFilesResult
    let style: FindFilesResultCellStyle

    var body: some View {
        Text(FindFilesResultsSizing.formatSize(result.fileSize))
            .font(DesignTokens.Typography.tableMono)
            .foregroundStyle(style.foreground(style.theme.columnSizeColor, for: result))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .findFilesResultBackground(result, style: style)
    }
}

// MARK: - Result Match Cell
struct FindFilesResultMatchCell: View {
    let result: FindFilesResult
    let style: FindFilesResultCellStyle

    var body: some View {
        Group {
            if result.isPasswordProtected {
                HStack(spacing: 4) {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(style.foreground(.red, for: result))
                        .accessibilityHidden(true)
                    Text(L10n.FindFiles.passwordProtected)
                        .foregroundStyle(style.foreground(.red, for: result))
                }
                .font(DesignTokens.Typography.tableCell)
                .help(FindFilesResultsSizing.detailText(for: result))
            } else if let match = FindFilesResultsSizing.matchText(for: result) {
                Text(match)
                    .font(result.lineNumber == nil ? DesignTokens.Typography.tableCell : DesignTokens.Typography.tableMono)
                    .foregroundStyle(style.foreground(style.theme.columnNameColor, for: result))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(match)
            } else {
                Text(L10n.FindFiles.noMatch)
                    .font(DesignTokens.Typography.tableCell)
                    .foregroundStyle(style.foreground(.secondary, for: result))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .findFilesResultBackground(result, style: style)
    }
}
