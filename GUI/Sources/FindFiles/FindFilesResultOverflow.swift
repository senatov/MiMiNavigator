import AppKit
import FindFilesKit
import FileModelKit
import SwiftUI

// MARK: - Result Overflow Indicator
struct FindFilesResultOverflow: View {
    let result: FindFilesResult
    let text: String
    let selected: Bool
    let isWindowKey: Bool
    let isName: Bool

    private var indicatorColor: Color? {
        guard selected else { return nil }
        return isWindowKey ? Color(nsColor: .alternateSelectedControlTextColor) : Color(nsColor: .controlTextColor)
    }

    var body: some View {
        FileInfoButton(
            file: CustomFile(name: result.fileName, path: result.filePath),
            isSelected: selected,
            displayedText: text,
            fullText: isName ? result.fileName + "\n" + result.filePath : FindFilesResultsSizing.detailText(for: result),
            textFont: isName
                ? .systemFont(ofSize: NSFont.systemFontSize, weight: .regular)
                : .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular),
            indicatorColor: indicatorColor
        )
    }
}
