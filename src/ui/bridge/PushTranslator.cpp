// SPDX-License-Identifier: GPL-3.0-or-later
// VI Translator beside PushFPS (Mason's build). VI Translator (https://github.com/vi-translator/vi-translator-desktop,
// AGPL-3.0) is a separate portable program; nothing of its code is here. PushFPS only starts it, brings its window
// to the front and closes it again, so the two work as one program while VI Translator stays exactly as it is,
// its settings included. It finds PushFPS's window by its title, which is fixed since this build (Main.qml).
#include "../QmlPlayerBridge_p.h"
#include <windows.h>
#include <QDir>
#include <QFileDialog>
#include <QFileInfo>
#include <QSettings>
#include <QStandardPaths>
#include <QStringList>
#include <format>
#include <string>
#include <string_view>
#include <vector>

namespace veyra::ui {
namespace {

// Its own small settings file (%APPDATA%\PushFPS\translator.ini): two values that belong to no preset.
QSettings& store() {
    static QSettings settings(QSettings::IniFormat, QSettings::UserScope, QStringLiteral("PushFPS"), QStringLiteral("translator"));
    return settings;
}

// The program VI Translator's releases ship, and names a user may have given it.
const QStringList& exeNames() {
    static const QStringList names{QStringLiteral("vi-translator-windows-x64.exe"), QStringLiteral("vi-translator.exe"),
                                   QStringLiteral("VI Translator.exe"), QStringLiteral("vi-translator-windows-arm64.exe")};
    return names;
}

// The process PushFPS started (0: none). A VI Translator the user started himself is never closed by PushFPS.
DWORD& startedPid() { static DWORD pid = 0; return pid; }

bool processAlive(DWORD pid) {
    if (pid == 0) return false;
    HANDLE h = OpenProcess(SYNCHRONIZE, FALSE, pid);
    if (!h) return false;
    const bool alive = WaitForSingleObject(h, 0) == WAIT_TIMEOUT;
    CloseHandle(h);
    return alive;
}

struct FindWindowsOf { DWORD pid; std::vector<HWND> windows; };

BOOL CALLBACK collectWindow(HWND hwnd, LPARAM param) {
    auto* find = reinterpret_cast<FindWindowsOf*>(param);
    DWORD pid = 0;
    GetWindowThreadProcessId(hwnd, &pid);
    if (pid == find->pid && IsWindowVisible(hwnd) && GetWindow(hwnd, GW_OWNER) == nullptr) find->windows.push_back(hwnd);
    return TRUE;
}

// A running VI Translator's main window, whoever started it: its title is "VI Translator".
BOOL CALLBACK findTranslatorWindow(HWND hwnd, LPARAM param) {
    wchar_t title[128]{};
    if (!IsWindowVisible(hwnd) || GetWindowTextW(hwnd, title, 127) <= 0) return TRUE;
    if (std::wstring_view(title).starts_with(L"VI Translator")) {
        *reinterpret_cast<HWND*>(param) = hwnd;
        return FALSE;
    }
    return TRUE;
}

HWND translatorWindow() {
    HWND found = nullptr;
    EnumWindows(findTranslatorWindow, reinterpret_cast<LPARAM>(&found));
    return found;
}

QString findInstalled() {
    const QStringList dirs{
        QStandardPaths::writableLocation(QStandardPaths::DownloadLocation),
        QStandardPaths::writableLocation(QStandardPaths::DesktopLocation),
        QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation),
        QDir(QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation)).filePath(QStringLiteral("VI Translator")),
        QDir(qEnvironmentVariable("LOCALAPPDATA")).filePath(QStringLiteral("Programs/VI Translator")),
        QDir(qEnvironmentVariable("LOCALAPPDATA")).filePath(QStringLiteral("VI Translator")),
        QDir(qEnvironmentVariable("PUBLIC")).filePath(QStringLiteral("Downloads")),
    };
    for (const auto& dir : dirs)
        for (const auto& name : exeNames()) {
            const QString path = QDir(dir).filePath(name);
            if (QFileInfo(path).isFile()) return QDir::toNativeSeparators(path);
        }
    return {};
}

} // namespace

QString QmlPlayerBridge::pushTranslatorPath() {
    QString path = store().value(QStringLiteral("path")).toString();
    if (path.isEmpty() || !QFileInfo(path).isFile()) {
        path = findInstalled();
        if (!path.isEmpty()) store().setValue(QStringLiteral("path"), path);
    }
    return path;
}

QString QmlPlayerBridge::pushPickTranslator() {
    const QString path = QFileDialog::getOpenFileName(nullptr, tr("选择 VI Translator 程序"), QFileInfo(pushTranslatorPath()).absolutePath(),
                                                      tr("程序 (*.exe)"));
    if (path.isEmpty()) return {};
    store().setValue(QStringLiteral("path"), QDir::toNativeSeparators(path));
    emit pushTranslatorChanged();
    return QDir::toNativeSeparators(path);
}

bool QmlPlayerBridge::pushTranslatorAutoStart() const { return store().value(QStringLiteral("autoStart"), true).toBool(); }

void QmlPlayerBridge::setPushTranslatorAutoStart(bool on) {
    if (pushTranslatorAutoStart() == on) return;
    store().setValue(QStringLiteral("autoStart"), on);
    emit pushTranslatorChanged();
}

bool QmlPlayerBridge::pushTranslatorRunning() const { return processAlive(startedPid()) || translatorWindow() != nullptr; }

// Starts VI Translator, or brings its window to the front when it is already running.
bool QmlPlayerBridge::pushStartTranslator(bool bringToFront) {
    if (HWND window = translatorWindow()) {
        if (bringToFront) {
            if (IsIconic(window)) ShowWindow(window, SW_RESTORE);
            SetForegroundWindow(window);
        }
        return true;
    }
    const QString path = pushTranslatorPath();
    if (path.isEmpty()) {
        emit notice(tr("没有找到 VI Translator：请在设置 → 翻译里选择它的程序"), true);
        return false;
    }
    std::wstring command = L"\"" + QDir::toNativeSeparators(path).toStdWString() + L"\"";
    const std::wstring dir = QDir::toNativeSeparators(QFileInfo(path).absolutePath()).toStdWString();
    STARTUPINFOW si{};
    si.cb = sizeof(si);
    PROCESS_INFORMATION pi{};
    if (!CreateProcessW(nullptr, command.data(), nullptr, nullptr, FALSE, 0, nullptr, dir.c_str(), &si, &pi)) {
        veyra::log::error("push-translator", std::format("could not start VI Translator, error {}", GetLastError()));
        emit notice(tr("无法启动 VI Translator：%1").arg(path), true);
        return false;
    }
    startedPid() = pi.dwProcessId;
    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    veyra::log::info("push-translator", std::format("started VI Translator, pid {}", pi.dwProcessId));
    emit pushTranslatorChanged();
    return true;
}

// Closes the VI Translator PushFPS started, the way its own close button does (it saves and quits).
void QmlPlayerBridge::pushStopTranslator() {
    const DWORD pid = startedPid();
    if (!processAlive(pid)) { startedPid() = 0; return; }
    FindWindowsOf find{pid, {}};
    EnumWindows(collectWindow, reinterpret_cast<LPARAM>(&find));
    for (HWND w : find.windows) PostMessageW(w, WM_CLOSE, 0, 0);
    if (HANDLE h = OpenProcess(SYNCHRONIZE | PROCESS_TERMINATE, FALSE, pid)) {
        if (WaitForSingleObject(h, 3000) == WAIT_TIMEOUT) {
            veyra::log::info("push-translator", "VI Translator did not close in 3 s; ended");
            TerminateProcess(h, 0);
        }
        CloseHandle(h);
    }
    startedPid() = 0;
    veyra::log::info("push-translator", "closed VI Translator");
}

} // namespace veyra::ui
