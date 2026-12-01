#include "jump_list.h"

#include <windows.h>
#include <appmodel.h>
#include <objectarray.h>
#include <propkey.h>
#include <propvarutil.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <wrl/client.h>

using Microsoft::WRL::ComPtr;

namespace {

// The development build's AppUserModelID (flutter_window.cpp), so the tasks
// sit on the same taskbar button as the window.
constexpr wchar_t kAppId[] = L"Salapiya.Private.Development";

struct Task {
  const wchar_t* title;
  const wchar_t* argument;
};

// The + sheet's own words (lib/app/launch_actions.dart reads the names).
constexpr Task kTasks[] = {
    {L"Log expense", L"salapiya-action:log-expense"},
    {L"Groceries", L"salapiya-action:groceries"},
    {L"Add task", L"salapiya-action:add-task"},
};

ComPtr<IShellLinkW> MakeTask(const wchar_t* exe, const Task& task) {
  ComPtr<IShellLinkW> link;
  if (FAILED(CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER,
                              IID_PPV_ARGS(&link))) ||
      FAILED(link->SetPath(exe)) || FAILED(link->SetArguments(task.argument)) ||
      FAILED(link->SetIconLocation(exe, 0)) ||
      FAILED(link->SetDescription(task.title))) {
    return nullptr;
  }
  ComPtr<IPropertyStore> properties;
  if (FAILED(link.As(&properties))) return nullptr;
  PROPVARIANT title;
  if (FAILED(InitPropVariantFromString(task.title, &title))) return nullptr;
  const auto set = properties->SetValue(PKEY_Title, title);
  PropVariantClear(&title);
  if (FAILED(set) || FAILED(properties->Commit())) return nullptr;
  return link;
}

}  // namespace

void RegisterJumpList() {
  wchar_t exe[MAX_PATH];
  const auto count = GetModuleFileNameW(nullptr, exe, MAX_PATH);
  if (count == 0 || count == MAX_PATH) return;
  ComPtr<ICustomDestinationList> list;
  if (FAILED(CoCreateInstance(CLSID_DestinationList, nullptr,
                              CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&list)))) {
    return;
  }
  // A packaged build has its own identity. The unpackaged one takes the ID
  // its Start shortcut and notifications already use, before the window
  // opens, so the tasks are on the window's own taskbar button.
  UINT32 length = 0;
  if (GetCurrentPackageFullName(&length, nullptr) ==
      APPMODEL_ERROR_NO_PACKAGE) {
    if (FAILED(SetCurrentProcessExplicitAppUserModelID(kAppId)) ||
        FAILED(list->SetAppID(kAppId))) {
      return;
    }
  }
  UINT slots = 0;
  ComPtr<IObjectArray> removed;
  if (FAILED(list->BeginList(&slots, IID_PPV_ARGS(&removed)))) return;
  ComPtr<IObjectCollection> tasks;
  if (FAILED(CoCreateInstance(CLSID_EnumerableObjectCollection, nullptr,
                              CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&tasks)))) {
    list->AbortList();
    return;
  }
  for (const auto& task : kTasks) {
    auto link = MakeTask(exe, task);
    if (!link || FAILED(tasks->AddObject(link.Get()))) {
      list->AbortList();
      return;
    }
  }
  ComPtr<IObjectArray> array;
  if (FAILED(tasks.As(&array)) || FAILED(list->AddUserTasks(array.Get()))) {
    list->AbortList();
    return;
  }
  list->CommitList();
}
