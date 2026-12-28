/* the header of Shapes.dll, called: prints one line per wrong answer, exit code 1 */
#include <stdio.h>
#include "Shapes.h"

static int failures = 0;
#define EXPECT(what) if (!(what)) { printf("wrong: %s\n", #what); failures++; }

static uint8_t count_shape(TShape shape, void* data)
{
    *(double*)data += shape.Width;
    return 1;
}

int main(void)
{
    int32_t values[4] = { 1, 2, 3, 4 };
    wchar_t name[8];
    double widths = 0;
    TPoint point = { 3, 4 };
    TMark mark = { 0 };
    TShape second = { 0 }, first = { 0 };
    second.Width = 10;
    first.Width = 2; first.Height = 3; first.Next = &second; first.Color = coBlue;

    EXPECT(Version() == 7);
    EXPECT(AddNumbers(2147483647, 1) == 2147483648LL);
    ScaleShape(&first, 2.0);
    EXPECT(first.Width == 4 && first.Height == 6 && first.Next == &second && first.Color == 6);
    EXPECT(Sum(values, 3) == 10);
    EXPECT(wcscmp(Greet(L"C"), L"hello C") == 0);
    EXPECT(FillName(name, 5) == 4 && wcscmp(name, L"fill") == 0);
    EXPECT(IsLarge(first, 230000) == 1 && IsLarge(first, 240000) == 0);
    EXPECT(NextColor(coRed, &mark) == coGreen && mark.Code == 200 && mark.Value == -5);
    EXPECT(sizeof(TMark) == 5 && HalfOf(mark) == -2.5f);
    EXPECT(Visit(&first, count_shape, &widths) == 2 && widths == 14);
    point = Moved(point, -2);
    EXPECT(point.X == 1 && point.Y == 4);
    printf(failures ? "C FAILED\n" : "C OK\n");
    return failures != 0;
}
