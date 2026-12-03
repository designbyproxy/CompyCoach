import Foundation

// MARK: - SunTimes
//
// Sunrise and sunset for a place and day, worked out on the Mac from the home coordinates
// (NOAA's low-precision solar equations, good to about a minute). No network, no API.

enum SunTimes {
    struct Day {
        let sunrise: Date
        let sunset: Date
    }

    /// Sunrise and sunset on the calendar day containing `date`, or nil where the sun doesn't
    /// rise or set that day (polar day / night).
    static func day(containing date: Date, latitude: Double, longitude: Double,
                    calendar: Calendar = .current) -> Day? {
        let ymd = calendar.dateComponents([.year, .month, .day], from: date)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        guard let dayStart = utc.date(from: ymd) else { return nil }

        // Whole days from the J2000 epoch (2000-01-01 12:00 UTC) to noon on this calendar date.
        let j2000 = utc.date(from: DateComponents(year: 2000, month: 1, day: 1))!
        let n = (dayStart.timeIntervalSince(j2000) / 86_400).rounded()

        let rad = Double.pi / 180
        let meanSolarTime = n - longitude / 360
        let m = (357.5291 + 0.98560028 * meanSolarTime).truncatingRemainder(dividingBy: 360)
        let center = 1.9148 * sin(m * rad) + 0.0200 * sin(2 * m * rad) + 0.0003 * sin(3 * m * rad)
        let lambda = (m + center + 180 + 102.9372).truncatingRemainder(dividingBy: 360)
        let transit = 2451545.0 + meanSolarTime + 0.0053 * sin(m * rad) - 0.0069 * sin(2 * lambda * rad)

        let sinDecl = sin(lambda * rad) * sin(23.4397 * rad)
        let cosDecl = cos(asin(sinDecl))
        let cosHour = (sin(-0.833 * rad) - sin(latitude * rad) * sinDecl) / (cos(latitude * rad) * cosDecl)
        guard cosHour >= -1, cosHour <= 1 else { return nil }
        let hourAngle = acos(cosHour) / rad

        func fromJulian(_ jd: Double) -> Date {
            Date(timeIntervalSince1970: (jd - 2440587.5) * 86_400)
        }
        return Day(sunrise: fromJulian(transit - hourAngle / 360),
                   sunset: fromJulian(transit + hourAngle / 360))
    }
}
