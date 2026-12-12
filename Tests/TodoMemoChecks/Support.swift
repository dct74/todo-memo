import Foundation
var failures = 0

func check(_ name: String, _ condition: Bool, _ detail: @autoclosure () -> String = "") {
    if condition {
        print("ok   \(name)")
    } else {
        failures += 1
        print("FAIL \(name) \(detail())")
    }
}

func finish() {
    if failures == 0 {
        print("\nall checks passed")
    } else {
        print("\n\(failures) check(s) failed")
        exit(1)
    }
}
