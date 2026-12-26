unit Vcl.Clipbrd;

{ The Windows clipboard. Clipboard (one per process) reads and writes text,
  any format as bytes, or a format's global memory handle as Windows keeps it.

  A read or a write opens the clipboard for its own duration; Open / Close
  around several of them makes them one clipboard transaction (the first
  write in it empties the clipboard, as Delphi's TClipboard does). Opening
  retries for a moment: another program may hold the clipboard briefly.

  Pictures: a TBitmap goes on the clipboard as a DIB (Clipboard.Assign(Bitmap)) and comes back from one
  (Bitmap.Assign(Clipboard)). }

interface

{$REGION 'uses'}
uses
  SysUtils,
  Classes,
  Win32.Foundation,
  Win32.System.DataExchange,
  Win32.System.Memory,
  Winapi.Windows,
  Vcl.Graphics;
{$ENDREGION}

const
  CF_TEXT = 1;
  CF_BITMAP = 2;
  CF_DIB = 8;
  CF_UNICODETEXT = 13;
  CF_HDROP = 15;
  CF_LOCALE = 16;
  CF_DIBV5 = 17;

type
  EClipboardError = class(Exception);

  { a TPersistent so a picture class can Assign to and from it }
  TClipboard = class(TPersistent)
  private
    FOpenCount: Integer;
    FEmptied: Boolean;
    function GetAsText: string;
    procedure SetAsText(const AValue: string);
    procedure Adding;
  protected
    procedure AssignTo(Dest: TPersistent); override;
  public
    procedure Assign(Source: TPersistent); override;
    { make the following reads and writes one transaction (nests) }
    procedure Open;
    procedure Close;
    procedure Clear;
    function HasFormat(AFormat: Cardinal): Boolean;
    { the format's data as Windows keeps it (owned by the clipboard), 0 if none }
    function GetAsHandle(AFormat: Cardinal): THandle;
    { hand Windows a global memory block for the format; it owns it after }
    procedure SetAsHandle(AFormat: Cardinal; AHandle: THandle);
    function GetBytes(AFormat: Cardinal): TBytes;
    procedure SetBytes(AFormat: Cardinal; const ABytes: TBytes);
    { a format by name, registered with Windows on first use }
    class function RegisterFormat(const AName: string): Cardinal;
    { the same as AsText with a text of Windows; nil is an empty one }
    procedure SetTextBuf(Buffer: PChar);
    property AsText: string read GetAsText write SetAsText;
  end;

function Clipboard: TClipboard;

implementation

var
  TheClipboard: TClipboard;

function Clipboard: TClipboard;
begin
  if not Assigned(TheClipboard) then
    TheClipboard := TClipboard.Create;
  Result := TheClipboard;
end;

procedure TClipboard.Open;
begin
  if FOpenCount = 0 then
  begin
    var Opened := False;
    for var Attempt := 1 to 10 do
    begin
      Opened := OpenClipboard(0);
      if Opened then
        Break;
      Sleep(10);
    end;
    if not Opened then
      raise EClipboardError.Create('Cannot open the clipboard');
    FEmptied := False;
  end;
  Inc(FOpenCount);
end;

procedure TClipboard.Close;
begin
  if FOpenCount = 0 then
    Exit;
  Dec(FOpenCount);
  if FOpenCount = 0 then
    CloseClipboard;
end;

{ the first write of a transaction replaces what the clipboard held }
procedure TClipboard.Adding;
begin
  if not FEmptied then
  begin
    EmptyClipboard;
    FEmptied := True;
  end;
end;

procedure TClipboard.Clear;
begin
  Open;
  try
    EmptyClipboard;
    FEmptied := True;
  finally
    Close;
  end;
end;

function TClipboard.HasFormat(AFormat: Cardinal): Boolean;
begin
  Result := IsClipboardFormatAvailable(AFormat);
end;

function TClipboard.GetAsHandle(AFormat: Cardinal): THandle;
begin
  Open;
  try
    Result := THandle(GetClipboardData(AFormat));
  finally
    Close;
  end;
end;

procedure TClipboard.SetAsHandle(AFormat: Cardinal; AHandle: THandle);
begin
  Open;
  try
    Adding;
    if SetClipboardData(AFormat, HANDLE(AHandle)) = 0 then
    begin
      GlobalFree(HGLOBAL(AHandle));
      raise EClipboardError.CreateFmt('Cannot put format %d on the clipboard', [AFormat]);
    end;
  finally
    Close;
  end;
end;

function TClipboard.GetBytes(AFormat: Cardinal): TBytes;
begin
  Result := nil;
  Open;
  try
    var Data := HGLOBAL(GetClipboardData(AFormat));
    if Data = 0 then
      Exit;
    var Source := GlobalLock(Data);
    if Source = nil then
      Exit;
    try
      SetLength(Result, GlobalSize(Data));
      if Length(Result) > 0 then
        Move(Source^, Result[0], Length(Result));
    finally
      GlobalUnlock(Data);
    end;
  finally
    Close;
  end;
end;

procedure TClipboard.SetBytes(AFormat: Cardinal; const ABytes: TBytes);
begin
  var Data := GlobalAlloc(GMEM_MOVEABLE, Length(ABytes));
  if Data = 0 then
    raise EClipboardError.Create('Out of memory for the clipboard');
  var Target := GlobalLock(Data);
  if Length(ABytes) > 0 then
    Move(ABytes[0], Target^, Length(ABytes));
  GlobalUnlock(Data);
  SetAsHandle(AFormat, THandle(Data));
end;

function TClipboard.GetAsText: string;
begin
  var Bytes := GetBytes(CF_UNICODETEXT);
  { up to the terminating #0 (the block may be larger than the text) }
  var Count := Length(Bytes) div SizeOf(WideChar);
  var Chars := PWideChar(Pointer(Bytes));
  var Length := 0;
  while (Length < Count) and (Chars[Length] <> #0) do
    Inc(Length);
  SetString(Result, Chars, Length);
end;

procedure TClipboard.SetTextBuf(Buffer: PChar);
begin
  AsText := string(Buffer);
end;

procedure TClipboard.SetAsText(const AValue: string);
begin
  var Bytes: TBytes;
  SetLength(Bytes, (Length(AValue) + 1) * SizeOf(WideChar));
  if AValue <> '' then
    Move(PWideChar(AValue)^, Bytes[0], Length(AValue) * SizeOf(WideChar));
  Bytes[High(Bytes) - 1] := 0;
  Bytes[High(Bytes)] := 0;
  SetBytes(CF_UNICODETEXT, Bytes);
end;

class function TClipboard.RegisterFormat(const AName: string): Cardinal;
begin
  Result := RegisterClipboardFormatW(PWideChar(AName));
end;

{ a bitmap as a packed DIB: the info header, then the rows (bottom-up) }
procedure TClipboard.Assign(Source: TPersistent);
begin
  if Source is TBitmap then
  begin
    var Stream := TMemoryStream.Create;
    try
      TBitmap(Source).SaveToStream(Stream);
      { a .bmp file is the file header and the packed DIB }
      var Bytes: TBytes;
      SetLength(Bytes, Stream.Size - SizeOf(TBitmapFileHeader));
      Move((PByte(Stream.Memory) + SizeOf(TBitmapFileHeader))^, Bytes[0], Length(Bytes));
      SetBytes(CF_DIB, Bytes);
    finally
      Stream.Free;
    end;
  end
  else
    inherited Assign(Source);
end;

procedure TClipboard.AssignTo(Dest: TPersistent);
var
  FileHeader: TBitmapFileHeader;
begin
  if Dest is TBitmap then
  begin
    var Dib := GetBytes(CF_DIB);
    if Length(Dib) < SizeOf(TBitmapInfoHeader) then
      raise EClipboardError.Create('No picture on the clipboard');
    var Info := PBitmapInfoHeader(@Dib[0]);
    { a longer header (V4, V5) has the masks in it }
    var ColorTable := if (Info^.biCompression = BI_BITFIELDS) and (Info^.biSize = SizeOf(TBitmapInfoHeader)) then 3 * SizeOf(DWORD) else 0;
    FileHeader := Default(TBitmapFileHeader);
    FileHeader.bfType := $4D42;
    FileHeader.bfOffBits := SizeOf(FileHeader) + Info^.biSize + DWORD(ColorTable);
    FileHeader.bfSize := SizeOf(FileHeader) + DWORD(Length(Dib));
    var Stream := TMemoryStream.Create;
    try
      Stream.WriteBuffer(FileHeader, SizeOf(FileHeader));
      Stream.WriteBuffer(Dib[0], Length(Dib));
      Stream.Position := 0;
      TBitmap(Dest).LoadFromStream(Stream);
    finally
      Stream.Free;
    end;
  end
  else
    inherited AssignTo(Dest);
end;

initialization

finalization
  FreeAndNil(TheClipboard);

end.
