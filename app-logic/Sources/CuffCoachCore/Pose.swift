// =============================================================================
// WHAT THIS FILE IS
//   The numbers the camera step hands to the rest of the app: where each body
//   joint was found in one camera frame, and how sure the phone is about it.
//   Numbers only. No picture is ever kept here.
// =============================================================================

/// The body joints the app asks the phone to find.
public enum BodyJoint: String, CaseIterable, Sendable {
    case leftShoulder, rightShoulder
    case leftElbow, rightElbow
    case neck

    /// The four joints that get a dot on screen. Hips are left out on purpose: with the person sitting,
    /// the phone lost them or put them on the thighs (Dec 17, 2026).
    public static let drawn: [BodyJoint] = [
        .leftShoulder, .rightShoulder, .leftElbow, .rightElbow,
    ]
}

/// One joint in one frame.
public struct JointReading: Sendable, Equatable {
    /// 0 at the left edge of the camera image, 1 at the right edge.
    public var x: Double
    /// 0 at the BOTTOM edge of the camera image, 1 at the top. (Apple's Vision counts up from the bottom.)
    public var yFromBottom: Double
    /// 0 (a guess) to 1 (sure), as reported by the phone.
    public var confidence: Double

    public init(x: Double, yFromBottom: Double, confidence: Double) {
        self.x = x
        self.yFromBottom = yFromBottom
        self.confidence = confidence
    }
}

/// Everything found in one camera frame.
public struct PoseFrame: Sendable, Equatable {
    public var joints: [BodyJoint: JointReading]
    /// Camera image width divided by height (a portrait image is below 1).
    public var imageAspect: Double

    public init(joints: [BodyJoint: JointReading], imageAspect: Double) {
        self.joints = joints
        self.imageAspect = imageAspect
    }

    /// Nothing found yet.
    public static let empty = PoseFrame(joints: [:], imageAspect: 9.0 / 16.0)

    /// The joint, but only if the phone is at least this sure about it.
    public func confident(_ joint: BodyJoint, atLeast minConfidence: Double) -> JointReading? {
        guard let reading = joints[joint], reading.confidence >= minConfidence else { return nil }
        return reading
    }

    /// True when both shoulders and at least one elbow are found. The warning shows when this is false.
    /// One elbow is enough because the far arm is often out of view. The app doesn't know which arm has the cuff.
    public func upperBodyFound(minConfidence: Double) -> Bool {
        func found(_ joint: BodyJoint) -> Bool { confident(joint, atLeast: minConfidence) != nil }
        return found(.leftShoulder) && found(.rightShoulder) && (found(.leftElbow) || found(.rightElbow))
    }
}

/// A part of the camera image to search. Same units as JointReading: 0 to 1, counted from the left and the bottom.
public struct SearchBox: Sendable, Equatable {
    public var x: Double
    public var yFromBottom: Double
    public var width: Double
    public var height: Double
}

extension PoseFrame {
    /// A box around each upper arm the phone is sure about, with room to spare for the cuff and marker.
    /// The marker is small in the full picture. Searching only near the arm finds it far more often.
    public func upperArmBoxes(minConfidence: Double) -> [SearchBox] {
        guard imageAspect > 0 else { return [] }
        let arms: [(BodyJoint, BodyJoint)] = [(.leftShoulder, .leftElbow), (.rightShoulder, .rightElbow)]
        return arms.compactMap { top, bottom in
            guard let shoulder = confident(top, atLeast: minConfidence),
                let elbow = confident(bottom, atLeast: minConfidence)
            else { return nil }
            // Lengths are in image heights, so sideways distances are scaled by the image shape first.
            let across = (shoulder.x - elbow.x) * imageAspect
            let down = shoulder.yFromBottom - elbow.yFromBottom
            let room = max(CoachDefaults.minArmRoom, CoachDefaults.armRoom * (across * across + down * down).squareRoot())
            let left = max(0, min(shoulder.x, elbow.x) - room / imageAspect)
            let right = min(1, max(shoulder.x, elbow.x) + room / imageAspect)
            let low = max(0, min(shoulder.yFromBottom, elbow.yFromBottom) - room)
            let high = min(1, max(shoulder.yFromBottom, elbow.yFromBottom) + room)
            guard right > left, high > low else { return nil }
            return SearchBox(x: left, yFromBottom: low, width: right - left, height: high - low)
        }
    }
}

/// Starting values. Each one is a placeholder until the author sets it from real tries.
public enum CoachDefaults {
    /// How sure the phone must be before a joint counts as found. Placeholder, not a sourced value.
    public static let minJointConfidence = 0.3
    /// Room around the upper arm when looking for the marker, as a share of shoulder-to-elbow length. Placeholder.
    public static let armRoom = 0.6
    /// The least room, as a share of the picture's height, for an arm pointing at the camera. Placeholder.
    public static let minArmRoom = 0.05
    /// The least shoulder width, as a share of the picture's height, for a level number to be given. Placeholder.
    public static let minShoulderWidth = 0.05
    /// The printed marker's side, in centimeters. From the clip design (50 mm). Not yet checked with calipers.
    public static let markerSideCentimeters = 5.0
    /// The least marker side, as a share of the picture's height, for a centimeter number to be given. Placeholder.
    public static let minMarkerSide = 0.01
}
