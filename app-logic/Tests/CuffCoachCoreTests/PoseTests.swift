import Testing
@testable import CuffCoachCore

// Each test is one small story about what the app should do. No camera needed.

private func sure(_ x: Double = 0.5, _ y: Double = 0.5) -> JointReading {
    JointReading(x: x, yFromBottom: y, confidence: 0.9)
}

private func unsure() -> JointReading {
    JointReading(x: 0.5, yFromBottom: 0.5, confidence: 0.1)
}

@Suite("Is the upper body in view?")
struct UpperBodyTests {
    private func found(_ joints: [BodyJoint: JointReading]) -> Bool {
        PoseFrame(joints: joints, imageAspect: 0.5625).upperBodyFound(minConfidence: 0.3)
    }

    @Test("Both shoulders and both elbows found: no warning, hips not needed")
    func allFourFound() {
        #expect(found([.leftShoulder: sure(), .rightShoulder: sure(), .leftElbow: sure(), .rightElbow: sure()]))
    }

    @Test("One elbow is enough, on either side")
    func oneElbow() {
        #expect(found([.leftShoulder: sure(), .rightShoulder: sure(), .leftElbow: sure(), .rightElbow: unsure()]))
        #expect(found([.leftShoulder: sure(), .rightShoulder: sure(), .rightElbow: sure()]))
    }

    @Test("No elbow: warning")
    func noElbows() {
        #expect(!found([.leftShoulder: sure(), .rightShoulder: sure()]))
    }

    @Test("A shoulder the phone is unsure about counts as not found")
    func unsureShoulder() {
        #expect(!found([.leftShoulder: unsure(), .rightShoulder: sure(), .leftElbow: sure(), .rightElbow: sure()]))
    }

    @Test("Nobody in view: warning")
    func nobody() {
        #expect(!PoseFrame.empty.upperBodyFound(minConfidence: 0.3))
    }

    @Test("Four joints get a dot: shoulders and elbows")
    func fourDots() {
        #expect(BodyJoint.drawn == [.leftShoulder, .rightShoulder, .leftElbow, .rightElbow])
    }
}

@Suite("Where does the dot go on screen?")
struct ViewMappingTests {
    // A 9:16 camera image on a 9:16 screen area: nothing is cropped.
    let aspect = 9.0 / 16.0

    @Test("Center of the image is the center of the screen")
    func center() {
        let p = ViewMapping.point(x: 0.5, yFromBottom: 0.5, imageAspect: aspect, viewWidth: 360, viewHeight: 640)
        #expect(abs(p.x - 180) < 0.001)
        #expect(abs(p.y - 320) < 0.001)
    }

    @Test("High in the image is near the top of the screen")
    func topIsTop() {
        let p = ViewMapping.point(x: 0.5, yFromBottom: 0.9, imageAspect: aspect, viewWidth: 360, viewHeight: 640)
        #expect(abs(p.y - 64) < 0.001)
    }

    @Test("Left stays left unless mirroring is asked for")
    func mirroring() {
        let plain = ViewMapping.point(x: 0.25, yFromBottom: 0.5, imageAspect: aspect, viewWidth: 360, viewHeight: 640)
        let flipped = ViewMapping.point(x: 0.25, yFromBottom: 0.5, imageAspect: aspect, viewWidth: 360, viewHeight: 640, mirrored: true)
        #expect(abs(plain.x - 90) < 0.001)
        #expect(abs(flipped.x - 270) < 0.001)
    }

    @Test("A taller screen crops the image sides, and the dot shifts with the crop")
    func tallScreenCropsSides() {
        // Screen area 360 x 800 is taller than 9:16, so the image is shown 450 wide and 45 hangs off each side.
        let leftEdge = ViewMapping.point(x: 0, yFromBottom: 0.5, imageAspect: aspect, viewWidth: 360, viewHeight: 800)
        let middle = ViewMapping.point(x: 0.5, yFromBottom: 1, imageAspect: aspect, viewWidth: 360, viewHeight: 800)
        #expect(abs(leftEdge.x - (-45)) < 0.001)
        #expect(abs(middle.x - 180) < 0.001)
        #expect(abs(middle.y - 0) < 0.001)
    }

    @Test("A wider screen crops the image top and bottom")
    func wideScreenCropsTopAndBottom() {
        // Screen area 360 x 480: the image is shown 640 tall and 80 hangs off the top and the bottom.
        let top = ViewMapping.point(x: 0.5, yFromBottom: 1, imageAspect: aspect, viewWidth: 360, viewHeight: 480)
        #expect(abs(top.y - (-80)) < 0.001)
    }

    @Test("A zero-size screen does not crash")
    func zeroSize() {
        let p = ViewMapping.point(x: 0.5, yFromBottom: 0.5, imageAspect: aspect, viewWidth: 0, viewHeight: 0)
        #expect(p == ScreenPoint(x: 0, y: 0))
    }
}

@Suite("Where should the phone look for the marker?")
struct ArmBoxTests {
    private func frame(shoulderX: Double, elbowX: Double, shoulderY: Double = 0.6, elbowY: Double = 0.4) -> PoseFrame {
        PoseFrame(joints: [.leftShoulder: sure(shoulderX, shoulderY), .leftElbow: sure(elbowX, elbowY)], imageAspect: 0.5625)
    }

    @Test("The box covers the shoulder, the elbow and some room around them")
    func coversArm() throws {
        let box = try #require(frame(shoulderX: 0.5, elbowX: 0.5).upperArmBoxes(minConfidence: 0.3).first)
        // Arm length 0.2, so 0.12 of room above and below.
        #expect(abs(box.yFromBottom - 0.28) < 0.001)
        #expect(abs(box.height - 0.44) < 0.001)
        #expect(box.x < 0.5 && box.x + box.width > 0.5)
    }

    @Test("At the edge of the picture the box stops at the edge")
    func staysInside() throws {
        let box = try #require(frame(shoulderX: 0.05, elbowX: 0.0).upperArmBoxes(minConfidence: 0.3).first)
        #expect(box.x == 0)
        #expect(box.x + box.width <= 1 && box.yFromBottom >= 0 && box.yFromBottom + box.height <= 1)
    }

    @Test("An arm pointing at the camera still gets a usable box")
    func armTowardCamera() throws {
        let box = try #require(frame(shoulderX: 0.5, elbowX: 0.5, shoulderY: 0.5, elbowY: 0.5).upperArmBoxes(minConfidence: 0.3).first)
        #expect(box.height > 0.09)
    }

    @Test("No elbow, no box: the app falls back to the whole picture")
    func noElbow() {
        let frame = PoseFrame(joints: [.leftShoulder: sure()], imageAspect: 0.5625)
        #expect(frame.upperArmBoxes(minConfidence: 0.3).isEmpty)
    }
}
