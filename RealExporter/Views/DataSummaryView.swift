import SwiftUI

struct DataSummaryView: View {
    let data: BeRealExport
    let frames: [VideoGenerator.FrameItem]
    @Binding var startDate: Date
    @Binding var endDate: Date
    let dateRange: ClosedRange<Date>?
    let onExportPhotos: () -> Void
    let onCreateVideo: () -> Void
    let onStartOver: () -> Void

    private var filteredCount: Int {
        VideoGenerator.filterFrames(frames, startDate: startDate, endDate: endDate).count
    }

    private var filteredConversationCount: Int {
        data.filteredConversationImages(startDate: startDate, endDate: endDate).count
    }

    private var filteredCommentCount: Int {
        data.filteredComments(startDate: startDate, endDate: endDate).count
    }

    var body: some View {
        VStack(spacing: 0) {
            FittingScrollView {
                VStack(spacing: 24) {
                    Text("Summary")
                        .font(.largeTitle)
                        .fontWeight(.bold)

                    VStack(alignment: .leading, spacing: 20) {
                        userSection

                        Divider()

                        statsSection

                        if let range = dateRange {
                            Divider()
                            dateRangeSection(range)
                        }
                    }
                    .padding(24)
                    .cardStyle()

                    #if os(macOS)
                    HStack(spacing: 16) { actionCards }
                        .fixedSize(horizontal: false, vertical: true)
                    #else
                    // Side by side on iPad, stacked on a phone.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 16) { actionCards }
                            .fixedSize(horizontal: false, vertical: true)
                        VStack(spacing: 12) { actionCards }
                    }
                    #endif
                }
                .padding(.screenPadding)
            }

            Divider()

            HStack {
                Button("Start Over") {
                    onStartOver()
                }
                .buttonStyle(.bordered)
                .help("Close this export and pick another")

                Spacer()
            }
            .padding(20)
        }
    }

    @ViewBuilder
    private var actionCards: some View {
        ActionCard(
            icon: "photo.on.rectangle.angled",
            title: "Export Photos",
            subtitle: "Save \(filteredCount) BeReals as image files",
            action: onExportPhotos
        )

        ActionCard(
            icon: "film.stack",
            title: "Create Time-Lapse",
            subtitle: "Make a video of \(filteredCount) BeReals",
            action: onCreateVideo
        )
        .disabled(filteredCount == 0)
    }

    private var userSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(data.user.fullname)
                .font(.title2)
                .fontWeight(.semibold)

            Text("@\(data.user.username)")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
    }

    /// Totals of the whole import; the date range section counts the selection.
    private var statsSection: some View {
        HStack(alignment: .top, spacing: .screenPadding * 0.4) {
            statItem(
                icon: "camera.fill",
                value: "\(frames.count)",
                label: "BeReals"
            )

            statItem(
                icon: "bubble.left.and.bubble.right",
                value: "\(data.conversationImages.count)",
                label: "Chat Photos"
            )

            statItem(
                icon: "video.fill",
                value: "\(data.uniqueVideoCount)",
                label: "Videos"
            )

            statItem(
                icon: "text.bubble",
                value: "\(data.filteredComments(startDate: nil, endDate: nil).count)",
                label: "Comments"
            )
        }
    }

    private func statItem(icon: String, value: String, label: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .frame(height: 28)
                .foregroundColor(.accentColor)

            Text(value)
                .font(.title)
                .fontWeight(.bold)

            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private static let trackHeight: CGFloat = 4
    private static let thumbDiameter: CGFloat = 18
    private static let snapThreshold: CGFloat = 0.02

    private func normalizedPosition(for date: Date, in range: ClosedRange<Date>) -> CGFloat {
        let total = range.upperBound.timeIntervalSince(range.lowerBound)
        guard total > 0 else { return 0 }
        return CGFloat(date.timeIntervalSince(range.lowerBound) / total)
    }

    private func date(forNormalized position: CGFloat, in range: ClosedRange<Date>) -> Date {
        let total = range.upperBound.timeIntervalSince(range.lowerBound)
        return range.lowerBound.addingTimeInterval(total * Double(position))
    }

    func yearBoundaries(in range: ClosedRange<Date>) -> [(position: CGFloat, year: Int)] {
        let cal = Calendar.current
        let startYear = cal.component(.year, from: range.lowerBound)
        let endYear = cal.component(.year, from: range.upperBound)
        guard startYear < endYear else { return [] }
        var result: [(position: CGFloat, year: Int)] = []
        for year in (startYear + 1)...endYear {
            var comps = DateComponents()
            comps.year = year
            comps.month = 1
            comps.day = 1
            guard let jan1 = cal.date(from: comps) else { continue }
            let pos = normalizedPosition(for: jan1, in: range)
            if pos > 0 && pos < 1 {
                result.append((position: pos, year: year))
            }
        }
        return result
    }

    /// Where a thumb dragged to `position` ends up: on a nearby year boundary,
    /// but never past the other thumb or the end of the track.
    static func thumbPosition(
        draggedTo position: CGFloat,
        within limits: ClosedRange<CGFloat>,
        boundaries: [CGFloat]
    ) -> CGFloat {
        let snapped = boundaries.first { abs(position - $0) < snapThreshold } ?? position
        return min(max(limits.lowerBound, snapped), limits.upperBound)
    }

    private func dateRangeSection(_ range: ClosedRange<Date>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Date Range", systemImage: "calendar")
                    .font(.headline)

                Spacer()

                if startDate != range.lowerBound || endDate != range.upperBound {
                    Button("Show All") {
                        startDate = range.lowerBound
                        endDate = range.upperBound
                    }
                    .buttonStyle(.borderless)
                    .font(.subheadline)
                }
            }

            GeometryReader { geo in
                let trackWidth = geo.size.width
                let lowNorm = normalizedPosition(for: startDate, in: range)
                let highNorm = normalizedPosition(for: endDate, in: range)
                let halfThumb = Self.thumbDiameter / 2
                let boundaries = yearBoundaries(in: range)

                ZStack(alignment: .leading) {
                    // Background track
                    Capsule()
                        .fill(Color.gray.opacity(0.3))
                        .frame(height: Self.trackHeight)

                    // Year boundary tick marks
                    ForEach(boundaries, id: \.year) { boundary in
                        Rectangle()
                            .fill(Color.secondary.opacity(0.4))
                            .frame(width: 1, height: 10)
                            .offset(x: boundary.position * trackWidth - 0.5)
                    }

                    // Active range
                    Capsule()
                        .fill(Color.accentColor)
                        .frame(
                            width: max(0, (highNorm - lowNorm) * trackWidth),
                            height: Self.trackHeight
                        )
                        .offset(x: lowNorm * trackWidth)

                    // Start thumb
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: Self.thumbDiameter, height: Self.thumbDiameter)
                        .shadow(radius: 1)
                        .offset(x: lowNorm * trackWidth - halfThumb)
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    let position = Self.thumbPosition(
                                        draggedTo: value.location.x / trackWidth,
                                        within: 0...highNorm,
                                        boundaries: boundaries.map(\.position)
                                    )
                                    startDate = date(forNormalized: position, in: range)
                                }
                        )

                    // End thumb
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: Self.thumbDiameter, height: Self.thumbDiameter)
                        .shadow(radius: 1)
                        .offset(x: highNorm * trackWidth - halfThumb)
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    let position = Self.thumbPosition(
                                        draggedTo: value.location.x / trackWidth,
                                        within: lowNorm...1,
                                        boundaries: boundaries.map(\.position)
                                    )
                                    endDate = date(forNormalized: position, in: range)
                                }
                        )
                }
                .frame(height: Self.thumbDiameter)
            }
            .frame(height: Self.thumbDiameter)

            // Year labels
            GeometryReader { geo in
                let trackWidth = geo.size.width
                let boundaries = yearBoundaries(in: range)
                ZStack(alignment: .leading) {
                    ForEach(boundaries, id: \.year) { boundary in
                        Text(verbatim: "\(boundary.year)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .fixedSize()
                            .position(x: boundary.position * trackWidth, y: 6)
                    }
                }
            }
            .frame(height: 12)

            // Typing or picking a day is more precise than dragging.
            ViewThatFits(in: .horizontal) {
                HStack {
                    startDatePicker(range).fixedSize()
                    Spacer()
                    endDatePicker(range).fixedSize()
                }
                // A small phone has no room for both in one row.
                VStack {
                    startDatePicker(range)
                    endDatePicker(range)
                }
            }
            .datePickerStyle(.compact)
            .font(.subheadline)

            Text("\(filteredCount) BeReals, \(filteredConversationCount) chat photos, \(filteredCommentCount) comments in selected range")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    // "Start Over" clears the dates while this view is still on screen, so they
    // can briefly fall outside `range`. An inverted range would crash.
    private func startDatePicker(_ range: ClosedRange<Date>) -> some View {
        DatePicker("From", selection: $startDate, in: range.lowerBound...max(endDate, range.lowerBound), displayedComponents: .date)
    }

    private func endDatePicker(_ range: ClosedRange<Date>) -> some View {
        DatePicker("To", selection: $endDate, in: min(startDate, range.upperBound)...range.upperBound, displayedComponents: .date)
    }
}

/// A large button for one of the things the loaded data can be turned into.
private struct ActionCard: View {
    let icon: String
    let title: String
    let subtitle: String
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 32))
                    .frame(height: 40)
                    .foregroundStyle(isEnabled ? Color.accentColor : Color.secondary)

                Text(title)
                    .font(.headline)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            // Equal heights side by side, also when one subtitle wraps.
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(20)
            .cardStyle()
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isHovered && isEnabled ? Color.accentColor : Color.cardBorder, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.6)
        .onHover { isHovered = $0 }
    }
}
