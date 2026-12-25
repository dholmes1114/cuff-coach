import Testing
@testable import CuffCoachCore

@Test func steadyHoldSetsTheMark() throws {
    let mark = try BreastboneMark.make(from: Array(repeating: -14, count: 20)).get()
    #expect(mark.centimeters == -14)
    #expect(mark.offset(ofCuffAt: -20) == -6)  // cuff lower than the breastbone
    #expect(mark.offset(ofCuffAt: -10) == 4)  // cuff higher
}

@Test func aFewJumpyFramesDoNotMoveTheMark() throws {
    let values = Array(repeating: -14.0, count: 18) + [-30, 5]
    #expect(try BreastboneMark.make(from: values).get().centimeters == -14)
}

@Test func tooFewFramesIsNotAMark() {
    #expect(BreastboneMark.make(from: []) == .failure(.notSeen))
    #expect(BreastboneMark.make(from: Array(repeating: -14, count: 14)) == .failure(.notSeen))
}

@Test func aMovingMarkerIsNotAMark() {
    #expect(BreastboneMark.make(from: (0..<20).map { -Double($0) - 1 }) == .failure(.moved))
}

@Test func aMarkAboveTheShouldersIsRefused() {
    #expect(BreastboneMark.make(from: Array(repeating: 3, count: 20)) == .failure(.aboveShoulders))
}
