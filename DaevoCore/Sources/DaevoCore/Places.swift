import Foundation

/// Where films were stopped on this TV.
public struct Places {
    private let defaults: UserDefaults
    private let most: Int
    private static let key = "places"

    public init(defaults: UserDefaults, most: Int = 200) { (self.defaults, self.most) = (defaults, most) }

    /// Seconds to start at. A `length` that is not a positive number is taken as unknown.
    public func place(of id: String, length: Double) -> Double {
        guard let at = kept[id]?.first, at >= 60 else { return 0 }
        return length.isFinite && length > 0 && length - at < 60 ? 0 : at
    }

    /// A time in the first minute is not stored, and forgets the place before it: the person went back to the start.
    public mutating func keep(_ id: String, at seconds: Double, now: Date) {
        guard seconds.isFinite, seconds >= 0 else { return }
        var all = kept
        all[id] = seconds < 60 ? nil : [seconds, now.timeIntervalSince1970]
        if all.count > most {
            for old in all.sorted(by: { $0.value.last ?? 0 < $1.value.last ?? 0 }).prefix(all.count - most) {
                all[old.key] = nil
            }
        }
        defaults.set(all, forKey: Self.key)
    }

    /// by video id: the seconds, and when they were kept
    private var kept: [String: [Double]] { defaults.dictionary(forKey: Self.key) as? [String: [Double]] ?? [:] }
}
