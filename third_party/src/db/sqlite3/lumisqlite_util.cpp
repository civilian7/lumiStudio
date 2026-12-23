/**
 * lumisqlite — Utility functions (UTF conversion, JSON helpers, error handling)
 */

#include "lumisqlite_internal.h"
#include <windows.h>

/* ── UTF conversion ── */

std::wstring Utf8ToWide(const char* AUtf8)
{
    if (!AUtf8 || !AUtf8[0])
        return {};

    int LLen = MultiByteToWideChar(CP_UTF8, 0, AUtf8, -1, nullptr, 0);
    if (LLen <= 0)
        return {};

    std::wstring LResult(LLen - 1, L'\0');
    MultiByteToWideChar(CP_UTF8, 0, AUtf8, -1, &LResult[0], LLen);
    return LResult;
}

std::string WideToUtf8(const wchar_t* AWide)
{
    if (!AWide || !AWide[0])
        return {};

    int LLen = WideCharToMultiByte(CP_UTF8, 0, AWide, -1, nullptr, 0, nullptr, nullptr);
    if (LLen <= 0)
        return {};

    std::string LResult(LLen - 1, '\0');
    WideCharToMultiByte(CP_UTF8, 0, AWide, -1, &LResult[0], LLen, nullptr, nullptr);
    return LResult;
}

/* ── Buffer copy ── */

int CopyToBuffer(const std::wstring& ASrc, wchar_t* ABuf, int ABufLen)
{
    int LLen = static_cast<int>(ASrc.size());

    if (ABuf && ABufLen > 0)
    {
        int LCopy = (LLen < ABufLen - 1) ? LLen : (ABufLen - 1);
        wmemcpy(ABuf, ASrc.c_str(), LCopy);
        ABuf[LCopy] = L'\0';
    }

    return LLen;
}

/* ── Error handling ── */

void SetError(SQLiteDB* ADB, int ACode, const char* AMsg)
{
    if (!ADB) return;
    std::wstring LMsg = AMsg ? Utf8ToWide(AMsg) : L"";
    std::lock_guard<std::mutex> LLock(ADB->errMutex);
    ADB->lastErrorCode = ACode;
    ADB->lastError = std::move(LMsg);
}

void SetError(SQLiteDB* ADB, int ACode, const wchar_t* AMsg)
{
    if (!ADB) return;
    std::lock_guard<std::mutex> LLock(ADB->errMutex);
    ADB->lastErrorCode = ACode;
    ADB->lastError = AMsg ? AMsg : L"";
}

void SetErrorFromDB(SQLiteDB* ADB, sqlite3* AConn)
{
    if (!ADB || !AConn) return;
    // sqlite3_errcode/errmsg 는 락 밖에서 조회(연결 상태 접근) 후 락 하에 저장
    int LCode = sqlite3_errcode(AConn);
    std::wstring LMsg = Utf8ToWide(sqlite3_errmsg(AConn));
    std::lock_guard<std::mutex> LLock(ADB->errMutex);
    ADB->lastErrorCode = LCode;
    ADB->lastError = std::move(LMsg);
}

void ClearError(SQLiteDB* ADB)
{
    if (!ADB) return;
    std::lock_guard<std::mutex> LLock(ADB->errMutex);
    ADB->lastErrorCode = LumiSqlite_OK;
    ADB->lastError.clear();
}

const wchar_t* CopyErrorMessage(SQLiteDB* ADB)
{
    // 스레드-로컬 버퍼라 호출 스레드가 다음 호출 전까지 소유 → 반환 포인터 안정.
    static thread_local std::wstring LBuf;
    if (!ADB)
        return L"";

    std::lock_guard<std::mutex> LLock(ADB->errMutex);
    LBuf = ADB->lastError;
    return LBuf.c_str();
}

int GetErrorCodeSafe(SQLiteDB* ADB)
{
    if (!ADB) return LumiSqlite_MISUSE;
    std::lock_guard<std::mutex> LLock(ADB->errMutex);
    return ADB->lastErrorCode;
}

/* ── JSON helpers ── */

std::wstring JsonEscape(const std::wstring& AStr)
{
    std::wstring LResult;
    LResult.reserve(AStr.size() + 8);

    for (wchar_t C : AStr)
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
                swprintf_s(LBuf, L"\\u%04x", static_cast<unsigned>(C));
                LResult += LBuf;
            }
            else
            {
                LResult += C;
            }
            break;
        }
    }

    return LResult;
}
