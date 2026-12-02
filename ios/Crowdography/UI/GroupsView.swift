import SwiftUI

/// Groups (Jeff 2026-11-26): start a group and share its code, join one with a code, and watch every angle of a group.
struct GroupsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var groups: [GroupSummary] = []
    @State private var loaded = false
    @State private var problem: String?
    @State private var showStart = false
    @State private var showJoin = false
    @State private var moments: [GroupSummary] = []
    @State private var sharing: Bool?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { showStart = true } label: { Label("Start a crowd", systemImage: "plus.circle.fill") }
                    Button { showJoin = true } label: { Label("Join with a code", systemImage: "number") }
                } footer: {
                    Text("Everyone in a crowd can watch every angle the crowd films, lined up to the same moment, with the name of who filmed it.")
                }
                Section {
                    Toggle("Share with others filming nearby", isOn: Binding(get: { sharing ?? false }, set: { on in Task { await setSharing(on) } }))
                        .disabled(sharing == nil)
                    if sharing == true {
                        if moments.isEmpty { Text("Nobody else has filmed near you at the same time yet.").font(.footnote).foregroundStyle(.secondary) }
                        ForEach(moments) { m in
                            NavigationLink { GroupWatchView(summary: m, model: model) } label: { row(m) }
                        }
                    }
                } header: {
                    Text("Filmed nearby")
                } footer: {
                    Text("When this is on, people who film near you at the same time outside a crowd can watch your clips from then, with your name, where you were and which way you filmed, and you can watch theirs. Anyone who has it off is never shown.")
                }
                Section("Your crowds") {
                    if let problem { Text(problem).font(.footnote).foregroundStyle(.orange) }
                    if loaded && groups.isEmpty && problem == nil { Text("No crowds yet.").foregroundStyle(.secondary) }
                    if !loaded { ProgressView() }
                    ForEach(groups) { g in
                        NavigationLink { GroupWatchView(summary: g, model: model) } label: { row(g) }
                    }
                }
            }
            .navigationTitle("Crowds")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .refreshable { await load() }
            .task { await load() }
            .sheet(isPresented: $showStart, onDismiss: { Task { await load() } }) { StartGroupSheet().environmentObject(model) }
            .sheet(isPresented: $showJoin, onDismiss: { Task { await load() } }) { JoinSheet().environmentObject(model) }
        }
    }

    private func load() async {
        do { groups = try await model.myGroups(); problem = nil } catch { problem = error.localizedDescription }
        loaded = true
        if let on = try? await model.nearbySharing() { sharing = on; moments = on ? ((try? await model.myMoments()) ?? []) : [] }
    }

    private func setSharing(_ on: Bool) async {
        let was = sharing; sharing = nil
        do { sharing = try await model.nearbySharing(set: on); moments = sharing == true ? ((try? await model.myMoments()) ?? []) : [] }
        catch { sharing = was; problem = error.localizedDescription }
    }

    private func row(_ g: GroupSummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(g.name).font(.headline).lineLimit(1)
                if g.isLive { Text("LIVE").font(.caption2.weight(.bold)).foregroundStyle(.white).padding(.horizontal, 5).padding(.vertical, 2).background(Color.red, in: Capsule()) }
            }
            Text("\(g.clipCount) \(g.clipCount == 1 ? "clip" : "clips") from \(g.phoneCount) \(g.phoneCount == 1 ? "phone" : "phones") · \(g.startsAt.formatted(date: .abbreviated, time: .shortened))")
                .font(.caption).foregroundStyle(.secondary)
            if let code = g.joinCode { Text("Code \(code)").font(.caption.monospaced()).foregroundStyle(.secondary) }
        }
    }
}

/// Start a group and share its code with the people filming. No area limit (Jeff 2026-11-30).
struct StartGroupSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var hours = 4
    @State private var busy = false
    @State private var problem: String?
    @State private var started: AppModel.StartedGroup?

    var body: some View {
        NavigationStack {
            Form {
                if let s = started {
                    Section {
                        VStack(spacing: 12) {
                            Text("Share this code").font(.headline)
                            Text(s.code).font(.system(size: 40, weight: .bold, design: .monospaced)).textSelection(.enabled)
                            // Build 41 (Jeff 2026-12-01: "blue share icon on blue background? really?"): red button, white icon and words.
                            ShareLink(item: "Join my Crowdography crowd \"\(s.name)\" with the code \(s.code)") {
                                Label("Share code", systemImage: "square.and.arrow.up").font(.headline).foregroundStyle(.white)
                                    .padding(.horizontal, 26).padding(.vertical, 12).background(Theme.red, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            Text("Anything you film now goes into this crowd. You can see the code again on the crowd's page.")
                                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                    }
                } else {
                    Section {
                        TextField("Name, like Portsmouth Christmas Parade", text: $name)
                        Picker("Lasts", selection: $hours) {
                            ForEach([1, 2, 4, 8, 12, 24], id: \.self) { Text("\($0) \($0 == 1 ? "hour" : "hours")").tag($0) }
                        }
                    } footer: {
                        Text("Anyone with the code can film into it from anywhere until it ends.")
                    }
                    if let problem { Section { Text(problem).font(.footnote).foregroundStyle(.orange) } }
                    Section {
                        Button(busy ? "Starting…" : "Start crowd") { start() }
                            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || busy)
                    }
                }
            }
            .navigationTitle("Start a crowd")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .scrollContentBackground(.hidden).background(Theme.paper)   // build 41: the app's light look, not dark
        }
        .tint(Theme.red).preferredColorScheme(.light)
    }

    private func start() {
        busy = true; problem = nil
        let n = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        Task {
            do { started = try await model.startGroup(name: n, hours: hours) } catch { problem = error.localizedDescription }
            busy = false
        }
    }
}
