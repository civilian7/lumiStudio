unit PdfPrintTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Math,
  System.IOUtils,
  System.ZLib,
  System.Generics.Collections,
  Winapi.Windows,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Canvas,
  Vcl.Printers,
  Vcl.PrintExport,
  Vcl.PrintPdf,
  Vcl.Grid,
  Vcl.ListView,
  Vcl.TreeView,
  Reporting.Fonts,
  Reporting.Pages,
  Reporting.PdfCrypt,
  Vcl.Report;
{$ENDREGION}

type
  TPdfPrintTests = class(TTestCase)
  published
    procedure Grid_TextIsTextAndLinesAreLines;
    procedure Grid_PagesAsPicturesWhenAsked;
    procedure SamePages_SameBytes;
    procedure Password_LocksTheFile;
    procedure ListAndTree_PrintAsText;
    procedure ReportPages_ARangeWithAStamp;
    procedure OddOrEvenPages;
    procedure Drawing_ShadesLayersAndOnePicture;
    procedure Replaced_PartsAreNamed;
    procedure Sizes_FiftyPages;
  end;

implementation

type
  { A PDF read back: its objects, its streams opened, the text of its pages by the fonts' own maps }
  TPdfRead = class
  private
    FBytes: TBytes;
    FObjects: TDictionary<Integer, string>;
    FStreams: TDictionary<Integer, string>;
    function Latin(const ABytes: TBytes): string;
    function NumberAfter(const AText, AKey: string): Integer;
    procedure ReadObjects;
  public
    constructor Create(const ABytes: TBytes);
    destructor Destroy; override;
    function PageCount: Integer;
    function Count(const AEntry: string): Integer;
    { every page's content, one after the other }
    function Contents: string;
    { the text shown, a line break between what is shown apart }
    function Text: string;
    { letters alone: a word is found however its glyphs were placed }
    function Letters: string;
    function Whole: string;
  end;

  { a page of shapes: what a canvas draws that is not a table }
  TDrawnDocument = class(TInterfacedObject, IPrintable)
    function PreparePrint(const APage: TPrintPageInfo): Integer;
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
  end;

  { what a PDF has no word for, and what it has one for only by another road }
  TOddDocument = class(TInterfacedObject, IPrintable)
    function PreparePrint(const APage: TPrintPageInfo): Integer;
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
  end;

const
  { a fixed day: the file's date is then the same each time }
  FixedDay = 46000.5;

{$REGION 'TPdfRead'}
constructor TPdfRead.Create(const ABytes: TBytes);
begin
  inherited Create;
  FBytes := ABytes;
  FObjects := TDictionary<Integer, string>.Create;
  FStreams := TDictionary<Integer, string>.Create;
  ReadObjects;
end;

destructor TPdfRead.Destroy;
begin
  FStreams.Free;
  FObjects.Free;
  inherited;
end;

function TPdfRead.Latin(const ABytes: TBytes): string;
begin
  SetLength(Result, Length(ABytes));
  for var I := 0 to High(ABytes) do
    Result[I + 1] := Char(ABytes[I]);
end;

function TPdfRead.Whole: string;
begin
  Result := Latin(FBytes);
end;

function TPdfRead.NumberAfter(const AText, AKey: string): Integer;
begin
  Result := 0;
  var Place := Pos(AKey, AText);
  if Place = 0 then
    Exit;
  Inc(Place, Length(AKey));
  while (Place <= Length(AText)) and (AText[Place] = ' ') do
    Inc(Place);
  var Digits := '';
  while (Place <= Length(AText)) and CharInSet(AText[Place], ['0'..'9']) do
  begin
    Digits := Digits + AText[Place];
    Inc(Place);
  end;
  Result := StrToIntDef(Digits, 0);
end;

procedure TPdfRead.ReadObjects;
begin
  var All := Whole;
  var Place := 1;
  while True do
  begin
    var Start := Pos(' 0 obj'#10, All, Place);
    if Start = 0 then
      Break;
    var NumberStart := Start;
    while (NumberStart > 1) and CharInSet(All[NumberStart - 1], ['0'..'9']) do
      Dec(NumberStart);
    var Number := StrToIntDef(Copy(All, NumberStart, Start - NumberStart), 0);
    var Body := Start + 7;
    var StreamAt := Pos('stream'#10, All, Body);
    var Ending := Pos('endobj', All, Body);
    if (StreamAt > 0) and (StreamAt < Ending) then
    begin
      var Entries := Copy(All, Body, StreamAt - Body);
      var Size := NumberAfter(Entries, '/Length ');
      var Squeezed := Copy(FBytes, StreamAt + 6, Size);
      FObjects.AddOrSetValue(Number, Entries);
      if Pos('/FlateDecode', Entries) > 0 then
      begin
        var Opened: TBytes;
        try
          ZDecompress(Squeezed, Opened);
        except
          Opened := nil;
        end;
        FStreams.AddOrSetValue(Number, Latin(Opened));
      end
      else
        FStreams.AddOrSetValue(Number, Latin(Squeezed));
      Place := StreamAt + 6 + Size;
    end
    else
    begin
      FObjects.AddOrSetValue(Number, Copy(All, Body, Ending - Body));
      Place := Ending;
    end;
  end;
end;

function TPdfRead.PageCount: Integer;
begin
  Result := 0;
  for var Entries in FObjects.Values do
    if Pos('/Type/Pages', Entries) > 0 then
      Result := NumberAfter(Entries, '/Count ');
end;

function TPdfRead.Count(const AEntry: string): Integer;
begin
  Result := 0;
  for var Entries in FObjects.Values do
    if Pos(AEntry, Entries) > 0 then
      Inc(Result);
end;

function TPdfRead.Contents: string;
begin
  Result := '';
  var Numbers := FObjects.Keys.ToArray;
  TArray.Sort<Integer>(Numbers);
  for var Number in Numbers do
    if Pos('/Type/Page/', FObjects[Number]) > 0 then
    begin
      var Content := NumberAfter(FObjects[Number], '/Contents ');
      if FStreams.ContainsKey(Content) then
        Result := Result + FStreams[Content] + #10;
    end;
  { what a layer holds is drawn apart, in a form }
  for var Number in Numbers do
    if Pos('/Subtype/Form', FObjects[Number]) > 0 then
      Result := Result + FStreams[Number] + #10;
end;

function TPdfRead.Text: string;
begin
  { the fonts by the names the pages call them, each with what its glyphs stand for }
  var Maps := TObjectDictionary<string, TDictionary<string, string>>.Create([doOwnsValues]);
  try
    for var Entries in FObjects.Values do
    begin
      var Fonts := Pos('/Font<<', Entries);
      if (Fonts = 0) or (Pos('/XObject', Entries) = 0) then
        Continue;
      var Listed := Copy(Entries, Fonts + 7, Pos('>>', Entries, Fonts) - Fonts - 7);
      for var Part in Listed.Split(['/'], TStringSplitOptions.ExcludeEmpty) do
      begin
        var Words := Part.Trim.Split([' ']);
        if Length(Words) < 2 then
          Continue;
        var Font := FObjects[StrToIntDef(Words[1], 0)];
        var Map := TDictionary<string, string>.Create;
        Maps.Add(Words[0], Map);
        var Lines := FStreams[NumberAfter(Font, '/ToUnicode ')].Split([#10]);
        for var Line in Lines do
          if (Length(Line) > 8) and (Line[1] = '<') and (Line[6] = '>') and (Pos('> <', Line) = 6) then
          begin
            var Code := Copy(Line, 2, 4);
            var Hex := Copy(Line, 9, Length(Line) - 9);
            var Spoken := '';
            for var I := 0 to Length(Hex) div 4 - 1 do
              Spoken := Spoken + Char(StrToInt('$' + Copy(Hex, I * 4 + 1, 4)));
            Map.AddOrSetValue(Code, Spoken);
          end;
      end;
    end;

    var Builder := TStringBuilder.Create;
    try
      var Content := Contents;
      var Current: TDictionary<string, string> := nil;
      var Place := 1;
      while Place <= Length(Content) do
      begin
        if Copy(Content, Place, 3) = 'BT ' then
        begin
          Builder.Append(#10);
          var Name := Copy(Content, Place + 4, Pos(' ', Content, Place + 4) - Place - 4);
          if not Maps.TryGetValue(Name, Current) then
            Current := nil;
          Inc(Place, 3);
        end
        else if (Content[Place] = '<') and (Current <> nil) and (Place > 1) and CharInSet(Content[Place - 1], ['[', ' ']) and
          (Copy(Content, Place, 5) <> '</Act') then
        begin
          var Ending := Pos('>', Content, Place);
          var Hex := Copy(Content, Place + 1, Ending - Place - 1);
          for var I := 0 to Length(Hex) div 4 - 1 do
          begin
            var Spoken: string;
            if Current.TryGetValue(Copy(Hex, I * 4 + 1, 4), Spoken) then
              Builder.Append(Spoken);
          end;
          Place := Ending + 1;
        end
        else
          Inc(Place);
      end;
      Result := Builder.ToString;
    finally
      Builder.Free;
    end;
  finally
    Maps.Free;
  end;
end;

function TPdfRead.Letters: string;
begin
  Result := Text.Replace(#10, '');
end;
{$ENDREGION}

{$REGION 'TDrawnDocument'}
function TDrawnDocument.PreparePrint(const APage: TPrintPageInfo): Integer;
begin
  Result := 1;
end;

procedure TDrawnDocument.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
begin
  var Area := APage.ContentRect;
  { a shade from one colour to the other }
  ACanvas.FillRectGradient(RectF(Area.Left, Area.Top, Area.Left + 300, Area.Top + 60), TColorArgb.FromARGB(255, 30, 80, 200),
    TColorArgb.FromARGB(255, 240, 240, 255), False);
  { half seen, the two as one }
  ACanvas.PushOpacity(0.5);
  ACanvas.FillRect(RectF(Area.Left, Area.Top + 80, Area.Left + 120, Area.Top + 160), TColorArgb.FromARGB(255, 200, 0, 0));
  ACanvas.FillEllipse(RectF(Area.Left + 60, Area.Top + 100, Area.Left + 200, Area.Top + 180),
    TColorArgb.FromARGB(255, 0, 140, 0));
  ACanvas.PopClip;
  { a corner cut round }
  ACanvas.PushClipRoundRect(RectF(Area.Left, Area.Top + 200, Area.Left + 200, Area.Top + 260), 16);
  ACanvas.FillRect(RectF(Area.Left, Area.Top + 200, Area.Left + 200, Area.Top + 260), TColorArgb.FromARGB(255, 250, 200, 60));
  ACanvas.PopClip;
  { a dashed outline }
  ACanvas.BeginPath;
  ACanvas.MoveTo(Area.Left, Area.Top + 290);
  ACanvas.LineTo(Area.Left + 300, Area.Top + 290);
  ACanvas.LineTo(Area.Left + 300, Area.Top + 340);
  ACanvas.StrokePathDashed(TColorArgb.FromARGB(255, 0, 0, 0), 1.5, False);
  ACanvas.DrawLine(Area.Left, Area.Top + 360, Area.Left + 300, Area.Top + 360, TColorArgb.FromARGB(128, 0, 0, 255), 3);

  { one picture, drawn three times: a red square with a see-through corner }
  var Dots: array[0..15, 0..15, 0..3] of Byte;
  for var I := 0 to 15 do
    for var J := 0 to 15 do
    begin
      Dots[I, J, 0] := 0;
      Dots[I, J, 1] := 0;
      Dots[I, J, 2] := 255;
      Dots[I, J, 3] := if (I < 8) and (J < 8) then 0 else 255;
    end;
  var Mark := ACanvas.CreateImage(16, 16, @Dots[0, 0, 0], 64, scpfBgra32);
  for var I := 0 to 2 do
    ACanvas.DrawImage(Mark, RectF(Area.Left + I * 60, Area.Top + 400, Area.Left + I * 60 + 48, Area.Top + 448), 1, False);
  ACanvas.ReleaseImage(Mark);

  ACanvas.SetFont('Malgun Gothic', 14, True);
  ACanvas.DrawText('도형과 글자 Shapes', Area.Left, Area.Top + 480, TColorArgb.FromARGB(255, 0, 0, 0));
  ACanvas.DrawText('기울인 글자', Area.Left + 100, Area.Top + 540, TColorArgb.FromARGB(255, 90, 0, 90), taLeftJustify, 30);
end;
{$ENDREGION}

{$REGION 'TOddDocument'}
function TOddDocument.PreparePrint(const APage: TPrintPageInfo): Integer;
begin
  Result := 1;
end;

procedure TOddDocument.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
begin
  var Area := APage.ContentRect.Round;
  var Black := TColorArgb.FromARGB(255, 0, 0, 0);

  { a small picture laid like tiles: a brush a PDF has not }
  var Dots: array[0..7, 0..7, 0..3] of Byte;
  for var I := 0 to 7 do
    for var J := 0 to 7 do
    begin
      Dots[I, J, 0] := if (I + J) mod 2 = 0 then 255 else 40;
      Dots[I, J, 1] := 120;
      Dots[I, J, 2] := 40;
      Dots[I, J, 3] := 255;
    end;
  var Tile := ACanvas.CreateImage(8, 8, @Dots[0, 0, 0], 32, scpfBgra32);
  ACanvas.FillRectImageTiled(Rect(Area.Left, Area.Top, Area.Left + 120, Area.Top + 60), Tile, Rect(0, 0, 8, 8));
  ACanvas.ReleaseImage(Tile);

  { a shade around a centre }
  var Stops: TArray<TGradientStop>;
  SetLength(Stops, 3);
  Stops[0].Color := clYellow;
  Stops[0].Alpha := 1;
  Stops[0].Offset := 0;
  Stops[1].Color := clRed;
  Stops[1].Alpha := 1;
  Stops[1].Offset := 0.6;
  Stops[2].Color := clNavy;
  Stops[2].Alpha := 1;
  Stops[2].Offset := 1;
  ACanvas.FillRadialGradientEx(Rect(Area.Left + 160, Area.Top, Area.Left + 320, Area.Top + 100), Stops,
    Point(Area.Left + 240, Area.Top + 50), 80, 50);

  { a face with one outline for every weight: its letters cannot be embedded as they are drawn }
  ACanvas.SetFont('Bahnschrift', 16);
  ACanvas.DrawText('Variable 0123', Area.Left, Area.Top + 120, Black);
  { colour layers; a letter the face has not, taken from another; a line under, a line through, and cut short }
  ACanvas.SetFont('Malgun Gothic', 16);
  ACanvas.DrawText('웃음 ' + #$D83D#$DE00 + ' ไทย', Area.Left, Area.Top + 160, Black);
  ACanvas.Font.Name := 'Malgun Gothic';
  ACanvas.Font.Size := 11;
  ACanvas.DrawTextRect(Rect(Area.Left, Area.Top + 200, Area.Left + 150, Area.Top + 226),
    '밑줄 그은 아주 긴 글자는 잘립니다', taLeftJustify, clBlack, 1, 4, True, True, True);
end;
{$ENDREGION}

{$REGION 'helpers'}
function OutFile(const AName: string): string;
begin
  Result := TPath.Combine(ExtractFilePath(ParamStr(0)), AName);
end;

function ReadPdf(const AFileName: string): TPdfRead;
begin
  Result := TPdfRead.Create(TFile.ReadAllBytes(AFileName));
end;

{ three columns and a heading, ARows rows: Korean, English, an amount }
function LedgerGrid(AHost: TForm; ARows: Integer): TGrid;
begin
  Result := TGrid.Create(AHost);
  Result.Parent := AHost;
  Result.Align := alClient;
  var Titles := TArray<string>.Create('거래처', 'Item', '금액');
  for var I := 0 to 2 do
  begin
    Result.Columns.Add.Width := 170 - I * 20;
    Result.Columns[I].Title := Titles[I];
  end;
  Result.RowCount := ARows;
  for var I := 0 to ARows - 1 do
  begin
    Result.Cells[0, I] := Format('한빛상사 %d호점', [I + 1]);
    Result.Cells[1, I] := Format('Item No. %d', [I + 1]);
    Result.Cells[2, I] := FormatFloat('#,##0', 1234567 + I * 1000);
  end;
end;

function HostForm: TForm;
begin
  Result := TForm.CreateNew(nil);
  Result.Position := poDesigned;
  Result.SetBounds(-20000, 0, 640, 480);
end;
{$ENDREGION}

{$REGION 'the tests'}
procedure TPdfPrintTests.Grid_TextIsTextAndLinesAreLines;
begin
  var Host := HostForm;
  try
    var Grid := LedgerGrid(Host, 60);
    Host.Show;
    Application.ProcessMessages;

    var FileName := OutFile('ledger-vector.pdf');
    var Options := TPrintOptions.Default;
    Options.Title := '거래처 원장';
    var Printed: IPrintable := Grid;
    Chk.IsTrue(SavePrintableToPdf(Printed, FileName, Options), 'written');
    var Made := TPrintPdf.LastResult;
    Chk.IsTrue(Made.IsVector, 'nothing replaced by a picture: ' + string.Join('; ', Made.Notes));

    var Pdf := ReadPdf(FileName);
    try
      Chk.AreEqual(Made.Pages, Pdf.PageCount, 'the pages the result says');
      Chk.AreEqual(0, Pdf.Count('/Subtype/Image'), 'no picture in it');
      var Letters := Pdf.Letters;
      { the heading, the first row and the last: Korean, English, digits }
      for var Word in TArray<string>.Create('거래처', '금액', 'Item', '한빛상사 1호점', '한빛상사 60호점', 'Item No. 60',
        '1,234,567', '1,293,567') do
        Chk.IsTrue(Pos(Word, Letters) > 0, 'found as text: ' + Word);
      { a cell is one piece of text: copied whole, not letter by letter }
      Chk.IsTrue(Pos(#10'한빛상사 1호점'#10, Pdf.Text + #10) > 0, 'a cell is shown as one text');
      { the faces cut down to their glyphs: far from the megabytes of a Korean face }
      Chk.IsTrue(Pdf.Count('/FontFile2') >= 1, 'a face in the file');
      Chk.IsTrue(Pos('+', Pdf.Whole) > 0, 'cut down');
      Chk.IsTrue(TFile.GetSize(FileName) < 200 * 1024, Format('small: %d bytes', [TFile.GetSize(FileName)]));
      { the ruling is drawn, not pictured }
      var Content := Pdf.Contents;
      Chk.IsTrue((Pos(' re f', Content) > 0) or (Pos(' re S', Content) > 0) or (Pos(' l S', Content) > 0),
        'rectangles and lines');

      { the same pages as when each is a picture: the breaks are the canvas's, not the file's }
      Options.ExportOptions := [peoRasterPages];
      Chk.IsTrue(SavePrintableToPdf(Printed, OutFile('ledger-pictures.pdf'), Options), 'as pictures');
      var Pictured := ReadPdf(OutFile('ledger-pictures.pdf'));
      try
        Chk.AreEqual(Pictured.PageCount, Pdf.PageCount, 'as many pages as pictures of them');
        Chk.IsTrue(TFile.GetSize(FileName) < TFile.GetSize(OutFile('ledger-pictures.pdf')), 'and smaller than they');
      finally
        Pictured.Free;
      end;
    finally
      Pdf.Free;
    end;
  finally
    Host.Free;
  end;
end;

procedure TPdfPrintTests.Grid_PagesAsPicturesWhenAsked;
begin
  var Host := HostForm;
  try
    var Grid := LedgerGrid(Host, 120);
    Host.Show;
    Application.ProcessMessages;

    var Printed: IPrintable := Grid;
    var Options := TPrintOptions.Default;
    var Vector := OutFile('pages-vector.pdf');
    var Pictures := OutFile('pages-pictures.pdf');
    Chk.IsTrue(SavePrintableToPdf(Printed, Vector, Options, False, 0, 0, 96), 'as text');
    Chk.IsTrue(TPrintPdf.LastResult.IsVector, 'as text, all of it');
    Options.ExportOptions := [peoRasterPages];
    Chk.IsTrue(SavePrintableToPdf(Printed, Pictures, Options, False, 0, 0, 96), 'as pictures');
    Chk.AreEqual(TPrintPdf.LastResult.Pages, TPrintPdf.LastResult.PicturePages, 'every page a picture');

    var First := ReadPdf(Vector);
    var Second := ReadPdf(Pictures);
    try
      Chk.IsTrue(First.PageCount >= 2, 'several pages');
      Chk.AreEqual(Second.PageCount, First.PageCount, 'the same pages either way');
      Chk.AreEqual(Second.PageCount, Second.Count('/Subtype/Image'), 'a picture a page');
      Chk.AreEqual('', Second.Letters, 'no text in pictures');
      Chk.IsTrue(Pos('한빛상사 120호점', First.Letters) > 0, 'the last row is on the last page');
      Chk.IsTrue(TFile.GetSize(Vector) < TFile.GetSize(Pictures), 'and smaller');
    finally
      Second.Free;
      First.Free;
    end;

    { the filter by its extension, some of the pages: still text }
    Options := TPrintOptions.Default;
    Options.FromPage := 2;
    Options.ToPage := 2;
    Chk.AreEqual(1, TPrintExport.SaveToFile(Printed, Vector, Options, 210, 297, 96), 'one file');
    var Ranged := ReadPdf(Vector);
    try
      Chk.AreEqual(1, Ranged.PageCount, 'the page asked for');
      Chk.IsTrue(Pos('한빛상사 1호점', Ranged.Letters) = 0, 'not the first page');
      Chk.IsTrue(Pos('한빛상사', Ranged.Letters) > 0, 'its rows as text');
    finally
      Ranged.Free;
    end;
  finally
    Host.Free;
  end;
end;

procedure TPdfPrintTests.SamePages_SameBytes;
begin
  var Host := HostForm;
  try
    var Grid := LedgerGrid(Host, 60);
    Host.Show;
    Application.ProcessMessages;

    var Printed: IPrintable := Grid;
    var Settings := TPrintPdfSettings.Default;
    Settings.Created := FixedDay;
    Settings.Author := '간편장부';
    var First := TBytesStream.Create;
    var Second := TBytesStream.Create;
    try
      Chk.IsTrue(TPrintPdf.SaveToStream(Printed, First, TPrintOptions.Default, Settings).Pages > 0, 'written');
      Chk.IsTrue(TPrintPdf.SaveToStream(Printed, Second, TPrintOptions.Default, Settings).Pages > 0, 'written again');
      Chk.AreEqual(First.Size, Second.Size, 'as long');
      Chk.IsTrue(CompareMem(First.Memory, Second.Memory, First.Size), 'byte for byte');
    finally
      Second.Free;
      First.Free;
    end;
  finally
    Host.Free;
  end;
end;

procedure TPdfPrintTests.Password_LocksTheFile;
begin
  var Host := HostForm;
  try
    var Grid := LedgerGrid(Host, 20);
    Host.Show;
    Application.ProcessMessages;

    var Printed: IPrintable := Grid;
    var Settings := TPrintPdfSettings.Default;
    Settings.Protection := TReportPdfProtection.WithPassword('열쇠 1234');
    var FileName := OutFile('ledger-locked.pdf');
    var Made := TPrintPdf.SaveToFile(Printed, FileName, TPrintOptions.Default, Settings);
    Chk.IsTrue(Made.Pages > 0, 'written');
    Chk.IsTrue(Made.IsVector, 'still text under the lock');

    var Pdf := ReadPdf(FileName);
    try
      Chk.IsTrue(Pos('/Encrypt ', Pdf.Whole) > 0, 'the file says it is locked');
      Chk.AreEqual(1, Pdf.Count('/Filter/Standard'), 'by a password');
      { what is locked does not open: no stream of it reads as a page }
      Chk.AreEqual('', Pdf.Letters, 'nothing is read without the password');
      Chk.IsTrue(Pos(' Tf ', Pdf.Contents) = 0, 'the pages are not in the clear');
    finally
      Pdf.Free;
    end;
  finally
    Host.Free;
  end;
end;

procedure TPdfPrintTests.ListAndTree_PrintAsText;
begin
  var Host := HostForm;
  try
    var List := TListView.Create(Host);
    List.Parent := Host;
    List.SetBounds(0, 0, 300, 200);
    List.ViewStyle := lvsReport;
    List.Columns.Add.Width := 200;
    for var I := 1 to 30 do
      List.AddItem(Format('품목 %d번 Row', [I]));

    var Tree := TTreeView.Create(Host);
    Tree.Parent := Host;
    Tree.SetBounds(300, 0, 300, 200);
    var Fruit := Tree.AddNode('과일 Fruit');
    Fruit.AddChild('사과 Apple');
    Fruit.AddChild('배 Pear');
    Fruit.Expanded := True;
    Tree.AddNode('채소 Vegetables');
    Host.Show;
    Application.ProcessMessages;

    var Listed: IPrintable := List;
    var FileName := OutFile('list.pdf');
    Chk.IsTrue(SavePrintableToPdf(Listed, FileName, TPrintOptions.Default), 'the list written');
    Chk.IsTrue(TPrintPdf.LastResult.IsVector, 'the list: ' + string.Join('; ', TPrintPdf.LastResult.Notes));
    var Pdf := ReadPdf(FileName);
    try
      Chk.AreEqual(0, Pdf.Count('/Subtype/Image'), 'the list has no picture');
      Chk.IsTrue(Pos('품목 1번 Row', Pdf.Letters) > 0, 'the first item');
      Chk.IsTrue(Pos('품목 30번 Row', Pdf.Letters) > 0, 'the last item');
    finally
      Pdf.Free;
    end;

    var Branched: IPrintable := Tree;
    FileName := OutFile('tree.pdf');
    Chk.IsTrue(SavePrintableToPdf(Branched, FileName, TPrintOptions.Default), 'the tree written');
    Chk.AreEqual(0, TPrintPdf.LastResult.PicturePages, 'the tree: no page is a picture');
    Pdf := ReadPdf(FileName);
    try
      Chk.IsTrue(Pos('과일 Fruit', Pdf.Letters) > 0, 'a branch');
      Chk.IsTrue(Pos('사과 Apple', Pdf.Letters) > 0, 'a leaf');
      Chk.IsTrue(Pos('채소 Vegetables', Pdf.Letters) > 0, 'the next branch');
    finally
      Pdf.Free;
    end;
  finally
    Host.Free;
  end;
end;

procedure TPdfPrintTests.ReportPages_ARangeWithAStamp;
begin
  var Fonts := TReportFonts.Create;
  var Pages := TReportPages.Create;
  try
    Pages.Title := '견적서';
    for var I := 1 to 3 do
    begin
      var Page := TReportPage.Create(210, 297);
      Pages.Pages.Add(Page);
      var Mark := Default(TReportMark);
      Mark.Kind := rmText;
      Mark.Bounds := TReportRect.Make(20, 20, 170, 10);
      Mark.Text := Format('견적서 %d쪽 Quotation', [I]);
      Mark.Face := Fonts.Face('Malgun Gothic', False, False);
      Mark.FontSize := 12;
      Mark.Color := $FF000000;
      Page.Marks.Add(Mark);
    end;

    { a stamp over them: the pages are then drawn, not written from the report's own marks }
    var Options := ReportPrintOptions(Pages);
    Options.Watermark := TPrintWatermark.Make('대외비');
    Options.FromPage := 2;
    Options.ToPage := 3;
    var FileName := OutFile('quotation-stamped.pdf');
    Chk.IsTrue(SavePrintableToPdf(ReportPrintable(Pages), FileName, Options), 'written');
    Chk.AreEqual(0, TPrintPdf.LastResult.PicturePages, 'drawn as text');

    var Pdf := ReadPdf(FileName);
    try
      Chk.AreEqual(2, Pdf.PageCount, 'the pages asked for');
      Chk.AreEqual(0, Pdf.Count('/Subtype/Image'), 'no picture');
      var Letters := Pdf.Letters;
      { a report's text is drawn word by word: the words are there, the spaces between them are places }
      Chk.IsTrue(Pos('견적서2쪽Quotation', Letters.Replace(' ', '')) > 0, 'the second page''s text');
      Chk.IsTrue(Pos('1쪽', Letters) = 0, 'not the first page');
      Chk.IsTrue(Pos('대외비', Letters) > 0, 'the stamp is text too');
    finally
      Pdf.Free;
    end;

    Options.ExportOptions := [peoRasterPages];
    Chk.IsTrue(SavePrintableToPdf(ReportPrintable(Pages), OutFile('quotation-pictures.pdf'), Options), 'as pictures');
    Chk.AreEqual(2, TPrintPdf.LastResult.PicturePages, 'the same two pages');
  finally
    Pages.Free;
    Fonts.Free;
  end;
end;

{ the odd or the even pages of a range: both ways a PDF is written, and as pictures }
procedure TPdfPrintTests.OddOrEvenPages;
begin
  var Fonts := TReportFonts.Create;
  var Pages := TReportPages.Create;
  try
    for var I := 1 to 5 do
    begin
      var Page := TReportPage.Create(210, 297);
      Pages.Pages.Add(Page);
      var Mark := Default(TReportMark);
      Mark.Kind := rmText;
      Mark.Bounds := TReportRect.Make(20, 20, 170, 10);
      Mark.Text := Format('Sheet%d', [I]);
      Mark.Face := Fonts.Face('Malgun Gothic', False, False);
      Mark.FontSize := 12;
      Mark.Color := $FF000000;
      Page.Marks.Add(Mark);
    end;

    for var Way := 0 to 2 do
    begin
      var Options := ReportPrintOptions(Pages);
      if Way > 0 then
        Options.Watermark := TPrintWatermark.Make('Stamp');
      if Way = 2 then
        Options.ExportOptions := [peoRasterPages];

      Options.PageSet := psOdd;
      var FileName := OutFile(Format('odd-%d.pdf', [Way]));
      Chk.IsTrue(SavePrintableToPdf(ReportPrintable(Pages), FileName, Options), 'written');
      var Pdf := ReadPdf(FileName);
      try
        Chk.AreEqual(3, Pdf.PageCount, Format('way %d: 1, 3 and 5', [Way]));
        if Way < 2 then
          Chk.IsTrue((Pos('Sheet3', Pdf.Letters) > 0) and (Pos('Sheet2', Pdf.Letters) = 0), 'the odd ones');
      finally
        Pdf.Free;
      end;

      Options.PageSet := psEven;
      Options.FromPage := 3;
      Options.ToPage := 5;
      FileName := OutFile(Format('even-%d.pdf', [Way]));
      Chk.IsTrue(SavePrintableToPdf(ReportPrintable(Pages), FileName, Options), 'written');
      Pdf := ReadPdf(FileName);
      try
        Chk.AreEqual(1, Pdf.PageCount, Format('way %d: 4 alone', [Way]));
        if Way < 2 then
          Chk.IsTrue(Pos('Sheet4', Pdf.Letters) > 0, 'the even one of the range');
      finally
        Pdf.Free;
      end;
    end;
  finally
    Pages.Free;
    Fonts.Free;
  end;
end;

procedure TPdfPrintTests.Drawing_ShadesLayersAndOnePicture;
begin
  var Drawn: IPrintable := TDrawnDocument.Create;
  var FileName := OutFile('drawing.pdf');
  Chk.IsTrue(SavePrintableToPdf(Drawn, FileName, TPrintOptions.Default), 'written');
  var Made := TPrintPdf.LastResult;
  Chk.IsTrue(Made.IsVector, 'all of it as it is drawn: ' + string.Join('; ', Made.Notes));

  var Pdf := ReadPdf(FileName);
  try
    Chk.AreEqual(1, Pdf.PageCount);
    Chk.AreEqual(1, Pdf.Count('/ShadingType 2'), 'the shade is a shading');
    Chk.AreEqual(1, Pdf.Count('/Group<</S/Transparency>>'), 'the half-seen pair is one group');
    { drawn three times, in the file once: its dots and what shows through them }
    Chk.AreEqual(2, Pdf.Count('/Subtype/Image'), 'one picture and its mask');
    Chk.AreEqual(1, Pdf.Count('/SMask'), 'the corner shows through');
    var Content := Pdf.Contents;
    Chk.IsTrue(Pos(' sh', Content) > 0, 'shaded');
    Chk.IsTrue(Pos('] 0 d', Content) > 0, 'dashed');
    Chk.IsTrue(Pos(' c ', Content) > 0, 'curves: the ellipse, the round corner');
    Chk.IsTrue(Pos('W n', Content) > 0, 'clipped');
    Chk.IsTrue(Pos('도형과 글자 Shapes', Pdf.Letters) > 0, 'its text');
    Chk.IsTrue(Pos('기울인 글자', Pdf.Letters) > 0, 'the turned text is text');
  finally
    Pdf.Free;
  end;

  { the same page as a picture, to lay beside it }
  var Options := TPrintOptions.Default;
  Options.ExportOptions := [peoRasterPages];
  Chk.IsTrue(SavePrintableToPdf(Drawn, OutFile('drawing-pictures.pdf'), Options), 'as a picture');
end;

procedure TPdfPrintTests.Replaced_PartsAreNamed;
begin
  var Odd: IPrintable := TOddDocument.Create;
  var FileName := OutFile('odd.pdf');
  Chk.IsTrue(SavePrintableToPdf(Odd, FileName, TPrintOptions.Default), 'written');
  var Made := TPrintPdf.LastResult;
  Chk.AreEqual(0, Made.PicturePages, 'the page itself is not a picture');
  Chk.IsFalse(Made.IsVector, 'but parts of it are replaced');
  var Notes := string.Join(#10, Made.Notes);
  WriteLn('  ' + Notes.Replace(#10, #10'  '));
  Chk.IsTrue(Pos('Bahnschrift', Notes) > 0, 'the face that went in as shapes is named');
  Chk.IsTrue(Pos('1쪽', Notes) > 0, 'and the page');
  Chk.IsTrue(Pos('이모지', Notes) > 0, 'the coloured glyph that went in as a picture is named');
  Chk.AreEqual(2, Length(Made.Notes), 'the face and the coloured glyph, nothing else: ' + Notes);

  var Pdf := ReadPdf(FileName);
  try
    Chk.IsTrue(Pdf.Count('/Subtype/Image') >= 2, 'the tile and the coloured glyph are pictures');
    Chk.AreEqual(1, Pdf.Count('/ShadingType 3'), 'the round shade is a shading');
    var Letters := Pdf.Letters;
    Chk.IsTrue(Pos('웃음', Letters) > 0, 'text');
    Chk.IsTrue(Pos('ไทย', Letters) > 0, 'a letter from another face is text too');
    Chk.IsTrue(Pos('Variable', Letters) = 0, 'the shapes are not text');
    Chk.IsTrue(Pos('밑줄 그은', Letters) > 0, 'the underlined text');
    Chk.IsTrue(Pos('잘립니다', Letters) = 0, 'what was cut is not there');
  finally
    Pdf.Free;
  end;

  var Options := TPrintOptions.Default;
  Options.ExportOptions := [peoRasterPages];
  Chk.IsTrue(SavePrintableToPdf(Odd, OutFile('odd-pictures.pdf'), Options), 'as a picture');
end;

procedure TPdfPrintTests.Sizes_FiftyPages;
begin
  var Host := HostForm;
  try
    { rows enough for fifty pages or so }
    var Grid := LedgerGrid(Host, 2200);
    Host.Show;
    Application.ProcessMessages;

    var Printed: IPrintable := Grid;
    var Options := TPrintOptions.Default;
    var Vector := OutFile('fifty-vector.pdf');
    var Pictures := OutFile('fifty-pictures.pdf');
    var Started := GetTickCount64;
    Chk.IsTrue(SavePrintableToPdf(Printed, Vector, Options), 'as text');
    var VectorTime := GetTickCount64 - Started;
    var Pages := TPrintPdf.LastResult.Pages;
    Chk.IsTrue(TPrintPdf.LastResult.IsVector, 'as text, all of it');

    Options.ExportOptions := [peoRasterPages];
    Started := GetTickCount64;
    Chk.IsTrue(SavePrintableToPdf(Printed, Pictures, Options), 'as pictures');
    var PictureTime := GetTickCount64 - Started;
    Chk.AreEqual(Pages, TPrintPdf.LastResult.Pages, 'the same pages');

    WriteLn(Format('  %d pages: text %d bytes in %d ms, pictures (150 dpi) %d bytes in %d ms', [Pages,
      TFile.GetSize(Vector), VectorTime, TFile.GetSize(Pictures), PictureTime]));
    Chk.IsTrue(Pages >= 40, Format('about fifty pages: %d', [Pages]));
    Chk.IsTrue(TFile.GetSize(Vector) * 4 < TFile.GetSize(Pictures), 'a quarter of the pictures at most');
    Chk.IsTrue(TFile.GetSize(Vector) < 1024 * 1024, 'under a megabyte');
  finally
    Host.Free;
  end;
end;
{$ENDREGION}

initialization
  RegisterTest(TPdfPrintTests);
end.
