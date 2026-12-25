/// No payload or image leaves the camera queue.
public enum Marker: Sendable, Equatable {
    case missing, multiple, unavailable
    case found([ScreenPoint])

    public static func select(_ candidates: [[ScreenPoint]]) -> Marker {
        guard candidates.count <= 1 else { return .multiple }
        guard let points = candidates.first, points.count == 4 else { return .missing }
        return .found(points)
    }

    public var detected: Bool {
        if case .found = self { return true }
        return false
    }
}

/// Counts processed frames, and keeps the rough level number (see CuffLevel below) for frames with a marker.
/// No blood pressure and no measured height.
public struct Trial: Sendable {
    public private(set) var total = 0
    public private(set) var hits = 0
    /// Marker and upper body seen in the same frame.
    public private(set) var together = 0
    public private(set) var errors = 0
    /// The level number from each frame that had a marker and both shoulders.
    public private(set) var levels: [Double] = []
    /// How many of those came from one shoulder and the neck point, because the other shoulder was hidden.
    public private(set) var oneShoulderLevels = 0
    /// The rough-centimeter level from each frame that had a marker and a shoulder.
    public private(set) var centimeters: [Double] = []
    public init() {}

    public var levelSummary: LevelSummary? { LevelSummary(levels) }
    public var centimeterSummary: LevelSummary? { LevelSummary(centimeters) }

    public mutating func record(_ marker: Marker, upperBody: Bool, level: Double? = nil, oneShoulder: Bool = false,
        centimeters value: Double? = nil
    ) {
        total += 1
        if marker == .unavailable { errors += 1 }
        guard marker.detected else { return }
        hits += 1
        if upperBody { together += 1 }
        if let level {
            levels.append(level)
            if oneShoulder { oneShoulderLevels += 1 }
        }
        if let value { centimeters.append(value) }
    }
}

// =============================================================================
// WHAT THIS FILE IS
//   A first, rough "how high is the cuff" number, made from the picture alone:
//   how far the cuff marker sits above or below the line between the shoulders.
//   It is an estimate from a flat picture. With the phone low and tilted up, or
//   the arm closer to the camera than the chest, it is only a stand-in for real
//   height. No thresholds and no "at heart level" call are made here yet.
// =============================================================================

public enum CuffLevel {
    /// Where the marker's center sits compared with the shoulder line, in shoulder widths.
    /// Above the shoulder line is positive, below is negative. Nil when it can't be worked out.
    public static func offset(marker: Marker, pose: PoseFrame, minConfidence: Double) -> Double? {
        reading(marker: marker, pose: pose, minConfidence: minConfidence)?.value
    }

    /// The same number, plus how it was made. With both shoulders in view it uses the line between them.
    /// With one shoulder hidden (a raised arm can cover it) it uses the other shoulder and the neck point:
    /// the shoulder width is taken as twice the shoulder-to-neck distance, and the visible shoulder's height
    /// stands in for the shoulder line. That assumes level shoulders, so it is rougher still.
    public static func reading(marker: Marker, pose: PoseFrame, minConfidence: Double) -> (value: Double, oneShoulder: Bool)? {
        guard case let .found(corners) = marker, corners.count == 4, pose.imageAspect > 0 else { return nil }
        let left = pose.confident(.leftShoulder, atLeast: minConfidence)
        let right = pose.confident(.rightShoulder, atLeast: minConfidence)
        // Lengths are in image heights, so the sideways distance is scaled by the image shape first.
        func distance(_ a: JointReading, _ b: JointReading) -> Double {
            let across = (a.x - b.x) * pose.imageAspect
            let up = a.yFromBottom - b.yFromBottom
            return (across * across + up * up).squareRoot()
        }
        let shoulderWidth: Double
        let shoulderHeight: Double
        let oneShoulder: Bool
        if let left, let right {
            shoulderWidth = distance(left, right)
            shoulderHeight = (left.yFromBottom + right.yFromBottom) / 2
            oneShoulder = false
        } else if let shoulder = left ?? right, let neck = pose.confident(.neck, atLeast: minConfidence) {
            shoulderWidth = 2 * distance(shoulder, neck)
            shoulderHeight = shoulder.yFromBottom
            oneShoulder = true
        } else {
            return nil
        }
        guard shoulderWidth > CoachDefaults.minShoulderWidth else { return nil }
        // Marker corners use the same units as the joints: y counts up from the bottom of the picture.
        let markerHeight = corners.map(\.y).reduce(0, +) / 4
        return ((markerHeight - shoulderHeight) / shoulderWidth, oneShoulder)
    }

    /// The same offset in rough centimeters, using the marker itself as the ruler: its printed side is a known
    /// size, so its size in the picture gives a scale that doesn't depend on how wide the shoulders look.
    /// The longest side is used, because a marker turned away from the camera looks narrower than it is.
    /// Still rough: the scale is right at the marker's distance from the camera, not at the chest's.
    public static func centimeters(marker: Marker, pose: PoseFrame, minConfidence: Double) -> Double? {
        guard case let .found(corners) = marker, corners.count == 4, pose.imageAspect > 0 else { return nil }
        let left = pose.confident(.leftShoulder, atLeast: minConfidence)
        let right = pose.confident(.rightShoulder, atLeast: minConfidence)
        let shoulderHeight: Double
        if let left, let right {
            shoulderHeight = (left.yFromBottom + right.yFromBottom) / 2
        } else if let shoulder = left ?? right {
            shoulderHeight = shoulder.yFromBottom
        } else {
            return nil
        }
        let sides = (0..<4).map { index -> Double in
            let a = corners[index], b = corners[(index + 1) % 4]
            let across = (a.x - b.x) * pose.imageAspect
            let up = a.y - b.y
            return (across * across + up * up).squareRoot()
        }
        guard let side = sides.max(), side > CoachDefaults.minMarkerSide else { return nil }
        let markerHeight = corners.map(\.y).reduce(0, +) / 4
        return (markerHeight - shoulderHeight) / side * CoachDefaults.markerSideCentimeters
    }
}

/// The level numbers from one timed run.
public struct LevelSummary: Sendable, Equatable {
    public var median: Double
    public var lowest: Double
    public var highest: Double
    public var count: Int

    /// Nil when there are no numbers.
    public init?(_ values: [Double]) {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        median = sorted.count % 2 == 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
        lowest = sorted[0]
        highest = sorted[sorted.count - 1]
        count = sorted.count
    }
}

// =============================================================================
// The person's own breastbone mark. Like leveling a transducer: hold the marker at
// mid-breastbone once, and the cuff is compared with that height afterward.
// It is a comparison with a held spot, not a finding that the cuff is at heart level.
// =============================================================================

public struct BreastboneMark: Sendable, Equatable {
    /// Where the mark sits against the shoulder line, in rough centimeters. Below is negative.
    public let centimeters: Double

    public enum Problem: Error, Sendable, Equatable {
        case notSeen  // too few frames with the marker and a shoulder
        case moved  // the marker did not hold still
        case aboveShoulders  // a breastbone can't be above the shoulders
    }

    // Starting guesses, not sourced values.
    static let minFrames = 15
    static let steadyWithinCentimeters = 1.5
    static let steadyShare = 0.8

    /// Uses the middle value of the frames, after checking that most of them agree.
    public static func make(from values: [Double]) -> Result<BreastboneMark, Problem> {
        guard values.count >= minFrames, let summary = LevelSummary(values) else { return .failure(.notSeen) }
        let close = values.filter { abs($0 - summary.median) <= steadyWithinCentimeters }.count
        guard Double(close) >= steadyShare * Double(values.count) else { return .failure(.moved) }
        guard summary.median < 0 else { return .failure(.aboveShoulders) }
        return .success(BreastboneMark(centimeters: summary.median))
    }

    /// How far the cuff marker is from the mark, in rough centimeters. Above is positive.
    public func offset(ofCuffAt cuffCentimeters: Double) -> Double { cuffCentimeters - centimeters }
}
