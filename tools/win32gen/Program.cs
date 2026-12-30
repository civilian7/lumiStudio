// win32gen: Pascal bindings from Microsoft's Win32 metadata (Windows.Win32.winmd).
//
//   dotnet run -c Release --project tools\win32gen [-- <config.json>]
//
// The configuration names what to generate: whole namespaces, or single
// symbols (functions, types, constants) anywhere. Everything they need is
// pulled in (the closure), one Pascal unit per namespace:
// Windows.Win32.UI.HiDpi -> Win32.UI.HiDpi. Interfaces outside the configured
// namespaces are emitted as stubs (GUID, no methods) to keep the closure small.
//
// Mapping (Win64 only, Unicode only):
// - names stay as in the Windows SDK (HWND, RECT, D2D1_COLOR_F, ...), so they
//   match Microsoft's documentation; pointers are P<name>;
// - handle and scalar typedefs are aliases of the same Pascal types FPC's
//   Windows unit uses (HWND = NativeUInt, BOOL = LongBool, ...) and RECT/POINT/
//   SIZE are System.Internal.SharedTypes' TRect/TPoint/TSize (the windows package's unit that Types aliases), so values
//   pass between them freely;
// - pointer parameters become var/out/constref when the metadata says the
//   pointer is a single, non-optional value; arrays and optional pointers
//   stay pointers; [out] void** becomes an untyped out;
// - COM methods that return a structure take it as a leading out parameter
//   (the MSVC member-function ABI);
// - enums are integer aliases with typed constants (flags combine with "or").

using System.Collections.Immutable;
using System.Globalization;
using System.Reflection;
using System.Reflection.Metadata;
using System.Reflection.PortableExecutable;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Win32Gen;

// ---------- signature types ----------

abstract record Ty;
sealed record PrimTy(PrimitiveTypeCode Code) : Ty;
sealed record NamedTy(TypeDefinitionHandle Def, string ExternalName) : Ty;   // ExternalName for System.Guid etc.
sealed record PtrTy(Ty Elem) : Ty;
sealed record ArrTy(Ty Elem, int Size) : Ty;

sealed class TyProvider : ISignatureTypeProvider<Ty, object>, ICustomAttributeTypeProvider<Ty>
{
    readonly Meta M;
    public TyProvider(Meta m) { M = m; }
    public Ty GetPrimitiveType(PrimitiveTypeCode c) => new PrimTy(c);
    public Ty GetTypeFromDefinition(MetadataReader r, TypeDefinitionHandle h, byte k) => new NamedTy(h, null);
    public Ty GetTypeFromReference(MetadataReader r, TypeReferenceHandle h, byte k) => M.Resolve(h);
    public Ty GetPointerType(Ty e) => new PtrTy(e);
    public Ty GetByReferenceType(Ty e) => new PtrTy(e);
    public Ty GetSZArrayType(Ty e) => new PtrTy(e);
    public Ty GetArrayType(Ty e, ArrayShape s) => new ArrTy(e, s.Sizes.Length > 0 ? s.Sizes[0] : 1);
    public Ty GetPinnedType(Ty e) => e;
    public Ty GetGenericInstantiation(Ty g, ImmutableArray<Ty> a) => g;
    public Ty GetGenericMethodParameter(object c, int i) => new PrimTy(PrimitiveTypeCode.IntPtr);
    public Ty GetGenericTypeParameter(object c, int i) => new PrimTy(PrimitiveTypeCode.IntPtr);
    public Ty GetModifiedType(Ty m, Ty u, bool req) => u;
    public Ty GetFunctionPointerType(MethodSignature<Ty> s) => new PrimTy(PrimitiveTypeCode.IntPtr);
    public Ty GetTypeFromSpecification(MetadataReader r, object c, TypeSpecificationHandle h, byte k) => new PrimTy(PrimitiveTypeCode.IntPtr);
    // custom attribute arguments
    public Ty GetSystemType() => new NamedTy(default, "System.Type");
    public Ty GetTypeFromSerializedName(string name) => new NamedTy(default, name);
    public PrimitiveTypeCode GetUnderlyingEnumType(Ty t) => PrimitiveTypeCode.Int32;
    public bool IsSystemType(Ty t) => t is NamedTy n && n.ExternalName == "System.Type";
}

// ---------- metadata access ----------

enum Kind { Struct, Union, Enum, Typedef, Interface, Delegate, Other }

sealed class Meta
{
    public readonly MetadataReader R;
    public readonly TyProvider P;
    readonly Dictionary<(string, string), TypeDefinitionHandle> byName = new();
    public readonly Dictionary<string, List<TypeDefinitionHandle>> bySimpleName = new(StringComparer.Ordinal);

    public Meta(MetadataReader r)
    {
        R = r;
        P = new TyProvider(this);
        foreach (var h in r.TypeDefinitions)
        {
            var t = r.GetTypeDefinition(h);
            if (t.GetDeclaringType().IsNil)
            {
                // architecture variants share a name: the x64 one is the one we bind
                var key = (r.GetString(t.Namespace), r.GetString(t.Name));
                if (!byName.ContainsKey(key) || ForX64(t.GetCustomAttributes())) byName[key] = h;
                var n = r.GetString(t.Name);
                if (!bySimpleName.TryGetValue(n, out var l)) bySimpleName[n] = l = new();
                l.Add(h);
            }
        }
    }

    public Ty Resolve(TypeReferenceHandle h)
    {
        var tr = R.GetTypeReference(h);
        var ns = R.GetString(tr.Namespace);
        var name = R.GetString(tr.Name);
        if (tr.ResolutionScope.Kind == HandleKind.TypeReference)
        {
            // nested type referenced from outside its parent
            var parent = Resolve((TypeReferenceHandle)tr.ResolutionScope) as NamedTy;
            if (parent != null && !parent.Def.IsNil)
                foreach (var nh in R.GetTypeDefinition(parent.Def).GetNestedTypes())
                    if (R.GetString(R.GetTypeDefinition(nh).Name) == name) return new NamedTy(nh, null);
        }
        if (byName.TryGetValue((ns, name), out var d)) return new NamedTy(d, null);
        return new NamedTy(default, ns + "." + name);
    }

    public string AttrName(CustomAttribute a)
    {
        if (a.Constructor.Kind == HandleKind.MemberReference)
        {
            var mr = R.GetMemberReference((MemberReferenceHandle)a.Constructor);
            if (mr.Parent.Kind == HandleKind.TypeReference)
                return R.GetString(R.GetTypeReference((TypeReferenceHandle)mr.Parent).Name);
        }
        else if (a.Constructor.Kind == HandleKind.MethodDefinition)
        {
            var md = R.GetMethodDefinition((MethodDefinitionHandle)a.Constructor);
            return R.GetString(R.GetTypeDefinition(md.GetDeclaringType()).Name);
        }
        return "";
    }

    public CustomAttribute? FindAttr(CustomAttributeHandleCollection attrs, string name)
    {
        foreach (var h in attrs)
        {
            var a = R.GetCustomAttribute(h);
            if (AttrName(a) == name) return a;
        }
        return null;
    }

    public bool HasAttr(CustomAttributeHandleCollection attrs, string name) => FindAttr(attrs, name) != null;

    public ImmutableArray<CustomAttributeTypedArgument<Ty>> AttrArgs(CustomAttribute a) => a.DecodeValue(P).FixedArguments;

    /// False for definitions that exist only for other architectures.
    public bool ForX64(CustomAttributeHandleCollection attrs)
    {
        var a = FindAttr(attrs, "SupportedArchitectureAttribute");
        if (a == null) return true;
        var v = Convert.ToInt32(AttrArgs(a.Value)[0].Value);
        return (v & 2) != 0;   // Architecture.X64
    }

    public Kind KindOf(TypeDefinitionHandle h)
    {
        var t = R.GetTypeDefinition(h);
        if ((t.Attributes & TypeAttributes.Interface) != 0) return Kind.Interface;
        if (t.BaseType.IsNil) return Kind.Other;
        string b = t.BaseType.Kind == HandleKind.TypeReference
            ? R.GetString(R.GetTypeReference((TypeReferenceHandle)t.BaseType).Name) : "";
        if (b == "Enum") return Kind.Enum;
        if (b == "MulticastDelegate") return Kind.Delegate;
        if (b == "ValueType")
        {
            // MetadataTypedef: a handle the SDK declares as void* but the metadata types (PRINTER_HANDLE)
            if (HasAttr(t.GetCustomAttributes(), "NativeTypedefAttribute") || HasAttr(t.GetCustomAttributes(), "MetadataTypedefAttribute"))
                return Kind.Typedef;
            return (t.Attributes & TypeAttributes.ExplicitLayout) != 0 ? Kind.Union : Kind.Struct;
        }
        return Kind.Other;
    }

    public string Namespace(TypeDefinitionHandle h)
    {
        var t = R.GetTypeDefinition(h);
        while (!t.GetDeclaringType().IsNil) t = R.GetTypeDefinition(t.GetDeclaringType());
        return R.GetString(t.Namespace);
    }

    public string RawName(TypeDefinitionHandle h) => R.GetString(R.GetTypeDefinition(h).Name);
}

// ---------- configuration ----------

/// win32gen.json's "windowsLibraries": the one table of what Windows has, for the generated declarations and, as the
/// Pascal include Write makes of it, for the check of a program that goes to another computer (tools\common\LumiDeploy).
sealed class WindowsLibraries
{
    /// The oldest build supported: a function the metadata says a later one brought is delayed too.
    public int OldestBuild { get; set; }
    /// In every edition from that build on, Server Core among them; "api-ms-win-crt-*" names all that start so.
    public List<string> Always { get; set; } = new();
    /// Those that are not, or that no document says are: library -> what is known, as a diagnostic says it.
    public Dictionary<string, string> NotAlways { get; set; } = new();
    /// The include file of it all.
    public string Include { get; set; } = "";

    /// null: in neither list
    public bool? Has(string dll)
    {
        if (Always.Any(a => a.EndsWith('*') ? dll.StartsWith(a[..^1], StringComparison.OrdinalIgnoreCase) : a.Equals(dll, StringComparison.OrdinalIgnoreCase)))
            return true;
        return NotAlways.Keys.Contains(dll, StringComparer.OrdinalIgnoreCase) ? false : null;
    }

    public string Pascal()
    {
        static string Quoted(string text) => "'" + text.Replace("'", "''") + "'";
        var sb = new StringBuilder();
        sb.AppendLine("{ Generated by win32gen from win32gen.json's \"windowsLibraries\". Do not edit: change that and run tools\\win32gen.");
        sb.AppendLine($"  AlwaysThere: the libraries every Windows from build {OldestBuild} on has, Server Core among them (a * at the end:");
        sb.AppendLine("  all that start so); NotAlwaysThere: known ones that are not, and why. }");
        sb.AppendLine($"  AlwaysThere: array[0..{Always.Count - 1}] of string = (");
        sb.AppendLine(string.Join(",\n", Always.Select(a => "    " + Quoted(a))) + ");");
        sb.AppendLine($"  NotAlwaysThere: array[0..{NotAlways.Count - 1}, 0..1] of string = (");
        sb.AppendLine(string.Join(",\n", NotAlways.Select(n => $"    ({Quoted(n.Key)}, {Quoted(n.Value)})")) + ");");
        return sb.ToString().Replace("\r\n", "\n").Replace("\n", "\r\n");
    }
}

sealed class Config
{
    public string Output { get; set; } = "source/rtl/win32";
    public string UnitPrefix { get; set; } = "Win32";
    public List<string> Include { get; set; } = new();
    public List<string> Exclude { get; set; } = new();
    /// Hand-written units (relative to the platform root) shipped with the generated ones.
    public List<string> HandWritten { get; set; } = new();
    [System.Text.Json.Serialization.JsonIgnore] public string Root { get; set; } = "";
    /// Which of Windows' libraries every supported Windows has. A function of any other one is declared delayed: its
    /// library is loaded at the first call, not as the program starts (where a missing one is 0xC0000135).
    public WindowsLibraries WindowsLibraries { get; set; } = new();
    /// DECLSPEC_ALIGN the metadata does not record: name -> alignment and the
    /// padding that makes SizeOf a multiple of it (FPC does not round it up).
    public Dictionary<string, AlignFix> Align { get; set; } = new();
    /// The unit of Delphi's names for the bindings ('' none): what the SDK headers' UNICODE macros give
    /// (SendMessage for SendMessageW, WNDCLASSEX for WNDCLASSEXW) and Delphi's T/P names of the
    /// structures (TWndClassEx, PWndClassEx). The compatibility units (Winapi.Windows) pass it on.
    public string DelphiUnit { get; set; } = "";
    /// Names the Delphi unit must not declare (the RTL's own: TSize, TPoint, ...).
    public List<string> DelphiSkip { get; set; } = new();
    /// Folders (or files) of the RTL and the platform whose T/P type names the Delphi unit must not hide
    /// (Types.TPointF, Vcl.Graphics.TBitmap, Vcl.Forms.TMonitor): scanned at each run.
    public List<string> DelphiSkipScan { get; set; } = new();
    /// Files in those folders that do not count: a binding of the same Windows API written by hand
    /// declares the same names, and a unit using both takes the one it names last.
    public List<string> DelphiSkipScanExclude { get; set; } = new();
    /// Delphi's names made even when a scanned unit declares them too (SyncObjs' PSecurityAttributes = Pointer:
    /// Delphi's Winapi.Windows has it, and a pointer passes to either).
    public List<string> DelphiKeep { get; set; } = new();
    /// Delphi's stems that no rule gives (its names come from the C structure tags: _devicemodeW is
    /// TDeviceModeW): stem -> metadata structure; T and P names are made of each.
    public Dictionary<string, string> DelphiNames { get; set; } = new();
    /// Names the SDK's UNICODE gives the W form though there is no A form that says so (the ANSI one has no suffix:
    /// Process32First, or the metadata has only the W one: IShellLink): functions, types and constants. Not found by a
    /// rule: dbghelp.h's names look the same and mean the ANSI form (DBGHELP_TRANSLATE_TCHAR, not UNICODE).
    public List<string> Unsuffixed { get; set; } = new();
    /// Delphi's field names where its header renamed the SDK's (NOTIFYICONDATAW.hWnd is Wnd, Pascal's case
    /// insensitivity): structure -> { Delphi's name: the field }, a property each.
    public Dictionary<string, Dictionary<string, string>> FieldAliases { get; set; } = new();
    /// A field's Pascal type where the metadata's is not the C layout: structure -> { field: type }
    /// (a POINTER_32 member of the 32-bit interop structures is 4 bytes; the metadata keeps a pointer)
    public Dictionary<string, Dictionary<string, string>> FieldTypes { get; set; } = new();
    /// The type a constant of a metadata type is given instead (NTSTATUS -> Cardinal: Delphi's STATUS_* and
    /// EXCEPTION_* are DWORD, so they compare with a DWORD code); a negative value is written as its bits.
    public Dictionary<string, string> ConstantTypes { get; set; } = new();
    /// Forms of a function Delphi's Winapi.Windows declares beside the SDK's, with parameters of another type:
    /// function -> [ { parameter: type } ] (EnumFonts' lParam as a pointer, its lpszData: PChar). Each is made of the
    /// pointer form, under the function's W name and its unsuffixed one.
    /// A type with "const" or "var" before it is a parameter by reference (EnumEnhMetaFile's lpRect: "const TRect").
    public Dictionary<string, List<Dictionary<string, string>>> DelphiParamTypes { get; set; } = new();
    /// C's structure tags as Delphi's Winapi units declare them (tagENHMETARECORD, beside ENHMETARECORD and
    /// TEnhMetaRecord). The structure is the one named without "tag"; another one is written behind an equals sign
    /// ("tagEMRSETCOLORSPACE=EMRSELECTCOLORSPACE").
    public List<string> DelphiTags { get; set; } = new();
    /// Structures that C++ derives from another one (CHARFORMAT2W : CHARFORMATW; the metadata has a Base field):
    /// the base's fields are written in their place, as Delphi's records have them. The value is the padding MSVC
    /// has behind the base ("" for none).
    public Dictionary<string, string> InlineBase { get; set; } = new();
    /// Namespaces whose W functions bring their A function with them (DeleteFileA beside DeleteFileW).
    public List<string> AnsiNamespaces { get; set; } = new();
}

sealed class AlignFix
{
    public int Alignment { get; set; }
    public string Padding { get; set; } = "";
    /// field -> a padding declaration before it: a DECLSPEC_ALIGN member (CONTEXT, 16) inside #pragma pack(4),
    /// which MSVC still aligns and FPC's PACKRECORDS does not
    public Dictionary<string, string> PadBefore { get; set; } = new();
}

// ---------- generator ----------

sealed class Gen
{
    readonly Meta M;
    readonly MetadataReader R;
    readonly Config C;
    readonly string Version;
    readonly StringBuilder report = new();

    // what gets emitted
    readonly HashSet<TypeDefinitionHandle> types = new();
    readonly HashSet<TypeDefinitionHandle> fullInterfaces = new();
    readonly List<MethodDefinitionHandle> functions = new();
    readonly List<FieldDefinitionHandle> constants = new();
    readonly HashSet<string> includedNamespaces = new();
    readonly HashSet<string> excluded = new(StringComparer.Ordinal);
    readonly Queue<TypeDefinitionHandle> work = new();
    readonly Dictionary<TypeDefinitionHandle, string> pasName = new();
    readonly HashSet<string> allMetaNames;
    // the A functions of the metadata (any namespace): a W function with one has an unsuffixed name
    readonly HashSet<string> ansiFunctions = new(StringComparer.Ordinal);
    // emitted structures (name, unit) and W functions with an A twin, for the Delphi unit
    readonly List<(string name, string unit)> structsEmitted = new();
    readonly List<MethodDefinitionHandle> unicodeFunctions = new();
    // the documentation (DocumentationAttribute) of the names made: the IDE's F1 opens it (win32-docs.txt)
    readonly SortedDictionary<string, string> docs = new(StringComparer.Ordinal);

    void NoteDoc(string name, CustomAttributeHandleCollection attrs)
    {
        var a = M.FindAttr(attrs, "DocumentationAttribute");
        if (a == null || docs.ContainsKey(name)) return;
        var args = M.AttrArgs(a.Value);
        if (args.Length > 0 && args[0].Value is string url && url.Length > 0) docs[name] = url;
    }
    // Param writes Delphi's form (optional pointers as var), or every structure and scalar reference a pointer
    bool delphiForm, pointerForm;
    // parameter (the metadata's name) -> its type in the form being written (Config.DelphiParamTypes), or null
    Dictionary<string, string> paramTypes;
    // Param is writing a COM method's parameter
    bool comSignature;
    // with delphiForm: buffers stay pointers (Delphi's ReadProcessMemory(P, Addr, @Buf, N, Read))
    bool bufferPointers;
    // with delphiForm: optional pointers stay pointers, only the required ones are var (Delphi's usual
    // RegEnumKeyEx(K, I, Name, Len, nil, nil, nil, nil))
    bool optionalPointers;

    // pointer types needed: base pascal name -> max depth, by unit
    readonly Dictionary<string, Dictionary<string, int>> pointers = new();

    static readonly HashSet<string> Reserved = new(StringComparer.OrdinalIgnoreCase)
    {
        "and","array","as","asm","begin","case","class","const","constructor","destructor","dispinterface",
        "div","do","downto","else","end","except","exports","file","finalization","finally","for","function",
        "goto","if","implementation","in","inherited","initialization","inline","interface","is","label",
        "library","mod","nil","not","object","of","on","operator","or","out","packed","procedure","program",
        "property","raise","record","repeat","resourcestring","set","shl","shr","string","then","threadvar",
        "to","try","type","unit","until","uses","var","while","with","xor","self","result","exit",
        "defer","match","autofree","lock","trylock","async","await","sync","cppclass","specialize","generic",
        "objcclass","objccategory","objcprotocol","absolute","break","continue","true","false","univ","return"
    };

    // scalar typedefs: the same Pascal types FPC's Windows unit uses
    static readonly Dictionary<string, string> TypedefMap = new(StringComparer.Ordinal)
    {
        ["BOOL"] = "LongBool", ["BOOLEAN"] = "ByteBool", ["HRESULT"] = "HRESULT", ["NTSTATUS"] = "LongInt",
        ["PWSTR"] = "PWideChar", ["PCWSTR"] = "PWideChar", ["PSTR"] = "PAnsiChar", ["PCSTR"] = "PAnsiChar",
        ["BSTR"] = "PWideChar", ["LPARAM"] = "NativeInt", ["WPARAM"] = "NativeUInt", ["LRESULT"] = "NativeInt",
        ["CHAR"] = "AnsiChar",
        // HINSTANCE would hide System.HInstance; HMODULE is the same handle
        ["HINSTANCE"] = "HMODULE",
    };
    // RTL names a generated type must not hide (case-insensitive): renamed <name>_
    static readonly HashSet<string> RtlNames = new(StringComparer.OrdinalIgnoreCase)
    {
        "Input", "Output", "Text", "Error", "Exception", "Result", "Self", "HInstance", "ExitCode", "MainThreadID",
        // System's types (Pascal is case-insensitive: the SDK's VARIANT hid System.Variant in every unit using
        // Winapi.Windows); Delphi calls the record TVariantArg (Winapi.ActiveX)
        "Variant", "PVariant", "OleVariant", "POleVariant", "PUnicodeString",
    };
    // mapped typedefs that are also declared under their SDK name (readability);
    // BOOLEAN and CHAR are not: they would shadow System.Boolean and System.Char
    static readonly HashSet<string> TypedefAlias = new(StringComparer.Ordinal)
    {
        "BOOL", "NTSTATUS", "PWSTR", "PCWSTR", "PSTR", "PCSTR", "BSTR", "LPARAM", "WPARAM", "LRESULT",
    };
    // structures that are the RTL's own types
    static readonly Dictionary<string, string> StructMap = new(StringComparer.Ordinal)
    {
        ["RECT"] = "TRect", ["POINT"] = "TPoint", ["SIZE"] = "TSize", ["FILETIME"] = "TFileTime", ["SYSTEMTIME"] = "TSystemTime", ["CRITICAL_SECTION"] = "TRTLCriticalSection", ["RTL_CRITICAL_SECTION"] = "TRTLCriticalSection",
    };
    // the RTL's interfaces
    static readonly Dictionary<string, string> InterfaceMap = new(StringComparer.Ordinal)
    {
        ["IUnknown"] = "IUnknown", ["IDispatch"] = "IDispatch",
        // one COM stream type: the RTL's (TStreamAdapter implements it), as in Delphi
        ["IStream"] = "System.Internal.SharedTypes.IStream", ["ISequentialStream"] = "System.Internal.SharedTypes.ISequentialStream",
    };
    // names the RTL already declares that must not be shadowed
    static readonly HashSet<string> SkipNames = new(StringComparer.OrdinalIgnoreCase) { "TRUE", "FALSE", "NULL", "HRESULT" };

    public Gen(Meta m, Config c, string version)
    {
        M = m; R = m.R; C = c; Version = version;
        allMetaNames = new HashSet<string>(m.bySimpleName.Keys, StringComparer.OrdinalIgnoreCase);
        foreach (var e in c.Exclude) excluded.Add(e);
    }

    // ----- names -----

    public string NameOf(TypeDefinitionHandle h)
    {
        { var x = X64(h); if (!x.IsNil) h = x; }
        if (pasName.TryGetValue(h, out var n)) return n;
        var t = R.GetTypeDefinition(h);
        var raw = R.GetString(t.Name);
        if (!t.GetDeclaringType().IsNil)
            n = NameOf(t.GetDeclaringType()) + "_" + raw.TrimStart('_');
        else
            n = raw;
        pasName[h] = n;
        return n;
    }

    // an SDK name that would hide a System routine in a unit that uses the bindings (the access right DELETE
    // and Delete(S, I, N)): renamed with an underscore, as FPC's windows unit has it (_DELETE)
    static readonly HashSet<string> RoutineClashes = new(StringComparer.OrdinalIgnoreCase) { "DELETE" };
    // a constant (an enum's value) that would hide a System intrinsic: AudioStateMonitorSoundLevel's Low and
    // Low(A). Fields keep the name: they are reached through their record.
    static readonly HashSet<string> ConstClashes = new(StringComparer.OrdinalIgnoreCase) { "Low", "High" };
    static string ConstIdent(string n) => ConstClashes.Contains(n) ? "_" + n : Ident(n);
    static string Ident(string n) => RoutineClashes.Contains(n) ? "_" + n : Reserved.Contains(n) ? "&" + n : n;

    string UnitOf(string ns) => C.UnitPrefix + "." + (ns.StartsWith("Windows.Win32.") ? ns.Substring(14) : ns);
    string UnitOfType(TypeDefinitionHandle h) => UnitOf(M.Namespace(h));
    string TypesUnit => C.UnitPrefix + ".Types";

    // ----- closure -----

    void Want(TypeDefinitionHandle h)
    {
        if (h.IsNil) return;
        var t = R.GetTypeDefinition(h);
        if (!t.GetDeclaringType().IsNil) { Want(t.GetDeclaringType()); return; }
        // a signature may point at the x86/ARM64 variant of an architecture-specific
        // structure; the binding is x64, so take the x64 definition of that name
        h = X64(h);
        if (h.IsNil) return;
        if (types.Add(h)) work.Enqueue(h);
    }

    /// The x64 definition of a top-level type (itself, or the x64 variant of the same name).
    public TypeDefinitionHandle X64(TypeDefinitionHandle h)
    {
        var t = R.GetTypeDefinition(h);
        if (!t.GetDeclaringType().IsNil || M.ForX64(t.GetCustomAttributes())) return h;
        if (x64Defs == null)
        {
            x64Defs = new();
            foreach (var d in R.TypeDefinitions)
            {
                var dt = R.GetTypeDefinition(d);
                if (dt.GetDeclaringType().IsNil && M.ForX64(dt.GetCustomAttributes()))
                    x64Defs[(R.GetString(dt.Namespace), R.GetString(dt.Name))] = d;
            }
        }
        var key = (R.GetString(t.Namespace), R.GetString(t.Name));
        if (x64Defs.TryGetValue(key, out var x)) return x;
        report.AppendLine($"no x64 definition: {key.Item1}.{key.Item2}");
        return default;
    }
    Dictionary<(string, string), TypeDefinitionHandle> x64Defs;

    void WantTy(Ty t)
    {
        switch (t)
        {
            case NamedTy n when !n.Def.IsNil: Want(n.Def); break;
            case PtrTy p: WantTy(p.Elem); break;
            case ArrTy a: WantTy(a.Elem); break;
        }
    }

    void WantSignature(MethodDefinition md)
    {
        var sig = md.DecodeSignature(M.P, null);
        WantTy(sig.ReturnType);
        foreach (var p in sig.ParameterTypes) WantTy(p);
    }

    void Visit(TypeDefinitionHandle h)
    {
        var t = R.GetTypeDefinition(h);
        foreach (var nh in t.GetNestedTypes()) Visit(nh);
        switch (M.KindOf(h))
        {
            case Kind.Struct:
            case Kind.Union:
            case Kind.Typedef:
                foreach (var fh in t.GetFields())
                {
                    var f = R.GetFieldDefinition(fh);
                    if ((f.Attributes & FieldAttributes.Static) != 0) continue;
                    WantTy(f.DecodeSignature(M.P, null));
                }
                break;
            case Kind.Delegate:
                foreach (var mh in t.GetMethods())
                    if (R.GetString(R.GetMethodDefinition(mh).Name) == "Invoke") WantSignature(R.GetMethodDefinition(mh));
                break;
            case Kind.Interface:
                foreach (var ih in t.GetInterfaceImplementations())
                {
                    var it = R.GetInterfaceImplementation(ih).Interface;
                    if (it.Kind == HandleKind.TypeDefinition) Want((TypeDefinitionHandle)it);
                    else if (it.Kind == HandleKind.TypeReference) WantTy(M.Resolve((TypeReferenceHandle)it));
                }
                if (FullInterface(h))
                {
                    fullInterfaces.Add(h);
                    foreach (var mh in t.GetMethods()) WantSignature(R.GetMethodDefinition(mh));
                }
                break;
        }
    }

    bool FullInterface(TypeDefinitionHandle h) =>
        includedNamespaces.Contains(M.Namespace(h)) || C.Include.Contains(M.RawName(h));

    bool IsAnsi(MethodDefinition md) => M.HasAttr(md.GetCustomAttributes(), "AnsiAttribute");

    public void Collect()
    {
        var symbols = new HashSet<string>(StringComparer.Ordinal);
        foreach (var inc in C.Include)
            if (inc.StartsWith("Windows.Win32.")) includedNamespaces.Add(inc); else symbols.Add(inc);
        var found = new HashSet<string>(StringComparer.Ordinal);
        var ansiPartners = new Dictionary<string, MethodDefinitionHandle>(StringComparer.Ordinal);   // by the W name

        foreach (var h in R.TypeDefinitions)
        {
            var t = R.GetTypeDefinition(h);
            if (!t.GetDeclaringType().IsNil) continue;
            var ns = R.GetString(t.Namespace);
            var name = R.GetString(t.Name);
            if (ns.Length == 0 || !M.ForX64(t.GetCustomAttributes()) || excluded.Contains(name)) continue;
            bool wholeNs = includedNamespaces.Contains(ns);
            if (name == "Apis")
            {
                foreach (var mh in t.GetMethods())
                {
                    var md = R.GetMethodDefinition(mh);
                    var mn = R.GetString(md.Name);
                    if (IsAnsi(md)) ansiFunctions.Add(mn);
                    if (md.GetImport().Module.IsNil || !M.ForX64(md.GetCustomAttributes()) || excluded.Contains(mn)) continue;
                    if ((wholeNs && !IsAnsi(md)) || symbols.Contains(mn))
                    {
                        functions.Add(mh);
                        WantSignature(md);
                        found.Add(mn);
                    }
                    else if (IsAnsi(md) && mn.EndsWith('A') && C.AnsiNamespaces.Contains(ns)) ansiPartners[mn[..^1] + "W"] = mh;
                }
                foreach (var fh in t.GetFields())
                {
                    var f = R.GetFieldDefinition(fh);
                    var fn = R.GetString(f.Name);
                    if (excluded.Contains(fn)) continue;
                    if (wholeNs || symbols.Contains(fn))
                    {
                        constants.Add(fh);
                        WantTy(f.DecodeSignature(M.P, null));
                        found.Add(fn);
                    }
                }
                continue;
            }
            if (wholeNs || symbols.Contains(name))
            {
                Want(h);
                found.Add(name);
            }
        }
        // the A functions of the W ones that are taken (one without its W stays out: name it in "include")
        int partners = 0;
        foreach (var mh in functions.ToList())
            if (ansiPartners.TryGetValue(R.GetString(R.GetMethodDefinition(mh).Name), out var ansi))
            {
                functions.Add(ansi);
                WantSignature(R.GetMethodDefinition(ansi));
                partners++;
            }
        report.AppendLine($"ANSI functions beside their W ones: {partners}");
        foreach (var s in symbols)
            if (!found.Contains(s)) report.AppendLine("not found: " + s);
        while (work.Count > 0) Visit(work.Dequeue());
    }

    // ----- type mapping -----

    string Prim(PrimitiveTypeCode c) => c switch
    {
        PrimitiveTypeCode.Void => "",
        PrimitiveTypeCode.Boolean => "Boolean",
        PrimitiveTypeCode.Char => "WideChar",
        PrimitiveTypeCode.SByte => "ShortInt",
        PrimitiveTypeCode.Byte => "Byte",
        PrimitiveTypeCode.Int16 => "SmallInt",
        PrimitiveTypeCode.UInt16 => "Word",
        PrimitiveTypeCode.Int32 => "Integer",
        PrimitiveTypeCode.UInt32 => "Cardinal",
        PrimitiveTypeCode.Int64 => "Int64",
        PrimitiveTypeCode.UInt64 => "UInt64",
        PrimitiveTypeCode.Single => "Single",
        PrimitiveTypeCode.Double => "Double",
        PrimitiveTypeCode.IntPtr => "NativeInt",
        PrimitiveTypeCode.UIntPtr => "NativeUInt",
        _ => "Pointer",
    };

    // pointer names the RTL already has, by base type
    static readonly Dictionary<string, string> RtlPointer = new(StringComparer.OrdinalIgnoreCase)
    {
        // a signed char pointer is text in the Windows API (the A functions' PCNZCH): PAnsiChar
        ["Byte"] = "PByte", ["ShortInt"] = "PAnsiChar", ["Word"] = "PWord", ["SmallInt"] = "PSmallInt",
        ["Cardinal"] = "PCardinal", ["Integer"] = "PInteger", ["Int64"] = "PInt64", ["UInt64"] = "PUInt64",
        ["Single"] = "PSingle", ["Double"] = "PDouble", ["NativeInt"] = "PNativeInt", ["NativeUInt"] = "PNativeUInt",
        ["Pointer"] = "PPointer", ["WideChar"] = "PWideChar", ["AnsiChar"] = "PAnsiChar", ["Boolean"] = "PBoolean",
        ["PWideChar"] = "PPWideChar", ["PAnsiChar"] = "PPAnsiChar", ["PPointer"] = "PPPointer", ["TGUID"] = "PGUID",
        ["LongBool"] = "PLongBool", ["ByteBool"] = "PByteBool", ["LongInt"] = "PLongint",
        ["TRect"] = "PRect", ["TPoint"] = "PPoint", ["TSize"] = "PSize", ["TFileTime"] = "PFileTime", ["TSystemTime"] = "PSystemTime", ["TRTLCriticalSection"] = "PRTLCriticalSection", ["PByte"] = "PPByte", ["PDouble"] = "PPDouble",
        ["IUnknown"] = "PUnknown",
    };

    /// Pascal name of a type as used in a declaration; requests pointer types.
    public string Pas(Ty t, string forUnit)
    {
        switch (t)
        {
            case PrimTy p: return Prim(p.Code);
            case NamedTy n when n.Def.IsNil:
                return n.ExternalName switch { "System.Guid" => "TGUID", _ => "Pointer" };
            case NamedTy n:
                return TypeRef(n.Def);
            case ArrTy a:
                return "array[0.." + (a.Size - 1) + "] of " + Pas(a.Elem, forUnit);
            case PtrTy p:
                {
                    if (p.Elem is PrimTy pp && pp.Code == PrimitiveTypeCode.Void) return "Pointer";
                    var inner = Pas(p.Elem, forUnit);
                    if (inner.StartsWith("array[")) return "Pointer";
                    return PointerTo(inner, p.Elem);
                }
        }
        return "Pointer";
    }

    string TypeRef(TypeDefinitionHandle h)
    {
        var name = NameOf(h);
        switch (M.KindOf(h))
        {
            case Kind.Typedef:
                if (TypedefAlias.Contains(name)) return name;
                if (TypedefMap.TryGetValue(name, out var mapped)) return mapped;
                return name;
            case Kind.Struct:
                if (StructMap.TryGetValue(name, out var s)) return s;
                return name;
            case Kind.Interface:
                if (InterfaceMap.TryGetValue(name, out var i)) return i;
                return name;
        }
        return name;
    }

    string PointerTo(string inner, Ty elem)
    {
        if (RtlPointer.TryGetValue(inner, out var rp)) return rp;
        string home = elem switch
        {
            NamedTy n when !n.Def.IsNil => UnitOfType(n.Def),
            PtrTy p => HomeOf(p),
            _ => TypesUnit,
        };
        var name = "P" + inner;
        if (allMetaNames.Contains(name) && !(elem is PtrTy)) name = inner + "_Ptr";
        if (!pointers.TryGetValue(home, out var d)) pointers[home] = d = new(StringComparer.OrdinalIgnoreCase);
        d[name] = 0;
        ptrBase[name] = inner;
        return name;
    }
    readonly Dictionary<string, string> ptrBase = new(StringComparer.OrdinalIgnoreCase);

    string HomeOf(PtrTy p)
    {
        Ty e = p;
        while (e is PtrTy q) e = q.Elem;
        return e is NamedTy n && !n.Def.IsNil ? UnitOfType(n.Def) : TypesUnit;
    }

    // the namespaces a type mentions (for the uses clause and unit order)
    void Deps(Ty t, HashSet<string> into)
    {
        switch (t)
        {
            case NamedTy n when !n.Def.IsNil: into.Add(UnitOfType(n.Def)); break;
            case PtrTy p: Deps(p.Elem, into); into.Add(HomeOf(p)); break;
            case ArrTy a: Deps(a.Elem, into); break;
        }
    }

    // ----- emitting -----

    sealed class UnitText
    {
        public string Name;
        public readonly HashSet<string> Uses = new(StringComparer.OrdinalIgnoreCase);
        // what the type declarations need (Uses: the constants and functions)
        public readonly HashSet<string> TypeUses = new(StringComparer.OrdinalIgnoreCase);
        public readonly List<(string name, string text, HashSet<string> valueDeps)> Aliases = new();
        public readonly List<string> Forwards = new();
        public readonly List<(string name, string text, HashSet<string> valueDeps)> Records = new();
        public readonly List<(string name, string text, HashSet<string> valueDeps)> Interfaces = new();
        public readonly List<string> Consts = new();
        public readonly List<string> Functions = new();
        public readonly HashSet<string> Idents = new(StringComparer.OrdinalIgnoreCase);
        public int Skipped;
    }

    readonly Dictionary<string, UnitText> units = new(StringComparer.OrdinalIgnoreCase);

    UnitText U(string unit)
    {
        if (!units.TryGetValue(unit, out var u)) units[unit] = u = new UnitText { Name = unit };
        return u;
    }

    bool Claim(UnitText u, string ident, string what)
    {
        if (SkipNames.Contains(ident)) return false;
        if (u.Idents.Add(ident)) return true;
        report.AppendLine($"duplicate in {u.Name}: {what} {ident} (skipped)");
        u.Skipped++;
        return false;
    }

    string ParamName(string n, HashSet<string> used)
    {
        var x = n;
        if (allMetaNames.Contains(x) || pascalTypeNames.Contains(x) || Reserved.Contains(x)) x = "a" + char.ToUpperInvariant(x[0]) + x.Substring(1);
        while (!used.Add(x)) x += "_";
        return x;
    }
    static readonly HashSet<string> pascalTypeNames = new(StringComparer.OrdinalIgnoreCase)
    {
        "Byte","Word","Cardinal","Integer","Int64","UInt64","Single","Double","Pointer","Boolean","LongBool","ByteBool",
        "NativeInt","NativeUInt","WideChar","AnsiChar","TGUID","TRect","TPoint","TSize","SmallInt","ShortInt","LongInt",
        "PWideChar","PAnsiChar","IUnknown","IDispatch","string","HRESULT","Exception","TObject"
    };

    /// Is this the definition of a structure (not a scalar typedef)?
    bool IsRecord(Ty t) => (t is NamedTy g && g.Def.IsNil && g.ExternalName == "System.Guid") || t is NamedTy n && !n.Def.IsNil &&
        (M.KindOf(n.Def) is Kind.Struct or Kind.Union) ;

    bool IsGuid(Ty t) => t is NamedTy g && g.Def.IsNil && g.ExternalName == "System.Guid";

    // a structure ending in a variable-length array (FlexibleArray), or holding one that does
    bool IsVariableLength(Ty t, int depth = 0)
    {
        if (depth > 3 || t is not NamedTy n || n.Def.IsNil || M.KindOf(n.Def) != Kind.Struct) return false;
        var fields = InstanceFields(n.Def);
        if (fields.Count == 0) return false;
        var last = fields[^1];
        return M.HasAttr(last.GetCustomAttributes(), "FlexibleArrayAttribute") || IsVariableLength(last.DecodeSignature(M.P, null), depth + 1);
    }

    bool IsDelegate(Ty t) => t is NamedTy n && !n.Def.IsNil && M.KindOf(n.Def) == Kind.Delegate;

    bool IsInterface(Ty t) => t is NamedTy n && !n.Def.IsNil && M.KindOf(n.Def) == Kind.Interface;

    /// One parameter: "const name: T" etc.
    string Param(Parameter? p, Ty t, string unit, HashSet<string> used, string fallbackName, bool refs)
    {
        var name = ParamName(p.HasValue ? R.GetString(p.Value.Name) : fallbackName, used);
        if (comSignature && p.HasValue && ComDelphiParams.TryGetValue(methodKey + R.GetString(p.Value.Name), out var delphi))
        {
            // the SDK's own form as well, for the pointer type it names (PIShellItem): code may use it
            var sdk = Pas(t, unit);
            // "[out|var|const] [type]": no type is the metadata's own (a pointer's target), "untyped" none at all
            var words = delphi.Split(' ', StringSplitOptions.RemoveEmptyEntries);
            var mode = words.Length > 0 && words[0] is "out" or "var" or "const" ? words[0] + " " : "";
            var type = words.Length > (mode.Length > 0 ? 1 : 0) ? words[^1]
                : mode.Length > 0 && mode != "const " && t is PtrTy target ? Pas(target.Elem, unit) : sdk;
            return type == "untyped" ? mode + name : mode + name + ": " + type;
        }
        if (refs && t is PtrTy pt && p.HasValue)
        {
            var attrs = p.Value.GetCustomAttributes();
            var flags = p.Value.Attributes;
            bool isIn = (flags & ParameterAttributes.In) != 0, isOut = (flags & ParameterAttributes.Out) != 0;
            bool optional = (flags & ParameterAttributes.Optional) != 0 || M.HasAttr(attrs, "ReservedAttribute");
            bool array = M.HasAttr(attrs, "NativeArrayInfoAttribute") || M.HasAttr(attrs, "MemorySizeAttribute");
            var elem = pt.Elem;
            if (comSignature && ComPointerParams.Contains(methodKey + R.GetString(p.Value.Name)))
                return name + ": " + Pas(t, unit);
            // a COM method takes a variable-length structure (ITEMIDLIST: SHITEMID's abID[]; SAFEARRAY) as its
            // pointer, as Delphi's do (PItemIDList): one form only there (no overloads in a vtable). Functions
            // have the pointer form beside the plain one
            if (comSignature && IsVariableLength(elem))
                return name + ": " + Pas(t, unit);
            // the pointer form keeps a GUID by reference (Delphi's const riid: TGUID; an interface name passes as one)
            if (pointerForm && !IsInterface(elem) && !(elem is PtrTy) && !IsGuid(elem))
                return name + ": " + Pas(t, unit);
            // Delphi's form (the Delphi unit's overloads): an optional pointer to a scalar is a var parameter
            // (WriteFile(H, Buf, N, Written, nil)); a structure's stays a pointer, as Delphi has it (nil is usual:
            // POverlapped, PSecurityAttributes). nil and @x go to the pointer form beside it
            // a byte buffer is Delphi's untyped parameter (WriteFile(H, Buf^, N, ...), ReadFile(H, Buf[0], ...)):
            // const when the function reads it, var when it writes
            if (delphiForm && !bufferPointers && array && elem is PrimTy bp && bp.Code is PrimitiveTypeCode.Void or PrimitiveTypeCode.Byte)
                return (isOut ? "var " : "const ") + name;
            // a structure the function fills or reads in full, its size passed beside it (VirtualQuery(P, Info,
            // SizeOf(Info)), SHGetFileInfo's optional psfi): var, nil going to the form that keeps it a pointer.
            // Other optional ones stay pointers, as Delphi has them (WriteFile's POverlapped)
            if (delphiForm && IsRecord(elem) && array && (!optional || !optionalPointers))
                return "var " + name + ": " + Pas(elem, unit);
            // a required [out] pointer to a pointer (SHGetSpecialFolderLocation's PItemIDList*): out
            if (delphiForm && !optional && !array && isOut && elem is PtrTy outPtr && !(outPtr.Elem is PrimTy ov && ov.Code == PrimitiveTypeCode.Void))
                return (isIn ? "var " : "out ") + name + ": " + Pas(elem, unit);
            // a required in/out count (RegEnumKeyEx's lpcchName): var
            if (delphiForm && !optional && !array && isIn && isOut && elem is PrimTy rp && rp.Code != PrimitiveTypeCode.Void)
                return "var " + name + ": " + Pas(elem, unit);
            if (delphiForm && !optionalPointers && optional && !array && ((elem is PrimTy vp && vp.Code != PrimitiveTypeCode.Void)
                || (elem is NamedTy st && !st.Def.IsNil && M.KindOf(st.Def) is Kind.Typedef or Kind.Enum)))
                return "var " + name + ": " + Pas(elem, unit);
            if (!optional && !array)
            {
                // [out] void** (and IFoo** written as void**): untyped out
                if (isOut && elem is PtrTy inner && inner.Elem is PrimTy v && v.Code == PrimitiveTypeCode.Void)
                    return "out " + name;
                if (IsInterface(elem) || IsRecord(elem) || (elem is NamedTy nt && !nt.Def.IsNil && M.KindOf(nt.Def) is Kind.Typedef or Kind.Enum)
                    || (isOut && !isIn && elem is PrimTy ep && ep.Code != PrimitiveTypeCode.Void))
                {
                    var et = Pas(elem, unit);
                    if (isOut && !isIn) return "out " + name + ": " + et;
                    if (isIn && isOut) return "var " + name + ": " + et;
                    if (elem is PrimTy) return name + ": " + Pas(t, unit);
                    if (IsInterface(elem)) return "var " + name + ": " + et;
                    return "constref " + name + ": " + et;
                }
            }
        }
        return name + ": " + Pas(t, unit);
    }

    // C++'s default arguments of value parameters, which the metadata does not
    // (enumeration values as typed literals: the constants come later in a unit)
    // carry (pointer and interface parameters marked [Optional] get nil anyway):
    // "Interface.Method.parameter" -> Pascal expression
    static readonly Dictionary<string, string> ValueDefaults = new(StringComparer.Ordinal)
    {
        ["ID2D1RenderTarget.DrawLine.strokeWidth"] = "1.0",
        ["ID2D1RenderTarget.DrawRectangle.strokeWidth"] = "1.0",
        ["ID2D1RenderTarget.DrawRoundedRectangle.strokeWidth"] = "1.0",
        ["ID2D1RenderTarget.DrawEllipse.strokeWidth"] = "1.0",
        ["ID2D1RenderTarget.DrawGeometry.strokeWidth"] = "1.0",
        ["ID2D1RenderTarget.DrawBitmap.opacity"] = "1.0",
        ["ID2D1RenderTarget.DrawBitmap.interpolationMode"] = "D2D1_BITMAP_INTERPOLATION_MODE(1) {LINEAR}",
        ["ID2D1RenderTarget.DrawText.options"] = "D2D1_DRAW_TEXT_OPTIONS(0) {NONE}",
        ["ID2D1RenderTarget.DrawText.measuringMode"] = "DWRITE_MEASURING_MODE(0) {NATURAL}",
        ["ID2D1RenderTarget.DrawTextLayout.options"] = "D2D1_DRAW_TEXT_OPTIONS(0) {NONE}",
        ["ID2D1RenderTarget.DrawGlyphRun.measuringMode"] = "DWRITE_MEASURING_MODE(0) {NATURAL}",
        ["ID2D1DeviceContext.DrawImage.interpolationMode"] = "D2D1_INTERPOLATION_MODE(1) {LINEAR}",
        ["ID2D1DeviceContext.DrawImage.compositeMode"] = "D2D1_COMPOSITE_MODE(0) {SOURCE_OVER}",
        ["ID2D1DeviceContext.DrawBitmap.opacity"] = "1.0",
        ["ID2D1DeviceContext.DrawBitmap.interpolationMode"] = "D2D1_INTERPOLATION_MODE(1) {LINEAR}",
        ["ID2D1DeviceContext.DrawGlyphRun.measuringMode"] = "DWRITE_MEASURING_MODE(0) {NATURAL}",
    };

    // COM method parameters a caller may pass nil for that the metadata does not mark [Optional] (the SDK's
    // documentation does): pointers, as Delphi declares them (one form only in a vtable: an out one could not
    // take nil). "Interface.Method.parameter"
    static readonly HashSet<string> ComPointerParams = new(StringComparer.Ordinal)
    {
        "ITypeInfo.GetDocumentation.pdwHelpContext", "ITypeLib.GetDocumentation.pdwHelpContext",
        "ITypeInfo.Invoke.pVarResult", "ITypeInfo.Invoke.pExcepInfo", "ITypeInfo.Invoke.puArgErr",
        "IDispatchEx.InvokeEx.pvarRes", "IDispatchEx.InvokeEx.pei",
    };
    string methodKey = "";

    // COM method parameters Delphi declares its own way (Winapi.ActiveX: Longint where the SDK has an unsigned count,
    // flag or effect, its own choice of out and var, an untyped buffer): the form written here, so that a class
    // written for Delphi implements the interface as it stands - one form only in a vtable, and a second
    // declaration of the interface would not pass where the first is asked for. A method's result and the other
    // parameters stay the metadata's. "Interface.Method.parameter" -> "[out|var|const] [type]"
    static readonly Dictionary<string, string> ComDelphiParams = new(StringComparer.Ordinal)
    {
        ["IDataObject.GetDataHere.pmedium"] = "out",
        ["IDataObject.SetData.pmedium"] = "var",
        ["IDataObject.EnumFormatEtc.dwDirection"] = "Longint",
        ["IDataObject.DAdvise.advf"] = "Longint",
        ["IDataObject.DAdvise.pAdvSink"] = "const",
        ["IDataObject.DAdvise.pdwConnection"] = "out Longint",
        ["IDataObject.DUnadvise.dwConnection"] = "Longint",
        ["IDropSource.QueryContinueDrag.grfKeyState"] = "Longint",
        ["IDropSource.GiveFeedback.dwEffect"] = "Longint",
        ["IEnumFORMATETC.Next.celt"] = "Longint",
        ["IEnumFORMATETC.Next.rgelt"] = "out untyped",
        ["IEnumFORMATETC.Next.pceltFetched"] = "PLongint",
        ["IEnumFORMATETC.Skip.celt"] = "Longint",
        // the other enumerators and the property bag, as Delphi's Winapi.ActiveX has them (each measured with dcc64).
        // IEnumCATEGORYINFO is not here: no form tried matched Delphi's
        ["IEnumMoniker.Next.celt"] = "Longint",
        ["IEnumMoniker.Next.rgelt"] = "out untyped",
        ["IEnumMoniker.Next.pceltFetched"] = "PLongint",
        ["IEnumMoniker.Skip.celt"] = "Longint",
        ["IEnumString.Next.celt"] = "Longint",
        ["IEnumString.Next.rgelt"] = "out untyped",
        ["IEnumString.Next.pceltFetched"] = "PLongint",
        ["IEnumString.Skip.celt"] = "Longint",
        ["IEnumUnknown.Next.celt"] = "Longint",
        ["IEnumUnknown.Next.rgelt"] = "out untyped",
        ["IEnumUnknown.Next.pceltFetched"] = "PLongint",
        ["IEnumUnknown.Skip.celt"] = "Longint",
        ["IEnumSTATDATA.Next.celt"] = "Longint",
        ["IEnumSTATDATA.Next.rgelt"] = "out untyped",
        ["IEnumSTATDATA.Next.pceltFetched"] = "PLongint",
        ["IEnumSTATDATA.Skip.celt"] = "Longint",
        ["IEnumSTATSTG.Next.celt"] = "Longint",
        ["IEnumSTATSTG.Next.rgelt"] = "out untyped",
        ["IEnumSTATSTG.Next.pceltFetched"] = "PLongint",
        ["IEnumSTATSTG.Skip.celt"] = "Longint",
        ["IEnumOLEVERB.Next.celt"] = "Longint",
        ["IEnumOLEVERB.Next.rgelt"] = "out untyped",
        ["IEnumOLEVERB.Next.pceltFetched"] = "PLongint",
        ["IEnumOLEVERB.Skip.celt"] = "Longint",
        ["IEnumConnections.Next.cConnections"] = "Longint",
        ["IEnumConnections.Next.rgcd"] = "out untyped",
        ["IEnumConnections.Next.pcFetched"] = "PLongint",
        ["IEnumConnections.Skip.cConnections"] = "Longint",
        ["IEnumConnectionPoints.Next.cConnections"] = "Longint",
        ["IEnumConnectionPoints.Next.ppCP"] = "out untyped",
        ["IEnumConnectionPoints.Next.pcFetched"] = "PLongint",
        ["IEnumConnectionPoints.Skip.cConnections"] = "Longint",
        ["IEnumOleDocumentViews.Next.cViews"] = "Longint",
        ["IEnumOleDocumentViews.Next.pcFetched"] = "var Longint",
        ["IEnumOleDocumentViews.Skip.cViews"] = "Longint",
        ["IEnumVARIANT.Next.rgVar"] = "var OleVariant",
        ["IEnumGUID.Next.rgelt"] = "out",
        ["IEnumGUID.Next.pceltFetched"] = "out",
        ["IEnumSTATPROPSTG.Next.rgelt"] = "out untyped",
        ["IEnumSTATPROPSETSTG.Next.rgelt"] = "out untyped",
        ["IPropertyBag.Read.pVar"] = "var OleVariant",
        ["IPropertyBag.Read.pErrorLog"] = "const",
        ["IPropertyBag.Write.pVar"] = "const OleVariant",
        ["IPersistPropertyBag.Load.pPropBag"] = "const",
        ["IPersistPropertyBag.Load.pErrorLog"] = "const",
        ["IPersistPropertyBag.Save.pPropBag"] = "const",
        ["IErrorLog.AddError.pExcepInfo"] = "PEXCEPINFO",
        // Winapi.UrlMon's
        ["IBindStatusCallback.GetPriority.pnPriority"] = "out untyped",
        ["IBindStatusCallback.OnDataAvailable.pformatetc"] = "PFORMATETC",
        ["IBindStatusCallback.OnDataAvailable.pstgmed"] = "PSTGMEDIUM",
        // Winapi.ShlObj's (IEnumExtraSearch stays the SDK's: Delphi's has a pointer more than the interface)
        ["IEnumIDList.Next.rgelt"] = "out",
        ["IEnumIDList.Next.pceltFetched"] = "var",
        ["IEnumFullIDList.Next.rgelt"] = "out",
        ["IEnumFullIDList.Next.pceltFetched"] = "out",
        ["IEnumShellItems.Next.rgelt"] = "out untyped",
        ["IEnumShellItems.Next.pceltFetched"] = "PLongint",
        ["IEnumAssocHandlers.Next.rgelt"] = "out",
        ["IEnumAssocHandlers.Next.pceltFetched"] = "var",
        ["IEnumExplorerCommand.Next.pUICommand"] = "out",
        ["IEnumExplorerCommand.Next.pceltFetched"] = "var",
        ["IEnumResources.Next.psir"] = "var",
        ["IEnumResources.Next.pceltFetched"] = "var",
        ["IEnumObjects.Next.rgelt"] = "var",
        ["IEnumObjects.Next.pceltFetched"] = "var",
    };

    // trailing parameters that C/C++ lets a caller leave out get a Pascal default:
    // [Optional] pointers and interfaces nil, the C++ value defaults above
    void AddDefaults(MethodDefinition md, MethodSignature<Ty> sig, Dictionary<int, Parameter> byIndex, List<string> list, int offset)
    {
        var owner = md.GetDeclaringType();
        var key = owner.IsNil ? "" : NameOf(owner) + "." + R.GetString(md.Name) + ".";
        for (int i = sig.ParameterTypes.Length - 1; i >= 0; i--)
        {
            var text = list[i + offset];
            if (text.StartsWith("var ") || text.StartsWith("out ") || text.StartsWith("constref ") || text.StartsWith("const "))
                return;
            if (!byIndex.TryGetValue(i + 1, out var p)) return;
            var t = sig.ParameterTypes[i];
            string? value = null;
            if ((p.Attributes & ParameterAttributes.Optional) != 0 && (t is PtrTy || IsInterface(t)))
                value = "nil";
            else if (ValueDefaults.TryGetValue(key + R.GetString(p.Name), out var v))
                value = v;
            if (value == null) return;
            list[i + offset] = text + " = " + value;
        }
    }

    string Signature(MethodDefinition md, MethodSignature<Ty> sig, string unit, bool comMethod, out bool isFunction, HashSet<string> deps, bool refs = true)
    {
        var ps = md.GetParameters().Select(h => R.GetParameter(h)).ToList();
        var byIndex = ps.Where(p => p.SequenceNumber > 0).ToDictionary(p => (int)p.SequenceNumber);
        var used = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var list = new List<string>();
        comSignature = comMethod;
        var owner = md.GetDeclaringType();
        methodKey = owner.IsNil ? "" : NameOf(owner) + "." + R.GetString(md.Name) + ".";
        bool structReturn = comMethod && IsRecord(sig.ReturnType);
        if (structReturn)
            list.Add("out " + ParamName("retval", used) + ": " + Pas(sig.ReturnType, unit));
        for (int i = 0; i < sig.ParameterTypes.Length; i++)
        {
            Parameter? p = byIndex.TryGetValue(i + 1, out var pp) ? pp : null;
            // the pointer form takes any callback as Pointer (Delphi's @Fn is untyped: SetUnhandledExceptionFilter(@MyFilter))
            if (paramTypes != null && p.HasValue && paramTypes.TryGetValue(R.GetString(p.Value.Name), out var givenType))
            {
                // constref: a record by its address, whatever its size
                var space = givenType.IndexOf(' ');
                var way = space < 0 ? "" : givenType[..space] == "const" ? "constref " : givenType[..space] + " ";
                list.Add(way + ParamName(R.GetString(p.Value.Name), used) + ": " + givenType[(space + 1)..]);
            }
            else if (pointerForm && IsDelegate(sig.ParameterTypes[i]))
                list.Add(ParamName(p.HasValue ? R.GetString(p.Value.Name) : "p" + i, used) + ": Pointer");
            else
                list.Add(Param(p, sig.ParameterTypes[i], unit, used, "p" + i, refs));
            Deps(sig.ParameterTypes[i], deps);
        }
        if (refs)
            AddDefaults(md, sig, byIndex, list, structReturn ? 1 : 0);
        Deps(sig.ReturnType, deps);
        var ret = structReturn ? "" : pointerForm && IsDelegate(sig.ReturnType) ? "Pointer" : Pas(sig.ReturnType, unit);
        isFunction = ret != "";
        return (list.Count > 0 ? "(" + string.Join("; ", list) + ")" : "") + (isFunction ? ": " + ret : "");
    }

    void EmitTypes()
    {
        // records laid over each other in a union (VARIANT, PROPVARIANT) and what they
        // contain by value: FPC allows no reference-counted field in a variant record
        void Overlaid(TypeDefinitionHandle h)
        {
            if (!inUnion.Add(h)) return;
            var td = R.GetTypeDefinition(h);
            foreach (var nh in td.GetNestedTypes()) Overlaid(nh);
            foreach (var fh in td.GetFields())
            {
                var f = R.GetFieldDefinition(fh);
                if ((f.Attributes & FieldAttributes.Static) != 0) continue;
                Ty ft = f.DecodeSignature(M.P, null);
                while (ft is ArrTy a) ft = a.Elem;
                if (ft is NamedTy n && !n.Def.IsNil && M.KindOf(n.Def) is Kind.Struct or Kind.Union) Overlaid(n.Def);
            }
        }
        void FindUnions(TypeDefinitionHandle h)
        {
            if (M.KindOf(h) == Kind.Union) Overlaid(h);
            foreach (var nh in R.GetTypeDefinition(h).GetNestedTypes()) FindUnions(nh);
        }
        foreach (var h in types) FindUnions(h);
        foreach (var h in types.OrderBy(h => NameOf(h), StringComparer.Ordinal))
            EmitType(h);
    }
    readonly HashSet<TypeDefinitionHandle> inUnion = new();

    // ---- anonymous members flattened into variant parts ----
    sealed class Flat { public List<string> Lines = new(); public List<string> Names = new(); }

    List<FieldDefinition> InstanceFields(TypeDefinitionHandle h) =>
        R.GetTypeDefinition(h).GetFields().Select(fh => R.GetFieldDefinition(fh))
            .Where(f => (f.Attributes & FieldAttributes.Static) == 0).ToList();

    // a structure C++ derives from another one: its base's fields (and those of the base's own base, when that is
    // listed too: BIND_OPTS3) and the ones it adds
    (List<FieldDefinition> Before, List<FieldDefinition> Own) SplitBase(TypeDefinitionHandle h)
    {
        var fields = InstanceFields(h);
        if (fields.Count == 0 || fields[0].DecodeSignature(M.P, null) is not NamedTy b || b.Def.IsNil || M.KindOf(b.Def) != Kind.Struct)
            return (new(), fields);
        var baseFields = InstanceFields(b.Def);
        if (C.InlineBase.ContainsKey(NameOf(b.Def)))
        {
            var (before, own) = SplitBase(b.Def);
            baseFields = before.Concat(own).ToList();
        }
        return (baseFields, fields.Skip(1).ToList());
    }

    // the nested type of an anonymous member (Anonymous, Anonymous1, ...), or nil
    TypeDefinitionHandle AnonymousMember(FieldDefinition f)
    {
        if (!R.GetString(f.Name).StartsWith("Anonymous")) return default;
        if (f.DecodeSignature(M.P, null) is not NamedTy n || n.Def.IsNil) return default;
        var nested = NameOf(n.Def);
        if (!nested.Contains("_Anonymous") || !nested.Contains("_e__")) return default;
        var k = M.KindOf(n.Def);
        if (k != Kind.Struct && k != Kind.Union) return default;
        // a nested type with its own packing could be laid out differently inline
        if (R.GetTypeDefinition(n.Def).GetLayout().PackingSize != 0) return default;
        return n.Def;
    }

    // one plain field, or null when it cannot sit in a flattened record
    string? PlainField(FieldDefinition f, string unit, UnitText u, HashSet<string> valueDeps, Flat into)
    {
        var ft = f.DecodeSignature(M.P, null);
        if (IsInterface(ft) || M.HasAttr(f.GetCustomAttributes(), "FlexibleArrayAttribute")) return null;
        Deps(ft, u.TypeUses);
        ValueDeps(ft, valueDeps);
        var fn = R.GetString(f.Name);
        into.Names.Add(fn);
        return $"{Ident(fn)}: {Pas(ft, unit)};";
    }

    // a struct's fields; an anonymous union may only be the last one (it becomes
    // the variant part); anonymous structs are left named (inlining one could
    // move its fields: C aligns the nested struct as a whole)
    Flat? FlatStruct(TypeDefinitionHandle h, string unit, UnitText u, HashSet<string> valueDeps)
    {
        var fields = InstanceFields(h);
        if (fields.Count == 0) return null;
        bool any = false;
        var flat = new Flat();
        for (int i = 0; i < fields.Count; i++)
        {
            var anon = AnonymousMember(fields[i]);
            if (!anon.IsNil && M.KindOf(anon) == Kind.Union && i == fields.Count - 1)
            {
                var variant = FlatUnion(anon, unit, u, valueDeps, 1);
                if (variant == null) return null;
                flat.Lines.AddRange(variant.Lines);
                flat.Names.AddRange(variant.Names);
                any = true;
                continue;
            }
            var text = PlainField(fields[i], unit, u, valueDeps, flat);
            if (text == null) return null;
            flat.Lines.Add("    " + text);
        }
        return any ? flat : null;
    }

    // a union as a variant part; a branch that is an anonymous struct gets its
    // fields inline (a branch starts at the union's own, fully aligned offset),
    // and that struct may end in an anonymous union of its own (a nested variant)
    Flat? FlatUnion(TypeDefinitionHandle h, string unit, UnitText u, HashSet<string> valueDeps, int depth)
    {
        var fields = InstanceFields(h);
        if (fields.Count == 0 || fields.Any(f => f.GetOffset() > 0) || depth > 3) return null;
        var flat = new Flat();
        var indent = new string(' ', 2 + 2 * depth);
        flat.Lines.Add($"{indent}case Integer of");
        for (int i = 0; i < fields.Count; i++)
        {
            var anon = AnonymousMember(fields[i]);
            if (!anon.IsNil && M.KindOf(anon) == Kind.Struct)
            {
                var inner = InstanceFields(anon);
                var parts = new List<string>();
                for (int j = 0; j < inner.Count; j++)
                {
                    var nestedAnon = AnonymousMember(inner[j]);
                    if (!nestedAnon.IsNil && M.KindOf(nestedAnon) == Kind.Union && j == inner.Count - 1)
                    {
                        var nested = FlatUnion(nestedAnon, unit, u, valueDeps, depth + 2);
                        if (nested == null) return null;
                        flat.Names.AddRange(nested.Names);
                        parts.Add(string.Join(" ", nested.Lines.Select(l => l.Trim())));
                        continue;
                    }
                    var text = PlainField(inner[j], unit, u, valueDeps, flat);
                    if (text == null) return null;
                    parts.Add(text);
                }
                if (parts.Count == 0) return null;
                flat.Lines.Add($"{indent}  {i}: ({string.Join(" ", parts)});");
            }
            else
            {
                var text = PlainField(fields[i], unit, u, valueDeps, flat);
                if (text == null) return null;
                flat.Lines.Add($"{indent}  {i}: ({text});");
            }
        }
        return flat;
    }

    void EmitType(TypeDefinitionHandle h)
    {
        var unit = UnitOfType(h);
        var u = U(unit);
        var t = R.GetTypeDefinition(h);
        var name = NameOf(h);
        NoteDoc(name, t.GetCustomAttributes());
        foreach (var nh in t.GetNestedTypes()) EmitType(nh);
        var kind = M.KindOf(h);
        switch (kind)
        {
            case Kind.Typedef:
                {
                    if (TypedefMap.TryGetValue(name, out var mappedTo))
                    {
                        if (TypedefAlias.Contains(name) && Claim(u, name, "typedef"))
                            u.Aliases.Add((name, $"  {Ident(name)} = {mappedTo};", new()));
                        return;
                    }
                    if (!Claim(u, name, "typedef")) return;
                    var f = t.GetFields().Select(fh => R.GetFieldDefinition(fh)).First(f => (f.Attributes & FieldAttributes.Static) == 0);
                    var ft = f.DecodeSignature(M.P, null);
                    string target;
                    // handles: the same type as FPC's THandle, whatever the metadata says underneath
                    if ((name.StartsWith("H") || name.EndsWith("_HANDLE")) && ((ft is PrimTy pt && pt.Code is PrimitiveTypeCode.IntPtr or PrimitiveTypeCode.UIntPtr) || ft is PtrTy)) target = name is "HANDLE" or "HMODULE" or "HINSTANCE" ? "THandle" : "NativeUInt"; // THandle: System's (QWord), as FPC's windows unit has it - one type with the RTL's HMODULE
                    else target = Pas(ft, unit);
                    var deps = new HashSet<string>(); Deps(ft, u.TypeUses);
                    u.Aliases.Add((name, $"  {Ident(name)} = {target};", deps));
                    break;
                }
            case Kind.Enum:
                {
                    if (!Claim(u, name, "enum")) return;
                    string baseType = "Integer";
                    var members = new List<string>();
                    foreach (var fh in t.GetFields())
                    {
                        var f = R.GetFieldDefinition(fh);
                        var fn = R.GetString(f.Name);
                        if ((f.Attributes & FieldAttributes.Static) == 0) { baseType = Pas(f.DecodeSignature(M.P, null), unit); continue; }
                        if (fnNames.Contains(unit + "|" + fn)) { report.AppendLine($"renamed enum member {fn} -> {fn}_ (a function has the same name)"); fn += "_"; }
                        else if (anyFnNames.Contains(fn)) { report.AppendLine($"renamed enum member {fn} -> {fn}_ (a function of another unit has the same name)"); renamedForFunction.Add(fn); fn += "_"; }
                        if (!Claim(u, fn, "enum member")) continue;
                        var v = R.GetConstant(f.GetDefaultValue());
                        members.Add($"  {ConstIdent(fn)} = {name}({Literal(v, baseType)});");
                    }
                    u.Aliases.Add((name, $"  {Ident(name)} = {baseType};", new()));
                    u.Consts.AddRange(members);
                    break;
                }
            case Kind.Struct:
            case Kind.Union:
                {
                    if (StructMap.TryGetValue(name, out var mapped))
                    {
                        // the RTL's own type, under the SDK's name too (CRITICAL_SECTION = TRTLCriticalSection) - but not
                        // RECT, POINT, SIZE: those would hide Types' Rect(), Point(), Size() functions (Delphi's
                        // Winapi.Windows has no such types either)
                        u.TypeUses.Add("System.Internal.SharedTypes");
                        if (name is not ("RECT" or "POINT" or "SIZE") && Claim(u, name, "struct"))
                            u.Aliases.Add((name, $"  {Ident(name)} = {mapped};", new()));
                        return;
                    }
                    if (!Claim(u, name, "struct")) return;
                    structsEmitted.Add((name, unit));
                    var sb = new StringBuilder();
                    var valueDeps = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                    var pack = t.GetLayout().PackingSize;
                    if (pack == 0) pack = InheritedPack(t);
                    if (pack != 0) sb.AppendLine($"  {{$PACKRECORDS {pack}}}");
                    sb.AppendLine($"  {Ident(name)} = record");
                    var fields = t.GetFields().Select(fh => R.GetFieldDefinition(fh)).Where(f => (f.Attributes & FieldAttributes.Static) == 0).ToList();
                    // the first field behind an inlined base, and the padding before it
                    string firstOwn = null, basePadding = "";
                    if (C.InlineBase.TryGetValue(name, out var behindBase))
                    {
                        var (before, own) = SplitBase(h);
                        if (before.Count == 0 || own.Count == 0)
                            throw new InvalidOperationException($"inlineBase: {name} does not start with another structure and fields of its own");
                        fields = before.Concat(own).ToList();
                        firstOwn = R.GetString(own[0].Name);
                        basePadding = behindBase;
                    }
                    var used = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                    string FieldText(FieldDefinition f)
                    {
                        var ft = f.DecodeSignature(M.P, null);
                        Deps(ft, u.TypeUses);
                        ValueDeps(ft, valueDeps);
                        var fn = R.GetString(f.Name);
                        while (!used.Add(fn)) fn += "_";
                        if (fn == firstOwn && basePadding != "")
                            return basePadding + "  { padding: C++ rounds the base structure up }\r\n    " + FieldTextOf(f, ft, fn);
                        if (C.Align.TryGetValue(name, out var padFix) && padFix.PadBefore.TryGetValue(fn, out var pad))
                            return pad + "  { padding: MSVC aligns the next member past #pragma pack }\r\n    " + FieldTextOf(f, ft, fn);
                        return FieldTextOf(f, ft, fn);
                    }
                    string FieldTextOf(FieldDefinition f, Ty ft, string fn)
                    {
                        if (C.FieldTypes.TryGetValue(name, out var types) && types.TryGetValue(fn, out var typeOverride))
                            return $"{Ident(fn)}: {typeOverride};  {{ {Pas(ft, unit)} in the metadata }}";
                        // an interface overlaid by a union is a raw pointer (as Delphi's TVarData)
                        if (inUnion.Contains(h) && IsInterface(ft))
                            return $"{Ident(fn)}: Pointer;  {{ {Pas(ft, unit)} }}";
                        // variable-length array (ANYSIZE_ARRAY): the declared element count is a placeholder
                        if (M.HasAttr(f.GetCustomAttributes(), "FlexibleArrayAttribute"))
                            return $"{Ident(fn)}: {Pas(ft, unit)};  {{ variable length }}";
                        return $"{Ident(fn)}: {Pas(ft, unit)};";
                    }
                    // C's anonymous members (the metadata names them Anonymous, Anonymous1,
                    // ... with a nested type *_Anonymous*_e__Union/Struct) are reached
                    // directly in C and in Delphi's headers (m.m11, not
                    // m.Anonymous.Anonymous1.m11). Pascal can say that with a variant part,
                    // which must come last and whose field names must be unique across the
                    // record: flatten when both hold, else keep the named member.
                    var flat = kind == Kind.Union ? FlatUnion(h, unit, u, valueDeps, 1) : FlatStruct(h, unit, u, valueDeps);
                    if (flat != null)
                    {
                        var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                        if (flat.Names.All(n => names.Add(n)))
                        {
                            foreach (var line in flat.Lines) sb.AppendLine(line);
                            goto fieldsDone;
                        }
                    }
                    if (kind == Kind.Union)
                    {
                        if (fields.Any(f => f.GetOffset() != 0))
                            report.AppendLine($"explicit layout with offsets: {name} (emitted as a variant record at offset 0)");
                        sb.AppendLine("    case Integer of");
                        for (int i = 0; i < fields.Count; i++)
                            sb.AppendLine($"      {i}: ({FieldText(fields[i])});");
                    }
                    else
                    {
                        foreach (var f in fields) sb.AppendLine("    " + FieldText(f));
                        // an anonymous member in the middle (DEVMODEW's dmOrientation): no variant part, so a
                        // property per field reaches it by its C name (Mode.dmOrientation)
                        var props = new List<string>();
                        void Reach(TypeDefinitionHandle nested, string path, int depth)
                        {
                            if (depth > 4) return;
                            foreach (var nf in R.GetTypeDefinition(nested).GetFields().Select(fh => R.GetFieldDefinition(fh))
                                .Where(f => (f.Attributes & FieldAttributes.Static) == 0))
                            {
                                var nn = R.GetString(nf.Name);
                                var nt = nf.DecodeSignature(M.P, null);
                                if (nn.StartsWith("Anonymous") && nt is NamedTy an && !an.Def.IsNil && NameOf(an.Def).Contains("_e__"))
                                {
                                    // a member the flattened type inlined (its variant part) has no name of its own;
                                    // one it kept (a packed nested struct) is reached by name
                                    var nestedFlat = Flattened(nested);
                                    var inlined = nestedFlat != null && !nestedFlat.Names.Contains(nn, StringComparer.OrdinalIgnoreCase);
                                    Reach(an.Def, inlined ? path : path + "." + Ident(nn), depth + 1);
                                    continue;
                                }
                                // an interface overlaid by a union is stored as a raw pointer (see FieldText)
                                var pt = (M.KindOf(nested) == Kind.Union || inUnion.Contains(nested)) && IsInterface(nt) ? "Pointer" : Pas(nt, unit);
                                if (pt.StartsWith("array") || !used.Add(nn)) continue;
                                props.Add($"    property {Ident(nn)}: {pt} read {path}.{Ident(nn)} write {path}.{Ident(nn)};");
                            }
                        }
                        // and a named nested union (STGMEDIUM's u: Delphi's header has Medium.hGlobal)
                        foreach (var f in fields)
                        {
                            var fn = R.GetString(f.Name);
                            if (f.DecodeSignature(M.P, null) is NamedTy an && !an.Def.IsNil && NameOf(an.Def).Contains("_e__")
                                && (fn.StartsWith("Anonymous") || M.KindOf(an.Def) == Kind.Union))
                                Reach(an.Def, Ident(fn), 1);
                        }
                        foreach (var line in props) sb.AppendLine(line);
                        Flat? Flattened(TypeDefinitionHandle nested)
                        {
                            var nestedFlat = M.KindOf(nested) == Kind.Union
                                ? FlatUnion(nested, unit, u, new HashSet<string>(StringComparer.OrdinalIgnoreCase), 1)
                                : FlatStruct(nested, unit, u, new HashSet<string>(StringComparer.OrdinalIgnoreCase));
                            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                            return nestedFlat != null && nestedFlat.Names.All(n => seen.Add(n)) ? nestedFlat : null;
                        }
                    }
                    fieldsDone:
                    if (C.FieldAliases.TryGetValue(name, out var aliases))
                        foreach (var (alias, field) in aliases)
                        {
                            var target = fields.FirstOrDefault(f => R.GetString(f.Name) == field);
                            if (target.Name.IsNil) { report.AppendLine($"field alias {name}.{alias}: no field {field}"); continue; }
                            sb.AppendLine($"    property {Ident(alias)}: {Pas(target.DecodeSignature(M.P, null), unit)} read {Ident(field)} write {Ident(field)};");
                        }
                    if (fields.Count == 0) sb.AppendLine("    Reserved: Byte;");
                    if (C.Align.TryGetValue(name, out var fix))
                    {
                        if (fix.Padding != "") sb.AppendLine("    " + fix.Padding + "  { padding: C rounds the size up to the alignment }");
                        sb.Append($"  end align {fix.Alignment};  {{ DECLSPEC_ALIGN({fix.Alignment}), not in the metadata }}");
                    }
                    else
                        sb.Append("  end;");
                    if (pack != 0) sb.Append("\n  {$PACKRECORDS C}");
                    u.Records.Add((name, sb.ToString(), valueDeps));
                    break;
                }
            case Kind.Delegate:
                {
                    if (!Claim(u, name, "callback")) return;
                    var inv = t.GetMethods().Select(mh => R.GetMethodDefinition(mh)).First(m => R.GetString(m.Name) == "Invoke");
                    var sig = inv.DecodeSignature(M.P, null);
                    // callbacks keep raw pointers: no declaration-order dependency on the pointed-to types
                    var sigText = Signature(inv, sig, unit, false, out var isFn, u.TypeUses, refs: false);
                    var valueDeps = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                    foreach (var p in sig.ParameterTypes) ValueDeps(p, valueDeps);
                    ValueDeps(sig.ReturnType, valueDeps);
                    u.Records.Add((name, $"  {Ident(name)} = {(isFn ? "function" : "procedure")}{sigText}; stdcall;", valueDeps));
                    break;
                }
            case Kind.Interface:
                {
                    if (InterfaceMap.ContainsKey(name) || !Claim(u, name, "interface")) return;
                    u.Forwards.Add($"  {Ident(name)} = interface;");
                    var sb = new StringBuilder();
                    string baseName = "IUnknown";
                    foreach (var ih in t.GetInterfaceImplementations())
                    {
                        var it = R.GetInterfaceImplementation(ih).Interface;
                        Ty bt = it.Kind == HandleKind.TypeDefinition ? new NamedTy((TypeDefinitionHandle)it, null) : M.Resolve((TypeReferenceHandle)it);
                        baseName = Pas(bt, unit);
                        Deps(bt, u.TypeUses);
                        break;
                    }
                    sb.AppendLine($"  {Ident(name)} = interface({baseName})");
                    var g = M.FindAttr(t.GetCustomAttributes(), "GuidAttribute");
                    if (g != null) sb.AppendLine($"    ['{GuidText(M.AttrArgs(g.Value))}']");
                    if (fullInterfaces.Contains(h))
                    {
                        var seen = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
                        var methods = t.GetMethods().Select(mh => R.GetMethodDefinition(mh)).ToList();
                        foreach (var md in methods) { var mn = R.GetString(md.Name); seen[mn] = seen.TryGetValue(mn, out var c) ? c + 1 : 1; }
                        foreach (var md in methods)
                        {
                            var sig = md.DecodeSignature(M.P, null);
                            var mn = R.GetString(md.Name);
                            var sigText = Signature(md, sig, unit, true, out var isFn, u.TypeUses);
                            // overload always: a derived interface declaring the same name must not hide the base method
                            var ov = " overload;";
                            sb.AppendLine($"    {(isFn ? "function" : "procedure")} {Ident(mn)}{sigText}; stdcall;{ov}");
                        }
                    }
                    else
                        sb.AppendLine($"    {{ methods not generated: add {M.Namespace(h)} or {name} to win32gen.json }}");
                    sb.Append("  end;");
                    u.Interfaces.Add((name, sb.ToString(), new HashSet<string>(StringComparer.OrdinalIgnoreCase) { baseName }));
                    break;
                }
        }
    }

    /// C: a member that is a packed record (#pragma pack(2) union) lowers the alignment
    /// of the record holding it. FPC does not carry a packed record's alignment into
    /// the record that holds it, so such a holder gets the same packing - when no
    /// other member needs more alignment than that, which keeps their offsets.
    int InheritedPack(TypeDefinition t)
    {
        int packed = 0, need = 1;
        foreach (var fh in t.GetFields())
        {
            var f = R.GetFieldDefinition(fh);
            if ((f.Attributes & FieldAttributes.Static) != 0) continue;
            Ty ft = f.DecodeSignature(M.P, null);
            while (ft is ArrTy a) ft = a.Elem;
            if (ft is NamedTy n && !n.Def.IsNil && M.KindOf(n.Def) is Kind.Struct or Kind.Union
                && R.GetTypeDefinition(n.Def).GetLayout().PackingSize is var p2 and > 0)
                packed = packed == 0 ? p2 : Math.Min(packed, p2);
            else
                need = Math.Max(need, AlignOf(ft));
        }
        return packed != 0 && need <= packed ? packed : 0;
    }

    /// C alignment of a member type (8 when unsure: then nothing is inherited).
    int AlignOf(Ty t)
    {
        switch (t)
        {
            case PrimTy p:
                return p.Code switch
                {
                    PrimitiveTypeCode.Byte or PrimitiveTypeCode.SByte or PrimitiveTypeCode.Boolean => 1,
                    PrimitiveTypeCode.Int16 or PrimitiveTypeCode.UInt16 or PrimitiveTypeCode.Char => 2,
                    PrimitiveTypeCode.Int32 or PrimitiveTypeCode.UInt32 or PrimitiveTypeCode.Single => 4,
                    _ => 8,
                };
            case ArrTy a: return AlignOf(a.Elem);
            case NamedTy n when !n.Def.IsNil:
                {
                    var td = R.GetTypeDefinition(n.Def);
                    var kind = M.KindOf(n.Def);
                    if (kind is Kind.Struct or Kind.Union or Kind.Typedef or Kind.Enum)
                    {
                        int a = 1;
                        foreach (var fh in td.GetFields())
                        {
                            var f = R.GetFieldDefinition(fh);
                            if ((f.Attributes & FieldAttributes.Static) != 0) continue;
                            a = Math.Max(a, AlignOf(f.DecodeSignature(M.P, null)));
                        }
                        var pk = td.GetLayout().PackingSize;
                        return pk > 0 ? Math.Min(pk, a) : a;
                    }
                    return 8;
                }
        }
        return 8;
    }
    // types needed by value (must be declared before the user)
    void ValueDeps(Ty t, HashSet<string> into)
    {
        switch (t)
        {
            case NamedTy n when !n.Def.IsNil:
                if (M.KindOf(n.Def) is Kind.Struct or Kind.Union or Kind.Delegate) into.Add(NameOf(n.Def));
                break;
            case ArrTy a: ValueDeps(a.Elem, into); break;
        }
    }

    static string GuidText(ImmutableArray<CustomAttributeTypedArgument<Ty>> a)
    {
        var b = a.Skip(3).Select(x => Convert.ToByte(x.Value)).ToArray();
        return string.Format(CultureInfo.InvariantCulture, "{{{0:X8}-{1:X4}-{2:X4}-{3:X2}{4:X2}-{5:X2}{6:X2}{7:X2}{8:X2}{9:X2}{10:X2}}}",
            Convert.ToUInt32(a[0].Value), Convert.ToUInt16(a[1].Value), Convert.ToUInt16(a[2].Value),
            b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7]);
    }

    static string PasString(string s)
    {
        var sb = new StringBuilder();
        bool inQuote = false;
        foreach (var ch in s)
        {
            if (ch < ' ' || ch > '~')
            {
                if (inQuote) { sb.Append('\''); inQuote = false; }
                sb.Append('#').Append((int)ch);
            }
            else
            {
                if (!inQuote) { sb.Append('\''); inQuote = true; }
                sb.Append(ch == '\'' ? "''" : ch.ToString());
            }
        }
        if (inQuote) sb.Append('\'');
        return sb.Length == 0 ? "''" : sb.ToString();
    }

    string Literal(Constant c, string pasType)
    {
        var blob = R.GetBlobReader(c.Value);
        switch (c.TypeCode)
        {
            case ConstantTypeCode.Boolean: return blob.ReadBoolean() ? "True" : "False";
            case ConstantTypeCode.Char: return "WideChar(" + blob.ReadUInt16() + ")";
            case ConstantTypeCode.SByte: return blob.ReadSByte().ToString(CultureInfo.InvariantCulture);
            case ConstantTypeCode.Byte: return blob.ReadByte().ToString(CultureInfo.InvariantCulture);
            case ConstantTypeCode.Int16: return blob.ReadInt16().ToString(CultureInfo.InvariantCulture);
            case ConstantTypeCode.UInt16: return blob.ReadUInt16().ToString(CultureInfo.InvariantCulture);
            case ConstantTypeCode.Int32: return blob.ReadInt32().ToString(CultureInfo.InvariantCulture);
            case ConstantTypeCode.UInt32: { var v = blob.ReadUInt32(); return v > int.MaxValue ? "$" + v.ToString("X8") : v.ToString(CultureInfo.InvariantCulture); }
            case ConstantTypeCode.Int64: return blob.ReadInt64().ToString(CultureInfo.InvariantCulture);
            case ConstantTypeCode.UInt64: { var v = blob.ReadUInt64(); return v > long.MaxValue ? "$" + v.ToString("X16") : v.ToString(CultureInfo.InvariantCulture); }
            case ConstantTypeCode.Single: return FloatText(blob.ReadSingle());
            case ConstantTypeCode.Double: return FloatText(blob.ReadDouble());
            case ConstantTypeCode.String: return PasString(blob.ReadUTF16(blob.Length));
            case ConstantTypeCode.NullReference: return "nil";
        }
        return null;
    }

    static string FloatText(double d)
    {
        if (double.IsNaN(d) || double.IsInfinity(d)) return null;
        var s = d.ToString("R", CultureInfo.InvariantCulture);
        if (!s.Contains('.') && !s.Contains('E')) s += ".0";
        return s;
    }

    void EmitConstants()
    {
        // a constant named like a function of its namespace (STRETCHBLT, the metafile
        // record, and StretchBlt) gets a _ suffix: the function keeps its name. So does one named like a function
        // of another namespace, or like a W function without its W (GDI's escape EXTTEXTOUT and ExtTextOut, the
        // console's MOUSE_EVENT and mouse_event): a unit that uses both (Winapi.Windows passes them all on) found
        // the constant where code calls the function
        foreach (var fh in constants)
        {
            var f = R.GetFieldDefinition(fh);
            var name = R.GetString(f.Name);
            var ns = R.GetString(R.GetTypeDefinition(f.GetDeclaringType()).Namespace);
            var u = U(UnitOf(ns));
            if (fnNames.Contains(u.Name + "|" + name))
            {
                report.AppendLine($"renamed constant {name} -> {name}_ (a function has the same name)");
                name += "_";
            }
            else if (anyFnNames.Contains(name))
            {
                report.AppendLine($"renamed constant {name} -> {name}_ (a function of another unit has the same name)");
                renamedForFunction.Add(name);
                name += "_";
            }
            var ft = f.DecodeSignature(M.P, null);
            Deps(ft, u.Uses);
            var pasType = Pas(ft, u.Name);
            string text = null;
            var dv = f.GetDefaultValue();
            if (!dv.IsNil)
            {
                var constant = R.GetConstant(dv);
                var lit = Literal(constant, pasType);
                if (lit != null)
                {
                    bool typed = ft is NamedTy nt && !nt.Def.IsNil;
                    if (typed && C.ConstantTypes.TryGetValue(pasType, out var retyped))
                    {
                        if (constant.TypeCode == ConstantTypeCode.Int32 && lit.StartsWith("-"))
                            lit = "$" + unchecked((uint)int.Parse(lit, CultureInfo.InvariantCulture)).ToString("X8");
                        pasType = retyped;
                    }
                    text = typed ? $"{pasType}({lit})" : lit;
                }
            }
            else if (M.FindAttr(f.GetCustomAttributes(), "GuidAttribute") is CustomAttribute g)
                text = null; // typed constant below
            else if (M.FindAttr(f.GetCustomAttributes(), "ConstantAttribute") is CustomAttribute ca)
            {
                var s = M.AttrArgs(ca)[0].Value as string;
                if (s != null && !IsRecord(ft) && long.TryParse(s, NumberStyles.Integer, CultureInfo.InvariantCulture, out var iv))
                {
                    bool unsignedTarget = pasType is "NativeUInt" or "THandle" or "Cardinal" or "UInt64" or "Word" or "Byte" or "PWideChar" or "PAnsiChar" or "Pointer"
                        || (ft is NamedTy nt2 && !nt2.Def.IsNil && M.KindOf(nt2.Def) == Kind.Typedef && UnsignedTypedef(nt2.Def));
                    var lit = iv < 0 && unsignedTarget ? "$" + unchecked((ulong)iv).ToString("X16") : iv.ToString(CultureInfo.InvariantCulture);
                    text = $"{pasType}({lit})";
                }
            }
            if (M.FindAttr(f.GetCustomAttributes(), "GuidAttribute") is CustomAttribute gg && pasType == "TGUID")
            {
                if (Claim(u, name, "guid")) u.Consts.Add($"  {Ident(name)}: TGUID = '{GuidText(M.AttrArgs(gg))}';");
                continue;
            }
            if (text == null) { u.Skipped++; report.AppendLine($"constant not representable: {name} ({pasType})"); continue; }
            if (Claim(u, name, "constant")) u.Consts.Add($"  {ConstIdent(name)} = {text};");
        }
    }

    bool UnsignedTypedef(TypeDefinitionHandle h)
    {
        var name = NameOf(h);
        if (TypedefMap.TryGetValue(name, out var m)) return m is "NativeUInt" or "THandle" or "PWideChar" or "PAnsiChar";
        var f = R.GetTypeDefinition(h).GetFields().Select(fh => R.GetFieldDefinition(fh)).First(x => (x.Attributes & FieldAttributes.Static) == 0);
        var ft = f.DecodeSignature(M.P, null);
        if (ft is PrimTy p) return p.Code is PrimitiveTypeCode.UIntPtr or PrimitiveTypeCode.UInt32 or PrimitiveTypeCode.UInt64 or PrimitiveTypeCode.UInt16 or PrimitiveTypeCode.Byte
            || (p.Code == PrimitiveTypeCode.IntPtr && name.StartsWith("H"));
        return ft is PtrTy || name.StartsWith("H");
    }

    readonly SortedSet<string> unknownLibraries = new(StringComparer.Ordinal);
    readonly SortedDictionary<string, int> delayedLibraries = new(StringComparer.Ordinal);

    /// "external 'x.dll' name 'Y';", delayed when not every supported Windows has it (Config.WindowsLibraries)
    string External(MethodDefinition md)
    {
        var imp = md.GetImport();
        var dll = R.GetString(R.GetModuleReference(imp.Module).Name).ToLowerInvariant();
        if (!dll.Contains('.')) dll += ".dll";
        var has = C.WindowsLibraries.Has(dll);
        if (has == null) unknownLibraries.Add(dll);
        var delayed = has != true || BuildOf(md) > C.WindowsLibraries.OldestBuild;
        if (delayed) delayedLibraries[dll] = delayedLibraries.GetValueOrDefault(dll) + 1;
        return $"external '{dll}' name '{R.GetString(imp.Name)}'{(delayed ? " delayed" : "")};";
    }

    /// the Windows 10 build that brought a function ("windows10.0.19041"), 0 an older Windows or not said
    int BuildOf(MethodDefinition md)
    {
        var a = M.FindAttr(md.GetCustomAttributes(), "SupportedOSPlatformAttribute");
        if (a == null || M.AttrArgs(a.Value)[0].Value is not string platform) return 0;
        var build = Regex.Match(platform, @"^windows10\.0\.(\d+)$");
        return build.Success ? int.Parse(build.Groups[1].Value, CultureInfo.InvariantCulture) : 0;
    }

    void EmitFunctions()
    {
        foreach (var mh in functions)
        {
            var md = R.GetMethodDefinition(mh);
            var name = R.GetString(md.Name);
            var ns = R.GetString(R.GetTypeDefinition(md.GetDeclaringType()).Namespace);
            var u = U(UnitOf(ns));
            if (!Claim(u, name, "function")) continue;
            NoteDoc(name, md.GetCustomAttributes());
            var sig = md.DecodeSignature(M.P, null);
            if (sig.Header.CallingConvention == SignatureCallingConvention.VarArgs) { report.AppendLine("varargs skipped: " + name); u.Skipped++; continue; }
            var sigText = Signature(md, sig, u.Name, false, out var isFn, u.Uses);
            // overload: the Delphi unit's forms of the name (Win32.Delphi) are found beside it
            u.Functions.Add($"{(isFn ? "function" : "procedure")} {Ident(name)}{sigText}; overload; stdcall; {External(md)}");
            if (HasPlainFunction(name)) unicodeFunctions.Add(mh);
        }
    }

    HashSet<string> unsuffixed;

    bool IsUnsuffixed(string name) =>
        name.EndsWith('W') && (unsuffixed ??= new(C.Unsuffixed, StringComparer.Ordinal)).Contains(name[..^1]);

    // a W function whose name without the W means it, as with the SDK's UNICODE
    bool HasPlainFunction(string name) =>
        name.EndsWith('W') && (ansiFunctions.Contains(name[..^1] + "A") || IsUnsuffixed(name));

    static string NoDefaults(string signature) => Regex.Replace(signature, @"\s*=\s*[^;)]+", "");

    // Delphi's names: the unsuffixed (UNICODE) functions and structures, T/P names of the structures. A name
    // another unit declares already (or the RTL's, DelphiSkip) is not made: the report lists it.
    void EmitDelphi()
    {
        if (C.DelphiUnit.Length == 0) return;
        var taken = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var other in units.Values) taken.UnionWith(other.Idents);
        foreach (var names in pointers.Values) taken.UnionWith(names.Keys);
        taken.UnionWith(C.DelphiSkip);
        var outFull = Path.GetFullPath(Path.Combine(C.Root, C.Output));
        foreach (var scan in C.DelphiSkipScan)
        {
            var full = Path.Combine(C.Root, scan);
            var files = File.Exists(full) ? new[] { full } : Directory.Exists(full)
                ? Directory.EnumerateFiles(full, "*.*", SearchOption.AllDirectories).ToArray() : Array.Empty<string>();
            foreach (var file in files)
            {
                var ext = Path.GetExtension(file).ToLowerInvariant();
                if (ext is not (".pas" or ".pp" or ".inc") || Path.GetFullPath(file).StartsWith(outFull, StringComparison.OrdinalIgnoreCase)
                    || file.Contains("wininc")
                    || C.DelphiSkipScanExclude.Any(x => Path.GetFullPath(Path.Combine(C.Root, x)).Equals(Path.GetFullPath(file), StringComparison.OrdinalIgnoreCase))) continue;
                foreach (Match m in Regex.Matches(File.ReadAllText(file), @"(?m)^\s*([TP][A-Za-z0-9_]*)\s*=(?!=)"))
                    taken.Add(m.Groups[1].Value);
            }
        }
        foreach (var keep in C.DelphiKeep) taken.Remove(keep);
        var d = U(C.DelphiUnit);
        int skipped = 0;
        // quiet: a name commonly there already (a pointer type of the same structure) is not reported
        bool Take(string n, bool quiet = false)
        {
            if (taken.Contains(n) || Reserved.Contains(n) || RtlNames.Contains(n))
            {
                skipped++;
                if (!quiet) report.AppendLine($"delphi: {n} not made (declared already)");
                return false;
            }
            taken.Add(n); d.Idents.Add(n);
            return true;
        }
        foreach (var (name, unit) in structsEmitted)
        {
            var target = Ident(name);
            var plain = name;
            if (name.EndsWith('W') && (allMetaNames.Contains(name[..^1] + "A") || IsUnsuffixed(name)))
            {
                plain = name[..^1];
                if (Take(plain)) d.Aliases.Add((plain, $"  {plain} = {target};", new()));
            }
            if (plain.StartsWith('_')) continue;
            d.Uses.Add(unit);
            // TWndClassEx (Pascal ignores case), and without the underscores as Delphi writes them
            // (SECURITY_ATTRIBUTES: TSecurityAttributes)
            // and the W name's (TLogFontW) beside the unsuffixed one's (TLogFont)
            var stems = new List<string> { plain, plain.Replace("_", ""), name, name.Replace("_", "") };
            // a structure named like its function has a _ behind (PRINTDLGW_ beside PrintDlgW); PRINTDLG itself would
            // hide PrintDlg, but TPrintDlg does not
            if (name.EndsWith("W_") && allMetaNames.Contains(name[..^2] + "A")) stems.Add(name[..^2]);
            foreach (var stem in stems.Distinct())
            {
                var tName = "T" + stem;
                if (Take(tName, stem != plain && stem != name)) d.Aliases.Add((tName, $"  {tName} = {target};", new()));
                var pName = "P" + stem;
                if (Take(pName, true)) d.Aliases.Add((pName, $"  {pName} = ^{target};", new()));
            }
        }
        foreach (var (stem, meta) in C.DelphiNames)
        {
            var found = structsEmitted.FirstOrDefault(s => s.Item1 == meta);
            if (found.Item1 == null) { report.AppendLine($"delphi: {stem} -> {meta}: no such structure"); continue; }
            d.Uses.Add(found.Item2);
            if (Take("T" + stem)) d.Aliases.Add(("T" + stem, $"  T{stem} = {Ident(meta)};", new()));
            if (Take("P" + stem, true)) d.Aliases.Add(("P" + stem, $"  P{stem} = ^{Ident(meta)};", new()));
        }
        foreach (var entry in C.DelphiTags)
        {
            var equals = entry.IndexOf('=');
            var tag = equals < 0 ? entry : entry[..equals];
            // tagMSG, _OVERLAPPED, _tagOLECMD: the structure is what is behind the prefix
            var meta = equals < 0 ? Regex.Replace(tag, "^_?(tag)?", "") : entry[(equals + 1)..];
            // a structure renamed for its function has a _ behind (tagTRACKMOUSEEVENT: TRACKMOUSEEVENT_)
            var found = structsEmitted.FirstOrDefault(s => s.Item1.Equals(meta, StringComparison.OrdinalIgnoreCase)
                || s.Item1.Equals(meta + "_", StringComparison.OrdinalIgnoreCase));
            if (found.Item1 == null) { report.AppendLine($"delphi: {tag} -> {meta}: no such structure"); continue; }
            d.Uses.Add(found.Item2);
            if (Take(tag)) d.Aliases.Add((tag, $"  {tag} = {Ident(found.Item1)};", new()));
        }
        var fnTaken = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var fh in functions) fnTaken.Add(R.GetString(R.GetMethodDefinition(fh).Name));
        // the listed names that are not functions or structures: callbacks, interfaces, pointers, constants
        foreach (var plain in C.Unsuffixed)
        {
            var wide = plain + "W";
            if (fnTaken.Contains(wide) || d.Idents.Contains(plain)) continue;
            var home = units.Values.FirstOrDefault(u => u.Idents.Contains(wide))?.Name
                ?? pointers.FirstOrDefault(p => p.Value.ContainsKey(wide)).Key;
            if (home == null) { report.AppendLine($"delphi: {plain}: no {wide}"); continue; }
            if (!Take(plain)) continue;
            d.Uses.Add(home);
            if (U(home).Consts.Any(c => Regex.IsMatch(c, @"^\s*" + wide + @"\s*[:=]", RegexOptions.IgnoreCase)))
                d.Consts.Add($"  {plain} = {wide};");
            else
                d.Aliases.Add((plain, $"  {plain} = {wide};", new()));
        }
        List<Dictionary<string, string>> ListedForms(MethodDefinition md)
        {
            var listed = R.GetString(md.Name);
            if (C.DelphiParamTypes.TryGetValue(listed, out var given)) return given;
            return IsAnsi(md) && listed.EndsWith('A') && C.DelphiParamTypes.TryGetValue(listed[..^1] + "W", out var wide)
                ? wide.ConvertAll(f => f.ToDictionary(p => p.Key,
                    p => Regex.Replace(p.Value.Replace("PWideChar", "PAnsiChar"), "(?<=[A-Z])W$", "A")))
                : null;
        }
        // the function and, when it differs, Delphi's form beside it (both overload: this unit's name hides the
        // namespace unit's)
        void Both(string declName, MethodDefinition md, MethodSignature<Ty> sig, string tail)
        {
            var plainSig = Signature(md, sig, d.Name, false, out var isFn, d.Uses);
            delphiForm = true;
            var delphiSig = Signature(md, sig, d.Name, false, out _, d.Uses);
            delphiForm = false;
            // every reference a pointer (GetMonitorInfo(M, @Info), as Delphi declares some): @x and nil go here
            pointerForm = true;
            var pointerSig = Signature(md, sig, d.Name, false, out _, d.Uses);
            pointerForm = false;
            delphiForm = bufferPointers = true;
            var mixedSig = Signature(md, sig, d.Name, false, out _, d.Uses);
            optionalPointers = true;
            var mixedNilSig = Signature(md, sig, d.Name, false, out _, d.Uses);
            bufferPointers = false;
            var delphiNilSig = Signature(md, sig, d.Name, false, out _, d.Uses);
            delphiForm = optionalPointers = false;
            var kind = isFn ? "function" : "procedure";
            // overload always: the RTL's routines of the name stay callable beside it (SysUtils'
            // GetEnvironmentVariable(Name): string), as Delphi's Winapi.Windows and SysUtils are.
            // Forms that differ only in their defaults are one
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            var forms = new List<string> { plainSig, delphiSig, delphiNilSig, pointerSig, mixedSig, mixedNilSig };
            // (listed for the W function: the A one beside it has the form too, with its characters)
            foreach (var types in ListedForms(md) ?? new())
            {
                pointerForm = true; paramTypes = types;
                forms.Add(Signature(md, sig, d.Name, false, out _, d.Uses));
                pointerForm = false; paramTypes = null;
            }
            foreach (var form in forms)
                // the parameters decide (forms differing only in the result cannot overload)
                if (seen.Add(Regex.Replace(NoDefaults(form), @"\)\s*:[^)]*$|^:.*$", ")")))
                    d.Functions.Add($"{kind} {Ident(declName)}{form}; overload; {tail}");
        }
        // the constants renamed for a function (EXTTEXTOUT_): Delphi's Winapi.Windows spells them _EXTTEXTOUT
        foreach (var renamed in renamedForFunction)
            if (Take("_" + renamed)) d.Consts.Add($"  _{renamed} = {renamed}_;");
        // Delphi's form of the functions without an A/W pair (WriteFile, ReadFile): under their own name
        // constant names: a function of the same name is hidden by the constant in a unit that uses both; the Delphi
        // unit declares the function again, after them (none since the constants are renamed: ENDDOC_ and EndDoc)
        var constNames = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var other in units.Values)
            foreach (var c in other.Consts)
            {
                var m = Regex.Match(c, @"^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=");
                if (m.Success) constNames.Add(m.Groups[1].Value);
            }
        var unicodeSet = new HashSet<MethodDefinitionHandle>(unicodeFunctions);
        foreach (var mh in functions)
        {
            if (unicodeSet.Contains(mh)) continue;
            var md = R.GetMethodDefinition(mh);
            var name = R.GetString(md.Name);
            if (HasPlainFunction(name)) continue;
            var sig = md.DecodeSignature(M.P, null);
            if (sig.Header.CallingConvention == SignatureCallingConvention.VarArgs) continue;
            var plainSig = Signature(md, sig, d.Name, false, out _, new HashSet<string>());
            delphiForm = true;
            var delphiSig = Signature(md, sig, d.Name, false, out _, new HashSet<string>());
            delphiForm = false;
            pointerForm = true;
            var pointerSig = Signature(md, sig, d.Name, false, out _, new HashSet<string>());
            pointerForm = false;
            if ((NoDefaults(plainSig) == NoDefaults(delphiSig) && NoDefaults(plainSig) == NoDefaults(pointerSig) && !constNames.Contains(name)
                && ListedForms(md) == null)
                || d.Idents.Contains(name)) continue;
            if (constNames.Contains(name)) report.AppendLine($"delphi: {name} declared again (a constant of that name hides it)");
            d.Idents.Add(name);
            d.Uses.Add(UnitOf(R.GetString(R.GetTypeDefinition(md.GetDeclaringType()).Namespace)));
            Both(name, md, sig, "stdcall; " + External(md));
        }
        foreach (var mh in unicodeFunctions)
        {
            var md = R.GetMethodDefinition(mh);
            var name = R.GetString(md.Name);
            var plain = name[..^1];
            // the W name's Delphi forms too (EnumFontFamiliesExW(DC, @LogFont, ...)), when they differ
            {
                var wSig = Signature(md, md.DecodeSignature(M.P, null), d.Name, false, out _, new HashSet<string>());
                delphiForm = true;
                var wDelphi = Signature(md, md.DecodeSignature(M.P, null), d.Name, false, out _, new HashSet<string>());
                delphiForm = false;
                pointerForm = true;
                var wPointer = Signature(md, md.DecodeSignature(M.P, null), d.Name, false, out _, new HashSet<string>());
                pointerForm = false;
                if ((ListedForms(md) != null || !(NoDefaults(wSig) == NoDefaults(wDelphi) && NoDefaults(wSig) == NoDefaults(wPointer)))
                    && !d.Idents.Contains(name))
                {
                    d.Idents.Add(name);
                    Both(name, md, md.DecodeSignature(M.P, null), "stdcall; " + External(md));
                }
            }
            // a function may hide another unit's constant or type of its name (GDI's escape EXTTEXTOUT, Shell's
            // URLIS): the Delphi unit comes after them, and code calls the function (Delphi's Winapi.Windows has it)
            if (d.Idents.Contains(plain) || C.DelphiSkip.Contains(plain, StringComparer.OrdinalIgnoreCase) || fnTaken.Contains(plain))
            {
                skipped++; report.AppendLine($"delphi: {plain} not made (a function of that name exists)"); continue;
            }
            if (taken.Contains(plain)) report.AppendLine($"delphi: {plain} hides another unit's constant or type");
            d.Idents.Add(plain);
            var sig = md.DecodeSignature(M.P, null);
            if (sig.Header.CallingConvention == SignatureCallingConvention.VarArgs) continue;
            var ns = R.GetString(R.GetTypeDefinition(md.GetDeclaringType()).Namespace);
            d.Uses.Add(UnitOf(ns));
            Both(plain, md, sig, "stdcall; " + External(md));
        }
        report.AppendLine($"delphi: {d.Aliases.Count} type names, {d.Functions.Count} functions, {skipped} not made");
    }

    // ----- writing -----

    /// A type whose name a constant, enum member or function of the same unit
    /// also uses (Pascal is case-insensitive) is renamed to <name>_.
    readonly HashSet<string> fnNames = new(StringComparer.OrdinalIgnoreCase);   // "<unit>|<function>"
    // every function's name, and a W function's name without the W where the Delphi unit declares that
    readonly HashSet<string> anyFnNames = new(StringComparer.OrdinalIgnoreCase);
    // the constants given a _ for a function of another unit (the Delphi unit has Delphi's spelling of them: _NAME)
    readonly List<string> renamedForFunction = new();

    void RenameClashingTypes()
    {
        foreach (var mh in functions)
        {
            var md = R.GetMethodDefinition(mh);
            fnNames.Add(UnitOf(R.GetString(R.GetTypeDefinition(md.GetDeclaringType()).Namespace)) + "|" + R.GetString(md.Name));
            var fn = R.GetString(md.Name);
            anyFnNames.Add(fn);
            if (C.DelphiUnit.Length > 0 && HasPlainFunction(fn)) anyFnNames.Add(fn[..^1]);
        }
        var values = new Dictionary<string, HashSet<string>>(StringComparer.OrdinalIgnoreCase);
        HashSet<string> V(string ns) { if (!values.TryGetValue(ns, out var x)) values[ns] = x = new(StringComparer.OrdinalIgnoreCase); return x; }
        foreach (var fh in constants) { var f = R.GetFieldDefinition(fh); V(R.GetString(R.GetTypeDefinition(f.GetDeclaringType()).Namespace)).Add(R.GetString(f.Name)); }
        foreach (var mh in functions) { var md = R.GetMethodDefinition(mh); V(R.GetString(R.GetTypeDefinition(md.GetDeclaringType()).Namespace)).Add(R.GetString(md.Name)); }
        foreach (var h in types)
            if (M.KindOf(h) == Kind.Enum)
                foreach (var fh in R.GetTypeDefinition(h).GetFields())
                {
                    var f = R.GetFieldDefinition(fh);
                    if ((f.Attributes & FieldAttributes.Static) != 0) V(M.Namespace(h)).Add(R.GetString(f.Name));
                }
        foreach (var h in types)
        {
            var name = NameOf(h);
            if (TypedefMap.ContainsKey(name)) continue;
            if ((M.KindOf(h) != Kind.Enum && V(M.Namespace(h)).Contains(name)) || fnNames.Contains(UnitOf(M.Namespace(h)) + "|" + name))
            {
                pasName[h] = name + "_";
                report.AppendLine($"renamed type {name} -> {name}_ (a constant or function has the same name)");
            }
            // as the constants: Shell's URLIS and UrlIs (UrlIsW without the W)
            else if (anyFnNames.Contains(name))
            {
                pasName[h] = name + "_";
                report.AppendLine($"renamed type {name} -> {name}_ (a function of another unit has the same name)");
            }
            else if (RtlNames.Contains(name))
            {
                pasName[h] = name + "_";
                report.AppendLine($"renamed type {name} -> {name}_ (would hide the RTL's {name})");
            }
        }
    }

    public void Write(string outDir)
    {
        RenameClashingTypes();
        EmitTypes();
        EmitConstants();
        EmitFunctions();
        // before the pointer types: its pointer form asks for more of them
        EmitDelphi();
        if (unknownLibraries.Count > 0)
            throw new InvalidOperationException("win32gen.json's windowsLibraries has neither in \"always\" nor in \"notAlways\": " + string.Join(", ", unknownLibraries));
        report.AppendLine("delayed: " + string.Join(", ", delayedLibraries.Select(d => $"{d.Key} {d.Value}")));
        // pointer types land in the unit of their base type
        foreach (var (home, names) in pointers)
        {
            var u = U(home);
            foreach (var pn in names.Keys.OrderBy(n => n.Length).ThenBy(n => n, StringComparer.Ordinal))
            {
                if (!Claim(u, pn, "pointer")) continue;
                u.Aliases.Add((pn, $"  {pn} = ^{ptrBase[pn]};", new()));
            }
        }
        U(TypesUnit);

        // unit graph. Namespaces whose types refer to each other (UI.WindowsAndMessaging,
        // UI.Shell, System.Com, ...) cannot be units that use each other. Their type
        // declarations move to one shared unit, Win32.Core.<name>; each namespace unit
        // keeps its constants and functions and re-exports its types as aliases of the
        // shared ones, so `uses Win32.UI.WindowsAndMessaging` still gives MSG and HWND.
        foreach (var u in units.Values)
            foreach (var s in new[] { u.Uses, u.TypeUses }) { s.Remove(u.Name); s.Add(TypesUnit); s.Add("System.Internal.SharedTypes"); s.Remove(""); }
        foreach (var u in units.Values) { u.TypeUses.Remove(TypesUnit); u.TypeUses.Remove("System.Internal.SharedTypes"); }
        var sccs = Tarjan(units.Keys.ToList(), n => units[n].Uses.Concat(units[n].TypeUses).Where(units.ContainsKey));
        var merged = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);   // member -> shared unit
        var final = new Dictionary<string, UnitText>(StringComparer.OrdinalIgnoreCase);
        foreach (var u in units.Values) final[u.Name] = u;
        int reexports = 0;
        foreach (var scc in sccs.Where(s => s.Count > 1))
        {
            var head = scc.OrderBy(n => n.Length).ThenBy(n => n, StringComparer.Ordinal).First();
            var core = new UnitText { Name = C.UnitPrefix + ".Core." + head.Substring(head.LastIndexOf('.') + 1) };
            core.Uses.Add(TypesUnit); core.Uses.Add("System.Internal.SharedTypes");
            final[core.Name] = core;
            report.AppendLine($"shared types ({core.Name}): " + string.Join(", ", scc.OrderBy(n => n, StringComparer.Ordinal)));
            foreach (var n in scc)
            {
                merged[n] = core.Name;
                var u = units[n];
                core.Uses.UnionWith(u.TypeUses);
                core.Aliases.AddRange(u.Aliases); core.Forwards.AddRange(u.Forwards);
                core.Records.AddRange(u.Records); core.Interfaces.AddRange(u.Interfaces);
                var names = u.Aliases.Concat(u.Records).Concat(u.Interfaces)
                    .Select(x => Regex.Match(x.text, @"(?m)^\s{2}(&?[A-Za-z_]\w*)\s*=").Groups[1].Value)
                    .Where(x => x != "").ToList();
                u.Aliases.Clear(); u.Forwards.Clear(); u.Records.Clear(); u.Interfaces.Clear();
                foreach (var nm in names)
                    u.Aliases.Add((nm, $"  {nm} = {core.Name}.{nm};", new()));
                reexports += names.Count;
                u.Uses.Add(core.Name);
            }
        }
        foreach (var u in final.Values)
        {
            u.Uses.UnionWith(u.TypeUses);
            // inside a cycle every member's types come from the shared unit
            bool inCycle = merged.ContainsKey(u.Name) || merged.ContainsValue(u.Name);
            var mapped = u.Uses.Select(x => inCycle && merged.TryGetValue(x, out var m) ? m : x)
                .Where(x => !x.Equals(u.Name, StringComparison.OrdinalIgnoreCase)).ToList();
            u.Uses.Clear(); u.Uses.UnionWith(mapped);
        }
        Directory.CreateDirectory(outDir);
        foreach (var old in Directory.GetFiles(outDir, C.UnitPrefix + ".*.pas")) File.Delete(old);
        int nTypes = 0, nFuncs = 0, nConsts = 0;
        foreach (var u in final.Values)
        {
            var uses = u.Uses.Where(x => !x.Equals(u.Name, StringComparison.OrdinalIgnoreCase))
                .Distinct(StringComparer.OrdinalIgnoreCase).OrderBy(x => x == "System.Internal.SharedTypes" ? "" : x, StringComparer.Ordinal).ToList();
            var sb = new StringBuilder();
            sb.AppendLine($"unit {u.Name};");
            sb.AppendLine();
            sb.AppendLine($"{{ Generated by win32gen from Microsoft.Windows.SDK.Win32Metadata {Version}.");
            sb.AppendLine($"  Do not edit: change tools\\win32gen\\win32gen.json and run tools\\win32gen. }}");
            sb.AppendLine();
            // the bindings are part of the RTL (the rtl package): compiled with the RTL's options, not the
            // platform's unleashed profile, so they say their own mode
            sb.AppendLine("{$mode objfpc}{$H+}");
            sb.AppendLine("{$modeswitch advancedrecords}");
            // records, pointers, enums: no RTTI of their own (thousands, all exported from the rtlwin package) - a unit that
            // needs one (TypeInfo, a record holding one) writes a private copy
            sb.AppendLine("{$LAZYRTTI ON}");
            sb.AppendLine();
            sb.AppendLine("interface");
            sb.AppendLine();
            if (uses.Count > 0) { sb.AppendLine("uses"); sb.AppendLine("  " + string.Join(", ", uses) + ";"); sb.AppendLine(); }
            sb.AppendLine("{$PACKRECORDS C}");
            sb.AppendLine();
            var aliases = OrderAliases(u.Aliases);
            if (aliases.Count + u.Forwards.Count + u.Records.Count + u.Interfaces.Count > 0)
            {
                sb.AppendLine("type");
                foreach (var a in aliases) sb.AppendLine(a);
                foreach (var f in u.Forwards) sb.AppendLine(f);
                foreach (var r in OrderRecords(u.Records)) sb.AppendLine(r);
                foreach (var i in OrderRecords(u.Interfaces)) sb.AppendLine(i);
                sb.AppendLine();
            }
            if (u.Consts.Count > 0)
            {
                sb.AppendLine("const");
                foreach (var c in u.Consts) sb.AppendLine(c);
                sb.AppendLine();
            }
            foreach (var f in u.Functions) sb.AppendLine(f);
            sb.AppendLine();
            sb.AppendLine("implementation");
            sb.AppendLine();
            sb.AppendLine("end.");
            File.WriteAllText(Path.Combine(outDir, u.Name + ".pas"), sb.ToString().Replace("\r\n", "\n").Replace("\n", "\r\n"), new UTF8Encoding(false));
            nTypes += aliases.Count + u.Records.Count + u.Interfaces.Count; nFuncs += u.Functions.Count; nConsts += u.Consts.Count;
        }
        // unit list in dependency order (for the package and the build)
        var order = TopoUnits(final);
        // hand-written units (SDK macros): copied as they are, after the generated ones
        foreach (var hw in C.HandWritten)
        {
            var src = Path.Combine(C.Root, hw);
            File.Copy(src, Path.Combine(outDir, Path.GetFileName(src)), true);
            order.Add(Path.GetFileNameWithoutExtension(src));
        }
        File.WriteAllLines(Path.Combine(outDir, "units.txt"), order);
        // F1's table: a name and its page (learn.microsoft.com/windows/win32/ left off where it starts so); a W
        // function's page for its Delphi name too (CreateFile: CreateFileW's)
        const string docBase = "https://learn.microsoft.com/windows/win32/";
        foreach (var (n, url) in docs.ToList())
            if (n.EndsWith('W') && n.Length > 1 && !docs.ContainsKey(n[..^1])) docs[n[..^1]] = url;
        File.WriteAllText(Path.Combine(outDir, "win32-docs.txt"), string.Concat(docs.Select(d =>
            d.Key + "\t" + (d.Value.StartsWith(docBase) ? d.Value[docBase.Length..] : d.Value) + "\r\n")), new UTF8Encoding(false));
        // the units are part of the rtl package (as Delphi's rtl holds Winapi.*): its contains list includes
        // this fragment, in dependency order
        File.WriteAllText(Path.Combine(outDir, "win32.inc"), "{ Generated by win32gen: the Windows API bindings rtl.fpk contains }\r\n  " +
            string.Join(",\r\n  ", order) + "\r\n");
        if (C.WindowsLibraries.Include.Length > 0)
            File.WriteAllText(Path.Combine(C.Root, C.WindowsLibraries.Include), C.WindowsLibraries.Pascal(), new UTF8Encoding(false));
        var oldDpk = Path.Combine(outDir, "winapi.dpk");
        if (File.Exists(oldDpk)) File.Delete(oldDpk);
        nTypes -= reexports;
        var head2 = $"win32gen: {final.Count} units, {nTypes} types, {nFuncs} functions, {nConsts} constants, metadata {Version}";
        File.WriteAllText(Path.Combine(outDir, "win32gen.report.txt"), head2 + "\r\n" + report.ToString().Replace("\r\n", "\n").Replace("\n", "\r\n"));
        Console.WriteLine(head2);
        UnitsInOrder = order;
    }

    public List<string> UnitsInOrder;

    List<string> TopoUnits(Dictionary<string, UnitText> final)
    {
        var res = new List<string>();
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        void Go(string n)
        {
            if (!seen.Add(n)) return;
            foreach (var d in final[n].Uses) { var m = d; if (final.ContainsKey(m)) Go(m); }
            res.Add(n);
        }
        foreach (var n in final.Keys.OrderBy(x => x, StringComparer.Ordinal)) Go(n);
        return res;
    }

    // scalar aliases: those that name another alias of this unit come after it
    static List<string> OrderAliases(List<(string name, string text, HashSet<string> deps)> items)
    {
        var names = new HashSet<string>(items.Select(i => i.name), StringComparer.OrdinalIgnoreCase);
        var res = new List<string>();
        var done = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var byName = items.GroupBy(i => i.name, StringComparer.OrdinalIgnoreCase).ToDictionary(g => g.Key, g => g.First(), StringComparer.OrdinalIgnoreCase);
        void Go(string n)
        {
            if (!done.Add(n)) return;
            var it = byName[n];
            var rhs = it.text.Substring(it.text.IndexOf('=') + 1).Trim().TrimEnd(';').TrimStart('^');
            if (names.Contains(rhs) && !it.text.Contains('^')) Go(rhs);
            res.Add(it.text);
        }
        // non-pointer aliases first (in dependency order), then pointers
        foreach (var i in items.Where(i => !i.text.Contains('^'))) Go(i.name);
        foreach (var i in items.Where(i => i.text.Contains('^'))) Go(i.name);
        return res;
    }

    // records and callbacks: by-value dependencies first
    static List<string> OrderRecords(List<(string name, string text, HashSet<string> deps)> items)
    {
        var byName = items.GroupBy(i => i.name, StringComparer.OrdinalIgnoreCase).ToDictionary(g => g.Key, g => g.First(), StringComparer.OrdinalIgnoreCase);
        var res = new List<string>();
        var state = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        void Go(string n)
        {
            if (state.TryGetValue(n, out var s)) return;
            state[n] = 1;
            foreach (var d in byName[n].deps) if (byName.ContainsKey(d)) Go(d);
            state[n] = 2;
            res.Add(byName[n].text);
        }
        foreach (var i in items) Go(i.name);
        return res;
    }

    static List<List<string>> Tarjan(List<string> nodes, Func<string, IEnumerable<string>> edges)
    {
        int index = 0;
        var idx = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        var low = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        var on = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var stack = new Stack<string>();
        var res = new List<List<string>>();
        void Strong(string v)
        {
            idx[v] = low[v] = index++;
            stack.Push(v); on.Add(v);
            foreach (var w in edges(v))
            {
                if (!idx.ContainsKey(w)) { Strong(w); low[v] = Math.Min(low[v], low[w]); }
                else if (on.Contains(w)) low[v] = Math.Min(low[v], idx[w]);
            }
            if (low[v] == idx[v])
            {
                var c = new List<string>();
                string w;
                do { w = stack.Pop(); on.Remove(w); c.Add(w); } while (!w.Equals(v, StringComparison.OrdinalIgnoreCase));
                res.Add(c);
            }
        }
        foreach (var n in nodes) if (!idx.ContainsKey(n)) Strong(n);
        return res;
    }

}

static class Program
{
    static int Main(string[] args)
    {
        var asm = Assembly.GetExecutingAssembly();
        string Meta(string key) => asm.GetCustomAttributes<AssemblyMetadataAttribute>().First(a => a.Key == key).Value;
        var configPath = args.Length > 0 ? args[0] : Path.Combine(AppContext.BaseDirectory, "..", "..", "..", "win32gen.json");
        configPath = Path.GetFullPath(configPath);
        var root = Path.GetFullPath(Path.Combine(Path.GetDirectoryName(configPath), "..", ".."));
        var cfg = JsonSerializer.Deserialize<Config>(File.ReadAllText(configPath), new JsonSerializerOptions { PropertyNameCaseInsensitive = true, ReadCommentHandling = JsonCommentHandling.Skip });
        cfg.Root = root;
        var winmd = Meta("Win32Metadata");
        using var fs = File.OpenRead(winmd);
        using var pe = new PEReader(fs);
        var m = new Win32Gen.Meta(pe.GetMetadataReader());
        var g = new Gen(m, cfg, Meta("Win32MetadataVersion"));
        g.Collect();
        g.Write(Path.Combine(root, cfg.Output));
        return 0;
    }
}
