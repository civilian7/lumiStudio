/// <summary>3D linear algebra: pure vector/matrix operations. Independent of UI and rendering (fully unit tested).
/// Matrices are row-major M[row,col], and column vectors are transformed by multiplying on the left (v' = M·v).</summary>
unit Charting.Math3D;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>3D vector.</summary>
  TChartVec3 = record
    X: Single;
    Y: Single;
    Z: Single;
    class operator Add(const A, B: TChartVec3): TChartVec3;
    class operator Subtract(const A, B: TChartVec3): TChartVec3;
    /// <summary>Scalar multiple.</summary>
    function Scale(AScalar: Single): TChartVec3;
    /// <summary>Dot product.</summary>
    function Dot(const B: TChartVec3): Single;
    /// <summary>Cross product.</summary>
    function Cross(const B: TChartVec3): TChartVec3;
    /// <summary>Length (norm).</summary>
    function Length: Single;
    /// <summary>Unit vector (unchanged if the length is 0).</summary>
    function Normalize: TChartVec3;
  end;

  /// <summary>4×4 matrix (row-major). For transforms and projection.</summary>
  TChartMat4 = record
    M: array[0..3, 0..3] of Single;
    /// <summary>Matrix product Self·B.</summary>
    function Mult(const B: TChartMat4): TChartMat4;
    /// <summary>Transforms a point (assuming w=1), then perspective divide → TChartVec3 (NDC). AW returns w before the
/// divide.</summary>
    function Transform(const V: TChartVec3; out AW: Single): TChartVec3;
  end;

/// <summary>Vector creation helper.</summary>
function Vec3(AX, AY, AZ: Single): TChartVec3;
/// <summary>Identity matrix.</summary>
function Mat4Identity: TChartMat4;
/// <summary>Translation matrix.</summary>
function Mat4Translation(AX, AY, AZ: Single): TChartMat4;
/// <summary>Camera view matrix (looks from eye to target, relative to up).</summary>
function Mat4LookAt(const AEye, ATarget, AUp: TChartVec3): TChartMat4;
/// <summary>Perspective projection matrix. AFovY in radians, AAspect = width/height.</summary>
function Mat4Perspective(AFovY, AAspect, ANear, AFar: Single): TChartMat4;
/// <summary>Orthographic projection matrix.</summary>
function Mat4Ortho(ALeft, ARight, ABottom, ATop, ANear, AFar: Single): TChartMat4;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

function Vec3(AX, AY, AZ: Single): TChartVec3;
begin
  Result.X := AX;
  Result.Y := AY;
  Result.Z := AZ;
end;

{$REGION 'TChartVec3'}
class operator TChartVec3.Add(const A, B: TChartVec3): TChartVec3;
begin
  Result := Vec3(A.X + B.X, A.Y + B.Y, A.Z + B.Z);
end;

class operator TChartVec3.Subtract(const A, B: TChartVec3): TChartVec3;
begin
  Result := Vec3(A.X - B.X, A.Y - B.Y, A.Z - B.Z);
end;

function TChartVec3.Scale(AScalar: Single): TChartVec3;
begin
  Result := Vec3(X * AScalar, Y * AScalar, Z * AScalar);
end;

function TChartVec3.Dot(const B: TChartVec3): Single;
begin
  Result := X * B.X + Y * B.Y + Z * B.Z;
end;

function TChartVec3.Cross(const B: TChartVec3): TChartVec3;
begin
  Result := Vec3(Y * B.Z - Z * B.Y, Z * B.X - X * B.Z, X * B.Y - Y * B.X);
end;

function TChartVec3.Length: Single;
begin
  Result := Sqrt(X * X + Y * Y + Z * Z);
end;

function TChartVec3.Normalize: TChartVec3;
begin
  var LLen := Length;
  if LLen <= 1e-12 then
  begin
    Exit(Self);
  end;

  Result := Scale(1 / LLen);
end;
{$ENDREGION}

{$REGION 'TChartMat4'}
function TChartMat4.Mult(const B: TChartMat4): TChartMat4;
begin
  for var R := 0 to 3 do
  begin
    for var C := 0 to 3 do
    begin
      var LSum: Single := 0;
      for var K := 0 to 3 do
      begin
        LSum := LSum + M[R, K] * B.M[K, C];
      end;

      Result.M[R, C] := LSum;
    end;
  end;
end;

function TChartMat4.Transform(const V: TChartVec3; out AW: Single): TChartVec3;
begin
  var LX := M[0, 0] * V.X + M[0, 1] * V.Y + M[0, 2] * V.Z + M[0, 3];
  var LY := M[1, 0] * V.X + M[1, 1] * V.Y + M[1, 2] * V.Z + M[1, 3];
  var LZ := M[2, 0] * V.X + M[2, 1] * V.Y + M[2, 2] * V.Z + M[2, 3];
  AW := M[3, 0] * V.X + M[3, 1] * V.Y + M[3, 2] * V.Z + M[3, 3];

  if Abs(AW) > 1e-12 then
  begin
    Result := Vec3(LX / AW, LY / AW, LZ / AW);
  end
  else
  begin
    Result := Vec3(LX, LY, LZ);
  end;
end;
{$ENDREGION}

function Mat4Identity: TChartMat4;
begin
  for var R := 0 to 3 do
  begin
    for var C := 0 to 3 do
    begin
      if R = C then
      begin
        Result.M[R, C] := 1;
      end
      else
      begin
        Result.M[R, C] := 0;
      end;
    end;
  end;
end;

function Mat4Translation(AX, AY, AZ: Single): TChartMat4;
begin
  Result := Mat4Identity;
  Result.M[0, 3] := AX;
  Result.M[1, 3] := AY;
  Result.M[2, 3] := AZ;
end;

function Mat4LookAt(const AEye, ATarget, AUp: TChartVec3): TChartMat4;
begin
  var LF := (ATarget - AEye).Normalize;
  var LS := LF.Cross(AUp).Normalize;
  var LU := LS.Cross(LF);

  Result := Mat4Identity;
  Result.M[0, 0] := LS.X; Result.M[0, 1] := LS.Y; Result.M[0, 2] := LS.Z;
  Result.M[1, 0] := LU.X; Result.M[1, 1] := LU.Y; Result.M[1, 2] := LU.Z;
  Result.M[2, 0] := -LF.X; Result.M[2, 1] := -LF.Y; Result.M[2, 2] := -LF.Z;
  Result.M[0, 3] := -LS.Dot(AEye);
  Result.M[1, 3] := -LU.Dot(AEye);
  Result.M[2, 3] := LF.Dot(AEye);
end;

function Mat4Perspective(AFovY, AAspect, ANear, AFar: Single): TChartMat4;
begin
  // 퇴화 파라미터 방어 — 0 나눗셈(EZeroDivide/EInvalidOp) 대신 안전 기본값으로 대체
  if AAspect = 0 then
  begin
    AAspect := 1;
  end;

  if (AFovY <= 0) or (AFovY >= Pi) then
  begin
    AFovY := Pi / 2;
  end;

  if ANear = AFar then
  begin
    AFar := ANear + 1;
  end;

  var LF := 1 / Tan(AFovY / 2);
  Result := Default(TChartMat4);
  Result.M[0, 0] := LF / AAspect;
  Result.M[1, 1] := LF;
  Result.M[2, 2] := (AFar + ANear) / (ANear - AFar);
  Result.M[2, 3] := (2 * AFar * ANear) / (ANear - AFar);
  Result.M[3, 2] := -1;
end;

function Mat4Ortho(ALeft, ARight, ABottom, ATop, ANear, AFar: Single): TChartMat4;
begin
  // 퇴화 파라미터 방어 — 폭/높이/깊이 0 이면 0 나눗셈
  if ARight = ALeft then
  begin
    ARight := ALeft + 1;
  end;

  if ATop = ABottom then
  begin
    ATop := ABottom + 1;
  end;

  if AFar = ANear then
  begin
    AFar := ANear + 1;
  end;

  Result := Mat4Identity;
  Result.M[0, 0] := 2 / (ARight - ALeft);
  Result.M[1, 1] := 2 / (ATop - ABottom);
  Result.M[2, 2] := -2 / (AFar - ANear);
  Result.M[0, 3] := -(ARight + ALeft) / (ARight - ALeft);
  Result.M[1, 3] := -(ATop + ABottom) / (ATop - ABottom);
  Result.M[2, 3] := -(AFar + ANear) / (AFar - ANear);
end;

end.
