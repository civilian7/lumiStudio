// What a newer compiler and C library put into a program without being asked, defined here for the driver alone, so that it
// loads where the platform's own packages do: glibc 2.34 and the libstdc++ of GCC 11 (Rocky Linux 9).
#include <cstdio>
#include <cstdlib>
#include <cxxabi.h>
#include <exception>

extern "C" {

// glibc 2.38 reads "0b11" too, under names of its own; these are the functions from before
long strtol_before(const char*, char**, int);
long long strtoll_before(const char*, char**, int);
unsigned long strtoul_before(const char*, char**, int);
unsigned long long strtoull_before(const char*, char**, int);
double fmod_before(double, double);
__asm__(".symver strtol_before,strtol@GLIBC_2.2.5");
__asm__(".symver strtoll_before,strtoll@GLIBC_2.2.5");
__asm__(".symver strtoul_before,strtoul@GLIBC_2.2.5");
__asm__(".symver strtoull_before,strtoull@GLIBC_2.2.5");
__asm__(".symver fmod_before,fmod@GLIBC_2.2.5");

long __isoc23_strtol(const char* text, char** end, int base) { return strtol_before(text, end, base); }
long long __isoc23_strtoll(const char* text, char** end, int base) { return strtoll_before(text, end, base); }
unsigned long __isoc23_strtoul(const char* text, char** end, int base) { return strtoul_before(text, end, base); }
unsigned long long __isoc23_strtoull(const char* text, char** end, int base) { return strtoull_before(text, end, base); }

// 2.38 has one that does not set errno; the asm name keeps this from being the compiler's own fmod
double fmod_here(double x, double y) __asm__("fmod");
double fmod_here(double x, double y) { return fmod_before(x, y); }

// GCC 14: an exception that leaves a noexcept function
void __cxa_call_terminate(void* exception) noexcept
{
    if (exception) abi::__cxa_begin_catch(exception);
    std::terminate();
}

// GCC 12: an assertion of the library's containers (_GLIBCXX_ASSERTIONS) that failed
[[noreturn]] void assert_fail_here(const char* file, int line, const char* function, const char* condition) noexcept
    __asm__("_ZSt21__glibcxx_assert_failPKciS0_S0_");
void assert_fail_here(const char* file, int line, const char* function, const char* condition) noexcept
{
    std::fprintf(stderr, "%s:%d: %s: Assertion '%s' failed.\n", file, line, function, condition);
    std::abort();
}

}
