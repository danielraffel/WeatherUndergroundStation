//
//  WeatherUndergroundStation
//
//  The current readings of a personal weather station on Weather Underground.
//  Foundation only.
//
//  The service is The Weather Company's PWS API:
//    GET https://api.weather.com/v2/pws/observations/current
//        ?stationId=<id>&format=json&units=m&numericPrecision=decimal&apiKey=<key>
//

import Foundation

/// What a station measured at one moment, in metric units. A reading the
/// station has no sensor for is nil.
public struct WeatherStationObservation: Codable, Equatable, Sendable {
    public var stationID: String
    public var observedAt: Date
    /// The name the owner gave the station's spot.
    public var neighborhood: String?
    public var latitude: Double?
    public var longitude: Double?
    public var temperatureCelsius: Double?
    public var windSpeedMetersPerSecond: Double?
    public var windGustMetersPerSecond: Double?
    /// Compass bearing the wind blows from.
    public var windFromDegrees: Double?
    /// 0 ... 1
    public var humidity: Double?
    public var pressureHectopascals: Double?
    /// How hard it is raining now, in mm an hour.
    public var rainRateMillimetersPerHour: Double?
    /// Rain since midnight at the station, in mm.
    public var rainTodayMillimeters: Double?
    /// Watts per square metre.
    public var solarRadiation: Double?
    public var uvIndex: Double?
}

public enum WeatherUndergroundError: Error, Equatable, LocalizedError {
    case invalidKey
    /// The service knows no such station, or it has sent nothing lately.
    case noObservation
    case tooManyRequests
    case http(Int)
    case unreadable

    public var errorDescription: String? {
        switch self {
        case .invalidKey: return "Weather Underground did not accept that API key."
        case .noObservation: return "No recent readings from that station. Check the station ID."
        case .tooManyRequests: return "Weather Underground is limiting requests for this key. Try again in a minute."
        case .http(let code): return "Weather Underground answered with an error (\(code))."
        case .unreadable: return "Weather Underground's answer could not be read."
        }
    }
}

public struct WeatherUndergroundClient: Sendable {
    public var apiKey: String
    public var session: URLSession
    /// A server of your own that answers in the same format, such as weewx
    /// with the weewx-pwsapi extension; nil for Weather Underground.
    public var serverURL: URL?

    public init(apiKey: String, session: URLSession = .shared) {
        self.apiKey = apiKey
        self.session = session
    }

    /// Reads from your own server instead of Weather Underground. The key
    /// may be empty when the server has none; it is never sent anywhere else.
    public init(serverURL: URL, apiKey: String = "", session: URLSession = .shared) {
        self.apiKey = apiKey
        self.session = session
        self.serverURL = serverURL
    }

    /// The address asked: the same path on your own server when there is one.
    public func address(of endpoint: URL) -> URL {
        guard let serverURL else { return endpoint }
        // Joined by hand: `appending(path:)` needs a newer system than this package supports.
        var base = serverURL.absoluteString
        while base.hasSuffix("/") { base.removeLast() }
        return URL(string: base + endpoint.path) ?? endpoint
    }

    public static let endpoint = URL(string: "https://api.weather.com/v2/pws/observations/current")!

    /// A station's page on wunderground.com.
    public static func stationPage(_ stationID: String) -> URL? {
        let id = stationID.trimmingCharacters(in: .whitespaces).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""
        return id.isEmpty ? nil : URL(string: "https://www.wunderground.com/dashboard/pws/\(id)")
    }

    public func request(stationID: String) -> URLRequest {
        var parts = URLComponents(url: address(of: Self.endpoint), resolvingAgainstBaseURL: false)!
        let items = [
            URLQueryItem(name: "stationId", value: stationID.trimmingCharacters(in: .whitespaces).uppercased()),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "units", value: "m"),
            URLQueryItem(name: "numericPrecision", value: "decimal"),
            URLQueryItem(name: "apiKey", value: apiKey.trimmingCharacters(in: .whitespacesAndNewlines)),
        ]
        // Your own server has one station and may have no key: what is empty is left out.
        parts.queryItems = items.filter { serverURL == nil || $0.value?.isEmpty == false }
        var request = URLRequest(url: parts.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    /// The station's latest readings.
    public func current(stationID: String) async throws -> WeatherStationObservation {
        let (data, response) = try await session.data(for: request(stationID: stationID))
        return try Self.observation(status: (response as? HTTPURLResponse)?.statusCode ?? 0, body: data)
    }

    /// Reads the service's answer. Separate from the request so it can be tested.
    public static func observation(status: Int, body: Data) throws -> WeatherStationObservation {
        switch status {
        case 200: break
        case 204, 404: throw WeatherUndergroundError.noObservation
        case 401, 403: throw WeatherUndergroundError.invalidKey
        case 429: throw WeatherUndergroundError.tooManyRequests
        default: throw WeatherUndergroundError.http(status)
        }
        guard let answer = try? JSONDecoder().decode(Answer.self, from: body) else { throw WeatherUndergroundError.unreadable }
        guard let raw = answer.observations.first else { throw WeatherUndergroundError.noObservation }
        let metric = raw.metric
        return WeatherStationObservation(
            stationID: raw.stationID,
            observedAt: Date(timeIntervalSince1970: raw.epoch),
            neighborhood: raw.neighborhood,
            latitude: raw.lat,
            longitude: raw.lon,
            temperatureCelsius: metric?.temp,
            // km/h to m/s
            windSpeedMetersPerSecond: metric?.windSpeed.map { $0 / 3.6 },
            windGustMetersPerSecond: metric?.windGust.map { $0 / 3.6 },
            windFromDegrees: raw.winddir,
            humidity: raw.humidity.map { $0 / 100 },
            // millibars are hectopascals
            pressureHectopascals: metric?.pressure,
            rainRateMillimetersPerHour: metric?.precipRate,
            rainTodayMillimeters: metric?.precipTotal,
            solarRadiation: raw.solarRadiation,
            uvIndex: raw.uv
        )
    }

    private struct Answer: Decodable {
        var observations: [Raw]
    }

    private struct Raw: Decodable {
        var stationID: String
        var epoch: Double
        var neighborhood: String?
        var lat: Double?
        var lon: Double?
        var winddir: Double?
        var humidity: Double?
        var solarRadiation: Double?
        var uv: Double?
        var metric: Metric?
    }

    private struct Metric: Decodable {
        var temp: Double?
        var windSpeed: Double?
        var windGust: Double?
        var pressure: Double?
        var precipRate: Double?
        var precipTotal: Double?
    }
}
