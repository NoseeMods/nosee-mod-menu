// nosee_mod_menu.asi: looks once per game start whether there are newer versions of Nosee mods. For scripts\nosee_mod_menu.luau
// and VISE. Scripts cannot read from the internet, so this does.
//
//   in:  "nosee:check"     asked by the menu about once a second until it is answered, and not at all when the player switched it off
//   out: "nosee:versions"  {"s":0,"t":"menu 1.2 github.com/...;flash_to_pass 6.4 github.com/...;"}   s: 0 read, 1 could not be read
//
//   out: "nosee_mod_menu:pad" {"b":buttons,"k":kind}   the controller buttons that are down, read by kolver.h, for the menu's own use
//
// It reads one small public text file from GitHub and nothing else. Nothing about the player, the PC or the game is sent,
// nothing is written to disk, and nothing is downloaded or installed. Memory of the game is not touched.

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <winhttp.h>

#include <vise.h>
#include "kolver.h"

#include <atomic>
#include <cstring>

namespace {

constexpr wchar_t kServer[] = L"raw.githubusercontent.com";
constexpr wchar_t kFile[] = L"/NoseeMods/nosee-mod-menu/main/versions.txt";
constexpr DWORD kMost = 4096; // bytes

const vise_host_api_v1* g_host = nullptr;
vise_handle_t g_sub{}, g_tick{};
enum : int { kIdle, kBusy, kRead, kFailed };
std::atomic<int> g_state{kIdle};
char g_text[kMost + 1]; // written by the thread before g_state says kRead, only read after that

// Lines of "name version address". Only plain characters get through: the text goes into JSON.
bool take(const char* from, DWORD n)
{
    DWORD o = 0;
    bool comment = false, start = true;
    for (DWORD i = 0; i < n; i++) {
        const char c = from[i];
        if (c == '\n' || c == '\r') {
            if (!start && !comment)
                g_text[o++] = ';';
            start = true, comment = false;
            continue;
        }
        if (start && c == '#')
            comment = true;
        start = false;
        if (comment)
            continue;
        const bool plain = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == ' ' || c == '.' || c == '-' || c == '_' || c == '/';
        if (!plain)
            return false; // an error page or something else
        g_text[o++] = c;
    }
    if (!start && !comment && o < kMost)
        g_text[o++] = ';';
    g_text[o] = 0;
    return o > 0;
}

bool read_list()
{
    bool ok = false;
    HINTERNET net = WinHttpOpen(L"NoseeModMenu", WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY, WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);
    if (!net)
        return false;
    WinHttpSetTimeouts(net, 5000, 5000, 5000, 5000);
    if (HINTERNET server = WinHttpConnect(net, kServer, INTERNET_DEFAULT_HTTPS_PORT, 0)) {
        if (HINTERNET ask = WinHttpOpenRequest(server, L"GET", kFile, nullptr, WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES, WINHTTP_FLAG_SECURE)) {
            DWORD status = 0, size = sizeof status;
            if (WinHttpSendRequest(ask, WINHTTP_NO_ADDITIONAL_HEADERS, 0, WINHTTP_NO_REQUEST_DATA, 0, 0, 0) && WinHttpReceiveResponse(ask, nullptr)
                && WinHttpQueryHeaders(ask, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, WINHTTP_HEADER_NAME_BY_INDEX, &status, &size, WINHTTP_NO_HEADER_INDEX)
                && status == 200) {
                char page[kMost];
                DWORD n = 0, got = 0;
                while (n < kMost && WinHttpReadData(ask, page + n, kMost - n, &got) && got)
                    n += got;
                ok = n > 0 && n < kMost && take(page, n);
            }
            WinHttpCloseHandle(ask);
        }
        WinHttpCloseHandle(server);
    }
    WinHttpCloseHandle(net);
    return ok;
}

DWORD WINAPI work(void* self)
{
    g_state = read_list() ? kRead : kFailed;
    FreeLibraryAndExitThread(static_cast<HMODULE>(self), 0); // the plugin may have been unloaded meanwhile
}

void VISE_CALL on_check(void*, vise_str_view_t, vise_str_view_t)
{
    if (!g_host)
        return;
    int idle = kIdle;
    if (g_state.compare_exchange_strong(idle, kBusy)) {
        HMODULE self = nullptr;
        if (GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, reinterpret_cast<LPCWSTR>(&work), &self)) {
            if (HANDLE t = CreateThread(nullptr, 0, &work, self, 0, nullptr)) {
                CloseHandle(t);
                return;
            }
            FreeLibrary(self);
        }
        g_state = kFailed;
    }
    const int state = g_state;
    if (state != kRead && state != kFailed)
        return;
    char json[kMost + 64];
    if (state == kRead)
        wsprintfA(json, "{\"s\":0,\"t\":\"");
    else
        wsprintfA(json, "{\"s\":1,\"t\":\"");
    if (state == kRead)
        lstrcatA(json, g_text);
    lstrcatA(json, "\"}");
    static const char kName[] = "nosee:versions";
    g_host->emit_event(g_host->ctx, vise_str_view_t{kName, sizeof(kName) - 1}, vise_str_view_t{json, std::strlen(json)},
                       VISE_EVENT_EMIT_DEFERRED | VISE_EVENT_EMIT_EXCLUDE_SELF);
}

void VISE_CALL on_tick(void*, double) { kolver::tick(g_host, "nosee_mod_menu:pad"); }

} // namespace

VISE_PLUGIN_ENTRY(const vise_host_api_v1* host, vise_plugin_info_v1* info)
{
    static const char kName[] = "nosee_mod_menu", kVersion[] = "1.1.0", kAuthor[] = "Nosee", kCheck[] = "nosee:check";
    if (!host || !info || !vise_host_compatible(host))
        return VISE_ERR_ABI_MISMATCH;
    info->size = sizeof(vise_plugin_info_v1);
    info->abi_major = VISE_ABI_MAJOR;
    info->abi_minor = VISE_ABI_MINOR;
    info->name = vise_str_view_t{kName, sizeof(kName) - 1};
    info->version = vise_str_view_t{kVersion, sizeof(kVersion) - 1};
    info->author = vise_str_view_t{kAuthor, sizeof(kAuthor) - 1};
    if (!host->emit_event || !host->subscribe_event)
        return VISE_ERR_NOT_SUPPORTED;
    g_host = host;
    host->subscribe_event(host->ctx, vise_str_view_t{kCheck, sizeof(kCheck) - 1}, &on_check, nullptr, &g_sub);
    if (host->register_tick)
        host->register_tick(host->ctx, &on_tick, nullptr, &g_tick);
    return VISE_OK;
}

VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1* host)
{
    if (host && vise_handle_valid(g_tick) && host->unregister_tick)
        host->unregister_tick(host->ctx, g_tick);
    kolver::stop();
    if (host && vise_handle_valid(g_sub))
        host->unsubscribe_event(host->ctx, g_sub);
    g_host = nullptr;
}
