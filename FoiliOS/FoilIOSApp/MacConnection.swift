import Foundation

struct MacConnection: Equatable {
    let name: String
    let model: String
    var phoneName: String?
    var phoneTag: String?
    var activityVersion: Int?
    var identificationRequest: UUID?
    var summary: String { "\(name) · \(model)" }
}
