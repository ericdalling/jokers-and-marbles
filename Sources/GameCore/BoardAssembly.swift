import Foundation

/// Rigid transform and centered projection envelope in the approved master SVG's units.
public struct BoardAssembly: Decodable, Sendable {
    public let centerX: Double
    public let centerY: Double
    public let halfWidth: Double
    public let halfHeight: Double

    private static let configurations: [String: Self] = {
        guard let url = Bundle.module.url(forResource: "board-assemblies", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let values = try? JSONDecoder().decode([String: Self].self, from: data) else {
            preconditionFailure("Missing canonical board assemblies")
        }
        return values
    }()

    public static func forSeats(_ seats: Int) -> Self? {
        configurations[String(seats)]
    }
}
