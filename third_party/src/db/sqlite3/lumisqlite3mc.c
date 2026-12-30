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

/* Does the key of db open one page of its file at least, by the page's own check value? The check is made whatever
   "hmac_check" says, so this tells a wrong key from a damaged file. 1, 0, or -1: it cannot be told (no key, a cipher
   without check values, or a file that cannot be read). */
int lumi_sqlite3_key_fits(sqlite3* db)
{
  Codec* codec;
  sqlite3_file* pFile = NULL;
  sqlite3_file* pReal;
  sqlite3_int64 fileSize = 0;
  unsigned char start[24];
  unsigned char* page;
  int sizes[2];
  int reserved;
  int result = 0;
  int i;

  sqlite3_mutex_enter(db->mutex);
  codec = sqlite3mcGetMainCodec(db);
  if (codec == NULL || !sqlite3mcIsEncrypted(codec)
      || sqlite3_file_control(db, "main", SQLITE_FCNTL_FILE_POINTER, &pFile) != SQLITE_OK
      || pFile == NULL || pFile->pMethods == NULL)
  {
    sqlite3_mutex_leave(db->mutex);
    return -1;
  }
  reserved = (codec->m_readReserved >= 0) ? codec->m_readReserved : codec->m_reserved;
  page = (unsigned char*) sqlite3_malloc(SQLITE_MAX_PAGE_SIZE);
  if (page == NULL || reserved <= 0)
  {
    sqlite3_free(page);
    sqlite3_mutex_leave(db->mutex);
    return -1;
  }

  /* As the pages are in the file, not as the cipher's file system gives them */
  pReal = REALFILE(pFile);

  /* The page size is in the start of the file, which is not encrypted; it may be what is damaged */
  sizes[0] = SQLITE_DEFAULT_PAGE_SIZE;
  sizes[1] = 0;
  if (pReal->pMethods->xFileSize(pReal, &fileSize) != SQLITE_OK
      || pReal->pMethods->xRead(pReal, start, sizeof(start), 0) != SQLITE_OK)
  {
    result = -1;
  }
  else
  {
    int size = (start[16] << 8) | (start[17] << 16);
    if (size >= 512 && size <= SQLITE_MAX_PAGE_SIZE && (size & (size - 1)) == 0 && size != sizes[0])
    {
      sizes[1] = sizes[0];
      sizes[0] = size;
    }
  }

  for (i = 0; i < 2 && sizes[i] > 0 && result == 0; i++)
  {
    sqlite3_int64 count = fileSize / sizes[i];
    sqlite3_int64 number;
    for (number = 1; number <= count && result == 0; number++)
    {
      int check = codec->m_hmacCheck;
      if (pReal->pMethods->xRead(pReal, page, sizes[i], (number - 1) * sizes[i]) != SQLITE_OK)
      {
        continue;
      }
      codec->m_hmacCheck = 1;
      if (sqlite3mcDecrypt(codec, (int) number, page, sizes[i]) == SQLITE_OK)
      {
        result = 1;
      }
      codec->m_hmacCheck = check;
    }
  }

  sqlite3_free(page);
  sqlite3_mutex_leave(db->mutex);
  return result;
}
