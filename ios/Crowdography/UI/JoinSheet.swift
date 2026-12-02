import SwiftUI

/// Join a group with the host's 8-character code.
struct JoinSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var busy = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("8-character code", text: $code)
                        .textInputAutocapitalization(.characters).autocorrectionDisabled().font(.title3.monospaced())
                        .onChange(of: code) { _, v in code = String(v.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(8)) }
                    Button(busy ? "Joining…" : "Join crowd") {
                        busy = true
                        Task { await model.join(code: code); busy = false; if model.gatheringName != nil { dismiss() } }
                    }
                    .disabled(code.count != 8 || busy)
                } header: { Text("Join a crowd") } footer: {
                    Text("Enter the code someone in the crowd shared. Anything you film after joining goes into the crowd until it ends.")
                }
            }
            .navigationTitle("Join with a code")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .scrollContentBackground(.hidden).background(Theme.paper)   // build 41: matches Start a crowd
        }
        .tint(Theme.red).preferredColorScheme(.light)
    }
}
