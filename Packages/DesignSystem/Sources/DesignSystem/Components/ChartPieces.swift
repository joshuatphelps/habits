import SwiftUI

/// A titled card for one chart: title, a headline figure, the chart, and an
/// optional footer (usually a `DataTableDisclosure`).
public struct ChartCard<Chart: View, Footer: View>: View {
    private let title: String
    private let value: String?
    private let caption: String?
    private let chart: Chart
    private let footer: Footer

    public init(
        _ title: String, value: String? = nil, caption: String? = nil,
        @ViewBuilder chart: () -> Chart,
        @ViewBuilder footer: () -> Footer = { EmptyView() }
    ) {
        self.title = title
        self.value = value
        self.caption = caption
        self.chart = chart()
        self.footer = footer()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(title)
                    .font(.dsSectionTitle)
                    .foregroundStyle(.secondary)
                if let value {
                    Text(value)
                        .font(.dsStatValue)
                        .foregroundStyle(.primary)
                }
                if let caption {
                    Text(caption)
                        .font(.dsRowSubtitle)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            chart
            footer
        }
        .padding(.vertical, Spacing.xs)
    }
}

/// "Less ▢▢▢▢▢ More" for the score calendar, with each bucket's range
/// readable by VoiceOver.
public struct ScaleLegend: View {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        HStack(spacing: Spacing.xs) {
            Text("Less")
            ForEach(ScoreScale.thresholds.indices, id: \.self) { bucket in
                RoundedRectangle(cornerRadius: 3)
                    .fill(ScoreScale.fill(forBucket: bucket, in: colorScheme))
                    .frame(width: 14, height: 14)
            }
            Text("More")
        }
        .font(.dsStatLabel)
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Score colours")
        .accessibilityValue(
            ScoreScale.thresholds.indices.map { ScoreScale.label(forBucket: $0) }
                .joined(separator: ", ") + ", lighter to stronger")
    }
}

/// One row of a meter list: icon, name, a bar for a 0...1 ratio, and the
/// figure as text, so the number never depends on reading the bar.
public struct MeterRow: View {
    private let title: String
    private let symbol: String
    private let tint: Color
    private let ratio: Double?
    private let figure: String
    private let detail: String?

    public init(title: String, symbol: String, tint: Color, ratio: Double?, figure: String, detail: String? = nil) {
        self.title = title
        self.symbol = symbol
        self.tint = tint
        self.ratio = ratio
        self.figure = figure
        self.detail = detail
    }

    public var body: some View {
        HStack(spacing: Spacing.m) {
            HabitIcon(symbol: symbol, tint: tint)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.dsRowTitle)
                        .lineLimit(1)
                    Spacer(minLength: Spacing.s)
                    Text(figure)
                        .font(.dsRowSubtitle.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                MeterBar(ratio: ratio ?? 0, tint: tint)
                if let detail {
                    Text(detail)
                        .font(.dsStatLabel)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue([figure, detail].compactMap { $0 }.joined(separator: ", "))
    }
}

/// A thin horizontal bar on a faint track.
public struct MeterBar: View {
    private let ratio: Double
    private let tint: Color

    public init(ratio: Double, tint: Color) {
        self.ratio = min(max(ratio, 0), 1)
        self.tint = tint
    }

    public var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule()
                    .fill(tint)
                    .frame(width: ratio > 0 ? max(proxy.size.width * ratio, 6) : 0)
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

/// A row in a chart's data table.
public struct DataRow: Identifiable, Hashable, Sendable {
    public var id: String
    public var label: String
    public var value: String

    public init(id: String? = nil, label: String, value: String) {
        self.id = id ?? label
        self.label = label
        self.value = value
    }
}

/// "Show data": the numbers behind a chart as a plain list, so every chart
/// has a readable, VoiceOver-friendly table view.
public struct DataTableDisclosure: View {
    private let rows: [DataRow]
    @State private var isExpanded = false

    public init(rows: [DataRow]) {
        self.rows = rows
    }

    public var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(spacing: Spacing.xs) {
                ForEach(rows) { row in
                    HStack {
                        Text(row.label)
                        Spacer()
                        Text(row.value)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .font(.dsRowSubtitle)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, Spacing.xs)
        } label: {
            Text(isExpanded ? "Hide data" : "Show data")
                .font(.dsRowSubtitle)
        }
    }
}

#Preview("Chart pieces") {
    List {
        ChartCard("Average score", value: "72", caption: "Last 30 days") {
            RoundedRectangle(cornerRadius: Radius.small)
                .fill(.quaternary)
                .frame(height: ChartStyle.compactPlotHeight)
        } footer: {
            DataTableDisclosure(rows: [
                DataRow(label: "Mon, Dec 7", value: "80"),
                DataRow(label: "Tue, Dec 8", value: "64"),
            ])
        }
        ScaleLegend()
        MeterRow(title: "Read", symbol: "book.fill", tint: .indigo, ratio: 0.82, figure: "82%", detail: "12-day streak")
        MeterRow(title: "Stretch", symbol: "figure.mind.and.body", tint: .teal, ratio: nil, figure: "—")
    }
}
