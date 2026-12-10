import SwiftUI

/// Spacing scale. Use these instead of literal padding values.
public enum Spacing {
    public static let xxs: CGFloat = 2
    public static let xs: CGFloat = 4
    public static let s: CGFloat = 8
    public static let m: CGFloat = 12
    public static let l: CGFloat = 16
    public static let xl: CGFloat = 24
    public static let xxl: CGFloat = 32
}

public enum Radius {
    public static let small: CGFloat = 8
    public static let medium: CGFloat = 12
    public static let large: CGFloat = 20
}

public enum Metrics {
    /// Apple's minimum comfortable touch target.
    public static let minTapTarget: CGFloat = 44
    public static let rowIcon: CGFloat = 32
    public static let rowControl: CGFloat = 30
    /// Stroke width of the progress rings in row controls.
    public static let rowRingWidth: CGFloat = 3
}

/// Type roles, all built on Dynamic Type text styles so they scale.
extension Font {
    public static var dsRowTitle: Font { .body.weight(.medium) }
    public static var dsRowSubtitle: Font { .subheadline }
    public static var dsSectionTitle: Font { .subheadline.weight(.semibold) }
    public static var dsStatValue: Font { .title2.weight(.semibold).monospacedDigit() }
    public static var dsStatLabel: Font { .caption }
    public static var dsScore: Font { .largeTitle.weight(.bold).monospacedDigit() }
    /// The plus or checkmark drawn inside a row control's ring.
    public static var dsRowControlGlyph: Font { .footnote.weight(.bold) }
}

/// The habit color palette. System colors adapt to light, dark and
/// Increased Contrast automatically. Stored on models by `rawValue`.
public enum HabitTint: String, CaseIterable, Identifiable, Sendable {
    case red, orange, yellow, green, mint, teal, cyan, blue, indigo, purple, pink, brown

    public var id: String { rawValue }

    public init(token: String) {
        self = HabitTint(rawValue: token) ?? .blue
    }

    public var color: Color {
        switch self {
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green: return .green
        case .mint: return .mint
        case .teal: return .teal
        case .cyan: return .cyan
        case .blue: return .blue
        case .indigo: return .indigo
        case .purple: return .purple
        case .pink: return .pink
        case .brown: return .brown
        }
    }

    public var name: String { rawValue.capitalized }
}

/// SF Symbols offered in the habit editor.
public enum HabitSymbols {
    public static let suggestions: [String] = [
        "checkmark", "drop.fill", "figure.walk", "figure.run", "dumbbell.fill", "bicycle",
        "figure.mind.and.body", "book.fill", "pencil", "pencil.and.scribble", "brain.head.profile",
        "puzzlepiece.fill", "bed.double.fill",
        "pills.fill", "scalemass.fill", "leaf.fill", "fork.knife", "cup.and.saucer.fill", "sun.max.fill",
        "moon.fill", "heart.fill", "flame.fill", "music.note", "phone.down.fill", "dollarsign.circle.fill",
        "house.fill", "pawprint.fill",
    ]

    public static let groups: [String] = [
        "folder", "sunrise.fill", "sun.max.fill", "moon.stars.fill", "heart.fill",
        "figure.walk", "briefcase.fill", "house.fill", "sparkles",
    ]
}

extension HabitSymbols {
    public static let drinks: [String] = [
        "drop.fill", "waterbottle.fill", "cup.and.saucer.fill", "mug.fill",
        "takeoutbag.and.cup.and.straw.fill", "wineglass.fill", "bubbles.and.sparkles.fill",
        "leaf.fill", "bolt.fill", "heart.fill",
    ]
}
