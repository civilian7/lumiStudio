/**
 * lumiodbc_util.cpp - UTF conversion, JSON helpers, error handling, URI parsing
 */
#include "lumiodbc.h"            /* LumiOdbc_INFO_BUF_SIZE 등 — lumiodbc.cpp 와 동일 포함 */
#include "lumiodbc_internal.h"
#include <mutex>
#include <condition_variable>
#include <thread>
#include <chrono>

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
        AOut.port = 0;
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

/* ---- Build ODBC connection string from URI params ---- */

/* Whether an ODBC driver of this name is installed (the 64 bit list). */
static bool OdbcDriverInstalled(const wchar_t* AName)
{
    HKEY LKey = nullptr;
    if (RegOpenKeyExW(HKEY_LOCAL_MACHINE, L"SOFTWARE\\ODBC\\ODBCINST.INI\\ODBC Drivers", 0,
            KEY_QUERY_VALUE | KEY_WOW64_64KEY, &LKey) != ERROR_SUCCESS)
        return false;
    LSTATUS LFound = RegQueryValueExW(LKey, AName, nullptr, nullptr, nullptr, nullptr);
    RegCloseKey(LKey);
    return LFound == ERROR_SUCCESS;
}

/* A value as the connection string takes it. One with a ';' in it, a '{' at its start or a blank at either end
   goes inside braces, a '}' in it doubled: bare, the string ended at the ';' and the rest of the value was read
   as the next attributes (a password like "ab;cd" could not log in). Other values stay as they were, for drivers
   that do not read braces. */
static std::wstring OdbcValue(const std::wstring& AValue)
{
    if (AValue.empty())
        return AValue;
    if (AValue.find(L';') == std::wstring::npos && AValue.front() != L'{' &&
        AValue.front() != L' ' && AValue.back() != L' ')
        return AValue;

    std::wstring LQuoted = L"{";
    for (wchar_t LChar : AValue)
    {
        if (LChar == L'}')
            LQuoted += L'}';
        LQuoted += LChar;
    }
    LQuoted += L'}';
    return LQuoted;
}

/* Which of Microsoft's drivers for SQL Server a driver's name is; SQLSERVER_NONE for every other driver. */
static SqlServerDriver SqlServerDriverOf(const std::wstring& AName)
{
    static const wchar_t* const LOdbc = L"ODBC Driver ";
    static const wchar_t* const LEnd = L" for SQL Server";
    static const wchar_t* const LNative = L"SQL Server Native Client";
    if (_wcsicmp(AName.c_str(), L"SQL Server") == 0)
        return SQLSERVER_OLD;
    if (_wcsnicmp(AName.c_str(), LNative, wcslen(LNative)) == 0)
        return SQLSERVER_MODERN;
    if (_wcsnicmp(AName.c_str(), LOdbc, wcslen(LOdbc)) == 0 && AName.size() > wcslen(LOdbc) + wcslen(LEnd) &&
        _wcsicmp(AName.c_str() + AName.size() - wcslen(LEnd), LEnd) == 0)
        return SQLSERVER_MODERN;
    return SQLSERVER_NONE;
}

std::wstring BuildOdbcConnStr(const URIParams& AParams, SqlServerDriver& ADriver)
{
    ADriver = SQLSERVER_NONE;
    std::wstring LCS;
    /* Driver */
    auto LDriverIt = AParams.options.find("driver");
    if (LDriverIt != AParams.options.end())
    {
        auto LDriver = LDriverIt->second;
        /* + -> space */
        for (auto& c : LDriver) { if (c == '+') c = ' '; }
        std::wstring LName = Utf8ToWide(LDriver.c_str());
        LCS = L"Driver={" + LName + L"};";
        ADriver = SqlServerDriverOf(LName);
    }
    else
    {
        /* DSN */
        auto LDsnIt = AParams.options.find("dsn");
        if (LDsnIt != AParams.options.end())
        {
            LCS = L"DSN=" + Utf8ToWide(LDsnIt->second.c_str()) + L";";
        }
        else
        {
            /* No driver named: the newest of Microsoft's that is installed. The old
               "SQL Server" driver (in Windows since 2000) knows nothing after SQL
               Server 2005: date, time and datetime2 columns come as text from it. */
            const wchar_t* LName = L"SQL Server";
            if (OdbcDriverInstalled(L"ODBC Driver 18 for SQL Server"))
                LName = L"ODBC Driver 18 for SQL Server";
            else if (OdbcDriverInstalled(L"ODBC Driver 17 for SQL Server"))
                LName = L"ODBC Driver 17 for SQL Server";
            LCS = std::wstring(L"Driver={") + LName + L"};";
            ADriver = SqlServerDriverOf(LName);
        }
    }

    /* Server=host,port (MSSQL uses comma for port) */
    LCS += L"Server=" + Utf8ToWide(AParams.host.c_str());
    if (AParams.port > 0)
        LCS += L"," + std::to_wstring(AParams.port);
    LCS += L";";

    /* Database */
    if (!AParams.database.empty())
        LCS += L"Database=" + Utf8ToWide(AParams.database.c_str()) + L";";

    /* Authentication */
    if (AParams.options.count("trusted_connection") || AParams.options.count("trusted"))
    {
        LCS += L"Trusted_Connection=yes;";
    }
    else
    {
        if (!AParams.user.empty())
            LCS += L"UID=" + OdbcValue(Utf8ToWide(AParams.user.c_str())) + L";";
        if (!AParams.password.empty())
            LCS += L"PWD=" + OdbcValue(Utf8ToWide(AParams.password.c_str())) + L";";
    }

    /* Encrypt and TrustServerCertificate. SQL Server is encrypted and its certificate checked unless the address says
       otherwise (since 0.5.0), and it is written out for every driver, as their own defaults differ:
         ODBC Driver 18               Encrypt=yes, the certificate checked
         ODBC Driver 17, Native Client  Encrypt=no
         "SQL Server" (in Windows)    Encrypt=no. With Encrypt=yes it checks the certificate too, but it has no
                                      TrustServerCertificate: it calls the attribute invalid (01S00) and goes on
                                      without it (tried 2026-12-28), so it cannot use a self-signed certificate.
       A DSN keeps what its own settings say, and another database's driver may not know the words: neither is given
       anything the address does not have. */
    auto LEncIt = AParams.options.find("encrypt");
    if (LEncIt != AParams.options.end() && !LEncIt->second.empty())
        LCS += L"Encrypt=" + Utf8ToWide(LEncIt->second.c_str()) + L";";
    else if (ADriver != SQLSERVER_NONE)
        LCS += L"Encrypt=yes;";

    auto LTscIt = AParams.options.find("trustservercertificate");
    if (LTscIt != AParams.options.end() && !LTscIt->second.empty())
        LCS += L"TrustServerCertificate=" + Utf8ToWide(LTscIt->second.c_str()) + L";";
    else if (ADriver == SQLSERVER_MODERN)
        LCS += L"TrustServerCertificate=no;";

    /* who this is, for the server's monitor (sys.dm_exec_sessions.program_name). Another database's driver may not know
       the word */
    auto LNameIt = AParams.options.find("application_name");
    if (LNameIt != AParams.options.end() && !LNameIt->second.empty() && ADriver != SQLSERVER_NONE)
        LCS += L"APP=" + OdbcValue(Utf8ToWide(LNameIt->second.c_str())) + L";";

    return LCS;
}

/* What to do about a connection that failed over its encryption, or empty: the driver's own words say what is wrong
   (in the language of Windows), not which option of the address it is. Told by the native error, for that reason. */
std::wstring EncryptionAdvice(const URIParams& AParams, SqlServerDriver ADriver, int ANativeError,
    const std::wstring& AMessage)
{
    bool LCertificate = false;
    bool LOtherName = false;
    switch (static_cast<unsigned int>(ANativeError))
    {
    case 0x80090322u:   /* SEC_E_WRONG_PRINCIPAL */
    case 0x800B010Fu:   /* CERT_E_CN_NO_MATCH */
        LOtherName = true;
        [[fallthrough]];
    case 0x80090325u:   /* SEC_E_UNTRUSTED_ROOT */
    case 0x80090327u:   /* SEC_E_CERT_UNKNOWN */
    case 0x80090328u:   /* SEC_E_CERT_EXPIRED */
    case 0x800B0101u:   /* CERT_E_EXPIRED */
    case 0x800B0109u:   /* CERT_E_UNTRUSTEDROOT */
    case 0x800B010Au:   /* CERT_E_CHAINING */
        LCertificate = true;
        break;
    }

    auto LEncIt = AParams.options.find("encrypt");
    const bool LByDefault = ADriver != SQLSERVER_NONE && (LEncIt == AParams.options.end() || LEncIt->second.empty());
    const std::wstring LDefault = LByDefault ?
        L" (an address without encrypt asks for both since lumiStudio 0.5.0)" : L"";

    /* encrypt=no, and yet encrypted: the server forces it */
    const bool LForced = LEncIt != AParams.options.end() &&
        (_stricmp(LEncIt->second.c_str(), "no") == 0 || _stricmp(LEncIt->second.c_str(), "optional") == 0);
    const std::wstring LWithout = LForced ? L"" : L", or put encrypt=no in it to connect without encryption";

    /* the old driver: 18 for whatever goes wrong in the handshake */
    if (ANativeError == 18 && AMessage.find(L"[DBNETLIB]") != std::wstring::npos)
        return L" - the connection is encrypted and the server's certificate checked" + LDefault + L", and the old ODBC "
            L"driver \"SQL Server\" cannot accept a self-signed one: install Microsoft ODBC Driver 18 for SQL Server and "
            L"add trustservercertificate=yes to the address" + LWithout;

    if (LCertificate)
        return L" - the connection is encrypted and the server's certificate checked" + LDefault + L": " +
            (LOtherName ? L"connect by the name the certificate gives" :
                L"install the authority of the certificate on this computer") +
            L", or add trustservercertificate=yes to the address to encrypt without checking it (for a self-signed "
            L"certificate)" + LWithout;

    /* 20: "The instance of SQL Server ... does not support encryption" */
    if (ANativeError == 20 && ADriver == SQLSERVER_MODERN)
        return L" - encryption is required" + std::wstring(LByDefault ?
            L" (an address without encrypt asks for it since lumiStudio 0.5.0)" : L"") +
            L": turn it on at the server, or put encrypt=no in the address to connect without it";
    return L"";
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

void SetError(OdbcDB* ADB, int ACode, const wchar_t* AMsg)
{
    ADB->lastErrorCode = ACode;
    ADB->lastError = AMsg ? AMsg : L"";
    ADB->lastSqlState.clear();   /* 비-진단 에러는 SQLSTATE 없음 */
}

/* The diagnostic record ARecord (from 1) of a handle. false = there is none. */
static bool ReadRecord(SQLSMALLINT AHandleType, SQLHANDLE AHandle, SQLSMALLINT ARecord, std::wstring& AState,
    SQLINTEGER& ANative, std::wstring& AMessage)
{
    SQLWCHAR LState[6] = {0}, LMessage[1024];
    SQLSMALLINT LLength = 0;
    ANative = 0;
    /* WITH_INFO: the message is longer than the buffer */
    if (!SQL_SUCCEEDED(SQLGetDiagRecW(AHandleType, AHandle, ARecord, LState, &ANative, LMessage, 1024, &LLength)))
        return false;
    if (LLength > 1023) LLength = 1023;
    if (LLength < 0) LLength = 0;
    AState.assign(LState, 5);
    AMessage.assign(LMessage, LLength);
    return true;
}

/* The first record that tells an error of SQL Server, or 0. An error of the server has a number and a severity over 10. A
   record of the driver itself (HYC00 and the like) has the number 0: beside a success it is a remark. */
static SQLSMALLINT ServerErrorRecord(SQLSMALLINT AHandleType, SQLHANDLE AHandle)
{
    constexpr SQLSMALLINT SEVERITY = -1151;   /* SQL_DIAG_SS_SEVERITY of odbcss.h and msodbcsql.h */
    std::wstring LState, LMessage;
    SQLINTEGER LNative = 0;
    for (SQLSMALLINT LRecord = 1; ReadRecord(AHandleType, AHandle, LRecord, LState, LNative, LMessage); ++LRecord)
    {
        std::wstring LClass = LState.substr(0, 2);
        if (LNative == 0 || LClass == L"00" || LClass == L"01" || LClass == L"02" || LClass == L"IM") continue;
        SQLINTEGER LSeverity = 0;
        if (SQL_SUCCEEDED(SQLGetDiagFieldW(AHandleType, AHandle, LRecord, SEVERITY, &LSeverity, SQL_IS_INTEGER, nullptr)) &&
            LSeverity >= 1 && LSeverity <= 10)
            continue;
        return LRecord;
    }
    return 0;
}

/* Whether the driver has found the connection gone. It asks the server nothing. */
static bool ConnectionIsDead(OdbcDB* ADB)
{
    SQLUINTEGER LDead = SQL_CD_FALSE;
    return ADB->isSqlServer &&
        SQL_SUCCEEDED(SQLGetConnectAttrW(ADB->hDbc, SQL_ATTR_CONNECTION_DEAD, &LDead, SQL_IS_UINTEGER, nullptr)) &&
        LDead == SQL_CD_TRUE;
}

SQLRETURN Settle(OdbcDB* ADB, SQLHSTMT AStmt, SQLRETURN ARC)
{
    /* the driver "SQL Server" gives SQL_NO_DATA for the end of the connection too: the rows that have come are not all */
    if (ARC == SQL_NO_DATA && ConnectionIsDead(ADB))
        return SQL_ERROR;
    if (ARC == SQL_SUCCESS_WITH_INFO && ADB->isSqlServer && ServerErrorRecord(SQL_HANDLE_STMT, AStmt) > 0)
        return SQL_ERROR;
    return ARC;
}

void SetOdbcError(OdbcDB* ADB, SQLSMALLINT AHandleType, SQLHANDLE AHandle)
{
    std::wstring LState, LMessage;
    SQLINTEGER LNative = 0;
    bool LFound = ReadRecord(AHandleType, AHandle, 1, LState, LNative, LMessage);
    /* what was told before the error (PRINT) is not the reason */
    if (LFound && ADB->isSqlServer && LState.compare(0, 2, L"01") == 0)
    {
        SQLSMALLINT LRecord = ServerErrorRecord(AHandleType, AHandle);
        if (LRecord > 0)
            ReadRecord(AHandleType, AHandle, LRecord, LState, LNative, LMessage);
    }

    /* no reason is given when the rows end with the connection */
    if ((!LFound || LState.compare(0, 2, L"01") == 0) && ConnectionIsDead(ADB))
    {
        LFound = true;
        LNative = 0;
        LState = L"08S01";
        LMessage = L"The connection to the server was lost before all the rows had come";
    }

    if (LFound)
    {
        ADB->lastErrorCode = (int)LNative;
        ADB->lastError = LMessage;
        ADB->lastSqlState = LState;   /* SQLSTATE 5자 */

        /* 제한 시간을 둔 연결이 그 시간을 넘겼거나(HYT00·HYT01) 끊겼으면(08S01) 다시 쓰지 않는다. */
        if (ADB->commandTimeoutMs > 0 &&
            (ADB->lastSqlState == L"HYT00" || ADB->lastSqlState == L"HYT01" || ADB->lastSqlState == L"08S01"))
            ADB->broken = true;
    }
    else
    {
        ADB->lastErrorCode = -1;
        ADB->lastError = L"Unknown ODBC error";
        ADB->lastSqlState.clear();
    }
}

void CollectInfoMessages(OdbcDB* ADB, SQLSMALLINT AHandleType, SQLHANDLE AHandle)
{
    if (!ADB || !AHandle) return;

    std::wstring LState, LMessage;
    SQLINTEGER LNative = 0;

    /* 모든 진단 레코드 순회 — SQLSTATE class '01' (warning) 만 채집.
       SQL Server PRINT / RAISERROR(severity ≤ 10) 도 '01000' 으로 도착. */
    for (SQLSMALLINT LRec = 1; LRec <= 32 && ReadRecord(AHandleType, AHandle, LRec, LState, LNative, LMessage); ++LRec)
    {
        if (LState.compare(0, 2, L"01") != 0)
            continue;

        std::wstring LLine = LState + L"\t" +
            std::to_wstring((int)LNative) + L"\t" + LMessage;
        ADB->infoMessages.push_back(LLine);
        if (ADB->infoMessages.size() > LumiOdbc_INFO_BUF_SIZE)
            ADB->infoMessages.erase(ADB->infoMessages.begin(),
                ADB->infoMessages.begin() +
                (ADB->infoMessages.size() - LumiOdbc_INFO_BUF_SIZE));
    }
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

/* ---- Command timeout ---- */

SQLRETURN AllocStmt(OdbcDB* ADB, SQLHSTMT* AOutStmt)
{
    SQLRETURN LRC = SQLAllocHandle(SQL_HANDLE_STMT, ADB->hDbc, AOutStmt);
    if ((LRC == SQL_SUCCESS || LRC == SQL_SUCCESS_WITH_INFO) && ADB->commandTimeoutMs > 0)
    {
        /* 초 단위라 올림한다. 지원하지 않는 드라이버는 오류를 돌려주지만 문은 그대로 쓴다(둘째 줄이 지킨다). */
        SQLULEN LSeconds = static_cast<SQLULEN>((ADB->commandTimeoutMs + 999) / 1000);
        SQLSetStmtAttrW(*AOutStmt, SQL_ATTR_QUERY_TIMEOUT, reinterpret_cast<SQLPOINTER>(LSeconds), 0);
    }
    return LRC;
}

void DisconnectHandles(OdbcDB* ADB)
{
    if (ADB->hDbc != SQL_NULL_HDBC)
    {
        SQLDisconnect(ADB->hDbc);
        SQLFreeHandle(SQL_HANDLE_DBC, ADB->hDbc);
        ADB->hDbc = SQL_NULL_HDBC;
    }
    if (ADB->hEnv != SQL_NULL_HENV)
    {
        SQLFreeHandle(SQL_HANDLE_ENV, ADB->hEnv);
        ADB->hEnv = SQL_NULL_HENV;
    }
}

/* 연결마다 하나인 일꾼 스레드. 서버에 가는 호출을 여기서 돌리고, 부른 쪽은 시간을 정해 기다린다.
   기다리다 그만두면(버림) 이 객체와 연결은 해제하지 않는다 — 일꾼이 아직 쓰고 있다. */
struct CallGuard {
    std::mutex                lock;
    std::condition_variable   jobReady;
    std::condition_variable   jobDone;
    std::function<int64_t()>  job;
    bool                      hasJob = false;
    bool                      done = false;
    bool                      quit = false;
    bool                      abandoned = false;
    int64_t                   result = 0;
    OdbcDB*                   owner = nullptr;
    std::thread               worker;

    void Loop()
    {
        std::unique_lock<std::mutex> LLock(lock);
        for (;;)
        {
            jobReady.wait(LLock, [this]() { return hasJob || quit; });
            if (quit) return;

            hasJob = false;
            std::function<int64_t()> LJob = std::move(job);
            LLock.unlock();

            int64_t LResult = LumiOdbc_ERROR;
            try { LResult = LJob(); }
            catch (...) { }
            LJob = nullptr;

            LLock.lock();
            if (abandoned)
            {
                /* 부른 쪽은 이미 떠났다. 늦게라도 돌아왔으니 연결을 끊고 끝낸다(구조체는 남긴다 —
                   부른 쪽이 아직 그 포인터를 들고 broken 여부를 묻는다). */
                LLock.unlock();
                DisconnectHandles(owner);
                return;
            }
            result = LResult;
            done = true;
            jobDone.notify_all();
        }
    }

    /* false = 시간 안에 끝나지 않아 버렸다. */
    bool Run(std::function<int64_t()> AJob, int AWaitMs, int64_t& AResult)
    {
        std::unique_lock<std::mutex> LLock(lock);
        if (!worker.joinable())
            worker = std::thread([this]() { Loop(); });

        job = std::move(AJob);
        hasJob = true;
        done = false;
        jobReady.notify_all();

        if (!jobDone.wait_for(LLock, std::chrono::milliseconds(AWaitMs), [this]() { return done; }))
        {
            abandoned = true;
            worker.detach();
            return false;
        }
        AResult = result;
        return true;
    }
};

void FreeCallGuard(OdbcDB* ADB)
{
    CallGuard* LGuard = ADB->guard;
    if (!LGuard) return;
    ADB->guard = nullptr;

    {
        std::lock_guard<std::mutex> LLock(LGuard->lock);
        LGuard->quit = true;
        LGuard->jobReady.notify_all();
    }
    if (LGuard->worker.joinable())
        LGuard->worker.join();
    delete LGuard;
}

bool RunGuarded(OdbcDB* ADB, std::function<int64_t()> AJob, int64_t& AResult, int AMaxWaitMs)
{
    if (ADB->broken)
    {
        /* 주의: 버려진 연결의 lastError 는 일꾼 스레드가 쓸 수 있다 — 건드리지 않는다(brokenError 가 답이다). */
        if (!ADB->abandoned)
            SetError(ADB, LumiOdbc_ERROR, L"The connection is broken (a command got no answer); it is not used again");
        return false;
    }

    if (ADB->commandTimeoutMs <= 0 && AMaxWaitMs <= 0)
    {
        AResult = AJob();
        return true;
    }

    /* 드라이버의 제한(초, 올림)이 먼저 듣도록 2초를 더 기다린다. */
    int LWaitMs = (ADB->commandTimeoutMs > 0) ? ((ADB->commandTimeoutMs + 999) / 1000) * 1000 + 2000 : AMaxWaitMs;
    if (AMaxWaitMs > 0 && LWaitMs > AMaxWaitMs)
        LWaitMs = AMaxWaitMs;

    if (!ADB->guard)
    {
        ADB->guard = new CallGuard();
        ADB->guard->owner = ADB;
    }
    if (ADB->guard->Run(std::move(AJob), LWaitMs, AResult))
        return true;

    wchar_t LBuf[160];
    swprintf_s(LBuf, L"The server did not answer within %d ms; the connection is not used again", LWaitMs);
    ADB->brokenError = LBuf;
    ADB->abandoned = true;
    ADB->broken = true;
    return false;
}
