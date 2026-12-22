import Foundation

/// How often the group pays.
enum Rhythm: String, Codable, CaseIterable, Identifiable {
    case month, week, biweek
    var id: String { rawValue }
    var title: String { ["month": "شهري", "week": "أسبوعي", "biweek": "كل أسبوعين"][rawValue]! }
    var every: String { ["month": "كل شهر", "week": "كل أسبوع", "biweek": "كل أسبوعين"][rawValue]! }

    func date(_ start: Date, round: Int) -> Date {
        let cal = Calendar.current
        switch self {
        case .month: return cal.date(byAdding: .month, value: round, to: start) ?? start
        case .week: return cal.date(byAdding: .day, value: 7 * round, to: start) ?? start
        case .biweek: return cal.date(byAdding: .day, value: 14 * round, to: start) ?? start
        }
    }
}

struct Member: Codable, Identifiable, Hashable {
    var id = UUID()
    var name = ""
    var phone = ""
    /// Half shares are allowed: two halves collect one turn together.
    var halves = 2
    var shares: Double { Double(halves) / 2 }
}

/// One turn in the order: a full share, or two half shares.
struct Turn: Codable, Identifiable, Hashable {
    var id = UUID()
    var holders: [UUID]
    var isHalf = false
}

struct Payment: Codable, Hashable {
    var amount: Double
    var at: Date
}

/// A rotating savings group, run by the user (`organizer`) or joined by the user (`member`).
struct Jamiya: Codable, Identifiable, Hashable {
    enum Role: String, Codable { case organizer, member }
    enum Status { case paid, partial, due, late, upcoming }

    var id = UUID()
    var role: Role = .organizer
    var name = ""
    var amount: Double = 0
    var currency = "EGP"
    var rhythm: Rhythm = .month
    var start = Calendar.current.startOfDay(for: Date())
    var archived = false

    // Organizer
    var members: [Member] = []
    var turns: [Turn] = []
    /// round → member → payment
    var payments: [Int: [UUID: Payment]] = [:]
    var paidOut: [Int: Date] = [:]

    // Member
    var organizer = ""
    var joinedRounds = 10
    var myTurn = 1
    var myPayments: [Int: Date] = [:]
    var received: Date?

    var title: String { name.trimmingCharacters(in: .whitespaces).isEmpty ? "جمعية بدون اسم" : name }
    var rounds: Int { role == .member ? joinedRounds : turns.count }
    var pot: Double { role == .member ? amount * Double(joinedRounds) : members.reduce(0) { $0 + $1.shares } * amount }

    func date(_ round: Int) -> Date { rhythm.date(start, round: round) }

    func days(until round: Int, from now: Date = Date()) -> Int {
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: date(round))).day ?? 0
    }

    /// The round whose date has come most recently (the first one before the group starts).
    var current: Int { (0..<rounds).last { days(until: $0) <= 0 } ?? 0 }

    var done: Int { role == .member ? myPayments.count : paidOut.count }
    var isFinished: Bool { rounds > 0 && done >= rounds && (role == .organizer || received != nil) }

    // MARK: Organizer maths

    func member(_ id: UUID) -> Member? { members.first { $0.id == id } }
    func holders(_ round: Int) -> [Member] { turns.indices.contains(round) ? turns[round].holders.compactMap(member) : [] }
    func holderNames(_ round: Int) -> String { holders(round).map(\.name).joined(separator: " و") }
    func due(_ m: Member) -> Double { m.shares * amount }
    func paid(_ m: Member, _ round: Int) -> Double { payments[round]?[m.id]?.amount ?? 0 }
    func collected(_ round: Int) -> Double { payments[round]?.values.reduce(0) { $0 + $1.amount } ?? 0 }

    func status(_ m: Member, _ round: Int) -> Status {
        let paid = paid(m, round)
        if paid >= due(m) - 0.001 { return .paid }
        let d = days(until: round)
        if d < 0 { return .late }
        if paid > 0 { return .partial }
        return d == 0 ? .due : .upcoming
    }

    /// Everything a member still owes for rounds whose date has passed.
    func owed(_ m: Member) -> (amount: Double, rounds: [Int]) {
        var total = 0.0, list: [Int] = []
        for r in 0..<rounds where days(until: r) < 0 {
            let left = due(m) - paid(m, r)
            if left > 0.001 { total += left; list.append(r) }
        }
        return (total, list)
    }

    var late: [Member] { members.filter { owed($0).amount > 0 } }

    /// Keeps the existing order, drops turns nobody owns any more, adds new ones at the end and pairs half shares.
    mutating func syncTurns() {
        var full = Dictionary(uniqueKeysWithValues: members.map { ($0.id, $0.halves / 2) })
        var half = Dictionary(uniqueKeysWithValues: members.map { ($0.id, $0.halves % 2) })
        var kept: [Turn] = []
        for turn in turns {
            if turn.isHalf {
                let holders = turn.holders.filter { id in
                    guard (half[id] ?? 0) > 0 else { return false }
                    half[id]! -= 1
                    return true
                }
                if !holders.isEmpty { kept.append(Turn(id: turn.id, holders: holders, isHalf: true)) }
            } else if let id = turn.holders.first, (full[id] ?? 0) > 0 {
                full[id]! -= 1
                kept.append(turn)
            }
        }
        for m in members {
            for _ in 0..<(full[m.id] ?? 0) { kept.append(Turn(holders: [m.id])) }
            if (half[m.id] ?? 0) > 0 {
                if let open = kept.firstIndex(where: { $0.isHalf && $0.holders.count == 1 && $0.holders[0] != m.id }) {
                    kept[open].holders.append(m.id)
                } else {
                    kept.append(Turn(holders: [m.id], isHalf: true))
                }
            }
        }
        turns = kept
    }

    /// Why the group can't be saved yet.
    var problem: String? {
        if amount <= 0 { return "اكتب قيمة القسط" }
        if role == .member { return joinedRounds < 2 ? "اكتب عدد الأدوار" : nil }
        if members.count < 2 { return "أضف مشتركَين على الأقل" }
        if members.filter({ $0.halves % 2 == 1 }).count % 2 == 1 { return "أنصاف الأسهم يجب أن يكون عددها زوجيًا" }
        return nil
    }
}

struct Currency {
    let code: String, title: String, short: String
    static let all = [
        Currency(code: "EGP", title: "جنيه مصري", short: "ج.م"), Currency(code: "SAR", title: "ريال سعودي", short: "ر.س"),
        Currency(code: "AED", title: "درهم إماراتي", short: "د.إ"), Currency(code: "KWD", title: "دينار كويتي", short: "د.ك"),
        Currency(code: "QAR", title: "ريال قطري", short: "ر.ق"), Currency(code: "BHD", title: "دينار بحريني", short: "د.ب"),
        Currency(code: "OMR", title: "ريال عماني", short: "ر.ع"), Currency(code: "JOD", title: "دينار أردني", short: "د.أ"),
        Currency(code: "IQD", title: "دينار عراقي", short: "د.ع"), Currency(code: "LYD", title: "دينار ليبي", short: "د.ل"),
        Currency(code: "TND", title: "دينار تونسي", short: "د.ت"), Currency(code: "DZD", title: "دينار جزائري", short: "د.ج"),
        Currency(code: "MAD", title: "درهم مغربي", short: "د.م"), Currency(code: "SDG", title: "جنيه سوداني", short: "ج.س"),
        Currency(code: "USD", title: "دولار أمريكي", short: "$")
    ]
    static func short(_ code: String) -> String { all.first { $0.code == code }?.short ?? code }
    static var local: String {
        let code = Locale.current.currency?.identifier ?? "EGP"
        return all.contains { $0.code == code } ? code : "EGP"
    }
}

func money(_ value: Double, _ currency: String) -> String {
    let f = NumberFormatter()
    f.locale = Locale(identifier: "en_US")
    f.numberStyle = .decimal
    f.maximumFractionDigits = 2
    return "\(f.string(from: NSNumber(value: value)) ?? "0") \(Currency.short(currency))"
}

func dayText(_ date: Date, year: Bool = false) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "ar_EG@numbers=latn")
    f.dateFormat = year ? "d MMMM yyyy" : "d MMMM"
    return f.string(from: date)
}

func whenText(_ days: Int) -> String {
    switch days {
    case 0: return "اليوم"
    case 1: return "غدًا"
    case 2: return "بعد يومين"
    case 3...10: return "بعد \(days) أيام"
    case 11...: return "بعد \(days) يومًا"
    case -1: return "أمس"
    case -2: return "منذ يومين"
    case -10 ... -3: return "منذ \(-days) أيام"
    default: return "منذ \(-days) يومًا"
    }
}

/// Ready-to-send texts.
enum Letters {
    static func reminder(_ g: Jamiya, _ m: Member) -> String {
        let owed = g.owed(m)
        let round = g.current
        if owed.rounds.isEmpty {
            return "أهلًا \(m.name)،\nتذكير بقسط جمعية «\(g.title)» للدور \(round + 1): \(money(g.due(m) - g.paid(m, round), g.currency)).\nالموعد: \(dayText(g.date(round), year: true)).\nشكرًا لك."
        }
        let which = owed.rounds.count == 1 ? "الدور \(owed.rounds[0] + 1)" : "الأدوار " + owed.rounds.map { "\($0 + 1)" }.joined(separator: "، ")
        return "أهلًا \(m.name)،\nتذكير لطيف بقسط جمعية «\(g.title)» عن \(which).\nالمبلغ المتبقي: \(money(owed.amount, g.currency)).\nشكرًا لك."
    }

    static func receipt(_ g: Jamiya, _ m: Member, _ round: Int) -> String {
        "إيصال استلام\nاستلمت \(money(g.paid(m, round), g.currency)) من \(m.name)، قسط الدور \(round + 1) في جمعية «\(g.title)».\nالتاريخ: \(dayText(g.payments[round]?[m.id]?.at ?? Date(), year: true))."
    }
}
