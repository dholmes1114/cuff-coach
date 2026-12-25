// =============================================================================
// WHAT THIS FILE IS
//   One job: turn "where the joint is in the camera image" into "where to draw
//   the dot on the screen". The camera image fills the screen and is cropped at
//   the sides or top (like a photo zoomed to fill a frame), so the dot has to
//   be shifted by the same crop or it lands beside the joint.
// =============================================================================

/// A spot on the screen, in points from the top-left corner.
public struct ScreenPoint: Sendable, Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public enum ViewMapping {
    /// Where a joint lands on a screen area that the camera image fills edge to edge.
    ///
    /// - Parameters:
    ///   - x: 0 at the left edge of the camera image, 1 at the right.
    ///   - yFromBottom: 0 at the bottom edge of the camera image, 1 at the top.
    ///   - imageAspect: camera image width divided by height.
    ///   - mirrored: flip left and right. Off by default, because the camera step already
    ///     hands over reflected coordinates (so the dots move the way a mirror does).
    public static func point(
        x: Double,
        yFromBottom: Double,
        imageAspect: Double,
        viewWidth: Double,
        viewHeight: Double,
        mirrored: Bool = false
    ) -> ScreenPoint {
        guard imageAspect > 0, viewWidth > 0, viewHeight > 0 else { return ScreenPoint(x: 0, y: 0) }

        // The image is scaled until it covers the whole area, then centered. Whatever hangs over is cropped.
        let shownWidth = max(viewWidth, viewHeight * imageAspect)
        let shownHeight = shownWidth / imageAspect
        let leftEdge = (viewWidth - shownWidth) / 2
        let topEdge = (viewHeight - shownHeight) / 2

        let across = mirrored ? 1 - x : x
        let down = 1 - yFromBottom  // the screen counts down from the top; the camera step counts up from the bottom
        return ScreenPoint(x: leftEdge + across * shownWidth, y: topEdge + down * shownHeight)
    }
}
