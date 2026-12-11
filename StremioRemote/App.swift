import SwiftUI

@main
struct StremioRemoteApp: App {
    @StateObject private var tv = TVController()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(tv)
                .preferredColorScheme(.dark)
                .tint(Color(red: 0.48, green: 0.36, blue: 0.96))
        }
    }
}

struct RootView: View {
    @EnvironmentObject var tv: TVController
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            BrowseView()
                .tabItem { Label("Browse", systemImage: "magnifyingglass") }
                .tag(0)
            RemoteView()
                .tabItem { Label("Remote", systemImage: "appletvremote.gen4") }
                .tag(1)
            SettingsView()
                .tabItem { Label("TV", systemImage: "tv") }
                .tag(2)
        }
        .overlay(alignment: .top) {
            if let banner = tv.banner {
                BannerView(banner: banner)
                    .padding(.horizontal)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onTapGesture { withAnimation { tv.banner = nil } }
            }
        }
        .onAppear { if !tv.isConfigured { tab = 2 } }
    }
}

struct BannerView: View {
    let banner: TVController.Banner

    var body: some View {
        HStack(spacing: 10) {
            switch banner.kind {
            case .working: ProgressView()
            case .success: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            case .failure: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            case .info: Image(systemName: "tv.badge.wifi").foregroundStyle(.tint)
            }
            Text(banner.text).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
        .shadow(radius: 8)
    }
}
