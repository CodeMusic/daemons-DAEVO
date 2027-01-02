extension Array {
    /// In order, `n` to a row; the last may be short.
    public func rows(of n: Int) -> [[Element]] {
        stride(from: 0, to: count, by: n).map { Array(self[$0..<Swift.min($0 + n, count)]) }
    }
}
