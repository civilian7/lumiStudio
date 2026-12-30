/*
  LumiLzmaDec.c: the LZMA2 decoder of lumi's Setup (source\setup\Setup.Lzma.pas), one object without a C runtime.
  This file is public domain, like the LZMA SDK (Igor Pavlov, lzma-sdk.txt) it includes. The idea of linking the
  decoder this way is Inno Setup's (ISLzmaDec.c, by Jordan Russell, public domain too).
*/

#include "LzmaDec.c"
#include "Lzma2Dec.c"

// a whole LZMA2 stream from memory into memory: 0 when it is right to the last byte, else an SRes
int LumiLzma2Decode(Byte *dest, size_t destSize, const Byte *src, size_t srcSize, unsigned prop, ISzAllocPtr alloc)
{
  SizeT made = destSize, used = srcSize;
  ELzmaStatus status;
  SRes res = Lzma2Decode(dest, &made, src, &used, (Byte)prop, LZMA_FINISH_END, &status, alloc);
  if (res == SZ_OK && (made != destSize || used != srcSize || status != LZMA_STATUS_FINISHED_WITH_MARK))
    res = SZ_ERROR_DATA;
  return res;
}
