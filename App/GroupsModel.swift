import Foundation
import SwiftUI
import DymeCore

/// Groups of friends comparing day scores. Joined groups and your display name are stored on the phone;
/// the board lives in the backend. Friends see your score and streak, never the details behind them.
@MainActor
final class GroupsModel: ObservableObject {
    @Published private(set) var groups: [FriendGroup] = []
    @Published private(set) var boards: [String: [GroupMember]] = [:]
    @Published var displayName: String {
        didSet { AppGroup.defaults.set(displayName, forKey: Self.nameKey) }
    }
    @Published var error: String?
    @Published private(set) var loading = false

    private let backend: GroupBackend
    private var myID: String?
    private var lastPublished: SharedDayResult?

    private static let groupsKey = "dyme.groups.joined"
    private static let nameKey = "dyme.groups.displayName"

    init() {
        #if DEBUG || DEMO_BUILD
        backend = DemoData.isRequested ? DemoGroupBackend() : CloudKitGroupBackend()
        #else
        backend = CloudKitGroupBackend()
        #endif
        displayName = AppGroup.defaults.string(forKey: Self.nameKey) ?? ""
        if let data = AppGroup.defaults.data(forKey: Self.groupsKey),
           let saved = try? JSONDecoder().decode([FriendGroup].self, from: data) {
            groups = saved
        }
        #if DEBUG || DEMO_BUILD
        if DemoData.isRequested, groups.isEmpty {
            groups = [FriendGroup(code: "STUDY7", name: "Thesis crew")]
            if displayName.isEmpty { displayName = "You" }
        }
        #endif
    }

    var hasName: Bool { !displayName.trimmingCharacters(in: .whitespaces).isEmpty }

    func rows(for group: FriendGroup) -> [Leaderboard.Row] {
        Leaderboard.rank(boards[group.code] ?? [], day: DayKey(Date()))
    }

    // MARK: Actions

    func create(name: String, today: SharedDayResult?) async {
        await run {
            let group = FriendGroup(name: name.trimmingCharacters(in: .whitespaces))
            try await backend.create(group)
            add(group)
            try await publish(today, to: group)
        }
    }

    func join(code raw: String, today: SharedDayResult?) async -> Bool {
        let code = FriendGroup.normalize(raw)
        guard FriendGroup.isValid(code) else { error = "Invite codes are 6 letters and numbers."; return false }
        var ok = false
        await run {
            guard let group = try await backend.fetchGroup(code: code) else { throw GroupError.notFound }
            add(group)
            try await publish(today, to: group)
            ok = true
        }
        return ok
    }

    func leave(_ group: FriendGroup) async {
        await run {
            try await backend.leave(code: group.code, memberID: try await userID())
            groups.removeAll { $0.code == group.code }
            boards[group.code] = nil
            save()
        }
    }

    /// Publishes today's result (if it changed) and reloads every board.
    func sync(today: SharedDayResult?) async {
        guard !groups.isEmpty else { return }
        await run {
            if let today, today != lastPublished {
                for g in groups { try await publish(today, to: g, reload: false) }
                lastPublished = today
            }
            for g in groups { try await reload(g) }
        }
    }

    // MARK: Internals

    private func publish(_ result: SharedDayResult?, to group: FriendGroup, reload again: Bool = true) async throws {
        if let result, hasName {
            try await backend.publish(result, name: displayName, memberID: try await userID(), in: group.code)
        }
        if again { try await reload(group) }
    }

    private func reload(_ group: FriendGroup) async throws {
        let me = try await userID()
        boards[group.code] = try await backend.members(of: group.code).map {
            var m = $0; m.isMe = m.id == me; return m
        }
    }

    private func userID() async throws -> String {
        if let myID { return myID }
        let id = try await backend.currentUserID()
        myID = id
        return id
    }

    private func add(_ group: FriendGroup) {
        guard !groups.contains(where: { $0.code == group.code }) else { return }
        groups.append(group)
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(groups) { AppGroup.defaults.set(data, forKey: Self.groupsKey) }
    }

    private func run(_ work: () async throws -> Void) async {
        loading = true
        defer { loading = false }
        do { try await work() } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}
