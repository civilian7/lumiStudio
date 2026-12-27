/*
** fts5_icu.c — FTS5 ICU 워드-브레이크 토크나이저
**
** SQLite FTS5 에 "icu" 토크나이저를 등록한다. ICU 의 워드 브레이크 이터레이터
** (ubrk, UBRK_WORD)로 텍스트를 단어 단위로 분리하므로 CJK(공백 없는 중국어/일본어/태국어)
** 와 다국어 혼합 문서에 적합하다. (한국어는 어절 사이 공백이 있어 unicode61 과 유사하나
** 유니코드 표준 워드 경계 + 임베디드 CJK 사전 분할의 이점이 있다.)
**
** 사용:  CREATE VIRTUAL TABLE t USING fts5(x, tokenize = 'icu');
**        CREATE VIRTUAL TABLE t USING fts5(x, tokenize = 'icu ko');   -- 로케일 지정
**
** Windows SDK ICU(icu.dll, U_DISABLE_RENAMING)에 링크한다(icu.lib, 지연 로드).
** DllMain 에서 sqlite3_auto_extension 으로 모든 연결에 자동 등록(lumisqlite.cpp).
*/

#include "sqlite3.h"   /* fts5_api / fts5_tokenizer / Fts5Tokenizer 정의 포함(sqlite3mc) */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <icu.h>
#include <string.h>
#include <stdlib.h>

/* ── 토크나이저 인스턴스(로케일 보관) ── */
typedef struct IcuTokenizer {
  char zLocale[64];   /* "" = 루트 로케일 */
} IcuTokenizer;

static int icuCreate(void *pCtx, const char **azArg, int nArg, Fts5Tokenizer **ppOut){
  (void)pCtx;
  IcuTokenizer *p = (IcuTokenizer*)sqlite3_malloc(sizeof(IcuTokenizer));
  if( p==0 ) return SQLITE_NOMEM;
  memset(p, 0, sizeof(*p));
  if( nArg>0 && azArg[0] ){
    /* 첫 인자를 ICU 로케일로 사용(예: 'icu ko', 'icu ja') */
    size_t n = strlen(azArg[0]);
    if( n >= sizeof(p->zLocale) ) n = sizeof(p->zLocale)-1;
    memcpy(p->zLocale, azArg[0], n);
    p->zLocale[n] = 0;
  }
  *ppOut = (Fts5Tokenizer*)p;
  return SQLITE_OK;
}

static void icuDelete(Fts5Tokenizer *pTok){
  sqlite3_free(pTok);
}

static int icuTokenize(
  Fts5Tokenizer *pTok, void *pCtx, int flags,
  const char *pText, int nText,
  int (*xToken)(void*, int, const char*, int, int, int)
){
  (void)flags;
  IcuTokenizer *p = (IcuTokenizer*)pTok;
  if( nText<=0 ) return SQLITE_OK;

  int rc = SQLITE_OK;
  UErrorCode status = U_ZERO_ERROR;

  /* 1) UTF-8 -> UTF-16. 동시에 UTF-16 인덱스 -> 원본 UTF-8 바이트 오프셋 맵 구성. */
  int32_t cap = nText + 1;               /* UTF-16 코드유닛 <= UTF-8 바이트 수 */
  UChar   *u16 = (UChar*)sqlite3_malloc((int)(cap * sizeof(UChar)));
  int32_t *map = (int32_t*)sqlite3_malloc((int)((cap + 1) * sizeof(int32_t)));
  if( u16==0 || map==0 ){ rc = SQLITE_NOMEM; goto done; }

  int32_t i8 = 0, i16 = 0;
  while( i8 < nText ){
    int32_t prev8 = i8;
    UChar32 c;
    U8_NEXT(pText, i8, nText, c);        /* 다음 코드포인트 디코드, i8 전진 */
    if( c < 0 ) c = 0xFFFD;
    int32_t before = i16;
    U16_APPEND_UNSAFE(u16, i16, c);      /* u16 에 추가(1~2 유닛), i16 전진 */
    for( int32_t k = before; k < i16; k++ ) map[k] = prev8;  /* 모든 유닛 -> 시작 바이트 */
  }
  int32_t u16len = i16;
  map[u16len] = nText;

  /* 2) 워드 브레이크 이터레이터 */
  UBreakIterator *bi = ubrk_open(UBRK_WORD,
      p->zLocale[0] ? p->zLocale : NULL, u16, u16len, &status);
  if( U_FAILURE(status) || bi==0 ){ rc = SQLITE_ERROR; goto done; }

  /* 3) 단어 순회. UBRK_WORD_NONE(공백/구두점)은 건너뜀. */
  UChar  lowBuf[256];
  char   utf8Buf[512];
  int32_t start = ubrk_first(bi);
  for( int32_t end = ubrk_next(bi); end != UBRK_DONE; start = end, end = ubrk_next(bi) ){
    if( ubrk_getRuleStatus(bi) == UBRK_WORD_NONE ) continue;  /* 비단어 토큰 */
    int32_t wlen = end - start;
    if( wlen <= 0 ) continue;

    /* 토큰을 소문자화(UTF-16) — 동적 할당 회피용 스택 버퍼, 넘치면 힙 */
    UChar  *low = lowBuf;
    int32_t lowCap = (int32_t)(sizeof(lowBuf)/sizeof(UChar));
    UErrorCode st2 = U_ZERO_ERROR;
    int32_t lowLen = u_strToLower(low, lowCap, &u16[start], wlen,
        p->zLocale[0] ? p->zLocale : NULL, &st2);
    UChar *lowAlloc = 0;
    if( st2==U_BUFFER_OVERFLOW_ERROR ){
      lowAlloc = (UChar*)sqlite3_malloc((int)((lowLen+1)*sizeof(UChar)));
      if( lowAlloc==0 ){ rc = SQLITE_NOMEM; break; }
      st2 = U_ZERO_ERROR;
      low = lowAlloc; lowCap = lowLen+1;
      lowLen = u_strToLower(low, lowCap, &u16[start], wlen,
          p->zLocale[0] ? p->zLocale : NULL, &st2);
    }
    if( U_FAILURE(st2) ){ low = &u16[start]; lowLen = wlen; }  /* 폴백: 원형 */

    /* UTF-16 -> UTF-8 토큰 바이트 */
    char *u8 = utf8Buf;
    int32_t u8cap = (int32_t)sizeof(utf8Buf);
    UErrorCode st3 = U_ZERO_ERROR;
    int32_t u8len = 0;
    u_strToUTF8(u8, u8cap, &u8len, low, lowLen, &st3);
    char *u8Alloc = 0;
    if( st3==U_BUFFER_OVERFLOW_ERROR ){
      u8Alloc = (char*)sqlite3_malloc(u8len+1);
      if( u8Alloc==0 ){ if(lowAlloc) sqlite3_free(lowAlloc); rc = SQLITE_NOMEM; break; }
      st3 = U_ZERO_ERROR; u8 = u8Alloc; u8cap = u8len+1;
      u_strToUTF8(u8, u8cap, &u8len, low, lowLen, &st3);
    }

    if( U_SUCCESS(st3) && u8len>0 ){
      rc = xToken(pCtx, 0, u8, u8len, map[start], map[end]);
    }
    if( lowAlloc ) sqlite3_free(lowAlloc);
    if( u8Alloc )  sqlite3_free(u8Alloc);
    if( rc != SQLITE_OK ) break;
  }

  ubrk_close(bi);

done:
  if( u16 ) sqlite3_free(u16);
  if( map ) sqlite3_free(map);
  return rc;
}

/* ── fts5_api 핸들 획득(표준 패턴) ── */
static fts5_api *fts5_api_from_db(sqlite3 *db){
  fts5_api *pRet = 0;
  sqlite3_stmt *pStmt = 0;
  if( SQLITE_OK==sqlite3_prepare_v2(db, "SELECT fts5(?1)", -1, &pStmt, 0) ){
    sqlite3_bind_pointer(pStmt, 1, (void*)&pRet, "fts5_api_ptr", 0);
    sqlite3_step(pStmt);
  }
  sqlite3_finalize(pStmt);
  return pRet;
}

/* ── 등록 진입점(sqlite3_auto_extension 으로 모든 연결에 등록) ── */
int sqlite3_fts5icu_init(sqlite3 *db, char **pzErrMsg, const sqlite3_api_routines *pApi){
  (void)pApi;
  /* icu.dll 은 지연 로드다: Windows 10 1809 와 Windows Server 2019 에는 없다(1903 부터). 없으면 등록하지 않아
  ** tokenize='icu' 가 "no such tokenizer: icu" 로 끝난다. 시스템 폴더의 것만 읽고, 그 뒤의 지연 로드는 이 모듈을 만난다. */
  if( LoadLibraryExW(L"icu.dll", NULL, LOAD_LIBRARY_SEARCH_SYSTEM32)==NULL ) return SQLITE_OK;
  static fts5_tokenizer tokenizer = { icuCreate, icuDelete, icuTokenize };
  fts5_api *p = fts5_api_from_db(db);
  if( p==0 ){
    /* FTS5 가 없으면 조용히 무시(다른 자동확장에 영향 없음) */
    return SQLITE_OK;
  }
  return p->xCreateTokenizer(p, "icu", (void*)p, &tokenizer, 0);
}
