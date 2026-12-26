/**
 * lumipgsql_util.cpp - UTF conversion, JSON helpers, error handling
 */
#include "lumipgsql.h"
#include "lumipgsql_internal.h"
#include <windows.h>

/* ---- URL decode helper ---- */

static std::string UrlDecode(const std::string& AStr)
{
    std::string LResult;
    LResult.reserve(AStr.size());
    for (size_t i = 0; i < AStr.size(); i++)
    {
        if (AStr[i] == '%' && i + 2 < AStr.size())
        {
            char LHex[3] = { AStr[i + 1], AStr[i + 2], 0 };
            char* LEnd = nullptr;
            long LVal = strtol(LHex, &LEnd, 16);
            if (LEnd == LHex + 2)
            {
                LResult += static_cast<char>(LVal);
                i += 2;
                continue;
            }
        }
        LResult += AStr[i];
    }
    return LResult;
}

/* ---- URI parsing ---- */

bool ParseURI(const wchar_t* AURI, URIParams& AOut)
{
    if (!AURI || !*AURI) return false;

    auto LURI = WideToUtf8(AURI);

    /* scheme:// */
    auto LSchemeEnd = LURI.find("://");
    if (LSchemeEnd == std::string::npos) return false;
    AOut.scheme = LURI.substr(0, LSchemeEnd);
    auto LWork = LURI.substr(LSchemeEnd + 3);

    /* Split authority / path?query */
    auto LSlashPos = LWork.find('/');
    std::string LAuthority;
    std::string LPathQuery;
    if (LSlashPos == std::string::npos)
    {
        LAuthority = LWork;
    }
    else
    {
        LAuthority = LWork.substr(0, LSlashPos);
        LPathQuery = LWork.substr(LSlashPos + 1);
    }

    /* user:password@host:port */
    std::string LUserInfo;
    std::string LHostPort;
    auto LAtPos = LAuthority.find('@');
    if (LAtPos == std::string::npos)
    {
        LHostPort = LAuthority;
    }
    else
    {
        LUserInfo = LAuthority.substr(0, LAtPos);
        LHostPort = LAuthority.substr(LAtPos + 1);
    }

    /* user:password */
    auto LColonPos = LUserInfo.find(':');
    if (LColonPos == std::string::npos)
    {
        AOut.user = UrlDecode(LUserInfo);
    }
    else
    {
        AOut.user = UrlDecode(LUserInfo.substr(0, LColonPos));
        AOut.password = UrlDecode(LUserInfo.substr(LColonPos + 1));
    }

    /* host:port */
    LColonPos = LHostPort.find(':');
    if (LColonPos == std::string::npos)
    {
        AOut.host = LHostPort;
        AOut.port = 0; /* caller sets default */
    }
    else
    {
        AOut.host = LHostPort.substr(0, LColonPos);
        AOut.port = atoi(LHostPort.substr(LColonPos + 1).c_str());
    }

    if (AOut.host.empty()) AOut.host = "localhost";

    /* database?key=value&key2=value2 */
    auto LQPos = LPathQuery.find('?');
    if (LQPos == std::string::npos)
    {
        AOut.database = UrlDecode(LPathQuery);
    }
    else
    {
        AOut.database = UrlDecode(LPathQuery.substr(0, LQPos));
        auto LQuery = LPathQuery.substr(LQPos + 1);

        /* Parse query parameters */
        while (!LQuery.empty())
        {
            auto LAmpPos = LQuery.find('&');
            std::string LPair;
            if (LAmpPos == std::string::npos)
            {
                LPair = LQuery;
                LQuery.clear();
            }
            else
            {
                LPair = LQuery.substr(0, LAmpPos);
                LQuery = LQuery.substr(LAmpPos + 1);
            }
            auto LEqPos = LPair.find('=');
            if (LEqPos != std::string::npos)
                AOut.options[LPair.substr(0, LEqPos)] = UrlDecode(LPair.substr(LEqPos + 1));
            else
                AOut.options[LPair] = "1";
        }
    }

    return !AOut.host.empty();
}

/* ---- UTF conversion ---- */

std::wstring Utf8ToWide(const char* AStr)
{
    if (!AStr || !*AStr) return L"";
    int LLen = MultiByteToWideChar(CP_UTF8, 0, AStr, -1, nullptr, 0);
    if (LLen <= 0) return L"";
    std::wstring LResult(LLen - 1, L'\0');
    MultiByteToWideChar(CP_UTF8, 0, AStr, -1, &LResult[0], LLen);
    return LResult;
}

std::wstring Utf8ToWide(const char* AStr, int ALen)
{
    if (!AStr || ALen <= 0) return L"";
    int LLen = MultiByteToWideChar(CP_UTF8, 0, AStr, ALen, nullptr, 0);
    if (LLen <= 0) return L"";
    std::wstring LResult(LLen, L'\0');
    MultiByteToWideChar(CP_UTF8, 0, AStr, ALen, &LResult[0], LLen);
    return LResult;
}

std::string WideToUtf8(const wchar_t* AStr)
{
    if (!AStr || !*AStr) return "";
    int LLen = WideCharToMultiByte(CP_UTF8, 0, AStr, -1, nullptr, 0, nullptr, nullptr);
    if (LLen <= 0) return "";
    std::string LResult(LLen - 1, '\0');
    WideCharToMultiByte(CP_UTF8, 0, AStr, -1, &LResult[0], LLen, nullptr, nullptr);
    return LResult;
}

/* ---- JSON helpers ---- */

std::wstring JsonEscape(const std::wstring& AStr)
{
    std::wstring LResult;
    LResult.reserve(AStr.size() + 16);
    for (auto C : AStr)
    {
        switch (C)
        {
        case L'"':  LResult += L"\\\""; break;
        case L'\\': LResult += L"\\\\"; break;
        case L'\b': LResult += L"\\b";  break;
        case L'\f': LResult += L"\\f";  break;
        case L'\n': LResult += L"\\n";  break;
        case L'\r': LResult += L"\\r";  break;
        case L'\t': LResult += L"\\t";  break;
        default:
            if (C < 0x20)
            {
                wchar_t LBuf[8];
                swprintf_s(LBuf, L"\\u%04x", (unsigned)C);
                LResult += LBuf;
            }
            else
                LResult += C;
            break;
        }
    }
    return LResult;
}

/* ---- Error handling ---- */

void SetError(PgDB* ADB, int ACode, const char* AMsg)
{
    ADB->lastErrorCode = ACode;
    ADB->lastError = AMsg ? Utf8ToWide(AMsg) : L"";
    ADB->lastSqlState.clear();   /* 비-결과 에러는 SQLSTATE 없음 */
}

void SetError(PgDB* ADB, int ACode, const wchar_t* AMsg)
{
    ADB->lastErrorCode = ACode;
    ADB->lastError = AMsg ? AMsg : L"";
    ADB->lastSqlState.clear();
}

/* Try UTF-8 first; if it produces no output, fall back to system codepage (CP_ACP).
   libpq returns errors in system locale when connection fails before client_encoding takes effect. */
static std::wstring SafeToWide(const char* AMsg)
{
    if (!AMsg || !*AMsg) return L"";

    /* Try UTF-8 */
    int LLen = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, AMsg, -1, nullptr, 0);
    if (LLen > 0)
    {
        std::wstring LResult(LLen - 1, L'\0');
        MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, AMsg, -1, &LResult[0], LLen);
        return LResult;
    }

    /* Fallback: system codepage (e.g. CP949 on Korean Windows) */
    LLen = MultiByteToWideChar(CP_ACP, 0, AMsg, -1, nullptr, 0);
    if (LLen > 0)
    {
        std::wstring LResult(LLen - 1, L'\0');
        MultiByteToWideChar(CP_ACP, 0, AMsg, -1, &LResult[0], LLen);
        return LResult;
    }

    return L"";
}

void SetBrokenError(PgDB* ADB)
{
    wchar_t LBuf[160];
    swprintf_s(LBuf, L"The server did not answer within %d ms; the connection is not used again",
        ADB->commandTimeoutMs);
    ADB->lastErrorCode = LumiPgsql_ERROR;
    ADB->lastError = LBuf;
    ADB->lastSqlState.clear();
}

void SetErrorFromConn(PgDB* ADB, PGconn* AConn)
{
    /* 답이 없어 버린 연결 — libpq 에는 오류 글이 없다(우리가 기다리기를 그만둔 것이다). */
    if (ADB->broken)
    {
        SetBrokenError(ADB);
        return;
    }

    ADB->lastErrorCode = LumiPgsql_ERROR;
    const char* LMsg = PQerrorMessage(AConn);
    ADB->lastError = SafeToWide(LMsg);
    /* Trim trailing newline */
    while (!ADB->lastError.empty() && (ADB->lastError.back() == L'\n' || ADB->lastError.back() == L'\r'))
        ADB->lastError.pop_back();
    ADB->lastSqlState.clear();   /* 연결 레벨 에러는 결과 SQLSTATE 없음 */
}

void SetErrorFromResult(PgDB* ADB, PGresult* ARes)
{
    ADB->lastErrorCode = LumiPgsql_ERROR;
    const char* LMsg = PQresultErrorMessage(ARes);
    ADB->lastError = SafeToWide(LMsg);
    while (!ADB->lastError.empty() && (ADB->lastError.back() == L'\n' || ADB->lastError.back() == L'\r'))
        ADB->lastError.pop_back();

    /* SQLSTATE (5자 ASCII, 예: "23505") — 결과 기반 에러에서만 제공. */
    const char* LState = PQresultErrorField(ARes, PG_DIAG_SQLSTATE);
    ADB->lastSqlState = LState ? Utf8ToWide(LState) : L"";
}

/* ---- Buffer copy ---- */

int CopyToBuffer(const std::wstring& ASrc, wchar_t* ABuf, int ABufLen)
{
    int LLen = static_cast<int>(ASrc.size());
    if (ABuf && ABufLen > 0)
    {
        int LCopy = (LLen < ABufLen - 1) ? LLen : ABufLen - 1;
        wmemcpy(ABuf, ASrc.c_str(), LCopy);
        ABuf[LCopy] = L'\0';
    }
    return LLen;
}

/* ---- SQL escape helper ---- */

std::string PgEscapeLiteral(PGconn* AConn, const std::string& AStr)
{
    char* LEscaped = PQescapeLiteral(AConn, AStr.c_str(), AStr.size());
    if (!LEscaped)
        return "''";
    std::string LResult(LEscaped);
    PQfreemem(LEscaped);
    return LResult;
}

/* ---- Command timeout ---- */

/* 소켓이 읽을 수 있게(AForWrite 면 쓸 수도 있게) 될 때까지 commandTimeoutMs 만큼 기다린다.
   1 = 준비됨, 0 = 시간 초과, -1 = 소켓 오류(libpq 가 다음 호출에서 알린다). */
static int WaitSocket(PgDB* ADB, PGconn* AConn, bool AForWrite)
{
    int LSock = PQsocket(AConn);
    if (LSock < 0) return -1;

    fd_set LRead, LWrite, LExcept;
    FD_ZERO(&LRead);
    FD_ZERO(&LWrite);
    FD_ZERO(&LExcept);
    FD_SET((SOCKET)LSock, &LRead);
    FD_SET((SOCKET)LSock, &LExcept);
    if (AForWrite) FD_SET((SOCKET)LSock, &LWrite);

    timeval LWait;
    LWait.tv_sec = ADB->commandTimeoutMs / 1000;
    LWait.tv_usec = (ADB->commandTimeoutMs % 1000) * 1000;

    int LCount = select(0, &LRead, AForWrite ? &LWrite : nullptr, &LExcept, &LWait);
    if (LCount == 0) return 0;
    return (LCount > 0) ? 1 : -1;
}

static void MarkBroken(PgDB* ADB, PGconn* AConn)
{
    ADB->broken = true;
    /* 주의: 막지 않는 방식으로 둔다 — 보내지 못한 것이 남아 있으면 PQfinish 가 그것을 내보내려고 기다린다. */
    PQsetnonblocking(AConn, 1);
    SetBrokenError(ADB);
}

/* 결과가 다 올 때까지 기다린다. false = 답이 없어 연결을 버렸다. */
static bool WaitForResult(PgDB* ADB, PGconn* AConn)
{
    while (PQisBusy(AConn))
    {
        int LReady = WaitSocket(ADB, AConn, false);
        if (LReady == 0)
        {
            MarkBroken(ADB, AConn);
            return false;
        }
        /* 소켓 오류와 읽기 실패는 libpq 가 연결을 닫고 PQgetResult 로 알린다(막지 않는다). */
        if (LReady < 0 || !PQconsumeInput(AConn))
            return true;
    }
    return true;
}

/* 보낼 것을 다 내보낸다. false = 실패(답이 없으면 broken). */
static bool FlushTimed(PgDB* ADB, PGconn* AConn)
{
    for (;;)
    {
        int LFlush = PQflush(AConn);
        if (LFlush == 0) return true;
        if (LFlush < 0) return false;

        int LReady = WaitSocket(ADB, AConn, true);
        if (LReady == 0)
        {
            MarkBroken(ADB, AConn);
            return false;
        }
        if (LReady < 0) return false;
        /* 서버가 보내는 것을 받아 두어야 서버도 우리 것을 읽는다(양쪽 버퍼가 다 차면 서로 기다린다). */
        if (!PQconsumeInput(AConn)) return false;
    }
}

/* ASend 를 막지 않는 방식으로 부르고 다 내보낸다. ASend 가 0 을 돌려주면 ARetryOnZero 일 때는
   "지금은 못 넣음"(PQputCopyData)이라 자리가 날 때까지 기다렸다 다시 부르고, 아니면 실패다.
   실패는 ARetryOnZero 면 -1, 아니면 0. */
template <typename TSend>
static int SendTimed(PgDB* ADB, PGconn* AConn, bool ARetryOnZero, TSend ASend)
{
    const int LFailed = ARetryOnZero ? -1 : 0;

    if (ADB->broken)
    {
        SetBrokenError(ADB);
        return LFailed;
    }
    if (ADB->commandTimeoutMs <= 0)
        return ASend();

    if (PQsetnonblocking(AConn, 1) != 0)
        return LFailed;

    int LSent;
    for (;;)
    {
        LSent = ASend();
        if (LSent != 0 || !ARetryOnZero) break;
        if (!FlushTimed(ADB, AConn))
        {
            LSent = -1;
            break;
        }
    }

    bool LFlushed = (LSent > 0) && FlushTimed(ADB, AConn);
    if (!ADB->broken)
        PQsetnonblocking(AConn, 0);
    if (LSent > 0 && !LFlushed)
        return LFailed;
    return LSent;
}

PGresult* PgGetResult(PgDB* ADB, PGconn* AConn)
{
    if (ADB->broken) return nullptr;
    if (ADB->commandTimeoutMs > 0 && !WaitForResult(ADB, AConn))
        return nullptr;
    return PQgetResult(AConn);
}

int PgSendQuery(PgDB* ADB, PGconn* AConn, const char* ASQL)
{
    return SendTimed(ADB, AConn, false, [&]() { return PQsendQuery(AConn, ASQL); });
}

int PgSendQueryParams(PgDB* ADB, PGconn* AConn, const char* ASQL, int ANParams,
    const unsigned int* ATypes, const char* const* AVals, const int* ALens, const int* AFmts)
{
    return SendTimed(ADB, AConn, false, [&]() {
        return PQsendQueryParams(AConn, ASQL, ANParams, ATypes, AVals, ALens, AFmts, 0);
    });
}

/* 앞 명령의 남은 결과를 버리고, ASend 로 보내고, 마지막 결과를 돌려준다. */
template <typename TSend>
static PGresult* AskTimed(PgDB* ADB, PGconn* AConn, TSend ASend)
{
    while (PGresult* LStale = PgGetResult(ADB, AConn))
        PQclear(LStale);
    if (!SendTimed(ADB, AConn, false, ASend))
        return nullptr;

    PGresult* LLast = nullptr;
    while (PGresult* LRes = PgGetResult(ADB, AConn))
    {
        PQclear(LLast);
        LLast = LRes;
    }
    if (ADB->broken)
    {
        PQclear(LLast);
        return nullptr;
    }
    return LLast;
}

PGresult* PgPrepareUnnamed(PgDB* ADB, PGconn* AConn, const char* ASQL, int ANParams, const unsigned int* ATypes)
{
    return AskTimed(ADB, AConn, [&]() { return PQsendPrepare(AConn, "", ASQL, ANParams, ATypes); });
}

PGresult* PgDescribeUnnamed(PgDB* ADB, PGconn* AConn)
{
    return AskTimed(ADB, AConn, [&]() { return PQsendDescribePrepared(AConn, ""); });
}

int PgPutCopyData(PgDB* ADB, PGconn* AConn, const char* AData, int ALen)
{
    return SendTimed(ADB, AConn, true, [&]() { return PQputCopyData(AConn, AData, ALen); });
}

int PgPutCopyEnd(PgDB* ADB, PGconn* AConn, const char* AErrorMsg)
{
    return SendTimed(ADB, AConn, true, [&]() { return PQputCopyEnd(AConn, AErrorMsg); });
}

PGresult* PgExec(PgDB* ADB, PGconn* AConn, const char* ASQL)
{
    if (ADB->broken)
    {
        SetBrokenError(ADB);
        return nullptr;
    }
    if (ADB->commandTimeoutMs <= 0)
        return PQexec(AConn, ASQL);

    /* PQexec 가 하는 일: 앞 명령의 남은 결과를 버리고, 보내고, 마지막 결과를 돌려준다. */
    while (PGresult* LStale = PgGetResult(ADB, AConn))
        PQclear(LStale);
    if (ADB->broken) return nullptr;

    if (!PgSendQuery(ADB, AConn, ASQL))
        return nullptr;

    PGresult* LLast = nullptr;
    while (PGresult* LRes = PgGetResult(ADB, AConn))
    {
        PQclear(LLast);
        LLast = LRes;

        ExecStatusType LStatus = PQresultStatus(LRes);
        if (LStatus == PGRES_COPY_IN || LStatus == PGRES_COPY_OUT || LStatus == PGRES_COPY_BOTH)
            break;
    }

    if (ADB->broken)
    {
        PQclear(LLast);
        return nullptr;
    }
    return LLast;
}
