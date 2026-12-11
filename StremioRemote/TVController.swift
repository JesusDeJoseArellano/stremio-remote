import Foundation
import SwiftUI

@MainActor
final class TVController: ObservableObject {
    struct Banner: Equatable {
        enum Kind { case working, success, failure, info }
        let kind: Kind
        let text: String
    }

    @Published var host: String { didSet { UserDefaults.standard.set(host, forKey: "tvHost") } }
    @Published var port: String { didSet { UserDefaults.standard.set(port, forKey: "tvPort") } }
    @Published var banner: Banner?

    private var bannerTask: Task<Void, Never>?

    init() {
        host = UserDefaults.standard.string(forKey: "tvHost") ?? ""
        port = UserDefaults.standard.string(forKey: "tvPort") ?? "5555"
    }

    var isConfigured: Bool { !host.trimmingCharacters(in: .whitespaces).isEmpty }

    // MARK: Actions

    func play(type: String, id: String, videoId: String, title: String) {
        let link = "stremio:///detail/\(type)/\(id)/\(videoId)"
        Task {
            show(.working, "Sending “\(title)” to your TV…", sticky: true)
            do {
                let out = try await run("am start -a android.intent.action.VIEW -d '\(link)'")
                if out.contains("Error") {
                    show(.failure, "The TV couldn't open Stremio. Is Stremio installed on it?")
                } else {
                    show(.success, "Opened in Stremio. Pick a stream on the TV or use the Remote tab.")
                }
            } catch {
                show(.failure, error.localizedDescription)
            }
        }
    }

    func key(_ code: Int) {
        Task {
            do { _ = try await run("input keyevent \(code)") }
            catch { show(.failure, error.localizedDescription) }
        }
    }

    func sendText(_ text: String) {
        // `input text` needs spaces as %s and shell-sensitive characters stripped.
        let safe = text.unicodeScalars
            .filter { CharacterSet.alphanumerics.contains($0) || $0 == " " }
            .map(String.init).joined()
            .replacingOccurrences(of: " ", with: "%s")
        guard !safe.isEmpty else { return }
        Task {
            do { _ = try await run("input text '\(safe)'") }
            catch { show(.failure, error.localizedDescription) }
        }
    }

    func testConnection() {
        Task {
            show(.working, "Connecting to the TV…", sticky: true)
            do {
                let model = try await run("getprop ro.product.model")
                let name = model.trimmingCharacters(in: .whitespacesAndNewlines)
                show(.success, "Connected to \(name.isEmpty ? "your TV" : name).")
            } catch {
                show(.failure, error.localizedDescription)
            }
        }
    }

    // MARK: Helpers

    private func run(_ command: String) async throws -> String {
        guard isConfigured else {
            throw ADBError.connectionFailed("Add your TV's IP address in Settings first.")
        }
        let h = host.trimmingCharacters(in: .whitespaces)
        let p = UInt16(port.trimmingCharacters(in: .whitespaces)) ?? 5555
        return try await ADBClient.shell(host: h, port: p, command: command) { [weak self] in
            Task { @MainActor in
                self?.show(.info, "Look at your TV and choose “Always allow from this computer”, then OK.", sticky: true)
            }
        }
    }

    func show(_ kind: Banner.Kind, _ text: String, sticky: Bool = false) {
        bannerTask?.cancel()
        withAnimation { banner = Banner(kind: kind, text: text) }
        guard !sticky else { return }
        bannerTask = Task {
            try? await Task.sleep(nanoseconds: kind == .failure ? 6_000_000_000 : 3_500_000_000)
            guard !Task.isCancelled else { return }
            withAnimation { banner = nil }
        }
    }
}
