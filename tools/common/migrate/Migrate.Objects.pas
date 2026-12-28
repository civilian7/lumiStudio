unit Migrate.Objects;

(* lumi migrate, objects of a form that a table can not say: a menu whose items are components, a tool bar that speaks
  for its buttons.

  A case is a class of its own, in a unit of its own (Migrate.Objects.*.pas), which registers it for one of two moments.
  It says which objects it is for (Takes) and changes the object (Convert). The first one that takes an object has it.
  The units are named in Migrate.Cases, and nowhere else.

  Several forms are converted at once: a case keeps nothing. *)

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Generics.Collections, LumiDfm;
{$ENDREGION}

type
  { the form being converted, as a case sees it }
  TFormContext = class abstract
  public
    { properties and components carried over, and those left out without a word }
    Carried, Dropped: Integer;
    { AClass is ABase or comes from it }
    function Descends(const AClass, ABase: string): Boolean; virtual; abstract;
    { a component of the form }
    function HasComponent(const AName: string): Boolean; virtual; abstract;
    { the platform's class for AClass }
    function Becomes(const AClass: string): string; virtual; abstract;
    { ATable, a data set in memory, has its rows from AQuery: the unit has to know }
    procedure FillFrom(const ATable, AQuery: string); virtual; abstract;
    { the form's class, and the source of its unit ('' none) }
    function FormClass: string; virtual; abstract;
    function SourceText: string; virtual; abstract;
    { the component the next notes are about }
    procedure Speak(const AComponent: string); virtual; abstract;
    { kept, but it may work differently; and what is left for a person. ASubject: 'TClass.Property' or 'TClass' }
    procedure Check(ALine: Integer; const ASubject, AText: string); virtual; abstract;
    procedure ToDo(ALine: Integer; const ASubject, AText: string); virtual; abstract;
    { the image list with the small pictures of the form, and the place of a picture in it, put there when it is new;
      -1: it is none, or too large }
    function GlyphList: string; virtual; abstract;
    function GlyphIndex(const AData: TBytes): Integer; virtual; abstract;
  end;

  { omTree: before anything is written, with the whole form there; what is under the object is the case's too.
    omForm: the form itself, when all of its tree has been there.
    omObject: as the object is written, with the defaults Delphi leaves out }
  TObjectMoment = (omTree, omForm, omObject);

  TObjectCase = class abstract
  public
    function Takes(AObject: TDfmObject; AForm: TFormContext): Boolean; virtual; abstract;
    procedure Convert(AObject: TDfmObject; AForm: TFormContext); virtual; abstract;
  end;

{ AOrder: the lower goes first; two cases of one moment with one order are a mistake }
procedure RegisterObject(AMoment: TObjectMoment; AOrder: Integer; ACase: TObjectCase);
{ every object under AParent, at omTree }
procedure ConvertTree(AParent: TDfmObject; AForm: TFormContext);
{ False: no case takes it }
function ConvertObject(AMoment: TObjectMoment; AObject: TDfmObject; AForm: TFormContext): Boolean;

function IsIn(const AText: string; const AList: array of string): Boolean;

implementation

var
  Cases: array[TObjectMoment] of TObjectList<TObjectCase>;
  Orders: array[TObjectMoment] of TList<Integer>;

function IsIn(const AText: string; const AList: array of string): Boolean;
begin
  for var Item in AList do
    if SameText(Item, AText) then
      Exit(True);
  Result := False;
end;

procedure RegisterObject(AMoment: TObjectMoment; AOrder: Integer; ACase: TObjectCase);
begin
  var Numbers := Orders[AMoment];
  var Place := 0;
  while (Place < Numbers.Count) and (Numbers[Place] < AOrder) do
    Inc(Place);
  if (Place < Numbers.Count) and (Numbers[Place] = AOrder) then
    raise Exception.CreateFmt('%s and %s have the same order, %d', [ACase.ClassName, Cases[AMoment][Place].ClassName, AOrder]);
  Numbers.Insert(Place, AOrder);
  Cases[AMoment].Insert(Place, ACase);
end;

procedure ConvertTree(AParent: TDfmObject; AForm: TFormContext);
begin
  for var Child in AParent.Children do
    if not ConvertObject(omTree, Child, AForm) then
      ConvertTree(Child, AForm);
end;

function ConvertObject(AMoment: TObjectMoment; AObject: TDfmObject; AForm: TFormContext): Boolean;
begin
  for var Item in Cases[AMoment] do
    if Item.Takes(AObject, AForm) then
    begin
      Item.Convert(AObject, AForm);
      Exit(True);
    end;
  Result := False;
end;

procedure MakeLists;
begin
  for var Moment := Low(TObjectMoment) to High(TObjectMoment) do
  begin
    Cases[Moment] := TObjectList<TObjectCase>.Create(True);
    Orders[Moment] := TList<Integer>.Create;
  end;
end;

procedure FreeLists;
begin
  for var Moment := Low(TObjectMoment) to High(TObjectMoment) do
  begin
    Orders[Moment].Free;
    Cases[Moment].Free;
  end;
end;

initialization
  MakeLists;

finalization
  FreeLists;
end.
