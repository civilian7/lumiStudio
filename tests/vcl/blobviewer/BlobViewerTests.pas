{ What the bytes of a grid's BLOB are taken for, and what the viewer shows: a picture only when Windows can draw it, or
  else the text or the bytes. The viewer is a modal window: a timer looks at it and closes it. }
unit BlobViewerTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.NetEncoding,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.WinForms,
  Vcl.Forms,
  Vcl.ExtCtrls,
  Vcl.Memo,
  Vcl.WicImageView,
  Vcl.GridBlobViewer;
{$ENDREGION}

type
  TBlobViewerTests = class(TTestCase)
  private
    FSeen: string;
    procedure LookAndClose(ASender: TObject);
    function Shown(const AData: TBytes; AReadOnly: Boolean = True): string;
  published
    procedure Kind_Pictures;
    procedure Kind_TextThatBeginsLikeAPicture;
    procedure Kind_Others;
    procedure Shown_Pictures;
    procedure Shown_WhatWindowsMayNotHave;
    procedure Shown_UnreadablePictureAsBytes;
    procedure Shown_CutPicture;
    procedure Shown_TextThatBeginsLikeAGif;
  end;

implementation

const
  { 16 x 16, 4 x 4, 8 x 8, 4 x 4 and 8 x 8 points }
  Png = 'iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAIAAACQkWg2AAAAmElEQVR4nJWPsQpDIQxFb0Ho1k7dunV7W7dsbm5ub8uWLf//A6VK' +
    'Snw+xcJBLurhJhcA938I3wPXdYIJt0WCEx4rhFZ4juEaeuHVkg43p8JWIAubQ0fCu4NrOBWovJGRXaZJAwGx7BANAWIvJCckB9cw' +
    'acjWkB2zpX8jZWAvCLAfBDaBTWATuDJvEGuQ8ltGI2k7klqDAvoBv64mpC91h1kAAAAASUVORK5CYII=';
  Tiff = 'SUkqADoAAACAACBA+BB6BC2BACCA8HgcPA8HC0HhUAQYHh4HB4PBwWh4VACEA8WhUPC0VC0Wj+AgAAoAAAEDAAEAAAAEAAAAAQED' +
    'AAEAAAAEAAAAAgEDAAMAAAC4AAAAAwEDAAEAAAAFAAAABgEDAAEAAAACAAAAEQEEAAEAAAAIAAAAFQEDAAEAAAADAAAAFgEDAAEA' +
    'AAAEAAAAFwEEAAEAAAAxAAAAHAEDAAEAAAABAAAAAAAAAAgACAAIAA==';
  Icon = 'AAABAAEACAgAAAAAIAAoAQAAFgAAACgAAAAIAAAAEAAAAAEAIAAAAAAAAAEAAMQOAADEDgAAAAAAAAAAAAAAaQD/MWkP/2JpHv+T' +
    'aS3/xGk8//VpS/8maVr/V2lp/wBaAP8qWg//VFoe/35aLf+oWjz/0lpL//xaWv8mWmn/AEsA/yNLD/9GSx7/aUst/4xLPP+vS0v/' +
    '0kta//VLaf8APAD/HDwP/zg8Hv9UPC3/cDw8/4w8S/+oPFr/xDxp/wAtAP8VLQ//Ki0e/z8tLf9ULTz/aS1L/34tWv+TLWn/AB4A' +
    '/w4eD/8cHh7/Kh4t/zgePP9GHkv/VB5a/2Ieaf8ADwD/Bw8P/w4PHv8VDy3/HA88/yMPS/8qD1r/MQ9p/wAAAP8AAA//AAAe/wAA' +
    'Lf8AADz/AABL/wAAWv8AAGn/';
  WebP = 'UklGRkwAAABXRUJQVlA4TEAAAAAvA8AAAH8gEEg2yB9zG4FAksH+mBsQadtUwdn96xyb/4gAULcsS1FwHYY5OBAEQMQ5cOBAjgdr' +
    'FnxE9D8clcMB';
  Avif = 'AAAAIGZ0eXBhdmlmAAAAAGF2aWZtaWYxbWlhZk1BMUIAAADrbWV0YQAAAAAAAAAhaGRscgAAAAAAAAAAcGljdAAAAAAAAAAAAAAA' +
    'AAAAAAAOcGl0bQAAAAAAAQAAAB5pbG9jAAAAAEQAAAEAAQAAAAEAAAETAAAAPwAAAChpaW5mAAAAAAABAAAAGmluZmUCAAAAAAEA' +
    'AGF2MDFDb2xvcgAAAABqaXBycAAAAEtpcGNvAAAAFGlzcGUAAAAAAAAACAAAAAgAAAAQcGl4aQAAAAADCAgIAAAADGF2MUOBAAwA' +
    'AAAAE2NvbHJuY2x4AAEADQAGgAAAABdpcG1hAAAAAAAAAAEAAQQBAoMEAAAAR21kYXQSAAoIGAi/aICGg0IyMRTHh4ZlAgggnlAA' +
    'AAD2b2NAIp058yM9LVXNEp6eXRayPrWjjjb4sZxw6PO0DkPX9QE=';
  ViewerTitle = 'BLOB test';

function Decoded(const AText: string): TBytes;
begin
  Result := TNetEncoding.Base64.DecodeStringToBytes(AText);
end;

function Utf8(const AText: string): TBytes;
begin
  Result := TEncoding.UTF8.GetBytes(AText);
end;

{ 'picture 16x16', 'text: ...' (that can be edited: 'edit: ...') }
procedure TBlobViewerTests.LookAndClose(ASender: TObject);
begin
  for var I := 0 to Screen.FormCount - 1 do
  begin
    var Viewer := Screen.Forms[I];
    if (Viewer.Caption <> ViewerTitle) or not Viewer.Visible then
      Continue;

    for var J := 0 to Viewer.ComponentCount - 1 do
      if Viewer.Components[J] is TWicImageView then
      begin
        var Picture := TWicImageView(Viewer.Components[J]);
        FSeen := FSeen + Format('picture %dx%d', [Picture.ImageWidth, Picture.ImageHeight]);
      end
      else if Viewer.Components[J] is TMemo then
      begin
        var Memo := TMemo(Viewer.Components[J]);
        FSeen := FSeen + (if Memo.ReadOnly then 'text: ' else 'edit: ') + Memo.Text;
      end;

    TTimer(ASender).Enabled := False;
    Viewer.ModalResult := mrCancel;
    Exit;
  end;
end;

function TBlobViewerTests.Shown(const AData: TBytes; AReadOnly: Boolean): string;
var
  Changed: TBytes;
begin
  FSeen := '';
  var Look := TTimer.Create(nil);
  try
    Look.Interval := 30;
    Look.OnTimer := LookAndClose;
    Look.Enabled := True;
    ShowBlobViewer(nil, ViewerTitle, AData, AReadOnly, Changed);
  finally
    Look.Free;
  end;
  Result := FSeen;
end;

procedure TBlobViewerTests.Kind_Pictures;
begin
  Chk.IsTrue(DetectBlobKind(Decoded(Png)) = bkImage, 'PNG');
  Chk.IsTrue(DetectBlobKind([$FF, $D8, $FF, $E0, 0, 16]) = bkImage, 'JPEG');
  Chk.IsTrue(DetectBlobKind(Decoded(Tiff)) = bkImage, 'TIFF');
  Chk.IsTrue(DetectBlobKind(Decoded(Icon)) = bkImage, 'icon');
  Chk.IsTrue(DetectBlobKind(Decoded(WebP)) = bkImage, 'WebP');
  Chk.IsTrue(DetectBlobKind(Decoded(Avif)) = bkImage, 'AVIF');
end;

procedure TBlobViewerTests.Kind_TextThatBeginsLikeAPicture;
begin
  Chk.IsTrue(DetectBlobKind(Utf8('BMW 320d')) = bkText, 'a short one');
  Chk.IsTrue(DetectBlobKind(Utf8('BMW 320d, 2019, 72,000 km, one owner. 검은색')) = bkText, 'a long one');
  Chk.IsTrue(DetectBlobKind(Utf8('BM')) = bkText, 'two letters');
  Chk.IsTrue(DetectBlobKind(Utf8('GIF8 is no version of it')) = bkText, 'GIF8');
end;

procedure TBlobViewerTests.Kind_Others;
begin
  Chk.IsTrue(DetectBlobKind(nil) = bkEmpty, 'nothing');
  Chk.IsTrue(DetectBlobKind([0, 1, 2, 3, 4, 5]) = bkBinary, 'bytes');
  Chk.IsTrue(DetectBlobKind([$B0, $A1, $B3, $AA]) = bkBinary, 'text of another encoding');
end;

procedure TBlobViewerTests.Shown_Pictures;
begin
  Chk.AreEqual('picture 16x16', Shown(Decoded(Png)), 'PNG');
  Chk.AreEqual('picture 4x4', Shown(Decoded(Tiff)), 'TIFF');
  Chk.AreEqual('picture 8x8', Shown(Decoded(Icon)), 'icon');
  Chk.AreEqual('edit: BMW 320d', Shown(Utf8('BMW 320d'), False), 'a text');
end;

{ WebP and AVIF are read by what comes from the Store: without it the bytes }
procedure TBlobViewerTests.Shown_WhatWindowsMayNotHave;
begin
  var Seen := Shown(Decoded(WebP));
  Chk.IsTrue((Seen = 'picture 4x4') or Seen.StartsWith('text: 00000000  52 49 46 46'), Seen);
  Seen := Shown(Decoded(Avif));
  Chk.IsTrue((Seen = 'picture 8x8') or Seen.StartsWith('text: 00000000  00 00 00 20 66 74 79 70'), Seen);
end;

{ the head is whole and says how large the picture is, but its points cannot be read: no empty window }
procedure TBlobViewerTests.Shown_UnreadablePictureAsBytes;
begin
  var Data := Decoded(Tiff);
  { where the points are: far behind the end }
  Data[130] := $7F;
  Chk.IsTrue(Shown(Data).StartsWith('text: 00000000  49 49 2A 00'), 'TIFF');

  { what a codec that is missing looks like }
  Data := Decoded(Avif);
  for var I := 280 to High(Data) do
    Data[I] := 0;
  Chk.IsTrue(Shown(Data).StartsWith('text: 00000000  00 00 00 20 66 74 79 70'), 'AVIF');
end;

{ Windows draws a PNG as far as it goes; one without its points is none }
procedure TBlobViewerTests.Shown_CutPicture;
begin
  Chk.AreEqual('picture 16x16', Shown(Copy(Decoded(Png), 0, 150)), 'a part of the points');
  Chk.IsTrue(Shown(Copy(Decoded(Png), 0, 40)).StartsWith('text: 00000000  89 50 4E 47'), 'the head only');
end;

procedure TBlobViewerTests.Shown_TextThatBeginsLikeAGif;
begin
  Chk.AreEqual('edit: GIF89a is of 1989', Shown(Utf8('GIF89a is of 1989'), False), 'the text, and it can be edited');
end;

initialization
  RegisterTest(TBlobViewerTests);
end.
