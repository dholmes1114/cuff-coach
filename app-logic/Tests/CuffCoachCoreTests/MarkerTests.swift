import Testing
@testable import CuffCoachCore

private let corners = [ScreenPoint(x: 0.1, y: 0.9), ScreenPoint(x: 0.3, y: 0.9),
                       ScreenPoint(x: 0.3, y: 0.7), ScreenPoint(x: 0.1, y: 0.7)]

@Test func oneVisibleSymbol() {
    #expect(Marker.select([corners]) == .found(corners))
    #expect(Marker.select([]) == .missing)
    #expect(Marker.select([corners, corners]) == .multiple)
}

@Test func pairedVisibility() {
    var trial = Trial()
    trial.record(.found(corners), upperBody: false)
    trial.record(.found(corners), upperBody: true)
    trial.record(.multiple, upperBody: true)
    trial.record(.unavailable, upperBody: true)
    trial.record(.missing, upperBody: true)
    #expect(trial.total == 5)
    #expect(trial.hits == 2)
    #expect(trial.together == 1)
    #expect(trial.errors == 1)
}
