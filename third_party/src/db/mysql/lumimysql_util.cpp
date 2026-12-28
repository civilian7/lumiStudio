/**
 * lumimysql_util.cpp - UTF conversion, JSON helpers, error handling
 */
#include "lumimysql.h"
#include "lumimysql_internal.h"
#include <basetsd.h>
typedef SSIZE_T ssize_t;   /* ma_pvio.h 가 쓴다(MSVC 에는 없다) */
#include <ma_pvio.h>   /* st_ma_pvio: 열려 있는 연결의 읽기·쓰기 제한 시간 */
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

/* The name of an option. Its letters may be of either case: a security option written "Encrypt" or "SslMode" must not
   go unnoticed. */
static std::string OptionName(std::string AName)
{
    for (char& LChar : AName)
        if (LChar >= 'A' && LChar <= 'Z')
            LChar = static_cast<char>(LChar - 'A' + 'a');
    return AName;
}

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
                AOut.options[OptionName(LPair.substr(0, LEqPos))] = UrlDecode(LPair.substr(LEqPos + 1));
            else
                AOut.options[OptionName(LPair)] = "1";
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

void SetError(MySQLDB* ADB, int ACode, const char* AMsg)
{
    ADB->lastErrorCode = ACode;
    ADB->lastError = AMsg ? Utf8ToWide(AMsg) : L"";
    ADB->lastSqlState.clear();   /* 핸들 없는 일반 에러 — SQLSTATE 없음 */
}

void SetError(MySQLDB* ADB, int ACode, const wchar_t* AMsg)
{
    ADB->lastErrorCode = ACode;
    ADB->lastError = AMsg ? AMsg : L"";
    ADB->lastSqlState.clear();
}

/* Try UTF-8 first; fall back to system codepage for pre-connection errors */
static std::wstring SafeToWide(const char* AMsg)
{
    if (!AMsg || !*AMsg) return L"";

    int LLen = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, AMsg, -1, nullptr, 0);
    if (LLen > 0)
    {
        std::wstring LResult(LLen - 1, L'\0');
        MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, AMsg, -1, &LResult[0], LLen);
        return LResult;
    }

    LLen = MultiByteToWideChar(CP_ACP, 0, AMsg, -1, nullptr, 0);
    if (LLen > 0)
    {
        std::wstring LResult(LLen - 1, L'\0');
        MultiByteToWideChar(CP_ACP, 0, AMsg, -1, &LResult[0], LLen);
        return LResult;
    }

    return L"";
}

/* 제한 시간(commandTimeoutMs)을 둔 연결이 서버를 잃었으면 broken 으로 표시한다 — libmariadb 는 읽기 제한을 넘기면
   연결을 닫고 CR_SERVER_LOST(2013)를 낸다(그 뒤의 호출은 CR_SERVER_GONE_ERROR 2006). */
static void NoteLostConnection(MySQLDB* ADB)
{
    if (ADB->commandTimeoutMs <= 0) return;
    if (ADB->lastErrorCode != 2013 && ADB->lastErrorCode != 2006 && ADB->lastErrorCode != 2055) return;

    if (!ADB->broken)
    {
        wchar_t LBuf[160];
        swprintf_s(LBuf, L" (no answer within %d ms, or the connection was lost; it is not used again)",
            ADB->commandTimeoutMs);
        ADB->lastError += LBuf;
    }
    ADB->broken = true;
}

void SetErrorFromConn(MySQLDB* ADB, MYSQL* AConn)
{
    ADB->lastErrorCode = static_cast<int>(mysql_errno(AConn));
    ADB->lastError = SafeToWide(mysql_error(AConn));
    ADB->lastSqlState = SafeToWide(mysql_sqlstate(AConn));   /* 5자 SQLSTATE */
    NoteLostConnection(ADB);
}

/* 주의: MYSQL_OPT_READ_TIMEOUT / MYSQL_OPT_WRITE_TIMEOUT 은 접속할 때만 읽힌다(초 단위). 열려 있는 연결은
   전송 계층(pvio)의 값을 직접 바꾼다 — 소켓 읽기·쓰기가 이 값(ms)만큼만 기다린다. 소켓 옵션도 같이 맞춘다
   (소켓이 막는 방식일 때는 그쪽이 듣는다). options 쪽 값은 초 단위라 올림한다. */
void ApplyCommandTimeout(MYSQL* AConn, int ATimeoutMs)
{
    if (!AConn) return;

    unsigned int LSeconds = (ATimeoutMs > 0) ? static_cast<unsigned int>((ATimeoutMs + 999) / 1000) : 0;
    mysql_options(AConn, MYSQL_OPT_READ_TIMEOUT, &LSeconds);
    mysql_options(AConn, MYSQL_OPT_WRITE_TIMEOUT, &LSeconds);

    MARIADB_PVIO* LPvio = AConn->net.pvio;
    if (!LPvio) return;
    LPvio->timeout[PVIO_READ_TIMEOUT] = (ATimeoutMs > 0) ? ATimeoutMs : -1;
    LPvio->timeout[PVIO_WRITE_TIMEOUT] = (ATimeoutMs > 0) ? ATimeoutMs : -1;

    my_socket LSocket = mysql_get_socket(AConn);
    if (LSocket != INVALID_SOCKET)
    {
        DWORD LWait = (ATimeoutMs > 0) ? static_cast<DWORD>(ATimeoutMs) : 0;
        setsockopt(LSocket, SOL_SOCKET, SO_RCVTIMEO, reinterpret_cast<const char*>(&LWait), sizeof(LWait));
        setsockopt(LSocket, SOL_SOCKET, SO_SNDTIMEO, reinterpret_cast<const char*>(&LWait), sizeof(LWait));
    }
}

/* 준비된 statement 실행 에러 — errno/message/SQLSTATE 를 stmt 핸들에서 가져온다. */
void SetErrorFromStmt(MySQLDB* ADB, MYSQL_STMT* AStmt)
{
    /* an error that comes in place of a row, or the loss of the connection among the rows, is told to the connection
       only: the statement has none, and its message would be empty */
    if (mysql_stmt_errno(AStmt) == 0)
    {
        if (mysql_errno(ADB->worker) != 0)
            SetErrorFromConn(ADB, ADB->worker);
        else
            SetError(ADB, LumiMysql_ERROR, "The rows could not be read to the end, and the server gave no reason");
        return;
    }

    ADB->lastErrorCode = static_cast<int>(mysql_stmt_errno(AStmt));
    ADB->lastError = SafeToWide(mysql_stmt_error(AStmt));
    ADB->lastSqlState = SafeToWide(mysql_stmt_sqlstate(AStmt));
    NoteLostConnection(ADB);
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
