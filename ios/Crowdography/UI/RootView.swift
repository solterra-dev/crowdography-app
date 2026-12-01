import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        switch model.phase {
        case .starting, .signingUp:
            SplashView()
        case .blocked(let why):
            VStack(spacing: 16) {
                Image(systemName: "exclamationmark.shield").font(.system(size: 48))
                Text("This phone can't film with Crowdography").font(.headline).multilineTextAlignment(.center)
                Text(why).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Try again") { Task { await model.start() } }.buttonStyle(.borderedProminent)
            }
            .padding(32)
        case .problem(let title, let why):
            VStack(spacing: 16) {
                Image(systemName: "exclamationmark.triangle").font(.system(size: 48))
                Text(title).font(.headline).multilineTextAlignment(.center)
                Text(why).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).textSelection(.enabled)
                Button("Try again") { Task { await model.start() } }.buttonStyle(.borderedProminent)
            }
            .padding(32)
        case .signIn:
            SignInView()
        case .nameStep:
            NameView()
        case .ready:
            CrowdsHomeView(library: model.library, queue: model.queue)   // build 29: Azel's design
        }
    }
}

/// The opening screen (build 29: the official logo Jeff sent 2026-12-01, on the light background of the new design) while
/// the phone is checked, the camera gets ready and, if needed, the person logs in.
struct SplashView: View {
    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()
            VStack(spacing: 22) {
                Image("LaunchMark").resizable().scaledToFit().frame(height: 120).accessibilityHidden(true)
                Image("Wordmark").resizable().scaledToFit().frame(maxWidth: 260).accessibilityLabel("Crowdography")
                Text("Real footage, proven.").font(.subheadline).foregroundStyle(Theme.soft)
                ProgressView().tint(Theme.ink).padding(.top, 24)
                Text("Checking this phone is genuine…").font(.footnote).foregroundStyle(Theme.soft)
            }
            .padding(32)
        }
        .preferredColorScheme(.light)
    }
}
