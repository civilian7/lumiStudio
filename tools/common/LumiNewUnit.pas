unit LumiNewUnit;

{ The sources of a new unit, form, frame and data module: one text for the IDE's File > New and for lumi add }

interface

type
  TNewModuleKind = (nmForm, nmFrame, nmDataModule);

{ An empty unit AUnit; lines end as the platform's }
function NewPlainUnitText(const AUnit: string): string;
{ The unit of a new form, frame or data module AName (class T + AName), with its $R *.form. A form and a data
  module have a variable named AName; a frame has none, it is placed on forms }
function NewModuleUnitText(AKind: TNewModuleKind; const AUnit, AName: string): string;
{ Its form file, lines ended with #10 }
function NewModuleFormText(AKind: TNewModuleKind; const AName: string): string;
{ The arguments of the Application.CreateForm that makes it: 'TDataModule1, DataModule1'. Not for a frame }
function NewModuleCreateArguments(const AName: string): string;

implementation

function UnitText(const AUnit, AInterface, AImplementation: string): string;
begin
  Result := 'unit ' + AUnit + ';' + sLineBreak + sLineBreak +
    'interface' + sLineBreak + sLineBreak +
    AInterface +
    'implementation' + sLineBreak + sLineBreak +
    AImplementation +
    'end.' + sLineBreak;
end;

function NewPlainUnitText(const AUnit: string): string;
begin
  Result := UnitText(AUnit, '', '');
end;

function NewModuleUnitText(AKind: TNewModuleKind; const AUnit, AName: string): string;
const
  Ancestors: array[TNewModuleKind] of string = ('TForm', 'TFrame', 'TDataModule');
begin
  var Used: TArray<string>;
  case AKind of
    nmForm: Used := ['Classes', 'Vcl.Forms', 'Vcl.Labels', 'Vcl.Edit', 'Vcl.Buttons'];
    nmFrame: Used := ['Classes', 'Vcl.Base.ExtCtrls', 'Vcl.Labels', 'Vcl.Edit', 'Vcl.Buttons'];
  else
    Used := ['Classes', 'Vcl.Base.ExtCtrls'];
  end;
  var Declared := 'uses';
  for var I := 0 to High(Used) do
    Declared := Declared + sLineBreak + '  ' + Used[I] + (if I < High(Used) then ',' else ';');
  Declared := Declared + sLineBreak + sLineBreak +
    'type' + sLineBreak + '  T' + AName + ' = class(' + Ancestors[AKind] + ')' + sLineBreak +
    '  published' + sLineBreak + '  end;' + sLineBreak + sLineBreak;
  if AKind <> nmFrame then
    Declared := Declared + 'var' + sLineBreak + '  ' + AName + ': T' + AName + ';' + sLineBreak + sLineBreak;
  Result := UnitText(AUnit, Declared, '{$R *.form}' + sLineBreak + sLineBreak);
end;

function NewModuleFormText(AKind: TNewModuleKind; const AName: string): string;
begin
  Result := 'format 1'#10#10'form ' + AName + ': T' + AName + ' {'#10;
  if AKind = nmForm then
    Result := Result + '  Caption = "' + AName + '"'#10'  Width = 640'#10'  Height = 480'#10
  else
    Result := Result + '  Width = 320'#10'  Height = 240'#10;
  Result := Result + '}'#10;
end;

function NewModuleCreateArguments(const AName: string): string;
begin
  Result := 'T' + AName + ', ' + AName;
end;

end.
