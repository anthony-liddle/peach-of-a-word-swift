/// The meter's bar as it's drawn: the basket's pink from the left, then the
/// rarer finds' purple, and where both show, a thin gap between them.
///
/// **The gap is fix 12** (vault, `reports/2026-11-25 Accessibility Labels.md`).
/// The pink and the purple read at 1.12:1, one grey in grayscale, so where the
/// score came from was said by colour alone. The gap is the track showing
/// through, which reads at 3:1 or more against both (`AppearanceContrastTests`).
///
/// **It's taken from the wider of the two,** so the narrower keeps every point
/// it earned: the first rarer find can be a few points of purple beside a lot
/// of pink, and a gap from the purple's side would eat it. Where both are under
/// twice the gap, it shrinks to half the wider. Where only one colour shows,
/// there's nothing to divide and no gap: the purple alone starts at the left.
///
/// **It moves nothing:** the coloured end is where it was, at the score's
/// share of the width, and the bar is as tall as it was. Widths are points.
public struct MeterFill: Equatable, Sendable {
    /// The pink runs from 0 to here.
    public let pinkEnd: Double
    /// The purple runs from here to `end`; the gap is `pinkEnd` to here.
    public let purpleStart: Double
    /// Where the colour ends: the score's share of the width.
    public let end: Double

    public var gap: Double { purpleStart - pinkEnd }

    /// The divider's width, at most.
    public static let divider: Double = 2

    public init(setPoints: Int, offPagePoints: Int, reachable: Int, width: Double) {
        let total = max(reachable, setPoints + offPagePoints)
        let unit = total > 0 ? width / Double(total) : 0
        let pink = min(width, Double(setPoints) * unit)
        let purple = min(width - pink, Double(offPagePoints) * unit)
        end = pink + purple
        guard pink > 0, purple > 0 else {
            pinkEnd = pink
            purpleStart = pink
            return
        }
        let gap = min(Self.divider, max(pink, purple) / 2)
        if pink >= purple {
            pinkEnd = pink - gap
            purpleStart = pink
        } else {
            pinkEnd = pink
            purpleStart = pink + gap
        }
    }
}
