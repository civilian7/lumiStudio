/// <summary>The letters typed to find an item of a list, kept for a second after the last one.</summary>
unit Vcl.TypeAhead;

interface

type
  /// <summary>
  ///   What a list looks for while its items are found by typing. Zero-filled is ready and empty.
  /// </summary>
  /// <remarks>
  ///   It keeps what each key made of it, so that Backspace takes back one key and not one letter found. A Vietnamese
  ///   input program (UniKey, OpenKey) needs that: it types the letter, and then Backspaces and the letter with its mark.
  /// </remarks>
  TTypeAhead = record
  private
    FAfter: TArray<string>;
    FTick: UInt64;
  public
    /// <summary>What is looked for now; '' after a second without a key. Ask it when a key comes: it starts the second
    /// again.</summary>
    function Current: string;
    /// <summary>A key was typed and APrefix is looked for from now on: the old one when the key found nothing.</summary>
    procedure Typed(const APrefix: string);
    /// <summary>Backspace: as before the last key. False when nothing is kept: the key means something else then.</summary>
    function TakeBack: Boolean;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

const
  { as in the lists of Windows }
  KEPT_MS = 1000;

function TTypeAhead.Current: string;
begin
  var Now := GetTickCount64;
  if Now - FTick > KEPT_MS then
    FAfter := nil;
  FTick := Now;
  Result := if FAfter = nil then '' else FAfter[High(FAfter)];
end;

procedure TTypeAhead.Typed(const APrefix: string);
begin
  FAfter := FAfter + [APrefix];
end;

function TTypeAhead.TakeBack: Boolean;
begin
  Current;
  Result := FAfter <> nil;
  if Result then
    SetLength(FAfter, Length(FAfter) - 1);
end;

end.
