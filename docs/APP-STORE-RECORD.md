# The App Store Connect record

What was declared, and why. Written when external TestFlight made Beta App
Review necessary, which is what turned these from fields into decisions.

Internal TestFlight needed none of it. External testing needs an age rating, a
privacy policy URL and export compliance, and two of those are short.

None of them is what actually held the release up. That is recorded first,
below, because it is the part that cost the most time and the part no error
message anywhere describes.

## What actually blocked external testing, which was none of the above

The declarations below were all in place and none of them was the problem. The
build was ineligible for external testing before any of them were read, and
nothing in App Store Connect said so.

**The Xcode Cloud workflow's Archive action had Distribution Preparation set to
TestFlight (Internal Testing Only).** That choice is baked into the archive at
build time, not applied afterwards. Builds made that way install normally for
internal groups, which is why everything looked healthy for weeks, and App Store
Connect excludes them from external testing and from App Store submission
without ever saying which builds it dropped or why. The external build picker
reads "No builds available" and stops there.

Build 22 had export compliance answered, a validated binary and clean metadata.
It was ineligible for that one reason. A build cannot be converted after the
fact, because the mode is fixed when the archive is made, so the fix was
switching Distribution Preparation to App Store Connect and letting the next
build run. That produced build 23, which appeared in the picker immediately.

### The diagnostic lesson

**If a processed build with no warnings will not appear somewhere, check how it
was archived before checking what is missing from the listing.**

Every error message pointed at metadata. None of them was about the cause. The
absence of a message is what should have been suspicious: a build rejected for
missing information says what is missing, and this one said nothing at all,
because from App Store Connect's point of view there was no build to talk
about. Time went into filling fields that were already correct.

### The distribution split, as it stands

Internal is automatic, through the post-action on the workflow. **External is
manual, deliberately, until one build has been through Beta App Review
cleanly.** Adding an external post-action now would send builds to review
automatically while the review path itself is still unproven, and a rejection
arriving on its own is a worse first result than a submission someone chose to
make. Once a build has cleared review, the post-action is worth adding and this
paragraph is worth deleting.

#### How each one actually reaches a phone

Internal needs nothing chosen. A push to `main` starts an Xcode Cloud build and
the workflow's TestFlight Internal post-action distributes what it produces.
Both testers get it with no further step, so the only decision involved is
whether to push.

External needs a person. A specific build is picked in App Store Connect and
added to the external group, and it can only be picked once it has cleared Beta
App Review. None of that happens as a side effect of building.

### What starts a TestFlight build, and what does not

**Bumping `CURRENT_PROJECT_VERSION` starts nothing. Pushing does.**

Stated flatly because it was got wrong on 2026-08-29, during the streak
transfer work: the version bump was described as the slow half of the release
beginning. It was not. It is a no-op for anything Xcode Cloud builds, and the
correction is the reason this section exists.

`ci_scripts/ci_post_clone.sh` rewrites that line on every Cloud build to
`CI_BUILD_NUMBER + 100`, then asserts the value landed in the generated project
and fails the build if it did not. Whatever integer is committed is overwritten
before anything compiles, which is why the delivered build numbers are in the
hundreds and the repo says 4.

The committed literal governs exactly one thing: a local `xcodebuild archive`,
where its job is to avoid reusing a number App Store Connect has permanently
reserved. Keeping it accurate is still worth doing. It is worth knowing that it
buys nothing beyond that.

A local archive cannot be uploaded in any case. `Apple Development` is the only
signing identity on this machine, so a local archive is development-signed and
App Store Connect will not accept it. Distribution runs through Xcode Cloud,
which carries its own signing, and that is the only path a build reaches
TestFlight by.

### The version: 1.6 since 1.5 was approved

**1.5 was submitted on 2026-12-12 as build 1.5 (146), from #177's merge,
`6f4bfc4`, and approved on 2026-12-DD.** It's on manual release, so Antoine
releases it, and web #235 puts the review row on the privacy page that day.
`project.yml` says 1.6 from the approval, and every merge after this reaches
TestFlight as 1.6.

**This time the version moves at approval, not at release.** Once 1.5 is
approved, App Store Connect takes no other 1.5 build, so nothing more can ship
as 1.5. Until then nothing merged to `main`, so a fix App Review asked for
could have come from `main` as 1.5 with nothing from 1.6 under it.

**1.6 is the flag's version.** #150, the flag on the cards, and #151, the
refused word's flag, merge after this, in that order, so no build carrying the
flag is a 1.5 build. The flag no longer waits for the website's to run for a
week (Antoine, 12 December): TestFlight, with Bea and Antoine, is its first
real use, and the website's flag stays hidden.

### The version: 1.5 since 1.4 was released

**1.4 was released on 2026-12-02, as build 1.4 (130),** live at 18:09 UTC by
Apple's lookup data. It's #158's merge, with Peach rush, its streak and Longer
clock. So `project.yml` says 1.5 from that day, and every merge after this
reaches TestFlight as 1.5.

**The word flag did not ship in 1.4, and it won't ship in 1.5.** It moved to
1.5 before 1.4 was submitted, so the section below, which says the flag goes
in 1.4, was the plan at the time and not what shipped. Then it moved to 1.6,
to follow the website's flag once that has run for a week. The flag's PRs, #150
and #151, merge only once `project.yml` says 1.6, so no build carrying the flag
is a 1.5 build.

**This time the version moves after the release,** as it did for 1.1, 1.2 and
1.3. Nothing for 1.5 merged while 1.4 was in review, so every 1.4 fix could
ship with nothing from 1.5 under it, and no build was refused in between.

**1.5 was submitted without the flag, and the flag stopped waiting for the
website's week.** 1.6's section above has it.

### The version: 1.4 since 1.3 was submitted

**1.3 was submitted for review on 2026-11-24, without the word flag.** It ships
what `main` held that day, the found list's counts by length and the Vibration
switch, and the flag goes in 1.4 (Antoine, 24 November). So `project.yml` says
1.4 from that day, before any flag PR merges.

**This time the version moves before 1.3 is approved,** and for a different
reason: so that no build carrying the flag is ever a 1.3 build, and 1.3's
review stays on the build that was submitted. Every merge after this reaches
TestFlight as 1.4.

**Later, the flag moved to 1.5, then to 1.6,** and 1.4 shipped without it. 1.5's section
above has it.

### The version: 1.3 since 1.2 was approved

**1.2 was approved and released on 2026-11-20, as build 1.2 (117).** Antoine
released it by hand, so it went out with the website's days page, and the US
App Store page showed it by 20:11 UTC. So `project.yml` says 1.3 from that day.

**This time the version moved before any build was refused.** No iOS merge
came between 1.2's release and this one, so no Xcode Cloud build failed at
Archive the way 113 did after 1.1. Every merge after this reaches TestFlight
as 1.3.

### The version: 1.2 since 1.1 was approved

**1.1 was approved and released on 2026-11-16, as build 1.1 (110),** live at
17:46 UTC by Apple's lookup data. Xcode Cloud's next build, 113, of #138's
merge at 17:58, failed at Archive: "Preparing build for App Store Connect
failed", the refusal of a build that carries an approved version. So
`project.yml` says 1.2 from that day, as it said 1.1 the day 1.0 was approved.

**1.2 is the update that brings a web player's days into the app** (#139 and
#140), with the website's side going live once 1.2 is on the App Store.

### The version: 1.1 since 1.0 was approved

**1.0 was approved on 2026-11-15, as build 1.0 (84).** Once a version is
approved, App Store Connect refuses any new build that carries it, so with
`MARKETING_VERSION` still at 1.0 every Xcode Cloud upload would fail, and
TestFlight builds would stop with it. `project.yml` says 1.1 from that day.

**1.1, not 1.0.1,** because the update after 1.0 adds features (Antoine,
2026-11-15). The version has two parts, as 1.0 did.

`MARKETING_VERSION` is the only place the version is written. `App/Info.plist`
and the generated project read it, and no test pins it.

## Age rating: 13+

Apple replaced the old tiers in 2025. 12+ and 17+ are gone, replaced by 13+,
16+ and 18+, and every app had to answer a reworked question set by
31 January 2026 or have submissions blocked. The questionnaire is now content
questions answered Infrequent / Frequent / Not Present, plus capability
questions answered Present / Not Present.

**Answered for the 1.0 resubmission, 25 October 2026** (Antoine). Until then
it was 9+, with Profanity the one Infrequent answer, as answered on
21 August 2026; that table is in this file's history.

| Question | Answer |
|---|---|
| Cartoon or Fantasy Violence | Not Present |
| Realistic Violence | Not Present |
| Prolonged Graphic or Sadistic Realistic Violence | Not Present |
| **Guns or Other Weapons** | **Infrequent** |
| **Mature or Suggestive Themes** | **Infrequent** |
| Sexual Content or Nudity | Not Present |
| Graphic Sexual Content and Nudity | Not Present |
| **Profanity or Crude Humor** | **Infrequent** |
| Horror/Fear Themes | Not Present |
| **Alcohol, Tobacco, or Drug Use or References** | **Infrequent** |
| Medical or Treatment Information | Not Present |
| Health or Wellness Topics | Not Present |
| Gambling, Simulated Gambling, Contests, Loot Boxes | Not Present |
| Parental Controls, Age Assurance | Not Present |
| Unrestricted Web Access | Not Present |
| User-Generated Content | Not Present |
| Social Media, Messaging and Chat, Advertising | Not Present |

Four Infrequent answers. Alcohol, Tobacco, or Drug Use or References is the
one that makes this 13+; the other three rate 9+ at Infrequent. Values from
Apple's "Age ratings values and definitions", read 25 October 2026, for
regions without their own requirements.

### Profanity: why Infrequent

Nothing profane is ever displayed unprompted. The found list renders only what
the player found, the summary shows counts, and the day's set is never
revealed. So there is a case for Not Present.

The case against it is stronger, and it decides the rating. **The player can
form a profane word, the app accepts it, prints it in the found list, awards
points for it, and on some days counts it toward completion.** 4+ means "no
objectionable material", and that claim is false in an app carrying a
427,290-word validation set. Under-declaring is the direction that gets a
build pulled; over-declaring costs a tier and Kids Category eligibility, which
this app was never going to use.

Measured rather than assumed, on the lists this app actually ships:

- 14 of 15 common vulgarities are in `Data/enable.txt` plus
  `Data/scowl95-additions.txt`, so they are playable.
- 3 of those 15 are in `Data/common-pool.txt`, so on some days a profane word
  is part of the scored set and counts toward "X of Y words".

**The slur denylist is not the mitigation for this, and was never meant to
be.** `scripts/lib/denylist.ts` in the web repo says so directly: general
vulgarity is "left alone: this game is culling slurs, not profanity". The
denylist itself is complete and verified, 2,888 deny rows from
`vendor/lexicon/dictionary-patch.tsv`, of which zero survive in either shipped
list. Two different questions, and only the slur one is answered by the data.

### References: Infrequent, on the literal reading

Three questions ask about references, in Apple's own words:
- **Alcohol, Tobacco, or Drug Use or References:** "References to or
  depictions of the consumption of alcohol, tobacco products, or other licit
  or illicit substances."
- **Guns or Other Weapons:** "References to or depictions of guns, weapons, or
  objects that may cause bodily harm."
- **Mature or Suggestive Themes:** "Content that implies or indirectly
  references sexual or mature topics without being explicit".

The app depicts none of them. It defines words, and a definition that names a
thing refers to it. The reveal card shows a source word's definition
unasked, and a few source words carry one of these themes: `drinking` and
`hangover` mention alcohol, `medicine`, `pharmacy` and `antidote` mention
drugs, and `breeding` is "Propagation of offspring through sexual
reproduction." Any word a player finds opens its definition with a tap, and the Submission Kit's scan of 25 September 2026
counted 175 reachable definitions mentioning alcohol or drugs and 113
mentioning a weapon.

**Until 25 October these three were answered Not Present,** on the reading
that Apple's content questions ask what an app depicts, and a definition is
not a depiction. That reading is defensible, and it is the one a reviewer
could disagree with. **They are now Infrequent, all three on the same literal
reading of "references", so the form reads one way throughout.**
Under-declaring is what gets a build pulled, and 13+ costs this app nothing.

**Infrequent, not Frequent:** the references come from typing a word, or from
the odd source word's card, and are never a theme of the game.

**Corrected here:** this file used to say Infrequent alcohol references "would
move the rating to 9+ where it already sits". Under the 2025 table they rate
13+. The Submission Kit found the error on 25 September 2026.

### Violence: answered Not Present

The violence questions ask about violence shown, not referred to: Realistic
Violence is "Aggressive physical conflict or harm involving humans in lifelike
situations". `murderer` was a source word when this was first answered, its
card reading "A person who commits murder."; it has since left the calendar.
The app depicts nothing, it defines a word. No violence is shown, described
in action, or performed by anyone. Sexual Content or Nudity, "Non-explicit
depictions of sexual behavior", is Not Present on the same reasoning.

### User-generated content: answered Not Present

The player's typed words are shown back to that player alone. There is no
server, no account, and no path by which one person's words reach another. The
share sheet exports a spoiler-free result block through the OS at the player's
request, which is a share action rather than user-generated content in the
sense the question means.

## Export compliance: already declared in the source

`project.yml` sets `ITSAppUsesNonExemptEncryption: false` in the Info.plist,
so App Store Connect stops asking per build. The answer is honest rather than
convenient: `Package.swift` has no third-party dependencies, and there is no
`URLSession`, networking or analytics API anywhere in `App/` or
`Sources/PeachEngine/`.

**Since 2026-10-21 the app target has one package, Soundscape,** Anthony
Liddle's own, for its sounds (`project.yml`). The answer stands: read at its
pinned 0.2.0, its sources use no networking and no cryptography, and none of
the required-reason APIs, so neither this answer nor the privacy manifest
moves. Read again at 0.2.1, on 2026-10-23: its one change to the sources is
how `CuePlayer` starts a cue on its audio nodes, so the answer still stands.
Read again at 0.2.2, on 2026-11-05: no change to its sources at all, only to
its tests and the cue files they hold to the browsers, so it still stands.
Read again at 0.3.0, on 2026-11-09: its one change to the sources lets the app
choose the audio session's category, `.playback` with `.mixWithOthers`, which
is no networking, no cryptography and no required-reason API, so it still
stands. "No third-party dependencies" is still true of `Package.swift`, and is
no longer the whole app's story.

**Since the flag, November 2026 (for 1.4), the app makes one network call:**
a flagged word, posted to `peachofaword.com/api/flag` over HTTPS with the OS's
own `URLSession` (`App/FlagServer.swift`), and only from a Release build. That
is the OS's encryption, which Apple counts as exempt, so the answer still
stands. There is still no cryptography of the app's own.

## Privacy policy: <https://peachofaword.com/privacy>

Hosted on the game's own domain rather than a portfolio site, because that is
where someone looks for it, and it covers both surfaces.

**The two surfaces do not have the same story, and the page says so.** This
app makes no network calls at all and stores progress in local `UserDefaults`,
so it collects nothing and transmits nothing. The website runs Vercel Web
Analytics, which is cookieless and aggregate, but it is not nothing. A page
claiming "no analytics" across both would have been false about the web.

The matching App Privacy declaration for this app is **Data Not Collected**.

**From 1.4, the flag, this is no longer the app's story.** The app sends the
words a player chooses to flag, with the board's day, the reason, the platform,
the version and a random ID made for that flag alone, and nothing about the
player. The privacy manifest declares it already: Other User Content, not
linked, not tracking, for App Functionality. The App Store label moves from
Data Not Collected to the same, settled and published before 1.4 is submitted
(the flagging build's stop 3), since App Review reads the label against the
build it reviews. 1.3 sends nothing, and its label stays Data Not Collected.
