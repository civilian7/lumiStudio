/// <summary>
///   Edit masks, Delphi's notation: the one engine behind TMaskEdit, the grid's masked cells and TField.EditMask.
/// </summary>
/// <remarks>
///   A mask has up to three fields split by ';': the mask, whether the literals are kept with the value ('0' = not
///   kept, anything else or nothing = kept) and the blank shown in an empty input position (default '_').
///   <para>Input positions: 0 digit, 9 optional digit, # optional digit or sign, L letter, l optional letter, A letter
///   or digit, a optional letter or digit, C any character, c optional any character.</para>
///   <para>Directives (no position): ! optional characters as leading blanks (the value fills from the right), &gt;
///   upper case until &lt;, &lt; lower case until &gt;, &lt;&gt; neither; \ makes the next character a literal.</para>
///   <para>Literals: : and / are the time and date separators of the format settings, _ is a space, any other
///   character is itself.</para>
/// </remarks>
unit System.MaskUtils;

{$mode unleashed}

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

const
  mDirReverse = '!';
  mDirUpperCase = '>';
  mDirLowerCase = '<';
  mDirLiteral = '\';
  mMskAlpha = 'L';
  mMskAlphaOpt = 'l';
  mMskAlphaNum = 'A';
  mMskAlphaNumOpt = 'a';
  mMskAscii = 'C';
  mMskAsciiOpt = 'c';
  mMskNumeric = '0';
  mMskNumericOpt = '9';
  mMskNumSymOpt = '#';
  mMskTimeSeparator = ':';
  mMskDateSeparator = '/';
  mMskSpace = '_';
  MaskFieldSeparator = ';';
  MaskNoSave = '0';
  DefaultBlank = '_';

type
  TEditMask = type string;
  TMaskedText = type string;

  /// <summary>What an input position takes.</summary>
  TMaskSlotKind = (
    mskLiteral,
    mskDigit,
    mskDigitOrSign,
    mskLetter,
    mskLetterOrDigit,
    mskAny
  );

  /// <summary>The case a position turns a letter into (the &gt; and &lt; directives).</summary>
  TMaskCase = (mcsAsTyped, mcsUpper, mcsLower);

  /// <summary>One position of the text a mask makes: a literal or an input position.</summary>
  TMaskSlot = record
    Kind: TMaskSlotKind;
    /// <summary>The literal's character (mskLiteral).</summary>
    Literal: Char;
    /// <summary>An input position that must be filled (0 L A C).</summary>
    Required: Boolean;
    CharCase: TMaskCase;
  end;

  /// <summary>A mask read once: its positions, its blank and how its value is kept.</summary>
  TEditMaskPattern = record
    Slots: TArray<TMaskSlot>;
    /// <summary>The literals are kept with the value (the second field is not '0').</summary>
    SaveLiterals: Boolean;
    /// <summary>What an empty input position shows (the third field).</summary>
    Blank: Char;
    /// <summary>The ! directive: a shorter value fills the input positions from the right.</summary>
    Reverse: Boolean;

    /// <summary>Reads a mask. An empty mask has no positions.</summary>
    class function Parse(const AEditMask: string): TEditMaskPattern; static;
    function IsEmpty: Boolean;
    /// <summary>Whether ASlot (0-based) is an input position.</summary>
    function IsInput(ASlot: Integer): Boolean;
    /// <summary>Whether AChar may go in input position ASlot; AChar comes back in the position's case.</summary>
    function Accept(ASlot: Integer; var AChar: Char): Boolean;
    /// <summary>The empty text: the literals, ABlank in every input position.</summary>
    function Template(ABlank: Char): string;
    /// <summary>
    ///   AValue laid out on the mask, ABlank in the input positions it leaves empty. With the literals kept, AValue
    ///   carries them (they are matched where they stand); without, AValue is the input characters alone.
    /// </summary>
    function Format(const AValue: string; ABlank: Char): string;
    /// <summary>The characters typed in AText: its input positions that are not Blank.</summary>
    function InputOf(const AText: string): string;
    /// <summary>
    ///   The text a field shows for AValue: a space of the value is an empty position, a literal the value leaves out is
    ///   put in, and one it carries is accepted whether or not the mask keeps its literals.
    /// </summary>
    function ShownOf(const AValue: string): string;
    /// <summary>
    ///   The value of the text a field shows (ShownOf's opposite): empty positions as spaces, with the literals when the
    ///   mask keeps them. Nothing typed is an empty string.
    /// </summary>
    function ValueOf(const AText: string): string;
    /// <summary>The first required input position AText leaves Blank (0-based), or -1.</summary>
    function MissingRequired(const AText: string): Integer;
  end;

/// <summary>AValue laid out on the mask, empty input positions as spaces (Delphi's FormatMaskText).</summary>
function FormatMaskText(const AEditMask: string; const AValue: string): string;
/// <summary>AValue laid out on the mask, empty input positions as ABlank.</summary>
function MaskDoFormatText(const AEditMask: string; const AValue: string; ABlank: Char): string;
/// <summary>Whether the mask keeps its literals with the value (its second field is not '0').</summary>
function MaskGetMaskSave(const AEditMask: string): Boolean;
/// <summary>The mask's blank: its third field, or '_'.</summary>
function MaskGetMaskBlank(const AEditMask: string): Char;
/// <summary>Where the mask's first field ends: the 1-based index of the first ';' not escaped, or -1.</summary>
function MaskGetFldSeparator(const AEditMask: string): Integer;

implementation

{$REGION 'uses'}
uses
  System.Character;
{$ENDREGION}

function MaskGetFldSeparator(const AEditMask: string): Integer;
begin
  var I := 1;
  while I <= Length(AEditMask) do
  begin
    if AEditMask[I] = mDirLiteral then
      Inc(I)
    else if AEditMask[I] = MaskFieldSeparator then
      Exit(I);
    Inc(I);
  end;
  Result := -1;
end;

{ the second and third fields: after the first separator, split by the next ';' }
procedure SplitFields(const AEditMask: string; out AMask, ASave, ABlank: string; out AHasSave, AHasBlank: Boolean);
begin
  AMask := AEditMask;
  ASave := '';
  ABlank := '';
  AHasSave := False;
  AHasBlank := False;
  var Separator := MaskGetFldSeparator(AEditMask);
  if Separator < 0 then
    Exit;
  AMask := Copy(AEditMask, 1, Separator - 1);
  var Rest := Copy(AEditMask, Separator + 1, MaxInt);
  AHasSave := True;
  var Next := Pos(MaskFieldSeparator, Rest);
  if Next > 0 then
  begin
    ASave := Copy(Rest, 1, Next - 1);
    ABlank := Copy(Rest, Next + 1, MaxInt);
    AHasBlank := True;
  end
  else
    ASave := Rest;
end;

function MaskGetMaskSave(const AEditMask: string): Boolean;
begin
  var Mask, Save, Blank: string;
  var HasSave, HasBlank: Boolean;
  SplitFields(AEditMask, Mask, Save, Blank, HasSave, HasBlank);
  Result := not (HasSave and (Save <> '') and (Save[1] = MaskNoSave));
end;

function MaskGetMaskBlank(const AEditMask: string): Char;
begin
  var Mask, Save, Blank: string;
  var HasSave, HasBlank: Boolean;
  SplitFields(AEditMask, Mask, Save, Blank, HasSave, HasBlank);
  if HasBlank and (Blank <> '') then
    Result := Blank[1]
  else
    Result := DefaultBlank;
end;

class function TEditMaskPattern.Parse(const AEditMask: string): TEditMaskPattern;
begin
  Result.Slots := nil;
  Result.SaveLiterals := MaskGetMaskSave(AEditMask);
  Result.Blank := MaskGetMaskBlank(AEditMask);
  Result.Reverse := False;

  var Mask, Save, Blank: string;
  var HasSave, HasBlank: Boolean;
  SplitFields(AEditMask, Mask, Save, Blank, HasSave, HasBlank);

  var CharCase := mcsAsTyped;
  var I := 1;
  while I <= Length(Mask) do
  begin
    var Ch := Mask[I];
    Inc(I);
    var Slot: TMaskSlot;
    Slot.Kind := mskLiteral;
    Slot.Literal := #0;
    Slot.Required := False;
    Slot.CharCase := CharCase;
    case Ch of
      mDirReverse:
        begin
          Result.Reverse := True;
          Continue;
        end;
      mDirUpperCase:
        begin
          CharCase := mcsUpper;
          Continue;
        end;
      mDirLowerCase:
        begin
          { <> turns both off }
          if (I <= Length(Mask)) and (Mask[I] = mDirUpperCase) then
          begin
            Inc(I);
            CharCase := mcsAsTyped;
          end
          else
            CharCase := mcsLower;
          Continue;
        end;
      mDirLiteral:
        begin
          if I > Length(Mask) then
            Break;
          Slot.Literal := Mask[I];
          Inc(I);
        end;
      mMskNumeric:
        begin
          Slot.Kind := mskDigit;
          Slot.Required := True;
        end;
      mMskNumericOpt:
        Slot.Kind := mskDigit;
      mMskNumSymOpt:
        Slot.Kind := mskDigitOrSign;
      mMskAlpha:
        begin
          Slot.Kind := mskLetter;
          Slot.Required := True;
        end;
      mMskAlphaOpt:
        Slot.Kind := mskLetter;
      mMskAlphaNum:
        begin
          Slot.Kind := mskLetterOrDigit;
          Slot.Required := True;
        end;
      mMskAlphaNumOpt:
        Slot.Kind := mskLetterOrDigit;
      mMskAscii:
        begin
          Slot.Kind := mskAny;
          Slot.Required := True;
        end;
      mMskAsciiOpt:
        Slot.Kind := mskAny;
      mMskTimeSeparator:
        Slot.Literal := FormatSettings.TimeSeparator;
      mMskDateSeparator:
        Slot.Literal := FormatSettings.DateSeparator;
      mMskSpace:
        Slot.Literal := ' ';
    else
      Slot.Literal := Ch;
    end;
    Result.Slots := Result.Slots + [Slot];
  end;
end;

function TEditMaskPattern.IsEmpty: Boolean;
begin
  Result := Length(Slots) = 0;
end;

function TEditMaskPattern.IsInput(ASlot: Integer): Boolean;
begin
  Result := (ASlot >= 0) and (ASlot <= High(Slots)) and (Slots[ASlot].Kind <> mskLiteral);
end;

function TEditMaskPattern.Accept(ASlot: Integer; var AChar: Char): Boolean;
begin
  if not IsInput(ASlot) then
    Exit(False);
  case Slots[ASlot].Kind of
    mskDigit:
      Result := (AChar >= '0') and (AChar <= '9');
    mskDigitOrSign:
      Result := ((AChar >= '0') and (AChar <= '9')) or (AChar = ' ') or (AChar = '+') or (AChar = '-');
    mskLetter:
      Result := AChar.IsLetter;
    mskLetterOrDigit:
      Result := AChar.IsLetterOrDigit;
    mskAny:
      Result := AChar >= ' ';
  else
    Result := False;
  end;
  if Result then
    case Slots[ASlot].CharCase of
      mcsUpper:
        AChar := AChar.ToUpper;
      mcsLower:
        AChar := AChar.ToLower;
    end;
end;

function TEditMaskPattern.Template(ABlank: Char): string;
begin
  SetLength(Result, Length(Slots));
  for var I := 0 to High(Slots) do
    if Slots[I].Kind = mskLiteral then
      Result[I + 1] := Slots[I].Literal
    else
      Result[I + 1] := ABlank;
end;

function TEditMaskPattern.Format(const AValue: string; ABlank: Char): string;
begin
  Result := Template(ABlank);
  if SaveLiterals then
  begin
    { the value carries the literals: walk both, a literal of the value matched where the mask has it }
    var V := 1;
    for var I := 0 to High(Slots) do
    begin
      if V > Length(AValue) then
        Break;
      if Slots[I].Kind = mskLiteral then
      begin
        if AValue[V] = Slots[I].Literal then
          Inc(V);
        Continue;
      end;
      var Ch := AValue[V];
      Inc(V);
      if (Ch <> Blank) and Accept(I, Ch) then
        Result[I + 1] := Ch;
    end;
    Exit;
  end;

  { the input characters alone, in the input positions; ! leaves the first ones empty when the value is shorter }
  var Inputs := 0;
  for var I := 0 to High(Slots) do
    if Slots[I].Kind <> mskLiteral then
      Inc(Inputs);
  var Skip := 0;
  if Reverse and (Length(AValue) < Inputs) then
    Skip := Inputs - Length(AValue);
  var V := 1;
  for var I := 0 to High(Slots) do
  begin
    if Slots[I].Kind = mskLiteral then
      Continue;
    if Skip > 0 then
    begin
      Dec(Skip);
      Continue;
    end;
    if V > Length(AValue) then
      Break;
    var Ch := AValue[V];
    Inc(V);
    if (Ch <> Blank) and Accept(I, Ch) then
      Result[I + 1] := Ch;
  end;
end;

function TEditMaskPattern.InputOf(const AText: string): string;
begin
  var Builder := TStringBuilder.Create;
  try
    for var I := 0 to High(Slots) do
      if (I < Length(AText)) and (Slots[I].Kind <> mskLiteral) and (AText[I + 1] <> Blank) then
        Builder.Append(AText[I + 1]);
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

function TEditMaskPattern.ShownOf(const AValue: string): string;

  { the value has a character in every position, the literals where the mask has them }
  function FillsTheMask: Boolean;
  begin
    if Length(AValue) <> Length(Slots) then
      Exit(False);
    for var I := 0 to High(Slots) do
      if (Slots[I].Kind = mskLiteral) and (AValue[I + 1] <> Slots[I].Literal) then
        Exit(False);
    Result := True;
  end;

  function LiteralFrom(ASlot: Integer; AChar: Char): Boolean;
  begin
    for var I := ASlot to High(Slots) do
      if (Slots[I].Kind = mskLiteral) and (Slots[I].Literal = AChar) then
        Exit(True);
    Result := False;
  end;

begin
  Result := Template(Blank);
  var HasLiterals := SaveLiterals or FillsTheMask;
  var Skip := 0;
  if Reverse and not HasLiterals then
  begin
    for var Slot in Slots do
      if Slot.Kind <> mskLiteral then
        Inc(Skip);
    Skip := Skip - Length(AValue);
  end;

  var V := 1;
  for var I := 0 to High(Slots) do
  begin
    if V > Length(AValue) then
      Break;
    var Ch := AValue[V];
    if Slots[I].Kind = mskLiteral then
    begin
      if HasLiterals and (Ch = Slots[I].Literal) then
        Inc(V);
      Continue;
    end;
    if Skip > 0 then
    begin
      Dec(Skip);
      Continue;
    end;
    if (Ch = ' ') or (Ch = Blank) then
    begin
      Inc(V);
      Continue;
    end;
    if Accept(I, Ch) then
    begin
      Result[I + 1] := Ch;
      Inc(V);
    end
    else
    { '12-4567' in 000-0000: the literal is waited for, the third position stays empty }
    if not (HasLiterals and LiteralFrom(I + 1, Ch)) then
      Inc(V);
  end;
end;

function TEditMaskPattern.ValueOf(const AText: string): string;
begin
  var Builder := TStringBuilder.Create;
  try
    var Typed := False;
    for var I := 0 to High(Slots) do
    begin
      if Slots[I].Kind = mskLiteral then
      begin
        if SaveLiterals then
          Builder.Append(Slots[I].Literal);
        Continue;
      end;
      var Ch := if I < Length(AText) then AText[I + 1] else Blank;
      if Ch = Blank then
        Ch := ' ';
      Typed := Typed or (Ch <> ' ');
      Builder.Append(Ch);
    end;
    if not Typed then
      Exit('');
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
  if not SaveLiterals then
    Result := if Reverse then Result.TrimLeft([' ']) else Result.TrimRight([' ']);
end;

function TEditMaskPattern.MissingRequired(const AText: string): Integer;
begin
  for var I := 0 to High(Slots) do
    if (Slots[I].Kind <> mskLiteral) and Slots[I].Required and ((I >= Length(AText)) or (AText[I + 1] = Blank)) then
      Exit(I);
  Result := -1;
end;

function MaskDoFormatText(const AEditMask: string; const AValue: string; ABlank: Char): string;
begin
  var Pattern := TEditMaskPattern.Parse(AEditMask);
  if Pattern.IsEmpty then
    Exit(AValue);
  Result := Pattern.Format(AValue, ABlank);
end;

function FormatMaskText(const AEditMask: string; const AValue: string): string;
begin
  Result := MaskDoFormatText(AEditMask, AValue, ' ');
end;

end.
