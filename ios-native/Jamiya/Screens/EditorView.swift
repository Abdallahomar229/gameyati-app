import ContactsUI
import SwiftUI

struct EditorView: View {
    @State var draft: Jamiya
    let save: (Jamiya) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var amountText = ""
    @State private var newName = ""
    @State private var contacts = false
    @FocusState private var focus: Field?

    private enum Field { case name, amount, member }
    private var isNew: Bool { draft.turns.isEmpty && draft.myPayments.isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("اسم الجمعية، مثل: جمعية العائلة", text: $draft.name).focused($focus, equals: .name)
                    HStack {
                        TextField("قسط السهم", text: $amountText).keyboardType(.decimalPad).focused($focus, equals: .amount)
                            .onChange(of: amountText) { draft.amount = Double($0.latinDigits) ?? 0 }
                        Picker("العملة", selection: $draft.currency) {
                            ForEach(Currency.all, id: \.code) { Text($0.title).tag($0.code) }
                        }
                        .labelsHidden()
                    }
                    Picker("الدفع", selection: $draft.rhythm) { ForEach(Rhythm.allCases) { Text($0.title).tag($0) } }
                    DatePicker("أول دور", selection: $draft.start, displayedComponents: .date)
                }
                if draft.role == .organizer { membersSections } else { joinedSection }
            }
            .font(.plex(.regular, 17))
            .scrollContentBackground(.hidden)
            .background(Tone.paper)
            .navigationTitle(isNew ? "جمعية جديدة" : "تعديل الجمعية")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    if let problem = draft.problem {
                        Text(problem).font(.plex(.medium, 15)).foregroundStyle(Tone.goldInk)
                    } else if draft.role == .organizer {
                        Text("\(draft.members.reduce(0) { $0 + $1.halves } / 2) أدوار، والقبض \(money(draft.pot, draft.currency))").font(.plex(.semibold, 16)).foregroundStyle(Tone.brand)
                    }
                    Button("حفظ") {
                        var g = draft
                        if g.role == .organizer { g.syncTurns() } else { g.myTurn = min(g.myTurn, g.joinedRounds) }
                        Feel.done()
                        save(g)
                        dismiss()
                    }
                    .buttonStyle(MainButton())
                    .disabled(draft.problem != nil)
                }
                .padding(16)
                .background(Tone.paper)
            }
            .sheet(isPresented: $contacts) { ContactPicker { add($0, phone: $1) }.ignoresSafeArea() }
            .onAppear { if draft.amount > 0 { amountText = draft.amount.formatted(.number.grouping(.never).locale(Locale(identifier: "en_US"))) } }
        }
    }

    @ViewBuilder private var membersSections: some View {
        Section {
            HStack {
                TextField("اسم مشترك", text: $newName).focused($focus, equals: .member).submitLabel(.done).onSubmit { add(newName) }
                Button("إضافة") { add(newName) }.disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty).buttonStyle(.borderless).font(.plex(.semibold, 16))
            }
            Button { contacts = true } label: { Label("اختر من جهات الاتصال", systemImage: "person.crop.circle.badge.plus") }
        } header: { Text("المشتركون (\(draft.members.count))").font(.plex(.semibold, 15)) }
        if !draft.members.isEmpty {
            Section {
                ForEach($draft.members) { $m in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            TextField("الاسم", text: $m.name).font(.plex(.semibold, 17))
                            Menu {
                                ForEach([1, 2, 4, 6, 8], id: \.self) { h in Button(shareTitle(h)) { m.halves = h } }
                            } label: {
                                Tag(text: shareTitle(m.halves), ink: Tone.brand, fill: Tone.tint)
                            }
                        }
                        TextField("رقم واتساب بمفتاح الدولة (اختياري)", text: $m.phone).keyboardType(.phonePad).font(.plex(.regular, 15)).foregroundStyle(Tone.soft)
                    }
                }
                .onDelete { draft.members.remove(atOffsets: $0) }
            } footer: { Text("نصف سهم: مشتركان يتقاسمان دورًا واحدًا. اسحب الاسم لحذفه.").font(.plex(.regular, 14)) }
        }
    }

    private var joinedSection: some View {
        Section {
            TextField("اسم المنظِّم (اختياري)", text: $draft.organizer)
            Stepper("عدد الأدوار: \(draft.joinedRounds)", value: $draft.joinedRounds, in: 2...60)
            Stepper("دوري رقم: \(min(draft.myTurn, draft.joinedRounds))", value: $draft.myTurn, in: 1...draft.joinedRounds)
            LabeledContent("تقبض", value: money(draft.pot, draft.currency))
        }
    }

    private func shareTitle(_ halves: Int) -> String {
        switch halves {
        case 1: return "نصف سهم"
        case 2: return "سهم"
        case 4: return "سهمان"
        default: return "\(halves / 2) أسهم"
        }
    }

    private func add(_ name: String, phone: String = "") {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        withAnimation { draft.members.append(Member(name: String(clean.prefix(40)), phone: phone)) }
        newName = ""
        focus = .member
    }
}

/// The system contact picker. It needs no contacts permission: the app only receives the person who was tapped.
private struct ContactPicker: UIViewControllerRepresentable {
    let picked: (String, String) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(picked) }
    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: CNContactPickerViewController, context: Context) {}

    final class Coordinator: NSObject, CNContactPickerDelegate {
        let picked: (String, String) -> Void
        init(_ picked: @escaping (String, String) -> Void) { self.picked = picked }
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contacts: [CNContact]) {
            for c in contacts {
                let name = CNContactFormatter.string(from: c, style: .fullName) ?? c.organizationName
                picked(name, c.phoneNumbers.first?.value.stringValue ?? "")
            }
        }
    }
}
