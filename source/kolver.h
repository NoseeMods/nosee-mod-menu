// Controllers for a script: reads them itself and sends the buttons to it, so that the script does not depend on what the
// mod loader, the launcher or the game sees. Three ways: XInput (Xbox), the launcher's SDL3.dll (what it has opened) and
// the reports of PlayStation controllers (hidkol.h). Only looked at: nothing is opened for writing, taken or changed.
//   kolver::tick(host, "name:pad")  every tick; sends {"b":buttons,"k":kind} when they change and twice a second while a
//                                   controller is there. b: bits in the order of Button; k: 0 none, 1 Xbox, 2 PlayStation
//   kolver::stop()                  in the plugin's shutdown
// While another window is in front no button is down.
#pragma once
#include <windows.h>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <type_traits>
#include <vise.h>
#include "hidkol.h"

namespace kolver {

enum Button : uint32_t { A = 1, B = 2, X = 4, Y = 8, LB = 16, RB = 32, LS = 64, RS = 128, UP = 256, DOWN = 512, LEFT = 1024, RIGHT = 2048, LT = 4096, RT = 8192, VIEW = 16384 };
struct State { uint32_t b = 0; int kind = 0; };
constexpr float kPull = 0.35f; // a trigger counts as down from here

struct XPad { DWORD packet; WORD buttons; BYTE lt, rt; SHORT lx, ly, rx, ry; };
static_assert(sizeof(XPad) == 16);
using XGet = DWORD(WINAPI*)(DWORD, XPad*);
inline void add_xbox(State& s, const XPad& p)
{
    constexpr struct { WORD x; uint32_t b; } k[] = {{0x1000, A}, {0x2000, B}, {0x4000, X}, {0x8000, Y}, {0x100, LB}, {0x200, RB}, {0x40, LS}, {0x80, RS}, {1, UP}, {2, DOWN}, {4, LEFT}, {8, RIGHT}, {0x20, VIEW}};
    for (auto& i : k) if (p.buttons & i.x) s.b |= i.b;
    if (p.lt / 255.f > kPull) s.b |= LT;
    if (p.rt / 255.f > kPull) s.b |= RT;
    s.kind = (std::max)(s.kind, 1);
}
inline void read_xbox(State& s)
{
    static const XGet get = [] {
        wchar_t path[MAX_PATH + 20];
        const UINT n = GetSystemDirectoryW(path, MAX_PATH); // Windows' own, not one that lies beside the game
        if (!n || n >= MAX_PATH) return XGet(nullptr);
        wcscat_s(path, L"\\xinput1_4.dll");
        const HMODULE m = LoadLibraryW(path);
        return m ? reinterpret_cast<XGet>(GetProcAddress(m, "XInputGetState")) : nullptr;
    }();
    static ULONGLONG again[4]{};
    if (!get) return;
    for (DWORD i = 0; i < 4; ++i) {
        if (GetTickCount64() < again[i]) continue; // to ask for one that is not there takes long
        XPad p{};
        if (get(i, &p) == 0) add_xbox(s, p);
        else again[i] = GetTickCount64() + 2000 + i * 300;
    }
}

struct Sdl {
    void (*lock)(), (*unlock)(), (*free)(void*);
    uint32_t (*was_init)(uint32_t);
    uint32_t* (*list)(int*);
    void* (*from)(uint32_t);
    bool (*there)(void*), (*button)(void*, int);
    int16_t (*axis)(void*, int);
    int (*type)(void*);
    const char* (*name)(void*);
    bool load(HMODULE m)
    {
        bool ok = true;
        auto f = [&](auto& to, const char* n) { to = reinterpret_cast<std::remove_reference_t<decltype(to)>>(GetProcAddress(m, n)); ok = ok && to; };
        f(lock, "SDL_LockJoysticks"); f(unlock, "SDL_UnlockJoysticks"); f(was_init, "SDL_WasInit"); f(list, "SDL_GetGamepads"); f(free, "SDL_free"); f(name, "SDL_GetGamepadName");
        f(from, "SDL_GetGamepadFromID"); f(there, "SDL_GamepadConnected"); f(button, "SDL_GetGamepadButton"); f(axis, "SDL_GetGamepadAxis"); f(type, "SDL_GetGamepadType");
        return ok;
    }
};
inline Sdl g_sdl;
inline int g_sdl_ok = 0; // 1: ready, -1: not to be used
inline void read_sdl_now(State& s)
{
    static uint32_t ids[8];
    static int n = 0;
    static ULONGLONG again = 0;
    if (!g_sdl_ok) {
        const HMODULE m = GetModuleHandleW(L"SDL3.dll");
        if (!m) return;
        g_sdl_ok = g_sdl.load(m) ? 1 : -1;
    }
    if (g_sdl_ok < 0 || !(g_sdl.was_init(0x2000) & 0x2000)) return; // SDL_INIT_GAMEPAD
    if (GetTickCount64() >= again) {
        again = GetTickCount64() + 1000;
        int k = 0;
        uint32_t* l = g_sdl.list(&k);
        n = 0;
        for (int i = 0; l && i < k && n < 8; ++i) ids[n++] = l[i];
        if (l) g_sdl.free(l);
    }
    if (!n) return;
    constexpr uint32_t k[15] = {A, B, X, Y, VIEW, 0, 0, LS, RS, LB, RB, UP, DOWN, LEFT, RIGHT}; // in the order of SDL_GamepadButton
    g_sdl.lock();
    for (int i = 0; i < n; ++i) {
        void* p = g_sdl.from(ids[i]); // only those the launcher has opened
        if (!p || !g_sdl.there(p)) continue;
        const char* name = g_sdl.name(p);
        if (name && !strcmp(name, "VISE Virtual Controller")) continue; // the keyboard, played as a controller
        for (int b = 0; b < 15; ++b) if (k[b] && g_sdl.button(p, b)) s.b |= k[b];
        if (g_sdl.axis(p, 4) / 32767.f > kPull) s.b |= LT;
        if (g_sdl.axis(p, 5) / 32767.f > kPull) s.b |= RT;
        const int t = g_sdl.type(p); // 4 to 6: PlayStation 3, 4 and 5
        s.kind = (std::max)(s.kind, t >= 4 && t <= 6 ? 2 : 1);
    }
    g_sdl.unlock();
}
inline void read_sdl(State& s)
{
    __try { read_sdl_now(s); } __except (EXCEPTION_EXECUTE_HANDLER) { g_sdl_ok = -1; }
}

inline void add_hid(State& s, const hidkol::Pad& p)
{
    constexpr uint32_t k[12] = {X, A, B, Y, LB, RB, 0, 0, VIEW, 0, LS, RS}, hat[9] = {UP, UP | RIGHT, RIGHT, RIGHT | DOWN, DOWN, DOWN | LEFT, LEFT, LEFT | UP, 0};
    s.b |= hat[p.hat];
    for (int i = 0; i < 12; ++i) if (p.b >> i & 1) s.b |= k[i];
    if (p.l2 > kPull) s.b |= LT;
    if (p.r2 > kPull) s.b |= RT;
    s.kind = 2;
}
inline State read()
{
    State s;
    read_xbox(s);
    read_sdl(s);
    hidkol::Pad p[hidkol::kMost];
    for (int i = 0, n = hidkol::read(p, hidkol::kMost); i < n; ++i) add_hid(s, p[i]);
    return s;
}

inline void tick(const vise_host_api_v1* host, const char* event)
{
    static State said;
    static ULONGLONG at = 0;
    if (!host || !host->emit_event) return;
    State s = read();
    DWORD pid = 0;
    const HWND w = GetForegroundWindow();
    if (!w || !GetWindowThreadProcessId(w, &pid) || pid != GetCurrentProcessId()) s.b = 0;
    const ULONGLONG t = GetTickCount64();
    if (s.b == said.b && s.kind == said.kind && !(s.kind && t - at >= 500)) return;
    said = s, at = t;
    char j[48];
    const int n = snprintf(j, sizeof j, "{\"b\":%u,\"k\":%d}", s.b, s.kind);
    host->emit_event(host->ctx, vise_str_view_t{event, std::strlen(event)}, vise_str_view_t{j, size_t(n)}, VISE_EVENT_EMIT_DEFERRED | VISE_EVENT_EMIT_EXCLUDE_SELF);
}
inline void stop() { hidkol::stop(); }

} // namespace kolver
