/// <summary>
///   TListBox as Delphi's: Style, the drawing on Canvas (OnDrawItem, OnMeasureItem) and the virtual styles (Count, OnData,
///   OnDataFind, OnDataObject).
/// </summary>
unit OwnerDrawListTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.TypInfo,
  System.UITypes,
  Winapi.Windows,
  fpcunit,
  testregistry,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Edit,
  Vcl.ListBox,
  Vcl.Direct2D;
{$ENDREGION}

type
  { a control library's list box: written on TCustomListBox with Delphi's names }
  TPortedList = class(TCustomListBox)
  private
    FLog: string;
  protected
    procedure SetStyle(Value: TListBoxStyle); override;
    procedure DrawItem(Index: Integer; Rect: TRect; State: TOwnerDrawState); override;
    procedure MeasureItem(Index: Integer; var Height: Integer); override;
  published
    property OnDrawItem;
    property OnMeasureItem;
  end;

  TOwnerDrawListTests = class(TTestCase)
  private
    FForm: TForm;
    FList: TListBox;
    FOther: TEdit;
    FLog: TStringList;
    FObjects: TStringList;
    procedure DrawItem(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
    procedure DrawRed(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
    procedure MeasureItem(Control: TWinControl; Index: Integer; var Height: Integer);
    procedure PaintItem(ASender: TObject; AD2D: TD2DCanvas; AIndex: Integer; const ARect: TRect;
      ASelected, AHover: Boolean; var AHandled: Boolean);
    procedure Data(Control: TWinControl; Index: Integer; var Data: string);
    procedure DataObject(Control: TWinControl; Index: Integer; var DataObject: TObject);
    function DataFind(Control: TWinControl; FindString: string): Integer;
    procedure Fill(const AItems: array of string);
    function Paint: Vcl.Graphics.TBitmap;
    function Drawn: string;
    procedure SetCountOfAnotherList;
    procedure AddToVirtualList;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Style_IsPublished;
    procedure Fixed_States;
    procedure Fixed_WhatIsDrawnIsThere;
    procedure Fixed_DoesNotMeasure;
    procedure Fixed_LongItemIsDrawnToItsWidth;
    procedure Standard_DoesNotAsk;
    procedure Default_DrawsTheText;
    procedure Multi_EverySelectedItem;
    procedure CheckBoxes_AreTheLists;
    procedure Header_IsNotDrawnByTheHandler;
    procedure Variable_Heights;
    procedure Variable_AsksOnceForAPaint;
    procedure PaintEvent_ComesFirst;
    procedure Ported_VirtualsAreCalled;
    procedure Virtual_CountAndData;
    procedure Virtual_ManyRowsAskOnlyForThoseSeen;
    procedure Virtual_Find;
    procedure Virtual_Typing;
    procedure Virtual_Objects;
    procedure Virtual_HidesTheItems_AndGivesThemBack;
    procedure Virtual_TakesNoItems;
    procedure VirtualOwnerDraw_Draws;
  end;

implementation

type
  TListAccess = class(TCustomListBox);

function StateText(AState: TOwnerDrawState): string;
begin
  Result := '';
  if odSelected in AState then
    Result := Result + ' selected';
  if odFocused in AState then
    Result := Result + ' focused';
  if odDisabled in AState then
    Result := Result + ' disabled';
end;

{ TPortedList }

procedure TPortedList.SetStyle(Value: TListBoxStyle);
begin
  inherited SetStyle(Value);
  FLog := FLog + 'SetStyle ';
end;

procedure TPortedList.DrawItem(Index: Integer; Rect: TRect; State: TOwnerDrawState);
begin
  FLog := FLog + 'DrawItem ' + IntToStr(Index) + ' ';
end;

procedure TPortedList.MeasureItem(Index: Integer; var Height: Integer);
begin
  FLog := FLog + 'MeasureItem ' + IntToStr(Index) + ' ';
  Height := 33;
end;

{ TOwnerDrawListTests }

procedure TOwnerDrawListTests.SetUp;
begin
  FLog := TStringList.Create;
  FObjects := TStringList.Create;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
  FList := TListBox.Create(FForm);
  FList.Parent := FForm;
  FList.SetBounds(10, 10, 200, 150);
  FList.ItemHeight := 20;
  FOther := TEdit.Create(FForm);
  FOther.Parent := FForm;
  FOther.SetBounds(10, 200, 100, 24);
  FForm.Show;
  FOther.SetFocus;
end;

procedure TOwnerDrawListTests.TearDown;
begin
  FForm.Free;
  FObjects.Free;
  FLog.Free;
end;

procedure TOwnerDrawListTests.Fill(const AItems: array of string);
begin
  for var Text in AItems do
    FList.Strings.Add(Text);
end;

procedure TOwnerDrawListTests.DrawItem(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
begin
  AssertSame('Control is the list', FList, Control);
  FLog.Add(IntToStr(Index) + StateText(State));
end;

procedure TOwnerDrawListTests.DrawRed(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
begin
  var Target := (Control as TListBox).Canvas;
  Target.Brush.Color := if Index = 0 then clRed else clBlue;
  Target.FillRect(Rect);
  FLog.Add(Format('%d %d,%d,%d,%d', [Index, Rect.Left, Rect.Top, Rect.Right, Rect.Bottom]));
end;

procedure TOwnerDrawListTests.MeasureItem(Control: TWinControl; Index: Integer; var Height: Integer);
begin
  FLog.Add(Format('measure %d %d', [Index, Height]));
  Height := 20 + Index * 10;
end;

procedure TOwnerDrawListTests.PaintItem(ASender: TObject; AD2D: TD2DCanvas; AIndex: Integer; const ARect: TRect;
  ASelected, AHover: Boolean; var AHandled: Boolean);
begin
  FLog.Add('paint ' + IntToStr(AIndex));
  AHandled := AIndex = 0;
end;

procedure TOwnerDrawListTests.Data(Control: TWinControl; Index: Integer; var Data: string);
begin
  FLog.Add('data ' + IntToStr(Index));
  Data := 'row ' + IntToStr(Index);
end;

procedure TOwnerDrawListTests.DataObject(Control: TWinControl; Index: Integer; var DataObject: TObject);
begin
  DataObject := if Index = 2 then FObjects else nil;
end;

function TOwnerDrawListTests.DataFind(Control: TWinControl; FindString: string): Integer;
begin
  FLog.Add('find ' + FindString);
  Result := if FindString.Contains('x') then -1 else 500;
end;

function TOwnerDrawListTests.Paint: Vcl.Graphics.TBitmap;
begin
  Result := Vcl.Graphics.TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.SetSize(FList.Width, FList.Height);
  FList.PaintTo(Result.Canvas, 0, 0);
end;

function TOwnerDrawListTests.Drawn: string;
begin
  FLog.Clear;
  Paint.Free;
  Result := string.Join('|', FLog.ToStringArray);
end;

procedure TOwnerDrawListTests.Style_IsPublished;
begin
  AssertTrue('the inspector offers it', IsPublishedProp(FList, 'Style') and (PropType(FList, 'Style') = tkEnumeration));
  FList.Style := lbOwnerDrawVariable;
  AssertEquals('lbOwnerDrawVariable', GetEnumProp(FList, 'Style'));
  for var EventName in ['OnDrawItem', 'OnMeasureItem', 'OnData', 'OnDataFind', 'OnDataObject'] do
    AssertTrue(EventName, IsPublishedProp(FList, EventName));
end;

procedure TOwnerDrawListTests.Fixed_States;
begin
  Fill(['one', 'two', 'three']);
  FList.Style := lbOwnerDrawFixed;
  FList.OnDrawItem := DrawItem;
  AssertEquals('0|1|2', Drawn);
  FList.ItemIndex := 1;
  AssertEquals('without the focus', '0|1 selected|2', Drawn);
  FList.SetFocus;
  AssertEquals('with it', '0|1 selected focused|2', Drawn);
  FList.Items[2].Enabled := False;
  AssertEquals('an item that cannot be chosen', '0|1 selected focused|2 disabled', Drawn);
end;

procedure TOwnerDrawListTests.Fixed_WhatIsDrawnIsThere;
begin
  Fill(['one', 'two']);
  FList.Style := lbOwnerDrawFixed;
  FList.OnDrawItem := DrawRed;
  var Picture := Paint;
  try
    AssertEquals('0 1,0,199,20', FLog[0]);
    AssertEquals('the first', IntToHex(clRed), IntToHex(Picture.Canvas.Pixels[20, 10]));
    AssertEquals('its last line', IntToHex(clRed), IntToHex(Picture.Canvas.Pixels[20, 19]));
    AssertEquals('the second', IntToHex(clBlue), IntToHex(Picture.Canvas.Pixels[20, 20]));
    AssertTrue('below them the list', Picture.Canvas.Pixels[20, 60] <> clBlue);
  finally
    Picture.Free;
  end;
end;

procedure TOwnerDrawListTests.Fixed_DoesNotMeasure;
begin
  Fill(['one']);
  FList.Style := lbOwnerDrawFixed;
  FList.OnMeasureItem := MeasureItem;
  AssertEquals('', Drawn);
end;

procedure TOwnerDrawListTests.Fixed_LongItemIsDrawnToItsWidth;
begin
  Fill(['one', 'two']);
  FList.Style := lbOwnerDrawFixed;
  FList.ScrollWidth := 5000;
  FList.OnDrawItem := DrawRed;
  AssertTrue(Drawn.StartsWith('0 1,0,5000,20'));
end;

procedure TOwnerDrawListTests.Standard_DoesNotAsk;
begin
  Fill(['one']);
  FList.OnDrawItem := DrawItem;
  FList.OnMeasureItem := MeasureItem;
  AssertEquals('', Drawn);
end;

procedure TOwnerDrawListTests.Default_DrawsTheText;
begin
  Fill(['MMMM']);
  FList.Style := lbOwnerDrawFixed;
  FList.ParentFont := False;
  FList.Font.Color := clRed;
  var Picture := Paint;
  try
    var Reddish := 0;
    for var Row := 1 to 19 do
      for var Column := 2 to 60 do
      begin
        var Color := ColorToRGB(Picture.Canvas.Pixels[Column, Row]);
        if (GetRValue(Color) > 180) and (GetGValue(Color) < 120) then
          Inc(Reddish);
      end;
    AssertTrue(Format('the text is written: %d', [Reddish]), Reddish > 20);
  finally
    Picture.Free;
  end;
end;

procedure TOwnerDrawListTests.Multi_EverySelectedItem;
begin
  Fill(['one', 'two', 'three']);
  FList.Style := lbOwnerDrawFixed;
  FList.OnDrawItem := DrawItem;
  FList.MultiSelect := True;
  FList.Selected[0] := True;
  FList.Selected[2] := True;
  AssertEquals('0 selected|1|2 selected', Drawn);
end;

procedure TOwnerDrawListTests.CheckBoxes_AreTheLists;
begin
  Fill(['one']);
  FList.Style := lbOwnerDrawFixed;
  FList.ShowCheckBoxes := True;
  FList.OnDrawItem := DrawRed;
  AssertEquals('the box stays free', '0 30,0,199,20', Drawn);
end;

procedure TOwnerDrawListTests.Header_IsNotDrawnByTheHandler;
begin
  FList.AddGroupHeader('Group');
  Fill(['one']);
  FList.Style := lbOwnerDrawVariable;
  FList.OnDrawItem := DrawItem;
  AssertEquals('1', Drawn);
end;

procedure TOwnerDrawListTests.Variable_Heights;
begin
  Fill(['one', 'two', 'three']);
  FList.Style := lbOwnerDrawVariable;
  FList.OnMeasureItem := MeasureItem;
  FList.OnDrawItem := DrawRed;
  AssertEquals(20, FList.ItemRect(0).Height);
  AssertEquals(30, FList.ItemRect(1).Height);
  AssertEquals(50, FList.ItemRect(2).Top);
  AssertEquals(2, FList.ItemAtY(55));
  AssertEquals('each asked with ItemHeight', 'measure 0 20|measure 1 20|measure 2 20', string.Join('|', FLog.ToStringArray));
  AssertEquals('0 1,0,199,20|1 1,20,199,50|2 1,50,199,90', Drawn);
end;

procedure TOwnerDrawListTests.Variable_AsksOnceForAPaint;
begin
  Fill(['one', 'two']);
  FList.Style := lbOwnerDrawVariable;
  FList.OnMeasureItem := MeasureItem;
  Drawn;
  AssertEquals('known already', '', Drawn);
  FList.Strings.Add('three');
  AssertTrue('a new item: ' + Drawn, FLog.Text.Contains('measure 2'));
end;

procedure TOwnerDrawListTests.PaintEvent_ComesFirst;
begin
  Fill(['one', 'two']);
  FList.Style := lbOwnerDrawFixed;
  FList.OnDrawItem := DrawItem;
  FList.OnPaintItem := PaintItem;
  AssertEquals('paint 0|paint 1|1', Drawn);
end;

procedure TOwnerDrawListTests.Ported_VirtualsAreCalled;
begin
  var Ported := TPortedList.Create(FForm);
  Ported.Parent := FForm;
  Ported.SetBounds(220, 10, 100, 100);
  Ported.Strings.Add('one');
  Ported.Style := lbOwnerDrawVariable;
  AssertEquals(33, Ported.ItemRect(0).Height);
  var Picture := Vcl.Graphics.TBitmap.Create;
  try
    Picture.SetSize(100, 100);
    Ported.PaintTo(Picture.Canvas, 0, 0);
  finally
    Picture.Free;
  end;
  AssertTrue(Ported.FLog, Ported.FLog.StartsWith('SetStyle MeasureItem 0 ') and Ported.FLog.EndsWith(' DrawItem 0 '));
end;

procedure TOwnerDrawListTests.Virtual_CountAndData;
begin
  FList.Style := lbVirtual;
  FList.OnData := Data;
  AssertEquals('nothing yet', 0, FList.Count);
  FList.Count := 1000;
  AssertEquals(1000, FList.Count);
  AssertEquals('row 7', FList.Strings[7]);
  AssertEquals(1000, FList.Strings.Count);
  FList.ItemIndex := 999;
  AssertEquals(999, FList.ItemIndex);
  FList.Count := 0;
  AssertEquals(0, FList.Count);
  AssertEquals(-1, FList.ItemIndex);
end;

procedure TOwnerDrawListTests.Virtual_ManyRowsAskOnlyForThoseSeen;
begin
  FList.Style := lbVirtual;
  FList.OnData := Data;
  FList.Count := 1000000;
  Drawn;
  AssertTrue(Format('%d questions', [FLog.Count]), (FLog.Count >= 7) and (FLog.Count < 40));
  AssertTrue(FLog.IndexOf('data 0') >= 0);
  AssertTrue(FLog.IndexOf('data 9') < 0);
end;

procedure TOwnerDrawListTests.Virtual_Find;
begin
  FList.Style := lbVirtual;
  FList.OnData := Data;
  FList.Count := 1000;
  AssertEquals('by the texts', 20, FList.FindItem('row 20'));
  FList.OnDataFind := DataFind;
  AssertEquals('by the application', 500, FList.FindItem('row 20'));
  AssertEquals(-1, FList.FindItem('x'));
end;

procedure TOwnerDrawListTests.Virtual_Typing;
begin
  FList.Style := lbVirtual;
  FList.OnData := Data;
  FList.OnDataFind := DataFind;
  FList.Count := 1000;
  FList.SetFocus;
  FList.ItemIndex := 3;
  var Letter: Char := 'r';
  TListAccess(TCustomListBox(FList)).KeyPress(Letter);
  AssertEquals('the next row has it too', 4, FList.ItemIndex);
  Letter := 'x';
  TListAccess(TCustomListBox(FList)).KeyPress(Letter);
  AssertEquals('nowhere: it stays', 4, FList.ItemIndex);
end;

procedure TOwnerDrawListTests.Virtual_Objects;
begin
  FList.Style := lbVirtual;
  FList.OnData := Data;
  FList.OnDataObject := DataObject;
  FList.Count := 5;
  AssertSame(FObjects, FList.Strings.Objects[2]);
  AssertNull(FList.Strings.Objects[3]);
end;

procedure TOwnerDrawListTests.Virtual_HidesTheItems_AndGivesThemBack;
begin
  Fill(['one', 'two']);
  FList.ItemIndex := 1;
  FList.Style := lbVirtual;
  AssertEquals(0, FList.Count);
  AssertEquals('the item is not shown', -1, FList.ItemIndex);
  FList.OnData := Data;
  FList.Count := 3;
  FList.Style := lbStandard;
  AssertEquals(2, FList.Count);
  AssertEquals('one', FList.Strings[0]);
end;

procedure TOwnerDrawListTests.SetCountOfAnotherList;
begin
  FList.Count := 5;
end;

procedure TOwnerDrawListTests.AddToVirtualList;
begin
  FList.Strings.Add('lost');
end;

procedure TOwnerDrawListTests.Virtual_TakesNoItems;
begin
  AssertException('Count of a list with items', EInvalidOperation, SetCountOfAnotherList);
  FList.Style := lbVirtual;
  AssertException('an item nobody would see', EInvalidOperation, AddToVirtualList);
end;

procedure TOwnerDrawListTests.VirtualOwnerDraw_Draws;
begin
  FList.Style := lbVirtualOwnerDraw;
  FList.OnDrawItem := DrawItem;
  FList.Count := 2;
  AssertEquals('0|1', Drawn);
end;

initialization
  RegisterTest(TOwnerDrawListTests);

end.
