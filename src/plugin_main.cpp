#include "reframework/API.h"
#include "steam_presence.hpp"

#include <windows.h>

#include <atomic>
#include <chrono>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <mutex>
#include <sstream>
#include <string>
#include <thread>

namespace {

using namespace mhwilds_presence;
namespace fs = std::filesystem;

constexpr const char* kPluginVersion = "1.3.0";
constexpr const char* kDefaultGameTitle = "Monster Hunter Wilds";

std::atomic<bool> g_running{false};
std::atomic<bool> g_started{false};
std::thread g_worker;
std::mutex g_log_mutex;
fs::path g_data_dir;
fs::path g_log_path;
const REFrameworkPluginFunctions* g_ref_fns = nullptr;

std::string CurrentTimeStamp() {
    SYSTEMTIME st{};
    GetLocalTime(&st);
    char buf[32];
    std::snprintf(buf, sizeof(buf), "%02u:%02u:%02u.%03u",
                  st.wHour, st.wMinute, st.wSecond, st.wMilliseconds);
    return buf;
}

void WriteLog(const std::string& msg) {
    std::lock_guard<std::mutex> lock(g_log_mutex);
    if (!g_log_path.empty()) {
        std::ofstream ofs(g_log_path, std::ios::app | std::ios::binary);
        if (ofs.is_open()) {
            ofs << "[" << CurrentTimeStamp() << "] " << msg << "\n";
        }
    }
    if (g_ref_fns && g_ref_fns->log_info) {
        g_ref_fns->log_info("[MHWildsSteamPresence] %s", msg.c_str());
    }
}

std::string JsonEscape(const std::string& s) {
    std::string out;
    out.reserve(s.size() + 8);
    for (unsigned char c : s) {
        switch (c) {
            case '\"': out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\b': out += "\\b"; break;
            case '\f': out += "\\f"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if (c < 0x20) {
                    char hex[8];
                    std::snprintf(hex, sizeof(hex), "\\u%04x", c);
                    out += hex;
                } else {
                    out.push_back(static_cast<char>(c));
                }
                break;
        }
    }
    return out;
}

void AppendUtf8Codepoint(std::string& out, uint32_t cp) {
    if (cp <= 0x7F) {
        out.push_back(static_cast<char>(cp));
    } else if (cp <= 0x7FF) {
        out.push_back(static_cast<char>(0xC0 | (cp >> 6)));
        out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
    } else if (cp <= 0xFFFF) {
        out.push_back(static_cast<char>(0xE0 | (cp >> 12)));
        out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
        out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
    } else if (cp <= 0x10FFFF) {
        out.push_back(static_cast<char>(0xF0 | (cp >> 18)));
        out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
        out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
        out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
    }
}

bool ParseHex4(const std::string& s, size_t pos, uint32_t& out) {
    if (pos + 4 > s.size()) {
        return false;
    }
    uint32_t v = 0;
    for (size_t i = 0; i < 4; ++i) {
        char c = s[pos + i];
        v <<= 4;
        if (c >= '0' && c <= '9') v |= static_cast<uint32_t>(c - '0');
        else if (c >= 'a' && c <= 'f') v |= static_cast<uint32_t>(c - 'a' + 10);
        else if (c >= 'A' && c <= 'F') v |= static_cast<uint32_t>(c - 'A' + 10);
        else return false;
    }
    out = v;
    return true;
}

bool FindJsonKey(const std::string& json, const std::string& key, size_t& value_pos) {
    const std::string needle = "\"" + key + "\"";
    size_t pos = 0;
    while ((pos = json.find(needle, pos)) != std::string::npos) {
        size_t p = pos + needle.size();
        while (p < json.size() && (json[p] == ' ' || json[p] == '\t' || json[p] == '\r' || json[p] == '\n')) {
            ++p;
        }
        if (p < json.size() && json[p] == ':') {
            ++p;
            while (p < json.size() && (json[p] == ' ' || json[p] == '\t' || json[p] == '\r' || json[p] == '\n')) {
                ++p;
            }
            value_pos = p;
            return true;
        }
        pos += needle.size();
    }
    return false;
}

bool ExtractJsonString(const std::string& json, const std::string& key, std::string& out) {
    size_t p = 0;
    if (!FindJsonKey(json, key, p) || p >= json.size() || json[p] != '\"') {
        return false;
    }
    ++p;
    std::string res;
    while (p < json.size()) {
        char c = json[p++];
        if (c == '\"') {
            out = std::move(res);
            return true;
        }
        if (c == '\\' && p < json.size()) {
            char esc = json[p++];
            switch (esc) {
                case '\"': res.push_back('\"'); break;
                case '\\': res.push_back('\\'); break;
                case '/': res.push_back('/'); break;
                case 'b': res.push_back('\b'); break;
                case 'f': res.push_back('\f'); break;
                case 'n': res.push_back('\n'); break;
                case 'r': res.push_back('\r'); break;
                case 't': res.push_back('\t'); break;
                case 'u': {
                    uint32_t cp = 0;
                    if (ParseHex4(json, p, cp)) {
                        p += 4;
                        if (cp >= 0xD800 && cp <= 0xDBFF && p + 6 <= json.size() &&
                            json[p] == '\\' && json[p + 1] == 'u') {
                            uint32_t low = 0;
                            if (ParseHex4(json, p + 2, low) && low >= 0xDC00 && low <= 0xDFFF) {
                                p += 6;
                                cp = 0x10000 + (((cp - 0xD800) << 10) | (low - 0xDC00));
                            }
                        }
                        AppendUtf8Codepoint(res, cp);
                    }
                    break;
                }
                default: res.push_back(esc); break;
            }
        } else {
            res.push_back(c);
        }
    }
    return false;
}

bool ExtractJsonBool(const std::string& json, const std::string& key, bool& out) {
    size_t p = 0;
    if (!FindJsonKey(json, key, p)) {
        return false;
    }
    if (json.compare(p, 4, "true") == 0) {
        out = true;
        return true;
    }
    if (json.compare(p, 5, "false") == 0) {
        out = false;
        return true;
    }
    return false;
}

bool ExtractJsonInt(const std::string& json, const std::string& key, int64_t& out) {
    size_t p = 0;
    if (!FindJsonKey(json, key, p) || p >= json.size()) {
        return false;
    }
    bool neg = false;
    if (json[p] == '-') {
        neg = true;
        ++p;
    }
    if (p >= json.size() || json[p] < '0' || json[p] > '9') {
        return false;
    }
    int64_t v = 0;
    while (p < json.size() && json[p] >= '0' && json[p] <= '9') {
        v = v * 10 + (json[p] - '0');
        ++p;
    }
    out = neg ? -v : v;
    return true;
}

struct DesiredState {
    bool enabled = true;
    bool clear_rich_presence = false;
    int64_t poll_ms = 500;
    std::string title;
    std::string default_title = kDefaultGameTitle;
};

bool LoadDesiredState(const fs::path& path, DesiredState& out) {
    std::ifstream ifs(path, std::ios::binary);
    if (!ifs.is_open()) {
        return false;
    }
    std::ostringstream ss;
    ss << ifs.rdbuf();
    const std::string content = ss.str();
    if (content.empty()) {
        return false;
    }

    DesiredState parsed{};
    ExtractJsonBool(content, "enabled", parsed.enabled);
    ExtractJsonBool(content, "clear_rich_presence", parsed.clear_rich_presence);
    ExtractJsonInt(content, "poll_ms", parsed.poll_ms);
    ExtractJsonString(content, "title", parsed.title);
    ExtractJsonString(content, "default_title", parsed.default_title);
    if (parsed.default_title.empty()) {
        parsed.default_title = kDefaultGameTitle;
    }
    if (parsed.poll_ms < 200) parsed.poll_ms = 200;
    if (parsed.poll_ms > 10000) parsed.poll_ms = 10000;

    out = std::move(parsed);
    return true;
}

bool GetFileStamp(const fs::path& path, uint64_t& stamp, uint64_t& size) {
    WIN32_FILE_ATTRIBUTE_DATA fad{};
    if (!GetFileAttributesExW(path.c_str(), GetFileExInfoStandard, &fad)) {
        return false;
    }
    stamp = (static_cast<uint64_t>(fad.ftLastWriteTime.dwHighDateTime) << 32) |
            fad.ftLastWriteTime.dwLowDateTime;
    size = (static_cast<uint64_t>(fad.nFileSizeHigh) << 32) | fad.nFileSizeLow;
    return true;
}

void WriteStatusFile(const fs::path& path,
                     bool ready,
                     uint64_t steam_id,
                     uint64_t app_id,
                     uint64_t displayed_app_id,
                     uint64_t lobby_steam_id,
                     const std::string& desired_title,
                     const std::string& submitted_title,
                     const std::string& confirmed_title,
                     int repair_count,
                     const std::string& last_error) {
    std::ostringstream os;
    os << "{\n"
       << "  \"plugin_version\": \"" << kPluginVersion << "\",\n"
       << "  \"ready\": " << (ready ? "true" : "false") << ",\n"
       << "  \"steam_id\": \"" << steam_id << "\",\n"
       << "  \"app_id\": " << app_id << ",\n"
       << "  \"displayed_app_id\": " << displayed_app_id << ",\n"
       << "  \"lobby_steam_id\": \"" << lobby_steam_id << "\",\n"
       << "  \"desired_title\": \"" << JsonEscape(desired_title) << "\",\n"
       << "  \"submitted_title\": \"" << JsonEscape(submitted_title) << "\",\n"
       << "  \"confirmed_title\": \"" << JsonEscape(confirmed_title) << "\",\n"
       << "  \"repair_count\": " << repair_count << ",\n"
       << "  \"last_error\": \"" << JsonEscape(last_error) << "\",\n"
       << "  \"pid\": " << GetCurrentProcessId() << "\n"
       << "}\n";

    const fs::path tmp = path.wstring() + L".tmp";
    {
        std::ofstream ofs(tmp, std::ios::binary | std::ios::trunc);
        if (!ofs.is_open()) {
            return;
        }
        const std::string data = os.str();
        ofs.write(data.data(), static_cast<std::streamsize>(data.size()));
    }
    MoveFileExW(tmp.c_str(), path.c_str(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH);
}

fs::path ResolveDataDirectory() {
    wchar_t exe_path[MAX_PATH]{};
    const DWORD len = GetModuleFileNameW(nullptr, exe_path, MAX_PATH);
    if (len == 0 || len >= MAX_PATH) {
        return fs::current_path() / L"reframework" / L"data" / L"MHWildsSteamPresence";
    }
    return fs::path(exe_path).parent_path() / L"reframework" / L"data" / L"MHWildsSteamPresence";
}

void WorkerLoop() {
    g_data_dir = ResolveDataDirectory();
    std::error_code ec;
    fs::create_directories(g_data_dir, ec);
    g_log_path = g_data_dir / L"plugin.log";

    const fs::path desired_path = g_data_dir / L"desired.json";
    const fs::path status_path = g_data_dir / L"status.json";

    WriteLog(std::string("=== MHWildsSteamPresence v") + kPluginVersion + " ===");

    SteamPresenceClient steam(kMHWildsAppId);
    steam.SetLogger([](const std::string& m) { WriteLog(m); });

    DesiredState desired{};
    uint64_t last_file_stamp = 0;
    uint64_t last_file_size = 0;
    bool has_desired_file = false;

    std::string active_desired_title;
    std::string submitted_title;
    std::string confirmed_title;
    bool confirmed = false;
    bool was_enabled = true;
    int repair_count = 0;

    auto now_ms = []() -> int64_t {
        return std::chrono::duration_cast<std::chrono::milliseconds>(
                   std::chrono::steady_clock::now().time_since_epoch())
            .count();
    };

    int64_t last_init_attempt = 0;
    int64_t last_submit_ms = 0;
    int64_t last_cache_check_ms = 0;
    int64_t last_status_write_ms = 0;
    std::string last_status_sig;

    auto flush_status = [&](bool force) {
        const uint64_t displayed_app = steam.IsReady() ? steam.GetLocalDisplayedAppId() : 0;
        const uint64_t lobby_id = steam.IsReady() ? steam.GetLocalLobbySteamId() : 0;
        const std::string sig = std::string(steam.IsReady() ? "1" : "0") + "|" +
                                std::to_string(displayed_app) + "|" +
                                std::to_string(lobby_id) + "|" +
                                active_desired_title + "|" +
                                submitted_title + "|" +
                                confirmed_title + "|" +
                                std::to_string(repair_count) + "|" +
                                steam.LastError();
        const int64_t t = now_ms();
        if (force || sig != last_status_sig || (t - last_status_write_ms) >= 5000) {
            WriteStatusFile(status_path,
                            steam.IsReady(),
                            steam.SteamId(),
                            steam.AppId(),
                            displayed_app,
                            lobby_id,
                            active_desired_title,
                            submitted_title,
                            confirmed_title,
                            repair_count,
                            steam.LastError());
            last_status_sig = sig;
            last_status_write_ms = t;
        }
    };

    flush_status(true);

    while (g_running.load(std::memory_order_acquire)) {
        const int64_t t = now_ms();

        uint64_t stamp = 0, fsize = 0;
        if (GetFileStamp(desired_path, stamp, fsize)) {
            if (!has_desired_file || stamp != last_file_stamp || fsize != last_file_size) {
                DesiredState next{};
                if (LoadDesiredState(desired_path, next)) {
                    desired = std::move(next);
                    last_file_stamp = stamp;
                    last_file_size = fsize;
                    has_desired_file = true;

                    if (desired.enabled && !desired.title.empty()) {
                        const std::string next_title = TruncateUtf8Bytes(desired.title, kSteamExtraInfoMaxBytes);
                        if (next_title != active_desired_title) {
                            active_desired_title = next_title;
                            confirmed = false;
                            WriteLog("desired title changed: '" + active_desired_title + "'");
                        }
                    } else if (!desired.enabled && was_enabled) {
                        active_desired_title.clear();
                        confirmed = false;
                        WriteLog("presence disabled; restoring default title");
                        if (steam.IsReady()) {
                            steam.SetGameTitle(desired.default_title);
                            submitted_title = desired.default_title;
                            last_submit_ms = t;
                        }
                    }
                    was_enabled = desired.enabled;
                }
            }
        }

        if (!steam.IsReady()) {
            if (t - last_init_attempt >= 3000) {
                last_init_attempt = t;
                if (steam.Initialize()) {
                    submitted_title.clear();
                    confirmed_title.clear();
                    confirmed = false;
                }
                flush_status(false);
            }
        } else {
            steam.PumpCallbacks();

            if (desired.enabled && !active_desired_title.empty()) {
                if (submitted_title != active_desired_title) {
                    const uint64_t lobby_id = steam.GetLocalLobbySteamId();
                    if (steam.SetGameTitle(active_desired_title)) {
                        if (desired.clear_rich_presence) {
                            steam.UploadRichPresence({});
                        }
                        submitted_title = active_desired_title;
                        confirmed = false;
                        last_submit_ms = t;
                        if (lobby_id != 0) {
                            WriteLog("submitted title: '" + submitted_title + "' (preserved Steam lobby=" +
                                     std::to_string(lobby_id) + ")");
                        } else {
                            WriteLog("submitted title: '" + submitted_title + "'");
                        }
                    }
                    flush_status(false);
                }

                if (!submitted_title.empty() && (t - last_cache_check_ms) >= 800) {
                    last_cache_check_ms = t;
                    const uint64_t cached_app = steam.GetLocalDisplayedAppId();
                    const std::string cached_title = steam.GetLocalDisplayedTitle();

                    if (cached_app == kMHWildsAppId) {
                        if (cached_title == submitted_title) {
                            if (!confirmed) {
                                confirmed = true;
                                confirmed_title = cached_title;
                                WriteLog("confirmed Steam title: '" + confirmed_title + "'");
                            }
                        } else if (!cached_title.empty() && cached_title != desired.default_title) {
                            // Steam accepted our custom presence, possibly normalizing fullwidth punctuation
                            // or applying its text filter (e.g. '（1/4）' -> '(1/4)' or '**').
                            if (!confirmed || confirmed_title != cached_title) {
                                confirmed = true;
                                confirmed_title = cached_title;
                                WriteLog("confirmed Steam title (normalized by Steam): '" + confirmed_title + "'");
                            }
                        } else {
                            confirmed_title = cached_title;
                            // Only repair when Steam actually reverted back to the plain default game name or empty
                            const bool reverted_plain = confirmed && (cached_title == desired.default_title || cached_title.empty());
                            const bool stale_unconfirmed = !confirmed && (t - last_submit_ms) >= 6000;
                            if (reverted_plain || stale_unconfirmed) {
                                if (steam.SetGameTitle(active_desired_title)) {
                                    if (desired.clear_rich_presence) {
                                        steam.UploadRichPresence({});
                                    }
                                    ++repair_count;
                                    last_submit_ms = t;
                                    confirmed = false;
                                    WriteLog("restored title after Steam plain-name override (repair " +
                                             std::to_string(repair_count) + "): '" + active_desired_title + "'");
                                }
                            }
                        }
                    }
                    flush_status(false);
                }
            }
        }

        const int sleep_total = 200;
        for (int elapsed = 0; elapsed < sleep_total && g_running.load(std::memory_order_acquire); elapsed += 50) {
            Sleep(50);
        }
    }

    if (steam.IsReady() && !submitted_title.empty() && submitted_title != desired.default_title) {
        steam.SetGameTitle(desired.default_title);
        steam.PumpCallbacks();
    }
    steam.Shutdown();
    WriteLog("worker thread exiting");
}

void StartWorker() {
    bool expected = false;
    if (!g_started.compare_exchange_strong(expected, true)) {
        return;
    }
    g_running.store(true, std::memory_order_release);
    g_worker = std::thread(WorkerLoop);
}

void StopWorker() {
    if (!g_started.load(std::memory_order_acquire)) {
        return;
    }
    g_running.store(false, std::memory_order_release);
    if (g_worker.joinable()) {
        g_worker.join();
    }
    g_started.store(false, std::memory_order_release);
}

} // namespace

extern "C" __declspec(dllexport) void reframework_plugin_required_version(REFrameworkPluginVersion* version) {
    if (!version) {
        return;
    }
    version->major = REFRAMEWORK_PLUGIN_VERSION_MAJOR;
    version->minor = REFRAMEWORK_PLUGIN_VERSION_MINOR;
    version->patch = REFRAMEWORK_PLUGIN_VERSION_PATCH;
    version->game_name = nullptr;
}

extern "C" __declspec(dllexport) bool reframework_plugin_initialize(const REFrameworkPluginInitializeParam* param) {
    if (param && param->functions) {
        g_ref_fns = param->functions;
    }
    StartWorker();
    return true;
}

BOOL APIENTRY DllMain(HMODULE module, DWORD reason, LPVOID reserved) {
    switch (reason) {
        case DLL_PROCESS_ATTACH:
            DisableThreadLibraryCalls(module);
            break;
        case DLL_PROCESS_DETACH:
            if (reserved == nullptr) {
                StopWorker();
            } else {
                g_running.store(false, std::memory_order_release);
            }
            break;
        default:
            break;
    }
    return TRUE;
}
