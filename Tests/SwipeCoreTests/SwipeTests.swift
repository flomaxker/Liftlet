import Testing
import SwipeCore

private func pair(_ y: Double, _ other: Double? = nil, x: Double = 0) -> [Finger] {
    [Finger(1,0.3+x,0.5+y), Finger(2,0.7+x,0.5+(other ?? y))]
}

@Test func onceUntilReleased() {
    var s = Swipe()
    #expect(s.update([pair(0)[0]], at: 0) == false)
    #expect(s.update(pair(0), at: 0.01) == false)
    #expect(s.update(pair(0.13).reversed(), at: 0.1) == true)
    for i in 1...20 {
        #expect(s.update(pair(0.13 + Double(i)/100), at: 0.1 + Double(i)/100) == false)
    }
    #expect(s.update([pair(0)[1]], at: 0.4) == false)
    #expect(s.update(pair(0.4), at: 0.5) == false)
    #expect(s.update([], at: 0.6) == false)
    #expect(s.update(pair(0), at: 0.7) == false)
    #expect(s.update(pair(0.14,0.16,x:0.03), at: 0.8) == true)
}

@Test func ignoreNonSwipes() {
    for frame in [pair(0.01), pair(0.02,x:0.2), pair(-0.2), pair(0.2,0),
                  pair(0.2,-0.2), pair(0.2)+[Finger(3,0,0)],
                  [pair(0.2)[0], Finger(3,0.7,0.7)], [pair(0.2)[0]]] {
        var s = Swipe()
        #expect(s.update(pair(0), at: 0) == false)
        #expect(s.update(frame, at: 0.1) == false)
        #expect(s.update([], at: 0.2) == false)
    }
}

@Test func interruptedPair() {
    var s = Swipe()
    _ = s.update(pair(0), at: 0)
    _ = s.update(pair(0.05)+[Finger(3,0,0)], at: 0.05)
    #expect(s.update(pair(0.2), at: 0.1) == false)
    #expect(s.phase == .rejected)
}

@Test func disconnectAndTimeout() {
    var s = Swipe()
    _ = s.update(pair(0), at: 0)
    _ = s.update(pair(0.08), at: 0.05)
    s = Swipe()
    #expect(s.update(pair(0.14), at: 0.1) == false)
    #expect(s.update(pair(0.3), at: 1.0) == false)
    #expect(s.phase == .rejected)
}

@Test(arguments: Sensitivity.allCases)
func sensitivityThreshold(_ setting: Sensitivity) {
    var s = Swipe(setting)
    let threshold = Double(setting.rawValue) / 100
    for _ in 0..<2 {
        _ = s.update(pair(0), at: 0)
        #expect(s.update(pair(threshold, threshold - 0.01), at: 0.1) == false)
        #expect(s.update(pair(threshold), at: 0.12) == true)
        #expect(s.update(pair(0.25), at: 0.2) == false)
        _ = s.update([], at: 0.25)
    }
}

@Test func horizontalStartCannotTurnIntoSwipe() {
    var s = Swipe()
    _ = s.update(pair(0), at: 0)
    #expect(s.update(pair(0.01, x: 0.14), at: 0.05) == false)
    #expect(s.update(pair(0.25), at: 0.12) == false)
    #expect(s.phase == .rejected)
}

@Test func restingFingerIsNotAnUpwardSwipe() {
    var s = Swipe(.light)
    _ = s.update(pair(0), at: 0)
    for step in 1...8 {
        #expect(s.update(pair(Double(step) / 20, 0), at: Double(step) / 25) == false)
    }
}

@Test func newContactCannotReplaceLiftedFinger() {
    var s = Swipe()
    _ = s.update(pair(0), at: 0)
    _ = s.update([pair(0.06)[0]], at: 0.05)
    #expect(s.update(pair(0.2), at: 0.09) == false)
    #expect(s.phase == .rejected)
}
