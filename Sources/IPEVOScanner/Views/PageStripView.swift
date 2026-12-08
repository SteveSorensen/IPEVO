import SwiftUI

public struct PageStripView: View {
    @ObservedObject var viewModel: ScannerViewModel
    @State private var zoomedPage: CapturedPage?

    public init(viewModel: ScannerViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Document Details")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Title")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    TextField("Optional (auto-named if blank)", text: $viewModel.documentTitle)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 13))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("OCR style")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Picker("OCR style", selection: $viewModel.settings.ocrPreset) {
                        ForEach(OCRPreset.allCases) { preset in
                            Text(preset.displayName).tag(preset)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(14)

            Divider()

            HStack {
                Text("Captured Pages (\(viewModel.capturedPages.count))")
                    .font(.system(size: 13.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.primary)
                Spacer()
                if !viewModel.capturedPages.isEmpty {
                    Button("Clear All", role: .destructive) {
                        viewModel.clearSession()
                    }
                    .buttonStyle(.borderless)
                    .font(.system(size: 11.5, weight: .medium))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            if viewModel.capturedPages.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "doc.viewfinder")
                        .font(.system(size: 32, weight: .light))
                        .foregroundStyle(.secondary.opacity(0.7))
                    Text("Press Space, click Capture Page, or press the physical camera button to scan pages.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 22)
            } else {
                List {
                    ForEach(viewModel.capturedPages) { page in
                        pageRow(page)
                            .listRowInsets(EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10))
                    }
                    .onMove { source, destination in
                        viewModel.movePages(from: source, to: destination)
                    }
                }
                .listStyle(.inset)
            }
        }
        .frame(width: 292)
        .background(Color(nsColor: .controlBackgroundColor))
        .sheet(item: $zoomedPage) { page in
            VStack(spacing: 12) {
                HStack {
                    Text(page.pageLabel)
                        .font(.headline)
                    Spacer()
                    Button("Rotate 90°") {
                        viewModel.rotatePage(page)
                        if let updated = viewModel.capturedPages.first(where: { $0.id == page.id }) {
                            zoomedPage = updated
                        }
                    }
                    Button("Close") {
                        zoomedPage = nil
                    }
                    .keyboardShortcut(.cancelAction)
                }
                if let full = NSImage(contentsOf: page.fileURL) {
                    Image(nsImage: full)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: 760, maxHeight: 620)
                }
            }
            .padding()
        }
    }

    @ViewBuilder
    private func pageRow(_ page: CapturedPage) -> some View {
        HStack(spacing: 10) {
            Image(nsImage: page.thumbnail)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 64, height: 80)
                .background(Color.black.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Color.primary.opacity(0.10), lineWidth: 1)
                )
                .onTapGesture {
                    zoomedPage = page
                }

            VStack(alignment: .leading, spacing: 4) {
                Text(page.pageLabel)
                    .font(.system(size: 13, weight: .medium))
                Text(page.fileURL.lastPathComponent)
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 10) {
                    Button {
                        zoomedPage = page
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.borderless)
                    .help("Inspect Page")

                    Button {
                        viewModel.rotatePage(page)
                    } label: {
                        Image(systemName: "rotate.right")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.borderless)
                    .help("Rotate 90°")

                    Button(role: .destructive) {
                        viewModel.removePage(page)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.borderless)
                    .help("Delete Page")
                }
                .padding(.top, 4)
            }
            Spacer()
        }
    }
}
