program host;
{ links the RTL's packages and apipkg, loads the others while it runs }
uses
  {$IFDEF WITH_CTHREADS}cthreads,{$ENDIF}
  System.SysUtils, System.Classes, System.TypInfo, System.Types, PkgApi;

var
  Failures: Integer;

procedure Expect(const AWhat, AGot, AWanted: string);
begin
  if AGot = AWanted then
    WriteLn('ok   ', AWhat)
  else
  begin
    WriteLn('FAIL ', AWhat, ': "', AGot, '" <> "', AWanted, '"');
    Inc(Failures);
  end;
end;
procedure Check(const AWhat: string; AOk: Boolean);
begin
  Expect(AWhat, BoolToStr(AOk, True), 'True');
end;

type
  TWorker = class(TThread)
  public
    Command, Done: PRTLEvent;
    Text: string;
    Task: TFunc<string>;
    constructor Create;
    function Run(const ATask: TFunc<string>): string;
  protected
    procedure Execute; override;
  end;
constructor TWorker.Create;
begin
  Command := RTLEventCreate;
  Done := RTLEventCreate;
  inherited Create(False);
end;
function TWorker.Run(const ATask: TFunc<string>): string;
begin
  Task := ATask;
  RTLEventSetEvent(Command);
  RTLEventWaitFor(Done);
  Result := Text;
end;
procedure TWorker.Execute;
begin
  repeat
    RTLEventWaitFor(Command);
    if not Assigned(Task) then
      Break;
    try
      Text := Task();
    except
      on E: Exception do
        Text := 'unexpected ' + E.ClassName + ' ' + E.Message;
    end;
    RTLEventSetEvent(Done);
  until False;
end;

function CountTwice: string;
begin
  Result := Counter().ToString;
  Result := Result + Counter().ToString;
end;

function Talk: string;
begin
  var Plugin := Plugins[High(Plugins)].Create(nil);
  try
    Result := Plugin.Speak;
    var Speaker: ISpeaker := nil;
    if Supports(Plugin, ISpeaker, Speaker) then
      Result := Result + '|' + Speaker.Speak;
    Speaker := nil;
    try
      Plugin.Fail('boom');
    except
      on E: EPlugin do
        Result := Result + '|' + E.ClassName + ' ' + E.Message;
    end;
  finally
    Plugin.Free;
  end;
end;

function LoadError(const AName: string): string;
begin
  Result := 'loaded';
  try
    LoadPackage(AName);
  except
    on E: EPackageError do
      Result := E.Message;
  end;
end;

const
  Speech = 'top low plugin|top low plugin|ETop boom top low plugin';
begin
  var Folder := ExtractFilePath(ParamStr(0));
  Check('the RTL is a package', FindClassHInstance(TComponent) <> 0);
  Expect('its name', ExtractFileName(GetModuleName(FindClassHInstance(TComponent))), 'librtl.so');
  Check('the program is 0', FindClassHInstance(TWorker) = 0);
  Expect('the program''s name', GetModuleName(0), ParamStr(0));
  var Early := TWorker.Create;
  Expect('a thread', Early.Run(function: string begin Result := 'ran' end), 'ran');
  for var Round := 1 to 3 do
  begin
    Trace := '';
    Plugins := nil;
    Check('class is not there', GetClass('TTopPlugin') = nil);
    { toppkg requires lowpkg: that one is initialized with it }
    var Top := LoadPackage(if Odd(Round) then 'libtoppkg.so' else Folder + 'libtoppkg.so');
    Expect('initialized, the required one first', Trace, 'low;top;');
    var Low := GetModuleHandle('liblowpkg.so');
    Check('required one is mapped', Low <> 0);
    Expect('module of a class', GetModuleName(FindClassHInstance(FindClass('TTopPlugin'))), Folder + 'libtoppkg.so');
    Check('and of its base', (FindClassHInstance(FindClass('TLowPlugin')) = Low) and
      (FindClassHInstance(Plugins[1]) = Top));
    var Plugin := Plugins[High(Plugins)].Create(nil);
    var Same: TObject := Plugin;
    Check('is', (Same is TPlugin) and (Same is TComponent) and Same.InheritsFrom(FindClass('TLowPlugin')));
    Expect('as', (Same as TPlugin).Speak, 'top low plugin');
    Expect('class of the parent', Plugin.ClassParent.ClassName, 'TLowPlugin');
    SetOrdProp(Plugin, 'Number', 7);
    Expect('published property', GetOrdProp(Plugin, 'Number').ToString, '7');
    Plugin.Free;
    Expect('threadvar here', CountTwice, '12');
    Expect('in a thread that was running', Early.Run(CountTwice), '12');
    var Late := TWorker.Create;
    Expect('in a later thread', Late.Run(CountTwice), '12');
    Expect('exceptions by type', Talk, Speech);
    Expect('the same in the earlier thread', Early.Run(Talk), Speech);
    Expect('the same in the later thread', Late.Run(Talk), Speech);
    Late.Task := nil;
    RTLEventSetEvent(Late.Command);
    Late.WaitFor;
    Late.Free;
    var Stream := TResourceStream.Create(FindClassHInstance(Plugins[0]), 'GREETING', RT_RCDATA);
    var Bytes: TBytes;
    SetLength(Bytes, Stream.Size);
    Stream.ReadBuffer(Bytes[0], Length(Bytes));
    Stream.Free;
    Expect('resource of a package', TEncoding.UTF8.GetString(Bytes), '안녕');
    var Text := '';
    try
      TResourceStream.Create(FindClassHInstance(Plugins[1]), 'GREETING', RT_RCDATA).Free;
      Text := 'found';
    except
      on E: EResNotFound do
        Text := 'EResNotFound';
    end;
    Expect('not in the other package', Text, 'EResNotFound');
    { held twice }
    var Again := LoadPackage('libtoppkg.so');
    Check('loaded again', Again = Top);
    Trace := '';
    Plugins := nil;
    UnloadPackage(Top);
    UnloadPackage(Top);
    Expect('finalized, the required one last', Trace, '~top;~low;');
    Check('unmapped', (GetModuleHandle('libtoppkg.so') = 0) and (GetModuleHandle('liblowpkg.so') = 0));
    Check('classes gone', (GetClass('TTopPlugin') = nil) and (GetClass('TLowPlugin') = nil));
  end;
  Trace := '';
  var Text := '';
  try
    LoadPackage('libbadpkg.so');
  except
    on E: EPlugin do
      Text := E.Message;
  end;
  Expect('a failing initialization', Text, 'cannot start');
  Expect('rolled back', Trace, 'first;~first;');
  Check('and unmapped', GetModuleHandle('libbadpkg.so') = 0);
  Text := LoadError('libnothing.so');
  WriteLn('     ', Text);
  Check('no such package', Text.Contains('Could not load package libnothing.so') and Text.Contains('No such file'));
  Trace := '';
  Text := LoadError('libneedpkg.so');
  WriteLn('     ', Text);
  Check('a missing requirement is named', Text.Contains('libneedpkg.so') and Text.Contains('libgonepkg.so'));
  Expect('nothing ran', Trace, '');
  Text := LoadError('libc.so.6');
  WriteLn('     ', Text);
  Check('not a package', Text.Contains('Could not load package libc.so.6') or Text.Contains('libc.so.6'));
  { left loaded at the end }
  Trace := '';
  LoadPackage('libtoppkg.so');
  Early.Task := nil;
  RTLEventSetEvent(Early.Command);
  Early.WaitFor;
  Early.Free;
  WriteLn('failures: ', Failures);
  Halt(Failures);
end.
