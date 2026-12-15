import SwiftUI
import DymeCore

/// Groups tab: challenge friends on the day's evaluation. Friends see only your score (0–10) and streak.
struct GroupsView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var groups: GroupsModel
    @State private var sheet: Sheet?

    enum Sheet: String, Identifiable { case create, join, name; var id: String { rawValue } }

    var body: some View {
        List {
            if !groups.hasName {
                Section {
                    Button("Choose a display name") { sheet = .name }
                } footer: {
                    Text("Friends see this name next to your score.")
                }
            }

            if groups.groups.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Compete on your day score", systemImage: "person.3").font(.headline)
                        Text("Make a group, send friends the invite code, and see who had the best day. They see your score and streak. Never your apps, minutes, reading or goal.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }

            ForEach(groups.groups) { group in
                NavigationLink { GroupBoardView(group: group) } label: {
                    GroupSummaryRow(group: group, rows: groups.rows(for: group))
                }
            }

            Section {
                Button { sheet = .create } label: { Label("New group", systemImage: "plus.circle") }
                Button { sheet = .join } label: { Label("Join with a code", systemImage: "person.badge.plus") }
            }
            .disabled(!groups.hasName)

            if groups.hasName {
                Section {
                    Button("Display name: \(groups.displayName)") { sheet = .name }
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Groups")
        .overlay { if groups.loading && groups.boards.isEmpty { ProgressView() } }
        .refreshable { await groups.sync(today: model.sharedToday) }
        .task(id: model.today?.score) { await groups.sync(today: model.sharedToday) }
        .sheet(item: $sheet) { s in
            switch s {
            case .create: GroupNameSheet(title: "New group", placeholder: "Group name", action: "Create") { name in
                await groups.create(name: name, today: model.sharedToday); return true
            }
            case .join: GroupNameSheet(title: "Join a group", placeholder: "Invite code (e.g. K7PX2M)", action: "Join", isCode: true) { code in
                await groups.join(code: code, today: model.sharedToday)
            }
            case .name: GroupNameSheet(title: "Display name", placeholder: "Your name", action: "Save", initial: groups.displayName) { name in
                groups.displayName = name.trimmingCharacters(in: .whitespaces)
                await groups.sync(today: model.sharedToday)
                return true
            }
            }
        }
        .alert(groups.error ?? "", isPresented: Binding(
            get: { groups.error != nil }, set: { if !$0 { groups.error = nil } }
        )) { Button("OK", role: .cancel) {} }
    }
}

private struct GroupSummaryRow: View {
    let group: FriendGroup
    let rows: [Leaderboard.Row]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(group.name).font(.headline)
            if let me = rows.first(where: { $0.member.isMe }), let rank = me.rank {
                Text("You're #\(rank) of \(rows.count) today").font(.subheadline).foregroundStyle(.secondary)
            } else if let leader = rows.first, let score = leader.member.result?.score, leader.rank != nil {
                Text("\(leader.member.displayName) leads with \(score.formatted(.number.precision(.fractionLength(1))))")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                Text("\(rows.count) members").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

/// One group's leaderboard for today.
struct GroupBoardView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var groups: GroupsModel
    @Environment(\.dismiss) private var dismiss
    let group: FriendGroup
    @State private var confirmLeave = false

    var body: some View {
        List {
            Section {
                ForEach(groups.rows(for: group)) { row in
                    LeaderboardRow(row: row)
                }
            } header: {
                Text("Today")
            } footer: {
                Text("Members who haven't been scored today appear at the bottom.")
            }

            Section {
                LabeledContent("Invite code") {
                    Text(group.code).font(.body.monospaced().bold()).textSelection(.enabled)
                }
                ShareLink(item: "Join my Dyme group \"\(group.name)\": open Dyme → Groups → Join with a code → \(group.code)") {
                    Label("Invite friends", systemImage: "square.and.arrow.up")
                }
            } footer: {
                Text("Everyone in the group sees each member's score and streak. Nothing else is shared.")
            }

            Section {
                Button("Leave group", role: .destructive) { confirmLeave = true }
            }
        }
        .navigationTitle(group.name)
        .refreshable { await groups.sync(today: model.sharedToday) }
        .confirmationDialog("Leave \(group.name)?", isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Leave", role: .destructive) {
                Task { await groups.leave(group); dismiss() }
            }
        } message: {
            Text("Your score is removed from this group's board.")
        }
    }
}

private struct LeaderboardRow: View {
    let row: Leaderboard.Row

    var body: some View {
        HStack(spacing: 12) {
            Text(row.rank.map { "\($0)" } ?? "–")
                .font(.headline.monospacedDigit())
                .foregroundStyle(row.rank == 1 ? Color.orange : .secondary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.member.isMe ? "\(row.member.displayName) (you)" : row.member.displayName)
                    .fontWeight(row.member.isMe ? .semibold : .regular)
                if let streak = row.member.result?.streak, streak > 0 {
                    Label("\(streak)-day streak", systemImage: "flame").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if row.rank != nil, let score = row.member.result?.score {
                Text(score.formatted(.number.precision(.fractionLength(1))))
                    .font(.title3.monospacedDigit().bold())
            } else {
                Text("Not yet").font(.callout).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct GroupNameSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var groups: GroupsModel
    let title: String
    let placeholder: String
    let action: String
    var isCode = false
    var initial = ""
    let submit: (String) async -> Bool
    @State private var text = ""
    @State private var working = false
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField(placeholder, text: $text)
                    .textInputAutocapitalization(isCode ? .characters : .words)
                    .autocorrectionDisabled()
                    .font(isCode ? .body.monospaced() : .body)
                if let failure {
                    Text(failure).font(.footnote).foregroundStyle(.red)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action) {
                        working = true
                        Task {
                            let ok = await submit(text)
                            // Errors show here: an alert can't appear over this sheet.
                            failure = groups.error
                            groups.error = nil
                            if ok && failure == nil { dismiss() }
                            working = false
                        }
                    }
                    .disabled(working || text.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { text = initial }
        }
        .presentationDetents([.medium])
    }
}
