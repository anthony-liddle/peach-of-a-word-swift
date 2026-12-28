import Foundation
import PeachEngine

/// The cute theme's vocabulary, in one place.
///
/// Ported from the web's `src/ui/themeCopy.ts`, and the reason it exists is the
/// same. The web keeps every skinned string in one module because a literal
/// spelled out in a component renders identically under both themes and no
/// per-theme test can catch it. This app ships one theme, so the failure mode is
/// different but not smaller: a string written straight into a view is a string
/// nobody compares against the theme, and four of them drifted into
/// placeholder-generic without anyone deciding to.
///
/// **The basket is the point.** Four strings were wrong in the same way and the
/// common thread was a noun that had never been carried over at all. Fixing the
/// four would have fixed four; putting the noun here fixes the class, because
/// the fifth string now has somewhere to come from. The web says the same thing
/// at `themeCopy.ts:100` and for the same reason: changing basket to crate is
/// one line, and it has to be the same word in every place at once.
///
/// Strings carrying no metaphor stay out, deliberately, exactly as the web
/// leaves out SHUFFLE, CLEAR and the rejection messages. Skinning those would
/// double the surface to maintain for nothing.
enum Vocabulary {

    // MARK: - The container noun

    /// What words are picked into.
    ///
    /// Six strings below are built from this, so swapping it for "crate" is
    /// this line. Basket reads hand-picked; crate reads like a harvest haul.
    /// Whichever it is, it has to be the same word everywhere, which is why
    /// none of the strings below spell it out.
    static let container = "basket"

    /// Sentence-case form, for where the noun starts a phrase.
    static var containerCapitalized: String {
        container.prefix(1).uppercased() + container.dropFirst()
    }

    /// The two halves of the score, as the share's points line names them.
    ///
    /// Mirrors the web's `onPageLabel` and `offPageLabel`, which label the same
    /// two colours under its meter. Capitalised here as they are there, and
    /// lowercased by the share where they sit inside a sentence, so the two
    /// repos keep one pair of words rather than two.
    ///
    /// "Wild" is the web's word for words growing outside the cultivated set,
    /// and is the least literal substitution in the cute vocabulary.
    static let onPageLabel = containerCapitalized
    static let offPageLabel = "Wild"

    // MARK: - The strings

    /// Under the masthead, and on the splash: what you do here.
    static let mastheadSubline = "Pick the peaches"

    /// Held on screen while the word lists load, before the board exists. The
    /// subline in the continuous present: the app is doing the thing it is
    /// about to invite you to do.
    static let loadingLine = "Picking the peaches."

    /// The submit control. Uppercased by the view, so it is sentence case here.
    static let submitWord = "Pick word"

    /// The composing well before a letter is picked.
    static let inputPlaceholder = "Pick letters to make a word"

    /// The well's refusal of a word the list doesn't have, naming it, on the
    /// board and in Peach rush (Antoine, 14 December): "yartiler: not in the
    /// word list." It says which word was refused without saying it isn't a
    /// word, since some refused words are words the list leaves out. Shown and
    /// said the same. It was "Not in the word list." until then.
    static func notInList(_ word: String) -> String { "\(word): not in the word list." }

    /// The found list with nothing in it yet.
    ///
    /// **The metaphor inverts, and this is not a translation error.** The web's
    /// letterpress skin says "No words set yet. The case is full", because type
    /// not yet set is still sitting in its compartments. Fruit runs the other
    /// way: it leaves the tree and goes into the basket, so an empty basket is
    /// the state a full case describes. The web documents this at
    /// `themeCopy.ts:185` and calls it mirrored rather than translated.
    static let emptyFoundList = "No words picked yet. The \(container) is empty."

    // MARK: - How the words work

    /// The explainer's title, and Settings' row that opens it. Sentence case,
    /// matching the app's other headings. The web's dialog title is title case
    /// while its own trigger is sentence case, which is an inconsistency there
    /// rather than a style to carry over.
    static let explainerTitle = "How the words work"

    // MARK: - Privacy

    /// Settings' row for the privacy policy. It was also the colophon link's
    /// spoken name, until the colophon kept only the dedication.
    static let privacyLinkSpoken = "Privacy policy"

    /// The explainer body, ported from the web's `HowItWorks.tsx`.
    ///
    /// **Substituted rather than copied, and the noun is the reason.** The web's
    /// body is not themed at all: there is no `themeCopy.ts` entry for it, and
    /// it says "the day's set" and "outside the set" in both themes. This app
    /// never says set to a player. Its word for that collection is the
    /// `container` above, so the paragraphs are built from it and the
    /// substitution is one value rather than a dozen edits, which is why the
    /// noun lives in this file at all.
    ///
    /// Nothing else is reworded. The rung names carry over untouched, since
    /// Uncommon, Rare and Mythic are shared vocabulary.
    ///
    /// **The number is 427,000 and the web's 430,000 is wrong.** Both surfaces
    /// ship `boundary: 426900` in `meta.json`. Hardcoded rather than read from
    /// that file: an approximate number that is right beats a live number that
    /// couples a sentence of prose to a data file, and this sentence only ever
    /// wanted a sense of scale.
    ///
    /// The claims here are load-bearing and are asserted by
    /// `ExplainerClaimsTests`. The web pins the same ones in
    /// `HowItWorks.test.tsx`, on the model rather than the wording.
    static let explainerParagraphs: [String] = [
        "Every puzzle is built from two word lists doing different jobs.",

        "ENABLE and SCOWL, with a patch list kept by hand, decide what counts "
        + "as a word: about 427,000 of them. Almost any real word you spell counts.",

        "SCOWL also sorts those words into bands by how common they are, from "
        + "everyday to obscure. The common band makes up the \(container), "
        + "and the bands past it decide how rare everything else is.",

        "Each board's eight letters come from a common eight-letter word, chosen "
        + "and checked ahead of time. A daily board is the same for everyone.",

        "The goal is a ladder of named ranks, climbed by points. Every word "
        + "moves you up, and rarer words move you further. Above the ladder is a "
        + "full \(container): every common word the letters can spell. Filling "
        + "the \(container) is rare, and never required.",

        "Words you find beyond the \(container) are graded by how far past "
        + "common they sit: Uncommon, then Rare, then Mythic, the deeper into "
        + "the dictionary you go. They all score.",

        "A word you use every week can still land outside the \(container). "
        + "Common here is a line drawn through a word list, and a word list "
        + "doesn't always match one's vocabulary. You still found a real word. "
        + "It just missed the cut.",
    ]

    /// The two lists the explainer names, and where to read about them.
    ///
    /// **These links carry no licence obligation.** The attribution is already
    /// discharged twice over: Licences credits ENABLE and SCOWL on screen, over
    /// SCOWL's notice, and `Data/ATTRIBUTION.md` ships inside the bundle
    /// carrying the notices.
    /// These are here because they are interesting. Keeping that straight
    /// matters, because an explainer that quietly becomes a second attribution
    /// surface is one that can drift from the first without anyone noticing.
    static let explainerLinks: [(name: String, url: String)] = [
        ("ENABLE",
         "https://www.bananagrammer.com/2013/12/the-amazing-enable-word-list-project.html"),
        // Classic SCOWL (v1), not its renamed successor ESDB. The homepage now
        // leads with ESDB, but this game uses v1: Mythic is defined as valid in
        // ENABLE and beyond SCOWL size 95, and ESDB dropped the size 95 level.
        // Same link and the same reason as the web's.
        ("SCOWL", "https://wordlist.aspell.net/scowl_v1-readme/"),
    ]

    /// The legend's caption and the one label in it that carries the metaphor.
    ///
    /// The rung names are shared vocabulary, and the word has one name on both
    /// surfaces, the peach of a word; only the set's own name is themed, which
    /// is why this is the single string here rather than five.
    static let legendCaption = "Key"
    static let keyInContainer = "in the \(container)"
    static let keySourceWord = "the peach of a word"

    /// The found list's heading, mirroring the web's `glossaryTitle`.
    ///
    /// The app had no heading at all, which is one of the three ways Bea
    /// noticed the list not matching the web. Built from `container` like the
    /// rest, so the noun stays swappable in one place.
    static let glossaryTitle = "The \(container)"

    /// The kicker above the word on the source-word reveal card.
    static let revealKicker = "The peach every word grew from"

    /// The way back to the board, from a card the board presented.
    static let revealClose = "Back to the \(container)"

    /// The way back to a rung's list, from a definition opened inside it.
    ///
    /// **Named rather than generic.** A bare "Back" is the obvious fix and it
    /// is system language in a game that deliberately does not speak it.
    /// Naming the rung is both truthful and in voice.
    ///
    /// The rung names are shared vocabulary rather than cute inventions, so
    /// they are passed in rather than listed again here; `FoundSummary` owns
    /// the list of them.
    static func closeToRung(_ name: String) -> String { "Back to \(name)" }

    /// The three rarities' names, in ladder order, as the found list's rungs
    /// show them (`FoundSummary.rungs`). Here rather than read off that view,
    /// so this file builds in the unit bundle, which has no views.
    static let rarityNames = ["Uncommon", "Rare", "Mythic"]

    // MARK: - Voice Control

    /// A second name for Voice Control, said as "Tap Basket", for a control
    /// whose name has "to" in it, and for Pick the peaches.
    ///
    /// **Voice Control won't take "to" in a command.** On Antoine's phone on
    /// 12 December 2026 (Peach Dev from 507a552), "Tap How to play" and "Tap
    /// Back to today" pressed nothing, though "Show numbers" and a number
    /// pressed both, and dictation in Notes wrote both phrases right. "Pick
    /// the peaches" failed by name too, for a reason not found.
    ///
    /// **First, for a name with "to" in it.** "Show names" prints a short form
    /// of a control's first name only: with these second, How to play showed
    /// "How to" and the back arrow "Back to", the names that fail, while "Tap
    /// Rules" worked (Antoine's phone, 12 December 2026, Peach Dev from
    /// `07948f2`). Pick the peaches keeps its words first and Start after
    /// them. See `VoiceControlNames.names(shown:spoken:short:)`.
    ///
    /// **One word each,** none a word Voice Control drops or a command of its
    /// own. Antoine chose Title, Basket, Today, Rules and Start; Basket for On
    /// to the basket, and a rarity's name for a card's way back to its list,
    /// follow them. Each is held to its control, to coming first when it
    /// should, and to being the only one on its screen, by
    /// `VoiceControlShortNames`.
    static func voiceControlShortName(for shown: String) -> String? {
        switch shown {
        case backToTitle: "Title"
        case revealClose, runToBasket: containerCapitalized
        case backToToday: "Today"
        case howToPlayTitle: "Rules"
        case mastheadSubline: "Start"
        default: rarityNames.first { closeToRung($0) == shown }
        }
    }

    /// Shown in place of the next rank once the ladder is topped out.
    ///
    /// **Deliberately not the web's sentence.** The web says "Top rank. The full
    /// basket is the peak." That is three characters longer than the string
    /// which already wrapped this row and pushed the board down mid-play, and
    /// the row carries the percentage and the streak as well. The reserved
    /// height added since means it would truncate instead of push, which is
    /// worse: a caption trailing off mid-sentence reads as broken, where a short
    /// one reads as deliberate.
    ///
    /// So the basket is carried and the restatement is dropped. Measured on a
    /// simulator at accessibility-XXXL, on a completed board, against the
    /// reserved height, rather than guessed:
    ///
    /// - "The full basket" truncated to "The full b..."
    /// - "Basket full" fits, and the row reads `100%  Basket full  1 day`
    ///
    /// The row competes with the percentage and the streak, both of which grow
    /// too, so the budget is smaller than the caption alone suggests.
    ///
    /// **"Basket full" was untrue at the top of the ladder, so it is "Top rung"
    /// now.** The ladder tops out long before the basket does: on one board
    /// measured on 2026-09-27, at 16 of 36 basket words. "Basket full" there
    /// made a claim about the basket that the bar does not measure. The app
    /// already calls the ranks rungs, and "Top rung" is shorter than the string
    /// that fitted, so the budget above still holds. The web's sentence is true
    /// in both states because it names the peak rather than claiming it; this
    /// one cannot carry that much, so it says where the bar is and leaves the
    /// peak to `basketFull` and the completion card.
    static let ladderPeak = "Top rung"

    /// The same caption once the basket really is full: every set word found.
    /// True only then, so shown only then.
    static let basketFull = "\(containerCapitalized) full"

    // MARK: - The archive

    /// What the calendar of past boards is called, and the label on the control
    /// that opens it.
    ///
    /// Plain rather than themed. "Past days" says what it is at a glance and
    /// survives being read aloud by VoiceOver, where a cute noun would have to be
    /// decoded first. The basket vocabulary is for the thing you fill, not for
    /// the way back to a day you already filled.
    static let archiveTitle = "Past days"
    // Spoken as "Previous month, August 2026", so the button says where it goes
    // rather than which way it points.
    static let archivePreviousMonth = "Previous month"
    static let archiveNextMonth = "Next month"
    static let archiveNoEarlierMonth = "no earlier month"
    static let archiveNoLaterMonth = "no later month"

    /// The six states, as a player reads them. Also the VoiceOver text, so the
    /// screen and the announcement cannot say different things.
    /// An empty past day.
    ///
    /// **"Not played" claimed a fact the app does not have.** The empty cells on
    /// Bea's calendar are the days before her transferred run, and she may well
    /// have played every one of them on the web: the transfer carries two bits
    /// and only one survived. Saying "not played" about those is the same
    /// mistake as marking transferred days as lesser, from the other direction.
    ///
    /// The boards are still there and still playable, so this says the thing
    /// that is true of every empty cell regardless of what happened on the web.
    static let markNoRecord = "Still on the tree"
    /// Every day below Ripening, ended or not (decided 10 December 2026).
    /// It said "Started", which promised more to do on the day, and a board
    /// that has been ended can't offer more.
    static let markIncomplete = "Played"
    static let markCleared = "Finished"
    static let markBasket = "\(containerCapitalized) full"
    static let markNotYet = "Not yet"
    /// Said after the state, so "Finished, caught up later" reads as one phrase.
    static let markCaughtUpLater = "caught up later"
    /// Said of a day the streak's run establishes and nothing else does.
    ///
    /// **Not "played on the web", which is what this said and could not know.**
    /// The run expanded on first launch covers the transfer and every day played
    /// here since, and the record cannot tell them apart. This says the thing
    /// that is true of all of them.
    static let markFromStreak = "kept by your streak"
    /// Said after the day's state, of a day whose words include its own: the
    /// reveal's words, "You found the Peach of a Word!", as a phrase.
    static let markSourceFound = "you found the peach of a word"
    /// The calendar key's fifth entry, for the peach on a day's corner: the
    /// same fact, as a key's label rather than a phrase after a state.
    static let keySourceFound = "Found the peach of a word"
    static let markToday = "today"

    /// The way back from a past board.
    ///
    /// Text rather than an icon, because a date is information and this is the
    /// action, and the two sat as two calendar glyphs in the same row before:
    /// one beside the points and one beside the date, two affordances for one
    /// thing to do.
    static let backToToday = "Back to today"

    /// The completion card's one line.
    static let completionLine = "Every common word these letters can grow, picked."

    /// The visible line at the moment the eight-letter word lands. Cute makes
    /// the game's own joke: "a peach of a" is an old phrase for a fine example
    /// of a thing, which is exactly what the source word is in a rack.
    static let sourceFound = "You found the Peach of a Word!"

    /// The dedication, the colophon's one line since the credits moved to
    /// Licences. It was the colophon's last line before that.
    ///
    /// Four words, lowercase, no full stop, exactly as `Game.tsx` spells them.
    /// The title says what the game is to everyone; this says who it is for to
    /// the one person meant to notice it, which is why it is unornamented and
    /// why it is not on the play surface.
    ///
    /// It shipped on the web and not here, and she went looking for it. A
    /// dedication that exists in one place and not the other is worse than one
    /// that never existed, because its absence reads as a decision.
    static let dedication = "for Bea"

    // MARK: - The title screen

    /// The title's button on a day not yet started.
    static let titlePlay = "Play"

    /// The title's button once today's board has words.
    static let titleContinue = "Continue"

    /// The title's button once today's basket is full.
    ///
    /// **"Continue" would not be true of it.** A full basket has nothing left
    /// to continue toward; the board stays playable for the words past it, and
    /// this says where the button goes rather than promising work left. The
    /// reveal card's way out says the same thing for the same place.
    static let titleBasketFull = revealClose

    /// The title's way to a past board it chooses.
    static let titleRandomDay = "A day at random"
    static let titleRandomDayHint = "Opens a past board, unfinished ones first"

    /// The way back to the title, the chevron before the rank's name, spoken.
    ///
    /// **"Back to", and where.** A bare "Back" is system language this game
    /// does not speak, which `OneDefinitionCardTests` holds Copy to, and it
    /// caught a first draft of this. iOS names a back button's destination too:
    /// its label is the screen it returns to. The title screen's own name is
    /// the game's, "Peach of a Word", which would read as the app's name rather
    /// than as a way out, so the label says both, as "Back to today" and "Back
    /// to the basket" do. #93's peach was "Home", with this as its hint, and
    /// wore the day's costume; the chevron wears nothing.
    static let backToTitle = "Back to the title screen"

    /// The title's line under the button once the board is known: the rank, and
    /// the basket as the share block counts it.
    static func titleStanding(rank: String, found: Int, total: Int) -> String {
        "\(rank) \u{00B7} \(found) of \(total) words"
    }

    // MARK: - How to play

    static let howToPlayTitle = "How to play"

    /// What a player needs before the first tile, in the game's own words.
    ///
    /// **Every line checked against the game on 2026-10-21.** Two of the
    /// design pass's mocked lines were not true of every board: "One word
    /// uses all eight letters" fails on the 222 of 626 boards whose letters
    /// also spell another eight-letter word, and "read where it came from"
    /// fails on the 11 crowns with no etymology. The last line says what is
    /// true of all of them.
    static let howToPlayPick = "Tap letters to make a word of three letters or more, then pick it."
    static var howToPlayClimb: String {
        "Every word climbs the ladder, from \(tierNames[0]) to \(tierNames[tierNames.count - 1]). "
            + "Longer and rarer words climb faster."
    }
    static let howToPlayBasket = "The \(container) is every common word the letters can spell. "
        + "Rarer finds are Uncommon, Rare or Mythic."
    static let howToPlayPeach = "All eight letters come from one word, the peach of a word. "
        + "Find it to open its card: what it means and where it came from."

    // MARK: - Settings

    static let settingsTitle = "Settings"
    static let close = "Close"

    /// A start that fails. The reason goes to the log, not the screen: a player
    /// can't act on it, and closing the app and opening it again is the one
    /// thing that helps.
    static let startFailedTitle = "The word lists didn't load"
    static let startFailedAdvice = "Close Peach of a Word and open it again."

    /// The sound switch's name, and all it says: the line under it went on 23
    /// October 2026. See `SettingsSheet.soundCard`.
    static let soundSwitch = "Sound"
    /// The haptics' switch, under Sound, and all it says too. See
    /// `VibrationSetting`.
    static let vibrationSwitch = "Vibration"
    /// Word counts by length's switch, under Vibration, and the line under
    /// it, which VoiceOver hears as its hint. See `LengthCountsSetting`.
    static let lengthCountsSwitch = "Word counts by length"
    static let lengthCountsNote = "Turn off to hide each length until you find a word that long."
    /// Settings: a run of Peach rush lasts 3:00 instead of 1:30 (Antoine, 24
    /// November 2026), for anyone who needs more time to see the letters or
    /// reach the tiles. Read when a run starts.
    static let longerClockSwitch = "Longer clock"
    static let longerClockNote = "Runs against the clock last 3:00 instead of 1:30."

    /// The appearance's name in Settings, and its three choices, in the plain
    /// words iOS's own Settings uses for the same thing. See
    /// `AppearanceSetting`.
    static let appearance = "Appearance"
    static let appearanceSystem = "System"
    static let appearanceLight = "Light"
    static let appearanceDark = "Dark"

    /// The daily reminder's switch, under Word counts by length. See `Reminder`.
    static let reminderSwitch = "Daily reminder"
    /// Its time, shown once it is on.
    static let reminderTime = "Time"
    static let reminderTimeSpoken = "Reminder time"
    /// The notification itself. The calendar's words for a day with no record,
    /// "Still on the tree", said of today: about the board, not the player, so
    /// no streak and no count, and never a letter of the day's rack.
    static let reminderBody = "Today's peaches are still on the tree."
    /// Under the switch, once iOS has said no, and spoken when it does. Says
    /// where, since the game cannot turn notifications back on itself.
    static let reminderRefused = "Notifications are off for Peach of a Word. Turn them on "
        + "in the Settings app, under Notifications, then turn this on again."

    static let licencesTitle = "Licences"
    static let licencesNote = "The sound library, the word lists, the definitions and the typefaces."

    /// What the privacy row does, for VoiceOver. It said "Opens in Safari"
    /// while the row handed off to Safari; the page now opens inside the app,
    /// from the game's own site.
    static let privacyHint = "Opens the policy from the game's website"

    // MARK: - Days from the web

    /// The Settings section that takes days pasted from the web's transfer
    /// page, its question and its one message after. Antoine's, approved in
    /// `Game Copy.md` on 16 November 2026. The button itself is iOS's own
    /// Paste, whose label the system sets, so the line says what to paste.
    static let daysTitle = "Transfer from the website"
    static let daysNote = "If you play at peachofaword.com, open peachofaword.com/transfer "
        + "in the same browser, copy your days, and paste them here."
    static let daysNotACopy = "That isn't your days. Copy them again at peachofaword.com/transfer."
    static let daysNothing = "There's nothing in that copy to transfer."
    static let daysQuestionDetail = "Nothing in the app is replaced. Words you found on the website are added."
    static let daysBring = "Transfer"
    static let daysNotNow = "Not now"
    static let daysBringing = "Transferring your days"

    /// "Transfer 14 days from the website?", or, when no day's words can come,
    /// the streak if it's still going, or its days as finished if it has
    /// ended, since an ended run fills its days and doesn't become the streak.
    static func daysQuestion(_ plan: DaysImportPlan, streakGoing: Bool) -> String {
        switch plan.days.count {
        case 0 where streakGoing: "Transfer your streak from the website?"
        case 0: "Transfer your finished days from the website?"
        case 1: "Transfer 1 day from the website?"
        case let n: "Transfer \(n) days from the website?"
        }
    }

    /// The one message after a transfer: what came across, the streak, and
    /// what stayed behind and why. Counts only what changed, so a second paste
    /// of the same days says there's nothing new.
    ///
    /// - Parameter webStreakGoing: whether the paste carried a streak still
    ///   going, which is the only kind the app takes. Ended runs fill days and
    ///   say nothing about the streak.
    static func daysResult(_ r: DaysImportResult, webStreakGoing: Bool) -> String {
        var lines: [String] = []
        if r.cameAcross == 0 {
            lines.append("Nothing new to transfer.")
        } else {
            lines.append(r.cameAcross == 1 ? "1 day transferred." : "\(r.cameAcross) days transferred.")
            let finished = r.finished > 0
                ? (r.finished == 1 ? "1 is finished" : "\(r.finished) are finished") : nil
            let peaches = r.peaches > 0
                ? (r.peaches == 1 ? "1 has its peach" : "\(r.peaches) have their peach") : nil
            switch (finished, peaches) {
            case let (f?, p?): lines.append("\(f), and \(p).")
            case let (f?, nil): lines.append("\(f).")
            case let (nil, p?): lines.append("\(p).")
            case (nil, nil): break
            }
        }
        if r.streakTaken {
            lines.append("Your streak is \(r.streak).")
        } else if webStreakGoing {
            lines.append("The app's streak was already as long, so it stays.")
        }
        if r.differentWord > 0 {
            lines.append(r.differentWord == 1
                ? "1 day had a different word in the app, so it wasn't transferred."
                : "\(r.differentWord) days had a different word in the app, so they weren't transferred.")
        }
        if r.tomorrow > 0 {
            lines.append(r.tomorrow == 1
                ? "1 day hasn't started here yet. Paste again tomorrow to transfer it."
                : "\(r.tomorrow) days haven't started here yet. Paste again tomorrow to transfer them.")
        }
        if r.unknownWords > 0 {
            lines.append(r.unknownWords == 1
                ? "1 word isn't in the app's word lists, so it was left out."
                : "\(r.unknownWords) words aren't in the app's word lists, so they were left out.")
        }
        return lines.joined(separator: " ")
    }

    // MARK: - Leave a review

    /// The last row of Settings, under Transfer from the website, and what it
    /// does for VoiceOver. Both as proposed in `Game Copy.md`, "Settings, Leave
    /// A Review", and set by the build prompt for 1.5.
    static let reviewTitle = "Love the game? Leave a review"
    static let reviewHint = "Opens the App Store"
    /// The game's page in the App Store, at its write-a-review sheet. Only a
    /// real iPhone's App Store opens the sheet; anywhere else it's the page.
    static let reviewLink = URL(string: "https://apps.apple.com/app/id6799815181?action=write-review")!

    /// The Licences list's entries: a title, and a sentence on what each
    /// covers, which heads its page too.
    ///
    /// **Written for a player, not for the repository.** `Data/ATTRIBUTION.md`
    /// opens with its own history and stays the repository's record; the
    /// screen says what each notice is for and then shows it.
    ///
    /// **The credits are here since the colophon kept only the dedication,**
    /// in the colophon's words where it had them: the word lists' line, the
    /// Wiktionary line, which says the text is adapted and names its licence,
    /// whose address is on its page, and the typefaces' line.
    static let licenceSoundscapeTitle = "Soundscape"
    static let licenceSoundscape =
        "The library that plays the game's sounds, under the MIT licence."
    static let licenceNoticesTitle = "Chromium's notices"
    static let licenceChromium = "Parts of Soundscape follow the design of Chromium's audio code, "
        + "and carry its seven notices: Chromium's own, four of Google's, Intel's, and Sun's "
        + "for the maths library fdlibm."
    static let licenceWordListsTitle = "The word lists"
    static let licenceWordLists = "Words from ENABLE and SCOWL, with my own patch list. "
        + "ENABLE is in the public domain; SCOWL's notice is on its page."
    static let licenceWiktionaryTitle = "Definitions and word histories"
    static let licenceWiktionary = "Etymologies and most definitions adapted from Wiktionary, "
        + "CC BY-SA 4.0. A few definitions were written for this game."
    static let licenceTypefacesTitle = "The typefaces"
    static let licenceTypefaces = "Set in Fredoka and Nunito, both under the SIL Open Font License."
    static let licenceFredokaTitle = "Fredoka"
    static let licenceFredoka = "The face of the tiles and the headings."
    static let licenceNunitoTitle = "Nunito"
    static let licenceNunito = "The face of everything else."

    /// Going on: the crown card's way back to the board, and Peach rush's
    /// way back from End's question.
    static let keepPlaying = "Keep playing"

    // MARK: - Peach rush

    /// One run a day against the clock on today's board, offered until the
    /// basket's first find (Antoine and Bea, 24 November 2026). The words are
    /// Antoine's lines in `reports/2026-11-24 Timed Mode.md`, all kept.
    static let runName = "Peach rush"

    /// The title's button, beside its name or under it.
    static func runOnTheClock(_ clock: String) -> String { "\(clock) on the clock" }
    static func runTally(words: Int, points: Int) -> String {
        "\(counted(words, "word")) · \(counted(points, "point"))"
    }
    static func runLeft(_ clock: String) -> String { "\(clock) left" }
    static func runPausedLeft(_ clock: String) -> String { "Paused, \(clock) left" }
    static func runPausedSpoken(_ time: String) -> String { "paused, \(time) left" }

    /// The well, while the letters are hidden.
    static let runReady = "Letters show when the clock starts."

    /// The start, today's board before Play shows its letters (Antoine, 28
    /// November 2026): its well, and its line under Play and Peach rush, the
    /// web's start's line since #219, changed for the rule.
    static let startReady = "Letters show when you choose."
    static let startLine = "One run a day against the clock, before you see the letters. Every word you find goes into your \(container)."
    static let runPaused = "Paused."

    /// Peach rush's streak (Antoine, 28 November 2026): spoken after the
    /// button's own words, and on the result, as the basket's is on the title.
    static func runStreakSpoken(_ days: Int) -> String { "streak, \(counted(days, "day"))" }
    static func runStreakResult(_ days: Int) -> String { "\(runName) streak, \(counted(days, "day"))" }

    /// The run's buttons.
    static let runStart = "Start"
    static let runResume = "Resume"
    static let runEnd = "End"

    /// End's question: one run a day, so End asks first. Its way back is
    /// `keepPlaying`, the crown card's own words for going on.
    static let runEndQuestion = "End the run?"
    static let runEndQuestionMessage = "It's your one today."
    static let runEndConfirm = "End"

    /// Play's question, asked by Play while today's run is offered and a
    /// streak rides on it (Antoine, 27 December 2026). Its buttons are
    /// `runName` and `titlePlay`.
    static let skipRunQuestion = "Skip today's \(runName)?"
    /// The word joiner after the hyphen keeps the count with its "day": at
    /// the default size on the SE the line broke "2-" over "day streak."
    /// VoiceOver doesn't read it.
    static func skipRunQuestionMessage(_ days: Int) -> String {
        "Play ends today's run and your \(days)-\u{2060}day streak."
    }

    /// What VoiceOver hears of the clock.
    static func runClockSpoken(_ time: String) -> String { "Time left, \(time)" }
    static func runStartedSpoken(_ time: String) -> String { "Started. \(time) on the clock." }
    static func runResumedSpoken(_ time: String) -> String { "Resumed. \(time) left." }
    static func runMarkSpoken(_ time: String) -> String { "\(time) left." }
    static func runTimesUpSpoken(words: Int, points: Int) -> String {
        "Time's up. \(counted(words, "word")), \(counted(points, "point"))."
    }

    /// The end of a run.
    static let runTimesUp = "Time's up"
    static func runEndedEarly(_ clock: String) -> String { "Ended with \(clock) left" }
    static let runPeachFound = "You found the peach of a word"
    static let runPeachHidden = "The peach of a word stayed hidden."
    static func runBestWord(_ word: String, points: Int) -> String {
        "Best word: \(word), \(counted(points, "point"))"
    }
    static let runToBasket = "On to the \(container)"
    static let runShare = "Share"
    static let runDone = "Done"

    // MARK: - The ladder

    /// The six named ranks, cute skin. The engine owns the ladder structure and
    /// these are a skin over the index, the same way the rarity marks swap.
    static let tierNames = [
        "First Sprout", "Little Bud", "Blossom", "Ripening", "Sweet", "Perfectly Peachy",
    ]

    /// The rank above the six, reached by finding every set word rather than by
    /// points.
    static let crownName = "Peachy Keen Supreme"
}
