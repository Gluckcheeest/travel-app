import Foundation

/// Восход и закат по формуле NOAA. nil: полярный день или ночь.
struct Sun: Equatable {
    var rise: Int
    var set: Int
    /// Начало вечернего золотого часа: солнце ниже 6°.
    var golden: Int
    /// Утренний золотой час кончается, когда солнце выше 6°.
    var goldenEnd: Int
    /// Конец синего часа: солнце 6° под горизонтом.
    var blue: Int
    /// Азимут заката, градусы от севера по часовой стрелке.
    var setAzimuth: Int

    init?(_ c: Coord, day: Date, tz: TimeZone) {
        let cal = DayText.calendar(tz)
        let n = Double(cal.ordinality(of: .day, in: .year, for: day) ?? 1)
        let g = 2 * Double.pi / 365 * (n - 0.5)
        let eq = 229.18 * (0.000075 + 0.001868 * cos(g) - 0.032077 * sin(g) - 0.014615 * cos(2 * g) - 0.040849 * sin(2 * g))
        let d1 = 0.006918 - 0.399912 * cos(g) + 0.070257 * sin(g)
        let d2 = -0.006758 * cos(2 * g) + 0.000907 * sin(2 * g) - 0.002697 * cos(3 * g) + 0.00148 * sin(3 * g)
        let dec = d1 + d2
        let r = Double.pi / 180, lat = c.lat * r
        let noonDate = cal.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day
        let noon = 720 - 4 * c.lon - eq + Double(tz.secondsFromGMT(for: noonDate)) / 60
        func half(_ zenith: Double) -> Double? {
            let x = cos(zenith * r) / (cos(lat) * cos(dec)) - tan(lat) * tan(dec)
            return abs(x) <= 1 ? acos(x) / r * 4 : nil
        }
        guard let h = half(90.833) else { return nil }
        rise = Int((noon - h).rounded())
        set = Int((noon + h).rounded())
        golden = half(84).map { Int((noon + $0).rounded()) } ?? rise
        goldenEnd = half(84).map { Int((noon - $0).rounded()) } ?? set
        blue = half(96).map { Int((noon + $0).rounded()) } ?? set
        let z = 90.833 * r
        let a = acos(max(-1, min(1, (sin(dec) - sin(lat) * cos(z)) / (cos(lat) * sin(z))))) / r
        setAzimuth = Int((360 - a).rounded()) % 360
    }

    static func side(_ azimuth: Int) -> String {
        [L("север"), L("северо-восток"), L("восток"), L("юго-восток"), L("юг"), L("юго-запад"), L("запад"), L("северо-запад")][Int((Double(azimuth) / 45).rounded()) % 8]
    }

    func isDark(_ m: Int) -> Bool { m < rise - 25 || m > set + 35 }
}
