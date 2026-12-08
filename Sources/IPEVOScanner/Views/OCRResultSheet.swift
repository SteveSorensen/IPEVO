import AppKit
import SwiftUI

public struct OCRResultSheet: View {
    let result: OCRResult
    let onDismiss: () -> Void

    @State private var copied = false

    public init(result: OCRResult, onDismiss: @escaping () -> Void) {
        self.result = result
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Markdown Saved", systemImage: "checkmark.circle.fill")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.green)

                    Text(result.savedFileURL.path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)

                    Text("\(result.pageCount) page\(result.pageCount == 1 ? "" : "s") • Completed in \(String(format: "%.1fs", result.durationSeconds))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("New Scan") {
                    onDismiss()
                }
                .keyboardShortcut(.cancelAction)
                .buttonStyle(.borderedProminent)
            }

            Divider()

            ScrollView {
                Text(result.markdown)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
            )

            HStack(spacing: 10) {
                Button {
                    NSWorkspace.shared.open(result.savedFileURL)
                } label: {
                    Label("Open File", systemImage: "doc.text")
                }

                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([result.savedFileURL])
                } label: {
                    Label("Reveal in Finder", systemImage: "folder")
                }

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(result.markdown, forType: .string)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        copied = false
                    }
                } label: {
                    Label(copied ? "Copied!" : "Copy Markdown", systemImage: copied ? "checkmark" : "doc.on.doc")
                }

                Spacer()
            }
        }
        .padding(20)
        .frame(minWidth: 680, minHeight: 520)
    }
}
