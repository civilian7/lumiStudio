unit Vcl.FieldKeys;

{ The keys a program gives a meaning to while a field is being filled in: help for a code, the line before copied, today's
  date. One table for the program (Application.FieldKeys) and one for a form (TCustomForm.FieldKeys), so that no screen
  has its own OnKeyDown for them, and the same table tells what the keys of the field are (Vcl.Forms.FieldKeyHints).

    Application.FieldKeys.Add(ShortCut(VK_F2, []), 'Customer',
      procedure(AField: TControl; var AHandled: Boolean)
      begin
        TCustomerDialog.PickInto(AField as TEdit);
      end,
      function(AField: TControl): Boolean
      begin
        Result := AField.HasStyleClass('customer');
      end); }

interface

uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Vcl.Base.Controls;

type
  { AField: what is being filled in - the grid while one of its cells is edited. AHandled is True as it comes; False
    passes the key on, to the next entry with this key and in the end to the field itself }
  TFieldKeyEvent = reference to procedure(AField: TControl; var AHandled: Boolean);
  { is the key one of this field's }
  TFieldKeyTest = reference to function(AField: TControl): Boolean;

  TFieldKey = class
  private
    FShortCut: TShortCut;
    FCaption: string;
    FOnPress: TFieldKeyEvent;
    FApplies: TFieldKeyTest;
  public
    function AppliesTo(AField: TControl): Boolean;
    property ShortCut: TShortCut read FShortCut;
    { what it does, in a word or two }
    property Caption: string read FCaption write FCaption;
  end;

  { a key of a field and what it does (Vcl.Forms.FieldKeyHints) }
  TFieldKeyHint = record
    ShortCut: TShortCut;
    Caption: string;
  end;

  TFieldKeys = class
  private
    FItems: TObjectList<TFieldKey>;
    function GetCount: Integer;
    function GetItem(AIndex: Integer): TFieldKey;
  public
    constructor Create;
    destructor Destroy; override;
    { AApplies left out: every field. The same key may be there more than once, for different fields; the one added first
      is asked first }
    function Add(AShortCut: TShortCut; const ACaption: string; const AOnPress: TFieldKeyEvent;
      const AApplies: TFieldKeyTest = nil): TFieldKey;
    procedure Remove(AKey: TFieldKey);
    procedure Clear;
    { ARepeated: the key is held down; it is used up, but runs nothing again. True: the key was used }
    function Press(AField: TControl; AShortCut: TShortCut; ARepeated: Boolean = False): Boolean;
    { the keys AField has here, each once }
    procedure Tell(AField: TControl; const AAdd: TKeyHintProc);
    property Count: Integer read GetCount;
    property Items[AIndex: Integer]: TFieldKey read GetItem; default;
  end;

implementation

{ ---- TFieldKey ---- }

function TFieldKey.AppliesTo(AField: TControl): Boolean;
begin
  Result := Assigned(AField) and (not Assigned(FApplies) or FApplies(AField));
end;

{ ---- TFieldKeys ---- }

constructor TFieldKeys.Create;
begin
  inherited Create;
  FItems := TObjectList<TFieldKey>.Create;
end;

destructor TFieldKeys.Destroy;
begin
  FreeAndNil(FItems);
  inherited Destroy;
end;

function TFieldKeys.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TFieldKeys.GetItem(AIndex: Integer): TFieldKey;
begin
  Result := FItems[AIndex];
end;

function TFieldKeys.Add(AShortCut: TShortCut; const ACaption: string; const AOnPress: TFieldKeyEvent;
  const AApplies: TFieldKeyTest): TFieldKey;
begin
  Result := TFieldKey.Create;
  Result.FShortCut := AShortCut;
  Result.FCaption := ACaption;
  Result.FOnPress := AOnPress;
  Result.FApplies := AApplies;
  FItems.Add(Result);
end;

procedure TFieldKeys.Remove(AKey: TFieldKey);
begin
  FItems.Remove(AKey);
end;

procedure TFieldKeys.Clear;
begin
  FItems.Clear;
end;

procedure TFieldKeys.Tell(AField: TControl; const AAdd: TKeyHintProc);
begin
  for var I := 0 to FItems.Count - 1 do
    if FItems[I].AppliesTo(AField) then
      AAdd(FItems[I].FShortCut, FItems[I].FCaption);
end;

function TFieldKeys.Press(AField: TControl; AShortCut: TShortCut; ARepeated: Boolean): Boolean;
begin
  Result := False;
  if AShortCut = 0 then
    Exit;
  { a handler may change the table, or free the form it belongs to: from here on only what was taken out of it }
  var Handlers: TArray<TFieldKeyEvent> := nil;
  for var I := 0 to FItems.Count - 1 do
    if (FItems[I].FShortCut = AShortCut) and Assigned(FItems[I].FOnPress) and FItems[I].AppliesTo(AField) then
      Handlers := Handlers + [FItems[I].FOnPress];
  if ARepeated then
    Exit(Length(Handlers) > 0);
  for var Handler in Handlers do
  begin
    Result := True;
    Handler(AField, Result);
    if Result then
      Exit;
  end;
end;

end.
