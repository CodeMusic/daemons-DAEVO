import Testing
import DaevoCore

@Suite struct RowsTests {
    @Test func rowsAreFilledInOrderAndTheLastMayBeShort() {
        #expect([1, 2, 3, 4, 5].rows(of: 4) == [[1, 2, 3, 4], [5]])
        #expect([1, 2, 3, 4].rows(of: 4) == [[1, 2, 3, 4]])
        #expect([Int]().rows(of: 4).isEmpty)
    }
}
