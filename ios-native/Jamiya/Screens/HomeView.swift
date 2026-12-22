import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var vault: Vault
    @EnvironmentObject private var plus: PlusStore
    @EnvironmentObject private var ads: AdBreak
    @State private var path: [UUID] = []
    @State private var sheet: Sheet?
    @State private var pick = false

    enum Sheet: Identifiable {
        case editor(Jamiya), plus, settings
        var id: String {
            switch self {
            case .editor(let g): return g.id.uuidString
            case .plus: return "plus"
            case .settings: return "settings"
            }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 16) {
                    if vault.groups.isEmpty { Welcome(organize: organize, join: join) } else { summary }
                    ForEach(vault.active) { group in
                        NavigationLink(value: group.id) { GroupCard(group: group) }.buttonStyle(.plain)
                    }
                    if !vault.archived.isEmpty {
                        Text("الأرشيف").font(.plex(.bold, 20)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                        ForEach(vault.archived) { group in
                            NavigationLink(value: group.id) { GroupCard(group: group).opacity(0.65) }.buttonStyle(.plain)
                        }
                    }
                }
                .padding(16)
            }
            .background(Tone.paper)
            .navigationTitle("جمعيتي")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { sheet = .settings } label: { Image(systemName: "gearshape") }.accessibilityLabel("الإعدادات")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { sheet = .plus } label: { Label("بلس", systemImage: "crown") }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !vault.groups.isEmpty {
                    Button { pick = true } label: { Label("جمعية جديدة", systemImage: "plus") }
                        .buttonStyle(MainButton()).padding(16).background(Tone.paper)
                }
            }
            .confirmationDialog("ما دورك في الجمعية؟", isPresented: $pick, titleVisibility: .visible) {
                Button("أنا المنظِّم", action: organize)
                Button("أنا مشترك فيها", action: join)
            }
            .navigationDestination(for: UUID.self) { id in
                if let group = vault.binding(id) {
                    if group.wrappedValue.role == .organizer { GroupView(group: group) } else { JoinedView(group: group) }
                }
            }
            .sheet(item: $sheet) { item in
                Group {
                    switch item {
                    case .editor(let group): EditorView(draft: group) { saved in
                        vault.put(saved)
                        path = [saved.id]
                        Task { _ = await Reminders.ask() }
                    }
                    case .plus: PlusView()
                    case .settings: SettingsView()
                    }
                }
                .environment(\.layoutDirection, .rightToLeft)
            }
            .onAppear {
                if !plus.active { ads.warm() }
                #if DEBUG
                DebugShots.apply(path: &path, sheet: &sheet, vault: vault)
                #endif
            }
        }
    }

    private func organize() {
        if vault.canOrganizeMore(plus: plus.active) {
            var g = Jamiya()
            g.currency = Currency.local
            sheet = .editor(g)
        } else {
            sheet = .plus
        }
    }

    private func join() {
        var g = Jamiya(role: .member)
        g.currency = Currency.local
        sheet = .editor(g)
    }

    /// What needs attention across all groups.
    private var summary: some View {
        let late = vault.active.filter { $0.role == .organizer }.reduce(0) { $0 + $1.late.count }
        let next = vault.active.compactMap { g in (0..<g.rounds).first { g.days(until: $0) >= 0 }.map { (g, $0) } }.min { $0.0.date($0.1) < $1.0.date($1.1) }
        return HStack(spacing: 12) {
            fact("أقرب موعد", next.map { whenText($0.0.days(until: $0.1)) } ?? "لا يوجد", "calendar", Tone.brand)
            fact("متأخرون", "\(late)", "clock.badge.exclamationmark", late > 0 ? Tone.red : Tone.green)
        }
    }

    private func fact(_ title: String, _ value: String, _ icon: String, _ color: Color) -> some View {
        Card {
            Label(title, systemImage: icon).font(.plex(.medium, 14)).foregroundStyle(Tone.soft)
            Text(value).font(.plex(.bold, 22)).foregroundStyle(color)
        }
    }
}

private struct Welcome: View {
    let organize: () -> Void
    let join: () -> Void
    private var sample: Jamiya {
        var g = Jamiya(role: .member)
        g.joinedRounds = 10
        g.myTurn = 5
        g.amount = 1000
        g.start = Calendar.current.date(byAdding: .month, value: -3, to: Date()) ?? Date()
        g.myPayments = [0: Date(), 1: Date(), 2: Date()]
        return g
    }

    var body: some View {
        VStack(spacing: 20) {
            TurnRing(group: sample) {
                Image(systemName: "person.3.fill").font(.system(size: 46)).foregroundStyle(Tone.gold)
            }
            .frame(width: 230)
            VStack(spacing: 6) {
                Text("جمعيتك دائرة واضحة").font(.plex(.bold, 28)).foregroundStyle(.white)
                Text("سجّل المشتركين والأدوار، واعرف من دفع ومن تأخر ومن يقبض الآن.")
                    .font(.plex(.regular, 17)).foregroundStyle(.white.opacity(0.85)).multilineTextAlignment(.center)
            }
            VStack(spacing: 10) {
                Button("أنشئ جمعية أنظّمها", action: organize)
                    .font(.plex(.semibold, 17)).foregroundStyle(Tone.deep).frame(maxWidth: .infinity, minHeight: 54)
                    .background(Tone.gold, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                Button("أنا مشترك في جمعية", action: join)
                    .font(.plex(.semibold, 17)).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 54)
                    .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            Text("بياناتك على جهازك فقط. التطبيق للتنظيم ولا يحوّل أموالًا.").font(.plex(.regular, 14)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center)
        }
        .padding(22)
        .background(LinearGradient(colors: [Tone.brand, Tone.deep], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
    }
}

private struct GroupCard: View {
    let group: Jamiya

    var body: some View {
        let round = group.current
        return HStack(spacing: 16) {
            TurnRing(group: group) {
                Text("\(group.done)/\(group.rounds)").font(.custom("IBMPlexSansArabic-Bold", fixedSize: 18)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
            }
            .padding(8)
            .frame(width: 112, height: 112)
            .background(Tone.deep, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 4) {
                Text(group.title).font(.plex(.bold, 19)).foregroundStyle(Tone.ink).lineLimit(1)
                Text(detail(round)).font(.plex(.regular, 15)).foregroundStyle(Tone.soft).lineLimit(2)
                HStack(spacing: 6) {
                    if group.isFinished {
                        Tag(text: "اكتملت", ink: Tone.green, fill: Tone.greenTint)
                    } else {
                        Tag(text: whenText(group.days(until: nextRound)), ink: Tone.brand, fill: Tone.tint)
                    }
                    if group.role == .organizer, !group.late.isEmpty {
                        Tag(text: "متأخرون: \(group.late.count)", ink: Tone.red, fill: Tone.redTint)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(.white, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var nextRound: Int { (0..<group.rounds).first { group.days(until: $0) >= 0 } ?? max(group.rounds - 1, 0) }

    private func detail(_ round: Int) -> String {
        if group.role == .member { return "قسطك \(money(group.amount, group.currency))، ودورك \(group.myTurn)" }
        return "يقبض: \(group.holderNames(round)) (\(money(group.pot, group.currency)))"
    }
}
