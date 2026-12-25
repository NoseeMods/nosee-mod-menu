// PlayStation controllers read from their own reports. VODKA and larp keep these controllers to themselves for the
// adaptive triggers: neither XInput nor SDL shows them, and a mod that asks only those two is deaf to them.
// Windows gives every reader its own copy of each report, so nothing is taken from the game. A thread looks for
// controllers while somebody asks, and one thread reads each of them.
#pragma once
#include <windows.h>
#include <hidsdi.h>
#include <setupapi.h>
#include <algorithm>
#include <atomic>
#include <cstdint>
#include <mutex>
#include <string>
#include <thread>
#include <vector>
#pragma comment(lib, "hid.lib")
#pragma comment(lib, "setupapi.lib")

namespace hidkol {

enum Model { NONE, DUALSENSE, DUALSHOCK4 };
inline Model model_of(uint16_t vendor, uint16_t product)
{
    if (vendor != 0x054C) return NONE;
    if (product == 0x0CE6 || product == 0x0DF2) return DUALSENSE;                       // and the Edge
    return product == 0x05C4 || product == 0x09CC || product == 0x0BA0 ? DUALSHOCK4 : NONE; // both kinds, and the wireless adapter
}

// sticks -1 to 1, right and down positive; triggers 0 to 1. b: 1 square 2 cross 4 circle 8 triangle, then L1 R1 L2 R2 create options L3 R3 from bit 4.
// hat: 0 up, clockwise to 7; 8 none
struct Pad { float lx = 0, ly = 0, rx = 0, ry = 0, l2 = 0, r2 = 0; uint32_t b = 0; int hat = 8; };

// Where things are in a report: by cable (64 bytes) and by Bluetooth, there in the short form (10 bytes, or 78 filled up) until a program asks for the full one.
inline bool parse(Model m, const uint8_t* r, size_t n, Pad& o)
{
    struct { size_t sticks, l2, b, need; } at{};
    if (!n) return false;
    if (m == DUALSENSE && r[0] == 0x01 && n == 64) at = {1, 5, 8, 11};
    else if (m == DUALSENSE && r[0] == 0x31) at = {2, 6, 9, 12};
    else if (m != NONE && r[0] == 0x01) at = {1, 8, 5, 10};
    else if (m == DUALSHOCK4 && r[0] == 0x11) at = {3, 10, 7, 12};
    else return false;
    if (n < at.need) return false;
    auto stick = [&](size_t i) { const float v = (int(r[at.sticks + i]) - 128) / 127.f; return v < -1 ? -1.f : v; };
    o.lx = stick(0), o.ly = stick(1), o.rx = stick(2), o.ry = stick(3);
    o.l2 = r[at.l2] / 255.f, o.r2 = r[at.l2 + 1] / 255.f;
    o.hat = (std::min)(r[at.b] & 15, 8);
    o.b = uint32_t(r[at.b] >> 4) | uint32_t(r[at.b + 1]) << 4;
    return true;
}

constexpr int kMost = 4;
constexpr ULONGLONG kStale = 2500; // ms without a report: gone, or asleep
struct Seat { std::wstring path; Pad pad; ULONGLONG at = 0; bool taken = false; };
inline std::mutex g_lock;
inline Seat g_seat[kMost];
inline std::atomic<ULONGLONG> g_asked{0};
inline std::atomic<bool> g_stop{false};
inline std::atomic<int> g_found{0}, g_refused{0}; // for the log

inline void follow(int seat, std::wstring path, Model m)
{
    const HANDLE h = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr, OPEN_EXISTING, FILE_FLAG_OVERLAPPED, nullptr);
    if (h == INVALID_HANDLE_VALUE) {
        ++g_refused;
        for (int i = 0; i < 20 && !g_stop; ++i) Sleep(100); // not again at once
    } else {
        ++g_found;
        OVERLAPPED o{};
        o.hEvent = CreateEventW(nullptr, TRUE, FALSE, nullptr);
        uint8_t r[547]; // the longest report of these controllers
        while (!g_stop && GetTickCount64() - g_asked < 10000) {
            DWORD n = 0;
            ResetEvent(o.hEvent);
            if (!ReadFile(h, r, sizeof r, nullptr, &o) && GetLastError() != ERROR_IO_PENDING) break;
            while (WaitForSingleObject(o.hEvent, 200) != WAIT_OBJECT_0)
                if (g_stop || GetTickCount64() - g_asked >= 10000) { CancelIoEx(h, &o); break; }
            if (!GetOverlappedResult(h, &o, &n, TRUE)) break;
            Pad p;
            if (!parse(m, r, n, p)) continue;
            std::lock_guard l(g_lock);
            g_seat[seat].pad = p, g_seat[seat].at = GetTickCount64();
        }
        CloseHandle(o.hEvent);
        CloseHandle(h);
    }
    std::lock_guard l(g_lock);
    g_seat[seat] = {};
}

inline void look_round(std::vector<std::thread>& readers)
{
    GUID id;
    HidD_GetHidGuid(&id);
    const HDEVINFO all = SetupDiGetClassDevsW(&id, nullptr, nullptr, DIGCF_PRESENT | DIGCF_DEVICEINTERFACE);
    if (all == INVALID_HANDLE_VALUE) return;
    SP_DEVICE_INTERFACE_DATA d{sizeof d};
    for (DWORD i = 0; !g_stop && SetupDiEnumDeviceInterfaces(all, nullptr, &id, i, &d); ++i) {
        DWORD need = 0;
        SetupDiGetDeviceInterfaceDetailW(all, &d, nullptr, 0, &need, nullptr);
        if (need < sizeof(SP_DEVICE_INTERFACE_DETAIL_DATA_W)) continue;
        std::vector<uint8_t> room(need);
        auto* detail = reinterpret_cast<SP_DEVICE_INTERFACE_DETAIL_DATA_W*>(room.data());
        detail->cbSize = sizeof *detail;
        if (!SetupDiGetDeviceInterfaceDetailW(all, &d, detail, need, nullptr, nullptr)) continue;
        const std::wstring path = detail->DevicePath;
        const HANDLE h = CreateFileW(path.c_str(), 0, FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr, OPEN_EXISTING, 0, nullptr); // only to ask what it is
        if (h == INVALID_HANDLE_VALUE) continue;
        HIDD_ATTRIBUTES a{sizeof a};
        Model m = HidD_GetAttributes(h, &a) ? model_of(a.VendorID, a.ProductID) : NONE;
        PHIDP_PREPARSED_DATA p = nullptr;
        if (m != NONE && HidD_GetPreparsedData(h, &p)) { // a controller has other parts as well
            HIDP_CAPS c{};
            if (HidP_GetCaps(p, &c) != HIDP_STATUS_SUCCESS || c.UsagePage != 1 || c.Usage != 5 && c.Usage != 4) m = NONE;
            HidD_FreePreparsedData(p);
        }
        CloseHandle(h);
        if (m == NONE) continue;
        std::lock_guard l(g_lock);
        int free = -1;
        bool known = false;
        for (int s = 0; s < kMost; ++s) {
            if (!g_seat[s].taken) { if (free < 0) free = s; }
            else known = known || g_seat[s].path == path;
        }
        if (known || free < 0) continue;
        g_seat[free] = {path, {}, 0, true};
        readers.emplace_back(follow, free, path, m);
    }
    SetupDiDestroyDeviceInfoList(all);
}

// The controllers that answer now. The first call starts the search, so the first answers come some milliseconds later.
struct Crew {
    std::thread boss;
    ~Crew() { stop(); }
    void start()
    {
        if (boss.joinable()) return;
        boss = std::thread([] {
            std::vector<std::thread> readers;
            while (!g_stop) {
                if (GetTickCount64() - g_asked < 5000) look_round(readers);
                for (int i = 0; i < 15 && !g_stop; ++i) Sleep(100);
            }
            for (auto& t : readers) t.join();
        });
    }
    void stop() // from the plugin's shutdown, never while Windows unloads the file
    {
        g_stop = true;
        if (boss.joinable()) boss.join();
    }
};
inline Crew* g_crew = nullptr; // not destroyed by itself: threads can not be waited for then
inline int read(Pad* out, int most)
{
    const ULONGLONG t = GetTickCount64();
    g_asked = t;
    if (!g_crew && !g_stop) (g_crew = new Crew)->start();
    std::lock_guard l(g_lock);
    int n = 0;
    for (auto& s : g_seat) if (s.taken && s.at && t - s.at < kStale && n < most) out[n++] = s.pad;
    return n;
}
inline void stop() { g_stop = true; if (g_crew) g_crew->stop(), delete g_crew, g_crew = nullptr; }

} // namespace hidkol
