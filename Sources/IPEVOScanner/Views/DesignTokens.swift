import SwiftUI

public enum StudioTheme {
    public static let stageBackground = Color(red: 0.067, green: 0.075, blue: 0.094)   // #111318
    public static let deckBackground = Color(red: 0.094, green: 0.106, blue: 0.133)    // #181B22
    public static let railBackground = Color(red: 0.118, green: 0.133, blue: 0.165)    // #1E222A
    public static let viewfinderCanvas = Color(red: 0.040, green: 0.045, blue: 0.055)  // #0A0B0E
    public static let hairlineDark = Color.white.opacity(0.09)
    public static let accentTeal = Color(red: 0.078, green: 0.722, blue: 0.651)        // #14B8A6
    public static let accentEmerald = Color(red: 0.063, green: 0.725, blue: 0.506)     // #10B981
    public static let textPrimaryDark = Color(red: 0.95, green: 0.96, blue: 0.98)
    public static let textMutedDark = Color(red: 0.64, green: 0.68, blue: 0.75)
}

public struct StudioSegmentedControl<T: Hashable & Identifiable>: View {
    public let options: [T]
    @Binding public var selection: T
    public let titleForOption: (T) -> String
    public var darkSurface: Bool

    public init(
        options: [T],
        selection: Binding<T>,
        darkSurface: Bool = true,
        titleForOption: @escaping (T) -> String
    ) {
        self.options = options
        self._selection = selection
        self.darkSurface = darkSurface
        self.titleForOption = titleForOption
    }

    public var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let isSelected = (selection == option)
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        selection = option
                    }
                } label: {
                    Text(titleForOption(option))
                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(foreground(isSelected: isSelected))
                        .padding(.horizontal, 11)
                        .frame(height: 24)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(activeFill(isSelected: isSelected))
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(trackFill)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(trackStroke, lineWidth: 1)
                )
        )
    }

    private var trackFill: Color {
        darkSurface ? Color.white.opacity(0.06) : Color.primary.opacity(0.06)
    }

    private var trackStroke: Color {
        darkSurface ? Color.white.opacity(0.09) : Color.primary.opacity(0.08)
    }

    private func activeFill(isSelected: Bool) -> Color {
        guard isSelected else { return .clear }
        return darkSurface ? Color.white.opacity(0.16) : Color(nsColor: .controlBackgroundColor)
    }

    private func foreground(isSelected: Bool) -> Color {
        if darkSurface {
            return isSelected ? StudioTheme.textPrimaryDark : StudioTheme.textMutedDark
        } else {
            return isSelected ? .primary : .secondary
        }
    }
}

public struct StudioToolButton: View {
    public let title: String?
    public let systemImage: String
    public var isActive: Bool = false
    public var badgeText: String? = nil
    public var helpText: String
    public let action: () -> Void

    @State private var isHovering = false

    public init(
        title: String? = nil,
        systemImage: String,
        isActive: Bool = false,
        badgeText: String? = nil,
        helpText: String,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isActive = isActive
        self.badgeText = badgeText
        self.helpText = helpText
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 12.5, weight: .medium))
                if let title {
                    Text(title)
                        .font(.system(size: 12.5, weight: .medium))
                }
                if let badgeText {
                    Text(badgeText)
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(StudioTheme.accentTeal.opacity(0.22)))
                }
            }
            .foregroundStyle(isActive ? StudioTheme.accentTeal : (isHovering ? StudioTheme.textPrimaryDark : StudioTheme.textMutedDark))
            .padding(.horizontal, title == nil ? 8 : 10)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isActive ? StudioTheme.accentTeal.opacity(0.14) : (isHovering ? Color.white.opacity(0.08) : Color.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(isActive ? StudioTheme.accentTeal.opacity(0.45) : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
        .help(helpText)
    }
}

public struct KeycapHint: View {
    public let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.white.opacity(0.18))
            )
    }
}
