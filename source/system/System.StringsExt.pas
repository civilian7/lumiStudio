/// <summary>
///   String algorithms (pure Delphi).
///     Edit distance (Levenshtein/Damerau/Hamming), similarity (Jaro-Winkler/ratio), natural sort,
///     fast split/tokenize, common prefix/suffix, longest common subsequence. Adds text processing the RTL lacks.
/// </summary>
unit System.StringsExt;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

resourcestring
  SHammingLengthMismatch = 'Hamming: 두 문자열 길이가 달라야 합니다(같아야 함).';

type
  /// <summary>
  ///   String algorithms (class methods only).
  /// </summary>
  /// <remarks>
  ///   Warning: lengths, distances and positions are counted in UTF-16 code units. A surrogate pair (emoji and so
  ///   on) counts as two characters, and a common prefix or suffix length may end in the middle of a pair. Combining
  ///   characters are not normalized either.
  /// </remarks>
  TStringsExt = class
  private
    class function Norm(const S: string; AIgnoreCase: Boolean): string; static;
  public
    // ===== Edit distance =====
    /// <summary>
    ///   Levenshtein edit distance (insert/delete/replace).
    /// </summary>
    class function Levenshtein(const A, B: string; AIgnoreCase: Boolean = False): Integer; static;
    /// <summary>
    ///   Damerau-Levenshtein (adds adjacent transposition).
    /// </summary>
    class function DamerauLevenshtein(const A, B: string; AIgnoreCase: Boolean = False): Integer; static;
    /// <summary>
    ///   Hamming distance (same length required; number of differing positions).
    /// </summary>
    class function Hamming(const A, B: string): Integer; static;

    // ===== Similarity (0..1) =====
    /// <summary>
    ///   Levenshtein-based similarity = 1 - dist/maxlen.
    /// </summary>
    class function Similarity(const A, B: string; AIgnoreCase: Boolean = False): Double; static;
    /// <summary>
    ///   Jaro similarity.
    /// </summary>
    class function Jaro(const A, B: string; AIgnoreCase: Boolean = False): Double; static;
    /// <summary>
    ///   Jaro-Winkler similarity (weights the common prefix).
    /// </summary>
    class function JaroWinkler(const A, B: string; AIgnoreCase: Boolean = False): Double; static;

    // ===== Sorting / splitting =====
    /// <summary>
    ///   Natural sort comparison ('a2' &lt; 'a10'). Digit runs are compared as numbers. -1/0/1.
    /// </summary>
    class function NaturalCompare(const A, B: string; AIgnoreCase: Boolean = False): Integer; static;
    /// <summary>
    ///   Fast split on a single delimiter character (empty tokens kept).
    /// </summary>
    class function Split(const S: string; ADelim: Char): TArray<string>; static;
    /// <summary>
    ///   Tokenizes on a set of delimiter characters (consecutive delimiters merged, empty tokens removed).
    /// </summary>
    class function Tokenize(const S: string; const ADelims: TSysCharSet): TArray<string>; static;

    // ===== Common =====
    /// <summary>
    ///   Common prefix length.
    /// </summary>
    class function CommonPrefixLen(const A, B: string): Integer; static;
    /// <summary>
    ///   Common suffix length.
    /// </summary>
    class function CommonSuffixLen(const A, B: string): Integer; static;
    /// <summary>
    ///   Longest common subsequence (LCS) length.
    /// </summary>
    class function LcsLength(const A, B: string): Integer; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Character,
  System.Generics.Collections,
  System.Lang;
{$ENDREGION}

class function TStringsExt.Norm(const S: string; AIgnoreCase: Boolean): string;
begin
  if AIgnoreCase then
    Result := S.ToLower
  else
    Result := S;
end;

class function TStringsExt.Levenshtein(const A, B: string; AIgnoreCase: Boolean): Integer;
var
  LSa: string;
  LSb: string;
  LPrev: TArray<Integer>;
  LCurr: TArray<Integer>;
  LTmp: TArray<Integer>;
  LCost: Integer;
begin
  LSa := Norm(A, AIgnoreCase);
  LSb := Norm(B, AIgnoreCase);
  if LSa = '' then
    Exit(Length(LSb));

  if LSb = '' then
    Exit(Length(LSa));

  SetLength(LPrev, Length(LSb) + 1);
  SetLength(LCurr, Length(LSb) + 1);
  for var J := 0 to Length(LSb) do
    LPrev[J] := J;

  for var I := 1 to Length(LSa) do
  begin
    LCurr[0] := I;
    for var J := 1 to Length(LSb) do
    begin
      if LSa[I] = LSb[J] then
        LCost := 0
      else
        LCost := 1;

      LCurr[J] := Min(Min(LCurr[J - 1] + 1, LPrev[J] + 1), LPrev[J - 1] + LCost);
    end;

    LTmp := LPrev;
    LPrev := LCurr;
    LCurr := LTmp;
  end;

  Result := LPrev[Length(LSb)];
end;

class function TStringsExt.DamerauLevenshtein(const A, B: string; AIgnoreCase: Boolean): Integer;
var
  LSa: string;
  LSb: string;
  LD: array of array of Integer;
  LCost: Integer;
  LLa: Integer;
  LLb: Integer;
begin
  LSa := Norm(A, AIgnoreCase);
  LSb := Norm(B, AIgnoreCase);
  LLa := Length(LSa);
  LLb := Length(LSb);
  if LLa = 0 then
    Exit(LLb);
  if LLb = 0 then
    Exit(LLa);

  SetLength(LD, LLa + 1, LLb + 1);
  for var I := 0 to LLa do
    LD[I, 0] := I;

  for var J := 0 to LLb do
    LD[0, J] := J;

  for var I := 1 to LLa do
    for var J := 1 to LLb do
    begin
      if LSa[I] = LSb[J] then
        LCost := 0
      else
        LCost := 1;

      LD[I, J] := Min(Min(LD[I - 1, J] + 1, LD[I, J - 1] + 1), LD[I - 1, J - 1] + LCost);
      if (I > 1) and (J > 1) and (LSa[I] = LSb[J - 1]) and (LSa[I - 1] = LSb[J]) then
        LD[I, J] := Min(LD[I, J], LD[I - 2, J - 2] + 1);
    end;

  Result := LD[LLa, LLb];
end;

class function TStringsExt.Hamming(const A, B: string): Integer;
begin
  if Length(A) <> Length(B) then
    raise Exception.Create(SRes(@SHammingLengthMismatch));

  Result := 0;
  for var I := 1 to Length(A) do
    if A[I] <> B[I] then
      Inc(Result);
end;

class function TStringsExt.Similarity(const A, B: string; AIgnoreCase: Boolean): Double;
begin
  var LMax := Max(Length(A), Length(B));
  if LMax = 0 then
    Exit(1);

  Result := 1 - Levenshtein(A, B, AIgnoreCase) / LMax;
end;

class function TStringsExt.Jaro(const A, B: string; AIgnoreCase: Boolean): Double;
var
  LSa: string;
  LSb: string;
  LLa: Integer;
  LLb: Integer;
  LMatchDist: Integer;
  LAMatch: array of Boolean;
  LBMatch: array of Boolean;
  LMatches: Integer;
  LTranspositions: Integer;
  LLo: Integer;
  LHi: Integer;
  LK: Integer;
begin
  LSa := Norm(A, AIgnoreCase);
  LSb := Norm(B, AIgnoreCase);
  LLa := Length(LSa);
  LLb := Length(LSb);
  if (LLa = 0) and (LLb = 0) then
    Exit(1);

  if (LLa = 0) or (LLb = 0) then
    Exit(0);

  LMatchDist := Max(LLa, LLb) div 2 - 1;
  if LMatchDist < 0 then
    LMatchDist := 0;

  SetLength(LAMatch, LLa);
  SetLength(LBMatch, LLb);
  LMatches := 0;
  for var I := 1 to LLa do
  begin
    LLo := Max(1, I - LMatchDist);
    LHi := Min(LLb, I + LMatchDist);
    for var J := LLo to LHi do
    begin
      if (not LBMatch[J - 1]) and (LSa[I] = LSb[J]) then
      begin
        LAMatch[I - 1] := True;
        LBMatch[J - 1] := True;
        Inc(LMatches);
        Break;
      end;
    end;
  end;

  if LMatches = 0 then
    Exit(0);

  LTranspositions := 0;
  LK := 1;
  for var I := 1 to LLa do
  begin
    if LAMatch[I - 1] then
    begin
      while not LBMatch[LK - 1] do
        Inc(LK);

      if LSa[I] <> LSb[LK] then
        Inc(LTranspositions);

      Inc(LK);
    end;
  end;

  LTranspositions := LTranspositions div 2;
  Result := (LMatches / LLa + LMatches / LLb + (LMatches - LTranspositions) / LMatches) / 3;
end;

class function TStringsExt.JaroWinkler(const A, B: string; AIgnoreCase: Boolean): Double;
const
  Scaling = 0.1;
var
  LJaro: Double;
  LPrefix: Integer;
  LMax: Integer;
  LSa: string;
  LSb: string;
begin
  LJaro := Jaro(A, B, AIgnoreCase);
  LSa := Norm(A, AIgnoreCase);
  LSb := Norm(B, AIgnoreCase);

  LMax := Min(4, Min(Length(LSa), Length(LSb)));
  LPrefix := 0;
  for var I := 1 to LMax do
  begin
    if LSa[I] = LSb[I] then
      Inc(LPrefix)
    else
      Break;
  end;

  Result := LJaro + LPrefix * Scaling * (1 - LJaro);
end;

class function TStringsExt.NaturalCompare(const A, B: string; AIgnoreCase: Boolean): Integer;

  function IsDigitAt(const S: string; AIdx, ALen: Integer): Boolean; inline;
  begin
    Result := (AIdx <= ALen) and (S[AIdx] >= '0') and (S[AIdx] <= '9');
  end;

var
  LSa: string;
  LSb: string;
  LIa: Integer;
  LIb: Integer;
  LLa: Integer;
  LLb: Integer;
begin
  LSa := Norm(A, AIgnoreCase);
  LSb := Norm(B, AIgnoreCase);
  LLa := Length(LSa);
  LLb := Length(LSb);
  LIa := 1;
  LIb := 1;

  while (LIa <= LLa) and (LIb <= LLb) do
  begin
    if IsDigitAt(LSa, LIa, LLa) and IsDigitAt(LSb, LIb, LLb) then
    begin
      { 숫자 구간은 앞자리 0 을 건너뛴 뒤 「자릿수 → 글자」 순으로 견준다. 자릿수가 같은 십진 숫자열은 글자 순서가
        곧 값 순서라 정수로 바꾸지 않는다 — 그래서 자릿수 제한도 넘침도 없다. }
      while (LIa < LLa) and (LSa[LIa] = '0') and IsDigitAt(LSa, LIa + 1, LLa) do
      begin
        Inc(LIa);
      end;

      while (LIb < LLb) and (LSb[LIb] = '0') and IsDigitAt(LSb, LIb + 1, LLb) do
      begin
        Inc(LIb);
      end;

      var LEndA := LIa;
      while IsDigitAt(LSa, LEndA, LLa) do
      begin
        Inc(LEndA);
      end;

      var LEndB := LIb;
      while IsDigitAt(LSb, LEndB, LLb) do
      begin
        Inc(LEndB);
      end;

      if (LEndA - LIa) <> (LEndB - LIb) then
      begin
        Exit(CompareValue(LEndA - LIa, LEndB - LIb));
      end;

      while LIa < LEndA do
      begin
        if LSa[LIa] <> LSb[LIb] then
        begin
          Exit(CompareValue(Ord(LSa[LIa]), Ord(LSb[LIb])));
        end;

        Inc(LIa);
        Inc(LIb);
      end;
    end
    else
    begin
      if LSa[LIa] <> LSb[LIb] then
      begin
        Exit(CompareValue(Ord(LSa[LIa]), Ord(LSb[LIb])));
      end;

      Inc(LIa);
      Inc(LIb);
    end;
  end;

  Result := CompareValue(LLa - LIa, LLb - LIb);

  { 주의: 자연 순서로 같아도 글이 다르면 0 을 돌려주지 않는다 — 「a01」·「a1」 이 같다고 하면 중복을 버리는 정렬
    목록이 하나를 지우고, 정렬 결과도 그때그때 달라졌다. 마지막에 원문으로 가른다. }
  if Result = 0 then
  begin
    Result := Sign(CompareStr(LSa, LSb));
  end;
end;

class function TStringsExt.Split(const S: string; ADelim: Char): TArray<string>;
begin
  var LList := TList<string>.Create;
  try
    var LStart := 1;
    for var I := 1 to Length(S) do
    begin
      if S[I] = ADelim then
      begin
        LList.Add(Copy(S, LStart, I - LStart));
        LStart := I + 1;
      end;
    end;

    LList.Add(Copy(S, LStart, Length(S) - LStart + 1));
    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

class function TStringsExt.Tokenize(const S: string; const ADelims: TSysCharSet): TArray<string>;
begin
  var LList := TList<string>.Create;
  try
    var LInTok := False;
    var LStart := 1;

    for var I := 1 to Length(S) do
    begin
      if CharInSet(S[I], ADelims) then
      begin
        if LInTok then
        begin
          LList.Add(Copy(S, LStart, I - LStart));
          LInTok := False;
        end;
      end
      else
      if not LInTok then
      begin
        LStart := I;
        LInTok := True;
      end;
    end;

    if LInTok then
      LList.Add(Copy(S, LStart, Length(S) - LStart + 1));

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

class function TStringsExt.CommonPrefixLen(const A, B: string): Integer;
begin
  var LMax := Min(Length(A), Length(B));

  Result := 0;
  for var I := 1 to LMax do
  begin
    if A[I] <> B[I] then
      Break;

    Inc(Result);
  end;
end;

class function TStringsExt.CommonSuffixLen(const A, B: string): Integer;
begin
  var LMax := Min(Length(A), Length(B));
  Result := 0;
  for var I := 0 to LMax - 1 do
  begin
    if A[Length(A) - I] <> B[Length(B) - I] then
      Break;

    Inc(Result);
  end;
end;

class function TStringsExt.LcsLength(const A, B: string): Integer;
var
  LPrev: TArray<Integer>;
  LCurr: TArray<Integer>;
  LTmp: TArray<Integer>;
begin
  if (A = '') or (B = '') then
    Exit(0);

  SetLength(LPrev, Length(B) + 1);
  SetLength(LCurr, Length(B) + 1);
  for var I := 1 to Length(A) do
  begin
    for var J := 1 to Length(B) do
    begin
      if A[I] = B[J] then
        LCurr[J] := LPrev[J - 1] + 1
      else
        LCurr[J] := Max(LPrev[J], LCurr[J - 1]);
    end;

    LTmp := LPrev;
    LPrev := LCurr;
    LCurr := LTmp;
    for var J := 0 to Length(B) do
      LCurr[J] := 0;
  end;

  Result := LPrev[Length(B)];
end;

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  StringsExtResStrings: array[0..0] of TResStringItem;

initialization
  StringsExtResStrings[0].Res := @SHammingLengthMismatch; StringsExtResStrings[0].Name := 'SHammingLengthMismatch';
  RegisterLangStrings('System.StringsExt', StringsExtResStrings);

finalization
  UnregisterLangStrings(StringsExtResStrings);

end.
