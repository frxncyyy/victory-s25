// vlaunch: runs victory.exe (same folder) with this process's arguments, stdout+stderr -> log file.
// Log: %VLAUNCH_LOG_DIR% (default H:\logs) \victory-YYYYMMDD-HHMMSS.log, plus latest.txt naming it.
// Build: cl /O2 /MT vlaunch.cpp /link /SUBSYSTEM:WINDOWS /ENTRY:wmainCRTStartup  (no console window)
#include <windows.h>
#include <cstdio>
#include <cwchar>

int wmain() {
    wchar_t dir[MAX_PATH]; GetModuleFileNameW(nullptr, dir, MAX_PATH);
    wchar_t* s = wcsrchr(dir, L'\\'); if (s) *s = 0;
    // Arguments: everything after our own exe name in the raw command line.
    const wchar_t* cl = GetCommandLineW();
    bool q = false; while (*cl && (q || (*cl != L' ' && *cl != L'\t'))) { if (*cl == L'"') q = !q; ++cl; }
    while (*cl == L' ' || *cl == L'\t') ++cl;
    wchar_t logdir[MAX_PATH] = L"H:\\logs";
    DWORD n = GetEnvironmentVariableW(L"VLAUNCH_LOG_DIR", logdir, MAX_PATH); (void)n;
    CreateDirectoryW(logdir, nullptr);
    SYSTEMTIME t; GetLocalTime(&t);
    wchar_t logpath[MAX_PATH];
    swprintf(logpath, MAX_PATH, L"%s\\victory-%04u%02u%02u-%02u%02u%02u.log", logdir, t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute, t.wSecond);
    SECURITY_ATTRIBUTES sa = { sizeof sa, nullptr, TRUE };
    HANDLE log = CreateFileW(logpath, GENERIC_WRITE, FILE_SHARE_READ, &sa, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (log == INVALID_HANDLE_VALUE) return 90;
    wchar_t latest[MAX_PATH]; swprintf(latest, MAX_PATH, L"%s\\latest.txt", logdir);
    if (FILE* f = _wfopen(latest, L"w")) { fwprintf(f, L"%s\n", logpath); fclose(f); }
    wchar_t cmd[32768]; swprintf(cmd, 32768, L"\"%s\\victory.exe\" %s", dir, cl);
    char hdr[1024]; DWORD w;
    int len = snprintf(hdr, sizeof hdr, "[vlaunch] %04u-%02u-%02u %02u:%02u:%02u cmd: %ls\n", t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute, t.wSecond, cmd);
    WriteFile(log, hdr, len, &w, nullptr);
    STARTUPINFOW si = { sizeof si }; si.dwFlags = STARTF_USESTDHANDLES; si.hStdOutput = log; si.hStdError = log; si.hStdInput = GetStdHandle(STD_INPUT_HANDLE);
    PROCESS_INFORMATION pi;
    if (!CreateProcessW(nullptr, cmd, nullptr, nullptr, TRUE, CREATE_NO_WINDOW, nullptr, dir, &si, &pi)) {
        len = snprintf(hdr, sizeof hdr, "[vlaunch] CreateProcess failed %lu\n", GetLastError()); WriteFile(log, hdr, len, &w, nullptr); return 91;
    }
    WaitForSingleObject(pi.hProcess, INFINITE);
    DWORD code = 0; GetExitCodeProcess(pi.hProcess, &code);
    GetLocalTime(&t);
    len = snprintf(hdr, sizeof hdr, "\n[vlaunch] %02u:%02u:%02u victory.exe exited with 0x%08lx\n", t.wHour, t.wMinute, t.wSecond, code);
    WriteFile(log, hdr, len, &w, nullptr); CloseHandle(log);
    return (int)code;
}
