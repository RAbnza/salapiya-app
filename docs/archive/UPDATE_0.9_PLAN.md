# Salapiya 0.9 plan

**Archived (Releasing 0.9, December 2026).** 0.9.0 shipped from this plan. Its rules and designs are in the main docs, each written in during its milestone, so this file is now the record of how they were reached: the findings, each milestone's "As built", and the decision log. What you owe's change for a debt started during the period waits for the next version.

The version after 0.8 is 0.9. On 27 November 2026 I moved two 0.8 milestones here, App lock and Notifications, so 0.8 could ship without them. On 11 December 2026, after a week of using 0.8 for my own debts, I added what I found: debts I was already paying are hard to enter, Divide evenly gets the monthly amount wrong by a centavo, Needs your input won't clear, prefilled amounts have to be deleted before typing, and a lot of things don't line up. A manual pass the same day, on the phone and on Windows, confirmed them and found more. The order of the work is in §12. This file is local and untracked (in `.gitignore`) until I'm ready to commit it.

App lock's and Notifications' full ideas are in the archived 0.8 plan, [docs/archive/UPDATE_0.8_PLAN.md](UPDATE_0.8_PLAN.md), §3.18 (App lock) and §3.2 (Notifications), which stay there as the record. The rules they need, R10 and R4, are approved in principle but not written into the main docs yet.

## Contents

- [1. App lock](#1-app-lock) (was 0.8 milestone 17)
- [2. Notifications](#2-notifications) (was 0.8 milestone 18)
- [3. Debts I was already paying](#3-debts-i-was-already-paying)
- [4. Payment amounts that match the lender](#4-payment-amounts-that-match-the-lender)
- [5. Needs your input and the schedule forms](#5-needs-your-input-and-the-schedule-forms)
- [6. Amount fields](#6-amount-fields)
- [7. Alignment and spacing](#7-alignment-and-spacing)
- [8. Other things still needed](#8-other-things-still-needed)
- [9. Paid payments in Schedule](#9-paid-payments-in-schedule)
- [10. Motion and sound](#10-motion-and-sound)
- [11. The manual pass](#11-the-manual-pass)
- [12. Milestones](#12-milestones)
- [13. Decision log](#13-decision-log)
- [14. Before releasing: Profile in Settings, onboarding, the Available money chart](#14-before-releasing-profile-in-settings-onboarding-the-available-money-chart) (milestone 9.5)
- [15. What's new after an update](#15-whats-new-after-an-update) (milestone 9.6)
- [16. Windows manual check](#16-windows-manual-check) (milestone 9.7)
- [17. Releasing 0.9](#17-releasing-09) (milestone 10)

## 1. App lock

**What I want.** A PIN to lock the app, with fingerprint or Windows Hello.

**Design (3.18, rule R10).**
- **Turning it on:** Settings › Security › App lock (Settings' fifth tab): a 6-digit PIN entered twice, then optionally fingerprint or Windows Hello. Off by default.
- **When it locks:** every launch; after a time in the background (Immediately, 1 minute by default, 5 or 15 minutes); Lock now in the profile menu.
- **While locked:** a lock screen covers everything (the logo, "Salapiya is locked", the PIN pad or the biometric prompt), with no name, amount or record. Windows' title bar controls still work. Sync, reminders and downloads keep running. Notification taps and sign-in links wait until it's unlocked.
- **App-switcher preview:** hidden on Android 13 and later (`setRecentsScreenshotEnabled(false)`); older Android uses the secure flag, only while the lock is on.
- **The PIN:** PBKDF2-HMAC-SHA256, a random 16-byte salt, at least 200,000 iterations (about half a second on the device). Salt, count, hash and the wrong-try counter go in `flutter_secure_storage` per profile; never in the database, a backup or sync.
- **Wrong PINs:** after 5, a 30-second wait, doubling up to an hour, surviving a restart. Nothing is ever wiped.
- **Forgot PIN:** biometrics; a fresh Google sign-in with the profile's own account; for a local-only profile without biometrics, remove and restore from a backup (said before turning it on).
- **What it isn't:** access control only. The database keeps its own key in the OS store (ARCHITECTURE §11).
- **Package:** `local_auth` (Flutter team, offline, no assets), only for biometrics; Android's `MainActivity` becomes a `FlutterFragmentActivity`, checked against the open-file channel and app links.

**Stages.** PIN; lock screen; when it locks; fingerprint and Windows Hello; app-switcher preview; Forgot PIN; the Security tab. The frontend audit (F18): on a phone this may be the time to make Settings a list of rows; not required.

**Files.** `pubspec.yaml` (`local_auth`), new `lib/app/app_lock.dart` and `lib/profile/security_tab.dart`, `lib/app.dart`, `lib/app/shell.dart` (Lock now), `MainActivity.kt`, `lib/p0/google_auth_proof.dart` (re-auth). **Local data:** secure storage only. **Server:** none.

**Rules written.** R10 into ARCHITECTURE §11; a Security section in DESIGN_SYSTEM.

**Tests.** New `app_lock_test.dart`: only the hash and salt stored; the wait after 5 tries, doubling, surviving a restart; locking after each background time; links queued until unlock; Forgot PIN paths with fakes. Plus `profile_tabs_test.dart`.

**Manual checks.** Android: fingerprint on, locked after 2 minutes away, blank recents preview, the wait after 5 wrong PINs. Windows: Hello unlocks, Lock now, the window still moves and closes. A reminder tapped while locked opens after unlocking. Forgot PIN on a connected profile.

**Risks.** `FlutterFragmentActivity` touching the open-file channel and app links (checked by hand). Locking mid-form: the page and its draft stay under the lock screen.

**Already waiting on it in 0.8:** launcher shortcuts say "with App lock it unlocks first" (DESIGN_SYSTEM, App shell); Settings says Security joins with the app lock.

**As built (milestone 8, App lock, 13 Dec 2026).** Approved and committed 13 Dec (`0444375`). R10 is in ARCHITECTURE §11; the screens are DESIGN_SYSTEM's Lock screen and Profile and settings (Security, Settings on a phone).
- `lib/app/app_lock.dart`: `AppLock` (one for the app, like `LaunchActions`), the record (`LockRecord`, v1 JSON at `salapiya.applock.v1.<profileId>`), `OsLockVault` and `MemoryLockVault`, `OsPinHasher` (the `salapiya/lock` channel's `pbkdf2`, Dart's PBKDF2 if the channel's missing), `OsBiometrics` on `local_auth` 3.0.3, `OsLockPrivacy`. Under `flutter test` the vault is in memory, because OS secure storage never answers there.
- `lib/app/lock_screen.dart`: `AppLockGate` (in `LocalBootstrap`, in place of the shell at launch; a `LockRoute` on the root navigator later), `LockScreen`, `PinEntry`, Forgot PIN. `title_bar.dart` empties the bar while locked; `app.dart` keeps Esc and Alt+← away from what's under it.
- `lib/profile/security_tab.dart`: Security, Set up App lock, Change PIN, Choose a new PIN, Turn off. `profile_data.dart` and `profile_page.dart`: Security as the fifth tab, and Settings as rows on a phone (F18). `shell.dart`: Lock now in the profile menu, sheet and Go to; Security in Go to; shortcuts and reminder taps held through `whenUnlocked`; `openSettings` opens a phone's list with the tab's page on top.
- Trips: `AppLock.trip` wraps the file pickers and file openers (`file_access`, `import_flow`, `money_details`, `career_documents`, `group_files`), the picture chooser, a backup's save and open windows (`profile_actions`), Google's account list and the browser sign-in (`connected_runtime`) and the installer (`update_install`). `connected_runtime` gives `google_auth_proof` a hold, so a sign-in link waits while locked unless it's Forgot PIN's own; `local_runtime` deletes the record when a profile is removed.
- Android: `MainActivity` is a `FlutterFragmentActivity` with the `salapiya/lock` channel (`pbkdf2`, `privacy`); `styles.xml` and its night copy have AppCompat parents. Windows: the runner answers `salapiya/lock`'s `pbkdf2` with `BCryptDeriveKeyPBKDF2` (`flutter_window.cpp`, `bcrypt.lib` in CMakeLists).
- Differs from this section and the build plan:
  - Lock after is a radio list with what each choice does, not the segmented control picked for the Security tab (the option picker rule; "5 minutes" fell off a 412-wide phone).
  - Android's hash is a PBKDF2 loop over the platform's HmacSHA256, not `SecretKeyFactory`, which took 1.8 to 2.8 s for 200,000 iterations on the emulator against about 0.4 s for the loop. It matches the published vectors (c = 1 and 4,096). The emulator sets new PINs at 250,000 iterations. Windows isn't timed yet (below).
  - Opened files: nothing arrives as one today (`salapiya/open_file` only sends a file out, and nothing passes a file to the app), so there's nothing to hold.
  - A trip Salapiya makes itself gets 5 minutes away before it counts, so a file picker with Immediately doesn't lock.
- Tests: `test/app_lock_test.dart` (26, new): what's kept and that no PIN is, the 200,000 floor and the published vectors, the wait after 5, doubling, the hour cap and a restart, each Lock after with a fake clock, Lock now, trips, a shortcut, an invite link, a reminder and a sign-in link held until unlock, the lock screen's layouts, the wait counting down, Forgot PIN's three paths, a page and its draft kept under a later lock, and an away lock showing without a fade. `profile_tabs_test.dart` has a Security and phone Settings group (4); `shell_parity_test.dart`'s settings row now expects Settings › Notifications as two pages. `profile_tabs_test`, `consistency_sweep_test`, `shell_parity_test` and `shell_navigation_test` pass, run one at a time.
- Emulator check (13 Dec, `Medium_Phone_API_37.0`, the local-only Test profile, a debug build with the p2 defines): Set up with the fingerprint; the fingerprint prompting on launch and on Lock now; Lock now from Security and from the profile sheet; 5 wrong PINs, the 30-second wait doubling to 60, the countdown, the wait surviving a force-stop, the fingerprint working during it; a blank Recents preview from the home screen; locked after more than a minute away with 1 minute, and at once with Immediately; a file picker trip with Immediately not locking; Google's account list opening and cancelling on the FragmentActivity without a lock; a launcher shortcut (Add task) and `salapiya://join/K7M2QXP` held and opened after unlocking; a draft kept under a lock from time away; no page flashing on return. It found, and I fixed: the countdown stood still (the error line held the first wait); a held shortcut's page didn't open (it ran while the lock screen was still fading out, so the shell wasn't on top); a lock from time away faded in; "use fingerprint" lacked "your".
- Not checked yet: a reminder tapped while locked on the emulator (the test covers it), Forgot PIN's Google path (the Test profile isn't connected), and Windows. The Windows runner hasn't been compiled: `flutter run -d windows` stops at "Building with plugins requires symlink support" until Developer Mode is on, so Windows Hello, Lock now on Windows and the BCrypt timing wait for me.
- Left on the spare emulator: a screen lock PIN 1111, an enrolled fingerprint, App lock on the Test profile (PIN 246810, fingerprint on, Lock after 1 minute), and an Add task draft, "Draft".

## 2. Notifications

**What I want.** Much more detailed notifications on Windows, and the bell as a real notification panel.

**Design (3.2, rule R4).**
- **What may show** (per device, Settings › Notifications), with plain names and an example of each: Private (today's words, the default); What it's about ("Debt payment due today · Car loan"; Career reads "Career follow-up", no company); What it's about, with amounts ("₱3,500.00 due today"). Notes, contacts and company names never show. Include the date stays. Held at Private while the app lock is on.
- **Windows toast:** the type on the first line; the title, when, and the amount if allowed on the second; buttons Open, Snooze 1 hour, Dismiss. **Android:** the same words, actions Open and Snooze. One code path.
- **The bell panel:** Needs attention (today's rows, the update row from 0.8, payments confirmed for me) and Coming up (overdue and the next three days: debt and card dues, recurring items, tasks, events, follow-ups, my group tasks, meal prep days), at most six rows, then See all. Amounts follow Hide amounts. The bell's Coming up, Android's Needs you line and the Windows Overview's Due and overdue read one list, so they can't disagree (frontend audit).
- **No new package:** `flutter_local_notifications` 22.3.3 already does Windows buttons and longer text.

**Stages.** What may show and the text builder; toasts with buttons; the bell's two groups on both platforms.

**Files.** `lib/life/native_notifications.dart`, `device_reminders.dart`, `reminder_data.dart`, `lib/app/shell_tools.dart`, `title_bar.dart`, the Settings Notifications tab. **Local data:** the device preference in `life_device`. **Server:** none.

**Rules written.** R4 into DESIGN_SYSTEM (Life: Reminders, now in Settings).

**Tests.** New `notification_text_test.dart` (every level for every type; no company for Career; amounts only at the third level; Private while locked). Plus `p5_reminders_test.dart`, `shell_parity_test.dart`, `title_bar_test.dart`.

**Manual checks.** Windows: What it's about, with amounts; a debt due today shows both lines and three buttons; Snooze brings it back in an hour. Android: the same, and the private version on the lock screen with the app lock on. The bell lists a due card, a task and a meal prep day, nearest first, with See all. Hide amounts hides its amounts.

**Risks.** Toast buttons in the unpackaged Windows app need the existing AUMID and toast CLSID (OPERATIONS_AND_RELEASE). A missing button is the failure, not a crash.

**Order.** After App lock, which it defers to.

**As built (milestone 9, Notifications, 14 Dec 2026).** Approved and committed 14 Dec (`8795e5a`), with the defaults under "Differs" below. I approved it before the device checks, which are still mine to do. R4 is in DESIGN_SYSTEM (Life: Reminders and preferences, the title bar's bell, the Cue table, 5 decision-log rows), ARCHITECTURE §12.2 and PRODUCT_AND_FEATURES §5.
- Banner picks (14 Dec), all the recommended ones: What may show as a radio list in its card; the bell's panel kept, with amounts on Coming up's dues; the chime as Android's channel sound and Windows' own sound on toasts; Snooze recorded by Salapiya, Dismiss Windows' own.
- `lib/life/notification_text.dart` (new): `NotificationLevel`, `notificationText` (the one builder), `fireDateOf`, `ReminderPayload` (the key, then the OS id, words and sound as JSON) and `readReminderPress` (Android's `actionId` or Windows' `snooze:`/`open:` prefix).
- `device_reminders.dart`: `show` in the reminder preferences (Private by default); `locked`, `sounds`, `name` and `watch` from `LifeController.startReminders`, which `local_runtime` gives `AppLock.instance` and the settings; the words' hashes in `life_device` (`reminder:texts`) so a change of words sets reminders again; `snoozeFromNotification` and the queue taken at each look. `life_controller.dart` has `debtNameOf` (moved from `LocalReminders`).
- `native_notifications.dart`: one `schedule` with the words and sound; Windows as raw XML with Open, Snooze 1 hour (background activation) and Dismiss (`system`), falling back to a plain toast; Android channels `salapiya_reminders` (the chime from `res/raw/chime.wav`, kept by `res/raw/keep.xml`) and `salapiya_reminders_quiet`, the old `salapiya_private_reminders` deleted; Open and Snooze actions; `reminderActionInBackground` (Android); `snoozedBeforeOpening` (Windows, from `main.dart` with `-ToastActivated`, before `runApp`); `SnoozeQueue` (`reminder_snoozes.json` in app support). `AndroidManifest.xml` has the `ActionBroadcastReceiver`.
- `reminders_tab.dart`: What may show; `LifeReminders.held`. The bell: `LifeSource.comingUp` (overdue, then today and three days, Show on Calendar ignored for money and Life records), `ComingNotice.amount` and `_NoticeRow`'s `MoneyAmount`; `shell.dart`'s `coming()` and so the Needs you line read it.
- Differs from this section and the build plan:
  - The bell's groups existed since 0.8. "Today's rows" in this section are 0.8's counts, and payments confirmed for me, the update row, meal prep days and my group tasks were already there. Needs you keeps its name.
  - Windows needed no runner change: a toast's Snooze with Salapiya closed is handled in `main()` before `runApp`, so no frame is drawn and the window never shows. That relies on the runner showing the window only on the first frame; if it flashes, that's the fallback.
  - Groceries, Meals and Group tasks still follow their own Show on Calendar switches in Coming up, because those switches are how they're turned on.
  - Learning and Books read "due" like tasks; a Career step that isn't a follow-up names its kind; a cook day reads "Meal prep" with the plan's name.
  - Include the date used to reach only new reminders; now it, like the level, sets the others again.
- Tests: `test/notification_text_test.dart` (9, new): every level for every type, Career without its company, amounts only at the third level, Private while locked, when and the date, the payload, a press read the same from both platforms, and the Windows toast's lines, buttons, escaping and sound. `p5_reminders_test.dart` (+3, 14 in all): the words following the level, App lock and Sounds and setting again only on a change; Snooze from a press opening nothing and Open going to the item; a queued snooze recorded, another profile's left, and across a restart. `shell_parity_test.dart` (+2, 39 in all): Coming up as one list with Show on Calendar off, and its amounts with Hide amounts. `life_dashboard_test.dart`'s Reminders group's two wording checks updated (16 pass). `title_bar_test` passes (16).
- Not checked yet: everything on a device. Windows Developer Mode is still off (14 Dec), so the Windows build and its checks wait for me.

## 3. Debts I was already paying

**What I want.** Most of my debts were already running when I started using Salapiya. Adding one should let me say what the lender's papers say: the original amount, how many payments there are in all, how many I've already paid, how many are left, the monthly amount and what I owe now. Then it should look like a loan I'm partway through, not a new one.

**What 0.8 does.** Add a debt asks for What you owe now, One payment or several?, How often, the next due date and How many payments are left. Original principal and Principal left are under More details, in words I wouldn't use. Nothing asks how many payments I made before. So, for a loan I'm 5 payments into out of 12:
- the progress reads "0 of 7 payments logged" and the bar has 7 steps, not 12 with 5 done;
- on Windows, What you owe shows "↑35.0% since Mon, 30 Nov" and the chart's Since end of Nov says ₱31,862.46 Added, because debts I already had count as new borrowing on the day I entered them;
- my debts carry the due day in their names ("GLoan - Due 9th", "GLoan - Due 16th", "GLoan - Due 25th"), because the list gives nothing else to tell them apart.

**Design (approved 11 December).**
- **First question:** "Is this a new loan, or one you're already paying?" A new loan goes to Log a new loan, which already exists; that also answers why New has both Add a debt and Log a new loan.
- **Already paying** asks, in this order: Debt name, Lender, Type; the monthly amount as the lender bills it; payments in all (the term); payments already made; when the next one is due. Original amount is optional, in plain words ("What you borrowed"), out of More details.
- **What the app works out and shows before saving:** payments left (in all minus made), the last payment (see §4), and what that leaves you owing. What you owe now is filled in from those and stays editable, because the lender's statement wins. If they disagree, it says by how much and lets me keep my figure.
- **Payments before tracking** are one line on the debt ("5 payments before you started tracking"), not payment records: no money leaves an account, nothing shows in Activity, and they never count as evidence of a payment. The bar shows 12 steps with the first 5 marked as before tracking; progress reads "5 of 12 · 7 left".
- **Charts and badges:** a debt added this way is an opening balance on its start date, not borrowing on the day I typed it. What you owe over time and the "since" badge leave it out of Added.
- **Rows:** each debt row shows its due day and payments left ("Due every 25th · 7 left"), so names don't have to carry them.

**Rules to write.** DOMAIN_RULES: payments before tracking are a statement from me, never a payment record or money movement; an opening balance doesn't count as new borrowing. This fits M04 (existing-debt setup) in PRODUCT_AND_FEATURES. Before building, I need to check whether the debt record's values can carry term, made-before and original amount without a migration; if a migration is needed it's additive only.

**Files (likely).** `lib/finance/finance_screen.dart` (the debt form and `debtCadenceInputs`), `lib/finance/debt_rules.dart`, `lib/finance/debt_data.dart` (progress), `lib/finance/debt_cards.dart` (rows, bar), the What you owe chart and badge.

**Tests.** Rules tests for payments left, the last payment and the owed check; a widget test for the form's two paths; progress and chart tests showing before-tracking payments and no Added jump.

**As built (milestone 3, 11 Dec 2026).**
- The first question is a two-option segmented control at the top of Add a debt, "A new loan" · "Already paying", with "A new loan opens Log a new loan." under it. Nothing else shows until it's answered, not even Review. A new loan replaces the page with Log a new loan, carrying the name, lender, type and notes. A draft or a form opened with values starts on Already paying.
- Payments before tracking are one value on the debt, `paymentsBefore`, saved only when it's 1 or more and checked in `planDebt` (a whole number, 1 to 239, Add a debt only). The term is `paymentsBefore` plus the schedule's rows, worked out, never stored. No migration and no streams: `p4_command` has no key allowlist for a debt's values, and corrections keep old values.
- Rules in `debt_rules.dart`: `debtPaymentsLeft` (in all 1 to 240, left at most 120), `debtAlreadyPaying` (the worked-out figure, the amounts through `debtSameAmounts`, the difference), and `debtOpeningsBetween` / `debtOpeningsCount` for what Add a debt records put on What you owe. The remaining rows keep the lender's numbers ("Installment 6" onward).
- The form works out one summary line, fills What you owe now until I type in it, and then shows the difference with a "Use ₱…" button. There's no split choice in Already paying: the same amount each time, with the payment boxes numbered from the lender's count. Original principal reads What you borrowed.
- `DebtProgress` gained `before`, `total`, `done` and `left`; with no payments before tracking every figure reads as it did. `SegmentBar(before:)` draws those steps in the new `priorStep` token. The progress line reads "5 of 12 · 7 left · ₱… to pay"; the Payoff card adds "5 payments before you started tracking" and About this debt "Paid before tracking".
- What you owe over time keeps its line as recorded. "Since end of …", the badge and both How it's worked out sheets add the openings since that month end, so an opening balance is never Added; a note under the figures says how much and for how many debts. Every Add a debt record counts this way, old ones too.
- Rows show "Lender · Due every 25th · 7 left" under the name (`debtUnderName`). On a phone the line breaks only between its parts, so a long lender doesn't leave the status alone on a line.
- The two §8 wordings: the Payoff card's "Last payment · If every payment is made as scheduled", and What this did on an Add a debt record, "What you owe +₱…" and "Owed before tracking ₱…" without a minus (`RecordEffect.cash` became `signed`). The form's Review says "Owed before tracking" too, and shows money answers as amounts ("₱1,984.67", not "1984.67").
- Found in the manual check and fixed before review: the phone row's wrapping, Review's "Opening balance · Decreases by", unformatted amounts on Review, and Review showing before the first question was answered.

## 4. Payment amounts that match the lender

**What's wrong.** Divide the debt evenly rounds each payment down to the centavo and puts the leftover on the last one (`debtSplitAmounts` in `lib/finance/debt_rules.dart`). Lenders usually do the opposite: each payment rounded up, the last one smaller. The total is the same but every monthly figure is off by a centavo, so nothing matches the statement.

| Debt | Salapiya 0.8 | The lender |
| --- | --- | --- |
| ₱29,166.65 over 7 | ₱4,166.66 × 6, last ₱4,166.69 | ₱4,166.67 × 6, last ₱4,166.63 |
| ₱5,000.00 over 3 | ₱1,666.66, ₱1,666.66, ₱1,666.68 | ₱1,666.67, ₱1,666.67, ₱1,666.66 |
| My GLoan - Due 25th, ₱23,816.01 over 12 | ₱1,984.66 × 11, last ₱1,984.75 | ₱1,984.67 × 11, last ₱1,984.64 |

The help under How are the payments split? says "The same each time, or different amounts", but the same-each-time option (`equal`, already in `debtSplitModes`) isn't offered when adding a debt. Different amount each time works, but means typing every payment, and it then sets off Needs your input (§5).

**Design (approved 11 December).**
- **How are the payments split?** gets three options:
  - **The same amount each time** (first, the default): I type the lender's amount, ₱4,166.67; the app makes the last payment whatever is left and says so before saving ("6 payments of ₱4,166.67 and a last one of ₱4,166.63"). If the amount times the count is more than I owe by a full payment or more, it says the count or the amount is wrong.
  - **Exceptions:** some lenders change more than the last payment. On a 12-payment loan, payments 1 to 10 can be the same while 11 and 12 are each a few centavos off. So the same-amount option lists every payment, and I can tap any one to type the amount on my statement. Payments I don't touch keep the regular amount; the last one fills in what's left unless I've typed it. Under the list the total is checked against what I owe: "Adds up to ₱23,816.01 ✓", or "₱0.12 more than you owe" so a typo shows before saving. Once saved and confirmed, these amounts don't set off Check amounts again (§5).
  - **Divide evenly:** rounds each payment up to the centavo and makes the last one smaller, the way lenders do.
  - **Different amount each time:** as now, plus "Fill the rest with ₱X" once some are typed.
- **Review lists every payment** (date and amount) instead of "₱4,166.66 to ₱4,166.69 each", with dates as "15 Dec 2026", not "2026-12-15".
- **Open question:** some lenders bill whole pesos. A "round to whole pesos" choice may be worth it; I'll decide after seeing more statements.

**Files.** `lib/finance/debt_rules.dart` (`debtSplitAmounts`, `debtCadenceRows`), `lib/finance/finance_screen.dart` (`divideSummary`, the split input), the review and success notes.

**Tests.** The three examples above as rules tests; a same-amount schedule with payments 11 and 12 changed, and its total check (matches, too much, too little); the review showing every payment; existing schedule tests still pass with the new rounding (saved schedules keep their saved amounts; only new ones use the new rule).

**As built (milestone 2, 11 Dec 2026).**
- Rules in `debt_rules.dart`: `debtSplitAmounts` rounds each payment up and makes the last smaller (the three examples above exactly); `debtSameAmounts` gives the same amount each time, any changed payment, and the last as what's left; `debtTotalDifference` is the total check. When what's left would be nothing or less, Review says the count or the amount is wrong ("more than you owe by a full payment or more"). A last payment bigger than the others is shown, not blocked.
- Saved schedules keep their amounts without any work: a schedule stores its rows, and nothing recomputes them from `splitMode`. A rules test saves a 0.8 even schedule (₱1,371.42 × 6, ₱1,371.48) and reads it back unchanged.
- No migration and no streams: the server's cadence check (`plan_budget_series_base`, `20261126005800`) already accepts `equal` with `installmentAmount`, and nothing on the server recomputes splits.
- The form: How are the payments split? is a radio list with a line under each option, The same amount each time first and chosen. Its payments are amount boxes whose hint is the regular amount (`AmountField(hintAmount:)`), the last one's what's left; past 12 the rest fold. The changed amounts live in the form only (`paymentChanges`) and aren't saved as a value; the rows are. Different amount each time has Fill the rest. Add a debt, Log a new loan and Set schedule share it.
- The schedule saves `splitMode: equal`, the regular amount as `installmentAmount`, and `amountsConfirmed`, since the amounts are typed from the statement. `amountsVary` counts `equal` with a changed payment besides the last as varied, so only a schedule without the date would ask.
- Review lists every payment (date and amount), folding past 12 to the first 3, the changed ones and the last. The summary reads "11 payments of ₱1,984.67 and a last one of ₱1,984.64 · monthly · 15 Dec 2026 to 15 Nov 2027"; the saved note leads with it. The saved page doesn't repeat the list.
- Edit schedule didn't change (its dates and Payment dates; amounts on Update amounts), and round to whole pesos stays open, both picked in the banner.
- The regular-amount hint is computed, so `consistency_sweep_test`'s placeholder check (literal hints only) didn't need a change. `FormMoreDetails` and `ReviewFold` gained a key and an `onChanged` for the folds.

## 5. Needs your input and the schedule forms

**Check amounts never clears (bug).** `debtTasks` in `lib/finance/debt_data.dart` adds "Each payment has its own amount · Check amounts" whenever a schedule's amounts vary and the next payment is overdue, due today or due soon. Nothing records that I checked. Update payment amounts refuses an unchanged save with "No amounts were changed." in the error tone, so the row stays until the payment passes. It happens on my real profile (GLoan - Due 16th) and happened on a test debt seconds after I typed its amounts.
- **Fix:** Update payment amounts gets "These are right" when nothing changed, which records a confirmation for that schedule; the task only shows for a schedule whose amounts haven't been confirmed since it last changed. Typing the amounts in Set schedule or Add a debt counts as confirming them. An unchanged save is not an error.

**Smaller bugs in the same flow.**
- Set schedule from Needs your input: Review with nothing chosen says "Choose how often you pay.", but that field isn't on the screen yet. It should mark One payment or several?.
- Set schedule's review shows Debt twice, the title "Test no schedule payment schedule" and a "Date · 11 Dec 2026" that means nothing for a schedule.
- Add a debt with Not now: the review lists "How are the payments split? Divide the debt evenly", a hidden field's default.
- Review and success notes write dates as "2026-12-14".

**Design.** The task rows use text links (Set schedule, Check amounts, Break down). Under my rule that a tab's main actions aren't text links, they get a small button.

**Files.** `lib/finance/debt_data.dart` (`debtTasks`), `lib/finance/debt_cards.dart` (`NeedsInputCard`), the Update amounts page, `lib/finance/finance_screen.dart` (review rows, hidden fields, the error target).

**Tests.** `debtTasks` with a confirmed and an unconfirmed schedule; "These are right" clears the row; entering amounts doesn't create the task; the review leaves out hidden fields; the error points at the field on screen.

**As built (milestone 1, 11 Dec 2026).**
- The confirmation is `amountsConfirmed` (a date) in the schedule's values, so it syncs with the schedule and needed no migration: the server keeps any schedule value. Set schedule, Add a debt and Log a new loan write it with Different amount each time; Edit schedule writes it when its amounts change; Update amounts writes it on every save. `DebtDueSummary.amountsUnconfirmed` drives both Needs your input and the Payoff card's notice, which had the same warning.
- Update payment amounts has one button: **These are right** until I change an amount, then **Save amounts**. These are right saves a schedule correction with the reason "Confirmed payment amounts"; History reads "Payment amounts confirmed". On a connected profile it syncs first, as any schedule change does.
- Needs your input's actions are small secondary buttons at the row's end (compact on a phone).
- Set schedule's review: the head reads "Payment schedule" and "First payment · 14 Dec 2026", Debt shows once, and hidden fields stay out for every debt form. The stored name ("‹debt› payment schedule") didn't change.
- Review with nothing chosen marks One payment or several? ("Choose one payment or several.").
- The form tests went into `debt_payment_form_test.dart`, not `debt_schedule_test.dart`, which holds only rules tests.

## 6. Amount fields

**What's wrong.** On forms that start with an amount already in the field, I have to delete it before I can type. Tapping puts the cursor after the last digit, and because the value already has two decimals, `_GuardFormatter` in `lib/design_system/kit/fields.dart` refuses the key and shows an "Up to two decimals." bubble, which also covers the field's label. Seen on Log a debt payment (it fills in the payment left, "4166.66"). The same happens wherever a form starts at "0.00" (`lib/finance/finance_screen.dart`): Log a new loan's Fee taken out up front and Fee added to the loan; the breakdown's Lowers what you owe, New interest, New fee, Fee you paid to send it, Still without a breakdown and Stays unapplied; a lender charge's Waived by your lender and Charges you avoided; and What you owe on it now. Forms that start empty, like Log expense and Add a debt, don't have the problem.

**Fix (one change in the kit).**
- The shared amount field selects its whole value when it gains focus (tap, Tab or click), so typing replaces it.
- A zero that only stands for "nothing yet" shows as the hint, not as a value. Empty means zero where zero is allowed.
- After leaving the field, the amount shows formatted (29,166.65), not as typed.
- Then I check every form that prefills an amount on both platforms.

**Files.** `lib/design_system/kit/fields.dart` (`HelpTextField`, `AmountField`, `_GuardFormatter`), and the `value: '0.00'` prefills in `lib/finance/finance_screen.dart` if a field should start empty.

**Tests.** A field test: focus selects all, typing replaces, the guard doesn't fire on a selected value; one form test each for Log a debt payment and the breakdown.

**As built (milestone 1, 11 Dec 2026).**
- `AmountField` keeps its own display text: raw and fully selected while focused, formatted (29,166.65) after leaving. The form's controller always holds the plain value, because `parsePhp` refuses commas.
- `zeroHint: true` shows "0.00" as the hint. Twelve fields use it instead of a `'0.00'` value; the form writes `0.00` for an empty one when it builds the command, so the rules didn't change and old drafts still load.
- What you owe on it now (both card forms) isn't required any more: empty means nothing owed.
- Log a debt payment still fills in the payment left; it's selected on focus.

## 7. Alignment and spacing

Found in the manual pass (§11). Each needs checking in light, dark and high contrast once fixed.

**Forms, both platforms.**
- Segmented controls don't fill the field width: the three-option one on Add a debt ends short of the fields on the phone; the two-option one on Set schedule, and every one on Windows, sits at about half width.
- The calendar icon in date fields sits left of the calculator and dropdown icons, so the trailing icons don't line up.
- Dropdown menus are narrower than their field, with a wide empty gutter left of each item.
- The running total under per-payment amounts ("3 of 3 amounts entered · total ₱5,000.00 · adds up to the debt") is heading-size bold.
- Add a debt: Date ("The day it happened") comes after the schedule questions and doesn't say what date it means for a debt. "As your lender set it." repeats under both How often and the next due date. How many payments are left? has no * though it's required. "Optional. You can add the schedule later." stays after choosing Several.
- Phone: after the date picker closes, focus jumps back to the last text field and the keyboard opens again.
- Dates read four ways: "Mon, 14 Dec" on the form, "2026-12-14" on review, "14 Dec 2026" on Update amounts, "Fri, Dec 11" in the picker's header.
- An empty field shows its error as soon as I leave it, before I press Review.

**Debts on the phone.**
- Once a debt exists, Summary has no Add a debt or Log a payment button; both are only under New.
- Your debts' caption says "one bar step per payment" but the rows have no bar (the debt's own page has it).
- The Schedule tab opens at Summary's scroll position, hiding its first card's title.
- Schedule's This week says "Nothing due this week" on Friday 11 Dec, with payments due Monday 14 and Tuesday 15 Dec that Summary calls Due soon. It should cover the next 7 days or name what's next.
- On a debt's page, each installment's amount and "Log payment ›" don't share a right edge, and the rows are very tall.
- The debt's ⋯ menu touches the right edge of the screen.

**Phone shell.**
- Debts › Schedule, Money › Credit and Groups show a back arrow where the other main tabs show the logo.
- Content shows through below the floating navigation bar.
- New: the sheet's title doesn't line up with its section labels and rows; a thick divider sits between Debts and Utilities but none between Log and Debts.
- Money › Planning: Cash forecast's title wraps to two lines beside its icons.

**Windows.**
- Your debts table: each status chip sits wherever the name ends instead of in a column; hovering a row hides its progress bar, and the hover fill stops before the Log payment column.
- With Debts expanded in the sidebar, the QUICK CREATE heading shows with no items under it (window 1382 × 891).
- Due next puts Log payment under the amount; the table puts it beside.
- Needs your input sits at the bottom of Summary, full width, under the charts, where it's easy to miss; DESIGN_SYSTEM puts it beside What you owe over time.
- Overview: the page heading repeats the breadcrumb, and the tagline under the Salapiya logo is too small to read.

**Tests.** `consistency_sweep_test` for the token fixes, and targeted widget tests for the segmented control width, trailing icon alignment and the Windows table row.

**As built, the forms items (milestone 1, 11 Dec 2026).** The other groups are for milestones 5 and 6.
- Segmented controls fill the field width on both platforms (`expandedInsets`).
- Dropdown menus are exactly the field's width; the chosen item has a check at the end, and item text starts where the field's text does.
- The calendar icon sits in the same suffix box as the calculator and the chevron, so the three line up.
- The running total is `bodySmall`, `secondary`, or the error tone when it doesn't add up.
- One date format, "11 Dec 2026", in forms, review, success notes, Update amounts, per-payment labels, Which payment? and the picker's header (a localizations override, no package). Lists and cards keep "Fri, 11 Dec".
- Errors before Review came from two form lines that printed the rule's error early (One payment's line and the divide summary). They stay quiet until their inputs exist.
- A date field takes focus when tapped, so focus comes back to it after the picker, and the phone keyboard stays closed.
- Left open, seen in the build: picking from a dropdown or a segmented control doesn't take focus, so an amount field I just typed in stays unformatted until focus moves to another field. The pickers always behaved this way; the new formatting makes it visible.
- Add a debt: "Balance as of *" sits under What you owe now ("The day What you owe now is from. Usually today."); How many payments are left? has its *; the next due date's helper reads "The date on your lender’s bill or app."; "Optional. You can add the schedule later." shows only until I pick one.

**As built, the rest (milestone 6, Alignment and the rest, 12 Dec 2026).** Approved and committed 12 Dec (`396e93b`). Schedule's scroll position and This week went in milestone 5.
- Phone shell: the app bar shows the Salapiya mark on every tab of a dock section and has no ←; pages keep their own, and Back is the gesture, as before. Groups' ← came from `defaultTabs` still naming Bills as its start; it's Home now. `reportTab` takes the section it reports for (`of:`), so a section built off screen can't write its tab into the one on screen.
- The floating bar sits on a `canvas` band from the top of its padding to the screen's bottom, so nothing shows through around it.
- New: the sheet's body padding is `dialogPadding` less the row padding, so headings and icons start under the title; a 1-px `divider` hairline between every group, Utilities included, replaces the 2.5 `SectionRule`; the rows' own hairlines stop at the same gutter (`ListGroup.endIndent`, added after the emulator check showed them running 12 past it).
- Planning's tile reads Forecast (the card, page and ⓘ keep Cash forecast).
- Money, Groups and Life open a new tab at its top (`PinnedTabs.settle`), as Debts did from milestone 5.
- Debts on a phone: Log a payment and + Add a debt under What you owe once there's a debt (Log a payment only while one is open); Your debts' rows have the `SegmentBar` under their lines; a debt's payment rows put the amount over a flush Log payment (`AmountOverLink`), one right edge, rows about 72 tall; the ⋯ menu ends a gutter in from the screen's right edge: `reservedPadding` only limits its size, so `_DebtMoreMenu` measures the open menu and opens it again shifted left when it would cross that line (found on the emulator).
- Windows: Your debts' table has a Status column (Debt 4, Status 2, Progress 4), credit rows too; a row's hover fill spans the whole row in `AppTable` and the bar's empty steps use `divider` so it stays visible; Due next keeps Log payment beside the amount until the row is narrower than `DueNextCard.pairBase`; Needs your input comes first after the tiles in the medium grid (`DashboardGrid.medium`) and the narrow column.
- The sidebar: Quick create shows whole or not at all (measured against the scroll area, offstage otherwise); the logo row is the mark with "Salapiya" and the tagline as text. The Overview hides its breadcrumb, its one crumb repeating the heading.
- High contrast: `SlimBar` has a `border` outline and a `SegmentBar`'s empty and before-tracking steps are outlined.
- No migration, no new package.

## 8. Other things still needed

- **Removing a debt added by mistake.** View record says "Other records depend on this one. Reverse those first." without naming them. It should list what depends on it and offer to reverse them together, with the usual review.
- **Cash forecast and debts.** Planning showed ₱500.00 as the lowest point in 30 days while ₱5,833.33 of debt payments fell due in December. The rule that forecasts don't include debt installments stays (PRODUCT_AND_FEATURES), but the card should say so: "Debt payments not included · ₱5,833.33 due".
- **Last scheduled payment · Not a payoff date** on a debt's page is hard to understand. It should say why in plain words or drop the second line.
- **Opening balance −₱29,166.65** in a debt's What this did reads like money left an account. It needs plainer words.

**As built (milestone 6, 12 Dec 2026).** Built; waiting for my review. The last two items went in milestone 3.
- Removing a debt: `debt_reversal.dart`. An Add a debt or Log a new loan record that others depend on gets a notice in the error tone listing each dependent (what it is, date, amount) and **Reverse this debt and N records**. Review (an adaptive modal) numbers them in reversal order (payoff, charges and waivers, breakdowns, payments newest first, schedule, then the debt), shows what changes in my records (what I owe, each account) and takes one Why?. Each step is an ordinary `financeReversal`, planned against the step before so a refused step saves nothing; saved one at a time with sync between steps on a connected profile; ids made once per form, so a retry skips what's saved. It doesn't refuse up front when offline as planned: a local profile saves the whole chain, and a connected one that can't sync stops with "Some of these are saved and still waiting to sync…", to be finished from the record later. Other depended-on records keep the old message.
- The forecast line: `debtDueSources` came out of `financialReminderSources`, and `debtDueThrough` sums its rows up to a date, overdue included, exact cents. "Debt payments not included · ₱X due" with the info icon sits under the card's figures and first in the page's What's left out (for the page's range); hidden at ₱0.00 and while amounts are hidden. The forecast itself is unchanged.

## 9. Paid payments in Schedule

**What I want.** When I look back at Debts › Schedule, in the calendar or the list, I should see the payments I've already made on their dates, marked as paid. If I paid a debt on 7 December, 7 December shows that debt as Paid. Then I can look at last month, or the months before, and see what I paid, not only what's still due.

**What 0.8 does.** Schedule's Due and overdue card goes from this month up to twelve months ahead and never back. A payment leaves the list once it's logged, so a month I've paid in full looks empty.

**Design (approved 12 December 2026; my picks are under the list).**
- **Months behind:** ‹ steps back from this month as well as forward, as far as the oldest scheduled payment (no further than twelve months back; one rule, so the row can't grow forever). A phone's swipe right goes back the same way. Today returns to this month.
- **Paid rows:** a scheduled payment that's fully covered by logged payments shows on its due date with a **Paid** pill (the success tone with a check, under the existing status pills) and when it was paid: "Paid 7 Dec", or "Paid 9 Dec · due 7 Dec" when it was late. The amount is what I logged. Tapping it opens the payment record.
- **Calendar:** a day with only paid payments gets a check mark instead of the due dot; a day with both shows both.
- **List:** each month lists what's still due first (Overdue on top, as now), then a **Paid** group under it, newest first.
- **Figures:** the month's line reads "Paid ₱X · Still due ₱Y"; past months read "Paid ₱X", plus "Missed ₱Y" if a payment from that month is still open (that stays Overdue, in the error tone).
- **This week and This month** include their paid payments too, at the bottom, so paying something today doesn't make it vanish.
- **All dues and Debts only:** Credit & Installments' months work the same way under All dues.
- **Hide amounts** hides the paid amounts like any other.
- **Not shown:** payments before tracking (§3) have no dates on record, so they stay as the line on the debt. Payments logged without a schedule row ("Which payment?" left open) show on the day they were logged, as Paid with no due date.

**Files (likely).** The Due and overdue card shared by the Overview and Debts › Schedule (its month stepping, calendar and List), `lib/finance/debt_rules.dart` (which scheduled payments a logged payment covers, and when), and DESIGN_SYSTEM's Due and overdue rules (Months ahead becomes Months ahead and behind).

**Tests.** A paid payment shows on its due date as Paid with its paid date; a late one says both dates; stepping back stops at the oldest scheduled payment or twelve months; the month's Paid and Still due figures; Hide amounts; the phone's swipe both ways.

**What I picked (12 December 2026).**
- **Paid row:** the Paid pill and the dates. A late one reads "Paid 9 Dec · due 7 Dec", with no red mark.
- **Calendar:** a check where the dot goes, or beside it when the day has both.
- **Figures:** they stay tiles. The first reads "Still due …", then Overdue, then Paid. A past month shows Paid and Missed.
- **The list:** the Paid group goes last, newest first.
- **How far back:** back to the oldest scheduled payment, at most twelve months. Today shows whenever I'm off this month.
- **The shorter period:** This week becomes Next 7 days everywhere dues are counted. This covers §7's This week item; Life keeps Monday to Sunday.
- **Recurring bills:** they don't show as paid in 0.9.

**As built (milestone 5, 12 December 2026).**
- **The rules:**
  - `debtRowsPaid` and `debtPaymentsWithoutRow` in `debt_rules.dart`.
  - `paidReminderSources` and `oldestReminderDate` in `planning_queries.dart`, covering debts, statements, installment rows and pay-later months.
  - `OverviewDues` takes the paid rows, gets `OverviewDues.behind` for a past month, and uses `duesRange` for the next 7 days.
  - Nothing is stored and there's no migration.
- **Paid date and amount:** the paid date is the date of the payment that finished the row, and the amount is what I logged toward it.
- **What isn't shown as paid:**
  - a row covered only by a historical paid amount, which has no date, like payments before tracking;
  - the unapplied leftover of a payment that also paid a row, which stays on the payment record.
- **Money › Credit's Due next (`CardDuesCard`) is unchanged.** The months under All dues are rows of Due and overdue itself, not that card.
- **The card:**
  - `StatusPill.paid`, `MonthGrid.paid`, and the Paid group under the calendar and in the List's table.
  - ‹ stops at the limit; the phone's swipe runs from the oldest month to twelve ahead.
  - "Nothing paid or due in ‹month›" for an empty past month.
  - Money's tile reads Due in 7 days and the phone's Debts pill "N due in 7 days".
- **§7's scroll position:** a phone's Debts tabs now open at the top, under the pinned row (`PinnedTabs.settle`). Money's and Groups' tabs probably have the same problem and are left for milestone 6.
- **Tests:**
  - `test/paid_dues_test.dart` (new, 16);
  - the dues tests in `overview_dashboard_test.dart`;
  - one test each in `debt_data_test.dart`, `debts_dashboard_test.dart` (Schedule's scroll position) and `money_dashboard_test.dart` (2);
  - `consistency_sweep_test`.

## 10. Motion and sound

**What I want.** An app that feels smooth and alive, with motion and sound that follow one system, so every later update moves and sounds the same way. My week of use showed 0.8 is light on the phone and on Windows, so there's room for richer animation, even heavy moments where they earn it.

**What 0.8 does.** Very little moves. `Motion` in `lib/design_system/theme.dart` has three durations (100, 160, 200 ms) and two curves (`easeOutCubic` in, `easeInCubic` out); buttons fade their color, `SwipeTabs` and `MiniSegmented` slide, and that's most of it. No sound, no haptics. DESIGN_SYSTEM principle 10, Restrained motion (approved 29 October), says: no bounce, no decorative or looping animation, no animated money values, no shimmer, panels 220 ms at most; charts never animate. This section changes that rule; I approved it on 11 December.

**What smooth actually means.** Heavy animation isn't what makes an app feel smooth. These do:
- **Feedback at once.** A press answers within a frame, before the action finishes.
- **Continuity.** Things come from somewhere and go somewhere: a form rises from its button, a paid payment moves to the Paid group, a new debt grows into the list instead of popping in.
- **Cause and effect.** When I log a payment, the total I'm looking at changes in front of me, so I see what my action did.
- **Same moves everywhere.** The same kind of change always uses the same duration and curve. This is the part the reference post doesn't cover, and the part that makes later updates consistent.
- **Never in the way.** Animation never delays data or input. Tapping mid-animation acts at once, and the animation gives way.

**The references, checked.** The six details from a motion post on social media, against this app:

| Reference | Keep? | For Salapiya |
| --- | --- | --- |
| Button press: sinks to 95%, springs back | Yes, scaled by size | 95% suits a small button; a full-width card shrinking 5% moves its edges 18 px and feels like a wobble. Icon buttons 94%, buttons 96%, rows and cards 98%. Press down fast (100 ms), release on a spring with a slight overshoot. On Windows, hover leads and press is subtler. |
| Pull to refresh: finger 100%, list 35% | The idea, not the gesture | Salapiya syncs by itself, and an offline pull that does nothing is a lie. What carries over is resistance: when something can't go further, it moves less than the finger and springs back. `SwipeTabs` already does that at the first and last tab; the same rule goes on overscroll and a calendar's ‹ › limits (§9). |
| Rolling number: digits roll in, 100 ms apart | Yes, with limits | Good for totals changing after I log something. But 100 ms per digit makes ₱1,234,567.89 take a second, too slow; and a value mid-roll is a wrong value. Rules below. |
| Drag to reorder: lifts to 105% | Not now | Nothing in the app reorders yet. The lift becomes a token (103%, plus the overlay shadow) so it's ready when something does. |
| Card expand: ease-out, 350 ms | Yes, by size | Ease-out is right for things appearing. Duration should follow how far it moves: a small disclosure 200 ms, a big card 300 ms. Collapsing goes faster than opening. |
| Success tick: circle, then tick, 470 ms | Yes | Fits the saved state (`FormStatus`): the circle draws, the tick follows before the circle finishes, about 450 ms in all, together with the success sound and a haptic. |

**Design (approved 11 December).**

*Tokens* (all in one place, `lib/design_system/motion.dart`, replacing `Motion` in theme.dart; the old names stay as aliases until every use moves):

| Token | Value | Used for |
| --- | --- | --- |
| `Motion.quick` | 100 ms | press, hover, focus ring, toggles |
| `Motion.short` | 160 ms | menus, tooltips, chips, segmented pill, small disclosures |
| `Motion.medium` | 240 ms | sheets, dialogs, panels, card expand, list insert and remove |
| `Motion.long` | 360 ms | page transitions, rolling amounts, progress bars, success tick (450 with its overlap) |
| `Motion.moment` | 1200 ms | a celebration, rare (below) |
| Curves | `enter` easeOutCubic, `exit` easeInCubic, `move` easeInOutCubic, `spring` (slight overshoot, settles within `long`) | enter = appearing, exit = leaving (exits take about 75% of the enter time), move = something going from one place to another on screen, spring = press release, drag release, the success tick's pop |
| Scale | press 94 / 96 / 98%, lift 103% | by size, as in the table |
| Distance | 24 dp | how far things slide when they enter (pages slide the full width only on a phone push) |
| Stagger | 30 ms, at most 6 items | lists appearing for the first time; the rest arrive together |

Overshoot is allowed only on small things (a press, a chip, the tick). Large surfaces (pages, sheets, cards) never bounce.

*Patterns*, the catalog every screen picks from. A new pattern needs a decision-log entry, the same as a new color:

| Pattern | Motion | Sound | Haptic (Android) |
| --- | --- | --- | --- |
| Press | scale by size, spring back | none | none |
| Toggle, segmented, swipe-tab change | `short`, pill slides | none | selection tick |
| Disclosure, card expand | size + fade, `medium` on `enter`; collapse faster | none | none |
| Page forward / back | shared axis: new page slides 24 dp and fades in over `long`; back reverses | none | none |
| Tab change (bottom bar, rail) | fade through, `short` | none | none |
| Sheet, dialog | rises from the bottom (phone) or scales from 96% (Windows), `medium`; scrim fades | none | none |
| List insert / remove | grows and fades in, or shrinks and fades out, `medium` | none | none |
| Amount change | rolling digits (rules below) | none | none |
| Progress change | bar slides to its new value, `long` on `move` ("5 of 12" to "6 of 12") | none | none |
| Saved | success tick in the `FormStatus` card | success | success |
| Refused or error | the field shakes 3 times, 6 dp, 300 ms; the message fades in | error | error |
| Reversed or deleted | the row shrinks out, `medium` | soft down | light |
| Debt paid off | once per debt: the success tick large, a burst of brand-purple dots, "Paid off", `moment`; tap to skip | paid off | heavy then success |
| Hide amounts | amounts cross-fade to dots, `short` | none | none |
| Charts | bars and lines grow in once when the chart first shows (`long`), then update with `move` when the data changes | none | none |

*Rolling amounts:* only when a total changes because of something I did (logging, editing, reversing), never on first load or when a screen opens. All digits finish together within `long`; the stagger is 20 ms a digit from the right, and the total is still capped at `long`. Tabular figures, so the width never jumps. Screen readers get only the final value. Hide amounts shows dots and doesn't roll. A screenshot mid-roll is the risk I accept for 360 ms.

*Still banned:* shimmer and skeletons (local data loads at once); looping or idle animation (battery, and distraction); anything that delays showing a saved value.

*Reduced motion* (the system setting or Appearance › Reduce motion): every pattern becomes instant; amounts swap without rolling; the paid-off moment shows a still tick and "Paid off". Sound and haptics are separate switches and don't change with it.

*Sound:*
- **A small set, one family.** Five sounds, made for the app: success, error, soft down, paid off, and a notification chime (§2). Same key, same soft timbre, so they sound related. Each is under 300 ms except paid off (about 1.2 s, matching the moment). No sound on presses, typing or navigation: a money app that clicks on every tap gets muted.
- **Synced with motion.** Each sound starts on the motion's key frame (the tick landing, the row leaving), not on the tap.
- **Settings.** Settings › General › Appearance gets **Sounds** and, on a phone, **Vibration**. Sounds follow the phone's silent and Do Not Disturb modes and the Windows volume. Both are on by default.
- **Files.** Short WAV files under `assets/sounds/`, bundled, either made by me or CC0, with where each came from written next to them. A few KB each.
- **Package.** Flutter can't play a bundled file by itself (`SystemSound` only has a click and an alert). It needs one audio package that works offline on Android and Windows. That's `audioplayers` (approved 11 December); I check its current version and maintenance when I add it, as the UI package rule asks. Haptics need no package (`HapticFeedback` is in Flutter).

*One API for feedback:* screens never call sound or haptics directly. They call `Cue.saved(context)`, `Cue.error(context)` and the others, which play the matching sound and haptic, respecting the settings. Then a later change to the sound set touches one file.

*Speed and testing:*
- **What gets animated.** Only position, scale and opacity where possible (cheap for Flutter). Long lists animate only their visible rows. Blur and anything that redraws a whole screen every frame aren't allowed in a pattern.
- **Budget.** No dropped frames in profile mode on the spare Android emulator and on Windows, for every pattern, checked with Flutter's performance overlay.
- **Slow motion.** The component gallery gets a Motion page that plays every pattern, with a slow-motion switch (Flutter's `timeDilation`, ×5), the way the reference post slows things down to show them. This is how I check a new animation against the system.
- **Sweep test.** consistency_sweep_test also checks that animation durations and curves in widgets come from `Motion`, as it does for colors.

**Rules this changes (written into DESIGN_SYSTEM as each part is built).** DESIGN_SYSTEM principle 10 becomes "Purposeful motion" with the limits above. The Motion section takes the tokens and the pattern table, and a new Sound and haptics section is added. "Charts never animate" and the `fl_chart` row's "no animation" change to the chart pattern. The decision log records each.

**Decided (11 December).**
- **Sounds are on by default,** quiet, following silent mode.
- **The paid-off moment keeps its burst.**
- **`audioplayers`** is the audio package.
- **Where it starts:** in two milestones (§12). Motion and sound: the system builds the tokens, `Cue`, Press, Saved and amount changes (they touch every form); Motion and sound everywhere builds pages and lists, then the paid-off moment.

**Files (likely).** `lib/design_system/motion.dart` (new: tokens, `Pressable`, `RollingAmount`, `SuccessTick`, the page transitions), `lib/design_system/cue.dart` (sound and haptics), `lib/app.dart` (the page-transitions theme, the settings), the shared kit (buttons, rows, `FormStatus`, `MiniSegmented`, charts), Settings › Appearance, `assets/sounds/`, `pubspec.yaml` (the audio package and the assets), the component gallery.

**Tests.** Each pattern is instant with reduced motion; `RollingAmount` ends on the exact value and reads only the final value to a screen reader; Hide amounts never rolls; `Cue` plays nothing with Sounds off; the paid-off moment fires once per debt and can be skipped; the sweep test's new check.

**As built (milestone 4, Motion and sound: the system, 11 Dec 2026).** Built; waiting for my review.
- Tokens in `lib/design_system/motion.dart` (theme.dart exports it, so no use moved): `quick` 100, `short` 160, `medium` 240 (was 200), `long` 360, `tick` 450, `shake` 300, `moment` 1200, `note` 3 s, `exitOf`, the four curves, the press and lift scales, distance, stagger. `medium` times only the shell's scroll to top and chip paging (200 → 240 ms). The error scroll (250 → 240) and a page view's step (180 → 160) took tokens; the page fade kept 160 / 120 as `short` and `exitOf(short)`.
- `Cue` in `lib/design_system/cue.dart` with `audioplayers` 6.8.1 and five sounds made by `tool/make_sounds.dart` (soft glass, E major, about 190 KB in all; `assets/sounds/SOURCES.md`). Android asks MainActivity (`salapiya/sound`) whether the phone is on silent or Do Not Disturb; before Android 11 a light tap stands in for the success and error haptics. Settings › General › Appearance has Sounds and, on a phone, Vibration, on by default, saved with the profile.
- Press (`PressScale`): `Pressable` reads 94 / 96 / 98% from its size, `AppButton` and `AppIconButton` name theirs, Windows half as deep. Slots in bigger controls opt out: an option picker's radio rows, table rows, `AppTabs`, `MiniSegmented`, calendar days, the Go to field, the Windows sidebar's rows.
- Saved: `SuccessTick` in `FormStatus`'s 40 circle; the success cue as it lands. Only the finance and Money forms have a Saved card; Life, Groups and Shared forms close on save, so they get no tick or sound yet.
- Refused: `FormInputs.showProblem` shakes the field and plays the error cue in every form that uses it; the helpers' fields and the debt forms' own fields shake, Life's and Groups' own fields don't yet. Field errors fade in over `short`.
- Rolling: `MoneyAmount(roll: true)` and `StatStrip(roll: true)` on the totals where I log. `LocalStore.commit` marks my change; a total under a form rolls when the form closes; a hidden tab swaps.
- The gallery's first section is Motion and sound, with Speed: Slow ×5. The sweep fails a literal duration or curve in real-use code.
- Differs from this section: the toggle haptic, and the chart and fl_chart rule changes, wait for milestone 7; principle 10 and the Motion section say which patterns are built.

**As built (milestone 7, Motion and sound everywhere, 12 Dec 2026).** Approved and committed 12 Dec (`b9fc4bb`). The patterns that move whole surfaces, lists and amounts are in `kit/motion_transitions.dart`; the paid-off moment is in `kit/motion_patterns.dart`.
- Pages: `SalapiyaPageTransitions` is the theme's page builder on every platform, and `_demoRoute` uses the same `PageMotion`. A phone slides the new page in the full width and moves the one under it back 24; Windows slides 24 and fades. `long`, back `exitOf(long)`.
- Tabs: `TabFade` around the shell's `IndexedStack`, a fade in over `short`.
- Sheets and dialogs: `modalAnimationStyle` (`medium`, `exitOf(medium)`) on `showAppDialog`, `showAppSheet`, Go to's dialog and the two discard dialogs; `ModalEntrance` scales a Windows dialog from `Motion.enterScale` (.96, a new token) and raises a phone one 24. The date picker gets the entrance inside Flutter's own route timing.
- Selection: `Cue.selection`, a haptic with no sound, on `AppSwitch`, `MiniSegmented`, `OptionPicker`'s segmented control, `AppTabs`, a `SwipeTabs` swipe to a new tab and the shell's Light and Dark switch.
- Disclosure: `Reveal` in `FoldCard`, `ReviewFold` and `ChartValues`; `FormEvidence` takes the same tokens.
- Lists: `AnimatedEntries` behind `ListGroup(animate:)` and `AppTable(animate:)`, on Your debts, Payments you logged and breakdowns, Activity and record lists, History, Groceries, Tasks, and Due and overdue's Still due and Paid groups. Life's, Groups' and the lists' writes now mark `MyChange` too (`commitLife`, `saveSharedIntent`, the lists store), or their lists could never move.
- Progress: `SlimBar`, `SegmentBar` and `BudgetGauge` tween to their value; a fill scales from its start edge (`ProgressFill`).
- Charts: `ChartMotion` grows bars and lines once per chart per run of the app, when at least half of it is on the tab showing, and moves them on `move` after that; a change in the number of points swaps. `ChartGrowth` keys charts by `motionId`, by default the spoken label up to its colon. The donut fades and scales from 96% once. `Sparkline` moves but doesn't grow.
- Hide amounts: `HideFade` in `MoneyAmount` and `StatStrip`.
- Reversed: `FormStatus(cue:)`; a single reversal's Saved card plays soft down, the multi-record reversal plays it as it closes, and Life's deletes as the row starts leaving.
- Shake: Life's, Career's, Groups' and Shared Expenses' own fields go through `shaken`.
- Rolling: Due and overdue's tiles, Payments you logged's month totals (`MonthBarsCard`), and a group's balances on Home.
- Debt paid off: `NativeFinanceEditor` compares the debts paid off before and after its save; a debt that turned paid off and isn't in `paidOffShown` gets `FormStatus(paidOff: true)`, a `PaidOffMoment` with the tick at 64 and 12 dots, "Paid off" and "‹Debt› · nothing left to pay". `paidOffShown` lives on `LocalFinancialController` and is saved in the profile's preferences JSON (newest 500); no migration.
- The gallery's Motion page has a Paid off demo.
- Differs from this section: pages slide the full width on a phone rather than 24 with a fade; Hide amounts fades to "Amount hidden", since amounts never showed dots; disclosure and list rows grow by height, the one exception to transform and opacity; the donut fades and scales instead of sweeping; the date picker keeps Flutter's timing, and with reduced motion its short fade stays; the calendar's ‹ › limit resistance isn't built; there's no page-transitions theme in `lib/app.dart`, it's in `SalapiyaTheme.build`.
- Tests: `test/motion_everywhere_test.dart` (26) and `test/paid_off_moment_test.dart` (7) are new; `debts_dashboard_test`'s page test waits a frame past `long`.
- Emulator check (12 Dec, `Medium_Phone_API_37.0`, light and dark, Reduce motion on and off, at 5× slow motion): pages, tabs, the New sheet, What changes, saving a payment, the payment moving to Paid, the paid-off moment on Test loan, Hide amounts, the forecast's first show, the sounds and haptics (read from `dumpsys audio` and `dumpsys vibrator_manager`). It found, and I fixed:
  - the phone's header and dock jumped as a page opened: they now sit inside the tabs' own page (`shell.dart`), so the page slides over them;
  - progress bars filled while covered by the form: `ProgressTween` (in `motion_transitions.dart`) waits until its page shows, and `AnimatedEntries` waits when covered too;
  - Due and overdue's Due tile didn't roll (its key changed with its label), and a group that appeared or emptied just swapped: the tiles are keyed by id, and the groups are entries of one `AnimatedEntries`;
  - a debt page's record list didn't animate: `AppTable(animate: true)`;
  - `KpiTile` swapped between a Row and a Column, which killed Hide amounts' fade: it always builds one Row;
  - `HideFade` cut off the old words: they overflow while they fade.
- Added after the emulator check (12 Dec): a tab or filter picked by tap slides in like a swipe on Android, from the side it lies on (`SwipeTabs.didUpdateWidget`, `long` on `enter`); Windows and the dock don't change. After the commit, trying it on the emulator showed no slide: the clock started in the frame that built the new tab, and a slow build used it all up. The slide, a swipe's and the tab fade now start timing after that frame (`afterThisFrame`), and a tap takes `long` instead of `medium` (committed as `bfda19a`).
- Added on 13 Dec: on a phone, changing section from the dock slides as well, from its side of the dock over `long` (`TabFade`), so it matches the tab slide; Windows keeps the fade (committed as `9842b62`). Then, the same day, the view I leave slides out with the new one, for tabs, filters and sections, so the two move like pages; the shell's sections moved from an `IndexedStack` into `TabFade`'s own stack, with hidden sections offstage (committed as `bd3df88`).
- Found by `profile_tabs_test` while testing that: `ModalEntrance`, a growing list row, the page under a new page and the donut swapped widgets when their motion started or ended, so a dialog's or sheet's content was built again as it opened and as it started to close (the picture chooser read its disposed `ready` notifier), and a new row lost its state as it landed. They now keep the same widgets at rest and moving (a list row through a `GlobalKey`).
- The paid-off burst's dots didn't show up in the emulator captures (the capture timing). A throwaway render of the card 600 ms into the moment showed them moving out and fading; the tick, the words, the sound and the heavy-then-success haptics showed on the emulator.

## 11. The manual pass

On 11 December 2026 I went through the app by hand, not through tests:
- **Android:** the `Medium_Phone_API_37.0` emulator (1080 × 2400), the 0.8.0 release APK built 2 Dec, a throwaway local-only profile. Saved there: two test debts (Test phone installment, ₱29,166.65 over 7 monthly payments; Test no schedule, ₱5,000.00, then 3 payments of different amounts) and their schedules. Light and dark.
- **Windows:** the 0.8.0 Release build from 2 Dec on my real profile, dark theme, window 1382 × 891. Looked only; Add a debt was opened and left without saving.

What I went through: Add a debt (Several and Not now), Set schedule from Needs your input, Update payment amounts, a debt's page and its ⋯ menu, Log a debt payment (left without saving), Log expense, Money's Credit and Planning, Groups, Life, History, and on Windows the Overview and Debts › Summary down to Needs your input.

## 12. Milestones

Ten milestones, each one working session, and since 14 December a 9.5, a 9.6 and a 9.7 before the release (§14 to §16). Most are built in stages; a milestone that runs long can stop at the end of a stage, since the app works after every stage, and the next session picks up at the next one. The order follows four ideas:
- what hurts every day comes first: the amount fields, Needs your input and the wrong monthly amounts are in the forms I use every week;
- each debt feature comes after the rules it stands on: debts I was already paying need §4's same-amount split and last payment;
- the motion system comes before the new debt screens, so Paid payments in Schedule is built on its patterns instead of being animated later; the rest of the motion comes after the layouts are fixed, so nothing is animated twice;
- App lock and Notifications come after the debt work, in their 0.8 order (Notifications defers to App lock and uses §10's notification chime).

| # | Milestone | Scope | Depends on | Status |
| --- | --- | --- | --- | --- |
| 1 | Forms that don't fight me | Amount fields (§6); Check amounts that clears and the schedule form bugs (§5); the form items in §7 (segmented and dropdown widths, trailing icons, one date format, errors only after Review, focus after the date picker, Add a debt's order and words) | — | Done; approved 11 Dec 2026 |
| 2 | Payment amounts that match the lender | The same amount each time with exceptions and the total check, Divide evenly rounded up, Fill the rest, every payment on review (§4) | 1 | Done; approved 11 Dec 2026 |
| 3 | Debts I was already paying | New loan or already paying, payments before tracking, the opening balance kept out of Added, rows with due day and payments left (§3); the debt page's two wording items in §8 (Last scheduled payment, Opening balance) | 2 | Done; approved 11 Dec 2026 |
| 4 | Motion and sound: the system | `motion.dart` tokens and curves, `Cue` with `audioplayers` and the five sounds, Settings' Sounds and Vibration, Press, Saved's success tick, the error shake, rolling amounts, the gallery's Motion page with slow motion, the sweep test's motion check; principle 10 rewritten (§10) | 1 | Done; approved 11 Dec 2026 |
| 5 | Paid payments in Schedule | Months behind, Paid rows and pills, the calendar's check, the list's Paid group, the month figures, All dues (§9); Schedule's scroll position and This week (§7, Debts on the phone) | 3, 4 | Done; approved 12 Dec 2026 |
| 6 | Alignment and the rest | The remaining §7 items (Debts on the phone, the phone shell, Windows); removing a debt added by mistake and the cash forecast's debt line (§8) | 3, 5 | Done; approved 12 Dec 2026 |
| 7 | Motion and sound everywhere | Pages, tabs, sheets and dialogs, list insert and remove, progress, charts, Hide amounts, the Debt paid off moment (§10) | 4, 6 | Approved and committed 12 Dec 2026 (`b9fc4bb`) |
| 8 | App lock | §1 | — | Approved and committed 13 Dec 2026 (`0444375`) |
| 9 | Notifications | §2, with §10's notification chime | 4, 8 | Approved and committed 14 Dec 2026 (`8795e5a`) |
| 9.5 | Before releasing | Profile reachable from Settings; the onboarding after creating a profile redesigned, presets and layout; Available money's chart centered (§14) | 9 | Approved and committed 14 Dec 2026 (`f330f28`) |
| 9.6 | What's new after an update | The first open after an update says what the update was about, once per profile on a device, with the notes bundled in the app and readable again later; the standard for every release after it (§15) | 9.5 | Approved and committed 14 Dec 2026 (`0464e37`) |
| 9.7 | Windows manual check | 0.9 built and gone through by hand on Windows, every milestone's Windows side and what's owed from 0.8; fixes for what it finds; Set up App lock's fingerprint step with its buttons centred and full width (§16) | 9.6 | Approved and committed 15 Dec 2026 (`e4de1b0`, Android follow-up `591c321`) |
| 10 | Releasing 0.9 | Version, docs, signed release, this plan archived with each milestone's As built (§17) | All | Built 15 Dec 2026; released as `0.9.0+21` |

**Every milestone:**
- reads its sections of this plan, §11's findings for its screens, and the main docs it changes, before starting;
- starts with a short build plan checked against the code (what changes per stage, the files, anything the code says differently from this plan), asks its questions in the question banner, and waits for my go before building. When it adds or changes a screen, the banner asks one question per screen with two to four layout choices, each with a text mockup for Windows and Android in its preview, and I pick one before it's built. Every choice already follows DESIGN_SYSTEM; they differ in arrangement, not in quality;
- runs `flutter analyze` on the changed paths and only the tests its section names;
- writes its approved rules into the named docs, and an As built note under its row's section here;
- updates the handoff;
- ends with the manual checks for me. Saving test records happens only on the spare emulator (`Medium_Phone_API_37.0`) with a throwaway local profile; my real Windows profile and `Salapiya_Pixel_9_API_37` are look-only;
- once I've approved the build (and any changes my review asked for are built), ends with the kickoff prompt for the next milestone, written from where things actually stand;
- isn't committed until I approve the diff. The work goes on a branch, `update/0.9`, as 0.8 did.

A milestone that changes synced data lists the migration and streams I deploy myself, additive only.

## 13. Decision log

| Date | Decision |
| --- | --- |
| 2026-11-27 | App lock and Notifications (0.8 milestones 17 and 18) move here, to the version after 0.8 (0.9 or 1.0, undecided). This file stays local and out of git for now. |
| 2026-12-11 | The next version is 0.9. This file becomes `docs/UPDATE_0.9_PLAN.md` (was `UPDATE_NEXT_PLAN.md`) and takes in what a week of real use and a manual pass found (§3 to §8, the pass in §11). |
| 2026-12-11 | Approved: the designs in §3 (debts I was already paying), §4 (payment amounts that match the lender), §5 (Needs your input) and §6 (amount fields). Added §9: paid payments shown on their dates in Debts › Schedule, so past months can be looked back on; its details are proposed, not approved yet. |
| 2026-12-11 | §4 changed after approval: some lenders make the last two payments different, not only the last. The same amount each time now lists every payment, lets me change any of them, and checks the total against what I owe. |
| 2026-12-11 | Added §10, motion and sound: one motion system (tokens and a pattern catalog), a small set of sounds and haptics, and the six details from a motion post checked against the app. It would replace DESIGN_SYSTEM principle 10 (Restrained motion), so it's proposed, not approved yet. |
| 2026-12-11 | Approved §10, motion and sound, replacing Restrained motion when it's built: sounds on by default, the paid-off moment keeps its burst of dots, and `audioplayers` is the one new package for sound. |
| 2026-12-11 | The order of 0.9 (§12): ten milestones, the forms first, then the debt rules and screens, the motion system before Paid payments in Schedule and the rest of the motion after the layout fixes, then App lock, Notifications and the release. §10 is split into two milestones. |
| 2026-12-11 | Milestone 1's choices: Needs your input gets small secondary buttons; Update amounts has one button, These are right or Save amounts; Add a debt's date is Balance as of, under What you owe now; one date format, 11 Dec 2026, with lists keeping Fri, 11 Dec; Set schedule's review reads Payment schedule and First payment; the confirmation is stored on the schedule and syncs. |
| 2026-12-11 | Milestone 2's choices: the split is a radio list, The same amount each time first; its payments are boxes with the regular amount as the hint, folding past 12; Fill the rest under the boxes; review lists every payment up to 12, then the first 3, the changed ones and the last; round to whole pesos stays open; Edit schedule stays as it is. |
| 2026-12-11 | Milestone 3's choices: the first question is a segmented control at the top; one worked-out line and What you owe now filled in, a typed figure kept with "Use ₱…"; lighter before-tracking steps and "5 of 12 · 7 left · ₱… to pay"; "Lender · Due every 25th · 7 left" under the name; the chart line as recorded with a "Not counted as added" note; "Last payment · If every payment is made as scheduled"; What this did as "What you owe +₱…" and "Owed before tracking ₱…"; every Add a debt left out of Added, cards not. |
| 2026-12-11 | Milestone 4's choices: the five sounds made for the app, soft glass in E major; the success tick in `FormStatus`'s 40 circle; Sounds and Vibration after Reduce motion in Appearance, each with a note; the totals where I log roll first, the rest with milestone 7. |
| 2026-12-12 | Milestone 5's choices: a paid payment keeps its due date with a Paid pill and "Paid 9 Dec · due 7 Dec" when late; a check on the calendar, beside the dot when a day has both; the Paid group last, newest first, with the figures as tiles (Still due, Overdue, Paid; Paid and Missed for a past month); back to the oldest scheduled payment, at most twelve; Next 7 days in place of This week wherever dues are counted; recurring bills not shown as paid. |
| 2026-12-12 | Milestone 6's choices: the Salapiya mark on every tab of a phone section and the ← only on pages; Log a payment and + Add a debt under What you owe on a phone's Debts Summary; the `SegmentBar` on a phone's Your debts rows; a payment row's amount over a flush Log payment; Needs your input first after the tiles at medium and narrow on Windows; a debt's record lists what depends on it and reverses them together in one review; "Debt payments not included · ₱X due" on the forecast card and page, overdue included; the sidebar's mark with the name and tagline as text. |
| 2026-12-12 | Milestone 7's choices: Debt paid off plays in the Saved card; Life, Groups and Shared forms shake their own fields and get no Saved card; a reversal plays soft down at the save; rolling reaches the figures beside the animated lists (Due and overdue's tiles, Payments you logged's month totals, a group's balances). |
| 2026-12-14 | Milestone 9's choices: What may show as a radio list in its card with the next reminder's words; the bell's panel kept, with amounts on Coming up's dues; Android's chime as the channel sound and Windows' own sound on toasts; Snooze recorded by Salapiya (in place, from Android's background handler, or on Windows before the window opens) and Dismiss Windows' own; Coming up ignoring Show on Calendar for money and Life records. |
| 2026-12-14 | Approved Notifications (milestone 9, `8795e5a`) before its device checks. Added milestone 9.5 before Releasing 0.9 (§14): Profile from Settings, the onboarding after creating a profile, and Available money's chart. The release waits for it. |
| 2026-12-14 | Approved What's new after an update (milestone 9.6, `0464e37`), after the emulator check found and fixed the notes never showing after unlocking. The Releasing 0.9 prompt waits until I ask for it. |
| 2026-12-14 | Added milestone 9.7 before Releasing 0.9 (§16): a manual check of the whole Windows app, since every check in 0.9 so far was on Android and Windows hasn't had a 0.9 build. Fixes for what it finds go into 9.7. It also takes the fingerprint step's buttons in Set up App lock, centred and as wide as Close. The release waits for it. |
| 2026-12-14 | For 9.7, my real profile can be removed from this PC, since it's connected and Google and my phone keep it: only through the app's Remove this profile from this device, after no waiting changes and a checked backup, and downloaded again from Google at the end. Windows then gets throwaway profiles like the spare emulator. |
| 2026-12-14 | Approved Before releasing (milestone 9.5, `f330f28`), with Start from, Connect to Google as step 4, and a fix found in my test: a phone's Settings links (Life preferences, Save a backup, Check a backup) did nothing. Added milestone 9.6 before Releasing 0.9 (§15): the app says what an update was about after it's installed. It's built as the standard for every release after 0.9, not a one-off for 0.9. The release waits for it. |
| 2026-12-15 | Approved the Windows manual check (milestone 9.7, `e4de1b0`), skipping the updater test. Then an Android pass over the shared fixes found the stale card value from 0.8 and three phone layouts; I picked Add a debt alone for Debts with only Credit's rows, and What's new got a Fixes section (`591c321`). Releasing 0.9 is next. |
| 2026-12-15 | Releasing 0.9's choices: three of 9.7's noted items are fixed before the version bump (New's Log expense follows the account or card page it's opened on, Change months' amount reads 1,100.00, and Credit's total stays on one line on a phone), with the stale card id no longer saved on new records; What you owe's change for a debt started during the period is a rule question and waits for the next version. The four tests failing on HEAD are fixed against the approved app. The screenshots are retaken from the demo and 0.8's are archived. The updater gets both checks: 0.9.0 installed by hand over 0.8.90 on this PC and over 0.8.0 on the spare emulator before publishing, then the first real in-app update from 0.8.0 on both after. |

## 14. Before releasing: Profile in Settings, onboarding, the Available money chart

Added on 14 December 2026, right after approving Notifications. Three things I want fixed before 0.9 ships, as one milestone, 9.5, ahead of Releasing 0.9.

**Profile from Settings.**
- **What I want.** Profile should be reachable from Settings as well.
- **What's there now.** Profile and Settings are two pages in one frame (`ProfilePage`; DESIGN_SYSTEM, Profile and settings). Profile still has three tabs, Profile, Connection and Devices, on both platforms. Since 0.9 Settings is a list of rows on a phone (audit F18) and keeps its tabs on Windows.
- **Open.** Whether Profile's tabs change to match the way Settings looks now. Whatever's picked, I can still open Profile directly the way I do today: the profile button, the profile sheet and menu, Go to, and the links that land on Connection or Devices.

**The onboarding after creating a profile.**
- **Which part.** Everything after I choose to create a new profile on this device: the name step, the question with its presets, and what comes after them until the app opens. Signing in with Google and restoring a backup aren't part of it, and neither are the greeting and Welcome.
- **The presets.** Money and tasks, Just groups, Life only and Everything don't make sense as they are. They should be revised so it's clear why someone would turn parts of the app off for what they need and want.
- **The layout.** I don't like how these steps look overall, so they get redesigned too.
- **Before designing.** The milestone asks me first, in the question banner, what I'm after and what I like, and only then offers layouts.

**Available money's chart.** The chart in Available money isn't centered vertically in its card. The Available money tile has a trend line on the Windows Overview and on Money; the milestone confirms which screen and platform it's on before fixing it, and checks the other places the same tile shows.

**Files.** Likely `lib/profile/profile_page.dart`, `profile_data.dart`, `lib/app/shell.dart` (the doors and Go to), `lib/onboarding/setup_page.dart`, `start_page.dart`, `onboarding_data.dart`, `lib/design_system/welcome_frame.dart`, and the KPI tile with its trend line (`lib/design_system/kit/dashboard.dart`, `lib/finance/money_dashboard.dart`, `lib/app/overview_dashboard.dart`). **Local data:** the onboarding saves the same `show` and Life tab preferences as now, unless the redesign needs more, which the plan would say. **Server:** none.

**Rules written.** DESIGN_SYSTEM: Profile and settings, Onboarding, the tile if its rule changes, and decision-log rows for each pick. PRODUCT_AND_FEATURES if what the onboarding offers changes.

**Tests.** `profile_tabs_test.dart`, `shell_parity_test.dart`, `onboarding_form_test.dart`, `onboarding_pages_test.dart`, `onboarding_data_test.dart`, `what_to_show_test.dart`, `getting_started_test.dart` if the presets change what it shows, the dashboard test for the tile, and `consistency_sweep_test.dart`.

**Manual checks.** On the spare emulator, a new local profile from the start, each new preset choice, and Profile from Settings and from the profile button. On Windows, look only: Settings' way to Profile, and Available money's chart centered.

**My picks (14 Dec, the banner).** The onboarding asks a few plain questions first, then shows the switches they set, which I can still change before creating the profile: three steps (You, A few questions, Your setup), roomy, an icon per answer, one column, no side panel. Your setup says its switches come from the answers on step 2. Debts and Credit, and Life's tabs one by one, are what the questions ask about; Money and Bills shared with others are switches I choose too, never shown as "Always on". Settings gets a profile card on top (a header button on Windows) and Profile gets a way back to Settings; a phone's Profile becomes rows, and Windows keeps its tabs. The chart is centred on the amount and its change line together, everywhere the tile shows; after looking at it on the phone I asked for the caption under them (In · Out) to count too, with no gap above it.

**As built.**
- **Stage 1, the chart (14 Dec).** Measured first: `KpiTile` set the trend line on the bottom of the figures (`CrossAxisAlignment.end`), and the change line wraps beside a 40 px line, so it sat 15–23 px low on Money (phone and Windows) and the Windows Overview at 1440 and 900; at about 1200 the Overview's line goes under the figures. Now the row centres it, in the kit, so Debts' What you owe and Credit & Installments' Credit debt follow. Tile heights don't change. Tests: `money_dashboard_test` and `overview_dashboard_test` each gained a centring check.
  - After my look on the phone: the caption sat outside the line's 40 px row, with a gap above it. Now it's part of the figures, 4 under the change line (or the amount when there's none), and the line centres on all of it. The checks measure to the caption's bottom, and Money's also checks the 4 gap.
- **Stage 2, Profile from Settings (14 Dec).**
  - Settings starts with a profile card on a phone (the picture, the name, "Profile, connection and devices"). On Windows it's a picture-and-name chip at the end of the heading.
  - Profile has a Settings row last on a phone and a Settings chip at the end of the heading on Windows. They go through `onOtherPage`, which the shell now also takes as "Settings" (its start) and "Profile", so the pages swap and never stack.
  - A phone's Profile is a list: This profile, At a glance's rows without the title, then Settings. Connection and Devices open as pages over it (`profile/Connection`, `profile/Devices`), the way Settings' tabs do. The shell's `_openPage` closes such a page when Profile is asked for on its list. Windows keeps three tabs.
  - Files: `profile_page.dart`, `profile_tab.dart` and `shell.dart`. `profile_utilities.dart` didn't need a change.
  - Tests: `profile_tabs_test` gained two tests (Profile as rows; the doors both ways), and one older test now settles before using Connection, which opens a frame later on a phone. `shell_parity_test` gained two tests (swapping from the sheet, Connection as a page).
- **Stage 3, the onboarding (14 Dec).**
  - Three steps, one 640 column on both platforms, with "Step N of 3" ("of 4" on a build that can connect, see below): the name, A few questions (`StartQuestions`), and Your setup (`StartSetup`).
  - Your setup's caption is "Turned on from your answers in step 2. Change anything before you start.", as I asked.
  - `StartPreset` and What you'll see are gone. `StartAsk` holds the five questions, and `StartChoices.answer` sets one switch per answer. Unanswered questions keep the starting switches (Money and tasks), and Bills shared with others starts off.
  - The records map folds under the name step on Windows too. `ProfileSetupPage.question` became `firstStep`, and the demo's state reads "Local setup: a few questions".
  - Nothing new is saved: the same `show`, `started` and `life:view`.
  - `local_money_journey.dart` taps the questions' Continue, so the journeys still create a profile.
  - Tests: `onboarding_data_test` (5 new), `onboarding_form_test` (presets replaced by answers and switches) and `onboarding_pages_test` (the sweep covers Your setup; one column; targets).
  - Found on the emulator: a picked answer's tick made its chip wider and pushed the other one along. Each chip now keeps a hidden copy of its picked look to size itself. `onboarding_pages_test` gained a check that neither chip moves.
  - After my test (14 Dec): with every answer Yes, Reports, Import, Files, Learning, Books and Career still stayed off until Settings › What to show. My picks from the banner: four more questions (reports; imports and files; learning and books; career, nine in all), a switch on Your setup for everything What to show has (Planning, Reports, Import, Files, Learning, Books, Career added), and Turn all on · Turn all off at the end of Money's eyebrow. Planning is its own switch now, still on to start; the saved `show` keeps Planning before Cards, as before. Bills shared with others still has no question, so all Yes leaves it off; Turn all on turns it on.
  - Then **Use my answers** beside Turn all on (my ask): it puts the switches back to what the answers set (`StartChoices.fromAnswers`), and shows only once one differs. Going back and on again still keeps the switches as changed.
  - Tests: `onboarding_data_test` 29 (all on is everything What to show has; all off is groups-only; the paired questions; the answers alone), `onboarding_form_test` 25 (Turn all on, then Create profile shows every Money and Life tab), and `onboarding_pages_test` 71 (the shortcuts wrap at 320 and 200% text; Use my answers puts the answers back).
  - Then **Start from** (I didn't like the two buttons' look): My answers · Everything · Nothing as one `MiniSegmented` at the top of the card, replacing Use my answers and Turn all on · off. `MiniSegmented` now shows none chosen when no option has the value, so a switch changed by hand clears it.
  - Then **Connect to Google** as step 4 (my ask): `connect_step.dart` (`ConnectStepPage`), which `LocalBootstrap` opens after Create profile on a build that can connect, so the steps read "of 4" there. Connection's own cards, a note on sharing bills when Bills shared with others is on, and Not now or Done. `ConnectionTab` gained `fresh`: Use that profile without a backup, no Save a backup. The demo's First-run preview gained "Local setup: connect to Google".
  - Tests: `connect_step_test` 5 (new), `onboarding_pages_test` 72 (Start from; a build that can't connect has three steps), `onboarding_form_test` 25 (Start from Everything, then every tab).
- **Test runs (each file alone, 14 Dec):** `money_dashboard_test` 37, `overview_dashboard_test` 54, `onboarding_data_test` 25, `onboarding_form_test` 24, `onboarding_pages_test` 70, `design_system_kit_test` 70, `android_overview_polish_test` 2, `what_to_show_test` 13, `shell_parity_test` 41 and `profile_tabs_test` 68 all pass. `getting_started_test` wasn't run, because what it reads didn't change. `flutter analyze` on the changed paths is clean. `consistency_sweep_test` 17 passed.

## 15. What's new after an update

Added on 14 December 2026, right after approving 9.5. One milestone, 9.6, ahead of Releasing 0.9.

**What I want.** The first time I open Salapiya after an update, it tells me what the update was about. 0.9 is the first version I'll take as an update myself, from 0.8, so it should come with it.

**What's there now (0.8).** DESIGN_SYSTEM, Updates in About:
- The check runs once a day when online, while Check for updates automatically is on.
- A newer version shows as a notice on the Windows Overview (Install and restart, What's new, Not now), and in the bell and Help › About on both platforms. Android has no Overview, so it has no notice.
- What's new reads the notes from the release's signed manifest (`UpdateManifest.notes` in `lib/app/updates.dart`), so they're there only while the update is on offer, before installing.
- After installing, nothing says what changed. The app doesn't record which version last ran: the updater's only notes in `life_device` are `update:check`, `update:auto` and `update:later`.

**Why it has to be in 0.9.** The version just installed is what shows it, so 0.8 can't. And since 0.8 saved no version, 0.9 has to tell an updated profile from a new one some other way.

**The standard from 0.9 on.** This isn't a one-off for 0.9. Every update after it, 0.9.1, 0.10 or 1.0, shows its own notes the same way, so 9.6 builds it to carry on with no code change per release:
- Each version's notes are one entry in one place in the app, keyed by version. A release adds its entry; nothing else changes. Earlier entries stay, so a skipped version can still be shown and Help › About can list them.
- The shown version comes from `salapiyaReleaseVersion` (`lib/app/release_identity.dart`), never a version written into the view.
- A release can't ship without its notes: `scripts/salapiya/verify-release-source.py` already checks the pubspec version against `release_identity.dart`, and it also fails when the notes have no entry for that version. A test checks the same, so the gap shows before the release scripts run.
- OPERATIONS_AND_RELEASE's release steps gain writing the in-app notes, in my voice, as the same text the GitHub release and the signed manifest's `notes` carry.
- A build fix that doesn't change what I see (a build number only, say 0.9.0+22 after +21) can ship with no new notes and shows nothing again. The milestone settles whether entries key on the version alone or the version with its build.

**Proposed, to confirm in the banner.**
- One more updater note in `life_device` (this profile, this device; not synced, not in a backup), for example `update:seen`, holding the version whose notes were last shown.
- A profile created on 0.9 or later writes it when it's created, so a new profile never sees notes. A profile without it was there before 0.9, so it's an update from 0.8 or older and sees 0.9's notes once.
- The notes are bundled with the app as plain text, so they show offline. Releasing 0.9 uses the same text for the GitHub release, so the two never differ.
- They show after App lock is unlocked, never over the lock screen, and after whatever has to come first at launch. The milestone checks what can open at launch (a first download, a held shortcut, Sync needs review).
- They can be read again later, for example from Help › About.

**Open.**
- Where it shows: a sheet on a phone and a dialog on Windows, a page, or a notice on the Overview and in the bell.
- Its words, and 0.9's own notes: what goes in and how long.
- A profile restored from a backup, or downloaded from Google onto a new device, has no note either: whether it sees the notes.
- A skipped version (say 0.9 straight to 1.0): the latest notes only, or each version's since. Both work, since every version's notes stay in the app.

**Files.** Likely `lib/app/updates.dart`, `update_controller.dart`, `update_views.dart`, `release_identity.dart`, the shell or `LocalBootstrap` (`lib/local/local_profile_view.dart`) where it opens, profile creation in `lib/onboarding/` or `lib/local/` to mark a new profile, the notes as one versioned asset or Dart file, and `scripts/salapiya/verify-release-source.py`. **Local data:** one updater key in `life_device`; no migration. **Server:** none.

**Rules written.** DESIGN_SYSTEM: Updates in About and the new view, with decision-log rows. PRODUCT_AND_FEATURES where it describes updates. OPERATIONS_AND_RELEASE: writing the in-app notes as a standing release step, and the check that refuses a release without them.

**Tests.** A new test for the rule (an updated profile sees the notes once; a new profile doesn't; with App lock on, only after unlocking; the current version has notes), `verify-release-source.py` run once, `onboarding_form_test.dart` for a new profile, `profile_tabs_test.dart` if Help › About changes, `shell_parity_test.dart` if the shell opens it, and `consistency_sweep_test.dart`.

**Manual checks.** On the spare emulator: a profile made on an older build, then this build installed over it. The notes show once and not on the next open; a new profile sees nothing; with App lock on, they show after unlocking. On Windows, look only.

**What the code said (14 Dec).** Create profile, Restore and the Google download all start their database through `LocalStore.initializeProfile`, so one write there marks every profile that's new on this device. At launch the shell is only built after unlocking, so nothing shows over the lock; a lock while the app is open waits with `AppLock.whenUnlocked`. What opens by itself at launch is a launcher shortcut, an invite link and a tapped reminder; "Still getting your records" and "Sync needs review" are notices, not things that open. CI runs `verify-release-source.py` on every push and the pubspec stays 0.8.0+20 until Releasing 0.9, so 0.8.0 gets an entry too. `sign-release.mjs` already signs a notes file, so the bundled file is the one it takes.

**My picks (14 Dec, the banner).** A sheet on a phone and a dialog on Windows, once, at launch, with Done and All notes; Help › About gets a way back to them. Each version's notes are a short list of highlights first, then the details grouped by area under `##` headings: the sheet shows the highlights, and All notes shows everything. A restored or downloaded profile sees nothing, like a new one. A skipped version shows each version since the one last shown, newest first. Entries key on the version name (0.9.0), so a build-only release shows nothing; a launch that opened a shortcut, an invite link or a reminder leaves the notes for the next open.

**As built (14 Dec).**
- **Stage 1, the notes and the rule.**
  - `apps/salapiya/assets/release_notes/0.8.0.txt` is 0.8.0's shipped manifest notes, without its Files list and with "## " for its heading. `0.9.0.txt` is new: a line on the update, eight highlights, then Debts, Forms, Security and reminders, Look and feel, and Profile and setup. `pubspec.yaml` lists the folder once.
  - `lib/app/release_notes.dart`: the file format (paragraphs, "- " bullets, "## " headings), the versions in the bundle, `versionsToShow`, and `update:seen` as `{"version":"0.9.0"}`.
  - `LocalStore.initializeProfile` writes `update:seen` when it creates the profile row, which only happens in a new database. An existing profile opening again isn't marked.
  - `verify-release-source.py` fails without the pubspec version's file, without highlights before the first heading, or with emphasis, links, code or HTML. It passes on 0.8.0+20, and failed as it should with the file moved away.
- **Stage 2, the view.**
  - `lib/app/release_notes_views.dart`: `whatsNewDue` saves the running version before showing, so the notes show once even if the app closes, and saves nothing when the launch opened something. `showWhatsNewUnlocked` waits for App lock. `showWhatsNew` is the sheet or dialog; `ReleaseNotesPage` is All notes (route `help/notes`).
  - `shell.dart` runs it after its launch actions, for a real profile only. `openedAtLaunch` is set by a shortcut, an invite link or a tapped reminder.
  - `help_tab.dart`: About has "What's new in ‹version›" under the version, a `CardLink`, in the demo too.
- **Stage 3, the docs.** DESIGN_SYSTEM: Updates in About, a What's new after an update bullet and three log rows. PRODUCT_AND_FEATURES: one bullet. OPERATIONS_AND_RELEASE: the notes file as a standing release step and the check, and `sign-release.mjs --notes` now names the file. 0.8.0's GitHub release page wasn't its manifest notes (it added a downloads table, links and Good to know), so OPERATIONS says the file is the release page's What's new part, with the page's own table around it.
- **The emulator check (14 Dec, `Medium_Phone_API_37.0`).** A throwaway profile, "Updated", made on the pre-9.6 debug build with App lock on, then this build with `SALAPIYA_VERSION_OVERRIDE=0.9.0+21` installed over it.
  - The first try found a bug: after unlocking, nothing showed, and the next open didn't either. The launch lock fades out in a `Stack` over the shell, then the gate returns the shell on its own, so the shell is built twice. The first one saved the version while it read the notes and was gone before it showed them, and the second found the version saved. Now the version is saved when the sheet opens, one sheet shows at a time whichever shell asks, and All notes opens from the app's own navigator if the shell that showed it has gone.
  - After the fix: the lock screen with nothing over it; after the PIN, "What's new in 0.9.0" as a sheet with the highlights, Done and All notes; All notes with 0.9.0 (accent, "· This version") and 0.8.0 in full; closed and opened again, nothing; Help › About's "What's new in 0.9.0 ›" opens the page. Then a new profile, "Fresh", on this build (data cleared first): nothing, at its first open or the next.
  - Also from the look: the last highlight repeated the sheet's "Help › About keeps every version's notes", so it now ends at "shows what changed, once", and both files use ’ like the rest of the app.
- **Tests (each file alone, 14 Dec):** `release_notes_test` 18, then 22 after the emulator fix (new: the shipped version has notes, every file is plain text with highlights, the rule, the new-profile mark, a skipped launch, the sheet and dialog in four themes, All notes, several versions, only after unlocking), `profile_tabs_test` 69, `onboarding_form_test` 25, `shell_parity_test` 41 and `consistency_sweep_test` 17 all pass. `profile_test` gained a test for About's link, which passes; its sweep "Profile and Settings at every size" failed on a phone because it expected tabs, and a phone's Settings has been rows since milestone 8 (there before this milestone). Fixed after my ask: on a phone it expects Profile's or Settings' rows, and a Settings tab's page over them; `profile_test` 22 passes. `flutter analyze` on the changed paths is clean.

## 16. Windows manual check

Added on 14 December 2026, right after approving 9.6. One milestone, 9.7, ahead of Releasing 0.9.

**Why.** Every manual check in 0.9 so far was on the Android emulator. Windows hasn't had a 0.9 build at all: since milestone 8, `flutter run -d windows` stops at "Building with plugins requires symlink support" because Developer Mode is off. The Windows build on this PC is still the 0.8.0 Release from 2 Dec. So App lock's Windows code (Windows Hello, the runner's `BCryptDeriveKeyPBKDF2`), the Windows toasts and everything else 0.9 changed has only been through widget tests there. 9.7 goes through the Windows app by hand, the way the emulator checks did on Android, and fixes what it finds.

**Before it starts.** I turn on Developer Mode (Settings › System › For developers, or Advanced on newer builds), so Flutter can build for Windows. Checked 14 Dec: it was off, and this PC has one Windows account. I turned it on the same day.

**When it's done.** I turn Developer Mode off again. I only need it for 9.7's Windows builds, so it doesn't stay on after. The As built's last step reminds me, and it's checked with `reg query HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock /v AllowDevelopmentWithoutDevLicense` (0x0 is off).

**What it goes through, on a 0.9 Windows build.**
- **Each 0.9 milestone's Windows side:**
  - the forms (amount fields, Needs your input, the schedule forms, one date format, focus after the date picker), payment amounts that match the lender, and debts I was already paying (milestones 1 to 3);
  - Paid payments in Schedule and the motion and sound, with Sounds and Reduce motion (milestones 4, 5 and 7);
  - milestone 6's Windows items: the Status column, row hover, Due next, Needs your input first at medium and narrow widths, Quick create, the sidebar's mark, the breadcrumb, high contrast outlines;
  - App lock: the split lock screen, Windows Hello unlocking, Lock now, the window moving, snapping and closing while locked, and how long the BCrypt PIN check takes;
  - Notifications: each What may show level, with amounts; a debt due today with both lines and three buttons; Snooze coming back in an hour; Dismiss; the bell's panel; Snooze with Salapiya closed;
  - 9.5's Settings › Profile chip and back, onboarding in one column, Available money's chart centred at 1440, 1200 and 900 wide;
  - 9.6's What's new dialog after an update, once, All notes, and Help › About's link.
- **Across the app:** light, dark and high contrast; the window at its common widths; keyboard focus and shortcuts; the performance overlay once (`flutter run --profile -d windows`).
- **The 0.8 updater on Windows,** skipped in 0.8 because there was no second Windows account: the silent setup and relaunch. With my profile off this PC there's nothing to protect, so 9.7 can try it; if it can't, it stays owed and the release history says so.
- **Found on the phone (14 Dec):** Set up App lock's "Unlock with fingerprint too?" step has Use fingerprint and Not now side by side at their own widths, left-aligned, above a full-width Close. They should be centred and as wide as Close. The same goes for other sheets and dialogs with a pair of buttons in their content; 9.7 looks for them on both platforms.

**Where test records go.** My real Windows profile has been look-only, so nothing could be saved on Windows. On 14 Dec I decided it can be removed from this PC for 9.7: it's connected, so Google and my phone keep it. The way:
- first, Profile › Connection shows no waiting changes and no Sync needs review, and I save a backup and check it;
- then Profile › Devices › Remove this profile from this device, the app's own removal ("Your connected account, your groups and your other devices aren't affected"), never by deleting folders and never anything that touches Google;
- 9.7 runs on throwaway local profiles on Windows, with the same freedom as the spare emulator;
- at the end, my profile comes back by signing in with Google on this PC (the Google download), and I check it has my records.

Removal also takes this PC's encrypted copies of attached files, and backups don't hold file contents. Before removing, 9.7 checks whether those copies come back from Google with the download; if they don't, it lists which files they are so I keep the originals.

Kept as fallbacks, only if the removal can't be done safely: a test-only build define that gives the app its own data folder and secure-storage names, compiled out of release builds; or a second Windows account I make myself.

**Open.**
- The fingerprint step's buttons: stacked full width, or side by side filling the row, and whether the other button pairs follow.
- Who drives Windows: me, or the checks driven from here (that moves the real mouse while it runs).

**What the code said, and my picks (14 Dec).**
- The Windows build doesn't compile as it stands: `local_auth_windows` 2.0.2, the newest, builds with `/await` and `<experimental/coroutine>`, which Visual Studio 18 (MSVC 14.51) now stops with error STL1011. With `_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS` defined, the release build with the p2 defines builds. 9.7 puts that define in `windows/CMakeLists.txt`.
- No attached files to lose: my profile on this PC has no `.attachments` or `.career-attachments` folder beside its database, so there are no encrypted copies here. Group pictures and PDFs are in the `group-files` bucket and come back with the download.
- The pairs in sheet and dialog content: Set up App lock's biometrics step; Forgot PIN on the lock screen (stacked on a phone already, own widths in the Windows dialog); Groceries' Edit item stepping through a list (‹ Previous, Save and next ›, side by side filling the row). Other pairs are on cards or pages.
- **Picked:** stacked full width on a phone, like the sheet's Close under them; side by side on Windows, each half the dialog's width, with Close staying at the dialog's end. Forgot PIN follows; Groceries' ‹ Previous / Save and next › stays side by side, since it's a direction, not a choice.
- **Picked:** the checks are driven from here, with my go to use the mouse and screen, as far as they can be.
- **Picked:** the updater is tried with a pre-release: two `-Test` builds from this branch, 0.8.90 (build 90) and 0.8.91 (build 91), since the installer refuses a downgrade from 0.8.0.20 and the app offers only a higher build. I sign 0.8.91's manifest and publish it as a GitHub pre-release, and delete it after. This PC keeps a test build until 0.9.0 installs over it.

**What it fixes.** Anything the check finds goes into 9.7 itself, not the release milestone, each as a short entry in its As built. A finding too big for 9.7 is written down and waits for 0.9.1.

**Files.** Unknown until the check; the fingerprint step is `lib/profile/security_tab.dart` (the `Wrap` of `AppButton`s at the biometrics step; `AppButton` has `expand`). **Local data:** none planned. **Server:** none.

**Rules written.** DESIGN_SYSTEM: the rule for a pair of buttons in a sheet's or dialog's content, with a decision-log row, and anything a Windows fix changes.

**Tests.** `app_lock_test.dart` for the fingerprint step, the test file of each screen a fix touches, and `consistency_sweep_test.dart`. Each alone.

**Manual checks.** The whole milestone is one. The fingerprint step's buttons are checked on the spare emulator too.

**As built (in progress, 14 Dec).**
- Build: `windows/CMakeLists.txt` defines `_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS` for `local_auth_windows_plugin` only. The release build with the p2 defines builds without any environment variable.
- My profile came off this PC the planned way: Connection synced, a backup saved and checked (74 records, 1 list, 2 drafts), then Profile › Devices › Remove. `local-v1` was left empty. The checks ran on a throwaway profile, "Updated", made in 0.8.0 and opened in a 0.9.0+21 build.
- Passed on Windows:
  - 9.6's What's new;
  - milestones 1 to 3, 5 and 6 (forms, Already paying with per-payment amounts, Needs your input, Set schedule, Paid in Schedule, Upcoming by month, the Status column, hover, Due next, reversing with dependants);
  - App lock: the split lock screen, a PIN check under a second, keyboard digits, the wrong-PIN wait, Lock now, Immediately, locking at open, maximising and snapping while locked;
  - Notifications: each What may show level's preview, Private while App lock is on, Send a test, the bell's panel and Hide amounts in it, and toasts with both lines and Open, Snooze 1 hour and Dismiss (a debt due today showed "Due today test · ₱3,000.00 due today"). Dismiss starts nothing.
- Windows Hello isn't set up on this PC (`DeviceNotPresent`), so setup correctly skips the biometrics step here.
- Fixed:
  - the button pairs: `ButtonPair` in `kit/buttons.dart`, used by the biometrics step and Forgot PIN; rule and decision-log row in DESIGN_SYSTEM; `profile_tabs_test` checks the layout on both platforms;
  - the breadcrumb read "Details" on forms opened through `openNativeFinance` (Add a debt from the empty state, Set schedule, Log a debt payment from a debt). It now shows the form's title; `debt_screen_test` checks it. Rebuilt and seen on Windows.
  - **Toast buttons that did nothing.** Two Start menu shortcuts carried the AUMID `Salapiya.Private.Development`: the installer's `Salapiya.lnk` and the runner's own `Salapiya.Private.Development.lnk`. With two, Windows sent the toast's buttons nowhere. The runner now makes its shortcut only when no installed `Salapiya.lnk` exists (per user or all users) and deletes it if one does; the `LocalServer32` key is written as before. ARCHITECTURE's notifications paragraph has the one-shortcut rule. Seen on Windows: Snooze with Salapiya running and closed (a windowless process starts and exits in about 6 seconds), Open with it closed launches Salapiya on the item, and a click on the toast opens it.
  - **Esc and menus opened with the mouse.** `AppMenuAnchor` in `kit/menus.dart` wraps `MenuAnchor` and keeps a list of open menus; Esc closes the newest one before a page goes back (`app.dart`, `RouteEscape`). All 26 menus use it. A real Esc on the debt page closed the ⋯ menu, and a second one went back.
  - **Menus flush at the window's edge.** On Windows a menu that wouldn't fit to the right of its button lines up with the button's right edge, so it keeps the page gutter (New, a debt's ⋯). The debt ⋯ menu's own phone placement is skipped on desktop.
  - The date picker on Windows uses its stacked layout when the window is at least 640 tall, so the header isn't cut off, and weeks start on Monday.
  - The debts progress column keeps each " · " part on one line, so "days" no longer wraps alone.
  - "Event saved · Saved." reads "Saved on this device."; Add event's Date hint reads "The day it’s on."
  - A reminder's time names its timezone ("Bogota time") when it differs from Life's, and a reminder for a timed item says "today" or "tomorrow" in the item's own timezone (it said "tomorrow at 9:25 AM" for a 9:25 AM reminder the same day in Bogota).
  - Set up App lock eases between its steps instead of jumping in height.
  - The timezone picker's rows have no chevrons; they're choices, not pages.
  - An event, task, book or learning goal opened from a toast or a list showed "Life" as its last breadcrumb. It now says what it is (Event, Task, Book, Learning goal, Application, Step), as Money's records do.
  - Not a bug: Log a debt payment's form shows the amount I typed with Hide amounts on; the success card and View details hide it.
  - The window buttons (minimise, maximise, close) had a yellow double underline: their glyphs drew without a `Material` above them. `CaptionButtons.glyph` sets `TextDecoration.none`; `title_bar_test` checks it.
  - The breadcrumb named Money's credit tab by its key, "Cards". It now uses the tab's label, "Credit & Installments"; `shell_navigation_test` checks it.
  - Pay-later accounts read like cards in places. Saving one says "Pay-later account added"; the tab counts "1 of 2 accounts has a limit"; the page's card is "About this account"; a purchase's date help reads "When it appeared on your account."; Review and the record page label the field "Account"; its records' type reads "Pay-later purchase", "Pay-later interest" and so on, on their page and in History (`moneyLabel`'s `payLater`, `payLaterIds`).
  - Add a card's "Balance as of" date has its own help: "The day What you owe on it now is from. Usually today."
  - Review showed the months a card allows as "1,3,6,12,24". It now lists "1 month, 3 months, …".
  - After Change months or Correct, the record page stayed on the earlier version with a "See the current version" link. A page opened on the current version now follows to the new one; one opened on an earlier version stays there. The breadcrumb names the record, not "Reversal · …".
  - An account's Activity didn't mark corrected or reversed records. The rows show Corrected and Reversed under the title, as the Activity tab does.
  - The progress column's fix also joined numbers to the next word in "5 days overdue · ₱1,000.00". Only a count and its unit stay together now.
- Passed on Windows, later: 9.5's Settings › Profile chip both ways; Available money's chart centred at 1440, 1200 and 900; light, dark and high contrast (light and dark, switching while open); keyboard (Ctrl+K, Ctrl+N, Ctrl+H, Esc, Tab with a focus ring, Alt+Left); Change months on a pay-later purchase (6 months at ₱1,100 to 12 at ₱600, with the old line reversed and Edit history at version 2); snoozed toasts coming back after an hour.
- The pairs on the spare emulator: Set up App lock's fingerprint step shows Use fingerprint over Not now, each as wide as Close. Forgot PIN on a local profile has one action, Remove this profile, so it has no pair.
- Noted, not changed: What you owe's change counts a debt added during the period from its start; Log expense from an account's page starts on My money; Change months' monthly amount opens unformatted ("1100").
- Tests: `app_lock_test.dart` (26 pass); the Set up App lock test in `profile_tabs_test.dart` and the new breadcrumb test in `debt_screen_test.dart` pass, each run alone. Later, each alone: `shell_navigation_test` 16, `credit_widgets_test` 13, `profile_tabs_test` 69, `life_form_test` 26, `progress_form_test` 17, `career_form_test` 26, `notification_text_test` 9, `p5_reminders_test` 14, `history_page_test` 21, `shell_parity_test` 41, `windows_density_test` 5, `files_data_test` 14. Three tests fail the same way on a clean checkout of HEAD, so they aren't from 9.7: `life_dashboard_test` "the header counts what the tab counts" (expects 4 overdue, today's date gives 5), `debts_dashboard_test` "Summary's tiles end on their figures", and `debt_screen_test` "These are right confirms unchanged amounts" (it passes some runs).
- Also passed on Windows, after a rebuild: every fix above as built; onboarding in one column, Step 1 of 4 to Connect to Google and Not now, on a new local profile ("Updated" came off through Profile › Devices first); the performance overlay once (`flutter run --profile`, raster at most 11.1 ms a frame and UI 14.1 ms, on a nearly empty profile). `consistency_sweep_test.dart` passes (17), and so does `history_page_test` (21) after the pay-later labels.
- **The updater, not tried.** I built and packaged the two test builds (0.8.90+90 and 0.8.91+91, both reading the `salapiya-v0.8.91` tag) and installed 0.8.90 over 0.8.0.20 in `E:\Softwares\Salapiya`; About says "Test updates from …". I chose to skip signing and publishing the pre-release, so the silent setup and relaunch stay owed, and Releasing 0.9 says so in the release history. This PC keeps 0.8.90 until 0.9.0 installs over it; it only ever asks the test tag, so it never offers an update by itself.
- **Android after the Windows fixes.** I committed the Windows check as `e4de1b0`, then put a debug build of it on the spare emulator and went through each shared change with test records. These all held: Balance as of's help line, a Monday-first date picker, adding a pay-later account (Provider menu, "1 month, 3 months…" on Review, "Pay-later account added"), a pay-later purchase over 6 months ("When it appeared on your account.", Account on Review), "0 of 1 account has a limit", About this account, Change months to 12 (the page follows to version 2, Pay-later purchase, Corrected and Reversed in the account's Activity), History's pay-later wording, Add event's Date hint and "Saved on this device.", a Bogota event's times, and the timezone picker without chevrons. The reminder's timezone name I didn't see: reminders are off on that emulator, so it says "In the app only". Fixed from that pass:
  - A pay-later account's Activity listed my Wallet's opening balance. Every form starts with the first card in its values, so an account or cash expense saved after a card keeps that card's id. The same id made the opening balance count as resting on the card, so the card couldn't be reversed ("Other records depend on this one"). Only card records count as on a card now (`isOnCard`, with `cardRecordTypes` moved beside it); records already saved need no change. This came from 0.8, not 9.7.
  - Change months on a phone: Save with Why? empty did nothing you could see, since the error sat below the fold. A refused save now brings the problem into view and plays the error cue, as the other forms do.
  - Debts on a phone: a pay-later row's "· 12 months" started a line on its own. The months now take their own line, as in the table, and the progress lines keep each " · " with the part before it.
  - New on Money: More opens in place, so it lost its › chevron.
  - Debts on a phone with only Credit's rows had no buttons under What you owe, since Log a payment and Add a debt waited for a loan or installment. I picked Add a debt alone there; Log a payment still waits for an open debt, and a Credit row pays through its own Pay.
- What's new for 0.9 (`assets/release_notes/0.9.0.txt`) gained a Debts line for the phone's Add a debt and a Fixes section: pay-later wording, a card's Activity and reversing it, the record page after Correct or Change months, and Windows menus and reminder buttons. `release_notes_test` passes (22).
- Noted on Android, not changed: Credit's total row puts the amount under "Credit debt" on a phone (LabelAmount's narrow layout from 0.8).
- Tests after the Android pass, each file alone: `card_data_test` 30, `credit_data_test` 19, `debt_reversal_test` 8, `credit_widgets_test` 13, `history_page_test` 21, `debt_screen_test` 13, `shell_parity_test` 41, and `shell_test` 9 of 10: "D2 acceptance journey TargetPlatform.android" fails the same with my shell change set aside (it looks for Dark right under Settings); `debts_dashboard_test` 31 with the same one failure as on HEAD. The new checks for the stale card value, the Change months scroll and More's chevron each fail without their fix.
- Left for me: Sounds and Reduce motion (by ear and eye), and Windows Hello once it's set up on this PC. Last of all, I turn Developer Mode off and check that the `reg query` shows 0x0.

## 17. Releasing 0.9

Milestone 10, the release itself. It also takes what 9.7 noted and didn't change, and the tests that fail on HEAD, so CI's first full run on 0.9 has nothing old to trip on.

**Stages.**
- **Format:** CI runs `dart format --set-exit-if-changed`, and 35 files weren't formatted (11 in `lib`, 24 in `test`). A format-only commit first, as 0.8 did, so later diffs stay readable.
- **9.7's noted items:** four of the five fixed before the version bump: Log expense from an account's page, Change months' "1100", Credit's total row on a phone, and the first card's id in cash records. What you owe's change for a debt started during the period needs a rule decision and waits for the next version.
- **The tests failing on HEAD,** each fixed against the approved app, or the app reported to me first if it's the one that's wrong.
- **Version:** 0.9.0+21 in `pubspec.yaml` and `release_identity.dart`, checked by `verify-release-source.py`.
- **Docs:** each main doc checked for 0.9; the README, the release history entry and DEVELOPMENT_HISTORY; this plan archived.
- **Screenshots:** 0.8's moved to `docs/archive/screenshots-0.8/`, and the same 24 retaken from the demo.
- **Builds:** the Windows setup and both APKs from the PR's commit, with the p2 defines and no `SALAPIYA_DEMO`. The APKs and the manifest are signed by me.
- **GitHub:** a PR to `main` with CI green, merged with a merge commit, then the release, tagged `salapiya-v0.9.0` on the merge commit, with every asset uploaded before it's marked latest.

**Tests.** `verify-release-source.py`, the tests the version and the fixes touch, each file alone, and `flutter analyze` on the changed paths. CI on the PR is the first full run.

**Manual checks.**
- Before publishing: 0.9.0 installed by hand over 0.8.90 on this PC and over 0.8.0 on the spare emulator. What's new shows once, App lock and a reminder work, and About says 0.9.0.
- After publishing: 0.9.0 uninstalled on this PC (the data stays), the 0.8.0 setup installed and updated in the app, so the silent setup and relaunch run for real; the same from a fresh 0.8.0 on the emulator; a 0.9.0 install sees no update.
- Still mine from 9.7: Sounds and Reduce motion, Windows Hello, my profile downloaded from Google back onto this PC, and Developer Mode off at the end.

**As built (in progress, 15 December, from two banners).** Picks: both updater checks, before and after publishing; all four failing tests fixed now; the screenshots retaken from the demo with 0.8's archived; four of the five noted items fixed here; #2 reproduced before any change; Credit's total on one line.
- **Format:** `c613db0`, 35 files, whitespace and trailing commas only.
- **The card id in cash records:** `LocalFinancialController.withoutStrayCard` drops `card` at save from a record that isn't on a card (not `funding: card`, not a card record type). The server reads `card` only for those (`p4_card_authority.sql`), so nothing it plans changes. Saved records stay as they are; `isOnCard` already guards the reads. DOMAIN_RULES §22, "Which records are on a card".
- **Change months' "1100":** its Monthly payment was a `HelpTextField`. It's the kit's `AmountField` now, like every other money field, so it reads 1,100.00 until focused and has the calculator.
- **Credit's total row:** `LabelAmount` in `card_cards.dart` stacks only when "Credit debt" and its amount can't fit beside each other (`stackBelow` from the amount's width), so it's one line on a 412 phone and stacks at 200% text.
- **Log expense from an account's page:** reproduced from the code, since the spare emulator's screenshots came out black. Its display had gone to sleep, and its own PIN screen captures black; once it was kept awake and unlocked it showed fine. The page's own Log expense already starts on its account. The note came from New › Log expense on a pay-later account's page: a card's or pay-later account's page has no purchase action, and New didn't know which page was open, so it started on My money with the first card. I picked New following the page: on an account's page it starts on that account, on a card's or pay-later account's page on Credit & Installments with it (`expenseFromPage`, read from the open page's route).
- **The failing tests:**
  - `shell_test`'s Android D2 journey looked for Dark right under Settings; a phone's Settings is rows since milestone 8, so `shell_journey` opens General first. Both D2 journeys pass.
  - `life_dashboard_test`'s "4 overdue" was the demo's count on one day. The test works the count out from the tab's own source.
  - `debts_dashboard_test`'s Overdue tile has added credit's overdue months since 0.8 (`ac8f0ce`), as What you owe adds credit's balances. The test only added the debts', so it failed on days the demo has a card overdue. It adds both now.
  - `debt_screen_test`'s "These are right" passed five runs alone and in its file. Its save runs on the real store, and `localSettle` only waits while a spinner shows, so under load it could check before the save finished. The test now waits for "Amounts confirmed", a few seconds at most.
- **Version:** 0.9.0+21; `verify-release-source.py` passes. `release_identity.dart`'s comment names 9.7's test builds.
- **Docs:** PRODUCT_AND_FEATURES (App lock and Notifications "since 0.9", Payment amounts that match the lender, §6.2), DOMAIN_RULES §22, DESIGN_SYSTEM (0.9's log rows marked approved with their dates, Credit's total row, New on a page, three new log rows), ARCHITECTURE §7.1 (`local_auth`), DATABASE ("0.9: no schema change" and `update:seen`), OPERATIONS_AND_RELEASE (the 0.9.0+21 entry, 9.7's test builds, Windows builds need Developer Mode), DEVELOPMENT_HISTORY, the README. This plan moved to `docs/archive/`.
- **What's new (`0.9.0.txt`):** the motion highlight says the buzz is a phone's; Fill the rest fills the payments I haven't typed (it said it finished the last one); Fixes gained Change months, Credit's total and New's Log expense.
- **Screenshots:** 0.8's 24 moved to `docs/archive/screenshots-0.8/`, and the same 24 retaken from the demo with `readme_screenshots_test.dart` on Windows (Developer Mode on), each checked. The README's captions still fit them.
- **Spacing on a phone (after my look at 0.9.0 on the spare emulator).** I sent two screenshots, Credit's Due next rows and its tiles, and asked for a check of the rest. Picks in the banner, then built:
  - Due next's rows put the amount over a flush Log payment (`AmountOverLink`, as a debt's payments), the pair one target, so a row is about 65 tall, not 97; an overdue row's pill goes where a row's pill goes. `AmountWithLink` had no other use, so it's gone.
  - KPI tiles measured every label as if its tile had a chevron and an ⓘ, so a label could take a line more than it does. `DashboardGrid` now passes each tile's marks down (`KpiMarks`), and a tile measures the set's labels with them.
  - Your credit's Credit debt total lines up with the rows on a phone, as Money's totals do.
  - `PlacesCard`, a goal's accounts, Welcome's two choices and Sync's waiting rows start their dividers at the text (`ListGroup(leading: true)`).
  - Activity's day totals end over the rows' amounts on a phone, clear of the chevron or ⋯.
  - Left as they are: links' 8 indent and Upcoming by month's headroom. Not spacing, only noted: Life's tab row doesn't scroll the picked chip into view.
  - Then two more screenshots: Activity with empty space under it, and Import blank. A scroll or tap during a tab's slide springs the view back (`SwipeTabs.settle`), which took the slide over, and nothing then let the tab I'd left go, so it stayed under the new one at its own height. `settle` lets it go once it's back. Seen on the emulator both ways; `design_system_kit_test` has a check that fails without it.
  - Then the rest on the emulator: Tasks, Groceries, Meals, Learning, Books, Career, Groups (local profile), New, Log expense, the profile sheet, Settings, Notifications and Connection. Nothing else found.
  - Tests: new checks in `credit_widgets_test` (the total's edges), `money_b_dashboard_test` (Due next's pair), `design_system_kit_test` (the tiles' reserve, the places card's divider) and `money_dashboard_test` (a day's total); the tiles' and the day total's checks fail without their fix. Each file alone: `design_system_kit_test` 75, `money_dashboard_test` 38, `credit_widgets_test` 16, `onboarding_pages_test` 72, `consistency_sweep_test` 17, `release_notes_test` 22, and `money_b_dashboard_test`'s 63 others with its new test alone. Analyze and format clean on the changed Dart files.
- **CI's first full run on 0.9 (the PR to `main`):** 2,809 passed, 15 failed, in four groups.
  - The crash tests (P1 2, P2 2, P5 4) run the local store in a plain Dart process. Since 9.6 `local_store.dart` imported `release_notes.dart`, which loads Flutter, so their workers couldn't start. The `update:seen` key, its note and the version parsing moved to `release_identity.dart`, which has no Flutter; `release_notes.dart` exports them, so nothing else changed.
  - `money_form_test`'s command values (4) expected every starting value saved, the card's id included; since #5 a record that isn't on a card saves none. Its `kept` check now applies `withoutStrayCard` and checks the id is gone.
  - `release_lifecycle_widgets_test` (2) put Profile straight under the test app's Navigator; since 9.5 a phone opens Devices as a page over the rows, and that page outlived the removed profile. In the app the shell's own Navigator goes with the profile, so the test now gives Profile one too.
  - `financial_widgets_test`'s D3 (1) tapped the first "Add a debt", Debts' own button under the open New menu since 0.9; it taps New's item now.
  - Each file alone here: P1 2, P2 2, P5 4, `money_form_test` 43, `release_lifecycle_widgets_test` 2, `financial_widgets_test` 3, `release_notes_test` 22; `verify-release-source.py` passes.
- **Tests, each file alone:** `shell_test`'s D2 journeys 2, `life_dashboard_test` 57, `credit_widgets_test` 16, `card_data_test` 31, `debts_dashboard_test` 32, `debt_screen_test` 13, `shell_parity_test` 41, `release_notes_test` 22, `update_check_test` 24, `update_views_test` 7, `release_environment_test` 1, `consistency_sweep_test` 17. `flutter analyze` and `dart format` on the changed Dart files: clean. A link check over the changed docs: 0 broken.
