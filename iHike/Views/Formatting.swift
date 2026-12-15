import Foundation

enum Format {
    /// "12.4 km" (with the decimal separator of the phone's region).
    static func km(_ metres: Double, digits: Int = 1) -> String {
        (metres / 1000).formatted(.number.precision(.fractionLength(digits))) + " km"
    }

    /// "612 m"
    static func m(_ metres: Double) -> String {
        Int(metres.rounded()).formatted() + " m"
    }
}
