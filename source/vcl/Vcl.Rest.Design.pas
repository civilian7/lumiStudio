unit Vcl.Rest.Design;

{ TRestDataSet's component editor, in the design package dcldbrest: a test call (the first page: how many rows, which
  fields) and, in service mode, the service's contract loaded into the data set. Nothing is kept of the test: the
  data set is closed again, its settings as they were. The calls run on the IDE's thread: the connection's time limit
  is the short design one while they do. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Designer;
{$ENDREGION}

type
  TRestDataSetEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Lang,
  Data.Rest.Connection, Data.Rest.DataSet, Vcl.Db.Design, Vcl.Dialogs;
{$ENDREGION}

resourcestring
  SVerbRestTest = 'REST 호출 시험';
  SVerbRestSchema = '서비스 계약 가져오기';
  SRestTestResult = '첫 쪽 %d행. 필드: %s';
  SRestSchemaResult = '서비스 계약을 가져왔습니다: 필드 %d개, 파라미터 %d개';
  SRestSchemaNone = '계약을 가져오지 못했습니다(로그인을 취소했거나 계약이 아닙니다)';
  SRestFailed = '호출 실패: %s';

var
  Strings_: array[0..5] of TResStringItem;

function TRestDataSetEditor.GetVerbCount: Integer;
begin
  Result := 2 + DataSetVerbCount;
end;

function TRestDataSetEditor.GetVerb(AIndex: Integer): string;
begin
  if AIndex = 0 then
    Result := SRes(@SVerbRestTest)
  else if AIndex = 1 then
    Result := SRes(@SVerbRestSchema)
  else
    Result := DataSetVerbName(AIndex - 2);
end;

function TRestDataSetEditor.GetVerbIcon(AIndex: Integer): string;
begin
  if AIndex = 0 then
    Result := 'play'
  else if AIndex = 1 then
    Result := 'update'
  else
    Result := DataSetVerbIcon(AIndex - 2);
end;

procedure TRestDataSetEditor.ExecuteVerb(AIndex: Integer);
begin
  if AIndex >= 2 then
  begin
    ExecuteDataSetVerb(Designer, TRestDataSet(Component), AIndex - 2);
    Exit;
  end;
  var DataSet := TRestDataSet(Component);
  var Link := DataSet.Connection;
  if Link = nil then
    Link := TRestConnection.DefaultConnection;
  if Link = nil then
  begin
    ShowMessage(SRes(@SRestFailed, ['Connection']));
    Exit;
  end;
  var Timeout := Link.TimeoutMs;
  Link.TimeoutMs := RESTDESIGN_TIMEOUT_MS;
  try
    try
      if AIndex = 0 then
      begin
        var WasActive := DataSet.Active;
        var Pages := DataSet.MaxPages;
        DataSet.Close;
        DataSet.MaxPages := 1;
        try
          DataSet.Open;
          var Names := '';
          for var I := 0 to DataSet.FieldCount - 1 do
          begin
            if Names <> '' then
              Names := Names + ', ';
            Names := Names + DataSet.Fields[I].FieldName;
          end;
          ShowMessage(SRes(@SRestTestResult, [DataSet.RecordCount, Names]));
        finally
          DataSet.Close;
          DataSet.MaxPages := Pages;
          if WasActive then
            DataSet.Open;
        end;
      end
      else
      begin
        DataSet.Close;
        if DataSet.LoadSchema then
        begin
          Designer.Modified;
          ShowMessage(SRes(@SRestSchemaResult, [DataSet.FieldDefs.Count, DataSet.Params.Count]));
        end
        else
          ShowMessage(SRes(@SRestSchemaNone));
      end;
    except
      on E: Exception do
        ShowMessage(SRes(@SRestFailed, [E.Message]));
    end;
  finally
    Link.TimeoutMs := Timeout;
  end;
end;

initialization
  Strings_[0].Res := @SVerbRestTest; Strings_[0].Name := 'SVerbRestTest';
  Strings_[1].Res := @SVerbRestSchema; Strings_[1].Name := 'SVerbRestSchema';
  Strings_[2].Res := @SRestTestResult; Strings_[2].Name := 'SRestTestResult';
  Strings_[3].Res := @SRestSchemaResult; Strings_[3].Name := 'SRestSchemaResult';
  Strings_[4].Res := @SRestSchemaNone; Strings_[4].Name := 'SRestSchemaNone';
  Strings_[5].Res := @SRestFailed; Strings_[5].Name := 'SRestFailed';
  RegisterLangStrings('Vcl.Rest.Design', Strings_);

finalization
  UnregisterLangStrings(Strings_);

end.
