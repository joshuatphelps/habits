import SwiftUI

/// Mark and chrome sizes shared by every chart, so charts read as one system:
/// thin marks, rounded data ends, recessive grid, dashed reference rules.
public enum ChartStyle {
    /// Rounded end on bars, anchored to the baseline.
    public static let barCornerRadius: CGFloat = 4
    public static let lineWidth: CGFloat = 2
    /// Point markers on lines and dots.
    public static let markerSize: CGFloat = 64  // area in points², about 8 pt across
    /// Dash for goal, average and 100% rules.
    public static let ruleDash: [CGFloat] = [4, 4]
    public static let ruleWidth: CGFloat = 1
    public static let plotHeight: CGFloat = 180
    public static let compactPlotHeight: CGFloat = 120
    /// Rules and goals are drawn in secondary ink so data marks stay in front.
    public static var ruleColor: Color { .secondary }
    public static var gridColor: Color { Color.secondary.opacity(0.25) }
}

/// The daily score's colour scale: five ordered buckets in one hue (blue),
/// light to dark in light mode and dark to light in dark mode, so a higher
/// score always stands out more against the card.
///
/// Validated with the dataviz palette checker as an ordinal ramp (monotone
/// lightness, visible step gaps, single hue, the faintest step clearing 2:1)
/// against white and against iOS's dark grouped-card surface (#1C1C1E).
public enum ScoreScale {
    /// Lower bound of each bucket. A score of 100 has a bucket to itself.
    public static let thresholds = [0, 40, 60, 80, 100]

    public static func bucket(for score: Int) -> Int {
        thresholds.lastIndex { score >= $0 } ?? 0
    }

    /// "0–39", …, "100", for legends and VoiceOver.
    public static func label(forBucket bucket: Int) -> String {
        guard bucket < thresholds.count - 1 else { return "\(thresholds[bucket])" }
        return "\(thresholds[bucket])–\(thresholds[bucket + 1] - 1)"
    }

    static let light = ["#84B9F3", "#519CED", "#257DE0", "#1B64BE", "#0F4A96"]
    static let dark = ["#1757AC", "#2370CD", "#338CED", "#6AABF1", "#9DC8F7"]

    public static func fill(forBucket bucket: Int, in scheme: ColorScheme) -> Color {
        let ramp = scheme == .dark ? dark : light
        return Color(hex: ramp[min(max(bucket, 0), ramp.count - 1)])
    }

    /// Text on a filled cell: whichever of white or near-black reads better.
    public static func ink(forBucket bucket: Int, in scheme: ColorScheme) -> Color {
        let usesWhite = scheme == .dark ? bucket <= 1 : bucket >= 3
        return usesWhite ? .white : Color(hex: "#191919")
    }
}

extension Color {
    /// `#RRGGBB`. Internal: palette colours live in tokens, not at call sites.
    init(hex: String) {
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let value = UInt32(digits, radix: 16) ?? 0
        self.init(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255)
    }
}
