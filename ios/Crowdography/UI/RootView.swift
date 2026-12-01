import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    /// Build 30 (Jeff 2026-12-01: "splash screen goes away too quickly"): the splash stays at least 2.5 seconds, then fades.
    @State private var splashShownLongEnough = false

    var body: some View {
        ZStack {
            screen
            if !splashShownLongEnough { SplashView().transition(.opacity).zIndex(1) }
        }
        .task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            withAnimation(.easeInOut(duration: 0.45)) { splashShownLongEnough = true }
        }
    }

    @ViewBuilder private var screen: some View {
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

/// The opening screen (build 30, Jeff 2026-12-01): the official icon and logo, no tagline, and while the phone is checked the
/// Crowdography C turning around its red dot, in place of a spinning wheel.
struct SplashView: View {
    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()
            VStack(spacing: 0) {
                Image("LaunchMark").resizable().scaledToFit().frame(height: 120).accessibilityHidden(true)
                Image("Wordmark").resizable().scaledToFit().frame(maxWidth: 260).padding(.top, 26).accessibilityLabel("Crowdography")
                SpinningMark(size: 40).padding(.top, 56)
                Text("Checking this phone is genuine…").font(.footnote).foregroundStyle(Theme.soft).padding(.top, 12)
            }
            .padding(32)
        }
        .preferredColorScheme(.light)
    }
}

/// The Crowdography mark as a busy sign (Jeff 2026-12-01): the red dot stays still and the black C turns around it.
/// Drawn to the logo's shape: the C's opening faces right and spans about 76 degrees.
struct SpinningMark: View {
    var size: CGFloat
    @State private var turning = false
    var body: some View {
        let ring = size * 0.094   // the C is about 19% of its own radius thick
        ZStack {
            Circle().trim(from: 0.105, to: 0.895)
                .stroke(Theme.ink, style: StrokeStyle(lineWidth: ring, lineCap: .butt))
                .frame(width: size - ring, height: size - ring)
                .rotationEffect(.degrees(turning ? 360 : 0))
                .animation(.linear(duration: 1.1).repeatForever(autoreverses: false), value: turning)
            Circle().fill(Color(red: 1, green: 0.141, blue: 0.141)).frame(width: size * 0.71, height: size * 0.71)
        }
        .frame(width: size, height: size)
        .onAppear { turning = true }
        .accessibilityLabel("Checking")
    }
}
