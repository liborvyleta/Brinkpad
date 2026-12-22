import Foundation

public enum PadEdge: String, Codable, CaseIterable, Sendable {
    case left, right, top, bottom

    public var isVertical: Bool { self == .left || self == .right }
}

public enum PadCorner: String, Codable, CodingKeyRepresentable, CaseIterable, Sendable {
    case topLeft, topRight, bottomLeft, bottomRight

    /// The side edge and the horizontal edge that meet here.
    public var edges: (side: PadEdge, end: PadEdge) {
        switch self {
        case .topLeft: return (.left, .top)
        case .topRight: return (.right, .top)
        case .bottomLeft: return (.left, .bottom)
        case .bottomRight: return (.right, .bottom)
        }
    }
}

/// A finger on the trackpad, in millimetres from the bottom-left corner.
public struct Touch: Equatable, Sendable {
    public var id: Int
    public var x: Double
    public var y: Double
    /// Longest diameter of the contact in millimetres.
    public var diameter: Double

    public init(id: Int, x: Double, y: Double, diameter: Double = 8) {
        self.id = id
        self.x = x
        self.y = y
        self.diameter = diameter
    }
}

public struct PadSize: Equatable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    /// Distance of a touch from an edge.
    public func inset(of touch: Touch, from edge: PadEdge) -> Double {
        switch edge {
        case .left: return touch.x
        case .right: return width - touch.x
        case .bottom: return touch.y
        case .top: return height - touch.y
        }
    }

    /// The corner a touch is in, if it is within `size` of both of its edges.
    public func corner(of touch: Touch, size: Double) -> PadCorner? {
        PadCorner.allCases.first {
            inset(of: touch, from: $0.edges.side) <= size && inset(of: touch, from: $0.edges.end) <= size
        }
    }

    /// Position along an edge: bottom to top, or left to right.
    public func along(_ touch: Touch, _ edge: PadEdge) -> Double {
        edge.isVertical ? touch.y : touch.x
    }

    public func length(of edge: PadEdge) -> Double {
        edge.isVertical ? height : width
    }
}
