import SwiftUI

/// All groups and preferences. One JSON file in the app's own folder; nothing leaves the phone.
@MainActor
final class Vault: ObservableObject {
    @Published var groups: [Jamiya] { didSet { save(); Reminders.sync(groups, on: remind, hour: remindHour) } }
    @Published var remind: Bool { didSet { store.set(remind, forKey: "remind"); Reminders.sync(groups, on: remind, hour: remindHour) } }
    @Published var remindHour: Int { didSet { store.set(remindHour, forKey: "remindHour"); Reminders.sync(groups, on: remind, hour: remindHour) } }
    @Published var locked: Bool { didSet { store.set(locked, forKey: "locked") } }

    static let freeGroups = 1
    private let store = UserDefaults.standard
    private static var file: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("groups.json")
    }

    init() {
        store.register(defaults: ["remind": true, "remindHour": 10])
        groups = (try? Data(contentsOf: Vault.file)).flatMap { try? JSONDecoder().decode([Jamiya].self, from: $0) } ?? []
        remind = store.bool(forKey: "remind")
        remindHour = store.integer(forKey: "remindHour")
        locked = store.bool(forKey: "locked")
    }

    var active: [Jamiya] { groups.filter { !$0.archived } }
    var archived: [Jamiya] { groups.filter(\.archived) }

    func canOrganizeMore(plus: Bool) -> Bool { plus || groups.filter { $0.role == .organizer }.count < Vault.freeGroups }

    func put(_ group: Jamiya) {
        if let i = groups.firstIndex(where: { $0.id == group.id }) { groups[i] = group } else { groups.insert(group, at: 0) }
    }

    func binding(_ id: UUID) -> Binding<Jamiya>? {
        guard groups.contains(where: { $0.id == id }) else { return nil }
        return Binding(get: { self.groups.first { $0.id == id } ?? Jamiya() }, set: { self.put($0) })
    }

    func delete(_ id: UUID) { groups.removeAll { $0.id == id } }

    private func save() {
        guard let data = try? JSONEncoder().encode(groups) else { return }
        try? data.write(to: Vault.file, options: [.atomic, .completeFileProtection])
    }
}
