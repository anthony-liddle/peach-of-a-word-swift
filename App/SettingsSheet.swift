import PeachEngine
import SwiftUI

/// Settings, a sheet from the title screen: the sound and vibration switches,
/// word counts by length, the daily reminder, the appearance, How the words
/// work, Licences, the privacy policy, Transfer from the website, and at the
/// foot a row to leave a review.
///
/// **A short list,** as the design pass mocked and Antoine chose: the switch on
/// top, and three rows that open what they name.
///
/// **The colophon's links live here now.** On 22 October 2026 the foot of the
/// found list kept only the dedication: How the words work and the privacy
/// policy are this list's rows, and the credits are on Licences.
struct SettingsSheet: View {
    /// The switch, turned: the game stops or starts the player.
    let onSound: (Bool) -> Void
    let onClose: () -> Void
    /// Say a line through the game's one announcer, as everything it says
    /// goes: at high priority, one after another (`Announcer`).
    let onSay: (String) -> Void
    /// A pasted text's plan, or nil when it isn't days from the web.
    var onPlanDays: (String) async -> DaysImportPlan? = { _ in nil }
    /// Bring the planned days in. Nil when the game isn't ready to.
    var onBringDays: (DaysImportPlan) async -> DaysImportResult? = { _ in nil }
    /// The UI test's payload from the app's own calendar, `-pasteDays sample`.
    var sampleDays: () -> String? = { nil }

    /// On by default; a mute is remembered (D5). `@AppStorage`'s default
    /// covers a phone that has never written the key. See `SoundSetting`.
    @AppStorage(SoundSetting.key) private var soundOn = true
    /// On by default too, and nothing to tell the game: `Feel` reads it before
    /// each haptic. See `VibrationSetting`.
    @AppStorage(VibrationSetting.key) private var vibrationOn = true
    /// On by default; the found list reads the same key. See
    /// `LengthCountsSetting`.
    @AppStorage(LengthCountsSetting.key) private var lengthCountsOn = true
    /// Peach rush's Longer clock: 3:00 instead of 1:30. See
    /// `LongerClockSetting`.
    @AppStorage(LongerClockSetting.key) private var longerClockOn = false
    @AppStorage(AppearanceSetting.key) private var appearance: AppearanceSetting = .system
    @State private var explaining = false
    /// Your flags, its own sheet (Antoine, 22 November). Nil in previews.
    @Environment(\.flagStore) private var flagStore
    @State private var listingFlags = false
    @AccessibilityFocusState private var flagsRowFocused: Bool
    /// Days from the web: the plan the question asks about, whether it's
    /// asking, whether the import is running, and its one message after.
    @State private var daysPlan: DaysImportPlan?
    @State private var daysAsking = false
    @State private var daysBringing = false
    @State private var daysMessage: String?
    private var reminder: Reminder { .shared }

    /// The pages pushed onto the list: Licences, then an entry's page, and from
    /// Soundscape's the notices. `-openLicences 1` starts on Licences, and
    /// `-openLicence <id>` goes on to that entry's page (`Licences.Page.id`).
    @State private var path: NavigationPath = {
        var path = NavigationPath()
        #if DEBUG
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: "openLicences") { path.append("licences") }
        if let id = defaults.string(forKey: "openLicence"),
           let page = Licences.all.first(where: { $0.id == id }) {
            if page == Licences.soundscapeNotices { path.append(Licences.soundscape) }
            path.append(page)
        }
        #endif
        return path
    }()

    private var card: RoundedRectangle {
        RoundedRectangle(cornerRadius: Cute.cardRadius, style: .continuous)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Cute.pageBackground.ignoresSafeArea()
                #if DEBUG
                WordBreakReport()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                #endif
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            Text(Vocabulary.settingsTitle)
                                .font(CuteFont.display(28, relativeTo: .largeTitle))
                                .foregroundStyle(Cute.ink)
                                .accessibilityAddTraits(.isHeader)
                            soundCard
                            vibrationCard
                            lengthCountsCard
                            longerClockCard
                            reminderCard
                            appearanceCard
                            rows
                            daysCard
                            reviewCard
                        }
                        .padding(.horizontal, 22)
                        .padding(.vertical, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    SheetCloseButton(action: onClose)
                        // Not while days come across: the board reloads before
                        // the sheet can close, so no find saves over them.
                        .disabled(daysBringing)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { _ in LicencesPage() }
            .navigationDestination(for: Licences.Page.self) { LicenceTextPage(page: $0) }
        }
        .tint(Cute.accentDeep)
        #if DEBUG
        .modifier(HoldingLinks())
        #endif
        .interactiveDismissDisabled(daysBringing)
        .alert(daysPlan.map { Vocabulary.daysQuestion($0, streakGoing: streakGoing($0)) } ?? "",
               isPresented: $daysAsking,
               presenting: daysPlan) { plan in
            Button(Vocabulary.daysBring) { Task { await bring(plan) } }
            Button(Vocabulary.daysNotNow, role: .cancel) { daysPlan = nil }
        } message: { _ in
            Text(Vocabulary.daysQuestionDetail)
        }
        .onChange(of: soundOn) { onSound(soundOn) }
        .onChange(of: appearance) { AppearanceSetting.apply(appearance) }
        .sheet(isPresented: $explaining) {
            HowItWorks { explaining = false }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $listingFlags, onDismiss: { flagsRowFocused = true }) {
            if let flagStore {
                YourFlagsSheet(store: flagStore) { listingFlags = false }
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
        #if DEBUG
        // Once Settings is up, `-openExplainer 1` opens How the words work and
        // `-openPrivacy 1` the policy, for tests and pictures: simctl cannot
        // tap. The explainer's hook was the colophon's, and moved with the way
        // in; both need `-openSettings 1`.
        // `-pasteDays sample` pastes a payload the app makes from its own
        // calendar, and `-pasteDays <text>` that text, as if from the
        // clipboard. Everything after the paste is the real path.
        .task {
            guard let pasted = UserDefaults.standard.string(forKey: "pasteDays") else { return }
            try? await Task.sleep(for: .seconds(1))
            await paste(pasted == "sample" ? sampleDays() ?? "" : pasted)
        }
        .task {
            let defaults = UserDefaults.standard
            guard defaults.bool(forKey: "openExplainer") || defaults.bool(forKey: "openPrivacy") else { return }
            try? await Task.sleep(for: .seconds(1))
            if defaults.bool(forKey: "openExplainer") { explaining = true }
            if defaults.bool(forKey: "openPrivacy") { SafariPage.open(SafariPage.privacyPolicy) }
        }
        #endif
    }

    /// The switch alone, as most of iOS's settings switches are. VoiceOver
    /// hears a switch named "Sound", on or off, and no hint.
    ///
    /// **It had a line under it until 23 October 2026,** "A tick for each
    /// letter, a note for each word, a sound for a miss. The Ring/Silent switch
    /// silences them too.", which was also its hint. Antoine cut both.
    private var soundCard: some View {
        Toggle(isOn: $soundOn) {
            Text(Vocabulary.soundSwitch)
                .font(CuteFont.body(17, weight: "SemiBold", relativeTo: .body))
                .foregroundStyle(Cute.ink)
        }
        .tint(Cute.accent)
        .accessibilityIdentifier("SettingsSound")
        .padding(18)
        .background(card.fill(Cute.paperDeep))
        .overlay(card.stroke(Cute.tileEdge, lineWidth: 1))
        // The card by its own name, so a test can hold it to the switch alone.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("SettingsSoundCard")
    }

    /// Vibration, under Sound and drawn as it is: the switch alone, which
    /// turns off every haptic the game plays (Antoine, 21 November 2026).
    /// iOS's own System Haptics switch still silences them too, as it does
    /// every app's.
    private var vibrationCard: some View {
        Toggle(isOn: $vibrationOn) {
            Text(Vocabulary.vibrationSwitch)
                .font(CuteFont.body(17, weight: "SemiBold", relativeTo: .body))
                .foregroundStyle(Cute.ink)
        }
        .tint(Cute.accent)
        .accessibilityIdentifier("SettingsVibration")
        .padding(18)
        .background(card.fill(Cute.paperDeep))
        .overlay(card.stroke(Cute.tileEdge, lineWidth: 1))
    }

    /// Word counts by length: the switch, and a line under it that says what
    /// turning it off does (Antoine and Bea, 21 November 2026). VoiceOver hears
    /// the line as the switch's hint, so it isn't read twice.
    private var lengthCountsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $lengthCountsOn) {
                Text(Vocabulary.lengthCountsSwitch)
                    .font(CuteFont.body(17, weight: "SemiBold", relativeTo: .body))
                    .foregroundStyle(Cute.ink)
            }
            .tint(Cute.accent)
            .accessibilityHint(Vocabulary.lengthCountsNote)
            .accessibilityIdentifier("SettingsLengthCounts")
            Text(Vocabulary.lengthCountsNote)
                .font(CuteFont.body(14, relativeTo: .subheadline))
                .foregroundStyle(Cute.inkFaint)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
        }
        .padding(18)
        .background(card.fill(Cute.paperDeep))
        .overlay(card.stroke(Cute.tileEdge, lineWidth: 1))
    }

    /// Longer clock: a run of Peach rush lasts 3:00 instead of 1:30, off by
    /// default (Antoine, 24 November 2026). The card is the switch and its
    /// line, as Word counts by length is.
    private var longerClockCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $longerClockOn) {
                Text(Vocabulary.longerClockSwitch)
                    .font(CuteFont.body(17, weight: "SemiBold", relativeTo: .body))
                    .foregroundStyle(Cute.ink)
            }
            .tint(Cute.accent)
            .accessibilityHint(Vocabulary.longerClockNote)
            .accessibilityIdentifier("SettingsLongerClock")
            Text(Vocabulary.longerClockNote)
                .font(CuteFont.body(14, relativeTo: .subheadline))
                .foregroundStyle(Cute.inkFaint)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
        }
        .padding(18)
        .background(card.fill(Cute.paperDeep))
        .overlay(card.stroke(Cute.tileEdge, lineWidth: 1))
    }

    /// Appearance: System, which follows the phone, Light or Dark, as three
    /// rows under its name, with a checkmark on the chosen one, the way iOS's
    /// own Settings lists a short choice. Each row grows with the text, to the
    /// largest size. It was a segmented control until 12 November 2026, which
    /// stays its own height at every size; Antoine chose the list that day.
    ///
    /// VoiceOver hears "Appearance" as a heading, then each choice as a
    /// button, selected or not; the checkmark is the picture of that, and
    /// silent. It takes effect at once, on this sheet too. See
    /// `AppearanceSetting`.
    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Vocabulary.appearance)
                .font(CuteFont.body(17, weight: "SemiBold", relativeTo: .body))
                .foregroundStyle(Cute.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 14)
            // A rule above every choice, the first too, so the name reads as
            // the card's, not as a fourth row.
            ForEach(AppearanceSetting.allCases) { choice in
                divider
                Button { appearance = choice } label: {
                    HStack(spacing: 12) {
                        Text(choice.title)
                            .font(CuteFont.body(17, relativeTo: .body))
                            .foregroundStyle(Cute.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Image(systemName: "checkmark")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Cute.accentDeep)
                            .opacity(appearance == choice ? 1 : 0)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .frame(minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(choice.title)
                .accessibilityAddTraits(appearance == choice ? .isSelected : [])
            }
        }
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(card.fill(Cute.paperDeep))
        .overlay(card.stroke(Cute.tileEdge, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("SettingsAppearanceCard")
    }

    /// The daily reminder: its switch, off by default, and its time once it is
    /// on. Turned on, it asks iOS; refused, the switch goes back off and the
    /// line under it says where notifications are turned back on. See
    /// `Reminder`.
    private var reminderCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(get: { reminder.isOn }, set: { reminder.switched(on: $0) })) {
                Text(Vocabulary.reminderSwitch)
                    .font(CuteFont.body(17, weight: "SemiBold", relativeTo: .body))
                    .foregroundStyle(Cute.ink)
            }
            .tint(Cute.accent)
            .accessibilityIdentifier("SettingsReminder")
            if reminder.isOn {
                // Beside the picker where both fit, over it where they don't.
                // Beside it at AX5, "Time" was squeezed narrower than its one
                // word and broke "Tim" over "e" on all three phones. Over it,
                // the label is drawn only: the picker carries the name.
                ViewThatFits(in: .horizontal) {
                    timePicker
                    VStack(alignment: .leading, spacing: 6) {
                        timeLabel
                            .accessibilityHidden(true)
                        timePicker
                            .labelsHidden()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if reminder.refused {
                Text(Vocabulary.reminderRefused)
                    .font(CuteFont.body(14, relativeTo: .subheadline))
                    .foregroundStyle(Cute.inkFaint)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("SettingsReminderRefused")
            }
        }
        .padding(18)
        .background(card.fill(Cute.paperDeep))
        .overlay(card.stroke(Cute.tileEdge, lineWidth: 1))
    }

    private var timeLabel: some View {
        Text(Vocabulary.reminderTime)
            .font(CuteFont.body(16, relativeTo: .body))
            .foregroundStyle(Cute.ink)
            .probingWholeText("time", Vocabulary.reminderTime) {
                Text($0).font(CuteFont.body(16, relativeTo: .body))
            }
    }

    private var timePicker: some View {
        DatePicker(selection: Binding(get: { reminderDate }, set: { reminderChanged(to: $0) }),
                   displayedComponents: .hourAndMinute) {
            timeLabel
        }
        .spokenName(Vocabulary.reminderTimeSpoken, shown: Vocabulary.reminderTime)
        .accessibilityIdentifier("SettingsReminderTime")
    }

    /// The reminder's time as today's date at that time, for the picker.
    private var reminderDate: Date {
        Calendar.current.date(bySettingHour: reminder.minutes / 60, minute: reminder.minutes % 60,
                              second: 0, of: Date()) ?? Date()
    }

    private func reminderChanged(to date: Date) {
        let time = Calendar.current.dateComponents([.hour, .minute], from: date)
        reminder.timeChanged(to: (time.hour ?? 0) * 60 + (time.minute ?? 0))
    }

    private var rows: some View {
        VStack(spacing: 0) {
            Button { explaining = true } label: {
                SettingsRow(title: Vocabulary.explainerTitle, note: nil, trailing: "chevron.right")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("SettingsHowWords")
            divider
            NavigationLink(value: "licences") {
                SettingsRow(title: Vocabulary.licencesTitle, note: Vocabulary.licencesNote,
                            trailing: "chevron.right")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("SettingsLicences")
            divider
            // In a Safari view, not a handoff to Safari: the policy is a page
            // of the game's own site, read and closed without leaving the game.
            // See `SafariPage`. The arrow still says it is a page of the web.
            // No line under the title: "Your basket stays on your phone."
            // stopped being the whole story once a flag sends a word, and the
            // policy itself tells it (Antoine, 13 December 2026).
            Button { SafariPage.open(SafariPage.privacyPolicy) } label: {
                SettingsRow(title: Vocabulary.privacyLinkSpoken, note: nil, trailing: "arrow.up.right")
            }
            .buttonStyle(.plain)
            .accessibilityHint(Vocabulary.privacyHint)
            .accessibilityIdentifier("SettingsPrivacy")
            // Your flags: only the row, with its count, never the flagged words,
            // and only once something is flagged. Under the privacy policy
            // (Antoine, 22 November). It opens the list as its own sheet.
            if let flagStore, !flagStore.list.isEmpty {
                divider
                Button { listingFlags = true } label: {
                    SettingsRow(title: FlagCopy.yourFlags, note: nil, trailing: "chevron.right",
                                value: "\(flagStore.list.count)")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("SettingsFlags")
                .accessibilityFocused($flagsRowFocused)
            }
        }
        .background(card.fill(Cute.paperDeep))
        .overlay(card.stroke(Cute.tileEdge, lineWidth: 1))
    }

    /// The last row: Love the game? Leave a review. A card of its own under
    /// Transfer from the website, as the build prompt for 1.5 placed it.
    private var reviewCard: some View {
        ReviewRow()
            .background(card.fill(Cute.paperDeep))
            .overlay(card.stroke(Cute.tileEdge, lineWidth: 1))
    }

    /// Transfer from the website: a line on where to copy the days, iOS's own Paste, and
    /// the one message after. **The Paste button asks iOS for no permission:**
    /// the player's tap on it is the permission, which is why it's this button
    /// and not a read of the clipboard.
    private var daysCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(Vocabulary.daysTitle)
                .font(CuteFont.body(16, weight: "SemiBold", relativeTo: .body))
                .foregroundStyle(Cute.ink)
                .accessibilityAddTraits(.isHeader)
            Text(Vocabulary.daysNote)
                .font(CuteFont.body(13, relativeTo: .footnote))
                .foregroundStyle(Cute.inkFaint)
                .fixedSize(horizontal: false, vertical: true)
            if daysBringing {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(Vocabulary.daysBringing)
                        .font(CuteFont.body(14, relativeTo: .subheadline))
                        .foregroundStyle(Cute.ink)
                }
                .accessibilityElement(children: .combine)
            } else {
                PasteButton(payloadType: String.self) { strings in
                    guard let text = strings.first else { return }
                    Task { @MainActor in await paste(text) }
                }
                .buttonBorderShape(.capsule)
                .tint(Cute.accent)
                .accessibilityIdentifier("SettingsPasteDays")
            }
            if let daysMessage {
                Text(daysMessage)
                    .font(CuteFont.body(14, relativeTo: .subheadline))
                    .foregroundStyle(Cute.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("SettingsDaysMessage")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(card.fill(Cute.paperDeep))
        .overlay(card.stroke(Cute.tileEdge, lineWidth: 1))
    }

    /// A paste: its plan, then the question, or a line saying why not.
    private func paste(_ text: String) async {
        daysMessage = nil
        guard let plan = await onPlanDays(text) else {
            say(Vocabulary.daysNotACopy)
            return
        }
        guard !plan.days.isEmpty || plan.streak != nil else {
            say(Vocabulary.daysNothing)
            return
        }
        daysPlan = plan
        daysAsking = true
    }

    /// Bring them in, then say what came across.
    private func bring(_ plan: DaysImportPlan) async {
        daysBringing = true
        let result = await onBringDays(plan)
        daysBringing = false
        daysPlan = nil
        guard let result else {
            say(Vocabulary.daysNotACopy)
            return
        }
        say(Vocabulary.daysResult(result, webStreakGoing: streakGoing(plan)))
    }

    /// Whether the paste's streak is still going, by this phone's today: the
    /// only kind the app takes as its streak.
    private func streakGoing(_ plan: DaysImportPlan) -> Bool {
        plan.streak.map { $0.lastClearedDayIndex >= GameModel.todayStorageIndex - 1 } ?? false
    }

    /// Show a line in the card and say it, since the card may be off screen
    /// for someone reading by VoiceOver. Through the game's announcer, since
    /// on its own at default priority anything VoiceOver said next could cut
    /// it off (fix 17 of the accessibility labels check).
    private func say(_ line: String) {
        daysMessage = line
        onSay(line)
    }

    private var divider: some View {
        Rectangle().fill(Cute.rule).frame(height: 1).padding(.leading, 18)
    }
}

/// The review row: the App Store's write-a-review page for this game.
///
/// **Only when the player taps it.** The game never asks for a review on its
/// own, at any moment; `LeaveAReviewTests` holds the whole app to that.
///
/// **Handed to the system, not a Safari view.** The page is the App Store's,
/// and `SafariPage` shows only the game's own site. On an iPhone the App Store
/// opens at the write-a-review sheet. A simulator has no App Store, so there
/// it opens in Safari.
///
/// A view of its own so it reads `openURL` from inside the sheet, where
/// `-holdLinks 1` replaces it for the UI tests (`HoldingLinks`). Its name is
/// its words, for VoiceOver and Voice Control alike; the hint says where it
/// goes.
private struct ReviewRow: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button { openURL(Vocabulary.reviewLink) } label: {
            SettingsRow(title: Vocabulary.reviewTitle, note: nil, trailing: "arrow.up.right",
                        probe: "review")
        }
        .buttonStyle(.plain)
        .accessibilityHint(Vocabulary.reviewHint)
        .accessibilityIdentifier("SettingsReview")
    }
}

#if DEBUG
/// `-holdLinks 1`: a link Settings opens is held, not opened, and its address
/// shown as `DebugHeldLink`, so a UI test can read where a row goes without
/// the app leaving for Safari.
private struct HoldingLinks: ViewModifier {
    @State private var held: String?

    func body(content: Content) -> some View {
        if UserDefaults.standard.bool(forKey: "holdLinks") {
            content
                .environment(\.openURL, OpenURLAction { url in
                    held = url.absoluteString
                    return .handled
                })
                .overlay(alignment: .topLeading) {
                    if let held {
                        Text(held)
                            .font(.caption2)
                            .accessibilityIdentifier("DebugHeldLink")
                            .allowsHitTesting(false)
                    }
                }
        } else {
            content
        }
    }
}
#endif

/// One row of the settings list: a title, an optional line, and where it goes.
/// `probe` names the title for `-exposeWordBreaks 1`, for a row whose title is
/// held whole at AX5 (`WholeTextAtTheLargestSize`).
private struct SettingsRow: View {
    let title: String
    let note: String?
    let trailing: String
    var probe: String?
    /// A count, before the chevron: Your flags' only.
    var value: String? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                titleText
                if let note {
                    Text(note)
                        .font(CuteFont.body(13, relativeTo: .footnote))
                        .foregroundStyle(Cute.inkFaint)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let value {
                Text(value)
                    .font(CuteFont.body(16, relativeTo: .body))
                    .foregroundStyle(Cute.inkFaint)
            }
            Image(systemName: trailing)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Cute.inkFaint)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var titleText: some View {
        let text = Text(title)
            .font(CuteFont.body(16, weight: "SemiBold", relativeTo: .body))
            .foregroundStyle(Cute.ink)
        if let probe {
            text.probingWholeText(probe, title) {
                Text($0).font(CuteFont.body(16, weight: "SemiBold", relativeTo: .body))
            }
        } else {
            text
        }
    }
}

/// The pinned way out, as the explainer's: below the fold is no place for it.
struct SheetCloseButton: View {
    var title: String = Vocabulary.close
    var identifier: String = "SheetClose"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(CuteFont.body(15, weight: "SemiBold", relativeTo: .subheadline))
                .tracking(2.1)
                .textCase(.uppercase)
                .foregroundStyle(Cute.paper)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 52)
                .padding(.vertical, 6)
                .background(Capsule().fill(Cute.button))
        }
        .buttonStyle(PillPressStyle())
        .padding(.horizontal, 22)
        .padding(.top, 12)
        .padding(.bottom, 20)
        .background(Cute.pageBackground)
        // Spoken as written, not as the capitals drawn.
        .accessibilityLabel(title)
        // How to play's first run says Pick the peaches: "Start" as well.
        .voiceControlNames(title)
        .accessibilityIdentifier(identifier)
    }
}
