unit ShapeApi;

interface

uses
  SysUtils, Types;

const
  NameLimit = 16;

type
  TColor = (coRed, coGreen = 5, coBlue);
  PShape = ^TShape;
  TShape = record
    Kind: Byte;
    Width, Height: Double;
    Color: TColor;
    Name: array[0..NameLimit - 1] of Char;
    Next: PShape;
  end;
  TMark = packed record
    Code: Byte;
    Value: Integer;
  end;
  TVisitor = function(const AShape: TShape; AData: Pointer): Boolean; stdcall;

function AddNumbers(A, B: Integer): Int64; stdcall;
procedure Scale(var AShape: TShape; AFactor: Double); stdcall;
function Sum(const AValues: array of Integer): Integer;
function Greet(const AName: PChar): PChar; stdcall;
function FillName(ABuffer: PChar; ASize: Integer): Integer; stdcall;
function IsLarge(const AShape: TShape; ALimit: Currency): Boolean; cdecl;
function NextColor(AColor: TColor; out AMark: TMark): TColor;
function Visit(var AShape: TShape; AVisitor: TVisitor; AData: Pointer): Integer; stdcall;
function Moved(APoint: TPoint; AX: SmallInt): TPoint;
function HalfOf(AMark: TMark): Single;
{ a string is Pascal's own }
function Describe(const AText: string): string;

implementation

var
  Greeting: string;

function AddNumbers(A, B: Integer): Int64;
begin
  Result := Int64(A) + B;
end;

procedure Scale(var AShape: TShape; AFactor: Double);
begin
  AShape.Width := AShape.Width * AFactor;
  AShape.Height := AShape.Height * AFactor;
end;

function Sum(const AValues: array of Integer): Integer;
begin
  Result := 0;
  for var Value in AValues do
    Result := Result + Value;
end;

function Greet(const AName: PChar): PChar;
begin
  Greeting := 'hello ' + string(AName);
  Result := PChar(Greeting);
end;

function FillName(ABuffer: PChar; ASize: Integer): Integer;
begin
  StrLCopy(ABuffer, 'filled', ASize - 1);
  Result := StrLen(ABuffer);
end;

function IsLarge(const AShape: TShape; ALimit: Currency): Boolean;
begin
  Result := AShape.Width * AShape.Height > ALimit;
end;

function NextColor(AColor: TColor; out AMark: TMark): TColor;
begin
  Result := if AColor = coRed then coGreen else coBlue;
  AMark.Code := 200;
  AMark.Value := -Ord(Result);
end;

function Visit(var AShape: TShape; AVisitor: TVisitor; AData: Pointer): Integer;
begin
  Result := 0;
  var Item: PShape := @AShape;
  while Assigned(Item) do
  begin
    if not AVisitor(Item^, AData) then
      Exit;
    Inc(Result);
    Item := Item^.Next;
  end;
end;

function Moved(APoint: TPoint; AX: SmallInt): TPoint;
begin
  Result.X := APoint.X + AX;
  Result.Y := APoint.Y;
end;

function HalfOf(AMark: TMark): Single;
begin
  Result := AMark.Value / 2;
end;

function Describe(const AText: string): string;
begin
  Result := AText;
end;

end.
