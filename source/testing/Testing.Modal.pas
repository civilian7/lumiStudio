{ Answers to the modal windows a test opens, told before they open (Delphi has nothing like it):

    Modal.Answer('Delete the order?', mrYes);
    Modal.Answer<TCustomerDialog>(procedure(ADialog: TCustomerDialog)
      begin
        ADialog.edtName.Text := 'Kim';
        ADialog.btnOk.Click;
      end);
    Modal.AnswerFile(['C:\orders\1.csv']);
    Form.btnImport.Click;

  Each answer is for one window, the first that it fits; windows over windows are answered the same way. From the first
  answer (or Modal.Watch) to the end of the test nothing waits for somebody: a window without an answer, one that is
  still open five seconds after its answer and an answer no window came for all fail the test, and say which.

  ShowModal, MessageDlg, ShowMessage, InputQuery, Application.MessageBox, TInlineDialog and the file dialogs go through
  here; Windows' file dialogs and message boxes do not open at all then. Warning: MessageBoxW and other dialogs of
  Windows' that the code calls itself do not. For tests of LumiTests' classes ([Tests]); in a TTestCase an answer that is
  left over is not told. Main thread only. }
unit Testing.Modal;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  Vcl.Base.Controls,
  Vcl.Base.Forms,
  Testing.Checks;
{$ENDREGION}

type
  { tells a failure; it need not raise }
  TModalFailure = reference to procedure(const AText: string);

  { The answers of the test that runs; see the unit }
  Modal = class sealed
  private
    class procedure Add(const AWhich: string; AResult: Integer; const AWork: TProc<TControl>; const AFiles: TArray<string>;
      AIsFile: Boolean); static;
  public
    { The window's button with AResult (mrYes, mrOk, mrCancel...) is clicked, its OnClick and the form's checks run as for
      a user. mrCancel without such a button closes the window. AWhich: the form's class name, its whole caption or a part
      of a text on it (a message box: of its message); '' any window but a file dialog }
    class procedure Answer(const AWhich: string; AResult: Integer); overload; static;
    { AWork fills the window in and closes it. Never for a message box of Windows' (Application.MessageBox) }
    class procedure Answer(const AWhich: string; const AWork: TProc<TControl>); overload; static;
    { AWork gets the next form of class T, or one that inherits from it }
    class procedure Answer<T: class>(const AWork: TProc<T>); overload; static;
    { The next dialog for a file or a folder ends with AFiles, which are not looked at; [] cancels it }
    class procedure AnswerFile(const AFiles: TArray<string>); static;
    { From here to the end of the test a window without an answer fails it }
    class procedure Watch; static;
    { Tells a failure in another way than Check does (Testing.Scripts: at a line of the script); nil: as Check does }
    class var OnFailure: TModalFailure;
  end;

{ 'yes' for mrYes and so on, the number for one without a name; and back: False when it is none }
function ModalResultName(AResult: Integer): string;
function ModalResultOfName(const AName: string; out AResult: Integer): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.UITypes,
  System.Math,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Buttons,
  Vcl.Labels;
{$ENDREGION}

const
  { how long a window may stay after its answer, in milliseconds }
  CloseLimit = 5000;
  ResultNames: array[1..12] of string = ('ok', 'cancel', 'abort', 'retry', 'ignore', 'yes', 'no', 'close', 'help',
    'tryagain', 'continue', 'all');

type
  TAnswer = class
    Which: string;
    Result: Integer;
    Work: TProc<TControl>;
    Files: TArray<string>;
    IsFile: Boolean;
    { where the test gave it }
    UnitName: string;
    Line: Integer;
    function Name: string;
  end;

  { a window whose loop runs }
  TOpenWindow = record
    Form: TControl;
    Name: string;
    Left: Integer;
    Since: UInt64;
  end;

  TTester = class(TModalTester)
  strict private
    FOpen: TList<TOpenWindow>;
    function Take(AFits: TPredicate<TAnswer>): TAnswer;
    procedure Press(AForm: TControl; AResult: Integer; const AName: string);
  public
    Answers: TObjectList<TAnswer>;
    constructor Create;
    destructor Destroy; override;
    procedure Opened(AForm: TControl); override;
    procedure Wait(AForm: TControl); override;
    procedure Ask(var ARequest: TModalRequest); override;
    procedure TellLeftOver;
  end;

var
  Tester: TTester;

function ModalResultName(AResult: Integer): string;
begin
  Result := if (AResult >= Low(ResultNames)) and (AResult <= High(ResultNames)) then ResultNames[AResult] else IntToStr(AResult);
end;

function ModalResultOfName(const AName: string; out AResult: Integer): Boolean;
begin
  for var I := Low(ResultNames) to High(ResultNames) do
    if SameText(ResultNames[I], AName) then
    begin
      AResult := I;
      Exit(True);
    end;
  Result := TryStrToInt(AName, AResult) and (AResult > 0);
end;

function NamesOf(const AResults: TArray<Integer>): string;
begin
  Result := '';
  for var Item in AResults do
    Result := Result + (if Result <> '' then ', ' else '') + ModalResultName(Item);
  if Result = '' then
    Result := 'none';
end;

{ the test ends here }
procedure Fail(const AText: string);
begin
  if Assigned(Modal.OnFailure) then
  begin
    Modal.OnFailure(AText);
    raise ECheckFailed.Create(AText);
  end;
  TCheck.Fail(AText);
end;

{ ---- a window ---- }

function ResultOf(AForm: TControl): Integer;
begin
  Result := if AForm is TForm then TForm(AForm).ModalResult else mrNone;
end;

function CaptionOf(AForm: TControl): string;
begin
  Result := if AForm is TForm then TForm(AForm).Caption else '';
end;

{ what its labels say, one in a line }
function TextOf(AControl: TControl): string;
begin
  Result := '';
  for var I := 0 to AControl.ControlCount - 1 do
  begin
    var Child := AControl.Controls[I];
    var Text := if Child is TCustomLabel then string(Child.Caption)
      else TextOf(Child);
    if Trim(Text) <> '' then
      Result := Result + (if Result <> '' then #10 else '') + Text;
  end;
end;

procedure FindButtons(AControl: TControl; AButtons: TList<TCustomButton>);
begin
  for var I := 0 to AControl.ControlCount - 1 do
  begin
    var Child := AControl.Controls[I];
    if (Child is TCustomButton) and (TCustomButton(Child).ModalResult <> mrNone) and Child.Visible then
      AButtons.Add(TCustomButton(Child));
    FindButtons(Child, AButtons);
  end;
end;

function InOneLine(const AText: string): string;
begin
  Result := Trim(AText).Replace(#13, '').Replace(#10, ' / ');
  if Length(Result) > 200 then
    Result := Copy(Result, 1, 200) + '...';
end;

{ 'TTaskDialog "Shop": Delete the order? (yes, no)' }
function Described(const AKind, ACaption, AText: string; const AResults: TArray<Integer>): string;
begin
  Result := AKind;
  if ACaption <> '' then
    Result := Result + ' "' + ACaption + '"';
  if Trim(AText) <> '' then
    Result := Result + ': ' + InOneLine(AText);
  if AResults <> nil then
    Result := Result + ' (' + NamesOf(AResults) + ')';
end;

function DescribedForm(AForm: TControl): string;
begin
  var Buttons := autofree TList<TCustomButton>.Create;
  FindButtons(AForm, Buttons);
  var Results: TArray<Integer> := nil;
  for var Button in Buttons do
    Results := Results + [Integer(Button.ModalResult)];
  Result := Described(AForm.ClassName, CaptionOf(AForm), TextOf(AForm), Results);
end;

function IsNamed(AForm: TControl; const AWhich: string): Boolean;
begin
  if AWhich = '' then
    Exit(True);
  var Item := AForm.ClassType;
  while (Item <> nil) and (Item <> Vcl.Base.Controls.TControl) do
  begin
    if Item.ClassNameIs(AWhich) then
      Exit(True);
    Item := Item.ClassParent;
  end;
  Result := (CaptionOf(AForm) = AWhich) or (Pos(AWhich, TextOf(AForm)) > 0);
end;

{ TAnswer }

function TAnswer.Name: string;
begin
  Result := if IsFile then 'a file dialog' else if Which = '' then 'any window' else '"' + Which + '"';
end;

{ TTester }

constructor TTester.Create;
begin
  inherited Create;
  FOpen := TList<TOpenWindow>.Create;
  Answers := TObjectList<TAnswer>.Create(True);
end;

destructor TTester.Destroy;
begin
  Answers.Free;
  FOpen.Free;
  inherited;
end;

{ the first answer that fits, out of the list: the caller frees it; nil none }
function TTester.Take(AFits: TPredicate<TAnswer>): TAnswer;
begin
  for var I := 0 to Answers.Count - 1 do
    if AFits(Answers[I]) then
      Exit(Answers.ExtractAt(I));
  Result := nil;
end;

procedure TTester.Press(AForm: TControl; AResult: Integer; const AName: string);
begin
  var Buttons := autofree TList<TCustomButton>.Create;
  FindButtons(AForm, Buttons);
  for var Button in Buttons do
    if Button.ModalResult = AResult then
    begin
      if not Button.Enabled then
        Fail(Format('the button "%s" is disabled: %s', [ModalResultName(AResult), AName]));
      Button.Click;
      Exit;
    end;
  if AResult <> mrCancel then
    Fail(Format('no button "%s": %s', [ModalResultName(AResult), AName]));
  var Scope: IModalScope;
  if AForm is TForm then
    TForm(AForm).ModalResult := mrCancel
  else if Supports(AForm, IModalScope, Scope) then
    Scope.SetScopeModalResult(mrCancel);
end;

procedure TTester.Opened(AForm: TControl);
begin
  var Window := Default(TOpenWindow);
  Window.Form := AForm;
  Window.Name := DescribedForm(AForm);
  Window.Left := CloseLimit;
  FOpen.Add(Window);
  { what it sends itself when it opens }
  Application.ProcessMessages;
  if ResultOf(AForm) <> mrNone then
    Exit;
  var Answer := autofree Take(Item => not Item.IsFile and IsNamed(AForm, Item.Which));
  if Answer = nil then
    Fail('a window nobody answers: ' + DescribedForm(AForm));
  if Assigned(Answer.Work) then
    Answer.Work(AForm)
  else
    Press(AForm, Answer.Result, Window.Name);
end;

procedure TTester.Wait(AForm: TControl);
begin
  Application.ProcessMessages;
  for var I := FOpen.Count - 1 downto 0 do
  begin
    var Window := FOpen[I];
    if Window.Form <> AForm then
      Continue;
    { the ones over it are gone }
    if I < FOpen.Count - 1 then
      FOpen.DeleteRange(I + 1, FOpen.Count - I - 1);
    var Now := GetTickCount64;
    { the time a window over it took is not its own }
    if Window.Since <> 0 then
      Dec(Window.Left, Min(100, Now - Window.Since));
    Window.Since := Now;
    FOpen[I] := Window;
    if Window.Left <= 0 then
      Fail(Format('still open %d s after its answer: %s', [CloseLimit div 1000, Window.Name]));
    Break;
  end;
  Sleep(5);
end;

procedure TTester.Ask(var ARequest: TModalRequest);
begin
  var Name := Described(ARequest.Kind, ARequest.Caption, ARequest.Text, ARequest.Buttons);
  var WantsFile := ARequest.WantsFile;
  var Kind := ARequest.Kind;
  var Caption := ARequest.Caption;
  var Text := ARequest.Text;
  var Answer := autofree Take(Item => (Item.IsFile = WantsFile) and (WantsFile or (Item.Which = '') or
    SameText(Item.Which, Kind) or (Item.Which = Caption) or (Pos(Item.Which, Text) > 0)));
  if Answer = nil then
    Fail('a window nobody answers: ' + Name);
  if WantsFile then
  begin
    ARequest.FileNames := Answer.Files;
    ARequest.Result := if Answer.Files <> nil then mrOk else mrCancel;
    Exit;
  end;
  if Assigned(Answer.Work) then
    Fail('a dialog of Windows'' is answered with a button, not with a function: ' + Name);
  if ARequest.Buttons <> nil then
  begin
    var HasIt := False;
    for var Button in ARequest.Buttons do
      HasIt := HasIt or (Button = Answer.Result);
    if not HasIt then
      Fail(Format('no button "%s": %s', [ModalResultName(Answer.Result), Name]));
  end;
  ARequest.Result := Answer.Result;
end;

procedure TTester.TellLeftOver;
begin
  if Answers.Count = 0 then
    Exit;
  var Answer := autofree Answers.ExtractAt(0);
  Answers.Clear;
  var Text := 'no window came for the answer to ' + Answer.Name;
  if Assigned(Modal.OnFailure) then
    Fail(Text);
  var Failure := Default(TFailure);
  Failure.Text := Text;
  Failure.UnitName := Answer.UnitName;
  Failure.Line := Answer.Line;
  TTestNotes.Add(Failure);
  raise ECheckFailed.Create(Text);
end;

{ ---- Modal ---- }

procedure WatchTests(AEnds: Boolean);
begin
  if AEnds and Assigned(Tester) then
    Tester.TellLeftOver;
  if ModalTester = Tester then
    ModalTester := nil;
  FreeAndNil(Tester);
  if not AEnds then
    Modal.OnFailure := nil;
end;

class procedure Modal.Watch;
begin
  if GetCurrentThreadId <> MainThreadID then
    raise EInvalidOperation.Create('Modal: only in the main thread');
  if Tester = nil then
    Tester := TTester.Create;
  ModalTester := Tester;
  TTestNotes.Watch := WatchTests;
end;

class procedure Modal.Add(const AWhich: string; AResult: Integer; const AWork: TProc<TControl>;
  const AFiles: TArray<string>; AIsFile: Boolean);
begin
  Watch;
  var Item := TAnswer.Create with (Which := AWhich, Result := AResult, Work := AWork, Files := AFiles, IsFile := AIsFile);
  var Frames: array[0..15] of CodePointer;
  var Count := CaptureBacktrace(1, Length(Frames), @Frames[0]);
  var Calls: TArray<CodePointer> := nil;
  for var I := 0 to Count - 1 do
    Calls := Calls + [Frames[I] - 1];
  FindPlace(Calls, TTestNotes.TestUnit, Item.UnitName, Item.Line);
  Tester.Answers.Add(Item);
end;

class procedure Modal.Answer(const AWhich: string; AResult: Integer);
begin
  Add(AWhich, AResult, nil, nil, False);
end;

class procedure Modal.Answer(const AWhich: string; const AWork: TProc<TControl>);
begin
  Add(AWhich, mrNone, AWork, nil, False);
end;

class procedure Modal.Answer<T>(const AWork: TProc<T>);
begin
  Answer(string(T.ClassName),
    procedure(AForm: TControl)
    begin
      AWork(T(TObject(AForm)));
    end);
end;

class procedure Modal.AnswerFile(const AFiles: TArray<string>);
begin
  Add('', mrNone, nil, AFiles, True);
end;

finalization
  if (Tester <> nil) and (ModalTester = Tester) then
    ModalTester := nil;
  Tester.Free;

end.
