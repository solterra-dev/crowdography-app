import SwiftUI

/// The one place to choose what you film into (Jeff 2026-11-30: "It is very confusing the process to make sure I am filming
/// into a particular tag or no tag", then approved this). Your footage only, your groups (the current one checked, ended
/// ones grayed out), start a new group, or join one with a code.
struct GroupPickerSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var groups: [GroupSummary] = []
    @State private var loaded = false
    @State private var problem: String?
    @State private var showStart = false
    @State private var showJoin = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    choice(icon: "person", title: "Your footage only", detail: "No crowd", selected: model.currentGroupId == nil, enabled: true) {
                        model.leaveGathering(); dismiss()
                    }
                }
                Section("Your crowds") {
                    if !loaded { ProgressView() }
                    if let problem { Text(problem).font(.footnote).foregroundStyle(.orange) }
                    if loaded && live.isEmpty && ended.isEmpty && problem == nil { Text("No crowds yet.").foregroundStyle(.secondary) }
                    ForEach(live) { g in
                        choice(icon: "person.3", title: g.name, detail: detail(g), selected: model.currentGroupId == g.id, enabled: true) {
                            model.useGroup(g); dismiss()
                        }
                    }
                    ForEach(ended) { g in
                        choice(icon: "person.3", title: g.name, detail: "Ended " + g.endsAt.formatted(date: .abbreviated, time: .shortened), selected: false, enabled: false) {}
                    }
                }
                Section {
                    Button { showStart = true } label: { Label("Start a new crowd", systemImage: "plus") }
                    Button { showJoin = true } label: { Label("Join with a code", systemImage: "key") }
                }
            }
            .navigationTitle("Filming into")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { await load() }
            .sheet(isPresented: $showStart, onDismiss: { if model.currentGroupId != nil { dismiss() } else { Task { await load() } } }) {
                StartGroupSheet().environmentObject(model)
            }
            .sheet(isPresented: $showJoin, onDismiss: { if model.currentGroupId != nil { dismiss() } else { Task { await load() } } }) {
                JoinSheet().environmentObject(model)
            }
        }
    }

    private var real: [GroupSummary] { groups.filter { !$0.isMoment } }
    private var live: [GroupSummary] { real.filter { $0.endsAt > Date() }.sorted { $0.endsAt < $1.endsAt } }
    private var ended: [GroupSummary] { Array(real.filter { $0.endsAt <= Date() }.sorted { $0.endsAt > $1.endsAt }.prefix(5)) }

    private func detail(_ g: GroupSummary) -> String {
        var parts = [g.isHost ? "Yours" : "Joined", "ends " + g.endsAt.formatted(date: Calendar.current.isDateInToday(g.endsAt) ? .omitted : .abbreviated, time: .shortened)]
        parts.append("\(g.clipCount) \(g.clipCount == 1 ? "clip" : "clips")")
        return parts.joined(separator: " · ")
    }

    private func choice(icon: String, title: String, detail: String, selected: Bool, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).frame(width: 24).foregroundStyle(selected ? Color.accentColor : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(enabled ? Color.primary : Color.secondary).lineLimit(1)
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(Color.accentColor).fontWeight(.semibold) }
            }
        }
        .disabled(!enabled)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func load() async {
        do { groups = try await model.myGroups(); problem = nil } catch { problem = error.localizedDescription }
        loaded = true
    }
}
