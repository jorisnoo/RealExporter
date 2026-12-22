import Foundation
import SwiftUI
import Testing
@testable import RealExporter

struct DataSummaryViewTests {
    @Test(arguments: [0, 1, 365 * 2])
    func yearBoundariesHandleShortAndMultiYearArchives(days: Int) throws {
        let calendar = Calendar.current
        let start = try #require(calendar.date(from: DateComponents(year: 2024, month: 3, day: 1)))
        let end = try #require(calendar.date(byAdding: .day, value: days, to: start))
        let view = DataSummaryView(
            data: TestFixtures.makeBeRealExport(), frames: [], startDate: .constant(start),
            endDate: .constant(end), dateRange: start...end,
            onExportPhotos: {}, onCreateVideo: {}, onStartOver: {}
        )
        let boundaries = view.yearBoundaries(in: start...end)
        #expect(boundaries.map(\.year) == (days < 365 ? [] : [2025, 2026]))
        #expect(boundaries.allSatisfy { $0.position > 0 && $0.position < 1 })
    }

    /// "Start Over" clears the dates before this view goes away, leaving them
    /// outside the range. That used to crash the app.
    @Test(arguments: [-400, 400])
    func datesOutsideRangeDoNotCrash(days: Double) {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let outside = start.addingTimeInterval(days * 86400)
        let view = DataSummaryView(
            data: TestFixtures.makeBeRealExport(), frames: [], startDate: .constant(outside),
            endDate: .constant(outside), dateRange: start...start.addingTimeInterval(86400),
            onExportPhotos: {}, onCreateVideo: {}, onStartOver: {}
        )
        _ = view.body
    }

    /// A year boundary just past the other thumb must not pull this one over it.
    @Test(arguments: [
        (0.505, 0.51, 0.51), // boundary at 0.52 is beyond the limit
        (0.505, 1.0, 0.52),  // snaps when there's room
        (0.3, 1.0, 0.3),
        (-0.2, 1.0, 0.0),
        (1.3, 1.0, 1.0),
    ] as [(CGFloat, CGFloat, CGFloat)])
    func thumbSnapsWithinLimits(dragged: CGFloat, upperLimit: CGFloat, expected: CGFloat) {
        let position = DataSummaryView.thumbPosition(draggedTo: dragged, within: 0...upperLimit, boundaries: [0.52])
        #expect(abs(position - expected) < 0.0001)
    }
}
