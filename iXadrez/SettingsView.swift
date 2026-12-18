import SwiftUI

/// The Settings tab: how the board looks, sound and haptics, language, and who made the app.
struct SettingsView: View {
    @ObservedObject var loc = Loc.shared
    @ObservedObject var settings = AppSettings.shared
    @State private var soundOn = SoundEngine.shared.isOn
    var onOpenHelp: () -> Void

    private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                TabTitle(title: loc.t("tabSettings"), subtitle: loc.t("setSubtitle"))

                SectionLabel(loc.t("setBoard")).padding(.top, 4)
                VStack(spacing: 14) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(BoardTheme.allCases) { theme in themeSwatch(theme) }
                        }
                        .padding(.horizontal, 2).padding(.vertical, 2)
                    }
                    Divider().overlay(Theme.stroke)
                    toggleRow("number", loc.t("setCoordinates"), id: "set-coordinates", isOn: $settings.showCoordinates)
                    Divider().overlay(Theme.stroke)
                    toggleRow("circle.dotted", loc.t("setLegalMoves"), id: "set-legal-moves", isOn: $settings.showLegalMoves)
                    Divider().overlay(Theme.stroke)
                    toggleRow("arrow.up.arrow.down", loc.t("setAutoFlip"), id: "set-auto-flip", isOn: $settings.autoFlip)
                }
                .card()

                SectionLabel(loc.t("setAppearance")).padding(.top, 4)
                HStack(spacing: 10) {
                    appearanceTile("dark", "moon.fill", loc.t("appearanceDark"))
                    appearanceTile("light", "sun.max.fill", loc.t("appearanceLight"))
                    appearanceTile("system", "circle.lefthalf.filled", loc.t("appearanceSystem"))
                }

                SectionLabel(loc.t("setGame")).padding(.top, 4)
                VStack(spacing: 14) {
                    toggleRow("speaker.wave.2.fill", loc.t("setSound"), id: "set-sound", isOn: Binding(
                        get: { soundOn },
                        set: { wanted in
                            if wanted != soundOn { soundOn = SoundEngine.shared.toggleSound() }
                            if soundOn { SoundEngine.shared.playClick() }
                        }))
                    Divider().overlay(Theme.stroke)
                    toggleRow("iphone.radiowaves.left.and.right", loc.t("setHaptics"), id: "set-haptics", isOn: $settings.hapticsOn)
                    Divider().overlay(Theme.stroke)
                    HStack(spacing: 12) {
                        rowIcon("globe")
                        Text(loc.t("setLanguage")).font(Theme.font(16, .medium)).foregroundColor(Theme.ink)
                        Spacer(minLength: 8)
                        Picker(loc.t("setLanguage"), selection: $loc.language) {
                            Text("Português").tag(AppLanguage.pt)
                            Text("English").tag(AppLanguage.en)
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 210)
                        .accessibilityIdentifier("set-language")
                    }
                }
                .card()

                SectionLabel(loc.t("setAbout")).padding(.top, 4)
                VStack(spacing: 14) {
                    Button(action: onOpenHelp) { linkRow("book.closed.fill", loc.t("setHelp"), external: false) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("set-help")
                    Divider().overlay(Theme.stroke)
                    Link(destination: URL(string: "https://vidipt89.github.io/Xadrez/privacy.html")!) { linkRow("hand.raised.fill", loc.t("setPrivacy")) }
                    Divider().overlay(Theme.stroke)
                    Link(destination: URL(string: "https://vidipt89.github.io/Xadrez/support.html")!) { linkRow("lifepreserver.fill", loc.t("setSupport")) }
                    Divider().overlay(Theme.stroke)
                    Link(destination: URL(string: "https://ividi.dev/")!) { linkRow("safari.fill", "ividi.dev") }
                    Divider().overlay(Theme.stroke)
                    Link(destination: URL(string: "https://github.com/VidiPT89/iXadrez")!) { linkRow("chevron.left.forwardslash.chevron.right", "GitHub") }
                }
                .card()

                VStack(spacing: 6) {
                    Image("Logo").resizable().frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .accessibilityHidden(true)
                    Text("\(loc.t("menuTitle")) \(version)").font(Theme.font(14, .bold)).foregroundColor(Theme.ink)
                    Text("\(loc.t("footerBy")) David Arsénio Martins").font(Theme.font(12)).foregroundColor(Theme.inkFaint)
                }
                .padding(.top, 10)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 28)
            .readable()
        }
    }

    private func themeSwatch(_ theme: BoardTheme) -> some View {
        let selected = settings.boardTheme == theme
        return Button {
            settings.boardTheme = theme
            Haptics.select()
        } label: {
            VStack(spacing: 7) {
                VStack(spacing: 0) {
                    ForEach(0..<4, id: \.self) { r in
                        HStack(spacing: 0) {
                            ForEach(0..<4, id: \.self) { c in
                                ((r + c) % 2 == 0 ? theme.light : theme.dark).frame(width: 16, height: 16)
                            }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(4)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.clear), lineWidth: 2.5)
                )
                Text(loc.t(theme.nameKey)).font(Theme.font(12, selected ? .bold : .medium))
                    .foregroundColor(selected ? Theme.ink : Theme.inkDim)
            }
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier("theme-\(theme.rawValue)")
    }

    private func appearanceTile(_ value: String, _ symbol: String, _ title: String) -> some View {
        let selected = settings.appearance == value
        return Button {
            settings.appearance = value
            Haptics.select()
        } label: {
            VStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 22, weight: .semibold)).foregroundStyle(Theme.accent).frame(height: 26)
                Text(title).font(Theme.font(13, .semibold)).foregroundColor(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 62)
            .card(padding: 12, radius: 18, highlighted: selected)
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier("appearance-\(value)")
    }

    private func rowIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.accent)
            .frame(width: 32, height: 32)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.surfaceHi))
            .accessibilityHidden(true)
    }

    private func toggleRow(_ symbol: String, _ title: String, id: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 12) {
                rowIcon(symbol)
                Text(title).font(Theme.font(16, .medium)).foregroundColor(Theme.ink)
            }
        }
        .tint(Theme.violet)
        .accessibilityIdentifier(id)
    }

    private func linkRow(_ symbol: String, _ title: String, external: Bool = true) -> some View {
        HStack(spacing: 12) {
            rowIcon(symbol)
            Text(title).font(Theme.font(16, .medium)).foregroundColor(Theme.ink)
            Spacer(minLength: 0)
            Image(systemName: external ? "arrow.up.right" : "chevron.right")
                .font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.inkFaint)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }
}
