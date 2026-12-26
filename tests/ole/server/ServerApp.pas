program ServerApp;

{ ServerApp <report.txt>: Vcl.OleServer's TOleServer. The object of CountingServer (in this program, registered as
  running under an id of its own) for the kinds of connection and the events; then COM classes every Windows has,
  through the units the importer writes for them (tests\ole\import): MSXML's document with its events, the
  Scripting.Dictionary, the Shell. Without LUMI_SERVERS (Delphi, to compare) the first part alone. }

{$APPTYPE CONSOLE}
{$IFDEF FPC}
  {$DEFINE LUMI_SERVERS}
{$ENDIF}

uses
  System.SysUtils, System.Classes, System.Variants, System.Win.ComObj, Winapi.Windows, Winapi.ActiveX, Vcl.OleServer,
  {$IFDEF LUMI_SERVERS}MSXML2_TLB, Scripting_TLB, Shell32_TLB, WindowsServers, {$ENDIF}
  CountingServer;

type
  TCatcher = class
    Text: string;
    procedure Changed(ASender: TObject; AFrom, ATo: OleVariant);
    procedure ChangedAndFreed(ASender: TObject; AFrom, ATo: OleVariant);
    procedure ChangedAndFailed(ASender: TObject; AFrom, ATo: OleVariant);
    procedure Closing(ASender: TObject; var ACancel: WordBool);
    procedure StateChanged(ASender: TObject);
    procedure HandleException(ASender: TObject);
  end;

var
  Report: TStringList;
  Failed: Integer;

procedure Check(AOk: Boolean; const AName, ADetail: string);
begin
  if AOk then
    Report.Add('ok   ' + AName + ': ' + ADetail)
  else
  begin
    Report.Add('FAIL ' + AName + ': ' + ADetail);
    Inc(Failed);
  end;
end;

procedure TCatcher.Changed(ASender: TObject; AFrom, ATo: OleVariant);
begin
  Text := Text + VarToStr(AFrom) + '>' + VarToStr(ATo) + ';';
end;

procedure TCatcher.ChangedAndFreed(ASender: TObject; AFrom, ATo: OleVariant);
begin
  Text := Text + 'freed;';
  ASender.Free;
end;

procedure TCatcher.ChangedAndFailed(ASender: TObject; AFrom, ATo: OleVariant);
begin
  raise Exception.Create('a handler''s');
end;

procedure TCatcher.Closing(ASender: TObject; var ACancel: WordBool);
begin
  Text := Text + 'closing;';
  ACancel := True;
end;

procedure TCatcher.StateChanged(ASender: TObject);
begin
  Text := Text + ASender.ClassName + ';';
end;

procedure TCatcher.HandleException(ASender: TObject);
begin
  Text := Text + ASender.ClassName + ': ' + Exception(ExceptObject).Message + ';';
end;

function IntegerValue(AValue: Integer): TVarData;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.VType := varInteger;
  Result.VInteger := AValue;
end;

function FlagByReference(var AFlag: WordBool): TVarData;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.VType := varBoolean or varByRef;
  Result.VPointer := @AFlag;
end;

{ what a call raises: the class and the message }
function Raised(const ACall: TProc): string;
begin
  Result := 'nothing';
  try
    ACall();
  except
    on E: Exception do
      Result := E.ClassName + ': ' + E.Message;
  end;
end;

procedure Events;
var
  Cancel: WordBool;
begin
  var Catcher := TCatcher.Create;
  var Source := TCountingObject.Create;
  var Counting: ICounting := Source;
  var Server := TCounting.Create(nil);
  Server.OnChanged := Catcher.Changed;
  Server.OnClosing := Catcher.Closing;
  Server.ConnectTo(Counting);
  Check(Source.Sink <> nil, 'events', 'the sink answers for the event interface''s id');
  Check((Server.Next = 1) and (Server.Next = 2), 'call', 'the default interface');

  Source.Fire(DISPID_CHANGED, [IntegerValue(2), IntegerValue(1)], []);
  Check(Catcher.Text = '1>2;', 'arguments', 'in the order of the declaration: ' + Catcher.Text);
  Catcher.Text := '';
  Source.Fire(DISPID_CHANGED, [IntegerValue(1), IntegerValue(2)], [0, 1]);
  Check(Catcher.Text = '1>2;', 'names', 'every argument by name: ' + Catcher.Text);
  {$IFDEF LUMI_SERVERS}
  { Delphi reads a second id past the end of the ids }
  Catcher.Text := '';
  Source.Fire(DISPID_CHANGED, [IntegerValue(2), IntegerValue(1)], [1]);
  Check(Catcher.Text = '1>2;', 'names', 'the last by name, the first by place: ' + Catcher.Text);
  {$ENDIF}

  Cancel := False;
  Catcher.Text := '';
  Source.Fire(DISPID_CLOSING, [FlagByReference(Cancel)], []);
  Check(Cancel and (Catcher.Text = 'closing;'), 'reference', 'a handler answers in a var argument');

  Server.Disconnect;
  Check((Source.Unadvised = 1) and (Source.Sink = nil), 'disconnect', 'the sink is given back');
  Server.ConnectTo(Counting);
  Source.KeepsSink := True;
  Catcher.Text := '';
  Server.Free;
  Source.Fire(DISPID_CHANGED, [IntegerValue(2), IntegerValue(1)], []);
  Check((Source.Unadvised = 2) and (Catcher.Text = ''), 'freed', 'the event of a server that keeps the sink goes nowhere');
  Source.Sink := nil;

  {$IFDEF LUMI_SERVERS}
  Source.KeepsSink := False;
  Server := TCounting.Create(nil);
  Server.OnChanged := Catcher.ChangedAndFreed;
  Server.ConnectTo(Counting);
  Source.Fire(DISPID_CHANGED, [IntegerValue(2), IntegerValue(1)], []);
  Check(Catcher.Text = 'freed;', 'freed in its event', Catcher.Text);

  Server := TCounting.Create(nil);
  Server.OnChanged := Catcher.ChangedAndFailed;
  Server.ConnectTo(Counting);
  Catcher.Text := '';
  ApplicationHandleException := Catcher.HandleException;
  Check(Winapi.Windows.Failed(Source.Fire(DISPID_CHANGED, [IntegerValue(2), IntegerValue(1)], [])) and
    (Catcher.Text = 'TCounting: a handler''s;'), 'exception', 'to the application, an error to the server: ' + Catcher.Text);
  ApplicationHandleException := nil;
  Server.Free;
  {$ENDIF}
  Catcher.Free;
end;

procedure Kinds;
var
  Token: Integer;
begin
  var Server := TCounting.Create(nil);
  Check(Server.ConnectKind = ckRunningOrNew, 'kind', 'running or new at first');
  Check(Server.Instances = 1, 'instances', IntToStr(Server.Instances));
  var Text := Raised(procedure begin Server.Connect; end);
  Check(Text.StartsWith('EOleSysError'), 'running or new', 'no such class: ' + Text);
  Server.ConnectKind := ckRunningInstance;
  Text := Raised(procedure begin Server.Connect; end);
  Check(Text.StartsWith('EOle'), 'running', 'none runs: ' + Text);
  {$IFDEF LUMI_SERVERS}
  Check(Text.Contains('8B0D43C5'), 'running', 'the message names the class');
  Server.ConnectKind := ckAttachToInterface;
  Text := Raised(procedure begin Server.Connect; end);
  Check(Text.Contains('ConnectTo'), 'attach', Text);
  {$ENDIF}

  Token := 0;
  var Counting: ICounting := TCountingObject.Create;
  {$IFDEF LUMI_SERVERS}
  OleCheck(RegisterActiveObject(Counting, CLASS_Counting, 0, @Token));
  {$ELSE}
  OleCheck(RegisterActiveObject(Counting, CLASS_Counting, 0, Token));
  {$ENDIF}
  try
    Counting.Next;
    Server.ConnectKind := ckRunningInstance;
    Check(Server.Next = 2, 'running', 'the object registered as running');
    Server.Disconnect;
    Server.ConnectKind := ckRunningOrNew;
    Check(Server.Next = 3, 'running or new', 'the running one first');
    Server.Disconnect;
    Server.ConnectKind := ckNewInstance;
    Text := Raised(procedure begin Server.Connect; end);
    Check(Text.StartsWith('EOleSysError'), 'new', 'not the running one: ' + Text);

    { AutoConnect: when a form's stream is read }
    Server.ConnectKind := ckRunningOrNew;
    Server.AutoConnect := True;
    var Stream := TMemoryStream.Create;
    Stream.WriteComponent(Server);
    Stream.Position := 0;
    var Loaded_ := TCounting.Create(nil);
    Stream.ReadComponent(Loaded_);
    Check(Loaded_.AutoConnect and (Loaded_.Next = 4), 'auto', 'connected when loaded');
    Loaded_.Free;
    Stream.Free;
    Server.ConnectKind := ckAttachToInterface;
    Check(not Server.AutoConnect, 'auto', 'not with an interface the program gives');
  finally
    RevokeActiveObject(Token, nil);
  end;
  Server.ConnectKind := ckNewInstance;
  Server.RemoteMachineName := 'somewhere';
  Check(Server.ConnectKind = ckRemote, 'remote', 'the name of a machine decides');
  Server.RemoteMachineName := '';
  Check(Server.ConnectKind = ckNewInstance, 'remote', 'and its absence');
  Server.Free;
end;

{$IFDEF LUMI_SERVERS}
procedure WindowsClasses;
begin
  var Catcher := TCatcher.Create;
  var Document := TDOMDocument.Create(nil);
  Document.Onreadystatechange := Catcher.StateChanged;
  Document.Connect;
  Document.DefaultInterface.async := False;
  Check(Document.DefaultInterface.loadXML('<a><b>7</b></a>'), 'msxml', 'loadXML');
  Check(Document.DefaultInterface.documentElement.text = '7', 'msxml', 'documentElement');
  Check(Catcher.Text.StartsWith('TDOMDocument;'), 'msxml event', 'onreadystatechange: ' + Catcher.Text);
  Catcher.Text := '';
  Document.Disconnect;
  Check(Catcher.Text = '', 'msxml', 'disconnected');
  Document.Free;

  { on this computer, by the way of a remote one }
  Document := TDOMDocument.Create(nil);
  Document.ConnectKind := ckRemote;
  Document.Connect;
  Check(Document.DefaultInterface.loadXML('<c/>'), 'remote', 'CoCreateInstanceEx, this computer');
  Document.Free;

  { no events: its class has no id for them }
  var Words := TDictionary.Create(nil);
  Words.Connect;
  var Key: OleVariant := 'one';
  var Item: OleVariant := 1;
  Words.DefaultInterface.Add(Key, Item);
  Check(Words.DefaultInterface.Exists(Key) and (Words.DefaultInterface.Count = 1), 'dictionary', 'an object without events');
  Words.Free;

  var Shell := TShell.Create(nil);
  Shell.ConnectKind := ckNewInstance;
  Shell.Connect;
  Check(Shell.DefaultInterface.NameSpace(36) <> nil, 'shell', 'the Windows folder');
  Shell.Free;
  Catcher.Free;
end;
{$ENDIF}

begin
  Report := TStringList.Create;
  CoInitialize(nil);
  try
    Events;
    Kinds;
    {$IFDEF LUMI_SERVERS}
    WindowsClasses;
    {$ENDIF}
  except
    on E: Exception do
      Check(False, 'exception', E.ClassName + ': ' + E.Message);
  end;
  if ParamCount > 0 then
    Report.SaveToFile(ParamStr(1), TEncoding.UTF8)
  else
    WriteLn(Report.Text);
  if Failed > 0 then
    Halt(1);
end.
