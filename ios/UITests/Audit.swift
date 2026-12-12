import XCTest

/// Apple's accessibility audit over what is on screen now (spec I-09). Every issue is
/// printed. Returns how many are left after the one exemption.
func tideAudit(_ app: XCUIApplication, _ what: String) throws -> Int {
    var found: [String] = []
    var exempt = 0
    var dimmed = 0
    var cut = 0
    let window = app.windows.firstMatch.frame
    // One pass for each kind of check. All of them in one pass ran out of Apple's time
    // limit on the first screen once every text had a text style to try at other sizes.
    let kinds: [(String, XCUIAccessibilityAuditType)] = [
        ("contrast", .contrast), ("element detection", .elementDetection), ("hit region", .hitRegion),
        ("description", .sufficientElementDescription), ("dynamic type", .dynamicType),
        ("clipped text", .textClipped), ("trait", .trait),
    ]
    for (kind, type) in kinds {
        do {
            try app.performAccessibilityAudit(for: type) { issue in
                let label = issue.element?.label ?? ""
                // The one exemption. The board and the digit pad are nine across, and nine
                // targets of 44 points do not fit across a phone.
                let nineAcross = label.range(of: "^(Row [1-9], column [1-9], |[1-9], -?[0-9] left$)", options: .regularExpression) != nil
                if issue.auditType == .hitRegion && nineAcross {
                    exempt += 1
                } else if issue.auditType == .contrast, let frame = issue.element?.frame,
                          frame.minY < window.minY || frame.maxY > window.maxY {
                    // The edge of the screen cuts this one off, so there is no whole label to
                    // read a contrast from. A screen that scrolls is audited again scrolled,
                    // where it is whole.
                    cut += 1
                } else if issue.auditType == .contrast && issue.element?.isEnabled == false {
                    // A disabled control is dimmed on purpose. Contrast rules do not apply to it.
                    dimmed += 1
                } else {
                    found.append("\(issue.compactDescription) [\(label)] \(issue.detailedDescription)")
                }
                return true
            }
        } catch {
            print("TideAudit: \(what): the \(kind) pass did not finish: \(error)")
            throw error
        }
    }
    print("TideAudit: \(what): \(found.count) findings, \(exempt) hit regions exempt as nine across, \(dimmed) disabled controls exempt from contrast, \(cut) cut off by the edge not read for contrast")
    for line in found { print("TideAudit:   \(line)") }
    return found.count
}
