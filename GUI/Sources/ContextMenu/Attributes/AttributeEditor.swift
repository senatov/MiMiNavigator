import SwiftUI

// MARK: - AttributeEditor
struct AttributeEditor: View {
    let urls: [URL]
    let dismiss: () -> Void
    @State private var items = [AttributeTarget]()
    @State private var edit = AttributeEdit()
    @State private var busy = true
    @State private var message = ""
    @State private var groups = [UInt32: String]()
    @State private var ownerName = ""
    @State private var groupName = ""
    @State private var ownerInput = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(urls.count == 1 ? urls[0].lastPathComponent : "\(urls.count) selected items", systemImage: "slider.horizontal.3")
                .font(.headline).lineLimit(1).truncationMode(.middle)
            if !items.isEmpty {
                unlockControls
                GroupBox("Dates & Time") {
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                        ForEach(AttributeTarget.dates.indices, id: \.self) { index in
                            dateRow(index)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(6)
                }
                HStack(alignment: .top, spacing: 14) {
                    GroupBox("Permissions") {
                        Grid(alignment: .center, horizontalSpacing: 18, verticalSpacing: 8) {
                            GridRow { Text(""); Text("Read"); Text("Write"); Text("Execute") }
                            ForEach(0..<3, id: \.self) { row in
                                GridRow {
                                    Text(["Owner", "Group", "Others"][row]).gridColumnAlignment(.leading)
                                    ForEach(0..<3, id: \.self) { column in
                                        bitButton(0o400 >> (row * 3 + column), permission: true,
                                                  label: ["Owner", "Group", "Others"][row] + " " + ["read", "write", "execute"][column])
                                    }
                                }
                            }
                        }.padding(6)
                    }
                    GroupBox("Flags") {
                        VStack(alignment: .leading, spacing: 9) {
                            bitButton(UInt32(UF_HIDDEN), label: "Hidden")
                            bitButton(UInt32(UF_NODUMP), label: "No dump")
                            bitButton(AttributeTarget.lock, label: "Locked")
                                .disabled(items.contains(where: \.locked))
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(6)
                    }
                }
                HStack {
                    Text("Owner")
                    TextField(ownerName, text: $ownerInput)
                        .disabled(!allowed(ATTR_CMN_OWNERID))
                        .help("Changing the owner requires root privileges. Enter a local account name.")
                        .onChange(of: ownerInput) { _, value in edit.owner = getpwnam(value)?.pointee.pw_uid }
                    Picker("Group", selection: $edit.group) {
                        Text(groupName).tag(UInt32?.none)
                        ForEach(groups.keys.sorted(), id: \.self) { id in
                            Text(groups[id] ?? String(id)).tag(Optional(id))
                        }
                    }.disabled(!allowed(ATTR_CMN_GRPID) || groups.isEmpty)
                }
                Text("Only edited fields change. A dash means mixed values. Changing the owner requires root. Other fields require permission and volume support for every item.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if !message.isEmpty {
                ScrollView { Text(message).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                    .frame(height: 58).foregroundStyle(.red)
            }
            Divider()
            HStack {
                Button("Reset") { reset() }.disabled(edit.empty && ownerInput.isEmpty)
                if busy { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel", action: dismiss).keyboardShortcut(.cancelAction)
                Button("Apply") { Task { await apply() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(edit.empty || (!ownerInput.isEmpty && edit.owner == nil))
            }
        }
        .padding(20).frame(width: 565).fixedSize(horizontal: false, vertical: true).disabled(busy)
        .task { await reload() }
    }

    // MARK: - Lock state
    @ViewBuilder private var unlockControls: some View {
        let locked = items.filter(\.locked)
        if !locked.isEmpty {
            let targets = locked.filter(\.canUnlock)
            let admin = targets.contains(where: \.needsAdmin)
            HStack {
                Label("\(locked.count) locked. Unlocking takes effect immediately.", systemImage: "lock.fill")
                    .font(.callout)
                Spacer()
                Button(admin ? "Unlock as Administrator…" : "Unlock (\(targets.count))") {
                    Task { await unlock(targets) }
                }.disabled(targets.isEmpty)
            }
        }
    }

    // MARK: - Date control
    private func dateRow(_ index: Int) -> some View {
        let key = AttributeTarget.dates[index]
        let label = ["Created", "Modified", "Last accessed"][index]
        let initial = items[0].times[index]
        let mixed = items.contains { $0.times[index] != initial }
        let value = Binding<Date>(get: { edit.dates[key] ?? initial }, set: { edit.dates[key] = $0 })
        return GridRow {
            Toggle(label, isOn: Binding(get: { edit.dates[key] != nil }, set: { edit.dates[key] = $0 ? initial : nil }))
            AttributeDatePicker(date: value, label: label).fixedSize()
            Text(mixed && edit.dates[key] == nil ? "Mixed" : "").foregroundStyle(.secondary).font(.caption)
            Spacer()
            Button("Now") { edit.dates[key] = Date() }.accessibilityLabel("Set \(label) to now")
        }.disabled(!allowed(key))
    }

    // MARK: - Mixed checkbox
    private func bitButton(_ bit: UInt32, permission: Bool = false, label: String) -> some View {
        let binding = permission ? $edit.permissions : $edit.flags
        let first = (permission ? items[0].mode : items[0].flags) & bit != 0
        let mixed = items.contains { ((permission ? $0.mode : $0.flags) & bit != 0) != first }
        let override = binding.wrappedValue[bit]
        let partial = mixed && override == nil
        let checked = override ?? first
        return Button {
            if mixed { binding.wrappedValue[bit] = partial ? true : checked ? false : nil }
            else { binding.wrappedValue[bit] = override == nil ? !first : nil }
        } label: {
            HStack {
                Image(systemName: partial ? "minus.square.fill" : checked ? "checkmark.square.fill" : "square")
                    .font(.system(size: 16)).foregroundStyle(checked || partial ? Color.accentColor : .secondary)
                if !permission { Text(label) }
            }.frame(minWidth: 24, minHeight: 20).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(label).accessibilityValue(partial ? "Mixed" : checked ? "On" : "Off")
            .disabled(!allowed(permission ? ATTR_CMN_ACCESSMASK : ATTR_CMN_FLAGS))
    }

    private func allowed(_ key: Int32) -> Bool { items.allSatisfy { $0.editable.contains(key) } }

    // MARK: - Reload metadata
    private func reload() async {
        busy = true
        defer { busy = false }
        do {
            items = try await Task.detached { [urls] in try AttributeTarget.load(urls) }.value
            guard let first = items.first else { return }
            ownerName = items.allSatisfy { $0.owner == first.owner }
                ? getpwuid(first.owner).map { String(cString: $0.pointee.pw_name) } ?? String(first.owner) : "Mixed"
            groupName = items.allSatisfy { $0.group == first.group } ? groupLabel(first.group) : "Mixed"
            var ids = [gid_t](repeating: 0, count: Int(NGROUPS_MAX))
            let count = getgroups(Int32(ids.count), &ids)
            for id in Set(ids.prefix(max(0, Int(count))) + [getegid()]) { groups[id] = groupLabel(id) }
        } catch {
            items = []
            message = "Cannot inspect the selection. Symbolic links and special files are unsupported. \(error.localizedDescription)"
        }
    }

    private func groupLabel(_ id: gid_t) -> String {
        getgrgid(id).map { String(cString: $0.pointee.gr_name) } ?? String(id)
    }

    // MARK: - Unlock and recheck
    private func unlock(_ targets: [AttributeTarget]) async {
        busy = true
        message = ""
        do {
            try AttributeUnlock.authorize(targets.filter(\.needsAdmin))
            try await Task.detached {
                for target in targets where !target.needsAdmin {
                    try target.apply(AttributeEdit(flags: [AttributeTarget.lock: false]))
                }
            }.value
        } catch { message = error.localizedDescription }
        await reload()
        let requested = Set(targets.map(\.url))
        if message.isEmpty && items.contains(where: { requested.contains($0.url) && $0.locked }) {
            message = "Some items remain locked."
        }
    }

    // MARK: - Reset pending changes
    private func reset() {
        ownerInput = ""
        edit = AttributeEdit()
    }

    // MARK: - Apply batch
    private func apply() async {
        busy = true
        let errors = await Task.detached { [items, edit] in
            items.compactMap { item -> String? in
                do { try item.apply(edit); return nil }
                catch { return "\(item.url.path) — \(error.localizedDescription)" }
            }
        }.value
        if errors.isEmpty { dismiss(); return }
        message = "\(errors.count) of \(items.count) could not be updated or verified.\n" + errors.joined(separator: "\n")
        reset()
        await reload()
    }
}

// MARK: - Date and time including seconds
private struct AttributeDatePicker: View {
    @Binding var date: Date
    let label: String

    var body: some View {
        HStack(spacing: 4) {
            AttributeDateTextField(date: $date, label: label)
                .frame(width: 150, height: 20)
            AttributeNativeDatePicker(date: $date, label: label)
                .fixedSize()
        }
    }
}

// MARK: - Copyable date text
private struct AttributeDateTextField: NSViewRepresentable {
    @Binding var date: Date
    let label: String

    // MARK: - Coordinator
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var date: Binding<Date>
        init(_ value: Binding<Date>) { date = value }
        @MainActor func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField,
                  let value = AttributeDateFormat.date(from: field.stringValue) else { return }
            date.wrappedValue = value
        }
        @MainActor func controlTextDidEndEditing(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            if let value = AttributeDateFormat.date(from: field.stringValue) { date.wrappedValue = value }
            field.stringValue = AttributeDateFormat.string(from: date.wrappedValue)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator($date) }

    // MARK: - Create native text field
    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: AttributeDateFormat.string(from: date))
        field.delegate = context.coordinator
        field.isEditable = true
        field.isSelectable = true
        field.isBordered = true
        field.isBezeled = true
        field.drawsBackground = true
        field.usesSingleLineMode = true
        field.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        field.setAccessibilityLabel("\(label) editable text")
        field.setAccessibilityHelp("Date format: \(AttributeDateFormat.pattern). Copy and paste are supported.")
        field.toolTip = AttributeDateFormat.pattern
        return field
    }

    // MARK: - Sync text
    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.date = $date
        field.isEnabled = context.environment.isEnabled
        guard field.currentEditor() == nil else { return }
        let formatted = AttributeDateFormat.string(from: date)
        if field.stringValue != formatted { field.stringValue = formatted }
    }
}

// MARK: - Native date picker
private struct AttributeNativeDatePicker: NSViewRepresentable {
    @Binding var date: Date
    let label: String

    // MARK: - Coordinator
    final class Coordinator: NSObject {
        var date: Binding<Date>
        init(_ value: Binding<Date>) { date = value }
        @MainActor @objc func changed(_ sender: NSDatePicker) { date.wrappedValue = sender.dateValue }
    }

    func makeCoordinator() -> Coordinator { Coordinator($date) }

    // MARK: - Create native picker
    func makeNSView(context: Context) -> NSDatePicker {
        let picker = NSDatePicker()
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = [.yearMonthDay, .hourMinuteSecond]
        picker.controlSize = .small
        picker.target = context.coordinator
        picker.action = #selector(Coordinator.changed)
        picker.setAccessibilityLabel(label)
        return picker
    }

    // MARK: - Sync selection
    func updateNSView(_ picker: NSDatePicker, context: Context) {
        context.coordinator.date = $date
        picker.isEnabled = context.environment.isEnabled
        if picker.dateValue != date { picker.dateValue = date }
    }
}
