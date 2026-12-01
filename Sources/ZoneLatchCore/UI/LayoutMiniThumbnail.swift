import SwiftUI

public struct LayoutMiniThumbnail: View {
    public let layout: ZoneLayout
    public let isSelected: Bool
    public let accentColor: Color
    public var aspectRatio: CGFloat = 16.0 / 10.0

    public init(
        layout: ZoneLayout,
        isSelected: Bool,
        accentColor: Color = .accentColor,
        aspectRatio: CGFloat = 16.0 / 10.0
    ) {
        self.layout = layout
        self.isSelected = isSelected
        self.accentColor = accentColor
        self.aspectRatio = max(1.2, min(3.6, aspectRatio))
    }

    public var body: some View {
        GeometryReader { geo in
            let inset: CGFloat = 3
            let w = max(10, geo.size.width - inset * 2)
            let h = max(10, geo.size.height - inset * 2)
            let gap: CGFloat = 2.0

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(nsColor: .windowBackgroundColor).opacity(0.65))

                ForEach(layout.zones) { zone in
                    let zx = inset + CGFloat(zone.rect.x) * w + gap / 2
                    let zy = inset + CGFloat(zone.rect.y) * h + gap / 2
                    let zw = max(6, CGFloat(zone.rect.width) * w - gap)
                    let zh = max(6, CGFloat(zone.rect.height) * h - gap)

                    ZStack {
                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                            .fill(isSelected ? accentColor.opacity(0.26) : Color.primary.opacity(0.08))
                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                            .strokeBorder(
                                isSelected ? accentColor.opacity(0.90) : Color.primary.opacity(0.28),
                                lineWidth: isSelected ? 1.4 : 1.0
                            )
                        if zw >= 14 && zh >= 14 {
                            Text("\(zone.number)")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(isSelected ? accentColor : .secondary)
                        }
                    }
                    .frame(width: zw, height: zh)
                    .position(x: zx + zw / 2, y: zy + zh / 2)
                }
            }
        }
        .aspectRatio(aspectRatio, contentMode: .fit)
    }
}
