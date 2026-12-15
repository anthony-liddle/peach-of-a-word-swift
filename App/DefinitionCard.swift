import PeachEngine
import SwiftUI

/// What a found word says when you tap it.
///
/// **Shaped from the web's quiet register, not from `SourceRevealCard`.**
/// `Reveal.tsx` renders two registers from one component and the difference
/// between them is the whole design: the crown register carries a kicker, a
/// definition section, an etymology section and the celebration around them;
/// the quiet register carries the word, a rule, one paragraph, the way back and
/// the credit. `.reveal--quiet` in the web's stylesheet is explicit about why:
/// "smaller and plainer so the celebration hierarchy holds", and it drops the
/// crown's amber entirely.
///
/// So this is a separate view rather than a mode of the crown card. Reusing
/// `SourceRevealCard` would have meant a peach, a celebration line and a kicker
/// on a card whose job is to answer "what does that mean", and every one of
/// them would have had to be conditioned away. A found word wants a definition
/// and very little else.
///
/// **What is deliberately not carried across from the crown card:** the peach
/// and its landing animation, `Vocabulary.sourceFound`, `Vocabulary.revealKicker`,
/// the section headings, and the etymology. The web's quiet register has none of
/// them either. What is carried is the close button and the sheet behaviour,
/// because those are how this app dismisses a card and a second idiom for one
/// gesture is worse than a shared one.
///
/// **The rule under the word is tinted by category**, which is the one piece of
/// colour the quiet register keeps: `--good` for a set word, `--discovery` for
/// anything off the page. `WordCategory.tint` already holds that mapping for
/// the rarity marks, so the rule and the mark cannot disagree.
///
/// ---
///
/// **Three defects in the corpus are known and are deliberately not worked
/// around here.** They are orchard's to fix, they are unbundled from the
/// sense-ranking work, and a Swift-side patch would hide them from the queue
/// that has to see them:
///
/// - **96** glosses carry spaces around a hyphen. `gin` reads "non - aged" and
///   `ship` reads "water - borne". A regex could close those 96 and would also
///   quietly rewrite any gloss where a spaced hyphen is correct punctuation.
///   (Reported as 92; counted at 96 against orchard v1.5.0.)
/// - `sector` carries an editor's question: "noun. A section. (Can we add an
///   example for this sense?)"
/// - `meal` reads "noun. Correct quotes", which is not a definition of anything
///   and which no pattern finds, because there is nothing wrong with it as a
///   sentence. (Reported without the part-of-speech prefix and with a full
///   stop; neither is in the file.)
///
/// The third is the one that matters for how the coverage figure should be
/// read. Every set word has a ROW on all 626 racks, which is exact and is a
/// presence check; `meal` has a row too.
/// Where a definition card was opened from, which decides where it says it
/// goes back to.
///
/// The card's dismiss button read "Back to the basket" wherever it opened,
/// and from inside a rung list that is false: it returns to the rung list, and
/// the sheet underneath already has a correctly labelled "Back to the basket"
/// of its own. Two identical labels, two destinations, one of them wrong.
///
/// The label is resolved through `Vocabulary` rather than assembled here. A
/// themed string built at a call site is how one escapes the module that owns
/// it, and `AppVocabularyTests` cannot see it when it does: its scanner
/// compares string literals, and `"Back to the \(Vocabulary.container)"` is
/// not the literal `"Back to the basket"`. `RungSheet` had exactly that, and
/// this change removes it.
enum DefinitionOrigin: Equatable {
    /// The found list, which is the board's own list of everything.
    case foundList
    /// One rung's sheet, named as the player sees it.
    case rung(named: String)
    /// A run's result, which the card closes onto: Close, as the run's peach
    /// card says (Antoine, 24 and 25 November).
    case runResult

    var closeLabel: String {
        switch self {
        case .foundList: Vocabulary.revealClose
        case .rung(let name): Vocabulary.closeToRung(name)
        case .runResult: Vocabulary.close
        }
    }
}

/// The definition card as a sheet, and the only place it is constructed.
///
/// **Two paths reach this, and nothing else may build one.** A found-list chip
/// opens a definition, and now so does a word inside a rung sheet. Two call
/// sites constructing `DefinitionCard` themselves is the shape this project
/// keeps finding: they agree on the day they are written and drift the first
/// time one of them is changed, because nothing forces them to agree. So the
/// construction lives here, both paths call this, and
/// `OneDefinitionCardTests` asserts that `DefinitionCard(` appears exactly
/// once in the app's source.
///
/// The detents are part of what is shared. A card that opened at a different
/// height depending on how it was reached would be the same divergence in a
/// quieter form.
struct DefinitionSheet: View {
    let word: String
    let category: WordCategory
    /// The gloss, or nil when the corpus has none for this word.
    var definition: String?
    /// Who wrote the gloss, which decides what the credit line says.
    ///
    /// **Not defaulted, on purpose.** An empty default would compile at every
    /// call site and silently credit Wiktionary for this project's own 38
    /// words, which is the exact false line this parameter exists to remove.
    /// Required, the compiler names any path that forgets it.
    let provenance: GlossProvenance
    /// Where this was opened from, which names the way out.
    var origin: DefinitionOrigin = .foundList
    let onDismiss: () -> Void

    var body: some View {
        DefinitionCard(
            word: word,
            category: category,
            definition: definition,
            provenance: provenance,
            closeLabel: origin.closeLabel,
            onDismiss: onDismiss
        )
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

struct DefinitionCard: View {
    let word: String
    let category: WordCategory
    /// The gloss, or nil when the corpus has none for this word.
    var definition: String?
    /// Who wrote the gloss. See `DefinitionSheet` for why it is required.
    let provenance: GlossProvenance
    /// What the way out says, which depends on where this was opened from.
    /// Resolved by `DefinitionOrigin`, never assembled here.
    var closeLabel: String = Vocabulary.revealClose
    let onDismiss: () -> Void

    /// The line for a word with no gloss.
    ///
    /// **Carried verbatim from the web and kept out of `Copy.swift`, which is
    /// the opposite of where it was expected to live.** The brief asked for
    /// "the app's own themed equivalent from `Copy.swift`"; there is none, and
    /// the reason there is none is that the web does not theme this string
    /// either. It is a module constant in `Reveal.tsx`, absent from
    /// `themeCopy.ts`, rendered identically under letterpress and cute.
    ///
    /// `Copy.swift` states the same rule for itself: "Strings carrying no
    /// metaphor stay out, deliberately, exactly as the web leaves out SHUFFLE,
    /// CLEAR and the rejection messages." This sentence carries no metaphor. No
    /// basket, no peach, nothing that changes if the theme changes. Putting it
    /// there would have meant editing the comment that justifies the file's
    /// existence in order to file one string against its stated rule.
    ///
    /// **It reads as honest rather than broken, which is the point of the
    /// second sentence.** The first half says the app has nothing; the second
    /// half says the player was still right. Same reasoning as the disabled
    /// tile's refusal: a no is allowed to be a no, and it is not allowed to
    /// imply the player made a mistake.
    private static let noDefinition =
        "No definition on hand for this one. It still counts."

    var body: some View {
        ZStack {
            Cute.pageBackground.ignoresSafeArea()
            // The flag's words, read whole or not under `-exposeWordBreaks 1`:
            // the card is a sheet, which can take the board's readout out of
            // XCUITest's reach. Held at the default size: at AX5 it would
            // stand over the flag it reads, and XCUITest won't reach what's
            // under it.
            #if DEBUG
            WordBreakReport()
                .dynamicTypeSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            #endif

            // Scrollable for the same reason the crown card is: a sheet detent
            // is a fixed height, and at accessibility text sizes one long gloss
            // is taller than it. Without this the stack compresses and the
            // definition truncates, which on a card whose only job is the
            // definition is the whole card failing.
            //
            // **The way out is pinned beneath the scroll, not at its foot.** It
            // sat at the foot until 2026-09-23, and at AX5 on an iPhone SE that
            // put it below the edge at rest on every day of a 31-day sweep: at
            // best 77pt of a 115pt button on the shortest gloss, more than a
            // screen away on the longest. The card could still be left by dragging it down,
            // which the sheet never suppressed, but the one exit that says what
            // it does was the one a player could not see. `CardWayOut` is the
            // crown card's bar, shared, so both ways out are one construction.
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 0) {
                        // Lowercase, as `.reveal__word` sets it. The corpus keys
                        // are lowercase already; this is belt and braces against a
                        // future caller passing something else.
                        Text(word.lowercased())
                            .font(CuteFont.display(26, relativeTo: .title2))
                            .foregroundStyle(Cute.ink)
                            // The card's word, as its heading (fix 15).
                            .accessibilityAddTraits(.isHeader)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)

                        // `.reveal__sep`: 3rem by 2px, centred, tinted by category.
                        Capsule()
                            .fill(category.tint)
                            .frame(width: 48, height: 2)
                            .padding(.vertical, 16)

                        Text(definition ?? Self.noDefinition)
                            // Identified, so a UI test can ask this element what it
                            // says instead of enumerating every static text on the
                            // screen looking for prose. That enumeration is not
                            // merely inelegant: `allElementsBoundByIndex` over the
                            // whole tree walks a seeded board's several hundred
                            // chips per call, and the test that did it took
                            // **1120 seconds** against 8 for its siblings. Same
                            // idiom as `FoundSummaryCount`, and for the same
                            // reason: name the element, do not go looking for it.
                            .accessibilityIdentifier("DefinitionProse")
                            .font(CuteFont.body(15, relativeTo: .subheadline))
                            .foregroundStyle(Cute.ink)
                            // The miss line is dimmed rather than restyled, which
                            // is the web's `.reveal__def--none { opacity: 0.85 }`.
                            // Dimming says "there is nothing here" without making
                            // the sentence look like an error.
                            .opacity(definition == nil ? 0.85 : 1)
                            .multilineTextAlignment(.leading)
                            // Left-aligned inside a centred card, as the crown
                            // card's sections are, and for the same reason: this is
                            // a paragraph rather than an announcement, and centred
                            // prose is hard to read past two lines.
                            .frame(maxWidth: .infinity, alignment: .leading)
                            // Without this the text takes one line inside the
                            // sheet's fixed-height detent and truncates.
                            .fixedSize(horizontal: false, vertical: true)

                        // **Gated on there being content to credit, where the web
                        // prints it either way.** That divergence is taken from
                        // this app's own precedent rather than invented: the crown
                        // card gates the same line on `entry != nil`, and
                        // `Data/ATTRIBUTION.md` records the argument, that
                        // crediting a source that was not used would be worse than
                        // saying nothing. On a miss no Wiktionary text is on
                        // screen, so there is nothing owed and nothing claimed.
                        if definition != nil {
                            // **Whose gloss this is, per word.** This card never
                            // shows an etymology, so it credits a definition and
                            // only a definition. For the 38 words written for
                            // this game that is "Written for this game." with no
                            // licence: our own words cannot carry someone else's
                            // terms, and appending CC BY-SA to them would be a
                            // worse claim than the line this replaces.
                            Text(provenance.credit(
                                for: word,
                                includingEtymology: false
                            ))
                                .font(CuteFont.body(11, relativeTo: .caption2))
                                .foregroundStyle(Cute.inkFaint)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("DefinitionCredit")
                                .padding(.top, 16)
                        }

                        // The flag, at the foot of the scroll, never in the
                        // pinned way out: it's there for a word that's wrong,
                        // not something every card asks of a player.
                        FlagControl(word: word.lowercased(),
                                    card: definition != nil ? .definition : .noDefinition,
                                    grade: category.flagGrade)
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 32)
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)

                CardWayOut(label: closeLabel, onDismiss: onDismiss)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

#Preview("Definition, set word") {
    Color.clear.sheet(isPresented: .constant(true)) {
        DefinitionCard(
            word: "resident",
            category: .set,
            definition: "noun. A person who lives somewhere permanently or on "
                + "a long-term basis.",
            provenance: GlossProvenance(projectWords: [])
        ) {}
        .presentationDetents([.medium, .large])
    }
}

#Preview("Definition, mythic") {
    Color.clear.sheet(isPresented: .constant(true)) {
        DefinitionCard(
            word: "sentried",
            category: .mythic,
            definition: "verb. simple past and past participle of sentry",
            provenance: GlossProvenance(projectWords: [])
        ) {}
        .presentationDetents([.medium, .large])
    }
}

/// The miss, which is reachable in normal play: rare coverage is about 72
/// percent rack-weighted.
#Preview("Definition, none on hand") {
    Color.clear.sheet(isPresented: .constant(true)) {
        DefinitionCard(
            word: "eir",
            category: .rare,
            provenance: GlossProvenance(projectWords: [])
        ) {}
            .presentationDetents([.medium])
    }
}

/// A gloss this project wrote, which carries no third-party licence.
///
/// `tulpa` is one of the 38, and the newest: promoted by hand at orchard
/// v1.7.0, so it is in neither ENABLE nor SCOWL either. Its card is the one
/// that would read "Definition from Wiktionary, CC BY-SA 4.0." over text
/// Wiktionary did not write.
#Preview("Definition, written for this game") {
    Color.clear.sheet(isPresented: .constant(true)) {
        DefinitionCard(
            word: "tulpa",
            category: .rare,
            definition: "noun. A being or object brought into existence by "
                + "concentrated imagination, as in Tibetan mysticism.",
            provenance: GlossProvenance(projectWords: ["tulpa"])
        ) {}
        .presentationDetents([.medium, .large])
    }
}
