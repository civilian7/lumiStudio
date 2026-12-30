/// <summary>Dragging a control onto another: what each side is told, and what ends it.</summary>
unit DragTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  OwnDesktop,
  fpcunit,
  testregistry,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.ListBox,
  Vcl.Panel,
  Vcl.TextEditor,
  Vcl.TextEditor.Types;
{$ENDREGION}

type
  TDragTests = class(TTestCase)
  private
    FHost: TForm;
    FFrom: TPanel;
    FOnto: TPanel;
    FLog: string;
    FFreeOnDrop: TObject;
    { what lay over the host where the mouse was: the target of a drag is looked for with WindowFromPoint }
    FCover: string;
    procedure NoteCover(const APlace: TPoint);
    procedure Note(const AText: string);
    procedure Started(ASender: TObject; var ADragObject: TDragObject);
    procedure Over(ASender, ASource: TObject; AX, AY: Integer; AState: TDragState; var AAccept: Boolean);
    procedure Refuse(ASender, ASource: TObject; AX, AY: Integer; AState: TDragState; var AAccept: Boolean);
    procedure Dropped(ASender, ASource: TObject; AX, AY: Integer);
    procedure Ended(ASender, ATarget: TObject; AX, AY: Integer);
    procedure Clicked(ASender: TObject);
    procedure Pressed(ASender: TObject; AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
    { the mouse at AX, AY of AControl }
    procedure Mouse(AMsg: Cardinal; AControl: TControl; AX, AY: Integer);
    procedure Key(AKey: Word);
  protected
    procedure RunBare; override;
    procedure RunTest; override;
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Drop_TellsBothSides;
    procedure Click_IsNoDrag;
    procedure Escape_Cancels;
    procedure Refused_IsNotDropped;
    procedure LostMouse_Cancels;
    procedure Manual_BeginsInMouseDown;
    procedure List_SelectsAndIsDragged;
    procedure Source_MayGoInTheDrop;
    procedure Target_MayGoWhileOver;
    procedure Editor_MovesItsText;
  end;

implementation

const
  ALL_TESTS = 'Drop_TellsBothSides,Click_IsNoDrag,Escape_Cancels,Refused_IsNotDropped,LostMouse_Cancels,Manual_BeginsInMouseDown,' +
    'List_SelectsAndIsDragged,Source_MayGoInTheDrop,Target_MayGoWhileOver,Editor_MovesItsText';

procedure TDragTests.RunBare;
begin
  if not RanOnOwnDesktop(Self, ALL_TESTS) then
    inherited RunBare;
end;

{ a failure under another window says so: it is a failure all the same, of the place and maybe not of the code }
procedure TDragTests.RunTest;
begin
  try
    inherited RunTest;
  except
    on E: EAssertionFailedError do
    begin
      if FCover <> '' then
        E.Message := E.Message + ' (' + FCover + ': WindowFromPoint does not find the window of the test under it. ' +
          'Run it on a desktop of its own: lumi tests --hidden)';
      raise;
    end;
  end;
end;

procedure TDragTests.NoteCover(const APlace: TPoint);
begin
  var Window := WindowFromPoint(APlace);
  var Owner: DWORD := 0;
  GetWindowThreadProcessId(Window, @Owner);
  if (FCover <> '') or (Owner = GetCurrentProcessId) then
    Exit;
  var Name: array[0..127] of Char;
  Name[0] := #0;
  GetClassName(GetAncestor(Window, GA_ROOT), @Name[0], Length(Name));
  FCover := Format('a window of another program, class "%s", process %d, lies over it at %d,%d', [string(PChar(@Name[0])), Owner,
    APlace.X, APlace.Y]);
end;

procedure TDragTests.SetUp;
begin
  FLog := '';
  FFreeOnDrop := nil;
  FCover := '';
  FHost := TForm.CreateNew(nil);
  FHost.FormStyle := fsStayOnTop;
  FHost.SetBounds(100, 100, 600, 300);
  FFrom := TPanel.Create(FHost);
  FFrom.Name := 'From';
  FFrom.Parent := FHost;
  FFrom.SetBounds(10, 10, 100, 100);
  FFrom.DragMode := dmAutomatic;
  FFrom.OnStartDrag := Started;
  FFrom.OnEndDrag := Ended;
  FFrom.OnClick := Clicked;
  FOnto := TPanel.Create(FHost);
  FOnto.Name := 'Onto';
  FOnto.Parent := FHost;
  FOnto.SetBounds(200, 10, 100, 100);
  FOnto.OnDragOver := Over;
  FOnto.OnDragDrop := Dropped;
  FHost.Show;
  Application.ProcessMessages;
end;

procedure TDragTests.TearDown;
begin
  CancelDrag;
  FreeAndNil(FHost);
end;

procedure TDragTests.Note(const AText: string);
begin
  FLog := FLog + (if FLog = '' then '' else ' ') + AText;
end;

procedure TDragTests.Started(ASender: TObject; var ADragObject: TDragObject);
begin
  Note('start');
end;

procedure TDragTests.Over(ASender, ASource: TObject; AX, AY: Integer; AState: TDragState; var AAccept: Boolean);
begin
  Note(case AState of dsDragEnter: 'enter'; dsDragLeave: 'leave'; else 'move');
  AAccept := ASource = FFrom;
  if FFreeOnDrop = ASender then
  begin
    FFreeOnDrop := nil;
    ASender.Free;
  end;
end;

procedure TDragTests.Refuse(ASender, ASource: TObject; AX, AY: Integer; AState: TDragState; var AAccept: Boolean);
begin
  AAccept := False;
end;

procedure TDragTests.Dropped(ASender, ASource: TObject; AX, AY: Integer);
begin
  Note(Format('drop(%d,%d)', [AX, AY]));
  if FFreeOnDrop = ASource then
    ASource.Free;
end;

procedure TDragTests.Ended(ASender, ATarget: TObject; AX, AY: Integer);
begin
  Note('end(' + (if ATarget is TComponent then TComponent(ATarget).Name else '') + ')');
end;

procedure TDragTests.Clicked(ASender: TObject);
begin
  Note('click');
end;

procedure TDragTests.Pressed(ASender: TObject; AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  TPanel(ASender).BeginDrag(False, 20);
end;

procedure TDragTests.Mouse(AMsg: Cardinal; AControl: TControl; AX, AY: Integer);
begin
  var Place := AControl.ClientToScreen(Point(AX, AY));
  NoteCover(Place);
  Winapi.Windows.ScreenToClient(FHost.Handle, Place);
  SendMessage(FHost.Handle, AMsg, if AMsg = WM_LBUTTONUP then 0 else MK_LBUTTON,
    MakeLParam(Word(Place.X), Word(Place.Y)));
end;

procedure TDragTests.Key(AKey: Word);
begin
  SendMessage(FHost.Handle, WM_KEYDOWN, AKey, 0);
end;

procedure TDragTests.Drop_TellsBothSides;
begin
  Mouse(WM_LBUTTONDOWN, FFrom, 50, 50);
  Mouse(WM_MOUSEMOVE, FFrom, 52, 50);
  AssertFalse('two pixels are no drag', FFrom.Dragging);
  Mouse(WM_MOUSEMOVE, FFrom, 60, 50);
  AssertTrue('ten are', FFrom.Dragging);
  AssertTrue('the mouse knows', Vcl.WinControls.Mouse.IsDragging);
  Mouse(WM_MOUSEMOVE, FOnto, 10, 10);
  Mouse(WM_MOUSEMOVE, FOnto, 20, 10);
  Mouse(WM_LBUTTONUP, FOnto, 30, 40);
  AssertEquals('start enter move move leave drop(30,40) end(Onto)', FLog);
  AssertFalse('it is over', FFrom.Dragging);
  AssertEquals('the mouse is let go', 0, Int64(GetCapture));
end;

procedure TDragTests.Click_IsNoDrag;
begin
  Mouse(WM_LBUTTONDOWN, FFrom, 50, 50);
  Mouse(WM_MOUSEMOVE, FFrom, 52, 50);
  Mouse(WM_LBUTTONUP, FFrom, 52, 50);
  AssertEquals('click', FLog);
  Mouse(WM_MOUSEMOVE, FOnto, 10, 10);
  AssertEquals('nothing begins later', 'click', FLog);
end;

procedure TDragTests.Escape_Cancels;
begin
  Mouse(WM_LBUTTONDOWN, FFrom, 50, 50);
  Mouse(WM_MOUSEMOVE, FOnto, 10, 10);
  Key(VK_ESCAPE);
  AssertEquals('start enter leave end()', FLog);
  Mouse(WM_LBUTTONUP, FOnto, 10, 10);
  AssertEquals('the button does nothing more', 'start enter leave end()', FLog);
end;

procedure TDragTests.Refused_IsNotDropped;
begin
  FOnto.OnDragOver := Refuse;
  Mouse(WM_LBUTTONDOWN, FFrom, 50, 50);
  Mouse(WM_MOUSEMOVE, FOnto, 10, 10);
  Mouse(WM_LBUTTONUP, FOnto, 10, 10);
  AssertEquals('start end()', FLog);
end;

procedure TDragTests.LostMouse_Cancels;
begin
  Mouse(WM_LBUTTONDOWN, FFrom, 50, 50);
  Mouse(WM_MOUSEMOVE, FOnto, 10, 10);
  ReleaseCapture;
  AssertEquals('start enter leave end()', FLog);
end;

procedure TDragTests.Manual_BeginsInMouseDown;
begin
  FFrom.DragMode := dmManual;
  FFrom.OnMouseDown := Pressed;
  Mouse(WM_LBUTTONDOWN, FFrom, 50, 50);
  Mouse(WM_MOUSEMOVE, FFrom, 60, 50);
  AssertFalse('its own threshold', FFrom.Dragging);
  Mouse(WM_MOUSEMOVE, FFrom, 75, 50);
  AssertTrue('passed', FFrom.Dragging);
end;

procedure TDragTests.List_SelectsAndIsDragged;
begin
  var List := TListBox.Create(FHost);
  List.Parent := FHost;
  List.SetBounds(350, 10, 100, 60);
  for var I := 1 to 30 do
    List.Items.Add('item ' + IntToStr(I));
  List.DragMode := dmAutomatic;
  List.OnStartDrag := Started;
  Application.ProcessMessages;
  Mouse(WM_LBUTTONDOWN, List, 20, 5);
  AssertEquals('the press selects', 0, List.SelectedIndex);
  Mouse(WM_MOUSEMOVE, List, 40, 5);
  AssertTrue('and is dragged', List.Dragging);
  CancelDrag;
  Mouse(WM_LBUTTONUP, List, 40, 5);
  FLog := '';
  Mouse(WM_LBUTTONDOWN, List, 96, 10);
  Mouse(WM_MOUSEMOVE, List, 96, 30);
  AssertEquals('its scroll bar scrolls', '', FLog);
  Mouse(WM_LBUTTONUP, List, 96, 30);
end;

procedure TDragTests.Source_MayGoInTheDrop;
begin
  FFreeOnDrop := FFrom;
  Mouse(WM_LBUTTONDOWN, FFrom, 50, 50);
  Mouse(WM_MOUSEMOVE, FOnto, 10, 10);
  Mouse(WM_LBUTTONUP, FOnto, 10, 10);
  AssertEquals('start enter move leave drop(10,10)', FLog);
end;

procedure TDragTests.Target_MayGoWhileOver;
begin
  FFreeOnDrop := FOnto;
  Mouse(WM_LBUTTONDOWN, FFrom, 50, 50);
  Mouse(WM_MOUSEMOVE, FOnto, 10, 10);
  AssertTrue('it goes on', FFrom.Dragging);
  Mouse(WM_LBUTTONUP, FFrom, 10, 10);
  AssertEquals('start enter end()', FLog);
end;

procedure TDragTests.Editor_MovesItsText;

  function Place(AColumn: Integer): TTextEditorViewPosition;
  begin
    Result.Column := AColumn;
    Result.Row := 1;
  end;

begin
  var Editor := TTextEditor.Create(FHost);
  Editor.Parent := FHost;
  Editor.SetBounds(10, 120, 500, 120);
  Editor.Text := 'one two three';
  Application.ProcessMessages;
  Editor.SelectionStart := 0;
  Editor.SelectionLength := 4;
  AssertEquals('one ', Editor.SelectedText);
  var From := Editor.ViewPositionToPixels(Place(2));
  var Onto := Editor.ViewPositionToPixels(Place(14));
  Mouse(WM_LBUTTONDOWN, Editor, From.X, From.Y + 4);
  Mouse(WM_MOUSEMOVE, Editor, From.X + 20, From.Y + 4);
  AssertTrue('the selection is dragged', Editor.Dragging);
  Mouse(WM_MOUSEMOVE, Editor, Onto.X, Onto.Y + 4);
  Mouse(WM_LBUTTONUP, Editor, Onto.X, Onto.Y + 4);
  AssertEquals('two threeone ', Editor.Text.TrimRight([#13, #10]));
end;

initialization
  RegisterTest(TDragTests);
end.
