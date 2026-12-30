/**
 * lumioracle_internal.h - Internal structures and helpers
 *
 * OCI UTF-16 mode: OCIEnvNlsCreate with OCI_UTF16ID.
 * All OCI string operations use wchar_t* with byte lengths.
 */
#ifndef LUMI_ORACLE_INTERNAL_H
#define LUMI_ORACLE_INTERNAL_H

/* Windows headers must come before OCI to avoid BOOLEAN redefinition */
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>

#include <oci.h>
#include <deque>
#include <string>
#include <map>
#include <vector>

/* ---- OCI UTF-16 charset ID ---- */
#ifndef OCI_UTF16ID
  #define OCI_UTF16ID 1000
#endif

/* ---- Column buffer size ---- */
static const int ORA_COL_BUF_SIZE = 32768;    /* wchar_t units per column */
static const int ORA_LOB_PREFETCH = 1048576;   /* 1MB LOB prefetch bytes */
static const int ORA_DBMS_OUTPUT_SIZE = 100000; /* DBMS_OUTPUT buffer lines */
static const ub4 ORA_ROWS_AHEAD = 1024;        /* rows read ahead at most, and the bytes for them */
static const ub4 ORA_BYTES_AHEAD = 2 * 1024 * 1024;
static const int ORA_LONG_PIECE = 65536;       /* bytes of one piece of a LONG (even: whole UTF-16 units) */

/* ---- Internal structures ---- */

struct OracleDB {
    /* OCI environment (shared, UTF-16) */
    OCIEnv*     env = nullptr;

    /* Primary connection (UI thread: metadata) */
    OCIError*   errPrimary = nullptr;
    OCIServer*  srvPrimary = nullptr;
    OCISvcCtx*  svcPrimary = nullptr;
    OCISession* sesPrimary = nullptr;

    /* Worker connection (background: user queries) */
    OCIError*   errWorker = nullptr;
    OCIServer*  srvWorker = nullptr;
    OCISvcCtx*  svcWorker = nullptr;
    OCISession* sesWorker = nullptr;

    /* Dedicated error handle for LumiOracle_Cancel (OCIBreak/OCIReset from UI
       thread must NOT share errWorker, which the worker uses concurrently). */
    OCIError*   errCancel = nullptr;

    /* Connection info */
    std::wstring connectString;  /* host:port/service_name */
    std::wstring user;
    std::wstring moduleName;    /* application_name of the address */
    std::wstring database;       /* service_name */

    /* Shared-state lock: serializes access to lastError/lastErrorCode/
       lastAffectedRows/dbmsOutputBuf across the primary + worker connections. */
    SRWLOCK      stateLock = SRWLOCK_INIT;

    /* Error state (guarded by stateLock) */
    std::wstring lastError;
    int          lastErrorCode = 0;
    /* Stable return buffer for LumiOracle_GetErrorMessage (filled under lock so the
       returned pointer is not invalidated by a concurrent SetError). */
    wchar_t      lastErrorBuf[2048] = {};

    /* Server info */
    std::wstring serverVersion;
    int          majorVersion = 0;

    /* Query state (guarded by stateLock) */
    int64_t      lastAffectedRows = 0;
    bool         autoCommit = true;

    /* DBMS_OUTPUT capture buffer (guarded by stateLock) */
    std::wstring dbmsOutputBuf;

    /* 명령 하나의 답을 기다리는 최대 시간(ms). 0 = 제한 없음. OCI_ATTR_CALL_TIMEOUT 으로 건다(클라이언트 18c 이상).
     * broken: 그 시간을 넘겨(또는 그 제한 아래에서 연결이 끊겨) 다시 쓰지 않을 연결. */
    int          commandTimeoutMs = 0;
    bool         broken = false;

    /* How many times LumiOracle_Cancel was called. OCIBreak ends only a call that is under way; a statement whose rows are
       here already notices by this number. */
    volatile LONG interrupts = 0;
};

/* A value whose length is not known before it is read (LONG, LONG RAW, a CLOB read as text): OCI asks for a
   buffer for each piece (DefineLong). Its address is given to OCI, so it stays where it is. */
struct LongValue {
    struct Piece {
        std::vector<char> data;
        ub4  length = 0;               /* in: the room, out: what was written */
    };
    std::deque<Piece> pieces;          /* a deque: the pieces do not move when one is added */
    size_t       used = 0;             /* the pieces of this row */
    sb2          indicator = 0;

    bool IsNull() const { return indicator == -1; }
    void AppendTo(std::vector<char>& ABytes) const;
    std::wstring Text() const;
};

/* Column define info for a single column.
   NOTE: contains std::vector, so arrays MUST be value-initialized
   (new OraColDef[n]()) — never memset. */
struct OraColDef {
    ub2          ociType = 0;     /* OCI data type (SQLT_*) */
    wchar_t*     buffer = nullptr; /* fetch buffer (wchar_t for text) */
    int          bufSize = 0;     /* buffer size in bytes */
    OCIDefine*   define = nullptr; /* OCIDefine handle */
    sb2          indicator = 0;   /* null indicator */
    ub2          retLen = 0;      /* returned length in bytes */
    ub2          retCode = 0;     /* return code */
    bool         isLob = false;   /* true if CLOB/BLOB/NCLOB */
    bool         isBinary = false; /* true if RAW/LONG RAW (SQLT_BIN/SQLT_LBI) — fetched as raw bytes */
    OCILobLocator* lobLocator = nullptr; /* LOB locator (if isLob) */
    ub1          csForm = SQLCS_IMPLICIT; /* SQLCS_NCHAR for NCLOB, else IMPLICIT */

    bool         isLong = false;  /* LONG / LONG RAW: read in pieces into longValue */
    LongValue    longValue;

    /* The bytes of a BLOB (read whole by the first LumiOracle_ColumnBlob of the row) or a LONG RAW.
       lobBytes: its length, -1 = not asked yet. Once the bytes are here it is their number. */
    std::vector<char> lobCache;
    int          lobBytes = -1;
    bool         lobRead = false; /* true once lobCache holds the value of this row */
};

/* How many rows of a query OCI reads ahead with one call to the server (OCI_ATTR_PREFETCH_ROWS; OCI reads one unless told).
   OCI reads none ahead when a LONG, LOB or opaque column is there: each such row is a call of its own. */
struct RowsAhead {
    ub4          rows = 1;
    ub4          round = 1;       /* after so many fetches a call with this number of rows was among them */
    ub4          fetched = 0;     /* the fetches of this round, and the longest one, ms */
    ULONGLONG    longest = 0;
};

struct OracleStmt {
    OCIStmt*     stmt = nullptr;  /* OCI statement handle */
    OracleDB*    db = nullptr;
    RowsAhead    ahead;
    LONG         interrupts = 0;  /* OracleDB::interrupts when it was executed */

    /* Column metadata */
    int          colCount = 0;
    ub2          stmtType = 0;    /* OCI_STMT_SELECT, OCI_STMT_INSERT, etc. */
    std::wstring* colNames = nullptr;
    std::wstring* colDeclTypes = nullptr;
    std::vector<int> colRounded;  /* digits before the point the column rounds away: 2 of number(5,-2) */
    std::vector<int> colPrecision;           /* digits of a decimal; 0 = not known */

    /* Column defines */
    OraColDef*   defines = nullptr;

    /* Current row text cache (for ColumnText etc.) */
    std::wstring* rowTexts = nullptr;
    bool         rowFetched = false;
    bool         executed = false; /* true once the deferred OCIStmtExecute was attempted */
    bool         execError = false; /* true if the deferred execute failed (cached result) */

    /* Bind parameters */
    int          bindCount = 0;
    struct BindParam {
        int      type = 0;        /* 0=null, 1=int64, 2=double, 3=text, 4=blob, 5=timestamp, 6=number */
        int64_t  intVal = 0;
        double   dblVal = 0.0;
        std::wstring textVal;
        std::vector<char> blobVal;
        /* type 5: a TIMESTAMP descriptor, freed by FreeBindDescriptors */
        OCIDateTime* tsVal = nullptr;
        /* Null indicator storage — MUST live here (not on the stack) because
           OCIBindByPos retains the pointer until OCIStmtExecute. */
        sb2      indicator = 0;
    };
    std::vector<BindParam> binds;

    /* OUT 파라미터 슬롯 — INSERT...RETURNING / PL/SQL OUT 회수용.
       IN 바인드(binds)와 분리: OUT 은 execute 후 읽으며 버퍼를 사전 확보해야 한다. */
    struct OutParam {
        int   pos = 0;                 /* 1-based 바인드 위치 */
        int   type = 0;                /* 1=int64 2=double 3=text */
        std::vector<wchar_t> textBuf;  /* SQLT_STR 지속 버퍼(사전 확보). OCIBindByPos 가 execute 까지 포인터 보유 */
        sb2   indicator = 0;           /* execute 까지 struct 상주 필수(-1=NULL) */
        ub2   retLen = 0;
    };
    std::vector<OutParam> outs;
};

/* ---- Utility functions (lumioracle_util.cpp) ---- */

std::wstring Utf8ToWide(const char* AStr);
std::wstring Utf8ToWide(const char* AStr, int ALen);
std::string  WideToUtf8(const wchar_t* AStr);
std::wstring JsonEscape(const std::wstring& AStr);

void SetError(OracleDB* ADB, int ACode, const wchar_t* AMsg);
void SetErrorFromOCI(OracleDB* ADB, OCIError* AErr);

int CopyToBuffer(const std::wstring& ASrc, wchar_t* ABuf, int ABufLen);

/* Defines a column to be read in pieces into AValue, whatever its length. AValue.used is set to 0 before each fetch. */
sword DefineLong(OCIStmt* AStmt, OCIError* AErr, ub4 APos, bool ABinary, LongValue& AValue, OCIDefine** ADefine);

/* Limits the memory for the rows read ahead. Called before the statement is executed. */
void LimitRowsAhead(OCIStmt* AStmt, OCIError* AErr);

/* OCIStmtFetch2 of the next row, and more rows with the next call to the server when this one was quick. */
sword FetchRow(OCIStmt* AStmt, OCIError* AErr, RowsAhead& AAhead);

/* ---- URI parsing (lumioracle_util.cpp) ---- */

struct URIParams {
    std::string scheme;
    std::string user;
    std::string password;
    std::string host;
    int port;
    std::string database;    /* service_name */
    std::map<std::string, std::string> options;
};

bool ParseURI(const wchar_t* AURI, URIParams& AOut);

/* ---- Metadata functions (lumioracle_meta.cpp) ---- */

std::wstring MetaGetTables(OracleDB* ADB);
std::wstring MetaGetViews(OracleDB* ADB);
std::wstring MetaGetColumns(OracleDB* ADB, const wchar_t* ATable);
std::wstring MetaGetIndexes(OracleDB* ADB, const wchar_t* ATable);
std::wstring MetaGetForeignKeys(OracleDB* ADB, const wchar_t* ATable);
std::wstring MetaGetTriggers(OracleDB* ADB, const wchar_t* ATable);
std::wstring MetaGetSequences(OracleDB* ADB);
std::wstring MetaGetProcedures(OracleDB* ADB);
std::wstring MetaGetFunctions(OracleDB* ADB);
std::wstring MetaGetPackages(OracleDB* ADB);
std::wstring MetaGetMaterializedViews(OracleDB* ADB);
std::wstring MetaGetDBLinks(OracleDB* ADB);
std::wstring MetaGetDBInfo(OracleDB* ADB);
std::wstring MetaGetTableSQL(OracleDB* ADB, const wchar_t* ATable);
std::wstring MetaGetTableInfo(OracleDB* ADB, const wchar_t* ATable);

/* ---- LOB / DBMS_OUTPUT functions (lumioracle_lob.cpp) ---- */

int LobRead(OracleStmt* AStmt, int ACol, void* ABuf, int ABufSize, int* AOutLen);
int ExecBlock(OracleDB* ADB, const wchar_t* ASQL);
int ReadDbmsOutput(OracleDB* ADB, wchar_t* ABuf, int ABufLen);

#endif /* LUMI_ORACLE_INTERNAL_H */
