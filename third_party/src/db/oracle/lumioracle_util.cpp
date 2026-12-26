/**
 * lumioracle_util.cpp - UTF conversion, JSON helpers, error handling, URI parsing
 *
 * OCI UTF-16 mode: most string I/O is wchar_t* directly.
 * Utf8ToWide/WideToUtf8 are still needed for metadata query SQL literals
 * (written as narrow strings) and URI parsing.
 */
#include "lumioracle.h"
#include "lumioracle_internal.h"
#include <cwchar>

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

    /* database (service_name) ?key=value&key2=value2 */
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

void SetError(OracleDB* ADB, int ACode, const wchar_t* AMsg)
{
    ADB->lastErrorCode = ACode;
    ADB->lastError = AMsg ? AMsg : L"";
}

void SetErrorFromOCI(OracleDB* ADB, OCIError* AErr)
{
    if (!AErr)
    {
        SetError(ADB, LumiOracle_ERROR, L"Unknown OCI error (no error handle)");
        return;
    }

    /* OCI error message in UTF-16 mode is returned as wchar_t */
    wchar_t LBuf[2048];
    memset(LBuf, 0, sizeof(LBuf));
    sb4 LErrCode = 0;

    sword LRC = OCIErrorGet(AErr, 1, nullptr, &LErrCode,
        (OraText*)LBuf, (ub4)sizeof(LBuf), OCI_HTYPE_ERROR);

    if (LRC == OCI_SUCCESS)
    {
        ADB->lastErrorCode = (int)LErrCode;
        ADB->lastError = LBuf;

        /* 제한 시간을 둔 연결이 그 시간을 넘겼거나 서버를 잃었으면 다시 쓰지 않는다.
           ORA-03156: OCI call timed out. 03113·03114·03135: 연결이 끊김. 12170·12608·12609: TNS 시간 초과. */
        if (ADB->commandTimeoutMs > 0 &&
            (LErrCode == 3156 || LErrCode == 3113 || LErrCode == 3114 || LErrCode == 3135 ||
             LErrCode == 12170 || LErrCode == 12608 || LErrCode == 12609))
            ADB->broken = true;

        /* Trim trailing newline */
        while (!ADB->lastError.empty() &&
            (ADB->lastError.back() == L'\n' || ADB->lastError.back() == L'\r'))
            ADB->lastError.pop_back();
    }
    else
    {
        ADB->lastErrorCode = LumiOracle_ERROR;
        ADB->lastError = L"Failed to retrieve OCI error message";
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

/* ---- Values read in pieces ---- */

void LongValue::AppendTo(std::vector<char>& ABytes) const
{
    size_t LTotal = ABytes.size();
    for (size_t i = 0; i < used; i++)
        LTotal += pieces[i].length;
    ABytes.reserve(LTotal);
    for (size_t i = 0; i < used; i++)
        ABytes.insert(ABytes.end(), pieces[i].data.begin(), pieces[i].data.begin() + pieces[i].length);
}

std::wstring LongValue::Text() const
{
    std::wstring LText;
    if (IsNull())
        return LText;
    size_t LTotal = 0;
    for (size_t i = 0; i < used; i++)
        LTotal += pieces[i].length / sizeof(wchar_t);
    LText.reserve(LTotal);
    for (size_t i = 0; i < used; i++)
        LText.append((const wchar_t*)pieces[i].data.data(), pieces[i].length / sizeof(wchar_t));
    return LText;
}

void LimitRowsAhead(OCIStmt* AStmt, OCIError* AErr)
{
    ub4 LBytes = ORA_BYTES_AHEAD;
    OCIAttrSet(AStmt, OCI_HTYPE_STMT, &LBytes, 0, OCI_ATTR_PREFETCH_MEMORY, AErr);
}

/* 주의: 처음부터 많이 읽으면 행이 늦게 만들어지는 조회에서 첫 행이 그만큼 늦고, 왕복 하나에 거는 제한 시간
   (OCI_ATTR_CALL_TIMEOUT)이 행이 계속 오는 문장을 끝낸다. 그래서 한 행부터 시작해, 빨리 온 동안만 늘린다. */
sword FetchRow(OCIStmt* AStmt, OCIError* AErr, RowsAhead& AAhead)
{
    ULONGLONG LStart = GetTickCount64();
    sword LRC = OCIStmtFetch2(AStmt, AErr, 1, OCI_FETCH_NEXT, 0, OCI_DEFAULT);
    ULONGLONG LTook = GetTickCount64() - LStart;
    if (LTook > AAhead.longest)
        AAhead.longest = LTook;

    if (++AAhead.fetched > AAhead.round)
    {
        ub4 LRows = AAhead.rows;
        if (AAhead.longest < 100 && LRows < ORA_ROWS_AHEAD)
            LRows *= 4;
        else if (AAhead.longest > 1000 && LRows > 1)
            LRows /= 4;
        if (LRows != AAhead.rows)
            OCIAttrSet(AStmt, OCI_HTYPE_STMT, &LRows, 0, OCI_ATTR_PREFETCH_ROWS, AErr);
        /* the rows that are here already came with the old number */
        AAhead.round = LRows > AAhead.rows ? LRows : AAhead.rows;
        AAhead.rows = LRows;
        AAhead.longest = 0;
        AAhead.fetched = 0;
    }
    return LRC;
}

/* OCI asks where the next piece goes. */
static sb4 LongPiece(void* AContext, OCIDefine*, ub4, void** ABuffer, ub4** ALength, ub1*, void** AIndicator, ub2** ACode)
{
    auto* LValue = static_cast<LongValue*>(AContext);
    if (LValue->used == LValue->pieces.size())
    {
        LValue->pieces.emplace_back();
        LValue->pieces.back().data.resize(ORA_LONG_PIECE);
    }
    auto& LPiece = LValue->pieces[LValue->used++];
    LPiece.length = ORA_LONG_PIECE;
    *ABuffer = LPiece.data.data();
    *ALength = &LPiece.length;
    *AIndicator = &LValue->indicator;
    *ACode = nullptr;
    return OCI_CONTINUE;
}

sword DefineLong(OCIStmt* AStmt, OCIError* AErr, ub4 APos, bool ABinary, LongValue& AValue, OCIDefine** ADefine)
{
    sword LRC = OCIDefineByPos(AStmt, ADefine, AErr, APos, nullptr, (sb4)0x7FFFFFFF,
        (ub2)(ABinary ? SQLT_BIN : SQLT_CHR), nullptr, nullptr, nullptr, OCI_DYNAMIC_FETCH);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
        return LRC;
    return OCIDefineDynamic(*ADefine, AErr, &AValue, LongPiece);
}
