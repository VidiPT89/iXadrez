import SwiftUI

struct MultiplayerLobbyView: View {
    @ObservedObject var loc = Loc.shared
    @ObservedObject var mpVM: MultiplayerViewModel
    var gameVM: GameViewModel
    var onReady: () -> Void
    var onBack: () -> Void

    private enum Step { case choice, join }
    @State private var step: Step = .choice
    @State private var joinCode: String = ""
    @State private var isQuickPlayWaiting: Bool = false
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: loc.t("mpTitle"), onBack: {
                mpVM.leave()
                onBack()
            })
            ScrollView {
                VStack(spacing: 16) {
                    if mpVM.waitingForOpponent {
                        waitingView
                    } else {
                        nameField
                        if step == .join { joinView } else { choiceView }
                    }
                    if let error = mpVM.errorMessage {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(Theme.font(14)).foregroundColor(Theme.danger).multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .card(padding: 14, radius: 16)
                            .accessibilityIdentifier("mp-error")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 28)
                .readable(520)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(loc.t("mpYourName"))
            HStack(spacing: 12) {
                Image(systemName: "person.fill").foregroundStyle(Theme.accent).accessibilityHidden(true)
                TextField(loc.t("mpNamePlaceholder"), text: $mpVM.playerName)
                    .textContentType(.nickname)
                    .accessibilityIdentifier("mp-name")
                    .disableAutocorrection(true)
                    .submitLabel(.done)
                    .font(Theme.font(17, .medium))
                    .foregroundColor(Theme.ink)
                    .onChange(of: mpVM.playerName) { name in
                        if name.count > MultiplayerService.maxNameLength {
                            mpVM.playerName = String(name.prefix(MultiplayerService.maxNameLength))
                        }
                    }
            }
            .card(padding: 14, radius: 16)
        }
    }

    private func option(id: String, symbol: String, title: String, desc: String, primary: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                IconTile(symbol: symbol, size: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(Theme.font(17, .bold)).foregroundColor(Theme.ink)
                    Text(desc).font(Theme.font(13)).foregroundColor(Theme.inkDim).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.inkFaint)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
            .card(highlighted: primary)
        }
        .buttonStyle(PressableStyle())
        .disabled(!MultiplayerService.configured)
        .opacity(MultiplayerService.configured ? 1 : 0.45)
        .accessibilityIdentifier(id)
    }

    private var choiceView: some View {
        VStack(spacing: 12) {
            if !MultiplayerService.configured {
                Text(loc.t("mpNotConfigured")).font(Theme.font(13)).foregroundColor(Theme.danger).multilineTextAlignment(.center)
            }
            SectionLabel(loc.t("mpHowToPlay")).padding(.top, 4)
            option(id: "mp-quick", symbol: "bolt.fill", title: loc.t("mpQuickPlay"), desc: loc.t("mpQuickPlayDesc"), primary: true) {
                isQuickPlayWaiting = true
                mpVM.quickPlay(gameVM: gameVM, onReady: onReady)
            }
            option(id: "mp-create", symbol: "plus", title: loc.t("mpCreateRoom"), desc: loc.t("mpCreateRoomDesc")) {
                isQuickPlayWaiting = false
                mpVM.createRoom(gameVM: gameVM, onReady: onReady)
            }
            option(id: "mp-join-room", symbol: "key.fill", title: loc.t("mpJoinRoom"), desc: loc.t("mpJoinRoomDesc")) {
                mpVM.errorMessage = nil
                joinCode = ""
                step = .join
            }
        }
    }

    private var joinView: some View {
        VStack(spacing: 14) {
            SectionLabel(loc.t("mpEnterCode")).padding(.top, 4)
            TextField("ABC123", text: $joinCode)
                .textInputAutocapitalization(.characters)
                .disableAutocorrection(true)
                .multilineTextAlignment(.center)
                .font(.system(size: 30, weight: .bold, design: .monospaced))
                .tracking(6)
                .foregroundColor(Theme.ink)
                .card(padding: 18)
                .onChange(of: joinCode) { joinCode = String($0.uppercased().prefix(6)) }
                .accessibilityLabel(loc.t("mpEnterCode"))
                .accessibilityIdentifier("mp-code")
            Button(loc.t("mpJoin")) {
                mpVM.joinRoom(joinCode, gameVM: gameVM, onReady: onReady)
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(joinCode.count != 6)
            .accessibilityIdentifier("mp-join")
            Button(loc.t("cancelBtn")) { step = .choice }.buttonStyle(SecondaryButtonStyle(fullWidth: true))
        }
    }

    private var waitingView: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle().stroke(Theme.accent, lineWidth: 2).frame(width: 96, height: 96)
                    .scaleEffect(pulse ? 1.5 : 1).opacity(pulse ? 0 : 0.8)
                Image(systemName: "globe.europe.africa.fill")
                    .font(.system(size: 34, weight: .semibold)).foregroundColor(Theme.onAccent)
                    .frame(width: 84, height: 84)
                    .background(Circle().fill(Theme.accent))
            }
            .frame(height: 150)
            .accessibilityHidden(true)
            .onAppear {
                guard !UIAccessibility.isReduceMotionEnabled else { return }
                withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { pulse = true }
            }
            .onDisappear { pulse = false }

            Text(loc.t("mpWaitingTitle")).font(Theme.font(20, .heavy)).foregroundColor(Theme.ink).multilineTextAlignment(.center)
            // Only a deliberately-created room is worth showing/sharing a code for — Quick Play's
            // whole point is that no code is needed, so keep that wait screen plain.
            if !isQuickPlayWaiting, let code = mpVM.service.roomCode {
                VStack(spacing: 6) {
                    Text(loc.t("mpRoomCode")).font(Theme.font(12, .bold)).foregroundColor(Theme.inkFaint).textCase(.uppercase)
                    Text(code)
                        .font(.system(size: 38, weight: .heavy, design: .monospaced))
                        .tracking(6)
                        .foregroundStyle(Theme.accent)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("mp-room-code")
                }
                .frame(maxWidth: .infinity)
                .card(padding: 18)
                if let url = URL(string: "https://vidipt89.github.io/Xadrez/?room=\(code)") {
                    ShareLink(item: url, subject: Text("Xadrez"), message: Text(loc.t("mpShareText"))) {
                        Label(loc.t("mpShareLink"), systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            }
            Button(loc.t("cancelBtn")) {
                mpVM.leave()
                step = .choice
            }.buttonStyle(SecondaryButtonStyle(fullWidth: true))
        }
        .padding(.top, 10)
    }
}
