import UserNotifications

/// Local notifications on payment and payout days. Scheduled on the phone; no server.
enum Reminders {
    static func ask() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func sync(_ groups: [Jamiya], on: Bool, hour: Int) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard on else { return }
        var items: [(Date, UNNotificationRequest)] = []
        for g in groups where !g.archived {
            for r in 0..<g.rounds {
                guard let at = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: g.date(r)), at > Date() else { continue }
                let content = UNMutableNotificationContent()
                content.sound = .default
                if g.role == .organizer {
                    content.title = "اليوم الدور \(r + 1) في «\(g.title)»"
                    content.body = "يقبض اليوم: \(g.holderNames(r)) (\(money(g.pot, g.currency))). سجّل من دفع."
                } else if r == g.myTurn - 1 {
                    content.title = "اليوم دورك في «\(g.title)»"
                    content.body = "تقبض \(money(g.pot, g.currency)). لا تنسَ دفع قسطك \(money(g.amount, g.currency))."
                } else {
                    content.title = "اليوم موعد قسط «\(g.title)»"
                    content.body = "قسطك \(money(g.amount, g.currency))" + (g.organizer.isEmpty ? "." : "، ويُسلَّم إلى \(g.organizer).")
                }
                let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: at)
                items.append((at, UNNotificationRequest(identifier: "\(g.id)-\(r)", content: content,
                                                        trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))))
            }
        }
        // iOS keeps at most 64 pending notifications per app.
        items.sorted { $0.0 < $1.0 }.prefix(60).forEach { center.add($0.1) }
    }
}
