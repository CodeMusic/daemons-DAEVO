import Foundation
import Testing
@testable import DaevoCore

@Suite struct PlacesTests {
    /// its own defaults, removed afterwards
    private func with(most: Int = 200, _ body: (inout Places, UserDefaults) -> Void) {
        let suite = "places-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var places = Places(defaults: defaults, most: most)
        body(&places, defaults)
    }

    private func at(_ t: Double) -> Date { Date(timeIntervalSince1970: t) }

    @Test func aPlaceIsKept() {
        with { places, defaults in
            #expect(places.place(of: "a", length: 7200) == 0)
            places.keep("a", at: 600, now: at(1))
            #expect(places.place(of: "a", length: 7200) == 600)
            #expect(Places(defaults: defaults).place(of: "a", length: 7200) == 600)
            places.keep("a", at: 900, now: at(2))
            #expect(places.place(of: "a", length: 7200) == 900)
            #expect(places.place(of: "b", length: 7200) == 0)
        }
    }

    @Test(arguments: [(0.0, 0.0), (59.9, 0), (60, 60), (940, 940), (940.1, 0), (1000, 0), (2000, 0)])
    func theFirstAndLastMinuteStartOver(kept: Double, place: Double) {
        with { places, _ in
            places.keep("a", at: kept, now: at(1))
            #expect(places.place(of: "a", length: 1000) == place)
        }
    }

    /// a place from before short ones were dropped
    @Test(arguments: [0, Double.nan]) func theFirstMinuteStartsOverWhateverTheLength(length: Double) {
        with { places, defaults in
            defaults.set(["a": [59.0, 1], "b": [60.0, 1]], forKey: "places")
            #expect(places.place(of: "a", length: length) == 0)
            #expect(places.place(of: "b", length: length) == 60)
        }
    }

    @Test func aPlaceInTheFirstMinuteIsNotStored() {
        with(most: 1) { places, defaults in
            places.keep("a", at: 600, now: at(1))
            places.keep("b", at: 59.9, now: at(2))
            #expect(places.place(of: "a", length: 7200) == 600)
            #expect((defaults.dictionary(forKey: "places") ?? [:]).count == 1)
        }
    }

    @Test func goingBackToTheStartForgetsThePlace() {
        with { places, defaults in
            places.keep("a", at: 600, now: at(1))
            places.keep("a", at: 20, now: at(2))
            #expect(places.place(of: "a", length: 7200) == 0)
            #expect(defaults.dictionary(forKey: "places")?["a"] == nil)
        }
    }

    @Test(arguments: [0, -1, Double.nan, Double.infinity]) func aLengthThatIsNotKnown(length: Double) {
        with { places, _ in
            places.keep("a", at: 600, now: at(1))
            #expect(places.place(of: "a", length: length) == 600)
        }
    }

    @Test(arguments: [-1, Double.nan, Double.infinity]) func aTimeThatIsNotOneChangesNothing(seconds: Double) {
        with { places, _ in
            places.keep("a", at: 600, now: at(1))
            places.keep("a", at: seconds, now: at(2))
            #expect(places.place(of: "a", length: 7200) == 600)
        }
    }

    @Test func theOldestAreDropped() {
        with(most: 2) { places, _ in
            places.keep("a", at: 100, now: at(1))
            places.keep("b", at: 200, now: at(2))
            // kept again, so no longer the oldest
            places.keep("a", at: 110, now: at(3))
            places.keep("c", at: 300, now: at(4))
            #expect(["a", "b", "c"].map { places.place(of: $0, length: 7200) } == [110, 0, 300])
        }
    }

    @Test func twoHundredByDefault() {
        with { places, _ in
            for i in 0...200 { places.keep("v\(i)", at: 100, now: at(Double(i))) }
            #expect(places.place(of: "v0", length: 7200) == 0)
            #expect(places.place(of: "v1", length: 7200) == 100)
            #expect(places.place(of: "v200", length: 7200) == 100)
        }
    }
}
