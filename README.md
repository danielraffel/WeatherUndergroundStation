# WeatherUndergroundStation

A small Swift package that reads the current conditions from a personal weather station on [Weather Underground](https://www.wunderground.com). One request, one value type, no dependencies.

It was written for Solar, an iOS app for home solar systems, which uses a home station's rain, temperature and wind in place of the regional forecast.

## What you need

- A station ID, such as `KXXTOWN123`. It is on the station's Weather Underground page.
- An API key. Weather Underground gives one to station owners under Member Settings > API Keys.

## Install

In Xcode: File > Add Package Dependencies, and enter

```
https://github.com/danielraffel/WeatherUndergroundStation
```

Or in `Package.swift`:

```swift
.package(url: "https://github.com/danielraffel/WeatherUndergroundStation", from: "1.0.0")
```

## Use

```swift
import WeatherUndergroundStation

let client = WeatherUndergroundClient(apiKey: key)
let now = try await client.current(stationID: "KXXTOWN123")

now.temperatureCelsius            // 11.9
now.windSpeedMetersPerSecond      // 3.1
now.windGustMetersPerSecond       // 12.5
now.windFromDegrees               // 207, the bearing it blows from
now.humidity                      // 0.64
now.pressureHectopascals          // 999.0
now.rainRateMillimetersPerHour    // 6.1
now.rainTodayMillimeters          // 27.4
now.observedAt                    // when the station reported
```

Everything is metric. A reading is `nil` when the station has no sensor for it.

Errors are `WeatherUndergroundError`:

| Case | Meaning |
|---|---|
| `invalidKey` | The key was refused. |
| `noObservation` | No such station, or it has reported nothing lately. |
| `tooManyRequests` | The key's limit was reached. |
| `http(Int)` | Any other status. |
| `unreadable` | The answer was not what was expected. |

## Your own weewx server

If you run [weewx](https://weewx.com) with the [weewx-pwsapi](https://github.com/skrul/weewx-pwsapi) extension, it answers in the same format from your own network, with no Weather Underground account:

```swift
let client = WeatherUndergroundClient(serverURL: URL(string: "http://weewx.local:8680")!)
let reading = try await client.current(stationID: "")
```

A weewx server has one station, so the station ID is left empty. Pass `apiKey:` only if you set a key on the server. Plain `http` works for an IP address or a `.local` name; for any other host name over `http`, your app needs an App Transport Security exception.

weewx is separate software under the GNU General Public License v3. None of it is included in this package.

## Things to know

- A key allows about 1,500 requests a day and 30 a minute. Asking every minute or two is plenty: most stations report every few minutes.
- Check `observedAt` before trusting a reading. A station that has gone offline keeps returning its last report for a while.
- Stations are home equipment. A sensor that is unplugged can report the bottom of its scale (1% humidity, for example), so it is worth checking that a value is plausible.
- Keep the key out of source control. On Apple platforms the Keychain is the place for it.

## The request it makes

```
GET https://api.weather.com/v2/pws/observations/current
    ?stationId=<id>&format=json&units=m&numericPrecision=decimal&apiKey=<key>
```

`WeatherUndergroundClient.observation(status:body:)` parses an answer without making a request, which is handy in tests.

## Notes

Weather Underground is a trademark of The Weather Company. This package is not affiliated with or endorsed by it; use of the service is under their terms.

MIT licensed.
