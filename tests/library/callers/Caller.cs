// the class of Shapes.dll, called: prints one line per wrong answer, exit code 1
using System;
using System.Runtime.InteropServices;
using ShapesImport;

static class Caller
{
    static int failures = 0;
    static void Expect(bool right, string what)
    {
        if (!right) { Console.WriteLine("wrong: " + what); failures++; }
    }

    static int Main()
    {
        Expect(Shapes.Version() == 7, "Version");
        Expect(Shapes.AddNumbers(int.MaxValue, 1) == 2147483648L, "AddNumbers");
        var shape = new TShape { Width = 2, Height = 3, Color = TColor.coBlue, Name = new char[16] };
        Shapes.Scale(ref shape, 2.0);
        Expect(shape.Width == 4 && shape.Height == 6 && shape.Color == TColor.coBlue, "Scale");
        Expect(Shapes.Sum(new[] { 1, 2, 3, 4 }, (IntPtr)3) == 10, "Sum");
        Expect(Marshal.PtrToStringUni(Shapes.Greet("한글")) == "hello 한글", "Greet");
        var buffer = Marshal.AllocHGlobal(16);
        Expect(Shapes.FillName(buffer, 5) == 4 && Marshal.PtrToStringUni(buffer) == "fill", "FillName");
        Marshal.FreeHGlobal(buffer);
        Expect(Shapes.IsLarge(shape, decimal.ToOACurrency(23m)) && !Shapes.IsLarge(shape, decimal.ToOACurrency(24m)), "IsLarge");
        Expect(Shapes.NextColor(TColor.coRed, out var mark) == TColor.coGreen && mark.Code == 200 && mark.Value == -5, "NextColor");
        Expect(Shapes.HalfOf(mark) == -2.5f, "HalfOf");
        double widths = 0;
        TVisitor visitor = (one, data) => { widths += one.Width; return true; };
        Expect(Shapes.Visit(ref shape, visitor, IntPtr.Zero) == 1 && widths == 4, "Visit");
        var point = Shapes.Moved(new TPoint { X = 3, Y = 4 }, -2);
        Expect(point.X == 1 && point.Y == 4, "Moved");
        Console.WriteLine(failures == 0 ? "C# OK" : "C# FAILED");
        return failures == 0 ? 0 : 1;
    }
}
