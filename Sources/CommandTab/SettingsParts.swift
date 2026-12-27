import CommandTabCore
import SwiftUI

/// The coloured icon tile used by System Settings.
struct IconTile: View {
    let symbol: String
    let color: Color
    var side: CGFloat = 22

    var body: some View {
        RoundedRectangle(cornerRadius: side * 0.26, style: .continuous)
            .fill(color.gradient)
            .frame(width: side, height: side)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: side * 0.56, weight: .medium))
                    .foregroundStyle(.white)
            }
            .shadow(color: .black.opacity(0.15), radius: 0.5, y: 0.5)
            .accessibilityHidden(true)
    }
}

/// A form row with an icon tile, a title, an explanation and a control.
struct IconRow<Control: View>: View {
    let symbol: String
    let color: Color
    let title: String
    var detail: String?
    var detailStyle: Color = .secondary
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 10) {
            IconTile(symbol: symbol, color: color, side: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail {
                    Text(detail)
                        .font(.callout)
                        .foregroundStyle(detailStyle)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control
                .toggleStyle(.switch)
                .fixedSize()
        }
        .padding(.vertical, 2)
    }
}

/// Picture buttons for the preview size, like the appearance choices in System Settings.
struct PreviewSizePicker: View {
    @Binding var selection: PreviewSize

    var body: some View {
        HStack(spacing: 18) {
            ForEach(PreviewSize.allCases, id: \.self) { size in
                Button { selection = size } label: {
                    VStack(spacing: 8) {
                        picture(size)
                        Text(size.name).fontWeight(selection == size ? .semibold : .regular)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == size ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private func picture(_ size: PreviewSize) -> some View {
        let isSelected = selection == size
        return RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(LinearGradient(colors: [.indigo, .blue, .cyan], startPoint: .bottomLeading, endPoint: .topTrailing))
            .frame(width: 132, height: 82)
            .overlay {
                HStack(spacing: 4) {
                    ForEach(0..<size.tileCount, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(.white.opacity(index == 0 ? 0.95 : 0.55))
                            .frame(width: size.tileWidth, height: size.tileWidth * 0.64)
                    }
                }
                .padding(6)
                .background(.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .padding(3)
            .overlay {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 3)
            }
    }
}

private extension PreviewSize {
    var name: String {
        switch self {
        case .small: L("Small")
        case .medium: L("Medium")
        case .large: L("Large")
        }
    }

    var tileCount: Int {
        switch self {
        case .small: 4
        case .medium: 3
        case .large: 2
        }
    }

    var tileWidth: CGFloat {
        switch self {
        case .small: 22
        case .medium: 32
        case .large: 46
        }
    }
}
