import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var tv: TVController

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("IP address, e.g. 192.168.1.50", text: $tv.host)
                        .keyboardType(.numbersAndPunctuation)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Port", text: $tv.port)
                        .keyboardType(.numberPad)
                    Button("Connect & test") { tv.testConnection() }
                        .disabled(!tv.isConfigured)
                } header: {
                    Text("Your Android TV")
                } footer: {
                    Text("The first time, your TV will ask to allow this phone. Choose “Always allow from this computer”.")
                }

                Section("One-time TV setup") {
                    step(1, "On the TV open Settings → Device Preferences → About (on Google TV: System → About).")
                    step(2, "Click “Android TV OS build” 7 times until it says you're a developer.")
                    step(3, "Go back to Device Preferences (or System) → Developer options and turn on USB debugging. If you see “Network debugging” or “ADB over network”, turn that on too.")
                    step(4, "Find the TV's IP address under Settings → Network & Internet → your Wi-Fi network, and enter it above.")
                    step(5, "Keep your phone on the same Wi-Fi as the TV.")
                }

                Section("Troubleshooting") {
                    Text("“Local network” blocked? On your iPhone open Settings → Privacy & Security → Local Network and switch this app on.")
                    Text("Times out? Re-check the IP address. Many TVs change it after a restart; you can reserve it in your router.")
                    Text("Your TV only offers “Wireless debugging” with a pairing code? That mode isn't supported. Look for USB debugging instead.")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            .navigationTitle("TV")
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)").font(.caption.weight(.bold))
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.accentColor.opacity(0.3)))
            Text(text).font(.footnote)
        }
    }
}
