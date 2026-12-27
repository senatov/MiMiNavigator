import SwiftUI

// MARK: - Breadcrumb Font Preference
struct BreadcrumbFontPreference: DynamicProperty {
    static let key = "breadcrumb.fontName"
    @AppStorage(Self.key) var name = ""

    // MARK: - Resolve Typeface
    func font(size: CGFloat, weight: NSFont.Weight = .light) -> NSFont {
        if !name.isEmpty, let selected = NSFont(name: name, size: size) { return selected }
        return .systemFont(ofSize: size, weight: weight)
    }
}
