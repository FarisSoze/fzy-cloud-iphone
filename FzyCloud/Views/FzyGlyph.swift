import SwiftUI

/// A vector sized with the text style of the control it accompanies.
struct FzyGlyph: View {
    private let asset: String
    private let mirrors: Bool
    private let renderingMode: Image.TemplateRenderingMode
    @ScaledMetric private var scaledSide: CGFloat

    init(
        _ asset: String,
        size: CGFloat = 17,
        relativeTo style: Font.TextStyle = .body,
        renderingMode: Image.TemplateRenderingMode = .template
    ) {
        self.asset = asset
        self.renderingMode = renderingMode
        mirrors = asset == "Icon/Forward" || asset == "Icon/Back" || asset == "Icon/OpenApp"
        _scaledSide = ScaledMetric(wrappedValue: size, relativeTo: style)
    }

    /// For drawings whose parent already computes a Dynamic Type size.
    static func sized(_ asset: String, at side: CGFloat) -> some View {
        Image(decorative: asset)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: side, height: side)
    }

    var body: some View {
        Image(decorative: asset)
            .renderingMode(renderingMode)
            .resizable()
            .flipsForRightToLeftLayoutDirection(mirrors)
            .scaledToFit()
            .frame(width: scaledSide, height: scaledSide)
            .alignmentGuide(.firstTextBaseline) { dimensions in
                dimensions[VerticalAlignment.bottom] - dimensions.height * 0.12
            }
    }
}
