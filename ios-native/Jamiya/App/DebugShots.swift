#if DEBUG
import SwiftUI

/// `-shot <name>` opens a screen with sample data for automated checks. Not part of the store build.
enum DebugShots {
    static let name = UserDefaults.standard.string(forKey: "shot") ?? ""
    static let family = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    static let work = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!

    static func seed() {
        guard !name.isEmpty else { return }
        UserDefaults.standard.set(name == "lock", forKey: "locked")
        let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("groups.json")
        guard name != "welcome" else { try? FileManager.default.removeItem(at: file); return }
        let cal = Calendar.current
        var g = Jamiya(id: family, name: "جمعية العائلة", amount: 2000)
        g.start = cal.date(byAdding: .day, value: -63, to: cal.startOfDay(for: Date()))!
        g.members = [("منى", 2), ("أحمد", 2), ("خالتي سعاد", 2), ("يوسف", 1), ("مريم", 1), ("عمر", 2), ("هدى", 2), ("طارق", 2), ("نهى", 2)].map { Member(name: $0.0, phone: "", halves: $0.1) }
        g.syncTurns()
        for r in 0..<2 { g.paidOut[r] = Date(); for m in g.members { g.payments[r, default: [:]][m.id] = Payment(amount: g.due(m), at: Date()) } }
        g.payments[1]?[g.members[7].id] = nil
        for m in g.members.prefix(5) { g.payments[2, default: [:]][m.id] = Payment(amount: g.due(m), at: Date()) }
        g.payments[2]?[g.members[5].id] = Payment(amount: 800, at: Date())
        var j = Jamiya(id: work, role: .member, name: "جمعية العمل", amount: 1500)
        j.joinedRounds = 12; j.myTurn = 7; j.organizer = "أستاذ سامي"
        j.start = cal.date(byAdding: .month, value: -4, to: cal.date(byAdding: .day, value: 6, to: Date())!)!
        for i in 0..<4 { j.myPayments[i] = Date() }
        try? JSONEncoder().encode([g, j]).write(to: file)
    }

    @MainActor static func apply(path: inout [UUID], sheet: inout HomeView.Sheet?, vault: Vault) {
        switch name {
        case "group": path = [family]
        case "joined": path = [work]
        case "plus": sheet = .plus
        case "settings": sheet = .settings
        case "editor": if let g = vault.groups.first { sheet = .editor(g) }
        case "order", "draw": path = [family]
        default: break
        }
    }
}
#endif
