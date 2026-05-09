import Foundation

struct LocationPreset: Identifiable, Hashable, Codable {
    let id: String
    var name: String
    var latitude: Double
    var longitude: Double

    static let defaults: [LocationPreset] = [
        .init(id: "nyc", name: "New York City", latitude: 40.7128, longitude: -74.0060),
        .init(id: "la", name: "Los Angeles", latitude: 34.0522, longitude: -118.2437),
        .init(id: "london", name: "London", latitude: 51.5074, longitude: -0.1278),
        .init(id: "paris", name: "Paris", latitude: 48.8566, longitude: 2.3522),
        .init(id: "tokyo", name: "Tokyo", latitude: 35.6762, longitude: 139.6503),
        .init(id: "dubai", name: "Dubai", latitude: 25.2048, longitude: 55.2708),
        .init(id: "sydney", name: "Sydney", latitude: -33.8688, longitude: 151.2093),
        .init(id: "miami", name: "Miami", latitude: 25.7617, longitude: -80.1918),
        .init(id: "vegas", name: "Las Vegas", latitude: 36.1699, longitude: -115.1398),
        .init(id: "sf", name: "San Francisco", latitude: 37.7749, longitude: -122.4194),
        .init(id: "chicago", name: "Chicago", latitude: 41.8781, longitude: -87.6298),
        .init(id: "seattle", name: "Seattle", latitude: 47.6062, longitude: -122.3321)
    ]
}
