/* The C library's functions on wide text that std::wstring calls, for a wchar_t of 16 bits (windows.h). Only for the
   driver they are linked into. */
#include <stddef.h>

typedef unsigned short unit;

size_t wcslen(const unit* text)
{
    size_t n = 0;
    while (text[n]) n++;
    return n;
}

unit* wmemcpy(unit* to, const unit* from, size_t count)
{
    __builtin_memcpy(to, from, count * sizeof(unit));
    return to;
}

unit* wmemmove(unit* to, const unit* from, size_t count)
{
    __builtin_memmove(to, from, count * sizeof(unit));
    return to;
}

unit* wmemset(unit* to, unit value, size_t count)
{
    for (size_t i = 0; i < count; i++) to[i] = value;
    return to;
}

int wmemcmp(const unit* a, const unit* b, size_t count)
{
    for (size_t i = 0; i < count; i++)
        if (a[i] != b[i]) return a[i] < b[i] ? -1 : 1;
    return 0;
}

const unit* wmemchr(const unit* text, unit value, size_t count)
{
    for (size_t i = 0; i < count; i++)
        if (text[i] == value) return text + i;
    return 0;
}
