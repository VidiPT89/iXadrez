import SwiftUI

/// Pastes a PGN from another app or site so the Coach can review it.
struct ImportGameView: View {
    @ObservedObject var loc = Loc.shared
    @Environment(\.dismiss) private var dismiss
    var onImport: ([MoveRecord], PieceColor?) -> Void

    @State private var text = ""
    @State private var side = "w"
    @State private var error: String? = nil
    @FocusState private var editing: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text(loc.t("importTitle")).font(Theme.sora(20, weight: .bold)).foregroundColor(Theme.goldSoft)
                Text(loc.t("importText")).font(Theme.sora(13)).foregroundColor(Theme.inkDim).multilineTextAlignment(.center)
                TextEditor(text: $text)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundColor(Theme.ink)
                    .scrollContentBackground(.hidden)
                    .focused($editing)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .padding(8)
                    .frame(height: 200)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.bgSoft).overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.panelBorder, lineWidth: 1)))
                    .accessibilityLabel("PGN")
                    .accessibilityIdentifier("pgn-text")
                PasteButton(payloadType: String.self) { strings in
                    Task { @MainActor in
                        text = strings.first ?? ""
                        error = nil
                        editing = false
                    }
                }
                VStack(spacing: 6) {
                    Text(loc.t("importSide")).font(Theme.sora(13)).foregroundColor(Theme.inkDim)
                    Picker(loc.t("importSide"), selection: $side) {
                        Text(loc.t("whitePlayer")).tag("w")
                        Text(loc.t("blackPlayer")).tag("b")
                        Text(loc.t("importBoth")).tag("")
                    }
                    .pickerStyle(.segmented)
                }
                if let error {
                    Text(error).font(Theme.sora(13)).foregroundColor(Theme.danger).multilineTextAlignment(.center)
                        .accessibilityIdentifier("import-error")
                }
                Button(loc.t("importReview")) { importGame() }
                    .buttonStyle(GoldButtonStyle())
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("import-review")
                Button(loc.t("cancelBtn")) { dismiss() }.buttonStyle(GhostButtonStyle())
            }
            .padding(24)
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            // The keyboard would otherwise cover the button that starts the review.
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("OK") { editing = false }.accessibilityIdentifier("keyboard-done")
            }
        }
        .background(Theme.bg.ignoresSafeArea())
    }

    private func importGame() {
        editing = false
        do {
            let records = try PGN.parse(text)
            dismiss()
            onImport(records, PieceColor(rawValue: side))
        } catch PGN.ImportError.badMove(let move) {
            error = loc.t("importBadMove").replacingOccurrences(of: "{move}", with: move)
        } catch PGN.ImportError.customStart {
            error = loc.t("importCustomStart")
        } catch {
            self.error = loc.t("importEmpty")
        }
    }
}
