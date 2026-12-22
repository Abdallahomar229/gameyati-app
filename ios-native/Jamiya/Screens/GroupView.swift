import SwiftUI

/// The organizer's screen: pick a turn on the ring, then tick who has paid.
struct GroupView: View {
    @Binding var group: Jamiya
    @EnvironmentObject private var vault: Vault
    @EnvironmentObject private var plus: PlusStore
    @EnvironmentObject private var ads: AdBreak
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Int?
    @State private var partial: Member?
    @State private var partialText = ""
    @State private var sheet: Sheet?
    @State private var share: ShareItem?
    @State private var askDelete = false

    enum Sheet: String, Identifiable { case edit, order, plus; var id: String { rawValue } }

    private var round: Int { min(picked ?? group.current, max(group.rounds - 1, 0)) }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ring
                payout
                members
                if !group.late.isEmpty { lateCard }
            }
            .padding(16)
        }
        .background(Tone.paper)
        .navigationTitle(group.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { menu }
        .safeAreaInset(edge: .bottom) {
            Button { share = ShareItem.image(ScheduleCard(group: group, brand: !plus.active)) } label: { Label("شارك جدول الأدوار", systemImage: "square.and.arrow.up") }
                .buttonStyle(MainButton()).padding(16).background(Tone.paper)
        }
        .sheet(item: $share, onDismiss: { ads.afterShare(plus: plus.active) }) { ShareSheet(items: $0.items).presentationDetents([.medium, .large]) }
        .sheet(item: $sheet) { item in
            Group {
                switch item {
                case .edit: EditorView(draft: group) { group = $0 }
                case .order: OrderView(group: $group)
                case .plus: PlusView()
                }
            }
            .environment(\.layoutDirection, .rightToLeft)
        }
        .alert("المبلغ المدفوع", isPresented: Binding(get: { partial != nil }, set: { if !$0 { partial = nil } })) {
            TextField("المبلغ", text: $partialText).keyboardType(.decimalPad)
            Button("حفظ") { if let m = partial { pay(m, Double(partialText.latinDigits) ?? 0) } }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text(partial.map { "\($0.name)، القسط \(money(group.due($0), group.currency))" } ?? "")
        }
        .alert("نحذف «\(group.title)»؟", isPresented: $askDelete) {
            Button("حذف", role: .destructive) { dismiss(); vault.delete(group.id) }
            Button("إلغاء", role: .cancel) {}
        } message: { Text("يُحذف سجل المشتركين والمدفوعات نهائيًا.") }
        #if DEBUG
        .onAppear { if ["order", "draw"].contains(DebugShots.name) { sheet = .order } }
        #endif
    }

    // MARK: Ring

    private var ring: some View {
        TurnRing(group: group, selected: round, onSelect: { Feel.tick(); picked = $0 }) {
            VStack(spacing: 2) {
                Text("الدور \(round + 1) من \(group.rounds)").font(.plex(.medium, 15)).foregroundStyle(.white.opacity(0.8))
                Text(group.holderNames(round)).font(.plex(.bold, 24)).foregroundStyle(.white).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6)
                Text(money(group.pot, group.currency)).font(.plex(.semibold, 19)).foregroundStyle(Tone.gold)
                Text("\(dayText(group.date(round)))، \(whenText(group.days(until: round)))").font(.plex(.regular, 14)).foregroundStyle(.white.opacity(0.8))
            }
        }
        .padding(18)
        .background(LinearGradient(colors: [Tone.brand, Tone.deep], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
    }

    private var payout: some View {
        let collected = group.collected(round)
        let done = group.paidOut[round]
        return Card {
            HStack {
                Text("المحصَّل").font(.plex(.medium, 15)).foregroundStyle(Tone.soft)
                Spacer()
                Text("\(money(collected, group.currency)) من \(money(group.pot, group.currency))").font(.plex(.semibold, 16))
            }
            ProgressView(value: min(collected, group.pot), total: max(group.pot, 1)).tint(collected >= group.pot - 0.001 ? Tone.green : Tone.gold)
            Button {
                Feel.done()
                withAnimation { group.paidOut[round] = done == nil ? Date() : nil }
            } label: {
                Label(done == nil ? "سجّل أن \(group.holderNames(round)) قبض" : "قبض يوم \(dayText(done!))، اضغط للتراجع",
                      systemImage: done == nil ? "hand.thumbsup" : "checkmark.seal.fill").lineLimit(1).minimumScaleFactor(0.7)
            }
            .buttonStyle(MainButton(plain: true))
        }
    }

    // MARK: Members

    private var members: some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                ForEach(group.members) { m in
                    row(m)
                    if m.id != group.members.last?.id { Divider().padding(.leading, 60) }
                }
            }
        }
    }

    private func row(_ m: Member) -> some View {
        let status = group.status(m, round)
        return HStack(spacing: 12) {
            Button {
                status == .paid ? Feel.tap() : Feel.done()
                withAnimation { status == .paid ? clear(m) : pay(m, group.due(m)) }
            } label: {
                Image(systemName: status == .paid ? "checkmark.circle.fill" : status == .partial ? "circle.lefthalf.filled" : "circle")
                    .font(.system(size: 28)).foregroundStyle(status == .upcoming ? Tone.line : status.ink).frame(width: 44, height: 56)
            }
            .accessibilityLabel(status == .paid ? "إلغاء دفع \(m.name)" : "تسجيل دفع \(m.name)")
            VStack(alignment: .leading, spacing: 0) {
                Text(m.name).font(.plex(.semibold, 17)).foregroundStyle(Tone.ink)
                Text(status == .partial ? "\(money(group.paid(m, round), group.currency)) من \(money(group.due(m), group.currency))" : money(group.due(m), group.currency))
                    .font(.plex(.regular, 14)).foregroundStyle(Tone.soft)
            }
            Spacer()
            Tag(text: status.label, ink: status.ink, fill: status.fill)
            Menu {
                Button { partialText = ""; partial = m } label: { Label("مبلغ جزئي", systemImage: "circle.lefthalf.filled") }
                if group.paid(m, round) > 0 {
                    Button { share = ShareItem(items: [Letters.receipt(group, m, round)]) } label: { Label("إيصال استلام", systemImage: "doc.text") }
                }
                if status != .paid {
                    Button { remind(m) } label: { Label("تذكير", systemImage: "bell") }
                }
            } label: {
                Image(systemName: "ellipsis").foregroundStyle(Tone.soft).frame(width: 40, height: 56)
            }
            .accessibilityLabel("خيارات \(m.name)")
        }
        .padding(.horizontal, 8)
    }

    private var lateCard: some View {
        Card {
            Text("متأخرون عن الأدوار السابقة").font(.plex(.bold, 18))
            ForEach(group.late) { m in
                HStack {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(m.name).font(.plex(.semibold, 16))
                        Text(money(group.owed(m).amount, group.currency)).font(.plex(.medium, 15)).foregroundStyle(Tone.red)
                    }
                    Spacer()
                    Button { remind(m) } label: { Label("ذكّره", systemImage: "paperplane.fill").font(.plex(.semibold, 15)).padding(.horizontal, 14).frame(minHeight: 44).background(Tone.tint, in: Capsule()) }
                }
            }
        }
    }

    // MARK: Actions

    private func pay(_ m: Member, _ amount: Double) {
        guard amount > 0 else { return clear(m) }
        group.payments[round, default: [:]][m.id] = Payment(amount: min(amount, group.due(m)), at: Date())
    }

    private func clear(_ m: Member) { group.payments[round]?[m.id] = nil }

    /// Opens a WhatsApp chat when the member has a number, otherwise the share sheet.
    private func remind(_ m: Member) {
        let text = Letters.reminder(group, m)
        let digits = m.phone.latinDigits.filter(\.isNumber)
        if m.phone.latinDigits.hasPrefix("+") || digits.hasPrefix("00"),
           let query = text.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
           let url = URL(string: "whatsapp://send?phone=\(digits.hasPrefix("00") ? String(digits.dropFirst(2)) : digits)&text=\(query)"),
           UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else {
            share = ShareItem(items: [text])
        }
    }

    @ToolbarContentBuilder private var menu: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button { sheet = .edit } label: { Label("تعديل الجمعية", systemImage: "pencil") }
                Button { sheet = .order } label: { Label("ترتيب الأدوار والقرعة", systemImage: "arrow.up.arrow.down") }
                Button {
                    if plus.active { share = Report.make(group).map { ShareItem(items: [$0]) } } else { sheet = .plus }
                } label: { Label(plus.active ? "تقرير PDF" : "تقرير PDF (بلس)", systemImage: "doc.richtext") }
                Button { group.archived.toggle() } label: { Label(group.archived ? "إعادة من الأرشيف" : "نقل إلى الأرشيف", systemImage: "archivebox") }
                Button(role: .destructive) { askDelete = true } label: { Label("حذف", systemImage: "trash") }
            } label: { Image(systemName: "ellipsis.circle") }
            .accessibilityLabel("خيارات الجمعية")
        }
    }
}

/// The member's own view of a group someone else runs.
struct JoinedView: View {
    @Binding var group: Jamiya
    @EnvironmentObject private var vault: Vault
    @Environment(\.dismiss) private var dismiss
    @State private var edit = false
    @State private var askDelete = false

    var body: some View {
        let toMine = group.days(until: group.myTurn - 1)
        return ScrollView {
            VStack(spacing: 16) {
                TurnRing(group: group, selected: nil, onSelect: toggle) {
                    VStack(spacing: 2) {
                        Text(group.received != nil ? "قبضت" : "تقبض \(whenText(toMine))").font(.plex(.bold, 22)).foregroundStyle(.white)
                        Text(money(group.pot, group.currency)).font(.plex(.semibold, 20)).foregroundStyle(Tone.gold)
                        Text(dayText(group.date(group.myTurn - 1), year: true)).font(.plex(.regular, 14)).foregroundStyle(.white.opacity(0.8))
                    }
                }
                .padding(18)
                .background(LinearGradient(colors: [Tone.brand, Tone.deep], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                Button {
                    Feel.done()
                    group.received = group.received == nil ? Date() : nil
                } label: { Label(group.received == nil ? "سجّل أنني قبضت" : "قبضت، اضغط للتراجع", systemImage: "banknote") }
                    .buttonStyle(MainButton(plain: true))
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(0..<group.rounds, id: \.self) { i in
                            Button { toggle(i) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: group.myPayments[i] == nil ? "circle" : "checkmark.circle.fill").font(.system(size: 26))
                                        .foregroundStyle(group.myPayments[i] != nil ? Tone.green : group.days(until: i) < 0 ? Tone.red : Tone.line)
                                    Text("القسط \(i + 1)").font(.plex(.semibold, 17)).foregroundStyle(Tone.ink)
                                    if i == group.myTurn - 1 { Tag(text: "دورك", ink: Tone.goldInk, fill: Tone.goldTint) }
                                    Spacer()
                                    Text(dayText(group.date(i))).font(.plex(.regular, 15)).foregroundStyle(Tone.soft)
                                }
                                .padding(.horizontal, 16).frame(minHeight: 54)
                            }
                            .buttonStyle(.plain)
                            Divider().padding(.leading, 54)
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(Tone.paper)
        .navigationTitle(group.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu {
                Button { edit = true } label: { Label("تعديل", systemImage: "pencil") }
                Button { group.archived.toggle() } label: { Label(group.archived ? "إعادة من الأرشيف" : "نقل إلى الأرشيف", systemImage: "archivebox") }
                Button(role: .destructive) { askDelete = true } label: { Label("حذف", systemImage: "trash") }
            } label: { Image(systemName: "ellipsis.circle") }
        }
        .sheet(isPresented: $edit) { EditorView(draft: group) { group = $0 }.environment(\.layoutDirection, .rightToLeft) }
        .alert("نحذف «\(group.title)»؟", isPresented: $askDelete) {
            Button("حذف", role: .destructive) { dismiss(); vault.delete(group.id) }
            Button("إلغاء", role: .cancel) {}
        }
    }

    private func toggle(_ i: Int) {
        group.myPayments[i] == nil ? Feel.done() : Feel.tap()
        group.myPayments[i] = group.myPayments[i] == nil ? Date() : nil
    }
}

extension String {
    /// ٠١٢ → 012, so amounts typed on an Arabic keyboard work.
    var latinDigits: String {
        String(map { c in c.wholeNumberValue.map { Character(String($0)) } ?? (c == "٫" ? "." : c) }).replacingOccurrences(of: "٬", with: "").replacingOccurrences(of: ",", with: "")
    }
}
