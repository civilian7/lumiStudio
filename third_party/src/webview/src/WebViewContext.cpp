/*
 * WebViewContext.cpp - WebView2 instance implementation
 */

#include "WebViewContext.h"
#include <shlwapi.h>
#include <fstream>
#include <algorithm>
#include <cwctype>
#include <cmath>

#pragma comment(lib, "shlwapi.lib")

/* 교차 출처 제한(web security). 기본은 끔 — 이 DLL 의 옛 동작이다.
   주의: <b>한 번 환경을 만들면 굳는다</b>(g_browserArgsFrozen) — 브라우저 인자는 환경마다 한 번 정해진다. */
static bool g_webSecurityEnabled = false;
static bool g_browserArgsFrozen = false;

bool SetWebSecurityEnabled(bool enabled) {
    if (g_browserArgsFrozen) return false;
    g_webSecurityEnabled = enabled;
    return true;
}

/* 주의: <b>환경변수(WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS)로 넘기지 않는다.</b> 예전에는 그렇게
   했는데, 환경변수는 <b>프로세스 전체</b>의 것이라 ①같은 프로세스의 다른 WebView2(VCL
   TEdgeBrowser 등)까지 web security 가 꺼지고 ②앱이 띄우는 <b>자식 프로세스에도 상속</b>됐다.
   환경 옵션(put_AdditionalBrowserArguments)은 이 DLL 이 만든 환경에만 먹는다.
   주의: 같은 사용자 데이터 폴더를 쓰는 환경은 인자가 같아야 한다 — 다르면 환경 생성이 실패한다.
   앱마다 WebView_SetWebSecurityEnabled 를 다르게 주면서 폴더를 공유하지 말 것.
   webSecurity: 교차 출처 제한을 켤지. 공용 환경은 g_webSecurityEnabled, 격리 환경은 늘 true. */
static std::wstring BuildBrowserArgs(bool webSecurity) {
    /* --disable-backgrounding-occluded-windows / --disable-renderer-backgrounding:
       풀 에디터는 화면 밖 파킹 창(-3000,-3000)에서 editor.html 을 로드한다.
       이 플래그가 없으면 Chromium 이 창을 occluded 로 판단해 렌더러를 백그라운드
       스로틀링 → 초기 로드가 ~150ms 에서 ~2000ms 로 늘어진다.
       --disable-background-timer-throttling: 백그라운드 페이지 타이머 스로틀 해제.

       주의: <b>--host-resolver-rules 를 여기 얹지 않은 까닭</b>: 이름 해석의 2초 지연
       (LOCAL_URL_PREFIX 주석)을 이것으로 덮을 수도 있지만, 그러면 이 DLL 을 쓰는 <b>모든</b>
       페이지의 이름 해석을 바꾸게 된다. 주소 체계를 고쳐 지연이 <b>생기지 않게</b> 하는 쪽이
       범위가 좁다. */
    std::wstring args =
        L"--disable-backgrounding-occluded-windows "
        L"--disable-renderer-backgrounding "
        L"--disable-background-timer-throttling";

    if (!webSecurity) {
        args += L" --disable-web-security";
    }

    return args;
}

/* ---------- Global environment cache ---------- */

static ComPtr<ICoreWebView2Environment> g_cachedEnv;
static bool g_envRequested = false;
static HANDLE g_envEvent = nullptr;
static std::wstring g_userDataFolder;

/* Fast-shutdown flag — WebView_BeginShutdown() 으로 set. 설정 시
   WebViewContext 소멸자는 controller->Close() 동기 대기를 건너뛴다. */
bool g_fastShutdown = false;

/* ---------- Zombie 방지: Job Object ----------
   Windows 는 부모 프로세스 종료 시 자식을 자동 종료하지 않는다. fast-shutdown
   에서 ComPtr 을 Detach() 로 누수시키면 WebView2 브라우저/렌더러 프로세스가
   msedgewebview2.exe 좀비로 남는다. 브라우저 프로세스를 KILL_ON_JOB_CLOSE Job
   에 묶으면, 호스트(DataChat.exe) 가 정상/비정상 종료될 때 OS 가 Job 의 마지막
   핸들을 닫으며 브라우저 + 자식 렌더러를 일괄 종료한다. */
static HANDLE g_killJob = nullptr;
static UINT32 g_boundBrowserPid = 0;

static void EnsureKillJob() {
    if (g_killJob) return;
    g_killJob = CreateJobObjectW(nullptr, nullptr);
    if (g_killJob) {
        JOBOBJECT_EXTENDED_LIMIT_INFORMATION info = {};
        info.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
        SetInformationJobObject(g_killJob, JobObjectExtendedLimitInformation,
            &info, sizeof(info));
    }
}

/* WebView2 브라우저 프로세스를 kill-on-close Job 에 바인딩. 모든 WebView2 가
   환경을 공유하므로 브라우저 프로세스는 1개 — 최초 1회만 실제 바인딩한다.
   브라우저의 자식 렌더러는 바인딩 이후 생성되어 자동으로 같은 Job 에 속한다. */
static void BindBrowserProcessToKillJob(UINT32 pid) {
    if (!pid || pid == g_boundBrowserPid) return;
    EnsureKillJob();
    if (!g_killJob) return;
    HANDLE hProc = OpenProcess(PROCESS_SET_QUOTA | PROCESS_TERMINATE, FALSE, pid);
    if (hProc) {
        if (AssignProcessToJobObject(g_killJob, hProc)) {
            g_boundBrowserPid = pid;
            wchar_t buf[96];
            wsprintfW(buf, L"[WebView] Browser process %lu bound to kill-job", pid);
            OutputDebugStringW(buf);
        }
        CloseHandle(hProc);
    }
}

std::wstring GetDllBasePath() {
    wchar_t dllPath[MAX_PATH] = {};
    HMODULE hModule = nullptr;
    GetModuleHandleExW(
        GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
        reinterpret_cast<LPCWSTR>(&WebView_GetVersion),
        &hModule
    );
    GetModuleFileNameW(hModule, dllPath, MAX_PATH);
    PathRemoveFileSpecW(dllPath);
    return std::wstring(dllPath);
}

static DWORD g_preInitTick = 0;

/* 주의: 번들/리소스를 서빙할 사용자 정의 스킴을 환경에 등록한다 — 이것이 2초를 없앤다.
   `https://…` 로 서빙하면 가로채기 전에 호스트 이름 해석을 먼저 기다리는데, 사용자 정의
   스킴은 <b>해석 자체가 없다</b>(근거·실측은 WebViewContext.h 의 LOCAL_URL_PREFIX 주석).
   주의: TreatAsSecure: 페이지가 안전한 출처로 인정돼야 CSP·모듈 스크립트·클립보드 API 가
   http(s) 와 같이 동작한다. HasAuthorityComponent: `scres://local/...` 처럼 호스트 자리를
   쓰므로 켠다(끄면 경로 파싱이 달라져 접두어 비교가 어긋난다). */
static ComPtr<ICoreWebView2EnvironmentOptions> MakeEnvOptionsWithArgs(const std::wstring& args) {
    auto options = Microsoft::WRL::Make<CoreWebView2EnvironmentOptions>();

    options->put_AdditionalBrowserArguments(args.c_str());

    ComPtr<ICoreWebView2EnvironmentOptions4> options4;
    if (FAILED(options.As(&options4)) || !options4) {
        /* 런타임이 너무 낡아 사용자 정의 스킴을 못 받는다 — 옵션 없이 가고, 소비자는
           구형 https://local 로 떨어진다(느리지만 동작한다). */
        OutputDebugStringW(L"[WebView] ICoreWebView2EnvironmentOptions4 없음 — 사용자 정의 스킴 등록 생략");
        return options;
    }

    static auto scheme = Microsoft::WRL::Make<CoreWebView2CustomSchemeRegistration>(SCRES_SCHEME);
    scheme->put_TreatAsSecure(TRUE);
    scheme->put_HasAuthorityComponent(TRUE);

    ICoreWebView2CustomSchemeRegistration* regs[] = { scheme.Get() };
    options4->SetCustomSchemeRegistrations(1, regs);

    return options;
}

/* 공용 환경의 옵션. 주의: 여기서 굳힌다 — 이 뒤로는 WebView_SetWebSecurityEnabled 가 늦다. */
static ComPtr<ICoreWebView2EnvironmentOptions> MakeEnvOptions() {
    g_browserArgsFrozen = true;
    return MakeEnvOptionsWithArgs(BuildBrowserArgs(g_webSecurityEnabled));
}

/* ---------- 격리 환경 (WebView_CreateIsolated) ----------

   주의: 공용 환경은 기본이 --disable-web-security 다 — 미리보기 등 우리 페이지가 그 꺼진 상태에
   기대고 있다. 그 환경에 외부 사이트를 띄우면 그 페이지가 교차 출처 요청으로 localhost·사내망
   응답을 <b>읽을 수 있다</b>. 그래서 외부 사이트용으로 교차 출처 제한을 켠 환경을 <b>따로</b> 둔다.
   주의: 폴더마다 하나다 — 같은 사용자 데이터 폴더의 환경끼리 인자가 다르면 생성이 실패하므로
   공용 환경과 폴더를 나눠 쓰는 것이 전제다(호출측이 다른 폴더를 주고, 같으면 거절한다).
   주의: 예열 풀은 쓰지 않는다 — 풀의 컨트롤러는 공용 환경의 것이다. */
static std::vector<std::pair<std::wstring, ComPtr<ICoreWebView2Environment>>> g_isolatedEnvs;

/* 폴더 비교용 키 — 대소문자와 끝 역슬래시를 무시한다. */
static std::wstring FolderKey(const std::wstring& folder) {
    std::wstring key = folder;
    std::replace(key.begin(), key.end(), L'/', L'\\');
    while (key.size() > 3 && key.back() == L'\\') key.pop_back();
    std::transform(key.begin(), key.end(), key.begin(),
        [](wchar_t c) { return (wchar_t)std::towlower(c); });
    return key;
}

static ComPtr<ICoreWebView2Environment> FindIsolatedEnv(const std::wstring& key) {
    for (auto& e : g_isolatedEnvs) {
        if (e.first == key) return e.second;
    }
    return nullptr;
}

/* 이 폴더가 공용 환경의 폴더인가 — 지정 폴더(g_userDataFolder)와 실제 환경의 폴더 둘 다 본다. */
static bool IsSharedEnvFolder(const std::wstring& key) {
    if (!g_userDataFolder.empty() && FolderKey(g_userDataFolder) == key) return true;
    if (FolderKey(GetDllBasePath() + L"\\cache") == key) return true;

    if (g_cachedEnv) {
        ComPtr<ICoreWebView2Environment7> env7;
        if (SUCCEEDED(g_cachedEnv.As(&env7)) && env7) {
            LPWSTR raw = nullptr;
            env7->get_UserDataFolder(&raw);
            std::wstring folder = raw ? raw : L"";
            if (raw) CoTaskMemFree(raw);
            if (!folder.empty() && FolderKey(folder) == key) return true;
        }
    }
    return false;
}

/* 환경 생성 완료를 기다리는 동안의 상태. 주의: 시간 초과 뒤에 콜백이 와도 안전하게 shared_ptr 로 든다. */
struct IsolatedEnvWait {
    HANDLE event = nullptr;
    ComPtr<ICoreWebView2Environment> env;
    ~IsolatedEnvWait() { if (event) CloseHandle(event); }
};

static ComPtr<ICoreWebView2Environment> EnsureIsolatedEnv(const std::wstring& folder, DWORD timeoutMs) {
    std::wstring key = FolderKey(folder);
    auto found = FindIsolatedEnv(key);
    if (found) return found;

    auto wait = std::make_shared<IsolatedEnvWait>();
    wait->event = CreateEventW(nullptr, TRUE, FALSE, nullptr);
    if (!wait->event) return nullptr;

    HRESULT hr = CreateCoreWebView2EnvironmentWithOptions(
        nullptr,
        folder.c_str(),
        MakeEnvOptionsWithArgs(BuildBrowserArgs(true)).Get(),
        Callback<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>(
            [wait](HRESULT hr, ICoreWebView2Environment* env) -> HRESULT {
                if (SUCCEEDED(hr) && env) wait->env = env;
                SetEvent(wait->event);
                return S_OK;
            }
        ).Get()
    );
    if (FAILED(hr)) return nullptr;

    PumpWaitForEvent(wait->event, timeoutMs);
    if (!wait->env) {
        OutputDebugStringW(L"[WebView] CreateIsolated: 격리 환경을 만들지 못했다");
        return nullptr;
    }

    /* 기다리는 사이 재진입한 다른 생성이 먼저 등록했으면 그것을 쓴다(같은 폴더·같은 인자라 같은 브라우저다). */
    found = FindIsolatedEnv(key);
    if (found) return found;

    g_isolatedEnvs.emplace_back(key, wait->env);
    return wait->env;
}

void PreInitializeEnvironment(const wchar_t* userDataFolder) {
    if (g_envRequested) return;
    g_envRequested = true;
    g_preInitTick = GetTickCount();

    if (userDataFolder && userDataFolder[0]) {
        g_userDataFolder = userDataFolder;
    }
    else {
        g_userDataFolder = GetDllBasePath() + L"\\cache";
    }

    g_envEvent = CreateEventW(nullptr, TRUE, FALSE, nullptr);


    CreateCoreWebView2EnvironmentWithOptions(
        nullptr,
        g_userDataFolder.c_str(),
        MakeEnvOptions().Get(),
        Callback<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>(
            [](HRESULT hr, ICoreWebView2Environment* env) -> HRESULT {
                if (SUCCEEDED(hr) && env) {
                    g_cachedEnv = env;
                    DWORD elapsed = GetTickCount() - g_preInitTick;
                    wchar_t buf[128];
                    wsprintfW(buf, L"[WebView] Environment ready (%lu ms)", elapsed);
                    OutputDebugStringW(buf);
                }
                if (g_envEvent) SetEvent(g_envEvent);
                return S_OK;
            }
        ).Get()
    );
}

ComPtr<ICoreWebView2Environment> GetCachedEnvironment() {
    return g_cachedEnv;
}

/* ---------- 예열 컨트롤러 풀 (근거·실측은 WebViewContext.h) ---------- */

static const UINT WM_SC_WARM_TAKEN  = WM_APP + 0x31;
static const UINT WM_SC_WARM_REFILL = WM_APP + 0x32;
static const UINT WM_SC_GIVE_BACK = WM_APP + 0x35;    /* 보관 창이 받은 활성화를 돌려준다. lp: 그 전의 창 */

static HWND g_parkHwnd = nullptr;
static std::vector<ComPtr<ICoreWebView2Controller>> g_warmPool;
static int  g_warmTarget = 0;
static int  g_warmInFlight = 0;

/* 꺼낸 컨트롤러를 받을 컨텍스트와, 그 사이 죽었는지 알려 줄 표식. */
struct WarmTake {
    WebViewContext* ctx;
    std::shared_ptr<std::atomic<bool>> alive;
    ComPtr<ICoreWebView2Controller> ctrl;
};

static void RefillWarmPool();

/* 보관 창이 활성 창이 되었다 — 그 전의 창(prev)에 돌려준다. 그 창이 그새 사라졌거나 숨었으면
   이 스레드의 창 가운데 맨 위의 쓸 수 있는 창. */
static void GiveActivationBack(HWND park, HWND prev) {
    if (GetActiveWindow() != park) return;    /* 그새 다른 창이 활성이 되었다 */

    auto usable = [park](HWND w) {
        return w && w != park && IsWindow(w) && IsWindowVisible(w) && IsWindowEnabled(w) &&
            GetWindowThreadProcessId(w, nullptr) == GetCurrentThreadId() &&
            !(GetWindowLongPtrW(w, GWL_EXSTYLE) & WS_EX_NOACTIVATE);
    };

    if (!usable(prev)) {
        prev = GetTopWindow(nullptr);
        while (prev && !usable(prev)) prev = GetWindow(prev, GW_HWNDNEXT);
    }
    if (prev) SetActiveWindow(prev);
}

static LRESULT CALLBACK ParkWndProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    /* 주의: WebView2 는 숨거나 닫힐 때 쥐고 있던 포커스를 부모 창에 넘긴다. 맡겨진 웹뷰의 부모는 이 창이라
       화면 밖의 창이 활성 창이 되고 키보드가 앱으로 오지 않는다. 브라우저 프로세스가 나중에 하는 일이라
       맡기기 전에 포커스를 옮겨 두는 것으로는 막지 못한다. 활성화 도중에 되돌리면 순서가 꼬이므로 부친다. */
    if (msg == WM_ACTIVATE && LOWORD(wp) != WA_INACTIVE) {
        PostMessageW(hwnd, WM_SC_GIVE_BACK, 0, lp);
        return 0;    /* DefWindowProc 은 여기서 포커스까지 가져온다 */
    }

    if (msg == WM_SC_GIVE_BACK) {
        GiveActivationBack(hwnd, (HWND)lp);
        return 0;
    }

    if (msg == WM_SC_WARM_TAKEN) {
        WarmTake* t = (WarmTake*)lp;
        /* 주의: 해제된 컨텍스트에 붙이지 않는다 — 꺼낸 뒤 이 메시지가 처리되기 전에
           호스트가 탭을 닫을 수 있다. */
        if (t->alive && t->alive->load()) {
            t->ctx->AdoptWarmController(t->ctrl.Get());
        }
        delete t;
        return 0;
    }

    if (msg == WM_SC_WARM_REFILL) {
        RefillWarmPool();
        return 0;
    }

    return DefWindowProcW(hwnd, msg, wp, lp);
}

/* 예열 컨트롤러가 붙어 있을 창. 화면 밖에 두고 작업표시줄·Alt+Tab 에서 숨긴다.
   주의: 보이는 창이어야 한다 — 숨긴 창에 붙이면 크로미움이 렌더러를 늦게 띄워 예열의
   뜻이 사라진다. 좌표를 -32000 으로 두어 어느 모니터에도 걸리지 않게 한다.
   주의: 비활성(WS_DISABLED)이어야 한다 — WS_EX_NOACTIVATE 는 마우스만 막는다. 대화상자가 닫힐 때
   윈도우가 이 창을 다음 활성 창으로 골라, 키보드가 앱으로 오지 않았다.
   주의: 판 200 부터 <b>모든 생성</b>이 이 창에서 낳으므로, 없거나 누가 부숴 버렸으면 다시 만든다.
   주의: 창은 만든 스레드에 묶인다 — 웹뷰는 STA 라 늘 메인(UI) 스레드에서만 만든다는 전제에 기댄다.
   만들지 못하면 nullptr — 부르는 쪽은 ParkOr 로 호스트 창에 물러난다. */
static HWND EnsureParkWindow() {
    if (g_parkHwnd && IsWindow(g_parkHwnd)) return g_parkHwnd;
    g_parkHwnd = nullptr;

    static const wchar_t* kClass = L"ScWebViewPark";
    static bool registered = false;
    if (!registered) {
        WNDCLASSEXW wc = {};
        wc.cbSize = sizeof(wc);
        wc.lpfnWndProc = ParkWndProc;
        wc.hInstance = GetModuleHandleW(nullptr);
        wc.lpszClassName = kClass;
        RegisterClassExW(&wc);
        registered = true;
    }

    g_parkHwnd = CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE, kClass, L"",
        WS_POPUP | WS_VISIBLE | WS_DISABLED, -32000, -32000, 800, 600,
        nullptr, nullptr, GetModuleHandleW(nullptr), nullptr);

    if (!g_parkHwnd) {
        wchar_t buf[128];
        wsprintfW(buf, L"[WebView] 보관 창을 만들지 못했다 (GetLastError=%lu)", GetLastError());
        OutputDebugStringW(buf);
    }

    return g_parkHwnd;
}

/* 컨트롤러를 낳을 창 — 보관 창, 그것을 못 만들었으면 호스트 창.
   주의: 호스트 창에서 낳으면 색·숨김을 입히기 전의 한 프레임이 비칠 수 있지만, 웹뷰가 아예 안 서는 것보다 낫다.
   OnWebViewCreated 의 put_ParentWindow 는 같은 창이라도 무해하다. */
static HWND ParkOr(HWND host) {
    HWND park = EnsureParkWindow();
    return park ? park : host;
}

static void RefillWarmPool() {
    auto env = GetCachedEnvironment();
    if (!env || g_warmTarget <= 0) return;

    HWND park = EnsureParkWindow();
    if (!park) return;

    while ((int)g_warmPool.size() + g_warmInFlight < g_warmTarget) {
        g_warmInFlight++;
        HRESULT hr = env->CreateCoreWebView2Controller(park,
            Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
                [](HRESULT hr, ICoreWebView2Controller* controller) -> HRESULT {
                    if (g_warmInFlight > 0) g_warmInFlight--;
                    if (SUCCEEDED(hr) && controller) {
                        g_warmPool.push_back(controller);
                    }
                    return S_OK;
                }
            ).Get());

        if (FAILED(hr)) {
            g_warmInFlight--;
            break;
        }
    }
}

void WebViewPrewarm(int count, const wchar_t* userDataFolder) {
    if (count < 0) count = 0;
    if (count > 4) count = 4;    /* 하나가 브라우저 프로세스 메모리를 쓴다 — 상한을 둔다 */

    g_warmTarget = count;
    if (count == 0) {
        WebViewClearWarmPool();
        return;
    }

    /* 환경이 없으면 먼저 만든다(이미 요청됐으면 그대로 둔다). */
    PreInitializeEnvironment(userDataFolder);

    if (!g_cachedEnv && g_envEvent) {
        PumpWaitForEvent(g_envEvent, 10000);
    }

    RefillWarmPool();
}

void WebViewClearWarmPool() {
    g_warmTarget = 0;

    for (auto& c : g_warmPool) {
        if (c) c->Close();
    }
    g_warmPool.clear();
}

/* ---------- Pump wait utility ---------- */

bool PumpWaitForEvent(HANDLE hEvent, DWORD timeoutMs) {
    DWORD startTick = GetTickCount();
    while (true) {
        DWORD elapsed = GetTickCount() - startTick;
        if (elapsed >= timeoutMs) return false;

        DWORD waitResult = MsgWaitForMultipleObjects(
            1, &hEvent, FALSE, timeoutMs - elapsed, QS_ALLINPUT
        );

        if (waitResult == WAIT_OBJECT_0) return true;
        if (waitResult == WAIT_OBJECT_0 + 1) {
            MSG msg;
            while (PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) {
                /* 주의: WM_QUIT 을 삼키면 애플리케이션이 <b>영영 끝나지 않는다</b>.
                 *
                 *   PM_REMOVE 는 WM_QUIT 도 큐에서 꺼내는데 DispatchMessage 는 그것으로
                 *   아무 일도 하지 않는다. 그러면 바깥의 진짜 메시지 루프(델파이 쪽
                 *   Application.Run)는 종료 신호를 <b>한 번도 보지 못한다</b> — 창은 다
                 *   닫혔는데 프로세스만 남아 도는 상태가 된다.
                 *
                 *   이 함수는 탐색·스크립트 실행마다 최대 10~30초를 도는 중첩 루프라,
                 *   그 사이에 사용자가 창을 닫으면 정확히 그 일이 벌어진다(사용자 신고
                 *   2026-09-10: 「종종 앱이 닫히지 않는다」).
                 *
                 *   처방은 둘이다: ①다시 넣어 바깥 루프가 보게 하고 ②기다리기를 그만둔다.
                 *   ②가 없으면 남은 시간만큼 종료가 늦어지고, 그 동안 해체되는 객체를
                 *   콜백이 계속 만진다. */
                if (msg.message == WM_QUIT) {
                    PostQuitMessage(static_cast<int>(msg.wParam));
                    return false;
                }

                TranslateMessage(&msg);
                DispatchMessageW(&msg);
            }
        }
        else {
            return false;
        }
    }
}

/* ---------- MIME type detection ---------- */

static const struct { const wchar_t* ext; const wchar_t* mime; } g_mimeTypes[] = {
    { L".html", L"text/html" },
    { L".htm",  L"text/html" },
    { L".js",   L"application/javascript" },
    { L".mjs",  L"application/javascript" },
    { L".css",  L"text/css" },
    { L".json", L"application/json" },
    { L".xml",  L"text/xml" },
    { L".svg",  L"image/svg+xml" },
    { L".png",  L"image/png" },
    { L".jpg",  L"image/jpeg" },
    { L".jpeg", L"image/jpeg" },
    { L".gif",  L"image/gif" },
    { L".ico",  L"image/x-icon" },
    { L".woff", L"font/woff" },
    { L".woff2",L"font/woff2" },
    { L".ttf",  L"font/ttf" },
    { L".txt",  L"text/plain" },
    { L".csv",  L"text/csv" },
    { L".pdf",  L"application/pdf" },
    { L".wasm", L"application/wasm" },
};

/* ---------- 미뤄 둔 대화상자·메뉴 ----------

   주의: <b>WebView2 이벤트 핸들러 안에서 모달을 띄우지 않는다.</b> 모달 루프가 이벤트 스택 위에
   얹히면 그 사이 호스트가 탭을 닫을 수 있고, 돌아온 핸들러는 해제된 컨텍스트 위에서 돈다
   (m_alive 선언부의 사고와 같은 모양). 그래서 deferral 을 잡고 <b>메시지로 미룬 뒤</b> 스택이
   풀린 자리에서 호스트 콜백을 부른다. 페이지 스크립트는 deferral 을 완료할 때까지 멈춰 있다.
   주의: 예열 파킹 창을 빌리지 않는다 — 그것은 화면 밖의 <b>보이는</b> 창이라 예열을 안 쓰는 앱에
   창을 하나 더 만들게 된다. 메시지 전용 창이면 충분하다. */

static const UINT WM_SC_SCRIPT_DIALOG = WM_APP + 0x33;
static const UINT WM_SC_CONTEXT_MENU  = WM_APP + 0x34;

struct DeferredUi {
    WebViewContext* ctx;
    std::shared_ptr<std::atomic<bool>> alive;
    ComPtr<IUnknown> args;
    ComPtr<ICoreWebView2Deferral> deferral;
};

static HWND g_uiHwnd = nullptr;

static LRESULT CALLBACK DeferredUiWndProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    if (msg == WM_SC_SCRIPT_DIALOG || msg == WM_SC_CONTEXT_MENU) {
        std::unique_ptr<DeferredUi> d(reinterpret_cast<DeferredUi*>(lp));
        bool live = d->alive && d->alive->load();

        if (msg == WM_SC_SCRIPT_DIALOG) {
            ComPtr<ICoreWebView2ScriptDialogOpeningEventArgs> a;
            if (live && SUCCEEDED(d->args.As(&a))) {
                d->ctx->RunScriptDialog(a.Get());
            }
        }
        else {
            ComPtr<ICoreWebView2ContextMenuRequestedEventArgs> a;
            if (SUCCEEDED(d->args.As(&a))) {
                if (live) {
                    d->ctx->RunContextMenu(a.Get());
                }
                else {
                    a->put_Handled(TRUE);
                }
            }
        }

        /* 주의: 죽었어도 <b>반드시</b> 완료한다 — 안 하면 그 페이지의 스크립트가 영영 멈춘다. */
        d->deferral->Complete();
        return 0;
    }

    return DefWindowProcW(hwnd, msg, wp, lp);
}

static HWND EnsureDeferredUiWindow() {
    if (g_uiHwnd) return g_uiHwnd;

    static const wchar_t* kClass = L"ScWebViewDeferredUi";
    static bool registered = false;
    if (!registered) {
        WNDCLASSEXW wc = {};
        wc.cbSize = sizeof(wc);
        wc.lpfnWndProc = DeferredUiWndProc;
        wc.hInstance = GetModuleHandleW(nullptr);
        wc.lpszClassName = kClass;
        RegisterClassExW(&wc);
        registered = true;
    }

    g_uiHwnd = CreateWindowExW(0, kClass, L"", 0, 0, 0, 0, 0,
        HWND_MESSAGE, nullptr, GetModuleHandleW(nullptr), nullptr);

    return g_uiHwnd;
}

/* 실패하면 false — 그때는 부른 쪽이 deferral 을 곧바로 완료해야 한다. */
static bool PostDeferredUi(UINT msg, WebViewContext* ctx, IUnknown* args,
                           ICoreWebView2Deferral* deferral) {
    HWND hwnd = EnsureDeferredUiWindow();
    if (!hwnd) return false;

    auto* d = new DeferredUi{ ctx, ctx->AliveToken(), args, deferral };
    if (!PostMessageW(hwnd, msg, 0, reinterpret_cast<LPARAM>(d))) {
        delete d;
        return false;
    }

    return true;
}

/* ---------- 옛 권한 허용 걷어내기 ----------

   주의: 2026-09-19 이전의 이 DLL 은 <b>어느 출처든 모든 권한을 묻지 않고 허용</b>했고, WebView2 는
   그 결정을 <b>프로필에 저장</b>한다. 판정 규칙을 고쳐도 한 번이라도 권한을 요청했던 외부 출처는
   이벤트 없이 저장된 허용을 계속 쓴다. 그래서 프로필마다 <b>한 번</b>, 저장된 허용을 모두
   DEFAULT 로 되돌린다(우리 페이지는 다음 요청 때 이벤트로 다시 허용된다).
   주의: 한 번만 하는 까닭: 그 뒤 사용자가 브라우저 질문에 답해 허용한 것은 지우면 안 된다.
   표식 파일이 사용자 데이터 폴더에 있으므로 폴더를 지우면 표식도 함께 사라진다(그때는 지울 것도 없다). */
static void PurgeLegacyPermissionGrants(ICoreWebView2* webview, ICoreWebView2Environment* env) {
    if (!webview || !env) return;

    ComPtr<ICoreWebView2Environment7> env7;
    if (FAILED(env->QueryInterface(IID_PPV_ARGS(&env7))) || !env7) return;

    LPWSTR folderRaw = nullptr;
    env7->get_UserDataFolder(&folderRaw);
    std::wstring folder = folderRaw ? folderRaw : L"";
    if (folderRaw) CoTaskMemFree(folderRaw);
    if (folder.empty()) return;

    std::wstring marker = folder + L"\\sc_permission_reset.v1";
    if (GetFileAttributesW(marker.c_str()) != INVALID_FILE_ATTRIBUTES) return;

    ComPtr<ICoreWebView2_13> wv13;
    if (FAILED(webview->QueryInterface(IID_PPV_ARGS(&wv13))) || !wv13) return;

    ComPtr<ICoreWebView2Profile> profile;
    ComPtr<ICoreWebView2Profile4> profile4;
    if (FAILED(wv13->get_Profile(&profile)) || !profile ||
        FAILED(profile.As(&profile4)) || !profile4) return;

    profile4->GetNonDefaultPermissionSettings(
        Callback<ICoreWebView2GetNonDefaultPermissionSettingsCompletedHandler>(
            [profile4, marker](HRESULT hr, ICoreWebView2PermissionSettingCollectionView* view) -> HRESULT {
                if (FAILED(hr) || !view) return S_OK;

                UINT32 count = 0;
                view->get_Count(&count);
                int reset = 0;

                for (UINT32 i = 0; i < count; ++i) {
                    ComPtr<ICoreWebView2PermissionSetting> setting;
                    if (FAILED(view->GetValueAtIndex(i, &setting)) || !setting) continue;

                    COREWEBVIEW2_PERMISSION_STATE state = COREWEBVIEW2_PERMISSION_STATE_DEFAULT;
                    setting->get_PermissionState(&state);
                    if (state != COREWEBVIEW2_PERMISSION_STATE_ALLOW) continue;

                    COREWEBVIEW2_PERMISSION_KIND kind = COREWEBVIEW2_PERMISSION_KIND_UNKNOWN_PERMISSION;
                    setting->get_PermissionKind(&kind);
                    LPWSTR origin = nullptr;
                    setting->get_PermissionOrigin(&origin);

                    if (origin) {
                        profile4->SetPermissionState(kind, origin, COREWEBVIEW2_PERMISSION_STATE_DEFAULT,
                            Callback<ICoreWebView2SetPermissionStateCompletedHandler>(
                                [](HRESULT) -> HRESULT { return S_OK; }).Get());
                        CoTaskMemFree(origin);
                        ++reset;
                    }
                }

                HANDLE h = CreateFileW(marker.c_str(), GENERIC_WRITE, 0, nullptr,
                    CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
                if (h != INVALID_HANDLE_VALUE) CloseHandle(h);

                wchar_t buf[128];
                wsprintfW(buf, L"[WebView] 저장된 권한 허용 %d건을 기본값으로 되돌렸다", reset);
                OutputDebugStringW(buf);
                return S_OK;
            }
        ).Get());
}

/* ---------- Construction / Destruction ---------- */

WebViewContext::WebViewContext() {}

WebViewContext::~WebViewContext() {
    /* 주의: 가장 먼저 내린다 — 아래의 Close()·Release() 가 IPC 로 <b>메시지를 펌핑</b>하므로,
       그 안에서 우리를 기다리던 코드가 깨어나 되돌아올 수 있다(m_alive 선언부 참조). */
    m_alive->store(false);

    if (m_resizePending && m_parentHwnd) {
        KillTimer(m_parentHwnd, reinterpret_cast<UINT_PTR>(this));
    }
    if (g_fastShutdown) {
        /* Fast-shutdown 모드: ComPtr Release 호출 자체도 WebView2 브라우저
           프로세스에 IPC 왕복으로 수백 ms 가 걸린다. Detach() 로 ref 를
           넘긴 뒤 의도적으로 누수 — 브라우저/렌더러 프로세스 정리는 위
           kill-on-close Job 이 호스트 종료 시 보장한다(Windows 는 부모 종료
           시 자식을 자동 종료하지 않음). */
        m_controller.Detach();
        m_webview.Detach();
        m_env.Detach();
    }
    else if (m_controller) {
        m_controller->Close();
        m_controller = nullptr;
        m_webview = nullptr;
        m_env = nullptr;
    }
}

/* 브라우저가 컨트롤러를 만들어 온 사이에 웹뷰가 사라졌다(다 만들기 전에 폼을 닫았거나 기다리다 그만두었다). 컨텍스트는
   이미 해제되었으니 만지지 않고, 받을 이가 없는 컨트롤러만 닫는다 — 두면 보이지 않는 브라우저가 남는다. */
static HRESULT DropLateController(ICoreWebView2Controller* controller) {
    if (controller) controller->Close();
    return S_OK;
}

/* ---------- Synchronous creation ---------- */

bool WebViewContext::Create(HWND parentHwnd, int x, int y, int w, int h,
                             const wchar_t* url, const wchar_t* userDataFolder, DWORD timeoutMs,
                             COREWEBVIEW2_COLOR bgColor)
{
    m_bgColor = bgColor;
    DWORD t0 = GetTickCount();
    if (timeoutMs == 0) timeoutMs = 10000;

    m_parentHwnd = parentHwnd;
    m_bounds = { x, y, x + w, y + h };
    m_createEvent = CreateEventW(nullptr, TRUE, FALSE, nullptr);

    /* Determine user data folder */
    std::wstring udf;
    if (userDataFolder && userDataFolder[0]) {
        udf = userDataFolder;
    }
    else if (!g_userDataFolder.empty()) {
        udf = g_userDataFolder;
    }
    else {
        udf = GetDllBasePath() + L"\\cache";
    }

    /* If PreInitialize is in progress but not yet complete, wait for it */
    if (g_envRequested && !g_cachedEnv && g_envEvent) {
        DWORD tw = GetTickCount();
        PumpWaitForEvent(g_envEvent, timeoutMs);
        wchar_t buf[128];
        wsprintfW(buf, L"[WebView] Create: env wait %lu ms", GetTickCount() - tw);
        OutputDebugStringW(buf);
    }
    else if (g_cachedEnv) {
        OutputDebugStringW(L"[WebView] Create: env already cached");
    }

    DWORD t1 = GetTickCount();
    auto cachedEnv = GetCachedEnvironment();

    /* 주의: 예열해 둔 컨트롤러가 있으면 그것을 옮겨 붙인다 — 생성 100~150ms 를 건너뛴다.
       마무리는 파킹 창으로 <b>메시지를 보내</b> 미룬다(헤더 주석: 재진입 금지). */
    if (cachedEnv && !g_warmPool.empty() && EnsureParkWindow()) {
        ComPtr<ICoreWebView2Controller> warm = g_warmPool.back();
        g_warmPool.pop_back();

        m_env = cachedEnv;

        /* 주의: 옮기기 <b>전에</b> 색과 보임을 정한다 — 옮긴 뒤에 정하면 그 사이 한 프레임 이상
           예열 때의 색이 호스트 창에 비친다(2026-10-08 조사). */
        {
            ComPtr<ICoreWebView2Controller2> ctrl2;
            if (SUCCEEDED(warm->QueryInterface(IID_PPV_ARGS(&ctrl2)))) {
                ctrl2->put_DefaultBackgroundColor(m_bgColor);
            }
        }
        if (m_startHidden) {
            warm->put_IsVisible(FALSE);
        }

        if (SUCCEEDED(warm->put_ParentWindow(m_parentHwnd))) {
            WarmTake* take = new WarmTake{ this, AliveToken(), warm };
            HWND park = EnsureParkWindow();
            PostMessageW(park, WM_SC_WARM_TAKEN, 0, (LPARAM)take);
            PostMessageW(park, WM_SC_WARM_REFILL, 0, 0);

            return true;
        }

        /* 옮겨 붙이지 못했다 — 버리고 평소 경로로 간다. */
        warm->Close();
    }

    if (cachedEnv) {
        m_env = cachedEnv;
        /* 주의: 보관 창에서 낳는다 — 색·보임을 정한 뒤 OnWebViewCreated 가 호스트 창으로 옮긴다. */
        m_env->CreateCoreWebView2Controller(
            ParkOr(m_parentHwnd),
            Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
                [this, alive = AliveToken()](HRESULT hr, ICoreWebView2Controller* controller) -> HRESULT {
                    if (!alive->load()) return DropLateController(controller);
                    OnWebViewCreated(hr, controller);
                    return S_OK;
                }
            ).Get()
        );
    }
    else {
        /* No PreInitialize was called — create environment from scratch */
        CreateCoreWebView2EnvironmentWithOptions(
            nullptr,
            udf.c_str(),
            MakeEnvOptions().Get(),
            Callback<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>(
                [this, alive = AliveToken()](HRESULT hr, ICoreWebView2Environment* env) -> HRESULT {
                    if (!alive->load()) {
                        if (SUCCEEDED(hr) && env && !g_cachedEnv) g_cachedEnv = env;
                        return S_OK;
                    }
                    if (FAILED(hr) || !env) {
                        SetEvent(m_createEvent);
                        return hr;
                    }
                    m_env = env;
                    if (!g_cachedEnv) g_cachedEnv = env;
                    env->CreateCoreWebView2Controller(
                        ParkOr(m_parentHwnd),
                        Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
                            [this, alive = AliveToken()](HRESULT hr, ICoreWebView2Controller* controller) -> HRESULT {
                                if (!alive->load()) return DropLateController(controller);
                                OnWebViewCreated(hr, controller);
                                return S_OK;
                            }
                        ).Get()
                    );
                    return S_OK;
                }
            ).Get()
        );
    }

    /* Wait for controller creation */
    bool ok = PumpWaitForEvent(m_createEvent, timeoutMs);
    CloseHandle(m_createEvent);
    m_createEvent = nullptr;

    {
        wchar_t buf[128];
        wsprintfW(buf, L"[WebView] Create: controller %lu ms, total %lu ms",
            GetTickCount() - t1, GetTickCount() - t0);
        OutputDebugStringW(buf);
    }

    if (!ok || !m_controller) {
        return false;
    }

    /* Navigate if URL provided */
    if (url && url[0]) {
        DWORD tn = GetTickCount();
        if (!Navigate(url)) {
            return false;
        }
        wchar_t buf[128];
        wsprintfW(buf, L"[WebView] Create: navigate %lu ms", GetTickCount() - tn);
        OutputDebugStringW(buf);
    }

    m_ready = true;
    return true;
}

/* ---------- Synchronous creation in an isolated environment ---------- */

bool WebViewContext::CreateIsolated(HWND parentHwnd, int x, int y, int w, int h,
                                     const wchar_t* url, const wchar_t* userDataFolder, DWORD timeoutMs,
                                     COREWEBVIEW2_COLOR bgColor)
{
    m_bgColor = bgColor;
    /* 주의: 폴더는 반드시 받는다 — 공용 폴더로 떨어지면 인자가 달라 둘 중 하나가 실패한다. */
    if (!userDataFolder || !userDataFolder[0]) return false;
    if (timeoutMs == 0) timeoutMs = 10000;

    std::wstring udf = userDataFolder;
    if (IsSharedEnvFolder(FolderKey(udf))) {
        OutputDebugStringW(L"[WebView] CreateIsolated: 공용 환경과 같은 폴더라 거절했다");
        return false;
    }

    m_parentHwnd = parentHwnd;
    m_bounds = { x, y, x + w, y + h };

    auto env = EnsureIsolatedEnv(udf, timeoutMs);
    if (!env) return false;

    m_createEvent = CreateEventW(nullptr, TRUE, FALSE, nullptr);
    m_env = env;
    /* 주의: 보관 창에서 낳는다 — 색을 정한 뒤 OnWebViewCreated 가 호스트 창으로 옮긴다. */
    HRESULT hr = m_env->CreateCoreWebView2Controller(
        ParkOr(m_parentHwnd),
        Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
            [this, alive = AliveToken()](HRESULT hr, ICoreWebView2Controller* controller) -> HRESULT {
                if (!alive->load()) return DropLateController(controller);
                OnWebViewCreated(hr, controller);
                return S_OK;
            }
        ).Get()
    );

    bool ok = SUCCEEDED(hr) && PumpWaitForEvent(m_createEvent, timeoutMs);
    CloseHandle(m_createEvent);
    m_createEvent = nullptr;

    if (!ok || !m_controller) {
        return false;
    }

    if (url && url[0]) {
        if (!Navigate(url)) {
            return false;
        }
    }

    m_ready = true;
    return true;
}

void WebViewContext::AdoptWarmController(ICoreWebView2Controller* controller) {
    /* 평소 경로와 똑같이 마무리한다 — 다른 점은 「만들기」를 이미 끝내 두었다는 것뿐이다. */
    OnWebViewCreated(S_OK, controller);
}

void WebViewContext::OnWebViewCreated(HRESULT hr, ICoreWebView2Controller* controller) {
    if (FAILED(hr) || !controller) {
        if (m_createEvent) SetEvent(m_createEvent);
        return;
    }

    m_controller = controller;
    m_controller->get_CoreWebView2(&m_webview);

    /* 주의: 색·보임을 먼저 정하고 <b>그 다음</b> 호스트 창으로 옮긴다 — 컨트롤러는 보관 창에서 태어났으므로
       호스트 창에 비치는 첫 프레임부터 이미 제 색이고, 숨겨서 낳으라 했으면 아예 비치지 않는다. */
    {
        ComPtr<ICoreWebView2Controller2> ctrl2;
        if (SUCCEEDED(m_controller->QueryInterface(IID_PPV_ARGS(&ctrl2)))) {
            ctrl2->put_DefaultBackgroundColor(m_bgColor);
        }
    }
    if (m_startHidden) {
        m_controller->put_IsVisible(FALSE);
    }
    {
        HWND target = m_pendingParent ? m_pendingParent : m_parentHwnd;
        m_pendingParent = nullptr;
        m_parentHwnd = target;
        m_controller->put_ParentWindow(target);
    }
    m_controller->put_Bounds(m_bounds);

    /* 브라우저 프로세스를 kill-on-close Job 에 바인딩 — 호스트 종료 시
       msedgewebview2.exe 좀비 누적 방지. */
    if (m_webview) {
        UINT32 browserPid = 0;
        if (SUCCEEDED(m_webview->get_BrowserProcessId(&browserPid)))
            BindBrowserProcessToKillJob(browserPid);
    }

    /* 외부 드롭 허용 여부 — 컨트롤러가 생기기 전에 지정됐을 수 있어 여기서 다시 입힌다. */
    if (!m_allowExternalDrop) {
        ComPtr<ICoreWebView2Controller4> ctrl4;
        if (SUCCEEDED(m_controller->QueryInterface(IID_PPV_ARGS(&ctrl4))))
            ctrl4->put_AllowExternalDrop(FALSE);
    }

    /* Default settings */
    ComPtr<ICoreWebView2Settings> settings;
    m_webview->get_Settings(&settings);
    settings->put_IsScriptEnabled(TRUE);
    settings->put_AreDefaultScriptDialogsEnabled(FALSE);
    settings->put_IsWebMessageEnabled(TRUE);
    settings->put_AreDefaultContextMenusEnabled(FALSE);
    settings->put_AreDevToolsEnabled(FALSE);

    /* 주의: <b>탐색보다 먼저</b> — 호스트가 생성 전에 넘겨 둔 테마 스크립트·색 구성표를 여기서 건다.
       준비 콜백은 이 함수 끝에서 나가므로 첫 Navigate 는 반드시 이 뒤다. */
    ApplyPreferredColorScheme();
    ApplyDocumentCreatedScript();

    /* Permission — 주의: <b>우리 페이지만 자동 허용</b>한다. 예전에는 「로컬 앱이므로」 전부
       허용했는데, 그 허용은 클립보드만이 아니라 카메라·마이크·위치·알림까지였고 <b>어느
       출처에나</b> 먹었다 — 미리보기에 끼어든 외부 iframe 도 묻지 않고 마이크를 얻었다.
       우리 페이지가 아니면 DEFAULT(브라우저가 사용자에게 묻는다)로 둔다. 호스트 콜백이
       있으면 이 판정을 받아 바꿀 수 있다. */
    m_webview->add_PermissionRequested(
        Callback<ICoreWebView2PermissionRequestedEventHandler>(
            [this](ICoreWebView2* /*sender*/,
                   ICoreWebView2PermissionRequestedEventArgs* args) -> HRESULT {
                wchar_t* uriRaw = nullptr;
                args->get_Uri(&uriRaw);
                std::wstring uri = uriRaw ? uriRaw : L"";
                if (uriRaw) CoTaskMemFree(uriRaw);

                int state = IsTrustedOrigin(uri)
                    ? COREWEBVIEW2_PERMISSION_STATE_ALLOW
                    : COREWEBVIEW2_PERMISSION_STATE_DEFAULT;

                if (m_permissionCb) {
                    COREWEBVIEW2_PERMISSION_KIND kind = COREWEBVIEW2_PERMISSION_KIND_UNKNOWN_PERMISSION;
                    args->get_PermissionKind(&kind);
                    BOOL userInitiated = FALSE;
                    args->get_IsUserInitiated(&userInitiated);
                    m_permissionCb(this, uri.c_str(), (int)kind, userInitiated ? 1 : 0,
                        &state, m_permissionUserData);
                }

                if (state < COREWEBVIEW2_PERMISSION_STATE_DEFAULT ||
                    state > COREWEBVIEW2_PERMISSION_STATE_DENY) {
                    state = COREWEBVIEW2_PERMISSION_STATE_DEFAULT;
                }

                /* 주의: 우리가 내린 판정은 <b>프로필에 저장하지 않는다</b>. WebView2 는 기본으로 저장해
                   다음 세션부터 이벤트 없이 그 값을 쓴다 — 판정 규칙을 바꿔도 옛 결정이 계속 살아남는다
                   (실측 2026-09-19: 한 번 거부한 출처는 다음 실행에서 이벤트 자체가 오지 않았다).
                   DEFAULT 는 브라우저가 사용자에게 묻는 것이라 그 답의 저장은 브라우저에 맡긴다. */
                if (state != COREWEBVIEW2_PERMISSION_STATE_DEFAULT) {
                    ComPtr<ICoreWebView2PermissionRequestedEventArgs3> args3;
                    if (SUCCEEDED(args->QueryInterface(IID_PPV_ARGS(&args3))) && args3) {
                        args3->put_SavesInProfile(FALSE);
                    }
                }

                args->put_State((COREWEBVIEW2_PERMISSION_STATE)state);
                return S_OK;
            }
        ).Get(),
        nullptr
    );

    PurgeLegacyPermissionGrants(m_webview.Get(), m_env.Get());

    /* 스크립트 대화상자 — 기본 대화상자는 위에서 껐으므로 이 이벤트가 온다.
       주의: 콜백이 없으면 아무것도 하지 않는다 → 지금까지처럼 조용히 취소된다. */
    m_webview->add_ScriptDialogOpening(
        Callback<ICoreWebView2ScriptDialogOpeningEventHandler>(
            [this](ICoreWebView2* /*sender*/,
                   ICoreWebView2ScriptDialogOpeningEventArgs* args) -> HRESULT {
                if (!m_scriptDialogCb) return S_OK;

                ComPtr<ICoreWebView2Deferral> deferral;
                if (FAILED(args->GetDeferral(&deferral)) || !deferral) return S_OK;

                if (!PostDeferredUi(WM_SC_SCRIPT_DIALOG, this, args, deferral.Get())) {
                    deferral->Complete();
                }
                return S_OK;
            }
        ).Get(),
        nullptr
    );

    /* 컨텍스트 메뉴 — ICoreWebView2_11 이 없으면(낡은 런타임) 콜백은 오지 않는다. */
    {
        ComPtr<ICoreWebView2_11> wv11;
        if (SUCCEEDED(m_webview.As(&wv11)) && wv11) {
            wv11->add_ContextMenuRequested(
                Callback<ICoreWebView2ContextMenuRequestedEventHandler>(
                    [this](ICoreWebView2* /*sender*/,
                           ICoreWebView2ContextMenuRequestedEventArgs* args) -> HRESULT {
                        /* 콜백이 없는데 이 이벤트가 왔다면 호스트가 기본 메뉴를 켠 것이다 — 그대로 둔다. */
                        if (!m_contextMenuCb) return S_OK;

                        ComPtr<ICoreWebView2Deferral> deferral;
                        if (FAILED(args->GetDeferral(&deferral)) || !deferral) {
                            args->put_Handled(TRUE);
                            return S_OK;
                        }

                        if (!PostDeferredUi(WM_SC_CONTEXT_MENU, this, args, deferral.Get())) {
                            args->put_Handled(TRUE);
                            deferral->Complete();
                        }
                        return S_OK;
                    }
                ).Get(),
                nullptr
            );
        }
    }
    ApplyContextMenuSetting();

    /* Message handler */
    m_webview->add_WebMessageReceived(
        Callback<ICoreWebView2WebMessageReceivedEventHandler>(
            [this](ICoreWebView2* /*sender*/,
                   ICoreWebView2WebMessageReceivedEventArgs* args) -> HRESULT {
                if (!m_messageCb) return S_OK;

                /* A string is given as it is; anything else the page posted (an object, a number) as its JSON -
                   TryGetWebMessageAsString fails for those */
                wchar_t* messageRaw = nullptr;
                if (FAILED(args->TryGetWebMessageAsString(&messageRaw)) || !messageRaw) {
                    messageRaw = nullptr;
                    args->get_WebMessageAsJson(&messageRaw);
                }
                if (messageRaw) {
                    m_messageCb(this, messageRaw, m_messageUserData);
                    CoTaskMemFree(messageRaw);
                }
                return S_OK;
            }
        ).Get(),
        nullptr
    );

    /* Accelerator key handler */
    m_controller->add_AcceleratorKeyPressed(
        Callback<ICoreWebView2AcceleratorKeyPressedEventHandler>(
            [this](ICoreWebView2Controller* /*ctrl*/,
                   ICoreWebView2AcceleratorKeyPressedEventArgs* args) -> HRESULT {
                if (!m_accelKeyCb) return S_OK;

                COREWEBVIEW2_KEY_EVENT_KIND kind;
                args->get_KeyEventKind(&kind);

                if (kind != COREWEBVIEW2_KEY_EVENT_KIND_KEY_DOWN &&
                    kind != COREWEBVIEW2_KEY_EVENT_KIND_SYSTEM_KEY_DOWN)
                    return S_OK;

                UINT vkey = 0;
                args->get_VirtualKey(&vkey);

                bool alt = (kind == COREWEBVIEW2_KEY_EVENT_KIND_SYSTEM_KEY_DOWN);
                bool ctrl = (GetKeyState(VK_CONTROL) & 0x8000) != 0;
                bool shift = (GetKeyState(VK_SHIFT) & 0x8000) != 0;

                int result = m_accelKeyCb(this, vkey,
                    ctrl ? 1 : 0, shift ? 1 : 0, alt ? 1 : 0,
                    m_accelKeyUserData);

                if (result) {
                    args->put_Handled(TRUE);

                    INT lParam = 0;
                    args->get_KeyEventLParam(&lParam);

                    HWND target = m_parentHwnd;
                    HWND root = GetAncestor(target, GA_ROOT);
                    if (root) target = root;

                    UINT msg = alt ? WM_SYSKEYDOWN : WM_KEYDOWN;
                    PostMessage(target, msg, vkey, (LPARAM)lParam);
                }

                return S_OK;
            }
        ).Get(),
        nullptr
    );

    /* Navigation starting */
    m_webview->add_NavigationStarting(
        Callback<ICoreWebView2NavigationStartingEventHandler>(
            [this](ICoreWebView2*, ICoreWebView2NavigationStartingEventArgs* args) -> HRESULT {
                if (!m_navStartingCb) return S_OK;
                wchar_t* uri = nullptr;
                args->get_Uri(&uri);
                BOOL isRedir = FALSE;
                args->get_IsRedirected(&isRedir);
                int cancel = 0;
                m_navStartingCb(this, uri ? uri : L"", isRedir ? 1 : 0, &cancel, m_navStartingUserData);
                if (uri) CoTaskMemFree(uri);
                if (cancel) args->put_Cancel(TRUE);
                return S_OK;
            }
        ).Get(), nullptr
    );

    /* Navigation completed */
    m_webview->add_NavigationCompleted(
        Callback<ICoreWebView2NavigationCompletedEventHandler>(
            [this](ICoreWebView2*, ICoreWebView2NavigationCompletedEventArgs* args) -> HRESULT {
                if (!m_navCompletedCb) return S_OK;
                BOOL isSuccess = FALSE;
                args->get_IsSuccess(&isSuccess);
                COREWEBVIEW2_WEB_ERROR_STATUS status;
                args->get_WebErrorStatus(&status);
                m_navCompletedCb(this, isSuccess ? 1 : 0, (int)status, m_navCompletedUserData);
                return S_OK;
            }
        ).Get(), nullptr
    );

    /* Document title changed */
    m_webview->add_DocumentTitleChanged(
        Callback<ICoreWebView2DocumentTitleChangedEventHandler>(
            [this](ICoreWebView2* sender, IUnknown*) -> HRESULT {
                if (!m_titleChangedCb) return S_OK;
                wchar_t* title = nullptr;
                sender->get_DocumentTitle(&title);
                m_titleChangedCb(this, title ? title : L"", m_titleChangedUserData);
                if (title) CoTaskMemFree(title);
                return S_OK;
            }
        ).Get(), nullptr
    );

    /* New window requested */
    m_webview->add_NewWindowRequested(
        Callback<ICoreWebView2NewWindowRequestedEventHandler>(
            [this](ICoreWebView2*, ICoreWebView2NewWindowRequestedEventArgs* args) -> HRESULT {
                if (!m_newWindowCb) {
                    args->put_Handled(TRUE);
                    return S_OK;
                }
                wchar_t* uri = nullptr;
                args->get_Uri(&uri);
                int handled = 0;
                m_newWindowCb(this, uri ? uri : L"", &handled, m_newWindowUserData);
                if (uri) CoTaskMemFree(uri);
                args->put_Handled(handled ? TRUE : FALSE);
                return S_OK;
            }
        ).Get(), nullptr
    );

    /* Move focus requested — the page is handing focus back to the host.
     * Handled=TRUE tells WebView2 we took over; otherwise it keeps the focus and
     * Tab appears to do nothing at the edges of the document. */
    m_controller->add_MoveFocusRequested(
        Callback<ICoreWebView2MoveFocusRequestedEventHandler>(
            [this](ICoreWebView2Controller*,
                   ICoreWebView2MoveFocusRequestedEventArgs* args) -> HRESULT {
                if (!m_moveFocusReqCb) return S_OK;

                COREWEBVIEW2_MOVE_FOCUS_REASON reason =
                    COREWEBVIEW2_MOVE_FOCUS_REASON_PROGRAMMATIC;
                args->get_Reason(&reason);

                int r = 0;
                if (reason == COREWEBVIEW2_MOVE_FOCUS_REASON_NEXT) r = 1;
                else if (reason == COREWEBVIEW2_MOVE_FOCUS_REASON_PREVIOUS) r = 2;

                m_moveFocusReqCb(this, r, m_moveFocusReqUserData);
                args->put_Handled(TRUE);
                return S_OK;
            }
        ).Get(), nullptr
    );

    /* Source changed */
    m_webview->add_SourceChanged(
        Callback<ICoreWebView2SourceChangedEventHandler>(
            [this](ICoreWebView2*, ICoreWebView2SourceChangedEventArgs* args) -> HRESULT {
                if (!m_sourceChangedCb) return S_OK;
                BOOL isNew = FALSE;
                args->get_IsNewDocument(&isNew);
                m_sourceChangedCb(this, isNew ? 1 : 0, m_sourceChangedUserData);
                return S_OK;
            }
        ).Get(), nullptr
    );

    /* Content loading */
    m_webview->add_ContentLoading(
        Callback<ICoreWebView2ContentLoadingEventHandler>(
            [this](ICoreWebView2*, ICoreWebView2ContentLoadingEventArgs*) -> HRESULT {
                if (m_contentLoadingCb)
                    m_contentLoadingCb(this, m_contentLoadingUserData);
                return S_OK;
            }
        ).Get(), nullptr
    );

    /* History changed */
    m_webview->add_HistoryChanged(
        Callback<ICoreWebView2HistoryChangedEventHandler>(
            [this](ICoreWebView2*, IUnknown*) -> HRESULT {
                if (m_historyChangedCb)
                    m_historyChangedCb(this, m_historyChangedUserData);
                return S_OK;
            }
        ).Get(), nullptr
    );

    /* Window close requested */
    m_webview->add_WindowCloseRequested(
        Callback<ICoreWebView2WindowCloseRequestedEventHandler>(
            [this](ICoreWebView2*, IUnknown*) -> HRESULT {
                if (m_windowCloseCb)
                    m_windowCloseCb(this, m_windowCloseUserData);
                return S_OK;
            }
        ).Get(), nullptr
    );

    /* Process failed */
    m_webview->add_ProcessFailed(
        Callback<ICoreWebView2ProcessFailedEventHandler>(
            [this](ICoreWebView2*, ICoreWebView2ProcessFailedEventArgs* args) -> HRESULT {
                if (!m_processFailedCb) return S_OK;
                COREWEBVIEW2_PROCESS_FAILED_KIND kind;
                args->get_ProcessFailedKind(&kind);
                m_processFailedCb(this, (int)kind, m_processFailedUserData);
                return S_OK;
            }
        ).Get(), nullptr
    );

    /* 주의: <b>여기가 「준비 전에 받아 둔 것」을 입히는 자리다</b> — 위의 add_* 등록이 <b>전부
       끝난 뒤</b>여야 한다. 더 앞에 두면 미뤄 둔 탐색이 NavigationStarting/Completed 핸들러보다
       먼저 시작해 <b>첫 페이지의 이벤트만</b> 조용히 사라진다. */
    ApplyDeferredState();

    if (m_createEvent) SetEvent(m_createEvent);

    /* Call async ready callback if set */
    if (m_readyCb) {
        m_ready = true;
        m_readyCb(reinterpret_cast<HWebView>(this), m_readyUserData);
    }
}

/* ---------- Window management ---------- */

static void CALLBACK ResizeTimerProc(HWND hwnd, UINT, UINT_PTR id, DWORD) {
    KillTimer(hwnd, id);
    auto* ctx = reinterpret_cast<WebViewContext*>(id);
    ctx->ApplyPendingResize();
}

void WebViewContext::Resize(int x, int y, int w, int h) {
    m_bounds = { x, y, x + w, y + h };
    if (!m_controller) return;

    if (!m_resizePending) {
        m_resizePending = true;
        SetTimer(m_parentHwnd, reinterpret_cast<UINT_PTR>(this), 16, ResizeTimerProc);
    }
}

void WebViewContext::ApplyPendingResize() {
    m_resizePending = false;
    if (m_controller) {
        m_controller->put_Bounds(m_bounds);
    }
}

void WebViewContext::Reparent(HWND newParentHwnd) {
    if (!newParentHwnd) return;

    if (!m_controller) {
        /* 주의: 컨트롤러는 보관 창(또는 물러난 호스트 창)에서 만들어지는 중이다 — 생기는 자리에서
           OnWebViewCreated 가 m_pendingParent 를 소비해 이 창으로 옮긴다. */
        m_parentHwnd = newParentHwnd;
        m_pendingParent = newParentHwnd;
        return;
    }

    /* 이전 부모에 걸린 resize 타이머를 제거 — HWND 파괴 시 타이머 유실 방지 */
    if (m_resizePending && m_parentHwnd) {
        KillTimer(m_parentHwnd, reinterpret_cast<UINT_PTR>(this));
        m_resizePending = false;
    }

    /* 깜빡임 억제: put_ParentWindow + put_Bounds 가 각각 DWM 합성 업데이트를
       유발하면 메인 폼의 top-level 창 전체 리페인트가 연쇄. put_IsVisible(FALSE)
       로 WebView2 를 합성 대상에서 일시 제외 → 부모/바운드 변경 → 다시 Visible.
       전환 과정의 중간 프레임이 숨겨져 단일 프레임 업데이트로 보임. */
    /* 주의: 옮기기 전의 보임을 되살린다 — 무조건 TRUE 로 두면 「숨겨서 낳기」가 끝나지 않은 웹뷰가
       되붙는 순간 첫 칠 전에 드러난다. */
    BOOL wasVisible = TRUE;
    m_controller->get_IsVisible(&wasVisible);
    m_controller->put_IsVisible(FALSE);
    m_parentHwnd = newParentHwnd;
    m_controller->put_ParentWindow(newParentHwnd);
    m_controller->put_Bounds(m_bounds);
    m_controller->put_IsVisible(wasVisible);
}

void WebViewContext::Park() {
    /* 호스트 창이 곧 부서진다 — 그 자식으로 남으면 컨트롤러도 함께 죽는다. 보관 창은 화면 밖의
       보이는 창이라(EnsureParkWindow 주석) 렌더러가 잠들지 않는다. */
    HWND park = EnsureParkWindow();
    if (!park) {
        /* 맡길 자리가 없다 — 호스트 창과 함께 죽는 것을 막지 못했다는 단서만 남긴다. */
        OutputDebugStringW(L"[WebView] Park: 보관 창이 없어 맡기지 못했다");
        return;
    }
    Reparent(park);
}

/* 주의: 준비 전에 온 <b>순간 명령</b>은 미루지 않는다 — 미뤄 두면 호스트가 부탁한 그 순간의
   문서가 아닌 다른 문서(대개 about:blank)에 대고 실행된다. 대신 <b>조용히 넘어가지는
   않는다</b>: 이 한 줄이 「분명히 불렀는데 아무 일도 없다」의 유일한 단서다. */
static void ReportNotReady(const wchar_t* what) {
    wchar_t buf[192];
    wsprintfW(buf, L"[WebView] %s: 컨트롤러가 아직 없어 실행하지 않았다"
                   L" (순간 명령이라 미루지 않는다 — 준비 콜백 뒤에 다시 부를 것)", what);
    OutputDebugStringW(buf);
}

void WebViewContext::SetFocus() {
    if (!m_controller) {
        ReportNotReady(L"SetFocus");
        return;
    }

    m_controller->MoveFocus(COREWEBVIEW2_MOVE_FOCUS_REASON_PROGRAMMATIC);
}

void WebViewContext::MoveFocus(int reason) {
    if (!m_controller) {
        ReportNotReady(L"MoveFocus");
        return;
    }

    /* Entering with "previous" must land on the page's LAST focusable element —
     * that is what Shift+Tab from the control after the browser expects. */
    COREWEBVIEW2_MOVE_FOCUS_REASON r = COREWEBVIEW2_MOVE_FOCUS_REASON_PROGRAMMATIC;
    if (reason == 1) r = COREWEBVIEW2_MOVE_FOCUS_REASON_NEXT;
    else if (reason == 2) r = COREWEBVIEW2_MOVE_FOCUS_REASON_PREVIOUS;

    m_controller->MoveFocus(r);
}

void WebViewContext::SetVisible(int visible) {
    m_visible = visible ? 1 : 0;
    m_hiddenForSuspend = false;

    if (m_controller) {
        m_controller->put_IsVisible(visible ? TRUE : FALSE);
    }
}

/* ---------- Navigation ---------- */

bool WebViewContext::Navigate(const wchar_t* url) {
    if (!m_webview || !url) return false;

    HANDLE hEvent = CreateEventW(nullptr, TRUE, FALSE, nullptr);

    EventRegistrationToken token = {};
    m_webview->add_NavigationCompleted(
        Callback<ICoreWebView2NavigationCompletedEventHandler>(
            [hEvent](ICoreWebView2* /*sender*/,
                     ICoreWebView2NavigationCompletedEventArgs* /*args*/) -> HRESULT {
                SetEvent(hEvent);
                return S_OK;
            }
        ).Get(),
        &token
    );

    HRESULT hr = m_webview->Navigate(url);
    if (FAILED(hr)) {
        m_webview->remove_NavigationCompleted(token);
        CloseHandle(hEvent);
        return false;
    }

    /* 주의: 펌핑 <b>전에</b> 생존 표식의 사본을 든다 — 아래 한 줄이 중첩 메시지 루프라,
       그 안에서 호스트가 이 웹뷰를 닫으면 돌아왔을 때 this 가 이미 없다. */
    auto alive = m_alive;

    bool ok = PumpWaitForEvent(hEvent, 10000);

    if (!alive->load()) {
        /* 우리를 담고 있던 객체가 사라졌다 — m_webview 를 읽는 것부터가 해제된 메모리다.
           이벤트 핸들만 닫고 물러난다(등록해 둔 콜백은 객체와 함께 이미 사라졌다). */
        CloseHandle(hEvent);
        return false;
    }

    m_webview->remove_NavigationCompleted(token);
    CloseHandle(hEvent);
    return ok;
}

/* ---------- Asynchronous creation ---------- */

bool WebViewContext::CreateAsync(HWND parentHwnd, int x, int y, int w, int h,
                                   const wchar_t* userDataFolder,
                                   WebViewReadyCB readyCb, void* readyUserData,
                                   COREWEBVIEW2_COLOR bgColor, bool startHidden)
{
    m_bgColor = bgColor;
    m_startHidden = startHidden;
    DWORD t0 = GetTickCount();

    m_parentHwnd = parentHwnd;
    m_bounds = { x, y, x + w, y + h };
    m_readyCb = readyCb;
    m_readyUserData = readyUserData;

    /* Determine user data folder */
    std::wstring udf;
    if (userDataFolder && userDataFolder[0]) {
        udf = userDataFolder;
    }
    else if (!g_userDataFolder.empty()) {
        udf = g_userDataFolder;
    }
    else {
        udf = GetDllBasePath() + L"\\cache";
    }

    /* If PreInitialize is in progress but not yet complete, wait for it */
    if (g_envRequested && !g_cachedEnv && g_envEvent) {
        DWORD tw = GetTickCount();
        PumpWaitForEvent(g_envEvent, 10000);
        wchar_t buf[128];
        wsprintfW(buf, L"[WebView] CreateAsync: env wait %lu ms", GetTickCount() - tw);
        OutputDebugStringW(buf);
    }
    else if (g_cachedEnv) {
        OutputDebugStringW(L"[WebView] CreateAsync: env already cached");
    }

    auto cachedEnv = GetCachedEnvironment();

    /* 주의: 예열해 둔 컨트롤러가 있으면 그것을 옮겨 붙인다 — 생성 100~150ms 를 건너뛴다.
       마무리는 파킹 창으로 <b>메시지를 보내</b> 미룬다(헤더 주석: 재진입 금지). */
    if (cachedEnv && !g_warmPool.empty() && EnsureParkWindow()) {
        ComPtr<ICoreWebView2Controller> warm = g_warmPool.back();
        g_warmPool.pop_back();

        m_env = cachedEnv;

        /* 주의: 옮기기 <b>전에</b> 색과 보임을 정한다 — 옮긴 뒤에 정하면 그 사이 한 프레임 이상
           예열 때의 색이 호스트 창에 비친다(2026-10-08 조사). */
        {
            ComPtr<ICoreWebView2Controller2> ctrl2;
            if (SUCCEEDED(warm->QueryInterface(IID_PPV_ARGS(&ctrl2)))) {
                ctrl2->put_DefaultBackgroundColor(m_bgColor);
            }
        }
        if (m_startHidden) {
            warm->put_IsVisible(FALSE);
        }

        if (SUCCEEDED(warm->put_ParentWindow(m_parentHwnd))) {
            WarmTake* take = new WarmTake{ this, AliveToken(), warm };
            HWND park = EnsureParkWindow();
            PostMessageW(park, WM_SC_WARM_TAKEN, 0, (LPARAM)take);
            PostMessageW(park, WM_SC_WARM_REFILL, 0, 0);

            return true;
        }

        /* 옮겨 붙이지 못했다 — 버리고 평소 경로로 간다. */
        warm->Close();
    }

    if (cachedEnv) {
        m_env = cachedEnv;
        /* 주의: 보관 창에서 낳는다 — 색·보임을 정한 뒤 OnWebViewCreated 가 호스트 창으로 옮긴다. */
        m_env->CreateCoreWebView2Controller(
            ParkOr(m_parentHwnd),
            Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
                [this, alive = AliveToken()](HRESULT hr, ICoreWebView2Controller* controller) -> HRESULT {
                    if (!alive->load()) return DropLateController(controller);
                    OnWebViewCreated(hr, controller);
                    return S_OK;
                }
            ).Get()
        );
    }
    else {
        /* No PreInitialize was called — create environment from scratch */
        CreateCoreWebView2EnvironmentWithOptions(
            nullptr,
            udf.c_str(),
            MakeEnvOptions().Get(),
            Callback<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>(
                [this, alive = AliveToken()](HRESULT hr, ICoreWebView2Environment* env) -> HRESULT {
                    if (!alive->load()) {
                        if (SUCCEEDED(hr) && env && !g_cachedEnv) g_cachedEnv = env;
                        return S_OK;
                    }
                    if (FAILED(hr) || !env) {
                        return hr;
                    }
                    m_env = env;
                    if (!g_cachedEnv) g_cachedEnv = env;
                    env->CreateCoreWebView2Controller(
                        ParkOr(m_parentHwnd),
                        Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
                            [this, alive = AliveToken()](HRESULT hr, ICoreWebView2Controller* controller) -> HRESULT {
                                if (!alive->load()) return DropLateController(controller);
                                OnWebViewCreated(hr, controller);
                                return S_OK;
                            }
                        ).Get()
                    );
                    return S_OK;
                }
            ).Get()
        );
    }

    {
        wchar_t buf[128];
        wsprintfW(buf, L"[WebView] CreateAsync: started in %lu ms (controller pending)",
            GetTickCount() - t0);
        OutputDebugStringW(buf);
    }

    return true; /* Creation started — readyCb will be called when done */
}

/* ---------- Asynchronous navigation ---------- */

/* 주의: 탐색은 <b>미룬다</b> — 순간 명령처럼 보이지만 「이 웹뷰가 보여 줄 것」이라는 설정에
   가깝고, CreateAsync 직후에 가장 흔히 부르는 것이 이것이다. 마지막 부탁만 살려 두었다가
   준비되는 자리에서 첫 탐색으로 건다(그래서 준비 콜백 안에서 호스트가 다시 탐색하면
   그쪽이 이긴다 — 순서가 뒤집히지 않는다). */
void WebViewContext::NavigateAsync(const wchar_t* url) {
    if (!url) return;

    if (!m_webview) {
        m_pendingNavUrl = url;
        m_pendingNavHtml.clear();
        return;
    }

    m_webview->Navigate(url);
}

void WebViewContext::NavigateToString(const wchar_t* htmlContent) {
    if (!htmlContent) return;

    if (!m_webview) {
        m_pendingNavHtml = htmlContent;
        m_pendingNavUrl.clear();
        return;
    }

    m_webview->NavigateToString(htmlContent);
}

/* ---------- Navigation history / zoom ---------- */

/* 히스토리 이동은 <b>지금 그 문서</b>에 대한 명령이다 — 미루지 않고 알린다(ReportNotReady). */
void WebViewContext::GoBack()    { if (m_webview) m_webview->GoBack();    else ReportNotReady(L"GoBack"); }
void WebViewContext::GoForward() { if (m_webview) m_webview->GoForward(); else ReportNotReady(L"GoForward"); }
void WebViewContext::Reload()    { if (m_webview) m_webview->Reload();    else ReportNotReady(L"Reload"); }
void WebViewContext::Stop()      { if (m_webview) m_webview->Stop();      else ReportNotReady(L"Stop"); }

bool WebViewContext::CanGoBack() {
    BOOL b = FALSE;
    if (m_webview) m_webview->get_CanGoBack(&b);
    return b != FALSE;
}

bool WebViewContext::CanGoForward() {
    BOOL b = FALSE;
    if (m_webview) m_webview->get_CanGoForward(&b);
    return b != FALSE;
}

int WebViewContext::GetSource(wchar_t* buf, int bufLen) {
    if (!m_webview) return 0;
    LPWSTR uri = nullptr;
    if (FAILED(m_webview->get_Source(&uri)) || !uri) return 0;
    int n = (int)wcslen(uri);
    if (buf && bufLen > 0) {
        int c = (n < bufLen - 1) ? n : (bufLen - 1);
        wmemcpy(buf, uri, c);
        buf[c] = L'\0';
    }
    CoTaskMemFree(uri);
    return n;
}

/* 줌은 설정이다 — 컨트롤러가 없으면 들고 있다가 생길 때 입힌다(ApplyDeferredState). */
void WebViewContext::SetZoomFactor(double zoom) {
    m_zoomFactor = zoom;

    if (m_controller) m_controller->put_ZoomFactor(zoom);
}

/* 외부 드롭 허용 여부. ICoreWebView2Controller4 는 WebView2 런타임 1.0.1293.44 이후에만
   있으므로, QueryInterface 가 실패하면 조용히 넘어간다 — 그 런타임에서는 항상 허용이다. */
void WebViewContext::SetAllowExternalDrop(bool allow) {
    m_allowExternalDrop = allow;

    if (!m_controller) return;

    ComPtr<ICoreWebView2Controller4> ctrl4;
    if (SUCCEEDED(m_controller->QueryInterface(IID_PPV_ARGS(&ctrl4))))
        ctrl4->put_AllowExternalDrop(allow ? TRUE : FALSE);
}

double WebViewContext::GetZoomFactor() {
    /* 컨트롤러가 없으면 <b>부탁받은 값</b>을 돌려준다 — 준비 전에 세운 값을 곧바로 되읽었을 때
       1.0 이 나오면 「세운 적 없다」와 구별할 수 없다. */
    if (!m_controller) return m_zoomFactor;

    double z = 1.0;
    m_controller->get_ZoomFactor(&z);
    return z;
}

/* ---------- Script execution ---------- */

/* 주의: 스크립트는 <b>미루지 않는다</b> — 준비 시점의 문서는 아직 about:blank 라, 미뤄 두면
   호스트가 노린 페이지가 아닌 빈 문서에 대고 돈다. 문서마다 걸어야 하는 것이면
   SetDocumentCreatedScript 가 그 자리다. */
void WebViewContext::ExecuteScript(const wchar_t* script) {
    if (!script) return;

    if (!m_webview) {
        ReportNotReady(L"ExecuteScript");
        return;
    }

    m_webview->ExecuteScript(script, nullptr);
}

int WebViewContext::ExecuteScriptSync(const wchar_t* script, wchar_t* resultBuf,
                                       int resultBufLen, DWORD timeoutMs)
{
    if (!m_webview || !script) return 0;
    if (timeoutMs == 0) timeoutMs = 5000;

    HANDLE hEvent = CreateEventW(nullptr, TRUE, FALSE, nullptr);
    std::wstring result;

    m_webview->ExecuteScript(
        script,
        Callback<ICoreWebView2ExecuteScriptCompletedHandler>(
            [&result, hEvent](HRESULT hr, LPCWSTR jsonResult) -> HRESULT {
                if (SUCCEEDED(hr) && jsonResult) {
                    result = jsonResult;
                }
                SetEvent(hEvent);
                return S_OK;
            }
        ).Get()
    );

    PumpWaitForEvent(hEvent, timeoutMs);
    CloseHandle(hEvent);

    /* Strip JSON string quotes if present */
    if (result.size() >= 2 && result.front() == L'"' && result.back() == L'"') {
        result = result.substr(1, result.size() - 2);
        /* Unescape */
        std::wstring unescaped;
        unescaped.reserve(result.size());
        for (size_t i = 0; i < result.size(); i++) {
            if (result[i] == L'\\' && i + 1 < result.size()) {
                i++;
                switch (result[i]) {
                case L'n':  unescaped += L'\n'; break;
                case L'r':  unescaped += L'\r'; break;
                case L't':  unescaped += L'\t'; break;
                case L'\\': unescaped += L'\\'; break;
                case L'"':  unescaped += L'"';  break;
                case L'/':  unescaped += L'/';  break;
                case L'u':
                    if (i + 4 < result.size()) {
                        wchar_t hex[5] = {result[i+1], result[i+2], result[i+3], result[i+4], 0};
                        unescaped += (wchar_t)wcstoul(hex, nullptr, 16);
                        i += 4;
                    } else {
                        unescaped += result[i];
                    }
                    break;
                default:    unescaped += result[i]; break;
                }
            }
            else {
                unescaped += result[i];
            }
        }
        result = unescaped;
    }

    /* Copy to buffer */
    int needed = (int)result.size();
    if (resultBuf && resultBufLen > 0) {
        int copyLen = needed;
        if (copyLen >= resultBufLen) copyLen = resultBufLen - 1;
        wcsncpy_s(resultBuf, resultBufLen, result.c_str(), copyLen);
        resultBuf[copyLen] = L'\0';
    }
    return needed;
}

/* ---------- Messaging ---------- */

void WebViewContext::SetMessageCallback(WebViewMessageCB cb, void* userData) {
    m_messageCb = cb;
    m_messageUserData = userData;
}

void WebViewContext::PostWebMessage(const wchar_t* json) {
    if (!json) return;

    if (!m_webview) {
        /* 받을 페이지가 아직 없다 — 미뤄 두면 엉뚱한 문서가 받는다(ExecuteScript 와 같은 까닭). */
        ReportNotReady(L"PostWebMessage");
        return;
    }

    m_webview->PostWebMessageAsString(json);
}

/* ---------- Virtual host ---------- */

void WebViewContext::AddVirtualHost(const wchar_t* hostName, const wchar_t* folderPath) {
    if (!hostName || !folderPath) return;

    /* 주의: 이름은 <b>언제 불렸든</b> 쌓는다 — IsTrustedOrigin 이 이것을 「우리 페이지」 판정에
       쓰므로, 준비 전 호출을 버리면 그 호스트의 권한 판정까지 함께 달라진다. */
    m_virtualHosts.push_back(hostName);

    if (!ApplyVirtualHostNow(hostName, folderPath)) {
        m_pendingHostMaps.emplace_back(hostName, folderPath);
    }
}

bool WebViewContext::ApplyVirtualHostNow(const std::wstring& hostName,
                                         const std::wstring& folderPath) {
    if (!m_webview) return false;

    ComPtr<ICoreWebView2_3> webview3;
    HRESULT hr = m_webview.As(&webview3);
    if (SUCCEEDED(hr) && webview3) {
        hr = webview3->SetVirtualHostNameToFolderMapping(
            hostName.c_str(),
            folderPath.c_str(),
            COREWEBVIEW2_HOST_RESOURCE_ACCESS_KIND_ALLOW
        );
        wchar_t buf[512];
        wsprintfW(buf, L"[WebView] AddVirtualHost: %s -> %s (hr=0x%08X)",
            hostName.c_str(), folderPath.c_str(), hr);
        OutputDebugStringW(buf);
    } else {
        wchar_t buf[256];
        wsprintfW(buf, L"[WebView] AddVirtualHost: ICoreWebView2_3 not available (hr=0x%08X)", hr);
        OutputDebugStringW(buf);
    }
    return true;
}

/* ---------- Local file access ---------- */

void WebViewContext::AddAllowedPath(const wchar_t* path) {
    if (!path) return;
    std::wstring p(path);
    /* Normalize: ensure trailing backslash for prefix matching */
    if (!p.empty() && p.back() != L'\\') p += L'\\';
    /* Lowercase for case-insensitive comparison */
    std::transform(p.begin(), p.end(), p.begin(), ::towlower);
    m_allowedPaths.push_back(p);
}

bool WebViewContext::IsPathAllowed(const std::wstring& filePath) const {
    std::wstring lower = filePath;
    std::transform(lower.begin(), lower.end(), lower.begin(), ::towlower);

    for (const auto& allowed : m_allowedPaths) {
        if (lower.find(allowed) == 0) return true;
    }
    return false;
}

std::wstring WebViewContext::LocalUrlToFilePath(const std::wstring& url) const {
    /* URL format: scres://local/{drive}/{path}  (구형: https://local/{drive}/{path}) */
    std::wstring prefix = LOCAL_URL_PREFIX;
    if (url.find(prefix) != 0) {
        prefix = LOCAL_URL_PREFIX_LEGACY;
        if (url.find(prefix) != 0) return L"";
    }

    std::wstring rest = url.substr(prefix.size());
    if (rest.size() < 2) return L"";

    /* First char is drive letter */
    wchar_t drive = rest[0];
    if (rest[1] != L'/') return L"";

    std::wstring path = rest.substr(2);

    /* Replace forward slashes with backslashes */
    std::replace(path.begin(), path.end(), L'/', L'\\');

    return std::wstring(1, drive) + L":\\" + path;
}

std::wstring WebViewContext::GetMimeType(const std::wstring& filePath) const {
    std::wstring ext;
    auto dotPos = filePath.rfind(L'.');
    if (dotPos != std::wstring::npos) {
        ext = filePath.substr(dotPos);
        std::transform(ext.begin(), ext.end(), ext.begin(), ::towlower);
    }

    for (const auto& mt : g_mimeTypes) {
        if (ext == mt.ext) return mt.mime;
    }
    return L"application/octet-stream";
}

void WebViewContext::SetArchive(const wchar_t* archivePath, const wchar_t* password) {
    if (!archivePath || !archivePath[0]) {
        m_archive.reset();
        return;
    }

    (void)password;   /* a zip's: bundles are tar+zstd, which has none */
    m_archive = std::make_unique<BundleArchive>();
    if (!m_archive->Open(archivePath)) {
        OutputDebugStringW(L"[WebView] Failed to open archive");
        m_archive.reset();
        return;
    }
    EnsureResourceHandler();   /* served through the https://local/* handler */
}

void WebViewContext::SetArchiveMemory(const BYTE* data, int len, const wchar_t* password) {
    if (!data || len <= 0) {
        m_archive.reset();
        return;
    }

    (void)password;
    m_archive = std::make_unique<BundleArchive>();
    if (!m_archive->OpenMemory(data, (size_t)len)) {
        OutputDebugStringW(L"[WebView] Failed to open in-memory archive");
        m_archive.reset();
        return;
    }
    EnsureResourceHandler();
}

void WebViewContext::SetResourceProvider(WebViewResourceProviderCB cb, void* userData) {
    m_resProvider = cb;
    m_resProviderUser = userData;
    if (cb) EnsureResourceHandler();   /* 콜백도 https://local/* 핸들러를 통해 호출 */
}

void WebViewContext::EnableLocalFileAccess() {
    m_localFileAccessEnabled = true;
    EnsureResourceHandler();
}

void WebViewContext::EnsureResourceHandler() {
    if (m_resHandlerInstalled || !m_webview) return;
    m_resHandlerInstalled = true;

    m_webview->AddWebResourceRequestedFilter(
        SCRES_SCHEME L"://*",
        COREWEBVIEW2_WEB_RESOURCE_CONTEXT_ALL
    );

    /* 구형 주소도 계속 받는다 — 바깥 소비자가 박아 둔 URL 을 깨지 않기 위해서다.
       주의: 2초를 무는 쪽이다(WebViewContext.h 의 LOCAL_URL_PREFIX 주석). 새 코드는 쓰지 말 것. */
    m_webview->AddWebResourceRequestedFilter(
        LOCAL_URL_PREFIX_LEGACY L"*",
        COREWEBVIEW2_WEB_RESOURCE_CONTEXT_ALL
    );

    EnsureRequestEvent();
}

HRESULT WebViewContext::ServeLocalResource(ICoreWebView2WebResourceRequestedEventArgs* args) {
    ComPtr<ICoreWebView2WebResourceRequest> request;
    args->get_Request(&request);

    wchar_t* uriRaw = nullptr;
    request->get_Uri(&uriRaw);
    if (!uriRaw) return S_OK;
    std::wstring uri(uriRaw);
    CoTaskMemFree(uriRaw);
    /* Strip query string */
    auto qpos = uri.find(L'?');
    if (qpos != std::wstring::npos) uri = uri.substr(0, qpos);

    std::wstring filePath = LocalUrlToFilePath(uri);
    if (filePath.empty()) {
        /* 400 Bad Request */
        ComPtr<ICoreWebView2WebResourceResponse> response;
        m_env->CreateWebResourceResponse(nullptr, 400, L"Bad Request", L"", &response);
        args->put_Response(response.Get());
        return S_OK;
    }

    /* allowed-path 게이트는 파일시스템 접근(GET 폴백/PUT/DELETE)에서만 적용.
       리소스 제공자/zip 서빙은 임의 파일경로가 아니므로 게이트 불필요. */

    /* Get HTTP method */
    wchar_t* methodRaw = nullptr;
    request->get_Method(&methodRaw);
    std::wstring method = methodRaw ? methodRaw : L"GET";
    CoTaskMemFree(methodRaw);

    if (method == L"GET") {
        std::vector<BYTE> fileData;
        bool served = false;
        std::wstring mimeOverride;

        /* 1. 리소스 제공자(호스트 콜백) — 최우선. 반환 직후 즉시 복사. */
        if (m_resProvider) {
            const BYTE* d = nullptr; int n = 0; const wchar_t* m = nullptr;
            if (m_resProvider(uri.c_str(), m_resProviderUser, &d, &n, &m)) {
                if (d && n > 0) fileData.assign(d, d + n);
                if (m && m[0]) mimeOverride = m;
                served = true;
            }
        }

        /* 2. the bundle (tar+zstd; file or memory) */
        if (!served && m_archive && m_archive->IsOpen()) {
            served = m_archive->ReadFile(filePath, fileData);
        }

        /* 3. 파일시스템 폴백 — allowed-path 게이트 적용 */
        if (!served) {
            if (!IsPathAllowed(filePath)) {
                ComPtr<ICoreWebView2WebResourceResponse> response;
                m_env->CreateWebResourceResponse(nullptr, 403, L"Forbidden", L"", &response);
                args->put_Response(response.Get());
                return S_OK;
            }
            HANDLE hFile = CreateFileW(filePath.c_str(), GENERIC_READ, FILE_SHARE_READ,
                nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
            if (hFile == INVALID_HANDLE_VALUE) {
                ComPtr<ICoreWebView2WebResourceResponse> response;
                m_env->CreateWebResourceResponse(nullptr, 404, L"Not Found", L"", &response);
                args->put_Response(response.Get());
                return S_OK;
            }
            LARGE_INTEGER fs;
            GetFileSizeEx(hFile, &fs);
            if (fs.QuadPart > 0) {
                fileData.resize((size_t)fs.QuadPart);
                DWORD bytesRead = 0;
                ReadFile(hFile, fileData.data(), (DWORD)fs.QuadPart, &bytesRead, nullptr);
                fileData.resize(bytesRead);
            }
            CloseHandle(hFile);
        }

        /* Build response */
        IStream* stream = nullptr;
        CreateStreamOnHGlobal(nullptr, TRUE, &stream);
        if (stream && !fileData.empty()) {
            ULONG written = 0;
            stream->Write(fileData.data(), (ULONG)fileData.size(), &written);
            LARGE_INTEGER zero = {};
            stream->Seek(zero, STREAM_SEEK_SET, nullptr);
        }

        std::wstring mime = mimeOverride.empty() ? GetMimeType(filePath) : mimeOverride;
        std::wstring headers = L"Content-Type: " + mime;

        ComPtr<ICoreWebView2WebResourceResponse> response;
        m_env->CreateWebResourceResponse(stream, 200, L"OK", headers.c_str(), &response);
        args->put_Response(response.Get());
        if (stream) stream->Release();
    }
    else if (method == L"PUT") {
        if (!IsPathAllowed(filePath)) {
            ComPtr<ICoreWebView2WebResourceResponse> response;
            m_env->CreateWebResourceResponse(nullptr, 403, L"Forbidden", L"", &response);
            args->put_Response(response.Get());
            return S_OK;
        }
        /* Write file */
        ComPtr<IStream> bodyStream;
        request->get_Content(&bodyStream);

        std::vector<BYTE> data;
        if (bodyStream) {
            BYTE buf[4096];
            ULONG bytesRead = 0;
            while (true) {
                HRESULT hr = bodyStream->Read(buf, sizeof(buf), &bytesRead);
                if (bytesRead > 0) data.insert(data.end(), buf, buf + bytesRead);
                if (hr != S_OK || bytesRead == 0) break;
            }
        }

        /* Ensure directory exists */
        std::wstring dir = filePath;
        auto lastSlash = dir.rfind(L'\\');
        if (lastSlash != std::wstring::npos) {
            dir = dir.substr(0, lastSlash);
            CreateDirectoryW(dir.c_str(), nullptr);
        }

        HANDLE hFile = CreateFileW(filePath.c_str(), GENERIC_WRITE, 0,
            nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (hFile == INVALID_HANDLE_VALUE) {
            ComPtr<ICoreWebView2WebResourceResponse> response;
            m_env->CreateWebResourceResponse(nullptr, 500, L"Internal Server Error", L"", &response);
            args->put_Response(response.Get());
            return S_OK;
        }

        DWORD bytesWritten = 0;
        if (!data.empty()) {
            WriteFile(hFile, data.data(), (DWORD)data.size(), &bytesWritten, nullptr);
        }
        CloseHandle(hFile);

        ComPtr<ICoreWebView2WebResourceResponse> response;
        m_env->CreateWebResourceResponse(nullptr, 200, L"OK", L"", &response);
        args->put_Response(response.Get());
    }
    else if (method == L"DELETE") {
        if (!IsPathAllowed(filePath)) {
            ComPtr<ICoreWebView2WebResourceResponse> response;
            m_env->CreateWebResourceResponse(nullptr, 403, L"Forbidden", L"", &response);
            args->put_Response(response.Get());
            return S_OK;
        }
        BOOL deleted = DeleteFileW(filePath.c_str());
        int status = deleted ? 200 : 404;
        const wchar_t* reason = deleted ? L"OK" : L"Not Found";

        ComPtr<ICoreWebView2WebResourceResponse> response;
        m_env->CreateWebResourceResponse(nullptr, status, reason, L"", &response);
        args->put_Response(response.Get());
    }
    else {
        ComPtr<ICoreWebView2WebResourceResponse> response;
        m_env->CreateWebResourceResponse(nullptr, 405, L"Method Not Allowed", L"", &response);
        args->put_Response(response.Get());
    }

    return S_OK;
}

/* ---------- Accelerator keys ---------- */

void WebViewContext::SetAcceleratorKeyCallback(WebViewAccelKeyCB cb, void* userData) {
    m_accelKeyCb = cb;
    m_accelKeyUserData = userData;
}

/* ---------- Settings ---------- */

void WebViewContext::SetSetting(const wchar_t* settingName, int value) {
    if (!settingName) return;

    /* 주의: 웹뷰가 생기기 전에 와도 원한 값은 남긴다 — ApplyContextMenuSetting 이 생성 때 다시 입힌다. */
    if (std::wstring(settingName) == L"contextMenus") {
        m_defaultMenusWanted = value != 0;
        ApplyContextMenuSetting();
        return;
    }

    /* 주의: 웹뷰가 없으면 <b>보관</b>한다 — 예전에는 여기서 그냥 return 해서, CreateAsync 직후에
       세운 devTools·zoomControl·배경색이 조용히 사라졌다(ApplyDeferredState 주석). */
    if (!ApplySettingNow(settingName, value)) {
        m_pendingSettings.emplace_back(settingName, value);
    }
}

bool WebViewContext::ApplySettingNow(const std::wstring& name, int value) {
    if (!m_webview) return false;

    ComPtr<ICoreWebView2Settings> settings;
    m_webview->get_Settings(&settings);
    if (!settings) return true;   /* 웹뷰는 있는데 설정을 못 얻었다 — 보관해도 달라지지 않는다 */

    BOOL val = value ? TRUE : FALSE;

    if (name == L"devTools") {
        settings->put_AreDevToolsEnabled(val);
    }
    else if (name == L"scriptDialogs") {
        settings->put_AreDefaultScriptDialogsEnabled(val);
    }
    else if (name == L"zoomControl") {
        settings->put_IsZoomControlEnabled(val);
    }
    else if (name == L"statusBar") {
        settings->put_IsStatusBarEnabled(val);
    }
    else if (name == L"defaultBackgroundColor") {
        /* value = 0xAARRGGBB (COREWEBVIEW2_COLOR) */
        ComPtr<ICoreWebView2Controller2> ctrl2;
        if (SUCCEEDED(m_controller->QueryInterface(IID_PPV_ARGS(&ctrl2)))) {
            COREWEBVIEW2_COLOR color;
            color.A = (value >> 24) & 0xFF;
            color.R = (value >> 16) & 0xFF;
            color.G = (value >> 8) & 0xFF;
            color.B = value & 0xFF;
            ctrl2->put_DefaultBackgroundColor(color);
        }
    }

    return true;
}

/* ---------- Event callback setters ---------- */

void WebViewContext::SetNavigationStartingCallback(WebViewNavigationStartingCB cb, void* userData) {
    m_navStartingCb = cb;
    m_navStartingUserData = userData;
}

void WebViewContext::SetNavigationCompletedCallback(WebViewNavigationCompletedCB cb, void* userData) {
    m_navCompletedCb = cb;
    m_navCompletedUserData = userData;
}

void WebViewContext::SetDocumentTitleChangedCallback(WebViewDocumentTitleChangedCB cb, void* userData) {
    m_titleChangedCb = cb;
    m_titleChangedUserData = userData;
}

void WebViewContext::SetNewWindowRequestedCallback(WebViewNewWindowRequestedCB cb, void* userData) {
    m_newWindowCb = cb;
    m_newWindowUserData = userData;
}

void WebViewContext::SetSourceChangedCallback(WebViewSourceChangedCB cb, void* userData) {
    m_sourceChangedCb = cb;
    m_sourceChangedUserData = userData;
}

void WebViewContext::SetMoveFocusRequestedCallback(WebViewMoveFocusRequestedCB cb, void* userData) {
    m_moveFocusReqCb = cb;
    m_moveFocusReqUserData = userData;
}

void WebViewContext::SetContentLoadingCallback(WebViewContentLoadingCB cb, void* userData) {
    m_contentLoadingCb = cb;
    m_contentLoadingUserData = userData;
}

void WebViewContext::SetHistoryChangedCallback(WebViewHistoryChangedCB cb, void* userData) {
    m_historyChangedCb = cb;
    m_historyChangedUserData = userData;
}

void WebViewContext::SetWindowCloseRequestedCallback(WebViewWindowCloseRequestedCB cb, void* userData) {
    m_windowCloseCb = cb;
    m_windowCloseUserData = userData;
}

void WebViewContext::SetProcessFailedCallback(WebViewProcessFailedCB cb, void* userData) {
    m_processFailedCb = cb;
    m_processFailedUserData = userData;
}

/* DownloadStarting 핸들러를 1회만 등록. start-cb + (op StateChanged 로) complete-cb 모두 처리.
   DownloadStarting 은 ICoreWebView2_4 필요. */
void WebViewContext::WireDownloadHandler() {
    if (m_downloadHandlerRegistered || !m_webview) return;
    ComPtr<ICoreWebView2_4> wv4;
    m_webview->QueryInterface(IID_PPV_ARGS(&wv4));
    if (!wv4) return;
    m_downloadHandlerRegistered = true;

    wv4->add_DownloadStarting(
        Callback<ICoreWebView2DownloadStartingEventHandler>(
            [this](ICoreWebView2*, ICoreWebView2DownloadStartingEventArgs* args) -> HRESULT {
                ComPtr<ICoreWebView2DownloadOperation> op;
                args->get_DownloadOperation(&op);
                wchar_t* uri = nullptr;
                if (op) op->get_Uri(&uri);
                wchar_t* resultPath = nullptr;
                args->get_ResultFilePath(&resultPath);

                if (m_downloadStartingCb) {
                    int cancel = 0;
                    m_downloadStartingCb(this, uri ? uri : L"", resultPath ? resultPath : L"",
                        &cancel, m_downloadStartingUserData);
                    if (cancel) args->put_Cancel(TRUE);
                }

                /* DownloadComplete: 다운로드 상태 변화 추적 (op 를 클로저에 유지) */
                if (op && m_downloadCompletedCb) {
                    ComPtr<ICoreWebView2DownloadOperation> opRef = op;
                    op->add_StateChanged(
                        Callback<ICoreWebView2StateChangedEventHandler>(
                            [this, alive = AliveToken(), opRef](ICoreWebView2DownloadOperation* sender, IUnknown*) -> HRESULT {
                                if (!alive->load()) return S_OK;   /* 받기는 웹뷰보다 오래 간다 */
                                COREWEBVIEW2_DOWNLOAD_STATE st = COREWEBVIEW2_DOWNLOAD_STATE_IN_PROGRESS;
                                sender->get_State(&st);
                                if (st == COREWEBVIEW2_DOWNLOAD_STATE_IN_PROGRESS) return S_OK;
                                if (!m_downloadCompletedCb) return S_OK;
                                wchar_t* u = nullptr; sender->get_Uri(&u);
                                wchar_t* p = nullptr; sender->get_ResultFilePath(&p);
                                m_downloadCompletedCb(this, u ? u : L"", p ? p : L"",
                                    (int)st, m_downloadCompletedUserData);
                                if (u) CoTaskMemFree(u);
                                if (p) CoTaskMemFree(p);
                                return S_OK;
                            }
                        ).Get(), nullptr
                    );
                }

                if (uri) CoTaskMemFree(uri);
                if (resultPath) CoTaskMemFree(resultPath);
                return S_OK;
            }
        ).Get(), nullptr
    );
}

void WebViewContext::SetDownloadStartingCallback(WebViewDownloadStartingCB cb, void* userData) {
    m_downloadStartingCb = cb;
    m_downloadStartingUserData = userData;
    WireDownloadHandler();
}

void WebViewContext::SetDownloadCompletedCallback(WebViewDownloadCompletedCB cb, void* userData) {
    m_downloadCompletedCb = cb;
    m_downloadCompletedUserData = userData;
    WireDownloadHandler();
}

void WebViewContext::SetStatusBarTextChangedCallback(WebViewStatusBarTextChangedCB cb, void* userData) {
    m_statusBarCb = cb;
    m_statusBarUserData = userData;
    WireStatusBarHandler();
}

/* StatusBarTextChanged 핸들러를 1회만 등록. ICoreWebView2_12 가 필요하므로 낡은 런타임에서는
   등록되지 않는다(그때는 이벤트 자체가 없다). */
void WebViewContext::WireStatusBarHandler() {
    if (m_statusBarHandlerRegistered || !m_webview) return;
    ComPtr<ICoreWebView2_12> wv12;
    m_webview->QueryInterface(IID_PPV_ARGS(&wv12));
    if (!wv12) return;
    m_statusBarHandlerRegistered = true;

    wv12->add_StatusBarTextChanged(
        Callback<ICoreWebView2StatusBarTextChangedEventHandler>(
            [this](ICoreWebView2* sender, IUnknown*) -> HRESULT {
                if (!m_statusBarCb) return S_OK;
                ComPtr<ICoreWebView2_12> wv;
                sender->QueryInterface(IID_PPV_ARGS(&wv));
                wchar_t* text = nullptr;
                if (wv) wv->get_StatusBarText(&text);
                m_statusBarCb(this, text ? text : L"", m_statusBarUserData);
                if (text) CoTaskMemFree(text);
                return S_OK;
            }
        ).Get(), nullptr
    );
}

/* 주의: 준비 전에 받아 둔 것을 <b>한 자리에서</b> 입힌다. 새 「미리 받아도 되는」 API 를 만들면
   보관만 하고 <b>여기에 한 줄</b>을 더한다 — 그것이 이 함수가 존재하는 이유다.
   자세한 까닭은 WebViewContext.h 의 ApplyDeferredState 주석. */
void WebViewContext::ApplyDeferredState() {
    if (!m_webview) return;

    /* 이벤트 핸들러 — 호스트가 콜백을 언제 걸었든 등록은 여기서 한 번 확실히 된다.
       (핸들러 안에서 m_xxxCb 를 그때그때 읽으므로, 콜백을 나중에 바꿔도 살아난다.) */
    WireDownloadHandler();
    WireStatusBarHandler();

    /* zip·리소스 제공자·로컬 파일 접근을 준비 전에 지정했으면 그 핸들러도 여기서 설치한다. */
    if (m_archive || m_resProvider || m_localFileAccessEnabled) {
        EnsureResourceHandler();
    }

    /* 호스트 요청 필터·응답 관찰 — 준비 전에 더한 것을 여기서 건다. */
    if (!m_hostFilters.empty() && !m_hostFiltersApplied) {
        m_hostFiltersApplied = true;
        for (const auto& f : m_hostFilters) {
            m_webview->AddWebResourceRequestedFilter(
                f.first.c_str(), (COREWEBVIEW2_WEB_RESOURCE_CONTEXT)f.second);
        }
        EnsureRequestEvent();
    }
    WireResponseReceived();

    /* 설정은 들어온 차례대로 — 같은 이름을 두 번 줬으면 나중 것이 이긴다.
       주의: 기본 설정 블록보다 <b>뒤</b>에서 돌아야 호스트가 정한 값이 이긴다. */
    for (const auto& s : m_pendingSettings) {
        ApplySettingNow(s.first, s.second);
    }
    m_pendingSettings.clear();

    for (const auto& h : m_pendingHostMaps) {
        ApplyVirtualHostNow(h.first, h.second);
    }
    m_pendingHostMaps.clear();

    if (m_controller) {
        if (m_zoomFactor != 1.0) m_controller->put_ZoomFactor(m_zoomFactor);
        if (m_visible >= 0)      m_controller->put_IsVisible(m_visible ? TRUE : FALSE);
    }

    /* 주의: 탐색은 <b>맨 마지막</b>이다 — 위의 것들(가상 호스트·zip·문서 생성 스크립트)이
       먼저 걸려 있어야 첫 페이지부터 제대로 나온다. */
    if (!m_pendingNavHtml.empty()) {
        std::wstring html;
        html.swap(m_pendingNavHtml);
        m_webview->NavigateToString(html.c_str());
    }
    else if (!m_pendingNavUrl.empty()) {
        std::wstring url;
        url.swap(m_pendingNavUrl);
        m_webview->Navigate(url.c_str());
    }
}

/* ================================================================ */
/*  권한 · 스크립트 대화상자 · 컨텍스트 메뉴                        */
/* ================================================================ */

static std::wstring ToLowerW(std::wstring s) {
    std::transform(s.begin(), s.end(), s.begin(), [](wchar_t c) { return (wchar_t)towlower(c); });
    return s;
}

static bool EndsWith(const std::wstring& s, const std::wstring& suffix) {
    return s.size() >= suffix.size() &&
        s.compare(s.size() - suffix.size(), suffix.size(), suffix) == 0;
}

/* 주의: 「우리 페이지」의 범위를 넓히지 말 것 — 여기 드는 출처는 카메라·마이크까지 묻지 않고 얻는다.
   루프백을 넣은 까닭: 앱이 띄운 로컬 HTTP 서버(SCHttpServer)의 화면도 우리 것이다. */
bool WebViewContext::IsTrustedOrigin(const std::wstring& uri) const {
    auto colon = uri.find(L':');
    if (colon == std::wstring::npos) return false;

    std::wstring scheme = ToLowerW(uri.substr(0, colon));
    if (scheme == SCRES_SCHEME || scheme == L"file" || scheme == L"about" || scheme == L"data") {
        return true;
    }

    if (scheme != L"http" && scheme != L"https") return false;
    if (uri.compare(colon, 3, L"://") != 0) return false;

    size_t hostStart = colon + 3;
    size_t hostEnd = uri.find_first_of(L"/?#", hostStart);
    std::wstring authority = uri.substr(hostStart,
        hostEnd == std::wstring::npos ? std::wstring::npos : hostEnd - hostStart);

    auto at = authority.rfind(L'@');
    if (at != std::wstring::npos) authority = authority.substr(at + 1);

    /* 포트를 뗀다 — IPv6 는 대괄호 뒤의 콜론만 포트다. */
    std::wstring host = authority;
    if (!host.empty() && host[0] == L'[') {
        auto close = host.find(L']');
        if (close != std::wstring::npos) host = host.substr(0, close + 1);
    }
    else {
        auto portColon = host.find(L':');
        if (portColon != std::wstring::npos) host = host.substr(0, portColon);
    }
    host = ToLowerW(host);

    if (host == L"localhost" || EndsWith(host, L".localhost") ||
        host == L"127.0.0.1" || host == L"[::1]" ||
        host == L"local") {   /* LOCAL_URL_PREFIX_LEGACY */
        return true;
    }

    for (const auto& vh : m_virtualHosts) {
        if (host == ToLowerW(vh)) return true;
    }

    return false;
}

void WebViewContext::ApplyContextMenuSetting() {
    if (!m_webview) return;

    ComPtr<ICoreWebView2Settings> settings;
    m_webview->get_Settings(&settings);
    if (!settings) return;

    settings->put_AreDefaultContextMenusEnabled(
        (m_defaultMenusWanted || m_contextMenuCb) ? TRUE : FALSE);
}

void WebViewContext::SetDocumentCreatedScript(const wchar_t* script) {
    m_docScript = script ? script : L"";
    ApplyDocumentCreatedScript();
}

/* 주의: 등록 id 는 <b>비동기로</b> 온다. 그 사이 스크립트가 또 바뀌면 먼저 부탁한 것의 id 는 뗄 수 없다 —
   세대 번호로 가려, 늦게 도착한 옛 id 는 오자마자 뗀다. 안 그러면 옛 테마 스크립트가 남아
   새 것보다 <b>먼저</b> 돌고(등록 차례), 둘이 같은 자리를 다투게 된다. */
void WebViewContext::ApplyDocumentCreatedScript() {
    if (!m_webview) return;

    if (!m_docScriptId.empty()) {
        m_webview->RemoveScriptToExecuteOnDocumentCreated(m_docScriptId.c_str());
        m_docScriptId.clear();
    }

    int gen = ++m_docScriptGen;
    if (m_docScript.empty()) return;

    auto alive = m_alive;
    ComPtr<ICoreWebView2> wv = m_webview;
    m_webview->AddScriptToExecuteOnDocumentCreated(m_docScript.c_str(),
        Callback<ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandler>(
            [this, alive, wv, gen](HRESULT hr, LPCWSTR id) -> HRESULT {
                if (FAILED(hr) || !id) return S_OK;
                if (!alive->load()) return S_OK;

                if (gen != m_docScriptGen) {
                    wv->RemoveScriptToExecuteOnDocumentCreated(id);
                    return S_OK;
                }

                m_docScriptId = id;
                return S_OK;
            }
        ).Get());
}

void WebViewContext::SetPreferredColorScheme(int scheme) {
    if (scheme < 0 || scheme > 2) return;
    m_colorScheme = scheme;
    ApplyPreferredColorScheme();
}

void WebViewContext::ApplyPreferredColorScheme() {
    if (!m_webview || m_colorScheme < 0) return;

    ComPtr<ICoreWebView2_13> wv13;
    if (FAILED(m_webview.As(&wv13)) || !wv13) return;

    ComPtr<ICoreWebView2Profile> profile;
    if (FAILED(wv13->get_Profile(&profile)) || !profile) return;

    profile->put_PreferredColorScheme((COREWEBVIEW2_PREFERRED_COLOR_SCHEME)m_colorScheme);
}

void WebViewContext::SetPermissionRequestedCallback(WebViewPermissionRequestedCB cb, void* userData) {
    m_permissionCb = cb;
    m_permissionUserData = userData;
}

void WebViewContext::SetScriptDialogCallback(WebViewScriptDialogCB cb, void* userData) {
    m_scriptDialogCb = cb;
    m_scriptDialogUserData = userData;
}

void WebViewContext::SetContextMenuCallback(WebViewContextMenuCB cb, void* userData) {
    m_contextMenuCb = cb;
    m_contextMenuUserData = userData;
    ApplyContextMenuSetting();
}

/* 주의: <b>콜백을 부른 뒤로는 this 를 만지지 않는다.</b> 호스트가 모달을 띄운 사이 탭을 닫으면
   이 객체는 이미 없다. 필요한 값은 부르기 전에 지역으로 떠 두고, 뒤에서는 args 만 쓴다
   (args 는 DeferredUi 가 참조를 쥐고 있어 살아 있다). */
void WebViewContext::RunScriptDialog(ICoreWebView2ScriptDialogOpeningEventArgs* args) {
    WebViewScriptDialogCB cb = m_scriptDialogCb;
    void* userData = m_scriptDialogUserData;
    if (!cb) return;

    COREWEBVIEW2_SCRIPT_DIALOG_KIND kind = COREWEBVIEW2_SCRIPT_DIALOG_KIND_ALERT;
    args->get_Kind(&kind);

    wchar_t* uri = nullptr;
    wchar_t* message = nullptr;
    wchar_t* defaultText = nullptr;
    args->get_Uri(&uri);
    args->get_Message(&message);
    args->get_DefaultText(&defaultText);

    /* prompt 의 입력값을 받을 자리. 32K 글자면 prompt 로 오갈 글에는 넉넉하다. */
    std::vector<wchar_t> result(32768, L'\0');

    int accept = cb(this, (int)kind,
        uri ? uri : L"", message ? message : L"", defaultText ? defaultText : L"",
        result.data(), (int)result.size(), userData);

    result.back() = L'\0';

    if (accept) {
        if (kind == COREWEBVIEW2_SCRIPT_DIALOG_KIND_PROMPT) {
            args->put_ResultText(result.data());
        }
        args->Accept();
    }

    if (uri) CoTaskMemFree(uri);
    if (message) CoTaskMemFree(message);
    if (defaultText) CoTaskMemFree(defaultText);
}

static std::wstring TakeCoString(LPWSTR s) {
    std::wstring r = s ? s : L"";
    if (s) CoTaskMemFree(s);
    return r;
}

void WebViewContext::RunContextMenu(ICoreWebView2ContextMenuRequestedEventArgs* args) {
    /* 기본은 「아무 메뉴도 띄우지 않는다」 — 아래에서 고른 것이 있을 때만 바꾼다. */
    args->put_Handled(TRUE);

    WebViewContextMenuCB cb = m_contextMenuCb;
    void* userData = m_contextMenuUserData;
    bool defaultWanted = m_defaultMenusWanted;
    if (!cb) return;

    POINT location = {};
    args->get_Location(&location);

    int targetKind = 0;
    BOOL editable = FALSE;
    std::wstring pageUri;
    std::wstring linkUri;
    std::wstring sourceUri;
    std::wstring selection;

    ComPtr<ICoreWebView2ContextMenuTarget> target;
    if (SUCCEEDED(args->get_ContextMenuTarget(&target)) && target) {
        COREWEBVIEW2_CONTEXT_MENU_TARGET_KIND tk = COREWEBVIEW2_CONTEXT_MENU_TARGET_KIND_PAGE;
        target->get_Kind(&tk);
        targetKind = (int)tk;
        target->get_IsEditable(&editable);

        LPWSTR s = nullptr;
        target->get_PageUri(&s);
        pageUri = TakeCoString(s);

        BOOL has = FALSE;
        if (SUCCEEDED(target->get_HasLinkUri(&has)) && has) {
            s = nullptr;
            target->get_LinkUri(&s);
            linkUri = TakeCoString(s);
        }
        has = FALSE;
        if (SUCCEEDED(target->get_HasSourceUri(&has)) && has) {
            s = nullptr;
            target->get_SourceUri(&s);
            sourceUri = TakeCoString(s);
        }
        has = FALSE;
        if (SUCCEEDED(target->get_HasSelection(&has)) && has) {
            s = nullptr;
            target->get_SelectionText(&s);
            selection = TakeCoString(s);
        }
    }

    /* 주의: 문자열을 먼저 다 모은 뒤 포인터를 뜬다 — 벡터가 자라며 옮기면 앞서 뜬 포인터가 무효가 된다. */
    std::vector<std::wstring> names;
    std::vector<std::wstring> labels;
    std::vector<std::wstring> shortcuts;
    std::vector<WebViewContextMenuItem> items;

    ComPtr<ICoreWebView2ContextMenuItemCollection> coll;
    UINT32 count = 0;
    if (SUCCEEDED(args->get_MenuItems(&coll)) && coll) {
        coll->get_Count(&count);
    }

    names.resize(count);
    labels.resize(count);
    shortcuts.resize(count);
    items.resize(count);

    for (UINT32 i = 0; i < count; ++i) {
        WebViewContextMenuItem& item = items[i];
        item = {};

        ComPtr<ICoreWebView2ContextMenuItem> src;
        if (FAILED(coll->GetValueAtIndex(i, &src)) || !src) {
            item.kind = COREWEBVIEW2_CONTEXT_MENU_ITEM_KIND_SEPARATOR;
            continue;
        }

        INT32 id = 0;
        src->get_CommandId(&id);
        item.commandId = id;

        COREWEBVIEW2_CONTEXT_MENU_ITEM_KIND kind = COREWEBVIEW2_CONTEXT_MENU_ITEM_KIND_COMMAND;
        src->get_Kind(&kind);
        item.kind = (int)kind;

        BOOL b = FALSE;
        src->get_IsEnabled(&b);
        item.isEnabled = b ? 1 : 0;
        b = FALSE;
        src->get_IsChecked(&b);
        item.isChecked = b ? 1 : 0;

        LPWSTR s = nullptr;
        src->get_Name(&s);
        names[i] = TakeCoString(s);
        s = nullptr;
        src->get_Label(&s);
        labels[i] = TakeCoString(s);
        s = nullptr;
        src->get_ShortcutKeyDescription(&s);
        shortcuts[i] = TakeCoString(s);
    }

    for (UINT32 i = 0; i < count; ++i) {
        items[i].name = names[i].c_str();
        items[i].label = labels[i].c_str();
        items[i].shortcut = shortcuts[i].c_str();
    }

    WebViewContextMenuInfo info = {};
    info.structSize = sizeof(info);
    info.x = location.x;
    info.y = location.y;
    info.targetKind = targetKind;
    info.isEditable = editable ? 1 : 0;
    info.pageUri = pageUri.c_str();
    info.linkUri = linkUri.c_str();
    info.sourceUri = sourceUri.c_str();
    info.selectionText = selection.c_str();
    info.itemCount = (int)count;
    info.items = items.empty() ? nullptr : items.data();

    int chosen = cb(this, &info, userData);

    if (chosen >= 0) {
        args->put_SelectedCommandId(chosen);
    }
    else if (chosen == WEBVIEW_MENU_DEFAULT && defaultWanted) {
        args->put_Handled(FALSE);
    }
}

/* ================================================================ */
/*  Print — PDF · 프린터                                            */
/* ================================================================ */

/* 호스트가 준 설정 한 벌을 WebView2 의 인쇄 설정으로 옮긴다.

   주의: <b>structSize 로 「어디까지 왔는지」를 본다.</b> 옛 exe 가 짧은 구조체를 넘길 수 있고,
   그 뒤를 읽으면 남의 스택을 읽는 것이다. 필드마다 그 자리까지 왔는지 확인한다.
   주의: 값 0 은 「정하지 않음」이다 — 그 자리는 손대지 않아 WebView2 의 기본값이 산다. */
static void ApplyPrintSettings(ICoreWebView2PrintSettings* dst,
                               const WebViewPrintSettings* src)
{
    if (!dst) return;

    /* 설정을 주지 않았어도 <b>배경만은 켠다</b> — 코드 블록 바탕색과 표 머리글 음영이
       사라지는 것이 「인쇄가 무너진다」로 겪히는 가장 흔한 모습이다. */
    dst->put_ShouldPrintBackgrounds(TRUE);

    if (!src) return;

    const int size = src->structSize;
    auto has = [size](size_t offsetEnd) { return size >= static_cast<int>(offsetEnd); };

    if (has(offsetof(WebViewPrintSettings, orientation) + sizeof(int)))
    {
        dst->put_Orientation(src->orientation == 1
            ? COREWEBVIEW2_PRINT_ORIENTATION_LANDSCAPE
            : COREWEBVIEW2_PRINT_ORIENTATION_PORTRAIT);
    }

    if (has(offsetof(WebViewPrintSettings, scaleFactor) + sizeof(double)) && src->scaleFactor > 0)
    {
        dst->put_ScaleFactor(src->scaleFactor);
    }

    if (has(offsetof(WebViewPrintSettings, pageHeight) + sizeof(double)))
    {
        if (src->pageWidth > 0)  dst->put_PageWidth(src->pageWidth);
        if (src->pageHeight > 0) dst->put_PageHeight(src->pageHeight);
    }

    if (has(offsetof(WebViewPrintSettings, marginRight) + sizeof(double)))
    {
        /* 주의: 여백은 0 도 뜻이 있는 값이다(「여백 없음」) — 그래서 <b>음수만</b> 거른다. */
        if (src->marginTop    >= 0) dst->put_MarginTop(src->marginTop);
        if (src->marginBottom >= 0) dst->put_MarginBottom(src->marginBottom);
        if (src->marginLeft   >= 0) dst->put_MarginLeft(src->marginLeft);
        if (src->marginRight  >= 0) dst->put_MarginRight(src->marginRight);
    }

    if (has(offsetof(WebViewPrintSettings, printBackgrounds) + sizeof(int)))
    {
        dst->put_ShouldPrintBackgrounds(src->printBackgrounds ? TRUE : FALSE);
    }

    if (has(offsetof(WebViewPrintSettings, headerAndFooter) + sizeof(int)))
    {
        dst->put_ShouldPrintHeaderAndFooter(src->headerAndFooter ? TRUE : FALSE);
    }

    if (has(offsetof(WebViewPrintSettings, headerTitle) + sizeof(const wchar_t*)) && src->headerTitle)
    {
        dst->put_HeaderTitle(src->headerTitle);
    }

    if (has(offsetof(WebViewPrintSettings, footerUri) + sizeof(const wchar_t*)) && src->footerUri)
    {
        dst->put_FooterUri(src->footerUri);
    }

    if (has(offsetof(WebViewPrintSettings, printerName) + sizeof(const wchar_t*)) && src->printerName)
    {
        /* 주의: <c>PrinterName</c> 은 <b>ICoreWebView2PrintSettings2</b> 에 있다 — 런타임이 오래되면
           없고, 그때는 기본 프린터로 찍힌다(설정 하나 때문에 인쇄 전체를 막지 않는다). */
        ComPtr<ICoreWebView2PrintSettings2> settings2;
        if (SUCCEEDED(dst->QueryInterface(IID_PPV_ARGS(&settings2))) && settings2)
        {
            settings2->put_PrinterName(src->printerName);
        }
    }
}

/* 인쇄 설정 객체를 하나 만든다. 못 만들면 nullptr. */
ComPtr<ICoreWebView2PrintSettings> WebViewContext::MakePrintSettings(const WebViewPrintSettings* src)
{
    ComPtr<ICoreWebView2PrintSettings> settings;

    ComPtr<ICoreWebView2Environment6> env6;
    if (!m_env || FAILED(m_env->QueryInterface(IID_PPV_ARGS(&env6))) || !env6) return settings;
    if (FAILED(env6->CreatePrintSettings(&settings)) || !settings) return settings;

    ApplyPrintSettings(settings.Get(), src);
    return settings;
}

int WebViewContext::PrintToPdfEx(const wchar_t* filePath, const WebViewPrintSettings* src,
                                 WebViewPrintCompletedCB cb, void* userData)
{
    if (!m_ready || !m_webview || !filePath) return 0;

    ComPtr<ICoreWebView2_7> webview7;
    if (FAILED(m_webview->QueryInterface(IID_PPV_ARGS(&webview7))) || !webview7) return 0;

    ComPtr<ICoreWebView2PrintSettings> settings = MakePrintSettings(src);
    if (!settings) return 0;

    /* 주의: <b>기다리지 않는다.</b> 예전 판은 여기서 최대 30초 메시지 펌프를 돌렸고, 그동안
       사용자가 창을 닫으면 해제 중인 컨트롤 위에서 콜백이 돌았다 — 「닫히지 않는 앱」을
       만드는 것과 같은 모양이다.
       주의: <b>생존 표식을 캡처한다</b>(this 가 아니라). 콜백이 돌 때 이 컨텍스트가 이미
       사라졌을 수 있고, 그때는 조용히 물러나야 한다. */
    auto alive = m_alive;

    HRESULT hr = webview7->PrintToPdf(filePath, settings.Get(),
        Callback<ICoreWebView2PrintToPdfCompletedHandler>(
            [alive, cb, userData](HRESULT errorCode, BOOL isSuccessful) -> HRESULT {
                if (cb && alive && alive->load())
                {
                    cb((SUCCEEDED(errorCode) && isSuccessful) ? 1 : 0, userData);
                }
                return S_OK;
            }
        ).Get()
    );

    return SUCCEEDED(hr) ? 1 : 0;
}

int WebViewContext::Print(const WebViewPrintSettings* src, int showDialog,
                          WebViewPrintCompletedCB cb, void* userData)
{
    if (!m_ready || !m_webview) return 0;

    /* ICoreWebView2_16 — 런타임이 오래되면 없다. 그때는 조용히 실패하고 0 을 돌려준다
       (부르는 쪽이 옛 길로 물러날 수 있게). */
    ComPtr<ICoreWebView2_16> webview16;
    if (FAILED(m_webview->QueryInterface(IID_PPV_ARGS(&webview16))) || !webview16) return 0;

    if (showDialog)
    {
        /* 주의: 대화상자 판에서는 settings 를 쓰지 않는다 — 미리보기가 자기 설정을 쥔다.
           주의: 결과도 오지 않는다(사용자가 언제 닫을지 우리는 모른다). 그래서 여기서
             cb 를 부르지 않는다 — 부르면 「찍었다」는 거짓말이 된다. */
        HRESULT hr = webview16->ShowPrintUI(COREWEBVIEW2_PRINT_DIALOG_KIND_BROWSER);
        return SUCCEEDED(hr) ? 1 : 0;
    }

    ComPtr<ICoreWebView2PrintSettings> settings = MakePrintSettings(src);
    if (!settings) return 0;

    auto alive = m_alive;

    HRESULT hr = webview16->Print(settings.Get(),
        Callback<ICoreWebView2PrintCompletedHandler>(
            [alive, cb, userData](HRESULT errorCode, COREWEBVIEW2_PRINT_STATUS status) -> HRESULT {
                if (cb && alive && alive->load())
                {
                    cb((SUCCEEDED(errorCode) && status == COREWEBVIEW2_PRINT_STATUS_SUCCEEDED) ? 1 : 0,
                       userData);
                }
                return S_OK;
            }
        ).Get()
    );

    return SUCCEEDED(hr) ? 1 : 0;
}

/* ================================================================ */
/*  Print to PDF — 옛 동기 판                                       */
/* ================================================================ */

/* 주의: <b>캡처 없는 람다를 쓰지 않는다.</b> 콜백 타입이 __stdcall 인데, 람다가 자동으로
   바뀌는 함수 포인터는 <b>기본 호출 규약</b>이다 — x64 에는 규약이 하나뿐이라 티가 안 나지만
   <b>Win32 빌드에서 스택이 어긋난다</b>. 이 DLL 은 32비트로도 빌드된다. */
struct SyncPdfWaiter { HANDLE ev; int result; };

static void __stdcall SyncPdfDone(int success, void* userData)
{
    auto* w = static_cast<SyncPdfWaiter*>(userData);
    if (!w) return;
    w->result = success;
    SetEvent(w->ev);
}

int WebViewContext::PrintToPdf(const wchar_t* filePath, int orientation,
                               double scaleFactor, int headerFooter)
{
    /* 주의: <b>남겨 두되 새 길 위에 얹는다.</b> 이미 이 export 를 쓰는 앱이 있고, 같은 일을
       두 벌로 적으면 한쪽만 고쳐지는 날이 온다.
       주의: 여전히 <b>최대 30초 창이 멈춘다</b> — 그것이 이 판의 계약이다. 새 코드는
         PrintToPdfEx 를 쓴다(WebViewLib.h 의 설명 참조). */
    WebViewPrintSettings s = {};
    s.structSize      = sizeof(WebViewPrintSettings);
    s.orientation     = orientation;
    s.scaleFactor     = scaleFactor > 0 ? scaleFactor : 1.0;
    s.marginTop       = -1;   /* 건드리지 않는다 — 옛 판은 여백을 손대지 않았다 */
    s.marginBottom    = -1;
    s.marginLeft      = -1;
    s.marginRight     = -1;
    s.printBackgrounds = 1;
    s.headerAndFooter = headerFooter ? 1 : 0;

    HANDLE hEvent = CreateEventW(nullptr, TRUE, FALSE, nullptr);
    if (!hEvent) return 0;

    SyncPdfWaiter waiter{ hEvent, 0 };

    if (!PrintToPdfEx(filePath, &s, SyncPdfDone, &waiter))
    {
        CloseHandle(hEvent);
        return 0;
    }

    PumpWaitForEvent(hEvent, 30000);
    CloseHandle(hEvent);
    return waiter.result;
}


/* ================================================================ */
/*  확장 API — 요청 가로채기 · 요청 탐색 · 쿠키 · 배율 · 일시 중단   */
/* ================================================================ */

/* 가로챈 요청 한 건 — 호스트 콜백이 도는 동안만 산다(HWebRequest 가 이것을 가리킨다). */
struct WebRequestScope {
    ICoreWebView2Environment*                   env;
    ICoreWebView2WebResourceRequestedEventArgs* args;
    ICoreWebView2WebResourceRequest*            request;
    bool                                        responded;
};

/* WebView2 필터와 같은 규칙의 와일드카드 — * 는 0 글자 이상, ? 는 한 글자. 대소문자는 가리지 않는다. */
static bool WildcardMatch(const wchar_t* pat, const wchar_t* str) {
    const wchar_t* star = nullptr;
    const wchar_t* back = nullptr;
    while (*str) {
        if (*pat == L'*') {
            star = pat++;
            back = str;
        }
        else if (*pat == L'?' || towlower(*pat) == towlower(*str)) {
            ++pat;
            ++str;
        }
        else if (star) {
            pat = star + 1;
            str = ++back;
        }
        else {
            return false;
        }
    }
    while (*pat == L'*') ++pat;
    return *pat == 0;
}

static bool StartsWithI(const std::wstring& s, const wchar_t* prefix) {
    size_t n = wcslen(prefix);
    return s.size() >= n && _wcsnicmp(s.c_str(), prefix, n) == 0;
}

static std::wstring JoinRequestHeaders(ICoreWebView2HttpRequestHeaders* headers) {
    std::wstring out;
    if (!headers) return out;
    ComPtr<ICoreWebView2HttpHeadersCollectionIterator> it;
    if (FAILED(headers->GetIterator(&it)) || !it) return out;
    BOOL has = FALSE;
    while (SUCCEEDED(it->get_HasCurrentHeader(&has)) && has) {
        LPWSTR name = nullptr;
        LPWSTR value = nullptr;
        if (SUCCEEDED(it->GetCurrentHeader(&name, &value))) {
            if (!out.empty()) out += L"\r\n";
            out += name ? name : L"";
            out += L": ";
            out += value ? value : L"";
        }
        if (name) CoTaskMemFree(name);
        if (value) CoTaskMemFree(value);
        BOOL next = FALSE;
        if (FAILED(it->MoveNext(&next)) || !next) break;
    }
    return out;
}

static int ResultOf(HRESULT hr) {
    return SUCCEEDED(hr) ? WEBVIEW_OK : WEBVIEW_FAILED;
}

void WebViewContext::EnsureRequestEvent() {
    if (m_requestEventWired || !m_webview) return;
    m_requestEventWired = true;

    m_webview->add_WebResourceRequested(
        Callback<ICoreWebView2WebResourceRequestedEventHandler>(
            [this](ICoreWebView2* /*sender*/,
                   ICoreWebView2WebResourceRequestedEventArgs* args) -> HRESULT {
                return OnWebResourceRequested(args);
            }
        ).Get(),
        nullptr
    );
}

bool WebViewContext::MatchesHostFilter(const std::wstring& uri, int context) const {
    for (const auto& f : m_hostFilters) {
        if (f.second != COREWEBVIEW2_WEB_RESOURCE_CONTEXT_ALL && f.second != context) continue;
        if (WildcardMatch(f.first.c_str(), uri.c_str())) return true;
    }
    return false;
}

HRESULT WebViewContext::OnWebResourceRequested(ICoreWebView2WebResourceRequestedEventArgs* args) {
    ComPtr<ICoreWebView2WebResourceRequest> request;
    if (FAILED(args->get_Request(&request)) || !request) return S_OK;

    LPWSTR uriRaw = nullptr;
    request->get_Uri(&uriRaw);
    std::wstring uri = uriRaw ? uriRaw : L"";
    if (uriRaw) CoTaskMemFree(uriRaw);

    bool isLocal = m_resHandlerInstalled &&
        (StartsWithI(uri, SCRES_SCHEME L":") || StartsWithI(uri, LOCAL_URL_PREFIX_LEGACY));

    if (m_webReqCb && !m_hostFilters.empty()) {
        COREWEBVIEW2_WEB_RESOURCE_CONTEXT ctx = COREWEBVIEW2_WEB_RESOURCE_CONTEXT_ALL;
        args->get_ResourceContext(&ctx);
        if (MatchesHostFilter(uri, (int)ctx)) {
            LPWSTR methodRaw = nullptr;
            request->get_Method(&methodRaw);
            std::wstring method = methodRaw ? methodRaw : L"GET";
            if (methodRaw) CoTaskMemFree(methodRaw);

            ComPtr<ICoreWebView2HttpRequestHeaders> headers;
            request->get_Headers(&headers);
            std::wstring headerText = JoinRequestHeaders(headers.Get());

            WebRequestScope scope = { m_env.Get(), args, request.Get(), false };
            WebViewWebRequestInfo info = {};
            info.structSize = sizeof(info);
            info.request = &scope;
            info.uri = uri.c_str();
            info.method = method.c_str();
            info.headers = headerText.c_str();
            info.resourceContext = (int)ctx;

            /* 주의: 콜백 안에서 웹뷰가 해제될 수 있다 — 돌아온 뒤에는 생존 표식부터 본다. */
            auto alive = m_alive;
            int handled = m_webReqCb(reinterpret_cast<HWebView>(this), &info, m_webReqUserData);
            if (!alive->load()) return S_OK;
            if (handled || scope.responded) return S_OK;
        }
    }

    if (isLocal) return ServeLocalResource(args);
    return S_OK;
}

int WebViewContext::AddRequestFilter(const wchar_t* pattern, int context) {
    if (!pattern || !pattern[0] || context < 0) return WEBVIEW_INVALID_ARG;
    m_hostFilters.emplace_back(pattern, context);
    if (!m_webview) return WEBVIEW_OK;   /* ApplyDeferredState 가 건다 */

    m_hostFiltersApplied = true;
    HRESULT hr = m_webview->AddWebResourceRequestedFilter(
        pattern, (COREWEBVIEW2_WEB_RESOURCE_CONTEXT)context);
    EnsureRequestEvent();
    return ResultOf(hr);
}

int WebViewContext::RemoveRequestFilter(const wchar_t* pattern, int context) {
    if (!pattern || !pattern[0]) return WEBVIEW_INVALID_ARG;
    auto it = std::find_if(m_hostFilters.begin(), m_hostFilters.end(),
        [&](const std::pair<std::wstring, int>& f) { return f.first == pattern && f.second == context; });
    if (it == m_hostFilters.end()) return WEBVIEW_INVALID_ARG;
    m_hostFilters.erase(it);
    if (!m_webview || !m_hostFiltersApplied) return WEBVIEW_OK;

    return ResultOf(m_webview->RemoveWebResourceRequestedFilter(
        pattern, (COREWEBVIEW2_WEB_RESOURCE_CONTEXT)context));
}

void WebViewContext::SetWebResourceRequestedCallback(WebViewWebResourceRequestedCB cb, void* userData) {
    m_webReqCb = cb;
    m_webReqUserData = userData;
}

int WebRequestSetHeader(HWebRequest request, const wchar_t* name, const wchar_t* value) {
    auto* scope = static_cast<WebRequestScope*>(request);
    if (!scope || !name || !name[0]) return WEBVIEW_INVALID_ARG;
    ComPtr<ICoreWebView2HttpRequestHeaders> headers;
    HRESULT hr = scope->request->get_Headers(&headers);
    if (FAILED(hr) || !headers) return WEBVIEW_FAILED;
    return ResultOf(headers->SetHeader(name, value ? value : L""));
}

int WebRequestRemoveHeader(HWebRequest request, const wchar_t* name) {
    auto* scope = static_cast<WebRequestScope*>(request);
    if (!scope || !name || !name[0]) return WEBVIEW_INVALID_ARG;
    ComPtr<ICoreWebView2HttpRequestHeaders> headers;
    HRESULT hr = scope->request->get_Headers(&headers);
    if (FAILED(hr) || !headers) return WEBVIEW_FAILED;
    return ResultOf(headers->RemoveHeader(name));
}

int WebRequestSetResponse(HWebRequest request, int statusCode, const wchar_t* reasonPhrase,
                          const wchar_t* headers, const void* body, int bodyLen) {
    auto* scope = static_cast<WebRequestScope*>(request);
    if (!scope || statusCode < 100 || statusCode > 999 || bodyLen < 0) return WEBVIEW_INVALID_ARG;
    if (!scope->env) return WEBVIEW_NOT_READY;

    ComPtr<IStream> stream;
    if (body && bodyLen > 0) {
        stream.Attach(SHCreateMemStream(static_cast<const BYTE*>(body), (UINT)bodyLen));
        if (!stream) return WEBVIEW_FAILED;
    }

    ComPtr<ICoreWebView2WebResourceResponse> response;
    HRESULT hr = scope->env->CreateWebResourceResponse(stream.Get(), statusCode,
        reasonPhrase ? reasonPhrase : L"", headers ? headers : L"", &response);
    if (FAILED(hr) || !response) return WEBVIEW_FAILED;
    hr = scope->args->put_Response(response.Get());
    if (SUCCEEDED(hr)) scope->responded = true;
    return ResultOf(hr);
}

/* ---------- 응답 관찰 ---------- */

int WebViewContext::SetWebResourceResponseReceivedCallback(int minStatus,
    WebViewWebResourceResponseCB cb, void* userData) {
    m_respCb = cb;
    m_respUserData = userData;
    m_respMinStatus = minStatus;

    if (!m_webview) return WEBVIEW_OK;   /* ApplyDeferredState 가 건다 */
    ComPtr<ICoreWebView2_2> wv2;
    if (FAILED(m_webview.As(&wv2)) || !wv2) return WEBVIEW_NOT_SUPPORTED;

    if (cb) WireResponseReceived();
    else    UnwireResponseReceived();
    return m_respWired == (cb != nullptr) ? WEBVIEW_OK : WEBVIEW_FAILED;
}

void WebViewContext::WireResponseReceived() {
    if (m_respWired || !m_webview || !m_respCb) return;
    ComPtr<ICoreWebView2_2> wv2;
    if (FAILED(m_webview.As(&wv2)) || !wv2) return;

    HRESULT hr = wv2->add_WebResourceResponseReceived(
        Callback<ICoreWebView2WebResourceResponseReceivedEventHandler>(
            [this](ICoreWebView2* /*sender*/,
                   ICoreWebView2WebResourceResponseReceivedEventArgs* args) -> HRESULT {
                if (!m_respCb) return S_OK;
                ComPtr<ICoreWebView2WebResourceResponseView> view;
                if (FAILED(args->get_Response(&view)) || !view) return S_OK;
                int status = 0;
                view->get_StatusCode(&status);
                if (status < m_respMinStatus) return S_OK;

                ComPtr<ICoreWebView2WebResourceRequest> request;
                std::wstring uri;
                if (SUCCEEDED(args->get_Request(&request)) && request) {
                    LPWSTR raw = nullptr;
                    request->get_Uri(&raw);
                    if (raw) { uri = raw; CoTaskMemFree(raw); }
                }
                m_respCb(reinterpret_cast<HWebView>(this), uri.c_str(), status, m_respUserData);
                return S_OK;
            }
        ).Get(),
        &m_respToken);
    m_respWired = SUCCEEDED(hr);
}

void WebViewContext::UnwireResponseReceived() {
    if (!m_respWired || !m_webview) return;
    ComPtr<ICoreWebView2_2> wv2;
    if (SUCCEEDED(m_webview.As(&wv2)) && wv2) {
        wv2->remove_WebResourceResponseReceived(m_respToken);
    }
    m_respWired = false;
    m_respToken = {};
}

/* ---------- 요청 탐색 ---------- */

int WebViewContext::NavigateWithRequest(const wchar_t* uri, const wchar_t* method,
    const wchar_t* headers, const void* body, int bodyLen) {
    if (!uri || !uri[0] || bodyLen < 0) return WEBVIEW_INVALID_ARG;
    if (!m_webview || !m_env) {
        ReportNotReady(L"NavigateWithRequest");
        return WEBVIEW_NOT_READY;
    }

    ComPtr<ICoreWebView2Environment2> env2;
    ComPtr<ICoreWebView2_2> wv2;
    if (FAILED(m_env.As(&env2)) || !env2 || FAILED(m_webview.As(&wv2)) || !wv2)
        return WEBVIEW_NOT_SUPPORTED;

    ComPtr<IStream> stream;
    if (body && bodyLen > 0) {
        stream.Attach(SHCreateMemStream(static_cast<const BYTE*>(body), (UINT)bodyLen));
        if (!stream) return WEBVIEW_FAILED;
    }

    ComPtr<ICoreWebView2WebResourceRequest> request;
    HRESULT hr = env2->CreateWebResourceRequest(uri,
        (method && method[0]) ? method : L"GET", stream.Get(),
        headers ? headers : L"", &request);
    if (FAILED(hr) || !request) return WEBVIEW_FAILED;
    return ResultOf(wv2->NavigateWithWebResourceRequest(request.Get()));
}

/* ---------- 쿠키 · 탐색 데이터 ---------- */

static HRESULT GetCookieManagerOf(ICoreWebView2* webview, ComPtr<ICoreWebView2CookieManager>& out) {
    ComPtr<ICoreWebView2_2> wv2;
    HRESULT hr = webview->QueryInterface(IID_PPV_ARGS(&wv2));
    if (FAILED(hr) || !wv2) return E_NOINTERFACE;
    hr = wv2->get_CookieManager(&out);
    return (SUCCEEDED(hr) && out) ? S_OK : E_FAIL;
}

/* 쿠키 관리자를 얻는다. 못 얻으면 돌려줄 코드를 code 에 둔다. */
#define WV_COOKIE_MANAGER(mgr, code)                                            \
    if (!m_webview) { ReportNotReady(L"CookieManager"); return WEBVIEW_NOT_READY; } \
    ComPtr<ICoreWebView2CookieManager> mgr;                                     \
    {                                                                           \
        HRESULT hrMgr = GetCookieManagerOf(m_webview.Get(), mgr);               \
        if (hrMgr == E_NOINTERFACE) return WEBVIEW_NOT_SUPPORTED;               \
        if (FAILED(hrMgr)) return code;                                         \
    }

int WebViewContext::AddCookie(const wchar_t* name, const wchar_t* value, const wchar_t* domain,
    const wchar_t* path, int isHttpOnly, int isSecure, double expiresUnix) {
    if (!name || !name[0] || !domain || !domain[0]) return WEBVIEW_INVALID_ARG;
    WV_COOKIE_MANAGER(mgr, WEBVIEW_FAILED)

    ComPtr<ICoreWebView2Cookie> cookie;
    HRESULT hr = mgr->CreateCookie(name, value ? value : L"", domain,
        (path && path[0]) ? path : L"/", &cookie);
    if (FAILED(hr) || !cookie) return WEBVIEW_FAILED;
    cookie->put_IsHttpOnly(isHttpOnly ? TRUE : FALSE);
    cookie->put_IsSecure(isSecure ? TRUE : FALSE);
    if (expiresUnix > 0) cookie->put_Expires(expiresUnix);
    return ResultOf(mgr->AddOrUpdateCookie(cookie.Get()));
}

int WebViewContext::DeleteCookies(const wchar_t* name, const wchar_t* domain, const wchar_t* path) {
    if (!name || !name[0]) return WEBVIEW_INVALID_ARG;
    WV_COOKIE_MANAGER(mgr, WEBVIEW_FAILED)
    return ResultOf(mgr->DeleteCookiesWithDomainAndPath(name,
        domain ? domain : L"", path ? path : L""));
}

int WebViewContext::DeleteAllCookies() {
    WV_COOKIE_MANAGER(mgr, WEBVIEW_FAILED)
    return ResultOf(mgr->DeleteAllCookies());
}

int WebViewContext::GetCookies(const wchar_t* uri, WebViewCookiesCB cb, void* userData) {
    if (!uri || !uri[0] || !cb) return WEBVIEW_INVALID_ARG;
    WV_COOKIE_MANAGER(mgr, WEBVIEW_FAILED)

    auto alive = m_alive;
    HWebView self = reinterpret_cast<HWebView>(this);
    HRESULT hr = mgr->GetCookies(uri,
        Callback<ICoreWebView2GetCookiesCompletedHandler>(
            [alive, self, cb, userData](HRESULT result, ICoreWebView2CookieList* list) -> HRESULT {
                if (!alive->load()) { cb(self, WEBVIEW_NOT_READY, L"", userData); return S_OK; }
                if (FAILED(result) || !list) { cb(self, WEBVIEW_FAILED, L"", userData); return S_OK; }
                UINT count = 0;
                list->get_Count(&count);
                std::wstring text;
                for (UINT i = 0; i < count; ++i) {
                    ComPtr<ICoreWebView2Cookie> c;
                    if (FAILED(list->GetValueAtIndex(i, &c)) || !c) continue;
                    LPWSTR n = nullptr;
                    LPWSTR v = nullptr;
                    c->get_Name(&n);
                    c->get_Value(&v);
                    if (!text.empty()) text += L"; ";
                    text += n ? n : L"";
                    text += L"=";
                    text += v ? v : L"";
                    if (n) CoTaskMemFree(n);
                    if (v) CoTaskMemFree(v);
                }
                cb(self, (int)count, text.c_str(), userData);
                return S_OK;
            }
        ).Get());
    return ResultOf(hr);
}

int WebViewContext::DeleteCookiesForUri(const wchar_t* uri, WebViewResultCB cb, void* userData) {
    if (!uri || !uri[0]) return WEBVIEW_INVALID_ARG;
    WV_COOKIE_MANAGER(mgr, WEBVIEW_FAILED)

    auto alive = m_alive;
    HWebView self = reinterpret_cast<HWebView>(this);
    ComPtr<ICoreWebView2CookieManager> keep = mgr;
    HRESULT hr = mgr->GetCookies(uri,
        Callback<ICoreWebView2GetCookiesCompletedHandler>(
            [alive, self, cb, userData, keep](HRESULT result, ICoreWebView2CookieList* list) -> HRESULT {
                if (!alive->load()) { if (cb) cb(self, WEBVIEW_NOT_READY, userData); return S_OK; }
                if (FAILED(result) || !list) { if (cb) cb(self, WEBVIEW_FAILED, userData); return S_OK; }
                UINT count = 0;
                list->get_Count(&count);
                int deleted = 0;
                for (UINT i = 0; i < count; ++i) {
                    ComPtr<ICoreWebView2Cookie> c;
                    if (FAILED(list->GetValueAtIndex(i, &c)) || !c) continue;
                    if (SUCCEEDED(keep->DeleteCookie(c.Get()))) ++deleted;
                }
                if (cb) cb(self, deleted, userData);
                return S_OK;
            }
        ).Get());
    return ResultOf(hr);
}

int WebViewContext::ClearBrowsingData(int kinds, double startUnix, double endUnix,
    WebViewResultCB cb, void* userData) {
    if (kinds < 0) return WEBVIEW_INVALID_ARG;
    if (!m_webview) {
        ReportNotReady(L"ClearBrowsingData");
        return WEBVIEW_NOT_READY;
    }

    ComPtr<ICoreWebView2_13> wv13;
    ComPtr<ICoreWebView2Profile> profile;
    ComPtr<ICoreWebView2Profile2> profile2;
    if (FAILED(m_webview.As(&wv13)) || !wv13) return WEBVIEW_NOT_SUPPORTED;
    if (FAILED(wv13->get_Profile(&profile)) || !profile) return WEBVIEW_FAILED;
    if (FAILED(profile.As(&profile2)) || !profile2) return WEBVIEW_NOT_SUPPORTED;

    auto alive = m_alive;
    HWebView self = reinterpret_cast<HWebView>(this);
    auto handler = Callback<ICoreWebView2ClearBrowsingDataCompletedHandler>(
        [alive, self, cb, userData](HRESULT errorCode) -> HRESULT {
            if (cb) cb(self, alive->load() ? ResultOf(errorCode) : WEBVIEW_NOT_READY, userData);
            return S_OK;
        });

    HRESULT hr;
    auto dataKinds = (COREWEBVIEW2_BROWSING_DATA_KINDS)kinds;
    if (endUnix > startUnix && endUnix > 0) {
        if (kinds == 0) {
            /* 시간 범위에는 「전부」 판이 없다 — 프로필 전체 비트로 같은 뜻을 낸다. */
            dataKinds = COREWEBVIEW2_BROWSING_DATA_KINDS_ALL_PROFILE;
        }
        hr = profile2->ClearBrowsingDataInTimeRange(dataKinds, startUnix, endUnix, handler.Get());
    }
    else if (kinds == 0) {
        hr = profile2->ClearBrowsingDataAll(handler.Get());
    }
    else {
        hr = profile2->ClearBrowsingData(dataKinds, handler.Get());
    }
    return ResultOf(hr);
}

/* ---------- 래스터 배율 ---------- */

#define WV_CONTROLLER3(c3)                                                      \
    if (!m_controller) { ReportNotReady(L"RasterizationScale"); return WEBVIEW_NOT_READY; } \
    ComPtr<ICoreWebView2Controller3> c3;                                        \
    if (FAILED(m_controller.As(&c3)) || !c3) return WEBVIEW_NOT_SUPPORTED;

int WebViewContext::GetRasterizationScale(double* scale) {
    if (!scale) return WEBVIEW_INVALID_ARG;
    WV_CONTROLLER3(c3)
    return ResultOf(c3->get_RasterizationScale(scale));
}

int WebViewContext::SetRasterizationScale(double scale) {
    if (!(scale > 0.0) || scale > 16.0) return WEBVIEW_INVALID_ARG;
    WV_CONTROLLER3(c3)
    return ResultOf(c3->put_RasterizationScale(scale));
}

int WebViewContext::SetShouldDetectMonitorScaleChanges(int detect) {
    WV_CONTROLLER3(c3)
    return ResultOf(c3->put_ShouldDetectMonitorScaleChanges(detect ? TRUE : FALSE));
}

/* 창의 DPI. GetDpiForWindow(1607+)가 없으면 화면 DC 의 값. */
static UINT DpiOfWindow(HWND hwnd) {
    typedef UINT (WINAPI *GetDpiForWindowFn)(HWND);
    static GetDpiForWindowFn fn = reinterpret_cast<GetDpiForWindowFn>(
        GetProcAddress(GetModuleHandleW(L"user32.dll"), "GetDpiForWindow"));
    if (fn && hwnd) {
        UINT dpi = fn(hwnd);
        if (dpi) return dpi;
    }
    HDC dc = GetDC(nullptr);
    UINT dpi = dc ? (UINT)GetDeviceCaps(dc, LOGPIXELSY) : 96;
    if (dc) ReleaseDC(nullptr, dc);
    return dpi ? dpi : 96;
}

int WebViewContext::SyncRasterizationScale() {
    WV_CONTROLLER3(c3)
    m_controller->NotifyParentWindowPositionChanged();

    double want = DpiOfWindow(m_parentHwnd) / 96.0;
    double have = 0.0;
    if (SUCCEEDED(c3->get_RasterizationScale(&have)) && fabs(have - want) < 0.001) return WEBVIEW_OK;
    return ResultOf(c3->put_RasterizationScale(want));
}

/* ---------- 일시 중단 · 메모리 ---------- */

int WebViewContext::TrySuspend(WebViewResultCB cb, void* userData) {
    if (!m_webview) {
        ReportNotReady(L"TrySuspend");
        return WEBVIEW_NOT_READY;
    }
    ComPtr<ICoreWebView2_3> wv3;
    if (FAILED(m_webview.As(&wv3)) || !wv3) return WEBVIEW_NOT_SUPPORTED;

    /* 주의: WebView2 는 보이는 웹뷰의 잠재우기를 거절한다 — 숨기고 부른다. Resume 이 되살린다. */
    if (m_controller) {
        BOOL visible = FALSE;
        if (SUCCEEDED(m_controller->get_IsVisible(&visible)) && visible) {
            m_controller->put_IsVisible(FALSE);
            m_hiddenForSuspend = true;
        }
    }

    auto alive = m_alive;
    HWebView self = reinterpret_cast<HWebView>(this);
    HRESULT hr = wv3->TrySuspend(
        Callback<ICoreWebView2TrySuspendCompletedHandler>(
            [alive, self, cb, userData](HRESULT errorCode, BOOL isSuccessful) -> HRESULT {
                if (!cb) return S_OK;
                if (!alive->load()) cb(self, WEBVIEW_NOT_READY, userData);
                else if (FAILED(errorCode)) cb(self, WEBVIEW_FAILED, userData);
                else cb(self, isSuccessful ? 1 : 0, userData);
                return S_OK;
            }
        ).Get());
    if (FAILED(hr) && m_hiddenForSuspend && m_controller) {
        m_controller->put_IsVisible(TRUE);
        m_hiddenForSuspend = false;
    }
    return ResultOf(hr);
}

int WebViewContext::Resume() {
    if (!m_webview) {
        ReportNotReady(L"Resume");
        return WEBVIEW_NOT_READY;
    }
    ComPtr<ICoreWebView2_3> wv3;
    if (FAILED(m_webview.As(&wv3)) || !wv3) return WEBVIEW_NOT_SUPPORTED;
    HRESULT hr = wv3->Resume();
    if (m_hiddenForSuspend && m_controller) {
        m_controller->put_IsVisible(TRUE);
        m_hiddenForSuspend = false;
    }
    return ResultOf(hr);
}

int WebViewContext::SetMemoryUsageTargetLevel(int level) {
    if (level != COREWEBVIEW2_MEMORY_USAGE_TARGET_LEVEL_NORMAL &&
        level != COREWEBVIEW2_MEMORY_USAGE_TARGET_LEVEL_LOW) return WEBVIEW_INVALID_ARG;
    if (!m_webview) {
        ReportNotReady(L"SetMemoryUsageTargetLevel");
        return WEBVIEW_NOT_READY;
    }
    ComPtr<ICoreWebView2_19> wv19;
    if (FAILED(m_webview.As(&wv19)) || !wv19) return WEBVIEW_NOT_SUPPORTED;
    return ResultOf(wv19->put_MemoryUsageTargetLevel((COREWEBVIEW2_MEMORY_USAGE_TARGET_LEVEL)level));
}
