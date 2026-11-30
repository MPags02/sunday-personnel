import Foundation
enum FrontStudy {
    static let mode = ProcessInfo.processInfo.environment["FRONT_SAMPLE"] ?? "check"
    static let personnel = mode == "personnel" || mode == "check"
    static let check = mode == "check"
    static let relief = mode != "untouched"
}