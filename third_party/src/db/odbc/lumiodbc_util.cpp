/**
 * lumiodbc_util.cpp - UTF conversion, JSON helpers, error handling, URI parsing
 */
#include "lumiodbc.h"            /* LumiOdbc_INFO_BUF_SIZE 등 — lumiodbc.cpp 와 동일 포함 */
#include "lumiodbc_internal.h"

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
                AOut.options[LPair.substr(0, LEqPos)] = UrlDecode(LPair.substr(LEqPos + 1));
            else
                AOut.options[LPair] = "1";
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

std::wstring BuildOdbcConnStr(const URIParams& AParams)
{
    std::wstring LCS;
    /* true when no driver was named and Microsoft's ODBC Driver 18 was picked */
    bool LPicked18 = false;

    /* Driver */
    auto LDriverIt = AParams.options.find("driver");
    if (LDriverIt != AParams.options.end())
    {
        auto LDriver = LDriverIt->second;
        /* + -> space */
        for (auto& c : LDriver) { if (c == '+') c = ' '; }
        LCS = L"Driver={" + Utf8ToWide(LDriver.c_str()) + L"};";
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
            if (OdbcDriverInstalled(L"ODBC Driver 18 for SQL Server"))
            {
                LCS = L"Driver={ODBC Driver 18 for SQL Server};";
                LPicked18 = true;
            }
            else if (OdbcDriverInstalled(L"ODBC Driver 17 for SQL Server"))
                LCS = L"Driver={ODBC Driver 17 for SQL Server};";
            else
                LCS = L"Driver={SQL Server};";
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
            LCS += L"UID=" + Utf8ToWide(AParams.user.c_str()) + L";";
        if (!AParams.password.empty())
            LCS += L"PWD=" + Utf8ToWide(AParams.password.c_str()) + L";";
    }

    /* Encrypt */
    auto LEncIt = AParams.options.find("encrypt");
    if (LEncIt != AParams.options.end())
        LCS += L"Encrypt=" + Utf8ToWide(LEncIt->second.c_str()) + L";";
    else if (LPicked18 && !AParams.options.count("trustservercertificate"))
    {
        /* Driver 18 encrypts unless told otherwise, and refuses a server whose
           certificate it cannot check. A connection that names neither a driver
           nor encrypt= worked unencrypted until now: it stays so. Give encrypt=yes
           (and trustservercertificate=yes for a self-signed one) to encrypt. */
        LCS += L"Encrypt=no;";
    }

    /* TrustServerCertificate */
    auto LTscIt = AParams.options.find("trustservercertificate");
    if (LTscIt != AParams.options.end())
        LCS += L"TrustServerCertificate=" + Utf8ToWide(LTscIt->second.c_str()) + L";";

    return LCS;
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

void SetOdbcError(OdbcDB* ADB, SQLSMALLINT AHandleType, SQLHANDLE AHandle)
{
    SQLWCHAR LSqlState[6], LMsg[1024];
    SQLINTEGER LNativeErr;
    SQLSMALLINT LMsgLen;

    if (SQLGetDiagRecW(AHandleType, AHandle, 1, LSqlState, &LNativeErr,
        LMsg, 1024, &LMsgLen) == SQL_SUCCESS)
    {
        ADB->lastErrorCode = (int)LNativeErr;
        ADB->lastError = std::wstring(LMsg, LMsgLen);
        ADB->lastSqlState = std::wstring(LSqlState, 5);   /* SQLSTATE 5자 */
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

    SQLWCHAR LSqlState[6], LMsg[1024];
    SQLINTEGER LNativeErr;
    SQLSMALLINT LMsgLen;

    /* 모든 진단 레코드 순회 — SQLSTATE class '01' (warning) 만 채집.
       SQL Server PRINT / RAISERROR(severity ≤ 10) 도 '01000' 으로 도착. */
    for (SQLSMALLINT LRec = 1; LRec <= 32; ++LRec)
    {
        if (SQLGetDiagRecW(AHandleType, AHandle, LRec, LSqlState, &LNativeErr,
            LMsg, 1024, &LMsgLen) != SQL_SUCCESS)
            break;

        std::wstring LState(LSqlState, 5);
        if (LState.size() < 2 || LState.substr(0, 2) != L"01")
            continue;

        std::wstring LLine = LState + L"\t" +
            std::to_wstring((int)LNativeErr) + L"\t" +
            std::wstring(LMsg, LMsgLen);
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
