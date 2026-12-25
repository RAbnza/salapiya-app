# Salapiya 1.0 plan

**Archived (Releasing 1.0, December 2026).** 1.0.0 shipped from this plan. Its rules and designs are in the main docs, each written in during its milestone, so this file is now the record of how they were reached: the findings, each milestone's "As built", and the decision log. iOS and Mac (§2), What you owe's change and `test-windows-installer.ps1` (§3) wait for a later version.

The version after 0.9 is 1.0. I started this file on 16 December 2026, the day after 0.9.0 shipped, for Salapiya on iOS and Mac. On 20 December I moved iOS and Mac to a later version, with none picked yet: I have no Mac, no iPhone and no Apple developer account, so I couldn't build or test either. 1.0 is now about a guided tour for people using Salapiya for the first time.

## Contents

- [1. Guided tour](#1-guided-tour)
- [2. iOS and Mac, later](#2-ios-and-mac-later)
- [3. Left from 0.9](#3-left-from-09)
- [4. Milestones](#4-milestones)
- [5. Decision log](#5-decision-log)

## 1. Guided tour

**Why.** My brothers and friends tried Salapiya, and as first-time users they didn't know what each section and tab is for. Finding their way around wasn't the problem: knowing what each part does was. They asked for a tutorial inside the app.

**What the docs already say.** PRODUCT_AND_FEATURES §12 wants "a tour you can replay" in Help, and lists the replayable tour as not built. Its acceptance scenario 8 says replaying help never creates data by accident. Getting started and Help's "Where do I start?" stay as they are: they help with the first records, and the tour explains the screens.

**What I picked (20 Dec).**
- **Two kinds of tour.** The **app tour** covers the frame: each section in one line, New, Go to and search, the bell, Profile and Settings, Hide amounts, and last, where to replay a tour. A **section tour** (Overview on Windows, Money, Debts, Groups, Life, History) explains that section's tabs and main actions. Each tour stays at 4 to 8 steps. *(Changed 21 Dec in milestone 3: a section tour goes through every tab and every card, as long as that takes; the app tour keeps to about 4 to 8.)*
- **The replay button.** A small tour button at the end of each section's header replays that section's tour. Settings › Help gets "Take the tour again" for the app tour. The app tour's last step points at the section's tour button, so the first tour shows where to find it again.
- **When it starts.** Right after a new profile opens (after Connect to Google, on a build that can connect), a small card asks "Want a quick look around?" with Show me and Not now. A section offers its own tour the first time it opens. Restored or downloaded profiles aren't asked, as with What's new, but the tour buttons still work.
- **A step.** The screen dims, one part is spotlit, and a card says what it does in a sentence or two, with Back, Next, Skip and "2 of 6".
- **Tap-through steps.** Some steps ask me to tap the real thing to carry on: open a tab, open New. These steps only move around the app. While a tour runs:
  - only the spotlit part takes taps; the rest of the screen is blocked;
  - nothing is saved: no record, draft or preference, except the tour's own "seen" marks;
  - no form opens, and a menu or sheet the tour opened closes when its step ends.

**Still to decide** (each in its milestone, §4).
- Each step's words, in the glossary's terms (DESIGN_SYSTEM §7).
- The tour button's icon, and where it goes on a phone, where a section has no header row.
- Tabs turned off in What to show: my lean is to leave them out of the tour.
- A new profile's sections are empty, so steps point at a tab and its empty state, not at rows. *(Changed 21 Dec in milestone 3: a section tour shows sample records instead, so every step points at a card with something in it.)*
- Whether the "seen" marks are per profile on each device, as What's new is, or sync with the profile.
- The spotlight: my lean is to build it in the design system rather than add a package.
- Light, dark and high contrast; Reduce motion; screen readers; keyboard (Esc skips, arrow keys step).

## 2. iOS and Mac, later

**What I want.** Salapiya on iPhone and on Mac, alongside Android and Windows, on the same stack (Flutter, PowerSync, Supabase, sqlite3mc).

**Why it waits.** I moved it out of 1.0 on 20 December, with no version picked. What I found when I looked:
- **The packages are fine.** Every package in pubspec supports iOS and macOS.
- **What's missing:**
  - the `ios/` and `macos/` folders;
  - the Apple side of the native channels: App lock's PIN hashing and privacy cover, opening a file in another app, launcher shortcuts, sounds, and on Mac the title bar;
  - fixes to about 45 platform checks in 17 files. Some treat "Android" as "phone" (Cue's haptics, the Profile tab), App lock says Windows Hello or fingerprint where it should say Face ID or Touch ID, and the shortcuts use Ctrl where a Mac uses ⌘.
- **To prove first:** sqlite3mc and PowerSync's own SQLite extension together on Apple; the database key in the Keychain of an unsigned Mac build; iOS's limit of 64 scheduled notifications.
- **What it needs:**
  - a Mac to build and debug. GitHub's macOS runners can build both apps for free but can't debug, and a Mac app can't be tested without one;
  - an iPhone to test on. A free Apple ID installs from Windows through Sideloadly or AltStore, but the app has to be re-signed every 7 days;
  - for using it every day on an iPhone, the Apple Developer account ($99 a year). A Mac build can go out unsigned and is opened through Privacy & Security › Open Anyway.
- **What I could do on Windows first:** the platform checks and wording, with widget tests that fake iOS and macOS, and a CI job that builds both apps. It isn't part of 1.0.

## 3. Left from 0.9

What 0.9 left for the next version (OPERATIONS_AND_RELEASE, 0.9.0's release history, "Not run" and "Left for the next version"). Life's tab row goes into milestone 4 (picked 20 Dec); the other two aren't in 1.0's milestones.
- **What you owe's change** for a debt that started during the period (Log a new loan, a card, a pay-later purchase) should count from its start. It needs a rule decision first.
- **Life's tab row** doesn't scroll the picked tab into view. Done in milestone 4, as far as tests can show: I couldn't make it happen on a 360-wide phone with all seven tabs, by a link, a swipe through every tab, a tap on a tab the edge cuts or a tour's tap-through, since `AppTabs` already brings the picked tab into view (0.9). A test in `shell_navigation_test` now covers those four; milestone 5 checks it by hand.
- **`test-windows-installer.ps1`** has never run: it needs a Windows account with no Salapiya on it.

## 4. Milestones

Six milestones, each one working session, built in stages so the app works after every stage. The order follows three ideas:
- the spotlight comes first and alone, so every tour is built on one tested piece instead of each tour inventing its own;
- the app tour comes before the section tours, because its last step points at the section's tour button, so that button has to exist first;
- the section tours are split in two by size: Money and Debts have the most tabs and forms, and Groups and Life have the most states (connected or not, Life's many tabs).

The tour's "seen" marks and the first-run question need no migration: they can be profile preferences, as Getting started's `started` is (per profile, on this device, in a backup, not synced). Milestone 1 picks where they go.

| # | Milestone | Scope | Depends on | Status |
| --- | --- | --- | --- | --- |
| 1 | The tour kit | The spotlight in the design system: the screen dimmed, a cut-out around the target, the step card beside it, Back, Next, Skip and "2 of 6"; tap-through steps where only the spotlit part takes taps and nothing is saved; a step left out when its target isn't on screen (a hidden tab, a narrow window); scrolling the target into view; window resizes and turning the phone; Esc and the arrow keys; screen readers; Reduce motion; light, dark and high contrast. Where the "seen" marks are kept. A gallery page and the demo. A Guided tour section in DESIGN_SYSTEM. In-house or a package is decided here (my lean: in-house) | — | Approved and committed 21 Dec (`49b4f08`) |
| 2 | The app tour | The tour button at the end of every section's header, and its place on a phone; "Want a quick look around?" after a new profile opens (after Connect to Google on a build that can connect), not for restored or downloaded profiles; the app tour on Windows (sidebar or rail, Go to, the bell, New, the profile card, Hide amounts, Settings and Help) and on Android (the dock, search, the bell, New, the profile sheet); its last step on the section's tour button; Help's "Take the tour again" | 1 | Approved and committed 21 Dec (`1429725`) |
| 3 | Money, Debts, Overview and History tours | Each section's tour, offered the first time it opens: every tab and every card on it, on sample records, tap-through to the tabs. Tabs turned off in What to show left out. The Overview's tour on Windows only | 2 | Approved and committed 21 Dec (`a307108`) |
| 4 | Groups and Life tours | The same for Groups (not connected, connected with no groups, with groups) and Life (each tab What to show has on); a Life and Groups sample for the tours, so the Overview's Life and Groups tabs, Summary's Today, Groups and At home cards, and History's Life and Groups parts come back into the sample with their steps; Life's tab row scrolls the picked tab into view (left from 0.9), which the Life tour's tab steps need. Grown on 21 Dec after I tried it: a lead on every section tour when the section is empty, the Groups tour walking from the groups into one, and a Plan tour for a group plan and its monthly report | 2, 3 | Approved and committed 22 Dec (`abcdaf1`) |
| 5 | Manual check | 1.0 built and gone through by hand on Windows and Android: every tour, the first-run question, the replay buttons, both platforms' frames, light, dark and high contrast, large text, the keyboard, a screen reader spot check; fixes for what it finds. First, two found trying milestone 4, fixed before the checks: a tour card's button whose words wrap to two lines reads left-aligned ("Open House renovation"), and should be centred; with Hide amounts on, a plan's Monthly report doesn't open, so the Plan steps stop there | 4 | Approved and committed 24 Dec (`7bad939`) |
| 6 | Releasing 1.0 | Version 1.0.0, What's new 1.0 (a profile updated from 0.9 isn't asked, so the notes point at the tour buttons), docs, signed release, this plan archived with each milestone's As built | All | Built 25 Dec 2026; released as `1.0.0+22` |

**As built (milestone 1, the tour kit, 21 Dec 2026).** Picked in the banner on 20 Dec, every choice the recommended one; built and approved 21 Dec, after I went through the gallery's tour on the spare emulator. Committed 21 Dec (`49b4f08`). The rules are in DESIGN_SYSTEM §5 (Guided tour, the component gallery, four decision-log rows) and DATABASE (1.0: guided tours, no schema change).
- In-house, no package: `kit/tour.dart` (`TourHost`, `TourTarget`, `GuidedTour`, `TourStep`, `TourStep.tapThrough`, `startTour`, `TourRouteGuard`), `kit/tour_view.dart` (the dim, the barrier, the card and its placement) and `kit/tour_gate.dart` (`TourGate`, `TourMarks`).
- The host wraps `MaterialApp.builder`'s child around `WindowChrome` in `app.dart`, so it's in the real and demo builds; nothing starts a tour there yet. The gallery's MaterialApp has its own.
- Seen marks are the `tours` profile preference. The demo keeps them in memory on `PrototypeSession`.
- Nothing saved: the stores' five write paths check `TourGate`; `_persist` repeats the last save with only `tours` changed; `TourRouteGuard` on the root and the shell's content navigator closes any route a step didn't open.
- Differs from the plan, found in the code: preferences are one JSON rewritten on any settings change, so blocking taps alone wasn't enough (hence the gate); the layer has to sit above the navigator, not in its overlay; the tour takes every key so Ctrl+N and Ctrl+K wait; Back and Esc reach it through a route of its own on top; locking the app interrupts a tour. A step pointing into a menu or sheet keeps counting toward "2 of 6" while the step that opens it is on screen.
- For milestone 2: a dialog the app opens by itself during a tour (What's new, an update notice) would be closed by the guard, so the first-run question has to come after What's new.
- Tests: `test/guided_tour_test.dart` (19: stepping, a missing target, a resize, tap-through, the button, nothing saved, popups, keyboard, Back, screen readers, Reduce motion, motion, high contrast, the gallery's tour on Android wide and narrow and on Windows, the stores refusing), `consistency_sweep_test` (17), and the gallery test in `design_system_kit_test` (2).

**As built (milestone 2, the app tour, 21 Dec 2026).** Picked in the banner on 21 Dec, every choice the recommended one except New, which I wanted opened in the tour. Approved after I checked the tour buttons on Windows, and committed 21 Dec (`1429725`). The rules are in DESIGN_SYSTEM §5 (Guided tour, Cards and headers, three decision-log rows), PRODUCT_AND_FEATURES §12 ("What 1.0 builds of this") and DATABASE (1.0: guided tours).
- `lib/app/app_tour.dart`: `AppTourScope` (the shell gives the sections and Help a way to start a tour), `SectionTourButton` (a compass, "Take a tour"), `appTour` with the approved words, `askForTour`.
- The tour button ends each section's header row: after the quick actions on Windows, at the end of the context row on a phone. Until milestones 3 and 4 it starts the app tour.
- The app tour has 9 steps, one over 4 to 8: New taps through on both platforms and one step inside says what's in it, and a phone's profile taps through to its sheet for Settings and Help. Windows below 600 works like a phone for the profile and has no sidebar step.
- "Want a quick look around?" is a dialog, asked once right after Create profile: `LocalBootstrap.connectNext` sets `offerTour` on the new session (in memory) after Connect to Google's step, and the shell asks after What's new, unlocked, with nothing over it. Answered is the `ask` entry in `tours`.
- Help's card "Take the tour again" closes the pages, waits for them to go, then starts the app tour.
- Differs from the plan, found in the code: plan §1 said "a small card" for the question, but that's where a new profile's Getting started card is, so it's a dialog; a phone's app bar has no room for a fifth button, so the phone's tour button is in each section's context row, and Groups with no group gets a row holding only the button; the "new profile" flag can't be stored, because `tours` travels in a backup; `ShellNavigation.pageRoutes` lets Help's replay wait for the pages' exit; Help's card is an `OverviewCard` like the page's other cards.
- Tests: `test/app_tour_test.dart` (14: the button on every section on both platforms, the tour at Windows wide, rail and below 600 and on a phone, New's menu and sheet, the profile sheet, nothing saved, a section turned off, Groups-only, the question once, Not now, waiting under a page, Help on both platforms), two in `test/onboarding_form_test.dart` on a real store (a created profile is asked once, with `ask` in its marks; a reopened one isn’t), the New menu's keyboard test in `title_bar_test`, `guided_tour_test` and `consistency_sweep_test`.

**As built (milestone 3, Money, Debts, Overview and History tours, 21 Dec 2026).** Picked in the banner on 21 Dec, every choice the recommended one. Approved after I tried the rebuilt builds, and committed 21 Dec (`a307108`). After I tried the first build I wanted every card in each tab covered, on sample data for a new profile; that rework is the second half of this note. The rules are in DESIGN_SYSTEM §5 (Guided tour: the four step tables and the first-time offer; Tabs: `tourIds`; two decision-log rows), PRODUCT_AND_FEATURES §12 and DATABASE (1.0: guided tours).
- `lib/app/section_tours.dart`: `moneyTour`, `debtsTour`, `overviewTour` and `historyTour` with the approved words; the tab sentences are built from what's on show. Targets are wrapped where Money, Debts, the Overview, Planning and History draw them, with no layout change.
- Tap-through to tabs: Money's Activity and Planning, Debts' Schedule and Payments (Windows), the Overview's Spending. A tour starts on the section's first tab at the top and goes back there when it ends. The Overview keeps its tab itself, so the shell builds it anew for that.
- The tour button starts the section's own tour on the Overview, Money, Debts and History; Groups and Life keep the app tour.
- The first-time offer, `SectionTourOffer`, is a notice under the tabs with Show me and Not now:
  - who gets it: only profiles with `ask` in `tours`;
  - when it shows: once the app tour, the first-run question, What's new, the lock and any page are out of the way;
  - what's saved: the tour's id, as it shows.
- Steps per tour:
  - Money: 7 on Windows, 6 on a phone;
  - Debts: 7 on Windows, 4 on a phone (the plan said 5; a phone has no quick actions and no Payments tab);
  - the Overview: 6 for a new profile (5 below 600, where What you chose isn't on Summary), 5 with an account;
  - History: 4.
- Differs from the plan, found in the code:
  - `AppTabs` had no way to point at one tab, so it got `tourIds`.
  - The kit's "2 of 6" counted only steps on screen, so a tab change made it skip and repeat. Now:
    - steps after a tap-through count while it shows;
    - a tap-through counts only when what it taps is there;
    - steps counted before a tap keep counting.
  - Back doesn't undo a tab tap-through.
  - The Overview reports its tabs to the shell for the tab sentence (`AppTourScope.shownTabs`).
- Tests:
  - `test/section_tours_test.dart` (18): every tour on Windows at wide, rail and below 600 and on a phone; the sentences; a tab turned off; a new profile's empty states; tap-through by the card and by the tab, with nothing saved; starting from another tab; Groups and Life still the app tour; the offer once, Show me and Not now, never over the first-run question, the app tour, What's new or a page, and not for a profile without `ask`;
  - `test/app_tour_test.dart` (14): its button tests use Life or Groups, and the marks include the offer;
  - `onboarding_form_test`'s two tour tests on a real store;
  - `guided_tour_test` (19), `consistency_sweep_test`, and the Tabs and gallery tests in `design_system_kit_test`.

Reworked the same day, picked in the banner, every choice the recommended one; the step words were approved in the plan:
- **Every tab and card.** One tour per section walks through every tab in turn and every card on it. The kit got `TourStep.chapter`: the card shows "PLANNING · 3 OF 11", each chapter counts on its own, and Done is only on the tour's last step. On a chapter's first step, when it taps through to a tab, the rest of the chapter counts even past a step on screen before the tab opens (the header's actions).
- **On sample data, always.** `lib/app/tour_sample.dart`: `TourSample`, an in-memory switch the shell turns on before a section tour and off however it ends, and `sampleMoneySource`, `sampleDebtsSource` and `sampleOverviewSource`, from `demoOverviewSnapshot` built in memory, cached per day. Complete, nothing waiting, Hide amounts and the amount format followed, every action a no-op. Money, Debts, the Overview and History's index read it while it's on. The demo's file list became `DemoFiles`, shared with it.
  - `GuidedTour.label`: a "Sample data" tag on every step card, read by screen readers; the first step adds a sentence about the sample.
  - Getting started, What you chose, a phone's Needs you row and the drafts count are left out while it shows, so the sample never marks Getting started done.
  - Life and Groups are left out of the Overview and History while it shows; milestone 4 adds their sample. With Money off, a groups-only Overview keeps its own cards and has no sample.
- More `TourTarget`s around cards the screens already draw, in Money's seven tabs, Debts and the Overview, with no layout change. A step whose card isn't drawn drops out.
- Steps per tour: Money 65 on Windows, 58 on a phone; Debts 17 and 10; the Overview 21; History 4. The plan said about 63, 21 and 13, and about 20.
- The offer's words: "A tour with sample records shows what each tab and card is for." and History's "A tour with sample records shows how to find what you did."
- Differs from the plan: the test with a profile's own account ("Mine") became one on a new empty profile, because widget tests run on demo profiles, whose records are the sample's own, and a real profile can't be built there.
- Tests: `test/section_tours_test.dart` reworked (22): every tour at each width and on a phone, each chapter counted 1 to n; the sample's coverage and no-op actions; Hide amounts; a new empty profile on both platforms touring on the sample, saving nothing and getting its own screens back; Life and Groups out and back; Skip hiding the sample; plus the tap-through, button and offer tests. `guided_tour_test` (20) adds chapters and the tag.

**As built (milestone 4, Groups and Life tours, 21 Dec 2026).** Picked in the banner on 21 Dec, every choice the recommended one; the step words were approved as written. Approved and committed with what was grown after it on 22 Dec. The rules are in DESIGN_SYSTEM §5 (Guided tour: the sample's Life and Groups part, the Groups and Life tables, the Overview's and History's steps back, the offers; Option picker; two decision-log rows), PRODUCT_AND_FEATURES §12 and DATABASE (1.0: guided tours).
- `lib/app/section_tours.dart`: `groupsTour` and `lifeTour` with the approved words, `lifeTabsSentence`, `GroupsStart`; `SectionTours` maps Groups (`groups`) and Life (`life`). `overviewTour` has its Life and Groups chapters and Summary's Today, Groups and At home again, and the groups-only words.
- The sample (`lib/app/tour_sample.dart`): Life from `demoLife` over the sample's money dues, its groceries and meals in memory; Groups from the demo build's groups, opened on the Household, with their tools and files in memory. `TourSample.prepare()` loads what's async before the gate turns on. `SharedHub.source()`, `group()`, `toolsFor()` and `files`, `lifeSource`, `groceriesOf` and `mealsOf` read it while it's on; `SharedHub.own()` keeps the profile's groups for the shell's own readers.
- Every profile tours the sample's Household; with no group of its own the first step says how to start one (sign in first if not connected). A groups-only Overview tours the sample's groups with its own words.
- The buttons: every section's starts its own tour; the app tour is Help's. The offers: "New to Groups?" and "New to Life?", and the one-tab Overview's words changed.
- Targets: Life's tab row and each tab (`life-tab-…`), its quick actions and pill, every card on Calendar, Tasks, Groceries, Meals, Learning, Books and Career; Groups' tab row (`groups-tab-…`), switcher and quick actions, every card on its nine tabs; the Overview's Life and Groups cards and Summary's last row.
- Steps: Groups 45 on Windows, 41 below 600 and 39 on a phone; Life 55 and 47 with all seven tabs, 44 and 39 with Groceries and Meals off; the Overview 41 (38 without Groceries and Meals). The plan said about 45 and 40, 56 and 47, and 41.
- Differs from the plan, found in the code:
  - A tab's tap-through step counts the rest of its chapter, because the tab isn't open yet. Cards a tab doesn't draw then dropped later, and "1 of 12" became "2 of 10". So each tab's chapter now lists only the cards it will draw, by platform, by the window's width (the shell measures the content area: the cards' grid, and Polls & Questions and Notes beside their list) and by what the sample holds; the Overview's Life steps follow the Life tabs chosen. Four approved Groups steps aren't in it, because the sample never draws them: Done and finished, Took a place, Open invite codes, and Waiting or refused.
  - `DashboardGrid` didn't see a tile inside a `TourTarget` as a tile, so a phone stopped pairing tour-marked tiles and their set's labels weren't measured together. That was milestone 3's Money and Credit tiles too. It looks through a `TourTarget` now.
  - A group's Tasks add form threw at Windows below 600: a dropdown's menu items got a negative width when its field was narrower than the check's room. It was there before the tour; the tour's walk found it. `OptionPicker` clamps it at zero.
  - The sample seeds Meals once with a flag: a Future kept across widget tests never answers in the next test's zone.
  - Life's tab row: no fix, since I couldn't reproduce it (§3).
- Tests:
  - `test/section_tours_test.dart` (28): Groups and Life at wide, rail and below 600 and on a phone, each chapter counted; Life with Groceries and Meals on, on both platforms; the first steps' words and the sentences; Life and Groups back in the Overview and History; a new profile with no group, on both platforms, saving nothing and getting its own Groups back; a groups-only Overview on the sample; every button its own tour; the offers for Groups and Life;
  - `test/app_tour_test.dart` (14): the app tour starts from Help, and the buttons start their section's own;
  - `test/shell_navigation_test.dart` (17): Life's tab row keeps the picked tab in view;
  - `test/design_system_kit_test.dart` (76): a tour-marked tile still pairs;
  - `consistency_sweep_test` (17), and the screens' own: `overview_dashboard_test` (54), `history_page_test` (21), `life_dashboard_test` (57), `career_dashboard_test` (34), `progress_dashboard_test` (29), `groceries_widgets_test` (21), `meals_widgets_test` (16), `shared_dashboard_test` (155), `shared_b_dashboard_test` (126), `shared_b_people_test` (191), `group_tools_test` (51).

**As built (milestone 4 grown: leads, the walk into a group, the Plan tour, 22 Dec 2026).** I tried the first build on Windows and the spare emulator. It looked right, but a tour on an empty section showed the sample with no word that it's what the section looks like once something's in it, Groups dropped me inside a group without showing how I'd get there, and a group plan, the part of Groups with the most in it, had one step. Picked in the banner on 21 Dec, every choice the recommended one, and done inside milestone 4 before its approval. The rules are in DESIGN_SYSTEM §5 (Guided tour: the lead, pages in tap-through, the Groups rows, the Plan tour, its offer; three decision-log rows), PRODUCT_AND_FEATURES §12 and DATABASE (`plan`).
- The tour kit: `TourStep.lead`, a first step on the app as it is, uncounted and untagged, whose Show me runs what it's given and moves on; left out, its action run first, when its target isn't there. A tap-through with `opens` can open a page in the sections now, not only a menu or sheet; each route keeps the step that opened it, the tour waits up to 5 seconds for a step inside a page to draw, and Back on a page's first step (the card's, or Android's) closes the page and goes back to the step that opened it.
- Leads: every section tour starts with one (`sectionLead`, `withLead`), on the section's empty card (`money-lead`, `debts-lead`, `life-lead`, `overview-lead`, `history-lead`, `groups-lead`), so only an empty section shows it. Groups' words follow where the profile stands, not connected or no group, and replace the no-group sentences on its first step.
- The Groups tour opens on the sample's groups (`SharedHub.sampleChoosing`, which leaves the profile's own choice alone): Create or join, Archived or left, then the first group's card taps through to the Household. 48 steps on Windows, 44 below 600 and 42 on a phone.
- The Plan tour (`planTour`, id `plan`): Plans, New plan, House renovation's page card by card and its monthly report, 14 steps on Windows and 18 on a phone. It starts from a plan page's compass (`PlanTourButton`), "Tour a sample plan" on the No plan yet card, and "New to plans?" (`PlanTourOffer`) the first time Plans or a plan opens. The Plans tab marks the first plan paid over months (`group-plan-months`).
- Found while testing, then fixed on 22 Dec when I asked: the monthly report on Windows below 600 overflowed by 120 px, because the wide table's fixed columns (the label, the first figure and Total) were wider than the window. It was there without a tour; the Plan tour's walk at 560 found it. `WideTable` now fits its width: the label column gives up width first (labels end in an ellipsis, down to 96 × the text scale) while one month still shows, and narrower than that the whole table scrolls sideways with its labels whole. On the demo's House renovation that's the labels shrinking around 720 and the whole table scrolling at 560. `group_tools_test` has both.
- After trying it again (banner 22 Dec, every choice the recommended one, still inside milestone 4):
  - The Plan tour ended on Groups' list of groups: going to Groups' start closed the group I had open. Tours no longer go through Groups' own start, and every tour, a section's, a tab's and the Plan tour, ends where it started; the Plan tour opens the plan's page again when it started there (`TourReopen`).
  - One set of plan steps (`planSteps`): starting from a plan's compass sent me back to the list of plans, and the Plans tab's steps and a plan's were different. Now the Groups tour's Plans chapter and the Plans tab's own tour walk into House renovation, its page and its report, and a plan's compass opens the sample plan where mine was and tours the same steps, then opens mine again. Groups grows to 60 steps on Windows, 56 below 600 and 58 on a phone; a plan's compass tour is 11 and 15. The tour kit counts a step in a page an earlier counted step opens, so a tab's tour that opens a page counts right from its first step.
  - A tab's own tour: once a section's tour has been seen (the mark already saved: finished, skipped or offered), its compass opens a menu, Tour this tab or Tour all of the section. A tab's tour is its chapter alone (`tabTour`), from the tab I'm on. The Overview reports its tab to the shell (`AppTourScope.currentTabs`) and opens on a given one (`startTab`).
- Tests: `guided_tour_test` (20); `section_tours_test` (38), with the leads on an empty profile on both platforms, the plan steps from a plan and from the Plans tab on Windows and a phone, Back closing a page, the plan offer and each tab's own tour; `app_tour_test` (14), `shell_navigation_test` (17), `group_tools_test` (53, the monthly report at 720 and 560), `design_system_kit_test` (76), `overview_dashboard_test` (54), `credit_widgets_test` (16), `consistency_sweep_test` (17).

**As built (milestone 5, manual check, started 23 Dec 2026).** Picked in the banner on 23 Dec. The two bugs from milestone 4 are fixed, and the manual check is done, except for what's listed as not checked below.
- **The two-line button.** `AppButton`'s label had no alignment, so once it wrapped its lines started at the left. It's centred in the kit's button, so every button that wraps gets it, not only the tour card's.
- **Hide amounts and the monthly report.** The button worked and the page opened, but to one "Amounts hidden" card with none of the tour's steps in it. The tour waited 5 seconds, then ended, and the Groups tour lost every tab after Plans.
  - The sample shows its figures whatever Hide amounts says, my idea in the banner: `tour_sample.dart`'s five sources, and `TourSample.hides` and `TourSample.amount` for the few widgets that read the session themselves (Groceries' words, the Overview's At home and Groceries cards). My own records stay hidden.
  - Outside a tour, a plan's report and Credit & Installments' keep their rows and months, each figure "Amount hidden", without "Keeper covering" and the months below zero.
  - The tour kit closes a page that has no step to show and goes on with what comes after it.
- Every other tap-through already worked with Hide amounts on; tests now walk them all.
- Tests, 347 in ten files, all passed on 23 Dec: `section_tours_test` (every section tour with Hide amounts on, on Windows and a phone; the plan steps from a plan and from the Plans tab), `guided_tour_test` (a page with no step to show), `app_tour_test` (the app tour with Hide amounts on), `group_tools_test` and `credit_widgets_test` (each report hidden, shown and hidden again), `design_system_kit_test` (the wrapped label), `history_page_test`, `overview_dashboard_test`, `groceries_widgets_test` and `consistency_sweep_test`.
- **What the manual check found**, all fixed on 24 Dec. Three went to the banner first: the step card over titles, Back with a menu open, and words breaking in the middle.
  - A phone's pinned tabs and dock: the light went over them, and a card taller than the page could scroll to under the title bar.
  - The step card covered the title of a tall card. That card goes to the top now, with the step over its end.
  - "2 of 11" broke over two lines at large text.
  - On Windows, a tour left every tab it had opened in Back and Forward (`ShellNavigation.keepHistory`).
  - On Android, Back with a menu open went back a tab behind it, or left the app from Money's start. Not only in tours: every menu.
  - Words broke in the middle ("28 Dec 20/26", "Upcomin/g", "Mediu/m") in row details, status pills and a group task's Priority (`DetailText`, `AppTable`'s pill width, the add row).
  - Hide amounts didn't reach a group page that was already open. A plan's monthly report kept "Amount hidden" after I showed amounts again, and the other way round it would have kept them on show. `SharedHub` passes it on now.
  - Stepping the app tour with the arrow keys left the New menu open to the end, over the last step's button.
- Seen and left alone:
  - With amounts hidden, a plan's Payment accounts say "Not available yet" where "Amount hidden" would be clearer.
  - On Windows, History and Recent say "Not available yet" as the amount of things that have none, like starting a plan.
  - A phone's Files tour goes to Your files before Needs your attention, which sits above it.
  - At 200% text on Windows, the title bar's sync pill cuts its words off and the rail's Groups badge covers its icon. Both are older than 1.0.
- Checked on: the spare emulator with a throwaway local profile, the Windows demo (wide, rail and below 600), and my real Windows profile, where only the tour buttons and Help's replay were pressed.
- Not checked by hand: TalkBack's and Narrator's speech, a Windows contrast theme, and the Pixel. The first-run question and the offers were checked on Android only. Tests cover the contrast colours, what a screen reader is given, and the first run on Windows.
- Tests on 24 Dec, all passed: 557 in 17 files after the banner's fixes, then the files the last two fixes touch: `app_tour_test`, `guided_tour_test`, `shell_navigation_test` and `section_tours_test` (108), `group_tools_test`, `credit_widgets_test` and `consistency_sweep_test` (90). `word_breaks_test` is new.

**As built (milestone 6, Releasing 1.0, 25 Dec 2026).** Picked in the banner on 25 Dec: all five things milestone 5 saw and left alone are fixed before the version, and the screenshots are retaken.
- **What would have failed CI.** The same fault as 0.9's first run: `local_store.dart` imports the tour's write gate, and the gate imported Flutter for its `ValueNotifier`, so the crash tests' workers (P1 2, P2 2, P5 4) couldn't start. The gate is plain Dart now, with its own listeners. Ten files (6 in `lib`, 4 in `test`) weren't formatted; they're a commit of their own.
- **The five, fixed:**
  - With amounts hidden, a plan's payment accounts and their months, its keepers and pledges say "Amount hidden". Budgets already had one "Amounts hidden" card. A phone's budget row with no budget said "Not available yet" even with amounts on; it has nothing there now.
  - Something with no amount shows a dash in a Windows table (picked over a blank): History and Recent, and three more tables with the same fault, Groceries' Your lists, a group's things and a plan's bought items.
  - A phone's Files tour goes to Needs your attention before Your files.
  - The title bar's sync status is only its icon when its words don't fit (picked over a pill that keeps its size).
  - The rail's count keeps its size at large text, as the bell's does.
- **Version:** 1.0.0+22; `verify-release-source.py` passes. Nothing under `services/`, `contracts/`, `windows/` or `android/` changed since 0.9.0.
- **Docs:** the README, PRODUCT_AND_FEATURES §12, DESIGN_SYSTEM (1.0's log rows marked approved with their dates, five new rows, the title bar, the rail, History, amounts, the Files tour), ARCHITECTURE §11 (Guided tours), DATABASE, OPERATIONS_AND_RELEASE (the 1.0.0+22 entry, Developer Mode), DEVELOPMENT_HISTORY. This plan moved to `docs/archive/`.
- **Screenshots:** 0.9's 24 moved to `docs/archive/screenshots-0.9/`, and the same 24 retaken from the demo with `readme_screenshots_test.dart` on Windows, each looked at. The README's captions still fit. Developer Mode was off: the plugin links from an earlier build were still there, so it wasn't needed.
- **Noted, not fixed:** `localCreateProfile` in `test/local_money_journey.dart` doesn't answer "Want a quick look around?". Only the native tests in `integration_test/` use it, and CI doesn't run those, but they'd probably stop there the next time I run them. `tool/make_sounds.dart` isn't formatted; CI doesn't check `tool/`.
- **Tests (25 Dec, all passed):** `release_notes_test` 22, `section_tours_test` 47, `app_tour_test` 17, `shell_navigation_test` 19, `history_page_test` 21, `groceries_widgets_test` 22 and `consistency_sweep_test` 17 (165 in one run); `group_tools_test` and `title_bar_test` (75); `guided_tour_test` 26; the crash tests P1 2, P2 2 and P5 4; and 597 in 22 files that use the frame and the kit 1.0 changed. `flutter analyze` on `lib`, `test` and `integration_test`, CI's format check, `verify-release-source.py` and a link check over the changed docs: clean.
- **Release (25 Dec):** PR #11 passed CI (2,936 tests) and was merged as `723a87c`, and CI passed again on `main`. I built the Windows setup and the APKs from that commit, and signed the APKs and the manifest. `salapiya-v1.0.0` was published from a draft that already had all six files. The update from 0.9.0 inside the app worked on the emulator and on this PC, and a new profile's question and offers worked on the emulator. OPERATIONS_AND_RELEASE's 1.0.0+22 entry has how it went.
- **Still not checked by hand:** TalkBack's and Narrator's speech, a Windows contrast theme, and the Pixel on 1.0.0.

**Every milestone:**
- reads its sections of this plan and the main docs it changes before starting;
- starts with a short build plan checked against the code (what changes per stage, the files, anything the code says differently from this plan), asks its questions in the question banner, and waits for my go before building. A new or changed screen gets one banner question with two to four layout choices, each with a text mockup for Windows and Android. A tour's step words are shown in the banner for me to approve before they're built;
- runs `flutter analyze` on the changed paths and only the tests it names;
- writes its approved rules into the named docs, and an As built note under its row here;
- updates the handoff;
- ends with the manual checks for me. The first-run question needs a new profile, so it's checked on the spare emulator (`Medium_Phone_API_37.0`) with a throwaway local profile; my real Windows profile and `Salapiya_Pixel_9_API_37` are look-only, where only the replay buttons are tried;
- once I've approved the build, ends with the kickoff prompt for the next milestone, written from where things actually stand;
- isn't committed until I approve the diff. The work goes on `update/1.0`.

## 5. Decision log

| Date | Decision |
|---|---|
| 16 Dec 2026 | Started the 1.0 plan, about iOS and Mac support. Details to come. |
| 20 Dec 2026 | Moved iOS and Mac out of 1.0 to a later version, none picked: I have no Mac, iPhone or Apple developer account to build and test with. What I found is in §2. |
| 20 Dec 2026 | 1.0 is a guided tour, after my brothers and friends said a first-time user doesn't know what each section and tab does. Picked: a short app tour plus a tour for each section; a tour button in each section's header and "Take the tour again" in Help, with the app tour's last step pointing at the button; new profiles are asked first, and restored and downloaded ones aren't; some steps tap through to the real screen, but a tour never changes or adds data. |
| 20 Dec 2026 | Six milestones (§4): the tour kit, the app tour, Money/Debts/Overview/History tours, Groups and Life tours, a manual check, Releasing 1.0. No test round with first-time users before the release; my manual check only. Life's tab row goes into milestone 4. Approved the same day. |
| 21 Dec 2026 | Built milestone 1, the tour kit, from the banner's picks of 20 Dec: in-house; seen marks in the `tours` preference; the card with "2 of 6" and Skip on top; a ringed rounded cut-out; taps outside do nothing; a tap-through step's button named for the action; input blocking plus a write gate; the demo build gets the host only. |
| 21 Dec 2026 | Milestone 2, the app tour, picked in the banner: the tour button at the end of each section's header row, starting the app tour until a section has its own; the step words as written, with New opened in the tour and a phone's profile sheet, 9 steps; "Want a quick look around?" as a dialog, answered kept as `ask` in `tours`; Help's "Take the tour again" as a card above Search help. |
| 21 Dec 2026 | Milestone 3, the Money, Debts, Overview and History tours, picked in the banner: the step words as written, with tap-through to Money's Activity and Planning, Debts' Schedule and Payments, and the Overview's Spending, History show-only; a tour starts on the section's first tab and goes back there; the first-time offer is a notice under the tabs, right after the app tour for a new profile, only on profiles made on 1.0, and offered is the tour's id in `tours`, saved as it shows. |
| 21 Dec 2026 | Reworked milestone 3 after trying it: a section tour goes through every tab and every card, one tour per section with the card naming the tab and counting within it, however long; it always shows sample records, with a "Sample data" tag on the card; Life and Groups wait for milestone 4's sample. Changes "each tour stays at 4 to 8 steps" (now the app tour only) and "steps point at a tab and its empty state" in §1. |
| 21 Dec 2026 | Milestone 4, the Groups and Life tours, picked in the banner: the step words as written; every profile tours the sample's Household, with a sentence on starting its own when it has no group; a groups-only Overview tours the sample too; "New to Groups?" and "New to Life?" with the Money tours' sentence. |
| 21 Dec 2026 | Built milestone 4. A tab's steps are only the cards it will draw, so "2 of 10" holds from the tab's step; four Groups steps the sample never draws are out. `DashboardGrid` looks through tour targets, fixing milestone 3's tiles too. Life's tab row couldn't be reproduced; a test covers it. Waiting for my approval. |
| 21 Dec 2026 | Grew milestone 4 after trying it, picked in the banner: every section tour starts on the section's own empty card when it has nothing yet, saying the sample is what it looks like after, with Show me; the Groups tour opens on the sample's groups for every profile and walks into the Household; a group plan gets its own tour, its page and its monthly report, from a plan's compass, an empty Plans tab and an offer. Done before milestone 4's approval, one commit. Built 22 Dec. |
| 22 Dec 2026 | Fixed the monthly report's overflow on Windows below 600 inside milestone 4: `WideTable` shrinks its label column to fit, then scrolls whole when even that doesn't. |
| 22 Dec 2026 | Grew milestone 4 again after trying it, picked in the banner: a section's compass offers this tab or all of it once its tour has been seen; every tour ends where it started, the Plan tour reopening the plan's page. |
| 22 Dec 2026 | Merged the Plan tour into Groups' Plans chapter, picked in the banner: one set of plan steps; a plan's compass starts inside the sample plan and opens mine again after; the offer stays on the Plans tab and a plan's page. |
| 22 Dec 2026 | Approved milestone 4 and committed it. Two things found trying it go to milestone 5, fixed before its checks: a tour button's two-line words left-aligned, and the Monthly report not opening with Hide amounts on, which stops the Plan steps. |
| 23 Dec 2026 | Milestone 5's two fixes, picked in the banner: a wrapped button label is centred in the kit; a tour's sample shows its figures with Hide amounts on; both monthly reports keep their rows with each figure hidden; a tour goes on past a page with no step to show. On Windows, checks that change settings use the demo build, so my real profile stays look-only. |
| 24 Dec 2026 | Milestone 5's manual check, with three picks in the banner: a card with no room for the step beside it goes to the top so its title shows; Android's Back closes an open menu first, everywhere; the words that broke in the middle are fixed now rather than later. The rest it found was small and fixed as it went (§4). |
| 24 Dec 2026 | Approved milestone 5 and committed it (`7bad939`). The five things it saw and left alone wait for a decision at the start of milestone 6. |
| 25 Dec 2026 | Releasing 1.0's choices, in the banner: all five of milestone 5's noted items go in before the version; a dash where a Windows table has no amount, in three more tables too; the sync status only its icon when its words don't fit; the rail's count keeps its size; all 24 screenshots retaken and 0.9's archived; the spare emulator's "S" profile kept in a snapshot before the signed APKs go on it. |
