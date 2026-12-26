/* The amalgamation, and what needs its inside: the key of one connection given to another.

   A connection does not keep its password, only the key made of it, and "PRAGMA rekey" changes that key without
   the wrapper seeing it. So a copy (backup, the metadata connection) takes the key from the connection itself, the
   way ATTACH does when it is given no KEY.

   sqlite3mc_amalgamation.c has one change of ours, marked "LUMI": see third_party/README.md. */

#include "sqlite3mc_amalgamation.c"

int lumi_sqlite3_is_encrypted(sqlite3* db)
{
  Codec* codec = sqlite3mcGetMainCodec(db);
  return codec != NULL && sqlite3mcIsEncrypted(codec);
}

/* pTo reads and writes its main database with the key pFrom has now (with none when pFrom has none).
   The salt is copied too: pTo is a new file, the same file, or one made with the same key and salt. */
int lumi_sqlite3_copy_key(sqlite3* pFrom, sqlite3* pTo)
{
  Codec* codec;
  Codec* codecFrom;
  Btree* pBt;
  int rc;

  if (!lumi_sqlite3_is_encrypted(pFrom))
  {
    return lumi_sqlite3_is_encrypted(pTo) ? sqlite3_key(pTo, "", 0) : SQLITE_OK;
  }

  codec = (Codec*) sqlite3_malloc(sizeof(Codec));
  rc = (codec != NULL) ? sqlite3mcCodecInit(codec) : SQLITE_NOMEM;
  if (rc != SQLITE_OK)
  {
    sqlite3_free(codec);
    return rc;
  }

  sqlite3_mutex_enter(pFrom->mutex);
  codecFrom = sqlite3mcGetMainCodec(pFrom);
  sqlite3mcSetDb(codec, pTo);
  rc = sqlite3mcCodecCopy(codec, codecFrom);
  sqlite3_mutex_leave(pFrom->mutex);
  if (rc != SQLITE_OK)
  {
    sqlite3mcCodecFree(codec);
    return rc;
  }

  sqlite3_mutex_enter(pTo->mutex);
  pBt = pTo->aDb[0].pBt;
  sqlite3mcSetDb(codec, pTo);
  sqlite3mcSetBtree(codec, pBt);
  mcAdjustBtree(pBt, sqlite3mcGetPageSizeWriteCipher(codec), sqlite3mcGetReservedWriteCipher(codec), sqlite3mcGetLegacyWriteCipher(codec));
  sqlite3mcCodecSizeChange(codec, sqlite3mcGetPageSizeWriteCipher(codec), sqlite3mcGetReservedWriteCipher(codec));
  sqlite3mcSetCodec(pTo, "main", sqlite3_db_filename(pTo, "main"), codec);
  sqlite3_mutex_leave(pTo->mutex);
  return SQLITE_OK;
}
