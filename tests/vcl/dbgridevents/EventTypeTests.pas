{ The events' types: handlers declared as a Delphi form declares them, what the inspector reads of them, and the form
  file. }
unit EventTypeTests;

interface

{ the names are Delphi's: TScrollCode from Vcl.StdCtrls, TColumn and TGridDrawState with the grid }
{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.TypInfo,
  Data.DB,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls,
  Vcl.DBGrids,
  Vcl.RangeControls,
  Vcl.FormFile,
  fpcunit,
  testregistry;
{$ENDREGION}

type
  { TRect and Rect, as Delphi's own handlers have them }
  TDelphiForm = class(TForm)
  published
    DBGrid1: TDBGrid;
    ScrollBar1: TScrollBar;
    procedure DBGrid1CellClick(Column: TColumn);
    procedure DBGrid1TitleClick(Column: TColumn);
    procedure DBGrid1DrawColumnCell(Sender: TObject; const Rect: TRect; DataCol: Integer; Column: TColumn;
      State: TGridDrawState);
    procedure ScrollBar1Scroll(Sender: TObject; ScrollCode: TScrollCode; var ScrollPos: Integer);
  end;

  TEventTypeTests = class(TTestCase)
  private
    function  ParamsOf(AObject: TObject; const AEvent: string): string;
    function  TimesListed(AObject: TObject; const AEvent: string): Integer;
    function  Written(AComponent: TComponent): string;
  published
    procedure Handlers_AreAssigned;
    procedure Parameters_AreDelphis;
    procedure EachEvent_IsListedOnce;
    procedure FormFile_KeepsThem;
    procedure DefaultDrawing_IsWrittenWhenOff;
  end;

implementation

procedure TDelphiForm.DBGrid1CellClick(Column: TColumn);
begin
  if Assigned(Column.Field) then
    Caption := Column.Field.FieldName + ' ' + Column.FieldName + ' ' + Column.Title.Caption;
end;

procedure TDelphiForm.DBGrid1TitleClick(Column: TColumn);
begin
  Caption := Column.Title.Caption + IntToStr(Column.Index) + IntToStr(Column.Width);
end;

procedure TDelphiForm.DBGrid1DrawColumnCell(Sender: TObject; const Rect: TRect; DataCol: Integer; Column: TColumn;
  State: TGridDrawState);
begin
  with Sender as TDBGrid do
  begin
    if not (gdSelected in State) and Odd(DataSource.DataSet.RecNo) then
      Canvas.Brush.Color := clAqua;
    if gdFocused in State then
      Canvas.Font.Style := [fsBold];
    Canvas.FillRect(Rect);
    Canvas.TextOut(Rect.Left + 2, Rect.Top + 2, Column.Field.DisplayText);
    DefaultDrawColumnCell(Rect, DataCol, Column, State);
  end;
end;

procedure TDelphiForm.ScrollBar1Scroll(Sender: TObject; ScrollCode: TScrollCode; var ScrollPos: Integer);
begin
  case ScrollCode of
    scLineUp, scLineDown, scPageUp, scPageDown:
      ScrollPos := ScrollPos div 10 * 10;
    scPosition, scTrack, scTop, scBottom, scEndScroll:
      Tag := ScrollPos;
  end;
end;

function TEventTypeTests.ParamsOf(AObject: TObject; const AEvent: string): string;
begin
  Result := '';
  var Info := GetPropInfo(AObject, AEvent);
  AssertNotNull(AEvent, Info);
  var Data := GetTypeData(Info^.PropType);
  var Place := PByte(@Data^.ParamList[0]);
  for var I := 1 to Data^.ParamCount do
  begin
    var Flags := TParamFlags(Pointer(Place)^);
    Inc(Place, SizeOf(TParamFlags));
    var ParamName := string(PShortString(Place)^);
    Inc(Place, Length(PShortString(Place)^) + 1);
    var TypeName := string(PShortString(Place)^);
    Inc(Place, Length(PShortString(Place)^) + 1);
    if Flags * [System.TypInfo.pfHidden, pfSelf, pfVmt, pfHigh, pfResult] <> [] then
      Continue;
    Result := Result + (if Result = '' then '' else '; ') + (if pfVar in Flags then 'var ' else if pfConst in Flags
      then 'const ' else '') + ParamName + ': ' + (if TypeName = 'LongInt' then 'Integer' else TypeName);
  end;
end;

function TEventTypeTests.TimesListed(AObject: TObject; const AEvent: string): Integer;
begin
  Result := 0;
  var List: PPropList := nil;
  var Count := GetPropList(PTypeInfo(AObject.ClassInfo), List);
  try
    for var I := 0 to Count - 1 do
      if SameText(string(List^[I]^.Name), AEvent) then
        Inc(Result);
  finally
    FreeMem(List);
  end;
end;

function TEventTypeTests.Written(AComponent: TComponent): string;
begin
  var Binary := autofree TMemoryStream.Create;
  var Words := autofree TStringStream.Create('', TEncoding.UTF8);
  Binary.WriteComponent(AComponent);
  Binary.Position := 0;
  ObjectBinaryToText(Binary, Words);
  Result := Words.DataString;
end;

procedure TEventTypeTests.Handlers_AreAssigned;
begin
  var Form := autofree TDelphiForm.CreateNew(nil);
  Form.DBGrid1 := TDBGrid.Create(Form);
  Form.DBGrid1.Name := 'DBGrid1';
  Form.DBGrid1.OnCellClick := Form.DBGrid1CellClick;
  Form.DBGrid1.OnTitleClick := Form.DBGrid1TitleClick;
  Form.DBGrid1.OnDrawColumnCell := Form.DBGrid1DrawColumnCell;
  Form.ScrollBar1 := TScrollBar.Create(Form);
  Form.ScrollBar1.OnScroll := Form.ScrollBar1Scroll;
  var Place := 27;
  Form.ScrollBar1.OnScroll(Form.ScrollBar1, scLineUp, Place);
  CheckEquals(20, Place);
end;

procedure TEventTypeTests.Parameters_AreDelphis;
begin
  var Form := autofree TForm.CreateNew(nil);
  var Grid := TDBGrid.Create(Form);
  CheckEquals('Column: TColumn', ParamsOf(Grid, 'OnCellClick'));
  CheckEquals('Column: TColumn', ParamsOf(Grid, 'OnTitleClick'));
  CheckEquals('Sender: TObject; const Rect: TRect; DataCol: Integer; Column: TColumn; State: TGridDrawState',
    ParamsOf(Grid, 'OnDrawColumnCell'));
  CheckEquals('Sender: TObject; ScrollCode: TScrollCode; var ScrollPos: Integer',
    ParamsOf(TScrollBar.Create(Form), 'OnScroll'));
end;

procedure TEventTypeTests.EachEvent_IsListedOnce;
begin
  var Form := autofree TForm.CreateNew(nil);
  var Grid := TDBGrid.Create(Form);
  for var Event in ['OnCellClick', 'OnTitleClick', 'OnDrawColumnCell', 'OnHeaderClick', 'OnDrawCell', 'DefaultDrawing'] do
    CheckEquals(1, TimesListed(Grid, Event), Event);
  CheckEquals(1, TimesListed(TScrollBar.Create(Form), 'OnScroll'), 'OnScroll');
end;

procedure TEventTypeTests.FormFile_KeepsThem;
const
  FORM_TEXT = '''
    format 1
    form DelphiForm: TDelphiForm {
      DBGrid1: TDBGrid {
        DefaultDrawing = false
        Columns = [
          {
            DataField = "NAME"
            Title = "Name"
          }
        ]
        OnCellClick = DBGrid1CellClick
        OnTitleClick = DBGrid1TitleClick
        OnDrawColumnCell = DBGrid1DrawColumnCell
      }
      ScrollBar1: TScrollBar {
        OnScroll = ScrollBar1Scroll
      }
    }
    ''';
begin
  RegisterFormClasses([TDBGrid, TScrollBar]);
  RegisterFormText(TDelphiForm, FORM_TEXT, 'DelphiForm.form');
  var Form := autofree TDelphiForm.Create(nil);
  CheckNotNull(Form.DBGrid1, 'read');
  CheckFalse(Form.DBGrid1.DefaultDrawing, 'DefaultDrawing');
  CheckTrue(Assigned(Form.DBGrid1.OnCellClick), 'OnCellClick');
  CheckTrue(Assigned(Form.DBGrid1.OnDrawColumnCell), 'OnDrawColumnCell');
  CheckTrue(Assigned(Form.ScrollBar1.OnScroll), 'OnScroll');
  CheckTrue(Form.DBGrid1.Columns[0] is TColumn, 'the columns are TColumn');
  Form.DBGrid1.OnTitleClick(TColumn(Form.DBGrid1.Columns[0]));
  CheckEquals('Name0' + IntToStr(Form.DBGrid1.Columns[0].Width), Form.Caption, 'the handler');
end;

procedure TEventTypeTests.DefaultDrawing_IsWrittenWhenOff;
begin
  var Form := autofree TForm.CreateNew(nil);
  var Grid := TDBGrid.Create(Form);
  CheckEquals(0, Pos('DefaultDrawing', Written(Grid)), 'on');
  Grid.DefaultDrawing := False;
  CheckTrue(Pos('DefaultDrawing = False', Written(Grid)) > 0, 'off');
end;

initialization
  RegisterTest(TEventTypeTests);

end.
