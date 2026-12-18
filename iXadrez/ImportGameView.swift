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
                VStack(alignment: .leading, spacing: 4) {
                    Text(loc.t("importTitle")).font(Theme.font(26, .heavy)).foregroundColor(Theme.ink).accessibilityAddTraits(.isHeader)
                    Text(loc.t("importText")).font(Theme.font(14)).foregroundColor(Theme.inkDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 14)
                TextEditor(text: $text)
                    .font(Theme.mono(13))
                    .foregroundColor(Theme.ink)
                    .scrollContentBackground(.hidden)
                    .focused($editing)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .padding(10)
                    .frame(height: 190)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.surface)
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                    )
                    .accessibilityLabel("PGN")
                    .accessibilityIdentifier("pgn-text")
                PasteButton(payloadType: String.self) { strings in
                    Task { @MainActor in
                        text = strings.first ?? ""
                        error = nil
                        editing = false
                    }
                }
                .tint(Theme.violet)
                VStack(spacing: 8) {
                    SectionLabel(loc.t("importSide"))
                    Picker(loc.t("importSide"), selection: $side) {
                        Text(loc.t("whitePlayer")).tag("w")
                        Text(loc.t("blackPlayer")).tag("b")
                        Text(loc.t("importBoth")).tag("")
                    }
                    .pickerStyle(.segmented)
                }
                if let error {
                    Text(error).font(Theme.font(14)).foregroundColor(Theme.danger).multilineTextAlignment(.center)
                        .accessibilityIdentifier("import-error")
                }
                Button(loc.t("importReview")) { importGame() }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("import-review")
                Button(loc.t("cancelBtn")) { dismiss() }.buttonStyle(SecondaryButtonStyle(fullWidth: true))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
            .readable(560)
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
        .presentationDragIndicator(.visible)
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
