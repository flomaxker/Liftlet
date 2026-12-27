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
