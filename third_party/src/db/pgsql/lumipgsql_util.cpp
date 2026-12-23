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

void SetErrorFromConn(PgDB* ADB, PGconn* AConn)
{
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
