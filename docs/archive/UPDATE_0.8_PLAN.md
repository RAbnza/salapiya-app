# Salapiya 0.8 update plan

**Archived (Releasing 0.8, December 2026).** 0.8.0 shipped from this plan. Its rules and designs are in the main docs, each written in during its milestone, so this file is now the record of how they were reached: the ideas, each milestone's "As built", and the decision log. App lock and Notifications, and their rules R4 and R10, wait for the next version.

Branch: `update/0.8` (from `main` at the `0.7.0` release, 3 November 2026).

This is my working document for the next big update. It started as a list of ideas with what I already knew about each one. I'm planning it in three stages, each reviewed before the next: an audit of the code behind every idea, then designs and rule changes, then the build order (the milestone list in §5). Each milestone is then built in its own session. This document stays the source of truth for the update until it ships. After that, its decisions move into the main docs and this file goes to `docs/archive/`, the same way the redesign roadmap did.

The ideas aren't final. Planning can firm them up, push back on them and add things I hadn't thought of.

**Where it stands.** The audit and the designs are done and their questions answered (3 November 2026). The designs are under each idea, with the rule changes, data and sync, and my own setup at the end of §3. The milestones and their order are in §5, approved the same day. Building starts with milestone 1, and §5's status column tracks progress.

## Contents

- [1. Goals](#1-goals)
- [2. Ground rules](#2-ground-rules)
- [3. Ideas](#3-ideas)
- [4. Open for suggestions](#4-open-for-suggestions)
- [5. Milestones](#5-milestones)
- [6. Decision log](#6-decision-log)

## 1. Goals

- Make the things I already do every month less of a chore: recurring budgets, groceries, meal prep.
- Turn a Shared Expenses group into a real shared space for a household or any group doing something together, not just a place to split bills. Right now my brothers and I plan our house renovation in Google Sheets; I want that to live in the app.
- Clean up the parts of the app that grew awkward: quick actions on Android, where Profile and Settings live, where reminders live, landscape on Android, moving between tabs, and editing records after they exist.
- Make signing in and opening the app feel safer and more like one app: Google sign-in inside the app, "Continue to Salapiya", and an optional app lock.
- Make updating easy: the app tells me about new releases and, if it can, installs them itself.
- Keep everything consistent with the design system, so the new parts look like they were always there.

## 2. Ground rules

These come from the existing docs and still apply to everything in this update:

- [CLAUDE.md](../../CLAUDE.md) working rules: targeted tests only, minimal changes, no commits without my approval, manual checks at the end of UI work.
- [DESIGN_SYSTEM.md](../DESIGN_SYSTEM.md) for every screen and component: theme tokens only; light, dark and high contrast; Windows and Android share components. New components go into the kit and the component gallery.
- The glossary in DESIGN_SYSTEM §7: Salapiya **tracks** money activity that happens elsewhere. It never lends, borrows, pays or moves money. That matters for group budgets and contributions; they're plans and records, not payments.
- [DOMAIN_RULES.md](../DOMAIN_RULES.md): exact money in centavos, corrections that keep history, no guessing. Where an idea here conflicts with a rule, the plan says so and proposes the rule change for my approval. Rules don't change quietly.
- Offline first, profile isolation, and non-destructive migrations ([DATABASE.md](../DATABASE.md)). Anything shared with a group also needs server work (Supabase tables, RLS, PowerSync streams in `services/salapiya/p0/`), and the hosted backend is on a free tier ([ARCHITECTURE.md](../ARCHITECTURE.md), [OPERATIONS_AND_RELEASE.md](../OPERATIONS_AND_RELEASE.md)).
- Milestones are named by what they build ("Recurring budgets", "Groceries"), never by session number.

## 3. Ideas

They're in no particular order; working out the order is part of the plan (§5). Each idea has what I want, what's there now (corrected where my first notes were wrong), what I found in the code, and the design. The rule changes, data and sync, and setup for all of them are collected at the end of this section.

### Findings that affect several ideas

**Three kinds of records, three ways of syncing.** Every new feature has to land in one of these, and none of them suits lists you tick off.

| Kind | Where it lives | How it syncs and what the server checks | Limits |
| --- | --- | --- | --- |
| Money: accounts, transactions, debts, cards, budgets, goals, recurring items | Immutable commands in `local_command`, `local_revision`, `local_posting` (`lib/local/local_store.dart`) | `p2_command`. The server replays each command through `salapiya_p2.plan`, a chain of wrappers: each migration renames the previous `plan` and adds a layer (for example `20261029004400_debt_schedule_cadence.sql`). | `p4_command` lets values carry any string keys (up to 512, each up to 20,000 characters), so new keys pass the contract check, but every rule the server enforces has to change in a new wrapper as well as in Dart. |
| Life: tasks, events, learning, books, career | Append-only `life_revision`; each change is a new version (`lib/life/life_store.dart`) | `p5_command`. `salapiya_p5.validate` (`20261026003400_p5_private_life.sql`) accepts only the seven known kinds, each with a fixed field list. | 20,000 commands and 10,000 records per profile, for its whole life (`p5_submit_command`). A new kind needs a migration that replaces `validate`. |
| Groups | One JSON document per group in `salapiya_p3.groups` | Every command rewrites the document, adds an activity entry, and republishes each member's copy plus every bill, settlement and activity entry as `p3_resource` rows (`salapiya_p3.publish`, `20261025001800_p3_incremental_entitled_projection.sql`). | 100 people, 1,000 bills, 1,000 settlements, 100 revisions per bill. |

Groceries, meal prep and group lists are mostly ticking things off and small edits. On Life's model every tick is permanent history and counts towards the 20,000 lifetime cap; a weekly 30-item list uses about 1,500 of it a year on ticks alone. On the group model every tick rewrites and republishes the whole group to every member and adds to its activity forever. So they get a fourth kind, **lists**: non-money records that keep their current state and who changed it last, with version checks, but no permanent per-change history, in their own tables and stream. ARCHITECTURE §8.4 already allows record-version conflicts for non-financial entries; "corrections keep history" stays the rule for money. I approved this on 3 November 2026; its design is in [The lists kind](#the-lists-kind) below.

**Free tier.** As OPERATIONS_AND_RELEASE lists it (checked 29 October 2026): Supabase 500 MB database, 5 GB egress, 1 GB file storage, a pause after a week idle; PowerSync 500 MB hosted, 2 GB synced a month, 50 peak connections, deactivation after a week idle. Lists and group tools are small text rows and fit easily. PowerSync's own docs still give 50 peak connections on the free plan; new connections past that get a 429 while existing ones keep syncing.

**Editing is uneven** (feeds 3.17):
- Budgets, goals, recurring items and every Life item already have Edit.
- Debts and cards can be corrected only while nothing depends on them, in Dart (`planNativeFinance` in `lib/finance/finance_rules.dart`) and on the server (`20261026002400_p4_debt_authority.sql`, `20261026002100_p4_card_authority.sql`). A debt with a schedule or a payment can't be corrected at all.
- Accounts and categories can't be renamed: a trigger (`local_account_metadata`) blocks any change but archiving, and `local_category` is immutable.
- Groups have no rename on the server (`salapiya_p3.apply` has no such operation).

**Tabs and quick actions are already central.** `AppTabs` (`lib/design_system/kit/tabs.dart`) is used by exactly the five section screens, so swiping (3.12) can live in one place. Android's + sheet (`showNewSheet` in `lib/app/shell.dart`) lists `newItemsFor(destination)`, the same list behind Windows' New menu, Quick create and Go to.

**What the platforms allow for free** (checked 3 November 2026; details under each idea):

| Need | Free? | What it takes |
| --- | --- | --- |
| Google sign-in inside the app on Android (3.15) | Yes | Either the native picker (`google_sign_in` 7.x, which uses Credential Manager, then `signInWithIdToken`; new dependency plus an Android OAuth client), or a Custom Tab over the app (no dependency, no setup). |
| Browser tab closing itself on Windows (3.15) | Not reliably | Browsers only let a page close a tab it opened, or one with a single history entry. After Google's account page the tab has several. A "You can close this tab" page is possible. |
| "Continue to Salapiya" (3.16) | Windows: no. Android: probably, with the native picker | Supabase's custom domain is a paid add-on on a paid plan. Brand verification is free but needs every authorized domain verified as mine, and `supabase.co` can't be. |
| Update check from GitHub Releases (3.19) | Yes | The repo is public; `releases/latest` answered without sign-in on 3 November 2026. Unauthenticated limit: 60 requests an hour per IP. |
| Installing updates in the app (3.19) | Yes | Android: the "install unknown apps" permission and the system installer (it always asks me to confirm). Windows: run the per-user Inno setup silently. |
| App lock with fingerprint or Windows Hello (3.18) | Yes | `local_auth` (Flutter team; Windows support is the endorsed `local_auth_windows`). The PIN itself needs no new package. |
| Richer Windows toasts (3.2) | Yes | `flutter_local_notifications`, already a dependency. |

### The lists kind

The shared foundation for Groceries (3.4), Meals (3.5), group lists, tasks, notes and the plan (3.6), and the shared profile picture (3.10).

- **What it is.** A list (`kind`: `grocery`, `usual`, `food`, `dish`, `mealPlan`, `foodLog`, `groupList`, `groupTasks`, `groupNotes`, `groupPlan`, `billTemplate`) with items. A list belongs either to my profile or to a group, never both. Each list and item keeps its fields, a version, who created it and when, who changed it last and when, and an archived or deleted flag. There's no history of every change.
- **Changes.** Every write names the version it started from. If the row moved on in the meantime, the change is refused and kept on this device as "Someone changed this first" with Keep theirs or Use mine. One exception: ticking or unticking an item (`done`) always applies, last tick wins, because two people ticking the same item mean the same thing.
- **Deleting.** List items, tasks and notes can be deleted (a tombstone row so other devices learn about it). Lists are archived, then can be deleted. Nothing here is money, so this doesn't touch the corrections rule.
- **Money stays separate.** Estimated prices, planned shares and calories are plain numbers on lists. Nothing in a list posts to the ledger or changes a group balance. Links to money records (an expense logged for a trip, a bill for a bought item) point at the real record, which is made through its normal form.
- **Amounts.** Quantities, prices and nutrition are exact decimals stored as text, like money; nothing uses floating point.
- **Local data.** New tables `list_doc` and `list_item` (plus `list_conflict` for refused changes), created by a non-destructive migration in `local_store.dart`, schema version 8. For a connected profile they're PowerSync-managed tables; for a local-only profile, ordinary tables that never sync.
- **Server.** New tables `public.p8_list`, `public.p8_item`, `public.p8_member` (who is an active member of which group, kept up to date by a wrapper around `salapiya_p3.publish`) and `public.p8_avatar`, with forced RLS and SELECT-only grants. All writes go through one function, `p8_apply`, which checks the session (`salapiya_p0.require_current_session`), ownership or active membership, role where needed, the kind's fields and sizes, versions and caps, and is idempotent by operation id. Its receipts are kept 30 days, not forever, because they only guard retries.
- **Streams.** `p8_personal_lists`, `p8_personal_items`, `p8_group_lists`, `p8_group_items`, `p8_avatars`, each with the same `p7_sync_session` check as today's streams; group rows only for active members.
- **Caps.** Per profile and per group: 500 lists and 10,000 items. A note is up to 5,000 characters; other fields up to 2,000.
- **Lifecycle.** Account erasure (`20261029003900_release_account_erasure.sql` and the later boundary migrations) deletes my personal lists and avatar and detaches my id from group rows, like other group evidence. Backups get a new optional `lists` section; older backups restore without it. Restoring a connected profile downloads its lists again.

### 3.1 Recurring budgets

**What I want.** When I create or edit a budget, I can make it repeat every month, every week, or on a schedule I set, for example every payday. My "Food Allowance" should reset each month (or when my pay comes in) without me creating a new budget every time.

**What's there now.** A budget has a category, a limit and one period, from a start date to an end date (stored as `endExclusive`). See `lib/finance/planning_*.dart` and `lib/features/planning/`. DOMAIN_RULES V2-C rejects any overlap for the same category, including archived budgets, and says there's no rollover.

**What I found.**
- A budget is a money command (`financeType: budget`) checked in `planPlanning` (`lib/finance/planning_rules.dart`): expense category, limit (zero allowed), 1–366 days, net or gross, active or archived, and the overlap check. The server repeats all of it in `20261026002600_p4_planning_authority.sql`. Edit is a correction with a reason; budgets can't be reversed, only archived.
- Recurring income, bills and subscriptions already exist (`financeType: recurrence`, `lib/finance/recurrence_rules.dart`, server `salapiya_p2.p4_dates`): daily, weekly or monthly, with an end date or a count, and occurrences generated in windows.
- Affected elsewhere: the Planning tab and budget page (`planning_tab.dart`, `planning_pages.dart`, `planning_cards.dart`, `planning_data.dart`), the Overview's Budgets card and gauge, Reports' budget comparisons (`report_data.dart`), and `sameBudgetTerms`, which refuses totals across different periods.
- If each period stays its own budget, consecutive periods never overlap and V2-C holds. Rollover would change V2-C.

**Design.**
- **One budget, many periods.** The budget form gets a Repeats field: Doesn't repeat (today's budget), Every month on day D (with the last valid day in short months), Twice a month on two days (15 and the last day by default, for payday), Every week from a weekday, or Every N days. Each period stays 1–366 days. Category, limit, and net or gross are as now; an optional end date stops it.
- **Periods are worked out, not stored.** It's one record, `financeType: budgetSeries`. Its periods follow from the definition, so nothing is written on a schedule and nothing new syncs each month (V2-B's "no read inserts occurrences" stays true). A period's result is the existing whole-period comparison over that period's dates, from the immutable postings, as V2-C requires.
- **Overlap.** A repeating budget covers one unbroken span, from its start to its end (or with no end). For the overlap rule the whole span counts as this category's budget, so a one-off budget for the same category inside it is refused, with a message that points at the repeating one. Consecutive periods inside the span can't overlap by construction.
- **Changing it.** Edit asks "Starting when?": this period or the next. Earlier periods keep their old limit, because each edit is a new revision with a `from` date and a period uses the revision in force on its first day. A new repeat pattern starts at the next period. "Change only this period" stores a `budgetPeriod` record (the series, the period's first day, the limit and a reason).
- **Stopping.** Stop repeating ends it after the current period. Archive works as for any budget: hidden from active summaries, history kept.
- **Making an existing budget repeat.** Make it repeat starts a series the day after that budget ends, so nothing overlaps.
- **Rollover: none.** Each finished period shows what was left as information ("₱1,240.50 left last period"); it never adds to the next limit. V2-C's no-rollover rule stays.
- **Payday.** Twice a month covers the 15th and the last day. Tying a budget to a recurring income's dates isn't in 0.8: it would make the budget change whenever that income's rule changes.
- **Screens.** The budget form (Repeats with an `OptionPicker` and help), the budget page (a Current period card, then Past periods as a table: period, limit, spent, left or over), Planning's list (the current period of each series), the Overview's Budgets card and Reports (each budget labelled with its own period, never one total across different periods).
- **Data.** No new tables: new finance types `budgetSeries` and `budgetPeriod`. A server wrapper migration checks them as Dart does, including the span overlap against one-off budgets and other series. A series can be corrected with a reason, never reversed.

### 3.2 More detailed notifications on Windows

**Moved to the next version (27 November 2026).** It's built there, with the app lock; see milestone 18 below. This section stays as the record.

**What I want.** The notifications on Windows should show much more detail.

**What's there now.** Reminders show as Windows toasts (`lib/life/native_notifications.dart`), and the app has its own attention items and bell in the shell (`NotificationsButton` in `lib/app/shell_tools.dart`; `title_bar_tools.dart` holds the clock, not the bell).

**What I found.**
- The toasts are short on purpose. Every one says "Salapiya reminder" and "You have something coming up. Open Salapiya to see it.", with the date only if I turn on Include the date. DESIGN_SYSTEM (Life: Reminders) says titles, amounts, company names, contacts and notes never show. So more detail is a rule change, and it has to be something I opt into.
- The Windows toast is sent with an empty `WindowsNotificationDetails`: no buttons, no grouping, no second line. Tapping one already opens the item's page.
- The bell only counts four things: payments to confirm, waiting to sync, signed out, sync needs review. Nothing that's due shows there.
- Reminders cover Personal, Tasks, Learning, Books, Career, Debts, Cards and Recurring (`reminderModules` in `device_reminders.dart`), with the nearest 128 within 90 days scheduled.
- `flutter_local_notifications` 22.3.3 is already in the app and supports Windows toast buttons and more text, so no new package.

**Design.** Both the toasts and the bell, and Android's notifications get the same words (one code path; only the buttons are laid out differently).
- **What may show** (per device, in Settings › Notifications):
  - Private: today's words. Still the default.
  - What it's about: the type and the item's title, for example "Debt payment due today · Car loan" or "Task due tomorrow · Renew passport". Career reads "Career follow-up", with no company.
  - What it's about, with amounts: adds the amount, for example "₱3,500.00 due today".
  - Notes, contacts and company names never show at any level. Include the date stays.
- **Windows toast:** the type on the first line; the title and when on the second (the amount too if allowed); buttons Open, Snooze 1 hour and Dismiss. A toast has fired by definition, so Snooze keeps the existing "only once it has fired" rule. Tapping opens the item, as now.
- **With the app lock on (3.18),** What may show is held at Private, because a notification shows on a locked screen.
- **The bell becomes the notification panel**, with two groups:
  - Needs attention: today's four rows, plus "Salapiya 0.9.0 is available" (3.19) and "Kuya confirmed a payment for you" (3.3).
  - Coming up: overdue items and the next three days from the same sources as reminders (debt and card dues, recurring items, tasks, events, follow-ups, my group tasks, meal prep days), at most six rows, then See all (Life › Calendar). Amounts follow Hide amounts.
- **Rule change:** R4.

### 3.3 Group admins in Shared Expenses

**What I want.** The person who created a group is its main admin. They can make other members admins too. Admins can confirm a payment on behalf of the person who received it. In my household, one brother says "yes, I got it" but never taps confirm, and it blocks everything.

**What's there now.** Groups have an owner and members (`lib/shared/`, `lib/features/finance/`, server SQL in `services/salapiya/p0/supabase/`). A reported payment stays pending until the recipient confirms it (DOMAIN_RULES Shared Expenses §28–30). The owner can only record a receipt for a manual (unregistered) participant, and that record notes it wasn't confirmed by the recipient (§36).

**What I found.**
- All group authority is in `salapiya_p3.apply` (`20261025000700_p3_shared_authority.sql`, wrapped by later p3 migrations). The document has one `owner`; each person's join intervals carry a role, `owner` or `member`. Owner-only operations: add a manual participant, invite, revoke, remove, transfer ownership, archive. The owner can also report a payment for a manual sender and confirm one for a manual recipient (marked `manual`).
- PRODUCT_AND_FEATURES §9.2 already expects this: correcting someone else's bill is never quietly allowed, and "any exceptional admin handling needs its own attributed workflow, designed separately". Confirming for a registered recipient is the same kind of thing.
- Client side: the owner checks are in `lib/shared/shared_data.dart`, `shared_lifecycle_tab.dart` (Manage Group) and `shared_pages.dart`; confirmation is in `shared_payments_tab.dart` and `shared_controller.dart`.
- Affected: the to-confirm badge and bell count, pending aging, History and People.

**Design.**
- **Roles.** Main admin (today's owner; the data keeps the name `owner`), admins (a new `admins` list in the group), and members. The app says "Main admin" where it said "Owner".
- **Who can do what:**

  | Action | Main admin | Admin | Member |
  | --- | --- | --- | --- |
  | Everything members can do (bills, payments, lists, tasks, notes) | Yes | Yes | Yes |
  | Invite, revoke invitations, add or rename manual participants | Yes | Yes | No |
  | Rename the group, turn group tools on or off, edit the group plan (3.6) | Yes | Yes | No |
  | Confirm a payment for its recipient | Yes, any time | Yes, any time | Only one they sent, after 3 days pending |
  | Remove members, archive, make or remove admins, hand over the main admin role | Yes | No | No |

- **Confirming for someone** ("Confirm for Brother 1"), decided 3 November 2026 (question 5):
  - Only on a pending payment, never by its recipient (they confirm normally).
  - **Admins** (the main admin included) can confirm any pending payment for its recipient at any time, including a payment they sent themselves. An admin has the highest authority in the group.
  - **Members** can confirm a payment they sent themselves, but only once it has been pending three days, and never anyone else's.
  - Either way it asks for a short note ("He told me he got it") and a tick that says the recipient hasn't confirmed it themselves.
  - Plainly: this lets a sender mark their own payment as received without the recipient. What keeps it honest is the label, the recipient's notice, the recipient's dispute at any time, and the history. That trade-off is mine.
- **What it records.** The payment becomes confirmed, with `onBehalf` (the recipient), `by` (who confirmed) and the note. It counts as confirmed in balances; that's the point. It never reads "Confirmed by recipient". It reads, with its own icon:
  - "Confirmed by Kuya for Brother 1" when a third person, an admin, confirmed it;
  - "Confirmed by the sender, an admin" when an admin confirmed their own payment;
  - "Confirmed by the sender after 3 days" when a member did.
- **The recipient's side.**
  - Their bell shows "Kuya confirmed a payment for you" until they open it.
  - They can Confirm it myself: their own confirmation is added and the label becomes "Confirmed by recipient".
  - Or That's not right: it moves to disputed with a reason, balances go back as for any dispute, and it's settled through the existing transitions. The amount is never edited.
- **History** shows each step: who, when, and the note.
- **The main admin leaving** follows the existing rule: hand over first, to an admin or a member. If the main admin's account is deleted, the existing owner-loss policy applies. Admins keep their admin rights but get none of the main admin's.
- **Server.** A new wrapper around `salapiya_p3.apply` adds operations `role` (main admin only), `rename`, `tools` and `plan`. It lets an admin, or a sender after three days pending (measured from the report's server time), resolve with `confirmed` on behalf, with the same source and balance checks a recipient's confirmation runs. It also adds the recipient's two follow-ups (confirm it myself; a confirmed-on-behalf payment moving to disputed). All checks are in the database; the Dart mirror only decides what to offer.
- **Rule change:** R3.

### 3.4 Groceries (Life)

**What I want.** A Groceries area in Life: shopping lists I can tick off as I buy things, so I can see what's bought and what isn't, plus anything else that helps when I'm going grocery shopping.

**What's there now.** Nothing. The only grocery thing is the default expense category "Groceries" (`category-groceries`, `defaultLocalCategories` in `local_store.dart`).

**What I found.**
- On the Life model each tick is a permanent revision and counts towards the 20,000-command lifetime cap (see the findings above), so lists use the lists kind.
- "Log this trip" fits the existing expense form: it can open Log expense with the Groceries category and the list's name filled in, and I enter the real total. Nothing posts by itself.
- Estimated prices are plans, not money records, so they can live on the list without touching the ledger.
- Affected: Life's tabs (`lifeTabs` in `lib/features/life/presentation/life_screen.dart`), Life preferences (show or hide a tab), the + sheet and New menu, Go to, and backups (lists have to be in them).

**Design.**
- **Where.** Life › Groceries. Header: "2 lists open". Cards: Next trip (the accent: the nearest open list, "12 of 20" and its estimated total), Your lists, Usual items.
- **A list:** name, store (optional) and date (optional).
- **An item:**
  - name;
  - amount (exact decimal) and unit: pc, g, kg, ml, L, pack, dozen, or my own word;
  - aisle: Produce, Meat and seafood, Dairy and eggs, Bakery, Pantry, Frozen, Drinks, Household, Personal care, Other;
  - a note, and an estimated price (exact ₱).
- **Shopping view.**
  - Items are grouped by aisle, with 48 targets.
  - A tap ticks an item; ticked ones move to "In the cart" at the bottom.
  - It shows the estimated total and what's in the cart.
  - It works offline.
- **Usual items.** One list per profile I pick from ("Add usual items", with checkboxes). Copy list starts the next trip from an old one.
- **Done shopping.**
  - It marks the list done and offers Move what's left to a new list.
  - Log this trip opens Log expense with Groceries, the store as the title and today's date. The amount is left empty, with the estimate as a hint, because the receipt is the real figure.
  - Saving links the expense to the list ("Logged · ₱2,345.60", which opens the expense). Nothing posts by itself.
- **Price memory (S6).** The Foods catalog (shared with Meals, 3.5) remembers the last price, unit and store I gave an item; adding it again fills the estimate, which I can change.
- **Calendar.** A list with a date shows on Life › Calendar under a new source, Groceries, which I can hide like the others.
- **Moving to a group (S8).** Move to a group copies the list into a household group and archives mine; Copy to my lists goes the other way.
- **Data.** Lists kind, personal scope (`grocery`, `usual`, `food`).

### 3.5 Meals, meal prep and calories (Life)

**What I want.** A calorie tracker and meal prep plans. For example, I make a meal prep plan for a diet dish, list its ingredients with amounts (1 kg of something) and other useful notes, and when I'm ready there's a quick way to add those ingredients to a groceries list.

The idea wasn't solid at first. The design below works out how it works and how it connects to Groceries and the rest of the app: dishes with ingredients, meal prep plans, a calorie and nutrition log, adding ingredients to a grocery list with amounts merged, and where nutrition numbers come from (entered by hand, since the app has no online food database and stays offline).

**What I found.**
- Nothing exists.
- Merging amounts needs units I can add up exactly. Grams and kilograms, millilitres and litres, and pieces convert or add cleanly; "1 cup" and "a pinch" don't. Amounts are exact decimals, like money.
- Calories and nutrients are hand-entered, so they're only as good as what I type. The app should never claim a total it can't add up.
- Meal prep days could show on Life › Calendar, which already merges several sources.

**Design.** Life › Meals, with three views in a segmented control: Plan, Dishes, Food log.
- **Foods.** One catalog, shared with Groceries:
  - name and default unit;
  - calories, protein, carbs and fat per 100 g, per 100 ml or per piece, exact to one decimal;
  - the last price.
  - All typed by hand, once, then reused.
- **Dishes.**
  - Name, how many servings it makes, ingredients (food, amount, unit), steps and notes, and tags such as "diet".
  - Per serving: calories and the three macros, worked out exactly when every ingredient has numbers and a unit that converts.
  - Otherwise it says "Incomplete: 2 ingredients have no calories" and shows no total, rather than a total that's too low.
- **Meal prep plans.**
  - Name, the dates it covers and the cook day or days.
  - Dishes with how many batches.
  - Which meals they cover: breakfast, lunch, dinner or snack, on which days.
  - It shows servings needed against servings made.
- **Add ingredients to a grocery list.**
  - Choose a list, or a new one.
  - Review shows each line as merged, added, or kept separate:
    - the same food in a compatible unit merges into one line (g with kg, ml with L, pc with pc);
    - incompatible units stay as separate lines marked "from Chicken adobo".
  - Confirm adds them, and each item remembers the plan it came from.
- **Food log.**
  - A day at a time, under Breakfast, Lunch, Dinner and Snacks.
  - Each entry is a dish (servings), a food (amount), or a quick entry (a name and calories).
  - The day's totals show against an optional daily target: calories, plus protein, carbs and fat if I set them.
  - Week view: each day's total, and the average over the days that have entries.
  - Log from plan adds today's planned meal.
- **Calendar and reminders (S7).** Cook days and planned meals show on Life › Calendar under a source, Meals. A reminder type, Meals, covers cook days and is off by default.
- **Words.** Arithmetic only: no health advice, no "good" or "bad" foods.
- **Data.** Lists kind, personal scope (`food`, `dish`, `mealPlan`, `foodLog`).

### 3.6 Groups as a shared space

**What I want.** Groups do more than split bills. Shared Expenses keeps everything it does today, but probably moves under something bigger. For our renovation we need:
- a shared budget and a plan for how much each person contributes, separate from personal budgets;
- shared lists or tasks of what we want: appliances, furniture and so on, with prices and who's handling it;
- whatever else a household or a group with a project needs.

It isn't only for renovations. It should work for any group project or household.

**What I found.**
- Groups only exist for connected profiles: creating or joining one needs Google sign-in (PRODUCT_AND_FEATURES §9.1). Anything new in a group inherits that, and manual participants can be named on items but can't act.
- Lists and tasks can't go in the group document (every tick would republish the whole group to everyone). They need their own server tables with group-scoped RLS, a stream filtered by current membership, and a decision on what former members keep (PRODUCT_AND_FEATURES §9.5).
- A shared budget and contribution plan are planning records, not money. "Brother 1 has put in ₱20,000" can only come from something recorded. The app never holds the money, so the words have to say "recorded", never "in the fund".
- Linking a list item to a bill when it's bought fits the existing Add shared expense flow.
- Affected: the Shared Expenses frame (`lib/shared/shared_screen.dart`, `shared_header.dart`, `shared_hub.dart`), its tabs, the group chooser and default group, and the sidebar and dock (3.8).

**Design.**
- **Where.** The section is renamed Groups (3.8). Creating a group asks what it's for (Splitting bills, A household, or A project or trip); that only decides which tools start on. Admins change tools later in Manage Group.
- **Tools.**
  - Expenses is always on: today's Bills, Payments, Balances, My Records and History, unchanged.
  - Lists, Tasks, Plan and Notes are optional.
- **Tabs.** Home · Bills · Payments · Balances · Lists · Tasks · Plan · Notes · People · My Records · History · Manage Group. Home and each tool's tab show only when a tool is on, so a bill-splitting group keeps today's seven tabs.
- **Home.**
  - What needs me: payments to confirm, tasks assigned to me.
  - Plan progress and open list items.
  - Recent activity.
- **Lists** (the renovation wishlist, household shopping).
  - Each item has a name, amount and unit, estimated price, a link, who's handling it (anyone, manual participants included), a status (To buy, Bought or Not doing), a priority and notes.
  - Add as shared expense opens Add shared expense with the name and estimate filled in. Saving the bill marks the item Bought and links it.
  - A group grocery list uses Life's shopping view.
- **Tasks.**
  - Each task has a title, who's doing it, a due date, done or not, and notes.
  - My tasks with a due date show in my Calendar and reminders, under a new type, Group tasks.
- **Plan** (the shared budget and contributions):
  - A target ("Renovation, ₱500,000"), with optional lines (Materials, Labor, Appliances).
  - Each member's planned share: equal, exact amounts, or percentages turned into exact centavos with the remainder rule of DOMAIN_RULES §49.
  - **Spent on the plan:** bills tagged to it.
  - **Recorded contributions:** confirmed payments tagged as a contribution to it, per person, against each planned share.
  - **Still planned:** list items still To buy, at their estimates.
  - Contributions are ordinary payments between members (usually to whoever is holding the money), tagged to the plan. Balances stay correct with no new money rules.
  - The words are "planned share" and "recorded contributions"; never "fund balance", "pool" or "wallet".
- **Notes (S5).** A title, text up to 5,000 characters and links, pinned ones first.
- **Recurring shared bills (S3).**
  - A bill template with a repeat (monthly on a day, or weekly).
  - Each due period shows on Home and Bills as "Rent for November is ready to add". Adding it opens the normal form, filled in.
  - It never adds itself.
- **Permissions.**
  - Any active member adds and edits list items, tasks and notes, and deletes what they added.
  - Admins can edit or delete any of them, and edit the Plan.
  - Manual participants can be assigned but can't act.
- **Former members** lose access to lists, tasks, notes, the plan and templates when they leave, because none of them is money. Their money history stays as now.
- **Data and server:**
  - the lists kind in group scope;
  - a `plan` tag on bills and payments, which `salapiya_p3.apply` has to accept (its allowed keys per operation are fixed today);
  - the `tools` setting in the group document.
- **Rule change:** R9.

### 3.7 Android quick actions

**What I want.** The Android + button should offer what each section actually has. In Money, for example: add a budget, add a savings goal, add a card, import a file, and the rest. If that's too many, group them into categories that open their own choices, or suggest a better pattern if that would be clumsy for a normal user.

**What's there now.** The + sheet in the Android shell (`showNewSheet` in `lib/app/shell.dart`), with the calculator added during the redesign as its last row. The Overview's quick actions are Windows only; Android's Overview has none.

**What I found.**
- The sheet lists `newItemsFor(destination)`: Overview and Money share one list (Log expense, Log income, Log a transfer, Log a debt payment, Log a card payment in Money only, Add shared expense, Add task). Debts has three, Shared Expenses two, Life two to five. Nothing for budgets, goals, cards, recurring items, imports or files.
- The same list feeds Windows' New menu, the sidebar's Quick create (first three) and Go to's New group, so adding items changes all four. A production allow-list in `newItemsFor` also has to grow.
- Items that need the first download (`_needDownload`) are hidden until it's done; new items need the same check.

**Design.** One scrolling sheet per section, grouped under small headings. Choices that open more choices are the clumsy part, so there's no second level; headings keep a long list easy to scan. The first group is the section's everyday logging, and Calculator stays the last row.

| Section | Groups and actions |
| --- | --- |
| Overview | Log expense, Log income, Log a transfer, Log a debt payment, Split a bill (S4), Add task, Add to groceries |
| Money | **Log:** expense, income, transfer, card payment, debt payment · **Plan:** Add a budget, Add a savings goal, Add a recurring item · **Cards and accounts:** Add a card, Add an account · **Import and files:** Import a file, Attach a file |
| Debts | Log a debt payment, Add a debt, Log a new loan |
| Groups | Add shared expense, Split a bill, Log a payment between members, then Add to a list, Add a task, Add a note when those tools are on |
| Life | Add task, Add event, Add to groceries, Log food, Add a dish, Add a learning goal, Add a book, Add an application (a hidden tab hides its actions) |

Windows' New menu gets the same groups as menu sections, Quick create keeps the first three, and Go to lists them all. Each action opens the form that already exists in its tab; the production allow-list and the first-download check cover the new ones.

### 3.8 How the app is organized

**What I want.** With this much new, the top-level sections might need to change. The plan should decide whether and how: for example where Groceries, meals and groups sit, and whether Overview needs another tab for them.

**What's there now.** Five sections: Overview, Money, Debts, Shared Expenses, Life (`AppDestination` in `lib/prototype/scenarios.dart`). Overview has Summary, Spending, Debts & Dues, Accounts & Activity.

**What I found.**
- The five sections were an approved decision (ARCHITECTURE D09), so changing them is a decision for the log.
- Life already has six tabs (Calendar, Tasks, Reminders, Learning, Books, Career; any but Reminders can be hidden).
- The Android dock fits five labelled items; at large text the labels already drop (`ShellBottomBar.labelMinWidth`). A sixth destination would crowd it.
- The section list is in `AppDestination`, `sectionTabs` in `shell.dart`, the sidebar and rail, the dock, Go to, and the five screens' tab lists.

**Design.**

| Option | Sections | For | Against |
| --- | --- | --- | --- |
| **A (recommended)** | Overview, Money, Debts, Groups, Life | Still five, so the dock and sidebar don't change shape. Groups says what the section has become. Groceries and Meals sit with the rest of my everyday life. | Life grows by two tabs (less one: Reminders moves out). |
| B | Overview, Money, Debts, Groups, Home (Groceries, Meals), Life | Food gets its own place. | Six on the dock crowds it on a phone. A household's things end up split between Home and Groups. |
| C | Overview, Money (with Debts), Groups, Home, Life | Five again. | Undoes D09's decision to keep Debts prominent. |

I chose A on 3 November 2026. With A:
- **Groups** is the renamed Shared Expenses: "Groups" on the dock too. Only words change; `AppDestination.shared`, routes and table names stay.
- **Life:** Calendar, Tasks, Groceries, Meals, Learning, Books, Career. Every tab can be hidden in Life preferences, now Calendar too, since Reminders has left.
- **Reminders** move to Settings › Notifications (3.14). Recurring budgets stay in Money › Planning. App lock goes in Settings › Security; updates in Help and the bell.
- **Overview: no new tab.** It answers where my money stands and what's due, and calories and lists don't belong in that five-second view.
  - Summary's Shared Expenses card becomes Groups: payments to confirm, the default group's plan progress, my open tasks.
  - Next up in Life adds my group tasks and meal prep days.
- **Rule change:** R8.

**Changed on 15 November 2026 (frontend audit, R11).** Android has no Overview: its dock is Money · Debts · Groups · Life · History and it opens on Money. History is a section on both platforms. Windows keeps the Overview, and "Overview: no new tab" no longer holds there: it gains a fourth Summary row and Life and Groups tabs (milestone 13). Tabs show by What to show (milestone 7): the ones I chose, or the ones that hold something.

### 3.9 Android landscape

**What I want.** In landscape, the + button sits next to the floating navigation bar, and the two are centred together as one group, not with the + pushed to the edge.

**What's there now.** `ShellBottomBar` (`lib/app/shell_navigation.dart`) is a column: the + button, end-aligned, above the dock, which is centred and capped at `Space.dockMaxWidth`. In landscape the dock stays centred and the + sits at its right edge, above it.

**What I found.** It's a layout change in one widget. The page's bottom padding is measured from the dock's height (`dockHeight`), so it adjusts on its own. The tests that find `shell-new` and `floating-dock-surface` keep working if the keys stay.

**Design.** When the window is wider than it is tall, the dock and the + button sit in one row, `Space.sm` apart, centred together; the dock keeps its maximum width and the + is centred on its height. Portrait doesn't change.

### 3.10 Profile picture

**What I want.** I can set a profile picture, with sensible limits on file size, type and dimensions. Besides uploading my own, I can pick one of several pictures built into the app.

**What I found.**
- The profile's name lives in `local_profile` and doesn't sync (DESIGN_SYSTEM, Profile and settings). In a group, members see the display name stored in the group document.
- Attachments are encrypted on the device and never leave it; backups hold no files (DESIGN_SYSTEM, Life: Documents; OPERATIONS_AND_RELEASE accepted limitations).
- No new package is needed: `file_picker` is already in, and Flutter can decode, shrink and re-encode an image itself. Material's icons are bundled with Flutter, so built-in pictures need no new assets either.
- Where it shows: the sidebar's profile card, the rail, the Android profile button (`ProfileInitial`), Profile and settings, and, if shared, group People and bills.

**Design.**
- **Three choices** in Settings › Profile › Picture: my initial (today's look, still the default), a built-in picture, or a photo.
- **Built-in pictures.**
  - Twelve icons in eight colours: cat, dog, leaf, sun, moon, star, coffee, book, music, bicycle, house and heart, with the final set chosen in the milestone.
  - The icons are Material's, drawn on a tinted circle.
  - The colours come from the chart series tokens, so they work in light and dark; high contrast draws an outline instead of a fill.
  - Each is stored as a short id, like `icon:leaf:3`.
- **Photo.**
  - PNG, JPEG or WebP, up to 10 MB, at least 128 × 128 and at most 8,000 on a side. The size is read from the file's header before it's decoded.
  - A square crop step (drag and zoom), a new kit component.
  - Saved as a 256 × 256 PNG.
- **Stored on this device.** The built-in choice goes in the profile's preferences, and the photo in a new `profile_picture` table in the encrypted database. Backups include both, in a new optional section.
- **In groups: off by default.**
  - Show my picture in my groups shares a built-in picture as its id, and a photo as a 96 × 96 PNG of at most 32 KB.
  - It goes through a `p8_avatar` row that only members of my active groups receive.
  - Turning it off deletes the server copy.
  - Without it, members see my initial, as now.
- **Shows in:** the profile card, the rail, Android's profile button, Settings, and, for members who share, People, payer chips and History in groups.

### 3.11 Profile and Settings

**What I want.** Settings is in the sidebar, and there's also "Profile and settings" when I click my profile name on Windows. Sort this out so there's one clear place for each thing.

**What I found.**
- Both open the same page. On Windows, the profile card's menu has Profile and settings, Connection, Devices, Backup & recovery; the sidebar footer has Settings and Help, which open the same page on Profile and on Help. Android has the profile button in the app bar.
- The page's tabs are Profile, Connection, Devices, Backup & recovery, Help. Theme and Hide amounts are on Profile; Life preferences and Reminders are links out of it (Reminders goes to Life's tab).
- So it's one page with several doors and some settings that live elsewhere. The fix is in where things sit and what each door is called, not new screens.

**Design.**
- **One page, now called Settings.** Tabs:
  - Profile: name, picture, appearance, Hide amounts, default group.
  - Notifications: the reminder settings from Life, What may show, update notices.
  - Security: app lock.
  - Connection, Devices, Backup & recovery: as now.
  - Help: with About, the version and Check for updates.
- **Doors.** Each is a shortcut into that one page:
  - Windows' profile card shows the picture and name. Its menu: Profile, Connection, Devices, Backup & recovery, and Lock now when the lock is on.
  - The sidebar footer's Settings opens Profile, and Help opens Help.
  - Android's profile button opens Settings.
- **Words.** "Profile and settings" becomes "Settings" in the title, Go to and links. Life preferences stay with Life, linked from Profile's defaults.
- **Changed after review (7 November 2026).** One page with every door made Profile and Settings the same place, so they became two pages. Profile (the profile card's menu): Profile, Connection, Devices. Settings (the footer's Settings and Help): General (appearance, Hide amounts, defaults), Notifications, Backup & recovery, Help; Security joins with the app lock. Android's profile button opens a sheet with both. DESIGN_SYSTEM §2 has the current design.

### 3.12 Swiping between tabs on Android

**What I want.** Inside a section such as Money, I can swipe left or right to move between its tabs. Swiping doesn't move between sections.

**What's there now.** Section tabs are the app's own (no `TabBarView`), so swiping has to be added to that, and it mustn't fight with horizontal scrolling inside a tab (charts, tables, the week strip).

**What I found.** `AppTabs` is used by the Overview, Money, Debts, Shared Expenses and Life screens, each holding the selected tab itself.

**Design.** A kit component, `SwipeTabs`, wraps the tab body in those five screens:
- **Gesture.** A quick horizontal fling (at least 600 logical px a second), or a drag past a third of the width, goes to the next or previous shown tab.
- **No fighting.** Anything inside that scrolls sideways wins: Flutter gives the gesture to the innermost scrollable first.
- **Limits.** Android only, since Windows has the keyboard and pointer. It stops at the first and last tab and never crosses into another section. Hidden Life tabs are skipped.
- **Motion and history.** A 160 ms slide, instant with reduced motion. The tab row scrolls the new tab into view, and the shell's history records it as it does a tap.
- **Screen readers** still use the tabs as buttons.
- **Gallery.** It gets a component gallery entry.

### 3.13 One-time debt payments

**What I want.** When I schedule a debt, I can say it's paid back in one go, for example in a month, instead of setting it up as monthly with a single payment. I wasn't sure a separate option is better than "monthly, 1 payment", so the plan had to decide.

**What's there now.** A debt schedule's frequency is weekly, monthly, yearly or custom (every N days), in `debtScheduleFrequencies` and `validateDebtCadence` in `lib/finance/debt_rules.dart`. The explicit schedule rows are the real record; the frequency only describes them.

**What I found.** The server checks the same list in `20261029004400_debt_schedule_cadence.sql`, so a new choice needs a wrapper migration too. "Monthly, 1 payment" already works; it reads oddly and asks how often, which doesn't apply.

**Design.** A separate choice.
- **The form.** The schedule form starts with "How do you pay it back?": In one payment, or In installments.
  - In one payment asks only for the due date and the amount (defaulting to what's owed). It saves `frequency: once` with exactly one schedule row.
  - In installments keeps weekly, monthly, yearly and custom.
- **Pages** print "One payment on 3 Dec".
- **Existing schedules.** "Monthly, 1 payment" schedules stay valid and read as they do now.
- **Payments and dues** work exactly as before.
- **Checks.** Dart and the server's cadence wrapper accept `once` with exactly one row, no interval and no split mode.
- **Rule change:** R6.

### 3.14 Where reminders live

**What I want.** Reminders sit in Life right now, but they cover more than events and tasks: debt dues, card payments and other money things. They might belong somewhere else.

**What's there now.** Life has a Reminders tab (`lib/life/reminders_tab.dart`, `reminder_page.dart`), and Calendar and Career link to it. Money and debt reminders show there too.

**What I found.**
- Reminder types are Personal, Tasks, Learning, Books, Career, Debts, Cards and Recurring. The tab is really about this device's reminders: on or off, coming reminders, quiet hours, what may show, by type, what happened.
- Each item's own page shows its reminder (`ReminderSummary`), and Profile's Reminders row jumps to Life's tab. `ReminderCenter` is a thin page Profile and settings can open.
- The bell (3.2) doesn't show anything that's due; the Overview's Due and overdue card does for money, and Next up in Life does for Life.

**Design.**
- **New home.** Reminder settings move to Settings › Notifications, because they're about this device. The tab's cards move with them, and the new types (Group tasks, Meals) are added there.
- **Life's Reminders tab goes,** and with it the rule that it can't be hidden.
- **The cross-section view** is the bell's Coming up (3.2).
- **Each section keeps its own upcoming list:** the Overview's Due and overdue, Debts' Schedule, Life's Calendar and Groups' Home.
- **Item pages** keep their Reminder card.
- **Old links** (Go to's Reminders, Profile's Reminders row, `openLifeReminders`) all go to the new place.

### 3.15 Google sign-in that feels like part of the app

**What I want.**
- On Android, signing in with Google happens inside the app instead of switching to the browser.
- On Windows, if it's possible, the browser tab closes itself after I pick an account. If it can't, leave it.

**What's there now.** Sign-in uses Supabase's OAuth flow in the external browser (`signInWithOAuth` with `LaunchMode.externalApplication` in `lib/p0/auth_runtime.dart`, `connectProofGoogle`), and the browser comes back to the app through the `dev.salapiya.p0://auth/callback` link. PKCE is on, and the session and PKCE verifier are kept in secure storage (`SecureSessionStorage`, `SecurePkceStorage`). `GoogleAuthProof` (`lib/p0/google_auth_proof.dart`) guards a single attempt and ignores late callbacks.

**What's possible for free.**
- **Android, native picker.** Supabase's docs use `google_sign_in` for Flutter; from 7.x its Android side runs on Credential Manager. The app gets a Google ID token and hands it to `signInWithIdToken`. Setup: a Web OAuth client (I have one for Supabase already), an Android OAuth client with the SHA-1 of my release key (and the debug key for testing), and both client IDs in Supabase's Google provider, web first. Supabase checks a nonce by default: Google gets the hashed nonce and Supabase the raw one. Free, and a new dependency from the Flutter team.
- **Android, Custom Tab.** The same OAuth flow with `LaunchMode.inAppBrowserView` opens Chrome as a sheet over the app. No dependency, no setup, PKCE unchanged, but it still looks like a browser and still shows the Supabase domain.
- **Windows.** A page can only close a tab a script opened, or one with a single history entry. By the time Google's account page has redirected, the tab has several, so closing itself will almost always be refused. What does work is the app listening on `127.0.0.1` for the redirect and showing "You're signed in. You can close this tab.", which also removes the browser's "Open Salapiya?" prompt. Supabase's allow-list examples all use a fixed port, so it would be one fixed port with the current link as the fallback.

**Design.**
- **Android uses the native picker** (approved 3 November 2026).
  - It uses `google_sign_in` 7.x if it passes a nonce through to Credential Manager. If it doesn't, a small Kotlin channel calls Credential Manager directly, as in Supabase's own Android sample; that's Gradle libraries (`androidx.credentials`, `googleid`), not a pub package.
  - Either way, "Skip nonce check" stays off.
  - The app makes a random nonce, gives Google its SHA-256 and gives Supabase the raw one.
  - The account list shows every time, like today's `prompt=select_account`.
  - `GoogleAuthProof`'s single-attempt guard wraps it.
  - If Google Play services are missing or the picker fails, the browser flow is the fallback.
- **Existing accounts.** The same Google account signs in as the same Supabase user, because Supabase matches the Google identity, so existing profiles and devices keep working. The lookup, review and enrollment steps after sign-in don't change.
- **Session.** It stays in `SecureSessionStorage`, and the ID token is never stored. The browser flow keeps PKCE exactly as now.
- **Windows: left as it is,** because the tab can't reliably close itself. The local "You can close this tab" page is S12, not planned.
- **Package rule.** As built, it's the Kotlin channel: `google_sign_in` 7.2.0 takes a nonce only in `initialize()`, once per app run, so it can't have a new one per attempt. The channel needs three Gradle libraries (`androidx.credentials:credentials`, `credentials-play-services-auth`, `googleid`), all Google's, with no bundled assets and Android only. They're needed because Credential Manager can't be reached from Dart. Sign-in is online anyway, so offline use isn't affected.

### 3.16 "Continue to Salapiya" on Google's sign-in screen

**What I want.** Google's screen says "continue to uxnyxhwqshqpvinvopiv.supabase.co". It should say "Continue to Salapiya", but only if I don't have to pay for it. If it needs a paid plan, leave it.

**What's possible for free.**
- Google shows the redirect URL's domain unless the brand is verified. Supabase's docs give two fixes: a custom domain, which is "a paid add-on for projects on a paid plan", and brand verification in Google's Branding page, which takes a few business days.
- Brand verification itself is free, but it needs a home page and privacy policy on a domain I own, and Google expects every authorized domain to be verified as mine in Search Console. `supabase.co` has to be an authorized domain for the browser flow and I can't verify it, so this most likely fails. Others have reported exactly that, and I found no official answer either way.
- The native Android picker (3.15) has no redirect to show, so it's the likely free fix on Android.
- Windows has no native Google picker (`google_sign_in` doesn't support Windows), so it keeps showing the Supabase domain.

**Design.**
- **Android.** The consent screen's app name becomes Salapiya in Google Cloud. The picker's wording gets checked on a phone in the sign-in milestone. **Checked 15 November 2026** on the emulator with a debug build: Google's dialog says "Continue to Salapiya", so Android is fixed for free.
- **Windows** keeps "continue to uxnyxhwqshqpvinvopiv.supabase.co".
- **Nothing paid.** No custom domain, no paid plan.

### 3.17 Editing debts and other records

**What I want.** After creating a debt, I can change its name or its type. If that's already possible, it's too hidden; it should be easy to find, for example in the ⋯ menu. The same goes for other records that are hard to edit.

**What's there now.** The debt's ⋯ menu (`debt-more` in `lib/finance/debt_screen.dart`) has Edit schedule or Set schedule, Update amounts, Break down a payment, Log a lender charge or waiver, Log an early payoff and View record. It has no rename and no type change. Financial records change through corrections that keep history (DOMAIN_RULES), so an edit here has to be a correction, not an overwrite.

**What I found.**
- It isn't hidden; it's blocked. A debt's correction is refused once anything depends on it ("Other records depend on this one. Reverse those first."), and almost every debt has a schedule or a payment. The server refuses it too.
- A debt's name, lender, type (`debtType`) and notes are labels only: no rule or total reads them. Only amounts and dates do.
- The same block hits cards. Accounts and categories have no edit at all. Groups have no rename.
- Records that already edit fine: budgets, goals, recurring items, Life items, bills (by their creator).

**Design.**
- **A details change, not a correction.** A new money command, `recordDetails`, points at a record and changes only its labels.
  - The record itself, and everything that depends on it, stay exactly as they are.
  - Every screen shows the latest labels.
  - The record's Edit history lists each change, with what it was before and an optional reason.
  - It needs the current version, like any edit.
- **What can change:**

  | Record | Can change | Stays (needs a correction or can't change) |
  | --- | --- | --- |
  | Debt | Name, lender, type, notes | Amounts, dates, schedule (Edit schedule), payments |
  | Card | Name, issuer, notes | Credit limit and statement facts |
  | Account | Name, institution, notes | Type and starting date |
  | Category | Name (still unique, ignoring case) | Income or expense |
  | Group | Name (main admin and admins) | — |
  | Manual participant | Name (main admin and admins) | — |

- **Where.** Every record type gets Edit details, or Edit where a full edit exists, in its ⋯ menu: debts, cards, accounts, categories, budgets, goals, recurring items, groups (Manage Group) and Life items (already in More).
- **Server.** `recordDetails` goes into a new `plan` wrapper. The record has to be current and of an allowed type, only the allowed keys can change, and names stay unique where they are today (cards, categories).
- **Card limits** aren't labels (utilization reads them) and need their own design. Not in 0.8.
- **Rule change:** R5.

### 3.18 App lock

**Moved to the next version (27 November 2026).** See milestone 17 below. This section stays as the record.

**What I want.** I can turn on a PIN to lock the app, so it's more secure.

**What I found.**
- ARCHITECTURE §11 already plans for this: "An optional biometric or system app lock is a convenience and access control, separate from encryption and recovery", and no database key may come from a short PIN. So the lock sits in front of the app; the database key stays in the OS credential store as now.
- The PIN can be stored as a slow salted hash with `cryptography`, already a dependency, never as text.
- Fingerprint and Windows Hello: `local_auth`, from the Flutter team; Windows uses the endorsed `local_auth_windows`. On Android it needs `MainActivity` to become a `FlutterFragmentActivity`, a one-line change in `MainActivity.kt` that has to be checked against the file-opening channel already there.
- Android can hide the app-switcher preview. Windows has no app-switcher snapshot to hide, but the lock screen has to cover the window when it locks.
- The backup secret already masks itself when the app leaves the foreground, so the lifecycle hooks exist.

**Design.**
- **Turning it on.**
  - Settings › Security › App lock: choose a 6-digit PIN and enter it again.
  - Then optionally Unlock with fingerprint, or Windows Hello on Windows.
  - Off by default.
- **When it locks:**
  - on every launch;
  - after a time in the background: Immediately, 1 minute (the default), 5 or 15 minutes;
  - from Lock now in the profile menu.
- **While locked.**
  - A lock screen covers everything: the logo, "Salapiya is locked" and the PIN pad (or the fingerprint or Windows Hello prompt).
  - No name, amount or record shows.
  - On Windows the title bar's window controls stay usable, so the window can still be moved or closed.
  - Sync, reminders and downloads keep running.
  - A notification tap or a sign-in link opens its page only after unlocking.
- **App-switcher preview.** Android 13 and later hide it (`setRecentsScreenshotEnabled(false)`), which still allows screenshots. Older versions use the secure-window flag, which blocks screenshots too, and only while the lock is on.
- **How the PIN is kept.**
  - PBKDF2-HMAC-SHA256 with a random 16-byte salt and an iteration count tuned to take about half a second on the device (at least 200,000).
  - The salt, count and hash go in `flutter_secure_storage` under the profile: Windows Credential Manager and Android Keystore.
  - It's never in the database, never in a backup, never synced, and set on each device separately.
- **Wrong PINs.**
  - After 5 wrong tries, a 30-second wait, doubling up to an hour.
  - The count is in secure storage, so restarting the app doesn't reset it.
  - Nothing is ever wiped.
- **If I forget it:**
  - With fingerprint or Windows Hello on: unlock with that, then set a new PIN.
  - A connected profile: Forgot PIN → sign in with Google again, with the profile's own account. Then set a new PIN.
  - A local-only profile without fingerprint or Windows Hello: the only way back is to remove the profile on this device and restore it from a backup. The lock screen says so before I turn the lock on.
- **What it doesn't do.** The lock is access control for someone holding my unlocked phone or PC. The database is still protected by its own encryption key in the OS store, as now, and the setup screen says plainly that the lock doesn't change that.
- **Package rule.** `local_auth` is maintained by the Flutter team, works offline and bundles no assets. It's needed only for fingerprint and Windows Hello; the PIN works without it.
- **Rule change:** R10.

### 3.19 Check for updates inside the app

**What I want.** Starting with the release after this update, the app checks GitHub Releases for a newer version and tells me when there is one. If it's possible, I can also download and install the update from inside the app, so publishing a release on GitHub is all I have to do.

**What's there now.** Updates are manual: download the new Windows installer or APK from the release and install it over the old one. The installers are on [GitHub Releases](https://github.com/RAbnza/salapiya-app/releases) (from `0.7.0`), with `SHA256SUMS.txt`. The Windows installer is unsigned. The APK is signed with my existing release key, so a newer versionCode updates in place. OPERATIONS_AND_RELEASE §16 says "do not build a custom updater before demonstrating a need", and the accepted limitations list a custom updater as out of scope. This idea changes that decision.

**What I found.**
- The `0.7.0` release (tag `salapiya-v0.7.0`) has three assets: `Salapiya-0.7.0-android.apk` (88 MB, every ABI in one), `Salapiya-0.7.0-windows-x64-setup.exe` (17 MB) and `SHA256SUMS.txt`. `https://api.github.com/repos/RAbnza/salapiya-app/releases/latest` returns them without sign-in. One check a day is far below the 60-an-hour limit.
- The app's version is `salapiyaReleaseVersion` in `lib/app/release_identity.dart` (`0.7.0+9`), kept equal to `pubspec.yaml` by `scripts/salapiya/verify-release-source.py`.
- Windows: the Inno script (`apps/salapiya/windows/packaging/salapiya.iss`) installs per user (`PrivilegesRequired=lowest`), so no UAC prompt, closes the running app (`CloseApplications=yes`) and refuses downgrades. It can run silently. A file the app downloads itself doesn't carry the browser's "downloaded from the internet" mark, so SmartScreen usually won't ask, which is why the app has to do the checking.
- Android: `REQUEST_INSTALL_PACKAGES` in the manifest, the per-app "Install unknown apps" switch, and the APK handed to the system installer through the `FileProvider` the app already has (`${applicationId}.files`). Android always shows its own confirmation and refuses a different signature or a lower versionCode. A few lines in `MainActivity.kt`; no package.
- `SHA256SUMS.txt` sits in the same release as the files it describes, so it only proves the download wasn't damaged.
- Today's `scripts/salapiya/test-windows-installer.ps1` still expects 0.6.1+8 (open item from the 0.7.0 release).

**Design.** All of it ships in 0.8: the check first, then installing, in that order in the build.
- **What the app trusts.**
  - Each release gets two more assets: `salapiya-release.json` and its signature, `salapiya-release.json.sig`.
  - The manifest lists the version, the build number, and each file's name, platform, ABI, size and SHA-256.
  - The signature is Ed25519, made with a key only I hold (approved 3 November 2026). The app carries the public key and checks the signature with `cryptography`.
  - The app installs nothing the signed manifest doesn't list, with a matching size and hash. `SHA256SUMS.txt` stays for checking by hand.
- **Checking.**
  - Once a day at most, when the app opens or comes back, only when online.
  - Also on demand: Help › About › Check for updates.
  - One GET to the `releases/latest` endpoint, with no account, no identifiers and only a plain `User-Agent: Salapiya`. It sends the last ETag, so an unchanged answer doesn't count against the limit.
  - Drafts and pre-releases are ignored, because `releases/latest` skips them.
  - Turned off with Check for updates automatically in Settings › Notifications (on by default).
- **Telling me.**
  - A row in the bell ("Salapiya 0.9.0 is available") and a card in Help › About.
  - What's new opens a page with the release notes as plain text; no web content is rendered.
  - Never a pop-up in the middle of something.
- **Never downgrades.** It compares build numbers and offers only a newer one. Android and the Windows installer refuse a downgrade too.
- **Before installing.**
  - It suggests saving a backup first, with a link to Backup & recovery.
  - Waiting changes still upload after the update, because they're saved on the device; the notice says so.
- **Android.**
  1. Download the APK to the app's private cache and check its size and hash against the signed manifest.
  2. If needed, explain the "Install unknown apps" switch and open it.
  3. Hand the APK to the system installer.
  - Android asks me to confirm, checks the signature and keeps my data.
  - Any failure deletes the download and says what happened; the installed app doesn't change.
- **Windows.**
  1. Download the setup to `%LOCALAPPDATA%\Salapiya\updates` and check it the same way.
  2. Install and restart finishes pending writes, closes the database, and starts setup with `/SILENT /SUPPRESSMSGBOXES /NORESTART` plus a `/RELAUNCH` flag. A new `[Run]` entry in `salapiya.iss` uses that flag to open Salapiya when setup finishes.
  3. The app then quits.
  - If setup fails, Inno rolls its file changes back and the old install stays. My records live in app data, which setup doesn't touch.
  - The download is deleted afterwards.
- **Smaller Android downloads (S10).** Each release adds an arm64-only APK built with `--target-platform android-arm64`, with the same versionCode as the universal one. The app picks it on an arm64 phone. Flutter's `--split-per-abi` isn't used: it changes versionCodes per ABI, which would break updating between the two kinds.
- **Release conventions,** written into OPERATIONS_AND_RELEASE:
  - tag `salapiya-vX.Y.Z`;
  - assets `Salapiya-X.Y.Z-android.apk`, `Salapiya-X.Y.Z-android-arm64.apk`, `Salapiya-X.Y.Z-windows-x64-setup.exe`, `SHA256SUMS.txt`, `salapiya-release.json` and `.sig`;
  - the build number always goes up;
  - a release isn't marked latest until every asset is uploaded.
  - A script, `scripts/salapiya/sign-release.mjs`, writes and signs the manifest. It uses Node's built-in Ed25519, so no new package, and reads the private key from a path outside the repo.
- **If I lose the key,** the app can't verify new releases. I install one release by hand, carrying a new public key, and keep the new key. The runbook says so.
- **Package rule:** none needed. Downloads use `dart:io`, verifying uses `cryptography`, and installing uses the existing `FileProvider` and Inno setup.
- **Rule change:** R7.

### 3.20 Plans paid over time

**What I want.** When we plan something big together, like renovating the house, most purchases come from the money we pool with the keeper. Some don't: they're bought with a credit card, a buy-now-pay-later account (SPayLater, Lazada PayLater, TikTok PayLater) or a card's installment plan, so they're paid over 1, 3, 6 or 12 months; and we also took a 24-month loan for more budget. The keeper hands each month's installment to whoever bought on their account, out of the pool. Not everyone can give their whole contribution at once, so some pay the keeper monthly on an agreed schedule (equal amounts, or a big first payment and then small ones), and the keeper covers a month that runs short. I keep all of this in a Google Sheet today; its monthly report is what I want in the app.

**What I found** (the app on 27 November 2026, and my sheet).
- A plan today assumes cash: contributions go to the keepers, "₱5,500.00 spent of ₱10,000.00" counts expenses paid in full, and Spend from the plan records one group expense split by the shares. Nothing knows about a purchase paid over months, a loan, or when a contribution is due.
- On the personal side Money already knows card installments (DOMAIN_RULES V2 §20–21) and Debts knows schedules. In a group, a member's card stays private: the group only sees that they paid (Shared §42).
- My sheet's monthly report has five parts, each a row per thing and a column per month from Month 0 (the plan's start) to the last payment, with a first total and a final total:
  - **Spending by how it's paid:** a block per payment account (Cash; a card paid in full the next month; a card's buy-now-pay-later over 3 months; TikTok PayLater; SPayLater 3 months; SPayLater 12 months; the loan), each held by one person, its items under it, each item spread over its months. The 12-month items cost about a third more than their price; the app shows each item's monthly amount and the account's monthly total.
  - **Money in:** each member's pledge on their own schedule, and the loan's amount counted as money in when it was received.
  - **Each member's part per month:** their own money in plus their share of the loan's monthly payment, split equally.
  - **Remaining balance:** money in minus spending, each month on its own, as a total and per member.
  - **An item list** with store, phase (pre-move, moving day, post-move essentials, non-urgent), several options for one item with one marked final, and the installment plan; and **budgets** per payment account and per person.

**Design** (one round of questions on 27 November; my picks).
- **On the plan, not in balances.** The schedules live on the plan and are tracked there. Home's who owes whom doesn't change: no money rule changes and nothing counts twice. Contributions logged as today still count.
- **Payment accounts.** A plan has accounts: Cash (the pool), and each member's card, buy-now-pay-later or installment account, named by its holder and provider ("SPayLater 12 months · ‹holder›"), with an optional budget (a limit, with spent and remaining).
- **Items paid over time.** A plan item gets How it's paid: Cash (from the pool, in the month it's paid) or one of the accounts. Paid over time, it has its price, how many months, its first payment month (the month after it's bought unless changed), and its **monthly payment as the provider's app shows it**; its total is months × monthly, and the difference from the price shows as interest and fees. The account's monthly total adds up its items, so it can be checked against the app's own total. Interest is never worked out from a rate: it differs by account.
- **The loan.** An account of its own: the amount borrowed, received in a month (it counts as money in then), the number of months and the monthly payment (its total and interest shown). Each month's payment is spending from the pool, and each member's share of it (equal, or by the plan's shares) joins their part for that month.
- **Pledges are the shares.** Planned shares stay (Equal, Exact amounts, Percentages, Not decided yet); each member's share is their pledge. Each pledge gets a month table (Spread evenly from a month over N months fills it; any month can be typed). A logged contribution fills its month: paid, due or late.
- **Marking what moved.** Contributions are logged as today (the keeper confirms). Each account's monthly installment gets a Paid tick (the keeper handed it over), by the keeper or the account holder.
- **Months.** The plan has a start month, Month 0. The report runs to the last scheduled payment, pledge month or loan month, so a 24-month loan gives 25 columns.
- **The monthly report** (its own page, from a Monthly report button on the plan): my sheet's parts as above, Total expense and Total expense less the loan's amount but with its interest, Money in, each member's part, and Remaining balance each month on its own (total and per member), then one quieter row, **Running balance**, with "Keeper covering" under a month where it's below zero. Wide and scrolling on Windows, with the first columns fixed; a month at a time with a month switcher on a phone.
- **Items.** Store and phase on plan items, several options for one item with one marked final (only the final counts), budgets per payment account and per person.
- **Who changes what.** The main admin and admins set up accounts, items and the loan, as they edit a plan today. Each member can set their own pledge's month table; admins can change anyone's.
- **Only the group's items.** Someone's own purchases on the same account stay in their own Money, so the family doesn't see them.
- **Rule change:** R17.

### 3.21 Credit & Installments

**What I want** (29 November 2026, after building 16.6). My own money should work like a group plan's payment accounts. Today, every SPayLater purchase is a debt I add in Debts, or I wait until I know the whole total before I log one. In a group plan I set up the account once, add each purchase as it happens with how it's paid and its monthly amount, and the monthly report shows what I pay each month for everything. I want that for myself, with every pay-later provider I use (SPayLater, Lazada PayLater, TikTok PayLater and others), not only SPayLater.

**How it would work** (my answers, 29 November):
- **Where:** Money's Cards tab becomes **Credit & Installments**, shortened to **Credit** in a phone's tab pills. It holds credit cards and pay-later accounts. A pay-later account is set up once, with its provider (a name I type; common ones are suggested), its limit and the months it offers.
- **Months per purchase.** Each purchase picks its months, 1, 3, 6, 12 or 24 as quick choices or Other for any number, and its monthly payment as the provider's app shows it. An account can hide the terms its provider doesn't offer. Interest is never inferred: the monthly amounts I type say what it costs.
- **Counting.** A purchase is spending once, on the day, and what I owe that account goes up, as card purchases already work (DOMAIN_RULES V2 Credit Cards §20–21). The months are a schedule; paying one isn't spending again. Interest and fees count as spending when they're charged.
- **Paying a month.** **Pay ‹month›** on an account logs one payment from an account I pick (GCash, say) for that month's total, which I can change: GCash goes down and what I owe goes down, like a card payment today.
- **The report.** A monthly report like the group plan's: a row per account and its items, a column per month, each month's total and what's left; a table on Windows, a month at a time on a phone with Wide view. My loans in Debts join it as their own rows from their schedules, so the total is everything I pay each month.
- **Old debts.** The SPayLater purchases already logged as debts stay in Debts, unchanged, and show in the report as debt rows. New purchases go the new way.
- **The group plan too.** A plan's payment account is also set up once with the months on each item, so "SPayLater" replaces "SPayLater 3 months" and "SPayLater 12 months". Existing per-term accounts keep working, and an admin can merge them into one; each item keeps its own months.

### Questions for me

1. **Lists without per-change history.** Answered 3 November 2026: yes.
2. **How far calories go.** Answered: per-ingredient nutrition entered once and reused, with protein, carbs and fat.
3. **Android sign-in.** Answered: the native picker.
4. **A release signing key for the updater.** Answered: yes.
5. **An admin confirming a payment they sent.** Answered: admins can confirm for the recipient any time, their own payments included, and members can confirm a payment they sent after three days pending. The recipient can dispute either at any time (3.3).
6. **How the app is organized.** Answered: option A (3.8).

### Rule changes for my approval

I approved the first ten on 3 November 2026 (R1 with the audit, R2–R10 with the designs), and R11 with the frontend audit on 15 November 2026. Each one is written into the doc named in the table during its milestone, not before.

| # | Rule | Changes | Proposed wording, in short |
| --- | --- | --- | --- |
| R1 | Lists kind (approved 3 November 2026) | ARCHITECTURE §8.4, DATABASE, a new DOMAIN_RULES section "Lists" | Non-money lists keep current state with version checks and no per-change history. Ticks apply last-wins. Items, tasks and notes can be deleted. Nothing in a list posts money or changes a balance. |
| R2 | Repeating budgets | DOMAIN_RULES V2-C | A budget can repeat. Its periods follow each other with no gaps and are worked out from its definition, never stored. For the overlap rule its whole span is one budget. A period uses the definition in force on its first day. Still no rollover. |
| R3 | Admins and confirming for someone | DOMAIN_RULES Shared §28, §30, §36, §50; PRODUCT_AND_FEATURES §9.2, §9.5 | Groups have a main admin (the owner) and admins. An admin can confirm any pending payment for its recipient at any time, their own included. A member can confirm a payment they sent once it has been pending three days. Each needs a note, and is recorded and shown as confirmed by that person for the recipient, never as the recipient's confirmation. The recipient can confirm it themselves or dispute it at any time. Main-admin-only actions are listed. |
| R4 | What notifications may show | DESIGN_SYSTEM Life: Reminders (and its new place in Settings) | Titles and amounts show only at the level I choose per device. The default stays Private. Company names, contacts and notes never show. With the app lock on, it stays Private. |
| R5 | Details changes | DOMAIN_RULES (corrections), DATABASE §5.2 | Labels (debt name, lender, type and notes; card name, issuer and notes; account name, institution and notes; category name; group and manual participant names) change through a details record that keeps the earlier labels. Amounts, dates and links still change only through corrections. |
| R6 | One-payment debts | DOMAIN_RULES "Debt payment scheduling and urgency" | A schedule can be `once`: exactly one row, no interval, no split mode. |
| R7 | In-app updater | OPERATIONS_AND_RELEASE §16 and accepted limitations | The app checks GitHub Releases once a day and installs only what my signed manifest lists, never a downgrade. "No custom updater" is withdrawn. |
| R8 | Sections | ARCHITECTURE D09, DESIGN_SYSTEM §2 and §7 | Shared Expenses is called Groups. Life gains Groceries and Meals. Reminders move to Settings. Five sections stay. |
| R9 | Group tools | PRODUCT_AND_FEATURES §9.2, §9.5; DOMAIN_RULES Shared §3, §46 | Groups can have lists, tasks, notes, a plan and bill templates. Contributions are payments tagged to the plan. Former members lose access to the non-money tools and keep their money history. |
| R10 | App lock | ARCHITECTURE §11 | Optional per-device PIN, hashed in OS secure storage, never synced or backed up. Fingerprint and Windows Hello are optional. A forgotten PIN is reset by fingerprint or Windows Hello, a fresh Google sign-in, or removing and restoring the profile. |
| R17 | Plans paid over time (3.20; approved 27 November 2026 with the milestone's plan) | DOMAIN_RULES Shared §3, §42, Lists §4; PRODUCT_AND_FEATURES §9.2; DATABASE | A plan can name payment accounts (a member's card, buy-now-pay-later, installment plan or a loan) with their holder and provider, visible to everyone in the group, because the group chose to plan with them; everywhere else a member's funding stays private (§42). A plan's schedules (items paid over months, a loan's payments, pledge months, installment ticks) are planning records on the plan: they never post to the ledger, change a balance or create a bill. A logged contribution still does what it does today. Monthly amounts are typed as the provider shows them; interest is never inferred. |
| R16 | A keeper's own contribution, and spending from a plan (Simpler groups, review 4, 25 November) | DOMAIN_RULES Shared §3, Lists §4; PRODUCT_AND_FEATURES §9.2; DATABASE | A keeper logs their own contribution to a plan: an amount and a date, a record on the plan, not a payment; it moves no balance and counts in what they've received and in their planned share. Only its keeper changes it; an admin may delete it. Each keeper should end up holding their part of the target by the keepers' split. Buying something for the plan is one expense paid by a keeper and split by the planned shares (equally while they aren't decided), so what members gave and their part of what's spent net out. |
| R15 | A task's priority (Simpler groups, review 3, 25 November) | DOMAIN_RULES Lists §4; DATABASE | A group task has a priority, High, Medium or Low (stored `high`, `normal`, `low`, as a list item's), Medium by default. A list item's `normal` now reads Medium too; only the words changed. |
| R14 | Group attachments: pictures and PDFs (Simpler groups, review 2, 25 November) | PRODUCT_AND_FEATURES §12; DOMAIN_RULES Shared §3, Lists §4; DATABASE; ARCHITECTURE | Notes (up to 10), polls and questions (up to 4), replies (up to 4) and poll options (1 picture) can hold pictures and PDFs, 5 MB each. Pictures are drawn again on the device as a PNG of at most 1280 px, so only pixels are uploaded; a PDF is checked by its first bytes and never opened inside the app, only saved as a copy, and every PDF says "Not scanned". The bytes live in a private bucket only the group's members read; adding needs a connection, and what's been seen is kept on the device. This is my deliberate exception to §12's rule that files wait for a validated scanner before the shared cloud, for groups only. |
| R13 | A plan's keepers, and shares not decided yet (Simpler groups, review 1, 25 November) | DOMAIN_RULES Shared §3, Lists §4; PRODUCT_AND_FEATURES §9.2; DATABASE | A plan can name who keeps its money: one or more people, split Equal, Exact amounts of the target, or Percentages. Log a contribution is then a payment to the keepers, one per keeper, split by that rule to the centavo; a keeper's own money isn't paid to themselves. The plan shows what each keeper holds: confirmed contributions they received, less what they paid on the plan's expenses. Planned shares can be Not decided yet. Nobody holds money in Salapiya; contributions stay payments between members, so balances work as before, and until it's spent a keeper reads as owing the people who gave it. |
| R12 | Polls & Questions, and a plan's description (Simpler groups, 25 November) | DOMAIN_RULES Shared §3, Lists §4; PRODUCT_AND_FEATURES §9.2; DATABASE | A group can turn on Polls & Questions. A poll is a question with 2 to 10 options; each person's vote is their own, one per option, and one in all on a one-choice poll. Edits that change what a vote means (the options, one or more choices, show who voted) start a new round, and only this round's votes count. "Show who voted" off shows counts only; the votes are still records with their authors, so it isn't a secret ballot. A question takes replies, which only their author edits; its asker or an admin marks it answered. The server writes a row for every edit, and nobody can change those rows. A plan has a description, and its target can wait. None of it is money. |
| R18 | Invite codes and links (16.6; built and approved 29 November 2026) | DOMAIN_RULES Shared §5, §50; PRODUCT_AND_FEATURES §9.2, §9.3; DATABASE | The main admin or an admin makes an invite code (7 letters and numbers, no look-alikes) and its link. Anyone signed in who has it joins at once, as a member, after seeing the group's name and saying yes. A code lasts 7 days unless an admin turns it off, works only while its maker is still an admin and the group is open, and only its hash is stored. A group has at most 5 open codes; 10 wrong codes an hour per account are refused. An ordinary code never claims a person who isn't registered. A code made for one such person works once and takes that place at once; admins see the joiner's Google email and can undo it for 7 days (my review). Email invitations stay. Admins see who joined with which code in History and can remove anyone. |
| R19 | A groups-only setup (16.6; built and approved 29 November 2026) | ARCHITECTURE D09; DESIGN_SYSTEM §2 | Money, Debts and Life can be turned off in What to show, and First steps' presets and ticks choose them (Just groups turns all three off; Debts and Credit cards need Money); Groups, History and Windows' Overview always show. A section that holds records always shows. With Money off, Android opens on the first section that's on: Groups when chosen, otherwise Life. This changes R8's "Five sections stay" and keeps R11's "nothing with records is hidden". |
| R20 | Credit & Installments (16.7; approved 29 November 2026 with the milestone's plan, in the wording now in DOMAIN_RULES V2 Credit Cards §21a) | DOMAIN_RULES V2 Credit Cards §20–21, Shared §3; DATABASE; DESIGN_SYSTEM §7 | A pay-later account works like a credit card: a purchase on it is spending once, on the day, and raises what I owe; it can be paid over 1, 3, 6, 12, 24 or any number of months, with the monthly payment typed as the provider shows it, and interest never inferred. Paying a month is a payment from one of my accounts that lowers what I owe, never spending again; interest and fees are spending when charged. The monthly report adds cards, pay-later accounts and Debts' scheduled payments, and posts nothing. A group plan's account offers terms and each item picks its months. |
| R11 | Sections on each platform | ARCHITECTURE D09, DESIGN_SYSTEM §2 and §7, PRODUCT_AND_FEATURES §5 | Windows has Overview, Money, Debts, Groups, Life and History. Android has Money, Debts, Groups, Life and History, and opens on Money. History is a display-only list of what I did, read from existing records: no table, command or sync of its own. A tab shows when I chose it or when it holds something, as a saved preference; nothing with records is hidden. |

### Data and sync at a glance

| Feature | Local data | Syncs | Server work |
| --- | --- | --- | --- |
| Lists kind (foundation) | `list_doc`, `list_item`, `list_conflict`; schema 8 | Yes, own streams | `p8_*` tables, `p8_apply`, RLS, five streams, `p3` publish wrapper for `p8_member`, erasure and backup |
| Recurring budgets (3.1) | New finance types, no tables | With money commands | `plan` wrapper: `budgetSeries`, `budgetPeriod`, span overlap |
| Notifications (3.2) | Device preference | No | None |
| Plans paid over time (3.20) | List rows for accounts, the loan, pledge months and ticks | Yes, with group lists | Likely new kinds or fields (16.5) |
| Group admins (3.3) | None (group document) | With the group | `apply` wrapper: `role`, `rename`, admin `resolve`, recipient follow-ups |
| Groceries (3.4), Meals (3.5) | Lists kind | Yes (personal) | None beyond the lists kind's kinds and fields |
| Groups space (3.6) | Lists kind (group scope) | Yes (group) | `apply` wrapper: `tools`, `plan` tag on `bill`, `correct` and `report` |
| Quick actions (3.7), landscape (3.9), swipe (3.12) | None | No | None |
| Organization (3.8), Settings (3.11), reminders (3.14) | None | No | None |
| Profile picture (3.10) | `profile_picture` table, preference | Only if shared | `p8_avatar` row and stream |
| One-payment debts (3.13) | None | With money commands | Cadence wrapper accepts `once` |
| Google sign-in (3.15) | None | — | Supabase config only |
| Details changes (3.17) | New finance type `recordDetails` | With money commands | `plan` wrapper: `recordDetails`; `apply` wrapper: `rename` |
| App lock (3.18) | Secure storage only | No | None |
| Updater (3.19) | Download folder, last check and ETag on the device | No | None (GitHub release assets) |

**Free-tier effect.** Lists rows are a few hundred bytes. A household's ticks and edits come to a few thousand rows a year, well inside 500 MB hosted, and PowerSync only sends changed rows. Shared photos are capped at 32 KB each. Nothing here needs Supabase Storage.

### Setup I do myself

- **Google Cloud:**
  - an Android OAuth client for `dev.salapiya.salapiya`, with the SHA-1 of my release key and of the debug key. The debug key's client is done (15 November 2026). **The release key's is still owed:** I add it, and its client ID to Supabase's Google Client IDs, in Releasing 0.8 before the APKs are built, or a release build signs in through the browser;
  - the consent screen's app name set to Salapiya (done; Google's dialog says "Continue to Salapiya").
- **Supabase:**
  - add the Android client ID to the Google provider's Client IDs, after the web one;
  - leave Skip nonce check off;
  - apply the new migrations through the existing path.
- **PowerSync:** deploy the new streams with `node deploy-powersync.mjs --apply`, after the migrations.
- **Release key:**
  - generate the Ed25519 pair once;
  - keep the private key offline and in my password manager, like the Android keystore;
  - the public key goes into the app.
- **GitHub:**
  - keep `salapiya-app` public (the updater reads it without signing in);
  - upload the manifest and signature with each release.

## 4. Open for suggestions

Ideas that fit the goals in §1, from the audit, mostly where I asked for them: groceries and meals, group tools, and anything that makes everyday logging faster. I approved S1–S11 on 3 November 2026. Those folded into an idea are designed there; the rest are designed below the table.

| # | Suggestion | Why | Status |
| --- | --- | --- | --- |
| S1 | **Log again.** A "Log again" action on recent expenses and incomes that opens the form filled in, dated today. | Most of what I log repeats (fare, lunch, load). One tap instead of a full form, and still the normal form and review. | Approved |
| S2 | **Suggestions from what I logged before.** Typing a title I've used suggests its last category and account; nothing is filled without me choosing it. | Faster logging with no guessing rule broken: it's a suggestion, not a default. | Approved |
| S3 | **Recurring shared bills.** Rent, internet and electricity split the same way every month. Each period makes a draft bill that a member reviews and adds. | The most common household case. Never posts by itself. | Approved; in 3.6 |
| S4 | **Quick split.** Add shared expense from the + button with the default group and an equal split already chosen, two taps to save. | DOMAIN_RULES Shared §4 already imagines it. Makes a group as fast as a private expense. | Approved |
| S5 | **Group notes and links.** A small board in a group for quotes, contractor numbers, measurements and links. | For the renovation, those now live in chat and the spreadsheet. | Approved; in 3.6 |
| S6 | **Price memory for groceries.** An item remembers the last price I entered (and where), and a list shows an estimated total. | Planning a trip without typing prices every time. Estimates only, never money records. | Approved; in 3.4 |
| S7 | **Meals on the Calendar.** Meal prep days and planned meals show in Life › Calendar. | One place for the week, and the Calendar already merges several sources. | Approved; in 3.5 |
| S8 | **Share a list with a group.** A personal grocery list can be moved into a household group, and back. | Same list kind either way, so it's cheap, and it's what a household actually does. | Approved; in 3.4 |
| S9 | **Launcher shortcuts.** Long-press the Android icon for Log expense, Groceries and Add task; the Windows taskbar jump list for the same. | Faster logging from outside the app. DESIGN_SYSTEM already lists these as ideas waiting for approval. | Approved |
| S10 | **Smaller Android updates.** Publish an arm64 APK next to the universal one, and have the updater pick the right one. | The universal APK is 88 MB; an arm64 one is a fraction of that on mobile data. | Approved; in 3.19 |
| S11 | **Rename accounts and categories.** The same details change as 3.17, so an account or category can be renamed without touching its history. | Today neither can be renamed at all. | Approved; in 3.17 |
| S12 | **"You can close this tab" on Windows.** The local redirect page from 3.15. | Removes the browser's "Open Salapiya?" prompt. I said to leave Windows sign-in if the tab can't close itself, so this stays a suggestion. | Not approved |
| S13 | **How it's worked out, everywhere.** The ⓘ from Simpler groups' review 5 on every card in the app that works a figure out: Money, Debts, Cards, Planning, Reports, Life and the Overview. | I want every figure in the app to explain itself the way Groups' do, not only the group ones. | Approved 26 November 2026; milestone 14.5 |

**S1, Log again.**
- A ⋯ action on rows in Money › Activity and the Overview's Recent activity, for expenses, incomes, transfers and card purchases.
- It opens the same form with the title, amount, category, account and card filled in, dated today. Notes and attachments aren't copied.
- The usual review and save. Nothing is saved without me.

**S2, suggestions while logging.**
- When the title I type matches one I've logged before, a chip under it reads "Last time: Food & drink · GCash". A tap fills both.
- It's worked out from my own records on the device, with nothing stored and nothing sent.

**S4, Quick split.**
- Split a bill in the + sheet opens a short sheet: what, how much, who paid (me by default), the group (the default group, or a choice), and an equal split among all active members.
- Review, then save, as the existing `bill` command.
- More choices opens the full Add shared expense with everything kept.

**S9, launcher shortcuts.**
- **Android.** Static shortcuts in `shortcuts.xml`: Log expense, Groceries and Add task. `MainActivity` passes the action through a channel, and an app lock (3.18) unlocks first.
- **Windows.** Jump list tasks that start Salapiya with `--action=log-expense` and so on. This needs the runner to hand the action to the window that's already open. If that turns out to be more than a small runner change, the Windows half is dropped and noted.

**S13, how it's worked out everywhere.** What Groups has since 12.5's review 5, for the rest of the app:
- **The pieces already exist** in the kit: `FormulaLine`, `showFormulas` and `OverviewCard(info:)` (`kit/formula.dart`). An ⓘ sits beside a card's title without making its header taller, and opens How it's worked out · ‹card›: each figure's name, its formula in words, the same with the card's own numbers and the result, and **Why?** with a plain sentence. **See every step** opens a breakdown page where one exists. Hidden amounts or incomplete records show the formulas with no numbers.
- **One rule carries over:** each card builds its lines from the values it already shows, in one file per area like `shared/group_formulas.dart`, so nothing is worked out a second way and no rule changes.
- **What it covers:** every card with a worked-out figure, such as Money's totals, net worth and budgets, a debt's balance, interest and payoff, a card's statement and available limit, Planning's forecast, Reports' totals and charts, Life's food totals and grocery estimates, and the Overview's summary. A KPI tile's ⓘ (`KpiTile.info`, a footnote today) gets the same popup where its figure is worked out.
- **Order:** milestone 14.5 in §5, after the fuller Overview (13) and one-payment debts (14), so their new figures get it too.

## 5. Milestones

Nineteen milestones, each one working session, plus three added later: 12.5 Simpler groups and 14.5 How it's worked out, everywhere from my reviews, and 16.5 Plans paid over time from how my family plans the house (27 November). App lock (17) and Notifications (18) moved to the next version on 27 November. Most are bigger sessions built in the stages their section names. A milestone that runs long can stop at the end of a stage: the app works after every stage, and the next session picks up at the next one. The order follows three ideas:
- the shared pieces come first: where things live (sections, Settings, the + sheet, swiping) and the lists kind;
- the risky server work comes early: lists, group admins and Google sign-in, before most features;
- each feature comes after the pieces it stands on.

The updater lands well before the release, so it gets tested against real releases before 0.8 ships with it.

Four of the nineteen come from the frontend audit of 15 November 2026 (`docs-frontend-audit.md` at the repo root, a local, untracked file): First steps, History and the Android dock, Phone-first sections and A fuller Overview on Windows. Their order follows the same ideas:
- First steps and History and the Android dock come before Groceries. Groceries adds a tab and a first screen, and both should be built on the new tab rule; and the Overview can't leave Android's dock until History is there to take the slot.
- Phone-first sections comes before Groups as a shared space, which builds its Home on the same pattern.
- A fuller Overview on Windows comes after Groups as a shared space, so it's built once over groceries, meals and group tools.
- Every feature after History adds its own rows to it.

| # | Milestone | Scope | Depends on | Status |
| --- | --- | --- | --- | --- |
| 1 | Sections and Settings | Shared Expenses → Groups, Profile and Settings pages and their doors, reminders out of Life, the bell's panel (3.8, 3.11, 3.14, part of 3.2) | — | Done 7 November 2026 (approved after review changes) |
| 2 | Quick actions, landscape and swiping | Grouped + sheet and New menu, dock and + in landscape, `SwipeTabs` (3.7, 3.9, 3.12) | 1 | Done 7 November 2026 (approved after a review change) |
| 3 | Lists | The lists kind on the server (`p8_*` tables, `p8_apply`, RLS, streams, erasure) and in the app (local tables, sync, conflicts, backups) | — | Done 7 November 2026 (approved; hosted migration and streams applied 15 November 2026) |
| 4 | Group admins | Roles, confirming for someone, group and participant renames (3.3, part of 3.17) | 1 | Done 8 November 2026 (approved; hosted migration applied 15 November 2026; the two-account checks are still mine) |
| 5 | Google sign-in on Android | Native picker, nonce, fallback; "Continue to Salapiya" check (3.15, 3.16) | — | Done 15 November 2026 (approved after a review change; checked on the emulator with the debug key; the release key's Android OAuth client is mine to add before the release) |
| 6 | Recurring budgets and editing details | `budgetSeries` and `budgetPeriod`; `recordDetails` for debts, cards, accounts and categories; Edit in every ⋯ menu (3.1, 3.17, S11) | — | Done 15 November 2026 (approved; both hosted migrations applied 15 November 2026; the 0.7.0 open and the two-account checks are still mine) |
| 7 | First steps | The no-account guard, Getting started, "What do you want to keep track of?", What to show, four tabs then More on a phone, whole-screen empty states, first-run words (frontend audit) | 1, 2 | Done 16 November 2026 (approved after a review change) |
| 8 | History and the Android dock | The History section (Money, Debts, Cards, Planning, Life, Groups), search, part labels and By part; Android without the Overview, opening on Money; the + order; the status row (frontend audit, R11) | 7 | Done |
| 9 | Groceries | Life › Groceries, shopping view, usual items, price memory, Log this trip (3.4, S6, S8) | 2, 3, 8 | Done 23 November 2026 (approved after four review rounds; the `food.basis` migration applied to the hosted project 24 November) |
| 10 | Meals | Foods with nutrition, dishes, meal prep, adding to a grocery list, food log, Calendar (3.5, S7) | 9 | Done 24 November 2026 (approved after four review rounds; its three migrations applied to the hosted project 24 November) |
| 11 | Phone-first sections | Money, Debts, Life and Groups first screens on a phone; two-line rows; folded Details and Charts (frontend audit) | 8 | Done 24 November 2026 (approved after five looks on the emulator) |
| 12 | Groups as a shared space | Purpose and tools, Home, Lists, Tasks, Plan with contributions, Notes, bill templates (3.6, S3, S5) | 3, 4, 9, 11 | Done 25 November 2026 (approved for now, with Simpler groups to follow; its migration applied to the hosted project on 24 November) |
| 12.5 | Simpler groups | Every part of a group made simpler, starting with its first screen: a plain summary, one master list of what the group bought, who owes whom with everyone's standing, an easy breakdown of why I owe or am owed, fewer and clearer tabs, then each other tab, page and form; plus a plan description and a Polls & Questions tool (R12) (my review of 12) | 12 | Done 26 November 2026 (approved after six review rounds; R12 to R16's migrations applied to the hosted project 25 November) |
| 13 | A fuller Overview on Windows | Summary's fourth row (Today, Groups, At home), the Life and Groups tabs (frontend audit) | 10, 12 | Done 26 November 2026 (approved after five review rounds) |
| 14 | One-payment debts and faster logging | `once` schedules, Log again, logging suggestions, Quick split, launcher shortcuts, one-step expense and income (3.13, S1, S2, S4, S9) | 2, 8, 9 | Done 26 November 2026 (approved after one review change; its migration applied to the hosted project the same day) |
| 14.5 | How it's worked out, everywhere | The ⓘ "How it's worked out" on every card in the app that works a figure out: Money, Debts, Cards, Planning, Reports, Life and the Overview (S13, from my review of 12.5) | 12.5, 13, 14 | Done 26 November 2026 (approved on first look) |
| 15 | Updates | Signed manifest and signing script, daily check, bell row and About card, Android installer hand-off, Windows silent setup and relaunch, arm64 APK (3.19, S10) | 1 | Done 26 November 2026 (approved after one review change; the test-build checks and the pre-release are mine) |
| 16 | Profile picture | Initial, built-in pictures, photo with crop, sharing to groups (3.10) | 1, 3 | Built 26 November 2026; my review's changes built 27 November, with a group picture (its migration applied to the hosted project the same day) |
| 17 | App lock | PIN, fingerprint and Windows Hello, lock screen (3.18) | 1 | Moved to the next version (27 November 2026) |
| 18 | Notifications | What may show, toast buttons, Coming up's newer sources (group tasks, meal prep, update notices); the panel itself came with 1 (3.2) | 1, 10, 12, 17 | Moved to the next version (27 November 2026) |
| 16.5 | Plans paid over time | Payment accounts, items paid over months, a loan, pledges with month tables, installment ticks, the monthly report; store, phase, options and budgets on plan items (3.20, R17) | 12, 12.5, 16 | Approved 29 November 2026, after five looks; three migrations applied |
| 16.6 | Joining and groups-only | An invite code and link that join a group straight away; a groups-only setup; the wide view's orientation button; tapping the dock's current section goes to its start (R18, R19 for approval) | 16.5 | Approved 29 November 2026 with two review changes (a code for one person, First steps' presets); R18 and R19 approved; both migrations applied |
| 16.7 | Credit & Installments | Money's Cards becomes Credit & Installments with pay-later accounts; months per purchase; Pay ‹month›; a personal monthly report with Debts' loans; a group plan's accounts set up once with months per item, and Merge (3.21, R20) | 16.5, 16.6 | Approved 1 December 2026 with its review changes; R20 approved; both migrations applied (30 November and 1 December) |
| 19 | Releasing 0.8 | Version, docs, first signed release, plan archived; Change months first (my ask) | All | Built 1 December 2026; released as `0.8.0` |

**Every milestone:**
- reads `docs-frontend-audit.md` at the repo root first (a local, untracked file: the frontend audit of 15 November 2026, with the findings, the mockups and what I picked), and builds its screens to it: §6 for the structure, §7 for what changes in the milestone at hand;
- reads the design in §3 before starting, and the main docs it changes;
- starts with a short build plan checked against the code (what changes per stage, the files, anything the code says differently from this plan), asks its questions in the question banner, and waits for my go before building. When it adds or changes a screen, the banner asks one question per screen with two to four layout choices, each with a text mockup for Windows and Android in its preview, and I pick one before it's built. Every choice already follows DESIGN_SYSTEM; they differ in arrangement, not in quality;
- runs `flutter analyze` on the changed paths and only the tests its section names;
- writes its approved rules into the named docs;
- updates the handoff;
- ends with the manual checks for me;
- once I've approved the build (and any changes my review asked for are built), ends with the kickoff prompt for the next milestone, written from where things actually stand: what changed, what's left over, setup I still owe, and any design or order change since this plan;
- isn't committed until I approve the diff.

A server milestone also lists what I deploy myself. Server tests run locally on PGlite (`node --test <file>` in `services/salapiya/p0`); the hosted tests are mine to run.

### 1. Sections and Settings

**Builds and why now.** The new places everything else moves into: Groups, Settings with its tabs, and reminders in Settings › Notifications. Later milestones add tabs and rows to these places rather than moving things twice.

**Stages.**
- **Groups words:** "Shared Expenses" becomes "Groups" in every user-facing string (dock, sidebar, Go to, headers, the Overview card title, Help). `AppDestination.shared`, routes and table names stay.
- **Settings page:**
  - "Profile and settings" becomes Settings, with tabs Profile, Notifications, Connection, Devices, Backup & recovery and Help. Security comes with the app lock (17).
  - The doors: the profile card menu, the sidebar footer, Android's profile button.
- **Reminders move:** Life's Reminders cards move to Settings › Notifications, and Life's tab goes. Go to, Profile's old Reminders row and `openLifeReminders` point to the new place. Calendar can now be hidden in Life preferences.

**Screens, components, files.**
- `lib/app/shell.dart`, `shell_navigation.dart`, `profile_utilities.dart`, `shell_tools.dart`.
- `lib/profile/profile_page.dart`, `profile_tab.dart`, `help_data.dart`.
- `lib/life/reminders_tab.dart`, `reminder_page.dart`, `life_hub.dart`, `life_settings.dart`.
- `lib/features/life/presentation/life_screen.dart`, `lib/shared/shared_header.dart`, `lib/app/overview_cards.dart`.
- Demo routes and gallery keep compiling.

**Local data.** None. The Life preference that hides tabs keeps its stored key; Calendar just becomes hideable.

**Server.** None.

**Rules written.** R8 into ARCHITECTURE D09 and DESIGN_SYSTEM §2 (App shell, Profile and settings, Life: Reminders) and the §7 glossary.

**Tests.**
- `shell_test.dart`, `shell_navigation_test.dart`, `shell_parity_test.dart`.
- `profile_tabs_test.dart`, `profile_test.dart`, `life_dashboard_test.dart`, `p5_reminders_test.dart`.
- `consistency_sweep_test.dart`.
- Each is updated where it asserts the old names or tabs.

**Manual checks.**
- Windows, sidebar: the dock and sidebar say Groups, and Groups' tabs are unchanged.
- Windows: the profile card menu, the footer's Settings and Help, and Go to's "Reminders" all land on the right Settings tab.
- Android: the profile button opens Settings. Settings › Notifications shows This device, Coming reminders, Quiet hours, What may show, By type and What happened, in the Android order.
- Both: Life has no Reminders tab, hiding Calendar works, and a reminder notification tap still opens its item.
- Light, dark and high contrast on one screen each.

**Risks.** Many tests assert "Shared Expenses" or "Profile and settings". The renames are mechanical but wide, so the sweep and shell tests come first.

### 2. Quick actions, landscape and swiping

**Builds and why now.** The shell behaviours every later feature plugs into: grouped actions to add to, and swiping across the tabs that later milestones add.

**Stages.**
- **Grouped actions:** `newItemsFor` returns groups (a heading and items). The + sheet shows headings. Windows' New menu shows sections. Quick create keeps the first three and Go to keeps one entry per label. Only actions with existing forms go in now: Money's budget, goal, recurring item, card, account, import and attach file. The rest come with their features.
- **Landscape:** `ShellBottomBar` puts the dock and + in one centred row when the window is wider than it is tall.
- **Swiping:** the kit's `SwipeTabs`, a gallery entry, and its use in the Overview, Money, Debts, Groups and Life screens.

**Screens, components, files.**
- `lib/app/shell.dart` and `shell_navigation.dart`.
- `lib/design_system/kit/swipe_tabs.dart` (new), `kit.dart` and `component_gallery.dart`.
- The five section screens (`overview_dashboard.dart`, `money_screen.dart`, `debt_screen.dart`, `shared_screen.dart`, `life_screen.dart`).
- DESIGN_SYSTEM §2 (App shell) and §5 (a SwipeTabs entry).

**Local data.** None. **Server.** None. **Rules written.** None; the design-system entries are design, not rules.

**Tests.**
- `design_system_kit_test.dart`: SwipeTabs flings, edges, inner horizontal scroll winning, reduced motion.
- `shell_parity_test.dart`: + sheet groups and the first-download check.
- `floating_layout_test.dart`: landscape row.
- `shell_navigation_test.dart`: history records swipes.

**Manual checks.**
- Android phone, portrait: the + sheet in Money shows four headed groups and Calculator last. Each new row opens its form.
- Android phone, landscape: the dock and + are centred together, and the last list item clears them.
- Android: swiping across Money's tabs, through Overview's charts (the chart wins), on Debts' tables, and on Life with a hidden tab.
- Windows: New menu sections, and Ctrl+N focusing the first item.

**Risks.** Swipes fighting `fl_chart` touch handling, or the week strip. The fallback is to exclude those areas from `SwipeTabs` explicitly.

### 3. Lists

**Builds and why now.** The lists kind end to end: the riskiest new server piece, then its local half. Groceries, Meals, group tools and shared pictures all build on it. No screen uses it yet, so 0.7 clients and today's screens are unaffected.

**Stages.**
- **Server tables and writes:**
  - `p8_list`, `p8_item`, `p8_member`, `p8_avatar` and the `salapiya_p8` receipts, with forced RLS and SELECT-only grants.
  - `p8_apply`, with field checks for every kind listed in [The lists kind](#the-lists-kind) (from the designs in §3), sizes, caps, versions, the last-wins tick, membership and role checks, and idempotent receipts kept 30 days. Defining every kind now means later feature milestones don't each need a migration.
  - A wrapper around `salapiya_p3.publish` keeps `p8_member` current.
- **Server streams and lifecycle:** five new streams in `sync-streams.yaml`; erasure and the deletion boundaries extended to `p8_*`.
- **Local tables and store:**
  - Schema 8 adds `list_doc`, `list_item` and `list_conflict`. The migration is non-destructive, and `local_schema` accepts 1–8.
  - A `ListsStore` with typed reads, writes and conflict resolution, and kind definitions in pure Dart that mirror `p8_apply`.
- **Sync and backups:**
  - Connected profiles add the tables to the PowerSync schema and upload through the connector to `p8_apply`.
  - A refused change goes to `list_conflict`, and Connection's "Changes to check" offers Keep theirs or Use mine.
  - A `lists` section in the backup archive. Older archives restore without it.

**Files.**
- A new migration in `services/salapiya/p0/supabase/migrations/` (`…_p8_lists.sql`), `sync-streams.yaml` and a new `p8-lists-server.test.mjs`.
- `lib/local/local_store.dart` and a new `lib/lists/` (store, model, kinds).
- `lib/connected/connected_store.dart`, `connected_runtime.dart` and `command_connector.dart`.
- `lib/local/local_profiles.dart` (`LocalBackup`).
- `lib/profile/connection_tab.dart` and `connection_pages.dart`.

**Local data.** Schema 8, as above.

**Server.** All of the above. The publication adds the `p8_*` tables. Like earlier migrations, it refuses an unexpected publication scope rather than widening it.

**Rules written.** R1 into ARCHITECTURE §8.4 and DATABASE (a new section for the `p8` tables and the local list tables), and a new DOMAIN_RULES section "Lists".

**Tests.**
- `node --test p8-lists-server.test.mjs` covers:
  - owner-only personal rows;
  - active-member-only group rows, and a former member losing them;
  - role checks;
  - version conflicts and the last-wins tick;
  - caps and sizes;
  - replay of the same operation id;
  - the 30-day receipt pruning;
  - erasure.
- `node --test p3-server.test.mjs`, because `publish` is wrapped.
- New `test/lists_store_test.dart`:
  - migration from a schema 7 database;
  - local-only writes;
  - version conflicts and the last-wins tick;
  - caps;
  - a backup round trip, and an old archive restoring.
- `p2_connected_test.dart` for the connector, and the backup restore cases in `onboarding_restore_test.dart`.

**Manual checks.**
- Mine, after the server stages:
  - apply the migration to the hosted project;
  - deploy the streams with `node deploy-powersync.mjs --apply`;
  - run `node inspect-powersync.mjs` and `node inspect-health.mjs`;
  - open 0.7.0 on both platforms: sync still says Synced, and nothing new shows.
- With a debug build of this branch connected to the hosted project:
  - a list written through a debug-only gallery button on Windows appears on the Android emulator;
  - a conflicting edit shows in Connection's Changes to check;
  - Save a backup and Check a backup list the lists.

**Risks.**
- PowerSync sends rows for tables a 0.7 client doesn't know. It should keep them aside, untyped. Checked by the 0.7 open above.
- RLS through `p8_member` has to match the publish wrapper exactly, or a removed member keeps reading.
- The upload path is new: today's uploads are command intents, and this is the first row-level CRUD. The command connector stays untouched for money and Life, and lists get their own upload branch.
- **A good place to stop** if the session runs long: after the server stages. The app is unchanged until the local stages land.

### 4. Group admins

**Builds and why now.** The second piece of server risk, in group authority, which the group tools later depend on (who edits the plan, who turns tools on). It also stops a stuck pending payment from blocking a household.

**Stages.**
- **Server:**
  - an `apply` wrapper with `role`, `rename` and admin or sender `resolve` on behalf;
  - the recipient's follow-ups (confirm it myself; a confirmed-on-behalf payment moving to disputed);
  - the three-day check, timed from the report's server timestamp.
- **Dart rules:** the same rules in `shared_domain.dart` and `shared_data.dart`, deciding what's offered.
- **Screens:**
  - Manage Group: roles, Make admin and Remove admin, Rename group, renaming manual participants.
  - Payments: Confirm for Brother 1, with its note and tick.
  - Labels for who confirmed.
  - The recipient's notice and Confirm it myself or That's not right.
  - "Main admin" wording.

**Files.**
- A new migration (`…_p8_group_admins.sql`) and new cases in `p3-server.test.mjs`.
- `lib/shared/shared_domain.dart`, `shared_data.dart`, `shared_people_data.dart`.
- `shared_lifecycle_tab.dart`, `shared_payments_tab.dart`, `shared_pages.dart`, `shared_history_tab.dart`.
- `lib/features/finance/application/shared_controller.dart`, and `shell_tools.dart` (the bell row).

**Local data.** None. Roles and events live in the group document.

**Server.** As above.

**Rules written.** R3 into DOMAIN_RULES Shared §28, §30, §36, §50 and PRODUCT_AND_FEATURES §9.2, §9.5. The 3.17 part (group and participant renames) is noted for the DOMAIN_RULES details section that 6 creates.

**As built.** `tools` and `plan` stay in Groups as a shared space (milestone 12): editing a plan is already admin-only through `p8_apply`, and `tools` needs a document field and screens that don't exist yet. Confirming on someone's behalf is for registered recipients; someone who isn't registered keeps the §36 path, now open to admins too. No stored group document was rewritten: a group without `admins` has none.

**Tests.**
- `node --test p3-server.test.mjs`, covering:
  - who can make admins;
  - an admin confirming at once, their own payment included;
  - a member refused before three days and allowed after;
  - the recipient confirming over it or disputing it;
  - renames;
  - a removed admin losing rights.
- `shared_data_test.dart`, `shared_b_people_test.dart`, `shared_form_test.dart`, `p3_shared_test.dart`.

**Manual checks (two accounts, Windows and the Android emulator).**
- Make the other account an admin, and confirm its pending payment on its behalf.
- On the other account: the notice, then That's not right moves it to disputed.
- As a member: a payment I sent offers Confirm only after three days, faked in the debug build's clock.
- Labels read correctly in Payments and History.
- Mine: apply the migration on the hosted project.

**Risks.** `apply` has been wrapped several times, and a wrapper that intercepts `resolve` has to repeat the base checks exactly. The server tests cover each existing path through `resolve` again.

### 5. Google sign-in on Android

**Builds and why now.** Auth work with outside setup (mine, in Google Cloud and Supabase). Doing it early leaves time for setup problems, and it settles whether "Continue to Salapiya" is fixed on Android.

**Stages.**
- **Setup check:** confirm my Android OAuth client and the Supabase client IDs.
- **Nonce path:** choose `google_sign_in` 7.x if it passes a nonce through, otherwise a Kotlin Credential Manager channel.
- **Sign-in:** wire it into `GoogleAuthProof` with a nonce and `signInWithIdToken`, and fall back to the browser flow.
- **Words:** the Google page's "Google opens in the browser" changes to match.

**Files.**
- `pubspec.yaml` (if `google_sign_in`), `lib/p0/auth_runtime.dart`, `google_auth_proof.dart`.
- `lib/onboarding/google_page.dart`, `onboarding_data.dart`.
- `lib/profile/connection_tab.dart`.
- `android/app/src/main/kotlin/.../MainActivity.kt` and `build.gradle` (if the channel).

**Local data.** None. **Server.** None (Supabase config only).

**Rules written.** None. The package rule note (why the package is needed) goes into ARCHITECTURE §4 or §7.1.

**Tests.** `p0_google_auth_test.dart`, extended with:
- one attempt at a time;
- a late result ignored;
- the fallback when the picker fails;
- the nonce passed raw to Supabase and hashed to Google, with a fake picker.

**Manual checks (Android phone or an emulator with Google Play).**
- Connect a local profile: the account sheet appears in the app, and the profile connects as before.
- Sign in on a second device with the same account: it finds the existing profile.
- Note the exact wording on the account sheet (3.16).
- Turn off Google Play services in the emulator: the browser flow takes over.
- Windows: sign-in unchanged.
- Mine before the session: the Android OAuth client with the release and debug SHA-1s, and the Supabase client IDs.

**Risks.**
- `google_sign_in` 7's nonce support. The Kotlin channel is the fallback.
- A debug-signed build needs its own SHA-1 registered.

**As built.** A Kotlin channel in `MainActivity` (`salapiya/google_picker`) calls Credential Manager's Sign in with Google dialog, with `androidx.credentials` 1.6.0 and `googleid` 1.2.1; no pub package. `google_sign_in` 7.2.0 does pass a nonce through, but only from `initialize()`, which its docs say to call exactly once, so it can't take a new one per attempt. `GoogleAuthProof.start` makes the nonce, sends its SHA-256 to Google and the raw one to `signInWithIdToken`, and falls back to the browser flow when the dialog can't open; closing the dialog or a token Supabase refuses just stops. Every sign-in (onboarding, Connection's connect and sign in again, Devices' sign-in before Delete) goes through `ConnectedRuntime.signIn`, so they all take the same path. The web client ID reaches the build as `SALAPIYA_GOOGLE_WEB_CLIENT_ID` through `prepare-p2.mjs`; without it Android stays in the browser. Other files changed: `lib/p0/google_picker.dart` (new), `connected_runtime.dart`, `profile_data.dart`, `devices_tab.dart`, `onboarding_demo.dart`, `profile_demo.dart`. ARCHITECTURE §11 has the fallback table and OPERATIONS_AND_RELEASE the setup steps.

### 6. Recurring budgets and editing details

**Setup before this is built (as of 15 November 2026).** The hosted project is up to date. On 15 November 2026 one push applied `20261029004400_debt_schedule_cadence` (it had never gone up, since before 0.7.0), `20261107004500_p8_lists` and `20261107004600_p8_group_admins`; the stream deploy previewed with 0 fatal errors and was applied; `inspect-health` shows the source connected, 0 stream errors, no lag and 13 tables replicating, the four `p8_` ones included. Two things are still mine, and the kickoff asks whether they're done:
1. Open 0.7.0 once on Windows and Android, to see that the older app still syncs against the new server.
2. Milestone 4's two-account checks on a debug build against the hosted project, with `--dart-define=SALAPIYA_DEBUG_DAYS=3` for the three-day one.

These scripts read `SUPABASE_ACCESS_TOKEN` from `services/salapiya/p0/.env.local`. I made a new one on 15 November 2026 that lasts 30 days; `HTTP 401` from any of them means it needs replacing. This milestone's own migration goes up the same way after it's built and approved.

**Builds and why now.** Two changes to money commands, each with its own `plan` wrapper on the server, built in one session because they share the planner's code and tests. Recurring budgets take a monthly chore off my list (§1). Editing details fixes "can't rename" across debts, cards, accounts and categories before features add more record types.

**Stages.**
- **Recurring budget rules and server:**
  - `budgetSeries` and `budgetPeriod` in `planning_rules.dart`, with period generation in pure Dart, the span overlap check, and revisions in force from a `from` date;
  - a `plan` wrapper with the same checks.
- **Recurring budget screens:**
  - the budget form's Repeats field;
  - the budget page's Current period and Past periods;
  - Make it repeat, Stop repeating, and Change only this period;
  - Planning's list, the Overview's Budgets card and Reports.
- **Details rules and server:**
  - `recordDetails` in `finance_rules.dart`, and a label overlay in `LocalSnapshot`, so every screen reads the latest name;
  - a `plan` wrapper, including name uniqueness for cards and categories.
- **Edit details screens:**
  - Edit details in the ⋯ menus of debts, cards, accounts and categories;
  - budgets, goals and recurring items get their existing Edit moved into ⋯;
  - Edit history shows label changes.

**Files.**
- `lib/finance/planning_rules.dart`, `planning_data.dart`, `planning_queries.dart`, `planning_pages.dart`, `planning_cards.dart`, `planning_tab.dart`.
- `report_data.dart`, `lib/app/overview_data.dart`, `lib/features/planning/application/planning_controller.dart`.
- `lib/finance/finance_rules.dart`, `lib/local/finance_domain.dart` (snapshot names).
- `debt_screen.dart`, `debt_cards.dart`, `card_pages.dart`, `money_details.dart`, `money_editor.dart`, `record_facts.dart`.
- New migrations (`…_p8_budget_series.sql`, `…_p8_record_details.sql`), and new `budget-series.test.mjs` and `record-details.test.mjs`.

**Local data.** No tables: new finance types only. Renamed categories keep their unique-name check through the overlay; the `local_category` table stays immutable.

**Server.** The two wrappers above.

**Rules written.** R2 into DOMAIN_RULES V2-C. R5 into DOMAIN_RULES (a short "Details changes" section next to corrections) and DATABASE §5.2. Group and manual participant renames already exist (the `rename` operation from Group admins, with the old name in the activity entry); the details section lists them with the rest.

**Tests.**
- `planning_data_test.dart` and `p4_planning_test.dart`, covering:
  - periods monthly with the last valid day, twice a month (15 and the last day), weekly, and every N days;
  - spans and overlaps;
  - edits from a period;
  - one period's own limit;
  - no rollover.
- `report_data_test.dart` and `overview_dashboard_test.dart` (the Budgets card).
- `p4_finance_test.dart`, `debt_screen_test.dart`, `money_data_test.dart`, `card_data_test.dart`.
- `node --test budget-series.test.mjs record-details.test.mjs p4-debt-server.test.mjs` (the debt correction path must stay unchanged).

**Manual checks.**
- Windows: make Food repeat on the 15th and the last day. Planning shows the current period, and Past periods fill in once dates pass (the demo or backdated spending).
- A one-off Food budget inside the span is refused, with the message.
- Android: the same form at 200% text.
- Windows: rename a debt that has payments, and change its type. The new name shows on Debts, Overview, Activity rows and Reports, and Edit history shows the old one.
- Rename an account and a category, and check Money › Accounts and a budget.
- A duplicate category name is refused on its field.
- Android: the same, from the ⋯ menus.
- Mine: apply both migrations.

**Risks.**
- Period arithmetic at month ends and leap days. It's pure Dart with exact dates, mirrored in SQL, and the tests check both against the same fixture.
- Names are read in many places. The overlay has to sit where `account()` and `category()` are read, not on each screen, and the sweep catches any screen that reads raw values.
- **A good place to stop:** after the recurring budget screens.

**As built.** All four stages, in one session.
- **The service plans what the app plans.** A downloaded command is replayed through `planLocal` and compared with the service's plan, so the two wrappers build the revision for the new types, they don't only check it. Each has a fixture the Dart test writes and the PGlite test replays: `contracts/salapiya/p8_budget_series.json` and `p8_record_details.json`, with the accepted commands and their plans, the refused ones (each checked for why it's refused, on both sides), and for budgets a table of periods.
- **Migrations:** `20261115004700_p8_budget_series.sql` and `20261115004800_p8_record_details.sql`. Functions only: no table, index, stream or stored row changes.
- **A 0.7.0 device** keeps syncing until its profile gets the first `budgetSeries`, `budgetPeriod` or `recordDetails`, then stops with the "Update Salapiya to keep syncing" message until it's updated. Its records are safe.
- **Repeating budgets:** a first period can be short (from the first day to the day before the next start). A changed pattern starts with the next period. A version that changes nothing about the periods keeps its `from`. The category and first day are fixed. A stopped budget can't be changed. One period's limit can be reversed, which returns it to the budget's. A one-off budget now also checks repeating spans, so the `budget` rule changed in Dart and has a pre-check in the wrapper.
- **Details changes:** the overlay is two things. The rules always plan on the records as saved (`LocalSnapshot.stored`), and screens read `LocalSnapshot.labelled`, which lays the latest labels over accounts, categories and each debt's and card's current version. `planLocal` takes the saved side itself. It had to be this way because a balance check's title includes the account's name and is part of the plan. Accounts are unique by name too, not only cards and categories. An old name stays taken by the record that first had it (my pick), so no index or table changed.
- **Offline:** the three types save offline on a connected profile (my pick). One-off budgets are as before.
- **Screens:** the eight layouts I picked are in DESIGN_SYSTEM's decision log. The budget form is in `lib/finance/finance_screen.dart`, not the planning files. Categories have no record page, so their Edit history is a small page from the row's ⋯; an account's is on its opening balance record.
- **Not touched:** `lib/features/planning/application/planning_controller.dart` is the old prototype model.
- **Demo:** "Everything else" is a repeating budget, monthly on the 1st and started three months back, with last month's limit changed by itself. It's monthly so the Budgets gauge still adds up; a twice-a-month one would hide it. "Appliance plan" was created as "Appliance store loan" and renamed with a new type.
- **Two test bugs fixed along the way,** neither from this milestone: `rule_messages_test` looked for group admins' reasons only in `p3_` migrations and didn't allow for SQL's doubled apostrophe, and `money_dashboard_test` expected "0 due · 1 overdue" where the tile leaves out an empty "due".

### 7. First steps

**Builds and why now.** What a new person meets in their first five minutes (audit §3.1, §3.8). It's first because it's the worst problem, and because What to show is what every later tab hangs on.

**Stages.**
- **The guard:** logging with no account opens Add account first, with one line on why, then carries on to the form with that account chosen (F2). A place to stop.
- **Getting started:** the card on the Overview on both platforms for now (it moves to Money on Android in milestone 8), with ticks from counts the Overview already reads, Skip and dismiss, and "Show Getting started" in Help. Whole-screen empty states for Debts and Life, as Money has; empty cards get their one action; no ₱0.00 tiles before the first account and no change line with nothing to compare (F1, F11, F37–F39, F42). A place to stop.
- **What to show:** a saved preference for Money's and Life's tabs (Groups' tools join in milestone 12), Settings › General › What to show, and the rule that anything holding records shows. Go to, the + sheet and New follow it. On a phone, four tabs then More, and the tab row stays pinned under the app bar (F9, F41).
- **The question:** "What do you want to keep track of?" after the name. Welcome's one main button with "I've used Salapiya before" under it; the diagram and the facts card fold away on a phone (F3, F4).
- **Words:** Groups without a Google sign-in (F5), and F30's rows that are on first-run screens. Glossary rows first.

**Kit components.** `AppTabs` gains More and pinning on phones.

**Files.** `lib/app/overview_dashboard.dart`, a new `lib/app/getting_started.dart`, `lib/app/shell.dart` (`runNew`, `newGroupsFor`, `sectionTabs`, `goToEntries`), `lib/finance/money_editor.dart`, `lib/features/finance/presentation/money_screen.dart` (a `moneyShownTabs` like `lifeShownTabs`), `lib/life/life_settings.dart`, `lib/profile/profile_tab.dart`, `lib/onboarding/setup_page.dart`, `welcome_page.dart`, a new `lib/onboarding/start_page.dart`, `lib/features/finance/presentation/shared_screen.dart`, `lib/finance/debt_screen.dart`, `lib/life/calendar_tab.dart`, `lib/design_system/kit/tabs.dart`, `swipe_tabs.dart`.

**Local data.** Preferences only: what to show, and Getting started dismissed. A backup that holds them means nothing to 0.7, as with Calendar's switch. **Server.** None.

**Rules written.** DESIGN_SYSTEM: Overview dashboard (Getting started), Onboarding, App shell (what to show), Tabs (More, pinned), §7 rows. PRODUCT_AND_FEATURES §12 (what's built of it).

**Tests.** `overview_dashboard_test`, `money_form_test` (the guard), `onboarding_pages_test`, `onboarding_form_test`, `profile_tabs_test`, `shell_parity_test`, `design_system_kit_test` (tabs), `consistency_sweep_test`.

**Manual checks.**
- Android, a new profile: the question, then Getting started. Add account from step 1; step 2 opens the expense form with it chosen; the ticks appear.
- A new profile, + then Log expense before any account: Add account opens with its line, then the expense form.
- Untick Credit cards: Money shows no Cards tab; turn it on in Settings' What to show and it appears. With seven tabs on, a phone shows three and More, the row stays in view while scrolling, and swiping still moves between the shown ones.
- Windows: the same, wide and at 720. Light, dark and high contrast; 200% text.
- A profile from before this build: nothing is hidden that it had, and Getting started doesn't show.

**Risks.** An existing profile losing a tab it uses: with no saved choice, everything shows. Swiping with a More tab: More isn't a page, so a swipe past the last shown tab does nothing.

**As built.** All five stages, over two sessions on 16 November 2026, from the layouts and words I picked that day (decision log below, and DESIGN_SYSTEM's).
- **The guard** is one helper, `needAccount`, called from the shell's `runNew` and from Debts' Log payment. Log a transfer asks for a second account when there's one, and Log a card payment gets the same guard; the audit had neither.
- **Two preferences, not one.** Money's tabs and the two topics are the profile preference `show`; Life's tabs stay in `life:view`. 0.7's `validateLifeView` takes exactly three keys, so a Money key there would make 0.7 refuse every backup from this build. Getting started is `started` and `startedSkip`. A 0.7 build ignores all three and drops them at its next preference save.
- **Pinning** is a small render object in the kit (`PinnedTabs`) that paints the tab row where the scroll leaves it. The shell's scroller and each section's column are untouched. A reveal (keyboard focus, a screen reader) stops under the row.
- **Create profile** is one page with two steps, so Back from the question keeps the name. A first run that stopped part-way carries on from the name step and has every Life tab on.
- **Words.** Two places the table didn't list, which I decided at the review: the Groups sign-in words also went into the dialog Add shared expense shows with no sign-in, and the notice title changed on Life and Groups as well as the Overview, Money and Debts.
- **Also changed:** `lib/profile/what_to_show.dart` and `lib/onboarding/start_page.dart` (new), `lib/onboarding/onboarding_data.dart` (`StartChoices`), `onboarding_actions.dart`, `onboarding_demo.dart`, `records_map.dart` (`RecordsFold`), `lib/local/local_runtime.dart`, `lib/prototype/scenarios.dart`, `lib/life/life_hub.dart`, `lib/profile/help_data.dart`, `lib/design_system/kit/dashboard.dart` (`SwitchRow.note`, `ChangeLine.between`), `lib/finance/finance_screen.dart` and `lib/shared/shared_pages.dart` (words). `swipe_tabs.dart` didn't need a change.
- **Tests.** New: `test/getting_started_test.dart`, `test/what_to_show_test.dart`. The journeys in `test/` and `integration_test/` that start a profile go through `localStartProfile`, which answers the question and then turns every tab on, since they were written before What to show; `localTap` steps clear of the pinned row. Those journeys were edited and analyzed, not run.
- **Seen while testing, not fixed here:** on Android a card's ⋯ menu opened low on the page can fall behind the dock.

### 8. History and the Android dock

**Builds and why now.** The one place for what I did, search that finds records, and Android without the Overview (audit §4, §5; rule R11). Together, because History is what takes the Overview's dock slot. Before Groceries, so every later feature adds its own rows to a History that's already there.

**Stages.**
- **Money's side:** a display-only `history_data.dart` over the finance snapshot. The page by day, a part label on every row, chips (All · Money · Debts · Groups · Life), Show more, and By part in the corner menu. Debts' History tab, Card history, Planning history and Imported history open it filtered. A place to stop (those links reach it).
- **Life and Groups:** tasks, events, learning, books and applications; bills, payments and people changes in my groups. Loaded a month at a time; Hide amounts and private fields as their own lists do. A place to stop.
- **Search:** the field searches History; the magnifier and Ctrl+K show records and places (F20).
- **The section:** History joins the destinations: a sidebar row on Windows, Go to, and the Windows Overview's Recent covers every part and links to it.
- **Android's dock:** Money · Debts · Groups · Life · History. The app opens on Money and Back lands there. Money's first screen carries Getting started, a You owe line and a Needs you line that opens the bell's list. Log expense and Log income come first in every + sheet, "+ New" where the app opens, and the + no longer sits over content. The status row goes when there's nothing to report (F6, F7, F8, F12, F21, F26, F40).

**Files.** New `lib/app/history_page.dart` and `lib/app/history_data.dart`; `lib/prototype/scenarios.dart` (`AppDestination`); `lib/app/shell.dart`, `shell_navigation.dart`, `shell_tools.dart`; `lib/app/overview_dashboard.dart`; `lib/finance/money_dashboard.dart`, `debt_screen.dart`, `card_tab.dart`, `planning_tab.dart`, `money_cards.dart` (`RecordHistoryPage`); `lib/life/life_data.dart`; `lib/shared/shared_people_data.dart` (`historyRows`).

**Local data.** None; it reads what's there. **Server.** None.

**Rules written.** R11 into ARCHITECTURE D09 and PRODUCT_AND_FEATURES §5. DESIGN_SYSTEM: a History section in §2, App shell, Android parity, Overview dashboard (Windows only), Debts (its tabs), §7 ("History" and "Edit history" as the only two names).

**Tests.** New `history_data_test` (order, days, labels, filters, hidden amounts, a group I left) and `history_page_test`; `debts_dashboard_test`, `money_dashboard_test`, `overview_dashboard_test`, `shell_parity_test`, `consistency_sweep_test` (the Overview leaves the Android widths; History joins).

**Manual checks.**
- Log an expense, finish a task, add a group bill: all three are under Today, in order, each with its label, and each opens its page.
- The Debts chip: the heading reads "History · Debts". By part shows a block per part.
- Search a word from last month's expense: found from the magnifier inside Life.
- Android: the app opens on Money; the dock has no Overview; Back from Life lands on Money, and Back again leaves. The Needs you line matches the bell. The + covers nothing.
- Windows: opens on the Overview; History is in the sidebar; Recent shows a task and an expense.
- Hide amounts hides them; a group I left shows nothing new; a long history scrolls without a pause.

**Risks.** Reading every source at once on a phone: rows load by window. The tests, the demo and `readme_screenshots_test` that assume an Overview on Android change with it.

**As built.** All five stages, on 17 November 2026, from the layouts I picked that day (decision log below, and DESIGN_SYSTEM's). I built the section itself (stage 4's `AppDestination.history`) together with stage 1, so the doors had somewhere to open from the start, rather than as a page first.
- **History** is `lib/app/history_data.dart` (entries, order, words, filters) and `lib/app/history_page.dart` (`HistoryFeed`, the page, `HistoryTable`, the Windows Overview's Recent, `showHistory`). Rows: every money and debt record version, Life saves, and my groups' activity in the group History tab's words.
- **Days, where the plan differs.** Money and debt rows sit under the record's own date, since the snapshot has no "logged at" time and reading one would be a new store read per runtime. Life and group rows sit under the day they were saved. Inside a day, rows with a time come first.
- **"A month at a time", where the plan differs.** Life's whole log is already read and decoded on every change (`DurableLifeController.log` keeps it now), so History adds no query. What's windowed is the work: each entry's words and amount are made only when the row is shown or searched, and the page shows 50 at a time.
- **The doors.** Debts' History tab went; Your debts' menu has History. Card history, Planning history and Money's Imported history open History on Money with a pill (Cards, Planning, Imports). `RecordHistoryPage` is gone. Edit history and a group's History tab stay.
- **Search.** The magnifier and Ctrl+K list History's first five matches and "See all N in History" as well as places; records first on Android, places first on Windows.
- **Android.** `ShellNavigation.home` and `hidden`: the app opens on Money, Back lands there, the Overview isn't built, and a link to it goes to Money. Money's Accounts carries Getting started, "You owe ₱…" closing the accent card and a Needs you row. The + is the dock's last slot, "New". Every New starts with Log expense and Log income; Money's sheet keeps the rest under More. The status row shows only when sync has something to say. The Overview's Android date row, dues pill and calendar sheet are gone.
- **Words.** "Payment history" became "Payments you logged", not "Payments": a debt's page already has a Payments card for its schedule. "Import history" became "Your imports" and "Recent activity" "Recent". A group page's own "Recent activity" is unchanged.
- **Fixed while in the shell, with my go:** the ⋯ menu behind the dock. Menus opened in the shell content navigator's overlay, which the dock paints over; `CardMenu` and the sections' menus now use the app's overlay.
- **Also changed:** `lib/app/overview.dart`, `lib/design_system/kit/dashboard.dart` (`ChipButton.spoken`, `KpiTile.footer`, `CardMenu`), `lib/finance/import_tab.dart`, `debt_cards.dart`, `debt_data.dart`, `report_tab.dart`, `lib/life/tasks_tab.dart`, `life_data.dart`, `life_hub.dart`, `life_demo.dart`, `lib/shared/shared_header.dart`, `lib/profile/help_data.dart`. `shell_tools.dart` didn't need a change: Money's Needs you opens the bell's own sheet.
- **Not changed:** the README's Android screenshot is still the Overview's until the screenshots are made again.

### 9. Groceries

**Changed by the frontend audit (15 November 2026).** Groceries is off unless I chose it in What to show. On a phone the tab opens on the open list itself when there's one, with the lists behind a header menu, and has no tiles. An item needs only a name; amount, unit, aisle, note and price are under More details. "Add to groceries" in the + sheet is one field. A finished trip is a History row, under Life.

**Builds and why now.** The first feature on the lists kind, and the simplest. It proves the kind end to end before Meals and group tools lean on it.

**Stages.**
- **Kinds:** `grocery`, `usual` and `food` (name, unit, last price and store) in the app.
- **The tab:** Life › Groceries with Next trip, Your lists and Usual items.
- **Lists:** the list page, the item form with an exact amount field and a unit picker, and the shopping view with aisles and In the cart.
- **Done shopping:** Done shopping, Log this trip (it opens Log expense filled in and links the saved expense), and Move to a group (S8; it shows once group lists exist, in 12).
- **Elsewhere:** Calendar's Groceries source; Add to groceries in the + sheet and Go to; the shortcut target reserved for 14.

**Kit components.**
- `QuantityField`: an exact decimal with a unit.
- `CheckRow`: a 48-tall tick row with a strike-through and moving to the cart.

**Files.** A new `lib/life/groceries_*.dart`, `life_screen.dart`, `life_hub.dart`, `calendar_tab.dart`, `lib/app/shell.dart` and the kit.

**Local data.** Lists kind only. **Server.** None, unless a field changes from the design; then a small migration replaces `p8_apply`'s check for that kind. The same holds for 10 and 12.

**Rules written.** The Lists section lists the grocery kinds. DESIGN_SYSTEM gets a "Life: Groceries" section, and the §7 glossary gets "Log this trip".

**Tests.**
- New `groceries_data_test.dart`: estimates, cart totals, price memory, exact amounts.
- New `groceries_widgets_test.dart`: shopping view ticks, aisles, Done shopping, Log this trip opening a filled-in form.
- `life_dashboard_test.dart` and `consistency_sweep_test.dart`.

**Manual checks.**
- Android phone: make a list from usual items, then shop it offline in airplane mode. Ticks stick, and the total of what's in the cart updates.
- Done shopping, then Log this trip: the expense form is filled except the amount, and after saving the list shows "Logged".
- Back online: the list appears on Windows.
- Both themes and high contrast. 200% text in the shopping view.

**Risks.** The shopping view's tap speed: a tick has to feel instant offline, so it's written locally first and synced later, as designed.

**As built.** All five stages, on 20 November 2026, from the layouts and choices I picked that day (decision log below, and DESIGN_SYSTEM's "Life: Groceries").
- **Kinds.** `grocery`, `usual` and `food` fit the audit as defined: an item needs only a name, and every other field can be empty. Two things the plan didn't spell out:
  - The expense a trip was logged as goes in `grocery.source`, a `ref` nothing used. A new `expense` key would have made every older backup holding a grocery list (the Connection debug card's "Test list" rows) fail the backup check.
  - Price memory lives in `food`, whose `basis` couldn't be empty, so it would have had to guess a nutrition basis. `20261120004900_p8_food_basis.sql` lets it be empty: one row of `salapiya_p8.field`, a superset, guarded. So this milestone has a server change after all, which I apply to the hosted project.
- **The tab.** Life › Groceries after Tasks. Its switch is `groceries` in the profile preference `show` and its Calendar switch is a new preference, `calendarOff`, because 0.7's `validateLifeView` refuses any new key in `life:view`. A profile that never chose (`show` empty) has it off, unlike Money's topics. It joins the setup question, unticked.
- **Screens.** `lib/life/groceries_data.dart`, `groceries_source.dart` (a source on the lists tables that watches them, and an in-memory one for the demo and tests), `groceries_tab.dart`, `groceries_forms.dart`. Kit: `CheckRow` and `QuantityField` (with `FieldInput.quantity`), in the gallery.
- **Prices** are per unit (per kg for grams, per L for millilitres), a line is amount × price, and totals are exact underneath and rounded half up to the centavo only to show, as "about ₱…".
- **Log this trip** uses the expense form as it is, with one addition: `MoneyEditor.amountHelper`, a line under Amount. The form closes with the record's id (`closeOnSave`), which the list keeps; "Logged · ₱…" reads that record's current version.
- **History** gets one row per done list, "Finished shopping", on the day of its last tick, since lists keep no "done at". Ticks and edits aren't rows. Search adds open lists under "In Groceries" and Add "‹words›" to groceries.
- **The shortcut target** for milestone 14 is `openGroceries()` on the shell; nothing native calls it yet.
- **Move to a group** shows nothing until group lists exist in milestone 12.
- **After my review** (20 November): Delete item is full size beside Save item and Cancel (a third modal action in the kit); an item opens with More details open; In the cart starts open; Windows rows show the details in columns; the unit menu names each unit. Then, after a second look: the Windows list is a table with column names and an Edit items mode; Add with details (with Add another) beside the quick field; on a phone, choosing several items (Edit each, Aisle, Unit, Delete) and an item sheet that steps through the list with Save and next. New `lib/life/groceries_edit.dart`; `GroceriesSource.saveMany`. A third look: the phone's list menu closed the page under it (a white screen) because its rows popped the page's navigator instead of the sheet's, now fixed; Windows' Add items row sits in its own accent card over the table; the selection bar's actions moved under a divider and a line; History's phone rows line their part up at the end. A fourth look (23 November): a phone opens on a card per open list, which opens the list as a page, then Done and archived (the list name's ⌄ and the Your lists page are gone); the selection bar's actions are an icon over a word on one line, Delete in red; on Windows, Your lists has one-line rows and Edit lists, Next trip has Switch list (kept as `groceryNext` in the profile's preferences, which Add to groceries follows) and no empty caption line, Usual items is a line per item with Add to ‹list› at the bottom, Add items marks "Item *" and centers in its card (`OverviewCard(middle: true)`), and the tables have hairlines between rows. Then: adding a name already on the list asks first, showing both items' details (`confirmSameName`; Edit items asks once on Save changes).
- **Also changed:** `lib/app/shell.dart`, `history_data.dart`, `history_page.dart`; `lib/features/life/presentation/life_screen.dart`; `lib/life/life_hub.dart` (`openProfile` for the conflict notice), `life_data.dart`, `life_demo.dart`, `life_cards.dart`, `calendar_tab.dart`, `life_settings.dart`; `lib/local/local_runtime.dart`, `lib/prototype/scenarios.dart`; `lib/profile/what_to_show.dart`; `lib/onboarding/onboarding_data.dart`, `start_page.dart`; `lib/finance/money_editor.dart`; `lib/lists/list_kinds.dart`; `contracts/salapiya/p8_lists.json`. `test/local_money_journey.dart` no longer writes Groceries into `life:view`.

### 10. Meals

**Changed by the frontend audit (15 November 2026).** Meals is off unless I chose it. It opens on today's Food log with one Log food button, and a quick entry (a name and calories) is the default. Dishes, Plan and the Foods catalog are pages behind it, not a segmented control inside the tab, which would be a third tab layer.

**Builds and why now.** All of Meals in one session: the exact maths of units and nutrition first, in pure Dart, then the screens and the links to Groceries, Calendar and reminders.

**Stages.**
- **Unit and nutrition maths:** g and kg, ml and L, pc; per 100 g, per 100 ml or per piece; exact decimals; incomplete totals; scaling by batches; merging compatible units.
- **Foods and dishes:**
  - nutrition fields on the `food` kind;
  - the `dish` kind and its form (ingredients picked from Foods, amounts with `QuantityField`);
  - the dish page with per-serving totals or the incomplete message;
  - Life › Meals with its Plan, Dishes and Food log views.
- **Meal prep:**
  - the `mealPlan` kind and plan page (dishes, batches, cook days, meals covered, servings needed against made);
  - Add ingredients to a grocery list, with the merge review.
- **Food log:** the `foodLog` kind, the day view, quick entries, the daily target, the week view, and Log from plan.
- **Calendar, reminders and actions:**
  - a Meals source on the Calendar, and the Meals reminder type in Settings › Notifications (off by default);
  - Log food and Add a dish in the + sheet.

**Files.** A new `lib/life/meals_*.dart`, `lib/lists/` kinds, `groceries_*.dart` (merge), `calendar_tab.dart`, `device_reminders.dart` (`reminderModules`), `life_controller.dart` (agenda source).

**Local data.** Lists kind. **Server.** None (the kinds exist from 3).

**Rules written.** The Lists section adds the meal kinds and the "no total it can't add up" rule. DESIGN_SYSTEM gets a "Life: Meals" section.

**Tests.**
- New `meals_math_test.dart`:
  - conversions;
  - rounding only at display;
  - servings;
  - an ingredient with no numbers making a total incomplete;
  - big amounts;
  - merging g with kg, keeping incompatible units apart, scaling by batches.
- New `meals_widgets_test.dart`.
- `p5_agenda_test.dart` and `p5_reminders_test.dart`, for the new source and type.

**Manual checks.**
- Windows: add foods with nutrition, and a dish with four ingredients, one in kg and one in pc. Per-serving numbers look right by hand.
- Remove one ingredient's calories: the dish says incomplete.
- Android: plan a week of a diet dish (2 batches, lunches Monday to Friday), add its ingredients to an existing list that already has chicken in g, and check the review merges it.
- Log today's lunch from the plan: the day's total and target bar update.
- Cook day shows on the Calendar, and its reminder fires when turned on.
- Android: the dish form at 200% text.

**Risks.**
- Scope creep: no barcode scanning, no food database, no micronutrients, as designed.
- The merge review has to stay understandable with many lines. It groups lines as merged, added and kept separate.
- **A good place to stop:** after foods and dishes.

**As built.** All five stages, on 23 November 2026, from the layouts and choices I picked that day (decision log below, and DESIGN_SYSTEM's "Life: Meals").
- **One food log a month, not a day.** A log a day would fill a profile's 500 lists (archived ones count) in about sixteen months. The kind stays "one per date"; Meals dates each log the month's first day, and each entry carries its own `day`. That's one new field, so this milestone has a server change after all: `20261123005000_p8_food_log_day.sql` adds `foodLog.day` to `salapiya_p8.field`, refusing to run if it's there already or if any foodLog item exists. `list_kinds.dart` and three cases in `p8_lists.json` match it. The daily target is the month's, and a new month starts with the last one set. The 10,000 items are the next limit, years away.
- **The maths** is `lib/life/meals_math.dart`: exact fractions (`Exact`, BigInt over BigInt), unit families (g/kg, ml/L, pc/dozen; no unit is pieces), per 100 g, per 100 ml or per piece, each figure incomplete on its own with what's missing and why, servings, batches, averages, and the merge. Rounding is half up and only to show, except a food log entry, which stores its figures at the kind's one decimal when logged so a later edit to a food doesn't change a past day.
- **No new store.** `MealsSource` (`meals_source.dart`) reads and writes through Groceries' source, so `LocalGroceries`' watch and `MemoryGroceries`' checks cover Meals too. `GroceriesSource` gained `saveFood` and a `loads` counter, so Meals reloads when the lists did and not when a screen's choosing changed.
- **The merge.** Lines add up by food name and by what the unit measures, written in the larger unit when it fits three decimals; an item with a price keeps a unit priced the same way (6 pc + 1 dozen stays 18 pc). A food on the list or in the plan in a unit that doesn't add up stays separate; the cart is never merged into; every line can be left out. New items take price memory's price and `from` = the plan; a merged item keeps its own. The review stands in for the same-name check.
- **Switches, as Groceries'.** Meals is `meals` in `show` and in `calendarOff`. The reminder type is a new list, `reminderTypes` (`reminderModules` + Meals), because `reminderModules` also seeds `life:view`'s Calendar keys, which 0.7 checks one by one. A device's saved choices without a Meals key read as off.
- **Reminders** come from `DurableLifeController.extraAgenda`, which the session points at Meals' cook days. The Meals source starts with the app only when Meals is chosen.
- **Not done:** History rows for Meals (a row per entry would bury the rest; lists keep no per-change history). Add ingredients is on a plan, not on a single dish.
- **Kit:** `OverviewBarChart(target:)`, a dashed line across at a value.
- **Also changed:** `lib/app/shell.dart` (Log food, Add a dish), `lib/features/life/presentation/life_screen.dart`, `lib/life/life_data.dart` (`LifeRow.meal`, `LifeSource.meals`), `life_hub.dart`, `life_demo.dart`, `life_settings.dart`, `life_cards.dart`, `calendar_tab.dart`, `reminders_tab.dart`, `device_reminders.dart`, `life_controller.dart`, `groceries_tab.dart` and `groceries_forms.dart` ("From ‹plan›"), `lib/local/local_runtime.dart` (`LocalSession.meals`), `lib/profile/what_to_show.dart`, `lib/onboarding/onboarding_data.dart` and `start_page.dart`.

### 11. Phone-first sections

**Builds and why now.** Each section's first screen on a phone, rewritten from its own question instead of from the Windows grid (audit §3.3). Before Groups as a shared space, which builds Home on the same pattern.

**Stages** (one section each; a place to stop after any).
- **Money:** the accent with In and Out on one line, the accounts, one attention row, Recent, Charts folded (F10, F14, F29).
- **Debts:** Debts · Schedule on a phone; the accent, the list of debts, History's link (F10, F23).
- **Life:** Life's own things first on Overdue; two-line rows (F15, F24).
- **Groups:** who owes whom on a group's first screen until Home exists (F22).
- **Pages:** About folds to Details on debt, account, bill and application pages (F16).
- **Back on Android** (added 20 November, from my Groceries review): a ← at the start of the app bar whenever there's somewhere to go back to, stepping back through the last tabs and sections as Windows' Back does. The system Back gesture follows the same steps, lands on Money last, then leaves the app. No forward button. This replaces "Back on any destination other than Money goes to Money" (DESIGN_SYSTEM App shell and Android parity, with a decision-log row).

**Files.** `lib/finance/money_dashboard.dart`, `money_cards.dart`, `debt_screen.dart`, `debt_cards.dart`, `lib/life/calendar_tab.dart`, `life_cards.dart`, `lib/shared/shared_bills_tab.dart`, `shared_balances_tab.dart`, `lib/design_system/kit/app_table.dart`, `rows.dart`, `section_page.dart`; for Back, `lib/app/shell.dart`, `shell_navigation.dart` and `shell_parity_test`.

**Local data.** None. **Server.** None.

**Rules written.** DESIGN_SYSTEM §2's Android order lines and the Section screen standard (a phone's order).

**Tests.** `money_dashboard_test`, `debts_dashboard_test`, `life_dashboard_test`, `shared_dashboard_test`, `shared_b_dashboard_test`, `consistency_sweep_test`.

**Manual checks.** On a phone, each section: the thing the tab is named for is on the first screen without scrolling. Windows looks as before. 200% text, Hide amounts, an unfinished first download.

**Risks.** Windows changing by accident: every stage is behind the phone branch that already exists (`isDesktop`).

**As built.** All six stages, on 24 November 2026, from the seven layouts I picked that day (decision log below, and DESIGN_SYSTEM's).
- **Windows doesn't change, and that took one more branch than planned.** `DashboardGrid`'s `stacked:` list isn't only Android's: a narrow Windows window (720 at 200% text) stacks too. So each screen keeps two lists, the phone's order behind `!isDesktop` and Windows' own column as it was. Tests check Windows still shows four tiles at 720 and 1440.
- **Kit, all opt-in:** `PlacesCard` (the card of rows; Meals' moved onto it with no visible change), `FoldCard` (Charts and Details; the cards it opens sit under it, never inside), `KpiTile.info` (a footnote behind ⓘ), `AdaptiveRow(amountUp:)` and `ListRow.status` (the two-line row). They're in `kit/dashboard.dart`, beside `AdaptiveRow`, not `rows.dart` as planned, so `rows.dart` doesn't import the dashboard kit.
- **Money:** In · Out are the accent's line; Needs your attention's rows close Where your money is (`AccountsCard.after`, `AttentionCard.rows`); the card's corner menu became a card of rows whose History opens History on Money, not only its imports.
- **Debts:** `debtsTabsShown` gives a phone Summary · Schedule, and the shell's `sectionTabs` reads it, so Go to and swiping leave Payments out there. The Payments tab's cards are `debtPaymentCards`, shared by the tab and `DebtPaymentsPage` (`debts/payments`). Nothing linked to Debts › Payments.
- **Life:** the phone's Overdue (`phoneOverdue`) leaves money rows out and closes with "N money dues are overdue", which selects Debts › Schedule through the shell; outside the shell (tests) the row has no chevron. `lifeRowTile` is two lines on a phone, so the Calendar, Agenda and Tasks' narrow lists all change together.
- **Groups:** Balances' Who owes whom is `WhoOwesCard` now, with `limit` and `onAll`; Bills takes four more callbacks from the frame for it.
- **Pages:** About folds into Details on the debt, account, bill and application pages; `section_page.dart` didn't need a change.
- **Back:** the shell's `startOf`, `atStart`, `stepBack` and `canStepBack` drive both the app bar's ← and `PopScope`. After my second look it has a limit: the section's start, then Money's, then out; never back into another section, and no ← on a section's start, where the Salapiya mark stands instead. (The first build stepped back through history with `ShellNavigation.hasHistory` and `goHome`; both went.)
- **Second look on the emulator** (24 November): the profile sheet has the picture centred and larger, the name and the sync pill under it, one chevron a row (it had two) and the version at its end; Money's New opens on a short list under headings and More shows all; Calculator is under Utilities; group lines in sheets are a thicker `SectionRule`; Groups' switcher is a Choose a group dropdown and the chooser has a YOUR GROUPS heading; a phone's History title is only "History"; Card debt has an icon, a chevron and a line above it.
- **After my first look on the emulator** (24 November): the phone's tabs became a row of pills that scrolls (`AppTabs`), replacing three tabs and More; the saved screen and the Review step of every form on `FinancialReview` (Money, Debts, Cards, Planning, Groups' own-records forms) fit one screen with the button in it (`FinancialReview(summary:, receipt:)`, `ReviewFold`, `FormNote`, `ReviewRow(compact:)` in `kit/review.dart`); Groups' chooser and Groceries got their links as a card of rows on top; and four fixes: Money's totals line up with the rows, What you owe over time is purple, Log payment sits right under its row (`CardLink(alignment:)`), and Groups' History, Payments and My Records filters are one line (`MiniSegmented`). Groups' and Life's own saved screens were already one notice and Done. The demo build's editor, an outcome simulator, keeps its look.
- **Files:** `lib/design_system/kit/dashboard.dart`, `rows.dart`, `tabs.dart`, `review.dart`; `lib/features/finance/presentation/financial_review.dart`; `lib/finance/finance_screen.dart`, `form_mechanics.dart`; `lib/shared/shared_chooser.dart`, `shared_history_tab.dart`, `shared_cards.dart`, `shared_records_tab.dart`, `shared_private_form.dart`; `lib/life/groceries_tab.dart`; `lib/app/overview_cards.dart`; `lib/finance/money_dashboard.dart`, `money_cards.dart`, `money_details.dart`, `debt_screen.dart`, `debt_cards.dart`; `lib/life/calendar_tab.dart`, `life_cards.dart`, `career_pages.dart`, `meals_tab.dart`; `lib/shared/shared_bills_tab.dart`, `shared_balances_tab.dart`, `shared_pages.dart`; `lib/features/finance/presentation/shared_screen.dart`; `lib/app/shell.dart`, `shell_navigation.dart`. No local data, server, class, field, table or route name changed; one new route name, `debts/payments`.

### 12. Groups as a shared space

**Changed by the frontend audit (15 November 2026).** On a phone a group's tabs are Home · Bills · Payments · More; More lists Balances, People, My Records, History, Manage Group and the tools that are on. Home leads with where I stand and who owes whom. Tools are rows on Home and in More, not five more tabs in the row; Windows shows every tab that's on. The Overview stage moved to A fuller Overview on Windows (13). Bought items, finished tasks and plan changes are History rows, under Groups.

**Builds and why now.** Turns a group into a shared space, on top of the lists kind (3), roles (4) and the shopping view (9).

**Stages.**
- **Server:**
  - the `tools` operation;
  - the `plan` tag on `bill`, `correct` and `report` (allowed keys), in one `apply` wrapper.
  - The group-scope kinds exist from 3.
- **Tools, Home, Lists and Tasks:**
  - "What's this group for?" sets the starting tools; Manage Group's tools switches are for admins.
  - The Home tab.
  - Lists, with statuses, who's handling it, and Add as shared expense (it fills the bill form and marks the item Bought with its link).
  - Tasks; my tasks show on the Calendar and as a Group tasks reminder type.
  - Move to a group and Copy to my lists (S8) go live.
  - Add to a list and Add a task in the + sheet when the tools are on.
- **Plan:**
  - the Plan tab, with the target and lines;
  - planned shares (equal, exact, or percentages with §49's remainder rule);
  - Spent on the plan, Recorded contributions per person, and Still planned;
  - "Part of a plan" and "This is a contribution" on the bill and payment forms.
- **Notes and bill templates:**
  - the Notes tab;
  - Repeats on Add shared expense saves a template, and due periods show as "ready to add" on Home and Bills.

**Files.**
- `lib/shared/shared_screen.dart`, `shared_header.dart`, `shared_hub.dart`, `shared_group_forms.dart`, `shared_lifecycle_tab.dart`.
- `shared_bill_form.dart`, `shared_payment_form.dart`, `shared_data.dart`.
- New `lib/shared/group_home_tab.dart`, `group_lists_tab.dart`, `group_tasks_tab.dart`, `group_plan_tab.dart`, `group_notes_tab.dart`.
- `calendar_tab.dart`, `device_reminders.dart`.
- A new migration (`…_p8_group_tools.sql`) and new cases in `p3-server.test.mjs` and `p8-lists-server.test.mjs`.

**Local data.** Lists kind (group scope). **Server.** As above.

**Rules written.** R9 into PRODUCT_AND_FEATURES §9.2, §9.5, DOMAIN_RULES Shared §3 and §46 (contributions are tagged payments), and the plan words in the §7 glossary.

**Tests.**
- `node --test p3-server.test.mjs p8-lists-server.test.mjs`.
- New `group_tools_test.dart`: tabs per tools, permissions per role, Add as shared expense linking.
- New `group_plan_data_test.dart`: shares in exact centavos, the remainder rule, spent and contributions from tagged records only, and an untagged bill not counting.
- `shared_b_dashboard_test.dart`, `shared_form_test.dart`.

**Manual checks (two accounts).**
- Make a household group with Lists, Tasks, Plan and Notes.
- Both accounts tick the same item at once: it ends ticked, with no conflict.
- Assign a task with a date to the other account: it shows in their Calendar.
- Set up "Renovation ₱500,000" with three equal shares (₱166,666.67, ₱166,666.67 and ₱166,666.66).
- Record a contribution payment to me and confirm it: Recorded contributions shows it, and balances look right.
- Tag a bill to the plan: Spent on the plan moves.
- Make the monthly rent template: the next period shows ready to add, and nothing adds itself.
- Remove the other account from the group: their copy of the lists, tasks, notes and plan goes, and their bills stay.
- A bill-splitting group still shows exactly today's seven tabs.
- Mine: apply the migration.

**Risks.**
- Tab count with every tool on (twelve). On Windows the sidebar tree gets long, so check it at 720 px tall.
- Former members' rows have to vanish on the next sync.
- The words around contributions. The glossary check in review makes sure nothing says "fund", "pool" or "wallet".
- **A good place to stop:** after Lists and Tasks.

**As built.** All four stages, on 24 November 2026, from the twelve choices I picked that day, all the recommended ones (decision log below, and DESIGN_SYSTEM's "Groups: Home and tools").
- **No More.** The audit's Home · Bills · Payments · More came before Phone-first sections made a phone's tabs a row of pills, so a phone shows every tab that's on, in order, and the tools are also rows on Home's card of rows. A tool that's off is reached from Home's **Add a tool** row, for admins.
- **Two fields after all.** `groupList.plan` (which plan a list counts toward, since a group can have several plans) and `billTemplate.shares` (who's in a repeating bill). The Lists milestone hadn't defined them; the migration adds them like `foodLog.day`, filling existing rows with an empty value.
- **Server** (`20261124005200_p8_group_tools.sql`): needle patches to `apply_v1` for the keys, `apply_tools` for the `tools` op, and a new `apply` wrapper that checks tags against the group's lists. Two things beyond the plan: a correction that leaves a tag out keeps the bill's own, so a 0.7 correction doesn't untag it; and a `template` tag (`‹id›:‹due›`) on bills, so a period takes one bill and two people can't add the same rent. "Tool in use" mirrors What to show: a tool with open lists, open tasks, an unfinished plan or notes stays on. No table, RLS or stream change.
- **Opening on Home.** A group with tools opens on Home until a tab is chosen; the shell's navigation learned which sections had a tab chosen (`chose`). A link straight to Bills still lands on Bills.
- **Repeats** saves a repeating bill that starts the day after the bill's date, so the bill that made it isn't asked for again. Ready to add shows the current and previous due periods; older ones drop off and nothing is stored for them.
- **Shopping lists in a group** use Life's shopping view on a group source (`GroupGroceries`) without usual items, price memory or Log this trip: those are mine, and a group's list must never hold the id of a record of mine. "Copy to my lists" and "Move a list here" (S8) are live.
- **Group tasks on the Calendar** come from `GroupTaskDues`, which reads the lists tables and the groups' cached copies, so Life needs no Groups screen open. Calendar switch `groupTasks` in `calendarOff`; reminder type Group tasks, off until turned on.
- **History.** Bought items, finished tasks and started plans are rows on the group's History tab (a Lists & tasks filter) and under Groups in History, from each row's current state.
- **Demo.** Household has all four tools, Lola's birthday as a plan with two existing bills and Tala's ₱400 tagged to it, and the Home internet bill repeating. No bill was added, so every balance and figure elsewhere is the same.
- **Not done:** a skip for a repeating bill's period (my pick), plan lines tagged by bills (a bill tags the plan, not a line), and Log this trip for a group's shopping list.
- **Files:** new `lib/shared/group_tools.dart`, `group_plan_data.dart`, `group_templates.dart`, `group_tool_forms.dart`, `group_home_tab.dart`, `group_lists_tab.dart`, `group_tasks_tab.dart`, `group_plan_tab.dart`, `group_notes_tab.dart`; changed `lib/features/finance/presentation/shared_screen.dart`, `lib/shared/shared_hub.dart`, `shared_bills_tab.dart`, `shared_bill_form.dart`, `shared_payment_form.dart`, `shared_group_forms.dart`, `shared_lifecycle_tab.dart`, `shared_history_tab.dart`, `shared_people_data.dart`, `shared_demo.dart`, `lib/lists/list_kinds.dart`, `lib/life/groceries_source.dart`, `groceries_tab.dart`, `life_data.dart`, `life_hub.dart`, `life_cards.dart`, `life_settings.dart`, `calendar_tab.dart`, `reminders_tab.dart`, `device_reminders.dart`, `lib/local/local_runtime.dart`, `lib/app/shell.dart`, `shell_navigation.dart`, `history_page.dart`; `contracts/salapiya/p8_lists.json`. No class, field, table or route name changed; new route names `shared/list`, `shared/lists/earlier`, `shared/repeating`.

### 12.5 Simpler groups

**Why.** I looked at milestone 12 on 25 November. A group does what it should, but Home, Bills, Payments and Balances show too much at once, and a lot of it repeats. Someone opening a group for the first time can't tell what they owe, what they're owed and why. I want the group to read like something an ordinary person understands at a glance. What changes is what's shown and where. The rules, the data and the server stay as they are.

**What I want first** when I pick a group:
- **A summary:** how much I owe, how much the group owes me, and what my part is (my share of what the group spent). Plain words and amounts, not tiles of figures.
- **A master list of what the group bought:** every shared expense with what it was, when, who paid, how much, and each person's part. It's the list the whole group's balances come from, so it's the centre of the group, not one card among many.
- **Who owes whom, and how everyone stands:** I may want to see the other members too, not only my own pairs.
- **The full breakdown, when I ask for it:** "Why do I owe Nico ₱230.26?" or "How does my ₱1,969.74 add up?", step by step in plain words: this bill, your part, what you paid, this payment, so you owe this much now. Easy to follow; the detail is there without being the first thing on screen.
- Then the rest (payments waiting, history, the tools), each in one clear place instead of four.
- **Every other part too.** The first screen matters most, but I want every part of a group looked at the same way: choosing a group and its header, People, My Records, History, Manage Group, Lists, Tasks, Plan, Notes, the bill, payment, pair and person pages, the forms, and the notices.
- **Gaps left from 12:** Windows has no way into Repeating bills (only a phone's Bills has the row), and a refused group change can't be dismissed from Needs review.

**How I'll build it.** Planning asks me about each part in turn, as many questions as it takes to be clear on what I want, each with a recommendation and layouts for a phone and Windows. Then it's built all at once, in these parts:
1. **A group's first screen:** the summary, and what the first tab is.
2. **The master list of shared expenses:** a table on Windows, readable two-line rows on a phone; each one opens a plain page of its split.
3. **Who owes whom and everyone's standing.**
4. **The breakdown:** mine, a pair's and a person's, in steps.
5. **The tabs:** fewer, with names a first-time user gets (Home, Bills, Payments and Balances overlap today), and where payments waiting for me, history and the tools go.
6. **Every other tab and page:** choosing a group and its header, People, My Records, History, Manage Group, Lists, Tasks, Plan, Notes, the bill, payment, pair and person pages, the forms and the notices.
7. **The words:** a pass over the group's labels for someone who's never used the app, with glossary rows.

**Ground rules.** Display only: no money rule, command, table, stream or server change; DOMAIN_RULES Shared stays as it is (a breakdown explains `positions()` and `due()`, it never works out a figure of its own). Every figure exact, Hide amounts respected, "Not available yet" for an unfinished download. DESIGN_SYSTEM's Section screen standard and tokens; the glossary's meanings (Salapiya tracks, never pays or lends). Class, field, table and route names stay. Windows and Android share components; layouts may differ.

**Files** (expected). `lib/features/finance/presentation/shared_screen.dart` and most of `lib/shared/`: the header and chooser, every tab (`group_*_tab.dart`, `shared_*_tab.dart`), `shared_cards.dart`, `shared_pages.dart`, `shared_person_pages.dart`, `shared_record_page.dart`, the forms, and `shared_data.dart`, `shared_people_data.dart` and `group_tools.dart` for display derivations only; `lib/app/shell.dart` (the tab list); `lib/profile/connection_pages.dart` (dismissing a refused change).

**Tests.** `shared_dashboard_test`, `shared_b_dashboard_test`, `shared_form_test`, `shared_b_people_test`, `group_tools_test`, `consistency_sweep_test`, and a test for any new breakdown that its steps add up to the figure it explains.

**Manual checks.** A first-time look on a phone: the summary answers "what do I owe, what am I owed, what's my part" without scrolling; the master list shows who paid and each part; the breakdown adds up to the amount it explains; Windows; 200% text; Hide amounts; an unfinished first download; a group that only splits bills and one with tools.

**As built.** All of it on 25 November 2026, from 13 rounds of questions that day (decision log below, and DESIGN_SYSTEM's Groups sections). I asked for two things beyond display only, so they're rule R12 and one migration.
- **Tabs.** Home · Payments │ the tools │ History · My Records · Manage Group, with a short divider between the three groups and eyebrows (Expenses, Tools, Group) in Windows' sidebar tree. Bills and Balances aren't tabs any more: their content is on Home and the breakdown pages. People is part of Manage Group, which is last. Lists and Plan are one tab, Plans (Shopping when only Lists is on), and stay two tools. A tab name from before lands where its content went (`groupTabFor`), so links from the bell, the Overview and Money still open the right place.
- **Home, for every group.** A summary (overall, what I owe, what I'm owed, my part of what the group spent, my pairs, How this adds up, what needs me), then Shared expenses, the master list (a column per person on Windows, with a totals row), Everyone (Who owes whom | Each person), the tools card (Repeating bills is a row there, so Windows has its way in) and Charts. A phone's header is one row, and the to-confirm pill moved into the summary.
- **Breakdowns.** A pair is a three-line sum, then each step in words; a person's figure is the sum of their pairs, with paid and part folded; "How the group adds up" lists everyone, ends on ₱0.00, and holds Suggested payments and What these balances count. Every one only adds up `edges()`, `due()` and `positions()`; `shared_breakdown_test` holds each to the figure it explains.
- **Pages.** An expense's page leads with who paid and each part, then What this left (its own edges, paid since, still left). A payment's page says what it changes in words. The answer modals ask the real question ("Did you get ₱500.00 from Tala?"). My Records and the record page lead with one answer; History's filters are Expenses, Payments, People & group and Plans, tasks & polls.
- **Tools.** Plans opens on a choice of plans (a card each) and the lists outside a plan; a plan is its own page with Planned spending (was Lines), its lists and a table of everything in it. A target is optional. Lists have an add row like Groceries and clearer kinds with presets. Tasks has an add row and By who | By date, and says "Assigned to". Notes is a table that opens a dialog.
- **Polls & Questions (R12).** New tab in the tools group: polls (one or several choices, Show who voted, an optional closing date, re-vote after a meaning change) and questions (replies, Answered). A poll that needs my vote is in Needs you; started, closed, asked and answered are History rows.
- **Gaps from 12.** Repeating bills are on every group's Home and in the list's menu, on both platforms; a bill-only group shows its ready-to-add periods too. A refused group change gets Dismiss (and Dismiss all on Manage Group): it stays in `shared_intent`, never sends again, and this device stops listing and counting it (`sharedDismissed` in the profile's settings).
- **Server** (`20261125005300_p8_group_polls.sql`): `groupPlan.notes` with an empty value for existing plans; kinds `groupPoll` and `groupQuestion`; `polls` in `tools()` and `tool_in_use`; a wrapper around `salapiya_p8.apply` that checks votes, options and replies and writes the change rows. No table, stream or policy change.
- **Rule I kept on.** A tab's important actions are buttons, never text links (New list, Move a list here, Add a person, Confirm in a row).
- **Not done:** a Checklist list kind (recorded for later), live updates of the Needs you sheet while it's open, and notices for polls (the Notifications milestone).
- **Files:** new `lib/shared/group_polls_data.dart`, `group_polls_tab.dart`, `test/shared_breakdown_test.dart`, `test/group_polls_test.dart`, the migration; rewritten `group_home_tab.dart`, `group_lists_tab.dart` (Plans), `group_plan_tab.dart` (the plan's page), `group_tasks_tab.dart`, `group_notes_tab.dart`, `shared_bills_tab.dart` (the master list), `shared_balances_tab.dart` (Everyone), `shared_payments_tab.dart`; changed `shared_pages.dart`, `shared_person_pages.dart`, `shared_lifecycle_tab.dart`, `shared_people_tab.dart`, `shared_records_tab.dart`, `shared_record_page.dart`, `shared_header.dart`, `shared_chooser.dart`, `shared_cards.dart`, `shared_data.dart`, `shared_people_data.dart`, `shared_bill_form.dart`, `shared_payment_form.dart`, `group_tool_forms.dart`, `group_tools.dart`, `shared_hub.dart`, `shared_demo.dart`, `features/finance/presentation/shared_screen.dart`, `app/shell.dart`, `app/shell_navigation.dart`, `design_system/kit/tabs.dart`, `connected/connected_runtime.dart`, `local/local_runtime.dart`, `prototype/scenarios.dart`, `lists/list_kinds.dart`, `contracts/salapiya/p8_lists.json`. No class, field, table or route name changed; new route names `shared/plan` and `shared/group-sum`.

**Review 1: Home, Payments, Plans** (25 November 2026, from my look at the Windows demo and a phone; two rounds of questions). The other tabs come next.
- **Home (Windows).** Where you stand (8) beside Needs you (4), which shows four rows and then See all, opening the same sheet as a phone's Needs you line; with nothing needing me, Everyone takes that place, cut to four with "N more". Everyone otherwise moves under Shared expenses, beside the tools card. The summary no longer stretches to two stacked cards.
- **Shared expenses' table.** Each person's part first, then Total at the end after a hairline rule. Every person column has one width, so the spacing is even. Widths are measured on every row, not just the filtered ones, so All, I'm in, I paid and Paid by no longer move the columns (`AppTable.measure`, `equalMoney`, `ruleBefore`).
- **Payments.** Every answer in a row is a button: mine filled (Confirm, Confirm it myself), someone else's outlined (Confirm for Nico).
- **Red words.** Disputed, Refused and Late or Overdue show as pills in the error tone, like Delete, wherever a row said them in gray. Cancelled and Reversed stay gray.
- **Plans.** The whole plan card opens the plan. New plan is a card in the plans' grid; New list and Move a list here sit in Lists outside a plan's header. A segmented control goes under its card's title when the card is narrow, instead of floating over it. On a phone a card's own buttons run edge to edge.
- **Keepers (R13).** Who keeps the money is optional on a plan, with one or more people split Equal, Exact or Percentages. Log a contribution pays the keepers (one payment each, editable parts that must add up); the plan's page has a Who keeps the money card; Home's pair with a keeper says "Includes ₱… you gave Nico for Lola's birthday"; the pair page's step says it was given for the plan; Add as shared expense from a plan's list has a keeper as Paid by.
- **Not decided yet (R13).** A fourth choice for planned shares: the card lists what each person has recorded, with Decide shares for admins.
- **A list's page.** The quick add row has Priority where Unit was (a unit is set with details); Add with details opens with More details open. To buy is a table with ticks (rows on a phone), and a priority shows as a pill (High in red). Ticked items, or all of them, become one shared expense: named from the items, the estimates summed when each has a price, its plan filled in and shown in the form, and every item marked Bought with the bill's id. The button under each row is gone.
- **New list's presets** are one line on both platforms, scrolling sideways; on Windows with ‹ › at the ends and the mouse wheel (`ScrollRow`).
- **Server** (`20261125005400_p8_plan_keepers.sql`): `groupPlan.keepers` and `keeperMode`, existing plans getting none; `shareMode` takes `later`. Nothing else changes. Applied to the hosted project on 25 November (the dry run listed only it; inspect-health clean).
- **Demo.** Lola's birthday is kept by me and Nico, split evenly; a new plan, House repairs, has no target and shares not decided yet, kept by Nico. No money figure elsewhere changes.
- **Checked on the Pixel 9 only:** adding ticked items as one expense; the demo doesn't keep saved expenses.

**Review 2: fixes, Polls & Questions, Notes, attachments** (25 November 2026, from my second look; one round of questions).
- **Fixes.** The add row's Priority is as wide as the price, so its menu never wraps. On a plan's page every card button runs the card's width, and Set a target sits in the Progress card. Windows' sidebar tree drops the Expenses, Tools and Group headings for a hairline. Tasks keep one width for a late pill on every row, so the first row lines up.
- **Polls & Questions, like Discord.** Windows: an "Ask the group" card (type, then Poll or Question) over the threads, beside the open thread. A thread has its header and menu, the poll's options with a bar, the count, voters' initials and any picture, Vote as a full-width button, edits as small system lines, and for a question its replies as chat bubbles (mine on the right) with a reply box (Enter sends, Shift+Enter a new line, 📎 to attach). A phone: the card and threads; a thread opens as its own page. Polls have no replies in the data, so the reply box is a question's.
- **Notes, like Notion.** Windows: a card of pages (search, New page, Pinned, the rest by last edit) beside the open page. The page's title and text are edited in place and saved a second after typing stops; '# ', '- ' and '[ ] ' read as a heading, a bullet and a to-do I can tick; links are bookmark cards with Copy; attachments a gallery. Someone else's newer edit isn't written over: a notice offers theirs or mine. A phone: the card, then a page full screen.
- **Attachments (R14).** As in the rule above, through `group_files.dart` (`AttachmentStore`: the bucket when signed in, memory in the demo and tests).
- **Server** (`20261125005500_p8_group_files.sql`): the `files` format, the `files` fields, server-written change rows with the key, and, only where Storage exists, the `group-files` bucket (private, 5 MB, PNG and PDF) with read and add for the group's members and delete for whoever added a file; erasure takes the account off its group files. Applied to the hosted project on 25 November (the dry run listed only it; the bucket, its three policies and the five `files` fields checked; inspect-health clean).
- **Demo.** A note with blocks, a picture and a PDF; a poll option and a reply with pictures.
- **Known limits.** A file removed by someone who didn't add it keeps its bytes until a clean-up; there's no per-group storage limit yet; on a phone a thread's reply box sits at the end of the page, not pinned.

**Review 3: keepers, contributions, Tasks, Polls & Notes polish** (25 November 2026, my third look; one round of questions).
- **Who keeps the money** is a table: Keeper, Share (from the split: Equal's percent each, the saved percent, or the exact amount and its percent of the target), Received, Spent on the plan and Has now (never below ₱0.00; "₱2,600.00 of their own" when they spent more than they got), with a Together row. The caption names them: "You and Nico · split equally (50% each)". Full width on Windows; rows on a phone.
- **Log a contribution** asks **Who gets it?**: all the keepers by the plan's split, some of them (ticks, the split between them), or one of them. "Your part" reads right. Still one payment per keeper.
- **Tasks**: Priority (High, Medium, Low; R15) in the add row, the form and its own column; a **Status** column (Overdue in red, Due today, Due soon) that the header reserves too, so every column lines up.
- **Polls & Questions**: the reply box has no inner outline; its frame turns primary while typing. A poll's and an option's pictures are centred and larger. Ask the group keeps what I typed when I cancel. Each option has a red × once there are more than two.
- **Notes**: no inner outline on the title or text; Links, Pictures and Files each under a heading with a hairline; **Insert picture here** while writing puts `[file:<uuid>.png]` on its own line, which reads as the picture right there (centred, up to 480 wide, full size on a tap) and isn't shown again below.
- **Both tabs reach the window's bottom** on Windows (`FillDown`).
- **Server** (`20261125005600_p8_task_priority.sql`): `groupTasks.priority`, existing tasks Medium. Applied to the hosted project on 25 November (the dry run listed only it; inspect-health clean).

**Review 4: plan money, pictures in a note, last fixes** (25 November 2026, my fourth look; one round of questions).
- **Who keeps the money** adds Should hold (each keeper's part of the target by the keepers' split: ₱10,000 equally is ₱5,000 each) and Still to come (Should hold less Received, never below ₱0.00) to Received, Spent on the plan and Has now, with Together adding up to the target. Received counts a keeper's own contributions too.
- **Log my own contribution** (R16), for a keeper: an amount, a date and a note, on the plan (`groupPlanOwn`). It moves no balance; it counts in Received and in Planned shares' recorded. Mine are listed under the table to change or delete.
- **Spend from the plan**: from Progress, or Add selected / Add all on a plan's list. What, Amount, Paid by (a keeper), Date; no split step. It's one `bill` paid by that keeper, split by the planned shares (in proportion, to the centavo) or equally while they aren't decided, tagged to the plan; items are marked Bought.
- **Insert pictures here** picks several at once and puts each on its own line where the cursor was; picking no longer drops writing first.
- **Modals**: the scrollbar runs along the popup's edge (the body's side padding is inside the scroll view).
- **Reply pictures** are centred on a phone too.
- **Server** (`20261125005700_p8_plan_own.sql`): kind `groupPlanOwn` (a list per plan, items `amount`, `date`, `notes`) and a wrapper on `salapiya_p8.apply` (only an item's creator changes it; its list names a live plan of the group; an amount above zero). Applied to the hosted project on 25 November (the dry run listed only it; inspect-health clean).

**Review 5: how it's worked out, smaller buttons, the note toolbar** (25 November 2026, my fifth look; one round of questions).
- **How it's worked out**: an ⓘ in the header of every Groups card with a worked-out figure (Home's Where you stand, Shared expenses, Everyone and Shared over time; an expense's split and What this left; a payment's effect; a pair, a person and How the group adds up; a plan card, Progress, Planned shares, Who keeps the money, Planned spending, Everything in this plan and a list's This list; a poll's results; Tasks' This week; My Records' comparison). It opens the formula in words, the same with the card's numbers and the result, and **Why?** under each; **See every step** opens the breakdown page where there is one. Hidden amounts or incomplete records show the formulas without numbers. Display only: each card's lines come from the values it shows, so no rule changed.
- **Smaller buttons on a phone** across Groups (about 40 tall, touch targets still 48). Windows doesn't change.
- **The plan table's switch swipes** (To buy & spent | Every item), as the other filters do.
- **The note toolbar**: Heading, Bullet, To-do and Insert pictures here at the top of the text, pressed without ending writing; Insert works however many pictures the note already holds. A mark never goes in front of a picture's line, and a line keeps one mark. Leaving a note with unsaved text no longer touches the page after it's gone.
- **Server**: none.

**Review 6: alignment and the last visual fixes** (26 November 2026, my sixth look; no questions).
- **A list's page on a phone:** the add row uses the compact form scale, as Tasks' does, so the field lines up with + and Add with details. Ticked rows in To buy are tick rows (`CheckRow`), as Tasks and Groceries have: the estimate on the title's line, level with the chevron, and High or Low priority in the line under it.
- **"That's everything"** is two hairlines either side of the words, with no patch behind them, so a tinted card (My Records' comparison) shows none.
- **The ⓘ** no longer makes a card's header taller: the button is drawn over a slot the icon's width beside the title, out of the layout. Its touch area stays 48 wide.
- **Plans on a phone:** New plan comes first and is tinted, so it stands apart from the plans. Windows keeps it in the grid's next slot, tinted too.
- **Every filter on a card swipes:** Shared expenses (All, I'm in, I paid) and a person's Where everyone stands (Confirmed, If confirmed) in Groups; and outside Groups, the Overview's Due and overdue (period) and Spending this month (chart), Money's Accounts (Active, Archived) and balance charts (period), Reports' Spending over time (chart), and Import's Check rows. On a chart, the chart's own drag still wins (`NoTabSwipe`), so the swipe works on the rest of the card. A form's switches (a what-if's direction, Profile's theme and text size, a backup's secret) and a page's period aren't filters over a card's content, so they don't.
- **Recorded for later:** S13, the ⓘ across the whole app, as its own milestone.
- **Second look the same day** (one question):
  - **Amounts in two-line rows** sit in their own column, centred on the row beside the chevron, everywhere (Groups, Money, Debts, Life). The details wrap in their column and never run under the amount; a group's expense puts its date on one line and who paid and my part on the next. This replaces the 24 November pick of the amount on the title's line.
  - **The ⓘ** stands `Space.sm` from its title, and no longer uses a layer follower, which made its tooltip throw on Windows (the red flash on hover).
  - **Totals under rows** (What this left, a person's standing) are inset as the rows are, so their amounts line up.
- **Server**: none.

### 13. A fuller Overview on Windows

**Builds and why now.** The Overview as the one wide dashboard for everything 0.8 has (audit §5). After Groups as a shared space, so it's built once over groceries, meals, group plans and group tasks. It replaces 3.8's "Overview: no new tab" on Windows, and takes over the Overview stage that Groups as a shared space had.

**Stages.**
- **Summary's fourth row:** Today (tasks due, events, cook days, my group tasks), Groups (payments to confirm, each plan's progress, my open tasks) and At home (the next grocery trip, today's food against my target). A card shows only for something I chose in What to show. A place to stop.
- **The Life tab:** the Calendar's tiles, This week as a seven-day strip, Tasks to do, Groceries, Meals this week, Learning and books, Career's next steps, Coming reminders.
- **The Groups tab:** a card per group (where I stand, to confirm, its plan's bar), Needs you, Plan progress, Group tasks and lists. It needs a way to read groups without the repository writing as it opens, in `SharedHub`, not in the rules. Group and personal money are never added together.
- **The demo sample** grows to fill them, replayed through the rules as the rest is.

**Files.** `lib/app/overview_dashboard.dart`, `overview_cards.dart`, `overview_data.dart`, `overview_demo.dart`, `lib/shared/shared_hub.dart`, the kit where a card moves into it.

**Local data.** None. **Server.** None.

**Rules written.** DESIGN_SYSTEM: Overview dashboard and §8 (the dashboard data inventory).

**Tests.** `overview_dashboard_test`, the demo sample test, `consistency_sweep_test`.

**Manual checks.**
- Windows at 1440, 1200 and 720: every row's cards share a height; nothing empty beside a taller card.
- Untick Groceries and Meals: At home doesn't show and the row closes up.
- The Groups tab's standing matches each group's own page; nothing adds group and personal money together.
- Light, dark, high contrast; 200% text; Hide amounts; an unfinished first download.

**Risks.** The dashboard turning into the overload the audit is about. New cards go on the fourth row or the new tabs, never above Due and overdue, and only for what I chose.

**As built** (26 November 2026, from one round of questions: the three layouts and how groups are read, all the recommended picks).
- **First, the leftovers from 12.5.**
  - **The Pixel 9** is back on the connected build (`--dart-define-from-file=build/p2-public-defines.json`, installed with `-r`); my profile opens on Money as before.
  - **shell_parity's `AbortException`.** The read that was cut off was Groceries': `LocalGroceries` reloads with `unawaited(load())` whenever its watch fires, and the session only stopped it after `LocalRuntime.close()` had closed the database. A load that started while the profile closed had its `getAll()` aborted, and nobody awaited that future. The cause was in the app, so the fix is too: Groceries, Meals and group tasks each get `close()` (stop the watch, let a running load finish), and `LocalSession.closeSources()` runs before the database closes, in `close()` and in local removal. The real build group passes, three runs in a row.
  - **The P3 hang.** It wasn't the fixture's store open: with marks through the journey, every open finished in about a second, and the hang was always at the step that seeds a refused bill. That step wrote to the store inside `runAsync` while the app, which runs on the test's fake clock, still had database work in flight (the sync's reconcile was stuck partway). That work only moves while the fake clock is pumped, and `runAsync` doesn't pump it, so the write waited for ever. The test now keeps pumping while those writes run, as it already did for its reads. The cause was in the test, not the app. The four journeys pass in one run, eight runs in a row.
- **Summary's fourth row:** Today, Groups and At home, 4 columns each; two shown take 6 + 6, one the row; a medium window puts two side by side and the third under them. It replaces Next up in Life and the Groups card that listed what needed me.
  - **Today:** what's on today and what's late in Life (tasks, events, cook days, my group tasks), without money dues, which Due and overdue already lists.
  - **Groups:** payments to confirm, each open plan's bar (two, then "N more plans"), how many group tasks are mine; "See your groups" opens the Groups tab. Counts and each plan's own figures only.
  - **At home:** the next grocery trip with what's in the cart and its estimate, and Food today against my target with a bar.
- **The Life tab** (the audit's layout): the Calendar's own four tiles; This week (see Review 1); Tasks to do; Groceries, Meals this week, Learning and books; Career's next steps beside Coming reminders.
- **The Groups tab** (the audit's layout): Your groups (each group's standing in its Home's words, what's to confirm, its first plan's bar) beside Needs you (every group's Home list, through the same `groupNeeds` Home now uses); Plan progress (spent, target, recorded) beside Group tasks and lists (my open tasks, open lists, shopping lists).
- **Tabs show by What to show:** Life when a Life tab is on or holds records; Groups when Bills shared with others is on and the shell has my groups. A tab that's no longer shown falls back to Summary.
- **Reading groups.** The plan expected a read-only way into groups because the repository writes as it opens. In the code, the shell already opens `SharedHub` at start, since History reads it, and the connected sync reconciles too. So the Overview reads that open hub through `SharedHub.overview()`, which only reads `source()` and each group's tools: no second open, no new write, and the same figures as each group's page. No group's money is added to another's or to personal money.
- **Demo.** The meal prep sample cooks on Wednesday as well as the Sunday before, so a cook day falls inside the week. Everything else the new cards need was already in the sample. Groceries and Meals stay off in the demo until they're turned on in What to show, as everywhere else.
- **Tests fixed on the way:** `overview_interactions_test` ran on a 412-wide Android screen, which has had no Overview since R11, so both its widget tests failed on HEAD; they run on Windows now, coming back to the Overview through the sidebar, as a link moves to its section there. `life_dashboard_test`'s Next up case now checks Today.
- **Not done:** the ⓘ on the new cards (14.5).
- **Review 1** (26 November 2026, my first look at the Windows demo; one question).
  - **This week** was seven gray boxes of bare titles, cut at three with "+N more", and half the card stood empty beside Tasks to do. It's now a day picker: seven chips, Monday to Sunday, with the date and how many items (the chosen day tinted, today's weekday in the accent), and under them the chosen day's items as Life's own rows, with the kind's icon, the time or Due and a red pill when late. It opens on today; six rows, then "N more on the Calendar"; Open in Calendar beside the day's heading. Picked over an agenda by day and over lighter columns.
  - **Summary's Groups card** gets a "changes to check" line, only when there are some: refused or restored group changes and linked records that changed, which the old card listed. Payments and changes waiting for others stay in the bell, since there's nothing for me to do with them.
- **Files:** new `lib/app/overview_home.dart`, `overview_life.dart`, `overview_groups.dart`, `lib/shared/group_glance.dart`; changed `overview_dashboard.dart`, `overview_demo.dart`, `overview_cards.dart` and `life/life_cards.dart` (the two old cards' rows, now unused, removed), `overview.dart`, `shell.dart`, `shared_hub.dart`, `group_home_tab.dart` (`readyBills`, `groupNeeds`), `life/calendar_tab.dart` (the tiles' `onToday`), `life/groceries_source.dart`, `life/meals_source.dart`, `shared/group_tools.dart` and `local/local_runtime.dart` (closing), and the tests named above.
- **Review 2** (26 November 2026, my second look; two questions). Due and overdue only showed this week and this month, and to see the next months' dues I went to Life's Calendar. Now, on This month, ‹ › step up to twelve months ahead, with Go to the current month. A month ahead lists everything due in it with Overdue still on top. Recurring dates not added yet show as Expected at their planned amount, outside the total, with a line saying what they'd add, so a month ahead doesn't look lighter than it will be. It's the same card in Debts › Schedule, where Debts only leaves Expected out and Open as a page shows the month on show. Planning's Coming up and the card read Expected through one helper, `expectedOccurrences`. Files: `overview_data.dart`, `overview_cards.dart`, `overview_dashboard.dart`, `finance/debt_screen.dart`, `finance/planning_data.dart`.
- **Review 3** (26 November 2026, on the Pixel 9). "Back to this month" read as if it meant the month on show, so the link says Go to the current month. On a phone, a swipe on the month's calendar now changes the month; a swipe anywhere else on the card still changes This week and This month.
- **Review 4** (26 November 2026, on the Pixel 9; one question). "Go to the current month" wrapped under the arrows in long months, so it's a small Today button at the end of the month's row (it still says "Go to the current month" to a screen reader). Not from this milestone: Money's Needs you row on a phone had two chevrons, its own and one passed in; the extra one is gone.
- **Review 5** (26 November 2026). Today sat mid-row on Windows and "December 2026" wrapped on a phone: the month and the space before Today split the spare room evenly. The arrows and month now take all the room Today leaves, and the row measures itself, shortening to "Dec 2026" and then to an icon-only Today before the month would wrap.
- **Server:** none. **Local data:** none.

### 14. One-payment debts and faster logging

**Changed by the frontend audit (15 November 2026).** One more stage, **One-step expense and income:** with nothing to warn about, Log expense and Log income show their review as one line above a button named for the action; anything with a consequence keeps the Review step. Whether to do it is still mine to pick when this starts (audit §9). The form starts on the category I used last, not the first in the list. Log again goes on History's rows and each Recent card. Add a debt asks "One payment or several?" first, in those words.

**Builds and why now.** Small, independent wins that need the grouped + sheet (2) and, for the Groceries shortcut, Groceries (9).

**Stages.**
- **One-payment debts:** `once` in `debt_rules.dart` and the cadence wrapper, and the schedule form's "How do you pay it back?".
- **Log again (S1):** a ⋯ action on Activity rows and Recent activity.
- **Logging suggestions (S2):** the title chip in the expense and income forms.
- **Quick split (S4):** a sheet with More choices.
- **Launcher shortcuts (S9):** Android `shortcuts.xml` and the `MainActivity` channel. Windows jump list tasks only if the runner can hand the action to the open window with a small change; otherwise noted and dropped.

**Files.**
- `lib/finance/debt_rules.dart`, `debt_screen.dart` (the schedule form).
- `money_editor.dart`, `money_details.dart`, `financial_editor.dart`.
- `lib/shared/shared_bill_form.dart` and a new quick split sheet.
- `android/app/src/main/res/xml/shortcuts.xml`, `MainActivity.kt`, `windows/runner/` (if done).
- A new migration and cases in `debt-schedule-cadence.test.mjs`.

**Local data.** None. **Server.** The cadence wrapper accepts `once`.

**Rules written.** R6 into DOMAIN_RULES "Debt payment scheduling and urgency".

**Tests.**
- `debt_schedule_test.dart`, `debt_payment_form_test.dart`, `money_form_test.dart` (Log again, suggestions), `shared_form_test.dart` (quick split).
- `node --test debt-schedule-cadence.test.mjs`.

**Manual checks.**
- A friend's loan paid back in one go: the form asks only the date and amount, and the debt page says "One payment on ‹date›".
- Log again on yesterday's fare: today's date, same amount, saved through review.
- Type a title used before: the chip suggests and fills only on a tap.
- Quick split from the + sheet in two taps.
- Android: long-press the icon, then Log expense, Groceries and Add task. With the app lock (later, 17) it unlocks first.
- Mine: apply the migration.

**Risks.** The Windows jump list needs single-instance hand-off in the runner, which is why it's optional.

**As built** (26 November 2026, from two rounds of questions: the five layouts, one-step logging and the jump list, all the recommended picks).
- **What the code said differently.**
  - The schedule form is `FinanceEditor` in `lib/finance/finance_screen.dart`, which Add a debt and Log a new loan share; `debt_screen.dart` only needed Update amounts.
  - One payment's amount is said, not asked. The payments add up to the debt exactly, so the only payment is the whole debt.
  - Update amounts set `splitMode: varied` on any schedule with a frequency; it leaves `once` alone now.
  - The cadence check is now named `plan_budget_series_base` (the budget series migration renamed it), so the migration replaces it in place.
  - Split a bill was in 3.7's table but never in the +.
  - The category to start on lives in `LocalFinancialController.defaults`.
  - The runner was already single-instance: app_links' `SendAppLinkToInstance()` hands a second launch's argument to the open window. So the jump list only had to register its tasks.
- **One-payment debts (R6).** `once` in `debt_rules.dart`: one row, no interval, split or amount; `debtOccurrence` has only the anchor. A new schedule asks "One payment or several?" first, a segmented choice (One payment · Several, and Not now in Add a debt and Log a new loan). One payment asks "When is it due?" and says "One payment of ₱5,000.00: the whole debt." A debt's row, Payoff and About read "One payment on Thu, 3 Dec"; History says "Set one payment"; Due and overdue lists it like any due. A draft or prefilled form from before answers the question from its frequency. Server: `20261126005800_p8_debt_once.sql` (no data touched). Two rule messages changed, waiting for my approval: "Choose one payment, weekly, monthly, yearly or custom." and "A one-time payment has exactly one date."
- **Log again (S1).** A ⋯ at the end of each expense, card purchase, income and transfer row in Money › Activity, Money's Recent, History and the Windows Overview's Recent, with Log again and Open; other rows keep the space so amounts line up (kit `RowMenu`, `RowWithMenu`, `AppTable.actionSlot`). Log again is in a record page's More menu too. The form opens filled in from the latest version, dated today, under "Filled in from ‹date›. The date is today.", always through Review, and keeps no draft, so an unsent Log expense draft stays.
- **Suggestions (S2) and the last category (F34).** One chip under "What was it for?" from two typed letters, for the newest title that starts with them: "Jeepney fare · Transport · Bank". A tap fills the title, category and account (or card), never the amount. New expenses and income start on the category used last.
- **Quick split (S4).** Split a bill in the + (Groups first, the Windows Overview, and Money's Log on a phone while groups are on). A sheet on a phone, a dialog on Windows: How much?, What for?, Who paid?, then "Trip · 3 people · ₱33.33 or ₱33.34 each" with Change, More choices and Review. It's an equal split in my default group, else the open or only one, with the same form, rules, Review and `bill` command as Add shared expense, and no draft. More choices opens Add shared expense with the answers kept.
- **Launcher shortcuts (S9).**
  - Android: `shortcuts.xml` with Log expense, Groceries and Add task (adaptive icons in the brand violet), and `MainActivity`'s `salapiya/launch` channel. It never replays from Recents or a recreated activity.
  - Windows: `windows/runner/jump_list.cpp` registers the same three tasks (`salapiya-action:‹name›`) under the app ID the Start shortcut uses, which the runner now sets before the window opens.
  - `lib/app/launch_actions.dart` waits for a profile's shell, which then does what the + does. Groceries uses the shell's `openGroceries`, kept for this since Groceries.
- **One-step expense and income (F33).** A plain expense from cash, a bank or a wallet (no card, no split), or plain income, saves from its details. The review is one line, "₱250.00 from Cash wallet · Food & drink · today", above "Log expense", and the caption is "* Required". Below zero (once the rules ask), a change that needs the latest records, transfers, corrections, reversals and Log again keep the Review step. `localConfirm` in the journey tests takes a one-step save too.
- **Tests:** debt-schedule-cadence (PGlite) 1/1, debt_schedule 14/14, debt_payment_form 28/28, money_form 43/43, shared_form 84/84, history_page 21/21, rule_messages 19/19, consistency_sweep 14/14. Analyze clean on every changed Dart file. The Windows demo and the Android debug build compile the runner and the shortcuts.
- **Review 1** (26 November 2026, my look on Windows). Your debts' status pill looked top-aligned on the name's line; it now sits beside the name and lender, centred on both lines, and under them when both don't fit. The Windows review build is the real one from now on: the demo opens its own older debt and Money forms.
- **Server:** `20261126005800_p8_debt_once.sql`, applied to the hosted project on 26 November 2026 (dry run listed only it; `inspect-health` clean). **Local data:** none.

### 14.5 How it's worked out, everywhere

**Builds and why now.** S13: the ⓘ from Simpler groups' review 5 on every card in the app that works a figure out, not only the group ones. It comes after 13, so the Overview's new rows and tabs get it as they're built, and after 14, which changes debt schedules and logging. It comes before Updates, Profile picture, App lock and Notifications, which add no worked-out figures. The kit is done and tested in Groups, so this is mostly writing each card's lines and their Why?.

**Stages.**
- **Money:** Accounts (net worth and each account's share), Activity's figures (spent, earned, net for the period), the balance and spending charts, budgets (spent of the budget, what's left, the pace), and a record page's split where it has one.
- **Debts:** each debt's balance (principal, interest, payments), what's due and when, payoff and the summary's totals; See every step opens a debt's schedule.
- **Cards and Planning:** a card's statement balance, minimum due and available limit; Planning's forecast (what comes in, what goes out, what's left by the date) and its what-ifs.
- **Reports:** each total and chart (spending over time, by category, against the earlier period).
- **Life:** Groceries' trip estimate and price memory, Meals' calories and nutrients for a dish, a day and the week against my target, and any progress figure.
- **Overview:** every summary tile and card (a `KpiTile`'s ⓘ becomes the same popup where its figure is worked out; a plain footnote stays a footnote).
- A place to stop after each stage: every card that's done explains itself, and the rest look as before.

**Rules.**
- Each card builds its lines from the values it already shows, in one file per area (`finance/money_formulas.dart`, `finance/debt_formulas.dart`, `finance/planning_formulas.dart`, `life/life_formulas.dart`, `app/overview_formulas.dart`), the way `shared/group_formulas.dart` does. Nothing is worked out a second way and no rule changes.
- Hidden amounts or incomplete records show the formulas with no numbers. See every step opens a breakdown page only where one already exists; this milestone adds no pages.
- Why? is a short sentence in my voice, using the glossary: Salapiya tracks money activity, it never pays or lends.
- A card with nothing worked out (a list, a single stored value) gets no ⓘ.

**Files.**
- The `*_formulas.dart` files above.
- The cards that pass `info:`: `lib/finance/money_cards.dart`, `money_dashboard.dart`, `debt_cards.dart`, `debt_screen.dart`, `card_cards.dart`, `card_pages.dart`, `planning_cards.dart`, `forecast_page.dart`, `report_tab.dart`, `lib/life/life_cards.dart`, `groceries_tab.dart`, `meals_tab.dart`, `progress_tab.dart`, `lib/app/overview_cards.dart`.
- The kit only if a card needs something `OverviewCard(info:)` and `KpiTile` don't have.

**Local data.** None. **Server.** None.

**Rules written.** DESIGN_SYSTEM §5 (How it's worked out, now app-wide) and each section's part of §2 where its cards gain an ⓘ; §7 if a new word is needed.

**Tests.**
- A formulas test per area, as `group_formulas_test.dart`: each card's lines end on the figure the card shows, and hidden and incomplete records carry no amounts.
- The dashboards' tests for the ⓘ opening its popup: `money_dashboard_test`, `money_b_dashboard_test`, `debts_dashboard_test`, `overview_dashboard_test`, `life_dashboard_test`, `career_dashboard_test`, `progress_dashboard_test`, `report_data_test`, `consistency_sweep_test`.

**Manual checks.**
- An ⓘ on a card in each section: the numbers match the card, Why? opens, See every step goes to the page where there is one.
- Hide amounts: formulas with no numbers. An unfinished first download: "not available yet".
- Windows hover and click on an ⓘ: the tooltip, no error. A phone: the header no taller than without it.
- Light, dark, high contrast; 200% text.

**Risks.** Some figures are worked out deep in the rules (a debt's interest, the forecast). Their lines must come from the same results the card shows, never a second calculation, or the popup and the card could disagree.

**As built** (26 November 2026, from one round of questions: the tile's ⓘ beside its label, the footnote in the first line, and no ⓘ on About this debt, all the recommended picks).
- **What the code said differently.**
  - No interest is worked out anywhere. `DebtProgress` has no interest or principal-paid figure; a debt's balance is its ledger through today, and Payoff's last scheduled payment is a schedule date ("Not a payoff date"). So a debt's lines explain its balance and its schedule, and nothing about interest.
  - About this debt's principal range comes from `debtPrincipalRange`, which keeps only its result. It gets no ⓘ (my pick), and `debt_rules.dart` didn't change.
  - Budgets have no pace, a card's minimum due is the statement's own figure, the what-ifs show no separate total on their own card, price memory is a stored price, and Life's progress tiles are counts of stored records. None of them gets an ⓘ.
  - Money's record page has no split. A balance check's Difference is its one worked-out figure (actual − balance in Salapiya).
  - Reports and Cards had no file named in the plan; they're Money's tabs, so their lines are in `money_formulas.dart`.
  - The Overview's Budgets card wasn't given Hide amounts or an unfinished download, so its gauge showed with amounts hidden. It gets both now.
  - Due and overdue read Hide amounts by checking for a peso sign; it takes `hidden` now, for its popup.
  - The Overview's Available money and What you owe come from different sums than Money's and Debts' (the session's total, the month-end series), so their tiles don't add parts up; See every step goes to Money and Debts, whose cards hold each part.
- **The kit.** `InfoBeside` is the ⓘ beside a title, out of its line's height; `OverviewCard(info:)` uses it now, and `KpiTile(formulas:)` is new. A tile measures its label as if it had the ⓘ, so a set keeps one label height. See every step closes the popup with `pop()`: with `maybePop()`, a page opened through `openDemoPage` saw the popup still current and didn't open, which Groups' pages never hit.
- **Shared words.** `shared/formula_words.dart` holds `sumWords` (moved from Groups' file, unchanged), `signedWords` and `changeFormula`. A tile's change line ends on the tile's own percent ("up 7.1%"), from the same `changeBasisPoints`.
- **Money.** Available money, Money in, Money out and Due this week; Where your money is; Balance over time; Activity's list; an account's Balance and Statement; a balance check. On a phone Available money's footnote is its first line, and its old footnote ⓘ is gone.
- **Debts.** What you owe (its footnote the same way on a phone), Overdue, Next payment, Due this month, Due and overdue, Upcoming by month, Paid over time, Payments to break down, and a debt's Payoff, including one payment.
- **Cards and Planning.** The Cards tiles, Your cards, Card debt over time, a card's What you owe, a statement's two cards and an installment plan's Payments; Planning's tiles, Budgets, Savings goals, Cash forecast and Your cash ahead. The forecast's last day is written as today + in − out only when that's exactly how its days add up; otherwise the line says it in words.
- **Reports.** The four tiles, Where it went, By category, Spending over time and Debts and cards. See every step from a tile or By category opens the report page.
- **Life.** Groceries' This trip and Next trip (the estimate, what's in the cart, one item as the example); Meals' What I ate today, a day's page, This week, the week's Average, a recipe's Ingredients and What to cook. Calories aren't hidden with amounts.
- **Overview.** The four tiles, Due and overdue, Debt payoff, Spending by category, Spending this month, What you owe over time, Budgets, Summary's Groups and At home, and the tabs' Your groups, Plan progress, Groceries and Meals this week. Your groups' lines are each group's standing as its Home says it, never added to another group's or mine.
- **Tests:** money_formulas 10/10, debt_formulas 7/7, planning_formulas 4/4, life_formulas 4/4, overview_formulas 4/4; consistency_sweep, design_system_kit and group_formulas 78/78 in one run; money_dashboard, debts_dashboard, life_dashboard, career_dashboard, progress_dashboard and money_formulas 193/193 in one run; money_b_dashboard 63/63; overview_dashboard 53/53; report_data 32/32; Groups' two ⓘ tests in group_tools_test. Analyze clean on every changed file. Two phone tests that looked for the footnote ⓘ now look for the formula ⓘ.
- **Server:** none. **Local data:** none.

### 15. Updates

**Changed by the frontend audit (15 November 2026).** On Windows an update that's ready also shows as a notice under the Overview's tabs. Nothing is added to Android's sections.

**Builds and why now.** The whole updater, checking then installing, early enough to be tested twice against a real pre-release before 0.8 ships with it. Settings and the bell (1) are where it shows.

**Stages.**
- **Manifest and check:**
  - the manifest format, `scripts/salapiya/sign-release.mjs` (Node's Ed25519), and the public key in `lib/app/`;
  - `lib/app/updates.dart`, with a daily check online only, ETag, the signature check, version comparison, ignoring anything not newer, and a debug-only override that points at a test URL.
- **Showing it:**
  - the bell row and the Help › About card;
  - What's new as plain text;
  - Check for updates in Help;
  - Check for updates automatically in Settings › Notifications;
  - the release conventions go into OPERATIONS_AND_RELEASE.
- **Installing on Android:**
  - the download to the private cache, then the hash and size check;
  - `REQUEST_INSTALL_PACKAGES` and the "Install unknown apps" explanation;
  - the hand-off through the existing `FileProvider` (a new `MainActivity.kt` method);
  - picking the arm64 APK on arm64 phones.
- **Installing on Windows:**
  - the download to `%LOCALAPPDATA%\Salapiya\updates` and the check;
  - Install and restart: finish writes, close the database, run setup silently with `/RELAUNCH`, then quit;
  - the `.iss` `[Run]` entry for `/RELAUNCH`.
- **Before installing and the release build:**
  - the backup suggestion and the waiting-changes note;
  - an arm64 APK at the same versionCode, through `--target-platform android-arm64`;
  - `scripts/salapiya/test-windows-installer.ps1` expects the current version (the open item from 0.7.0).

**Files.**
- New `lib/app/updates.dart` and `scripts/salapiya/sign-release.mjs`.
- `lib/profile/help_tab.dart`, `help_data.dart`, `lib/app/shell_tools.dart`, the Settings Notifications tab, `release_identity.dart`.
- `MainActivity.kt`, `AndroidManifest.xml`.
- `apps/salapiya/windows/packaging/salapiya.iss`, `scripts/salapiya/package-windows.ps1`, `test-windows-installer.ps1`.
- OPERATIONS_AND_RELEASE (release conventions, the key-loss runbook, Windows and Android update steps).

**Local data.** The last check time and ETag in `life_device` (device-only, not in backups). Downloads are deleted after.

**Server.** None.

**Rules written.** R7 into OPERATIONS_AND_RELEASE §16 and accepted limitations.

**Tests.**
- New `update_check_test.dart`, with fixtures and no network:
  - a good signature passes;
  - a tampered manifest, a wrong key or a missing asset fails;
  - older or equal versions aren't offered;
  - 304 and rate-limit handling;
  - offline means no check;
  - a failed download cleans up;
  - a hash mismatch never hands off;
  - the right asset is picked per platform and ABI.
- `test-windows-installer.ps1` on a staging installer: a silent update over the installed version, relaunch, and a downgrade refused.

**Manual checks.**
- **Mine before the session:** generate the key pair and store the private key.
- **Check:** sign a test manifest and serve it through the debug override. Windows and Android both show the bell row and the About card. A tampered file shows nothing. With the setting off, no request goes out (checked with the network log).
- **Test builds.** Two builds of this branch, 0.7.80+10 and 0.7.81+11, with the debug override pointing at a pre-release that holds the second. They're installed only on the Android emulator and a spare Windows user account, never over my real installs. Their build numbers sit below 0.8.0's (20), so my real devices are never blocked.
- **Windows:** from the first test build to the second, the app closes, updates and reopens on the same profile with records intact.
- **Android emulator:** the permission prompt, then Android's install screen; afterwards the profile and data are intact.
- **Interrupted download:** airplane mode mid-way, and nothing changes.
- **Mine:** delete the pre-release afterwards.

**Risks.**
- A silent Windows update while sync is mid-write. The app closes the database before starting setup, and setup's `CloseApplications` stays as a backstop.
- **A good place to stop:** after the check is shown. If installing isn't solid by the end, it waits for 0.9 and 0.8 ships with the check only. That's a decision for the log if it happens.

**As built** (26 November 2026, from one round of questions, all the recommended picks: the bell row in Needs you, counted; the status inside About; Check for updates as About's button; an Updates card last on Notifications; the Overview notice with Not now; one before-install modal; a three-step permission sheet; I sign and upload the test pre-release myself).
- **The key.** Made on 26 November with `new-update-key.mjs` in a local console (fingerprint `3b91b729…2f8b7b`). The passphrase prompt shows a `*` per character, as I asked after my first try. The private key and passphrase never reached the repository or the chat; only the public key went into `lib/app/update_key.dart`. Where it lives, the backup and the key-loss runbook are in OPERATIONS_AND_RELEASE.
- **What the code said differently.**
  - The test feed is a define, `SALAPIYA_UPDATE_FEED`, not debug-only: the Windows test builds have to be release builds, because the installer packs `runner/Release`. A build that doesn't name it never has the branch; About names the feed when it's set; `package-windows.ps1` refuses a build that reads a test feed without `-Test`, and `sign-android-interactive.ps1` refuses a defines file that names one.
  - Test versions come from `SALAPIYA_VERSION_OVERRIDE`, so pubspec stays 0.7.0+9. `release_identity.dart` reads it with the same literal as its default, so `verify-release-source.py` still passes.
  - There's no offline signal without a new package. A connected profile skips the automatic check while sync is waiting for a connection; otherwise a failed connection counts as offline: nothing saved, tried again at the next open or return.
  - `life_device` is per profile, so the switch, the last check and Not now are per profile on a device.
  - The plan said "finish writes, close the database, run setup, quit". It finishes writes, starts setup, then closes the database and quits, so a setup that can't start leaves the app as it was. Setup takes a few seconds to reach its file step, and `CloseApplications` is still the backstop.
  - No `LocalStore` methods: `DeviceUpdateStore` in `lib/app/update_controller.dart` reads and writes `update:` keys only.
  - "How do updates work?" went into Help's Sync topic, not a seventh topic card.
  - Save a backup first opens Settings › Backup & Recovery, whose main button is Save a backup, rather than the save page itself.
- **Files.** `lib/app/updates.dart` (manifest, signature, asset pick, checker), `update_install.dart` (download with size and hash checks, cleanup, the Android channel, Windows setup), `update_controller.dart` (controller, `UpdateScope`, `DeviceUpdateStore`), `update_views.dart` (About's status, What's new, the Updates card, the Overview notice, the before-install and permission sheets), `update_key.dart`; the shell, Help, Settings and the Overview wired to them. `MainActivity.kt` (`salapiya/update`: canInstall, openInstallSettings, install, only from the updates cache), `AndroidManifest.xml` (`REQUEST_INSTALL_PACKAGES`), `opened_file_paths.xml` (`salapiya-updates/`). `salapiya.iss` (`[Run]` with `ShouldRelaunch`, a `-TEST` output name), `package-windows.ps1` (`-Test -TestVersion -TestBuild`), `test-windows-installer.ps1` (versions as parameters, `-CheckRelaunch`), `sign-android-interactive.ps1` (the arm64 APK at the same versionCode). Scripts: `new-update-key.mjs`, `sign-release.mjs`, `secret-prompt.mjs`, `update-key.mjs`.
- **The shell** makes the updater only for a real profile on Android or Windows, never for the demo and never under `flutter test`. It reads what's saved first (no request), clears old downloads, then checks if a day has passed, and again when the app comes back.
- **Tests:** update_check 24/24 (signature, Node-signed fixture, tampering, wrong key, missing and mis-sized files, other app and tag, older and equal builds, 304, a manifest that failed to download fetched again rather than taken from a 304, rate limits, offline, the setting off, the daily limit, assets per platform and ABI, downloads that match, mismatch, run long, are cut off or cancelled, and cleanup); update_views 7/7; consistency_sweep, profile_tabs and overview_dashboard 124/124 in one run; shell_parity 36 passed, 1 failed: Money's + sheet now lists Split a bill (milestone 14), which that test's list doesn't have; this milestone doesn't touch the + sheet. Analyze clean on every changed Dart file. The installer test runs in the spare account (it refuses this one, where 0.7.0 is installed).
- **Server:** none. **Local data:** three `life_device` keys (DATABASE).

### 16. Profile picture

**Changed by the frontend audit (15 November 2026).** The chooser is twelve pictures and a colour, not a 96-cell grid.

**Builds and why now.** Needs Settings › Profile (1) and, for sharing, `p8_avatar` (3). It's independent of the big features, so it fits here.

**Stages.**
- **Built-in pictures:** the twelve icons in eight token colours, with a high-contrast outline.
- **Photo:**
  - the photo picker with header-size checks;
  - `ImageCropper`, a new kit component with drag and zoom and a gallery entry;
  - a 256 × 256 PNG.
- **Storage:** schema 9 adds `profile_picture`; the built-in choice goes in preferences; the backup section.
- **Showing it:** the profile card, rail, Android profile button and Settings.
- **Groups:** Show my picture in my groups, through `p8_avatar`, showing on People, payer chips and History for members who share.

**Files.**
- `lib/profile/profile_tab.dart`, new `lib/profile/picture_*.dart`.
- `lib/design_system/kit/image_cropper.dart`, `lib/app/shell_navigation.dart` (`ProfileInitial`).
- `lib/local/local_store.dart`, `local_profiles.dart`.
- `lib/shared/shared_people_tab.dart`, `shared_cards.dart`.

**Local data.** Schema 9: `profile_picture`.

**Server.** None new (`p8_avatar` from 3).

**Rules written.** DESIGN_SYSTEM Profile and settings (the picture, with its limits and privacy).

**Tests.** New `profile_picture_test.dart`:
- type, size and dimension limits;
- crop output size;
- a backup round trip;
- sharing on then off removing the server copy (through a fake store).

Plus `design_system_kit_test.dart` (cropper keyboard and touch) and `profile_tabs_test.dart`.

**Manual checks.**
- Windows: pick a 12 MP photo (refused if over 10 MB), crop it, and see it in the sidebar.
- Android: pick a built-in picture in dark mode and in high contrast.
- Turn on sharing: the other account sees it in People. Turn it off: it's gone there after sync.
- Backup and restore keep the picture.

**Risks.** Decoding a huge image can use a lot of memory. The size is checked from the header first, and decoding uses a target size.

**As built** (26 November 2026, from one round of questions, all the recommended picks: one chooser modal with a preview and Initial · Built-in · Photo; the grid, then the colours; the crop step with small previews; This profile with the picture beside the name; the phone's profile sheet picture opening the chooser; members' pictures on People and History).
- **What the code said differently.**
  - The picture is chosen on Profile › This profile, not "Settings › Profile › Picture": Profile and Settings are two pages since milestone 1, and This profile is on Profile.
  - Six colours, not eight: the six `chartSeries` tokens, so no new colour tokens. Colours are 0–5 in the id.
  - Material has no cat or dog. The twelve: paw, leaf, flower, sun, moon, star, coffee, book, music, bicycle, house, heart.
  - There are no payer chips: Who paid is a radio list or a dropdown, which has no picture. Members' pictures show on Manage Group's Everyone in this group and on group History, and nowhere else.
  - `p8_avatar` needed no migration. The server half (`apply_avatar`, the table, RLS, the stream, account deletion) was built and deployed with Lists; the app had never read it or sent to it. A picture change has its own answer path, because a list change to check can only be about a list or an item.
  - An archived group keeps its `p8_member` rows, so its members still see a shared picture; leaving or being removed drops it.
  - The picture and the switch are on this device, like the name. The service keeps one copy per Google account, so the last device to share wins and turning it off anywhere takes it down. Removing a profile from a device doesn't, and the switch's note says so.
  - No new package. The engine decodes PNG, JPEG and WebP; the header check, the crop and a small PNG writer are the app's own. The writer is there because the shared copy must stay under 32 KB, and a 96 × 96 RGB picture can't pass that.
  - Schema 9 is one-way for older builds: 0.7 and earlier 0.8 builds, including the 0.7.80 and 0.7.81 update test builds, can't open a profile this build has opened.
- **Files.** New `lib/profile/picture_data.dart` (the picture, ids, header checks, limits, the PNG writer, decoding and cropping), `picture_view.dart` (`PictureCircle`), `picture_chooser.dart` (the modal, the grid and colours, the crop step), `picture_store.dart` (part of the local store: schema 9's table, the photo, the backup section, sending and answers, members' pictures), `lib/design_system/kit/image_cropper.dart`. Changed: `profile_tab.dart` (This profile and the switch), `profile_source.dart`, `backup_tab.dart`, `connection_pages.dart`, `shell.dart` (the profile button and the sheet), `shell_navigation.dart` (`ProfileInitial`, the card and rail), `profile_controller.dart`, `local_runtime.dart`, `local_store.dart`, `local_profiles.dart`, `connected_runtime.dart`, `command_connector.dart`, `theme.dart` (`pictureFill`, `pictureInk`), `rows.dart` and `dashboard.dart` (`avatar`), the component gallery, `shared_data.dart`, `shared_repository.dart`, `shared_hub.dart`, `shared_people_tab.dart`, `shared_history_tab.dart`, `shared_people_data.dart` and `group_tools.dart` (who did a History row).
- **Server:** none. **Local data:** schema 9 (`profile_picture`), the `picture` and `pictureShare` preferences, `picture:shared` in `life_device`, the `picture` backup section (DATABASE).

**My review** (27 November 2026, one round of questions, the recommended picks but the group header's size).
- **This profile:** the picture itself opens the chooser, with a pencil on its edge as in the profile sheet; Change picture is a link beside Edit name instead of a button under the name.
- **Android:** Choose a photo spans the sheet, in line with Save picture and Cancel.
- **A group picture.** The same chooser for a group, shared with everyone in it and set by the main admin and admins (from the phone header's picture and Manage Group › This group). The phone's group header shows it at 64, like the profile sheet. One migration, `20261127005900_p8_group_look.sql`: a new admin-only group list kind, `groupLook`, whose photo lives in the group's files bucket. It inserts kind and field rows only. Applied to the hosted project on 27 November after a dry run; every device needs this build before a group picture is set.
- **Fixed:** a phone's History rows (the Log again slot made them narrower than 336) stacked the part and amount under the text while the chevron stayed centred. Not from this milestone. Then, at my second look, rows with no ⋯ dropped its empty space on a phone, so they run to the card's edge.
- **Files:** `picture_view.dart` (`EditablePicture`), `profile_tab.dart`, `picture_chooser.dart`, `shell.dart`, `shared_header.dart`, `shared_lifecycle_tab.dart`, `shared_chooser.dart`, `shared_hub.dart`, `shared_repository.dart`, `shared_data.dart`, `shared_demo.dart`, `group_tools.dart`, `shared_screen.dart`, `picture_store.dart`, `list_kinds.dart`, `history_page.dart`; `contracts/salapiya/p8_lists.json`, `p8-lists-server.test.mjs`, the migration.

### 17. App lock

**Moved to the next version (27 November 2026).** 0.8 ships without the app lock. Its stages, files, tests, checks and risks are in `docs/UPDATE_NEXT_PLAN.md` (a local file for the version after 0.8, 0.9 or 1.0, not decided yet), and the design stays in §3.18 here. Rule R10 waits with it. What already mentions it in 0.8 (launcher shortcuts unlocking first, Security joining Settings) stays as a note for then.

### 18. Notifications

**Moved to the next version (27 November 2026),** with the app lock it defers to. Its plan is in `docs/UPDATE_NEXT_PLAN.md`, and the design stays in §3.2 here. Rule R4 waits with it. The bell's panel from milestone 1 and the update row from 15 stay as they are in 0.8.

### 16.5 Plans paid over time

**Builds and why now.** Added on 27 November 2026, after Profile picture, from how my family plans the house renovation (3.20). It's the last feature before Releasing 0.8, now that App lock and Notifications moved to the next version. One milestone.

**Stages** (to be checked against the code in the milestone's own plan):
- **Accounts and the loan:** a plan's payment accounts (Cash, a member's card, buy-now-pay-later or installment account, a loan), holders, budgets.
- **Items paid over time:** How it's paid, price, months, first month, monthly payment, total and interest shown; store, phase, options with one final.
- **Pledges:** the shares as pledges, each with its month table, Spread evenly, and logged contributions filling their months.
- **Installment ticks:** each account's month marked paid.
- **The monthly report:** the page, on Windows and on a phone.
- **Budgets:** per account and per person.

**Server.** Likely a migration: new list kinds or fields for accounts, the loan, pledge months and ticks, and new fields on plan items (store, phase, options, how it's paid). The milestone's plan says exactly what, and I deploy it.

**Rules written.** R17 into DOMAIN_RULES (Shared, Lists), PRODUCT_AND_FEATURES §9.2, DATABASE; DESIGN_SYSTEM's plan page and the report.

**Tests.** New `group_plan_money_test.dart` (pure: an item's months and totals; an account's monthly total; the loan's split, the extra centavo included; pledge months; money in, spending and remaining balance each month and running; my sheet's figures as a fixture), plus the plan widget tests it touches. Server tests on PGlite for the migration.

**Manual checks.** My renovation plan entered from the sheet: the report's totals match the sheet month by month; a logged contribution fills its month; ticking an installment; a short month shows Keeper covering; Windows and a phone.

**Risks.** A wide table on a phone (a month at a time). Rounding: the sheet's monthly amounts are rounded per item, so the app keeps the typed monthly amounts rather than dividing.

**As built** (27 November 2026, all six stages, from two rounds of questions with every recommended pick: the Paid tick also adds the month as spent; contributions fill the oldest month first; budgets per person mean items For one person; Planned shares measure pledge plus loan share; and the seven layouts in DESIGN_SYSTEM's decision log). R17 is approved in the wording now in DOMAIN_RULES Shared §3.
- **What the code said differently.**
  - "Plan items" are the items on a plan's Things lists (`groupList`), not Planned spending's lines, so How it's paid, store, phase, options and For went on `groupList` items. Planned spending stays as it was.
  - `groupPlan` is admin-only as a kind, so a holder who isn't an admin couldn't tick. `groupPlanAccount` is open at kind level and its `apply` wrapper keeps the account admins'.
  - The base `apply` lets a member edit only lists they made, so a pledge is an item (one per person) on the plan's pledge list.
  - Every write names its kind's whole key set, so the plan form, the item form and `thingFields` now always carry the new keys. Earlier 0.8 builds' edits to a plan or a Things item are refused into Changes to check, as in 12, 12.5 and 16.
  - `equalPlanShares` mishandles a negative amount, so the per-person Remaining balance uses a new sign-safe `splitBetween`.
  - With a loan, Progress and Should hold measure against what comes in (pledges + the amount borrowed + the loan's payments), and Received counts the loan for its keeper.
- **My sheet as a fixture** (`group_plan_money_test.dart`). Every month of Total expense, Money in, Remaining balance and Running balance matches the Pleasant Field Report to the centavo. The differences all come from the sheet's hidden fractions and are named in the test:
  - CC (BNPL) is 3 × ₱8,930.67 = ₱26,792.01, so Total expense totals ₱420,453.49 (the sum of the sheet's own month columns; the sheet shows ₱420,453.48), and "less the loan" is ₱0.01 over the sheet in months 3–5;
  - the loan's ₱4,133.32 a month gives Rency ₱1,377.78 and the others ₱1,377.77 (§49); the sheet shows ₱1,377.77 each;
  - the ₱80,000.00 borrowed is ₱3,333.33 a month with the 8 centavos on months 17–24, which are ₱0.01 under the sheet in "less the loan";
  - the per-person Remaining balance gives the extra centavo to the first in canonical order; the sheet rounds total ÷ 3.
- **Server** (`20261127006000_p8_plan_over_time.sql`): formats `term` and `schedule`; three `groupPlan` fields and ten `groupList` fields, existing rows filled with empty values (`change_no` moves, `version` stays); kinds `groupPlanAccount` and `groupPlanPledge`; a new `salapiya_p8.apply` with the rights. No table, stream or policy change; no `deploy-powersync`. Applied to the hosted project on 27 November 2026 (the dry run listed only it; `inspect-health` clean).
- **My review (27 November, two rounds of questions, every recommended pick; built the same day).** A plan's list spends from the plan and leaves out items on an account, for one person or not chosen; month fields are Month and Year with the plan's month number under them; Who keeps the money says what the money is and what Received is made of; Planned spending lines are budgets (an item picks its line; Budgets gains By line; each line says spent and left or over), one migration, `20261127006100_p8_plan_lines.sql`, applied the same day; the report counts what's logged for someone without a pledge table, puts Total right after the last month, has one Money in row and no Price outside spending. Not from this milestone but asked for with it: a phone's rows with a ⋯ (Money's Recent and Activity, the Overview's Recent, History) put it where the chevron was, so the amount stays beside the text. The demo's Lola's birthday and House renovation items sit on their lines.
- **Second look (27 November).** Spend from the plan in Progress also adds what was bought to one of the plan's lists (or a new list, Bought), Bought and linked to the expense, with its line, store and phase. The report lagged on opening and on every click on Windows. There's nothing to download (it's all on the device), so the fix is in the drawing: the table measures only the longest few values and keeps each row's widgets while they show the same, the report is worked out once per change in the group's data, and the table draws once the page has opened. In a timing test of a 60 × 25 table, a fold went from about 130 ms to about 85 ms (debug test mode; release is several times faster).
- **Third look (29 November).** A keeper or an admin logs a contribution a registered member gave (one migration, `20261127006200_p3_keeper_logs.sql`, applied to the hosted project on 29 November after a dry run); "pledge" reads "share" on screen; a phone's report swipes between months by distance; the Windows report, profiled in profile mode, spent its time laying out 1,500+ cell widgets, so its months are now painted from figures laid out once: a fold went from 81–148 ms to 4–10 ms a frame.
- **Fourth look (29 November).** The Windows report still lagged on the demo's House renovation. Profiled for real this time, in profile mode on the demo itself: every figure was formatted through the hub's source, which the demo rebuilds on each call, so a fold took 6–30 seconds a frame. Fixed by taking the formatter and the source once per change; a fold is now 14–17 ms. The report shows a progress card while it lays out every figure, folds included, so clicks need no loader. Opening a page also redrew the plan page, Plans and History behind it, through the shell's navigation; those reads no longer depend on it (`ShellNavigation.read`), and the tap's frames went from up to 296 ms to 17–30 ms.
- **Fifth look (29 November).** On a phone, People and a group's History rows are three lines (name, details, then the amount at the text's start: `AdaptiveRow(amountBelow:)`); the report has **Wide view**, the Windows table in a zoomable view (pinch, drag, folds) after its progress card (`SectionPage(scroll: false)`, `WideTable(scroll: false)`); Polls & Questions' Ask the group and Notes' search use the compact form scale, as Tasks' add row. Invite codes and a groups-only setup became 16.6.
- **Demo.** The Household gains House renovation, from my sheet and dated around today: Month 0 two months back and below zero (Keeper covering), a card, a buy-now-pay-later account, SPayLater 12 months, the loan, the three pledges, my own contributions, two months ticked, two stoves as options and an item For Tala. Its items are To buy, so History stays readable. No bill or payment was added, so no figure elsewhere changes.
- **Not done:** the expense a ticked month adds splits by the plan's shares as every Spend from the plan does, so a loan split equally under unequal shares isn't mirrored in that expense; `WideTable` isn't in the component gallery.
- **Files:** new `lib/shared/group_plan_money.dart`, `group_plan_accounts.dart`, `group_plan_pledge.dart`, `group_plan_report.dart`, `lib/design_system/kit/wide_table.dart`, `test/group_plan_money_test.dart`, the migration; changed `lib/lists/list_kinds.dart`, `lib/shared/group_tools.dart`, `group_plan_data.dart`, `group_plan_tab.dart`, `group_tool_forms.dart`, `group_home_tab.dart`, `group_formulas.dart`, `lib/design_system/kit/kit.dart`, `contracts/salapiya/p8_lists.json`, `services/salapiya/p0/p8-lists-server.test.mjs`, `p3-server.test.mjs`, `test/group_tools_test.dart`. New route names `shared/pledge` and `shared/plan-report`; no class, field, table or route name changed.
- **Tests:** `group_plan_money_test` 20/20; `group_tools_test`, `group_plan_data_test` and `group_plan_money_test` 69/69 in one run (four new widget tests: the accounts card, the loan's keeper, a tick and the report; Spread evenly; an item's total and interest; Budgets); `lists_store_test` with the new kinds against `p8_lists.json`; `consistency_sweep_test` 14/14; `node --test p8-lists-server.test.mjs` 19/19 and `p3-server.test.mjs` 18/18 on PGlite. Analyze clean on every changed path.

### 16.6 Joining and groups-only

**Builds and why now.** Added on 29 November 2026 at my look at 16.5, before approving it. Both change approved rules, so they're their own milestone before Releasing 0.8, with their own plan and review.

**What I want** (my picks from the banner that day, all the recommended ones):
- **Invite by code or link.** An admin makes a 7-character code (letters and numbers, no look-alikes) and a link. Anyone signed in who enters the code or opens the link joins the group straight away. A code lasts 7 days unless an admin turns it off sooner; admins see who joined with it in History and can remove anyone, as today. This replaces "invited by the Google account's email" as the way in; the milestone's plan says what happens to email invitations.
- **The link** is a web link to a small page on the public `salapiya-app` GitHub Pages: it opens Salapiya if it's installed (Windows and Android both registered for it) and otherwise shows the code to type and where to get the app.
- **Add a person and Invite someone** get buttons sized like the cards on Android, and their own cards in Manage Group on Windows.
- **Turning a phone's wide view.** A small icon button on the monthly report's Wide view chooses the orientation, portrait or landscape (added 29 November when I approved 16.5).
- **Tapping the section I'm in.** On Android, tapping the dock's current section again takes me to that section's start: inside Groups › Household › Renovation, a tap on Groups goes back to choosing a group (added 29 November; the milestone's plan asks whether it asks first).
- **A groups-only setup.** First steps asks what I'll use Salapiya for; "Just groups" hides Money, Debts and Life and opens on Groups. Windows' sidebar: Overview (group cards), Groups, History. Android's dock keeps its size with three: Groups, History, New. Settings › What to show can bring any section back; a section that holds records never hides.

**Rules for approval.** R18 (invite codes and links: who makes them, how long they last, joining at once, removal) changes DOMAIN_RULES Shared §5 and §50 and PRODUCT_AND_FEATURES §9.3. R19 (a groups-only setup) changes R8 and R11's "five sections stay" and "nothing with records is hidden" (ARCHITECTURE D09, DESIGN_SYSTEM §2).

**Server.** A migration for codes (stored hashed, expiry, turned off, uses) and joining by code; the link page and the app's link registration on Windows (the installer) and Android (an intent filter). The milestone's plan says exactly what.

**As built** (29 November 2026, while I was away: no questions asked, every choice the recommended or safest one, each in the decision log below and in DESIGN_SYSTEM's as "picked by default while I was away"). Six stages, all built.
- **Invite codes and links.** `20261129006300_p3_join_codes.sql` (applied to the hosted project on 29 November 2026 after a dry run that listed only it; `inspect-health` clean): `salapiya_p3.join_code` and `join_try`, ops `code` and `codeoff` through `p3_submit_command` (`apply_codes`), and two RPCs of their own, `p3_review_join_code` and `p3_join_with_code` (`apply_join`). 7 characters from `23456789ABCDEFGHJKMNPQRSTUVWXYZ`, made on the device, only the SHA-256 hash sent and kept; 7 days by server time; at most 5 open a group; 10 failed tries an hour per account; one answer for every code that doesn't work; never claims a person who isn't registered; a demoted admin's codes stop; erasure drops an account's tries. The group document gains `codes` and History reads "made an invite code", "turned off an invite code", "joined with a code". Email invitations stay beside codes. 0.7 and earlier 0.8 builds read the new entries as "The group changed". DATABASE "Invite codes" has it all.
- **The link.** `https://rabnza.github.io/salapiya-app/join/#‹code›`, the code after `#`. The page is `site/join/index.html`, published by `.github/workflows/salapiya-pages.yml` (mine to turn on). Windows: the installer registers `salapiya:`; the runner already hands a second launch's link to the open window. Android: `salapiya://join` and an App Links filter for the web link, which opens the app directly once `assetlinks.json` is on my user site (`RAbnza/RAbnza.github.io`), since App Links read the host's root, not a project site's. `LaunchActions` reads both links on both platforms through app_links, already a dependency. No new package.
- **Manage Group's invite cards.** Windows: Invite someone (7) beside Add a person (5) at the top; a phone: two card-sized buttons (`ActionCardButton`, new in the kit), then Open invite codes when there are any. The invite code sheet shows the code once with Copy code and Copy link. Join with a code takes either kind of code in one field and asks Join ‹group›? first.
- **Groups-only.** First steps' Use Salapiya for: "My money, and what I tick" or Just groups, which saves `groups`, `hide:money`, `hide:debts` and `hide:life`. What to show's new Sections group turns Money, Debts and Life on and off; Groups and History always on. The shell works its sections out on every build (`sectionsOff`): Windows' sidebar Overview (its Groups tab alone), Groups and History; Android's dock Groups, History and New, opening on Groups; New without Money lists Groups' own actions; History's chips leave out Money and Life. A section that holds a record always shows.
- **Wide view orientation.** An icon button in the Wide view's header turns it to landscape or portrait (`SystemChrome.setPreferredOrientations`); leaving gives the phone back its own rotation.
- **Dock re-tap.** The dock's current section again goes straight to its start (first shown tab, Groups' chooser with two or more groups, the top of the page); on Windows the sidebar row does the same away from the start, and folds at it.
- **What the code said differently.** A refused `p3_submit_command` rolls back, so wrong guesses couldn't be counted there: joining got its own RPCs. "Five sections" had no way to hide one (only `ShellNavigation.hidden` for Android's Overview), and Debts and loans was a topic, not a section, so sections got their own keys. On Android, pages hide the dock, so the re-tap never has a form behind it. Create profile fell 1 px below an 800-tall window with descriptions on the new choice, so the pair has none and the explanation shows under it once Just groups is picked.
- **My review (29 November): a code for one person.** Picked in the banner: in at once, an admin can undo it for 7 days (over waiting for an admin, and over no check); admins see the name typed and the Google email (over the name alone); a Took a place card first in Manage Group and a bell row (over the person's page only). `20261129006400_p3_place_codes.sql` (applied to the hosted project the same day, after a dry run that listed only it; `inspect-health` clean): `join_code.participant`, `salapiya_p3.place_claim` with the email, ops `claimok` and `unclaim`, `p3_review_place_claims`. The person's More menu has Invite them with a code; the code sheet, Join ‹group› as ‹person›? and History name the place. It changes PRODUCT §9.3's "an invitation URL never claims an existing participant" for this code, so R18 grows a line, waiting for approval. `p3-server` 21/21 (one new), `p8-lists-server` 19/19; `join_codes_test`, `shared_form_test`, `shared_b_people_test` and `group_tools_test` 331/331 (three new).
- **My review (29 November): First steps' presets.** Picked in the banner: four presets as chips over the ticks (Money and tasks, Just groups, Life only, Everything; changing a tick makes it Custom), over preset cards and a dropdown; Money a tick, with Debts and loans and Credit cards greyed "Needs Money" without it; a phone opens on the first section that's on. `StartChoices` gained `money` and `StartPreset`; the radio pair from the morning went. `onboarding_form_test` (Just groups, Life only), `onboarding_pages_test` 69/69, `shell_navigation_test` (Life only opens on Life; the known swipe test fails as before), `what_to_show_test` and `overview_dashboard_test`, `consistency_sweep_test` 14/14. No server change.
- **Files.** New: the migration, `lib/shared/join_codes.dart`, `site/join/index.html`, `.github/workflows/salapiya-pages.yml`, `scripts/salapiya/join-protocol.ps1`, `test/join_codes_test.dart`. Changed: `shared_data.dart`, `shared_repository.dart`, `shared_demo.dart`, `shared_group_forms.dart`, `shared_change_forms.dart`, `shared_pages.dart`, `shared_people_tab.dart`, `shared_people_data.dart`, `shared_lifecycle_tab.dart`, `shared_screen.dart`, `group_plan_report.dart`, `kit/surfaces.dart`, `app/shell.dart`, `shell_navigation.dart`, `launch_actions.dart`, `overview_dashboard.dart`, `overview_groups.dart`, `history_page.dart`, `profile/what_to_show.dart`, `onboarding/onboarding_data.dart`, `start_page.dart`, `AndroidManifest.xml`, `salapiya.iss`, `p3-server.test.mjs` and six widget tests. No class, field, table or route name changed.
- **Tests.** `node --test p3-server.test.mjs` 20/20 (one new) and `p8-lists-server.test.mjs` 19/19 on PGlite. `join_codes_test` (5, new), `shared_form_test` (two new) and `what_to_show_test` (one new, three counts updated for the Sections rows) all passing; `shared_b_people_test` 190/190 (two new); `onboarding_form_test` 22/22 (one new); `onboarding_pages_test` passing; `shell_navigation_test` 12 of 13 (four new; the known "A swipe changes tab…" fails as before; one existing test now expects the sidebar to go to the start before it folds); `group_tools_test` with the Wide view's turn; `consistency_sweep_test`, `shell_parity_test`, `shared_dashboard_test`, `history_page_test`, `overview_dashboard_test` 336 of 337 (the known Split a bill list); `title_bar_test`, `shell_test`, `design_system_kit_test` 76 of 83, the 7 known (5 `shell_test` journeys, the bell test, and New's list with Split a bill). Analyze clean on every changed path.

### 16.7 Credit & Installments

**Builds and why now.** Added on 29 November 2026 while reviewing 16.6, from how I actually pay: several pay-later accounts and cards, each purchase over different months. It reuses what 16.5 built for groups (payment accounts, items paid over months, the monthly report, `WideTable`) and what card purchases already do, so it comes before Releasing 0.8 instead of after.

**What I want:** 3.21, with my answers from that day's questions.

**Stages** (to be checked against the code in the milestone's own plan):
- **Credit & Installments:** the tab renamed (Credit in a phone's pills; `creditCard`, its routes and tables keep their names), pay-later accounts beside cards (provider, limit, terms offered), Add a pay-later account, the provider suggestions.
- **Purchases over months:** Log expense paid with a card or a pay-later account takes months (quick choices and Other) and the monthly payment; the purchase is spending once; each account shows what's owed, the next month due and its items.
- **Pay ‹month›:** one payment from a chosen account for the month's total, editable, through the card payment that exists.
- **The monthly report:** per account and item, a column per month, totals and what's left, with Debts' scheduled payments as their own rows; Windows table, a phone's month view and Wide view; Hide amounts respected.
- **The group plan's accounts:** set up once with the terms they offer, months chosen per item; existing per-term accounts keep working; Merge for admins.

**Rules for approval.** R20 (credit and installments): changes DOMAIN_RULES V2 Credit Cards (§20–21 widened to pay-later accounts), Shared §3 (a plan account's terms), DATABASE, DESIGN_SYSTEM §7 (Cards → Credit & Installments).

**Server.** Likely: a pay-later kind or field on `creditCard` and months and a monthly amount on a purchase through the `plan` wrapper (or the card installment fields that exist, if they fit); a plan account's `terms` and an item's months on the lists kind; a merge op for plan accounts. The milestone's plan says exactly what, and I deploy it.

**Tests.** A pure test for a purchase's months and an account's monthly total; the report's totals with a debt's schedule and a short final month; Pay ‹month› posting once; widget tests for the tab, Add a pay-later account, the purchase's months, the report on Windows and a phone, Merge. Server tests on PGlite for the migration.

**Manual checks.** Set up SPayLater and Lazada PayLater; log three purchases over 3, 6 and 12 months; the report's months match the providers' apps; Pay December from GCash moves GCash and what's owed once; my SPayLater debts from Debts show as rows; merge the renovation plan's SPayLater 3 and 12 months accounts and the report doesn't move; Windows and a phone; dark and high contrast.

**Risks.** Counting twice: a purchase's spending, its monthly payments and a debt for the same thing. The old SPayLater debts stay as debts, so a purchase logged both ways would count twice; the report says where each row comes from. Rounding: monthly amounts are typed, never divided.

**As built** (29 November 2026, all five stages, from two rounds of questions: every recommended pick except a purchase's Months as a dropdown, and the report folding each account to a row per term, my asks). R20 is approved in the wording now in DOMAIN_RULES V2 Credit Cards §21a.
- **What the code said differently.**
  - Card installment plans already existed, but a payment only counts against an installment through a statement (`installmentApplication` needs a `cardAllocation`). So a purchase over months keeps its `months`, `monthly` and `first` on the purchase itself, and Pay ‹month› is a card payment tagged with its `month`. Older installment plans stay and show in the report.
  - None of it is a new record type: the card planners on the device and the service pass unchecked values through, so 0.7 and earlier 0.8 builds keep syncing. The only server change is for Edit details (months offered and bill day) and the plan account's `terms`.
  - A plan's items already kept their own months; an account's months were only a default the item form copied in. So "set up once" is a `terms` field, and Merge needed no server operation: each step is a write an admin makes anyway, and Merge again finishes a merge that stopped.
  - A ticked month's expense is kept out of Cash by its tick, so a merged-away account is archived, not deleted, and its ticks still count. A month ticked on one account and not the other refuses the merge.
  - The interest and fees are a `cardInterest` naming the purchase (`chargeFor`); the purchase can't be corrected or reversed while it stands.
  - §7 keeps "Pay" off buttons, so the month's button reads "Log December's payment" ("Log Dec" in the table); the banner's mockups said "Pay December". For my review.
  - The months schedule is worked out once, in the domain (`purchaseSchedule`), so reminders (Due next, Coming up, the Calendar, the bell) and the screens read the same months; a card month with a statement is the statement's reminder.
- **Server** (`20261129006500_p8_credit_terms.sql`, applied to the hosted project on 30 November 2026 after a dry run that listed only it; `inspect-health` clean): format `terms`, `groupPlanAccount.terms` (rows before get `""`), and the details planner taking `terms` and `billDay` on a card as optional keys, three of its lines replaced in place by their exact text. No table, stream or policy; no `deploy-powersync`. DATABASE "Credit & Installments" has it all.
- **Files:** new `lib/finance/credit_data.dart`, `credit_report.dart`, `test/credit_data_test.dart`, `test/credit_widgets_test.dart`, the migration; changed `card_cards.dart`, `card_pages.dart`, `card_tab.dart`, `finance_screen.dart`, `finance_rules.dart`, `money_editor.dart`, `money_data.dart`, `money_details.dart`, `money_demo.dart`, `money_cards.dart`, `money_dashboard.dart`, `money_formulas.dart`, `debt_formulas.dart`, `planning_queries.dart`, `local/finance_domain.dart`, `kit/wide_table.dart`, `app/shell.dart`, `shell_navigation.dart`, `history_data.dart`, `overview_dashboard.dart`, `money_screen.dart`, `financial_review.dart`, `start_page.dart`, `what_to_show.dart`, `lists/list_kinds.dart`, `shared/group_plan_money.dart`, `group_plan_accounts.dart`, `group_tool_forms.dart`, `contracts/salapiya/p8_lists.json`, `p8_record_details.json`, `services/salapiya/p0/record-details.test.mjs`, and seven tests for the new names. New route names `money/credit-report` and `money/credit-report-wide`; no class, field, table or route name changed (the tab's key stays `Cards`).
- **Tests:** `credit_data_test` 12/12 (months and a short final month, monthly totals, Pay ‹month› moving cash and what's owed once, a statement month, the report with a debt's schedule and its smaller last payment, terms); `credit_widgets_test` 7/7 (Add a pay-later account, a purchase's months with its interest saved, the month's payment, the tab and the report on Windows and a phone); `group_tools_test` with two new (Merge leaves the report's Total expense the same; Add an account's months); `p4_finance_test`'s details fixture regenerated; `node --test record-details.test.mjs` 4/4 and `p8-lists-server.test.mjs` 19/19 on PGlite. The Money, card, history, onboarding, What to show, sweep and journey tests that read the old names pass with the new ones. Analyze clean on `lib` and the changed tests. Known failures unchanged (Split a bill in two New lists, the swipe test, `shell_test`'s journeys, the bell test), and `post_p6_presentation_test`'s "lost save response", which fails at the last commit too (it expects a Review step one-step logging removed in 14).
- **My review (30 November, my picks from two banners).** Spend from the plan asks How it's paid (Cash or an account), from Progress and from a list's Spend all, where the months are a row per item or one for all; on an account it adds Bought items with their months and spends nothing until a tick. How it's paid sits up front on a plan's item. A plan account has a bill day (`20261130006600_p8_plan_bill_day.sql`, applied 1 December), shown wherever a month shows. The plan report folds an account to its terms, then items. Log expense asks How it's paid first (My money | Credit & Installments). The row button reads Pay, my exception to §7. Amounts with a Log payment link under them sit centred (`AmountWithLink`). The demo build gained pay-later sample data and opens the real Money forms on a throwaway book (`DemoBook`).
- **Not done:** the money demo has no pay-later account.
- **Change months** (built with Releasing 0.8, 1 December, at my ask before releasing; the one gap left at approval). A purchase over months has Change months on its page and in its ⋯ (picked over months inside Correct this record): Log expense's months fields and Why?, a dialog on Windows and a sheet on a phone. Saving is three existing commands, in order, each under an id kept across retries: reverse the interest and fees, correct the purchase's `months`, `monthly` and `first`, log the new charge. All three are planned against each other before anything is saved, so a refused step saves nothing. No new type, field or server change. `change_months.dart`; `credit_data_test` 19/19 (6 new), `credit_widgets_test`'s two new (Windows and a phone). The sentence in DOMAIN_RULES §21a is part of R20, approved 2 December 2026.

### 19. Releasing 0.8

**Changed by the frontend audit (15 November 2026).** The screenshots are retaken: Android has no Overview one, and the README leads with Getting started, Money on a phone and the Windows Overview.

**Builds and why now.** The release itself.

**Stages.**
- **Version:** 0.8.0+20 in `pubspec.yaml` and `release_identity.dart`, checked by `verify-release-source.py`. The build number jumps to 20 to stay well above the updater's test builds (10 and 11).
- **Docs:**
  - the README badge and roadmap;
  - an OPERATIONS_AND_RELEASE release history entry;
  - DEVELOPMENT_HISTORY;
  - a check that every approved rule in 0.8 is in its doc (R1–R10 but R4 and R10, which moved with Notifications and App lock).
- **Builds:** the Windows installer and both APKs (signed by me). Before the APKs: an Android OAuth client in Google Cloud with the release key's SHA-1, added to Supabase's Google Client IDs, or the release build signs in through the browser (OPERATIONS_AND_RELEASE, "Google sign-in on Android (0.8)").
- **Signing:** `SHA256SUMS.txt`, then `salapiya-release.json` signed with the release key.
- **GitHub:** the release with every asset uploaded before it's marked latest.
- **Archive:** move this plan to `docs/archive/` with its decisions folded into the main docs, and fix links to it.

**Tests.** `verify-release-source.py`, `test-windows-installer.ps1`, and a link check over the docs. No full suite unless I ask for one.

**Manual checks.**
- Install 0.8.0 over 0.7.0 on Windows and Android: profile and records intact.
- After publishing, a 0.8.0 install sees no update (equal version), and the release page shows every asset.

**Risks.** 0.7.0 has no updater, so this one update is manual for anyone on 0.7.0. The release notes say so.

**As built** (1 December 2026, from one banner: screenshots from the demo through the test; a PR with CI green first; the updater pre-release and the two-account checks before publishing; the purchase-months gap built first, as its own Change months action).
- **Change months** came first, at my ask: see 16.7's last line, and DOMAIN_RULES §21a.
- **Version:** 0.8.0+20 in `pubspec.yaml` and `release_identity.dart`; `verify-release-source.py` passes. 20 is above the updater's test builds (10 and 11).
- **Scripts:** `test-windows-installer.ps1` keeps and puts back `salapiya:` beside `dev.salapiya.p0`, and checks each targets the installed app (`salapiya:` only when the candidate registered it, since the test builds predate invite links). The Pages workflow's three actions are pinned to commit SHAs.
- **CI:** 0.8 had never run the Flutter workflow (it runs on `main`, `feat/salapiya-*` and PRs). A format-only commit (55 files), then the tests that had been failing, each against the approved app: the New lists gained Split a bill (14) and Add a pay-later account (16.7) in `shell_parity_test` and `title_bar_test` (and one more arrow press to Add a budget); the bell has two Groups › Payments rows since Group admins; one-step logging (14) in `post_p6_presentation_test`; "One payment or several?" (R6) before How often in `debt_screen_test`; swipes back start under the tab row, because Activity's list and the Calendar's month keep their own (11), in `shell_navigation_test`; and `shell_test`'s journeys for Android's Money (two "Available money", Getting started on an empty profile, Charts last, Restore under "I've used Salapiya before"); and `p5_widgets_test` opens a phone's Details fold (11) before it looks for the hidden salary. That last one was failing on `7c964cb` too.
- **Touch targets** (my pick in the banner): `shell_test`'s 48 × 48 check was right. Money's You owe line, Add account and Active/Archived took taps over 48 but read 24 and 28 tall to TalkBack, so `CardLink` and `MiniSegmented` merge their node into their 48 `TouchArea` on Android (`readAsArea`; DESIGN_SYSTEM decision log).
- **Docs:** the README for 0.8 (badge, screenshots led by Getting started, Money on a phone and the Windows Overview, features, roadmap), the release history entry, DEVELOPMENT_HISTORY's 0.7.0 and 0.8 rows, and two gaps from the rule check: PRODUCT §5's Shared Expenses row now reads Groups, and OPERATIONS' accepted limitations name R14's group attachments. This plan moved to `docs/archive/`.

## 6. Decision log

| Date | Decision |
| --- | --- |
| 2026-11-03 | Started the 0.8 update on `update/0.8`. Ideas captured in §3; the plan comes next. |
| 2026-11-03 | Added ideas 3.13–3.18: one-time debt payments, where reminders live, in-app Google sign-in, "Continue to Salapiya", editing debts and other records, app lock. |
| 2026-11-03 | Added idea 3.19: check for updates (and, if possible, install them) from GitHub Releases inside the app. This reverses the "no custom updater" decision in OPERATIONS_AND_RELEASE §16 once the plan is approved. |
| 2026-11-03 | Approved the audit (stage 1). |
| 2026-11-03 | Lists, groceries, meal prep and group lists and tasks use a new lists kind: current state with version checks, no per-change history. Money keeps its history rule. |
| 2026-11-03 | Calories: nutrition entered once per ingredient and reused, with protein, carbs and fat; dishes and days add up by themselves. |
| 2026-11-03 | Android sign-in uses the native Google picker, not a Custom Tab. |
| 2026-11-03 | Releases get a signed manifest; I keep an Ed25519 signing key offline and the app installs only what it lists. |
| 2026-11-03 | Approved suggestions S1–S11 into the plan. |
| 2026-11-03 | Profile picture: built-in pictures to choose from as well as my own photo. |
| 2026-11-03 | Group payments: admins can confirm any pending payment for its recipient at any time, their own included; members can confirm a payment they sent after three days pending. Always labelled with who confirmed, and the recipient can dispute it at any time. |
| 2026-11-03 | Organization: option A. Five sections stay; Shared Expenses becomes Groups; Groceries and Meals go in Life; reminders move to Settings › Notifications; no new Overview tab. |
| 2026-11-03 | Approved rule changes R2–R10 as written in §3. |
| 2026-11-03 | Approved the build order in §5: fifteen milestones, the big ones in stages with a named place to stop. Planning is done; building starts with Sections and Settings. |
| 2026-11-07 | Built Sections and Settings. Groceries and Meals in Life wait for their own milestones, so R8 is written into D09 and DESIGN_SYSTEM now with them named as coming. Layouts picked: Settings › Profile and Notifications keep their grids, and the profile card menu is as designed. |
| 2026-11-07 | Reviewed Sections and Settings. Profile and Settings became two pages (3.11 changed), and the bell's notification panel with Needs you and Coming up moved forward from milestone 14 into milestone 1. Milestone 14 keeps What may show, toast buttons and Coming up's newer sources. I'll approve each milestone before its next prompt is written. |
| 2026-11-07 | Approved Sections and Settings with its review changes (Profile and Settings split, Backup & recovery in Settings, the bell's panel). Next: Quick actions, landscape and swiping. |
| 2026-11-07 | Built Quick actions, landscape and swiping. What differs from 3.7 and 3.12: Money's groups drop Add shared expense and Add task, and its new rows use the forms' labels ("Add account", "Add a goal"); Add account, Import a file and Attach a file wait for the first download. `SwipeTabs` also covers Profile and Settings, and the bar and line charts are excluded with `NoTabSwipe`, because fl_chart's pan would lose to a swipe. Layouts picked are in DESIGN_SYSTEM's decision log. |
| 2026-11-07 | Reviewed Quick actions, landscape and swiping: a short or empty tab swiped only on its content, so the whole section swipes now (`SwipeArea`). Approved. Next: Lists. |
| 2026-11-07 | Built Lists. What differs from §3 and §5: `list_doc`, `list_item` and `list_conflict` are ordinary tables for every profile, and the service's rows arrive in read-only PowerSync views (`p8_list`, `p8_item`, `p8_avatar`) with changes going out through `p8_transport`, because every profile opens the same PowerSync schema and that's how money and Life already work. Ticks don't move `version` (a `change_no` does), so a tick never refuses an edit; the last tick to arrive wins. Groups have only an owner until Group admins, so admin-only means the owner for now (`salapiya_p8.role_of`). The debug test button is the last card on Profile › Connection, since the component gallery has no profile. Layouts picked are in DESIGN_SYSTEM's decision log. |
| 2026-11-07 | Approved Lists. The hosted migration, stream deploy and 0.7.0 check are mine to run. Next: Group admins. |
| 2026-11-07 | Built Group admins. What differs from §3.3 and §5: `tools` and `plan` wait for milestone 9; confirming on someone's behalf is for registered recipients, and admins also log and record payments for people who aren't registered; no stored group document was rewritten; role history uses `adminAt` intervals, because 0.7 reads `changedAt` as an ownership change; the bell's count comes from the shared hub, not the connected runtime. Layouts picked are in DESIGN_SYSTEM's decision log. |
| 2026-11-08 | Approved Group admins, after looking through the demo (Nico is an admin there and confirmed one payment for me). The hosted migrations for Lists and Group admins are mine to run. Next: Google sign-in on Android. |
| 2026-11-15 | Built Google sign-in on Android. What differs from §3.15 and §5: a Kotlin Credential Manager channel instead of `google_sign_in`, because 7.2.0 takes a nonce only in `initialize()`, once per app run; Google's Sign in with Google dialog, not a bottom sheet; a new public define, `SALAPIYA_GOOGLE_WEB_CLIENT_ID`, written by `prepare-p2.mjs`; an attempt at the dialog isn't saved to secure storage; a token Supabase refuses stops sign-in and doesn't open the browser. Layouts picked: steps stay with a busy button on the Google page, state stays with a busy button on Connection and Devices, and a neutral notice when the browser takes over. The phone checks and the wording on Google's dialog (3.16) are mine to do. |
| 2026-11-15 | Reviewed Google sign-in on Android on the emulator: the account list opens in the app, cancel, the browser fallback, sign in again and account deletion's recent sign-in all work, and Windows is unchanged. Google's dialog says "Continue to Salapiya" (3.16 answered for Android). One review change: the Google button is centered on onboarding's Google page. Approved. The release key's Android OAuth client waits for Releasing 0.8. Next: Recurring budgets and editing details. |
| 2026-11-15 | Built Recurring budgets and editing details, all four stages. What differs from §3.1, §3.17 and §5: the wrappers build the plan as well as check it, with a shared fixture each; a first period can be short; the overlay is `LocalSnapshot.labelled` for screens over `stored` for the rules; accounts are unique by name too; the form is in `finance_screen.dart`; categories get a small Edit history page. My picks: an old name stays taken after a rename; the three new commands save offline; the eight layouts in DESIGN_SYSTEM's decision log. A 0.7.0 device stops syncing a profile once it holds one of the new commands, until it's updated. The two hosted migrations, and the 0.7.0 open and two-account checks I still owe from before, are mine. |
| 2026-11-15 | Frontend audit, kept in `docs-frontend-audit.md` (local, untracked): the app shows everything it can do at once, worst on Android. I looked at the running app on both emulators and on Windows, then approved the audit and its plan. |
| 2026-11-15 | Android drops the Overview. The dock is Money · Debts · Groups · Life · History and the app opens on Money, which carries Getting started, a You owe line and a Needs you line. Picked over a short Overview, Summary only and opening on the section used last. Windows keeps the Overview. Rule change R11. |
| 2026-11-15 | History is one section on both platforms: by day, each row labelled by its part, chips, search on top, By part in the corner menu, and each Recent card links to it. Section histories open it filtered; Edit history stays on each record; a group's History tab stays. Picked over a wider Recent only, search only, By part first and tabs inside History. |
| 2026-11-15 | What to show: a tab or tool shows when I chose it (at setup or in Settings › General) or when it holds something; a phone shows four tabs, then More. Picked over a simple mode and over only reordering. |
| 2026-11-15 | The Windows Overview grows: a fourth Summary row (Today, Groups, At home) and Life and Groups tabs, each card only for what I chose. This replaces 3.8's "Overview: no new tab" on Windows. |
| 2026-11-15 | New order, nineteen milestones: First steps (7) and History and the Android dock (8) before Groceries (9); Phone-first sections (11) before Groups as a shared space (12); A fuller Overview on Windows (13) after it. The old 7–15 are now 9, 10, 12 and 14–19. Rows above this one keep the numbers they were written with. |
| 2026-11-16 | First steps: Getting started leads with the next step (Windows 8, What you chose 4, Dismiss in the corner menu); the question is a checklist on its own step with Create profile on it; What to show is one card on Settings › General with a switch per tab and "In use" locked; three tabs then More, the fourth taking the open tab's name; Welcome's one Start button with "I've used Salapiya before" and "Where are my records kept?"; one card for an empty Debts and an empty Life; the tab row pinned on a phone. Each picked from the layouts shown that day. |
| 2026-11-16 | First steps: a new profile starts on Money Accounts · Activity · Planning and Life Calendar · Tasks. The rule covers Life: a tab with records shows and its switch locks, so an older profile's hidden tab with records comes back. |
| 2026-11-16 | First steps: Add account's "Balance as of" stays on yesterday and the form is untouched (F35 waits for One-payment debts and faster logging). |
| 2026-11-16 | First steps: the first-run words, all four groups, with their glossary rows in DESIGN_SYSTEM §7. Not changed: "recovery secret", "Opening balance", "Balance as of", the two form steps, any rule message. |
| 2026-11-16 | First steps: Money's and Life's choices are two preferences, because 0.7 refuses a `life:view` with a fourth key. Log a transfer asks for a second account, and Log a card payment gets the guard. |
| 2026-11-15 | Left for their own milestones (audit §9): Activity beside History, the + label and where the + sits on a phone, one-step expense and income, the glossary words, Add account's "Balance as of", and Android's calendar sheet. |
| 2026-11-17 | Built History and the Android dock, all five stages. What differs from §5: money and debt rows sit under their record's date (the snapshot has no "logged at" time); Life's log is reused as read, and only the rows' words and widgets are made a window at a time; the section was built with Money's side so the doors had a target. Layouts picked are in DESIGN_SYSTEM's decision log: History by day in one card, what I did then the title, By part two by two, records first in Android's search, You owe in Money's accent card with Needs you under it, and New as the dock's last slot. Activity stays beside History; Android's calendar sheet goes. |
| 2026-11-17 | Approved History and the Android dock as built. Next: Groceries. |
| 2026-11-20 | Groceries: Next trip beside Usual items then Your lists on Windows; a phone opens on the open list itself with the rest behind its name's ⌄; aisles with In the cart folded; Add an item inline and an item's own sheet; Done shopping's sheet then a done card with Log this trip, which can be skipped; New list's Start with; Add to groceries from New and from search; prices per unit; price memory in Foods; Groceries in the setup question. Each picked from the layouts shown that day. |
| 2026-11-20 | Android gets a back arrow in the app bar that steps back like Windows' Back, with the system gesture doing the same and landing on Money last; no forward. Built in Phone-first sections, not in Groceries. |
| 2026-11-20 | Built Groceries, all five stages. What differs from §5: one migration after all (`food.basis` may be empty, for price memory); the logged expense goes in `grocery.source`; the tab and Calendar switches live in `show` and `calendarOff`; a trip's History day is its last tick. |
| 2026-11-23 | Groceries, fourth review: a phone opens on a card per open list, picked over Groups' rule; Next trip's pick is kept on the device, picked over until the app closes; Usual items as lines with amounts, picked over chips; the selection bar's actions as an icon over a word, picked over smaller chips. The rest (Edit lists, one-line rows, "Item *", hairlines between rows) were my asks. Details in DESIGN_SYSTEM's decision log. |
| 2026-11-23 | Approved Groceries as built, after four review rounds. Next: Meals. |
| 2026-11-23 | Meals: Today full width with the meals as columns, then This week, Meal prep and Dishes; a dish's ingredients table first; a plan's week first; the merge review in three groups with a By dish view sharing the ticks (my ask); the week as day cards, then the chart beside the average with no table (my ask). The food log is one list a month with each entry's day, picked over a list a day (the 500-list cap) and over leaving logs out of the cap. |
| 2026-11-23 | Built Meals, all five stages. What differs from §5: one migration (`foodLog.day`); the reminder type lives in `reminderTypes`, not `reminderModules`; no History rows; Add ingredients is on plans only. |
| 2026-11-24 | Meals, first review: too confusing to follow. Reworked around Recipe and Ingredient, one "What did you eat?" field, a recipe page that works like a grocery list, and a plan filled meal by meal with new recipes made on the spot. Details in DESIGN_SYSTEM's decision log. No data change. |
| 2026-11-24 | Meals, second review: Android's Meals changes were all refused because the hosted project lacked `food.basis` and `foodLog.day`; applied both, with a third (`food.basis` as free text, for numbers per any amount), after a dry run. Plus: a one-sheet Add to a grocery list with a dropdown and ticks, also from a recipe; suggestions only while typing; steps step by step; custom plan dates; a Changes to check notice on Meals. Details in DESIGN_SYSTEM's decision log. |
| 2026-11-24 | Meals, fourth review: several recipes per meal, long plans a week at a time, and layout fixes. Decided: the phone's card of rows is the rule for a section's ways into its pages, applied in Phone-first sections (11); "Example:" placeholders, red deletes and a title-casing check across the app are their own small pass right after Meals is approved, before 11. |
| 2026-11-24 | Approved Meals as built, after four review rounds. Next: the app-wide polish pass ("Example:" placeholders, red deletes, a title-casing check), then Phone-first sections. |
| 2026-11-24 | Built the app-wide polish pass between Meals and Phone-first sections: "Example:" placeholders, red deletes, removes, discards and let go (menus, icon buttons and small links; archive and clear stay neutral), "Backup & Recovery" as the Settings tab, and eyebrows in sentence case. The sweep test checks the first three; the kit gallery's 1400-wide test passes again. No data change. Details in DESIGN_SYSTEM's decision log. |
| 2026-11-24 | Built Phone-first sections, all six stages, from seven layouts I picked that day: Money accent then accounts then Recent; Debts with two tabs on a phone and the list first; Life with Today, the Month and Life's own Overdue; Who owes whom on a group's Bills; About folded into Details on pages; Back with a ← only when there's a step to go; two-line rows with the amount up and the status in words. What differs from §5: narrow Windows stacks too, so each phone order sits beside Windows' own column; the new kit parts are in `dashboard.dart`. |
| 2026-11-24 | Phone-first sections, after my first look on the emulator: pills for a phone's tabs (no More), a one-screen Review step and saved screen for every form on `FinancialReview`, a card of rows on top in Groups' chooser and Groceries, and four layout fixes (Money's totals, a purple What you owe chart, Log payment's gap, one-line filters). Still waiting for my approval. |
| 2026-11-24 | Phone-first sections, second look: Back limited to the section's start then Money's, the Salapiya mark on a section's start, a centred profile sheet with the sync pill, headed New sheets with Utilities, thicker group lines, a dropdown group switcher, and smaller fixes. Still waiting for my approval. |
| 2026-11-24 | Phone-first sections, third look: filters swipe over their own area, a centred group header, a plain switcher dropdown, a lighter section line and Card debt as its own card on a phone. Still waiting for my approval. |
| 2026-11-24 | Phone-first sections, fourth look: filter swipes move only the content inside its card, the filter's pill slides, a debt row on three lines, a 2-thick section line. Still waiting for my approval. |
| 2026-11-24 | Phone-first sections, fifth look: no Log payment link under a phone's debt rows, a lone pill centred in its row, phone card headers centred on their icon, the month swipes, Card debt's amount centred. Still waiting for my approval. |
| 2026-11-24 | Approved Phone-first sections as built, after five looks on the emulator. Next: Groups as a shared space. |
| 2026-11-24 | Groups as a shared space, plan approved with the twelve recommended picks: Home standing first; a phone's Bills with Home leading with my part; Lists as a card per list; Tasks mine then everyone's; Plan progress then people; Notes as rows, pinned first; Manage Group's Tools with In use; the question in Create a group; Part of a plan and Repeats under More details; several plans, each list picking one; ready to add for the current and previous periods, no Skip; Group tasks on the Calendar on, its reminder off. A phone shows every tab that's on as a pill: More went with Phone-first sections. |
| 2026-11-24 | Built Groups as a shared space, all four stages. What differs from §3.6 and §5: `groupList.plan` and `billTemplate.shares` added by the migration; a `template` tag on bills, one bill per period; a correction keeps a tag it leaves out; a group opens on Home until a tab is chosen; Repeats starts the day after; a group's shopping list has no usual items, price memory or Log this trip. Waiting for my review. |
| 2026-11-24 | Applied `20261124005200_p8_group_tools.sql` to the hosted project after a dry run, once the emulator showed the tools switch refused without it. |
| 2026-11-25 | Looked at Groups as a shared space on the emulator and the Windows demo: approved for now. A group's Home, Bills, Payments and Balances show too much at once for a first-time user, so a new milestone, Simpler groups (12.5), comes before A fuller Overview on Windows: a plain summary first, one master list of what the group bought, who owes whom with everyone's standing, an easy breakdown, fewer tabs. Display only, built one part at a time. |
| 2026-11-25 | Simpler groups, plan approved after 13 rounds of questions, all the recommended picks except these, which were mine: People merged into Manage Group as the last tab (not a fifth People tab); a plan's lines called Planned spending; tab groups with dividers; Lists and Plan merged as Plans with a choice of plans first and a page per plan, its description and an optional target; a plan table with a switch; list kinds with presets as well; Tasks By who or By date; Notes as a table with a dialog; and a new Polls & Questions tool inside 12.5 (R12), with the starter choosing one or several choices and Show who voted, always editable with a history of every edit and a re-vote when an edit changes what a vote means. New rule: a tab's important actions are buttons, never text links. |
| 2026-11-25 | Built Simpler groups (12.5) and R12's migration, applied to the hosted project the same day (the dry run listed only it; inspect-health clean). See its As built. |
| 2026-11-25 | Simpler groups review 1 (Home, Payments, Plans), my picks: cap Needs you beside the summary; a keeper per plan, and more than one with Equal, Exact or Percentages (R13); shares Not decided yet; tick items and add them as one expense; New plan as a card and the list buttons in their card; red for Disputed, Refused and Late or Overdue; row answers filled when mine, outlined for someone else; presets on one line that scrolls sideways, easy to scroll on Windows. |
| 2026-11-25 | Built review 1 and R13's migration, applied to the hosted project the same day. See 12.5's Review 1. |
| 2026-11-25 | Simpler groups review 2, my picks: Polls & Questions in two panes like Discord; Notes as a sidebar of pages and the page like Notion, with simple blocks; pictures and PDFs on polls, options, questions, replies and notes now (R14), several to a note, which overrides §12's scanner rule for groups. |
| 2026-11-25 | Built review 2 and R14's migration, applied to the hosted project the same day. See 12.5's Review 2. |
| 2026-11-25 | Simpler groups review 3, my picks: the keepers as a small table; task priority High, Medium, Low (a list item's Normal reads Medium); a contribution to all keepers, some or one, as we agree; a Status column for tasks; pictures inside a note's text. |
| 2026-11-25 | Built review 3 and R15's migration, applied to the hosted project the same day. See 12.5's Review 3. |
| 2026-11-25 | Simpler groups review 4, my picks: the keepers table from Should hold to Has now; keepers log their own contribution (R16); a short Spend from the plan form paid from the keeper's money and split by the planned shares. |
| 2026-11-25 | Built review 4 and R16's migration, applied to the hosted project the same day. See 12.5's Review 4. |
| 2026-11-25 | Simpler groups review 5, my picks: an ⓘ in each worked-out card's header with the formula, the numbers, the result and Why?, See every step to the breakdown pages, and no numbers while hidden or incomplete; smaller buttons across Groups on a phone; the plan table's switch swipes; a note toolbar. |
| 2026-11-25 | Built review 5; no migration. See 12.5's Review 5. |
| 2026-11-26 | Simpler groups review 6: a list's page lined up on a phone, "That's everything" with no patch on a tinted card, the ⓘ out of the header's height, New plan first and tinted on a phone, and every filter on a card swipes, in Groups and outside it. Built the same day; no migration. |
| 2026-11-26 | Approved S13 for later: the ⓘ "How it's worked out" across the whole app, as its own milestone once 12.5 is approved. |
| 2026-11-26 | Two-line rows centre their amount beside the chevron everywhere, replacing the amount on the title's line (24 November). Built with review 6's second look. |
| 2026-11-26 | Approved Simpler groups (12.5) after six review rounds, and committed it. Placed S13 as milestone 14.5, How it's worked out, everywhere: after the fuller Overview and one-payment debts, so their new figures get the ⓘ too, and before the milestones that add no worked-out figures. |
| 2026-11-26 | A fuller Overview on Windows (13): picked the three equal cards for Summary's fourth row, the audit's layouts for the Life and Groups tabs, and reading groups through the shell's open hub. Fixed the two test leftovers from 12.5 first; Groceries now stops reading before the database closes. Built the same day; no migration. |
| 2026-11-26 | My first look at A fuller Overview: This week becomes a day picker over the chosen day's rows; Summary's Groups card gets a "changes to check" line. Built the same day. |
| 2026-11-26 | Second look at A fuller Overview: Due and overdue steps up to twelve months ahead from This month, with recurring dates not added yet as Expected, outside the total; on the Overview and in Debts › Schedule. Built the same day. |
| 2026-11-26 | Third look at A fuller Overview: Go to the current month; a swipe on Due and overdue's month calendar changes the month on a phone. Built the same day. |
| 2026-11-26 | Fourth look at A fuller Overview: a Today button for the way back to the current month; Money's doubled chevron on Needs you fixed. Built the same day. |
| 2026-11-26 | Fifth look at A fuller Overview: Due and overdue's month row lines up (Today at the card's edge; the month on one line, shortened when a phone is narrow). Built the same day. |
| 2026-11-26 | Approved A fuller Overview on Windows (13) after five review rounds, and committed it. |
| 2026-11-26 | One-payment debts and faster logging (14), my picks: "One payment or several?" as a segmented choice; Log again as a ⋯ at each row's end; one suggestion chip from two letters; Quick split amount first with the group as a line; one step for a plain expense or income (audit §9's question 3: yes); the Windows jump list. Built the same day; R6's migration applied to the hosted project the same day. |
| 2026-11-26 | My look at One-payment debts and faster logging: Your debts' pill centred on the name and lender. Approved the milestone, the two reworded debt rule messages with it, and committed it. |
| 2026-11-26 | How it's worked out, everywhere (14.5), my picks from the banner: a tile's ⓘ beside its label; on a phone the footnote about what a figure counts becomes the popup's first line; no ⓘ on About this debt. Built the same day; no migration. |
| 2026-11-26 | The Overview's Budgets card hides its gauge with amounts hidden: it hadn't been given Hide amounts or an unfinished download. Fixed with 14.5, since its popup needs both. |
| 2026-11-26 | Approved How it’s worked out, everywhere (14.5) on my first look, and committed it. |
| 2026-11-26 | Updates (15), my picks from the banner: the bell row in Needs you, counted; the status inside About; Check for updates as its button; an Updates card last on Notifications; the Windows Overview notice with Not now; one before-install modal; a three-step permission sheet; I sign and upload the test pre-release. I made the update key that day and asked for a * per character at its prompt. The test feed became a define, not debug-only, because the Windows test builds are release builds. |
| 2026-11-26 | My look at Updates: Check for updates now spans About's full width. Approved the milestone with that change, and the help question in Sync, and committed it. |
| 2026-11-26 | Profile picture (16), my picks from the banner: one chooser modal (Initial · Built-in · Photo), the grid then six colours, the crop step with small previews, the picture beside the name on This profile, the phone's profile sheet picture opening the chooser, and members' pictures on People and History. It's chosen on Profile, uses the six series colours, and needed no migration. |
| 2026-11-27 | My look at Profile picture (16): the picture opens its own chooser and Change picture moves beside Edit name; Choose a photo spans the sheet on Android; a group picture, set by admins, shared through a new `groupLook` kind (one migration), at 64 on a phone's group header. Fixed a phone's History rows. |
| 2026-11-27 | App lock (17) and Notifications (18) move to the next version (0.9 or 1.0, undecided), with their rules R10 and R4; their plan is in the local `docs/UPDATE_NEXT_PLAN.md`. A new group milestone comes before Releasing 0.8: paying for a plan's purchases with cards, buy now pay later and installments. |
| 2026-11-27 | Plans paid over time (3.20, R17), my picks from three rounds of questions after sharing my renovation sheet: on the plan with balances untouched; monthly amounts typed as the provider shows them, per item; pledges as the shares with month tables; the loan as money in, its payments split monthly; contributions logged and installments ticked; cash items as plan items; the sheet's Remaining balance plus one Running balance row; store, phase, options and budgets; admins edit, members their own pledge; a report page from the plan; months from a start month to the last payment. It's milestone 16.5, before Releasing 0.8. |
| 2026-11-27 | Plans paid over time (16.5), the milestone's plan approved with R17's wording and every recommended pick: the Paid tick also adds the month as spent from the plan; contributions fill the oldest month first; per-person budgets mean items For one person; Planned shares measure pledge plus loan share; the seven layouts in DESIGN_SYSTEM's decision log. Built the same day, all six stages; one migration for me to apply. Waiting for my review. |
| 2026-11-29 | My look at 16.5 before approving it: three-line rows for People and a group's History on a phone, a wide view of the monthly report on Android (pinch and drag), and the compact text boxes in Polls & Questions and Notes, built in 16.5. Invite codes and links (joining at once, 7 days, a web link that opens the app) and a groups-only setup I can undo become milestone 16.6, before Releasing 0.8, with rules R18 and R19 for approval. |
| 2026-11-29 | Approved Plans paid over time (16.5) after five looks, and committed it. Added to 16.6: an orientation button on the phone report's Wide view, and tapping the dock's current section again goes to the section's start. |
| 2026-11-29 | Built Joining and groups-only (16.6) while I was away, with no questions: every choice picked by default, the recommended or safest one. Codes: made on the device, only the hash kept, shown once (over keeping it on the maker's device); joined through RPCs of their own so a wrong guess counts (over `p3_submit_command`); 10 failed tries an hour per account (over a per-group limit); one answer for every code that doesn't work (over saying ended or turned off, which tells a guesser a code existed); 5 open a group; a demoted admin's codes stop (over keeping them); a code never claims someone who isn't registered (over letting a code claim a place); email invitations kept beside codes (over replacing them). |
| 2026-11-29 | The link (16.6, picked by default): the code after `#` on `rabnza.github.io/salapiya-app/join/` (over a query, which reaches GitHub's logs, and over `?code=`, which the OAuth callback handler reads); `salapiya://join/‹code›` from the page's button on both platforms, plus Android App Links once `assetlinks.json` is on my user site (over App Links alone, which can't verify a project site's subpath, and over a custom scheme alone); Windows registered by the installer, the review build by `join-protocol.ps1`; a link waits for the shell, then fills Join with a code (over joining with no step). |
| 2026-11-29 | Groups-only and the rest (16.6, picked by default): First steps' Use Salapiya for radio pair; section keys `hide:money`, `hide:debts`, `hide:life` (over reusing Debts and loans, which would hide Debts for anyone who unticked it); What to show's Sections; Windows' Overview as the Groups tab alone; Android's dock at its usual width with three slots; the Wide view's orientation button in its header; the dock's current section goes to its start without asking, and the sidebar does the same before folding. R18 and R19 are written in as built, waiting for my approval. |
| 2026-11-29 | My review of 16.6: a code for one person who isn't registered, so a link can take their place too. Picked in the banner: in at once with an admin's Undo for 7 days, the Google email shown to admins only, a Took a place card and a bell row. Built the same day; its migration applied the same day; R18's extra line waits for approval. |
| 2026-11-29 | My review of 16.6: First steps gets presets (Money and tasks, Just groups, Life only, Everything) as chips over the ticks, Money becomes a tick that Debts and Credit cards need, and a phone without Money opens on the first section that's on. Built the same day; R19's wording follows. |
| 2026-11-29 | Added milestone 16.7, Credit & Installments (3.21), before Releasing 0.8, from my answers that day: Money's Cards becomes Credit & Installments (Credit on a phone), over "Cards and pay later", Pay later and Credit; pay-later accounts set up once with months per purchase (1, 3, 6, 12, 24 or any); spending on the day, over spending as I pay; Pay ‹month› logs one payment, over a Paid tick; the monthly report like the plan's, with Debts' loans as rows; old SPayLater debts left as they are; the group plan's accounts change the same way, existing ones kept with Merge. Rule R20 for approval. |
| 2026-11-29 | Approved Joining and groups-only (16.6) with its review changes, and committed it. R18 and R19 are approved in the wording now in DOMAIN_RULES, PRODUCT_AND_FEATURES, ARCHITECTURE D09 and DESIGN_SYSTEM §2. Next: 16.7 Credit & Installments. |
| 2026-11-29 | Credit & Installments (16.7), the milestone's plan approved with R20's wording: values on the records that exist rather than new types; interest and fees charged on the purchase day as their own charge; a card month with a statement counts the statement; the layouts in DESIGN_SYSTEM's decision log, with a purchase's Months as a dropdown and the report folding each account to its terms (my asks). Built the same day, all five stages; one migration for me to apply. Waiting for my review. |
| 2026-12-01 | Approved Credit & Installments (16.7) with its review changes, and committed it: Credit in Debts, help on every form field, fields and buttons lined up, Custom months in an account's setup only, Months as chips and How it's paid segmented on every purchase form, a pay-later provider as a dropdown, and First payment stacked on a phone. Both migrations are applied (`20261129006500_p8_credit_terms` on 30 November, `20261130006600_p8_plan_bill_day` on 1 December). Next: Releasing 0.8 (19). |
| 2026-12-01 | Releasing 0.8 (19), my picks: README screenshots from the demo through the test; a PR to `main` with CI green first, merged with a merge commit; the updater pre-release and the two-account checks before publishing; and the one gap 16.7 left, changing a purchase's months, built first as its own Change months action (over leaving it as a known gap). |
