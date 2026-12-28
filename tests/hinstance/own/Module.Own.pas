/// <summary>A unit with a resource of its own, in a package or in the program or library itself: what HInstance,
/// MainInstance and ProgramInstance are to it.</summary>
unit Module.Own;

interface

{$REGION 'uses'}
uses
  System.Classes;
{$ENDREGION}

type
  { found by name in a loaded package: its ToString is ModuleReport }
  TModuleReporter = class(TPersistent)
  public
    function ToString: string; override;
  end;

{ a line for each thing: the module's file name, or the text of the resource }
function ModuleReport: string;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils,
  System.TypInfo,
  System.Rtti,
  Vcl.Forms;
{$ENDREGION}

type
  TKept = class
  end;

  TTracked = record
    Count: Integer;
    class operator Initialize(out ADest: TTracked);
  end;

class operator TTracked.Initialize(out ADest: TTracked);
begin
  ADest.Count := 0;
end;

function NameOf(AModule: HMODULE): string;
begin
  Result := if AModule = 0 then 'none' else ExtractFileName(GetModuleName(AModule));
end;

function ResourceText: string;
begin
  if FindResource(HInstance, 'OWNTEXT', RT_RCDATA) = 0 then
    Exit('not found');
  var Resource := autofree TResourceStream.Create(HInstance, 'OWNTEXT', RT_RCDATA);
  var Bytes: TBytes;
  SetLength(Bytes, Resource.Size);
  Resource.ReadBuffer(Bytes[0], Length(Bytes));
  Result := TEncoding.UTF8.GetString(Bytes).Trim;
end;

{ the platform's window classes: the program's, or the library's that has a platform of its own }
function WindowModule: string;
begin
  var Form := autofree TForm.CreateNew(nil);
  Form.HandleNeeded;
  Result := NameOf(GetClassLongPtr(Form.Handle, GCLP_HMODULE));
end;

function KindName(AKind: TTypeKind): string;
begin
  case AKind of
    tkRecord, tkMRecord:
      Result := 'record';
  else
    Result := 'other';
  end;
end;

function ModuleReport: string;
begin
  Result := 'HInstance ' + NameOf(HInstance) + sLineBreak +
    'SysInit ' + NameOf(SysInit.HInstance) + sLineBreak +
    'class ' + NameOf(FindClassHInstance(TKept)) + sLineBreak +
    'MainInstance ' + NameOf(MainInstance) + sLineBreak +
    'ProgramInstance ' + NameOf(ProgramInstance) + sLineBreak +
    'resource ' + ResourceText + sLineBreak +
    'window ' + WindowModule + sLineBreak +
    'kind ' + KindName(PTypeInfo(TypeInfo(TTracked)).Kind);
end;

function TModuleReporter.ToString: string;
begin
  Result := ModuleReport;
end;

initialization
  RegisterClass(TModuleReporter);

end.
