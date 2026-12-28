public struct Finger: Sendable {
    public let id: Int
    public let x, y: Double
    public init(_ id: Int, _ x: Double, _ y: Double) {
        self.id = id
        self.x = x
        self.y = y
    }
}

public enum Sensitivity: Int, CaseIterable, Sendable {
    case light = 8, normal = 10, firm = 14
    public var label: String {
        switch self {
        case .light: "Light"
        case .normal: "Normal"
        case .firm: "Firm"
        }
    }
}

public struct Swipe {
    public enum Phase: String { case ready, tracking, rejected, triggered }
    public private(set) var phase = Phase.ready
    public private(set) var movement: [Finger] = []
    fileprivate private(set) var contactCount = 0
    private var start: [Finger] = []
    private var began = 0.0
    public let sensitivity: Sensitivity
    public init(_ sensitivity: Sensitivity = .normal) { self.sensitivity = sensitivity }

    // Coordinates are fractions of the surface, positive y toward the front.
    // Once a pair breaks or triggers, require a full release before rearming.
    public mutating func update(_ contacts: [Finger], at time: Double) -> Bool {
        if contacts.isEmpty {
            self = Swipe(sensitivity)
            return false
        }
        contactCount = contacts.count
        guard phase == .ready || phase == .tracking else { return false }
        if contacts.count == 1 && phase == .ready { return false }
        guard contacts.count == 2, contacts[0].id != contacts[1].id else {
            phase = .rejected
            return false
        }
        let pair = contacts.sorted { $0.id < $1.id }
        if phase == .ready {
            phase = .tracking
            start = pair
            began = time
        }
        let elapsed = time - began
        guard elapsed >= 0, elapsed <= 0.55, pair.map(\.id) == start.map(\.id) else {
            phase = .rejected
            return false
        }
        movement = zip(pair, start).map { Finger($0.id, $0.x - $1.x, $0.y - $1.y) }
        if movement.contains(where: { $0.y < -0.035 || (abs($0.x) > 0.09 && abs($0.x) > abs($0.y)) }) {
            phase = .rejected
            return false
        }
        let a = movement[0].y, b = movement[1].y
        guard elapsed >= 0.025, min(a,b) + 1e-9 >= Double(sensitivity.rawValue) / 100, min(a,b) >= max(a,b) * 0.5,
              movement.allSatisfy({ $0.y > 1.15 * abs($0.x) }) else { return false }
        phase = .triggered
        return true
    }
}

// The first scroll can arrive before both fingers reach the trigger distance.
// Reserve only a plausible swipe, then follow a confirmed swipe through lift-off.
public struct SwipeScrollFilter {
    private enum State {
        case idle, candidate, triggered, released
    }
    private var state = State.idle
    private var lastTouch = -Double.infinity
    private var lastMomentum = -Double.infinity

    public init() {}

    public mutating func observe(_ swipe: Swipe, at time: Double) {
        // Release once, even if one finger lingers or several empty frames
        // arrive. A fresh one-finger touch immediately owns its own scroll.
        if swipe.contactCount == 0 || (swipe.phase == .triggered && swipe.contactCount != 2) {
            if state == .triggered {
                state = .released
                lastTouch = time
            } else if state != .released {
                state = .idle
            }
            return
        }
        switch swipe.phase {
        case .ready, .rejected:
            state = .idle
        case .tracking:
            lastTouch = time
            let a = swipe.movement[0], b = swipe.movement[1]
            let lead = max(a.y, b.y)
            // Allow a little skew between fingers at the start. Give ordinary
            // scrolling back if one finger rests or the pair moves sideways.
            let aligned = min(a.y, b.y) >= lead * 0.5 - 0.01
                && min(a.y, b.y) >= -0.005
                && abs(a.x) <= a.y + 0.015 && abs(b.x) <= b.y + 0.015
            state = aligned ? .candidate : .idle
        case .triggered:
            state = .triggered
            lastTouch = time
            lastMomentum = -Double.infinity
        }
    }

    // Positive y is physical movement in the configured swipe direction.
    public mutating func suppress(x: Double, y: Double, began: Bool, momentum: Bool,
                                  ended: Bool, at time: Double) -> Bool {
        guard state != .idle else { return false }
        let age = time - lastTouch
        guard age >= 0 else { return false }
        if state == .released {
            if began || (!momentum && age > 0.05) || age > 3 {
                state = .idle
                return false
            }
            if momentum {
                guard age <= 0.15 || time - lastMomentum <= 0.15 else {
                    state = .idle
                    return false
                }
                lastMomentum = time
                if ended { state = .idle }
            }
        } else if age > 0.15 {
            // Fail open if touch updates stop without a release.
            state = .idle
            return false
        }
        if state == .candidate && momentum { return false }
        return y > 0 && y >= abs(x)
    }
}
