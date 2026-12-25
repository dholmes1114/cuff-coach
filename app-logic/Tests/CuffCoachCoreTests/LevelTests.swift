import Testing
@testable import CuffCoachCore

/// A square marker centered at this height (y counts up from the bottom of the picture).
private func marker(centerY: Double) -> Marker {
    .found([ScreenPoint(x: 0.2, y: centerY + 0.02), ScreenPoint(x: 0.24, y: centerY + 0.02),
            ScreenPoint(x: 0.24, y: centerY - 0.02), ScreenPoint(x: 0.2, y: centerY - 0.02)])
}

/// Shoulders level at height 0.6. In a square picture they are 0.4 apart.
private func shoulders(aspect: Double = 1, rightConfidence: Double = 0.9) -> PoseFrame {
    PoseFrame(joints: [
        .leftShoulder: JointReading(x: 0.7, yFromBottom: 0.6, confidence: 0.9),
        .rightShoulder: JointReading(x: 0.3, yFromBottom: 0.6, confidence: rightConfidence),
    ], imageAspect: aspect)
}

@Test func markerAboveTheShoulderLineIsPositive() throws {
    let offset = try #require(CuffLevel.offset(marker: marker(centerY: 0.8), pose: shoulders(), minConfidence: 0.3))
    #expect(abs(offset - 0.5) < 1e-9)
}

@Test func markerBelowTheShoulderLineIsNegative() throws {
    let offset = try #require(CuffLevel.offset(marker: marker(centerY: 0.4), pose: shoulders(), minConfidence: 0.3))
    #expect(abs(offset + 0.5) < 1e-9)
}

@Test func shoulderWidthUsesTheImageShape() throws {
    // In a picture half as wide as it is tall, the same shoulders are 0.2 image heights apart.
    let offset = try #require(
        CuffLevel.offset(marker: marker(centerY: 0.4), pose: shoulders(aspect: 0.5), minConfidence: 0.3))
    #expect(abs(offset + 1.0) < 1e-9)
}

@Test func noLevelWithoutBothShouldersOrAMarker() {
    #expect(CuffLevel.offset(marker: marker(centerY: 0.4), pose: shoulders(rightConfidence: 0.1), minConfidence: 0.3) == nil)
    #expect(CuffLevel.offset(marker: .missing, pose: shoulders(), minConfidence: 0.3) == nil)
    #expect(CuffLevel.offset(marker: .multiple, pose: shoulders(), minConfidence: 0.3) == nil)
}

@Test func runKeepsLevelOnlyForFramesWithAMarker() throws {
    var trial = Trial()
    trial.record(marker(centerY: 0.4), upperBody: true, level: -0.5)
    trial.record(marker(centerY: 0.4), upperBody: true, level: -0.3)
    trial.record(marker(centerY: 0.4), upperBody: true, level: -0.1)
    trial.record(marker(centerY: 0.4), upperBody: true, level: nil)
    trial.record(.missing, upperBody: true, level: 9)
    let summary = try #require(trial.levelSummary)
    #expect(summary.count == 3)
    #expect(abs(summary.median + 0.3) < 1e-9)
    #expect(summary.lowest == -0.5)
    #expect(summary.highest == -0.1)
    #expect(Trial().levelSummary == nil)
}

@Test func medianOfAnEvenCount() throws {
    let summary = try #require(LevelSummary([0.4, 0.1, 0.2, 0.3]))
    #expect(abs(summary.median - 0.25) < 1e-9)
}

/// One shoulder hidden: the left shoulder and the neck point (halfway to where the right shoulder would be).
private func oneShoulderAndNeck(neckConfidence: Double = 0.9) -> PoseFrame {
    PoseFrame(joints: [
        .leftShoulder: JointReading(x: 0.7, yFromBottom: 0.6, confidence: 0.9),
        .rightShoulder: JointReading(x: 0.3, yFromBottom: 0.6, confidence: 0.1),
        .neck: JointReading(x: 0.5, yFromBottom: 0.6, confidence: neckConfidence),
    ], imageAspect: 1)
}

@Test func oneShoulderAndTheNeckGiveTheSameNumber() throws {
    let reading = try #require(CuffLevel.reading(marker: marker(centerY: 0.8), pose: oneShoulderAndNeck(), minConfidence: 0.3))
    #expect(abs(reading.value - 0.5) < 1e-9)
    #expect(reading.oneShoulder)
    let both = try #require(CuffLevel.reading(marker: marker(centerY: 0.8), pose: shoulders(), minConfidence: 0.3))
    #expect(!both.oneShoulder)
}

@Test func noLevelFromOneShoulderWithoutTheNeck() {
    #expect(CuffLevel.reading(marker: marker(centerY: 0.8), pose: oneShoulderAndNeck(neckConfidence: 0.1), minConfidence: 0.3) == nil)
}

@Test func runCountsOneShoulderFrames() {
    var trial = Trial()
    trial.record(marker(centerY: 0.4), upperBody: false, level: -0.5, oneShoulder: true)
    trial.record(marker(centerY: 0.4), upperBody: false, level: -0.5)
    #expect(trial.oneShoulderLevels == 1)
    #expect(trial.levels.count == 2)
}

@Test func markerAsRulerGivesRoughCentimeters() throws {
    // The test marker is 0.04 on a side and stands for 5 cm. Its center is 0.2 below the shoulders: 25 cm.
    let below = try #require(CuffLevel.centimeters(marker: marker(centerY: 0.4), pose: shoulders(), minConfidence: 0.3))
    #expect(abs(below + 25) < 1e-6)
    let above = try #require(CuffLevel.centimeters(marker: marker(centerY: 0.8), pose: shoulders(), minConfidence: 0.3))
    #expect(abs(above - 25) < 1e-6)
}

@Test func centimetersDoNotDependOnShoulderWidth() throws {
    var narrow = shoulders()
    narrow.joints[.rightShoulder] = JointReading(x: 0.6, yFromBottom: 0.6, confidence: 0.9)
    let value = try #require(CuffLevel.centimeters(marker: marker(centerY: 0.4), pose: narrow, minConfidence: 0.3))
    #expect(abs(value + 25) < 1e-6)
}

@Test func centimetersUseTheLongestSideOfATurnedMarker() throws {
    // Turned away: half as wide, same height. The tall side still measures 5 cm.
    let turned = Marker.found([ScreenPoint(x: 0.2, y: 0.42), ScreenPoint(x: 0.22, y: 0.42),
                               ScreenPoint(x: 0.22, y: 0.38), ScreenPoint(x: 0.2, y: 0.38)])
    let value = try #require(CuffLevel.centimeters(marker: turned, pose: shoulders(), minConfidence: 0.3))
    #expect(abs(value + 25) < 1e-6)
}

@Test func noCentimetersWithoutAShoulderOrAMarker() {
    #expect(CuffLevel.centimeters(marker: marker(centerY: 0.4), pose: .empty, minConfidence: 0.3) == nil)
    #expect(CuffLevel.centimeters(marker: .missing, pose: shoulders(), minConfidence: 0.3) == nil)
}

@Test func runKeepsCentimeters() throws {
    var trial = Trial()
    trial.record(marker(centerY: 0.4), upperBody: true, level: -0.5, centimeters: -25)
    trial.record(.missing, upperBody: true, centimeters: 3)
    #expect(try #require(trial.centimeterSummary).count == 1)
}
