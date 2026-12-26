import Foundation

/// Кому на карте хватает места: номеру, точке или никому. Расстояния в километрах, их даёт текущий масштаб.
enum Spread {
    enum Look { case number, dot, none }
    /// Номер занимает круг 25 pt с обводкой, точка 10 pt. Промежутки взяты с запасом, чтобы края не касались.
    static func looks(_ all: [Coord], kmPerPoint k: Double) -> [Look] {
        var r = [Look](repeating: .none, count: all.count), numbers: [Coord] = [], dots: [Coord] = []
        func free(_ c: Coord, _ from: [Coord], _ gap: Double) -> Bool { !from.contains { Planner.distance($0, c) < gap * k } }
        for (i, c) in all.enumerated() where free(c, numbers, 30) { numbers.append(c); r[i] = .number }
        for (i, c) in all.enumerated() where r[i] == .none && free(c, numbers, 21) && free(c, dots, 14) { dots.append(c); r[i] = .dot }
        return r
    }
}
