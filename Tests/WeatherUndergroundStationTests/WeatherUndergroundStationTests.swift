import XCTest
@testable import WeatherUndergroundStation

final class WeatherUndergroundStationTests: XCTestCase {
    private let answer = Data("""
    {"observations":[{"stationID":"KTEST1","obsTimeUtc":"2026-12-30T03:29:47Z","obsTimeLocal":"2026-12-29 19:29:47",
    "neighborhood":"Test Hill","softwareType":"weewx-5.0.0","country":"US","solarRadiation":null,"lon":-122.4,
    "realtimeFrequency":null,"epoch":1798601387,"lat":37.76,"uv":null,"winddir":207,"humidity":64.0,"qcStatus":1,
    "metric":{"temp":11.9,"heatIndex":11.9,"dewpt":5.3,"windChill":11.9,"windSpeed":11.3,"windGust":45.1,
    "pressure":999.02,"precipRate":6.1,"precipTotal":27.43,"elev":67.1}}]}
    """.utf8)

    func testReadsAnObservationInMetricUnits() throws {
        let reading = try WeatherUndergroundClient.observation(status: 200, body: answer)
        XCTAssertEqual(reading.stationID, "KTEST1")
        XCTAssertEqual(reading.observedAt, Date(timeIntervalSince1970: 1798601387))
        XCTAssertEqual(reading.neighborhood, "Test Hill")
        XCTAssertEqual(reading.temperatureCelsius, 11.9)
        XCTAssertEqual(reading.windSpeedMetersPerSecond!, 11.3 / 3.6, accuracy: 0.001)
        XCTAssertEqual(reading.windGustMetersPerSecond!, 45.1 / 3.6, accuracy: 0.001)
        XCTAssertEqual(reading.windFromDegrees, 207)
        XCTAssertEqual(reading.humidity!, 0.64, accuracy: 0.0001)
        XCTAssertEqual(reading.pressureHectopascals, 999.02)
        XCTAssertEqual(reading.rainRateMillimetersPerHour, 6.1)
        XCTAssertEqual(reading.rainTodayMillimeters, 27.43)
        XCTAssertNil(reading.solarRadiation)
        XCTAssertNil(reading.uvIndex)
    }

    func testNamesEachFailure() {
        func failure(_ status: Int, _ body: String = "") -> WeatherUndergroundError? {
            do {
                _ = try WeatherUndergroundClient.observation(status: status, body: Data(body.utf8))
                return nil
            } catch {
                return error as? WeatherUndergroundError
            }
        }
        XCTAssertEqual(failure(401), .invalidKey)
        XCTAssertEqual(failure(204), .noObservation)
        XCTAssertEqual(failure(429), .tooManyRequests)
        XCTAssertEqual(failure(500), .http(500))
        XCTAssertEqual(failure(200, "not json"), .unreadable)
        XCTAssertEqual(failure(200, #"{"observations":[]}"#), .noObservation)
    }

    func testBuildsTheRequest() {
        let url = WeatherUndergroundClient(apiKey: " abc \n").request(stationID: " ktest1 ").url!
        let items = Dictionary(uniqueKeysWithValues: URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.map { ($0.name, $0.value) })
        XCTAssertEqual(url.host, "api.weather.com")
        XCTAssertEqual(items["stationId"], "KTEST1")
        XCTAssertEqual(items["units"], "m")
        XCTAssertEqual(items["apiKey"], "abc")
        XCTAssertEqual(WeatherUndergroundClient.stationPage("ktest1")?.absoluteString, "https://www.wunderground.com/dashboard/pws/ktest1")
    }

    func testAsksYourOwnServerWithoutAStationOrKey() {
        let client = WeatherUndergroundClient(serverURL: URL(string: "http://weewx.local:8680")!)
        let url = client.request(stationID: "").url!
        XCTAssertEqual(url.host, "weewx.local")
        XCTAssertEqual(url.port, 8680)
        XCTAssertEqual(url.path, "/v2/pws/observations/current")
        let names = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.map(\.name)
        XCTAssertEqual(names, ["format", "units", "numericPrecision"])
    }

    func testSendsYourOwnServerItsKeyWhenThereIsOne() {
        let client = WeatherUndergroundClient(serverURL: URL(string: "https://weather.example/")!, apiKey: " secret ")
        let items = URLComponents(url: client.request(stationID: "").url!, resolvingAgainstBaseURL: false)!.queryItems!
        XCTAssertEqual(items.first { $0.name == "apiKey" }?.value, "secret")
        XCTAssertEqual(client.request(stationID: "").url?.host, "weather.example")
    }

    func testWeatherUndergroundIsStillAskedByDefault() {
        let url = WeatherUndergroundClient(apiKey: "k").request(stationID: "ktest1").url!
        XCTAssertEqual(url.host, "api.weather.com")
        XCTAssertTrue(url.query!.contains("stationId=KTEST1"))
    }
}
