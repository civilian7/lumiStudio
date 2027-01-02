/* The little of the Windows API that the drivers (lumisqlite, lumipgsql) use, on Linux. build.sh puts this file in front
   of each of their C++ sources, so their code stays one.

   wchar_t is the 16 bits of UTF-16 that the Pascal side sends (-fshort-wchar), while the C library's own is 32. So
   nothing here gives a wide text to the C library: std::wstring is compiled into the driver itself and not taken from
   libstdc++ (which _GLIBCXX_ASSERTIONS brings about), over the functions of wide.c, and those are not visible outside
   (build.sh's version script, which also looks that nothing wide is taken from there). */
#ifndef LUMI_LINUX_WINDOWS_H
#define LUMI_LINUX_WINDOWS_H

#include <cerrno>
#include <cstdarg>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <dirent.h>
#include <fcntl.h>
#include <locale.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

static_assert(sizeof(wchar_t) == 2, "compile with -fshort-wchar (build.sh)");

#define __declspec(x) __attribute__((visibility("default")))
#define __stdcall
#define APIENTRY
#define TRUE 1
#define FALSE 0

typedef int BOOL;
typedef unsigned int DWORD;
typedef unsigned long long ULONGLONG;
typedef void* LPVOID;
typedef void* HMODULE;
typedef intptr_t HANDLE;

#define DLL_PROCESS_ATTACH 1
#define DLL_PROCESS_DETACH 0

/* std::to_wstring: libstdc++ before 14 writes the digits with the C library's vswprintf, which takes 32 bits for one */
namespace std
{
template <class TNumber> inline wstring lumi_to_wstring(TNumber AValue)
{
    string LText = to_string(AValue);
    return wstring(LText.begin(), LText.end());
}
}
#define to_wstring lumi_to_wstring

/* ---- UTF-8 and UTF-16 ---- */

#define CP_ACP 0
#define CP_UTF8 65001
#define MB_ERR_INVALID_CHARS 8
#define _TRUNCATE ((size_t)-1)

/* both code pages are UTF-8 here. A byte that is none becomes U+FFFD, or with MB_ERR_INVALID_CHARS the answer is 0 */
inline int MultiByteToWideChar(int, DWORD AFlags, const char* AText, int ALength, wchar_t* AResult, int ASize)
{
    size_t LLength = ALength < 0 ? strlen(AText) + 1 : (size_t)ALength;
    const unsigned char* LBytes = (const unsigned char*)AText;
    int LCount = 0;
    auto LPut = [&](unsigned AUnit) {
        if (AResult && LCount < ASize) AResult[LCount] = (wchar_t)AUnit;
        LCount++;
    };
    for (size_t i = 0; i < LLength; )
    {
        unsigned LCode = LBytes[i++];
        if (LCode >= 0x80)
        {
            int LMore = LCode >= 0xF0 && LCode < 0xF5 ? 3 : LCode >= 0xE0 && LCode < 0xF0 ? 2 : LCode >= 0xC2 && LCode < 0xE0 ? 1 : 0;
            unsigned LValue = LMore == 3 ? LCode & 7 : LMore == 2 ? LCode & 15 : LCode & 31;
            int LTaken = 0;
            while (LTaken < LMore && i < LLength && (LBytes[i] & 0xC0) == 0x80)
            {
                /* the second byte says whether it is too long a form, a surrogate or above U+10FFFF */
                if (LTaken == 0 && ((LCode == 0xE0 && LBytes[i] < 0xA0) || (LCode == 0xED && LBytes[i] >= 0xA0) ||
                    (LCode == 0xF0 && LBytes[i] < 0x90) || (LCode == 0xF4 && LBytes[i] >= 0x90)))
                    break;
                LValue = (LValue << 6) | (LBytes[i++] & 0x3F);
                LTaken++;
            }
            if (LMore == 0 || LTaken < LMore)
            {
                if (AFlags & MB_ERR_INVALID_CHARS) return 0;
                LValue = 0xFFFD;
            }
            LCode = LValue;
        }
        if (LCode >= 0x10000)
        {
            LPut(0xD800 + ((LCode - 0x10000) >> 10));
            LPut(0xDC00 + ((LCode - 0x10000) & 0x3FF));
        }
        else
            LPut(LCode);
    }
    return AResult && LCount > ASize ? 0 : LCount;
}

inline int WideCharToMultiByte(int, DWORD, const wchar_t* AText, int ALength, char* AResult, int ASize, const char*, BOOL*)
{
    size_t LLength = ALength < 0 ? std::char_traits<wchar_t>::length(AText) + 1 : (size_t)ALength;
    int LCount = 0;
    auto LPut = [&](unsigned AByte) {
        if (AResult && LCount < ASize) AResult[LCount] = (char)AByte;
        LCount++;
    };
    for (size_t i = 0; i < LLength; i++)
    {
        unsigned LCode = (unsigned short)AText[i];
        if (LCode >= 0xD800 && LCode < 0xDC00 && i + 1 < LLength &&
            (unsigned short)AText[i + 1] >= 0xDC00 && (unsigned short)AText[i + 1] < 0xE000)
            LCode = 0x10000 + ((LCode - 0xD800) << 10) + ((unsigned short)AText[++i] - 0xDC00);
        else if (LCode >= 0xD800 && LCode < 0xE000)
            LCode = 0xFFFD;
        if (LCode < 0x80)
            LPut(LCode);
        else if (LCode < 0x800)
        {
            LPut(0xC0 | (LCode >> 6));
            LPut(0x80 | (LCode & 0x3F));
        }
        else if (LCode < 0x10000)
        {
            LPut(0xE0 | (LCode >> 12));
            LPut(0x80 | ((LCode >> 6) & 0x3F));
            LPut(0x80 | (LCode & 0x3F));
        }
        else
        {
            LPut(0xF0 | (LCode >> 18));
            LPut(0x80 | ((LCode >> 12) & 0x3F));
            LPut(0x80 | ((LCode >> 6) & 0x3F));
            LPut(0x80 | (LCode & 0x3F));
        }
    }
    return AResult && LCount > ASize ? 0 : LCount;
}

inline std::string LumiNarrow(const wchar_t* AText)
{
    int LSize = WideCharToMultiByte(CP_UTF8, 0, AText, -1, nullptr, 0, nullptr, nullptr);
    std::string LResult(LSize, '\0');
    WideCharToMultiByte(CP_UTF8, 0, AText, -1, &LResult[0], LSize, nullptr, nullptr);
    LResult.resize(LSize - 1);
    return LResult;
}

/* ---- numbers as text: with a point, whatever the language the program has set ---- */

inline locale_t LumiPlainLocale()
{
    static locale_t LLocale = newlocale(LC_ALL_MASK, "C", (locale_t)0);
    return LLocale;
}

__attribute__((format(printf, 3, 4)))
inline int LumiPrint(char* AResult, size_t ASize, const char* AFormat, ...)
{
    va_list LArgs;
    va_start(LArgs, AFormat);
    locale_t LOld = uselocale(LumiPlainLocale());
    int LCount = vsnprintf(AResult, ASize, AFormat, LArgs);
    uselocale(LOld);
    va_end(LArgs);
    return LCount;
}
#define snprintf LumiPrint

/* numbers only: %d, %u, %x */
template <size_t N, typename... TArgs>
inline int swprintf_s(wchar_t (&AResult)[N], const wchar_t* AFormat, TArgs... AArgs)
{
    char LText[N];
    int LCount = ::snprintf(LText, N, LumiNarrow(AFormat).c_str(), AArgs...);
    MultiByteToWideChar(CP_UTF8, 0, LText, -1, AResult, (int)N);
    return LCount;
}

inline long long _wtoi64(const wchar_t* AText) { return strtoll(LumiNarrow(AText).c_str(), nullptr, 10); }
inline long long _atoi64(const char* AText) { return strtoll(AText, nullptr, 10); }
inline double _wtof(const wchar_t* AText) { return strtod_l(LumiNarrow(AText).c_str(), nullptr, LumiPlainLocale()); }
inline int _i64toa_s(long long AValue, char* AResult, size_t ASize, int) { return LumiPrint(AResult, ASize, "%lld", AValue) < 0; }

/* ACount is _TRUNCATE: as much as fits */
inline int wcsncpy_s(wchar_t* AResult, size_t ASize, const wchar_t* AText, size_t)
{
    size_t i = 0;
    for (; i + 1 < ASize && AText[i]; i++) AResult[i] = AText[i];
    if (ASize > 0) AResult[i] = 0;
    return 0;
}

/* ---- letters ---- */

#include <strings.h>
#include <wctype.h>
inline int _stricmp(const char* AOne, const char* AOther) { return strcasecmp(AOne, AOther); }
/* a letter by itself is a number and goes to the C library as it is; the keywords these are for are ASCII */
inline int LumiIsWordLetter(unsigned ALetter)
{
    static locale_t LLocale = newlocale(LC_CTYPE_MASK, "C.UTF-8", (locale_t)0);
    return LLocale ? iswalnum_l(ALetter, LLocale) : ALetter > 127 || isalnum((int)ALetter);
}
#define iswalnum(c) LumiIsWordLetter((unsigned short)(c))
inline wchar_t LumiUpper(wchar_t ALetter) { return ALetter >= L'a' && ALetter <= L'z' ? (wchar_t)(ALetter - 32) : ALetter; }
#define towupper(c) LumiUpper(c)

/* ---- time ---- */

inline ULONGLONG GetTickCount64()
{
    timespec LTime;
    clock_gettime(CLOCK_MONOTONIC, &LTime);
    return (ULONGLONG)LTime.tv_sec * 1000 + LTime.tv_nsec / 1000000;
}
inline void Sleep(DWORD AMs) { usleep(AMs * 1000); }
inline DWORD GetCurrentProcessId() { return (DWORD)getpid(); }

/* ---- files ---- */

#define GENERIC_READ 0
#define FILE_SHARE_READ 0
#define FILE_SHARE_WRITE 0
#define FILE_SHARE_DELETE 0
#define OPEN_EXISTING 0
#define FILE_ATTRIBUTE_NORMAL 0
#define INVALID_HANDLE_VALUE ((HANDLE)-1)
#define ERROR_FILE_NOT_FOUND ENOENT
#define ERROR_PATH_NOT_FOUND ENOTDIR
#define MOVEFILE_REPLACE_EXISTING 1
#define MOVEFILE_WRITE_THROUGH 2

inline DWORD GetLastError() { return (DWORD)errno; }

#define LUMI_BORROWED 0x40000000

/* A file to be read from its start. Closing any descriptor of a file ends every lock this process has on it, SQLite's
   too: a file that is open already is read through the descriptor that is there, and that one stays open. */
inline HANDLE CreateFileW(const wchar_t* APath, DWORD, DWORD, void*, DWORD, DWORD, void*)
{
    std::string LPath = LumiNarrow(APath);
    struct stat LWanted, LThere;
    if (stat(LPath.c_str(), &LWanted) != 0) return INVALID_HANDLE_VALUE;
    if (DIR* LFolder = opendir("/proc/self/fd"))
    {
        HANDLE LFound = INVALID_HANDLE_VALUE;
        while (dirent* LEntry = readdir(LFolder))
        {
            int LFile = LEntry->d_name[0] >= '0' && LEntry->d_name[0] <= '9' ? atoi(LEntry->d_name) : -1;
            if (LFile >= 0 && fstat(LFile, &LThere) == 0 && LThere.st_dev == LWanted.st_dev && LThere.st_ino == LWanted.st_ino &&
                (fcntl(LFile, F_GETFL) & O_ACCMODE) != O_WRONLY)
            {
                LFound = LFile | LUMI_BORROWED;
                break;
            }
        }
        closedir(LFolder);
        if (LFound != INVALID_HANDLE_VALUE) return LFound;
    }
    return open(LPath.c_str(), O_RDONLY | O_CLOEXEC);
}
/* from the start: each is read once */
inline BOOL ReadFile(HANDLE AFile, void* AResult, DWORD ASize, DWORD* ARead, void*)
{
    ssize_t LCount = pread((int)(AFile & ~(HANDLE)LUMI_BORROWED), AResult, ASize, 0);
    *ARead = LCount < 0 ? 0 : (DWORD)LCount;
    return LCount >= 0;
}
inline void CloseHandle(HANDLE AFile)
{
    if (!(AFile & LUMI_BORROWED)) close((int)AFile);
}
inline BOOL DeleteFileW(const wchar_t* APath) { return unlink(LumiNarrow(APath).c_str()) == 0; }

/* the file's bytes and then its name on the disk (MOVEFILE_WRITE_THROUGH) */
inline BOOL MoveFileExW(const wchar_t* AFrom, const wchar_t* ATo, DWORD)
{
    std::string LFrom = LumiNarrow(AFrom), LTo = LumiNarrow(ATo);
    int LFile = open(LFrom.c_str(), O_RDONLY | O_CLOEXEC);
    if (LFile < 0) return FALSE;
    int LSynced = fsync(LFile);
    int LError = errno;
    close(LFile);
    errno = LError;
    if (LSynced != 0 || rename(LFrom.c_str(), LTo.c_str()) != 0) return FALSE;
    size_t LSlash = LTo.rfind('/');
    std::string LFolder = LSlash == std::string::npos ? "." : LTo.substr(0, LSlash + 1);
    LFile = open(LFolder.c_str(), O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (LFile >= 0)
    {
        fsync(LFile);
        close(LFile);
    }
    return TRUE;
}

#endif
