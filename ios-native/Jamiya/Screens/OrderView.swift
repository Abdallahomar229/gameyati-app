import SwiftUI

/// Drag to reorder, or run a live draw in front of everyone.
struct OrderView: View {
    @Binding var group: Jamiya
    @Environment(\.dismiss) private var dismiss
    @State private var drawing = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Array(group.turns.enumerated()), id: \.element.id) { i, turn in
                        HStack(spacing: 14) {
                            Text("\(i + 1)").font(.plex(.bold, 16)).foregroundStyle(group.paidOut[i] == nil ? Tone.brand : Tone.goldInk)
                                .frame(width: 34, height: 34).background(group.paidOut[i] == nil ? Tone.tint : Tone.goldTint, in: Circle())
                            VStack(alignment: .leading, spacing: 0) {
                                Text(turn.holders.compactMap { group.member($0)?.name }.joined(separator: " و")).font(.plex(.semibold, 17))
                                Text(dayText(group.date(i), year: true)).font(.plex(.regular, 14)).foregroundStyle(Tone.soft)
                            }
                        }
                        .moveDisabled(group.paidOut[i] != nil)
                    }
                    .onMove { group.turns.move(fromOffsets: $0, toOffset: max($1, group.paidOut.count)) }
                } footer: { Text("اسحب من اليسار لتغيير الترتيب. الأدوار التي قُبضت ثابتة.").font(.plex(.regular, 14)) }
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .background(Tone.paper)
            .navigationTitle("ترتيب الأدوار")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 6) {
                    Button { drawing = true } label: { Label("أجرِ قرعة أمام الجميع", systemImage: "dice.fill") }
                        .buttonStyle(MainButton()).disabled(!group.paidOut.isEmpty || group.turns.count < 2)
                    if !group.paidOut.isEmpty { Text("القرعة متاحة قبل أول قبض فقط").font(.plex(.regular, 14)).foregroundStyle(Tone.soft) }
                }
                .padding(16).background(Tone.paper)
            }
            .fullScreenCover(isPresented: $drawing) {
                DrawView(group: group) { group.turns = $0 }.environment(\.layoutDirection, .rightToLeft)
            }
            #if DEBUG
            .onAppear { if DebugShots.name == "draw" { drawing = true } }
            #endif
        }
    }
}

/// The draw: names spin and settle one turn at a time, so everyone sees the order being made.
struct DrawView: View {
    let group: Jamiya
    let accept: ([Turn]) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var order: [Turn] = []
    @State private var shown = 0
    @State private var spinning = ""
    @State private var task: Task<Void, Never>?

    private var finished: Bool { shown == group.turns.count }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Button { task?.cancel(); dismiss() } label: { Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).frame(width: 46, height: 46).background(.white.opacity(0.14), in: Circle()) }
                    .accessibilityLabel("إغلاق")
                Spacer()
                Text("قرعة «\(group.title)»").font(.plex(.semibold, 17))
                Spacer()
                Color.clear.frame(width: 46, height: 46)
            }
            VStack(spacing: 4) {
                Text(finished ? "اكتمل الترتيب" : "الدور \(shown + 1)").font(.plex(.medium, 19)).foregroundStyle(Tone.gold)
                Text(finished ? "مبارك للجميع" : spinning.isEmpty ? "؟" : spinning)
                    .font(.plex(.bold, 44)).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.opacity)
            }
            .frame(maxWidth: .infinity, minHeight: 150)
            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(Array(order.prefix(shown).enumerated()), id: \.element.id) { i, turn in
                            HStack {
                                Text("\(i + 1)").font(.plex(.bold, 16)).foregroundStyle(Tone.goldInk).frame(width: 34, height: 34).background(Tone.gold, in: Circle())
                                Text(names(turn)).font(.plex(.semibold, 18))
                                Spacer()
                                Text(dayText(group.date(i))).font(.plex(.regular, 15)).foregroundStyle(.white.opacity(0.75))
                            }
                            .padding(.horizontal, 14).frame(minHeight: 52)
                            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .id(i)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                }
                .onChange(of: shown) { n in withAnimation { proxy.scrollTo(n - 1, anchor: .bottom) } }
            }
            if finished {
                Button("اعتمد هذا الترتيب") { accept(order); Feel.done(); dismiss() }
                    .font(.plex(.semibold, 17)).foregroundStyle(Tone.deep).frame(maxWidth: .infinity, minHeight: 54)
                    .background(Tone.gold, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else if task == nil {
                Button("ابدأ القرعة", action: start)
                    .font(.plex(.semibold, 17)).foregroundStyle(Tone.deep).frame(maxWidth: .infinity, minHeight: 54)
                    .background(Tone.gold, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .background(LinearGradient(colors: [Tone.brand, Tone.deep], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .onDisappear { task?.cancel() }
        #if DEBUG
        .onAppear { if DebugShots.name == "draw" { start() } }
        #endif
    }

    private func names(_ turn: Turn) -> String { turn.holders.compactMap { group.member($0)?.name }.joined(separator: " و") }

    private func start() {
        // The whole order is decided here by the system's random generator; the animation only reveals it.
        order = group.turns.shuffled()
        shown = 0
        task = Task { @MainActor in
            for i in order.indices {
                let left = Array(order[i...])
                if !still, left.count > 1 {
                    for step in 0..<12 {
                        spinning = names(left.randomElement()!)
                        Feel.tick()
                        try? await Task.sleep(nanoseconds: UInt64(45 + step * 12) * 1_000_000)
                        if Task.isCancelled { return }
                    }
                }
                spinning = names(order[i])
                Feel.done()
                try? await Task.sleep(nanoseconds: 650_000_000)
                if Task.isCancelled { return }
                withAnimation(.spring(response: 0.4)) { shown = i + 1 }
            }
        }
    }
}
