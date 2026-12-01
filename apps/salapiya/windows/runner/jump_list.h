#ifndef RUNNER_JUMP_LIST_H_
#define RUNNER_JUMP_LIST_H_

// Launcher shortcuts on Windows (0.8, S9): the taskbar and Start jump list's
// tasks Log expense, Groceries and Add task. Each starts salapiya.exe with
// "salapiya-action:<name>"; when Salapiya is already open, the app_links
// plugin's SendAppLinkToInstance in main.cpp hands that to the open window.
// Failures are ignored: the app works the same without a jump list.
void RegisterJumpList();

#endif  // RUNNER_JUMP_LIST_H_
