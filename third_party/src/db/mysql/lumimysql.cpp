/**
 * lumimysql.cpp - Core implementation: lifecycle, query, bind, transaction
 */
#include "lumimysql.h"
#include "lumimysql_internal.h"
#include <cmath>
#include <cstring>
#include <mutex>
#include <string>
#include <windows.h>

static const int COL_BUF_SIZE = 65536;  /* per-column buffer for stmt fetch */

/* libmysql 전역 초기화 — mysql_library_init 은 스레드 안전하지 않아 멀티스레드 최초 Open 시
   레이스가 발생할 수 있다. std::call_once 로 프로세스당 1회만 호출한다.
   한계: 워커 스레드 종료 훅이 없어 mysql_thread_end 를 걸 수 없다. libmysql 이 스레드마다
   할당하는 TLS 자원은 프로세스 종료 시점까지 남을 수 있다(알려진 제약). */
static std::once_flag GLibInitFlag;

static void EnsureLibraryInit()
{
    std::call_once(GLibInitFlag, []()
    {
        mysql_library_init(0, nullptr, nullptr);
    });
}

/* 인증 플러그인(caching_sha2_password 등)은 libmariadb.dll 곁에 둔다. 경로를 주지 않으면 libmariadb 가
   LoadLibrary("caching_sha2_password.dll") 처럼 이름만으로 불러 exe 폴더·PATH 를 뒤진다 — 프로그램이 bin 밖에
   있으면 MySQL 8 기본 인증이 "Plugin ... could not be loaded" 로 실패하거나 PATH 에 있는 다른 사본을 집었다. */
static const std::string& PluginDir()
{
    static std::string LDir;
    static std::once_flag LOnce;
    std::call_once(LOnce, []()
    {
        HMODULE LModule = GetModuleHandleW(L"libmariadb.dll");
        char LPath[MAX_PATH];
        DWORD LLen = LModule ? GetModuleFileNameA(LModule, LPath, MAX_PATH) : 0;
        if (LLen > 0 && LLen < MAX_PATH)
        {
            std::string LFile(LPath, LLen);
            size_t LSlash = LFile.find_last_of("\\/");
            if (LSlash != std::string::npos)
                LDir = LFile.substr(0, LSlash);
        }
    });
    return LDir;
}

static void SetPluginDir(MYSQL* AConn)
{
    if (!PluginDir().empty())
        mysql_options(AConn, MYSQL_PLUGIN_DIR, PluginDir().c_str());
}

/* 접속 직후: 문자셋을 맞추고(서버에 SET NAMES 를 보낸다), 접속하는 동안 걸어 둔 읽기·쓰기 제한을 푼다. */
static MYSQL* FinishConnect(MYSQL* AConn)
{
    /* UTF-8 */
    mysql_set_character_set(AConn, "utf8mb4");
    ApplyCommandTimeout(AConn, 0);
    return AConn;
}

/* ---- TLS 방식 ---- */

/* 주소의 sslmode·ssl·sslverify·sslca 를 TLS 방식 하나로 읽는다. 뜻을 알 수 없거나 서로 어긋나면 실패하고
   AError 에 까닭을 적는다 — 보안 설정을 짐작으로 고르지 않는다.
     sslmode=disable      평문.
     sslmode=prefer       서버가 TLS 를 하면 TLS(인증서 확인 없음), 못 하면 평문.
     sslmode=require      TLS 필수, 인증서 확인 없음. 서버가 TLS 를 못 하면 실패 (= 옛 sslverify=0).
     sslmode=verify-full  TLS 필수, 인증서와 호스트 이름 확인 (= 옛 ssl=1, sslca=<PEM>).
     sslmode=verify-ca    받지 않는다: Connector/C 는 호스트 이름만 빼고 확인할 수 없다.
     (아무것도 없음)      verify-full 과 같다(0.5.0 부터). 0.4.0 까지는 서버가 TLS 를 못 하면 평문으로 내려갔다.
   MySQL 클라이언트의 이름(DISABLED·PREFERRED·REQUIRED·VERIFY_CA·VERIFY_IDENTITY)도 받는다. */
bool ResolveTlsMode(const std::map<std::string, std::string>& AOptions, int& AMode, std::string& AError)
{
    auto Option = [&AOptions](const char* AName) -> std::string
    {
        auto LFound = AOptions.find(AName);
        return LFound == AOptions.end() ? std::string() : LFound->second;
    };

    const bool LSsl = Option("ssl") == "1";
    const bool LNoVerify = Option("sslverify") == "0";
    const bool LHasCa = !Option("sslca").empty();

    if (!AOptions.count("sslmode"))
    {
        /* 옛 표기만 있을 때: 뜻은 그대로다 */
        if (LNoVerify)
            AMode = LumiMysql_TLS_REQUIRE;
        else if (LSsl || LHasCa)
            AMode = LumiMysql_TLS_VERIFY_FULL;
        else
            /* TLS 필수(2026-12-26 결정). require 가 아니라 verify-full 처럼 붙는다: 0.4.0 의 기본도 TLS 를 하는
               서버의 인증서는 확인했으므로, require 로 두면 그 서버들에서 말없이 확인을 잃는다. */
            AMode = LumiMysql_TLS_DEFAULT;
        return true;
    }

    std::string LValue = Option("sslmode");
    for (char& LChar : LValue)
    {
        if (LChar >= 'A' && LChar <= 'Z')
            LChar = static_cast<char>(LChar - 'A' + 'a');
        else if (LChar == '_')
            LChar = '-';
    }

    if (LValue == "disable" || LValue == "disabled")
        AMode = LumiMysql_TLS_DISABLE;
    else if (LValue == "prefer" || LValue == "preferred")
        AMode = LumiMysql_TLS_PREFER;
    else if (LValue == "require" || LValue == "required")
        AMode = LumiMysql_TLS_REQUIRE;
    else if (LValue == "verify-full" || LValue == "verify-identity")
        AMode = LumiMysql_TLS_VERIFY_FULL;
    else if (LValue == "verify-ca")
    {
        AError = "sslmode=verify-ca is not available for MySQL and MariaDB (the client library cannot check the "
            "certificate without the host name): use sslmode=verify-full, or sslmode=require to encrypt without "
            "checking the certificate";
        return false;
    }
    else
    {
        AError = "Unknown sslmode in the address: use disable, prefer, require or verify-full";
        return false;
    }

    /* 옛 표기가 같이 있으면 같은 뜻일 때만 받는다 */
    if (LSsl && AMode != LumiMysql_TLS_VERIFY_FULL)
    {
        AError = "ssl=1 (TLS with the certificate checked) contradicts this sslmode: keep one of them";
        return false;
    }
    if (LNoVerify && AMode != LumiMysql_TLS_REQUIRE)
    {
        AError = "sslverify=0 (TLS without checking the certificate) contradicts this sslmode: keep one of them";
        return false;
    }
    if (LHasCa && AMode != LumiMysql_TLS_VERIFY_FULL)
    {
        AError = "sslca is used only when the certificate is checked: use sslmode=verify-full with it";
        return false;
    }

    return true;
}

static const wchar_t* const NoTlsMessage =
    L"TLS is required but the server does not offer it: the connection was closed before logging in. "
    L"Turn TLS on at the server, or put sslmode=prefer or sslmode=disable in the address to connect without encryption";
/* 주소에 sslmode 가 없을 때: TLS 를 요구한 것이 누구인지도 말한다 */
static const wchar_t* const NoTlsByDefaultMessage =
    L"TLS is required but the server does not offer it: the connection was closed before logging in. "
    L"An address without sslmode requires TLS (since lumiStudio 0.5.0). "
    L"Turn TLS on at the server, or put sslmode=prefer or sslmode=disable in the address to connect without encryption";

/* 서버의 첫 인사(HandshakeV10)를 소켓에서 꺼내지 않고 들여다봐(MSG_PEEK) CLIENT_SSL 을 내놓는지 본다.
     1  내놓는다.
     0  내놓지 않는다(또는 인사를 알아볼 수 없다).
    -1  인사 대신 오류 패킷이 왔거나 서버가 끊었다 — 라이브러리가 읽고 그 오류를 알린다(보낼 것은 없다).
    -2  기한까지 인사가 다 오지 않았다. */
static int GreetingOffersTls(my_socket ASocket, ULONGLONG ADeadline)
{
    unsigned char LBuf[512];
    for (;;)
    {
        const ULONGLONG LNow = GetTickCount64();
        if (LNow >= ADeadline)
            return -2;

        fd_set LRead;
        FD_ZERO(&LRead);
        FD_SET(ASocket, &LRead);
        const ULONGLONG LLeft = ADeadline - LNow;
        timeval LWait;
        LWait.tv_sec = static_cast<long>(LLeft / 1000);
        LWait.tv_usec = static_cast<long>((LLeft % 1000) * 1000);
        if (select(0, &LRead, nullptr, nullptr, &LWait) <= 0)
            return -2;

        const int LGot = recv(ASocket, reinterpret_cast<char*>(LBuf), sizeof(LBuf), MSG_PEEK);
        if (LGot == 0)
            return -1;
        if (LGot < 0)
            return -2;

        if (LGot >= 5)
        {
            const size_t LCount = static_cast<size_t>(LGot);
            const size_t LEnd = 4 + (LBuf[0] | (LBuf[1] << 8) | (static_cast<size_t>(LBuf[2]) << 16));
            if (LBuf[4] == 0xFF)
                return -1;
            if (LBuf[4] != 10)
                return 0;

            /* 프로토콜 판(1), 서버 판 문자열(NUL 까지), 연결 번호(4), scramble 앞부분(8), 채움(1), 기능 아래 16비트(2) */
            size_t LPos = 5;
            while (LPos < LCount && LPos < LEnd && LBuf[LPos] != 0)
                ++LPos;
            const size_t LCaps = LPos + 14;
            if (LPos < LCount && LPos < LEnd && LCaps + 2 <= LCount && LCaps + 2 <= LEnd)
                return ((LBuf[LCaps] | (LBuf[LCaps + 1] << 8)) & CLIENT_SSL) ? 1 : 0;
            /* 패킷이 다 왔는데도(또는 버퍼가 찼는데도) 거기까지 없다: 알아볼 수 없는 인사 */
            if (LCount >= LEnd || LCount == sizeof(LBuf))
                return 0;
        }

        Sleep(2);   /* 나머지가 오는 중 */
    }
}

/* TLS 필수·인증서 확인 없음(sslmode=require)으로 붙는다.
   주의: Connector/C 3.4 는 MYSQL_OPT_SSL_ENFORCE 만으로는 TLS 를 강제하지 않는다 — 서버가 CLIENT_SSL 을 내놓지 않을 때
   오류로 끝내는 조건이 「인증서 검증이 켜져 있거나 지문이 주어졌을 때」뿐이라(plugins/auth/my_auth.c
   send_client_reply_packet), 검증을 끄면 조용히 평문으로 로그인한다(MariaDB 10.6·10.11 에서 실측 2026-12-25).
   라이브러리에는 그 사이에 끼어들 자리가 없어, 비동기 API 로 붙으면서 라이브러리가 인사를 읽기 전에 같은 소켓에서
   인사를 먼저 들여다본다. CLIENT_SSL 이 없으면 라이브러리를 이어 돌리지 않고 닫는다 — 로그인 패킷(계정 이름·비밀번호
   응답)은 나가지 않는다. CLIENT_SSL 이 있으면 라이브러리는 SSLRequest 만 평문으로 보내고 TLS 를 맺은 뒤에 로그인한다.
   ANoTls: 서버가 TLS 를 내놓지 않아 그만뒀다. AChecked: 인사를 확인했다(거짓이면 호출한 쪽이 암호를 꼭 확인할 것). */
static MYSQL* ConnectRequireTls(MYSQL* AConn, const char* AHost, int APort, const char* AUser, const char* APass,
    const char* ADB, unsigned int ATimeoutSeconds, bool& ANoTls, bool& AChecked)
{
    ANoTls = false;
    AChecked = false;

    /* 접속 전체(TLS·인증 플러그인 포함)가 라이브러리의 fiber 스택에서 돈다: 기본 크기(60KB 남짓)로는 모자랄 수 있다 */
    size_t LStack = 1024 * 1024;
    mysql_options(AConn, MYSQL_OPT_NONBLOCK, &LStack);

    /* 라이브러리는 부른 스레드를 fiber 로 바꾸고 그대로 둔다: 우리가 바꾼 것이면 끝나고 되돌린다 */
    const bool LWasFiber = IsThreadAFiber() != FALSE;
    const ULONGLONG LDeadline = GetTickCount64() + static_cast<ULONGLONG>(ATimeoutSeconds) * 1000;

    MYSQL* LResult = nullptr;
    int LStatus = mysql_real_connect_start(&LResult, AConn, AHost, AUser, APass, ADB, APort, nullptr,
        CLIENT_MULTI_STATEMENTS);
    while (LStatus != 0)
    {
        const my_socket LSocket = mysql_get_socket(AConn);
        if (LSocket == INVALID_SOCKET)
        {
            /* 기다릴 소켓이 없다: 이어 돌리면 확인 없이 로그인까지 갈 수 있으니 그만둔다 */
            LResult = nullptr;
            ANoTls = true;
            break;
        }

        fd_set LRead, LWrite, LExcept;
        FD_ZERO(&LRead);
        FD_ZERO(&LWrite);
        FD_ZERO(&LExcept);
        if (LStatus & MYSQL_WAIT_READ) FD_SET(LSocket, &LRead);
        if (LStatus & MYSQL_WAIT_WRITE) FD_SET(LSocket, &LWrite);
        if (LStatus & MYSQL_WAIT_EXCEPT) FD_SET(LSocket, &LExcept);

        timeval LWait;
        timeval* LWaitPtr = nullptr;
        if (LStatus & MYSQL_WAIT_TIMEOUT)
        {
            const unsigned int LMs = mysql_get_timeout_value_ms(AConn);
            LWait.tv_sec = static_cast<long>(LMs / 1000);
            LWait.tv_usec = static_cast<long>((LMs % 1000) * 1000);
            LWaitPtr = &LWait;
        }

        int LReady = 0;
        const int LCount = select(0, &LRead, &LWrite, &LExcept, LWaitPtr);
        if (LCount <= 0)
            LReady = MYSQL_WAIT_TIMEOUT;
        else
        {
            if (FD_ISSET(LSocket, &LRead)) LReady |= MYSQL_WAIT_READ;
            if (FD_ISSET(LSocket, &LWrite)) LReady |= MYSQL_WAIT_WRITE;
            if (FD_ISSET(LSocket, &LExcept)) LReady |= MYSQL_WAIT_EXCEPT;
        }

        /* 연결이 됐거나(쓰기 가능) 라이브러리가 인사를 읽으려 기다리던 참이다: 이어 돌리기 전에 인사를 본다.
           연결 실패(EXCEPT)·시간 초과는 그대로 넘긴다 — 라이브러리가 다음 주소로 가거나 오류로 끝낸다. */
        if (!AChecked && (LReady & (MYSQL_WAIT_READ | MYSQL_WAIT_WRITE)) && !(LReady & MYSQL_WAIT_EXCEPT))
        {
            const int LOffer = GreetingOffersTls(LSocket, LDeadline);
            if (LOffer == 0)
            {
                LResult = nullptr;
                ANoTls = true;
                break;
            }
            if (LOffer == -2)
            {
                LResult = nullptr;
                break;
            }
            AChecked = true;
        }

        LStatus = mysql_real_connect_cont(&LResult, AConn, LReady);
    }

    if (!LWasFiber && IsThreadAFiber())
        ConvertFiberToThread();
    return LResult;
}

static MYSQL* NewConn(MySQLDB* AOwner, unsigned int ATimeoutSeconds)
{
    MYSQL* LConn = mysql_init(nullptr);
    if (!LConn)
    {
        SetError(AOwner, LumiMysql_NOMEM, "mysql_init failed");
        return nullptr;
    }

    SetPluginDir(LConn);

    /* Timeouts.
       주의: 읽기·쓰기 제한도 접속하는 동안 같이 건다 — 접속 제한은 로그인까지만 듣고, 그 뒤 여기서 보내는
       문장(SET NAMES)은 제한이 없어 로그인만 받고 멈춘 서버에서 영영 기다렸다. 접속이 끝나면 푼다
       (FinishConnect) — 그 뒤의 제한은 LumiMysql_SetCommandTimeout 이 정한다. */
    mysql_options(LConn, MYSQL_OPT_CONNECT_TIMEOUT, &ATimeoutSeconds);
    mysql_options(LConn, MYSQL_OPT_READ_TIMEOUT, &ATimeoutSeconds);
    mysql_options(LConn, MYSQL_OPT_WRITE_TIMEOUT, &ATimeoutSeconds);
    return LConn;
}

/* ---- Helper: connect one MYSQL* ---- */
static MYSQL* ConnectOne(const char* AHost, int APort,
    const char* AUser, const char* APass, const char* ADB,
    int ATlsMode, MySQLDB* AOwner, const char* ASslCa = nullptr)
{
    EnsureLibraryInit();

    const unsigned int LTimeout = 10;
    MYSQL* LConn = NewConn(AOwner, LTimeout);
    if (!LConn)
        return nullptr;

    /* who this is, for the server's monitor (performance_schema.session_connect_attrs); a server without it ignores it */
    if (!AOwner->connName.empty())
    {
        mysql_options(LConn, MYSQL_OPT_CONNECT_ATTR_DELETE, "program_name");
        mysql_options4(LConn, MYSQL_OPT_CONNECT_ATTR_ADD, "program_name", AOwner->connName.c_str());
    }

    /* TLS. Connector/C 3.4 의 두 설정이 하는 일(plugins/auth/my_auth.c send_client_reply_packet):
         MYSQL_OPT_SSL_VERIFY_SERVER_CERT  기본은 켬. 켜져 있으면 TLS 를 시도하고, 서버가 TLS 를 못 하면 로그인 전에
                                           "SSL is required, but the server does not support it" 로 끝난다(CONC-773).
         MYSQL_OPT_SSL_ENFORCE             TLS 를 「시도」하게 할 뿐이다. 검증이 꺼져 있으면 서버가 TLS 를 못 할 때
                                           조용히 평문으로 로그인한다 — 이름과 달리 강제가 아니다.
       그래서:
         disable      둘 다 끔 — TLS 를 시도하지 않는다(TLS 를 하는 서버에도 평문, 실측).
         prefer       ENFORCE 켬·검증 끔 — 위의 그 동작이 곧 prefer 다.
         require      ENFORCE 켬·검증 끔 + 서버의 인사를 우리가 먼저 확인(ConnectRequireTls).
         verify-full  ENFORCE 켬·검증 켬(+ sslca 가 있으면 그 CA) — 라이브러리가 로그인 전에 막는다.
         (기본값)     verify-full 과 같다. 평문으로 다시 붙지 않는다. */
    const bool LVerify = ATlsMode == LumiMysql_TLS_VERIFY_FULL || ATlsMode == LumiMysql_TLS_DEFAULT;
    const bool LRequired = ATlsMode == LumiMysql_TLS_REQUIRE || LVerify;
    my_bool LOn = 1;
    my_bool LOff = 0;
    if (ATlsMode == LumiMysql_TLS_DISABLE)
        mysql_options(LConn, MYSQL_OPT_SSL_ENFORCE, &LOff);
    else
        mysql_options(LConn, MYSQL_OPT_SSL_ENFORCE, &LOn);
    if (!LVerify)
        mysql_options(LConn, MYSQL_OPT_SSL_VERIFY_SERVER_CERT, &LOff);
    if (ATlsMode == LumiMysql_TLS_VERIFY_FULL && ASslCa && *ASslCa)
        mysql_options(LConn, MYSQL_OPT_SSL_CA, ASslCa);

    MYSQL* LDone;
    bool LNoTls = false;
    bool LChecked = false;
    if (ATlsMode == LumiMysql_TLS_REQUIRE)
        LDone = ConnectRequireTls(LConn, AHost, APort, AUser, APass, ADB, LTimeout, LNoTls, LChecked);
    else
        LDone = mysql_real_connect(LConn, AHost, AUser, APass, ADB, APort, nullptr, CLIENT_MULTI_STATEMENTS);

    if (!LDone)
    {
        /* 라이브러리가 스스로 막은 경우(verify-full·기본값) */
        if (!LNoTls)
            LNoTls = mysql_errno(LConn) == 2026 /* CR_SSL_CONNECTION_ERROR */ &&
                std::strstr(mysql_error(LConn), "does not support") != nullptr;

        if (LNoTls && LRequired)
        {
            SetError(AOwner, 2026, ATlsMode == LumiMysql_TLS_DEFAULT ? NoTlsByDefaultMessage : NoTlsMessage);
            AOwner->lastSqlState = L"HY000";
        }
        else if (mysql_errno(LConn) == 0)
            /* 인사가 기한까지 오지 않아 우리가 그만둔 경우(ConnectRequireTls): 라이브러리에는 오류가 없다 */
            SetError(AOwner, 2013 /* CR_SERVER_LOST */, "Lost connection to the server while waiting for its greeting");
        else
            SetErrorFromConn(AOwner, LConn);

        /* 인증서를 믿지 못해 끊긴 것이면 길을 알려 준다(MySQL 8 이상은 자체 서명 인증서를 스스로 만든다) */
        if (mysql_errno(LConn) == 2026 && LVerify &&
            (std::strstr(mysql_error(LConn), "ertificate") != nullptr || std::strstr(mysql_error(LConn), "CERT_") != nullptr))
        {
            /* 이름이 안 맞는 것은 CA 를 줘도 풀리지 않는다(MySQL 이 스스로 만든 인증서에는 호스트 이름이 없다) */
            if (std::strstr(mysql_error(LConn), "CN_NO_MATCH") != nullptr)
                AOwner->lastError += L" - the certificate does not name this host: use one that does, or put "
                    L"sslmode=require in the address to encrypt without checking the certificate";
            else
                AOwner->lastError += L" - add sslca=<the server's CA, a PEM file> to the address to trust it, or "
                    L"sslmode=require to encrypt without checking the certificate";
        }
        mysql_close(LConn);
        return nullptr;
    }

    /* 둘째 방어선: TLS 필수인데 맺은 연결에 암호가 없으면(라이브러리가 어떤 길로든 평문으로 내려갔으면) 쓰지 않는다.
       여기까지 왔다면 로그인 패킷은 이미 나간 뒤다 — 위의 확인이 막지 못한 경우를 조용히 넘기지 않으려는 것이다. */
    if (LRequired)
    {
        const char* LCipher = mysql_get_ssl_cipher(LConn);
        if (!LCipher || !*LCipher)
        {
            mysql_close(LConn);
            SetError(AOwner, 2026,
                L"TLS is required but the connection came up without encryption: it was closed. The login had "
                L"already been sent unencrypted - change this account's password");
            AOwner->lastSqlState = L"HY000";
            return nullptr;
        }
    }

    return FinishConnect(LConn);
}

/* ---- Lifecycle ---- */

int __stdcall LumiMysql_Open(const wchar_t* AURI, HMySQLDB* AOutDB)
{
    if (!AOutDB) return LumiMysql_MISUSE;
    *AOutDB = nullptr;

    if (!AURI || !*AURI) return LumiMysql_MISUSE;

    /* Parse URI: mysql://user:password@host:port/database?sslmode=require */
    URIParams LP;
    LP.port = 0;
    if (!ParseURI(AURI, LP))
        return LumiMysql_MISUSE;

    if (LP.port <= 0) LP.port = 3306;

    const std::string LSslCa = LP.options.count("sslca") ? LP.options["sslca"] : std::string();
    int LTlsMode = LumiMysql_TLS_DEFAULT;
    std::string LTlsError;
    const bool LTlsKnown = ResolveTlsMode(LP.options, LTlsMode, LTlsError);

    auto* LDB = new MySQLDB();
    LDB->host = Utf8ToWide(LP.host.c_str());
    LDB->port = LP.port;
    LDB->user = Utf8ToWide(LP.user.c_str());
    LDB->database = Utf8ToWide(LP.database.c_str());
    LDB->lastErrorCode = 0;

    /* TLS 설정을 읽지 못했으면 붙지 않는다 — 까닭은 반환 핸들에서 읽는다(아래 실패 경로와 같다) */
    if (!LTlsKnown)
    {
        SetError(LDB, LumiMysql_MISUSE, LTlsError.c_str());
        *AOutDB = static_cast<HMySQLDB>(LDB);
        return LumiMysql_MISUSE;
    }

    LDB->connName = LP.options["application_name"];

    /* Primary connection (metadata) */
    LDB->primary = ConnectOne(LP.host.c_str(), LP.port,
        LP.user.c_str(), LP.password.c_str(), LP.database.c_str(), LTlsMode, LDB, LSslCa.c_str());
    if (!LDB->primary)
    {
        /* 실패해도 핸들을 반환한다 — Delphi(SCMySQL.Database.pas Open)는 실패 시 반환 핸들에서
           LumiMysql_GetErrorMessage 로 원인을 조회한 뒤 LumiMysql_Close 로 해제한다.
           lastError/lastErrorCode 는 ConnectOne→SetErrorFromConn 이 이미 채웠다. */
        *AOutDB = static_cast<HMySQLDB>(LDB);
        return LDB->lastErrorCode ? LDB->lastErrorCode : LumiMysql_ERROR;
    }

    LDB->connHost = LP.host;
    LDB->connPort = LP.port;
    LDB->connUser = LP.user;
    LDB->connPass = LP.password;
    LDB->connDb = LP.database;
    LDB->connTlsMode = LTlsMode;
    const char* LCipher = mysql_get_ssl_cipher(LDB->primary);
    LDB->sslCipher = LCipher ? Utf8ToWide(LCipher) : L"";
    LDB->connSslCa = LSslCa;

    /* Worker connection (queries).
       주의: 기본은 primary 를 함께 쓴다(서버 연결 1개). 연결 풀은 항목마다 이 핸들을 하나씩 들고 있어,
       둘씩 열면 풀 최대치의 두 배가 서버 max_connections 를 먼저 다 쓴다(부하 시험).
       URI 의 dual=1 이면 따로 연다 — 긴 쿼리를 도는 동안 같은 핸들로 메타데이터를 조회하는 도구용. */
    if (LP.options.count("dual") && LP.options["dual"] == "1")
    {
        LDB->worker = ConnectOne(LP.host.c_str(), LP.port,
            LP.user.c_str(), LP.password.c_str(), LP.database.c_str(), LTlsMode, LDB, LSslCa.c_str());
        if (!LDB->worker)
        {
            /* primary 는 열려 있으나 worker 실패 — 핸들 반환(LumiMysql_Close 가 primary 를 정리).
               에러 메시지는 반환 핸들에서 조회 가능하다. */
            *AOutDB = static_cast<HMySQLDB>(LDB);
            return LDB->lastErrorCode ? LDB->lastErrorCode : LumiMysql_ERROR;
        }
    }
    else
    {
        LDB->worker = LDB->primary;
    }

    LDB->workerConnId = mysql_thread_id(LDB->worker);

    /* Cache server version */
    const char* LVer = mysql_get_server_info(LDB->primary);
    LDB->serverVersion = LVer ? Utf8ToWide(LVer) : L"";

    *AOutDB = static_cast<HMySQLDB>(LDB);
    return LumiMysql_OK;
}

int __stdcall LumiMysql_Close(HMySQLDB ADB)
{
    if (!ADB) return LumiMysql_MISUSE;
    auto* LDB = static_cast<MySQLDB*>(ADB);

    /* 주의: 기본(단일 연결)은 worker 와 primary 가 같은 연결이다 — 두 번 닫지 않는다. */
    if (LDB->worker && LDB->worker != LDB->primary) mysql_close(LDB->worker);
    if (LDB->primary) mysql_close(LDB->primary);
    delete LDB;
    return LumiMysql_OK;
}

const wchar_t* __stdcall LumiMysql_GetErrorMessage(HMySQLDB ADB)
{
    if (!ADB) return L"";
    return static_cast<MySQLDB*>(ADB)->lastError.c_str();
}

int __stdcall LumiMysql_GetErrorCode(HMySQLDB ADB)
{
    if (!ADB) return 0;
    return static_cast<MySQLDB*>(ADB)->lastErrorCode;
}

/* 마지막 에러의 SQLSTATE (5자 ANSI, 예: "23000"). 핸들 없는 에러면 빈 문자열. */
const wchar_t* __stdcall LumiMysql_GetSqlState(HMySQLDB ADB)
{
    if (!ADB) return L"";
    return static_cast<MySQLDB*>(ADB)->lastSqlState.c_str();
}

int __stdcall LumiMysql_Ping(HMySQLDB ADB)
{
    if (!ADB) return LumiMysql_MISUSE;
    auto* LDB = static_cast<MySQLDB*>(ADB);
    if (LDB->broken) return LumiMysql_ERROR;
    if (mysql_ping(LDB->primary) != 0)
    {
        SetErrorFromConn(LDB, LDB->primary);
        return LumiMysql_ERROR;
    }
    return LumiMysql_OK;
}

/* 세션을 접속 직후로 되돌린다(COM_RESET_CONNECTION): 설정, 임시 표, 사용자 변수, 잠금, 준비된 문장.
   문자 집합도 서버의 기본값으로 돌아가므로 접속할 때처럼 다시 정한다. USE 로 바꾼 데이터베이스는 되돌아가지
   않아 따로 고른다. 데이터베이스 없이 접속했으면 되돌릴 방법이 없으니 실패다. */
int __stdcall LumiMysql_ResetSession(HMySQLDB ADB, int ADatabaseChanged)
{
    if (!ADB) return LumiMysql_MISUSE;
    auto* LDB = static_cast<MySQLDB*>(ADB);
    if (LDB->broken) return LumiMysql_ERROR;

    if (ADatabaseChanged && LDB->connDb.empty())
    {
        SetError(LDB, LumiMysql_ERROR, "The session cannot go back to having no database");
        return LumiMysql_ERROR;
    }
    if (mysql_reset_connection(LDB->worker) != 0 ||
        mysql_set_character_set(LDB->worker, "utf8mb4") != 0 ||
        (ADatabaseChanged && mysql_select_db(LDB->worker, LDB->connDb.c_str()) != 0))
    {
        SetErrorFromConn(LDB, LDB->worker);
        return LumiMysql_ERROR;
    }
    return LumiMysql_OK;
}

/* 명령 하나의 답을 기다리는 최대 시간(ms). 0 = 제한 없음(기본). 그 시간 동안 서버에서 아무것도 오지 않으면
   그 호출은 오류(2013)로 끝나고 연결은 broken 이 된다. */
int __stdcall LumiMysql_SetCommandTimeout(HMySQLDB ADB, int ATimeoutMs)
{
    if (!ADB) return LumiMysql_MISUSE;
    auto* LDB = static_cast<MySQLDB*>(ADB);
    LDB->commandTimeoutMs = (ATimeoutMs > 0) ? ATimeoutMs : 0;

    ApplyCommandTimeout(LDB->primary, LDB->commandTimeoutMs);
    if (LDB->worker != LDB->primary)
        ApplyCommandTimeout(LDB->worker, LDB->commandTimeoutMs);
    return LumiMysql_OK;
}

/* 1 = 답이 없어 버린 연결(닫는 것 말고는 쓸 수 없다). */
int __stdcall LumiMysql_IsBroken(HMySQLDB ADB)
{
    if (!ADB) return 0;
    return static_cast<MySQLDB*>(ADB)->broken ? 1 : 0;
}

const wchar_t* __stdcall LumiMysql_ServerVersion(HMySQLDB ADB)
{
    if (!ADB) return L"";
    return static_cast<MySQLDB*>(ADB)->serverVersion.c_str();
}

const wchar_t* __stdcall LumiMysql_SslCipher(HMySQLDB ADB)
{
    if (!ADB) return L"";
    return static_cast<MySQLDB*>(ADB)->sslCipher.c_str();
}

int __stdcall LumiMysql_TlsMode(HMySQLDB ADB)
{
    if (!ADB) return LumiMysql_TLS_DEFAULT;
    return static_cast<MySQLDB*>(ADB)->connTlsMode;
}

/* ---- Query Execution (simple, on worker) ---- */

int __stdcall LumiMysql_Execute(HMySQLDB ADB, const wchar_t* ASQL)
{
    if (!ADB || !ASQL) return LumiMysql_MISUSE;
    auto* LDB = static_cast<MySQLDB*>(ADB);
    auto LSQL = WideToUtf8(ASQL);
    LDB->lastAffectedRows = 0;

    if (mysql_real_query(LDB->worker, LSQL.c_str(), (unsigned long)LSQL.size()) != 0)
    {
        SetErrorFromConn(LDB, LDB->worker);
        return LumiMysql_ERROR;
    }

    /* 영향 행수를 drain 전에 캡처 — 아래 mysql_next_result 드레인이 끝나면
       mysql_affected_rows 가 (현재 결과 없음으로) -1 을 반환하므로 여기서 저장한다. */
    LDB->lastAffectedRows = (int64_t)mysql_affected_rows(LDB->worker);

    /* Consume all result sets (CLIENT_MULTI_STATEMENTS).
       mysql_next_result 반환: 0=다음 결과 있음, -1=더 없음, >0=중간 스테이트먼트 에러.
       기존 코드는 >0 을 -1 과 똑같이 조용히 종료해 에러를 놓치고 "Commands out of sync" 를
       유발했다. 에러면 첫 에러를 보고하고 종료한다(MySQL 계약상 >0 이후엔 결과가 더 없다). */
    for (;;)
    {
        MYSQL_RES* LRes = mysql_store_result(LDB->worker);
        if (LRes)
            mysql_free_result(LRes);
        else if (mysql_errno(LDB->worker) != 0)
        {
            /* the rows ended with an error, or with the connection */
            SetErrorFromConn(LDB, LDB->worker);
            return LumiMysql_ERROR;
        }

        int LNext = mysql_next_result(LDB->worker);
        if (LNext > 0)
        {
            SetErrorFromConn(LDB, LDB->worker);
            return LumiMysql_ERROR;
        }

        if (LNext < 0)
            break;
    }

    LDB->lastErrorCode = 0;
    LDB->lastError.clear();
    return LumiMysql_OK;
}

int64_t __stdcall LumiMysql_AffectedRows(HMySQLDB ADB)
{
    if (!ADB) return 0;
    return static_cast<MySQLDB*>(ADB)->lastAffectedRows;
}

int64_t __stdcall LumiMysql_LastInsertId(HMySQLDB ADB)
{
    if (!ADB) return 0;
    return (int64_t)mysql_insert_id(static_cast<MySQLDB*>(ADB)->worker);
}

/* ---- Prepared Statement ---- */

static void FreeStmtBuffers(MySQLStmt* AStmt)
{
    if (AStmt->buffers)
    {
        for (int i = 0; i < AStmt->colCount; i++)
            delete[] AStmt->buffers[i];
        delete[] AStmt->buffers;
        AStmt->buffers = nullptr;
    }
    delete[] AStmt->resultBinds; AStmt->resultBinds = nullptr;
    delete[] AStmt->lengths;     AStmt->lengths = nullptr;
    delete[] AStmt->isNulls;     AStmt->isNulls = nullptr;
    delete[] AStmt->errors;      AStmt->errors = nullptr;
    delete[] AStmt->colNames;    AStmt->colNames = nullptr;
    delete[] AStmt->colDeclTypes;AStmt->colDeclTypes = nullptr;
    delete[] AStmt->rowTexts;    AStmt->rowTexts = nullptr;
}

static bool IsTextDecl(const std::wstring& AType)
{
    return AType == L"CHAR" || AType == L"VARCHAR" || AType == L"TEXT";
}

/* 결과 컬럼 메타데이터 + result bind 버퍼를 구성한다.
   SELECT 면 colCount>0 + result binds 설정, 비-SELECT(INSERT/UPDATE/DELETE)면 colCount=0.
   prepare 뒤와 execute 뒤에 부른다: 서버는 파라미터의 타입을 execute 에서야 알므로 거기서 열의 타입을 다시
   알린다(select ? + 1 은 prepare 에서 BIGINT, 금액을 받으면 execute 에서 DECIMAL). 버퍼는 열 수가 같으면 다시 쓴다. */
static void SetupStmtResultBinds(MySQLStmt* LSt)
{
    MYSQL_RES* LMeta = mysql_stmt_result_metadata(LSt->stmt);
    int LCount = LMeta ? (int)mysql_num_fields(LMeta) : 0;
    if (LCount != LSt->colCount)
    {
        FreeStmtBuffers(LSt);
        LSt->preparedTypes.clear();
    }
    if (LSt->metaResult)
        mysql_free_result(LSt->metaResult);

    LSt->metaResult = LMeta;
    LSt->colCount = LCount;
    if (LMeta)
    {
        if (!LSt->colNames)
        {
            LSt->colNames = new std::wstring[LSt->colCount];
            LSt->colDeclTypes = new std::wstring[LSt->colCount];
            LSt->rowTexts = new std::wstring[LSt->colCount];
        }

        MYSQL_FIELD* LFields = mysql_fetch_fields(LSt->metaResult);
        LSt->colDecimals.assign(LSt->colCount, -1);
        LSt->colPrecision.assign(LSt->colCount, 0);
        for (int i = 0; i < LSt->colCount; i++)
        {
            /* an expression has decimals too, but belongs to no table */
            if (LFields[i].type == MYSQL_TYPE_NEWDECIMAL && LFields[i].org_table_length > 0 && LFields[i].org_name_length > 0)
                LSt->colDecimals[i] = (int)LFields[i].decimals;

            /* the length counts the point and the sign too; a DECIMAL has 65 digits at most */
            if (LFields[i].type == MYSQL_TYPE_NEWDECIMAL)
            {
                long LDigits = (long)LFields[i].length - (LFields[i].decimals > 0 ? 1 : 0) - ((LFields[i].flags & UNSIGNED_FLAG) ? 0 : 1);
                LSt->colPrecision[i] = (LDigits > 0 && LDigits <= 65) ? (int)LDigits : 0;
            }

            LSt->colNames[i] = Utf8ToWide(LFields[i].name, (int)LFields[i].name_length);

            /* Map MySQL type to DeclType string */
            switch (LFields[i].type)
            {
            case MYSQL_TYPE_TINY:     LSt->colDeclTypes[i] = L"TINYINT"; break;
            case MYSQL_TYPE_SHORT:    LSt->colDeclTypes[i] = L"SMALLINT"; break;
            /* INT UNSIGNED goes up to 4,294,967,295: more than a 32-bit field holds */
            case MYSQL_TYPE_LONG:     LSt->colDeclTypes[i] = (LFields[i].flags & UNSIGNED_FLAG) ? L"BIGINT" : L"INT"; break;
            case MYSQL_TYPE_LONGLONG: LSt->colDeclTypes[i] = L"BIGINT"; break;
            case MYSQL_TYPE_FLOAT:    LSt->colDeclTypes[i] = L"FLOAT"; break;
            case MYSQL_TYPE_DOUBLE:   LSt->colDeclTypes[i] = L"DOUBLE"; break;
            case MYSQL_TYPE_DECIMAL:
            case MYSQL_TYPE_NEWDECIMAL: LSt->colDeclTypes[i] = L"DECIMAL"; break;
            case MYSQL_TYPE_STRING:   LSt->colDeclTypes[i] = L"CHAR"; break;
            case MYSQL_TYPE_VAR_STRING: LSt->colDeclTypes[i] = L"VARCHAR"; break;
            case MYSQL_TYPE_BLOB:
            case MYSQL_TYPE_TINY_BLOB:
            case MYSQL_TYPE_MEDIUM_BLOB:
            case MYSQL_TYPE_LONG_BLOB:
                /* text·longtext 도 이 타입으로 온다 — 문자 집합이 binary(63)일 때만 바이너리다. 가리지 않아 긴 글
                   칸이 Blob 필드가 되고, 글로 읽으면 UTF-8 바이트를 두 바이트씩 읽은 글이 됐다. */
                LSt->colDeclTypes[i] = (LFields[i].charsetnr == 63) ? L"BLOB" : L"TEXT";
                break;
            case MYSQL_TYPE_DATE:     LSt->colDeclTypes[i] = L"DATE"; break;
            case MYSQL_TYPE_TIME:     LSt->colDeclTypes[i] = L"TIME"; break;
            case MYSQL_TYPE_DATETIME: LSt->colDeclTypes[i] = L"DATETIME"; break;
            case MYSQL_TYPE_TIMESTAMP:LSt->colDeclTypes[i] = L"TIMESTAMP"; break;
            case MYSQL_TYPE_JSON:     LSt->colDeclTypes[i] = L"JSON"; break;
            default:                  LSt->colDeclTypes[i] = L"TEXT"; break;
            }
        }

        /* 정수와 날짜는 글자로 보낸다. MariaDB 는 그 글자를 보고 coalesce(?, 0) 까지 글자 열이라고 알린다 — 우리가
           보낸 모양일 뿐이니, 준비할 때 숫자나 날짜이던 열은 글자로 바꾸지 않는다. */
        if (LSt->preparedTypes.empty())
            LSt->preparedTypes.assign(LSt->colDeclTypes, LSt->colDeclTypes + LSt->colCount);
        else
            for (int i = 0; i < LSt->colCount; i++)
                if (IsTextDecl(LSt->colDeclTypes[i]) && !IsTextDecl(LSt->preparedTypes[i]) &&
                    LSt->preparedTypes[i] != L"BLOB" && LSt->preparedTypes[i] != L"JSON")
                    LSt->colDeclTypes[i] = LSt->preparedTypes[i];

        if (LSt->resultBinds)
        {
            /* execute 가 열의 타입을 바꿨을 수 있다 — 같은 버퍼를 다시 묶어 새 타입에서 글자로 바꾸게 한다 */
            mysql_stmt_bind_result(LSt->stmt, LSt->resultBinds);
            return;
        }

        /* Allocate result bind buffers */
        LSt->resultBinds = new MYSQL_BIND[LSt->colCount];
        LSt->lengths = new unsigned long[LSt->colCount];
        LSt->isNulls = new my_bool[LSt->colCount];
        LSt->errors = new my_bool[LSt->colCount];
        LSt->buffers = new char*[LSt->colCount];

        memset(LSt->resultBinds, 0, sizeof(MYSQL_BIND) * LSt->colCount);
        for (int i = 0; i < LSt->colCount; i++)
        {
            LSt->buffers[i] = new char[COL_BUF_SIZE];
            LSt->resultBinds[i].buffer_type = MYSQL_TYPE_STRING;
            LSt->resultBinds[i].buffer = LSt->buffers[i];
            LSt->resultBinds[i].buffer_length = COL_BUF_SIZE;
            LSt->resultBinds[i].length = &LSt->lengths[i];
            LSt->resultBinds[i].is_null = &LSt->isNulls[i];
            LSt->resultBinds[i].error = &LSt->errors[i];
        }
        mysql_stmt_bind_result(LSt->stmt, LSt->resultBinds);
    }
}

/* 문을 실행한다. 파라미터가 있든 없든, 행 수는 여기서 남긴다. */
static int ExecuteStmt(MySQLStmt* LSt)
{
    LSt->db->lastAffectedRows = 0;
    LSt->finished = false;
    if (mysql_stmt_execute(LSt->stmt) != 0)
    {
        SetErrorFromStmt(LSt->db, LSt->stmt);
        return LumiMysql_ERROR;
    }

    /* prepare 때 읽은 열은 파라미터의 타입을 모르고 한 말이다 — execute 가 알린 것으로 바꾼다 */
    SetupStmtResultBinds(LSt);
    LSt->db->lastAffectedRows = (int64_t)mysql_stmt_affected_rows(LSt->stmt);
    return LumiMysql_OK;
}

/* 행을 다 읽은 뒤: CALL 은 결과마다 답을 보내고 마지막에 프로시저의 답을 보낸다. 행 수는 그 마지막 답에 있고, 첫 SELECT
   뒤의 문이 실패한 것도 여기서야 온다 — 읽지 않으면 실패한 프로시저가 성공으로 보인다. */
static int ReadRest(MySQLStmt* LSt)
{
    LSt->finished = true;
    while (mysql_stmt_more_results(LSt->stmt))
    {
        if (mysql_stmt_next_result(LSt->stmt) > 0)
        {
            LSt->db->lastAffectedRows = 0;
            SetErrorFromStmt(LSt->db, LSt->stmt);
            return LumiMysql_ERROR;
        }
        if (mysql_stmt_field_count(LSt->stmt) == 0)
            LSt->db->lastAffectedRows = (int64_t)mysql_stmt_affected_rows(LSt->stmt);
    }
    return LumiMysql_DONE;
}

int __stdcall LumiMysql_Prepare(HMySQLDB ADB, const wchar_t* ASQL, HMySQLStmt* AOutStmt)
{
    if (!ADB || !ASQL || !AOutStmt) return LumiMysql_MISUSE;
    *AOutStmt = nullptr;

    auto* LDB = static_cast<MySQLDB*>(ADB);
    auto LSQL = WideToUtf8(ASQL);
    /* 실패한 문이 앞 문의 행 수를 말하지 않게 */
    LDB->lastAffectedRows = 0;

    MYSQL_STMT* LStmt = mysql_stmt_init(LDB->worker);
    if (!LStmt)
    {
        SetError(LDB, LumiMysql_NOMEM, "mysql_stmt_init failed");
        return LumiMysql_NOMEM;
    }

    if (mysql_stmt_prepare(LStmt, LSQL.c_str(), (unsigned long)LSQL.size()) != 0)
    {
        SetErrorFromStmt(LDB, LStmt);
        mysql_stmt_close(LStmt);
        return LumiMysql_ERROR;
    }

    auto* LSt = new MySQLStmt();
    LSt->stmt = LStmt;
    LSt->db = LDB;
    LSt->bufSize = COL_BUF_SIZE;
    LSt->paramCount = (int)mysql_stmt_param_count(LStmt);

    /* ? 파라미터가 있으면 즉시 실행하지 않고 deferred — Bind* 로 값을 모은 뒤 첫 Step 에서 실행 */
    if (LSt->paramCount > 0)
    {
        LSt->deferred = true;
        LSt->executed = false;
        LSt->paramVals.resize(LSt->paramCount);
        LSt->paramLens.assign(LSt->paramCount, 0);
        LSt->paramNull.assign(LSt->paramCount, 1);   /* 미바인딩 파라미터는 NULL */
        LSt->paramIsBlob.assign(LSt->paramCount, 0);
        LSt->paramNumber.assign(LSt->paramCount, 0);
        LSt->paramDbls.assign(LSt->paramCount, 0.0);
        /* 열은 준비한 때부터 알 수 있다 — 부르는 쪽은 첫 Step 전에 열 수를 묻는다(미루면 필드 0개) */
        SetupStmtResultBinds(LSt);
        *AOutStmt = static_cast<HMySQLStmt>(LSt);
        return LumiMysql_OK;
    }

    /* 무파라미터: 기존처럼 메타데이터 구성 후 즉시 실행 (스트리밍 SELECT 경로 무변경) */
    SetupStmtResultBinds(LSt);

    if (ExecuteStmt(LSt) != LumiMysql_OK)
    {
        FreeStmtBuffers(LSt);
        mysql_stmt_close(LStmt);
        delete LSt;
        return LumiMysql_ERROR;
    }
    LSt->executed = true;

    /* Streaming mode: do NOT call mysql_stmt_store_result.
       mysql_stmt_fetch() will stream rows from server on demand. */

    *AOutStmt = static_cast<HMySQLStmt>(LSt);
    return LumiMysql_OK;
}

/* deferred stmt 를 첫 Step 에서 실행: 저장된 파라미터를 bind_param 후 execute.
   십진수는 DECIMAL, 실수는 DOUBLE 로, 나머지는 텍스트/바이너리/NULL 로 바인딩(MySQL 이 컬럼 타입에 맞게 변환). */
static int ExecuteDeferredStmt(MySQLStmt* LSt)
{
    std::vector<MYSQL_BIND> LBinds(LSt->paramCount);
    memset(LBinds.data(), 0, sizeof(MYSQL_BIND) * LSt->paramCount);
    for (int I = 0; I < LSt->paramCount; ++I)
    {
        if (LSt->paramNull[I])
        {
            LBinds[I].buffer_type = MYSQL_TYPE_NULL;
        }
        else if (LSt->paramNumber[I] == PARAM_DOUBLE)
        {
            LBinds[I].buffer_type = MYSQL_TYPE_DOUBLE;
            LBinds[I].buffer = &LSt->paramDbls[I];
        }
        else
        {
            LBinds[I].buffer_type = LSt->paramIsBlob[I] ? MYSQL_TYPE_BLOB :
                (LSt->paramNumber[I] == PARAM_DECIMAL ? MYSQL_TYPE_NEWDECIMAL : MYSQL_TYPE_STRING);
            LBinds[I].buffer = const_cast<char*>(LSt->paramVals[I].data());
            LSt->paramLens[I] = (unsigned long)LSt->paramVals[I].size();
            LBinds[I].buffer_length = LSt->paramLens[I];
            LBinds[I].length = &LSt->paramLens[I];
        }
    }

    if (mysql_stmt_bind_param(LSt->stmt, LBinds.data()) != 0)
    {
        SetErrorFromStmt(LSt->db, LSt->stmt);
        return LumiMysql_ERROR;
    }

    return ExecuteStmt(LSt);
}

int __stdcall LumiMysql_Step(HMySQLStmt AStmt)
{
    if (!AStmt) return LumiMysql_MISUSE;
    auto* LSt = static_cast<MySQLStmt*>(AStmt);
    LSt->rowFetched = false;

    /* deferred 파라미터 쿼리 — 첫 Step 에서 바인딩된 값으로 실행 */
    if (LSt->deferred && !LSt->executed)
    {
        LSt->executed = true;
        if (ExecuteDeferredStmt(LSt) != LumiMysql_OK)
            return LumiMysql_ERROR;
    }

    if (LSt->colCount == 0 || LSt->finished)
        return LumiMysql_DONE;  /* Non-SELECT */

    int LRC = mysql_stmt_fetch(LSt->stmt);
    if (LRC == 0 || LRC == MYSQL_DATA_TRUNCATED)
    {
        /* Convert fetched data to wstring cache.
           컬럼 값이 COL_BUF_SIZE 버퍼보다 크면 mysql_stmt_fetch 는 MYSQL_DATA_TRUNCATED 를 반환하고
           lengths[i] 에 '전체' 길이(버퍼보다 큼)를 담는다. 이 값으로 buffers[i] 를 읽으면 64KB 버퍼
           밖 over-read 가 발생한다(텍스트·BLOB 양쪽). 절단된 컬럼은 실제 길이만큼 버퍼를 키우고
           mysql_stmt_fetch_column 으로 그 컬럼만 다시 채워 전체 데이터를 확보한다(정석 재페치 패턴). */
        bool LRebind = false;
        for (int i = 0; i < LSt->colCount; i++)
        {
            if (LSt->isNulls[i])
            {
                LSt->rowTexts[i].clear();
                continue;
            }

            if (LSt->lengths[i] > LSt->resultBinds[i].buffer_length)
            {
                unsigned long LFullLen = LSt->lengths[i];
                char* LNew = new char[LFullLen];
                delete[] LSt->buffers[i];
                LSt->buffers[i] = LNew;
                LSt->resultBinds[i].buffer = LNew;
                LSt->resultBinds[i].buffer_length = LFullLen;

                /* 현재 행의 컬럼 i 를 키운 버퍼로 offset 0 부터 재페치. lengths[i] 는 실제 길이로 갱신됨. */
                if (mysql_stmt_fetch_column(LSt->stmt, &LSt->resultBinds[i], i, 0) != 0)
                {
                    SetErrorFromStmt(LSt->db, LSt->stmt);
                    return LumiMysql_ERROR;
                }
                LRebind = true;
            }

            LSt->rowTexts[i] = Utf8ToWide(LSt->buffers[i], (int)LSt->lengths[i]);
        }

        /* 버퍼를 키운 컬럼이 있으면 다음 행 fetch 가 커진 버퍼를 쓰도록 result bind 를 다시 적용한다
           (기존 내부 bind 포인터는 해제된 예전 버퍼를 가리키므로 재바인딩하지 않으면 UAF). */
        if (LRebind)
            mysql_stmt_bind_result(LSt->stmt, LSt->resultBinds);

        LSt->rowFetched = true;
        return LumiMysql_ROW;
    }
    if (LRC == MYSQL_NO_DATA)
        return ReadRest(LSt);

    SetErrorFromStmt(LSt->db, LSt->stmt);
    return LumiMysql_ERROR;
}

int __stdcall LumiMysql_Finalize(HMySQLStmt AStmt)
{
    if (!AStmt) return LumiMysql_MISUSE;
    auto* LSt = static_cast<MySQLStmt*>(AStmt);

    if (LSt->metaResult) mysql_free_result(LSt->metaResult);
    if (LSt->stmt) mysql_stmt_close(LSt->stmt);
    FreeStmtBuffers(LSt);
    delete LSt;
    return LumiMysql_OK;
}

int __stdcall LumiMysql_Reset(HMySQLStmt AStmt)
{
    if (!AStmt) return LumiMysql_MISUSE;
    auto* LSt = static_cast<MySQLStmt*>(AStmt);
    if (mysql_stmt_reset(LSt->stmt) != 0)
    {
        SetErrorFromStmt(LSt->db, LSt->stmt);
        return LumiMysql_ERROR;
    }

    if (LSt->deferred)
    {
        /* deferred: 다음 Step 이 현재 파라미터로 다시 bind+execute 하도록 표시만 한다.
           caller 가 Reset 후 Bind* 로 값을 바꿀 수 있으므로 여기서 재실행하지 않는다
           (옛 바인딩의 std::string 버퍼가 재할당되면 dangling 이 됨). */
        LSt->executed = false;
    }
    else if (LSt->executed)
    {
        /* 무파라미터 stmt 는 재실행해 커서를 처음으로 되감는다(스트리밍은 rewind 불가). */
        if (ExecuteStmt(LSt) != LumiMysql_OK)
            return LumiMysql_ERROR;
    }
    LSt->rowFetched = false;
    return LumiMysql_OK;
}

/* ---- Column Info ---- */

int __stdcall LumiMysql_ColumnCount(HMySQLStmt AStmt)
{
    if (!AStmt) return 0;
    return static_cast<MySQLStmt*>(AStmt)->colCount;
}

const wchar_t* __stdcall LumiMysql_ColumnName(HMySQLStmt AStmt, int ACol)
{
    if (!AStmt) return L"";
    auto* LSt = static_cast<MySQLStmt*>(AStmt);
    if (ACol < 0 || ACol >= LSt->colCount) return L"";
    return LSt->colNames[ACol].c_str();
}

int __stdcall LumiMysql_ColumnType(HMySQLStmt AStmt, int ACol)
{
    if (!AStmt) return LumiMysql_NULL;
    auto* LSt = static_cast<MySQLStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return LumiMysql_NULL;
    if (LSt->isNulls[ACol]) return LumiMysql_NULL;

    /* Derive from metaResult field type */
    if (!LSt->metaResult) return LumiMysql_TEXT;
    MYSQL_FIELD* LFields = mysql_fetch_fields(LSt->metaResult);
    switch (LFields[ACol].type)
    {
    case MYSQL_TYPE_TINY:
    case MYSQL_TYPE_SHORT:
    case MYSQL_TYPE_LONG:
    case MYSQL_TYPE_LONGLONG:
    case MYSQL_TYPE_INT24:
        return LumiMysql_INTEGER;
    case MYSQL_TYPE_FLOAT:
    case MYSQL_TYPE_DOUBLE:
    case MYSQL_TYPE_DECIMAL:
    case MYSQL_TYPE_NEWDECIMAL:
        return LumiMysql_FLOAT;
    case MYSQL_TYPE_BLOB:
    case MYSQL_TYPE_TINY_BLOB:
    case MYSQL_TYPE_MEDIUM_BLOB:
    case MYSQL_TYPE_LONG_BLOB:
        if (LFields[ACol].charsetnr == 63) /* binary */
            return LumiMysql_BLOB;
        return LumiMysql_TEXT;
    case MYSQL_TYPE_DATE:
        return LumiMysql_DATE;
    case MYSQL_TYPE_DATETIME:
    case MYSQL_TYPE_TIMESTAMP:
        return LumiMysql_DATETIME;
    default:
        return LumiMysql_TEXT;
    }
}

const wchar_t* __stdcall LumiMysql_ColumnDeclType(HMySQLStmt AStmt, int ACol)
{
    if (!AStmt) return L"";
    auto* LSt = static_cast<MySQLStmt*>(AStmt);
    if (ACol < 0 || ACol >= LSt->colCount) return L"";
    return LSt->colDeclTypes[ACol].c_str();
}

int __stdcall LumiMysql_ColumnDecimals(HMySQLStmt AStmt, int ACol)
{
    if (!AStmt) return -1;
    auto* LSt = static_cast<MySQLStmt*>(AStmt);
    if (ACol < 0 || ACol >= LSt->colCount || ACol >= (int)LSt->colDecimals.size()) return -1;
    return LSt->colDecimals[ACol];
}

int __stdcall LumiMysql_ColumnPrecision(HMySQLStmt AStmt, int ACol)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<MySQLStmt*>(AStmt);
    if (ACol < 0 || ACol >= LSt->colCount || ACol >= (int)LSt->colPrecision.size()) return 0;
    return LSt->colPrecision[ACol];
}

int64_t __stdcall LumiMysql_ColumnInt64(HMySQLStmt AStmt, int ACol)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<MySQLStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return 0;
    if (LSt->isNulls[ACol]) return 0;
    return _wtoi64(LSt->rowTexts[ACol].c_str());
}

double __stdcall LumiMysql_ColumnDouble(HMySQLStmt AStmt, int ACol)
{
    if (!AStmt) return 0.0;
    auto* LSt = static_cast<MySQLStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return 0.0;
    if (LSt->isNulls[ACol]) return 0.0;
    return _wtof(LSt->rowTexts[ACol].c_str());
}

const wchar_t* __stdcall LumiMysql_ColumnText(HMySQLStmt AStmt, int ACol)
{
    if (!AStmt) return nullptr;
    auto* LSt = static_cast<MySQLStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return nullptr;
    if (LSt->isNulls[ACol]) return nullptr;
    return LSt->rowTexts[ACol].c_str();
}

const void* __stdcall LumiMysql_ColumnBlob(HMySQLStmt AStmt, int ACol)
{
    if (!AStmt) return nullptr;
    auto* LSt = static_cast<MySQLStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return nullptr;
    if (LSt->isNulls[ACol]) return nullptr;
    return LSt->buffers[ACol];
}

int __stdcall LumiMysql_ColumnBytes(HMySQLStmt AStmt, int ACol)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<MySQLStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return 0;
    if (LSt->isNulls[ACol]) return 0;
    return (int)LSt->lengths[ACol];
}

int __stdcall LumiMysql_ColumnIsNull(HMySQLStmt AStmt, int ACol)
{
    if (!AStmt) return 1;
    auto* LSt = static_cast<MySQLStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return 1;
    return LSt->isNulls[ACol] ? 1 : 0;
}

/* ---- Parameter Binding ---- */

int __stdcall LumiMysql_BindParamCount(HMySQLStmt AStmt)
{
    if (!AStmt) return 0;
    return (int)mysql_stmt_param_count(static_cast<MySQLStmt*>(AStmt)->stmt);
}

/* Note: Bind functions store the values; ExecuteDeferredStmt binds them before execute. Integers go as
   text (a varchar column = :n stays a comparison of texts), decimals and doubles as the numbers they are. */

int __stdcall LumiMysql_BindInt64(HMySQLStmt AStmt, int AIdx, int64_t AValue)
{
    /* Convert to text and bind as text - simple but effective */
    wchar_t LBuf[32];
    swprintf_s(LBuf, L"%lld", AValue);
    return LumiMysql_BindText(AStmt, AIdx, LBuf);
}

int __stdcall LumiMysql_BindDouble(HMySQLStmt AStmt, int AIdx, double AValue)
{
    if (!std::isfinite(AValue))
    {
        wchar_t LBuf[64];
        swprintf_s(LBuf, L"%.17g", AValue);
        return LumiMysql_BindText(AStmt, AIdx, LBuf);
    }

    if (!AStmt || AIdx < 1) return LumiMysql_MISUSE;
    auto* LSt = static_cast<MySQLStmt*>(AStmt);
    if (!LSt->deferred || AIdx > LSt->paramCount) return LumiMysql_OK;
    int LK = AIdx - 1;
    LSt->paramDbls[LK] = AValue;
    LSt->paramNull[LK] = 0;
    LSt->paramIsBlob[LK] = 0;
    LSt->paramNumber[LK] = PARAM_DOUBLE;
    return LumiMysql_OK;
}

/* AText: 지수 없는 십진수('.' 구분자). 글자로 보내면 식이 double 로 계산돼 큰 금액의 자리를 잃는다. */
int __stdcall LumiMysql_BindDecimal(HMySQLStmt AStmt, int AIdx, const wchar_t* AText)
{
    if (!AText) return LumiMysql_MISUSE;
    int LRC = LumiMysql_BindText(AStmt, AIdx, AText);
    if (LRC != LumiMysql_OK) return LRC;
    auto* LSt = static_cast<MySQLStmt*>(AStmt);
    if (LSt->deferred && AIdx <= LSt->paramCount)
        LSt->paramNumber[AIdx - 1] = PARAM_DECIMAL;
    return LumiMysql_OK;
}

int __stdcall LumiMysql_BindText(HMySQLStmt AStmt, int AIdx, const wchar_t* AValue)
{
    if (!AStmt || AIdx < 1) return LumiMysql_MISUSE;
    auto* LSt = static_cast<MySQLStmt*>(AStmt);
    if (!LSt->deferred || AIdx > LSt->paramCount) return LumiMysql_OK;
    int LK = AIdx - 1;
    LSt->paramVals[LK] = AValue ? WideToUtf8(AValue) : std::string();
    LSt->paramNull[LK] = 0;
    LSt->paramIsBlob[LK] = 0;
    LSt->paramNumber[LK] = 0;
    return LumiMysql_OK;
}

int __stdcall LumiMysql_BindBlob(HMySQLStmt AStmt, int AIdx, const void* AData, int ASize)
{
    if (!AStmt || AIdx < 1) return LumiMysql_MISUSE;
    auto* LSt = static_cast<MySQLStmt*>(AStmt);
    if (!LSt->deferred || AIdx > LSt->paramCount) return LumiMysql_OK;
    int LK = AIdx - 1;
    if (AData && ASize > 0)
        LSt->paramVals[LK].assign(static_cast<const char*>(AData), ASize);
    else
        LSt->paramVals[LK].clear();
    LSt->paramNull[LK] = 0;
    LSt->paramIsBlob[LK] = 1;
    LSt->paramNumber[LK] = 0;
    return LumiMysql_OK;
}

int __stdcall LumiMysql_BindNull(HMySQLStmt AStmt, int AIdx)
{
    if (!AStmt || AIdx < 1) return LumiMysql_MISUSE;
    auto* LSt = static_cast<MySQLStmt*>(AStmt);
    if (!LSt->deferred || AIdx > LSt->paramCount) return LumiMysql_OK;
    LSt->paramNull[AIdx - 1] = 1;
    return LumiMysql_OK;
}

/* ---- Transaction ---- */

int __stdcall LumiMysql_Begin(HMySQLDB ADB)
{
    if (!ADB) return LumiMysql_MISUSE;
    int LRC = LumiMysql_Execute(ADB, L"START TRANSACTION");
    if (LRC == LumiMysql_OK)
        static_cast<MySQLDB*>(ADB)->inTransaction = true;
    return LRC;
}

int __stdcall LumiMysql_Commit(HMySQLDB ADB)
{
    if (!ADB) return LumiMysql_MISUSE;
    int LRC = LumiMysql_Execute(ADB, L"COMMIT");
    static_cast<MySQLDB*>(ADB)->inTransaction = false;
    return LRC;
}

int __stdcall LumiMysql_Rollback(HMySQLDB ADB)
{
    if (!ADB) return LumiMysql_MISUSE;
    int LRC = LumiMysql_Execute(ADB, L"ROLLBACK");
    static_cast<MySQLDB*>(ADB)->inTransaction = false;
    return LRC;
}

/* What the server said with its last answer, however the transaction was begun: no round trip. An error carries no
   state: after a failed statement this is the state before it. */
int __stdcall LumiMysql_InTransaction(HMySQLDB ADB)
{
    if (!ADB) return 0;
    auto* LDB = static_cast<MySQLDB*>(ADB);
    unsigned int LStatus = 0;
    if (!LDB->worker || mariadb_get_infov(LDB->worker, MARIADB_CONNECTION_SERVER_STATUS, &LStatus) != 0) return 0;
    return (LStatus & SERVER_STATUS_IN_TRANS) ? 1 : 0;
}

int __stdcall LumiMysql_IsAutoCommit(HMySQLDB ADB)
{
    if (!ADB) return 1;
    auto* LDB = static_cast<MySQLDB*>(ADB);

    /* 명시적 트랜잭션(START TRANSACTION) 중에는 autocommit 동작이 일시 정지된 것으로 본다.
       MySQL/MariaDB 의 @@autocommit 세션 변수는 START TRANSACTION 중에도 1 로 유지되므로
       그 값만으로는 "트랜잭션 중" 을 알 수 없어 inTransaction 플래그를 우선 반영한다. */
    if (LDB->inTransaction)
        return 0;

    /* @@autocommit 조회는 primary 연결에서 한다. worker 는 prepared-stmt 스트리밍이 열려
       있을 수 있어(행 미소진) 여기서 일반 쿼리를 보내면 "Commands out of sync" 로 실패한다. */
    if (mysql_real_query(LDB->primary, "SELECT @@autocommit", 19) == 0)
    {
        MYSQL_RES* LRes = mysql_store_result(LDB->primary);
        if (LRes)
        {
            MYSQL_ROW LRow = mysql_fetch_row(LRes);
            int LResult = (LRow && LRow[0] && LRow[0][0] == '1') ? 1 : 0;
            mysql_free_result(LRes);
            return LResult;
        }
    }
    return 1;
}

/* ---- Interrupt ---- */

int __stdcall LumiMysql_Kill(HMySQLDB ADB)
{
    if (!ADB) return LumiMysql_MISUSE;
    auto* LDB = static_cast<MySQLDB*>(ADB);

    /* 주의: 답이 없어 버린 연결은 죽일 쿼리가 없다 — 단일 연결이면 아래에서 새로 접속하느라 오래 걸린다. */
    if (LDB->broken) return LumiMysql_ERROR;

    /* Use primary connection to kill worker's query.
       workerConnId 는 최초 Open 때 캐시한 값이라 재연결 후엔 낡을 수 있다. kill 직전에
       mysql_thread_id 로 재조회한다(thread_id 는 연결 시 확정되어 쿼리 실행 중엔 불변이므로
       워커가 바쁜 상태에서 다른 스레드가 읽어도 안전). */
    unsigned long LConnId = LDB->worker ? mysql_thread_id(LDB->worker) : LDB->workerConnId;
    LDB->workerConnId = LConnId;

    char LBuf[64];
    snprintf(LBuf, sizeof(LBuf), "KILL QUERY %lu", LConnId);

    /* 단일 연결이면 쿼리가 도는 그 연결로는 보낼 수 없다 — 잠깐 연결을 하나 열어 보내고 닫는다.
       오류는 임시 객체에 받아 옮긴다(작업 스레드가 쓰는 lastError 를 건드리지 않게 한 번만 복사). */
    if (LDB->worker == LDB->primary)
    {
        MySQLDB LTmp{};
        MYSQL* LKill = ConnectOne(LDB->connHost.c_str(), LDB->connPort, LDB->connUser.c_str(),
            LDB->connPass.c_str(), LDB->connDb.c_str(), LDB->connTlsMode, &LTmp, LDB->connSslCa.c_str());
        if (!LKill)
        {
            LDB->lastError = LTmp.lastError;
            LDB->lastErrorCode = LTmp.lastErrorCode;
            return LumiMysql_ERROR;
        }

        int LRC = LumiMysql_OK;
        if (mysql_real_query(LKill, LBuf, (unsigned long)strlen(LBuf)) != 0)
        {
            SetErrorFromConn(&LTmp, LKill);
            LDB->lastError = LTmp.lastError;
            LDB->lastErrorCode = LTmp.lastErrorCode;
            LRC = LumiMysql_ERROR;
        }

        mysql_close(LKill);
        return LRC;
    }

    if (mysql_real_query(LDB->primary, LBuf, (unsigned long)strlen(LBuf)) != 0)
    {
        SetErrorFromConn(LDB, LDB->primary);
        return LumiMysql_ERROR;
    }
    return LumiMysql_OK;
}

/* ---- Metadata (JSON) — delegate to lumimysql_meta.cpp ---- */

int __stdcall LumiMysql_GetTables(HMySQLDB ADB, wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetTables(static_cast<MySQLDB*>(ADB)), ABuf, ABufLen);
}

int __stdcall LumiMysql_GetColumns(HMySQLDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetColumns(static_cast<MySQLDB*>(ADB), ATable), ABuf, ABufLen);
}

int __stdcall LumiMysql_GetIndexes(HMySQLDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetIndexes(static_cast<MySQLDB*>(ADB), ATable), ABuf, ABufLen);
}

int __stdcall LumiMysql_GetForeignKeys(HMySQLDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetForeignKeys(static_cast<MySQLDB*>(ADB), ATable), ABuf, ABufLen);
}

int __stdcall LumiMysql_GetTriggers(HMySQLDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetTriggers(static_cast<MySQLDB*>(ADB), ATable), ABuf, ABufLen);
}

int __stdcall LumiMysql_GetDBInfo(HMySQLDB ADB, wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetDBInfo(static_cast<MySQLDB*>(ADB)), ABuf, ABufLen);
}

int __stdcall LumiMysql_GetTableSQL(HMySQLDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetTableSQL(static_cast<MySQLDB*>(ADB), ATable), ABuf, ABufLen);
}

int __stdcall LumiMysql_GetTableInfo(HMySQLDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetTableInfo(static_cast<MySQLDB*>(ADB), ATable), ABuf, ABufLen);
}
