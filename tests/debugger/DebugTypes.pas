unit DebugTypes;

{ variables of each kind for the debugger's locals and evaluation (tests\debugger\session.py) }

interface

uses
  Classes;

type
  TColorKind = (ckRed, ckGreen, ckBlue);
  TPoint2 = record
    X, Y: Integer;
  end;
  { published properties read by getters of other names (the RTTI's): one above an ancestor's of the same name that
    is read from a field, a virtual getter's, one with an index }
  TPlainLabel = class(TComponent)
  private
    FText: string;
  protected
    function ReadSize: Integer; virtual;
  published
    property Text: string read FText;
    property Size: Integer read ReadSize;
  end;
  TShownText = type string;
  TShownLabel = class(TPlainLabel)
  private
    function ShownText: TShownText;
    function Part(AIndex: Integer): Integer;
  protected
    function ReadSize: Integer; override;
  published
    property Text: TShownText read ShownText;
    property Second: Integer index 2 read Part;
  end;
  { a record over 8 bytes: returned through a hidden pointer }
  TTriple = record
    X, Y, Z: Integer;
  end;
  TBox = class
    Width: Integer;
    Title: string;
  private
    function GetDoubled: Integer;
  public
    { the debugger's method calls and properties (a field's, a getter's, a string result) }
    function Area(AHeight: Integer): Integer;
    function Caption(const APrefix: string): string;
    function Half: Double;
    property Wide: Integer read Width;
    property Doubled: Integer read GetDoubled;
  end;

var
  Counter: Integer = 41;

threadvar
  { in the running thread's block, not at the address of its first value }
  Asked: Integer;
  Corner: TPoint2;

procedure ShowTypes;
{ the debugger's calls: a fifth argument on the stack; a call that raises }
function WeightedSum(A, B, C, D, E: Integer): Integer;
function Failing(ACode: Integer): Integer;
{ a call that takes long (the call's time limit) }
function Slow(AMilliseconds: Integer): Integer;
{ reals in XMM registers (a fifth on the stack), a var argument, records as results and arguments }
function Scaled(AValue: Double; AFactor: Single): Double;
function Mixed(A: Integer; B: Double; C: Integer; D: Double; E: Double): Double;
procedure Bump(var ACount: Integer; AStep: Integer);
function MakePoint(AX, AY: Integer): TPoint2;
function MakeTriple(ABase: Integer): TTriple;
function PointSum(const APoint: TPoint2): Integer;
function TripleSum(const ATriple: TTriple): Integer;
{ the same size by reference: the variable is changed }
function MoveBy(var APoint: TPoint2; ABy: Integer): Integer;
{ a string result of a routine that is not a method }
function Greeting(const AName: string; ATimes: Integer): string;
{ what COM raises inside itself and handles (RPC_E_CANTCALLOUT_ININPUTSYNCCALL), as UI Automation makes it do }
procedure ComNotice;

implementation

uses
  Variants, SysUtils{$IFDEF MSWINDOWS}, Windows{$ENDIF};

function TPlainLabel.ReadSize: Integer;
begin
  Result := 1;
end;

function TShownLabel.ShownText: TShownText;
begin
  Result := '<' + Name + '>';
end;

function TShownLabel.Part(AIndex: Integer): Integer;
begin
  Result := AIndex * 10;
end;

function TShownLabel.ReadSize: Integer;
begin
  Result := 5;
end;

function TBox.GetDoubled: Integer;
begin
  Result := Width * 2;
end;

function TBox.Area(AHeight: Integer): Integer;
begin
  Result := Width * AHeight;
end;

function TBox.Caption(const APrefix: string): string;
begin
  Result := APrefix + Title;
end;

function TBox.Half: Double;
begin
  Result := Width / 2;
end;

function WeightedSum(A, B, C, D, E: Integer): Integer;
begin
  Result := A + 2 * B + 3 * C + 4 * D + 5 * E;
end;

function Failing(ACode: Integer): Integer;
begin
  if ACode <> 0 then
    raise EConvertError.CreateFmt('code %d', [ACode]);
  Result := 0;
end;

function Scaled(AValue: Double; AFactor: Single): Double;
begin
  Result := AValue * AFactor;
end;

function Mixed(A: Integer; B: Double; C: Integer; D: Double; E: Double): Double;
begin
  Result := A + B * 10 + C * 100 + D * 1000 + E * 10000;
end;

function CompareBack(AFirst, ASecond: Pointer): Integer;
begin
  Result := Ord(PtrUInt(AFirst) > PtrUInt(ASecond));
end;

{ a routine called back from code without lines; its caller's line has a temporary the compiler puts on the begin }
procedure SortBack;
begin
  var Pointers := TList.Create;
  Pointers.Add(Pointer(2));
  Pointers.Add(Pointer(1));
  Pointers.Sort(@CompareBack);
  Pointers.Free;
end;

procedure Bump(var ACount: Integer; AStep: Integer);
begin
  Inc(ACount, AStep);
end;

function MakePoint(AX, AY: Integer): TPoint2;
begin
  Result.X := AX;
  Result.Y := AY;
end;

function MakeTriple(ABase: Integer): TTriple;
begin
  Result.X := ABase;
  Result.Y := ABase + 1;
  Result.Z := ABase + 2;
end;

function PointSum(const APoint: TPoint2): Integer;
begin
  Result := APoint.X + APoint.Y;
end;

function MoveBy(var APoint: TPoint2; ABy: Integer): Integer;
begin
  Inc(APoint.X, ABy);
  Result := APoint.X;
end;

function TripleSum(const ATriple: TTriple): Integer;
begin
  Result := ATriple.X + ATriple.Y + ATriple.Z;
end;

function Greeting(const AName: string; ATimes: Integer): string;
begin
  Result := '';
  for var Index := 1 to ATimes do
    Result := Result + 'hi ' + AName + ' ';
end;

function Slow(AMilliseconds: Integer): Integer;
begin
  Sleep(AMilliseconds);
  Result := AMilliseconds;
end;

procedure ShowTypes;
var
  Count: Integer;
  Ratio: Double;
  Flag: Boolean;
  Name: string;
  Kind: TColorKind;
  Point: TPoint2;
  Triple: TTriple;
  Box: TBox;
  Numbers: array[0..2] of Integer;
  Letter: Char;
  List: array of Integer;
  When: TDateTime;
  { the visualizers' }
  Strings: TStringList;
  Items: TList;
  Owner: TComponent;
  Shown: TPlainLabel;
  Value, Text, Nothing_: Variant;
begin
  TThread.NameThreadForDebugging('types');
  Strings := TStringList.Create;
  Strings.Add('alpha');
  Strings.Add('beta');
  Items := TList.Create;
  Items.Add(nil);
  Owner := TComponent.Create(nil);
  Owner.Name := 'Main';
  Shown := TShownLabel.Create(nil);
  Shown.Name := 'Label1';
  Value := 42;
  Text := 'hi';
  Nothing_ := Null;
  When := 45351.5;
  Count := 3;
  Ratio := 1.5;
  Flag := True;
  Name := 'Seoul';
  Kind := ckGreen;
  Point.X := 10;
  Point.Y := 20;
  Triple := MakeTriple(1);
  Box := TBox.Create;
  Box.Width := 7;
  Box.Title := 'box';
  Numbers[0] := 1;
  Numbers[1] := 2;
  Numbers[2] := 3;
  Letter := 'L';
  SetLength(List, 2);
  List[0] := 5;
  List[1] := 6;
  Asked := 17;
  Corner.Y := 18;
  Inc(Counter);
  Bump(Count, 0);
  Counter := Counter + Failing(0) + Slow(0) + Trunc(Scaled(1, 1) + Mixed(0, 0, 0, 0, 0)) + MakePoint(0, 0).X + MakeTriple(0).X + PointSum(Point) + MoveBy(Point, 0) + TripleSum(MakeTriple(0)) + Length(Greeting('', 0)) + Box.Area(0) + Length(Box.Caption('')) + Trunc(Box.Half) + Box.Doubled + WeightedSum(0, 0, 0, 0, 0);
  Box.Free;
  Strings.Free;
  Items.Free;
  Owner.Free;
  Shown.Free;
  SortBack;
end;

procedure ComNotice;
begin
  try
    {$IFDEF MSWINDOWS}RaiseException($8001010D, 0, 0, nil);{$ENDIF}
  except
    { handled, as COM does }
  end;
end;

end.
