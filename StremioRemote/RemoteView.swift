import SwiftUI

/// A minimal on-phone remote for picking a stream once Stremio opens the title.
struct RemoteView: View {
    @EnvironmentObject var tv: TVController
    @State private var text = ""

    // Android key codes
    private enum Key {
        static let up = 19, down = 20, left = 21, right = 22, ok = 23
        static let back = 4, home = 3, playPause = 85, rewind = 89, forward = 90
        static let volUp = 24, volDown = 25, mute = 164
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                dpad

                HStack(spacing: 18) {
                    circleButton("arrow.uturn.backward", Key.back)
                    circleButton("house", Key.home)
                    circleButton("speaker.slash", Key.mute)
                }

                HStack(spacing: 18) {
                    circleButton("backward.fill", Key.rewind)
                    circleButton("playpause.fill", Key.playPause, big: true)
                    circleButton("forward.fill", Key.forward)
                }

                HStack(spacing: 18) {
                    circleButton("speaker.wave.1", Key.volDown)
                    circleButton("speaker.wave.3", Key.volUp)
                }

                HStack {
                    TextField("Type on TV", text: $text)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .onSubmit(send)
                    Button("Send", action: send).buttonStyle(.bordered)
                }
                .padding(.horizontal)

                Spacer()
            }
            .padding(.top, 24)
            .navigationTitle("Remote")
        }
    }

    private func send() {
        tv.sendText(text)
        text = ""
    }

    private var dpad: some View {
        ZStack {
            Circle().fill(Color.white.opacity(0.07)).frame(width: 230, height: 230)
            VStack(spacing: 0) {
                arrow("chevron.up", Key.up)
                HStack(spacing: 0) {
                    arrow("chevron.left", Key.left)
                    Button { tap(Key.ok) } label: {
                        Text("OK").font(.headline)
                            .frame(width: 84, height: 84)
                            .backgcircleButton(Circle().fill(Color.accentColor))
                            .foregroundStyle(.white)
                    }
                    arrow("chevron.right", Key.right)
                }
                arrow("chevron.down", Key.down)
            }
        }
    }

    private func arrow(_ icon: String, _ code: Int) -> some View {
        Button { tap(code) } label: {
            Image(systemName: icon).font(.title2.weight(.semibold))
                .frame(width: 72, height: 72)
                .contentShape(Rectangle())
        }
        .foregroundStyle(.primary)
    }

    private func circleButton(_ icon: String, _ code: Int, big: Bool = false) -> some View {
        Button { tap(code) } label: {
            Image(systemName: icon).font(big ? .title2 : .title3)
                .frame(width: big ? 72 : 58, height: big ? 72 : 58)
                .backgcircleButton(Circle().fill(Color.white.opacity(0.1)))
        }
        .foregroundStyle(.primary)
    }

    private func tap(_ code: Int) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        tv.key(code)
    }
}
