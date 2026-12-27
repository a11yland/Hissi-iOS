# Accessibility

Hissi tells people whether the elevators at Berlin and Brandenburg stations and at Deutsche Bahn stations across Germany work. It is built for wheelchair users, parents with strollers and everyone travelling with luggage, so accessibility is the core of the product, not an add-on.

## Accessibility priorities

**Target state** (shared by all Hissi products, see the [central accessibility policy](https://github.com/a11yland/Hissi/blob/main/policies/accessibility.md)): WCAG 2.2 Level AA is the required minimum for every change. Level AAA is a bonus goal: meet AAA success criteria wherever feasible (for example enhanced contrast of 7:1 for text, 1.4.6; target size of at least 44 by 44 points, 2.5.5; no timing, 2.2.3; visible focus not obscured at all, 2.4.12), but missing AAA alone does not block a release. Conformance has not been formally audited yet; the Known barriers section lists where the project falls short of this target.

What the code does today:

- **VoiceOver.** Icon-only controls carry labels (refresh, sort, appearance toggle, live status bell, favorite star, "Über Hissi" on the favorites, the back arrow "Favoriten anzeigen" in its place on the nearby and search screens). Decorative images and status symbols are hidden; the status is spoken as words. Tapping a station under "In der Nähe" opens a screen titled with its name (its elevators as the same rows, network subheaders as headings); a station with a single elevator opens that elevator directly. Rows and cards are combined into one element each (list rows speak one sentence, `MonitoredElevator.spokenRow`, the same as the widget rows), mode headlines, sheet titles and section titles ("In deiner Nähe" with its radius as one heading, "Letzte Suchen" — the system's disclosure, which speaks whether it is collapsed —, the search results' region and station headers, the "Favoriten zurückgesetzt" notice) carry the header trait, so the rotor's "Headings" reaches them, and network badges ("U", "S", "R") are spelled out as "U-Bahn", "S-Bahn", "Regionalbahn". Reordering favorites by drag is also offered as "Nach oben bewegen" / "Nach unten bewegen" accessibility actions, with the new position announced. The "Status wird aktualisiert …" banners are announced (`AccessibilityNotification.Announcement`). A refresh that can't reach some favorites leaves their last known status standing and shows a fixed notice under the "Favoriten" headline (`RefreshFailureNotice`: warning symbol, "Aktualisierung fehlgeschlagen" or "2 Aufzüge nicht aktualisiert", "Letzter Stand: vor 2 Std."), one VoiceOver element; it is announced when it appears and after every refresh the user asked for, never again on a routine poll that fails while it stands. Each affected row also carries the mark "Nicht aktualisiert" (sync symbol plus words, secondary text colour) until its next successful update, and the mark is part of the row's sentence ("S+U Pankow, Gleis 2/3, Außer Betrieb seit 3 Tagen, nicht aktualisiert"). Adding or removing a favorite — list swipe, search star or detail toolbar — is announced at high priority ("S+U Pankow, Gleis 2/3 aus Favoriten entfernt" / "… zu Favoriten hinzugefügt"); after the swipe "Entfernen" VoiceOver focus moves to the next row, the previous one when it was the last, or the empty state (`@AccessibilityFocusState`; announcement and focus not yet checked with VoiceOver on a device). So is a refresh's outcome (`RefreshAnnouncement`): a pull-to-refresh or the refresh button always answers, with "Aktualisiert, keine Änderung" or the status change in the live status alert's words ("Aufzug außer Betrieb: S+U Pankow"); a routine poll speaks only on a real status change. Back from an elevator's detail, focus returns to the row it was opened from: the detail is a `NavigationStack` push, and the system restores the focus on pop (not yet checked with VoiceOver on a device). The map snippet and the Look Around preview have their own labels and hints; at accessibility sizes the snippet is hidden from VoiceOver and Voice Control, because the "In Karten öffnen" row below it does the same.
- **No drag-only interaction.** Favorites can be reordered by long-press drag; "Reihenfolge ändern" in the sort menu shows up and down arrow buttons in every row (single tap, 44 pt; "Fertig" ends it; meanwhile a tap on the row opens nothing, the grip is hidden, and side by side the row whose elevator the detail column shows keeps its marker), and the rows offer "Nach oben bewegen"/"Nach unten bewegen" as accessibility actions. Each arrow names its row ("S+U Pankow, Gleis 2/3 nach oben bewegen"); the new position is announced ("… an Position 2 von 5"). WCAG 2.5.7 (`ContentView.swift`, `moveButtons`).
- **Undo for a removed favorite.** The swipe "Entfernen" shows a bar below the list with "Rückgängig" and a close button: part of the layout, so it never covers a row, and without a time limit (2.2.3). It goes away when it is closed, when another favorite is removed or when the favorites screen is left. "Rückgängig" puts the favorite back where it stood, announces it as added, moves the VoiceOver focus to its row and refreshes the status at once, so an old status never passes for a current one.
- **Voice Control.** Buttons use visible text where possible; the map snippet accepts "In Karten öffnen" and "Karte" as input labels (`accessibilityInputLabels` in `ElevatorDetailView`).
- **Dynamic Type.** Text uses system text styles. Layouts that would not fit at accessibility sizes switch to a stacked fallback via `ViewThatFits` (favorites headline, live status start buttons and the running live status' end button), icon columns scale with `@ScaledMetric` (`FeatureRow`), station names and statuses wrap to two lines, and recent-search chips are capped at the container width. The detail's map snippet grows with the text size (`@ScaledMetric`, 160 to 240 points); at accessibility sizes its two pills ("In Karten öffnen", "Meinen Standort anzeigen") leave the map and become rows below it. The live status sheet and the watch elevator page scroll when their content outgrows the screen, and the watch page has no line limits. In the landscape detail the station name leaves the bar's row and starts below it at accessibility sizes and wherever the list's actions share that bar (iPad, iPhone Duo's inner display), so it never runs into the toolbar.
- **Alerts sheet and bell (standing-alerts toggle on).** The bell's label carries its state: "Störungsalarme" (nothing on), "Störungsalarme an" (alerts on) or "Live-Status läuft" (running, wins), each with its own symbol. The sheet's title and the card titles ("Dauerhaft", "Für die Fahrt (Live-Status)") carry the header trait. Alerts state in words and a symbol ("An" with a check mark, "In den Einstellungen aus" with a bell-slash), never by colour alone. The notice above the cards (low power mode, restricted or denied background updates) is one element, its settings button a second one below it, so the reading order is notice, then cards.
- **Dark Mode.** Every colour is a light/dark pair in `Shared/Colors.xcassets`; the app follows the system and offers a session-only light/dark toggle in the toolbar. The watch uses a dark palette.
- **Differentiate Without Color.** Each status has its own shape (circle with check, square with question mark, cross; `ElevatorStatus.symbolName`) plus a word. Lock Screen and accessory widgets never rely on colour. The favorite star and map pin are lilac, not yellow or red, because those colours mean "unknown" and "out of service".
- **Contrast.** The tint, the status words and secondary text are 7:1 (AAA) on every ground, status symbols at least 3:1, and the white letters on network badges 7:1. The watch takes the same dark values from `Shared/Palette.swift`, with the red symbol's text variant for status words, so words and secondary text are 7:1 and symbols 3:1 on black and on the card surface. `HissiTests/Tests/PaletteTests.swift` reads the colour sets and the watch values and fails the build if any of these drop. Pills drawn over the map use an opaque background, because a translucent material guarantees no ratio.
- **Target size.** The alerts sheet's "Einschalten" and "Einstellungen öffnen" buttons, the "Letzte Suchen" header and "Letzte Suchen löschen", recent-search chips, the live status start buttons, the favorite star in search results and in the station view, "Einstellungen öffnen" when location access is denied, the map's "Meinen Standort anzeigen" pill, the live status sheet's "Fertig" and the "Verstanden" button of the reset notice are at least 44 points tall (`.controlSize(.large)` or an explicit frame).
- **Reduce Motion.** The map camera move after a location fix is unanimated when Reduce Motion is on. Other transitions are crossfades.
- **Feedback.** "Über Hissi" has a "Feedback" section right below the features, with two list rows of at least 44 points. "Barriere melden" opens the issue form of the shared tracker in the app's language, with app version, device and system prefilled; the form sets the `a11y` label for everyone (a `labels=` link only works for people with triage rights), maintainers add `iOS`. "Support und Kontakt" opens the support page on hissi.app with the e-mail address, for everyone without a GitHub account.
- **Alarm-Protokoll (standing-alerts toggle on).** "Über Hissi" ends with the test log of the alerts: one sentence with runs, alerts and the median delay, in words when there is no median yet ("noch kein Median"), and "Protokoll teilen". Unverified with VoiceOver on a device.
- **Widgets, Live Activity and Watch.** Every widget unit is one VoiceOver element with a full sentence (a row: station, elevator, status and how long it has held — "S+U Pankow, Gleis 2/3, Außer Betrieb seit 3 Tagen", units written out); Lock Screen widgets, complications and the Live Activity show the logo, never the app name, and VoiceOver never says "Hissi": the sentence names the subject ("2 Lifte außer Betrieb", "Keine Lift-Favoriten", "Lifte in der Nähe"). The Live Activity has labelled end and status controls; once an update is overdue or the live status has ended, every presentation (Lock Screen, watch, each Dynamic Island region) says so with words or a distinct symbol, never colour alone, and the marker is part of that region's VoiceOver sentence ("2 Lifte außer Betrieb, Status möglicherweise veraltet"). The watch app and complications have spoken labels, the nearby complication a hint, and both watch targets take one set of the palette's dark values (`Shared/WatchColors.swift`). Where StandBy, HomeView or CarPlay remove a widget's background (and in StandBy's red night mode), the widget switches to the palette's dark colours so text keeps its contrast on black.

The **Accessibility Nutrition Labels** declared in App Store Connect claim VoiceOver, Voice Control, Larger Text, Dark Interface, Differentiate Without Color Alone, Sufficient Contrast and Reduced Motion for iPhone and iPad, and the same set without Voice Control for Apple Watch. Every change must keep these claims true.

## Supported environments

- iPhone and iPad with iOS/iPadOS 18 or later, portrait and landscape
- iPhone Duo (iOS 27.1 SDK): outer and inner display in every pose; list and detail side by side wherever the width is regular (inner display, iPad, Mac), toolbars along the side where the system puts them
- Mac via Mac Catalyst (shares the iOS code; no Live Activity, no watch)
- Apple Watch with watchOS 10 or later, including complications and the Smart Stack
- Home Screen and Lock Screen widgets, StandBy, Live Activity and Dynamic Island
- App Shortcuts for Siri, Spotlight and the Shortcuts app
- CarPlay: saved stations with their status, drawn by the system's templates
- Languages: German (source) and English
- Assistive technologies the code is written for: VoiceOver, Voice Control (iPhone/iPad), Switch Control (through the same accessibility actions), Dynamic Type including accessibility sizes, Dark Mode, Reduce Motion

## Known barriers

All open items are tracked as [issues with the `a11y` and `iOS` labels in a11yland/Hissi](https://github.com/a11yland/Hissi/issues?q=is%3Aissue+is%3Aopen+label%3Aa11y+label%3AiOS), the tracker for both apps.

Tracked in [#5 Close the gaps behind the Accessibility Nutrition Labels](https://github.com/a11yland/Hissi/issues/5). The code fixes for contrast, the map input label, Reduce Motion, the four Larger Text spots and the banner announcement have landed; still open there:

- The reorder mode and the undo bar (added on 2026-12-26) have only been checked by a UI test in the simulator: VoiceOver (focus on the hint when the mode starts, on the headline after "Fertig", on the restored row after "Rückgängig"), Voice Control, a keyboard and the largest text sizes are unverified. A removal with the star in the detail view or in the search offers no undo.
- Voice Control on a device: swipe "Entfernen", the reorder actions, the recent-search chip context menu via "Show actions", search and the favorite star have not been verified.

Found in a code review and not yet covered by #5:

- **Larger Text, target size and headings, not yet checked with assistive technology** ([#6](https://github.com/a11yland/Hissi/issues/6), [#7](https://github.com/a11yland/Hissi/issues/7), [#8](https://github.com/a11yland/Hissi/issues/8)). The code fixes have landed (stacking "In der Nähe" header, map actions as rows below the map at accessibility sizes, scrollable live status sheet and watch elevator page, 44 pt targets, section titles as headers) and the iPhone screens were rendered in the simulator at AX5; still open: AX5 on a device, the watch elevator page at the largest watch text size, and the VoiceOver rotor's "Headings" on the search screen ("In der Nähe", "Letzte Suchen", region and station headers).
- **Alerts sheet, bell states and notice, unverified with assistive technology** ([#40](https://github.com/a11yland/Hissi/issues/40)). Not checked with VoiceOver on a device, nor with Voice Control or at the largest text sizes; the simulator build is all that has been run.
- **iPhone Duo, unverified**. Pose changes can't be scripted in the simulator, so the inner display (portrait and landscape) and the partially folded poses have only been checked by hand in Device Hub, never with VoiceOver; the outer display runs through the screenshot test. Not yet tracked as an issue.

- **CarPlay, partly verified**. The rows carry the status as shape and words (station first, then status) and "Aktualisieren" and "Route" are text buttons. Checked in a car with VoiceOver on 2026-12-26; the car's text size and a rotary knob have not been checked. Not yet tracked as an issue.

- **Station view from "In der Nähe", unverified with assistive technology**. The screen reuses the search results' rows, star and subheaders, and the navigation runs in a UI test; VoiceOver focus after opening it and after going back, and AX5, have not been checked on a device. Not yet tracked as an issue.

## Contributor expectations

- Every change meets WCAG 2.2 AA. Aim for AAA where feasible.
- Read this file before any UI change and update **Known barriers** when you add, find or fix one.
- Give every icon-only control an `accessibilityLabel`; hide decorative images; combine rows into one element with a sentence that makes sense on its own.
- Never convey status by colour alone. Use the status shape and word from `ElevatorStatus`.
- Use colours from `Shared/Colors.xcassets` / `Color.hissi…`, not `.secondary` or `.tertiary`. Add new text or symbol colours to `PaletteTests`.
- Use system text styles, no fixed font sizes in the app. Check the largest accessibility text size and offer a stacked layout where a row no longer fits.
- Make touch targets at least 44 by 44 points.
- Offer every gesture-only action (drag, swipe, long press) as an accessibility action too.
- Guard non-essential animation with `accessibilityReduceMotion`.
- Add `accessibilityInputLabels` when the spoken name of a control differs from its visible text.
- Test with VoiceOver and the largest text size on iPhone, and with VoiceOver on Apple Watch, before opening a pull request that touches UI.

## Reporting process

Report accessibility problems as an issue on [github.com/a11yland/Hissi/issues](https://github.com/a11yland/Hissi/issues) — the central tracker for both apps (website issues go to [Hissi-Web](https://github.com/a11yland/Hissi-Web/issues)). In the app, "Über Hissi" → "Feedback" → "Barriere melden" opens the issue form with app version, device and system filled in. The form sets the `a11y` label; maintainers add `iOS`. **Every accessibility issue must have the `a11y` label, plus `iOS` for this app,** so it can be found and triaged. Please include:

- device and system version (iPhone, iPad, Mac or Apple Watch)
- the assistive technology or setting in use (for example VoiceOver, Voice Control, text size)
- the screen or widget and what you expected to happen

If you do not use GitHub, write to the e-mail address on [hissi.app/support](https://hissi.app/support/) ("Support und Kontakt" in the app); the report will be filed as an issue for you.

## Ownership

The a11yland maintainers (Kobe) own the accessibility of Hissi. They triage `a11y` issues and decide on fixes and releases.

## Maintenance

- Review this file with every release and whenever an `a11y` issue is opened or closed.
- Keep **Known barriers** in step with the open `a11y` issues.
- Re-check the Accessibility Nutrition Labels in App Store Connect after a release that touches UI, and remove a claim if it no longer holds.
