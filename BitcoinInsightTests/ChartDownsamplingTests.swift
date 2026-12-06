//
//  ChartDownsamplingTests.swift
//  BitcoinInsightTests
//

import Foundation
import Testing
@testable import BitcoinWidgets

struct ChartDownsamplingTests {

    private func series(_ values: [Double]) -> [ScrubPoint] {
        values.enumerated().map { ScrubPoint(id: $0.offset, date: Date(timeIntervalSince1970: Double($0.offset)), value: $0.element) }
    }

    @Test func returnsShortSeriesUnchanged() {
        let points = series([1, 2, 3])
        #expect(ChartDownsampling.lttb(points, target: 10) == points)
    }

    @Test func keepsEndpointsAndTargetSize() {
        let points = series((0..<1_000).map { sin(Double($0) / 50) })
        let sampled = ChartDownsampling.lttb(points, target: 100)
        #expect(sampled.count == 100)
        #expect(sampled.first == points.first)
        #expect(sampled.last == points.last)
        #expect(zip(sampled, sampled.dropFirst()).allSatisfy { $0.date < $1.date })
    }

    @Test func keepsASingleSpike() {
        var values = Array(repeating: 1.0, count: 1_000)
        values[437] = 50
        let sampled = ChartDownsampling.lttb(series(values), target: 50)
        #expect(sampled.contains { $0.value == 50 })
    }
}
