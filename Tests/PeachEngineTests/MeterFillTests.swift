import Testing
@testable import PeachEngine

/// The meter's divider at every fill and width (fix 12, vault,
/// `reports/2026-11-25 Accessibility Labels.md`). `MeterDivider` reads the
/// drawn bar at a few fills; this holds the rule the bar is drawn from at all
/// of them: every score from the first find to past a full bar, on boards
/// from a small reachable total to a large one, at bar widths from narrower
/// than an SE at AX5 to wider than a Pro Max at L.
@Suite("the meter's fill")
struct MeterFillTests {
    static let reachables = [12, 45, 130, 260, 420]
    static let widths = Array(stride(from: 60.0, through: 420.0, by: 15.0))

    @Test("the divider sits between the two colours at every fill and width, and moves nothing",
          arguments: reachables)
    func everyFill(_ reachable: Int) {
        var failures = 0
        for width in Self.widths {
            for set in 0...reachable {
                // Past a full bar too: the rarer finds can take the score over
                // what the basket can reach.
                for off in 0...(reachable + 20) {
                    let fill = MeterFill(setPoints: set, offPagePoints: off, reachable: reachable, width: width)
                    let total = max(reachable, set + off)
                    let scale = width / Double(total)
                    let pink = Double(set) * scale, purple = Double(off) * scale
                    var ok = true
                    // In order, inside the bar.
                    ok = ok && 0 <= fill.pinkEnd && fill.pinkEnd <= fill.purpleStart
                        && fill.purpleStart <= fill.end && fill.end <= width + 1e-9
                    // The colour ends where the score says: nothing moves.
                    ok = ok && abs(fill.end - (pink + purple)) < 1e-9
                    // A divider only between two colours, and a thin one.
                    let both = set > 0 && off > 0
                    ok = ok && (fill.gap > 0) == both && fill.gap <= MeterFill.divider + 1e-9
                    if both {
                        // The narrower keeps all of its width, the wider at
                        // least half, and the divider touches both.
                        if pink >= purple {
                            ok = ok && abs((fill.end - fill.purpleStart) - purple) < 1e-9
                                && fill.pinkEnd >= pink / 2 - 1e-9
                        } else {
                            ok = ok && abs(fill.pinkEnd - pink) < 1e-9
                                && (fill.end - fill.purpleStart) >= purple / 2 - 1e-9
                        }
                    } else {
                        ok = ok && abs(fill.pinkEnd - pink) < 1e-9
                    }
                    if !ok {
                        failures += 1
                        if failures <= 5 {
                            Issue.record("set \(set), off \(off) of \(reachable) at \(width)pt: \(fill)")
                        }
                    }
                }
            }
        }
        #expect(failures == 0, "\(failures) fills broke the rule")
    }

    /// The first rarer find beside a lot of basket points: the purple keeps
    /// every point, and the gap comes out of the pink.
    @Test("a first rarer find keeps its whole width beside a lot of pink")
    func firstRareFind() {
        let fill = MeterFill(setPoints: 120, offPagePoints: 4, reachable: 260, width: 300)
        let unit = 300.0 / 260
        #expect(abs((fill.end - fill.purpleStart) - 4 * unit) < 1e-9)
        #expect(abs(fill.gap - MeterFill.divider) < 1e-9)
        #expect(abs(fill.purpleStart - 120 * unit) < 1e-9)
    }
}
