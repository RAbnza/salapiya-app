# Design system

This is Salapiya's design system (Windows and Android, one Flutter codebase). Every UI change follows it, new features included. When a change needs a rule that isn't here, add it here first, then build it. Every screen, new or changed, builds to the [Section screen standard](#section-screen-standard-the-overviews-quality-bar): the Overview is the quality bar. I built every real-use screen to it during the UI redesign, which I finished on 2026-11-03; the decision log keeps that history.

The pre-redesign design system, including its research and history, is archived at [archive/DESIGN_SYSTEM_pre-redesign.md](archive/DESIGN_SYSTEM_pre-redesign.md). It is not a rule source.

**Scope.** It covers the real-use screens (the `production` code paths: `lib/app`, `lib/finance`, `lib/shared`, `lib/life`, `lib/local`, `lib/connected`, `lib/design_system`, `lib/profile`, `lib/onboarding`, and the section frames under `lib/features`, as `consistency_sweep_test` lists them). Demo and gallery screens (`lib/features/*` demo branches, `lib/gallery`, `lib/prototype`) must keep compiling and working, but they are not polished. Models, domain rules, calculations and data follow their own documents (DOMAIN_RULES, DATABASE, ARCHITECTURE); a screen that needs them changed waits for that change to be approved.

## Contents

1. [Design principles](#1-design-principles)
2. [Platform adaptation (Android vs Windows)](#2-platform-adaptation-android-vs-windows)
3. [Tokens](#3-tokens)
4. [Spacing and alignment rules](#4-spacing-and-alignment-rules)
5. [Component rules](#5-component-rules)
6. [Form help pattern](#6-form-help-pattern)
7. [Wording glossary](#7-wording-glossary)
8. [Dashboard data inventory](#8-dashboard-data-inventory)
9. [Decision log](#9-decision-log)

## 1. Design principles

1. **A tracker, not a bank.** Salapiya records money activity that happens elsewhere. No label, icon or flow may suggest that the app lends, borrows, pays, sends or holds money. See [§7](#7-wording-glossary).
2. **Calm canvas, purposeful surfaces.** One quiet canvas color. Cards sit on it at one surface level, and overlays (menus, dialogs, sheets) sit one level above. No card inside a card. Every card has one clear job and a title that names it.
3. **One focal value per card.** A card leads with one large value or one chart. Its label is small and muted, and its context line (period, what's included) sits below. Secondary values are smaller and grouped.
4. **Rhythm you can measure.** All spacing, radii, type sizes and colors come from tokens. Gaps between cards are equal. Edges line up across a page. Text is centered vertically in its container and never touches a border. See [§4](#4-spacing-and-alignment-rules).
5. **Color carries meaning.** Purple is the brand and primary-action accent. Status colors (success, warning, error, information) mean status only. Charts use a separate series palette. Meaning never depends on color alone: pair it with an icon, a label or a pattern.
6. **Plain words, help in place.** Say what a thing does in everyday language. When a field or option needs explaining, explain it next to that field ([§6](#6-form-help-pattern)), not in a manual or a pop-up wall of text.
7. **Exact and honest.** Money is shown exactly: full centavos, no `1.2K`-style abbreviation in balances, reviews or totals. Use tabular figures and right-align amounts in columns. Unknown is "Not available yet", never `₱0.00`. Sync state ("saved on this device", "synced") is kept separate from business state (e.g. "waiting for the recipient to confirm"). No fake success and no timer-based "Saved".
8. **Native on each platform, one system.** Windows and Android share components and tokens. Layout and input adapt to the platform ([§2](#2-platform-adaptation-android-vs-windows)).
9. **Accessible by default.** Touch targets are at least 48×48 where touch is possible. Layouts work at 200% text scale without truncating money. Everything works by keyboard with a visible focus ring. Focus is trapped in modals and returns to the trigger. Screen-reader labels are complete. Windows high contrast and reduced motion are respected. Contrast is at least 4.5:1 for text and 3:1 for essential non-text indicators.
10. **Restrained motion.** Hover and press feedback take 100–120 ms. Menus and disclosures take 120–160 ms. Panels take at most 220 ms with ease-out and no bounce. No decorative or looping animation, no animated money values, no shimmer. With reduced motion on, all of these are instant.
11. **Third-party brands follow their owner's rules.** Sign-in and other provider buttons (e.g. Google) follow the provider's official branding, not the Salapiya theme.
12. **Brand stays.** The Salapiya logo and name do not change. Purple stays the accent. Use existing logo assets only; never recolor or redraw them.

### What makes the reference designs feel premium

Distilled from `apps/salapiya/assets/references/` (principles only, not copies):

- **Surface hierarchy:** a soft neutral canvas, white (or near-black) cards with a hairline border or one soft shadow, and no heavy outlines.
- **Equal geometry:** cards in a row share height, padding and radius, and the gutters between them are identical.
- **Hierarchy through size and weight, not color:** large confident numbers, small muted labels, and very few bold weights.
- **Density with breathing room:** generous outer margins and page gutters, tight and consistent grouping inside cards.
- **Data is the decoration:** small bar or line charts, progress bars and status pills instead of illustrations or banners.
- **Table-like lists:** aligned columns, right-aligned amounts, a subtle divider between rows and a quiet hover state.
- **Pill controls:** segmented period filters (Week / Month / Year) and small status pills with an icon and a label.
- **Integrated chrome:** the top bar belongs to the app (brand, navigation context, actions), not to the OS.
- **One accent moment at most per screen:** a single tinted or gradient focal card, never several.

## 2. Platform adaptation (Android vs Windows)

Layout adapts to **available width and text scale**. Platform decides **input and chrome**.

| Width class | Range (logical px) | Navigation | Content columns |
| --- | --- | --- | --- |
| Compact | < 600 | Android bottom dock; Windows: a menu button ("Go to") opens the destination chooser | 1 |
| Medium | 600–999 | Sidebar as a rail, `Space.railWidth` 64 (icons, tooltips, flyouts); it doesn't expand | 1–2 |
| Expanded | 1000–1439 | Sidebar, `Space.sidebarWidth` 224; collapsible to the rail for the session | 2–3 |
| Wide | ≥ 1440 | Same as Expanded | Up to 4; content max width 1280 (`Space.contentMaxWidth`) |

At text scale ≥ 150%, drop one column class.

| Concern | Windows | Android |
| --- | --- | --- |
| Window chrome | A custom title bar across the full window width, above the sidebar and the app bar ([below](#windows-title-bar)). The native caption is removed; the sides and bottom keep the native frame. | System status bar. Top app bar with the section title, search, the bell, Hide amounts and the profile button; a status row with the sync pill only when sync has something to say (since 0.8; [Android parity](#android-parity-with-the-windows-title-bar)). |
| Primary navigation | Sidebar panel flush with the window's left edge: logo, profile card, Go to, six destinations (Overview, then Money, Debts, Groups, Life and History) with their tabs, Needs attention, utilities ([App shell](#app-shell)) | Floating bottom dock: Money, Debts, Groups, Life and History, then New as its last slot (since 0.8, rule R11). No Overview; the app opens on Money. |
| Back / forward | Title-bar buttons, Alt+← / Alt+→, mouse back/forward buttons | A ← at the start of the app bar away from a section's start, and the system back gesture or button: the section's start, then Money's, then leave; never into another section; no forward (since 0.8) |
| Tabs | Click, or the keyboard on the tab row | Tap the tab row, or swipe the content sideways (`SwipeTabs`) |
| Location | Breadcrumb in the app bar, below the title bar (Section › Tab › Page) | Screen title in the app bar (the dock's names on phones); tabs below it |
| Create actions | "New" menu button in the shell header (Ctrl+N), in headed sections | New, the dock's last slot, opens a bottom sheet, grouped under headings |
| Info control ([§6](#6-form-help-pattern)) | A tooltip on hover and keyboard focus; a click pins it as a popover | Tap opens an anchored popover |
| Dialogs | Centered, width-bounded modal | Centered dialog for confirmations; bottom sheet for choices and short forms; full-screen page for long forms |
| Forms | Centered column, max width bounded | Full width, scrolls, keyboard insets respected |
| Row density | Single-line rows may be 40 px when pointer-only; hover state on rows | Rows at least 48 px; no hover |
| Hover | Required on every interactive element | Not used; pressed state only |
| Keyboard | Every action reachable; Esc closes the top overlay; Ctrl+N opens New; Ctrl+K opens Go to; Ctrl+H hides or shows amounts | Hardware keyboard works; not required to be optimized |
| Go to, bell, calculator | Title bar: the Go to field, the bell's menu, the calculator's popover | App bar: search's full-screen page and the bell's sheet; the calculator is New's last row |

### App shell

`lib/app/shell.dart` and `lib/app/shell_navigation.dart`, built from the kit.

- **Destinations:** Windows has Overview, Money, Debts, Groups, Life and History; Android has Money, Debts, Groups, Life and History (since 0.8, rule R11). Section tabs stay inside each section; History's chips are its tabs to the shell, so the breadcrumb reads "History › Debts". Groups was called Shared Expenses until 0.8 (rule R8); only the words changed, and `AppDestination.shared`, its routes and tables keep their names.
  - **Android has no Overview.** `ShellNavigation.home` is Money and `hidden` holds the Overview, set on the shell's first build: the app opens on Money, the dock and Go to leave the Overview out, its slot in the stack isn't built, and a link to it (Help's Show Getting started, say) lands on Money.
- **Profile and Settings:** two pages, not destinations, that were one page called "Profile and settings" until 0.8 ([Profile and settings](#profile-and-settings)). **Profile** is who this profile is, its account and its sign-ins: Profile, Connection, Devices. **Settings** is how the app behaves on this device and keeping a copy of its data: General, Notifications, Backup & Recovery, Help. They don't stack: opening one closes the other.
  - Windows: the profile card at the top of the sidebar opens a menu: Profile, Connection, Devices (the demo's has only Profile). The sidebar footer's Settings opens Settings › General, and Help opens Settings › Help. The rail's icon cells do the same.
  - Android, and Windows below 600: the button with the profile's initial opens a sheet (picked 24 November): the picture (the initial, 64 round, where the profile picture milestone puts a photo) centred, the name under it, the sync pill (`SyncStatusButton`, opens Connection) centred under that; then Profile, Connection, Devices, a section line (`SectionRule`), Settings, Backup & Recovery and Help, one chevron each; then "Salapiya ‹version›" in small text. The sheet has no title of its own: the name heads it.
- **Shell header:**
  - **Windows with the sidebar: the app bar.** It is `Space.appBarHeight` (56) tall on `surface`, with a hairline divider below, and level with the sidebar's logo row.
    - Left: the breadcrumb (`ShellBreadcrumb`), with chevrons between segments. Earlier segments are muted and go back; the last one is the current place.
    - Right: New. Go to and the sync state are in the title bar. Hide amounts and the profile live in the sidebar.
    - Without the custom frame (an older runner, or tests that don't turn it on), the app bar keeps the original shell layout: the Go to field (224 wide; a search icon at Medium width) before New, and the sync line in the profile card.
  - **Android, and Windows below 600:** the app bar, then the status row ([Android parity](#android-parity-with-the-windows-title-bar)). Windows below 600 keeps its menu button for Go to and New, and the title bar has the bell, Hide amounts and the sync state, so the header adds neither the bell nor the status row; without the title bar it shows both.
  - A 12 bottom gap keeps the header clear of content scrolling under it.
- **Windows sidebar** (`ShellSidebar`), modelled on my reference images:
  - **Panel:** `surface` on the canvas, flush with the window's left, top and bottom edges. It has square corners and a hairline (`divider`, or `text` in high contrast) along its right edge. I deferred Mica when I built the title bar, so the panel stays solid.
  - **Collapse:** a panel icon button beside the logo; on the rail it sits under the logo mark. The glyph has two states: a panel outline whose chevron points in ("Collapse sidebar") or out ("Expand sidebar").
  - **Corners:** highlights, the profile card, the Go to field and the theme switch use `Radii.nav` (6).
  - **Metrics:** these are compact, like Windows 11 navigation.
    - Rows are `Space.navItem` 36, 4 apart; tab rows are `Space.navTab` 32.
    - Icons are `Space.navIcon` 16; the avatar is `Space.navAvatar` 28; the Go to box is `Space.navSearch` 32.
    - Labels use `NavType.label` (13 / 18, regular; medium when selected). Tabs use `bodySmall` (12 / 16). Eyebrows use `labelSmall`.
    - Horizontal padding is 12 and vertical padding 16.
  - **Top, fixed:** a logo row as tall as the app bar (56). The logo (32 tall) is on the left and the collapse button on the right.
  - **Then, scrolling when the window is short:**
    - **Profile card:** the initial and the name on one line. It opens the profile menu. The sync state is in the title bar; without the custom frame, the card shows it on a second line with its icon.
    - **The six destinations.** A separator (12 above and below) splits Overview, the dashboard, from the working sections. History is the last row and has no tree. Money, Groups and Life show their tabs under them, joined by a crisp hairline tree. Only the current section is open (an accordion). Pressing it again folds its tabs. A tab row goes straight to that tab. The selected tab's fill stops short of the panel edge.
    - **Quick create** (with the title bar): the current section's first three New actions as rows, one click each, the Windows counterpart of Android's New. Since 0.8 every New starts with Log expense and Log income, so it's those two and the section's first: Log a transfer on the Overview, Money and History; Log a debt payment on Debts; Add shared expense on Groups; Add task on Life. Hidden on the rail.
    - **Needs attention** (without the title bar; with it, these rows are in the title bar's bell): rows built from existing counts, each going to where it's handled: "N payments to confirm" (Groups › Payments), "N waiting to sync" (Money, Life and group changes, as the sync status counts them; Profile › Connection), "Sync needs you to sign in" (signed out) and "Sync needs review" (Profile › Connection). With none, it shows "Nothing needs attention". Groups also shows the to-confirm count as a badge in both cases.
  - **Bottom, fixed:**
    - Settings (opens Settings › General) and Help (Settings › Help). Without the title bar, Hide amounts (a small switch) comes first; with it, Hide amounts is in the title bar.
    - Then a full-width Light | Dark switch, with an icon and a label on each segment. It shows the theme in use, including what System is giving. Choosing one sets the profile's theme. System stays available in Settings › General.
  - **Selected item:** a `subtle` fill and a medium-weight `text` label. Only the icon is `primary`. High contrast adds a `text` outline.
  - **Rail:** 40 × 40 icon cells with tooltips. The profile initial opens its menu. Sections with tabs open a flyout beside the item. It has a header (the section's icon and name), then the tabs on the same tree line as the expanded sidebar, with the current tab highlighted. The flyout is level 2, with a `control` radius and a hairline border. The badge sits on the icon. The footer is icon cells: Hide amounts (only without the title bar), Settings, Help, and the theme (switches to the other one).
- **Go to (Ctrl+K) and search:** a dialog near the top of the window on Windows, and a full-screen page on Android, from the same entries (`goToEntries`, filtered by `goToMatches`). Typing filters; Enter opens the first match of what's typed. It lists the sections this platform has, every tab ("Activity · Money"), the create actions (one per label) a Profile group (Profile, then Connection and Devices on a real profile) and a Settings group (Settings, Notifications, Reminders, which says "Settings › Notifications" since that's where Life's old tab went, Backup & Recovery on a real profile, and Help). A tab that isn't on show ([What to show](#profile-and-settings)) isn't listed, in Money or Life. It opens from the title bar's Go to field (a search button at Medium width), from the header's menu button on Windows below 600, or from the app bar's search button on Android.
  - **Records too** (since 0.8, F20). Once something is typed it also lists what I did, from History (`historyResults`): the first five matches under "In History", each with what I did, its part and its amount, then "See all N in History", which opens History with the same words. Windows lists places first and records under them; Android's page lists records first. Enter still opens the first place that matches, on both, and a record only when no place does. With the field empty it's places only, as before. "Nothing matches" says search finds places and what I did, not amounts.
- **Pages:** they open on a navigator inside the content area.
  - Windows: the sidebar and header stay visible.
  - Android: the app bar and dock hide while a page is open.
  - Dialogs, sheets and pickers open on the root navigator; `showAppSheet` uses it, so sheets cover the dock.
- **Choosing a destination with a page open (Windows)** closes the pages first. A page that refuses, such as one with an unsaved draft, keeps the user where they are.
- **Overview links** go to the section and tab that hold the source, e.g. "View accounts" opens Money › Accounts. They no longer push a second copy of the section. Entity details (a debt, a bill, a transaction) still open as pages.
- **Menus in a page open in the app's overlay** (`useRootOverlay`, since 0.8): `CardMenu` and the sections' own menus. In the content navigator's overlay, a menu opened low on a phone page fell behind the dock.
- **Back:**
  - System Back and Esc close the top page.
  - On Android (picked 24 November, Phone-first sections), Back has a limit: it goes to the section's start (its first shown tab, History's All chip; `startOf`, `atStart`), then to Money's start, then the app leaves. It never steps back into another section: the dock does that. The app bar's ← shows only away from a section's start and does the same; on a start the Salapiya mark takes its place. Pages hide the app bar and keep their own ←, and closing a page comes first. Before Phone-first sections, Back on any section went straight to Money; for a day in its first build it stepped back through history as Windows' Back does.
  - On Windows, Alt+← and the mouse back button go back through the history; Alt+→ and the mouse forward button go forward.
- **History:** it holds destination and tab changes plus open pages, up to 50 steps. Forward only redoes destination and tab changes; it never reopens a closed page or form. Opening a page clears Forward.
- **Create actions** use the glossary labels: "Log expense", "Log income", "Log a transfer", "Log a debt payment", "Add a debt", "Log a new loan", "Add task" and "Add event", per destination. The Windows menu opens with its first item focused, so Esc and the arrow keys reach it before an open page.
  - **Groups** (`newGroupsFor` in `shell.dart`, since 0.8): each destination's actions come in groups, each with a heading. The + sheet, the New menu, Quick create, Go to and the Windows header's quick actions all read them, flattened where a list is wanted (`newItemsFor`). A section with one group shows no heading.
  - **Log expense and Log income come first in every New** (since 0.8, F12): Debts, Groups and Life open with a Log group of those two, then their own under the section's name. Windows section headers keep only their own actions (`ownItemsFor`).
  - **What each section offers.** Each action opens the form that already exists in its tab; actions for later features join with them.
    - Overview and History: Log expense, Log income, Log a transfer, then on the Overview Log a debt payment, Split a bill and Add shared expense, and on both Add task.
    - Money:
      - **Log:** Log expense, Log income, Log a transfer, Log a card payment, Log a debt payment, and Split a bill while groups are on (since 0.8: a phone has no Overview, so Money's + is how a phone reaches it).
      - **Plan:** Add a budget, Add a goal, Add a recurring item.
      - **Cards and accounts:** Add a card, Add account.
      - **Import and files:** Import a file, Attach a file.
    - Debts: Log, then Log a debt payment, Add a debt, Log a new loan.
    - Groups: Log, then Split a bill (since 0.8, [Quick split](#shared-expenses-groups-home-payments)), Add shared expense, Log a payment between members.
    - Life: Log, then Add task, Add event, Add to groceries, Log what you ate and Add a recipe (since 0.8, while Meals shows), Add a learning goal, Add a book and Add an application while their tabs show. Add to groceries (since 0.8) is one field in a sheet or dialog: "Adds to ‹next trip›", or "Makes a list called Groceries" when none is open. Search also offers it for what's typed: Add "eggs" to groceries, with open lists holding the words under "In Groceries".
  - **Money's labels** are its forms' own titles ("Add a goal", "Add account"). Money's rows open through `moneySourceOf`, so they're the same forms as Money's own header and cards. Money no longer offers Add shared expense or Add task: Groups, Life and the Overview do.
  - **Headings** are the bell panel's eyebrows: `labelSmall` in `secondary`, upper case, headings to screen readers and never a focus stop.
  - **New's sheet** (Android, `showNewSheet`): one scrolling list. A heading over each group (none for a section with one group), then a section line and **Utilities** with Calculator, always last (picked 24 November; more tools join it later). Cancel stays fixed. Money's is long, so it opens on Log expense, Log income and Log a transfer under Log and Add account under Cards and accounts, then More, which shows the whole list in place, every group under its heading and nothing twice; Fewer closes it.
  - **The New menu** (Windows, `newButton`): the same groups as sections, a heading over each and a divider between them. Ctrl+N still focuses the first item, and the arrow keys pass over the headings.
  - Go to keeps one entry per label.
- **What to show** (since 0.8). The shell follows it everywhere a tab or an action is listed.
  - `sectionTabs` reads `moneyShownTabs` and `lifeShownTabs`, so the sidebar tree, the rail's flyout and Go to list only the tabs on show.
  - `newGroupsFor` leaves out an action whose tab or topic isn't on: Log a card payment and Add a card without Cards; Plan's group without Planning; Import a file and Attach a file without their tabs; and on the Overview, Log a debt payment without Debts and loans, Add shared expense without Bills shared with others, Add task without Tasks. A group left with nothing shows no heading. Each section's own actions always list: Debts keeps its three and Groups its two.
  - A link to a tab that isn't shown lands on the section's first shown tab (`shownTab`), as Life already did.
- **Launcher shortcuts** (since 0.8, S9; `lib/app/launch_actions.dart`). Log expense, Groceries and Add task, in the + sheet's words.
  - **Android:** long-press the app icon (`res/xml/shortcuts.xml`; adaptive icons, the brand violet on the launcher icon's background). `MainActivity` passes the action through the `salapiya/launch` channel: the one that started the app once, and later ones as they come. A start from Recents or a recreated activity never repeats it.
  - **Windows:** the jump list's Tasks on the taskbar and Start (`windows/runner/jump_list.cpp`), under the app ID its Start shortcut uses, which the runner now sets before the window opens. A task starts `salapiya.exe salapiya-action:‹name›`; with Salapiya open, the app_links plugin hands that to the open window, so no second window opens.
  - **What runs.** A shortcut waits until a profile's shell is open, then does what the + does: Log expense opens Money and the form (Add account first with no account; only Money before the first download finishes), Groceries opens Life › Groceries (Add to groceries when Groceries isn't on), Add task opens Add task. The same shortcut twice within two seconds runs once. Nothing is saved without me, and with App lock (17) it unlocks first.
- **Logging needs an account** (`needAccount` in `lib/app/getting_started.dart`, since 0.8). Log expense, Log income, Log a debt payment and Log a card payment with no active account open Add account first, with one line on top: "First, where does your money sit? A wallet or a bank account. You only do this once per account." After the save the wanted form opens in its place. Log a transfer needs two, so with one it asks for the other: "A transfer is between two of your accounts. Add the other one." Leaving Add account leaves the whole thing.
  - It's in `runNew`, so New's sheet and menu, Quick create, Go to and the Overview's chips all get it. Debts' own Log payment uses it too.
  - It steps aside in the demo, and during an unfinished first download, where "no account" can't be told from "not downloaded yet".
- **Dock (Android, `ShellBottomBar`):** since 0.8 the destinations and then New, an icon and the word, as the last slot (F21, F40). Nothing floats over the page, and New means the same thing in every section. It's centred and capped at `Space.dockMaxWidth`, in portrait and landscape alike.
  - **Labels** show while each slot is at least `slotMinWidth` (60) wide, so a 412-wide phone has all six; a narrower phone or large text drops them (icons and tooltips stay). New is an action, never "selected".
  - **Clearance:** the shell measures the bar and pads each destination by `pageBottom` plus its height, so the last item clears it.
  - The keyboard hides the bar.
- **Navigation state for the title bar:** `ShellNavigation.of(context)` exposes:
  - `destination`, `tab` and `pages`;
  - `breadcrumb`, a list of `ShellCrumb(label, onSelected)`: `onSelected` goes back to that segment and is null for the current one;
  - `canGoBack`, `canGoForward`, `goBack()` and `goForward()`.

  Sections report their tab with `ShellNavigation.reportTab(context, tab)`, which does nothing outside the shell. A page's breadcrumb label is its title (passed as the route arguments by `openDemoPage`), or a name derived from its route.
- **Routes:** there is no route table, and the only deep link is the OAuth callback, so nothing breaks. Every `RouteSettings.name` is unchanged, including `action/<key>`, which keeps the old action keys while the labels change. The only change is that Overview no longer pushes its `<section>/<source>` pages.

### Windows title bar

`lib/app/title_bar.dart` (the bar and the runner bridge), `lib/app/title_bar_tools.dart` (the clock), `lib/app/shell_tools.dart` (the bell, the sync status and Hide amounts, which Android shares), the kit's `calculator.dart`, `lib/app/window_chrome.dart` (where it sits), and the runner in `apps/salapiya/windows/runner/`. The decision log has the history; this is the current design.

- **One custom bar across the full window width**, `Space.titleBarHeight` (40), on `titleBar` with a hairline below the content column. The sidebar and the app bar start under it; the sidebar's logo row (56) stays level with the app bar.
- **It frames every screen.** `WindowChrome` puts it above the app's navigator, so welcome, loading and recovery screens have window controls too. Outside the shell, it shows only drag space and the window controls.
- **No logo or app name.** The logo stays in the sidebar.
- **Contents, left to right:**
  - **Left segment (date and clock):** as wide as the sidebar (224, or 64 on the rail), on `surface` with the sidebar's right hairline. The bar's bottom line stops at it, so the sidebar runs unbroken from the window's top edge. The clock is centered in the segment: a 16 clock icon, then "2:45 PM · Fri, 30 Oct" (`NavType.label`, tabular; the time in `text`, medium; the date in `secondary`). It updates each minute, and the time follows the system's 12/24-hour setting. On the rail it shows the time only, centered (`bodySmall`); below 600 there is no segment. It opens a read-only month calendar with today marked and "Open Life › Calendar".
  - Back and Forward: kit `AppIconButton`s (32), `Space.xs` apart, `Space.sm` past the sidebar's edge (or from the window's edge without one). They are neutral navigation chrome: `text` when enabled, `secondary` when there is no history; the tools on the right keep the accent. Tooltips "Back (Alt+←)" and "Forward (Alt+→)".
  - **Go to**, moved from the app bar. From 1000 wide it is the `GoToField`, `Space.goToWidth` (320) wide and centered on the window. It narrows rather than overlap either side and keeps at least 48 of drag space beside it. At Medium width it is a search button after Forward. Below 600 the header's menu button stays, because there it is the way to navigate.
  - Drag space: everything else.
  - **Bell:** a notification panel (`NotificationPanel`, 320 wide), the same on both platforms. The `primary` count badge counts what needs me and keeps its size at large text. The panel is headed "Notifications" with a settings button to Settings › Notifications (Android's sheet has it as its last row instead). Then two groups, each row a round tinted icon in its tone, a line, a second line, and a chevron:
    - **Needs you:** the existing counts (payments to confirm, waiting to sync, signed out, sync needs review), with where each is handled as the second line ("Groups › Payments", "Profile › Connection"). Since 0.8 (Updates) a newer version is its last row: "Salapiya 0.9.0 is available", information tone, "Settings › Help" as the second line, counted in the badge so a phone, which has no Overview, still shows it. It opens Settings › Help.
    - **Coming up:** what's overdue, then the next three days, from the Calendar's own rows (debt and card dues, recurring items, tasks, events, follow-ups), at most six, then See all (Life › Calendar, or Life's first shown tab). The second line is the kind and when ("Task · Due Fri 7 Nov"); no amounts.
    - With nothing in either: "You're all caught up". It replaces the sidebar's Needs attention group. I pulled this panel forward from the Notifications milestone after reviewing Sections and Settings (7 November 2026); that milestone still adds What may show, toast buttons and the newer sources.
  - **Calculator:** a popover with a keypad (C, Backspace, Copy, the four operators, digits, the decimal point, =). Typing works while it's open (digits, + − * / or x, Enter or =, Backspace, Delete or C, Ctrl+C, and the numpad); Esc closes it. Arithmetic is on exact fractions, left to right as in Windows' standard mode. A result that doesn't end within 10 decimals shows rounded to centavos and marked "≈" (DOMAIN_RULES §49: rounding is never silent); Copy puts the plain value (for example `416.67`) on the clipboard. It saves nothing. Hidden below 600.
  - **Hide amounts:** an eye button, "Hide amounts (Ctrl+H)" or "Show amounts (Ctrl+H)", reported as a toggle. It replaces the sidebar footer's row, the rail's cell and, below 600, the header's button.
  - **Sync status**, moved from the sidebar's profile card. It shows the connection's labels with an icon for each state: "On this device only" (lock), "Synced", "Syncing", "Waiting for connection", "Sync paused", "Signed out", "First download not finished" and "Needs review". The last two are in the warning tone. The demo says "Demo · " and the same words for the state its scenario shows. It opens Profile › Connection, or Profile in the demo. Below 600 it is icon-only, with the label in its tooltip.
  - **Window controls:** minimize, maximize or restore, and close (`CaptionButtons`, 46 wide, full height).
- **Not in the bar:** the logo and app name (they stay in the sidebar) and the breadcrumb (it stays in the app bar).
- **Colors:** see [§3](#charts-title-bar-high-contrast-and-legacy-colors). Close uses the system red on hover, an allowed exception to the purple accent.
- **Mica:** deferred. Flutter's Windows engine draws an opaque surface, so Mica would need an unsupported transparent surface. Translucent sidebar text also can't be contrast-checked against a wallpaper tint. The bar and the sidebar stay solid.
- **Opening:** the window opens maximized on every launch, not full screen, so the taskbar stays. Nothing remembers a window size. Restore Down goes to 1280 × 720.
- **Native frame (runner):**
  - `WM_NCCALCSIZE` moves the client top to the window's top edge. The left, right and bottom frame stay native, which keeps the resize borders, the shadow, Windows 11's rounded corners, Aero Snap, Win+arrow keys and Alt+Space. A maximized window gets its hidden frame back as top padding, minus one pixel on an auto-hide taskbar's edge.
  - Hit testing: the Flutter view is subclassed to return `HTTRANSPARENT` over the bar's drag space, the top resize band and the maximize button. The window then answers `HTCAPTION` (drag, double-click to maximize, right-click for the system menu), `HTTOP`/`HTTOPLEFT`/`HTTOPRIGHT` (not when maximized), or `HTMAXBUTTON`, which brings up Snap Layouts.
  - The app sends its regions after each layout, in logical pixels: the bar height, the maximize button and the interactive areas. The runner scales them by the window's DPI at hit-test time, so DPI changes and monitor moves need no extra messages.
  - The runner owns the maximize button's pointer input. It reports hover and pressed to the app, and maximizes or restores on release. Minimize and close are ordinary app buttons; every window command is posted as a system command (`SC_MINIMIZE`, `SC_MAXIMIZE`, `SC_RESTORE`, `SC_CLOSE`).
  - The runner also reports maximized and active. Glyphs turn `secondary` while the window is inactive.
- **Opt-in:** `main.dart` calls `WindowFrame.enable()` before `runApp`, and the native caption stays until it does. An older runner, the debug component gallery (a separate app) and widget tests keep the native caption and the original shell layout.
- **Dialogs and sheets** open below the bar. While one is open, the clock, back, forward, Go to, the tools and the sync status are inert; drag and the window controls keep working. The clock, bell and calculator popovers are menus, which close on Esc or an outside click.
- **Keyboard and screen readers:**
  - Tab order, in reading order: the clock, Back, Forward, Go to, the bell, the calculator, Hide amounts, the sync status, then the app. The window controls aren't in the Tab order, as with native caption buttons; Alt+Space reaches them.
  - Screen readers get named buttons: "Minimize", "Maximize" or "Restore Down", "Close", "Sync status, ‹label›", the clock ("Fri, 30 Oct, 2:45 PM. Open the calendar") and "Notifications, N need attention". The calculator's display is a live region.
  - The app's navigator, and the shell's content navigator, sit in semantics containers. Without them, a route's modal barrier hid the title bar, the sidebar and the app bar from screen readers.
- **High contrast:** the app switches to its high-contrast theme and the native border uses the system colors. Flutter doesn't expose the user's high-contrast palette, so the bar itself uses the app's high-contrast roles.
- **Back/forward history is UI-layer state** over the existing navigation (destination switches and pushed pages). Routes and route names do not change.

### Android parity with the Windows title bar

I approved this on 2026-10-30 and built it after onboarding. Android gets the title bar's features in its own places; there is no title bar on Android. Each part reads the same source as Windows: `goToEntries`, `notices`, `status` and `syncDetails` in `shell.dart`, and `NotificationsButton`, `SyncStatusButton` and `HideAmountsButton` in `lib/app/shell_tools.dart`, which show as compact pointer controls in the title bar and at touch size here. Tested in `test/shell_parity_test.dart`.

- **Five-second questions.** App bar: where am I, and how do I get somewhere fast? Status row: is my data synced, and are my amounts hidden? Bell: does anything need me? Go to: where do I want to go? Calculator: can I work something out without leaving what I'm doing?
- **What the standard doesn't cover here.** This is chrome, not a section, so there are no tabs, KPI tiles, charts, tables, grid, Show values, shareable views or accent card, and no demo sample of its own: it reads the shell's counts. Tokens, 48 targets, nothing cut at 200%, both themes, every state, the glossary, no wasted space, `ListEnd` on Go to's list and the sweep all apply.
- **App bar** (`_AppBarRow`, at least 48 tall): on Android a ← "Back" (48) first away from a section's start ([App shell](#app-shell) Back), and on a section's start the Salapiya mark (`BrandMark`, 24) in its place, so the name and logo are always one glance away (picked 24 November); the logo mark on Overview on Windows below 600, the title, then search, the bell, Hide amounts (while there's no status row) and the profile button, 48 each. Phones (Compact width) use the dock's names, so the bar keeps one row at normal text; since 0.8 they match the full names. A phone's History says only "History" whatever the chip, so it keeps one row (24 November); its chips show the part. Windows below 600 still says the chip ("History · Debts"). When the title doesn't fit beside the actions (at large text), it drops to its own line under them, with the logo staying on the actions' row. It never wraps inside a word or ends in "…".
- **Status row** (48 tall), since 0.8 only when sync has something to say (F6): waiting, syncing, paused, signed out, review, or a first download not finished. "On this device only" and "Synced" hide it (`statusQuiet`), and the eye moves into the app bar. When it shows: the sync pill (`SyncStatusButton`) at the start, with a 48 hit area, wrapping at large text, and the Hide amounts eye (`HideAmountsButton`, a toggle to screen readers) at the end. The pill opens Profile › Connection, or Profile in the demo. Its spare height under the pill is the header's bottom gap, and the page starts `Space.xs` below it, as pages do, instead of the page top (I changed this after a review: the date sat too far under the pill).
- **Search:** the search button opens a full-screen page on the root navigator: a back arrow and the "Search" field, focused, then one card per group, the last closing with `ListEnd`. Typed words bring "In History" first, then Sections, Tabs, New, Profile and Settings. Typing filters inside the groups and empty ones go; with no match it says "Nothing matches" and what search finds. Enter or a row closes the page and opens the place or the record. Back closes it and changes nothing.
- **Bell:** the same panel as Windows, as a "Notifications" sheet with Close; its last row is Notification settings.
- **Calculator:** New's last row, "Calculator", opens it as a sheet (`showCalculatorSheet`, the same one amount fields use, without Use result) with Copy and Close, the same exact engine and "≈" rule.
- **Date and calendar:** no clock (the status bar shows it). Since 0.8 there's no calendar sheet: it opened from the Overview's date, and I let it go with the Overview, since Life › Calendar is one tap on the dock and the bell has Coming up.
- **States:**
  - An unfinished first download: the pill reads "First download not finished" in the warning tone. Log expense, Log income, Log a transfer, Add shared expense and Log a payment between members open no form until it finishes, so the + sheet, Go to, the Windows New menu, Quick create and the quick actions don't offer them. Neither are Add account, Import a file and Attach a file, which Money itself offers only once its records are complete; a group left empty loses its heading. Debt, card, plan and Life actions stay.
  - Signed out: the pill says so and the bell adds "Sync needs you to sign in", which opens Connection.
  - Hidden amounts: the eye is crossed out and its tooltip reads "Show amounts".
  - A page open: the app bar, the status row and the dock hide, as before; pages have their own back row.
- **Windows below 600** uses the same header: with the title bar, its menu button, the title, New and the profile, and nothing the bar already has; without it, the bell and the status row too.
- **Unchanged:** no Forward on Android, New's sheet as Quick create's counterpart. Since 0.8 system Back steps through history as the app bar's ← does ([App shell](#app-shell)). Since 0.8 the sheet is grouped and New is the dock's last slot ([App shell](#app-shell)). Amount fields have the calculator button with "Use result" (`AmountField`, §5); Career's salary fields don't, because a salary has its own currency.
- **Ideas needing approval later:** Android launcher shortcuts and the Windows taskbar jump list (native code), and the Android 14+ predictive-back animation.
- **Demo build:** shows the app bar, Go to, the bell (a payment to confirm, plus review or waiting in those scenarios), the calculator, Hide amounts and each scenario's pill. It can't show the real sync labels (Syncing, Signed out, Sync paused), the pill opening Connection, or the signed-out row.

```
│ 9:41                  ▴ ▮ 100% │  status bar
│ Money           ⌕  🔔1  (A)     │  app bar (the eye joins it without a status row)
│ (☁ Waiting for connection)  👁 │  status row, only with something to say
├────────────────────────────────┤
│ 📅 Tue, 17 November 2026       │  Money's date row
```

### Overview dashboard

`lib/app/overview_dashboard.dart` (layout, tabs and sources), `overview_cards.dart` (cards), `overview_home.dart` (Summary's fourth row), `overview_life.dart` and `overview_groups.dart` (the Life and Groups tabs, since 0.8), `overview_controls.dart` (compact controls and tiles), `kit/charts.dart` (charts, moved to the kit when I built Debts), `overview_data.dart` (display-only derivations) and `overview_demo.dart` (the demo sample); tested in `test/overview_dashboard_test.dart`. Goal: within five seconds, where your money stands, what is due and what changed.

**Windows only since 0.8** (rule R11). Android has no Overview: it opens on Money, whose first screen carries Getting started, You owe and Needs you ([Money](#money-accounts-and-activity)). The Android date row, its dues pill and the calendar sheet went with it. The layout notes below that mention Android describe the stacked column a narrow Windows window uses. After my first review (2026-10-30) I reworked it to match my reference dashboards: compact sizes, KPI tiles with sparklines, mixed card widths, more widget types and tabs.

- **Header.**
  - Windows: a `PageHeader` with "Overview" and the long date ("Friday, 30 October 2026"). From 1104 wide the quick actions sit on the same row, right-aligned so they end at the content's right edge (the cards' and tab row's edge), centered on the title; they wrap from the end if needed. Narrower, they go under it.
  - **Quick actions** (Windows only): the shell's first four New items (Log expense, Log income, Log a transfer, Log a debt payment) as small outlined chips that open the same editors. On Windows with the title bar, the sidebar's Quick create repeats the first three.
- **Tabs** (`AppTabs`): Summary · Spending · Debts & Dues · Accounts & Activity · Life · Groups. Summary is the five-second view. Life and Groups (since 0.8, A fuller Overview on Windows) show only when they hold something I chose: Life when a Life tab is on in What to show or holds records, Groups when Bills shared with others is on and the shell has my groups. A tab change resets that tab's cards.
- **Notices**, under the tabs, only when they apply: "Still getting your records from your other device" (warning; "Your first download isn't finished" before 0.8); "N changes are waiting to sync" with available money including them (information, live region); "Sync needs review" with Review; since 0.8, after those, "Salapiya 0.9.0 is available" (information) with Install and restart, What’s new and Not now, which hides it for that version on this device while the bell and About keep it ([Profile and settings](#profile-and-settings) Help). Android has no Overview, so its only signs are the bell and About.
- **Getting started** (`lib/app/getting_started.dart`, since 0.8; tested in `test/getting_started_test.dart`). A new profile's first screen is one card, not four ₱0.00 tiles over a column of empty cards.
  - **The card** (`GettingStartedCard`, the accent): "Getting started · Three small steps." (two without Debts and loans). The steps are Say where your money is (Add account), Log something you spent (Log expense) and Add what you owe (Add a debt, with Skip). Only the next step has its line and its button; a done step keeps its title with a tick. Dismiss is in the corner menu.
  - **Ticks** come from what the Overview already reads: an active account, an expense in the snapshot Activity reads, a debt in the payoff list. Nothing new is counted.
  - **When it shows** (`GettingStarted.shows`). With no account, on any profile, it takes the place of Summary's tiles and cards. After the first account it sits above them until every step is ticked or skipped, then it marks itself done. A profile from before this build has no saved state, so it sees the card only while it has no account. Dismissed with no account, Summary is Money's one card ("No accounts yet", Add account). It never shows during an unfinished first download, because the counts aren't in.
  - **What you chose** sits beside it on a wide window (8 + 4): the five topics from the question with a tick or a dash, and Change, which opens Settings › General. Phones and narrow windows show the card alone.
  - **Saved** as profile preferences `started` (`open` when the profile is created, then `dismissed` or `done`) and `startedSkip`. Help's "Where do I start?" has Show Getting started, which sets it back to `open` and opens the Overview (Money on Android, since 0.8).
- **Summary:**
  - **KPI tiles** (`KpiTile`): an icon badge and label (every tile reserves the height of the tallest label in the set at its width, so values line up when one label wraps and another doesn't), the value (`MoneySize.tile`), a change line and a sparkline beside the value (under it when narrow). Captions stay ("Cash and bank · card credit excluded", "Refunds subtracted", "Borrowed money isn't income", "Debts through today · cards are separate").
    - **Available money** (the one accent card): sparkline of the closing balance of all accounts over the last 30 days; change since the end of last month.
    - **Spent this month:** sparkline of the running total; change against the same days of last month.
    - **Income this month:** sparkline of the running total; change against the same days of last month.
    - **What you owe:** sparkline of the last five month ends and today; change since the end of last month.
  - **Spending this month** (the wide hero): the total and its change, then a Daily | Running segmented control: a bar per day, or the running total (filled) against last month's (dashed) with a legend. Under the chart, a stat strip (`StatStrip`): Highest day, Days with spending ("23 of 30"), Top category and Last month by now. Exact values under "Show values".
  - **Due and overdue** (R1–R3), beside the hero: This week | This month and Calendar | List.
    - **Months ahead** (since 0.8, picked 26 November at my look at A fuller Overview): on This month, ‹ December 2026 › steps a month at a time, up to twelve ahead, with a small **Today** button (`ChipButton`, the calendar-today icon; screen readers and the tooltip say "Go to the current month") at the row's end once I've moved. The arrows and month take the room Today leaves, so Today ends at the card's edge and the month stays on one line: the row measures itself and uses the full name with a labelled Today when they fit, then "Dec 2026", then Today as an icon with the same tooltip (screen readers always hear the full month); This week has no arrows, and changing the period comes back to this month. A month ahead says "Due in December" ("Due in January 2027" in another year), lists everything due in it, keeps Overdue on top as this month does, and shows its calendar and List. Recurring dates not added yet are listed as **Expected** (a gray pill, "not added yet") at their planned amount, never in the total; a line under the figures says "Plus ₱… expected from N recurring bills not added yet" (without the amount while amounts are hidden). The same card in Debts › Schedule does the same, and Debts only leaves Expected out; Open as a page shows the month on show. On a phone, a swipe on the month's calendar changes the month (left for the next, right for the one before, stopping at this month and twelve ahead); a swipe anywhere else on the card still changes This week and This month, because the calendar's swipe sits deeper and wins only there.
    - Calendar: the calendar, Overdue on top and the day filter. Summary shows 4 rows per group before "Show all N"; the Debts & Dues tab shows 6. Overdue days are tinted rose as well as marked with the icon.
    - Calendar or List is chosen from a settings icon (`AppIconButton`, tooltip "Layout: ‹current›") in the card's top-right corner, which opens a menu with both (the current one checked). This week | This month stays a segmented control.
    - List (added in my second review, for sharing a screenshot): "This month · 1–31 Oct · as of Fri, 30 Oct", the totals plus "Total due" when something is overdue, then every item of the period in one table (Due date with "N days overdue", Item, Type, Status, Amount), sorted by date, with no row limit. Narrow cards show the same items as rows.
  - **Recent** (since 0.8 it reads History: the five newest rows from every part, Money, Debts, Groups and Life, with their part, closing with "See all in History") beside **At a glance**; then the fourth row. Outside the shell, with no History to read, it lists money as before.
  - **The fourth row** (since 0.8, A fuller Overview on Windows; picked 26 November from three arrangements): **Today**, **Groups** and **At home**, 4 columns each. Each shows only for what I chose in What to show, and the row closes up: two take 6 + 6, one takes the row. It replaced Next up in Life and the Groups card that listed what needed me.
    - **Today** (`TodayCard`): what's on today and what's late in Life (tasks, events, cook days, my group tasks), four rows, then "N more" to the Calendar. Money dues are left out, because Due and overdue lists them. It shows when Calendar, Tasks or Meals is on, or I have group tasks. "Nothing today" is an answer, so it has no button.
    - **Groups** (`GroupsSummaryCard`): payments to confirm (a count); changes to check, only when there are some (refused or restored group changes and linked records that changed, the things in the old card that need me; work waiting for others stays in the bell); each open plan's bar (two, then "N more plans"); and how many group tasks are mine. Counts and each plan's own figures only. "See your groups" opens the Groups tab.
    - **At home** (`AtHomeCard`): the next grocery trip ("Weekly groceries · Sat 28", "1 of 3 in the cart · about ₱…") when Groceries is on, and Food today against my target, with a bar, when Meals is on.
- **Spending:**
  - **Spending by category:** a donut (top five and "Other") with "Top category" in the hole, and a legend of each category's share and exact amount. Net-negative categories are left out of the shares.
    - Legend rows: the swatch and name are vertically centered beside the share and amount; the share sits over the amount, or beside it on one line when the legend is wide. Only under 192 × the text scale does the amount take its own line.
    - Hovering (Windows) or tapping (Android) a section selects it: it grows 4 outward, the hole shows its name, share and amount, and its legend row is highlighted. Legend rows select their section the same way (hover, tap, or Enter by keyboard). Leaving the chart or tapping its hole clears it.
  - **Budgets:** a half-circle gauge of the total used across budgets with a limit (warning tone when over), beside each budget's slim bar and line ("45.13% used", "₱X over", zero-limit). An empty state when there are none. Since 0.8 each row ends with its own period ("16 – 30 Nov 2026", "November 2026"), and a repeating budget has a Repeats pill by its name. The gauge still shows only when every budget shares one period and basis, so a twice-a-month budget beside monthly ones leaves the list alone.
  - **Largest expenses this month:** the five largest, as a table, closing with "N more expenses in Activity".
- **Debts & Dues:** Due and overdue beside **What you owe over time** (filled line, then a stat strip: Today, Since end of ‹month› with Paid down / Added, Highest; then "By debt": each debt with what you owe on it and a slim bar of its share); then **Debt payoff** as a table: the name with its pill on the same line (under the name only when both don't fit), a bar with one step per scheduled payment (a continuous bar above 24), the progress line, and what you owe.
- **Accounts & Activity:** an account card per active account (type icon, balance, 30-day sparkline, "Last 30 days"), a Card debt card ("Available credit ₱X, not money you have"), then **Recent** (10 money rows, closing with "N more in Activity").
- **Life** (since 0.8, A fuller Overview on Windows; the audit's layout, picked 26 November): the Calendar's four tiles (the same builder as Life › Calendar; Today opens the Calendar); **This week** (8), a row of seven day chips, Monday to Sunday (weekday or Today, the date, how many items; the chosen day tinted, today's weekday in the accent), over the chosen day's items as Life's rows (the kind's icon, the time or Due, a red pill when late), opening on today, six rows then "N more on the Calendar", and Open in Calendar beside the day's heading (the chips scroll sideways when seven don't fit); **Tasks to do** (4); **Groceries**, **Meals this week** and **Learning and books** (4 each); **Career: next steps** (6) beside **Coming reminders** (6). Each card shows only for a Life tab I chose or that holds records (Coming reminders when this device has any), and a missing card gives its columns to the others in its row.
- **Groups** (since 0.8, A fuller Overview on Windows; the audit's layout, picked 26 November): **Your groups** (7), a row per current group with where I stand in it (the same words as its Home), what's to confirm and its first plan's bar, opening the group; **Needs you** (5), every group's Home list (`groupNeeds`, the function Home uses), labelled with its group, six then "N more"; **Plan progress** (6), every open plan with spent, target and recorded; **Group tasks and lists** (6), my open tasks, then open lists and shopping lists. Each group's money is its own: no card adds groups together or to personal money (PRODUCT §13). It reads the shell's hub through `SharedHub.overview()`, which only reads (§8).
- **Uneven rows:** a card can center its content in the height its grid row gives it (`OverviewCard(centered: true)`): the header stays at the top and the space left is split above and below the content. `middle: true` centers the header and content together instead (Groceries' Add items). The Spending tab's category and budgets cards use it, so whichever is shorter doesn't leave a gap at its bottom.
- **"Show values"** sits 16 below the figures above it.
- **Tables** (`ActivityCard`, the dues list, the payoff table): columns when the card is at least 528 × the text scale wide; a list of rows otherwise. The amount column has one width per table, measured from its widest amount (`moneyColumnWidth`), so every other column starts at the same x on every row.
- **Sizes (dashboard only):** card titles `titleSmall`, captions `bodySmall`; KPI and chart totals `MoneySize.tile`; card actions are small links (`CardLink`, `labelMedium` in `primary` with a chevron); segmented controls (`MiniSegmented`) and quick-action chips look 32 tall. On Android every one of them keeps a 48 × 48 hit area (`TouchArea` adds transparent space around it). The rest of the app keeps its sizes.
- **States:**
  - An incomplete download shows "Not available yet" in every money value, list and chart; changes and sparklines are hidden.
  - Hidden amounts hide charts, the donut and every change line and sparkline ("Amounts hidden"); other values show "Amount hidden". At a glance leaves the amounts out of its sentences ("1 payment is overdue.") rather than say "Amount hidden" inside one.
  - Each card has its own empty state. Since 0.8 an empty card on a first screen has its one action: No activity yet and No spending this month offer Log expense, and No debts yet offers Add a debt. A "Nothing due" card has no button, because that's an answer, not an empty list.
- **Dates:** "Today" is `civilToday()` (Asia/Manila), with `debtDueStatus` for every row. "This week" is Monday to Sunday; "This month" is the calendar month. Period rows start today; anything earlier is only under Overdue. "Last month" covers the same days, stopping at its own last day.
- **Changes** (`ChangeLine`): an arrow and the change in whole basis points of the earlier value, shown with one decimal and rounded toward zero ("↑ 4.2%"), then what it compares with. Rises in available money and income use the success tone; rises in spending and what you owe use warning; no change is neutral. Since 0.8 there's no change line when the earlier amount is zero (`ChangeLine.between`), and a tile draws no sparkline of nothing but zeros: a profile with nothing to compare shows neither "New" nor "– 0.0%". Screen readers hear "Up 4.2% vs 1–28 Sep".
- **Snapshots:** money values, charts and sparklines use accepted history. Dues and debt progress use the Debts screen's records, which include waiting work.
- **Layout** (`DashboardGrid`, a 12-column grid by content width; at 150% text the width counts as two-thirds):
  - From 1104: tiles 3 columns each; hero 8 + dues 4; Recent activity 8 + At a glance 4; Today, Groups and At home 4 each; category 5 + budgets 7; dues 6 + owed 6; account cards 3 each; Life: This week 8 + Tasks 4, then 4 + 4 + 4, then 6 + 6; Groups: Your groups 7 + Needs you 5, then 6 + 6; tables full width.
  - From 688: tiles and account cards two to a row; the fourth row two side by side with the third under them; everything else full width.
  - Narrower, and always on Android: one column in priority order (Summary: tiles, At a glance, dues, hero, activity, Today, Groups, At home). Tiles and account cards pair up when the column is at least 336 wide.
  - Cards in a row match the tallest (`_EqualHeightRow`). The grid owns the gap.
  - **Narrow cards and large text:** row amounts, a card's header control and label amounts move below the text under 336 × the text scale, and a row's status pill moves to the end of the title's line, or below the text only if the title would have under 80 × the text scale left (640 for a header with a segmented control); the donut, gauge and tables switch to stacked layouts; segmented controls and the tab row scroll sideways rather than shrink text.
- **How it's worked out (14.5).** An ⓘ on each summary tile (Available money, Spent this month, Income this month, What you owe) and on Due and overdue, Debt payoff, Spending by category, Spending this month, What you owe over time, Budgets, Summary's Groups and At home, and on the Groups and Life tabs' Your groups, Plan progress, Groceries and Meals this week. A tile's parts show only where they add up to its figure exactly; Available money and What you owe send See every step to Money and Debts, whose cards hold each part. Group money stays per group: Your groups' lines are each group's standing as its Home says it, and each plan's spent of its target. Lists and counts (Recent, Largest expenses, At a glance, Today, Needs you, group tasks) have none. Budgets now takes Hide amounts and an unfinished download, so its gauge hides with amounts.
- **Demo build:** the same dashboard, filled by a sample profile replayed in memory through the real rules (`planLocal`), dated relative to today: three accounts that end today on the demo balances (₱29,300.75 in all, as Money shows), two months of spending and income, six debts (one due soon, one 3 days overdue, one paid off, one with no schedule, one closed by an early payoff, and one with varied amounts, a partial payment and a payment without a breakdown), a card statement due in 5 days and three budgets. Demo scenarios (empty, incomplete, waiting changes, review) and hidden amounts apply. Nothing is stored. The previous demo Overview layout and its files are removed.

### History

`lib/app/history_data.dart` (display-only: entries from each source, their order, words and filters), `lib/app/history_page.dart` (`HistoryFeed`, the page, `HistoryTable`, Recent for the Windows Overview, `showHistory`); tested in `test/history_data_test.dart` and `test/history_page_test.dart`. Since 0.8 (rule R11), a section on both platforms: a sidebar row on Windows, the last destination in Android's dock. Five-second question: "What did I do?"

- **What it lists.** Every money and debt record version, corrections and reversals each a row ("Logged an expense", "Corrected an expense", "Reversed a transfer"); every Life save ("Added a task", "Finished a task", "Logged progress on a book", "Moved an application to Interview"); and what happened in my groups, in the group History tab's words ("Tala added Rent"), under the group's name. An import's working steps and Career documents aren't rows.
- **Groceries** (since 0.8). A done list is one row under Life: "Finished shopping", the list and its store, and the logged expense's amount once Log this trip saved one. It sits on the day of its last tick. Ticks and list edits aren't rows: lists keep no per-change history. Search finds a trip by its store or any item on it. The row opens the list. Only while Groceries shows.
- **Days.** Newest day first, under "Today · ‹date›", "Yesterday · ‹date›", then dates; anything dated after today sits under one "Later" band on top, as in Activity. Money and debt rows sit under their record's own date, because the snapshot has no "logged at" time; Life and group rows sit under the day they were saved (Manila). Inside a day, rows with a time come first, newest first, then date-only rows, newest logged first.
- **Layout** (picked 17 November). The search field and the chips sit above one card, "By day", with a header row per day; 50 rows, then Show more · N left, then `ListEnd`. On Windows a `PageHeader` reads the heading and "As of ‹long date› · newest first"; on Android the app bar does.
- **A row.** Windows, a table: Part · What you did · Title · Amount. A phone, two lines: what I did over the title, and at the row's end the part over the amount, so every row's part lines up whatever its amount (fixed 20 November; the part sat at the end of the title's line, so it moved with the amount's width). No time: money records have only a date. A row opens the page it opens everywhere else (the record page, the Life item, the group's bill or payment, or else the group's History tab); one whose record is gone opens nothing.
- **Log again** (since 0.8, S1). On a real profile each row has a ⋯ slot at its end (`HistoryTable.menu`, `HistoryFeed.menus`): Log again and Open on money rows that can be logged again, the space empty on the rest. The Windows Overview's Recent has it too; By part doesn't. See Money: Accounts and Activity.
- **Chips** (`MiniSegmented`): All · Money · Debts · Groups · Life, each only while its part is on in What to show (Money and Life always). A part that holds records is on, so every row still lists under All. The chip is the shell's tab for History: the heading and the breadcrumb read "History · Debts" and "History › Debts", and Back and Forward step through chips.
- **A look inside Money.** The doors that had their own lists open History on Money with a pill: Card history ("Cards"), Planning history ("Planning") and Money › Accounts' corner menu ("Imports"). The heading reads "History · Money · Cards"; the pill's ✕ shows all of Money.
- **By part** (the corner menu's Layout, By day or By part): a card per part with its newest rows and "See all in ‹part›", which picks that chip in By day. Two by two on Windows (6 + 6, five rows); stacked on a phone (three rows).
- **Search.** "Search what you did": every word has to be there, in any order and case, in what I did, the title, a money record's kind and category, the group's reason, or the part's name. Never an amount, so Hide amounts can't be worked around, and never Career's private fields (only the company and the role). One scan per pause in typing. The magnifier and Ctrl+K show the same matches ([App shell](#app-shell)).
- **States.** Hide amounts shows "Amount hidden" and drops the sign. During an unfinished first download Money and Debts rows wait, with the notice. A group I left shows nothing after the time I left. An empty History says "Nothing here yet"; a search with nothing says what search looks through.
- **Cost.** Each source gives cheap entries (part, day, time, order); words and amounts are made only when a row is shown or searched (`HistoryEntry.words`). Life's log is the one its controller already reads on every change, so History adds no query. The index is made again only when a source changes.
- **Not here:** Edit history stays on each record's page, and a group keeps its own History tab, which is shareable. History mixes private and group rows, so it has no shareable view.

### Debts

`lib/finance/debt_screen.dart` (the section, its pages and the local source), `debt_cards.dart` (cards), `debt_data.dart` (display-only derivations) and `debt_demo.dart` (the demo source); tested in `test/debt_data_test.dart` and `test/debts_dashboard_test.dart`. Five-second question: "What do I owe, what's next, and is anything late?"

- **Header.** Windows: a `PageHeader`, "As of ‹long date› · N debts", with the shell's three New items as chips at the right end. Android: one 48-tall row, the date and a pill ("N overdue", else "N due this week") that opens Schedule; the pill drops under the date when large text can't hold both.
- **Tabs** (`AppTabs`): Summary · Schedule · Payments on Windows; a phone has Summary · Schedule (`debtsTabsShown`, since 0.8, F23), and Payments' cards are a page there. They also show in the sidebar, the rail flyout and Go to, and take part in back and forward. The History tab went in 0.8: Your debts' corner menu has History, which opens History on the Debts chip.
- **Notices**, under the tabs, only when they apply: first download not finished; changes waiting to sync (Debts include them, so totals can differ from the Overview until they sync); sync needs review.
- **Summary:**
  - **KPI tiles:** What you owe (the one accent, with the change since last month end and a sparkline), Overdue ("N payments · oldest N days"), Next payment (amount, then the debt, date and "in N days"; "None" when nothing is scheduled, never ₱0.00; same-day payments are summed) and Due this month.
  - **Your debts** (8): every debt, most urgent first, then a finished schedule with money still owed, then Settled and Closed. A filter (All, Overdue, Upcoming, No schedule, Paid off; a debt is under exactly one besides All). Each row: the name over the lender, with the pill beside them, centred on both lines (since 26 November; it goes under them only when both don't fit, `OverflowBar`; a narrow Windows window's rows keep the pill on the name's line), `SegmentBar`, the progress line, the next payment, what you owe and a "Log payment" link.
  - **Due next** (4): overdue, then the next 5 rows, debts only, each with "Log payment". It closes with "N more on Schedule" or "That's everything".
  - **What you owe over time** (`OwedCard`, 7) beside **Needs your input** (5): set a schedule, check a varied amount, break down a payment. Hidden when there is nothing to do; the chart then takes the row.
- **A phone's Summary** (picked 24 November, Phone-first sections): **What you owe** (the accent) with one line, "1 overdue · next ₱2,000.00 Thu, 5 Nov" ("Nothing scheduled" when there's nothing), and the tile opens Schedule; its caption is behind ⓘ. Then **Your debts**: the name and what you owe, then the status in words ("Overdue 3 days", in the overdue tone) and the lender, then the next date and "4 of 6 logged" on a line of their own, so neither line wraps mid-way (24 November). No Log payment link under the row: the row opens the debt, whose page has Log a payment. Needs your input when there's something. A card of rows: **Payments you logged** ("12 payments"), which opens the Payments tab's three cards as a page (`DebtPaymentsPage`, `debts/payments`), and **History** (History on Debts), which replaces the corner menu. **Charts**, folded, with What you owe over time. Overdue, Next payment and Due this month aren't tiles, and Due next isn't on a phone: Schedule has it. A narrow Windows window keeps its own column.
- **Schedule:** **Due and overdue**, the Overview's card, months ahead included (Debts only leaves Expected out). Its corner menu picks Calendar or List, All dues or Debts only, and "Open as a page". Calendar sits at 7 beside **Upcoming by month** at 5; List takes the full width with the chart under it.
- **Shareable list:** the Overview's list view (`DuesList`): the period heading with "as of", the totals, every item with no row limit. "Open as a page" (`DuesListPage`) shows only that, so an Android screenshot has no tabs, dock or + button.
- **Payments:** **Paid over time** (7, a bar per month for six months with this month, last month and paid down) beside **Payments to break down** (5), then **Payments you logged** (date, debt, paid from, applied to, breakdown, amount; 25 rows, then "Show more"; "Payment history" before 0.8).
- **Every debt record with its earlier versions** is History › Debts since 0.8; its rows open the record page, which keeps Correct and Reverse.
- **Debt details** (`NativeDebtDetail`, a `SectionPage`): the name, pill and "Lender · Type", then "Log a payment" and a More menu (Edit details first, then Edit or Set schedule, Update amounts, Break down a payment, Log a lender charge or waiver, Log an early payoff, View record). Below: **Payoff** (the page's accent, 8) beside **About this debt** (4), then **Payments**, one row per scheduled payment, and **Payments you logged**. On a phone About folds into a closed **Details** card at the end, with "Lender · Type" as its line (since 0.8, F16). Closed and settled debts offer no new payment. Since 0.8 Edit details changes the name, lender, type and notes, also on a debt with a schedule or payments; the page, the lists and every row that names the debt read the new labels.
- **Display states** (`DebtProgress`, also used by the Overview). Closed: a payoff is on record, with or without a schedule. Settled: nothing owed and nothing open. Schedule finished: every scheduled payment is logged but money is still owed. Otherwise the `DebtDueStatus` label.
- **One payment** (since 0.8, R6; `DebtProgress.onePayment`). A debt paid back in one go says when, not a count: Your debts' row reads "One payment on Thu, 3 Dec" in place of "Next …" and "0 of 1 logged"; Payoff's line is "One payment on Thu, 3 Dec · ₱5,000.00 left" ("One payment on Thu, 3 Dec" while amounts are hidden), then "Payment logged"; About this debt's How often is "One payment on Thu, 3 Dec", without Payment amounts and Each payment. Due and overdue lists it as one due like any other. History says "Set one payment". A "monthly, 1 payment" schedule saved before reads as it always did.
- **Tables** (`AppTable`): as §2 Tables, and they also turn into rows when the fixed columns leave the flexible ones under 48 × the text scale per share.
- **States:** an incomplete download shows "Not available yet" and no ₱ anywhere. Hidden amounts show "Amount hidden", hide charts, change lines and sparklines, and stop the progress line at "4 of 6 payments logged".
- **Dates:** the Overview's. "Next" starts today, so overdue rows are never next. Upcoming by month is this month and the next five; this month starts today and overdue stays separate.
- **Editors:** every Debts form is on the compact scale (§3) with `DateField`, `AmountField`, errors in place and plain labels. A new schedule (Set schedule, and the schedule part of Add a debt and Log a new loan) starts with **One payment or several?** (since 0.8, R6, picked 26 November), a segmented choice under the amount: One payment · Several, plus Not now in Add a debt and Log a new loan, which starts on it. One payment asks only "When is it due?" and says the amount: "One payment of ₱5,000.00: the whole debt." (the payments add up to the debt exactly, so it isn't asked; "One payment of the whole debt." while amounts are hidden). Several asks How often, the next due date, how many and how they're split, as before. Edit schedule lists One payment among the frequencies. A draft or a prefilled form from before answers the question from its frequency. Fields most people skip sit under "More details", and fields show only when they apply: Paid into for cash, Category for a purchase, charge and waiver fields by what happened. Negative balance consent appears only once the rules ask. Log a debt payment asks for the essentials and fills the rest of the same command from the answers; corrections keep every field. An early payoff fills the lender's amount from the payoff amount.
- **How it's worked out (14.5).** An ⓘ on What you owe (each debt's balance; on a phone "Debts through today · cards are separate" is the popup's first line, not a separate ⓘ), Overdue, Next payment and Due this month (what's left on each payment, with See every step to the Due and overdue page), Due and overdue, Upcoming by month, Paid over time, Payments to break down, and a debt's Payoff (scheduled, left on the schedule, logged so far, overdue; the Payments card under it is every step). No interest figure is worked out anywhere: a debt's balance is its ledger through today, so its line says so. About this debt has no ⓘ: its principal range keeps only its result.
- **Demo build:** the same screens from the Overview's sample (`demoSample`), so both agree. Demo scenarios and hidden amounts apply. Editors open the demo's own forms, and saving there doesn't change the sample.

### Money: Accounts and Activity

`lib/features/finance/presentation/money_screen.dart` (the section and its tabs), `lib/finance/money_dashboard.dart` (header, Accounts, Activity), `money_cards.dart` (cards), `money_details.dart` (account and record pages, Categories, Saved drafts, the local source), `money_data.dart` (display-only derivations), `money_demo.dart` (the demo source) and `money_editor.dart` (the forms); tested in `test/money_data_test.dart`, `money_dashboard_test.dart` and `money_form_test.dart`. Five-second question: "How much do I have, where is it, what changed, and does anything need me?" This covers Accounts and Activity; Cards, Planning, Reports, Import and Files are in the next section, under the same header and tabs.

- **Header.** Windows: a `PageHeader`, "As of ‹long date› · N accounts", with Log expense, Log income and Log a transfer as chips at the right end, on Accounts and Activity only. Android: the 48-tall date row, with no action buttons.
- **Where the app opens on Android** (since 0.8, R11; `MoneyHome`). Accounts carries what the Overview answered on a phone:
  - **Getting started** on top, the Overview's card and rules (`GettingStarted`, `GettingStartedCard`); with no account it's the whole tab, in place of "No accounts yet".
  - **You owe ₱… ›** closes the Available money card (`KpiTile.footer`, a `CardLink`), the figure Debts' What you owe tile shows. It opens Debts. No line with no debts; "What you owe" with amounts hidden.
  - **Needs you** is a row of its own right under it: the bell's Needs you, in a few words, with Coming up's overdue count ("1 overdue · 1 to confirm"). It opens the bell's sheet, and it goes when there's nothing.
- **Tabs** (`AppTabs`): the seven labels, unchanged, and since 0.8 only the ones on show (`moneyShownTabs`): Accounts and Activity always, the rest when they're turned on in What to show or hold something. A phone shows them as a row of pills that scrolls ([Tabs](#tabs-apptabs)). There is no third tab layer: Accounts has Active | Archived in its table, and Activity has search, type and period.
- **Notices**, under the tabs, only when they apply: first download not finished; changes waiting to sync (balances here include them, so they can differ from the Overview until they sync); sync needs review.
- **Balances include waiting changes,** as Debts does: something just logged moves the balance at once.
- **Accounts:**
  - **KPI tiles:** Available money (the one accent, with the change since last month end and a 30-day sparkline), Money in, Money out (each against the same days of last month) and Due this week (the Overview's figure, overdue left out; "N due · M overdue" counts both), opening Debts › Schedule). Money in and out are cash movements, so a transfer between accounts counts only its fee, card purchases aren't counted and opening balances aren't movement. Together they explain the balance's change, which is why they differ from the Overview's Income and Spending.
  - **Where your money is** (8, or 12 with nothing needing attention): a table of Account, Share, This month and Balance, largest first, closing with a total that adds up: Archived accounts (when they hold money), Available money, then Card debt, which isn't counted. Active | Archived shows when an account is archived. `CardLink` Add account; a corner menu has Categories, Saved drafts and Imported history.
  - **Needs your attention** (4): accounts below zero, each account's newest balance check if it's unresolved, and saved drafts, each row going where it's handled. Hidden when there's nothing.
  - **Balance over time** (7) beside **Recent** (5, six rows, "See all" switches to Activity; "Recent activity" before 0.8). Since 0.8 each row ends in a ⋯ with Log again and Open on what can be logged again ([Log again](#money-accounts-and-activity)).
  - **A phone** (picked 24 November, Phone-first sections): Getting started; **Available money** (the accent) with "In ₱… · Out ₱…" as its line, "Cash and bank · card credit excluded" behind ⓘ (`KpiTile.info`) and You owe ›; Needs you; **Where your money is** as two-line rows (the name and balance, then the kind), its totals, then Needs your attention's rows at its end (`AccountsCard.after`), not a card of their own; **Recent**; a card of rows (Categories, Saved drafts, History on Money), which replaces the card's corner menu; **Charts**, folded, with Balance over time. Money in, Money out and Due this week aren't tiles on a phone. A narrow Windows window keeps its own column.
- **Activity:**
  - **Top band:** search, a period chip (This month, Last month, Last 90 days, All dates, Custom) and Filters (Account, Category, From, To; a dialog on Windows, a sheet on Android). Active filters are removable chips. Type sits below: All, Money out, Money in, Transfers, Cards, Debts, Adjustments.
  - **Search looks through every date,** whatever the period says: description, notes, reference, merchant, category, account and exact amount (no amounts while hidden). The period chip says "All dates" while searching.
  - **One row per record:** its newest version. A corrected record has a Corrected pill. A reversed one stays with a Reversed pill and is left out of totals. Earlier versions are in the record's Edit history. Budgets, schedules and other records that move no money aren't activity.
  - **Log again** (since 0.8, S1, picked 26 November). A ⋯ at the end of each expense, card purchase, income and transfer row (`RowMenu`, `logAgainMenu`) has **Log again** and **Open**; other rows keep the same space empty, so amounts line up. The same ⋯ is on Recent, History's rows and the Windows Overview's Recent, and Log again is in a record page's More menu. It opens the record's form (Log expense for a card purchase, with the card) filled in with its latest version's title, amount, category, account or card, a split's parts and a transfer's accounts and fees, under "Filled in from Wed, 25 Nov. The date is today.", and dated today. Notes, references, attachments and links aren't copied. It always goes through the full Review step, and it keeps no draft: an unsent Log expense draft stays as it was, and leaving with changes asks "Discard your changes?". Reversed records, group bills and the demo build have none.
  - **Dated list:** Later ("not in your balance yet"), Today, Yesterday, then each day, with the day's change at the end of its header. Space sets the days apart: 24 above a day's header and 4 below it, with hairlines only between the rows of a day. Amounts are signed; a transfer is unsigned with ⇄, or signed when seen from one of its accounts; a balance check reads "No money moved". 50 rows, then "Show more · N left".
  - **Shareable list:** the corner menu picks By day or List and has "Open as a page". The List has the period, "as of", the totals and every item, oldest first, with no row limit. Filtered to one account it's a statement: starting balance, a Balance column and closing balance. Reversed records, balance checks and records dated later aren't listed.
- **Account details** (`AccountDetailView`, a `SectionPage`): the name, a pill (Archived, or Below zero) and "Bank · BPI · Since 14 Oct 2026", then Log expense and a More menu (Edit details first, then Log income, Log a transfer, Check balance, Adjust account balance, Archive account), all prefilled. **Balance** (the page's accent, 8) beside **About this account** (4), then **Activity**, showing this account's own effect, with the statement in its corner menu. On a phone About folds into a closed **Details** card at the end, with the caption's facts as its line (since 0.8, F16). Archived accounts offer no new records.
- **Record details** (`RecordDetailView`): one page for every record, opened from Money, History, Cards, Planning and Reports. The description, a pill and "Expense · 29 Oct 2026 · Cash wallet", then the actions. **What this did** (the accent, 8) in plain words, beside **About this record** (4), then **Edit history**: every version with its reason, related refunds and adjustments, attachments, and "View details" for technical ids. Other sections' records show their fields there with plain labels (`recordFacts`). Since 0.8 a debt’s, card’s or account’s label changes are rows in the same Edit history list, above the versions and newest first: "Details changed", then the date, each changed label as was → now ("Name: Home Credit loan → HC phone loan"), and the reason. They carry no amount, because none changed. An account’s are on its opening balance record.
- **Categories** (`CategoriesView`): each row has its own ⋯ with Edit details and Edit history. A category has no record page, so Edit history opens a small page (`DetailHistoryPage`) with the same "Details changed" rows, or "No changes yet".
  - **What it offers** (`recordActions`, which reads what the rules will insist on, so nothing fails at Review): Correct transaction, Log a refund (only with a portion to refund) and Reverse transaction, and Log again (since 0.8) first in More on what can be logged again. A record with a refund or adjustment says to reverse that first. A Shared-linked record links to Shared Expenses. An earlier version links to the current one. A balance check offers Adjust balance to match, or Check balance when records changed since.
- **Display states:** an incomplete download shows "Not available yet" and no ₱ anywhere. Hidden amounts show "Amount hidden", hide charts, change lines, sparklines and shares, and never add a sign. Each card has its own empty state; no accounts shows one empty state with Add account.
- **Dates:** the Overview's. Records dated after today sit under Later and are left out of balances and totals, matching `balance(through: today)`. Balance over time is a closing balance per day for 30 days, or month ends then today for 12 months. "Last 90 days" is today and the 89 days before it. "This month" and "Last 90 days" have no end, so later records stay in view.
- **Logging faster** (since 0.8).
  - **One step** (F33, picked 26 November): a plain Log expense (from cash, a bank or a wallet, not split) or Log income saves from its details. Its review is one line above the button, "₱250.00 from Cash wallet · Food & drink · today" ("into" for income; "Amount hidden" while hidden), the button says "Log expense" or "Log income", and the caption is "* Required" without the steps. If the rules raise anything when it's tapped, it lands on its field as before and nothing is saved. A card purchase, a split, a balance going below zero (once the rules ask), a change that needs the latest records, transfers, corrections, reversals and Log again keep the Review step.
  - **A suggestion** (S2, picked 26 November): from two typed letters, one chip under "What was it for?" (`ChipButton`, the history icon) for the newest expense, card purchase or income whose title starts with them: "Jeepney fare · Transport · Bank". A tap fills the title, the category and where it was paid from or into (or the card); the amount is never filled, and nothing is filled without the tap. An archived account or a card that's gone isn't offered. It goes once the form already matches it. It's worked out from my records on the device; nothing is stored or sent (`loggedBefore`).
  - **The category used last** (F34): a new expense or income starts on the category of the newest one of its kind, else the first in the list (`lastCategory`).
- **Forms** (`MoneyEditor`, on the compact scale, §3): Log expense, Log income, Log a transfer, Add account, Add category, Check a balance, Adjust account balance, Adjust balance to match, Archive account, Log a refund, Correct transaction and Reverse transaction. Fields most people skip are under More details; the below-zero choice shows only once the rules ask, under the account it's about, including a separate fee account. Only Actual balance and Change to balance take a minus sign. Reverse asks only why. A correction of an opening balance or a linked adjustment offers no date, because the rules accept no other. Values start from `c.defaults` and every key stays in the command, shown or not, and draft keys are unchanged. If a save's answer is lost, the form checks the same command and never submits a second one.
- **`FinancialEditor`** is the demo build's now. `openFinancialEditor` sends those forms on a real profile to `MoneyEditor`; the demo's Shared, Cards, Planning, debt and Money forms stay as they were.
- **How it's worked out (14.5).** An ⓘ on Available money (each account's balance; on a phone "Cash and bank · card credit excluded" is the popup's first line, not a separate ⓘ), Money in, Money out, Due this week, Where your money is (accounts + archived, one account's share), Balance over time, Activity's list (in, out, the change; with an account, its starting balance to its closing one), an account's Balance and Statement, and a balance check's What this did (actual − balance in Salapiya). A tile's change line ends on the tile's own percent ("up 7.1%").
- **Demo build:** the same screens from `demoSample`, so Money agrees with the Overview and Debts. Scenarios and hidden amounts apply. The sample gained a split purchase, a refund, a correction, a reversal, a transfer with a fee, a balance check with a difference, an adjustment, a record dated later and an archived account. The demo can't show any `MoneyEditor` form, because they need the encrypted store: Log expense, income and a transfer open the demo's own forms, and the rest open a placeholder. Saving there doesn't change the sample.

### Money: Cards, Planning, Reports, Import, Files

`lib/finance/card_*.dart`, `planning_*.dart`, `report_data.dart`, `report_tab.dart`, `forecast_page.dart`, `import_data.dart`, `import_flow.dart`, `import_tab.dart`, `import_review.dart`, `files_data.dart`, `file_access.dart`, `files_tab.dart`, `file_pages.dart`, `record_facts.dart`. No third tab layer: Planning's old tabs are gone, and each tab is one page of cards.

- **Header.** Windows: `PageHeader`, "As of ‹date› · ‹context›", with the tab's actions as chips: Cards (Log a card payment, Add a statement, Add a card), Planning (Add a budget, Add a goal, Add a recurring item), Reports (Export CSV), Import (Import a file), Files (Attach a file). Android: the 48-tall date row, with actions on their cards. The three notices show on every tab.
- **Cards** answers what's owed, what's due and what credit is left, and never reads as money you have.
  - **Tiles:** Card debt (accent, change since last month end, sparkline), Due next, Still due on statements (each card's newest, because a newer one usually includes the last), Available credit ("Not money you have").
  - **Cards:** Your cards (table, closing with a total; credit used is sum used ÷ sum limits, never an average), Due next (with Log payment; never adds a statement to an installment), Card debt over time, Needs your attention, Recent card activity.
  - **Pages:** card, statement (with a shareable list), installment plan, Due on your cards.
- **Planning** answers within budget, on track, what's coming up.
  - **Tiles:** Budgets, Set aside, Coming up (a count, no total, because amounts can overlap), Cash forecast.
  - **Cards:** Budgets, Coming up (30 days), Savings goals, Cash forecast, Recurring items. Archived budgets and goals sit in a corner menu.
  - **Pages:** budget, goal, recurring item, Coming up.
  - **Zero-limit budgets** read "Zero-limit budget" everywhere: on the card, its page, Reports and the Overview's insight. They have no limit to be within or over, so the tile doesn't count them (`BudgetProgress.overLimit`). The rule's own `over` figure is unchanged.
  - **Budget gauge:** only when all budgets share a period and basis. It centers in the card's height and the list keeps to the top.
  - **Repeating budgets (0.8).** On the Budgets card a repeating budget is one row, for the period it’s in: a Repeats pill by the name, and under the usage line its period and pattern ("16 – 30 Nov 2026 · twice a month"). A one-off budget’s row ends with its period too.
  - **Budget page.** The title, a pill and "Category · how it repeats". **Current period** (the accent, 8; "First period" before it starts, "Last period" once it has stopped) beside **About this budget** (4, with Repeats, This period and Ends), then **Past periods** full width (a table: period, result pill, limit, spent, left or over; newest first; the last 36, with the count in the caption), then **Spending in this period**. Android stacks Current period, Past periods, Spending, About. The period card also says what the period before left or went over, with "Nothing carries over." A one-off budget keeps This period, About and Spending in this budget.
  - **Budget actions** are all in the page’s ⋯: Edit budget first, then Change only this period and Stop repeating (or Make it repeat on a one-off budget) with Archive budget, then View record. There’s no Edit button beside the menu any more.
- **Reports** answers where money went and how it compares.
  - **Band:** a period chip (This month, Last month, Last 90 days, This year, Custom, up to 366 days) and Filters (Account, Category, From, To). This month runs to today against the same days of last month, as on the Overview; other periods compare with the same number of days just before.
  - **Honest filters:** a figure a filter can't work out says which filter it needs ("All accounts only", "All categories only"), never ₱0.00. A card in that position names the filter, not "Not available yet".
  - **Cards:** Spending (accent), Income, Money in, Money out; Where it went beside By category; Spending over time (by day to 62 days, then by month, or Running against the earlier period, dashed) beside Debts and cards; Budgets in this period (each with its whole period, never cut or added up); Records (25 rows, then Show more). Reversed records stay in Activity only. A corner menu opens the shareable report. A repeating budget gives Budgets in this period one row for each of its periods that touches the dates, each with its own period and limit.
- **Cash forecast** (`ForecastPage`, read-only and always labelled an estimate): the chart full width, What to count beside What if, then What's included (Leave out, except what you've logged) beside What's left out (Put back). Card payments are one radio group per card, so the forecast's two refusals can't happen.
- **Import** answers what's waiting and whether the last one worked.
  - **Tab:** Waiting for you (the open import, or Import a file), Last import, Import history, What can be imported. The tab only reports; the review is a page.
  - **Review page:** Match columns, Check rows, Import. Same commands in the same order as before. Check rows has Needs a look | All; a row with a problem starts left out and can't be included; a possible duplicate asks for a tick; the below-zero consent shows only once it's needed.
  - **Import step:** one button sends each group of up to 50 rows in turn, with progress and Stop. Every id is kept in the draft first, so a lost response sends the same command again and a closed page picks up where it stopped. When it ends, the draft goes.
  - **Import page:** a pill, each row's result, and the file's fingerprint under View details.
  - **Stored row notes** stay in the records and the server's SQL as they are; `importRowNote` changes them on screen only.
- **Files** answers what's attached and whether anything is missing or unverified.
  - **Tiles:** Attached files (accent, total size), On this device, Missing, Checked (tap to read each file through; read-only, with progress). They count linked files only.
  - **Cards:** Your files (All | Missing | Archived links), Needs your attention (missing, failed a check, a file picked and not attached, leftovers), What's in your backups ("N files listed, 0 files included. Keep your originals.").
  - **Preview** (`ImagePreview`, images only; "Not virus-scanned" stays on the file's page, shown before Preview, so it isn't repeated here): most of the window on Windows, the dialog's full width on Android. Zoom by pinch, wheel or buttons, from fitted to 800%, about the middle of the view. **Open in another app** is in the preview, and on the page for a PDF, which has no preview.
  - **File page:** what it offers depends on where the file stands. "Not virus-scanned" stays visible, because it's true. **Attach a file** is a page: find the record, pick the file, review in a dialog.
  - **`FileAccess`** is what the screens ask of a profile's files. `LocalFileAccess` reads the encrypted store; the demo's answers are fixed.
- **Record page:** `recordFacts` gives Cards, Planning and Files records plain labels, with ids resolved to names and hidden amounts hidden. View details keeps only the technical ids.
- **Forms:** every Cards and Planning form on `NativeFinanceEditor`, on the compact scale, with plain labels, More details, pickers limited to what applies and automatic names. Adding a recurring item also adds its next 90 days, as a second command. If that fails, the item stays saved and offers Add to Upcoming. Since 0.8 **Add a budget** has Repeats after Limit, a picker with Doesn’t repeat, Every month, Twice a month, Every week and Every few days. Choosing a pattern swaps Last day for that pattern’s own fields (On day; First and Second day each month, 15 and the last day to start with; Starts each ‹weekday›; Every how many days) and an optional Ends, and a line under them names the first period ("First period: 16 – 30 Nov 2026"). Editing a repeating budget asks **Starting when?**: this period or the next; a new pattern leaves only the next. **Change only this period** is a short form: the limit and why. **Edit details** (debts, cards, accounts, categories) has only the labels that kind of record has, filled in, an optional Why, and a line saying where amounts and dates are changed; its Review lists each change as was → now.
- **⋯ menus (0.8).** Every record’s ⋯ starts with Edit (budgets, goals, recurring items) or Edit details (debts, cards, accounts, categories), then a divider, the record’s own actions, a divider, and View record last where there is one.
- **How it's worked out (14.5).** Cards: the Card debt, Still due on statements and Available credit tiles, Your cards, Card debt over time, a card's What you owe, a statement's This statement and Compared with your records, an installment plan's Payments. Planning: the Budgets, Set aside and Cash forecast tiles, Budgets (with See every step to the budget when there's one), Savings goals, Cash forecast and the forecast page's Your cash ahead (today + what comes in − what goes out = the last day, written out when that's how it adds up; the lowest day is the card's own). Reports: the four tiles (against the period before, as their change line says it, See every step to the report page), Where it went, By category, Spending over time and Debts and cards. Due next, Coming up, a statement's minimum due and Budgets in this period have none: one stored figure, a count of rows or a list.
- **Demo build:** `demoSample` gained three cards' worth of activity, recurring items, goals, budgets, two imports (one done, one waiting) and three files (on this device, missing, archived link), all replayed through the rules. It shows every tab and detail page, including the forecast. It can't show the Cards and Planning forms, the Import review, Attach a file, or real file preview, check and restore, which need the encrypted store.

### Shared Expenses: groups, Home, Payments

`lib/shared/shared_hub.dart` (what the section shows, kept outside its screen), `shared_data.dart` (the source and display-only derivations), `shared_header.dart` (header and switcher), `group_home_tab.dart` (Home), `shared_bills_tab.dart` (the master list), `shared_balances_tab.dart` (Everyone), `shared_cards.dart`, `shared_payments_tab.dart`, `shared_pages.dart` (pages and flows), `shared_bill_form.dart`, `shared_payment_form.dart`, `shared_group_forms.dart`, `shared_demo.dart`; tested in `test/shared_data_test.dart`, `shared_dashboard_test.dart`, `shared_form_test.dart` and `shared_breakdown_test.dart`. `lib/features/finance/presentation/shared_screen.dart` is the frame on both builds. The breakdowns, My Records, History and Manage Group have their own sections below.

Five-second questions (Simpler groups, 25 November). Groups: which group am I looking at, and where do I stand in it? Home: what do I owe, what am I owed, what's my part, and does anything need me? Payments: who paid whom, and what's waiting to be confirmed?

- **`SharedHub`:** the shell creates it once. It holds the repository and the chosen group, so a change of tab keeps them. The shell keys each section's screen on its tab, so nothing that must survive can live in that screen. It also keeps Tasks' By who | By date per group for the session, and saves dismissed refusals (below).
- **The switcher's dropdown** shows only the group's name; each group's standing is in the menu (`OptionPicker(chosenLine: false)`).
- **Choosing a group.** With two or more active groups and no default, Groups opens on **Choose a group** (`SharedGroupChooser`), not on a group the app picked. Each active group is a card with where you stand, then "You owe ₱… · owed ₱…" (since 25 November, the summary's own two figures), its people and expenses, anything to confirm and whether it's the default; archived and left groups are listed under it; Create a group and Join with a code are in the header on Windows; on a phone they're a card of rows above the groups, then a YOUR GROUPS heading over them (since 24 November).
  - **What opens:** the group chosen this session, then a default that can still be used, then an only active group. Archived and left groups don't count, so one active group opens by itself. Otherwise the chooser. A choice lasts until the app closes, so leaving and coming back doesn't ask again.
  - **Default group:** "Make this my default" on a card's menu or the Group page's More menu. It's saved with the profile's settings on that device, through the same path as Hide amounts, because saving settings rewrites the whole set. If it's archived or left, the chooser opens instead. Settings › General lists it too.
  - **Back to choosing:** See all groups in the switcher, or Groups in the breadcrumb, which reads Groups › Household › Home with several groups.
  - **What skips it:** the bell, the Overview's links and linked Money records already know the group. A sidebar tab picked first opens after the group is chosen. New asks which group in the form, or with a short list for a payment.
- **Header.** The group is the page's title and opens the switcher; the breadcrumb and app bar already name the section. Windows: its name as `headlineMedium` with a chevron, "As of ‹long date› · 4 people · 12 expenses", and the actions at the right end. Android (since 25 November, Simpler groups): one compact row, the group's initial, its name with ⌄ (one target that opens the switcher) and its people, wrapping at large text. The "1 to confirm" pill went: the summary's Needs you line says it.
- **Switcher.** A menu on Windows: current groups with each one's standing and a count badge, then Archived or left, then About this group, Create a group, Join with a code and See all groups. On Android a "Groups" sheet (picked 24 November): **Choose a group**, a dropdown of every group with its standing and anything to confirm, which switches as it's picked; a section line; then About this group, Create a group, Join with a code and See all groups. A long list of groups is one control, not a list.
- **Tabs** (since 25 November, Simpler groups; `groupTabs`, `groupTabGroups`). Three groups with a short divider between them (`AppTabs.breaks`): **Home · Payments**, then the tools that are on (**Plans** or Shopping, **Tasks**, **Polls & Questions**, **Notes**; [Groups: tools](#groups-tools)), then **History · My Records · Manage Group**. A group that only splits bills has five tabs. Windows' sidebar tree separates the groups with a short hairline; its headings went in review 2 (25 November). Bills and Balances aren't tabs any more: their content is on Home and the breakdown pages. People is part of Manage Group. Every group opens on Home. A tab name from before (`groupTabFor`) lands where its content went: Bills and Balances on Home, People on Manage Group, Lists and Plan on Plans, so the bell, the Overview, linked Money records and Go to still open the right place.
- **Notices.** Under the tabs, only when they apply: first download not finished; offline ("New bills and payments wait here. Other changes need a connection."); N changes waiting for the group; sync needs review; left or archived.
- **Home** (picked 25 November, for every group; `GroupHomeTab`).
  - **Where you stand** (the accent, `GroupSummaryCard`): the headline ("Overall, you're owed ₱1,969.74", from `positions()[me]`); ↗ You owe and ↙ Owed to you, the sums of my pairs (`pairTotals`); "Your part of the ₱… the group spent" ("of what the group spent" while amounts are hidden) with "This month ₱… · you paid ₱…" under it; a line for what I'd stand at if waiting payments are confirmed, only when it differs; then my pairs, three and then "N more", each opening the pair's page with what's waiting between us under it, and with a keeper, "Includes ₱… you gave Nico for Lola's birthday" (R13); then **How this adds up**, which opens my own breakdown. On a phone its last line is **Needs you** ("1 to confirm · 2 ready to add"), which opens a sheet of the same rows.
  - **Needs you** (`homeNeeds`), most pressing first: payments to confirm and ones confirmed for me, my tasks due within a week or late, repeating bills ready to add, polls to vote on or vote again, and the attention items (refused, restored, linked records that changed, drafts, waiting work).
  - **Shared expenses** (`SharedExpensesCard`, the master list): ready-to-add periods on top; chips All, I'm in, I paid and a Paid by menu; by month, newest first, 25 rows then Show more. Windows is a table: Date, What, Paid by, a column per person with their part (refunds applied, me first), then **Total** at the end after a hairline rule (review 1), and a **Totals** row (Total is the group's spending; each person's is their part) only when the group's records are complete, so a partial copy never shows a total. Every person column has one width, so the spacing is even, and every column is measured on all of the group's rows and the totals, so a filter never moves a column. When the people's columns don't fit, it falls back to Your part, then Total. A phone's row: what it was and its total, then "22 Nov · Nico paid · your part ₱2,000.00", or "you're not in it", with Corrected, Refunded or Waiting to sync. The corner menu opens the list as a page and opens Repeating bills.
  - **Everyone** (`EveryoneCard`): **Who owes whom** (every pair, mine first) or **Each person** (each standing in words, "Nico is owed ₱3,214.75"), with what's waiting under a row; rows open the pair or the person. Its corner menu opens How the group adds up and the page.
  - **Tools**: a card of rows, one per tool that's on with what's there, **Repeating bills** while there are any (every group, so Windows has its way in), and **Add a tool** for an admin with a tool off. A bill-only group gets the card only for its repeating bills.
  - **Charts:** Shared over time.
  - **Windows** (review 1, 25 November): Where you stand (8) beside Needs you (4), which shows four rows and then **See all N**, opening the same sheet as a phone's Needs you line, so the two stay level. With nothing needing me, Everyone takes that place, cut to four rows with "N more" (the Who owes whom page, or How the group adds up for Each person). Then Shared expenses (12); then Everyone (8) beside Tools (4) and Charts (12), or Everyone (7) beside Charts (5) with no tools card.
  - **Phone:** Where you stand, Shared expenses, Everyone, Tools, Charts (folded). A narrow Windows window keeps its own column.
  - Gone from Home: the four tiles, Recent, the plan card and Who paid, whose part (the table's totals row says it).
- **Payments** (since 25 November). **Waiting for you** (the accent, 8): payments to confirm and ones confirmed for me, with Confirm or Confirm it myself as a filled button in the row (review 1: Confirm it myself was a link). **Waiting for others** (4): the rest still open, with Confirm for them as an outlined button where it's allowed: mine to give is filled, someone else's is outlined. A disputed one carries a red **Disputed** pill, not a gray word. **Payments** (12): by month, newest first, with All, Waiting, Confirmed, and Disputed or cancelled, 25 rows then Show more. A phone stacks them in that order. No tiles, and no Between you and others: Home has who owes whom.
- **What a payment offers** (`paymentChoices`, which mirrors the server): the recipient, or an admin for someone who isn't registered, can confirm or dispute one that's waiting, and undo one that's confirmed. The sender can cancel one that's waiting or disputed. Anyone else only reads it. Nothing is offered and then refused.
- **Confirm for them** (0.8 Group admins). "Confirm for Brother 1" shows beside the other answers on the payment page and in Waiting for others' row: for an admin any time, for the sender once it has waited three days (until then the payment's About says from when). It's the same modal as Confirm, titled "Confirm for Brother 1?": what was logged, Applied to, a required Note ("Everyone in the group sees it."), the tick ("Brother 1 hasn't confirmed this themselves. I'm confirming it for them."), and a line saying they get a notice and can say it's not right. A debug build can move the three days forward with `--dart-define=SALAPIYA_DEBUG_DAYS=3`; the server still uses its own clock.
- **Who confirmed it.** A payment confirmed for someone has its own pill, "Confirmed for them" ("Confirmed for you" to the recipient), with `Icons.assignment_turned_in_outlined`, never the plain tick. The full label is the row's second line and the payment page's Confirmed by fact: "Confirmed by Kuya for Brother 1", "Confirmed by the sender, an admin", "Confirmed by the sender after 3 days", and "Confirmed by the recipient" once they confirm it themselves. Someone who isn't registered reads "Confirmed by Kuya for Lola, who can't sign in". The page's History names each step the same way, with its note.
- **The recipient's side.** The bell's Needs you lists "Kuya confirmed a payment for you" (or "N payments confirmed for you") until the payment is opened or answered; opened ones are kept in the profile's preferences. The payment page opens with a notice: who, when, their note, and Confirm it myself (main) and That's not right. On Payments they're in Waiting for you, with Confirm it myself in the row.
- **Pages** (`SectionPage`).
  - **A shared expense** (since 25 November): **Who paid and each part** (the accent, 8): the total, who paid it and how it was split, then a Paid and Part table and the extra-centavo line. **What this left** (4, `billLeft`): per pair, what this expense left, what's been paid against it since and what's still left (`due(a, b, bill:)`), with a "Still left on it" total. Then Payments on it, Refunds, and a closed **Details** fold (About this expense and Edit history). Correct and Log a refund show for its creator, off with a reason when offline. The More menu holds only the private actions that apply.
  - **A payment** (since 25 November): **What this does** (the accent, 8) in sentences: "Tala owes you ₱1,418.08 now. Once it's confirmed: ₱918.08." ("Once waiting payments between you are confirmed" when more than one waits), the allowed answers as buttons, and "Your accounts don't change." **Went against** (4): its expenses, or paid ahead. Then a closed **Details** fold (About this payment and History, each event with its reason). Its More menu holds only the private actions that apply: Add to my Money, then Count it in my group balance once it's confirmed, then Take it out of my group balance if that's undone.
  - **Group:** Where everyone stands (Confirmed | If confirmed) beside About this group, then Recent activity.
- **The answers ask the real question** (`PaymentAnswer.questionFor`): "Did you get ₱500.00 from Tala?", "Say this payment isn't right?", "Cancel this payment?", "Undo your confirmation?", "Confirm for Nico?", "Confirm it yourself?". Their reasons, ticks and notes didn't change.
- **Shareable lists** (opened from each card's corner menu, or an expense's More menu): a group's expenses and a group's payments, each with This month, Last month or All dates, "as of", the totals and every item, oldest first, with no row limit; and one expense's split. They have no tabs or actions, so one screenshot says it all. Between you and one person is with the breakdowns, below.
- **Landing.** A count of payments to confirm covers every group, so the bell and the Overview open the group that has one. A record in Money linked to Groups opens its group, on Home, and its bill or payment.
- **States.** Not connected: Connect. Loading: a skeleton, never the empty state. No groups: Create a group and Join with a code. Offline with no groups: a connect message, and drafts stay listed. One member: Add someone. A group the user left is a partial copy: totals read "Not available yet", and their earlier records stay listed. An incomplete download shows no ₱. Hidden amounts hide charts and every figure.
- **You owe** is `text` with ↗, and Owed to you is teal with ↙, always with the words.
- **Forms** (compact scale; every form in this section). Add shared expense and Correct: **What was it for?**, **Amount**, Paid by (one payer by default with "Split between payers"), **Split between** with Equal or Exact amounts, and the extra centavo named. Each person in Split between shows what the expense leaves them with: "Owes ₱150.00" or "Gets back ₱150.00", over "Part ₱250.00 · paid ₱100.00". Until Paid by adds up to the amount, only the part shows, with a note saying why, because a figure from half-entered amounts would be wrong. Review opens with **This leaves** ("You owe Nico ₱2,000.00 · Tala owes Nico ₱2,000.00"), from the rules' own per-bill matching (`matchSharedPositions`) on the form's figures, so the page you land on agrees; a correction of an expense with refunds leaves it out. Correct starts from the expense's own split and date. Log a refund: who got the money back and whose part goes down, each with what's left beside it. Log a payment between members: **Who did you pay?** (Who was paid? when logging for someone), then All of it, Part of it or Choose bills, with what's owed shown first; only people the rules allow are offered as the payer, and anything over what's owed asks first. Choose bills sends the sum of its bills as the amount. Share your saved purchase is the expense form with its amount, date and payer fixed. Confirm, Dispute, Cancel and Undo, Create a group and Join with a code are modals. The commands are the same as before: `paid` lists everyone, zeros included. New bills and payments queue offline; everything else needs a connection and says so before the form opens or before Save.
- **Quick split** (since 0.8, S4, picked 26 November; `SharedFlows.quickSplit`, `SharedBillForm(quick: true)`). Split a bill in the + opens a short form in a sheet on a phone and a dialog on Windows: **How much?**, **What for?**, **Who paid?** (you), then a line, "Trip · 3 people · ₱33.33 or ₱33.34 each", with **Change** when I have more than one group, then **More choices** and Review. It's an equal split among every active member of my default group, else the open or only one, dated today. It's the same form state, rules, Review and `bill` command as Add shared expense, so it adds nothing a full bill couldn't. Every figure is exact: an extra centavo shows as a second amount, not "about". It keeps no draft. More choices closes it and opens Add shared expense with the group, title, amount, date and payer kept. With no group it starts one; not connected, it says so, as Add shared expense does.
- **Ids** are made once per form and frozen after a lost answer, so "Check again" asks about the same command, and the server answers from its receipt. A refusal gets a new id. A form that would send a stale group version stops at Review, because a refused command stays on record.
- **Dates.** Bills and payments count by their own date. Group balances have no date, so a bill dated later still counts in standing and sits in its month, with no Later section. A bill's refunds subtract from that bill wherever they fall. "N days waiting" runs from when the payment was logged, on the Asia/Manila calendar.
- **Saved drafts.** Drafts get real titles from what was typed, and opening one never fails: if its group or bill is gone, it says so and offers Discard draft. A shared purchase's link row isn't a draft, so Money's Saved drafts leaves it out.
- **Demo build:** `shared_demo.dart` builds five groups dated relative to today with the real split and payment rules: Household (the Overview's "1 payment to confirm"; Nico is an admin, and the ₱400 from Tala is one he confirmed for the user, so the bell row, the notice and Confirmed for you show), Boracay trip (you owe; it only splits bills), Reunion 2025 (archived), Old apartment (left), New group (one member). Scenarios and hidden amounts apply. The new forms work there, and saving doesn't change the sample. One bill the user paid is linked to a record in `demoSample`, so the record page's link works. The demo can't show the private forms or a real join.

### Shared Expenses: breakdowns

`lib/shared/shared_people_data.dart` (display-only derivations), `shared_balances_tab.dart` (Everyone, Suggested payments, What these balances count), `shared_person_pages.dart`; tested in `test/shared_b_data_test.dart`, `shared_b_dashboard_test.dart` and `shared_breakdown_test.dart`. Balances stopped being a tab on 25 November (Simpler groups); what it held is on Home's Everyone and these pages.

Five-second question: why do I owe, or why am I owed, and how does it add up?

- **One rule for every breakdown:** it only adds up the rules' own figures (`edges()`, `due()`, `positions()`), never works one out, and ends exactly on the figure it explains. `shared_breakdown_test` holds each one to that on the demo groups and on generated ones.
- **Between two people** (`SharedPairPage`, DOMAIN_RULES §17–18), titled "Why you owe Nico ₱198.34". The accent is a three-line sum (`pairSum`): expenses that left me owing them, expenses that left them owing me, payments between us, then the net. Waiting payments sit beside it (4 on Windows). Then **Step by step**, oldest first, bills before payments on a day: each row a sentence with the expense, who paid and both parts, what it did, and "So far: …" in words, no signs. The list ends exactly on `due(a, b)`. Payments that aren't counted sit apart: waiting, disputed, cancelled, reversed. Refunds sit inside their bill. Log payment is a button for whoever can log it. Opens from Home's summary, Everyone and a person's page.
- **A person** (`SharedPersonPage`, §47). The accent (8): "Nico is owed ₱3,214.75" as the sum of their pairs, the pair with me first, each row opening its steps. Beside it (4), folded, **Another way to see it**: paid, part, payments made and received, in words (`personBreakdown`). Then their expenses (Paid, Part), their payments, and a **Details** fold: role, joined, what they can do, their history in the group. The More menu stays (Manage Group's section). My own page is "How your ₱1,969.74 adds up", from the summary's How this adds up.
- **How the group adds up** (`SharedGroupSumPage`, route `shared/group-sum`, since 25 November): a table of each person's Paid, Part, Payments made, Payments received and where they stand, with totals, ending "Everyone's standing adds up to ₱0.00" (§19). Then **Suggested payments** (7) beside **What these balances count** (5). It opens from Everyone's corner menu.
- **Suggested payments** read "A proposal. Nothing changes until someone logs a payment." They never claim to be the fewest payments (DOMAIN_RULES §21), and a dispute pauses them with a link to Payments. Each row says what it asks: "Nico owes Tala at least this", or, past what's owed directly, "More than the ₱X Nico owes Tala directly. Everyone involved needs to agree first." or "doesn't owe directly" (§22). Only a row within what's owed offers Log payment, to its sender or to the owner for someone who isn't registered.
- **What these balances count:** bills, refunds and confirmed payments, then waiting and disputed as not counted.
- **Shareable lists** (a corner menu's "Open as a list" or "Open as a page"): between two people, a person's breakdown and Who owes whom. Each has "as of" and every item, with no tabs or actions. A running net needs every row, so they have no period control.
- **States.** A group the user left, and an unfinished download, read "Not available yet" with no ₱. An archived group shows its balances with nothing to log. A group of one offers Add someone. Someone who left keeps their balance, with "Left" on their row. A deleted account reads "Deleted account", and the server's stored name stays as it is.
- **Demo build.** Every event names who did it, and people have membership history. Household has a member who left with a balance, a person who isn't registered and invitations; the user is a member, not the owner, in Boracay trip, which has a deleted account; Reunion 2025 has a change of owner.

### Shared Expenses: My Records

`lib/shared/shared_private_data.dart` (display-only derivations and what a private form works from), `shared_records_tab.dart`, `shared_record_page.dart`, `shared_private_form.dart`; tested in `test/shared_b_form_test.dart`, `shared_b_data_test.dart` and `shared_b_dashboard_test.dart`.

Five-second question: what do my own records say about this group, and does anything need me?

- **Privacy.** The tab reads only the profile's own store and the user's own reviews. Group documents hold no private fields, so nothing here can reach another member. The account on a record page comes from the user's own source. My Records has no shareable list.
- **Cards** (since 25 November, no tiles): one answer first, **Your Money agrees with this group** or **N things need a look** (the accent, 8), with The group says, My records say and a line saying they can differ while something isn't in Money or isn't counted; **Needs a look** (4) beside it; then **Check against my records** (12) with All, Needs a look, Not added, Added, 25 rows then Show more. Earlier checks (12) shows reviews that came back from a backup, which don't count. A phone stacks them in that order.
- **What's listed:** bills, refunds and payments the user is part of, each with a state: Not in my Money, In my Money, Needs a look, Kept as it is, To count, Counted, To take out, Taken out. Bills the user isn't on are never offered. A group the user left lists only records already linked. A record whose source is gone stays listed. `paymentLinks` decides what a payment offers, so the tab and the payment page can't disagree.
- **Record page** (`SharedRecordPage`, since 25 November): a sentence first ("The group says your part of Weekly market is ₱333.34. Your Money has ₱250.00 for it."), then only the actions that apply as buttons: Add to my Money, Review my record, Count it in my group balance, Take it out of my group balance, Keep my record as it is, and links to the bill or payment. The figures' table, About my record and What you've checked fold under **Details**.
- **Forms** (`SharedPrivateForm`, compact scale, one Review with `FinancialReview`). They sync first, so they start from the latest records; offline they still open, and saving says it needs a connection. Only what applies shows: Is this already in Money? offers only what the rules accept and locks amount, date and account once chosen; Paid from only with an amount above zero; Category only with a part; Why you're changing this only with an existing record; below-zero and changed-funding consent only once the rules ask. Count it and Take it out show a fixed amount from the user's record. A refusal goes on its field through `privateRuleFields`. A refusal before the form can open shows on the form's page, not a dialog. Each form has one command id, and a lost save looks up the same command. These forms keep no drafts, as before. `PrivateContext.command` builds the same values as before, every key kept.
- **Keep my record as it is** is a modal with a required reason and one id per form. It needs a connection, because reviews follow the user to their other devices.
- **Demo build.** The tab and record pages show the sample: a bill to look at, a bill kept as it is, a payment to count, one counted, a refund not added and a check from a backup, replayed through the rules. Accounts still end on ₱29,300.75. It can't show the private forms or Keep my record, which need the encrypted store, so they open a placeholder.

### Shared Expenses: Manage Group, History

`lib/shared/shared_people_tab.dart` (the people cards), `shared_history_tab.dart`, `shared_lifecycle_tab.dart` and `shared_change_forms.dart`; the derivations are in `shared_people_data.dart`; tested in `test/shared_b_people_test.dart`. `shared_screen.dart` holds only `sharePrivatePurchase` and the private forms' entry points. Every tab is the same on both builds.

Five-second questions. Manage Group: who's in this group, what can each of them do, and what can I do to the group as a whole? History: what happened in this group, and when?

- **What's offered** (`groupChoices`, `memberChoices`, which mirror the server's `apply`; it still decides). An archived group takes only leave, transfer and restore. The main admin can't leave or be removed, so a group can't lose its main admin by accident. Transfer lists active registered members, Remove lists active people but the main admin. Since 0.8 admins also add, invite and rename people who aren't registered, and rename the group; making or removing admins is the main admin's (DOMAIN_RULES Shared §50). Someone who left has nothing to do here. Nothing is offered and then refused, except the one case under Invitations.
- **Manage Group** (since 25 November it holds People too, and it's the last tab). **Invite someone** and **Add a person** as buttons at the top, for whoever may. **Waiting or refused** (12, when it applies), with **Dismiss all N** for refused changes. **Everyone in this group** (8): a row per person with their role pill, joined or left date and where they stand, opening their page. Beside it (4, `SideStack`) **This group** (status, main admin, the user's role, people, when it started) over **Admins** (the main admin, then each admin with their pill; the main admin gets Make someone an admin and Remove on each admin). **What each role can do** (12, folded on a phone). Then **Tools** (6) beside **What you can do** (6; 12 when Tools isn't shown): only what's allowed, each with a line on what it does, and a note saying why the main admin can't leave, or that the main admin's account was deleted. **Invitations** (12) when there are any. **Phone order:** Waiting or refused, Everyone in this group, What each role can do, Invitations, This group, Admins, Tools, What you can do. A group the user left says how to come back.
- **Refused is red** (review 1): a refused change's row carries a red **Refused** pill, here, in Needs you and in the attention list, and its dialog opens with a red notice.
- **Dismissing a refused change** (since 25 November). "The group didn't accept this" has **Dismiss** (beside Fix it when it can be fixed), and Waiting or refused has Dismiss all N. A dismissed change stays in `shared_intent` (its trigger keeps every row) and is never sent again; this device stops listing it and stops counting it for Needs review and Profile › Connection. The ids are saved with the profile's settings (`sharedDismissed`, the newest 500), so it's this device only.
- **A person's page** has a More menu: Invite them to take this place, Rename (someone who isn't registered), Make admin or Remove admin, Make them the main admin, Remove from group, each only when it applies. Pills read Main admin, Admin, Member, Not registered.
- **Invitations** (`openInvitations`). The server keeps invitations to itself, so the app rules out only those past their seven days and those this device revoked; the email shows only on the device that sent it. One that was used elsewhere still lists, and revoking it is refused and stays in Needs review. That's a known limit (PRODUCT_AND_FEATURES §22) until the server can report an invitation's state.
- **History** (`historyRows`): full width, because a side card would leave empty space beside a long list. By month, newest first, on the day it happened, with who did what ("Tala added Groceries"), the reason and the amount; rows open their bill or payment. Filters (since 25 November): All, Expenses, Payments, People & group, and Plans, tasks & polls while a tool is on; 25 rows, then Show more. The corner menu opens the shareable page (This month, Last month, All dates) and copies the group's history, which is off while amounts are hidden, because the copy holds them. A group the user left has no history here and says so.
- **Forms** (compact scale, modals). Add a person; Invite someone; Invite them to take this place, which says it stops working if the group changes first; Revoke; Leave; Remove; Make the main admin; Make admin and Remove admin (no reason: the server takes none); Rename, with the name filled in and "History keeps the old one"; Archive; Restore. Consequential ones say what changes and what stays, with amounts that respect Hide amounts: leaving or being removed doesn't forgive a balance, and archiving doesn't clear one. Reasons are required, and say everyone in the group can see them. Each form has one command id, one person id and one token, frozen after a lost answer; a refusal gets a new id; a stale group stops before anything is sent; offline, the form says so before it opens. The invitation code shows once, with Copy. If a lost invitation is sent later from saved work, its code can't be shown again, and the app says so.
- **Saved work** shows where it belongs: bills on Home's Needs you, payments on Payments, people and group changes on Manage Group, and only the open group's.
- **Demo build.** Every tab shows the sample. The group forms work there, and saving doesn't change it. Boracay trip shows a member's view, Reunion 2025 an archived group and Old apartment a group the user left.

### Groups: tools

`lib/shared/group_tools.dart` (the tools, `groupTabs`, rights, the lists source `GroupToolsSource` with `LocalGroupTools` and `MemoryGroupTools`, `GroupGroceries`, `GroupTaskDues`, History rows), `group_plan_data.dart` (pure: shares and figures), `group_templates.dart` (pure: repeating bills' due periods), `group_polls_data.dart` (pure: a poll's tally for its round, who voted, what needs me), `group_tool_forms.dart` (`GroupToolFlows` and the short forms), `group_lists_tab.dart` (Plans), `group_plan_tab.dart` (a plan's page), `group_tasks_tab.dart`, `group_polls_tab.dart`, `group_notes_tab.dart`; tested in `test/group_tools_test.dart`, `group_plan_data_test.dart` and `group_polls_test.dart`. Built in 0.8 (rules R9 and R12) on the lists kind in group scope ([DOMAIN_RULES Lists](DOMAIN_RULES.md#lists)).

Five-second questions. Plans: what are we planning, how far along is it, and what do we still need to buy? Tasks: what do I need to do, and who's doing the rest? Polls & Questions: what are we deciding, and have I had my say? Notes: where did we put that number?

- **Tools.** Expenses (Home, Payments, History, My Records, Manage Group) is always on. Lists, Tasks, Plan, Notes and Polls & Questions are optional. Create a group asks **What's this group for?** (picked 24 November, in the same form): Splitting bills (no tools), A household (Lists, Tasks, Notes, Polls & Questions) or A project or trip (all five). A group from before tools has none.
- **Tabs.** The tools group sits between Payments and History: **Plans** (Lists and Plan share it; **Shopping** when only Lists is on), Tasks, Polls & Questions, Notes, each only while its tool is on. A phone shows every tab as a pill (no More), with the dividers; Windows' sidebar tree lists them as their own group. Someone who left keeps no tool tabs.
- **Plans** (picked 25 November, a choice of plans first; review 1 the same day). A card per open plan (4 each on Windows), the whole card opening the plan (`OverviewCard.onTap`): its name and the first line of its description, "₱5,500.00 spent of ₱10,000.00" or "No target yet", a `SlimBar`, and its lists, to buy, recorded and "shares not decided yet". A **New plan** card (admins) takes the grid's next slot. Since review 6 it's tinted (`accent`), and on a phone it comes first. Then **Lists outside a plan**, with **New list** (filled) and **Move a list here** (outlined) in its header, and labelled rows ("Things to buy · 1 of 4 bought · about ₱4,700.00 to buy") with progress; **Done and finished** folded.
- **A plan's page** (`GroupPlanPage`, route `shared/plan`). Its name and description, and **Edit plan** for admins (Finish this plan is in its form). **Progress** (the accent, 8; with no target, **Set a target** at its foot): spent of the target, one bar, about how much is still planned and what's recorded; with no target, "No target yet" with what's spent and still planned so far. **Planned shares** (4): each person's "₱20,000.00 recorded of ₱166,666.67" with a bar and anything waiting (a keeper's name says "keeps the money"), the extra-centavo line, and **Log a contribution**; with no target, a line saying shares come once there is one; **Not decided yet** (R13) lists what each person has recorded with no bar, and **Decide shares** for admins. **Who keeps the money** (12, R13; a table since review 3, its columns since review 4): a caption naming the keepers and the split ("You and Nico · split equally (50% each)"), then Keeper, Share, **Should hold** (their part of the target), Received (their own contributions too), **Still to come**, Spent on the plan and Has now (after a rule), with "₱2,000.00 of it their own" and with "₱2,600.00 of their own" under a keeper who spent more than they got, waiting contributions under their name, and a Together row; on a phone a row per keeper. With none, a line and **Choose who keeps it** for admins. **Its lists** (6) with New list in this plan, beside **Planned spending** (6, was Lines; their sum against the target, never forced) with Add to planned spending. Every button in a card runs the card's width on both platforms (review 2). **Everything in this plan** (12, `PlanTable`), with a switch: **To buy & spent** (What, From, Who and Amount: To buy items from their lists at their estimates, totalling exactly what's still planned; tagged expenses with who paid, totalling exactly what's spent; Bought and Not doing with no amount) or **Every item** in one list. Windows' second row is Who keeps the money (12), then Its lists (6) beside Planned spending (6). The table's switch sits under its title when the card is narrow. Phone: Progress, Planned shares, Who keeps the money, Its lists, Everything in this plan, Planned spending. A finished plan (archived) keeps its figures and takes nothing new.
  - **Review 5:** a swipe on Everything in this plan's rows changes its switch, as Files, Debts and History do; the switch's row stays put.
  - **Review 4:** **Spend from the plan** (filled, in Progress) opens a short form (`PlanSpendForm`: What was it?, Amount, Paid by from the keepers, Date, a notice saying how it's split) whose review lists each person's part; Add selected / Add all on a plan's list open it too. A keeper gets **Log my own contribution** under the keepers table (an amount, a date, a note; R16), and their own are listed there to change or delete.
- **Lists.** Two kinds, chosen as cards with what each is for: **Things to buy** (`groupList`: a name, then under More details amount and unit, estimated price for one, link, who's handling it, To buy / Bought / Not doing, priority, notes) and **Shopping lists** (`grocery` in the group, opened in Life's shopping view on `GroupGroceries`, without usual items or price memory, which stay mine, and without Log this trip, since a group's list never holds a record of mine). New list also offers presets that fill the name and kind (Appliances, Furniture, Party supplies, Gift ideas, Groceries, Household supplies) on one line that scrolls sideways (`ScrollRow`), "For a to-do, use Tasks.", and Part of a plan. A things list opens as a page. Windows: **Add items** (the accent, 8), a row of fields (Item, Amount, **Priority**, Estimated price, Who's handling it; a unit is set with details) and Add, where Enter adds and clears the row, beside **This list** (4); then To buy (12), Bought, Not doing (`ThingsCard`). A phone: the add field first (Enter adds) with Add with details, which opens with More details open. To buy is a table with a tick per row (rows on a phone): Item, Who's handling it, Priority (a pill: High in red, Low plain, Normal none), Amount and the estimate, centred on the row. Its header has **Add N as a shared expense** (filled, once something's ticked) and **Add all as a shared expense**: one expense, named from the items, the estimates summed when each has a price, its plan filled in and shown in the form's main fields, Paid by a keeper of that plan when it has one, and once saved every item is marked Bought with the bill's id. Move a list here moves one of my open shopping lists into the group, ticks kept; a group's shopping list has **Copy to my lists**.
  - **Review 6:** the add row uses `CompactForm`, as Tasks' does, so a phone's field is level with + and Add with details. On a phone, To buy's ticked rows are `CheckRow`s: the estimate on the title's line beside the chevron, and High or Low priority in the line under it.
- **Tasks** (picked 25 November; a late one carries a red pill since review 1). Windows: **Add tasks** (the accent, 8), a row of Task, Assigned to and Due date with Add, and Add with details, beside **This week** (4, a `StatStrip`: Late, Due this week, Yours); then **Tasks** (12) with a switch, **By who** (Yours, each person, Anyone) or **By date** (Late, This week, Later, No date), kept per group for the session, and Done folded at the end. A phone: the add field first, then the Tasks card. A row ticks (last tick wins) and opens the task. My tasks with a date show on Life › Calendar under Group tasks.
  - **Review 3:** Windows' table is Task, Assigned to, Due, **Priority** (High, Medium, Low) and **Status** (Overdue in red, Due today, Due soon); the header reserves the Status column as the rows do, so every column lines up. The add row and the task form have Priority, Medium by default; a phone row says "High priority" in its line.
- **Polls & Questions** (rule R12, since 25 November; two panes like Discord since review 2). Windows: **Ask the group** (the accent: a field, then **Poll** and **Question**, which open the forms with what was typed) over **Threads** (4, `SideStack`), each row with its icon, title, who and when, and what's new ("3 of 5 voted", "2 replies"), a **Vote** or **Vote again** pill when it needs me, the open one highlighted, closed and answered ones under a fold; beside it the open thread (8, `PollThread`). A phone: the card and the threads; a thread opens as its own page (route `shared/thread`).
  - **Review 3:** both sides reach the window's bottom (`FillDown`); the reply box's field has no frame of its own (`bareInput`) and the box's outline turns `primary` while typing; a poll's and an option's pictures are centred (`FileGallery(center:)`) and larger; Ask the group keeps what was typed until the form is saved; each option has a red × (Remove option) once there are more than two.
  - **A thread:** a header (icon, title, "Poll by Nico · 25 Nov · pick one", pills for Closes, Closed, Counts only or Answered) with a ⋯ menu (Edit, Close or Reopen, Mark answered, Turn into a poll, Delete in red), then the details and their attachments.
  - **A poll:** each option a bordered row: a radio or tick while I can vote, its label (bold when leading), the count, its picture, a `SlimBar` of its share, and up to five voters' initials with their names while Show who voted is on. **Vote** / **Change my vote** runs full width; under it who hasn't voted, or the counts-only line. A meaning change shows a warning notice and Vote again. Starting one: Question, Details, attachments, 2 to 10 options each with an optional picture, One choice or More than one, **Show who voted** (on by default; off, it says "Votes show as counts only. Each vote is still saved with the group's records, so this isn't a secret ballot."), and an optional closing date. Editing stays open to the starter or an admin; wording, details and the closing date keep the votes; the options, One or More than one, or Show who voted start a new round.
  - **A question:** what happened, in order: replies as chat bubbles (others' on the left with their initial, mine on the right in `selection`, the answer outlined in teal with **The answer**), each with who, when, "edited", its attachments, and Edit or Delete in a small menu; edits as small centred system lines. The reply box at the foot (`subtle`): 📎 Attach, the text (Enter sends, Shift+Enter a new line), **Send**; files waiting to send show above it. Only a reply's author edits it; its author or an admin deletes it; the asker or an admin marks it answered, picking the reply if one answered it.
  - Polls have no replies in the data, so a poll's thread ends with its system lines.
- **Notes** (picked 25 November; like Notion since review 2). Windows: **Pages** (4: search, **New page** full width, Pinned, then the rest by last edit, each with its icon, "edited 25 Nov" and how many attachments, the open one highlighted) beside the open page (8, `NotePage`). A phone: the card; a page opens full screen (route `shared/note`). The page: who added it and when, Saved or Saving…, a ⋯ menu (Pin to the top, Delete page in red), the title in `headlineSmall` and the text, both edited in place and saved a second after typing stops or on leaving the field. Reading, '# ' is a heading, '- ' a bullet and '[ ] ' / '[x] ' a to-do with a checkbox that edits the text; a tap edits the plain text, with a line saying how. Links are bookmark cards (the host, the link, **Copy**). Attachments are a gallery. **Add attachment** and **Add a link** run full width under it. Someone else's newer edit isn't written over: a notice offers **Keep mine** or **Use theirs**.
  - **Review 3:** both cards reach the window's bottom; the title and text have no frame of their own; Links, Pictures and Files each sit under a heading (`labelSmall`, `secondary`) with a hairline above; **Insert picture here** while writing puts `[file:<uuid>.png]` on its own line, read as the picture right there (`FilePicture`: centred, up to 480 wide, full size on a tap) or a PDF's card, and not shown again below.
  - **Review 4:** **Insert pictures here** picks several at once and puts each on its own line at the remembered cursor; picking doesn't end writing.
  - **Review 5:** a small toolbar sits at the top of the text whenever I can edit (`note-toolbar`, `subtle`, `Radii.control`): **Heading**, **Bullet**, **To-do** and **Insert pictures here**, icon buttons with tooltips. Heading, Bullet and To-do put '# ', '- ' or '[ ] ' at the start of the cursor's line, taking the place of another mark (one per line); on a picture's line the mark starts a new line under it, so the picture stays whole. The toolbar is in the text's `TextFieldTapRegion`, so pressing it doesn't end writing. That was why Insert did nothing once a note had a picture: the first press ended writing and the button went with it. Pictures go in however many the note holds, up to 10.
- **Attachments** (rule R14, review 2). Pictures and PDFs on notes (up to 10), polls, questions and replies (up to 4) and poll options (1 picture), 5 MB each, through `group_files.dart`: a picture is drawn again as a PNG of at most 1280 px; a PDF is a file card with **Save a copy** and "Not scanned. Open it only if you trust who sent it."; pictures are thumbnails that open full size in `ImagePreview`. Adding needs a connection; what's been seen stays on the device. Whoever may edit sees × on each.
- **Repeating bills.** Ready-to-add periods sit at the top of Shared expenses and in Needs you: "Rent for November is ready to add" for the current and previous due periods with no bill yet; a tap opens Add shared expense filled in and dated that day. Home's tools card and the list's corner menu open **Repeating bills**, where each can Stop repeating. Every group, bill-only ones too.
- **Forms** (picked 24 November, under More details). Add shared expense and Correct: **Part of a plan** (None, then the group's open plans), and on a new expense with one payer **Repeats** (Doesn't repeat, Every month on day N, Every week on ‹day›), which saves a repeating bill starting the next day, so this one isn't asked for again. Log a payment between members: **This is a contribution to ‹plan›** (a tick with one open plan, a choice with several) under Who did you pay?. Review shows both. The plan form has a description, an optional target, planned shares (Equal, Exact amounts, Percentages or **Not decided yet**) and **Who keeps the money?** (optional, people ticked; with two or more, How they split it: Equal, Exact amounts of the target, or Percentages), and Edit plan offers **Use the estimate** (spent plus still planned). **Log a contribution** to a plan with keepers asks **Who gets it?** (review 3): All the keepers (by the plan's split), Some of them (ticks; the split between them) or One of them (a dropdown); then "Goes to Nico" with what it means, the amount, each chosen keeper's part ("Your part", "Nico's part") filled in and editable (they must add up), and the date; one payment per keeper. The item, task (**Assigned to**), note, plan, planned spending, poll and question forms are short forms: a dialog on Windows, a sheet on a phone; Delete is red beside Save for what I may delete.
- **Manage Group › Tools** (picked 24 November). Expenses "Always on", then Lists, Tasks, Plan, Notes and Polls & Questions as switches with a line each. The main admin and admins switch them, online; a tool that holds something reads "In use" and stays on, as What to show does; members read "Only admins change tools."
- **New.** Groups' New adds Add to a list (onto the newest open list, or New list), Add a task, Start a poll and Ask a question while those tools are on.
- **History.** The group's History tab lists bought items ("Tala bought Cake"), finished tasks, started plans, and polls and questions ("Nico started a poll: …", "You closed the poll …", "Tala asked: …", "You marked answered: …") with the rest, under **Plans, tasks & polls** while a tool is on; History › Groups has the same rows. Lists keep no history of every change, so each is one row from its current state.
- **States.** An archived group reads its tools and changes nothing. Group lists need a connection to start (they sync), and then ticks and edits wait offline like any list; turning tools on or off and the plan need a connection. Hidden amounts hide every estimate, share and figure.
- **How it's worked out** (review 5). Every Groups card with a worked-out figure has an ⓘ beside its title (`OverviewCard(info:)`, tooltip "How it's worked out"). It opens **How it's worked out · ‹card›**: each figure's name, its formula in words, the same line with the card's own numbers and the result, and **Why?**, which opens a plain sentence under it. Where a full breakdown page exists, **See every step** opens it. With amounts hidden the numbers read "hidden"; with records not complete, "not available yet"; the formulas and Why? stay. The cards: Home's Where you stand (See every step: How this adds up), Shared expenses (the Totals row), Everyone (each pair and the group; See every step: How the group adds up) and Shared over time; an expense's Who paid and each part and What this left; a payment's What this does; a pair's sum, a person's standing and How the group adds up; a plan card, Progress, Planned shares, Who keeps the money, Planned spending and Everything in this plan; a list's This list; a poll's results (the ⓘ beside who hasn't voted); Tasks' This week; My Records' comparison, which shows both figures and works out no difference. Each card builds its lines from the values it shows (`shared/group_formulas.dart`); nothing is worked out a second way. Since review 6 the ⓘ doesn't make the header taller (see §5). The same ⓘ across the rest of the app is milestone 14.5 in the 0.8 plan.
- **Buttons on a phone** (review 5). The Groups section's buttons are about 40 tall on a phone (`CompactButtons` around the section and `GroupPage` around its pages), with `labelLarge` and `Space.md` side padding; touch targets stay 48. Buttons that ran a card's width still do. Windows and the rest of the app keep their size.
- **Demo build.** Household has all five tools: Lola's birthday (₱10,000.00, three equal shares, with a description, kept by me and Nico split evenly), House repairs (no target, shares not decided yet, kept by Nico) with Dinner for Lola and Party supplies tagged to it and Tala's ₱400.00 as a contribution, For Lola's party and For the house, a shared shopping list, four tasks, two notes, a poll (Nico and Tala voted for Tita Rosa's house), a question with a reply, and the Home internet bill repeating. Tags change no balance, so every figure elsewhere stays.

### Life: Calendar

`lib/life/life_data.dart` (display-only derivations, `LifeSource`, `LifeWriter`), `life_hub.dart` (what Life is showing, the real source and writer), `life_header.dart`, `life_cards.dart`, `calendar_tab.dart`, `agenda_page.dart`, `life_pages_detail.dart`, `life_forms.dart`, `life_demo.dart`; tested in `test/life_data_test.dart`, `life_dashboard_test.dart` and `life_form_test.dart`. `lib/features/life/presentation/life_screen.dart` is the frame.

Five-second question: what's coming up, what's today, and is anything late?

- **`LifeHub`:** one per session (`lifeHubOf`), because the shell keys the section's screen on its tab. It holds the chosen day, the month on show, Calendar or Agenda, the Show filter and the search. The title bar's calendar, Android's date sheet and the Android pill all land on it.
- **Header.** Windows: a `PageHeader`, "As of ‹long date› · N things this week", with Add task and Add event as chips. Android: the 48-tall date row with a pill ("N overdue", else "N today"), no action buttons. During an unfinished download the Calendar's tiles read "Not available yet", so its caption drops the count and the pill hides.
- **Tabs** (`AppTabs`): the shell's list. A tab hidden in Preferences while it's open goes back to the Calendar.
- **Notices,** under the tabs, only when they apply: first download not finished (for Life's records, and for money rows); changes waiting to sync, including that a reminder can still go off for something already logged until they sync; Life couldn't refresh.
- **Calendar:**
  - **Tiles:** Today (the accent, "1 event · 1 due"), This week (today to Sunday), Overdue ("Oldest N days"), Next up (the first thing that hasn't gone by). Counts only: statements and installments overlap, and tasks have no amount. An unfinished download reads "Not available yet", because the counts would leave money out.
  - **Month** (7) beside **the chosen day** and **Overdue** stacked (5, `SideStack`), then **Coming up** (12, the next seven days). With nothing overdue, Coming up takes Overdue's place and there's no third row. So nothing empty sits beside the month.
  - **Month:** `MonthGrid`, Previous, Next, Today, and a `StatStrip`. On a phone a swipe on the grid goes to the next or previous month, as ‹ › do, sliding inside the card (24 November), and the card's header centres its menu icon on the month's name (Events, Tasks and due dates, Bills, cards and debts). The corner menu picks Calendar or Agenda, Show (only what Preferences shows), Open as a page, Past and cancelled, Reminders, and Preferences & help.
  - **Agenda:** every row of the month by day, in `LifeTable`, with search, 25 then `ShowMore`. Overdue sits above it, because late rows may belong to another month.
  - **A phone** (picked 24 November, Phone-first sections): **Today** (the accent) with "1 event · 1 due" and a second line, "2 overdue · 5 this week · next Dentist"; the **Month** and **the chosen day** under it; **Overdue** with Life's own things only, closing with one row, "2 money dues are overdue · Open Debts", which opens Debts › Schedule (F24; the money rows stay on the Month and the day); **Coming up**; a card of rows: **This week** ("5 things · today to Sunday", the This week list), **Past and cancelled** and **Reminders** (Settings › Notifications), which leave the Month's corner menu on a phone. Agenda: Today, Overdue, the Agenda, the card of rows. This week, Overdue and Next up aren't tiles on a phone.
- **Rows.** A row says what it is, when, and how late. On a phone it's two lines (since 0.8, F15): the title with the amount at its end, then the status in words ("Overdue 3 days" in the overdue tone, "Due today", "Past", a money row's "Due soon"), the kind and when, with no pill (`lifeRowTile`, `lifeStatus`). Agenda and Tasks' narrow lists use the same rows. An all-day event reads "All day", a due date reads "Due", and neither ever shows a time. An event in another timezone shows both: "8:00 AM · 9:00 AM in Tokyo".
- **Groceries** (since 0.8): an open grocery list with a date, under its own source. It's an all-day row that goes by and is never late, and it opens the list. Its switch is in Life preferences, shown only while Groceries shows, and kept in the profile preference `calendarOff`, not `life:view`, so 0.7 still restores the backup.
- **Group tasks** (since 0.8): my open tasks with a due date in my groups, "Call the plumber · Household", from `GroupTaskDues` (the lists tables and the groups' copies, so it needs no Groups screen open). Deadlines, so they can be late; a row opens the group's Tasks. Its switch is `groupTasks` in `calendarOff`, shown only while I have any.
- **Meals** (since 0.8): a plan's cook days ("Cook · Week of 30 Nov") and planned meals ("Lunch · Chicken adobo"), under their own source, after Groceries in the Show menu. All-day rows that go by and are never late; they open the plan. Its switch works as Groceries' does: `meals` in `calendarOff`, shown only while Meals shows.
- **Money rows** are reminders of records, never instructions. They read as the rest of the app does ("Debt · Due Tue, 3 Nov", the amount, a pill), with "Reminders of your records. Salapiya doesn't pay anything." once per card, and have no Log link. They read the same records as Debts, waiting work included, so the two agree; notifications stay on accepted records (`p5_agenda_test`). A row opens its own page: a debt's, a statement's, a plan's or a recurring item's. Recurring dates not added yet don't show.
- **What's late.** Tasks, due dates, follow-ups and money dues. An event that has gone by isn't: few people mark one done, so it only reads Past, and its page offers Mark as done (my call, 2026-11-01).
- **Today** is `civilToday()`, as on Debts and the Overview. Timed events sit on their date in the display timezone.
- **Event page** (`LifeEventPage`, a `SectionPage`): the title, a pill unless it's simply scheduled, and "Event · ‹date› · ‹time›", then Edit event and a More menu that offers only what applies: Mark as done, Cancel event, Archive event, Mark as not done, Restore event. **When** (the accent, 8), with both timezones and a clock-change note, beside **About this event** (4), then **Reminder** and **Edit history**: each version's reason, when, and what changed, with ids under View details. Cancelling asks why, and each confirmation says what changes and what stays. Life has no delete.
- **Shareable lists** (`LifeListPage`, on `ShareableList`): This week, This month or Next month; one day; Overdue. Each has "as of", counts by kind, and every item, with no tabs, actions or money total.
- **Past and cancelled** (`LifeRetiredPage`): events that left the Calendar, newest first.
- **Forms** (compact scale; `LifeFormSteps`). Add event and Edit event: Title, Date, All day, Time and, only when the time happens twice, Which one?. Under More details: Timezone (a searchable list of plain names), Location, Notes. Edit asks why. Status and Archive left the form for the page's actions. The keys and defaults are the same as before (09:00, Asia/Manila, Scheduled). A time that doesn't exist errors on Time as it's picked, using the rules' own words, and nothing is chosen for the user when a time happens twice. Each form has one command id. After a lost save it freezes, comes back frozen if closed, and Check again sends the same command, which the store recognizes. A record that changed while the form was open stops it and offers Discard draft.
- **Demo build.** Calendar, Agenda, the event page and the event forms all work there, from `demoLife`, replayed through the real rules and dated relative to today, with `demoSample`'s money, so it agrees with Debts, Cards, Planning and the Overview's Next up. Accounts still end on ₱29,300.75. `DemoLifeWriter` checks with the rules and keeps nothing. It can't show real notifications, permission prompts, a save surviving a restart, a lost save or waiting sync.

### Life: Tasks

`lib/life/tasks_tab.dart` (the tab, the task page and the shareable list), `life_reviews.dart` (Changes to check) and `LifeTaskForm` in `life_forms.dart`; the derivations are in `life_data.dart`.

Five-second question: what do I need to do, and what's next?

- **Header.** It counts what the tab counts: on Tasks, the caption says how many are left, and Android's pill counts tasks only.
- **Tiles:** To do (the accent, "N high priority"), Overdue ("Oldest N days"), Today, This week (today to Sunday, as the Calendar's). Open tasks only.
- **Next up** (7): five open tasks, overdue first, then by date, undated last, nothing on hold, each with a checkbox. It closes with a link to the whole list.
- **By priority** (5): High, Normal and Low with a `SlimBar`, then On hold and No due date.
- **Your tasks** (12): Task, Due, Priority and Status, under a header per group: Overdue, Today, This week, Later, No due date. Active, Completed, Archived, All, and search through titles and details. 25 rows, then Show more. The checkbox sits outside the row (`AppTableRow.lead`), so one tap completes a task and the row opens it.
- **Android order:** To do, Overdue + Today, This week, Next up, By priority, Your tasks.
- **One tap** sends the same command as the page's button: `status` Completed with the reason Completed, or In progress with Reopened. It has no form, so a refusal shows above the cards.
- **Task page** (`LifeTaskPage`): the title, a pill, "Task · High priority · Due ‹date›", then Complete task or Reopen task, and a More menu with Edit task, Archive task or Restore task. **About this task** beside **Reminder**, then **Edit history**. A task with no due date says to add one to get a reminder. An archived task offers only Restore. A completion date shows only while it's Completed, because a reopened task keeps its old date in its record.
- **Shareable list** (`LifeTaskListPage`): what's left, by group, with "as of" and counts. No tabs or actions.
- **Forms.** Add task and Edit task: Title, Due date, Priority. Under More details: Details, Status, Date finished (only while Completed), Notes. Edit asks why. The keys and defaults are the same as before. The form steps, lost-save handling and field errors are the event form's.
- **Saved drafts.** Life's drafts have real titles and show what was typed. Add task, Add event, and editing a task or event open their form. Anything else, or a draft whose record went, says it can't open there and offers Discard draft. A tap never fails.
- **Changes to check** (`LifeChecksPage`): each refused edit, with why in plain words and only the fields that differ, Now above Your edit. **Use my edit** asks why and saves a new version; **Keep what's there** closes it. Either way the refused edit stays on record. Use my edit makes its command once, so Check again after a lost answer can't save it twice. An edit to a record that's gone can only be kept. A notice under the tabs opens the page. Edits a backup brought back wait there until the connection has checked them.
- **The bell.** `LocalSession` counts Life's waiting and refused edits, so the bell matches the sync pill. With only Life's to look at, Sync needs review opens Changes to check. Refused Life edits can be closed, which Shared's refused commands can't yet.
- **Demo build.** Tasks, the task page and the forms work there, from the same sample, and the Review scenario shows one refused edit. A checkbox says nothing was saved.

### Life: Groceries

`lib/life/groceries_data.dart` (display-only derivations: aisles, units, exact estimates, the next trip, price memory), `groceries_source.dart` (`GroceriesSource`: `LocalGroceries` on the lists tables, watching them, and `MemoryGroceries` for the demo and widget tests; `groceriesOf`, `groceriesShown`), `groceries_tab.dart` (the tab, a phone's list cards, the list page, the shopping view, the Usual items page), `groceries_forms.dart` (the item, list, Add usual items, Done shopping and Add to groceries modals, and Log this trip), `groceries_edit.dart` (choosing several items, Edit items, Add items' row and Edit lists). Built in 0.8 on the lists kind ([DOMAIN_RULES Lists §7](DOMAIN_RULES.md#7-groceries)). Tested in `test/groceries_data_test.dart` and `test/groceries_widgets_test.dart`.

Five-second question: what do I need to buy, and how far through the shop am I?

- **Where.** Life › Groceries, after Tasks. Off unless I chose it (the question, or What to show) or it holds a list or a usual item. Its switch is `groceries` in the profile preference `show`, not in `life:view`, because 0.7 refuses a `life:view` with a new tab name; a profile from before this build has no `groceries` in `show`, so it's off there.
- **Header.** "N lists open" (or "No lists open"); Windows has one chip, Add to groceries. No pill.
- **Windows** (picked 20 November; changed 23 November). **Next trip** (8, the accent): the list's name and a `SegmentBar` at the top; the trip in figures (To get, In the cart, Estimate, or "No prices yet"); "Still to get: Eggs, rice, chicken and 2 more" (or that everything is in the cart, or nothing is on it yet); Start shopping (opens the list) at the bottom. All at fixed gaps (12), whatever is beside it (picked 23 November); its store and date are the caption, and there's no caption line when it has neither. With two or more open lists, **Switch list** in its header picks which one it shows, ticked in the menu; the pick is `groceryNext` in the profile's preferences on this device, and a list that's done, archived or gone falls back to the nearest-dated open list. Add to groceries (Life's New, search) adds to the same list. Beside it **Usual items** (4): one line per item (its name, and its amount at the end) with hairlines between, as many as fit beside Next trip (at least two), then "N more items" (it opens the Usual items page), so Next trip sets the row's height and neither card stretches however many there are; a long name ends in an ellipsis there, and **Add to ‹list›** (secondary, full width) at the bottom for the list Next trip shows; Edit opens the Usual items page. Then **Your lists** (12): a table of one-line rows (`dense`), List · Store · Date · Items · Estimate, under Open, Done and Archived; a done trip's Items read "Done" or "Logged · ₱…" and its date is the trip's; **Edit lists** and New list in the header. With no open list, Next trip is its empty state with New list.
- **A phone** (picked 23 November) opens on **a card per open list**, the next trip first: its name (`titleMedium`, as Next trip names its list) and ⋯ (the list's menu), store and date, a `SegmentBar`, "2 of 4 in the cart · about ₱340.00", and "N changes to check" when a change to it was refused. A card opens the list as its own page (the shopping view), so Back comes to the cards. Above them, New list and Usual items as a card of rows (`PlacesCard`, since 24 November; they were links under the cards); after them **Done and archived** (a card of rows under Done and Archived) when there are any. No tiles. With no open list, the same card of rows, then one card: "No grocery lists yet" (or "No list open"), which says New list is above, then Done and archived.
- **The shopping view** (picked 20 November). Add an item first (Enter adds and keeps the field for the next; price memory fills the unit and estimate), with **Add with details** beside it (a button on Windows, an icon on a phone). Then what's left, under aisle eyebrows in store order (Produce, Meat and seafood, Dairy and eggs, Bakery, Pantry, Frozen, Drinks, Household, Personal care, Other; an item with no aisle is under Other, and a list with no aisles has no eyebrows). Each item is a `CheckRow`: the box ticks it, the rest opens it. A tick strikes it through and moves it to **In the cart**, folded at the bottom with its count and total ("In the cart · 8", about ₱1,240.00), which opens in place. In the cart starts open, so a tick shows where it went, and a tap on its heading folds it. On a phone the totals (In the cart, Estimate, and how many items have no price) and Done shopping close the list. On Windows the list page is three cards: **Add items** (8, the accent) beside **This trip** (4, the totals and Done shopping), then **To get** (12), the table.
- **Ticks are instant offline.** A tick writes this device's tables first and syncs later; the last tick to reach the service wins.
- **A row.** The name, the amount and unit, the price as given ("₱220.00 per kg") and any note; the line's estimate at the end, "about" only when it had to round. Where the row is as wide as a table (Windows), the list is a table: column names (Item, Amount, Price, Note, Estimate) over the first aisle, the details in their columns, and one width for the estimates, kept even on a row with none, so every row lines up; on a phone they're one line under the name. At 200% text the estimate moves under the words, and so does In the cart's total. Rows have hairlines between them: full width on the table, with one under the column names, and from the text start on a phone, as in any list (§4).
- **Item form** (picked 20 November): a dialog on Windows, a sheet on a phone. Name (the only required field), then More details, open whenever an item opens so all of it shows: `QuantityField` (amount and unit; the unit menu names each, "Kilogram (kg)", and fills in "kg"), Aisle, Price per kg / Price each (its helper says "Last time ₱95.00 per dozen · SM" when the catalog knows it, otherwise that it's an estimate), "This line: ₱…", Note. Save item, Cancel and Delete item, all one size. Opened from a list, the sheet steps through it: its title says "Edit item · 3 of 10", and ‹ Previous and Save and next › save this item and move on, without closing (an unchanged item isn't written).
- **Add items on Windows** (picked 20 November, third review): the table's column names (Item, Amount, Unit, Aisle, Price, Note) over one row of empty fields and an Add button. A name alone is enough, and price memory fills what it knows; Enter in any field or Add puts the item on the list, says "‹name› is on the list." and clears the row for the next. A window too narrow for the row gets the quick field and Add with details instead. The name's column reads "Item *", the form's required mark, and the line under the row starts "* Required"; the rest are optional. The Aisle menu has the text fields' size and height. Beside the taller This trip, the card centers its title and fields together (`OverviewCard(middle: true)`).
- **Add with details** (picked 20 November): the same form, empty or starting from what was typed, with More details open. Add item saves and closes; Add another saves, says "Eggs is on the list. Add the next one." and clears the form for the next; Cancel. Usual items has it too.
- **Choosing several** (picked 20 November; mostly for a phone). A long press on an item, or Select items in the list's ⋯, puts a checkbox on every row to choose with (not struck through) and a bar over them. Its top line is ✕ (stop choosing), "4 selected" and Select all or Select none; under a divider, "What do you want to change?" and four actions on one line, each a quarter of the bar with a small icon over its word (picked 23 November, so they fit any phone): **Edit each** (the item sheet stepping through only those), **Aisle** and **Unit** (set for all of them at once, from a menu) and **Delete** (it asks; its icon and word in the error color). With nothing chosen it says "Choose the items to change." and has no chips.
- **Edit items** (picked 20 November; a wide window). A link on the To get card turns the table into fields, one row per item: Item, Amount, Unit (with its menu), Aisle, Price, Note, and delete (undo until saved). A blank row at the end adds an item, and typing in it opens another. Nothing is written until Save changes, which checks every row first and names the rows to fix; Cancel leaves the list as it was. Narrower than the table, it scrolls sideways.
- **Edit lists** (picked 23 November; a wide window). A link in Your lists' header turns the open lists into fields, one row per list: List *, Store, Date (a field that opens the calendar, × clears it) and Notes, the same as each list's Edit list. Done and archived lists aren't in it, as their menus offer no Edit list. Nothing is written until Save changes, which checks every row and names the rows to fix; an unchanged list isn't written; Cancel leaves them as they were. Narrower than the table, it scrolls sideways.
- **Same name** (picked 23 November). Adding an item whose name is already on the list (or in Usual items), ignoring case and spaces and counting what's in the cart, asks first: "Eggs is already on Weekly groceries", what's there ("Already there: 1 dozen · ₱95.00 each · Dairy and eggs", or "Only the name") over what's being added, and whether the details are the same or not, since the same name with other details can be meant (a dozen eggs and a tray). Add anyway or Don't add, which keeps what was typed. Every way in asks: the quick field, Add items, Add with details, Add to groceries, and renaming an item (Save anyway or Go back). Edit items asks once on Save changes about names a new or renamed row shares ("Eggs: rows 1 and 5"; Save anyway or Keep editing). Only exact names match, so Egg and Eggs don't. Add usual items already leaves out what's on the list.
- **New list** (picked 20 November): Name, More details (Store, Date: "A list with a date shows on Life › Calendar"), and **Start with**: Nothing, Usual items (N), A past list (then which one). Edit list adds Notes. The ⋯ has only what applies: Add usual items and Edit list while open, Copy list, Open again for a done list, Archive list or Restore list, and Delete list once archived (it asks).
- **Add usual items:** a checklist sheet, everything not on the list ticked, what's already on it greyed with "Already on this list"; Add items.
- **Done shopping** (picked 20 November): a short sheet, "18 of 20 in the cart", Move the 2 left to a new list (on), and that nothing is logged by itself. Then the list shows a **done card** (the accent): "Done · ‹day›", the store, In the cart, and Log this trip; once logged, "Logged · ₱2,345.60 ›", which opens the expense. Skipping is fine and nothing nags: Your lists reads "Done" until it's logged. During an unfinished first download the card says logging waits for it.
- **Log this trip** runs the account guard, then opens Log expense with Groceries, the store (or the list's name) as what it was for and today; the amount is empty, with "Your estimate: about ₱… Enter the receipt's total." under it (`MoneyEditor.amountHelper`). Saving is the form's own review; it closes back to the list, which links the expense. The demo says nothing was logged.
- **Move to a group** isn't offered: it comes with group lists in Groups as a shared space.
- **Someone changed this first.** A refused change to a list or its items shows a warning notice on it, with Check them, which opens Profile › Connection's Lists to check.
- **Hide amounts** hides every estimate, total, price and logged amount ("Amount hidden").
- **Elsewhere.** Calendar's Groceries source; Add to groceries in Life's New and in search; a finished trip in History; `openGroceries()` on the shell for the launcher shortcut (milestone 14).
- **How it's worked out (14.5).** This trip and Next trip: the estimate and what's in the cart, with the first priced item as the example (amount × price). Each item is exact and only the total is rounded to the centavo, so per-item centavos aren't added up. The Overview's At home and Groceries use the same lines. Price memory is a stored price, so it has none.
- **Demo build.** A sample in memory: a trip tomorrow half in the cart, an undated list with no prices, last week's done trip, usual items and three foods. It works like a profile and keeps changes until the app closes. Groceries is off in the demo until it's turned on in What to show.

### Life: Meals

`lib/life/meals_math.dart` (pure: exact fractions, units, nutrition, incomplete totals, the merge), `meals_source.dart` (`MealsSource`, which reads and writes through Groceries' source, so a profile's lists tables and the demo's memory serve both; `mealsOf`, `mealsShown`, `mealsOnCalendar`, the step-by-step writes, the demo sample), `meals_tab.dart` (the tab, the day, and the Recipes, Your ingredients, recipe, Meal prep, plan, day and week pages), `meals_forms.dart` (Log what you ate and its suggestions, an ingredient's calories, Add a recipe, Recipe details, an ingredient's sheet, Daily target, New meal prep, a plan's meal, batches, plan details, and Add ingredients with its review). Built in 0.8 on the lists kind ([DOMAIN_RULES Lists §8](DOMAIN_RULES.md#8-meals)). Tested in `test/meals_math_test.dart` and `test/meals_widgets_test.dart`.

Five-second question: what have I eaten today, against what I meant to, and what's prepped?

- **Words** (picked 24 November, after my first look found the built screens confusing). What I cook is a **recipe**; what it's made of, or one thing I eat on its own, is an **ingredient**; the catalog is **Your ingredients**. The log is **What I ate**, and its one action is **Log what you ate**. No "quick", "food" or "dish" on any screen; the kinds keep their names (`dish`, `food`) underneath.
- **Nothing has to exist first.** Every way in starts from a name: a new name logged asks for its calories, a new ingredient in a recipe joins Your ingredients with no calories yet ("Add calories" on its row), and a new name in a plan's meal makes the recipe on the spot.
- **Where.** Life › Meals, after Groceries. Off unless I chose it (the question, or What to show) or it holds a recipe, a plan or a logged entry. Its switch is `meals` in `show`, its Calendar switch `meals` in `calendarOff`; neither is in `life:view`, so 0.7 still restores this build's backups.
- **Header.** Today in calories: "561 of 1,800 kcal today", "561 kcal today" with no target, "Nothing logged today", or "Today's total is incomplete". Windows has one chip, Log what you ate. No pill.
- **Windows** (picked 23 November). **What I ate today** (12, the accent): the day against its target, the **What did you eat?** field, then Breakfast, Lunch, Dinner and Snacks as four columns, each with its entries and "I ate the planned ‹recipe›" for what a plan puts there and isn't logged yet; Daily target in the header. Then **This week** (4: the average and each day so far, See week), **Meal prep** (4, third review: the plan covering today, else the next, as one row with its dates and cook day and a chevron; then To cook, a line per recipe with its batches; New meal prep across the card's width at the foot; All plans in the header with two or more) and **Recipes** (4: four recipes with their calories a serving, All recipes, and Your ingredients). Narrower than four columns, the meals stack.
- **A phone:** the same day card (its field at the top, the meals under it), This week's average, then a card of three rows into Meals' pages (the **card of rows** pattern: see the Section screen standard) (picked 24 November, third review: text links were easy to miss), each with an icon, what's there and a chevron: Meal prep (the current plan and its dates, or "Plan the cooking for a week or more"), Recipes ("3 recipes"), Your ingredients ("12 ingredients"). Cards, then pages behind them; no third tab layer.
- **The day.** One figure line: "1,240 of 1,800 kcal" with "560 left" (or "120 over") at its end and a `SlimBar` under it in the primary color either way; no red, nothing judged. With no target, "1,240 kcal". When calories can't be added up: "Incomplete" and why, with no number. Then protein, carbs and fat on one line, each only when an entry gives it or a target asks. An entry row is its name, "1 serving" or "155 g", and its calories ("No calories" when it has none); a tap edits it.
- **What did you eat?** (picked 24 November). A field like Groceries' Add an item. Nothing shows under it until I type (second review: the list never grows with my collection); then at most five matches, my recipes first ("Recipe · 520 kcal a serving", "Recipe · no ingredients yet") then my ingredients ("Ingredient · 209 kcal per 100 g"), then "“turon”: not saved yet · type its calories". In the sheet, an empty field says "Start typing a recipe or an ingredient." and offers **Or pick from your recipes**, a searchable dropdown of every recipe. Enter on an exact name picks it; Enter on a new one goes to its calories. A pick opens **Log what you ate** at how much: servings for a recipe, an amount with the unit menu for an ingredient, with "= 520 kcal · Protein 38 g…" worked out under it, or the calories (and protein, carbs and fat under More details) for a new name; then Meal (guessed from the time in Manila) and Day. "Change" goes back to the search. An ingredient with no calories offers Add its calories right there. From New or the header chip, the sheet starts at the same search. Editing an entry opens at how much, with Delete.
- **Daily target** (a dialog or sheet): "Daily target for November", calories and the three macros, all optional. It's the month's; a new month starts with the last one set.
- **Recipes** page: every recipe, "Makes 4 · 520 kcal a serving". **Your ingredients** page: every ingredient, "209 kcal per 100 g", "72 kcal each" or "No calories yet"; a tap opens its calories. **An ingredient's calories** ("Calories for Vinegar"): The numbers are for 100 g · 100 ml · 1 piece · Other (guessed from the unit it's used in); Other opens an amount and the unit menu or my own word, "30 g", "250 ml", "1 cup", "2 slices" (second review). Then Calories, and under More details Protein, Carbs, Fat, the name and the usual unit. A line reads "205 kcal per 1 cup".
- **Add a recipe:** a short dialog or sheet: Recipe and Servings it makes ("You add the ingredients on its page next."), then its page.
- **A recipe's page** (picked 24 November): it works like a grocery list. **Ingredients** (the accent, "Makes 4 servings"): an add row first, Ingredient * · Amount · Unit ▾ · Add on one line on Windows, stacked on a phone; Enter or Add puts it on and keeps the field for the next; a known ingredient brings its usual unit. Then a row per ingredient: its name, its amount ("How much? Tap to add" with none), and its calories in the recipe at the end, or **Add calories** when it has none, or "Unit doesn't match". A tap opens its sheet (amount and unit, its calories line with Add or Change its calories, Save, Remove). Then **Whole recipe** and **A serving** (calories, then protein, carbs and fat), and when something is missing: "Calories can't be added up until this has them: Vinegar (no calories)." **Add to a grocery list** in the Ingredients card's header (second review) sends one batch of the recipe's ingredients the same way a plan does. Under it **Steps and notes** with Edit; the steps are numbered, one per line. **Recipe details** (name, servings, steps, notes, tags): Steps has **Step by step** (a field per step that grows from one line as it's typed, "Step 1", "Step 2", Add step 3, a red ✕ level with the field to remove) or **Write it out** (one field to paste into; each line becomes a step), switched with a `MiniSegmented` that keeps what's typed. ⋯ Delete recipe in the header.
- **New meal prep** (picked 24 November): only "Which dates?": This week, Next week (chosen), or **Custom dates** (From and To, up to 62 days, second review). A week is named "Week of 30 Nov" and covers Monday to Sunday; custom dates are named by their range ("1 Dec – 31 Jan"). It's cooked the day before it starts. A plan longer than a week shows its days a block at a time, and its meals offer **Same for every weekday**.
- **A plan's page** (picked 24 November) is its week to fill in. **The week** (the accent, "Tap a meal to plan it", Cook on Sun 29 in the header): on Windows days across and Breakfast, Lunch, Dinner, Snack down, each cell the recipe's name or a +; on a phone a block per day with its planned meals and Add a meal. A meal holds **several recipes** (fourth review: rice and a viand at lunch). The + opens the meal: "What's for lunch?" suggests my recipes, or Or pick from your recipes when nothing is typed; a new name is "A new recipe · add its ingredients later" and is made on the spot; it goes beside what's there ("Also in this meal: Tinola"); **Same for Mon–Fri** puts it on every weekday of the plan. A recipe already in a meal opens as "Mon 23 · lunch · Tinola": "Swap Tinola for" replaces it, and Remove from this meal (red) takes it out. On Windows a cell lists its recipes, each a link, then a +; on a phone a day lists a row per recipe under its meal. A plan longer than a week shows **one week at a time** (fourth review): the card is "Week 2 of 4" with the dates in its caption and ‹ › beside Cook on; the page's caption has the whole range and how many weeks. Then **What to cook**: a row per recipe, "Cook 3 batches · 12 servings for 10 meals · 2 to spare", with Change (the batches); batches are worked out again, enough for its meals, whenever its meals change. Add ingredients to a grocery list at its foot. ⋯ has Name and cook day, and Delete plan.
- **Add to a grocery list** (picked 24 November, replacing 23 November's two steps): one dialog or sheet, from a plan or a recipe. **Grocery list** is a dropdown of the open lists (Next trip's chosen) and A new list (with its name, the plan's or recipe's). Then "From ‹plan› · 8 of 9 ticked. Untick what you already have at home.", **Select all · Select none**, and every ingredient as a `CheckRow`, all ticked (not struck), each saying what happens: "1.5 kg + 3.75 kg → 5.25 kg", "300 ml · added", "18 pc · a separate line: the list has it in another unit", merged first. A plan with two or more recipes adds **Ingredients · By recipe**, which lists each recipe × batches with its ingredients; both views share the ticks. Changing the list starts the ticks again. **Add to the list** asks for at least one tick. New items say "From ‹plan›" in their note column, and their form says "Added from ‹plan›". The review is the same-name check for these lines.
- **What I ate, the week** (picked 23 November): ‹ › and Log what you ate in the header, "23–29 Nov". Seven day cards (each the day, its calories or "Incomplete" or "—", a bar against the target, and P, C and F) in a row on Windows, two by two on a phone; a card opens that day as a page. Then on Windows **The week** (8, bars a day with the target as a dashed line) beside **Average** (4, the accent). A phone has the cards, then Average, and no chart.
- **Words.** Arithmetic only. No health advice, no "good" or "bad" foods, no colors that judge a day.
- **Placeholders say they're examples** ("Example: chicken adobo", "Example: diet, ulam"), and every delete or remove is red: modal actions were already, ⋯ menus use `DeleteMenuItem` and remove buttons `AppIconButtonVariant.destructive` (fourth review). The rest of the app followed on 24 November; the rules are in §5 Buttons and Form field with help.
- **List cards** whose content starts with rows (Meal prep, Recipes) use `OverviewCard(rowsFirst: true)`, so the first row's text sits as far under the header as This week's figure does.
- **Changes to check.** When a change to Meals didn't reach the account (the service refused it), a warning notice leads the tab: "2 changes didn't reach your account, so they aren't shown here. They're kept on this device; you choose what happens.", with Check them (Profile › Connection). Before, a refused entry just vanished.
- **A meal's heading**, its "Nothing yet" and its plan links take the rows' own inset (`ListRow.horizontalPadding`), so BREAKFAST sits over the names (third review).
- **A meal's entries** keep their calories on the name's line in a Windows column (`AdaptiveRow(narrowBelow: Space.xxxl * 4)`), dropping under only with large text (second review: they had dropped under at every size).
- **Sheets own their fields.** A sheet's text fields are disposed when the sheet has finished closing (`_Owns` in `meals_forms.dart`), not when its answer comes back, since the closing animation still draws them.
- **Elsewhere.** Calendar's Meals source; the Meals reminder type; Log what you ate and Add a recipe in Life's New; the setup question. No History rows.
- **How it's worked out (14.5).** What I ate today and a day's page (each entry's calories, then left or over the target), This week and the week's Average (the days that add up ÷ how many), a recipe's Ingredients once its calories add up (whole recipe ÷ servings), and What to cook (servings × batches against the meals). Calories aren't amounts, so Hide amounts leaves them. A day or recipe that doesn't add up has no ⓘ; the card already names what's missing.
- **Demo build.** A sample in memory, dated around today: ingredients with calories (Vinegar and Green papaya without), Chicken adobo (incomplete, for its vinegar), Tinola and Garlic rice, this week's prep (adobo ×3 for weekday lunches, tinola for three dinners, cooked the Sunday before), a 1,800 kcal target and some of today's and yesterday's log. Meals is off in the demo until it's turned on in What to show.

### Life: Reminders and preferences

`lib/life/reminders_tab.dart` (the tab, the whole list and `ReminderCenter`, the same tab as a page for when the shell isn't there), `reminder_page.dart` (one item's settings and `ReminderSummary`, which the event, task, learning, book and career pages show), `reminder_data.dart` (display-only derivations and `LifeReminders`), `life_settings.dart`. `reminder_widgets.dart` is gone. Scheduling stays in `device_reminders.dart`, which now records each item's `ReminderView` beside its text, so screens read a state and don't parse a sentence.

Five-second question: what will remind me, when, and how do I change that?

- **Where it lives (since 0.8, rule R8).** Reminders are about this device, not about Life, so they moved to **Settings › Notifications**, cards and all. Life's Reminders tab is gone, and with it the rule that it can't be hidden. Life's tabs are Calendar · Tasks · Learning · Books · Career. Every old way in lands on the new place: Go to's "Reminders", Help's link and the Reminders item in the Calendar, Tasks, Learning, Books and Career menus (`openLifeReminders`, through `LifeHub.openSettings`, which the shell sets). Outside the shell `openLifeReminders` still opens `ReminderCenter`, titled Notifications.
- **Header:** Settings' caption says how many are set on this device ("5 reminders set on this device"), with no actions or pill. I kept Life's arrangement when the cards moved (I picked it from two layouts on 7 November 2026).
- **This device** (the accent, 12): on or off, what the device allows, what it can do, and Send a test. Turning off says how many are cancelled and that records, the Calendar and other devices don't change.
- **Coming reminders** (8): what, and when it fires, nearest first, eight rows, then a link to every reminder. An item with no time, because it's dismissed or off, stays in date order. An overdue item with reminders off isn't "coming".
- **Quiet hours** and **What may show** (4, `SideStack`): start, end and timezone, with times picked, not typed. The notification's real words are shown, with Include the date. Titles, amounts, company names, contacts and notes never show.
- **By type** (6) beside **What happened** (6). Stopping a type that has reminders set asks first. Meals (since 0.8, cook days) and Group tasks (since 0.8, my tasks in groups) are the last rows, each only while it has something, and off until I turn it on; it isn't one of Life's Calendar modules, so `life:view` doesn't change. What happened says what became of each, and never claims one was seen: "Its time passed. Salapiya can't tell whether it showed."
- **Android order:** This device, Coming reminders, Quiet hours, What may show, By type, What happened.
- **Reminder settings** (`LifeReminderPage`): when it reminds you, Change reminder, and What you can do. Only what applies: Dismiss what can still fire; Snooze 1 hour only once it has fired, because earlier it would fire early and lose the real one; Bring back what's dismissed; Turn off (with a confirmation) or Turn on. All-day items offer no minutes before, unless one is already chosen. "Inherited" reads "Default (on the day)" or "Default (at the time)"; the stored value stays. A dismissal that came back because the item changed says so. Nothing here completes anything or marks anything as paid.
- **What each platform can do.**

  | | Windows | Android |
  | --- | --- | --- |
  | Permission | No prompt; Windows settings decide, and it can't always say | Asks once; can be refused |
  | Timing | Scheduled by Windows | Inexact; battery saving can delay it |
  | After a restart | Windows keeps the schedule | Set again at boot |
  | Limit | Nearest 128 within 90 days | The same |
  | Locked screen | Follows Windows settings | Private visibility |

  With permission refused, the switch stays on and says the device is blocking these, with where to change it.
- **Notifications.** "Salapiya reminder", then "You have something coming up. Open Salapiya to see it." With Include the date on, the date replaces "coming up". There's no reminder email in the app; V2-G's email rules are the web build's, and these meet the same default. Tapping one whose item changed opens the Calendar and says "This changed, so its reminder no longer applies."
- **Preferences** (`LifeSettings`): Show on Calendar beside Timezone. Calendar and reminder switches are separate, and nothing here deletes a record.
  - **Which tabs Life shows** left this page in 0.8 for Settings › General › [What to show](#profile-and-settings), beside Money's. The switches keep their keys and their place in `life:view`.
  - Every Life tab can be hidden, Calendar too, but one always stays: the last shown tab's switch is locked ("One always stays"), and a saved value that hides them all still shows Calendar.
  - Since What to show, a tab with records shows whatever its switch says (`LifeHub.tabsInUse`), and its switch is locked on ("In use"). So an older profile's hidden tab that has records comes back; an empty hidden one stays hidden.
  - Calendar's switch is stored in the same `life:view` preference as the others, so a backup from 0.8 with Calendar hidden won't restore on 0.7.
  - Groceries' switch isn't: it's `groceries` in `show`, and its Calendar switch is `calendarOff`, both profile preferences that 0.7 ignores. Meals' are the same (`meals` in each).
- **A hidden Calendar.** The links that name it don't show: the title bar clock's "Open Life › Calendar" and the Overview calendar sheet's button. Links to Life in general ("Open Life", an Overview row, a reminder whose item changed) land on Life's first shown tab.
- **Demo build.** Notifications, a reminder's settings and Preferences all work there, with a sample of states, kept in memory. Nothing is delivered, and Send a test says so. It can't show a permission prompt, a real notification, a refusal or what the device does after a restart.

### Life: Learning and Books

`lib/life/progress_tab.dart` (both tabs), `progress_pages.dart` (the item page and shareable lists), `progress_forms.dart` (the forms); the derivations are in `life_data.dart`. Tested in `test/progress_data_test.dart`, `progress_dashboard_test.dart` and `progress_form_test.dart`.

Five-second questions. Learning: what am I learning, how far along am I, and what's next? Books: what am I reading, and what's next on my list?

- **Header.** Each tab counts itself: "3 in progress", "2 reading". Android's pill counts that tab's overdue items, else what's due today. Windows has one chip, Add a learning goal or Add a book. Android has none: both are in the + sheet and New, unless the tab is hidden in Preferences.
- **Learning:** tiles In progress (the accent), Next date, Not started, Finished. **Now learning** (7) beside **What's next** (5), then **All learning** (12). Android: In progress, Next date + Not started, Finished, What's next, Now learning, All learning.
- **Books:** tiles Reading (the accent), On your list, Finished ("N this year" from recorded dates, else "All time"), at 4 each. **Reading now** (7) beside **Up next** (5), then **Your books** (12), with Author and Rating columns. Android: Reading, On your list + Finished, Reading now, Up next, Your books.
- **Rows** in progress: the row, a bar, "5 of 12 lessons · 7 left" and Log progress, one tap from the list. The bar has a step per lesson or page up to 24, then is one bar, so a long book is never drawn as finished. An item with no total has no bar and offers Mark as finished instead.
- **What's next and Up next:** by due date, then in the order added. What's next is anything open with a date, then what hasn't started. Up next is what hasn't started. Nothing on hold. Start and Start reading move an item to In progress with no date, because a date is the user's to give.
- **Lists:** Active, Finished, Archived, All, and search through titles and the course or author. 25 rows, then Show more. Each tab keeps its own filter (`LifeHub`). Under Finished the date column reads Finished, newest first; otherwise it reads Due.
- **Counts only.** No rates, averages or page totals: the rules define none. "Pages read" across books would add unrelated things, so it isn't shown.
- **Item page** (`LifeEntryPage`): the title, a pill and "Book · Rob Walker · Due ‹date›", then Log progress, or Mark as finished with no total, and a More menu with Edit, Start or Pick it up again, Put on hold, and Archive. **Progress** (the accent, 8) beside **About** (4), then **Reminder** and **Edit history**, which now shows progress, totals, ratings and dates started. Archived offers only Restore. A date finished shows only while finished, because a reopened item keeps its old date in its record.
- **A total of one** is how the rules hold "I don't know": the least total they allow, and their own default. The form leaves Total blank and sends 1. The item then reads as having no total.
- **Forms** (compact scale; `LifeFormSteps`). Add a learning goal, Add a book and their Edit forms: Title, Course or resource or Author, Total, how far (only with a total), Due date. Under More details: Status, Date started, Date finished (only while finished), Rating (only finished books, or one that has a rating), Notes. Edit asks why. The old form's made-up totals of 12 and 240 are gone: a skipped total sends the rules' default. Status shows Finished; the stored value stays Completed. Operations are unchanged, so older drafts open.
- **Log progress** (`LifeProgressForm`): how far, Date finished (only at the total, optional and blank), Note. It sends what the old action sent, but under the form's one command id, frozen after a lost answer. Its reason is the note, or "Progress updated" as before. Drafts are `life:progress:‹id›`; an older `life:Log progress · ‹title›` draft still opens from the id kept inside it.
- **Shareable lists** (`LifeProgressListPage`): Reading list and Learning list. "As of", counts, then what's being read or learned and what's next, with title, author or resource, due date and progress. No notes, ratings, finished items or actions.
- **States.** Nothing started: an empty state with Add. On hold: a pill; left out of Next, kept in counts. Dropped: archive it, and it reads Archived. No due date: the page says to add one for a reminder. Finished or archived: no reminder. Incomplete Life download: tiles read "Not available yet". Hidden tab: pages, Calendar rows and links still work. Type off in Preferences: the tab is unchanged, because it reads records, not the Calendar's rows. Hide amounts: nothing here is an amount.
- **Links.** Calendar rows, Reminders, the Overview's Next up and notification taps open the item's page, on both builds.
- **Demo build.** Tabs, pages and forms all work there, from `demoLife`, replayed through the real rules, with every state above. `DemoLifeWriter` checks with the rules and keeps nothing. It can't show a lost save, waiting sync, or a draft surviving a restart.

### Life: Career

`lib/life/career_tab.dart` (the tab), `career_pages.dart` (the application page, the step page and the shareable list), `career_forms.dart` (the forms); the derivations are in `life_data.dart`. Tested in `test/career_data_test.dart`, `career_dashboard_test.dart` and `career_form_test.dart`. `life_screen.dart` is now only the frame, 315 lines.

Five-second question: where do my applications stand, and what's my next step?

- **What it counts.** Current records only: how many are active, at each stage, closed by each outcome, and what's next. No Career reporting exists in this app, and L05 is deferred, so there are no rates, no time in stage and no results by source.
- **Header.** "5 active". Android's pill counts overdue follow-ups, else what's due today. Windows has one chip, Add an application; on Android it's in the + sheet and New.
- **Tiles:** Active (the accent, "1 saved, not sent"), Interviewing (Interview, Technical assessment and Final interview), Next step (what comes after anything overdue), Follow-ups due ("Oldest N days").
- **Where they stand** (8): each open stage with its count and a `SlimBar`, then how many are closed, by outcome. **Next steps** (4): overdue follow-ups first, then by date. An interview that has gone by isn't next. **Your applications** (12): Company and role, Stage, Applied, Next step. Active, Closed, Archived, All; Stage in the corner menu; search through company and role only, because the rest is private. 25 rows, then Show more.
- **Android order:** Active, Interviewing + Next step, Follow-ups due, Next steps, Where they stand, Your applications.
- **Follow-ups are due dates.** A Follow-up step past its date is Overdue on Career, the Calendar and Reminders, like an application's follow-up date. Interviews and assessments stay Past. This narrows my earlier rule (past events aren't late) for this one kind (decision log).
- **Application page** (`LifeApplicationPage`): the position, a pill, "Company · Applied ‹date›" or "Not sent yet", then Add a step, Change stage and a More menu with Edit application, Record outcome, Mark follow-up done and Archive. A closed one offers Edit, Reopen and Archive; an archived one only Restore. **Where it stands** (the accent) over **Steps** (8), beside **About** (4), so nothing empty sits beside a long About. Then **Documents**, **Job description**, **Follow-up reminder** and **Edit history**, which shows stage, outcome and every field, with salary hidden as it should be, and stored reasons in plain words (`lifeReasonText`); what's stored doesn't change. On a phone About folds into a closed **Details** card at the end, "Company · Stage" (since 0.8, F16).
- **Step page** (`LifeStepPage`): the kind, a pill, then Edit step and a More menu with Mark as done, Cancel step, Mark as not done and Restore step, each only where it applies. **When** (the accent; `LifeWhenCard`, shared with events) beside **About**, then **Reminder** and **Edit history**. A step on a closed or archived application is read-only and says why, because the rules refuse any change. A step that records what happened (Submission, Response, Offer, No response, Note) is always done, so it offers neither Mark as done nor Reopen.
- **Shareable list** (`LifeApplicationsListPage`): active applications, with company, role, stage, date applied and the next date. No notes, contacts, salary, links or documents.
- **Private data.** Contact, notes, salary, the posting link and the job description show only on the application's own page and forms. Search never reads them. Notifications stay on the generic words: no title, company, contact, amount or note.
- **Expected salary** is a money figure in its own currency, and is never summed. `salaryLine` writes it ("₱60,000.00 to ₱80,000.00 a month", "USD 3,000.00 a month"); it doesn't use `amount`, because that's always pesos. With Hide amounts on it reads "Amount hidden" on the page, in Review, in Edit history and in Changes to check. Edit locks a salary already held and keeps it in the command; a lock is decided once, as the form opens, so it can't close on someone typing.
- **Forms** (compact scale; `LifeFormSteps`). Add an application: Company, Position, Stage, Date applied (only once sent), In this stage since (only past Applied), Next step, Follow up on. Under More details: Location, Work arrangement, Posting link, Found through, Expected salary (Currency and Paid per only once there's a figure), Technologies, Job description, Contact, Resume used, Notes. Accepted isn't a stage to choose: it comes with its outcome. A company and role already here shows a warning and This is a separate application, only then.
- **Change stage, Record outcome and Reopen application** (`LifeStageForm`): each asks only what it needs, then Why, and every other field goes along unchanged. Accepted sets its stage as well, so the two can't refuse each other. Leaving Saved asks for the date applied; going back to Saved says that date is cleared, because the rules insist. Review on Record outcome says what stops and what stays. Reopening after Accepted asks for a stage.
- **Add a step** (`LifeStepForm`): Type, Date, Time (All day only for a follow-up), Which one? when the clocks repeat a time. Under More details: Timezone, Location or link, Preparation notes, How it went (once done). A step that records what happened asks only when, and what happened, and saves as done, so the rules never refuse it. The time fields are shared with Add event (`LifeTimeInputs`).
- **Saved drafts.** Every form's draft has a real title and opens its form, including drafts the old forms left.
- **Changes to check.** Use my edit shows only when the rules would take it, so a step on an application that has since closed can only be kept.
- **Links.** A Calendar row or notification for a step opens its page; one for an application's follow-up date opens the application.
- **Sync.** Every record works offline and queues as before; saving refuses while a connection is unfinished, with the fields kept. A lost answer freezes the form. Check again recognizes the application it already saved, so it's never refused as a duplicate of itself.
- **Demo build.** Tab, pages and forms all work there, with every stage and outcome, a step in another timezone, an overdue follow-up and a salary in another currency. It can't show a lost save or waiting sync. Accounts stay on ₱29,300.75.

### Life: Documents

`lib/life/career_documents.dart` (`LocalLifeDocuments`, `LifeDocumentsCard`); the interface, `LifeDocuments`, is in `life_data.dart`. Preview and opening in another app are shared with Money's Files (`previewImage`, `openPlainCopy` in `lib/finance/file_access.dart`, same look). Tested in `test/career_documents_test.dart` and `p5_documents_test.dart`.

- **What's different about documents.** A document's details are a Life record, which syncs. The file is encrypted on the device that attached it, and backups hold no files. So the card says where each one is, and what's offered follows from that.
- **Rows:** the file's name, then type, size and "On this device" or "Not on this device", with a corner menu. Archived links sit behind Show archived.
- **Menu, only what can work:** Preview (images on this device), Open in another app, Save a copy, Remove from this device, Archive link. A file that isn't here offers Restore from your original and Archive link. An archived link offers Save a copy and Remove from this device if it's here, and Restore link.
- **Attaching** asks first, with the file's name, type, size, "Not virus-scanned" and what happens to it. Only then does it write the encrypted file, save a draft and link it, so saying no keeps nothing, and being interrupted leaves something to finish.
- **Not attached yet:** a file interrupted part-way shows on its application with Finish attaching and Let go. If the application changed in between, Finish attaching reads the kept file back and links it afresh, because a file's encryption is tied to the application's version. So nothing has to be chosen again and a draft can't get stuck. This goes further than the plan's Choose the file again.
- **Confirmations.** Remove from this device says Salapiya keeps the details but not the file, and that there's no cloud copy. Archive link says the file stays. Let go says it was never attached and that the original stays where it is.
- **Saved drafts:** a half-attached file reads Attach a document, with its file name, and opens its application. Discarding it takes its encrypted file too, because nothing else could ever reach it. A draft whose application has gone says it can't open, and a tap never fails.
- **Changes to check.** Use my edit shows only when the rules would take it, so a document's refused link can only be kept.
- **Sync.** Attaching works offline. Its details queue and sync as any Life record; the file never leaves the device. Another device shows Not on this device, as does a profile restored from a backup, and Restore from your original brings it back.
- **Privacy.** Files are private to the application's page. They're never in a list, shared view, notification or the bell.
- **Demo build.** The card shows a file here, one on another device and an archived link, built through the rules. Every action says "Files need the encrypted store, so the demo can't open or save them." It can't show the picker, preview, opening a file, a half-attached file or a restore: those need the real build.

### Profile and settings

`lib/profile/`: `profile_page.dart` (the frame both pages share), `profile_source.dart` (`ProfileSource`, which real and demo builds share), `profile_actions.dart` (`ProfileActions`, everything these tabs can ask for, and the real build's `LocalProfileActions`), `profile_data.dart` (display-only derivations and both tab lists), `profile_tab.dart` (Profile and Settings › General), `help_tab.dart`, `help_data.dart`, `connection_tab.dart`, `connection_pages.dart`, `devices_tab.dart`, `backup_tab.dart`, `backup_pages.dart`, `profile_demo.dart`. Since 0.8 this is two pages, **Profile** and **Settings**; I kept this heading so links to it still work.

- **Five-second questions.** Profile: who is this profile, and where is it kept? General: how does the app look and behave on this device? Notifications: what will remind me, when, and how do I change that? Connection: is my data on this device only or syncing, is it healthy, and does anything need me? Devices: which sign-ins have my profile, and is anything wrong with one? Backup & Recovery: is my data safe, when was my last backup, has anything changed since, and how do I get it back? Help: how do I find the answer to what I'm stuck on?
- **Frame.** One frame (`ProfilePage`), two pages. "Profile" has Profile, Connection and Devices; "Settings" (`settingsPage`) has General, Notifications, Backup & Recovery and Help, and Security joins it with the app lock. A link to a tab on the other page (At a glance's Backup & Recovery, Backup's Connection) swaps pages through `onOtherPage`. `AppTabs` and a caption that says what the tab is for; on Notifications it counts the reminders set on this device. The doors are in [App shell](#app-shell). There's no status pill: At a glance and Connection say it. A link to another tab moves the open page there and never opens a second copy, because the shell holds each page's tab. A failed preference save shows on every tab of both.
- **Profile.** **This profile** (8, accent) beside **At a glance** (4), whose rows move to Connection and Devices, and to Settings › Backup & Recovery. On a phone, in that order. Nothing else, until the profile picture joins This profile. The profile id is under View details, and the Google email doesn't show here. The demo's tools sit under them.
- **General** (Settings). **Appearance** (8: theme, text size, reduce motion) beside a stack of **Hide amounts** (its switch in `toggle`) over **Defaults** (4: Default group, Life preferences), then **What to show** (12). On a phone: Appearance, Hide amounts, Defaults, What to show. Notifications has no row here, because it's the next tab.
- **What to show** (`lib/profile/what_to_show.dart`, since 0.8; tested in `test/what_to_show_test.dart`). One rule: **a tab shows when it's on or has something in it.** Nothing with records is ever hidden.
  - **The card.** Money beside Life, one column under 528 × the text scale. A switch per tab (`SwitchRow`, with a quiet note under the label when it's locked), then "Also keep track of": Debts and loans, Bills shared with others. Caption: "A tab shows when it's on or has something in it. Turning one off keeps everything."
  - **Locked switches.** Accounts and Activity read "Always on". A tab that holds something reads "In use" and stays on. Life's last shown tab reads "One always stays".
  - **Holds something.** Cards: a card. Planning: a budget, goal or recurring item. Import: an import. Files: a file. Reports: never, it only shows when it's on. Debts and loans: a debt. Bills shared with others: a profile signed in with Google, because it can be in a group. Life's tabs: their own records; Groceries: a list or a usual item; Meals: a recipe, a plan or a logged entry (ingredients that price memory filled don't count). The demo's sample doesn't count.
  - **No saved choice** (a profile from before this build, or one that came by Google or Restore) means everything shows. Turning the first switch off starts from everything, so only that one goes.
  - **An unfinished first download** can't count anything, so only the chosen tabs show and the rest join when it finishes.
  - **Where it's saved.** Money's tabs and the two topics are the profile preference `show`: per profile, on this device, in a backup, not synced. Life's tabs stay in `life:view`. They can't share one preference: 0.7's `validateLifeView` takes exactly three keys, so a Money key in `life:view` would make 0.7 refuse every backup from this build. On 0.7 a backup's `show`, `started` and `startedSkip` are ignored, and dropped at its next preference save, so everything shows there.
- **Default group.** The same saved value as the chooser and the Group page (`sharedDefaultGroup`, through `SharedHub.setDefault`). It lists only with two or more active groups, because with fewer Groups never asks. A default that was archived or left reads Ask me each time, with a note.
- **Edit name** is a short form, a modal with its error on the field. A profile's name isn't synced, so on a connected profile the form says it changes the name on this device.
- **Decorative effects** left the real Profile tab, because no redesigned screen reads it. The saved value stays, and the demo keeps the switch.
- **Help.** Search filters every question on the page; it works offline and sends nothing. Six topic cards at 6, then About Salapiya with the version and Licenses. Questions open in place and link to their screen, or to another Settings tab (a `HelpLink` with no destination, like "Open Notifications"). The words live in `help_data.dart`; Sync has "How do updates work?" since 0.8.
- **Updates in About** (0.8, 3.19; `lib/app/update_views.dart`, `update_controller.dart`, `updates.dart`). About stays the last card, 12 wide. Under the version, one status block (`UpdateAboutStatus`, a live region):
  - a newer version: an information notice, "Salapiya 0.9.0 is available", its size and "Salapiya checks the file before it installs", with Install and restart (Install on Android) and What's new;
  - otherwise "You have the latest version" (or "Not checked yet") and "Checked today, 9:14 AM" in Manila time, then Check for updates (secondary, the card's full width, busy while it asks). A failed check adds a warning notice in place: "Couldn't reach GitHub…", "GitHub asked to wait. Try again after 3:40 PM." or "GitHub's answer couldn't be read…";
  - while it downloads: "Downloading 8.1 of 17 MB", a progress bar and Cancel; then "Starting setup. Salapiya closes and opens again." or "Opening Android's installer…". A failed download or hand-off shows why, in a warning notice, and says nothing was installed.
  - A test build says "Test updates from ‹feed›" above it. The demo shows the version only.
- **What's new** is a page with the release notes as selectable plain text, never web content or links, titled "What's new in 0.9.0" with the size as its caption.
- **Before installing** (`BeforeInstallBody`, `showAdaptiveModal` as a choice: a dialog on Windows, a sheet on Android): "Install Salapiya 0.9.0?", the backup line ("Save a backup first? Your last one was on 23 Nov 2026, and your records changed since.", or that there's none from this device yet), the waiting changes as an information notice ("2 changes are waiting to sync. They're saved on this device and upload after the update."), then what happens next. Install and restart or Install, Cancel, and Save a backup first, which opens Settings › Backup & Recovery. The download starts only after Install.
- **Android's permission** (`InstallPermissionBody`), only when "Install unknown apps" is off: a sheet, "Let Salapiya install its update", three numbered steps (Tap Open settings; Turn on Allow from this source; Come back. The update carries on.) and a quiet line that Android still asks to confirm and checks it's from Salapiya. Open settings and Cancel. Coming back checks again and carries on, or says installing wasn't allowed.
- **Notifications.** Life's old Reminders tab, moved whole ([Life: Reminders and preferences](#life-reminders-and-preferences)): This device (12, accent); Coming reminders (8) beside Quiet hours over What may show (4); By type (6) beside What happened (6). Android keeps its order. The demo shows no state bar here. Since 0.8 **Updates** (`UpdatesCard`) is last, 12 wide and last on a phone: Check for updates automatically as the switch in its header, then "Once a day when online. Sends no account or device details. Checked ‹when›." Off, it says nothing is sent and Help › About can still check; no request goes out at all. The demo has no Updates card.
- **Life.** Life preferences opens `LifeSettings`, which isn't rebuilt. `ReminderCenter` stays as `openLifeReminders`' fallback outside the shell.
- **Connection.** **Sync** (8, accent) says the state, why, Last synced and the Google account, with one main action. **Waiting and to check** (4) has Money, Groups, Life and Lists, each going where it's handled; Lists opens its first change to check, since lists have no screen of their own yet. **Needs review** (12) shows only when something does. **Lists to check** (12) shows only when a list change was refused, on its own card so money's Needs review and its caption stay as they are; each row is the list or item, where it is and why. **Sync on this device** (6, its switch in `toggle`, with Sign out) beside **What's shared with the service** (6). With no connection, Sync beside What's shared. On a phone: Sync, Needs review, Lists to check, Waiting and to check, Sync on this device, What's shared.
- **Lists sync test (debug)** (12) is the last card on Connection in debug builds with a real profile: counts, then Add a test list, Rename it and Tick one, written through the real store. `kDebugMode` is a constant false in release, so it's compiled out; the demo never shows it. It lives here, not in the component gallery, because the gallery runs as its own app with no profile or connection.
- **States** (`ConnectionPhase`, from `phaseOf`): On this device only, Can't connect in this build, Waiting for Google, Google account chosen, This account has a different profile, Connection not finished, First download not finished, Checking a restored backup, Signed out, Sync paused, Syncing, Can't reach the service, N changes waiting, Needs review, Synced, Connected account deleted. `offered` lists what each allows and nothing else, so nothing is offered and then refused. Transport comes from `store.db.currentStatus`, because `label` stops at Needs review.
- **Group refusals** say how many there are and link to Groups, on Connection only. They don't count towards Needs review, because nothing can clear them yet. The bell and pill don't change.
- **A change to check** (`ChangePage`) says why, what can be done, and what it was in plain labels. Reasons are shown through `changeReasons`; the stored words don't change. Amounts mask with Hide amounts, and other saved values under View details don't show while hidden. Send this change appears only when the service has no record of it, and goes under its original id.
- **A list change to check** (`ListChangePage`) has the same frame: **Why this needs a look** (7, accent) says why and what each choice does, with **Keep theirs** as the main button and **Use mine** beside it, offered only when theirs moved on or went (or the change came from a backup). **What changed** (5) lists only the fields that differ, Theirs then Yours, with the rest of theirs under View details. Estimated prices and planned amounts mask with Hide amounts. On a phone: Why, then What changed. Reasons are shown through `listReasons`.
- **Connecting.** Review connection looks the account up, then shows one disclosure. A different profile stops at the tab: Save a backup, then Use that profile, or Keep this profile. Don't connect signs out of Google with nothing uploaded. A saved backup lasts across tab changes. There's no disconnect for a connected profile, because no rule exists: pausing, signing out, removing the profile and deleting the account are the ways out.
- **Signing in on Android (0.8).** Google's account list opens over the app from every Sign in with Google button. While it's open, Sync keeps its state (On this device only, Signed out) and the button is busy; Waiting for Google is only for the browser. If the list can't open, the browser does and Sync shows Waiting for Google with the same neutral notice as onboarding. On Devices, Delete's row reads "Choose your Google account" while the list is open, and after a move to the browser "Finish signing in with Google in your browser. Google's account list isn't available on this device." Closing the list reads "Sign-in cancelled." as before. The demo's Show a state has "Waiting for Google: the account list couldn't open" on Connection and a matching Google state in First-run preview.
- **Devices.** **Signed-in devices** (8) lists after the first frame: this device first, then active, then ended, with Revoke on each active row. **Lost a device?** (4). **Remove or delete** (12). A local-only profile, or one with its account deleted, has a This device card and Remove. Offline it says it needs a connection and offers Try again. Signed out, it says to sign in and doesn't reach for the list. Dates read in Manila, "Not recorded" when the server has none. Session ids never show.
- **Consequential actions.** Revoke, Delete account and Remove keep their typed phrases, through `showTypedConfirmation`. Delete has a step before it: Sign in with Google again, which opens it for five minutes. The server's own check is unchanged. After a refusal or a lost answer it starts from a fresh sign-in, and the server's recorded outcome answers the retry. After deletion, this session offers only Remove. Sign out has a plain confirmation with the waiting count. Pause needs none. Remove and Delete count what's waiting.
- **Backup & Recovery.** **Your backups** (8, accent): the last backup and whether records changed since, Save a backup, Check a backup. **How to get it back** (4), by whether the profile is connected. **What's in a backup** (12): In it (lists included), Not in it, Your files, Groups and Lists ("Your lists and changes to check. Group lists come back from the group"). On a phone: Your backups, What's in a backup, How to get it back. "Changed since" compares counts; there's no day limit, because no rule defines one. A failed backup shows until the page closes.
- **The device note.** After a saved backup, `recordBackup` writes its date and counts to `life_device` under `backup:last`. It doesn't sync, isn't in a backup, and needs no migration. Failing to write it doesn't fail the backup.
- **Save a backup** (`BackupSavePage`): what it holds, New secret or One I have, the secret masked with Show and Copy, a tick, then Save backup. The secret masks again when the app leaves the foreground, takes no keyboard learning, has no draft, and goes with the page. Copy says the clipboard is the user's to clear. Screens aren't blocked from capture. During an unfinished first download it says the backup holds only what has downloaded.
- **Check a backup** (`BackupCheckPage`): the secret, then the file, then what's inside in plain words (Lists reads "3 lists, 45 items", "None", or "Not in this backup" for one from before lists), and whether it's this profile's. A wrong secret errors on its field. Nothing on the device changes, and only what's shown is kept from the opened backup.
- **Restore** isn't offered with a profile in use, because the rules refuse it. The tab says where it happens.
- **Privacy.** The Google email shows on Connection only. Device names are platform names. Ids sit under View details. This section has no shareable views.
- **Offline.** Profile, Help, saving and checking a backup, removing the profile and pausing all work. Sync now, Devices, Revoke, Connect, Delete account and Send this change need a connection.
- **Demo build.** The same tabs from a sample, with Demo tools on Profile and a demo-only Show a state menu on Connection, Devices and Backup & Recovery, covering each state above. Actions show their confirmation, then say nothing happened. It can't show real Google sign-in, sync, revoking, deleting, the system's save and open windows, a real secret or a real restore. `ProfileExperience` was retired in the consistency pass.

### Onboarding

`lib/onboarding/`: `records_map.dart` (the map, its views and their words), `onboarding_data.dart` (`DeviceStart`, `StartupProblem`, words for a device with no profile), `onboarding_actions.dart` (`OnboardingActions`, everything these screens can ask for, and the real build's `LocalOnboardingActions`), `startup_pages.dart`, `greeting_page.dart`, `greeting_preview.dart`, `welcome_page.dart`, `setup_page.dart`, `start_page.dart` (the question, since 0.8), `google_page.dart`, `restore_page.dart`, `onboarding_demo.dart`. `lib/design_system/welcome_frame.dart` is the frame; `LocalBootstrap` stays in `lib/local/local_profile_view.dart`. Tested in `test/onboarding_data_test.dart`, `onboarding_pages_test.dart`, `onboarding_form_test.dart` and `onboarding_restore_test.dart`.

- **Five-second questions.** Opening: is my data all right? Startup failure: what went wrong, what's safe, and what can I do? Greeting: what is this, and how do I begin? Welcome: how do I start, and which way is right for me? Local setup: what do you need from me, and what can wait? The question: what do I want this for? Google: what happens next, and what leaves this device? Restore: is this the right backup, what will I get back, and what won't I?
- **What the standard doesn't cover here.** These are single steps with no records yet, so there are no tabs, KPI tiles, charts, tables, amount columns, `ListEnd`, Show values, shareable lists, or hidden-amounts and incomplete states. Tokens, cards, compact forms, errors on their field, one main action, large text, hit areas, the sweep and the demo all apply.
- **Frame** (`WelcomeFrame`). On `canvas`: the logo, a Back row on a step, a step line where there is one, the title and a caption. `aside` sits beside the content at the same height on Windows from `DashboardGrid`'s medium width (7 + 5); otherwise, and always on Android, `lead` comes first and `stacked` follows in one column. Since 0.8 Welcome and Create profile pass no `lead`: in one column the way forward comes first and the map folds under "Where are my records kept?" (`RecordsFold`). Google and Restore keep the slim map on top. With no `aside` it's one 640 column. Windows centers it in the window, and Android starts at the top.
- **Where your records live** (`RecordsMap`, `recordsCard`). This device, Salapiya's service, Google and a backup file, each saying what it holds. A lit place on a solid line holds records or is getting them; a quiet one on a dashed line doesn't. Views: `local`, `google`, `chosen`, `restore`, `restoreConnected`. Each box is as tall as its text, the lines take the card's spare height, and one line sits under it (`recordsCaption`). Screen readers hear the full sentence (`recordsWords`). A phone gets one row of circles; at 150% text and up, just the sentence, because the labels have no room.
- **Opening** (`OpeningScreen`). "Opening Salapiya · Checking what's on this device". After 5 seconds it adds that nothing is lost by closing, which is true because creating, restoring, removing and migrating all resume or roll back. It claims nothing else.
- **Startup failure** (`StartupFailurePage`). A title per problem (`StartupProblem`), then What happened, What's safe and What you can do, then Try again. Show details holds the rule's words and, on Windows, the folder. Try again is the only action: the rules refuse a restore once anything is saved, and offering one where the key can't be read could overwrite the only key if the OS credential comes back. An exception's own text never shows, because it could quote a key. A saved stage of `removing` or `restoring` decides the words, whatever went wrong under it. `startupMessages` holds the table to the rule files.
- **Greeting** (`GreetingPage`, `GreetingPreview`). The first screen with no profile open. On Windows from 1008 wide: the logo, a large headline ("Keep track of your money and plans in one place."), the four sections with a line each, Get started and that Salapiya never moves money, on the left (5), beside a sample of the app on the right (7). Otherwise, and always on Android, it stays simple, with no sample: the logo, the headline and the four sections, centered, with Get started pinned at the bottom. It fits one screen; only a very short screen or large text scrolls, and the button stays in reach.
- **The sample** (Windows only) is built from the real cards, tinted as the screen's one accent, and marked Sample. Its figures are made up and fixed, not the demo's records. It can't be pressed or focused, and screen readers hear only that it's a sample with made-up figures, so nobody can take it for a real balance.
- **The greeting** is the app's one introduction, so Welcome doesn't repeat it. There's nowhere to save that it was seen before a profile exists, so it shows each time the app opens with no profile. With work in progress (a sign-in, or a first run or restore that stopped part-way) it steps aside for Welcome, which has something to say. Someone who has just removed a profile goes straight to Welcome.
- **Welcome** (`WelcomePage`). "Set up Salapiya". Since 0.8 the card is "Start here" and has one main button, **Start**, with "On this device. No account or internet needed." under it. It was three equal rows, which asked a technical question first.
  - **I've used Salapiya before** opens in place to Continue with Google and Restore from backup, each with its "Best if" line. It starts open when Start can't be used, because an earlier profile's files are here.
  - **Windows:** the privacy card under the choices (`SideStack`) and the map beside them. Hovering or focusing Start or a row shows it on the map.
  - **A phone, and a narrow window:** Start first, then "Where are my records kept?", which opens to the slim map and the privacy card. On a phone Start is as wide as the card.
- **What Welcome reads** (`DeviceStart`, read only, after the first frame). The saved stage, whether a profile's files are there, and the kept profile's name. The key never leaves `readDeviceStart`, and a test on a real store holds it to what `create` does. An earlier profile's files turn Start off, with why; Google and Restore stay. A first run or restore that stopped part-way leaves only Start, which carries on. "The last profile on this device was removed" shows after a removal. A sign-in that survived a restart shows with Continue.
- **Local setup** (`ProfileSetupPage`). Two steps on one page since 0.8: the name, then the question, where the profile is created.
  - **The name step.** Display name and Theme, which shows as it's picked and goes back on leaving, because only a new profile keeps it. A note on pesos, Manila time, encryption and that no accounts are added. The caption says what's next: "A name and a theme. Next, what you want to keep track of." The button is **Continue**. A name the rule would refuse stays on this step, with the rule's own words on the field.
  - **The keyboard.** With the keyboard up for the name, the buttons scroll to just above it, so Continue is never under the keys.
  - **A refusal** about the name goes on its field, back on the name step if it came from creating; anything else is a notice above the buttons of the step that was pressed.
  - **Part-way.** If a first try stops part-way, the name and theme are fixed, the button reads Try again, and it calls `reopen`, because creating again would be refused by the check the first try set. The question isn't asked again: its answers were saved with the name. Leaving then doesn't ask, because nothing is lost.
- **The question** (`StartQuestion` in `start_page.dart`). "What do you want to keep track of? · You can change this any time in Settings." A checklist: Everyday spending (ticked and locked, "Always on"), Debts and loans, Credit cards, Bills shared with others, Tasks and calendar, Groceries and Meals and meal prep (since 0.8, both unticked). It starts with Everyday spending and Tasks and calendar. Back returns to the name with nothing lost, and so does the device's Back. **Create profile** is here, so it's in reach with the keyboard closed.
  - **What each tick turns on.** Everyday spending: Money's Accounts, Activity and Planning. Debts and loans: Getting started's third step, and the debt actions in the Overview's and Money's New. Credit cards: Money › Cards and the card actions. Bills shared with others: Add shared expense in the Overview's New. Tasks and calendar: Life's Calendar and Tasks, and Add task in the Overview's New; without it Life shows Calendar alone. Groceries: Life › Groceries and Add to groceries. Meals and meal prep: Life › Meals and Log what you ate. Off to start: Reports, Import, Files, Groceries, Meals, Learning, Books and Career.
  - **Windows** puts **What you'll see** beside the list (7 + 5): Money's tabs, Life's tabs, what New offers and Getting started's steps, changing as the ticks do. A phone has the list and the buttons.
  - **Saved** (`StartChoices`). `show` and `started: open` go in with the profile's first preferences, then Life's tabs are saved. If that second save fails the profile still opens, with every Life tab on. A first run that stopped part-way and carried on also has every Life tab on.
  - **Google and Restore** have no name step, so no question: everything shows, and Settings › General › What to show changes it.
- **Google** (`GooglePage`). One page by state, using Connection's `phaseOf` and `offered`: What happens next with Google's own button, Waiting for Google with Cancel sign-in, Google account chosen with Review connection and Don't connect. On Android (0.8) step 1 reads "Choose your Google account. The list opens here, in Salapiya.", and while Google's list is open the card stays as it is with Google's button busy: no Waiting card behind the list. If the list can't open, the browser does, and Waiting for Google adds a neutral notice under its sentence: "Google's account list isn't available on this device, so sign-in opened in your browser." Windows, and an Android build without the list, say Google opens in the browser. On What happens next, Google's button is centered on its own row under the steps, at its own size (the artwork is never stretched), because signing in is what the page is for; its spinner goes under it. Connection keeps the button at the start of its row. Review connection looks the account up, then opens the disclosure with what this path does: a profile found downloads, and a new account names the profile it creates. Every fact of the disclosure stays. When the profile opens, the page closes and the shell shows the first download.
- **What leaves first.** Signing in tells Google nothing about records. Reviewing lists the device's type under the account's sign-ins, before the disclosure, because `boundary()` registers it. The steps and the map both say so.
- **Words without a profile** (`noProfileNote`, `noProfileError`). A device with no profile has no records to reassure anyone about, so these say nothing changed. An error left from opening the app waits until something is tried.
- **Restore** (`RestorePage`). Step 1: the file, then the secret, then Open backup, with What comes back under them. A wrong secret errors on its field and the file stays chosen. Step 2: the backup's name, when it was saved, what's in it (with the same Lists row as Check a backup), What doesn't come back and, for a connected backup, the Google account and what's checked after signing in. A dialog says what changes, what stays and how to undo it. Then a one-column finished page with only what applies.
- **What a restore checks first.** `$owner.sqlite` being there means the rules would refuse it after doing all the work, so the review says so and offers Choose another backup only.
- **The secret.** Masked, no keyboard learning, no draft, cleared the moment the backup opens. The opened backup goes after restoring, or with the page.
- **Interruption.** Back is off while restoring. A restore that stops before its checkpoint changed nothing; after it, startup finishes it. On the page, Try again calls `reopen`, with no second restore and no dialog.
- **Offline.** Opening, the failure screen, Welcome, local setup and Restore all work. Google sign-in, lookup, connecting and the first download need a connection.
- **Privacy.** No email or id on Opening, the failure screen, Welcome or setup. The Google page shows the chosen account's email. Restore's review and finished page show the email saved in a connected backup, only after its secret has opened it. The profile id and format number never show.
- **Demo build.** First-run preview opens these pages on `DemoOnboarding`, with a demo-only Show a state menu covering each state above. It can't show real sign-in, a browser, the system's file window, a real secret or restore, a real failure, or a restart. Saving says nothing happened.
- **PRODUCT §12's tutorial.** Built in 0.8: the starting goal (the question) and the Getting started checklist, which is on the [Overview](#overview-dashboard). Not built: the preference step, the guided lessons past the first expense and the replayable tour. Empty states, in-place help, Help and the demo build are the rest of what exists.

### Section screen standard (the Overview's quality bar)

I approved this standard on 2026-10-30. The Overview (above) is the reference for every section screen. A section keeps its own content and features, chosen to answer its own questions, but builds them in the same design language, at the same level of finish. Don't copy Overview cards one for one. Pick the widgets that suit the section, and build them the same way.

- **A card of rows into a section's pages** (approved 24 November from Meals): on a phone, the ways into a section's own pages are one card of full-width rows (`PlacesCard`), each with an icon, its name, what's there in a line ("3 recipes", the current plan) and a chevron, 48 tall at least, never loose text links under the content, nor page doors hidden in a corner menu. Phone-first sections applied it to Money, Debts and Life; Groups' Bills has no page doors of its own.
- **A phone's order** (since 0.8, Phone-first sections): written from the section's own question, not from the Windows grid. The one accent tile, with what the other tiles said as a line in it and its footnote behind ⓘ; then the list the tab is named for, as two-line rows; what needs me, when there's something; the card of rows; and the charts last, folded under **Charts** (`FoldCard`). A page puts its accent, then its lists, then About folded under **Details**. The `stacked:` list is also a narrow Windows window's column, so each phone order sits behind `!isDesktop` and Windows keeps its own.
- **Start from the user's question.** Write down the section's five-second question, e.g. "what do I owe and what's next?" for Debts. The first tab, or the top of the screen, answers it. Detail goes in the other tabs.
- **Page anatomy.**
  - **Windows:** a `PageHeader` (title, plus a caption with context such as the date or period). Page-level actions sit at the right end of the title row, ending at the content's edge, never floating mid-row.
  - **Android:** no page title, because the app bar has it. The context row is one compact row, 48 tall, with an optional status pill at its end, and sits 4 above the tabs. No action buttons that repeat the + button above the dock.
  - **Tabs** (`AppTabs`): used when a section has two or more views. Labels capitalize each main word ("Debts & Dues").
  - **Notices:** under the tabs, only when they apply.
- **Grid** (`DashboardGrid`, 12 columns; one column on Android, in the phone's order above):
  - Mix card widths with purpose: a hero card at 8 with a side card at 4; pairs at 6 + 6 or 5 + 7; tables and long lists at full width. Small tiles pair up on phones (`PairCard`).
  - Cards in a row share one height. A chart or figures card that may end up shorter uses `OverviewCard(centered: true)`. A list always starts at the top, under its header, and closes with `ListEnd`, so the space below reads as the end of the list.
  - When a card is left with empty space, fill it with something useful, such as a `StatStrip` of figures or a per-item breakdown. Never fill it with decoration, and never leave a large gap.
- **Cards** (`OverviewCard`):
  - **Header:** a `titleSmall` title and a `bodySmall` caption. A header's link or control and its corner menu center on each other.
  - **View controls:** a small segmented control (`MiniSegmented`) at the header's end. It moves under the heading when the card is narrow.
  - **Layout or settings choices:** an icon menu in the corner (`AppIconButton` + `MenuAnchor`, `corner:`), not a second segmented control.
  - **Links:** small `CardLink`s, never full-size buttons, in a card header.
  - **Negative states are red** (approved 25 November, Simpler groups review 1): Disputed, Refused, Late and Overdue show as a `StatusPill` in the error tone (icon and words, like Delete's red), never as a gray word in a row's second line. Neutral endings (Cancelled, Reversed) stay gray.
  - **Answers in a row** (same day): mine to give is a filled button, someone else's (Confirm for Nico) is outlined; never a link.
  - **A segmented control in a card header** goes in `trailing`, which moves under the title when the card is narrow, never in `toggle`, which floats over the header on a phone and is for an `AppSwitch`.
  - **A tab's important actions are buttons** (approved 25 November, Simpler groups): what the tab is for (New list, Move a list here, Invite someone, Start a poll, Confirm in a row) is an `AppButton`, or an add row, never a text link, because a link reads as a secondary option. Links stay for "see more" and moving between pages.
  - **Add rows** (since 25 November, from Groceries): where adding is the tab's main job, Windows puts a row of fields with Add in the accent card (8) beside a small summary (4), and Enter adds and clears the row; a phone puts one field first, where Enter adds, with an icon for Add with details. Group lists and Tasks use it.
  - **Accent:** at most one accent card per screen.
  - **KPI tiles** (`KpiTile`): icon badge, label, a `MoneySize.tile` value, a `ChangeLine`, a `Sparkline` and a caption. Tiles in a set share a label height, so their values line up.
- **Data display:**
  - **Tables:** shown as columns at 528 × the text scale and wider, and as rows below that. The amount column has one measured width (`moneyColumnWidth`), so every column starts at the same x on every row. Headers use `labelMedium` in `secondary`, with hairline dividers.
  - **Charts:** use the `kit/charts.dart` wrappers and follow the §5 chart rules.
    - Put a `StatStrip` under a chart when it adds meaning.
    - "Show values" sits 16 below the content above it.
    - An interactive chart (hover or tap to select) shows the same detail elsewhere too, such as in its legend, by keyboard and to screen readers.
  - **Changes:** whole basis points through `ChangeLine`, with an arrow and words, so meaning never rests on color alone.
  - **Progress:** `SlimBar`, or `SegmentBar` (one step per payment or installment). The row carries the words in its semantics label.
  - **States:** every card has an empty state, a "Not available yet" state (incomplete download) and a hidden-amounts state ("Amounts hidden" for charts).
- **Sizes and touch:**
  - **Data screens** (dashboards, lists, tables, reports) use the compact Overview sizes.
  - **Forms, editors and dialogs** are scaled down too, but stay easy to read:
    - Controls look about one step smaller than today's 48 on Android: buttons and segmented controls around 40, fields as tight as their label and helper text allow.
    - Spacing between fields and groups tightens.
    - **Readability floor:** typed values and body text never go below `bodyMedium` (14 on Android, 13 on Windows). Labels, helper and error text never go below 12. Errors and help (§6) stay fully visible.
    - **Metrics:** §3's compact form scale (`CompactForm`), which I approved on a sample form while building Debts; every form uses it.
  - **Android:** every control keeps a 48 × 48 hit area (`TouchArea`).
  - **Large text:** nothing is truncated at 200% text. Controls scroll sideways or wrap rather than shrink their text.
- **Shareable views:** when users show a list to other people (dues, balances owed, statements, a group's bills), offer a List layout. It has a period heading with "as of ‹date›", the totals, and every item in one table with no row limit, so one screenshot says it all.
- **Demo data:** the section's demo build shows populated, realistic content. It follows `overview_demo.dart`: a sample replayed through the real rules, dated relative to today, and agreeing with the demo's other screens. I review screens populated, not empty.
- **Tests:**
  - **Sweep test:** every tab at Android 320, 360 and 412 and Windows 720, 1200 and 1440 wide, at 100% and 200% text, in light and dark, plus hidden amounts, incomplete and empty states. The test app sets `themeAnimationDuration: Duration.zero`, so each platform really renders.
  - **The app-level sweep** (`test/consistency_sweep_test.dart`): the shell and every section's first tab, plus Settings, at the same widths and text sizes in light, dark and both high-contrast themes, with no exception or overflow, and every semantics button pressable. Its source checks fail on a §4 literal, a legacy color or an older-kit import in real-use code. A new section adds nothing there; a new real-use file is checked by its path.
  - **Alignment tests:** for tables, rows and tiles.
  - **Demo sample test:** the sample replays on week, month and year edges.
- **Reuse:**
  - **Where the parts live:** the shared ones are in the kit (§5 Dashboard kit). `DuesCard`, `DuesList`, `DueCalendar`, `DebtProgressCard`, `OwedCard` and `ActivityCard` stay in `lib/app/overview_cards.dart` because they use finance types. The donut, gauge and account cards stay in `lib/app` until another section needs them.
  - **Moving more to the kit:** the first screen that needs one moves it into `lib/design_system/kit/` without changing its look, then documents it in §5.
- **Lessons from my Overview reviews** (check these before calling a screen done):
  - empty space beside a taller card;
  - columns that shift with each row's amount;
  - values pushed down by a label that wraps;
  - controls stranded mid-row;
  - a disclosure crowding the content above it;
  - oversized buttons;
  - actions that repeat Android's New;
  - two controls of the same kind side by side;
  - tab labels not in title case.

## 3. Tokens

All tokens live in `apps/salapiya/lib/design_system/theme.dart`. Widgets read them through the theme and never write literals:

- **Color:** `CraftTheme.of(context).<role>` (a `ThemeExtension`). The Material `ColorScheme` is built from the same roles, so stock widgets match.
- **Type:** `Theme.of(context).textTheme.<role>`.
- **Spacing, radius, motion:** `Space.*`, `Radii.*`, `Motion.*`. Width-dependent spacing takes a `WidthClass` from `WidthClass.of(context)`.

Theme mode follows the existing profile setting (System, Light or Dark; System is the default). High contrast is applied automatically when the OS reports it (`MaterialApp.highContrastTheme` / `highContrastDarkTheme`).

Every text pair below is at least 4.5:1, and borders and chart series are at least 3:1 (WCAG relative luminance). `test/widget_test.dart` ("semantic foreground pairs meet normal-text contrast") checks them in all four theme variants.

### Neutrals and brand

| Role (`CraftTheme`) | Light | Dark | Use |
| --- | --- | --- | --- |
| `canvas` | `#F4F4F7` | `#131318` | App background and title bar |
| `surface` | `#FFFFFF` | `#1C1C23` | Cards, fields, lists |
| `raised` | `#FFFFFF` | `#25242D` | Menus, dialogs, sheets, dock |
| `subtle` | `#EFEEF3` | `#2A2932` | Grouping, read-only and disabled fill |
| `text` | `#1D1B22` | `#F2F1F5` | Main text and amounts (17.0 / 15.1 on surface) |
| `secondary` | `#5E5C68` | `#B9B7C3` | Labels, captions, context lines, disabled text (6.6 / 8.6) |
| `border` | `#7A7886` | `#8D8B99` | Essential control outlines (4.3 / 5.1) |
| `divider` | `#E4E3EA` | `#35343E` | Hairlines and card edges (decorative) |
| `primary`, `focus` | `#6546A3` | `#CABDFA` | Primary action, links, focus ring, selected marker (7.1 / 9.8) |
| `onPrimary` | `#FFFFFF` | `#1E1730` | Text and icons on primary |
| `hover` / `pressed` | `#573A91` / `#4A2F7E` | `#D7CDFB` / `#BBABF3` | Primary fill states |
| `selection` / `onSelection` | `#EEE9F8` / `#4A2F7E` | `#30284A` / `#DDD3FC` | Selected row or chip; the one tinted focal card |
| `modalScrim` | black 44% | black 64% | Modal backdrop |

### Status pairs (foreground / tinted surface)

Status is always shown with an icon and a label too, never by color alone.

| Role | Light | Dark | Use |
| --- | --- | --- | --- |
| `tone(success)` | `#146C43` / `#EDF8F1` | `#75D5A5` / `#142B22` | A completed step: synced, confirmed |
| `tone(warning)` | `#8A4B0F` / `#FFF4DF` | `#F3C16B` / `#312716` | Needs review, due soon, incomplete |
| `tone(error)` | `#B42318` / `#FFF0ED` | `#FDA29B` / `#371D22` | Validation failure, destructive action |
| `tone(information)` | `#235EA7` / `#EDF4FF` | `#9AC5FF` / `#19283B` | Explanation, planned information |
| `tone(neutral)` | `secondary` / `subtle` | same | Ordinary information |
| `overdue` | `#A1173F` / `#FDEEF2` | `#FF9DB6` / `#3A1A26` | A debt or bill past due. Rose, so it doesn't read as a form error |
| `owedToYou` | `#0E6A63` / `#E6F5F2` | `#6FD3C7` / `#102E2B` | Money others owe you. Teal, so it doesn't read as "done" |

"You owe" uses neutral `text` with the words and an arrow, and has no role of its own: owing a friend isn't a problem state, and teal stays the only colored direction.

### Charts, title bar, high contrast and legacy colors

- **Chart series** (`chartSeries`, in order): violet `#6546A3` / `#CABDFA`, teal `#266C80` / `#79C4D2`, plum `#9A4C72` / `#E6BCD4`, ochre `#80631B` / `#E4C572`, blue `#395EB2` / `#A9BCFF`, neutral `#59616F` / `#B9B9C6` (light / dark).
- **Windows title bar:** `titleBar` (= `canvas`) with a `divider` hairline below, `text` glyphs, and `secondary` glyphs while the window is inactive. Minimize and maximize hover with `windowControlHover` (`text` at 6%) and press with `windowControlPressed` (`text` at 4%), Windows 11's subtle fills. Close hovers with `windowCloseHover` `#C42B1C` and a white glyph and presses with `windowClosePressed` (that red at 90%), following the OS convention. In high contrast all three fill with `text` and invert the glyph.
- **High contrast** (`CraftTheme(highContrast: true)`): `secondary`, `border` and `divider` become `text`, and tinted status surfaces become `surface`. Effects are already off in high contrast.
- **Legacy:** `Palette` (`mint`, `peach`, `lilac`, `ink`, `porcelain`, `midnight`, `violet`, `lavender`) and the craft accents (`warm`, `plum`, `blue`, `focalStart`/`focalEnd`, `latticeEdge`) remain only for the demo build and the gallery. Real-use code uses none of them, and `consistency_sweep_test` checks it; new code must not use them.

### Type scale (Geist)

Geist is the bundled variable font (`assets/fonts/geist/`, OFL 1.1 with the license shipped). It works offline, and all its weights (100–900) render from the one file. Text scales with the system setting. Sizes are the same on Windows and Android.

| Role | Size / line height | Weight | Use |
| --- | --- | --- | --- |
| `displayMedium` | 36 / 44 | 600, tabular | The one focal value on a screen |
| `displaySmall` | 28 / 36 | 600, tabular | Metric tile value |
| `headlineMedium` | 24 / 32 | 600 | Page title |
| `headlineSmall` | 20 / 28 | 600 | Dialog title |
| `titleLarge` | 18 / 26 | 600 | Section title |
| `titleMedium` | 16 / 24 | 600 | Card title |
| `titleSmall` | 14 / 20 | 600 | Row title, emphasis |
| `bodyLarge` | 16 / 24 | 400 | Long reading text, field input |
| `bodyMedium` | 14 / 20 | 400 | Default body |
| `bodySmall` | 12 / 16 | 400 | Captions, helper text, context lines |
| `labelLarge` | 14 / 20 | 600 | Prominent labels |
| `labelMedium` | 12 / 16 | 500 | Pills, tabs |
| `labelSmall` | 11 / 16 | 600, +0.6 tracking | Eyebrow labels, the only role that may be uppercase |

`displayLarge` (45 / 52) and `headlineLarge` (32 / 40) exist for completeness. The Windows sidebar's labels use `NavType.label` (13 / 18), a step between `bodySmall` and `bodyMedium`, as Windows 11 navigation does. Amounts outside the display roles add `FontFeature.tabularFigures()`. Button and segmented-control labels use 14 / 20 (`labelLarge` metrics); chip labels use 12 / 16 (`labelMedium`).

### Spacing (`Space`)

- **Scale:** `xxs` 2, `xs` 4, `sm` 8, `md` 12, `lg` 16, `xl` 24, `xxl` 32, `xxxl` 48. `target` 48 is the minimum touch target.
- **Page and card values** (from [§4](#4-spacing-and-alignment-rules), by `WidthClass`):

  | Token | Compact | Medium / Expanded | Wide |
  | --- | --- | --- | --- |
  | `pageGutter(w)` | 16 | 24 | 32 |
  | `pageTop(w)`, `headerGap(w)` | 16 | 24 | 24 |
  | `sectionGap(w)` | 24 | 32 | 32 |
  | `pageBottom(w)` | 24 + dock height | 32 | 32 |
  | `cardGap(w)` | 12 | 16 | 16 |
  | `cardPadding(w)` | 16 | 20 | 20 |

- **Fixed values:** `cardHeaderGap` 12, `captionGap` 4, `fieldGap` 16, `labelGap` 8, `helperGap` 4, `groupGap` 24, `actionsGap` 24, `dialogPadding` 24, `dialogTitleGap` 12, `pillPadding` 10 × 4.
- **Widths and heights:** `formMaxWidth` 640, `reviewMaxWidth` 760, `contentMaxWidth` 1280 (the Wide content cap), `titleBarHeight` 40, `dialogMaxWidth` 560 (confirmations), `popoverMaxWidth` 320, `railWidth` 64 and `sidebarWidth` 224 (the Windows sidebar), and `navItem` 36, `navTab` 32, `navIcon` 16, `navAvatar` 28 and `navSearch` 32 (its rows and parts), `appBarHeight` 56 (the Windows app bar and the sidebar's logo row), `goToWidth` 320 (the title bar's Go to field), `dockMaxWidth` 480 (Android dock), `navRailButton` 40 (the rail's square buttons). `pointerTarget` 32 is the control height where input is pointer-only (Windows); touch uses `target` 48. `compactRow` 36 and `compactTwoLineRow` 48 are Windows list rows; `compactIcon` 18 and `compactControlIcon` 16 are Windows icons.
- **`WidthClass`:** compact < 600, medium 600–999, expanded 1000–1439, wide ≥ 1440. It drops one class at text scale ≥ 150%.

### Windows density (compact scale)

Windows uses a compact scale, one step below Android, so the whole app matches the sidebar. Android keeps the sizes above.

- **Applied by:** the "Windows density" stage (4b), through the theme and the kit.
  - `Density.of(context)` is true on pointer platforms. It reads the theme's platform, as `isDesktop` does.
  - `SalapiyaTheme.build(..., platform:)` builds the scale for a platform; it defaults to the running one.
  - Context-aware tokens: `Radii.controlOf`/`cardOf`/`overlayOf(context)`, `Space.cardPaddingOf`/`cardGapOf(context)` and `ListRow.leadingSize(context)`. `FocusRing` and `Pressable` default to `Radii.controlOf(context)`.
  - Screens built from the text theme, the stock Material themes and the kit shrink at once. Real-use code has no hard-coded size, spacing, radius or color left (§4's recount), and `consistency_sweep_test` keeps it that way.
  - The sidebar keeps its own approved metrics: its rail buttons stay 40 (`navRailButton`).
- **Rule for all new Windows UI:** take sizes from this table, never from the Android column.

| Role | Android | Windows |
| --- | --- | --- |
| `displayLarge` | 45 / 52 | 40 / 48 |
| `displayMedium` (focal value) | 36 / 44 | 32 / 40 |
| `displaySmall` (metric value) | 28 / 36 | 24 / 32 |
| `headlineLarge` | 32 / 40 | 28 / 36 |
| `headlineMedium` (page title) | 24 / 32 | 20 / 28 |
| `headlineSmall` (dialog title) | 20 / 28 | 18 / 24 |
| `titleLarge` (section title) | 18 / 26 | 16 / 22 |
| `titleMedium` (card title) | 16 / 24 | 14 / 20 |
| `titleSmall` (row title) | 14 / 20 | 13 / 18 |
| `bodyLarge` (field input) | 16 / 24 | 14 / 20 |
| `bodyMedium` (body) | 14 / 20 | 13 / 18 |
| `bodySmall` (captions, helpers) | 12 / 16 | 12 / 16 |
| `labelLarge` (buttons, labels) | 14 / 20 | 13 / 18 |
| `labelMedium`, `labelSmall` | 12 / 16, 11 / 16 | 12 / 16, 11 / 14 |
| Buttons, fields, segmented controls, icon buttons | 48 (fields 60) | 32 |
| Menu items | 48 | 36 |
| Icons | 24 | 18 standalone, 16 inside controls and rows |
| List row (one line / two lines) | 48 / 56 | 36 / 48 |
| Card padding | 16 / 20 | 16 |
| Card gap | 12 / 16 | 12 |
| Corners: controls / cards / overlays | 10 / 14 / 20 | 6 / 10 / 12 |

- **Targets:** on Windows, pointer controls are 32 tall. This meets WCAG 2.2's 24 px minimum and Windows 11's 32 px control height, and replaces the 40 `pointerTarget` there. Android keeps 48.
- **Unchanged on both platforms:** spacing gutters and the page rules in [§4](#4-spacing-and-alignment-rules), colors, and motion.

### Compact form scale (`CompactForm`)

Forms are one step smaller than the base sizes and stay easy to read. I approved it on a sample of Log a debt payment.

| Part | Android | Windows |
| --- | --- | --- |
| Typed value | `bodyMedium` 14 / 20 | `bodyMedium` 13 / 18 |
| Field height | looks 40 (`Space.formControl`), 48 hit area | 32 |
| Label | `labelMedium` 12 / 16, 4 above the field | same |
| Helper, error | `bodySmall` 12 / 16, 4 below, always visible | same |
| Gap between fields / groups / actions | 12 / 16 / 16 | same |
| Buttons | look 40, 48 hit area | 32 |
| Form column | full width | max 640 (`Space.formMaxWidth`), centered |

- **Scope:** a theme scope, not an app-wide change. `NativeFinanceEditor` (Debts, and Money's Cards, Planning and Files forms), `MoneyEditor` and Update payment amounts use it. Each later chat adopts it for its own forms.
- **Hit areas:** an Android field stays 48 tall with its border drawn 4 inside, so its whole height takes taps; buttons get transparent space from `MaterialTapTargetSize.padded`.
- **ⓘ:** a field with one keeps a label row one hit target tall, and the form leaves out the field gap above it (`CompactForm.gapBefore`).

### Radius (`Radii`)

`control` 10 (buttons, fields, chips, tooltips), `card` 14 and `overlay` 20 on Android; Windows uses `compactControl` 6, `compactCard` 10 and `compactOverlay` 12 (read them with `Radii.controlOf(context)` and so on). `nav` 6 (the Windows sidebar's highlights, profile card and theme switch, and the Go to field) equals `compactControl`. Overlays are dialogs, sheet top corners, menus and popovers. `pill` 999. `Space.cardRadius`, `controlRadius` and `floatingRadius` (28, the dock) are legacy aliases.

### Elevation

Two levels only:

- **Level 1 (cards):** `surface` with a 1-px `divider` border and no shadow.
- **Level 2 (overlays):** `raised` with `overlayShadow`.
  - Light: black 8% at y4, blur 16, plus black 4% at y1, blur 3.
  - Dark: black 36% at y8, blur 24. In dark, the lighter surface carries most of the separation.

Modals add `modalScrim`.

### Motion (`Motion`)

- **Durations:** `quick` 100 ms (hover, press), `short` 160 ms (menus, disclosures, tooltips), `medium` 200 ms (panels, sheets, dialogs, page transitions).
- **Curves:** `enter` is `Curves.easeOutCubic` and `exit` is `Curves.easeInCubic`. Never bounce.
- **Reduced motion:** always wrap durations in `Motion.of(context, d)`. It returns zero when reduced motion is on, from either the system setting or the profile preference.

### Windows caption buttons (`CaptionButtons`)

OS values, in one place as [§4](#4-spacing-and-alignment-rules) allows: 46 wide and as tall as the title bar, with 10 px glyphs from Segoe Fluent Icons (Segoe MDL2 Assets on Windows 10): minimize `E921`, maximize `E922`, restore `E923`, close `E8BB`.

## 4. Spacing and alignment rules

These rules are checkable. "Token" means a named value from [§3](#3-tokens). The numbers below are the values; [§3](#3-tokens) names them.

### Tokens only

- No numeric literals for spacing, size, radius, font size or color in widget code. This covers `EdgeInsets.*`, `SizedBox(height|width:)`, `BorderRadius.circular`, `fontSize:`, `Color(0x…)`, `Colors.*` and direct `Palette.*`. Use tokens and `TextTheme` roles.
- **Allowed exceptions:** `0`, a 1-px hairline, layout math derived from tokens, and OS or provider-branding values (window controls, Google button) defined in one place.
- **Check:** `grep -rEn "EdgeInsets\.[a-zA-Z]+\([^)]*[0-9]|SizedBox\((height|width): [0-9]|BorderRadius\.circular\([0-9]|fontSize: [0-9]|Color\(0x" <changed files>` returns nothing outside `design_system/theme.dart`.
- **Baseline before the redesign** (all of `lib/`, approx.): 139 `EdgeInsets` literals, 353 `SizedBox` literals, 73 `fontSize` literals, 38 radius literals, 80 hex colors (21 outside theme, gallery and p0), 133 inline `TextStyle(`. Spacing tokens are used 6 times.
- **Recount after the consistency pass** (the check above on the nine production paths, plus `lib/features`): 125 and 112 hits before the sweep, 75 and 23 after retiring the old demo screens, 45 and 22 after moving the Review step to tokens. Real-use code has none left: 6 are the allowed exceptions (`0` in token insets, Google's branding) and the rest are in the demo editor, `DemoActionPage`, `FinancePage` and the gallery's older kit. Real-use code has no `fontSize` literal (about 70 before the Windows density work) and no radius literal.

### Page

| Rule | Compact | Medium / Expanded | Wide |
| --- | --- | --- | --- |
| Page gutter (left and right) | 16 | 24 | 32 |
| Page top padding (below the title bar or app bar) | 16; 4 on Android, below the status row | 24 | 24 |
| Page header (title and actions) to the first content | 16 | 24 | 24 |
| Gap between sections (groups of cards) | 24 | 32 | 32 |
| Bottom padding | dock height + 24 | 32 | 32 |

### Cards

- **Gap between cards:** one value per grid, the same horizontally and vertically: 12 compact, 16 otherwise. The grid owns the gap. Cards do not add their own outer margins, and there is no ad-hoc `SizedBox` between cards in a grid.
- **Card padding:** equal on all four sides: 16 compact, 20 otherwise.
- **Card header:** the title and the trailing action share one row and are centered on each other. Title to content: 12. A caption under the title: 4 below the title.
- **Equal heights:** cards in the same row stretch to the tallest card. No ragged bottoms and no empty gap below a shorter card.
- **No nesting:** inside a card, group with dividers or spacing, not with another bordered surface.
- **Radius:** cards use the card radius token. Controls use the control radius. Overlays use the overlay radius. No other radii.

### Rows and lists

- **Single-line row:** icon, text, amount and chevron are vertically centered. Height is at least 48 (40 is allowed on Windows when pointer-only).
- **Two-line row:** the leading icon or avatar, the amount or status, and the chevron are all centered vertically on the row. The amount is right-aligned. Height is at least 56.
- **Amounts:** tabular figures, right-aligned in their own column, with sign, currency and value kept together. An amount never floats mid-row.
- **Dividers:** dividers between rows are inset to the text start. There is no divider after the last row.
- **Text inset:** text keeps at least the card padding from any border.

### Text inside controls

- Buttons, chips, pills, tabs and fields use the theme's padding and line height. Widgets do not override vertical padding. Text and icon are optically centered: check at 100% and 200% text scale.
- **Pills and badges:** 4 vertical and 8–10 horizontal padding, from tokens.

### Forms and dialogs

- **Spacing:** fields 16 apart, label to field 8 (label above the field), helper or error 4 below the field, groups of fields 24 apart, form actions 24 below the last field.
- **Form column:** max width 640 for a single column, 760 for review layouts.
- **Dialogs:** 24 padding, 12 from title to content, 24 above the actions. Actions are right-aligned on Windows (primary rightmost). On Android they stack full width when they don't fit on one row.

### Review checklist (every screen change)

1. Spacing grep is clean on the changed files.
2. Card gaps are equal in both axes, and row heights are equal.
3. Every card has the same padding and no text touches a border.
4. Rows are vertically centered, amounts are right-aligned, and nothing is truncated at 200%.
5. Light, dark and high contrast all work.
6. The screen meets the [Section screen standard](#section-screen-standard-the-overviews-quality-bar), and none of its "Lessons from the Overview reviews" apply.
7. Tables keep their columns aligned, and tiles in a set keep their values aligned.
8. The demo build shows the section populated.
9. The section's sweep test covers both platforms, both text sizes, both themes and the hidden, incomplete and empty states.
10. `consistency_sweep_test` passes.
11. Placeholders read "Example: …" ([§5](#form-field-with-help-helpfield-helptextfield-infocontrol-formerrorsummary)), every delete, remove, discard or let go is red ([§5](#buttons-appbutton-appiconbutton)), and tab labels capitalize each main word. The sweep test's source checks catch all three.

## 5. Component rules

The kit lives in `apps/salapiya/lib/design_system/kit/`; screens import `kit/kit.dart`. Every component reads tokens only, works in light, dark and high contrast, and follows the platform from `Theme.of(context).platform`. The older widgets in `components.dart`, `workspace.dart`, `editorial.dart` and `form_presentation.dart` stay only for what still uses them: the demo editor (`FinancialEditor`), `DemoActionPage`, `FinancePage` and the gallery. No real-use screen imports them. The consistency pass retired `form_presentation.dart` (its parts moved to [`kit/review.dart`](#review-step-kitreviewdart)), `floating_actions.dart` (`FloatingActionMenu`), `navigation.dart`, the gallery's Navigation studies section, `IconTile` and `workspace.dart`'s unused widgets.

### Shared interaction

- **States:** rest, hover (Windows only, `subtle` fill), pressed (`subtle` fill), focus, disabled, busy and error. No ripple.
- **Focus ring:** 2 px `focus`, drawn 2 px outside the component and following its radius (`FocusRing`). It shows for keyboard focus only. Stock buttons draw it as a 2 px border from the theme.
- **Targets:** at least 48×48 on Android. On Windows, 32 (`Space.pointerTarget`) for buttons, fields, segmented controls, icon buttons and the info control; rows are 36 ([§3 Windows density](#windows-density-compact-scale)).
- **Activation:** Enter and Space activate anything focusable. Esc closes the top overlay.
- **Screen readers:** a control read as one button (`Semantics(button: true, excludeSemantics: true)` over a `Pressable`) passes the same callback as `onTap` and sets `container: true`. Excluding the child drops the `Pressable`'s tap otherwise, so the button can be heard but not pressed. The consistency pass fixed this in `AppTabs`, `CardLink`, `MiniSegmented`, `ChipButton`, `MonthGrid`, `FormMoreDetails`, the calculator keys, the Google button, `AppTable` rows, the shell's rail buttons, profile card, Go to field and New, and the Overview, Debts, Planning, Shared, Life and Help rows that did the same.

### Buttons (`AppButton`, `AppIconButton`)

| Variant | Use | Built on |
| --- | --- | --- |
| Primary | The one main action in a view or modal | `FilledButton` |
| Secondary | Other actions next to a primary | `OutlinedButton` |
| Tertiary (quiet) | Low-emphasis actions, Cancel in dialogs, "View all" | `TextButton` |
| Destructive | Removing records; only as a modal's confirming action or after one | Filled, `error` fill |
| Icon | Compact actions with an obvious icon; `standard`, `filled` or `outlined` | `IconButton`; the tooltip is required |

- **Metrics:** label 14 / 20 semibold (13 / 18 on Windows), height 32 on Windows and 48 on Android (§3), control radius. In a compact form an Android button looks 40 with a 48 hit area.
- **Busy:** a spinner replaces the icon and the button disables. A button that can be busy has an icon, so its width doesn't change.
- **Disabled with reason:** pass `disabledReason`. It shows as a tooltip on hover and is read by screen readers.
- **Red outside a modal** (since 0.8, Meals, then the whole app on 24 November). Delete, Remove, Discard and Let go are in the error color wherever they show, not only as a modal's confirm:
  - a ⋯ menu's item is `DeleteMenuItem` (its icon defaults to a bin; `icon: null` in a menu whose other items have none);
  - an icon button is `AppIconButtonVariant.destructive` (a row's ✕ or bin);
  - a small link is `CardLink(destructive: true)` (Devices' Remove and Delete, an admin's Remove, Career's Let go).
  - Not red: Archive (Restore brings it back), Clear (a search, filters, a date), Sign out, Reverse, Stop choosing, and the form links that take back a row just added ("Remove the last split"). Rows that open a red confirm, such as Manage Group's Remove someone, stay neutral.
  - `consistency_sweep_test` fails on a `MenuItemButton`, `AppIconButton` or `CardLink` labelled Delete, Remove, Discard or Let go that isn't red. Labels built in a list of tuples aren't seen, so a delete goes in as its own `DeleteMenuItem`.

### Form field with help (`HelpField`, `HelpTextField`, `InfoControl`, `FormErrorSummary`)

- **Anatomy, top to bottom:**
  - the label (`labelLarge`), then ` *` if required, then the ⓘ info control;
  - the control;
  - one line of helper or error text (`bodySmall`).
- **Label row:** it is always one hit target tall. The label-to-control gap shrinks so the visible gap stays near 8, and fields with and without ⓘ keep the same rhythm.
- **Required:** ` *` in `secondary`, announced as "‹label›, required". A form that marks required fields says "* Required" once at the top.
- **Placeholder** (since 0.8, Meals, then the whole app on 24 November): an example, written "Example: …", lower case after the colon except names ("Example: eggs", "Example: apartment, Boracay trip, family"). Only where the label leaves what to type unclear: names and free text. None on amounts, dates and times, pickers, secrets, or a field whose helper already gives an example.
  - Two hints aren't placeholders and keep their words: a search box with no label says what it searches ("Search tasks"), and the grocery edit table's blank last row reads "New item". A dropdown's, picker's or date cell's empty value ("Other", "No date", "Your recipes") isn't one either.
  - `consistency_sweep_test` fails on any other hint in real-use code that doesn't start with "Example: ".
- **Error:**
  - The message replaces the helper in the same place, with an error icon, as a live region.
  - The field border turns `error`.
  - The form owns validation; the component only displays `errorText`.
- **Error summary:** with two or more errors, `FormErrorSummary` sits at the top of the form and each entry moves focus to its field. No error pop-ups.
- **Disabled:** `subtle` fill and `divider` border, and the `disabledReason` replaces the helper. **Read-only:** `subtle` fill and a `divider` border; the text stays selectable.
- **Hover (Windows):** the border darkens to `text`.
- **Amount field:** `amount: true` adds a ₱ prefix, tabular figures and the decimal keyboard. Parsing stays with the existing rules (`parsePhp`). `AmountField` adds the calculator at the field's end: a popover on Windows, a sheet on Android. "Use result" fills the field; a result rounded to centavos says so until the value is edited.
- **What a field accepts (`FieldInput`, `InputGuard`):** a field for one kind of data refuses anything else as it's typed: amounts (digits, one point, two decimals), whole numbers, number lists and typed dates. A small note at the field says why ("Numbers only, like 1500.00.") and goes on the next valid keystroke or after 3 seconds (`Motion.note`). It sits below the field, or above it in the lower part of the screen, clear of the keyboard. A pasted amount loses its ₱, commas and spaces. Most amounts can't be negative; `AmountField(signed: true)` is for the few that can.
- **Account pickers:** each account shows its balance in the menu, and the chosen one's sits under the field. If the amount is more than that, the line adds "this takes it below zero". Hidden amounts stay hidden.
- **Changes that need the latest records:** on a connected profile the sync rule (ARCHITECTURE §8.2) needs a fresh sync before some changes, such as a schedule, a payoff or a correction. The form handles this itself: Review says so, and Save syncs first ("Checking your latest records…"). If the sync brought new records, the review is rebuilt and the user checks it again, because nothing saves on a stale review. If it can't sync, the form stays on Review with everything kept, explains why, and the button becomes "Sync and save". Ordinary records never wait.
- **More details (`FormMoreDetails`):** a quiet disclosure for fields most people skip. It opens by itself when a field inside it has an error.
- **Page:** a form's title and step line sit in the form's column (`SectionPage(maxWidth: Space.formMaxWidth)`), starting at the card's left edge: "Step 1 of 2 · Details · * Required".
- **Info control:** behavior is in [§6](#6-form-help-pattern).
  - The hover tooltip uses the tooltip style (`text` fill, control radius).
  - The pinned popover is level 2 (`raised`, `overlayShadow`, overlay radius), at most `popoverMaxWidth` wide, and kept inside the window.
  - It opens below the icon, or above it in the lower part of the screen.
  - It fades in over `Motion.short`.
  - Screen readers get the text as the control's tooltip without opening it.
  - **Focus:** a click or tap focuses it only so Esc closes the popover and not a dialog behind it. It never shows a focus ring after a click or tap, and closing it releases focus. The ring appears only for keyboard focus (Tab).

### Date field (`DateField`)

- **Dates are chosen, never typed.** Every date input is a `DateField`. It opens the calendar picker (`showDatePicker`, calendar only, with no switch to typed entry).
- **The field:**
  - It looks like a text field: a calendar icon at the end, and the date shown as "29 Oct 2026". With no date, it shows "Choose a date" in `secondary`.
  - It has the same label, info, helper, error, required and disabled states as `HelpField`.
- **The picker:** its title is the field label, and its actions are "Choose date" and "Cancel". Focus returns to the field when it closes.
- **Range:** 2000–2100 by default, as the existing forms use. A form can narrow it.
- **Clearing:** an optional date shows a "Clear ‹label›" button once it has a value. A required date can't be cleared.
- **Display only:** the field hands back a `DateTime`. Each form converts it to the format its rules store (`YYYY-MM-DD` today), so domain parsing is unchanged.

### Time and long lists (`TimeField`, `SearchPickerField`)

- **`TimeField`:** a time is chosen with the system's picker, never typed. It shows the time as the device writes it and hands back a `TimeOfDay`. Its actions are "Choose time" and "Cancel".
- **`SearchPickerField`:** a choice from a list too long to scroll, such as a timezone. It opens a list with a search box: a dialog on Windows, a sheet on Android. Options show plain names, never ids.
- Both share `DateField`'s field, which didn't change.

### Option picker (`OptionPicker`)

Each option is a `PickerOption` with a short noun-phrase label and an optional one-line description. `PickerStyle.auto` applies this rule:

| Control | When | Descriptions |
| --- | --- | --- |
| Segmented control | 2–4 options, labels of at most 12 characters, that change only the *view* (period filter, list or chart). It is also the period filter. | None. Options that differ in effect may not use it, because the effect can't be seen before choosing. |
| Radio list | Up to 5 options that differ in effect | Always visible under each label. The whole row is the target. |
| Dropdown | 6 or more options, or long lists such as accounts and categories | Two-line menu items, visible in the open menu before choosing. The selected option's description becomes the helper text. |

Checkboxes are the stock widget, themed. Switches are `AppSwitch`: 20 tall on Windows and 24 on Android, in step with compact fields, with a 48 hit area on Android. `SwitchRow` is a label and its switch, read as one control and kept to a row's height. A switch for a whole card goes in `OverviewCard`'s `toggle`, level with the title: on Android its target lies over the card's padding, so it never pushes the content down. A switch with help goes inside a `HelpField`. Older screens keep the stock size until their chats.

### Dialogs and sheets (`showAdaptiveModal`, `showAppDialog`, `showAppSheet`, `ModalScaffold`)

- **Structure:**
  - the title (`headlineSmall`), stating the question or consequence;
  - a short body, usually one sentence, that scrolls when it has to;
  - fixed actions.
- **Spacing:** padding 24, title to body 12, body to actions 24.
- **Actions:**
  - The primary is named with a verb, never "OK". Cancel is always present and safe.
  - **Windows dialogs:** actions are right-aligned, with the primary rightmost. Cancel is tertiary.
  - **Sheets:** actions stack full width, with the primary on top. Cancel is secondary.
  - **A third action** (`extra`, since 0.8), such as Delete item on an edit form, is the same size as the other two: last in a sheet's stack, first in a dialog's row. Destructive ones use the destructive button.
- **Destructive:** the primary uses the destructive button. Initial focus is on Cancel, so Enter never confirms by accident.
- **Choice lists:** a modal whose rows make the choice (the destination chooser, the New sheet) passes `primary: null` and keeps only Cancel. Each row closes the modal with its value.
- **Behavior:**
  - Esc, Back or the scrim closes the modal and returns `null`.
  - Focus is trapped inside it and returns to the trigger when it closes.
  - Motion is `Motion.medium`, or none with reduced motion.
  - `ModalAction.onPressed` can return `false` to keep the modal open, e.g. when a short form fails validation.

| Content | Windows | Android |
| --- | --- | --- |
| Confirmation (incl. destructive), at most 2 actions: `ModalPurpose.confirm` | Centered dialog, max 560 | Centered dialog |
| Choice or short form, about 3 fields: `ModalPurpose.choice` | Centered dialog, max 640 | Bottom sheet with drag handle, above the keyboard |
| Long form or review | Pushed page | Full-screen page |

### Cards and headers (`SurfaceCard`, `MetricTile`, `SectionHeader`)

- **`SurfaceCard`:**
  - level 1 (`surface`, 1 px `divider` border, card radius) with `cardPadding` on all sides;
  - an optional title (`titleMedium`), caption (`bodySmall`, 4 below) and trailing action, centered on each other, with 12 to the content;
  - no outer margin, and never nested;
  - with `onTap`, the whole card is one target with hover, pressed and focus states.
- **`MetricTile`:** a card with one focal value. It shows a muted label (`labelLarge`), the value 8 below, a context line 4 below that, and an optional trend or status.
- **`SectionHeader`:** a `titleLarge` header with an optional caption 4 below and a trailing action centered on it. The parent owns the gap after it (`headerGap`).
- **`PageHeader`**: a `headlineMedium` page title, an optional `bodyMedium` caption 4 below, and actions centered on the title. The parent owns the gap after it (`headerGap`).
- **Accent:** `SurfaceCard(accent: true)` and `MetricTile(accent: true)` use the `selection` fill. Use it for the one tinted focal card on a screen, never more.

### Tabs (`AppTabs`)

- **Windows:** underline tabs that switch between views of one page: `labelLarge` text, `secondary` (medium weight) or `primary` (semibold) when selected, with a 2 px `primary` underline on the row's `divider` hairline. 12 between tabs.
- Each tab is `hitTarget` tall (32 on Windows, 48 on Android). The row scrolls sideways when it doesn't fit; text never shrinks.
- **A phone** (since 24 November, replacing three tabs and More): every shown tab is a pill in one line (`labelLarge`, `Radii.pill`, `Space.md` across), the open one filled `primary` with `onPrimary` text, the rest on `subtle`; high contrast adds a `text` outline. The row scrolls sideways and fades over `Space.xl` at an edge with more beyond it, so it reads as a row that goes on, and the open pill is brought into view. Each pill keeps a 48 touch area (`TouchArea`). It's the kit, so every section with tabs, Profile and Settings get it.
- Screen readers hear each tab as a selected or unselected button in a group. Each tab's key is `ValueKey(value)`.
- **Breaks** (`AppTabs(breaks:)`, since 25 November): the indexes where a new group of tabs starts get a short vertical `divider` line before them, in Windows' row and a phone's pills. A group uses it for Expenses, Tools and Group; with no breaks nothing changes.
- Every section, Profile and Settings use it. On Android their content also swipes ([below](#swiping-between-tabs-swipetabs-notabswipe)).
- **More** (0.8, until 24 November): a phone showed three tabs, then More, which opened a sheet of the rest. The pill row replaced it, because More hid the tabs it held.
- **Pinned on a phone** (`PinnedTabs`, since 0.8). The Overview, Money, Debts, Groups and Life wrap their tab row and what it switches in it. Once the date row has scrolled away the tab row stops at the top of the page's scroller, under the app bar, on `canvas`, and the content moves under it. It still takes taps there, and what it covers doesn't.
  - It works inside the shell's own scroller: the row is painted where the scroll leaves it, so no section's layout changed and each keeps its scroll position.
  - Whatever is brought into view under it (keyboard focus, a screen reader) stops below the row, not behind it.
  - Windows doesn't pin: the sidebar already keeps the tabs in view.

### Swiping between tabs (`SwipeTabs`, `NoTabSwipe`)

`kit/swipe_tabs.dart`, added in 0.8. It wraps what sits under an `AppTabs` row (its notices and the tab's body) and calls the same `onSelected` as the row, so a swipe does exactly what a tap does.

- **Where:** Overview, Money, Debts, Groups (with a group open), Life, Profile and Settings. Android only (`enabled` defaults to touch: not Windows, where the keyboard and pointer choose).
- **The whole section swipes** (`SwipeArea`): the shell wraps each section's scroll view, and `SectionPage` its page, in a `SwipeArea`. The `SwipeTabs` inside hands it the gesture, so a swipe starts anywhere in the section: the empty space below a short or empty tab, the gutters, beside the dock. The content that moves is still what's under the tab row. An area with no `SwipeTabs` in it does nothing.
- **Gesture:** a fling of at least 600 logical px a second (`SwipeTabs.flingVelocity`), or a drag past a third of the width, goes to the next tab (leftward) or the previous one (rightward). It never leaves the section.
- **Which tabs:** the ones on show, in order (`tabs`), so a tab turned off in What to show is skipped. Swiping walks every shown tab. It stops at the first and last.
- **Feel:**
  - The content follows the finger. When the swipe counts, the new tab slides in from the side the old one left by, over `Motion.short` (160) on `Motion.enter`. Otherwise it springs back.
  - At the first or last tab the content gives at half the drag, at most `SwipeTabs.edgeTravel` (`Space.xxxl`, 48), and springs back.
  - With reduced motion nothing moves; the tab just changes.
- **What wins:**
  - Anything inside that takes a sideways drag keeps it, because it's deeper in the hit path: a row that scrolls sideways (`MiniSegmented` or an amount line at large text), a slider, a text field (Activity's search and filters).
  - A scroller whose content fits takes no drag, so the swipe passes through it. Taps (the week strip, the month grid, table rows) don't compete.
  - `NoTabSwipe` marks a region whose drags never change tab. The bar and line charts use it, because fl_chart's pan needs a longer drag (36) than a horizontal swipe (18) and would always lose. The donut only takes taps, so a swipe across it still changes tab.
  - The tab row sits outside the swipe area.
- **Filters swipe too** (`SwipeChoices`, since 24 November). What a filter shows (Activity's figures and list, Your debts, Tasks, Learning, Books, Career, Files, History's card, and a group's History, Payments and My Records; since Simpler groups' reviews 5 and 6 every filter on a card: a group's Shared expenses, Everyone, Tasks, plan table and Where everyone stands, the Overview's Due and overdue and Spending this month, Money's Accounts and balance charts, Reports' Spending over time, and Import's Check rows) takes a swipe of its own: there it changes the filter as a tap does, and anywhere else in the tab it still changes the tab, because the filter's content is deeper in the hit path. Only the content moves, clipped to its own bounds (`SwipeTabs(clip: true)`), so it never slides out of its card; the filter's row and any search field stay put, and the row's white pill slides to the new choice (`MiniSegmented`). It stops at the first and last filter. `SwipeTabs(joinArea: false)` keeps it off the section's `SwipeArea`. On a chart, its `NoTabSwipe` keeps the drag, so the swipe works on the rest of the card. A form's switch and a page's period aren't filters over a card's content, and don't swipe.
- **History:** Money, Debts, Groups and Life report the new tab through `ShellNavigation.reportTab`, as a tap does, so history records the swipe and Back retraces it. Overview's tabs aren't in history, for taps or swipes. Profile and Settings keep their tab on the page.
- **Screen readers:** the tab row's buttons, as before. The swipe area adds no semantics.

### Tick rows (`CheckRow`)

`kit/check_row.dart`, added in 0.8 for Groceries. A row I tick off.

- At least 48 tall on both platforms, because a list is used on the move. The checkbox sits in its own 48 square at the start and ticks; the rest of the row opens the item, with a chevron.
- `details` are columns beside the title where the row is at least `tableBase` × the text scale wide (`checkRowColumns`), and one line under it otherwise. Every row of a list passes the same number (empty for a blank cell) and the same `trailingWidth`, and a row with no trailing figure keeps that space, so the columns line up. `CheckRowHeader` puts the column names over them, lined up the same way.
- `onLongPress` starts choosing several; `struck: false` with `checked` is a chosen row, not a ticked one, and `checkLabel` says so to screen readers.
- Ticked: the title is struck through in `secondary`. Moving it (to In the cart) is the caller's.
- The trailing figure moves under the text when the row is narrower than `rowBase` at the current text size, so it's never cut.
- Screen readers hear the checkbox by the item's name with its checked state, and the row as a button.

### Quantities (`QuantityField`)

`kit/quantity_field.dart`, added in 0.8. An exact amount with its unit, side by side, or the unit under the amount when the form is narrow or the text large.

- The amount takes digits and up to three decimals, refused as typed (`FieldInput.quantity`); the caller keeps it as text, so it never becomes a floating-point number.
- The unit is a short word: typed, or picked from the menu at its end, which names each unit and fills in its short word (Groceries offers Piece (pc), Gram (g), Kilogram (kg), Millilitre (ml), Litre (L), Pack, Dozen).
- The unit's placeholder is "Example: ‹first unit›".
- The unit's menu sits in its own semantics node (`Semantics(container: true)`), so its button is dropped with the field when a list scrolls it away. Without it, the menu's and the tooltip's overlay portals kept the button in the tree off screen, where a screen reader could reach a button it couldn't see; the gallery test at 1400 wide failed on it from Groceries until 24 November.
- Both are in the component gallery under "Tick rows and quantities".

### List rows (`ListRow`, `ListGroup`)

- **Height:** one line is at least 48, or 40 on Windows. Two lines are at least 56.
- **Padding:** 12 horizontal and 8 vertical.
- **Leading icon:** 24, in `secondary`, centered on the text block.
- **Text:** the title is `titleSmall` and the subtitle is `bodySmall` in `secondary`.
- **Trailing:** usually an amount or a status pill. It is centered vertically on the row, like the leading icon and the chevron.
- **Tappable rows:** they get a chevron and hover, pressed and focus states.
- **`stackTrailing`:** puts the trailing item under the text, end-aligned, for rows too narrow to hold both (the caller decides, because `ListRow` sits inside intrinsic-height layouts and can't measure itself).
- **`titleEnd`:** sits at the end of the title's first line, on the title's baseline, so the subtitle keeps the row's width. `AdaptiveRow` uses it for a status pill in a narrow row beside an amount (`pill` with the amount in `trailing`). A pill with no amount sits in the row's middle, level with the chevron, while the title keeps a readable width (since 24 November; it sat on the title's line, off-centre when the title wrapped); with less room it goes on the title's line, then under the text. Only the amount moves under the text, so it's never cut.
- **`ListGroup`:** hairline dividers inset to the text start, with none after the last row.
- **`SectionRule`** (since 24 November): the line between groups of rows in a sheet, full width and 2.5 thick (`Space.xxs * 1.25`, `divider`; 4 and 3 were too heavy, 2 read the same as a row's line), so it doesn't read as a row's hairline drawn the wrong length. The New sheet, the profile sheet, Groups' switcher and the bell's sheet use it.
- **Two-line phone rows** (since 0.8): `ListRow.status` starts the second line with a status in words, in `statusColor` (the overdue tone when late), before the subtitle. `AdaptiveRow(amountUp: true)` puts the amount (a `MoneyAmount` as `trailing`) in its own column at the row's end, centred on the row beside the chevron, so amounts line up and the text wraps in its own column, never under the amount (since 26 November, Simpler groups review 6; it sat at the end of the title's line, off-centre once the details wrapped). It shows no pill, and moves the amount under the text only when the title would be left narrower than `titleBase` beside it (large text). A row whose details run long breaks them on purpose: a group's expense says its date on one line and who paid and my part on the next.

### Card of rows and folds (`PlacesCard`, `FoldCard`)

`kit/dashboard.dart`, added in 0.8 (Phone-first sections).

- **`PlacesCard`:** a `SurfaceCard` of `AdaptiveRow`s in a `ListGroup`, one per `Place` (icon, name, a line of what's there, where it goes). The card of rows in §2's Section screen standard; Meals' was the first and now uses it.
- **`FoldCard`:** a card with an icon, a title, a line of what's inside and ⌄; a tap opens its children under it, each its own card, so nothing nests, and ⌃ closes them. Screen readers hear a button with its expanded state. A phone's **Charts** and a page's **Details**.

### Status (`StatusPill`, `InlineNotice`)

- **`StatusPill`:**
  - not interactive;
  - an icon plus a `labelMedium` label, `pillPadding`, pill radius, and a tinted fill;
  - in high contrast, the fill becomes `surface` with a 1 px border in the status color.

  | Pill | Tone |
  | --- | --- |
  | Overdue | `overdue` (rose) |
  | Due today, Due soon | warning |
  | Upcoming, Schedule not set | neutral |
  | Paid off, Settled | success |

  Labels match `DebtDueStatus`. "Settled" is a past-tense state, which [§7](#7-wording-glossary) allows.
- **`InlineNotice`:** a tinted block with an icon, an optional title and the message. Use it for information, success, warning, error and neutral notes inside a page or form. A notice that reports a change is a live region.
- **`SyncReviewNotice`**: "Sync needs review" in one sentence for every section, with Review when the section has somewhere to send it, or naming Profile › Connection when it doesn't. The sync label isn't its body, because it repeats the title.
- **Toast:** the stock `SnackBar` with the theme's `snackBarTheme`. Use it only for a short confirmation of an action the user just took, and never for errors (they are inline).

### Amounts (`MoneyAmount`)

- **Display only:** it shows the string the app already formats (`session.amount(value)`, which gives "Amount hidden" when amounts are hidden). It never formats or calculates.
- **Sizes:**
  - **Row:** `titleSmall`.
  - **Tile:** `headlineMedium`, stepping down to `headlineSmall` and `titleMedium` (the compact dashboard value; Overview only).
  - **Card:** `displaySmall`, stepping down to headline roles to fit.
  - **Focal:** `displayMedium`, stepping down. It scrolls sideways only as a last resort.
  - Figures are always tabular, and the line never wraps.
- **Kinds:**
  - **Neutral, Spent and You owe:** `text`, with no role of its own (§3).
  - **Owed to you:** `owedToYou`. Pair it with a caption such as "Owed to you".
  - **Screen readers:** the kind is appended, e.g. "Philippine pesos 800.00, owed to you".
- **Unknown:** a null value shows "Not available yet" in `secondary`, never ₱0.00.

### Empty, loading and error states (`EmptyState`, `LoadingSkeleton`, `ErrorState`)

- **Empty:**
  - a 32 icon in `secondary`, a title, and a one-line message saying what will appear;
  - at most one action, which starts with a verb;
  - centered; it works bare or inside a card.
  - **A whole screen with nothing** (since 0.8) is one card with one action under the header and the tabs: no tiles of zeros and no column of empty cards. Money with no accounts ("No accounts yet", Add account), Debts with no debts ("No debts yet", Add a debt) and Life with nothing in it ("Nothing planned yet", Add task). The Overview's is [Getting started](#overview-dashboard).
- **Loading:**
  - static `subtle` blocks (`.lines`, `.row`, `.card`) shaped like the content;
  - no shimmer or animation;
  - announced as "Loading ‹what›".
- **Error:**
  - an error icon, a calm title that states the fact ("Couldn't load your accounts"), and a message saying what is unaffected;
  - a "Try again" action;
  - technical detail behind "Show details".

### Provider sign-in (`ProviderSignInButton`, `GoogleSignInButton`)

- **Branding:** provider buttons follow the provider's own branding ([§1](#1-design-principles), principle 11). They show the provider's **official button artwork, unmodified**: nothing is redrawn, recolored or re-typeset.
- **Adding a provider:** add a `ProviderBrand` with the label, the artwork folder (`<theme>_<square|pill>.png` at 1x, with `2.0x/`, `3.0x/` and `4.0x/` variants), the artwork size and the state-layer colors. These values are the allowed literal exception in `provider_sign_in.dart`.
- **Google:** the source is the "Android + Web" PNGs (Show text = Yes) from Google's `signin-assets.zip`, per the [Google Identity branding guidelines](https://developers.google.com/identity/branding-guidelines), checked 2026-10-29.
  - **Files:** copied byte-for-byte into `assets/branding/providers/google/buttons/`. The rest of the zip isn't kept in the repo; download it again from the link above when the artwork needs updating.
  - **Label:** "Sign in with Google", which is the only label in the artwork. "Continue with" and "Sign up with" aren't offered.
  - **Variants:** light, dark and neutral themes, each square or pill.
  - **Theme:** it follows the app (light or dark) unless set.
  - **Size:** 180 × 40 logical, never scaled. On Android, the margin around it extends the target to 48.
  - **States:**
    - Hover and press add a 10% layer of the artwork's label color.
    - Keyboard focus shows the focus ring.
    - Disabled is shown at 38% opacity.
    - Busy shows a spinner beside the button, or under it with `stacked`, which is for a centered button so it doesn't move.
  - **Why not the SVGs:** the SVG artwork draws the "G" with a CSS conic gradient and Gaussian blurs, which Flutter's SVG renderer can't reproduce. It would draw an approximation, so the PNGs are used.
  - **Accessibility:** it is announced as "Sign in with Google". Its text is part of the image, so it does not grow with the system text size.

### Charts (`OverviewBarChart`, `OverviewLineChart`, `Sparkline`, `OverviewDonut`, `BudgetGauge`, `ChartLegend`, `ChartValues`)

- **A target line** (since 0.8, Meals' week): `OverviewBarChart(target:)` draws a dashed line in `secondary` across at that value, with room above it. The chart's spoken label says the target too, since the line has no words of its own.

- **Library:** `fl_chart` 1.3.0 (MIT), pinned.
  - It is pure Dart, with no native code or bundled assets, so it works offline.
  - It is maintained, and every color and text style is passed in, so it follows light, dark and high contrast.
  - It is needed for the line charts.
  - The rejected alternatives: Syncfusion (a commercial license) and hand-drawn painters for lines with hover tooltips.
- **Look:**
  - Series colors come from `chartSeries`.
  - Grid lines are `divider` hairlines, horizontal only, and axis labels use `bodySmall` in `secondary`.
  - Tooltips are `raised` with a `divider` border and the control radius.
  - The plot is 144 tall (`Space.xxxl * 3`); the hero chart is 192 (`Space.xxxl * 4`).
  - Bars have rounded tops. Lines are curved without overshoot; a filled line fades from its color at 24% to nothing.
  - **Sparkline:** a decorative line with a soft fill, no axes or touch, 40 tall (96 wide beside a value). Screen readers skip it; its tile says the values.
  - **Donut:** 160 across, 16-wide sections 2 apart, starting at 12 o'clock; the hole holds a label that scales down rather than overflow.
  - **Gauge:** a half circle, 12 wide with round caps, `subtle` track and `primary` fill (warning when over).
- **Rules:**
  - Charts never animate (`duration: Duration.zero`).
  - No money appears on an axis, because axis labels would have to abbreviate it. Exact values appear in tooltips and in "Show values" (`ChartValues`, a disclosure of rows).
  - **Axis labels** never leave the chart or overlap: the edge ones stay inside the plot, the band is as tall as the labels at the current text size, and when they don't all fit the width every other one (or fewer) shows, counted back from the last, so the latest point keeps its label. Each label is keyed by its measured width, because fl_chart measures a label once and a text-size change would leave it stale.
  - Each chart has a screen-reader summary.
  - Series differ by more than color: solid against dashed, with a `ChartLegend`.
- **Progress bars** on the Overview are `SlimBar` (6 tall, pill ends) and `SegmentBar` (one 8-tall step per scheduled payment, 2 apart). Both are decorative; their row carries the words in its semantics label.
- **Charts are hidden while amounts are hidden.**

### Dashboard kit (moved from the Overview)

`CardMenu`, `FactRow`, `OverviewDonut` and `BudgetGauge` moved here when I built Money's Cards and Planning, same look. New: `CardLink(chevron: false)` for a link in a row with its own chevron, which then ends flush with its text; `ListEnd(onPressed:)` for a list cut short; `detailLine`, whose details break between themselves and never inside one (a sign stays on its amount, through a word joiner); `LabelAmount(stackBelow:)`; `OverviewCard(fill: true)`, which hands its child the height left under the header.

`kit/dashboard.dart` (`OverviewCard`, `AdaptiveRow`, `LabelAmount`, `NotAvailable`, `AmountsHidden`, `narrowAt`, `TouchArea`, `CardLink`, `MiniSegmented`, `ChipButton`, `QuickActions`, `IconBadge`, `ChangeLine`, `KpiTile`, `PairCard`, `SlimBar`, `SegmentBar`, `StatStrip`, `moneyColumnWidth`), `kit/dashboard_grid.dart` (`DashboardGrid`) and `kit/charts.dart` (`Sparkline`, `OverviewBarChart`, `OverviewLineChart`, `ChartLegend`, `ChartValues`). Their look is unchanged and they keep their names. `ModalScaffold` with an empty title leaves the heading to its body (the profile sheet). Additions, all optional: `KpiTile.compactSpark` keeps the sparkline beside the value in a narrower tile; `CardLink(alignment:)` places a link in its 48 touch area (`topEnd` under a row, so the spare height falls below it); `KpiTile.info` puts a footnote behind ⓘ beside the label (a phone's, since 0.8); `SlimBar` and `SegmentBar` take a `track` color for the tinted focal card.

`LifeWhenCard` (`life_pages_detail.dart`) and `LifeTimeInputs` (`life_forms.dart`) moved out of the event page and form for Career steps, same look. `AdaptiveRow(narrowBelow:)` keeps a short link beside the text in a narrower row than an amount needs. `FieldInput.rating` takes a number from 0 to 5 with up to four decimals. `AppTabs` brings the selected tab into view when the row doesn't fit; it moves only the row, never the page.

### Threads, pages and attachments (Simpler groups review 2)

`PollThread` (`shared/group_thread.dart`): a header with `IconBadge`, title, by-line, pills and a `CardMenu`; content; system lines (`bodySmall`, centred, `secondary`); chat bubbles (`Radii.card`, `subtle` or `selection` for mine, at most 480 wide, `Initials` for others); a reply box (`subtle`, `Radii.control`) whose Enter sends through `CallbackShortcuts`. `NotePage` (`shared/group_note_page.dart`): a page in a `SurfaceCard` with in-place `TextField`s (`InputDecoration.collapsed`), `noteBlocks` and `toggleTodo`, bookmark cards and a debounced save. `FileGallery` (`shared/group_files.dart`): picture thumbnails and PDF cards, each with an optional remove. A list's selected row is `selection` behind its `AdaptiveRow`. `Initials` is a person's first letter in a `selection` circle.

### List end on any card (Simpler groups review 6)

`ListEnd` is two hairlines either side of its words, never one hairline under a painted patch, so it reads the same on a tinted card (`accent`, `selection`) as on a plain one. The words take at most the width less `Space.lg` each side, and wrap past that.

A total under a card's rows (`LabelAmount` after a `ListGroup`) is inset by `ListRow.horizontalPadding`, so its label and amount line up with the rows'; when the rows have chevrons, its end also clears the chevron's width and `Space.sm` (What this left, a person's standing).

### Modal scrolling (Simpler groups review 4)

`showAdaptiveModal`'s body keeps its side padding inside the scroll view, and the title and actions keep theirs, so the scrollbar runs along the popup's edge, never over the fields.

### How it's worked out, compact buttons (Simpler groups review 5)

`FormulaLine` (`kit/formula.dart`) holds a figure's name, formula in words, worked line, result and why. `showFormulas(context, title:, lines:, hidden:, unavailable:, seeAll:)` opens them with `showAdaptiveModal` (a dialog on Windows, a sheet on a phone; Close only): each line is the name in `titleSmall`, the formula in `bodyMedium` `secondary`, the worked line and `= result` in tabular figures, then a tertiary **Why?** / **Hide why**; lines are split by a hairline; `seeAll` adds a secondary **See every step** that closes the popup and opens the page. `hidden` or `unavailable` swap the worked line for "= hidden" or "= not available yet" with a line saying why. `FormulaButton` is the ⓘ (`AppIconButton`, `Icons.info_outline`); `OverviewCard(info:)` puts one beside the title, keyed `formula-info-‹title›`. The title's row lays out only a slot the icon's width plus `Space.sm` at no height; the button sits over it in a `Stack`, placed from the title's measured size (a `TextPainter` at the same width), so the header is as tall as without it, the icon stands `Space.sm` from the title, and the button keeps its full width to tap (review 6). No layer tricks: a `CompositedTransformFollower` broke the tooltip's position on Windows. `CompactButtons` (`kit/buttons.dart`) overrides the filled, outlined and text button themes below it: a minimum height of `Space.xxxl − Space.sm`, `Space.md` side padding, `labelLarge`, icons at `Space.lg`, `VisualDensity.compact`, and padded tap targets. `GroupPage` (`shared/group_page.dart`) is `SectionPage` wrapped in it on a phone.

Since 14.5 it's app-wide. `InfoBeside` (`kit/formula.dart`) is the ⓘ beside a title, out of its line's height; `OverviewCard(info:)` and `KpiTile(formulas:)` both use it, keyed `formula-info-‹title›`, `Space.sm` from the text. A KPI tile measures its label as if it had the chevron and the ⓘ, so a set keeps one label height. `KpiTile.info` stays for a plain footnote. See every step closes the popup with `pop()`, not `maybePop()`, so a page that only opens over the current route (`openDemoPage`) opens. Each area's lines are in one file: `finance/money_formulas.dart` (Money, Cards, Reports), `finance/debt_formulas.dart`, `finance/planning_formulas.dart`, `life/life_formulas.dart` and `app/overview_formulas.dart`, with shared words in `shared/formula_words.dart` (`sumWords`, `signedWords`, `changeFormula`). Every builder takes the values its card already shows; parts are written out only when they add up to the card's figure exactly, and otherwise the line says in words what's added. No name, formula or Why? holds an amount, so Hide amounts shows none.

### Fill down, bare inputs, centred files (Simpler groups review 3)

`FillDown` (`kit/dashboard.dart`) measures its own top after layout and hands its builder a minimum height that reaches the window's bottom, less `Space.xl`; Notes and Polls & Questions give it to both cards in their row. `bareInput(hint)` (`shared/group_files.dart`) is an `InputDecoration` with no border in any state, for a box that draws its own. `FileGallery(center: true)` centres pictures; `FilePicture` shows one picture inside text.

### Tables: stable and even columns (Simpler groups review 1)

`AppTable.measure` adds amounts each money column is measured by beyond the rows shown, so a filtered table passes every row's (and its totals') and no column moves when the filter changes. `equalMoney` gives every money column one width (the widest), except the column after `ruleBefore`, which keeps its own and gets a hairline rule before it: Shared expenses' Total at the end. `OverviewCard.onTap` makes a whole card one target, through `SurfaceCard`. `ScrollRow` (`kit/dashboard.dart`) is one line of chips that scrolls sideways with faded edges; on Windows a ‹ and › appear while there's more that way, and the mouse wheel scrolls it sideways.

### Tables with a leading control

`AppTable(leadWidth:)` reserves a column before the row, and `AppTableRow.lead` puts a control in it, outside the row's target. Tasks' checkbox uses it. Tables that don't pass it don't change.

### Calendar grid and side cards

`kit/month_grid.dart`: `MonthGrid`, split out of `DueCalendar` with no change in look, so Life's Calendar can use it; `DueCalendar` wraps it. `SideStack` in `kit/dashboard.dart` holds two cards in one grid cell, the second taking the height left, so nothing empty sits under them beside a taller card. `ShareableList` in `kit/section_page.dart` is Shared's shareable page without its group, same look.

### Tables (`AppTable`; moved from Debts)

`kit/app_table.dart`: `AppTable`, `AppTableRow`, `AppTableColumn`, `dateColumn` and `ShowMore`, moved from `lib/finance/debt_cards.dart` and renamed, because a debt-named class doesn't belong in the kit. The look is unchanged. Additions, both optional: `AppTableRow.header` starts a group of rows and takes no part in the columns, so every day of a dated list shares one set of widths; `dense` is for long lists of one-line rows. A group header has `groupGap` above it (`md` under the table's own header) and `xs` below it, with no hairline around it, as columns and as rows. `ActivityCard` gained an optional `footer`.

A row's ⋯ (since 0.8, Log again): `RowMenu` (`kit/dashboard.dart`) is a `CardMenu` in a fixed slot (`RowMenu.slot`, 48), at the row's end and outside its tap target. `AppTable.actionSlot` reserves that column for an action with no label, and a narrow row takes it through `RowWithMenu`, which keeps the same space empty when the row has no menu, so every amount lines up. `ActivityCard.menus` does the same for its rows.

### Form fields without a store

`FormInputs` in `lib/finance/form_mechanics.dart` holds a compact form's fields, anchors and errors, split out of `FinanceFormFields` with no change in look, so forms with no `LocalFinancialController` can use them. `SharedFormSteps` adds the group forms' details, review and send.

### Form exits (`FormExitGuard`)

Leaving a form with changes asks first, in the kit's confirmation (`showAppDialog`), with Keep editing and one main action:

- **A form that keeps drafts** (`keepDraft`): "Keep this draft for later?", with Keep draft & close as the primary. The draft is written first; if that fails the form stays open and says so.
- **A form without drafts:** "Discard your changes?", with Discard changes as the destructive button, and focus starts on Keep editing so Enter never discards.
- A draft is discarded from Saved drafts (Money's page holds Money's and Life's; Shared Expenses has its own), not from this dialog, so it keeps §5's two actions.

### Review step (`kit/review.dart`)

`FormStatus`, `FormSyncStatus`, `ReviewRow`, `SectionHeading`, `FormEvidence`, `ReviewNotes` and `FormExitGuard` moved here from `form_presentation.dart` (now gone), `editorial.dart` and `workspace.dart`, same look on tokens. They are the Review step and saved state of the Money, Debts, Cards, Planning, Files and Shared private forms, and the exit guard of every form.
- **Tokens:** padding `Space.lg`, rows `Space.sm` apart, label to value `Space.lg`, gaps `Space.xs`/`Space.md`, the status badge `Space.xxl + Space.sm`, icons `Space.xl` (status) and `Space.compactIcon` (disclosure, notes). The status box uses `Radii.controlOf`, as `InlineNotice` does, and gets `InlineNotice`'s high-contrast border, so it doesn't disappear when its tint turns to `surface`. A row stacks under `Space.xxxl * 10` wide or above 150% text.
- `SectionHeading` lost its unused `trailing`.
- **One step for plain logging** (since 0.8, F33, picked 26 November). Log expense and Log income with nothing to warn about skip this step: the review is one line above a button named for the action ([Money: Accounts and Activity](#money-accounts-and-activity), Logging faster). The same command is planned and saved, and anything the rules raise lands on its field. Every other form, and anything with a consequence (a card, a split, below zero, the latest records, Log again), keeps the Review step.
- **One screen, with the button in it** (since 24 November). The Review step is `FinancialReview(summary: true)`: the record's name and amount, its date, what it refers to, the account and category it touches and the form's first three details, as compact rows (`ReviewRow(compact:)`, side by side down to 240 wide); then **What changes** (`ReviewFold`), folded, with the balance effects, the other details and the ids. Notes under it (the schedule to save, the 90 days added, "waits to sync") are small lines (`FormNote`), not cards. Saved, it's one green title card (`FormStatus`, key `form-saved`) with the record in a line ("Sample Debt · ₱20,000.00"), what else happened as small lines that lead with the outcome ("Schedule saved: 10 payments of ₱2,000.00 · …", `FormSyncStatus(line:)`), then **View details** (`FinancialReview(receipt: true)`) with everything else and the ids, then Done. A record's own id, and an id with no name, aren't shown as a row any more (a new debt read "Debt d532cf28-…").
- **Not exported from `kit.dart`:** Profile has its own `ReviewRow` model, so screens import `kit/review.dart` by name.

### Typed confirmation (`showTypedConfirmation`)

`kit/modals.dart`. For a consequential action behind a phrase: focus starts on Cancel, the destructive button stays off until the phrase is typed exactly, and the field's controller lasts through the closing animation. `ModalAction.ready`, optional, keeps any modal's primary off until it's true; other modals don't change. `HelpTextField` gains `secret` (no suggestions, autocorrect or keyboard learning) and `obscured`. `ProfileInitial(onAccent:)` uses `surface` on the tinted card, as `IconBadge` does.

### Secret field and modal paragraphs

`SecretField` in `kit/secret_field.dart` and `ModalParagraphs` in `kit/modals.dart`, moved from `backup_pages.dart` and `connection_tab.dart`, same look. `showConnectionDisclosure` and `WhatIsShared` moved to `connection_pages.dart`, same words, so every path that connects says the same; `lead` adds what a path does. `openBackup` in `profile_actions.dart` keeps a wrong secret's handling in one place. `HelpTextField` gains `textCapitalization`.

### Shell tools and the calculator sheet

`showCalculatorSheet` in `kit/calculator.dart` is the calculator as a bottom sheet with Close, for amount fields (`onUse`) and the + sheet. In a sheet the panel takes the sheet's padding, and the expression line shows only when there is one; the popover on Windows is unchanged. `ListRow.leadingColor`, optional, colors the leading icon, such as a status tone; rows that don't pass it don't change. The bell, the sync status and Hide amounts moved from the title bar to `lib/app/shell_tools.dart`, same look on Windows, so Android shares them.

### Section page (`SectionPage`)

A page opened from a section. Windows starts with the title; Android starts with a 48-tall back row, because the app bar hides on pages. `status` sits with the title and `actions` end the heading. `maxWidth` narrows the page's column, title included, so a form's title lines up with the form. `RouteEscape` moved here with it.

### Not built

- **Pager:** not needed; long lists use `ShowMore`.

### Component gallery (debug only)

- **Where:** `lib/design_system/kit/component_gallery.dart`. It runs only in debug builds started with `--dart-define=SALAPIYA_COMPONENTS=true`. `kDebugMode` is a constant `false` in release, so the gallery is compiled out and has no in-app entry.
- **What it shows:** every component above, with light and dark side by side on wide windows. "Tabs and swiping" puts `AppTabs` over a `SwipeTabs` card with three tabs: Spending has a bar chart that keeps its drags, and Activity a period control that scrolls at 200% text. Choose Android in the toolbar to swipe, and Reduced motion to see it change without sliding. A toolbar switches the platform behavior (Windows or Android), the theme (Both, Light, Dark or High contrast), text size (100% or 200%) and reduced motion.

## 6. Form help pattern

### When a field needs help

Add help when any of these is true:

- The label uses a domain term (e.g. "Statement", "Installment", "Split method").
- The field changes balances, schedules, sharing, or what other people see.
- The field has a format or limit (intervals, counts, decimals). Dates don't need format help, because they are always picked from a calendar.
- A choice can't be undone, or its effect isn't obvious from its label.
- Field options differ in consequence (e.g. split equally or by amount, payment amounts the same or different each time).

No help is needed for self-explanatory fields such as name, note, or a plain amount with a clear label. Don't add help just to fill space.

### Two layers

1. **Helper text:** always visible, under the field. One line (at most about 80 characters). It says *what to enter*, e.g. "The date on your lender's statement." When an error appears, it replaces the helper text in the same place.
2. **Info control:** an ⓘ icon button right after the label. It says *what the field or option does*, in one sentence (at most about 140 characters), e.g. "Each payment you log is matched to the earliest unpaid due date."
   - **Windows:** a tooltip on hover or keyboard focus; a click pins it as a popover until Esc or a click outside.
   - **Android:** tap opens an anchored popover; a tap outside or Back closes it. The ~140-character limit keeps it short enough for a popover even at 200% text, and it keeps the field and keyboard in view.
   - It has a 48×48 hit area (40 on Windows), the semantic label "About ‹field label›", and is reachable by keyboard.

### Option explanations

- In a dropdown or segmented control whose options differ in effect, each option shows a one-line description under its label in the menu (a two-line menu item).
- The selected option's description becomes the field's helper text.
- Format: the label is a short noun phrase. The description starts with a verb or with "Use when…". Example: **Same each time**: "Splits the total evenly across all payments." **Different each time**: "Use when your lender gave you a payment-by-payment schedule."

### Tone

- Plain, second person, present tense. Describe the effect on *your records*: "Counts toward this month's spending", not "Posts to the expense ledger".
- Use the "Use" column of [§7](#7-wording-glossary). Never imply that Salapiya moves money.
- No exclamation marks, "simply", "just" or blame. Overdue or error text states facts calmly.
- Errors appear inline, say what to fix, and name the field: "Enter a date on or after 2026-11-01." When there are several errors, a summary goes at the top of the form, linked to the fields. **No error dialogs.** The one small pop-up is the note at a field that refused a keystroke ([§5](#form-field-with-help-helpfield-helptextfield-infocontrol-formerrorsummary)): it blocks nothing, needs no answer and goes by itself.
- **Errors after submitting** go on the field they're about, in red, even when the rule names no field: not enough money marks the account. A problem no field can show sits in a notice above the form. Only a problem that's really about the whole record belongs there.

## 7. Wording glossary

This glossary applies to **user-facing strings only**. Class, field, table, route and command identifiers never change. The meaning must stay exact: card credit is not cash, borrowed money is not income, and a payment between group members needs the recipient's confirmation. Section chats apply the glossary. Strings that live in domain or rule files (e.g. validation messages in `lib/finance/*_rules.dart`) need approval before they are changed.

### Verbs

- **Add** creates a thing you track: an account, a debt, a group, a task, a budget.
- **Log** records a money event that happened elsewhere: an expense, income, a payment or a transfer.
- **Edit** and **Correct** change records. Corrections keep the earlier version.
- Never use **Pay, Send, Transfer, Borrow, Lend, Settle, Request, Withdraw or Deposit** as the verb of a button, menu item or title. As nouns or past tense describing the real world, they are fine ("Paid from", "Payment", "Money you borrowed").

### Use / avoid

| Avoid (user-facing) | Use | Notes |
| --- | --- | --- |
| Shared Expenses (the section) | Groups | Since 0.8 (R8), on the dock too. "Add shared expense" and "a shared expense" still name a bill. `AppDestination.shared`, routes, tables and server text keep their names. |
| Profile and settings | Profile, or Settings | Since 0.8 they're two pages. Profile is who you are, your account and sign-ins (Connection, Devices); Settings is how the app behaves and your backups (General, Notifications, Backup & Recovery, Help). Paths read "Profile › Connection" and "Settings › Notifications". |
| Backup & recovery (the tab) | Backup & Recovery | Since 24 November 2026. A tab's name, so each main word is capitalized wherever it's named: the tab, the profile sheet, Go to, At a glance. |
| e.g. Car loan, Eggs, a bare example as a placeholder | Example: car loan, Example: eggs | Since 0.8. Every placeholder that gives an example says so ([§5](#form-field-with-help-helpfield-helptextfield-infocontrol-formerrorsummary)). |
| Life › Reminders | Settings › Notifications | Since 0.8. "Reminders" still names the reminders themselves, and Go to finds them under that word. |
| Record borrowing | Log a new loan | "A loan you took out elsewhere" in helper text |
| Add existing debt | Add a debt | Helper text: "A debt you already have, with its current balance." |
| Record debt payment / Record payment | Log a debt payment | |
| Pay credit card | Log a card payment | |
| Pay from | Paid from | Field label |
| Hypothetical | What-if | Cash forecast |
| Reservation | Money set aside | Goals |
| Recurring budget, budget series | Repeating budget | Since 0.8. "Repeats" is the field and the pill; "Stop repeating" and "Make it repeat" are the actions. `budgetSeries` and `budgetPeriod` keep their names in code. |
| Rollover, carry over (as a feature) | Nothing carries over | A period’s leftover is told, never added to the next limit. |
| Rename, Edit name | Edit details | Since 0.8, on debts, cards, accounts and categories: it changes labels only. Edit stays for records with a full edit. `recordDetails` keeps its name in code. |
| Series revision, override | "Starting when?", Change only this period | Budget edits. |
| Stage, preview, decision, process | Save rows, Check rows, Confirm, Import | Import |
| Batch | Import | Import |
| Cancel remaining chunks | Stop remaining rows | Import |
| Checksum | Fingerprint | Under View details only |
| Private supporting file, bytes | File | Files |
| Unscanned | Not virus-scanned | Files |
| Detach | Archive link | Files |
| Orphan | Leftover file | Files |
| Posting, posting detail | Record, Records | Reports |
| Transfer money | Log a transfer | "Between your own accounts" in helper text |
| Report payment / Settlement | Log a payment between members | Shared Expenses |
| Settle together / Settle up | Track who owes whom | |
| Receipt confirmation | Confirm you received it | Recipient side of a payment between members |
| Liquid money | Available money | Cash and bank; card credit excluded |
| Debt liability | What you owe | |
| Card credit / available credit | Available credit | Never shown as money you have |
| Recognized income / spending | Income / Spending | Keep "Borrowed money isn't income" where it matters |
| Accepted history / accepted | Confirmed / synced records | Depending on whether the context is sync or business |
| Net recognized, net of offsets | Net spending (refunds subtracted) | |
| Coverage | What's included | |
| Evidence | Proof, or Attachments | |
| Ledger, journal, posting, revision | *(not user-facing)* | "Edit history" for revisions |
| Pending (sync) | Waiting to sync | |
| LOCAL ONLY | On this device only | |
| Synchronization | Sync | |
| Provider (debt context) | Lender | The user's real-world lender, never Salapiya |
| Private review | Check against my records | Shared Expenses reconciliation. The tab is **My Records** |
| Lifecycle (group) | Manage Group | The tab's label |
| Add manual person, Manual participant | Add a person, Not registered | |
| Nominate a verified claim | Invite them to take this place | |
| Transfer ownership, Owner (group) | Make someone else the main admin, Main admin | Since 0.8 (R3). The data keeps `owner` |
| Confirmed by recipient (for a payment someone else confirmed) | Confirmed for them, Confirmed by Kuya for Brother 1 | Never read as the recipient's own confirmation |
| Remove participant | Remove someone | |
| Retain accepted private evidence | Keep my record as it is | |
| Clearing, clear, unclear | Count it in my group balance, Take it out of my group balance | |
| Deleted participant | Deleted account | The server's stored name stays; `personName` changes it on screen |
| Settlement suggestion, Suggested settlements | Suggested payments | Always "a proposal" |
| Unavailable (unknown value) | Not available yet | Never `₱0.00` for an unknown value |
| Provider schedule | Payment schedule | Debts |
| Early settlement | Log an early payoff | "Early payoff" as a noun |
| Provider charge / waiver / residual | Log a lender charge or waiver | |
| Classify payment | Break down a payment | |
| Outstanding balance | What you owe | |
| Unresolved payment clearing | Payment without a breakdown | |
| Final scheduled installment | Last scheduled payment | Still labeled as not a payoff date |
| Installment | Payment | Stored row names ("Installment 3") stay as recorded |
| Monthly, 1 payment (a debt paid back in one go) | One payment | Since 0.8 (R6). "One payment or several?" opens a new schedule; a debt's page says "One payment on ‹date›". |
| Duplicate, Copy, Repeat (a record) | Log again | Since 0.8 (S1). It opens the form filled in and dated today; nothing is saved without Review. |
| Quick split, Split (alone, as an action) | Split a bill | Since 0.8 (S4), in the +. An equal split of a shared expense: Salapiya records who owes whom, it doesn't collect anything. |
| Add expense, Record income, Transfer money | Log expense, Log income, Log a transfer | |
| Create account, Create category, Record refund | Add account, Add category, Log a refund | |
| Reconcile account | Check balance | Title "Check a balance"; a saved one is a "Balance check" |
| Observed balance, Calculated balance | Actual balance, Balance in Salapiya | |
| Review explicit adjustment, Signed balance adjustment | Adjust balance to match, Change to balance | |
| Opening cutoff | Balance as of | Helper: "The day this balance was true. Log newer activity after it." |
| Amount arriving at destination | Amount received | |
| Paid additionally by source, Withheld from amount sent, Paid by another account | On top, from the same account; Taken out of the amount; From another account | How a transfer fee was paid |
| Fee-bearing account | Fee paid from | |
| Provider posting date | Date it posted | |
| Income classification | Type of income | |
| Reason / correction evidence | Why you're changing this | |
| Superseded · evidence retained, Reversed · evidence retained | Corrected, Reversed | Pills; earlier versions stay in Edit history |
| Provider (card context) | Card issuer | |
| Posted outstanding, Posted liability | What you owe on this card | |
| Remaining due | Still due | |
| Card credit | Card credit | Always with "not money you have" |
| Allocate payment / credit | Match a payment to a statement | |
| Link statement activity | Match activity to a statement | |
| Apply installment payment | Match a payment to an installment | |
| Card installment plan | Installment plan | Kept, because card issuers use it. Its rows are payments |
| Pending authorization | Pending charge | "Log a pending charge" as the action |
| Reservation, Reserve | Money set aside, Set money aside | Money stays in its account |
| Reallocate | Move to another goal | |
| Generate occurrences | Add to Upcoming | |
| Occurrence | Date | "Recurring date" where it needs context |
| Recurring expectation, Recurring activity | Recurring item | |
| Basis (net / gross) | What counts | Net subtracts refunds; gross doesn't |
| Consumed share | Part | "Your part" |
| Contributed | Paid | |
| Split method | How to split | Equal, Exact amounts |
| Canonical participant order | The extra centavo goes to ‹name› | |
| Allocation | Applied to | Payments between members |
| Advance | Paid ahead | |
| Over-net | More than what's owed | |
| Receivable, Payable | Owed to you, You owe | |
| Private adoption | Add to my Money | |
| Dispute receipt | Dispute | |
| Cancel my report | Cancel this payment | |
| Reverse confirmation | Undo confirmation | |
| Manual participant | Not registered | |
| Retained history | Earlier records | |
| Group acceptance | Reached the group | |
| Immutable revision | Edit history | |
| Source, authoritative source | Record | Life |
| Commitment | Item | Life |
| Personal event | Event | |
| Deadline | Due date | |
| Bills, cards and debts that are overdue (on Life) | Money dues ("2 money dues are overdue") | Since 0.8, on a phone's Calendar Overdue. They're reminders of records; Salapiya doesn't pay them. The row opens Debts › Schedule. |
| Inherited | Default | Reminders; the stored value stays |
| Ambiguous time occurrence | Which one? | "The earlier one", "The later one" |
| IANA timezone | Timezone | |
| Retained edit | Your edit | Life |
| Snoozed 1 hour, Dismissed, Restored (buttons) | Snooze 1 hour, Dismiss, Bring back | The stored action values stay |
| Elapsed, suppressed, no automatic resend | Its time passed | Never says it was seen |
| OS permission denied | Your device is blocking these | |
| Quiet start, endpoints | Start, End | Quiet hours |
| Learning preset, goal units | Learning goal, Lessons | Life |
| Completed (Learning, Books) | Finished | The stored status stays "Completed" |
| Deadline (Learning, Books) | Due date | Life |
| Attempt, job application | Application | One attempt at one role |
| Career event, conversation, milestone | Step | Interviews, assessments, follow-ups and what happened |
| Submission date | Date applied | |
| Distinct outcome | Outcome | |
| Actual stage date | In this stage since, When this happened | |
| Employer-cancelled opening | Opening cancelled | The stored value stays |
| Application source | Found through | |
| Posting URL | Posting link | |
| Private document, bytes, original bytes | File | Career, as in Files |
| Export original bytes | Save a copy | |
| Recover from exact original | Restore from your original | |
| Keep retained selection, retained link | Not attached yet, Finish attaching, Let go | |
| Resume version used | Resume used | |
| Salary minimum, maximum | Lowest and highest expected salary | |
| Salary period | Paid per | |
| Display name (on Profile's card) | Name | The field's label stays Display name |
| Synchronizing, Synchronization paused | Syncing, Sync paused | Status labels |
| Session expired / reconnect required | Signed out | |
| Initial download incomplete | First download not finished | The status label. Since 0.8 the notice under every section's tabs (Overview, Money, Debts, Groups, Life) is titled "Still getting your records from your other device"; each body stays. |
| Enable private synchronization | Turn on sync | |
| Authorized session | Sign-in | Devices |
| Reauthenticate | Sign in with Google again | Before deleting an account |
| Archive (backup file) | Backup | |
| Original command, original intent | Change | Needs review |
| Resume this original command | Send this change | |
| Cloud profile | The profile on this Google account | |
| Google identity | Google account | |
| Create a local offline profile, Start on this device (Welcome's row) | Start | Since 0.8 it's Welcome's one button, with "On this device. No account or internet needed." under it. The card is "Start here". |
| Create local profile | Create profile | Since 0.8 it's on the question, "What do you want to keep track of?". The name step's button is Continue. |
| Continue with Google and Restore from backup as rows beside Start | I've used Salapiya before | Since 0.8. Welcome's fold; it opens in place to those two rows, which keep their names. |
| The records map and the facts card, open on a phone | Where are my records kept? | Since 0.8. The fold on Welcome and on Create profile's name step, where the page is one column. |
| A connected profile, a connection (said to someone who hasn't signed in) | Google sign-in | Since 0.8. Groups with no sign-in: "Groups need a Google sign-in", "Other people are in a group, so Salapiya has to know who's who. Everything else keeps working without it.", button "Set up sign-in". "Sign in with Google" stays Google's own button. Profile › Connection keeps "connected" for a profile that is. |
| Save reviewed values | The form's own name | Since 0.8. The last button of every Money, Cards, Planning and Debts form reads what it does: Add account, Log expense, Log income, Log a transfer, Log a debt payment. "Review" and "Sync and save" stay. |
| Description (Log expense, Log income) | What was it for? | Since 0.8. The field's label on those two forms. Tables and other forms keep Description. |
| Onboarding, setup checklist, first steps (the card) | Getting started | Since 0.8. The Overview's card of two or three small steps; Help has "Show Getting started". |
| Visible tabs, Show in Life, modules | What to show | Since 0.8. Settings › General's card, and the rule behind it: a tab shows when it's on or has something in it. |
| Overflow, Other tabs | More | Since 0.8. A phone's fourth tab when a row has more than four; it takes the open tab's name. |
| Locked, Required (a What to show switch that can't turn off) | In use | Since 0.8. The tab holds a record. "Always on" is Accounts and Activity; "One always stays" is Life's last tab. |
| Card history, Planning history, Imported history, Activity (as the app-wide list) | History | Since 0.8 (R11). The section, on both platforms, and a group's own History tab. The doors into it read "History" and open it filtered ("History · Money · Cards"). Money › Activity keeps its name: it's Money's tab for checking spending. |
| Record history, Version history, Changes | Edit history | One record's versions, on its own page. With "History", the only two names for a list of what happened. |
| Payment history (Debts › Payments, a debt's page) | Payments you logged | Since 0.8, so "history" means only the two above. Not plain "Payments": a debt's page already has a Payments card for its schedule. |
| Import history (Money › Import) | Your imports | Since 0.8. Each import and how it went. |
| Recent activity (the Overview, Money › Accounts) | Recent | Since 0.8. Its link reads "See all in History" on the Windows Overview; Money's goes to Activity. |
| A part's tag on a History row | Money, Debts, Groups, Life | Since 0.8. The dock's own names. |
| History's rows | Logged, Corrected, Reversed, Added, Finished, Cancelled, Changed, Moved … to ‹stage› | Since 0.8. What I did, in the past tense: "Logged an expense", "Finished a task". A group's rows keep the group History tab's words ("Tala added Rent"). |
| + (the round button over the page), Create | New | Since 0.8. The Android dock's last slot, an icon and the word, in every section. Windows' New button already reads it. |
| Go to finds places, not records | Search | Since 0.8 the magnifier and Ctrl+K also find what I did. History's field: "Search what you did". |
| kg, g, L as a menu's only words | Kilogram (kg), Gram (g), Litre (L), Millilitre (ml), Piece (pc), Pack, Dozen | Since 0.8. The unit menu names each unit; the field and the rows keep the short word. |
| Shopping list, Grocery list (the tab), Groceries module | Groceries | Since 0.8. Life's tab and its Calendar source. One list is "a list"; a person's lists are "Your lists". |
| Upcoming trip, Active list, Current list | Next trip | Since 0.8. The open list Groceries leads with: the nearest dated one, else the newest. |
| Templates, Staples, Favourites | Usual items | Since 0.8. One list per profile to pick from. "Add usual items" on a list. |
| Basket, Bought, Checked off | In the cart | Since 0.8. Where a ticked item goes in the shopping view; "In the cart ₱…" is the estimate of what's ticked, never what was paid. |
| Checkout, Finish list, Complete list | Done shopping | Since 0.8. Marks a list done; Move what's left to a new list is offered with it. |
| Record purchase, Pay for groceries, Log groceries | Log this trip | Since 0.8. Opens Log expense with Groceries, the store as the title and today's date; the amount is left for the receipt. Nothing posts by itself. Once saved the list reads "Logged · ₱…". |
| Quick add, Add item (from New) | Add to groceries | Since 0.8. New's one-field sheet in Life, and Search's "Add "‹words›" to groceries". |
| Template, Based on | Start with | Since 0.8. New list's choice: Nothing, Usual items, A past list. |
| Unit price, Cost, Price (an estimate) | Price per kg, Price per L, Price each, Estimated price | Since 0.8. An item's estimate is a price per unit; g and ml are priced per kg and per L. A list's estimate and what's in the cart read "about ₱…", worked out exactly and rounded to centavos only to show. Estimates are plans, never money records. |
| Shopping done, Trip completed (History) | Finished shopping | Since 0.8. History's row for a done list, under Life. |
| Log food, Track calories, Add meal, Diary entry, Quick add | Log what you ate | Since 0.8 (24 November). Meals' one action, from a "What did you eat?" field that suggests recipes and ingredients; something new asks for its calories. The kind of entry is never asked. The log is "What I ate". |
| Dish, Meal (the record) | Recipe | Since 0.8 (24 November). What I cook: servings, ingredients, steps. "A meal" is a slot: Breakfast, Lunch, Dinner, Snacks. The kind underneath is still `dish`. |
| Meal plan, Prep schedule | Meal prep, a plan | Since 0.8. Dishes with batches, the meals they cover and the cook days. |
| Food, Foods, Food library | Ingredient, Your ingredients | Since 0.8 (24 November). What a recipe is made of, or one thing eaten on its own, with its calories typed once; Groceries keeps prices there too. The kind underneath is still `food`. |
| Goal, Limit, Budget (for calories) | Daily target | Since 0.8. Numbers a day is shown against: "560 left", "120 over". Never "good", "bad", "healthy" or advice. |
| Partial total, Estimated total (nutrition) | Incomplete | Since 0.8. A figure that can't be added up: "Incomplete: 2 ingredients have no calories". No number is shown for it. |
| Modules, features, apps (a group's) | Tools: Lists, Tasks, Plan, Notes, Polls & Questions | Since 0.8. "Expenses" is the always-on part: bills, payments and balances. A tool that holds something reads "In use". |
| Group type, Template, Mode (at creation) | What's this group for? Splitting bills, A household, A project or trip | Since 0.8. It only decides which tools start on. |
| Dashboard, Overview (a group's first tab) | Home | Since 0.8; every group's first tab since 25 November. |
| Bills (a group's list), Bills (the tab) | Shared expenses | Since 25 November (Simpler groups). The master list on Home. "Add shared expense" and "Repeating bills" keep their names. |
| N bills (a group's count), bill (a row or page) | N expenses, expense | Since 25 November. "9 expenses", "What this left" on an expense's page. Code and data keep `bill`. |
| Bills, Balances, People (a group's tabs) | (gone) | Since 25 November. Home, the breakdown pages and Manage Group hold what they did. |
| Lists, Plan (a group's tabs) | Plans, or Shopping | Since 25 November. One tab; Shopping when only Lists is on. The tools keep their names. |
| after netting, Confirmed payments only, refunds subtracted (as captions) | (dropped) | Since 25 November. Said once, where it matters, in words. |
| Above zero you owe, Change −₱… (a breakdown) | Why you owe Nico, So far: you owe Nico ₱… | Since 25 November. Breakdowns are sentences, never signs. |
| Wishlist, Shopping list, Things to get (a group's priced list) | Things to buy | Since 0.8; "Things to buy" since 25 November. A group's list with prices, who's handling it and a status. A group's tickable list is a "Shopping list". |
| Purchased, Done, Cancelled, Skipped (an item) | To buy, Bought, Not doing | Since 0.8. A status, never a record of money. |
| Assignee, Owner, Responsible, Who's doing it, Who (a task) | Assigned to | Since 25 November. Anyone in the group, people who aren't registered too; they're named, they can't act. |
| Assignee, Owner (a list item) | Who's handling it | Since 0.8. |
| Fund, Fund balance, Pool, Kitty, Wallet, Group budget, Group savings | Plan, Target | Since 0.8. A plan is planned shares and the group's own tagged records; nobody holds money in Salapiya. Never "budget", which is Money's. A target is optional since 25 November ("No target yet"). |
| Normal (a priority) | Medium | Since 25 November (review 3). High, Medium, Low, for tasks and list items; stored as `normal`. |
| Upload, Attach file, Add media | Add attachment, Attach (📎) | Since 25 November (R14). Pictures and PDFs. |
| Download, Open (a PDF) | Save a copy | Since 25 November. A PDF is never opened inside the app. |
| Safe, Verified (a file) | Not scanned. Open it only if you trust who sent it. | Since 25 November (R14). Nothing claims a file is safe. |
| New note | New page | Since 25 November. Notes are pages, like Notion's. |
| Start a poll, Ask a question (as the tab's buttons) | Ask the group: Poll, Question | Since 25 November. The card that starts a thread. |
| Treasurer, Holder, Bank, Wallet (a plan's) | Who keeps the money, keeper, "Nico holds ₱…" | Since 25 November (R13). One or more people; a contribution goes to them. Salapiya holds nothing. |
| TBD, Pending (a plan's shares) | Not decided yet | Since 25 November (R13). "Decide shares" is the action. |
| Formula, Calculation, Breakdown (the ⓘ's popup) | How it's worked out | Since 25 November (review 5). Its buttons are **Why?** / **Hide why** and **See every step**. |
| Disputed, Refused, Late, Overdue in gray | The same words, as a red pill | Since 25 November. Negative states are red with their icon. |
| Lines, Budget lines (a plan's) | Planned spending | Since 25 November. What a plan expects to spend on; "Add to planned spending". |
| Anonymous poll, Secret ballot | Show who voted (off) | Since 25 November (R12). Votes are records with their authors, so nothing is promised as secret. |
| Survey, Vote (the tool) | Polls & Questions | Since 25 November (R12). "Start a poll", "Ask a question", "Vote", "Change my vote", "Vote again", "Mark answered". |
| Quota, Dues, Assessment, Share to pay | Planned share | Since 0.8. Equal, Exact amounts or Percentages, worked out to the centavo; "The extra centavo goes to ‹name›". |
| Paid in, Deposited, Funded, Collected | Recorded contributions | Since 0.8. Confirmed payments tagged to the plan, by who sent them: "₱20,000.00 recorded of ₱166,666.67". Waiting ones are listed, not counted. |
| Contribute, Top up, Add funds, Pay in (a button) | Log a contribution | Since 0.8. A payment between members with "This is a contribution to ‹plan›" ticked. |
| Expenses, Used, Consumed (a plan's) | Spent on the plan | Since 0.8. Bills tagged "Part of a plan", refunds subtracted. |
| Remaining, Balance left, Committed (a plan's) | Still planned | Since 0.8. To buy items on lists that count toward the plan, at their estimates ("about"), never guessed for an item with no price. |
| Recurring bill, Auto-bill, Template, Subscription (a group's) | Repeating bills, Repeats | Since 0.8. "Rent for November is ready to add": a period ready to add, never "due" as if owed, and never added by itself. |
| Convert to expense, Pay for this, Buy (on a list item) | Add as shared expense | Since 0.8. Opens the bill form filled in; saving marks the item Bought. |
| Share list, Transfer list | Move a list here, Copy to my lists | Since 0.8 (S8). |
| Add to cart, Send to list | Add ingredients to a grocery list | Since 0.8. A plan's ingredients onto a list, after a review of what merges, what's added and what stays separate. |
| Select Google account, Review selected Google account | Sign in with Google, Review connection | The button is Google's own artwork |
| Cancel connection (before any connection) | Don't connect | Signs out of Google on this device; nothing else changes |
| Recovery coverage, committed commands, Archive format | What comes back, What doesn't come back | Restore's review. The format and profile id never show |
| Private space | Salapiya, your profile | |
| Porcelain, Midnight | Light, Dark | Theme, as on Profile |
| Local only, Synced · ‹date›, effect awaiting acceptance, Initial download · incomplete, Review needed · private effect (the demo's sync pill) | Demo · On this device only, Synced, Waiting for connection, First download not finished, Needs review | The demo's other screens keep their scenario words |
| Waiting for synchronization, Accepted by the service, Synchronized, Server change needs review, Current authority needs review (a form's saved state) | Waiting to sync, Reached the service, Synced, Needs review | The messages say what happens next in plain words |
| Receivable, Payable, Private clearing (Review rows) | Owed to you, You owe, Not in your group balance yet | |
| Financial effects, Replacement effects, Effects being removed, Previous effects, New effects | What changes, What changes now, What's removed, Before, After | Review headings |
| ‹amount› · signed posting, Evidence / plan | Changes by ‹amount›, No money moves | Review rows |
| Reviewed details, Financial review amounts hidden | Details, Amounts hidden | |
| Original command, Revision, Previous (under View details) | Change, Version, Earlier version | The rules' own notes don't show there |
| Technical details, View financial evidence | View details | |
| Nothing has been posted, not a posted action | Nothing was saved, Nothing is logged until you save it | The exit dialog |
| Connected changes remain pending until server acceptance and complete downloaded reconciliation | On a connected profile, this waits to sync after you save | Review |
| ‹form title› saved (Debts, Cards, Planning, Files) | The record in the past tense: Debt payment logged, Debt added, Card added; Changes saved for an edit; Saved otherwise | As Money's forms do |
| The sync label as the body of Sync needs review | A change didn't go through. Review shows what happened and what you can do. | Overview, Money, Debts, Groups (`SyncReviewNotice`). Without a Review button: "…Profile › Connection shows what happened and what you can do." |
| My Money (a row label) | Money | Shared record page |

### Tone rules

- **Sentence case** for every label, title and button. Tab labels are the exception: they capitalize each main word ("Debts & Dues", "Backup & Recovery"; §2). Uppercase is allowed only for small eyebrow labels, written in sentence case and shown with `toUpperCase()`, with the words as their semantics label so screen readers don't read capitals.
- **Buttons** start with a verb and name the result: "Log expense", not "Submit" or "OK".
- **Short:** one idea per sentence. Captions fit on one line at expanded width.
- **No technical or accounting jargon** in the main reading path. Exact detail goes in disclosures.
- **Friendly, not cute:** no slogans as screen titles. "Overview", not "Your day, in balance."
- **Glossary maintenance:** a change that brings a new term adds a row here before changing strings.

### Rule messages

The rules' error messages are user-facing too. They follow this glossary, and what the rules allow never changes with the words.

- **Changing a message:** propose the wording in the glossary's terms and change only what I've approved. A message only a developer can reach (a wrong command id, an unsupported version) keeps its words.
- **Messages on their field:** a rule that names no field is matched by its words, first match first, through the form's table (`nativeRuleFields`, `moneyRuleFields`, `importRuleFields`, `privateRuleFields`, `lifeRuleFields`). Update the table with the message, and check a new phrase can't be caught by an older one. `test/rule_messages_test.dart` holds the tables to the rule files and runs the jargon check; a new rule file joins it.
- **Words the code reads:** below-zero refusals keep the word "negative", which the forms look for. `isSyncBlock` reads the start of the sync rule's message, so the two change together. Life's rules throw through `lifeReject`; the failure screen's words are held to the rules by `startupMessages`.
- **Stored words stay as stored:** import row notes, Shared's server reasons, Life's stored reasons and the reasons on a change to check are written by the rules or the server. Screens show them plainly through `importRowNote`, `sharedReason`, `lifeReason` and `lifeReasonText`, and `changeReasons`, without changing what's stored.

## 8. Dashboard data inventory

This inventory covers what the Overview can show without new domain logic. **Readable** means an existing getter or pure function returns the value as-is. **UI aggregation** means summing, grouping or filtering existing exact values inside the view; I approve each new aggregation before it is built. **New logic** is a domain change, approved on its own before a screen shows it.

| Data | Source | Status |
| --- | --- | --- |
| Available money (confirmed); projected available money with waiting work | `LocalSession.accepted`, `.projected` (`lib/local/local_runtime.dart`) | Readable |
| This month's spending and income; spending by category | Postings in `localFinance.acceptedSnapshot` (summed in `app/overview_data.dart`: `spendingByCategory`, `dailySpending`); `categoryName` | Readable (existing view aggregation) |
| Daily spending | Expense postings in `acceptedSnapshot`, grouped by date (`dailySpending` in `app/overview_data.dart`). `spendingOn(date)` reads the projected snapshot (it includes waiting work), so the Overview doesn't use it. | UI aggregation (approved) |
| Account balances | `snapshot.accounts`, `snapshot.balance(id, through:)` | Readable |
| Card debt and available credit | `LocalFinancialController.cardLiabilityAndCredit` | Readable |
| Total debt owed | `LocalFinancialController.debtTotal` | Readable |
| Per debt: next due date and amount, overdue installments and amount, status (Overdue / Due today / Due soon / Upcoming / Schedule not set), days until next, final scheduled due | `debtDueSummary`, `DebtDueSummary`, `compareDebtUrgency` (`lib/finance/debt_rules.dart`) | Readable |
| Everything due in a date range (debt installments, card statements, card installments, recurring bills) with dates and amounts | `financialReminderSources(snapshot, from, through)` (`lib/finance/planning_queries.dart`). Recurring bills appear only once their occurrences are generated. | Readable; the weekly/monthly calendar and overdue list come from this |
| Totals due this week or this month across all debts and bills | Sum of the rows above | UI aggregation (approved) |
| Recurring bills and their state | `recurringOccurrences` | Readable |
| Budget progress | `budgetSpending(snapshot, budget)` with the budget record | Readable |
| Savings set aside | `savingsReserved`, `eligibleSavings` (`lib/finance/planning_rules.dart`) | Readable |
| Balance forecast | `financialForecast` (as used by Reports) | Readable |
| Shared Expenses attention counts (to confirm, waiting for others, waiting for the group, rejected, changed sources) | `runtime.connected.needMyConfirmation`, `waitingForOthers`, `sharedPendingCount`, `sharedReviewCount`, `changedPrivateSources` | Readable |
| Who owes whom per group | `SharedRepository.groups` → `SharedGroup.positions()`. Opening the repository runs `store.reconcileShared()`, which writes. Since History (0.8) the shell opens it once at start, and the Overview reads that open hub through `SharedHub.overview()`, which never opens, writes or reconciles. | Readable through the shell's hub (since A fuller Overview on Windows) |
| Life agenda (tasks, events, financial reminders) | `DurableLifeController.agendaWindow` (`lib/life/life_controller.dart`) | Readable |
| Sync state: label, waiting count, needs review, download complete, connected or on this device | `LocalSession.syncLabel`, `pendingCount`, `needsReview`, `complete`, `local` | Readable |
| Last synced time | `binding['last_sync']`, the saved time of the last check against the service. Connection shows it. Other sections don't | Readable (this row said new logic until Profile and settings was built) |
| Amount privacy | `session.hideAmounts` | Readable; every dashboard value must respect it |
| Month-over-month spending (same day span) and what you owe at each month end | Postings in `acceptedSnapshot` (`SpendingComparison`, `debtBalanceByMonth`) | UI aggregation (approved) |
| Per-debt payoff progress (payments logged, scheduled amount left) | `DebtDueSummary` plus the schedule rows (`DebtProgress`) | UI aggregation (approved) |
| Debts: total owed (per-debt balances, equal to `debtTotal`), next payment, debts-only overdue and period totals | `DebtsSummary` (`lib/finance/debt_data.dart`) | UI aggregation (approved) |
| Debts: dues by calendar month, payments per debt, paid per month, paid down, payment rows, record names, what needs the user | `dueByMonth`, `debtPaymentRows`, `paidByMonth`, `paidDownBetween`, `installmentRows`, `recordLabel`, `debtTasks` | UI aggregation (approved) |
| Money: one row per record (newest version, plain label, status, signed cash effect) | `moneyActivity` (`lib/finance/money_data.dart`) | UI aggregation (approved) |
| Money: money in and out from cash postings, netted per record; a transfer counts only its fee; opening balances are left out | `cashFlow` | UI aggregation (approved) |
| Money: per-account balance, share of the positive total, this month's change, last balance check | `accountRows`, `lastChecked` | UI aggregation (approved) |
| Money: closing balance after each row of a statement; balances at month ends | `statementFor`, `balanceByMonth` | UI aggregation (approved) |
| Money: what needs attention (below zero, balance checks to resolve, saved drafts) | `moneyTasks`, `balanceCheckState` | UI aggregation (approved) |
| Money: search, type, account, category and period filters | `ActivityFilter` | UI aggregation (approved) |
| Cards: per-card balance, what you owe, card credit, limit, available credit, credit used; totals across cards with a limit (sum used ÷ sum limits, never an average) | `CardRow`, `CardsSummary` (`lib/finance/card_data.dart`) | UI aggregation (approved) |
| Cards: what you owe at month ends, each card's positive balance | `cardDebtByMonth` | UI aggregation (approved) |
| Cards: paid, still due, status and difference from your records per statement; each card's newest statement | `StatementRow`, `newestStatements` | UI aggregation (approved) |
| Cards: payments per installment plan; unused pending charges; what needs the user; activity matched to a statement and activity posted in its period | `PlanRow`, `pendingCharges`, `cardTasks`, `matchedActivity`, `unmatchedActivity` | UI aggregation (approved) |
| Planning: budgets by when they apply, period labels, whether they share a period and basis | `BudgetProgress` (`lib/app/overview_data.dart`), `budgetPeriodLabel`, `lastDay`, `sameBudgetTerms` (`lib/finance/planning_data.dart`) | UI aggregation (approved) |
| Planning: a repeating budget’s period for today, its past periods, how it repeats in words | `budgetPeriodOn`, `periodProgress` (`lib/app/overview_data.dart`), `budgetShownPeriod`, `pastBudgetPeriods`, `progressPeriodLabel`, `budgetRepeatLabel` (`lib/finance/planning_data.dart`), from the rules’ `budgetPeriods` | UI aggregation (approved) |
| Edit history: each label change as was → now | `detailChanges` (`lib/finance/record_facts.dart`), from `recordDetailKeys` and `storedRecordLabels` | UI aggregation (approved) |
| Planning: funding per goal and per account, from `supportedSavings` | `GoalRow`, `goalAccounts` | UI aggregation (approved) |
| Planning: per item next date, dates and states; what's coming up in 30 days, with recurring dates not added yet | `RecurringRow`, `recurringDatesFor`, `upcomingRows` | UI aggregation (approved) |
| Reports: the dates a period covers, what it's compared with, and what a filter can't answer | `ReportFilter`, `reportSpan` (`lib/finance/report_data.dart`) | UI aggregation (approved) |
| Reports: spending and income for one category; spending by calendar month; each category against the earlier period | `spendingBetween`, `incomeBetween`, `dailySpending` (optional category), `monthlySpending`, `categoryChanges` | UI aggregation (approved) |
| Reports: card purchases, payments, fees and interest, refunds; movement in group balances; payments without a breakdown | `cardSummary` | UI aggregation (approved) |
| Reports: budgets touching a period, each with its whole period's spending, never cut or added up; one row per record, reversed ones left out | `reportBudgets`, `reportRecords` | UI aggregation (approved) |
| Import: where each import stands, each row's result, whether a choice of rows would go below zero | `ImportBatch`, `importBatches`, `ImportRow`, `importGoesBelowZero` (`lib/finance/import_data.dart`) | UI aggregation (approved) |
| Files: where each file stands, what it's attached to, what the tiles count | `FileRow`, `fileRows`, `FilesSummary` (`lib/finance/files_data.dart`) | UI aggregation (approved) |
| Record page: plain labels for Cards, Planning and Files records | `recordFacts` (`lib/finance/record_facts.dart`) | UI aggregation (approved) |
| Shared: where the user stands, confirmed and if waiting payments are confirmed | `SharedStanding`, `sharedStanding` (`lib/shared/shared_data.dart`), from `positions()` | UI aggregation (approved) |
| Shared: groups in order, with each one's standing and what's waiting | `sharedGroupRows` | UI aggregation (approved) |
| Shared: one row per bill, after refunds, with the user's part and what's left between them | `SharedBillRow`, `sharedBillRows`, `leftOnBills` (the sum of `due(me, other, bill:)`) | UI aggregation (approved) |
| Shared: who paid and whose part on a bill and across bills; who gets the extra centavo | `billSplit`, `peopleTotals`, `extraCentavo` | UI aggregation (approved) |
| Shared: totals by month, by bill date, refunds subtracted | `monthTotal`, `monthPart`, `sharedByMonth` | UI aggregation (approved) |
| Shared: one row per payment, its status for this user, and what the rules let them do | `SharedPaymentRow`, `sharedPaymentRows`, `billPayments`, `paymentChoices`, `canChangeBill` | UI aggregation (approved) |
| Shared: who the user owes and who owes them | `pairsWithMe`, from `reciprocalPairs` | UI aggregation (approved) |
| Shared: payments still open, filters, totals, what each is applied to; what's owed between two people now and if waiting payments are confirmed | `openPayments`, `PaymentFilter`, `paymentTotal`, `appliedLine`, `owedBetween`, `paymentProjection` | UI aggregation (approved) |
| Shared: what needs the user, and drafts and saved work in plain words | `sharedTasks`, `draftTitle`, `intentTitle`, `intentState`, `sharedReason` | UI aggregation (approved) |
| Shared: every bill and payment between two people, with a running net ending on `due(a, b)`; what isn't counted; the net if waiting payments are confirmed | `pairBreakdown`, `pairNet` (`lib/shared/shared_people_data.dart`), from `edges()` | UI aggregation |
| Shared: every pair after netting, the user's first; how many bills and payments stand behind each | `whoOwesRows`, `pairSources`, from `reciprocalPairs` and `edges()` | UI aggregation |
| Shared: what the user owes and is owed; together they are the user's position | `pairTotals`, from `pairsWithMe` | UI aggregation |
| Shared: suggested payments, with what the sender owes the recipient directly; paused, none or unavailable | `sharedSuggestions`, from `suggestions` and `due` | UI aggregation |
| Shared: totals of bills, refunds and confirmed, waiting and disputed payments | `balanceCounts` | UI aggregation |
| Shared: how a person's position adds up; their bills; role, dates and membership history | `personBreakdown`, `personBills`, `sharedMember`, `sharedMembers`, `memberHistory` | UI aggregation |
| Shared (since 25 November): a pair's three-line sum; what one bill left per pair, paid since and still left; each person's paid, part, payments and standing; my pairs; what's waiting between two people | `pairSum`, `billLeft`, `groupRows`, `pairsOf`, `waitingBetween` (`shared_people_data.dart`), from `edges()`, `due()` and `positions()` | UI aggregation |
| Groups (R13): a contribution split between a plan's keepers; what each keeper holds; what I gave a keeper for open plans | `contributionSplit`, `keeperHolds`, `contributionsTo` (`group_plan_data.dart`), from tagged payments and bills | UI aggregation |
| Groups: a poll's tally in its current round, who voted and hasn't, what needs my vote | `GroupPoll`, `voterPeople`, `notVoted`, `pollsForMe` (`group_polls_data.dart`) | UI aggregation |
| Shared: each bill, payment and refund the user is part of, against their own record, with its state; what a payment's records allow; how many need the user | `privateRows`, `PrivateRow`, `PrivateState`, `paymentLinks`, `privateCounts` (`lib/shared/shared_private_data.dart`) | UI aggregation |
| Shared: what the user's own records say about a group: the sum of their `shared_receivable` and `shared_payable` postings, as Reports' group lines read. Never compared with the group's figure | `myGroupBalance` | UI aggregation |
| Shared: what the user can do to a group and to one person; who can be removed; who can become the owner | `groupChoices`, `memberChoices`, `removableMembers`, `ownerCandidates` | UI aggregation |
| Shared: invitations that may still be open: sent in the last seven days and not revoked on this device. Whether one was used isn't readable | `openInvitations` | UI aggregation |
| Shared: the group's history in plain words, with who did it, what it's about and its amount | `historyRows`, `HistoryFilter` | UI aggregation |
| Overview: today's and late Life rows, without money dues | `todayRows` (`lib/app/overview_home.dart`), from `LifeSource.rowsThrough` | UI aggregation (approved) |
| Overview: my current groups with their standing, what's to confirm, open plans and their figures, my open tasks and open lists; counts across groups, never money | `GroupsGlance`, `GroupGlance` (`lib/shared/group_glance.dart`), `SharedHub.overview()`, from `sharedGroupRows`, `planFigures`, `taskGroups` | UI aggregation (approved) |
| Overview: what needs me in every group, as each Home lists it | `groupNeeds` (`lib/shared/group_home_tab.dart`) | UI aggregation (approved) |
| Overview: the next trip's items in the cart and its estimate; today's food against the target | `GroceriesSource.shownFor`, `GroceryList.count`, `.estimate`; `MealsSource.dayTotal`, `targetOn`, `targetWords` | UI aggregation (approved) |
| Due and overdue: a month ahead (up to twelve), with the same overdue rows, and recurring dates not added yet as Expected, outside the totals | `OverviewDues.ahead`, `dueMonth`, `addMonths`, `monthWords` (`lib/app/overview_data.dart`), from `financialReminderSources` and `expectedOccurrences` (`lib/finance/planning_data.dart`, which Planning's Coming up uses too) | UI aggregation (approved) |
| Overview: this week's Life rows by day, Monday to Sunday | `WeekStrip` (`lib/app/overview_life.dart`), from `LifeSource.rowsThrough` | UI aggregation (approved) |
| Life: one row per agenda item or due, with its kind, date, display time, recorded time and state; what's late, today, this week and coming up; what's next | `LifeRow`, `LifeCalendar`, `LifeSource.rows` (`lib/life/life_data.dart`), from `lifeAgendaItems` and `financialReminderSources` | UI aggregation |
| Life: rows by day; how many of each kind, never a money total | `rowsByDay`, `rowCounts` | UI aggregation |
| Life: where an event stands, when it is in a timezone, what left the Calendar, what each saved version changed | `eventState`, `eventWhen`, `retiredEvents`, `lifeChanges` | UI aggregation |
| Life: one row per task, its group, the filters and search, and the counts on the tiles and By priority | `TaskRow`, `taskRows`, `filterTasks`, `TaskCounts` | UI aggregation |
| Life: refused edits nobody has dealt with, against what's there now, field by field | `LifeReviewRow`, `lifeReviewRows` | UI aggregation |
| Life: each item's reminder state and time on this device; what's coming, nearest first; how many are set; which choices apply | `ReminderView` (`device_reminders.dart`), `ReminderRow`, `comingReminders`, `setReminders`, `reminderChoices` (`reminder_data.dart`) | UI aggregation |
| Life: one row per learning item or book, its state, how far along and how much is left; the filters and search; counts by state; what's next, by date; how many were finished in a year, from recorded dates only. No rates, averages or page totals | `ProgressRow`, `progressRows`, `filterProgress`, `ProgressCounts` (`lib/life/life_data.dart`) | UI aggregation |
| Life: one row per application with its stage or outcome and next step; the filters and search; how many sit at each stage and each outcome; what's next, overdue follow-ups first, and how old the oldest is. Counts of current records only: no rates, time in stage or results by source (L05 is deferred) | `ApplicationRow`, `applicationRows`, `filterApplications`, `CareerCounts`, `careerRows`, `nextSteps` (`lib/life/life_data.dart`) | UI aggregation |
| Life: an application's documents, whether this device holds each file, and files not attached yet | `careerDocuments`, `PendingDocument`, `LifeDocuments.present`, `.pending` (`lib/life/life_data.dart`) | UI aggregation |
| Life: one row per Career step, where it stands, and whether it can change; expected salary in words, never from `amount` and never summed across currencies | `StepRow`, `CareerStepState`, `stepState`, `salaryLine` | UI aggregation |
| Profile: the default group's choices, what's chosen, and whether a saved default can still be used | `DefaultGroupChoices`, `defaultGroupChoices` (`lib/profile/profile_data.dart`), from `sharedGroupRows` | UI aggregation |
| Profile: where the connection stands, what it allows, and its words | `ConnectionFacts`, `phaseOf`, `offered`, `canManageSync`, `phaseWords` (`lib/profile/profile_data.dart`), from `ConnectedRuntime` and `store.db.currentStatus` | UI aggregation |
| Profile: one row per sign-in, in order, with plain dates | `DeviceRow`, `deviceRows`, `manilaWhen`, from `p7_devices` | UI aggregation |
| Profile: one row per change to check, in plain labels | `ReviewRow`, `reviewRow`, `changeReasons` | UI aggregation |
| Profile: when the last backup on this device was saved, and whether records changed since | `lastBackup`, from `life_device` | Readable (approved) |
| Profile: what's inside a backup | `BackupContents`, `filesLine` | UI aggregation |
| Onboarding: what an installation holds before a profile is open: its saved stage, whether a profile's files are there, the kept profile's name | `DeviceStart`, `readDeviceStart` (`lib/onboarding/onboarding_data.dart`), read only; the key never leaves it | UI aggregation (approved) |
| Onboarding: a backup's Google account, and how many changes it holds to check after signing in | `BackupContents.email`, `.toCheck`, from the opened backup | UI aggregation |
| Balance-based payoff progress, net position (available money minus what you owe) | Not defined | New logic (not built) |

## 9. Decision log

| Date | Decision | Status |
| --- | --- | --- |
| 2026-10-29 | The redesign covers real-use (production) screens only. Demo and gallery screens keep working but are not polished. | Approved |
| 2026-10-29 | Windows gets a custom integrated title bar. Native runner code may change, and a windowing package may be added. This supersedes the pre-redesign rule "native caption only, no window-management dependency". | Approved |
| 2026-10-29 | Section order in the roadmap, since retired (Debts first, Onboarding last; Money, Shared Expenses and Life each split in two). | Approved |
| 2026-10-29 | The pre-redesign design system moves to `docs/archive/DESIGN_SYSTEM_pre-redesign.md`. This document replaces it. | Done |
| 2026-10-29 | Carried over from the archive: the exact-money rules, the accessibility rules, the motion limits, Geist as the typeface, separate sync and business states, and the status color pairs as the starting palette. | Approved (with this spec) |
| 2026-10-29 | The spacing values in §4, and the Add/Log verb split and glossary in §7. | Approved |
| 2026-10-29 | Redesign work moves to its own branch, `redesign/ui`, created from `docs/normalize`. | Approved |
| 2026-10-29 | Tokens: purple-tinted neutrals, primary `#6546A3` / `#CABDFA` kept, archived status pairs kept, new `overdue` (rose) and `owedToYou` (teal) roles, chart series from the archive, and a high-contrast variant. | Approved |
| 2026-10-29 | Geist stays the only UI font (already bundled, OFL 1.1). The type scale is in §3. | Approved |
| 2026-10-29 | Radii are control 10, card 14, overlay 20 and pill. Elevation has two levels (hairline cards, shadowed overlays). Motion is 100 / 160 / 200 ms with ease-out. | Approved |
| 2026-10-29 | Wide content max width is 1280, and the Windows title bar height is 40. | Approved |
| 2026-10-29 | The existing System/Light/Dark profile setting stays the theme-mode control. | Approved |
| 2026-10-29 | Component kit in `lib/design_system/kit/`, with the API and rules in §5. Existing screens weren't migrated with the kit. | Approved |
| 2026-10-29 | The Android info control is an anchored popover only. The "bottom sheet if longer than 3 lines" fallback is dropped. | Approved |
| 2026-10-29 | Option picker rule: segmented only for view-only options without descriptions; a radio list for up to 5 options that differ in effect; a dropdown with two-line items for 6 or more. | Approved |
| 2026-10-29 | Modal rule: confirmations are centered dialogs on both platforms (this adds to §2 for Android). Choices and short forms are dialogs on Windows and bottom sheets on Android. Long forms are pages. A destructive modal starts with focus on Cancel. | Approved |
| 2026-10-29 | Required fields are marked ` *`, with "* Required" once at the top of the form. | Approved |
| 2026-10-29 | Button metrics: 14 / 20 labels, 40 tall on Windows and 48 on Android, 2 px focus border. Chip labels are 12 / 16. These apply app-wide through the theme. | Approved |
| 2026-10-29 | Table, pager, charts and tabs are deferred to the sections that first need them. The toast stays the themed stock `SnackBar`. | Approved |
| 2026-10-29 | Dates are always chosen with a date picker (`DateField`, calendar only), never typed. Each section's rebuild replaces the existing typed date inputs. | Approved |
| 2026-10-29 | The info control shows a focus ring only for keyboard focus. A click or tap never leaves a ring, and closing the popover releases focus. | Approved |
| 2026-10-29 | "Settled" is kept as a status-pill label (a past-tense state). | Approved |
| 2026-10-29 | The component gallery is debug-only, opened with `--dart-define=SALAPIYA_COMPONENTS=true`. | Approved |
| 2026-10-30 | List rows center their trailing content (amount, status pill) and chevron vertically, instead of aligning them with the first line. | Approved |
| 2026-10-30 | The Google button shows Google's official button PNGs, unmodified, from `signin-assets.zip`. The SVGs aren't used because Flutter can't render their gradient "G" faithfully. No font is bundled. | Done |
| 2026-10-30 | The Google button label becomes "Sign in with Google", the only label in the official artwork (the profile screen says "Continue with Google" today). | Approved |
| 2026-10-30 | Shell: the five destinations are unchanged; one "Profile and settings" entry (sidebar bottom on Windows, header button on Android); Hide amounts and a sync status pill stay in the shell. | Approved |
| 2026-10-30 | D1: Windows pages open inside the content area with the sidebar visible. Android pages are full screen, with the app bar and dock hidden. | Approved |
| 2026-10-30 | D2: Overview links switch to the section and tab instead of pushing a copy of the section. | Approved |
| 2026-10-30 | D3: Android Back from a destination other than Overview goes to Overview first. | Approved |
| 2026-10-30 | D4: Forward only redoes destination and tab changes, never pages. | Approved |
| 2026-10-30 | D5: the rail at 600–999 doesn't expand. The sidebar from 1000 up is collapsible, and the choice isn't saved after the app closes. | Approved |
| 2026-10-30 | D6: on a narrow Android screen (under 360 wide) or at 150% text and up, the dock keeps all five icons and hides the labels, instead of one "Navigation" button. | Approved |
| 2026-10-30 | D7: the + sheet on Android and the "New" menu on Windows use the glossary labels. Route names keep the old action keys. | Approved |
| 2026-10-30 | D8: the kit Tabs and page header components move to the first section I rebuild (the Overview). | Approved |
| 2026-10-30 | D9: the app shell adds Alt+←/→ and the mouse back and forward buttons. The title bar adds the on-screen back and forward buttons. | Approved |
| 2026-10-30 | D10: the logo stays in the sidebar for now; the title bar work decides whether it moves. | Approved |
| 2026-10-30 | A modal may have no primary action when its rows make the choice (Cancel only). Sheets open on the root navigator. | Done |
| 2026-10-30 | My review: the shell header gets a 12 bottom gap, and Windows header actions center on the title. | Approved |
| 2026-10-30 | The Windows sidebar is redesigned as a floating card (my references). The profile card moves to the top with the sync state and a profile menu. Go to (Ctrl+K) is added. Sections expand into their tabs (an accordion with tree lines; flyouts on the rail). A Needs attention group shows existing counts. Hide amounts, theme and Help move to the footer. | Approved |
| 2026-10-30 | Selected sidebar items use a neutral `subtle` fill and a semibold label; only the icon is purple. | Approved |
| 2026-10-30 | Glass behind the sidebar is the Windows Mica material, to be added with the title bar's runner work. Until then the card is solid. | Superseded (Mica deferred with the title bar) |
| 2026-10-30 | New stays in the shell header (Ctrl+N), not in the sidebar. | Approved |
| 2026-10-30 | A Needs attention row for overdue debts (a new UI count over `debtDueSummary`). | Rejected for the sidebar; overdue debts go on the Overview |
| 2026-10-30 | Second review: the sidebar matches the reference sizes. Labels are 13 / 18 and icons 16. Rows are 36 and tab rows 30, below the 40 pointer target, as Windows 11 navigation allows; this is an exception for the sidebar only, and it still meets WCAG 2.2's 24 px target minimum. Text stays 13 rather than the reference's 11 for legibility. | Approved |
| 2026-10-30 | The sidebar is flush with the window's left, top and bottom edges, rounded on the right only, and collapses with a round handle on its edge. | Superseded (next row) |
| 2026-10-30 | Third review: the sidebar has square corners with a right hairline. The logo is centered (kept, not removed, per the brand rule). A separator splits Overview from the sections. Rows are 4 apart and tab rows 32. Highlights and the profile card use `Radii.nav` 6. | Approved |
| 2026-10-30 | Title bar layout changes: no separate full-width title bar. The sidebar and content run to the window's top edge. The content's top row holds back/forward, the breadcrumb, drag space, New and the window controls. The sync pill moves to the sidebar's profile card. This replaces the "one bar across the full window width" rule. | Superseded |
| 2026-10-29 | Totals added up across debts and bills per week or month for the dashboard. | Approved (built into the Overview's dues card as period and overdue totals) |
| 2026-10-29 | Rewording user-facing messages that live in domain or rule files. | Needs approval (per section) |
| 2026-10-30 | Fourth review, after a reference: Windows gets an app bar (56, `surface`, divider below, level with the sidebar's logo row) with a chevron breadcrumb, the Go to field (moved from the sidebar) and New. The collapse control is a panel icon beside the logo (the round edge handle is removed). The sidebar footer adds Settings. Its theme control is a two-option Light \| Dark switch that reflects System; System stays in Profile and settings. | Approved |
| 2026-10-30 | The title bar's chrome is the app bar itself (56), with the window controls at its right end; the logo row and the app bar's empty space are the drag areas. | Superseded (next row) |
| 2026-10-30 | Title bar: a separate custom title bar across the full window width, above the sidebar and the app bar. It has back/forward, drag space and window controls, plus more (sync pill, Go to and toggles proposed; confirmed when I built it). It has no logo or app name; the logo stays in the sidebar. This also supersedes the earlier "sidebar and content run to the top edge" revision. | Approved |
| 2026-10-30 | Fifth review: the rail's section flyout is structured like the expanded sidebar (a header with the icon and name, then tabs on a tree line with the current tab highlighted). The collapse toggle has open and closed glyph states. | Approved |
| 2026-10-30 | The app bar's New button is compact (32 tall, a 16 icon, a 13 label, `Radii.nav`), matching the Go to field. | Approved |
| 2026-10-30 | Windows uses a compact scale one step below Android for type, controls, icons, rows and card padding, with tighter corners (controls 6, cards 10, overlays 12). It is applied app-wide through the theme and kit in its own step after the app shell. This changes the tokens rule "sizes are the same on Windows and Android" for Windows. | Approved |
| 2026-10-30 | Windows density implemented (4b): `Density`, `SalapiyaTheme.build(platform:)`, and context-aware radii, card padding and row sizes. The sidebar's rail buttons keep 40 (`navRailButton`). Menu items are 36 on Windows. Android is unchanged. Hard-coded literals in older screens wait for their sections' rebuilds. | Done |
| 2026-10-30 | Title bar, as recommended in the plan: a custom native frame in the runner (no windowing package; `window_manager` and `bitsdojo_window` can't route `HTMAXBUTTON` to a Flutter-drawn button, so Snap Layouts wouldn't appear). Go to moves into the title bar (centered, 320). The sync status moves from the profile card into the title bar and opens the sync details. Hide amounts stays out of the title bar. | Approved |
| 2026-10-30 | Mica is deferred: Flutter's Windows engine draws an opaque surface. The title bar and the sidebar stay solid. This supersedes "Mica added with the title bar". | Approved |
| 2026-10-30 | Title bar colors: `windowControlHover` becomes `text` at 6% (it was `subtle`, nearly invisible on the bar); new `windowControlPressed` (`text` at 4%), `windowClosePressed` (the close red at 90%), `Space.goToWidth` 320 and the `CaptionButtons` OS constants. | Approved |
| 2026-10-30 | The app's navigator and the shell's content navigator are wrapped in semantics containers, so a route's modal barrier no longer hides the title bar, the sidebar and the app bar from screen readers (found while testing the title bar; the sidebar issue dates from the app shell). | Done |
| 2026-10-30 | My review of the title bar (the left side felt empty). The bar's left segment, as wide as the sidebar, shows the date and clock and opens a month calendar; back/forward start the content column. Right of Go to: a notifications bell, a quick calculator and the Hide amounts toggle, then the sync status. | Done |
| 2026-10-30 | The bell takes over the sidebar's Needs attention group, and the title bar's toggle replaces the sidebar footer's Hide amounts row. Their old place in the sidebar becomes Quick create: the current section's first three create actions as a full list (the Windows counterpart of Android's + button). Ctrl+H toggles Hide amounts. | Done |
| 2026-10-30 | Rejected for the sidebar: Upcoming, Accounts at a glance, Recent places, Pinned places (dashboard content), and a Groups list (too busy with Quick create). A group switcher may suit the Shared Expenses page instead. | Rejected |
| 2026-10-30 | Second review of the title bar's left side: the sidebar's column runs unbroken to the window's top (the bar's line stops at it), the clock (centered in the column, at my request) shows the time emphasized and the date in `secondary`, and back/forward are neutral and sit just past the sidebar's edge. | Done |
| 2026-10-30 | Icon buttons use `secondary` when disabled, app-wide; the theme had painted them `primary` in every state, so disabled ones looked clickable. | Done |
| 2026-10-30 | Android parity plan for the title bar's features (§2): app bar with Go to, bell and profile; status row with a tappable sync pill and the Hide amounts eye; tappable Overview date with a calendar sheet; calculator in the + sheet, then in amount fields. Split across the Overview, the section rebuilds and a separate Android parity step. | Approved (planned) |
| 2026-10-30 | Overview widgets: the required dues card with its calendar, overdue rows and payoff progress, plus every optional widget proposed (Available money, this month's tiles, category bars, daily spending, compared with last month, what you owe over time, accounts, budgets, Shared Expenses counts, Life next up, recent activity, insights). Quick actions are left out, because Quick create, New and the + button already cover them. | Approved |
| 2026-10-30 | Date rules for the dashboard: "This week" runs Monday to Sunday (ISO, as the recurrence grammar), "This month" is the calendar month, and period lists start today, with anything earlier only under Overdue and no lookback limit. | Approved |
| 2026-10-30 | Dues and debt progress read the Debts screen's records (with waiting work), so both screens agree. Money values and charts stay on accepted history. | Approved |
| 2026-10-30 | The Due today and Due soon labels (`debtDueStatus`) apply to card statements, card installments and recurring bills too. | Approved |
| 2026-10-30 | Display derivations in `app/overview_data.dart`: dues grouping and day counts, payments logged and scheduled amount left, daily spending, month-over-month over the same day span, and month-end totals of what you owe. | Approved |
| 2026-10-30 | Charts use `fl_chart` 1.3.0 (offline, MIT, themable), with no animation, no money on axes, a spoken summary and exact values under "Show values". | Approved |
| 2026-10-30 | `PageHeader` is added to the kit. `SurfaceCard` and `MetricTile` gain `accent` for the one tinted focal card. The Tabs component moves to the Money rebuild. | Done |
| 2026-10-30 | Not built: balance-based payoff progress, net position, "last synced", and group balances on the Overview. Each needs logic or a side effect outside the UI. | Rejected for the Overview |
| 2026-10-30 | First review of the Overview (reference dashboards): the "Tiles + hero" layout on a 12-column grid (KPI tiles with sparklines and a vs-last-month change, a wide spending chart beside the dues, 2/3 + 1/3 pairs). | Approved |
| 2026-10-30 | The Overview gets underline tabs (Summary, Spending, Debts & Dues, Accounts & Activity), built as the kit's `AppTabs`. This reverses moving Tabs to the Money rebuild for the Overview; section screens still adopt it in their own rebuilds. | Approved |
| 2026-10-30 | Compact sizes on the Overview only: `titleSmall` card titles, `MoneySize.tile` values, small link actions, and 32-tall segmented controls and chips. Android keeps 48 hit areas through transparent space. The rest of the app keeps the approved sizes. | Approved |
| 2026-10-30 | New Overview widgets: quick actions (the shell's first four New items), a category donut, account cards with 30-day sparklines and a budget gauge. Also added: largest expenses this month, and payoff bars with a step per payment. | Approved |
| 2026-10-30 | Display derivations added to `overview_data.dart`: closing balance by day, income by day, change and share in whole basis points (rounded toward zero, shown with one decimal), the top-five-and-Other category shares, budget totals across limits, and the largest expenses. | Approved |
| 2026-10-30 | The demo build shows the new Overview, filled by a sample profile replayed in memory through `planLocal`, ending on the demo account balances. The previous demo Overview layout is retired; its files (`workspace_overview.dart`, `overview_wallet.dart`, `overview_agenda.dart`) are deleted with my approval. | Done |
| 2026-10-30 | Second review of the Overview: a stat strip under the spending and owed charts (they left empty space beside taller cards); "By debt" in What you owe over time; a Calendar | List view on Due and overdue, the list being a screenshot-ready table of the period's items with totals; table amount columns measured to one width, fixing misaligned Category and payoff columns; payoff bar steps were drawn 0 tall and now show. | Approved |
| 2026-10-30 | Third review of the Overview: quick actions right-aligned to the content edge on the title row; 16 above "Show values"; the Spending tab's category and budgets cards center their content when the other card is taller; the dues card's Calendar | List moves to a settings icon menu in its top-right corner. | Approved |
| 2026-10-30 | Fourth review: the category donut's sections and legend rows are selectable by hover or tap, showing the category's name, share and amount in the hole. | Approved |
| 2026-10-30 | Android drops the Overview's quick actions; the + button above the dock already has them. Windows keeps them. | Approved |
| 2026-10-30 | Tab names "Debts & Dues" and "Accounts & Activity" (capitalized at my request). KPI tiles reserve the tallest label's height so values line up. | Approved |
| 2026-10-30 | Android's Overview header is one compact row: the date (calendar icon, `titleSmall`) and a dues pill that opens Debts & Dues, with 4 to the tabs. | Approved |
| 2026-10-30 | Every section I rebuild from Debts on follows the Section screen standard (§2), taken from the Overview: the same page anatomy, grid, cards, data display, sizes, shareable list views, demo data and tests, with content chosen per section. Data screens use the compact Overview sizes. Forms, editors and dialogs are scaled down too (about one step), with a readability floor: values and body text at least `bodyMedium`, nothing below 12. The first section that rebuilds a form applies it through the theme and kit after I review a sample. Overview building blocks move to the kit when another section first needs them. | Approved |
| 2026-10-30 | Debts: tabs Summary · Schedule · Payments · History; Your debts as the hero beside Due next; the shareable list shows all dues with a Debts-only choice and can open as a page; Upcoming by month and Needs your input; Debts' tabs in the sidebar and Go to; debt details as one page. | Approved |
| 2026-10-30 | Log a debt payment asks for the essentials and fills the rest of the same command from the answers, with the rest under "More details". A row's "Log payment" prefills the debt, that payment and what's left on it, proposing "All of it lowers what I owe"; the user confirms at Review. Corrections keep every field. | Approved |
| 2026-10-30 | Prefilled forms keep their own draft: the draft key includes the debt and the proposed payment, because a saved draft replaced `initial` values. | Done |
| 2026-10-30 | The Debts display states (Closed without a schedule, Settled without a schedule, Schedule finished) live on `DebtProgress`, so the Overview shows them too. Due rows carry the debt's name, not its schedule record's. | Done |
| 2026-10-30 | The Android Overview header's pill drops under the date when large text can't hold both (an overflow at 320 wide and 200% text). | Done |
| 2026-10-30 | The compact form scale in §3, from my review of a sample: Android controls look 40 with a 48 hit area, typed values `bodyMedium`, labels 12. Applied as a scope on the shared editor and Update amounts, not app-wide, so Money's Log expense, income and transfer stay larger until the Money rebuild. | Approved |
| 2026-10-30 | A form's title and step line sit in the form's column, starting at the card's left edge (from my review of the sample). | Approved |
| 2026-10-30 | `NativeFinanceEditor` shows no popups: errors appear on their field, or in a notice above the form when no field can show them (§6). Every date in it is a `DateField`, so typed dates are gone from `finance_screen.dart`. | Done |
| 2026-10-30 | My review of the Debts cards: a list starts at the top of its card, under the header, and closes with `ListEnd` ("That's everything", or "N more on Schedule"). `OverviewCard(centered: true)` is for charts and figures, not lists. | Approved |
| 2026-10-30 | My review of form errors: fields for one kind of data refuse anything else as it's typed, with a small note at the field. This narrows §6's "No error pop-ups" to no error dialogs. Applied in the kit and in `FinancialEditor`. | Approved |
| 2026-10-30 | Errors after submitting go on the field they're about, in red. A table in the editor maps rules that name no field to theirs, so no rule file changes. Going below zero marks the account and says what it holds; the rest keep the rules' own wording until that's approved. | Approved |
| 2026-10-30 | Account pickers show each account's balance, and warn before saving when the amount is more than the account holds. | Approved |
| 2026-10-30 | Forms handle the sync rule themselves instead of showing it as an error: Save syncs first, a sync that brings new records asks for another look at Review, and a failed sync stays on Review with "Sync and save". A debt added with a schedule syncs before saving the schedule. The rule itself is unchanged. | Approved |
| 2026-10-30 | Money: Accounts is KPI tiles over one table of accounts with shares and a total that adds up, beside Needs your attention. Activity has search, a period chip, Filters and day groups, one row per record. A List layout and an account statement are the shareable views. | Approved |
| 2026-10-30 | Money's balances include waiting changes, as Debts does; a notice says they can differ from the Overview until they sync. | Approved |
| 2026-10-30 | Needs your attention shows accounts below zero, balance checks to resolve and saved drafts. "Not checked lately" was left out, so there's no 30-day rule. | Approved |
| 2026-10-30 | "Reconcile account" becomes Check balance (title "Check a balance", a saved one a "Balance check"). Stored titles stay; they're only reworded for the eye. | Approved |
| 2026-10-30 | Money's forms move to a new `MoneyEditor` that shares `FinanceFormFields` with `NativeFinanceEditor`. `FinancialEditor` is the demo build's, so the demo's other 24 forms don't change. The demo build can't show the new forms. | Approved |
| 2026-10-30 | One record page: `openFinanceDetail` opens `RecordDetailView`, so Debts History, Cards, Planning and Reports rows get it too. | Approved |
| 2026-10-30 | The real Overview's Recent activity uses Money's rows. It listed budgets, schedules and replaced versions. | Approved |
| 2026-10-30 | `DebtTable` moves to the kit as `AppTable`, with a group-header row and a dense option. | Done |
| 2026-10-30 | Records dated after today sit under Later and stay out of balances and totals. "Last 90 days" is today and the 89 days before it. | Done |
| 2026-10-30 | Search covers every date whatever the period says. One row per record: corrected records show their newest version and a pill, and reversed ones stay with a pill, out of totals. | Done |
| 2026-10-30 | Review shows Card only on card records and To only on transfers: a form's defaults put those values on every command, so a cash expense showed "Destination". Its dates read "21 Oct 2026". | Done |
| 2026-10-30 | My review of Activity: day headers were squeezed between hairlines. Space now sets the days apart: `groupGap` above a day's header, `xs` below it, hairlines only between the rows of a day, and the date in `text` with the day's change in `secondary`. Both platforms. | Approved |
| 2026-10-30 | Six rule messages reworded for Money, with no change to what the rules allow: the date after an account's starting balance, a duplicate account name, a split that doesn't leave a remainder, a fee taken out of the amount, a refund over what's left, and a record with a refund or adjustment. The forms' field table matches the new words, and Hide amounts drops the amount from the refund message. | Approved |
| 2026-10-31 | Debts' rule messages are reworded in the glossary's words, with the shared rule messages Debts forms show and the duplicate category message. What the rules allow is unchanged. Review notes under "View details" are reworded too. The forms' field tables are public, and a test holds them to the rules' words and keeps old jargon out of Debts' messages. | Approved |
| 2026-10-31 | `OverviewCard`'s trailing control and corner menu center on each other; they aligned to the top, so a link sat 4 px above the menu's center. | Done |
| 2026-10-31 | The remaining rule messages are reworded along with the screens that show them, with me approving the wording there. The roadmap (since retired; see §7's Rule messages) listed them by section. | Approved |
| 2026-10-31 | Money's Cards and Planning forms are approved on the real build, with Add a card, statements, installment plans, budgets, goals and recurring items on the compact scale. | Approved |
| 2026-10-31 | My review of Cards: a link inside a row that ends in its own chevron drops its chevron (`CardLink(chevron: false)`). | Approved |
| 2026-10-31 | My review of Cards: a row's details stay whole (`detailLine`), so a line breaks between them and never inside one. "In N days" shows only for what's within 7 days or overdue, so later rows stay on one line. | Approved |
| 2026-10-31 | Reports: a figure a filter can't work out says which filter it needs ("All accounts only", "All categories only") and never reads ₱0.00. A card in the same position names the filter instead of "Not available yet", which would suggest it's still loading. | Approved |
| 2026-10-31 | Reports: This month runs to today against the same days of last month, as on the Overview. Other periods compare with the same number of days just before. A chart draws by day up to 62 days and by month past that. Nothing in either period shows no change line, not "New". | Approved |
| 2026-10-31 | Cash forecast: a page of cards, with the chart full width, What to count beside What if, then What's included beside What's left out. Card payments are one radio group per card, so the forecast's two refusals can't happen. The forecast's messages and left-out notes are reworded in this step, because this page shows them. | Done |
| 2026-10-31 | My review of Reports: a list of figures stays at the top of its card and closes with `ListEnd`, as every list does, so a taller card's extra space reads as the end. `centered` stays for charts. | Approved |
| 2026-10-31 | My review of Reports: the category legend's amounts share one measured width, so the shares line up whatever each amount's length. Applies on the Overview too. | Approved |
| 2026-10-31 | My review of Planning: in a taller card, the budget gauge centers in the space under the header and the list keeps to the top. `OverviewCard(fill: true)` hands its child the height left. | Approved |
| 2026-10-31 | Import: the review is a page and the tab only reports. One button runs every group of rows, with Stop, and the draft goes when it ends. | Approved |
| 2026-10-31 | Import: an import keeps its file's name as its title. The field was already free text, and the server treats it as one. Older imports read "Cash activity file". | Done |
| 2026-10-31 | Import: the below-zero consent shows before the choices are confirmed, worked out group by group as the rule checks them, because it can't be added afterwards. | Done |
| 2026-10-31 | Files: a tab of tiles, a list and what needs attention. Check files reads each file on request; whether a file is on this device is looked up on opening. Attach a file is a page. | Approved |
| 2026-10-31 | The remaining Money rule messages are reworded as approved in the plan. `Enter $key` and `$key must be` now name their field, so they land on it. | Approved |
| 2026-10-31 | A zero-limit budget reads "Zero-limit budget" everywhere and isn't counted as within or over a limit. Display only: the rule's `over` figure is unchanged. | Approved |
| 2026-10-31 | "Not virus-scanned" shows on a file's page and not again in its preview window. | Approved |
| 2026-10-31 | My review of Files: image previews zoom and fill most of the window on Windows, and a file can be opened in another app. | Approved |
| 2026-10-31 | Opening a file in another app needs a plain copy outside the encrypted store, which ARCHITECTURE asks to protect. I asked for it, and Save a copy already writes one. Each copy goes in a private temporary folder and is removed after 10 minutes, or at the next start. Its extension comes from the checked file type, so a stored name never decides what runs. | Approved |
| 2026-10-31 | Android opens that copy through a small platform channel and `FileProvider`, limited to the one folder and read-only, rather than a new package. | Done |
| 2026-10-31 | My review of Cards: a list cut short closes with a link to the whole list (`ListEnd(onPressed:)`), on every card that has one: Due next and Coming up open a page, Debts' Due next opens Schedule, Recent activity opens Activity. A list that shows everything keeps "That's everything", which Recent activity used to say even when it showed only the newest rows. | Approved |
| 2026-10-31 | Shared Expenses: the group is the page's title and opens a switcher with each group's standing. No third tab layer. | Approved |
| 2026-10-31 | Bills: tiles, then Bills 8 beside Needs your attention 4, then Shared over time 7 beside Who paid, whose part 5. Payments: tiles, then Waiting to be confirmed 7 beside Between you and others 5, then every payment. | Approved |
| 2026-10-31 | Shareable lists: a group's bills, a group's payments and one bill's split. Between you and one person moves to the balances work, because it's the pair breakdown Balances needs anyway. | Approved |
| 2026-10-31 | Add shared expense asks Who paid and Who's in, with one payer by default. The command is unchanged. Log a payment starts from what's owed: All of it, Part of it, Choose bills. | Approved |
| 2026-10-31 | The private forms stay on `_SharedForm` until the balances work, with their rule messages. This step only shows them where they apply. | Approved |
| 2026-10-31 | "You owe" has no color role of its own. It stays `text`, with the words and an arrow. | Approved |
| 2026-10-31 | The demo's Bills and Payments use a new sample built with the real rules; its five later tabs keep their old fixture until then. | Approved |
| 2026-10-31 | Shared rule messages reworded as approved, with `shared_store.dart`'s identity message. Server reasons change on screen only. | Approved |
| 2026-10-31 | Correct starts from the bill's own split method, and from its date. Both used to be reset by the form. This is the one command value that changes. | Approved |
| 2026-10-31 | A shared draft can be discarded. A group the user left shows "Not available yet" for totals. `shared-purchase:` rows are left out of Money's Saved drafts, and `shared_attention.dart` is deleted. | Approved |
| 2026-10-31 | The old demo bill page (`SharedBillDetail`) is gone: Bills' rows open the new page on both builds. | Done |
| 2026-10-31 | Choose bills sends the sum of its bills as the amount, so there's no separate Amount field. The old form could send more than the bills held; Part of it covers that, with the same consent. | Done |
| 2026-10-31 | "Confirmed by the owner" is the pill for a payment the owner recorded for someone who isn't registered, and the payment's page says they didn't sign in. | Done |
| 2026-10-31 | My request: with two or more active groups and no default, Shared Expenses opens on Choose a group instead of a group the app picked. An only active group opens by itself; archived and left groups don't count. A choice lasts until the app closes. Links that already know the group skip it, and a sidebar tab picked first opens after the group is chosen. | Approved |
| 2026-10-31 | A default group, set from the chooser or the Group page, saved per profile on the device with the profile's settings. It falls back to the chooser if it's archived or left. Profile and settings lists it too. | Approved |
| 2026-10-31 | The Your groups page is replaced by the chooser. The breadcrumb reads Shared Expenses › Group › Tab with several groups, and its first segment goes back to choosing. | Done |
| 2026-10-31 | My review of the bill form: with several payers, a person's part alone read as what they owe. Who's in now shows what the bill leaves each person with (paid minus part, as `billPositions` does), with the part and what they paid beneath it. | Approved |
| 2026-10-31 | I left the open Shared Expenses calls to the recommendation: Correct keeps the bill's date; `SharedBillDetail` stays removed; Choose bills sends the sum of its bills; and on Bills, Who paid, whose part sits under Needs your attention so a long list has no empty space beside it. | Approved |
| 2026-10-31 | Shared Expenses: the Private review tab is My Records and the Lifecycle tab is Manage Group. Visible labels only. | Approved |
| 2026-10-31 | Balances: tiles, then Who owes whom 7 beside Where everyone stands 5, then Suggested payments 7 beside What these balances count 5. | Approved |
| 2026-10-31 | Suggestions: Log payment only on a row within what the sender owes directly. Past that, the row says everyone involved needs to agree first, and has no link. | Approved |
| 2026-10-31 | The pair and person pages and Who owes whom have shareable lists. A running net needs every row, so they have no period control. My Records never has one. | Approved |
| 2026-10-31 | The server's stored "Deleted participant" reads "Deleted account" on screen. | Approved |
| 2026-10-31 | My Records: tiles, then Needs a look 7 beside This group and me 5, then every item with filters. The group's figure and the user's records' figure sit side by side, with no difference: no rule defines one, and they differ for as long as something isn't in Money. | Approved |
| 2026-10-31 | The private forms are one compact page with one Review. Picking a saved purchase fills and locks its amount, date and account, because the rules insist on them. Count it and Take it out fix the amount from the user's own record. The command is unchanged. | Done |
| 2026-10-31 | `shared_private_domain.dart`'s 21 messages and 2 review notes are reworded as approved. What the rules allow is unchanged. | Approved |
| 2026-10-31 | Stored titles such as "Shared clear · Household" read "Counted in group balance · Household" on screen in Money. Stored values don't change. | Approved |
| 2026-10-31 | My review: Balances and My Records look good, including the private form's new structure, shown as a sample. | Approved |
| 2026-10-31 | People: Everyone in this group 8 beside What each can do 4, then Invitations and Waiting or refused. Remove and Make owner are on a person's page and on Manage Group. Invitations and Revoke are on People. | Approved |
| 2026-10-31 | Manage Group lists only what the server allows now, each with what it does. Confirmations say what changes and what stays. The owner can't leave, and the tab says why. | Done |
| 2026-10-31 | Invitations list those sent in the last seven days and not revoked on this device. A used one can still be refused, because the server doesn't report it. | Approved |
| 2026-10-31 | History is full width, so a long list has nothing empty beside it. Copy group history is off while amounts are hidden, because the copy holds them. | Done |
| 2026-10-31 | Saved work shows on its own tab. People and group changes left Bills' Needs your attention. | Approved |
| 2026-10-31 | `_SharedForm`, `NativeSharedScreen`, `group_lifecycle.dart` and the frame's old demo tab bodies are retired. The demo controller's group actions wait for the consistency pass. | Approved |
| 2026-11-02 | Consistency pass, my picks: stages in the order retire, tokens, glossary, sweep. Retire the old demo screens, the dead preview code, `FloatingActionMenu` with the gallery's navigation study, and the demo controller's group actions. One app-level sweep test with a tap-action check, and every confirmed hit fixed. The Review step's parts move to the kit on the nearest tokens. The Review and saved-state wording, the review notice's one sentence and the bell's single waiting row as proposed. The rules' own notes leave View details. The calculator's backspace becomes an icon. Career's salary fields keep no calculator. Rule messages are reworded only where a person can reach them, after approval. | Approved |
| 2026-11-02 | Consistency pass, step 1, retires the old demo screens (Credit, CardEvidence, CardLibrary, Planning, its forecast chart, Reports, Files, Import, `ProfileExperience`, `TransactionDetail` and `prototype_form.dart`), the dead preview code (`activity_view.dart`, `DestinationPreview`, `SourcePreviewPage`, `SourceLink`, `UpcomingView` and the shell's unreachable upcoming branch), `FloatingActionMenu`, `navigation.dart`, the gallery's Navigation studies section and the now unused `IconTile`, `FinancialLine`, `ValueBlock` and `ExactBar`. Their tests go with them: the d4 Planning, Profile and Supporting journeys, `d4_layout_test`, `floating_actions_test` (its editorial test moved to `widget_test`), `refinement_test` and its driver. The d4 Life journey stays, because it tests the real Life screen. | Done |
| 2026-11-02 | Consistency pass, step 2: the Review step's parts and `FormExitGuard` move to `kit/review.dart` on the nearest tokens, `form_presentation.dart` goes, and `workspace.dart` keeps only `WorkspacePanel`, `WorkspaceForm` and `WorkspaceSteps` for the demo editor. The status box gets `InlineNotice`'s high-contrast border. The calculator's backspace key shows the bundled backspace icon instead of "⌫", which Geist lacks. Rendered before and after with Geist. | Done |
| 2026-11-02 | Consistency pass, step 3: the glossary rows above are applied. The Review step, the saved state, the exit dialog and the connected Review notice use plain words. Debts', Cards' and Planning's saved titles are the record in the past tense (`savedTitles`). View details holds the change id and version, not the rules' notes. Review groups keep a group gap above their heading. The bell's waiting row counts group changes. "Profile › Connection" never breaks across lines. The four rule messages checked (import staging, the shared card contract, the daylight-saving choice, the upload connector) can't reach a person, so they stay. | Done |
| 2026-11-02 | Consistency pass, step 4: `test/consistency_sweep_test.dart` answers the sweep's five-second question: the shell and every first tab, and Profile and settings, on both platforms, at Android 320, 360 and 412 and Windows 720, 1200 and 1440, at 100% and 200%, in light, dark and both high-contrast themes, plus the source checks. It found 23 controls a screen reader could hear but not press (tabs, segmented controls, card links, quick actions, table rows, the calendar's days, the rail and more); each now passes its callback as `onTap` with `container: true`. The renders found Money's narrow account rows breaking inside a detail ("This month −" / "₱3,444.50"); they use `detailLine` now, which keeps a sign on its amount. | Done |
| 2026-11-02 | My review of the consistency pass: on Android the date sat too far under the sync pill: the status row's spare height, the page's top 16 and the date row's own height added up. The destinations now start `Space.xs` below the status row, as pages do; Windows keeps the page top. | Done |
| 2026-11-02 | The final review audits the redesign against its own five-second question: can a new user trust and use every screen without help? It found 8 real-use breaches and 0 demo-only ones, and fixes only those, in stages A, B1 to B4 and C. | Approved |
| 2026-11-02 | Final review, step A: Debts' "Sync needs review" notice gets Review, which opens Profile › Connection, as Overview, Money and Shared do. | Approved |
| 2026-11-02 | Final review, step A: the demo controller's group actions stay. Removing them would edit the real `LocalFinancialController`, and they're demo-only. Closed as demo debt. | Approved |
| 2026-11-02 | Final review, step A: the redesign's open items that need logic outside the UI stay deferred. They're recorded in PRODUCT_AND_FEATURES §22 as known limits, so they outlive the untracked handoff. | Approved |
| 2026-11-02 | Final review, step B1: zero then and zero now reads "– 0.0%", not "New" (`changeBasisPoints`), on every `ChangeLine`. With amounts hidden, At a glance drops each sentence's amount. Money's Due this week shows what's due this week, the Overview's figure, and counts overdue in its caption only. Debts' Next payment reads "None" when nothing is scheduled. | Approved |
| 2026-11-02 | Final review, step B2: the Overview's Recent activity and Largest expenses close with `ListEnd`, saying how many more Activity holds (the demo counts as Money does, so the two agree). A debt's status pill sits at the end of its name's line in Debts' Your debts and the Overview's Debt payoff (`DebtProgressCard.titleLine`), dropping under the name only when both don't fit. This replaces the Overview's and Debts' pill under the name, under the standing rule that a pill never sits under a row's text. | Approved |
| 2026-11-03 | Final review, step B3: during an unfinished download, Life's Calendar header drops its pill and its "N things this week", because those counts include money dues the download leaves out and the tiles under them read "Not available yet". Tasks, Learning, Books and Career keep theirs; their counts hold no money. | Approved |
| 2026-11-03 | Final review, step B4: `FormExitGuard` asks through the kit's confirmation instead of a stock `AlertDialog`: Keep editing plus Keep draft & close, or a destructive Discard changes with focus on Keep editing. Discard draft leaves the exit dialog in Money, Life and Shared's bill and payment forms (`discardDraft` is gone); drafts are discarded from Saved drafts. | Approved |
| 2026-11-03 | Final review, step C: this document matches the code again (chart and Overview file names, `BudgetProgress`, Windows button height, tabs everywhere). §9, the temporary roadmap, is retired; its lasting rules on rule messages are §7's Rule messages, and the decision log is §9. Lines that described work still to come now describe what's done. The intro, the Scope paragraph and CLAUDE.md's redesign block change only when I call the redesign finished. | Approved |
| 2026-11-03 | Final review, after step C (my go-ahead on both recommendations): chart axis labels follow §1 at 200% (kept inside the plot, thinned from the last when they don't fit, a band as tall as the labels). At 100% only the edge labels move, inside the plot. `p3_widgets_test`'s invitation is now sent on the day the test runs; it had a fixed date that expired after seven days. | Approved |
| 2026-11-03 | I called the UI redesign finished. This document stays the design system for every later change, including the coming feature update: new and changed screens build to the Section screen standard, follow §1 to §7 and record their decisions here. CLAUDE.md's redesign block became its permanent UI rules; the intro and Scope here no longer describe a redesign in progress. | Approved |
| 2026-11-02 | The demo controller's group actions stay for now: `LocalFinancialController`'s constructor resets the base controller and clears its group state, so removing that state changes the real controller. | Needs approval |
| 2026-11-02 | My review: Android parity looks good on the emulator, which finishes it. | Approved |
| 2026-11-02 | Android parity, my picks: phones use the dock's names in the app bar, and the title drops under the actions only when it doesn't fit (a wrapped title broke inside a word at 200%); Go to's page groups its entries in cards; one step. | Approved |
| 2026-11-02 | While the first download isn't finished, Log expense, Log income, Log a transfer, Add shared expense and Log a payment between members aren't offered anywhere, because they opened a demo page in the real build. Debt, card and Life actions stay. UI only. | Approved |
| 2026-11-02 | The sync status gets an icon per state, and "First download not finished" the warning tone, on both platforms. The demo's pill says its state in the real labels. | Approved |
| 2026-11-02 | The bell adds "Sync needs you to sign in" when signed out, opening Connection, read from the existing label. | Approved |
| 2026-11-02 | Screen readers can press the profile button, the sync status, the Windows clock and the Overview's date and dues pill; each had a button label with no tap action. The eye is a toggle on Android too. | Approved |
| 2026-11-02 | Found while building 15b: Go to listed "Log a debt payment" twice (Money's and Debts' keys share the label), and Enter could open the previous keystroke's match. Go to keeps one entry per label and matches what's submitted. | Done |
| 2026-11-02 | Windows below 600 keeps its menu button for Go to and New in the shared header; it gets no search button. | Done |
| 2026-11-02 | Onboarding's frame is "Where your records live": a live map of This device, Salapiya's service, Google and a backup file, beside the choices on Windows and slim above them on Android. It replaces the side panel and its slogans. A lit place on a solid line holds records; a quiet one on a dashed line doesn't, and every place says so in words. | Approved |
| 2026-11-02 | My review of the sample: no empty space. The choices sit tight at the top of their card with "Your profile and your privacy" under them (`SideStack`), the map fills its card, each box is as tall as its text, and the words under it are one line. Screen readers hear the full sentence. | Approved |
| 2026-11-02 | Welcome is three rows with a "Best if" line, and shows only what the rules allow: a read-only look at the saved stage and the profile's folder turns Start on this device off, with why, when an earlier profile's files are still there. It never holds the key. | Approved |
| 2026-11-02 | The startup failure screen says What happened, What's safe and What you can do, and offers only Try again. Restoring there is refused by the rules, and could overwrite the only key if the OS credential comes back. The words no longer promise it. An exception's own text never shows, because it could quote a key. | Approved |
| 2026-11-02 | A failed Create carries on with `reopen`, with its name and theme fixed, because creating again would be refused by the check the first try set. | Done |
| 2026-11-02 | `local_profiles.dart`'s startup, create, retrieve, restore and removal messages, and `local_store.dart`'s three that said to restore, are reworded as approved. Removal's were left by Profile and settings; they show on the failure screen too. | Approved |
| 2026-11-02 | My review: onboarding's second step and the greeting look good, which finishes onboarding. | Approved |
| 2026-11-02 | My review: onboarding's first step looks good. | Approved |
| 2026-11-02 | The Google step is one page by state, with the Connection tab's disclosure and a tailored title. The disclosure says whether a profile was found, or names the one it creates, and keeps every fact. | Approved |
| 2026-11-02 | Restore asks for the file, then the secret, so a wrong secret keeps the file. It reviews what comes back and what doesn't, confirms in a dialog, and ends on a short finished page. A connected backup's Google email shows on those pages. | Approved |
| 2026-11-02 | Restore's first step has What comes back under the form, and its finished page drops the map, because each left a large empty space. Review's buttons sit inside the card. | Done |
| 2026-11-02 | First-run preview opens the real pages with Show a state. `showUpcoming`, `FirstRunPage`, `LocalRecoveryView`, `LocalRecoveryBody`, `ConnectionBody` and `ConnectionPage`'s no-profile branch are retired. `UpcomingView` and `ProfileExperience` stay. | Approved |
| 2026-11-02 | A first run or restore that stopped part-way leaves only Start on this device on Welcome, which carries on, because Google and Restore would be refused. | Done |
| 2026-11-02 | The sign-in messages and `bounded_file_read.dart`'s three are reworded as approved. Messages that assume a profile read differently on these screens only (`noProfileErrors`). | Approved |
| 2026-11-02 | My request: a greeting before Welcome, with the logo and a button. Get started leads on. Welcome becomes "Set up Salapiya", and the greeting takes "It never moves money" and the app's introduction. | Approved |
| 2026-11-02 | My review: the first greeting was too plain and compact. It's now a live app preview: the words on the left and a Sample of the real cards on the right, which is the one accent. Phones get a shorter sample with the button pinned at the bottom. | Approved |
| 2026-11-02 | My review of the greeting: the sample's tiles have the real tiles' change line, so amounts start level with their sparklines. On Android it stays simple: no sample, one screen, and a `headlineSmall` headline. | Approved |
| 2026-11-02 | My request: Windows opens maximized, not full screen, so the taskbar stays. The runner shows the window with `SW_SHOWMAXIMIZED`. The app doesn't remember a window size, so this is every launch; Restore Down goes to the size the window was created with. | Approved |
| 2026-11-02 | The greeting steps aside when work is in progress, and after a removal in the same session, because Welcome then has something to say. | Done |
| 2026-11-02 | My review: setup's Theme shows as it's picked, and leaving puts it back. Only a new profile keeps it. | Done |
| 2026-11-02 | Android keeps the browser for Google sign-in for now. The system account sheet changes the auth flow, so it waits for its own step (PRODUCT_AND_FEATURES §22). | Approved |
| 2026-11-02 | My review: Connection, Devices and Backup look good, including Save a backup's new structure, which finishes Profile and settings. | Approved |
| 2026-11-02 | My review: Profile and Help look good. | Approved |
| 2026-11-02 | Connection is Sync 8 beside Waiting and to check 4, Needs review, then Sync on this device 6 beside What's shared 6. Devices is Signed-in devices 8 beside Lost a device? 4, then Remove or delete. Backup & recovery is Your backups 8 beside How to get it back 4, then What's in a backup. | Approved |
| 2026-11-02 | One row in `life_device` notes the last backup's date and counts, so the tab can say when it was and whether anything changed. No migration or sync, and it isn't in a backup. "Changed since" has no day limit. | Approved |
| 2026-11-02 | The recovery secret is masked until Show, masks again when the app leaves the foreground, takes no keyboard learning and goes with the page. Screens aren't blocked from capture. | Approved |
| 2026-11-02 | Connection shows `binding['last_sync']` as Last synced. Sign out has a confirmation with the waiting count; Pause doesn't. Delete account has a fresh sign-in before its typed phrase. A backup during an unfinished download says it's partial. | Approved |
| 2026-11-02 | Group refusals show on Connection only, as a count and a link. The bell, the pill and `needsReview` don't change, so a refusal nothing can clear doesn't keep the bell on. | Approved |
| 2026-11-02 | The demo's tabs come from a sample, with a demo-only Show a state menu. | Approved |
| 2026-11-02 | `connected_runtime.dart`, `connected_store.dart`, `local_store.dart`, Life's 7 and the status labels are reworded as approved. `isSyncBlock` reads the new start. Of `local_profiles.dart`, only what Check a backup reaches. | Approved |
| 2026-11-02 | Don't connect signs out of Google, because Cancel connection did nothing once signed in. Keep this profile does both. Existing actions, in order. | Done |
| 2026-11-02 | A connected profile that can't reach the service in this build offers nothing, because Sync now would be refused. | Done |
| 2026-11-02 | `lifecycle_view.dart` is gone. `LocalRecoveryBody` and `ConnectionBody` keep only the welcome screen's parts, for onboarding. | Done |
| 2026-11-02 | Profile and settings: Profile is This profile 8 beside At a glance 4, Appearance 6 beside Hide amounts 6, then Defaults and more settings. Help is search, then topics at 6, then About Salapiya. Two stages. | Approved |
| 2026-11-02 | The default group lists only with two or more active groups, because with fewer Shared Expenses never asks. This narrows the plan's one. | Done |
| 2026-11-02 | The frame has no status pill, because At a glance and Connection say it. A link to another tab moves the open page there, not a second copy. | Done |
| 2026-11-02 | Decorative effects leaves the real Profile tab: no redesigned screen reads it. The saved value stays and the demo keeps the switch. | Approved |
| 2026-11-02 | A profile's name isn't synced, so renaming a connected profile says it changes this device only. | Approved |
| 2026-11-02 | Life preferences and Reminders are links on Profile. `ReminderCenter` stays as `openLifeReminders`' fallback. | Approved |
| 2026-11-02 | My review: Documents looks good, which finishes Life's second half. | Approved |
| 2026-11-02 | My review: Career looks good. | Approved |
| 2026-11-02 | A finished task with no due date says finished tasks don't remind you, not to add a date. | Approved |
| 2026-11-02 | The tests tied to a date now work out what they expect, and were run pinned to the 1st, month end and year end. | Approved |
| 2026-11-02 | On the application page, Documents takes the full width under Where it stands, Steps and About, because a filled Documents card left a large empty space under Steps. | Done |
| 2026-11-02 | Career documents: Remove from this device, Preview and Open in another app, as in Money's Files. Preview is on tap only. Opening elsewhere uses the same private temporary copy, removed after 10 minutes. | Approved |
| 2026-11-02 | Attach asks before writing anything. A half-attached file whose application changed is read back and linked afresh, so nothing is chosen again. This goes further than the plan's Choose the file again. | Done |
| 2026-11-02 | `LifeForm`, `lifeReviewForm`, `lifeAction`, `LifeHistory`, `LifePages` and `LifeHeader.alwaysActions` are retired, with `life_form.dart`, `life_history.dart` and `life_pages.dart`. | Approved |
| 2026-11-01 | A Follow-up step past its date is Overdue everywhere, like an application's follow-up date, so Career and the Calendar agree. This narrows the earlier Life rule that events only go by, for this one kind. | Approved |
| 2026-11-01 | Career's stage and outcome change through short separate forms, not one long Edit. A Career step has its own page. | Approved |
| 2026-11-01 | With Hide amounts on, Edit locks a salary already held, reading Amount hidden, and keeps it in the command. | Approved |
| 2026-11-01 | On the application page each side stacks two cards, because a long About left a large empty space beside a centered accent card. | Done |
| 2026-11-01 | My review: Learning and Books look good. | Approved |
| 2026-11-01 | Life: Learning is tiles, Now learning 7 beside What's next 5, then every item. Books is three tiles, Reading now 7 beside Up next 5, then every book. Three stages. | Approved |
| 2026-11-01 | A total is optional. Left blank it sends the rules' default of 1, and that item shows no bar and offers Mark as finished. This changes what a skipped field sends: the old form saved a made-up 12 or 240. | Approved |
| 2026-11-01 | Log progress shows an optional, blank Date finished at the total. Start reading changes the status only. Dates stay the user's. | Approved |
| 2026-11-01 | All 28 of Life's second-half rule messages are approved as proposed. Five are in with 13a, the rest with the stages that show them. | Approved |
| 2026-11-01 | Shareable lists for Learning, Books and applications, with no notes, contacts, salary, links or documents. | Approved |
| 2026-11-01 | Retiring with Life's second half: the old form, history and pages, the old tabs, and the demo controller's Learning, Books and application seeds. Learning's and Books' seeds went with 13a. | Approved |
| 2026-11-01 | The Finished tile has no tap: it would change a filter that may be off screen on a phone. Rows with no total offer Mark as finished in one tap, as the page does. | Done |
| 2026-11-01 | My review: People, History and Manage Group look good, which finishes Shared Expenses. | Approved |
| 2026-11-01 | My review: Calendar looks good, including Add event's new arrangement, shown as a sample. | Approved |
| 2026-11-01 | My review after commit: a pill under a row's text reads as an afterthought. In a narrow row a lone status pill sits at the end of the title's line; amounts stay under the text. This changes the rule from the Overview work for pills only. | Done |
| 2026-11-01 | My review after commit: on Android, a card's switch left a gap under the title, because its 48 target set the header's height. `OverviewCard` gains `toggle`, whose target lies over the card's padding, and a switch ends flush with the content. | Done |
| 2026-11-01 | My review: Reminders looks good with the compact switches. Life's first half is approved. | Approved |
| 2026-11-01 | My review of Reminders: the stock switches were too big beside the compact controls. `AppSwitch` is 20 tall on Windows and 24 on Android, with a 48 hit area on Android, matching the sidebar's small switch. | Done |
| 2026-11-01 | My review: Tasks looks good. | Approved |
| 2026-11-01 | Coming reminders shows eight rows, then links to every reminder, because 25 left a large gap under the side cards. This narrows the plan's 25 then Show more, which the whole list keeps. | Done |
| 2026-11-01 | A radio list's label sits level with its radio when it has no description. | Done |
| 2026-11-01 | The old demo reminder code retires: ReminderControls, ReminderCenter's demo body, `reminder_widgets.dart` and the demo controller's reminder fields. The demo's `agenda` stays, because the d4 tests use it. | Done |
| 2026-11-01 | Life: Reminders is a Life tab, after Tasks (built with Reminders). Calendar is tiles, the month beside the chosen day, then what's overdue and coming up. Tasks is tiles, Next up beside By priority, then every task. Three stages. | Approved |
| 2026-11-01 | An event that has gone by doesn't count as late: it reads Past. Tasks, due dates and money dues do count. This is narrower than ARCHITECTURE §12.1 for events, because few people mark an event done. | Approved |
| 2026-11-01 | Calendar's money rows include waiting work, so they match Debts. Notifications stay on accepted records, so a reminder can still go off for a due the Calendar no longer shows, and a notice says so. | Approved |
| 2026-11-01 | Money rows open their record, with no Log link on the Calendar. | Approved |
| 2026-11-01 | Reminders: Snooze only once a reminder has fired; minutes-before hidden on all-day items; a plain status beside the text in `device_reminders.dart`; Inherited reads Default on screen. Built with Reminders. | Approved |
| 2026-11-01 | Shareable lists for a week or month, one day and the task list, with counts and no money total. | Approved |
| 2026-11-01 | `lifeAgendaItems` moved out of `agendaWindow` with the same results, and forms save through `LifeWriter`, so the demo replays real records and its forms work. Today counts by `civilToday()`. Life counts in the bell's waiting and review rows (built with Tasks). | Approved |
| 2026-11-01 | Life's first-half 18 rule messages are reworded as approved, with Life's stored reasons changed on screen only. | Approved |
| 2026-11-01 | Old Life demo code retires with Reminders. The demo controller's Learning, Books and Career data stays for Life's second half. | Approved |
| 2026-11-07 | 0.8, Sections and Settings (R8): Shared Expenses is called Groups everywhere on screen, the dock included. "Profile and settings" is one page called Settings, with Profile, Notifications, Connection, Devices, Backup & recovery and Help. Life's Reminders tab moved to Settings › Notifications, and Calendar can be hidden. Only words, places and tabs changed; class, field, table and route names didn't. | Done |
| 2026-11-07 | Settings › Profile keeps its grid: This profile (8) beside At a glance (4), Appearance and Hide amounts at 6 each, Defaults (12). Defaults' Reminders row became Notifications and moves the page to that tab. I picked this from three layouts. | Approved |
| 2026-11-07 | Settings › Notifications keeps the Reminders tab's grid: This device (12, accent); Coming reminders (8) beside Quiet hours over What may show (4); By type and What happened at 6. Android's order is unchanged. Picked from two layouts. | Approved |
| 2026-11-07 | The Windows profile card menu is Profile, Connection, Devices, Backup & recovery, as the 0.8 design had it. Notifications is reached from the footer's Settings, Go to and Life's Reminders items. Picked from two layouts. | Approved |
| 2026-11-07 | The three rule messages that named Shared Expenses (a shared purchase's refund, card credit to apply, a linked record) now say Groups. Only the words changed. | Approved |
| 2026-11-07 | A hidden Calendar: links that name it don't show (the clock's "Open Life › Calendar", the Overview calendar sheet's button); other links to Life land on its first shown tab. Life always keeps one tab. Calendar's switch lives in `life:view` with the others, so a 0.8 backup with Calendar hidden won't restore on 0.7. | Approved |
| 2026-11-07 | After reviewing Sections and Settings I split the page in two, because one page with every door made Profile and Settings the same place. **Profile** (the profile card's menu): Profile, Connection, Devices, Backup & recovery. **Settings** (the footer's Settings and Help): General, Notifications, Help. The Notifications row in Defaults went, since it's now a sibling tab. Opening one page closes the other. This supersedes the single-page rows above and the 3.11 design in the 0.8 plan. | Approved |
| 2026-11-07 | Profile tab: This profile (8) beside At a glance (4), nothing else. Settings › General: Appearance (8) beside Hide amounts over Defaults (4). Android and Windows below 600: the profile button opens a sheet with the name and sync state, Profile's four rows, a divider, Settings and Help. Each picked from two layouts. | Approved |
| 2026-11-07 | The bell became a notification panel, pulled forward from the Notifications milestone: "Notifications" with a settings button, Needs you (with where each is handled) and Coming up (overdue and the next three days, at most six, See all), round tinted icons, and "You're all caught up" when empty. The Notifications milestone keeps What may show, toast buttons and the newer sources. Picked from three layouts. | Approved |
| 2026-11-07 | Grouped create actions (0.8 Quick actions, landscape and swiping): the + sheet has one scrolling list with eyebrow headings over Money's four groups, then a divider and Calculator last. The New menu has the same groups as sections, with headings and dividers. A section with one group has no heading. Each picked from three layouts. | Approved |
| 2026-11-07 | Money's + sheet and New menu follow the 0.8 plan's groups and drop Add shared expense and Add task, which Groups, Life and the Overview offer. The new rows use the forms' own labels, "Add account" and "Add a goal", not the plan's "Add an account" and "Add a savings goal". Add account, Import a file and Attach a file wait for the first download, as Money's own buttons do. | Approved |
| 2026-11-07 | Android landscape: the dock and the + share one row, the + after the dock, `Space.sm` apart, centred together. Portrait doesn't change. Picked from three layouts. | Approved |
| 2026-11-07 | `SwipeTabs`: the content follows the finger, a fling or a drag past a third slides the next tab in (160 ms), and at the first or last tab it gives up to 48 and springs back. With reduced motion the tab just changes. Profile and Settings swipe too. Picked from three layouts. | Approved |
| 2026-11-07 | After reviewing the swipe: a short or empty tab (Money › Cards with no cards) swiped only on its card. Now the whole section swipes, the empty space below the content included (`SwipeArea` around each section's scroll view and `SectionPage`). | Approved |
| 2026-11-07 | Backup & recovery moved from Profile to Settings, after General, Notifications and before Help: a backup is something I manage about the app's data, like the other settings. Profile is Profile, Connection, Devices. At a glance keeps its Backup row, and links between the two pages swap them. The Android sheet lists Backup & recovery under Settings. | Approved |
| 2026-11-07 | Lists to check (0.8 Lists): a refused list change shows on its own card (12) after Needs review, and Waiting and to check gains a Lists row. Money's Needs review and its caption don't change. Picked from three layouts. | Approved |
| 2026-11-07 | A list change to check: Why this needs a look (7, accent) with Keep theirs as the main button and Use mine beside it, next to What changed (5) with only the fields that differ, theirs then yours. Picked from three layouts. | Approved |
| 2026-11-07 | What's in a backup adds lists to In it and a Lists row after Groups. Check a backup and Restore's This backup show a Lists row after Life history on every backup, "Not in this backup" for an older one. Each picked from three layouts. | Approved |
| 2026-11-07 | The debug-only lists sync test is the last card on Profile › Connection, because the component gallery has no profile to write to. Picked from three places. | Approved |
| 2026-11-07 | Group admins (0.8): Manage Group gets an Admins card (12, last on Android) with the main admin, each admin and their pill; the main admin has Make someone an admin at its header and Remove on each admin, and a person's More menu has Make admin or Remove admin. Picked from three layouts. | Approved |
| 2026-11-07 | Renaming: "Rename this group" is a row in Manage Group's What you can do, and Rename is in an unregistered person's More menu; both open a short modal with the name filled in. Picked from three layouts. | Approved |
| 2026-11-07 | Confirm for them: the same modal as Confirm, with Applied to, a required Note, the tick and a line about the notice. Picked from three layouts. | Approved |
| 2026-11-07 | Confirmed-for labels: a short pill ("Confirmed for them", "Confirmed for you") with its own icon, and the full label on the row's second line and as the payment page's Confirmed by fact. I wrote the last label "Confirmed by the recipient", to read like the others. Picked from three layouts. | Approved |
| 2026-11-07 | The recipient's notice: on the payment page above its cards, with Confirm it myself (main) and That's not right; on Payments a Confirmed for you card in Waiting to be confirmed's place, which joins it under its own heading when both have rows. The bell row opens the payment and stays until it's opened or answered. Picked from three layouts. | Approved |
| 2026-11-07 | "Owner" reads "Main admin" everywhere on screen, and "Added by the owner" reads "Added by an admin". A payment the demo marks manual although its recipient is registered (Lola Ines to Amihan) reads as an ordinary confirmation, because the server only marks a confirmation manual for someone who isn't registered. | Approved |
| 2026-11-15 | Google sign-in on Android (0.8): Google's account list opens over the app, as the Sign in with Google dialog (not the bottom sheet, which fails with no Google account on the phone and stops showing after a few dismissals). This replaces the 2026-11-02 row that kept Android in the browser. Picked from two. | Approved |
| 2026-11-15 | Onboarding's Google page on Android: the steps stay, step 1 reads "Choose your Google account. The list opens here, in Salapiya.", and Google's button is busy while the list is open. No Waiting card behind the list. Windows keeps its words. Picked from three layouts. | Approved |
| 2026-11-15 | Connection and Devices on Android: the state stays and the Google button is busy while the list is open; Delete's row reads "Choose your Google account". Waiting for Google is only for the browser. Picked from three layouts. | Approved |
| 2026-11-15 | When Google's account list can't open, the browser opens by itself and a neutral notice says why, under Waiting for Google's sentence: "Google's account list isn't available on this device, so sign-in opened in your browser." Picked from three layouts. | Approved |
| 2026-11-15 | On onboarding's Google page, Sign in with Google is centered on its own row, same official artwork at 180 × 40, with its spinner under it (`stacked`). I asked for it to fill the width; the artwork can't be stretched, so I picked centered over a larger copy or a drawn full-width button. Connection is unchanged. Picked from three layouts. | Approved |
| 2026-11-15 | Budget form (0.8): Repeats is a picker after Limit; choosing a pattern swaps Last day for that pattern’s fields and Ends, with a "First period" line under them. Picked from three layouts (a When group with a segment; a switch after the dates). | Approved |
| 2026-11-15 | Repeating budget’s page: Current period (8) beside About (4), Past periods as a full-width table, then Spending in this period; Android stacks Current period, Past periods, Spending, About. Picked from three layouts (Past periods beside the period; tabs on the page). | Approved |
| 2026-11-15 | Make it repeat, Stop repeating and Change only this period live in the budget page’s ⋯ menu, and Edit asks "Starting when?". Picked from three layouts (links on the period card; a Repeats card). | Approved |
| 2026-11-15 | Planning’s Budgets card: a repeating budget’s row has a Repeats pill and its period and pattern as a caption. Picked from three layouts (the period at the row’s end; Repeating and One-off groups). | Approved |
| 2026-11-15 | Overview’s Budgets card: each row’s own period under it and a Repeats pill; the gauge only when periods and basis match. Picked from three layouts (the period at the row’s end; rows grouped by period). | Approved |
| 2026-11-15 | Edit details form: only the label fields, an optional Why, a help line, and was → now on Review. Picked from three layouts (a "Stays as it is" group; "Was" under each field). | Approved |
| 2026-11-15 | Edit or Edit details is the first row of every ⋯ menu, then a divider, the record’s own actions, a divider, View record. The budget page’s Edit budget button moved into ⋯. Each category row has its own ⋯. Picked from three layouts (a button on Windows; the last group). | Approved |
| 2026-11-15 | Label changes are rows in the record’s Edit history list ("Details changed", date, was → now, reason), with no amount. Categories get a small Edit history page; accounts show theirs on the opening balance record. Picked from three layouts (a card of its own; one row per label). | Approved |
| 2026-11-15 | After a rename, the old name stays taken by the record that first had it (cards, accounts, categories). Picked over freeing old names, which needed the unique indexes dropped. The message is the usual "You already have a … with this name." | Approved |
| 2026-11-15 | Repeating budgets, one period’s limit and details changes save offline on a connected profile and sync later; a clash is refused by the service and waits under Needs review. One-off budgets stay as they were. Picked over needing a fresh sync. | Approved |
| 2026-11-15 | Frontend audit (0.8 plan, milestones 7, 8, 11 and 13; the audit is `docs-frontend-audit.md`, a local, untracked file). The six rows below are approved and not built: each section of §2 changes when its milestone builds it. | Approved |
| 2026-11-15 | Android has no Overview. Its dock reads Money · Debts · Groups · Life · History, the app opens on Money, and Back from any section lands there. Money's first screen carries Getting started, a You owe line and a Needs you line that opens the bell's list. Windows keeps the Overview and opens on it. Picked from four (a short Overview; Summary only; opening on the section used last). Rule R11; built in History and the Android dock. | Approved |
| 2026-11-15 | History is a section on both platforms (the last dock slot on Android, a sidebar row on Windows): one list by day, a small part label on every row (Money, Debts, Groups, Life), chips that filter to one part with the heading saying which, search on top, and a By part layout in the corner menu. Each Recent card closes with "See all in History". Section histories open it filtered; Edit history stays on each record's page; a group's History tab stays. Picked from three layouts (By part first; tabs inside History). | Approved |
| 2026-11-15 | What to show: a tab or tool shows when I chose it (a question after the name at setup, and Settings › General) or when it holds something; nothing with records is hidden. On a phone a section shows four tabs, then More, and the tab row stays pinned under the app bar. Picked over a simple mode and over only reordering. Built in First steps. | Approved |
| 2026-11-15 | Getting started: while a profile has no account, the screen the app opens on shows one card of three steps (say where your money is, log something you spent, add what you owe) in place of its tiles and cards. No ₱0.00 tiles before the first account, and no change line or sparkline with nothing to compare. Logging with no account opens Add account first. Built in First steps. | Approved |
| 2026-11-15 | A phone's section screen is written from its own question, not from the Windows grid: the one accent, then the list the tab is named for, then folded Details and Charts; rows are two lines. This replaces §2's "Android order" lines as each section is rebuilt; the layouts are picked per screen then. Built in Phone-first sections. | Approved |
| 2026-11-15 | The Windows Overview grows: Summary gains a fourth row (Today, Groups, At home) and the Overview gains Life and Groups tabs, each card only for something I chose in What to show, and nothing new above Due and overdue. This replaces "no new Overview tab" on Windows. Built in A fuller Overview on Windows. | Approved |
| 2026-11-16 | First steps (0.8), built. The eleven rows below are what I picked from the layouts on 16 November 2026. §2's Overview dashboard, App shell, Onboarding, Life preferences and Profile and settings, §5's Tabs and Empty states, and §7 say how each is built. | Approved |
| 2026-11-16 | Getting started card: the next step leads. Only the next step has its line and button; on Windows the card is 8 beside What you chose at 4; Dismiss is in the corner menu. Picked from three layouts. | Approved |
| 2026-11-16 | The question is a checklist on its own step after the name, with Create profile on it; on Windows the list is 7 beside What you'll see at 5. Picked from three layouts. | Approved |
| 2026-11-16 | What to show is one full-width card on Settings › General, Money beside Life, a switch per tab, a tab with records locked on and reading "In use". Life's tab switches moved there from Life preferences. Picked from three layouts. | Approved |
| 2026-11-16 | More: three tabs then More with a chevron; the fourth tab takes the open tab's name; swiping walks every shown tab and stops at the last. Picked from three. | Approved |
| 2026-11-16 | Welcome: Start is the one button; "I've used Salapiya before" opens in place; a phone folds the map and the facts under "Where are my records kept?", on Welcome and on Create profile. Picked from three layouts. | Approved |
| 2026-11-16 | Debts with no debts and Life with nothing in it are one card with one action, as Money has, under the header and tabs. | Approved |
| 2026-11-16 | Add account's "Balance as of" stays on yesterday and its form is untouched. It waits for One-payment debts and faster logging. | Approved |
| 2026-11-16 | A new profile's tabs: Money shows Accounts · Activity · Planning and Life shows Calendar · Tasks, as the audit had it. | Approved |
| 2026-11-16 | The rule covers Life too: a Life tab with records shows and its switch locks. An older profile's hidden tab with records comes back; empty hidden ones stay hidden. | Approved |
| 2026-11-16 | On a phone the date row scrolls away and the tab row stays under the app bar. | Approved |
| 2026-11-16 | First-run words, all four groups: Groups with no sign-in, Welcome, Create profile, and the forms (the last button reads the form's own name; "What was it for?"; "Still getting your records from your other device"). §7 has the rows. | Approved |
| 2026-11-16 | With nothing to compare there's no change line and no sparkline. This replaces "an earlier zero shows New" and "– 0.0%" on the Overview, Money and Debts tiles. | Approved |
| 2026-11-16 | Where the build differs from the audit, as the plan had it: Log a transfer asks for a second account when there's one, and Log a card payment gets the same guard; Money's and Life's choices are two preferences, because 0.7 refuses a `life:view` with a fourth key. | Approved |
| 2026-11-16 | Two things the words table didn't list, decided at my review. The Groups sign-in words also replace the same sentence in the dialog Add shared expense shows with no sign-in ("Connect this profile first", "Connect"): kept. The notice title changes on Life and Groups as well as the Overview, Money and Debts, so one state reads one way everywhere. | Approved |
| 2026-11-17 | History and the Android dock, the layouts I picked: History by day in one card with search and chips above it; a row reads what I did, then the title (Windows: Part, What you did, Title, Amount; no time); By part two by two on Windows, stacked on a phone; search lists records first on Android and places first on Windows. | Approved |
| 2026-11-17 | Money's first screen on Android: "You owe ₱…" closes the Available money card and a Needs you row sits under it, each gone when there's nothing to say. Getting started moves there from the Overview on a phone. | Approved |
| 2026-11-17 | The + is the Android dock's last slot, "New" with its icon, in every section. Nothing floats over the page, and at 412 wide all six labels fit (a slot needs 60). Picked over "+ New" floating on Money only and over a round + beside the dock, which drops the dock's labels on a phone. | Approved |
| 2026-11-17 | Money › Activity stays beside History: Activity is where spending is checked, with its filters and the statement; History is the plain list for the whole app. Money's Recent keeps going to Activity; the Windows Overview's Recent goes to History. | Approved |
| 2026-11-17 | The calendar sheet that opened from the Overview's date on Android goes with the Overview. Life › Calendar is one tap away and the bell has Coming up. | Approved |
| 2026-11-17 | Card history, Planning history and Imported history open History on Money with a removable pill (Cards, Planning, Imports). Debts' History tab goes; Your debts' menu opens History on Debts. `RecordHistoryPage` is gone. | Approved |
| 2026-11-17 | The status row on Android shows only when sync has something to say; "On this device only" and "Synced" hide it and the eye moves into the app bar (F6). Log expense and Log income come first in every New, and Money's sheet keeps the rest under More (F12). | Approved |
| 2026-11-17 | A card's ⋯ menu opened low on a phone page fell behind the dock: menus opened in the shell content navigator's overlay, which the dock paints over. `CardMenu` and the sections' own menus now use the app's overlay. | Approved |
| 2026-11-17 | Words: "History" and "Edit history" are the only names for a list of what happened. "Payment history" became "Payments you logged" (plain "Payments" would repeat the debt page's schedule card), "Import history" became "Your imports", and "Recent activity" became "Recent". | Approved |
| 2026-11-20 | Groceries on Windows: Next trip as the accent (8) beside Usual items (4), then Your lists as a full-width table. Picked over Next trip full width with its first aisles inline, and over lists beside the chosen list's items. | Approved |
| 2026-11-20 | Groceries on a phone opens on the open list itself, ready to tick, with the other lists, New list, Usual items and done lists behind the list name's ⌄; no tiles. Picked over a Next trip card with Start shopping, and over the same view with Add an item at the bottom. | Approved |
| 2026-11-20 | The shopping view: aisle eyebrows in store order, `CheckRow`s, In the cart folded at the bottom with its count and total; totals and Done shopping close the list on a phone and sit in This trip beside To get on Windows. Picked over one list with the aisle as a tag, and over To get and In the cart as two cards. | Approved |
| 2026-11-20 | Items: Add an item inline (Enter adds and keeps the field), and an item opens its own sheet or dialog with the name first and the rest under More details. Picked over one sheet for adding and editing, and over a full page. | Approved |
| 2026-11-20 | Done shopping is a short sheet (Move what's left on by default), then a done card with Log this trip; skipping it is fine and nothing nags. Picked over one sheet with both buttons, over a toast, and over always going on to Log expense. | Approved |
| 2026-11-20 | New list asks Start with: Nothing, Usual items, A past list. Usual items has its own page; a list's ⋯ keeps Add usual items and Copy list. | Approved |
| 2026-11-20 | Add to groceries is one field in a sheet or dialog from Life's New, and search turns what's typed into Add "‹words›" to groceries. Picked over the sheet alone and over a field inside New's sheet. | Approved |
| 2026-11-20 | An item's estimated price is per unit (per kg for grams, per L for millilitres, else per its unit or each), the line is amount × price worked out exactly, and estimates read "about ₱…". Picked over a price for the whole line. Price memory lives in the Foods catalog (`food`), which needed `food.basis` to allow empty: one non-destructive migration. | Approved |
| 2026-11-20 | Review changes: Delete item is as big as Save item and Cancel (a modal's `extra` action); an item opens with More details open; In the cart starts open; on Windows an item's details are columns beside its name; the unit menu names each unit ("Kilogram (kg)"). | Approved |
| 2026-11-20 | Second review: on Windows the list is a table with column names and an Edit items mode that edits every row at once (Save changes, Cancel), picked over editing a cell on click and over keeping the dialog; Add with details beside the quick field on both platforms, with Add another, picked over a field that opens in place; on a phone, choosing several (long press or Select items) with Edit each, Aisle, Unit and Delete, and the item sheet stepping through with ‹ Previous and Save and next ›, picked over either alone and over choosing first only. | Approved |
| 2026-11-20 | Third review: the Windows list page puts Add items (the accent, a row of empty fields under the table's column names) beside This trip, with the table in its own card below; the selection bar's actions sit under a divider and "What do you want to change?" as small chips; History's phone rows put the part above the amount at the row's end. | Approved |
| 2026-11-20 | Groceries joins the setup question, unticked; its switch and its Calendar switch live in `show` and `calendarOff`, never in `life:view`, so 0.7 keeps restoring this build's backups. | Approved |
| 2026-11-23 | Fourth Groceries review, Windows: Your lists has one-line rows and Edit lists (open lists' Name, Store, Date and Notes as fields, Save changes / Cancel); Next trip loses the empty caption line, keeps Start shopping at the bottom, and gets Switch list, kept in the profile's preferences (`groceryNext`) over a pick that lasts until the app closes; Add to groceries follows it. | Approved |
| 2026-11-23 | Usual items on Windows: one line per item with its amount at the end and hairlines between, and Add to ‹list› at the bottom (it moves there from Next trip). Picked over the items as wrapping chips. | Approved |
| 2026-11-23 | Add items: "Item *" marks the only field it needs, and the card centers its title and fields together beside This trip (`OverviewCard(middle: true)`). Groceries' tables get hairlines between rows (full width on Windows, from the text on a phone), not between columns; the rest of the app's tables already have them. | Approved |
| 2026-11-23 | A phone's Groceries opens on a card per open list (with its ⋯), then Done and archived; a card opens the list as a page, and Back returns. Picked over Groups' rule (cards only with two or more open lists). Replaces 20 November's phone layout, and the Your lists page goes with the list name's ⌄. | Approved |
| 2026-11-23 | The selection bar's four actions are a small icon over a word, a quarter of the bar each, so they stay on one line on any phone; Delete is in the error color. Picked over smaller chips that could still wrap. | Approved |
| 2026-11-23 | Adding a name already on the list asks first, showing what's there beside what's being added, with Add anyway or Don't add; Edit items asks once on Save changes. My ask: the same name with other details can be meant, so it warns and never refuses. | Approved |
| 2026-11-23 | Life › Meals on Windows: Today full width (the accent) with the four meals as columns, then This week, Meal prep and Dishes at 4 each. Picked over Today beside This week, and over Today beside a side stack. A phone: the Today card with Log food at its foot, This week, then links. | Approved |
| 2026-11-23 | A dish's page leads with its ingredients as a table with each line's figures, then Whole dish and Per serving rows; incomplete figures say "Incomplete" and name what's missing. Picked over per serving beside the ingredients, and over a figures strip. | Approved |
| 2026-11-23 | A meal prep plan's page leads with its week, full width, then Servings beside Cook days. Picked over servings beside the week, and over a card per dish. | Approved |
| 2026-11-23 | Add ingredients' review: three groups (Merged, Added, Kept separate) with ticks, plus a By dish view with the same ticks, switched with a `MiniSegmented`. My ask: the groups, with By dish as well. | Approved |
| 2026-11-23 | The food log's week: seven day cards, then the week as bars against the target beside the average; no table, since the cards carry its numbers. My ask: the cards with the chart and the average, nothing repeated. A phone drops the chart. | Approved |
| 2026-11-23 | Meals joins the setup question as "Meals and meal prep", unticked; its switch and its Calendar switch live in `show` and `calendarOff`; its reminder type, cook days, is off until turned on and stays out of `life:view`. | Approved |
| 2026-11-24 | My first look at Meals on the emulator found it confusing: a process for everything (no plan without recipes first), "Log food" asking Quick / A food / A dish when both read as food, and labels that didn't say how the tab works. Rebuilt around four picks, all the recommended ones: the words Recipe and Ingredient, with "Log what you ate" and no "quick"; one "What did you eat?" field that suggests recipes and ingredients and asks only how much; a recipe's page working like a grocery list (add row, rows with calories or Add calories); a plan made by picking a week and filling its meals, a new name making the recipe on the spot, Same for Mon–Fri, batches worked out. Picked over: Dish and Food with explanations, or Meal and Item; an add field under each meal, or a first question in plain words; a shorter recipe form; recipes first then days, or a cooking list without meals. | Approved |
| 2026-11-24 | Meals, second review: a meal's entries keep their calories beside the name; "The numbers are for" adds Other (any amount and unit, kept as typed: a migration makes `food.basis` free text); Add to a grocery list is one sheet with the list as a dropdown and every ingredient ticked, Select all / none, and comes to a recipe's page too; Log what you ate suggests only while typing, at most five, with Or pick from your recipes; steps can be written step by step or pasted; New meal prep takes custom dates up to 62 days; Meals says when a change didn't reach the account. Picked over converting other amounts to per 100 g, and over Add all or choose; the rest were my asks. | Approved |
| 2026-11-24 | Meals, third review: the Meal prep card shows the plan as a row (dates and cook day under its name, a chevron), then To cook and New meal prep, picked over the plan's name as the card's title; a phone's ways into Meal prep, Recipes and Your ingredients are a card of rows with icons and counts, picked over the Windows cards stacked and over three buttons; a meal's heading lines up with its entries. Fixed: Other on a new ingredient crashed. | Approved |
| 2026-11-24 | Meals, fourth review: a meal holds several recipes (+ adds beside, a recipe opens to swap or remove); a plan longer than a week shows one week at a time, picked over every week folded; New meal prep spans its card; list cards' first rows sit at the same gap as other cards' content (`OverviewCard(rowsFirst:)`); steps' remove is red and level with its field; Meals' placeholders read "Example: …" and its deletes are red (`DeleteMenuItem`, `AppIconButtonVariant.destructive`). The card of rows became the rule for a phone's ways into a section's pages, applied app-wide in milestone 11, picked over doing it now and over its own milestone. The "Example:" placeholders, red deletes and a title-casing check for the rest of the app are their own pass right after Meals, picked over inside Meals and over folding them into 11. | Approved |
| 2026-11-24 | App-wide polish, after Meals: placeholders read "Example: …" app-wide (search boxes with no label, the edit table's "New item" and empty values keep their words); Delete, Remove, Discard and Let go are red in ⋯ menus (`DeleteMenuItem`), icon buttons (`AppIconButtonVariant.destructive`) and small links (new `CardLink(destructive:)`), picked over red menus and icon buttons only, over the form links too, and over Archive as well; the Settings tab is "Backup & Recovery" wherever it's named, picked over the tab row only and over keeping it as an exception; eyebrows typed in capitals are written in sentence case and shown in capitals. `consistency_sweep_test` checks placeholders, red deletes and tab casing. Fixed: the gallery test at 1400 wide, failing since Groceries on `QuantityField`'s unit menu, now its own semantics node. | Approved |
| 2026-11-24 | Phone-first sections, Money: the accent with In · Out as its line and its footnote behind ⓘ, Needs you, the accounts with what needs a look at their end, Recent, a card of rows (Categories, Saved drafts, History), Charts folded. Picked from three layouts (attention as its own card; the accounts above the accent). | Approved |
| 2026-11-24 | Phone-first sections, Debts: Summary · Schedule on a phone, with Payments you logged as a page from a card of rows; the accent with one line (overdue, next), Your debts, Needs your input, the card of rows, Charts folded; Due next left to Schedule. Picked over the first tab reading "Debts" and over keeping three tabs. | Approved |
| 2026-11-24 | Phone-first sections, Life: Today with a line for the other tiles, the Month and the day, Life's own Overdue closing with "N money dues are overdue · Open Debts", Coming up, a card of rows (This week, Past and cancelled, Reminders). Picked over Overdue before the Month and over the Month folded. | Approved |
| 2026-11-24 | Phone-first sections, Groups: Bills on a phone has Where you stand with your part this month, Who owes whom (first three, All balances), the bills and Charts folded, until a group's Home. Picked over Balances as the phone's first tab and over folding only. | Approved |
| 2026-11-24 | Phone-first sections, pages: on a phone About folds into a closed Details card at the end of the debt, account, bill and application pages. Picked over Details under the accent and over About open at the end. | Approved |
| 2026-11-24 | Back on Android: a ← at the start of the app bar while there's a step to go; it and the system gesture step back through tabs and sections as Windows' Back does, land on Money, then leave; no forward. Picked over a ← on every section but Money and over the gesture alone. Replaces "Back on any destination other than Money goes to Money". | Approved |
| 2026-11-24 | Two-line rows on a phone: the title with the amount at its end, then the status in words (overdue in its tone), the kind and when; no pill. Picked over the pill on the title's line with the amount under it. | Approved |
| 2026-11-24 | Phone-first sections, review on the emulator: a phone's tabs are a row of pills that scrolls, the open one filled purple, replacing three tabs and More; picked over the open tab's name as a switcher and over underline tabs that scroll. The saved screen is one green title card with the record in a line, small lines for what else happened and View details for the rest; the Review step shows the record and its main rows with What changes folded, so each button shows without scrolling, for every form on `FinancialReview`. Groups' chooser and Groceries have their links as a card of rows on top. Fixed: Money's totals line up with the rows and keep the amount beside the label; What you owe over time is purple; Log payment sits right under its row; Groups' History, Payments and My Records filters are one line (`MiniSegmented`). Picked from my banner, the rest were my asks. | Approved |
| 2026-11-24 | Phone-first sections, second look on the emulator: Back goes to the section's start, then Money's, then leaves, never into another section, with the ← only away from a start (picked over stepping back within the section); the Salapiya mark heads the app bar on a section's start, and the profile sheet ends with the version (picked over Salapiya in place of Money's name and over the sheet only); the profile sheet has the picture centred and larger, the name under it and the sync pill under that (my pick over the state on Connection's row); Money's New opens on a short list under its groups' headings and More shows all (picked over every group open); Calculator is under Utilities; group lines in sheets are a thicker full-width `SectionRule`; Groups' switcher is a Choose a group dropdown; the chooser has a YOUR GROUPS heading; a phone's History says only "History"; Card debt has its icon, a chevron and a line above it. Fixed: two chevrons on each profile sheet row. | Approved |
| 2026-11-24 | Phone-first sections, third look: a filter's row and its list swipe between the filter's options (`SwipeChoices`), and History's chips swipe anywhere on History; a phone's group header is centred like the profile sheet (picture, name with ⌄, people and bills, to confirm); the switcher's dropdown shows only the name; the section line is 3 thick, not 4; a phone's Card debt is its own card under Where your money is, since it isn't money I have (picked over a thick line inside the card). | Approved |
| 2026-11-24 | Phone-first sections, fourth look: a filter's swipe moves only what the filter shows, clipped to its card, never the filter's row or a search field, and the row's white pill slides to the new choice (`MiniSegmented`, which now animates for every use); a debt's row puts the next date and the count logged on their own line; the section line is 2 thick. | Approved |
| 2026-11-24 | The section line between groups in sheets is 2.5 thick: at 2 it read the same as a row's line on the phone. | Approved |
| 2026-11-24 | Phone-first sections, fifth look: a phone's debt rows lose their Log payment link (the row opens the debt, which logs a payment); a pill with no amount sits in its row's middle, level with the chevron; a phone's card headers centre the title and the corner icon; a swipe on the Calendar's month goes to the next or previous month; Card debt's amount is centred in its row. | Approved |
| 2026-11-24 | Groups as a shared space: Home standing first (phone: Where you stand, Needs you, Who owes whom, the plan, the tools as a card of rows with Add a tool for admins, Recent; Windows four tiles, then 8 + 4 rows), picked over Needs you first and over tools first. A phone's Bills with Home leads with Your part this month, picked over the bills first and over keeping today's Bills. Lists as a card per list, picked over the open list first and over every item grouped. Tasks yours then each person's then anyone's, picked over by due date and over a board by person. Plan progress then people, picked over tiles and over people first. Notes as rows, pinned first, picked over note cards. Manage Group's Tools with switches and In use, picked over switches that hide. Create a group's question in the same form, picked over a second step. Part of a plan and Repeats under More details, picked over up front. Every tab that's on is a pill on a phone (More is gone since Phone-first sections). | Approved |
| 2026-11-25 | Simpler groups (12.5), from 13 rounds of questions: tabs Home · Payments │ tools │ History · My Records · Manage Group with dividers and eyebrows; Bills, Balances and People aren't tabs; Home for every group (Where you stand with owe, owed, my part and my pairs; Needs you; Shared expenses with a column per person and a totals row; Everyone; tools; charts); breakdowns as sums and sentences, and How the group adds up; an expense's What this left; Payments as Waiting for you, Waiting for others, Payments; answers that ask the real question; My Records and the record page lead with one answer; Manage Group holds People and is last; Plans with a page per plan, an optional target, a description and a plan table with a switch; Things to buy with presets; Tasks By who | By date with Assigned to; Notes as a table with a dialog; Polls & Questions (R12); Dismiss for a refused change. | Approved; built and approved 26 November |
| 2026-11-25 | A tab's important actions are buttons or an add row, never text links. | Approved |
| 2026-11-25 | Simpler groups review 1, my picks: Needs you capped at four rows beside the summary with See all; Total last after a rule, even person columns, and columns that don't move with a filter; row answers filled when mine and outlined for someone else; negative states red; the whole plan card opens it, New plan as a card and the list buttons in their card; keepers (R13) and shares Not decided yet; a list's To buy as a table with ticks, a priority pill and one expense for what's ticked; Priority in the quick add row; presets on one line that scrolls sideways, with arrows and the wheel on Windows. | Approved; built and approved 26 November |
| 2026-11-25 | Simpler groups review 2, my picks: Polls & Questions in two panes like Discord (Ask the group, threads, the open thread with chat bubbles and a reply box); Notes as a sidebar of pages and a page like Notion, edited in place with simple blocks; pictures and PDFs on polls, options, questions, replies and notes (R14); buttons in a plan's cards full width on both platforms, Set a target in Progress; the sidebar tree's headings replaced by a hairline; one pill width on every task row; Priority as wide as the price. | Approved; built and approved 26 November |
| 2026-11-25 | Simpler groups review 3, my picks: the keepers as a small table; task priority High, Medium, Low; a contribution to all keepers, some or one; a Status column for tasks; pictures inside a note's text; Notes and Polls & Questions reaching the window's bottom; no inner outline on typing boxes; centred attachments; Remove option on a poll's options; Ask the group keeping its text on Cancel. | Approved; built and approved 26 November |
| 2026-11-25 | Simpler groups review 4, my picks: the keepers table from Should hold to Has now; keepers log their own contribution (R16); Spend from the plan, paid from the keeper's money with no split step; several pictures into a note at once; a modal's scrollbar on its edge; reply pictures centred on a phone. | Approved; built and approved 26 November |
| 2026-11-25 | Simpler groups review 5, my picks: an ⓘ in the header of every Groups card with a worked-out figure, opening How it's worked out (the formula, the card's numbers and the result, Why? under each, See every step where a breakdown page exists; no numbers while amounts are hidden or records aren't complete); smaller buttons across Groups on a phone; the plan table's switch swipes; a note toolbar (Heading, Bullet, To-do, Insert pictures here) that doesn't end writing. | Approved; built and approved 26 November |
| 2026-11-26 | Simpler groups review 6: a list's add row on the compact form scale and To buy as tick rows on a phone; `ListEnd` as two hairlines; the ⓘ out of the header's height; New plan tinted, and first on a phone; every filter on a card swipes, in Groups and outside it. | Approved; built and approved 26 November |
| 2026-11-26 | Two-line rows centre their amount beside the chevron, the details wrapping in their own column, everywhere `amountUp` is used (Groups, Money, Debts, Life). It replaces the 24 November pick of the amount at the end of the title's line. Also: the ⓘ `Space.sm` from its title, and totals under rows inset as the rows are. | Approved |
| 2026-11-26 | The Windows Overview's fourth row: Today, Groups and At home at 4 columns each; two shown take 6 + 6, one the row; a medium window puts two side by side and the third under them. Picked over Today at 6 with two narrow cards, and Today at 8 beside a column of the other two. It replaces Next up in Life and the Groups card that listed what needed me. | Approved; built |
| 2026-11-26 | The Overview's Life tab in the audit's layout: the Calendar's tiles; This week (8) beside Tasks to do (4); Groceries, Meals this week, Learning and books (4 each); Career's next steps (6) beside Coming reminders (6). Picked over the week strip full width, and over Groceries and Meals paired at 6. | Approved; built |
| 2026-11-26 | The Overview's Groups tab in the audit's layout: Your groups (7) beside Needs you (5); Plan progress (6) beside Group tasks and lists (6). Picked over a card per group and over a table of groups. | Approved; built |
| 2026-11-26 | The Groups tab reads the shell's open hub (`SharedHub.overview()`, read only), not a separate reader of the snapshot cache. Since History the shell opens the group repository at start, so the Overview adds no write and no second open, and its figures match each group's page. | Approved; built |
| 2026-11-26 | My first look at A fuller Overview: This week becomes a day picker over a list (seven chips with the date and a count, then the chosen day's rows with icon, time and status), replacing seven gray boxes of bare titles that left half the card empty. Picked over an agenda by day and over lighter columns. Summary's Groups card gains a "changes to check" line (refused or restored changes, linked records that changed), only when there are some. | Approved; built |
| 2026-11-26 | My second look at A fuller Overview: Due and overdue (the Overview and Debts › Schedule) goes beyond this month. On This month, ‹ › step up to twelve months ahead, with Go to the current month; a month ahead keeps Overdue on top, and recurring dates not added yet show as Expected, outside the total, with a line saying what they'd add. Picked over a third choice, Next month, and over a month menu; Expected picked over counting them in the total and over leaving them out. | Approved; built |
| 2026-11-26 | Due and overdue on a phone: a swipe on the month's calendar changes the month; elsewhere on the card the swipe still changes This week and This month. | Approved; built |
| 2026-11-26 | Due and overdue's way back to this month is a small Today button at the end of the month's row, not a text link: "Go to the current month" wrapped to a second line on a phone in long months. Picked over a shorter link and over tapping the month's name. Also fixed: Money's Needs you row on a phone showed two chevrons. | Approved; built |
| 2026-11-26 | Due and overdue's month row: Today ends at the card's edge on Windows, and on a narrow phone the month shortens ("Dec 2026") before it would wrap, with Today down to its icon only where even that doesn't fit. The month and Today had shared the spare room evenly, which left Today mid-row on Windows and wrapped the month on a phone. | Approved; built |
| 2026-11-26 | One-payment debts and faster logging (14), my picks from the banner: "One payment or several?" as a segmented choice under the amount (One payment · Several · Not now); Log again as a ⋯ at each row's end (Activity, Recent, History, the Overview's Recent) and in a record's More menu, other rows keeping the space; one suggestion chip from two typed letters that fills the title, category and account on a tap; Quick split amount first, with the group as a line and Change; one step for a plain expense or income (F33); the Windows jump list, since the runner already hands a launch to the open window. Picked over two choice cards or a dropdown for the debt question, long-press or the record page only for Log again, three chips or an exact title for the suggestion, and the group first or the full form's order for Quick split. | Approved; built |
| 2026-11-26 | One payment's amount is shown, not asked: the payments add up to the debt exactly (DOMAIN_RULES, Schedule creation rules), so a one-payment schedule's only payment is the whole debt. The plan's "the amount, defaulting to what's owed" was an amount field; I kept the rule. | Approved; built |
| 2026-11-26 | Log again keeps no draft and never clears one, so an unsent Log expense draft stays as it was: Money's forms keep one draft per form, and Log again would have replaced it or been replaced by it. | Approved; built |
| 2026-11-26 | Your debts on Windows: the status pill sits beside the name and lender together, centred on both lines, instead of on the name's line, where it looked top-aligned in the row. Only the wide table changes; narrow rows and the phone are as they were. | Approved; built |
| 2026-11-26 | How it's worked out, everywhere (14.5): KPI tiles get the ⓘ beside their label, as a card's title has it. Picked over the ⓘ at the label row's end, before the chevron. | Approved; built |
| 2026-11-26 | On a phone, a tile's footnote about what its figure counts (Money's Available money, Debts' What you owe) becomes the first line's formula in How it's worked out, and its separate ⓘ goes. Picked over a note at the popup's top. Windows keeps the caption. | Approved; built |
| 2026-11-26 | About this debt gets no ⓘ: `debtPrincipalRange` keeps only its result, and the rules aren't changed for a popup. Picked over returning its parts and over a line in words. | Approved; built |
| 2026-11-26 | Updates (15): the bell's row for a newer version is the last row of Needs you, counted in the badge. Picked over its own Update group (counted or not). | Approved; built |
| 2026-11-26 | Updates: About Salapiya shows the update status inside itself, under the version, and stays the last card. Picked over moving About to the top and over a separate Updates card beside it. | Approved; built |
| 2026-11-26 | Updates: Check for updates is a secondary button in About under the status line, its answer replacing the line in place. Picked over a button beside Licenses and over a question in an Updates help topic. | Approved; built |
| 2026-11-26 | Updates: Check for updates automatically is an Updates card, last on Settings › Notifications, its switch in the header. Picked over a row inside This device and over three cards at 4. | Approved; built |
| 2026-11-26 | Updates: on the Windows Overview a newer version is a notice under the tabs, after the sync notices, with Install and restart, What's new and Not now (this version, this device). Picked over a notice without Not now and over one line on Summary only. | Approved; built |
| 2026-11-26 | Updates: before installing, one modal with the backup line, the waiting changes and three actions (Install, Save a backup first, Cancel). Picked over a backup step then a confirmation, and over a page. | Approved; built |
| 2026-11-26 | Updates: Android's "Install unknown apps" is explained in a sheet with three numbered steps and Open settings. Picked over a notice in About and over a one-line dialog. | Approved; built |
| 2026-11-26 | Updates: "How do updates work?" joins Help's Sync topic rather than a seventh topic card, which would have left a half row on Windows; "When should I back up?" now says before an update too. | Approved; built |
| 2026-11-26 | Updates, my review: Check for updates spans About's full width, instead of sitting at its natural width at the start. | Approved; built |
