unit Vcl.TablerReg;

{ The design package dclvcltabler: TImageList's editor that adds Tabler icons. }

interface

procedure Register;

implementation

{$REGION 'uses'}
uses
  Vcl.Designer, Vcl.ImgList, Vcl.TablerIcons.Design;
{$ENDREGION}

procedure Register;
begin
  RegisterComponentEditor(Vcl.ImgList.TImageList, TTablerImageListEditor);
end;

end.
