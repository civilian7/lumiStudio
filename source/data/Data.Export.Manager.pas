/// <summary>
///   내보내기 포맷 레지스트리 + 단일 진입점. 각 포맷 유닛이 initialization 에서
///   RegisterFormat 로 자신을 등록하며(자가등록), 소비자는 포맷 이름으로 내보낸다.
/// </summary>
unit Data.Export.Manager;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  Data.Export.Types;
{$ENDREGION}

resourcestring
  SExportUnsupportedFormat = '지원하지 않는 내보내기 포맷: %s';

type
  /// <summary>데이터 내보내기 진입점(클래스 메서드).</summary>
  TDataExport = class
  strict private
    class var FFormats: TDictionary<string, IExportFormat>;
    class var FLock: TCriticalSection;
    class constructor Create;
    class destructor Destroy;
  public
    /// <summary>포맷 라이터 등록(이름 소문자 정규화, 덮어쓰기 허용).</summary>
    class procedure RegisterFormat(const AFormat: IExportFormat);
    /// <summary>등록된 포맷 이름 목록(UI 드롭다운 등).</summary>
    class function  Formats: TArray<string>;
    /// <summary>포맷 조회(없으면 nil).</summary>
    class function  FindFormat(const AName: string): IExportFormat;
    /// <summary>지정 포맷으로 파일 내보내기. 미지원이면 EExportError.</summary>
    class procedure ExportFile(const ASource: IExportSource; const AFormat, AFileName: string; const AOptions: TExportOptions);
    /// <summary>지정 포맷으로 스트림 내보내기. 미지원이면 EExportError.</summary>
    class procedure ExportStream(const ASource: IExportSource; const AFormat: string; AStream: TStream; const AOptions: TExportOptions);
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

class constructor TDataExport.Create;
begin
  FFormats := TDictionary<string, IExportFormat>.Create;
  FLock := TCriticalSection.Create;
end;

class destructor TDataExport.Destroy;
begin
  FFormats.Free;
  FLock.Free;
end;

class procedure TDataExport.RegisterFormat(const AFormat: IExportFormat);
begin
  if not Assigned(AFormat) then
  begin
    Exit;
  end;

  FLock.Enter;
  try
    FFormats.AddOrSetValue(AFormat.FormatName.ToLower, AFormat);
  finally
    FLock.Leave;
  end;
end;

class function TDataExport.Formats: TArray<string>;
begin
  FLock.Enter;
  try
    Result := FFormats.Keys.ToArray;
  finally
    FLock.Leave;
  end;
end;

class function TDataExport.FindFormat(const AName: string): IExportFormat;
begin
  FLock.Enter;
  try
    if not FFormats.TryGetValue(AName.ToLower, Result) then
    begin
      Result := nil;
    end;
  finally
    FLock.Leave;
  end;
end;

class procedure TDataExport.ExportFile(const ASource: IExportSource; const AFormat, AFileName: string; const AOptions: TExportOptions);
begin
  var LFmt := FindFormat(AFormat);
  if not Assigned(LFmt) then
  begin
    raise EExportError.Create(SRes(@SExportUnsupportedFormat, [AFormat]));
  end;

  LFmt.WriteFile(ASource, AFileName, AOptions);
end;

class procedure TDataExport.ExportStream(const ASource: IExportSource; const AFormat: string; AStream: TStream; const AOptions: TExportOptions);
begin
  var LFmt := FindFormat(AFormat);
  if not Assigned(LFmt) then
  begin
    raise EExportError.Create(SRes(@SExportUnsupportedFormat, [AFormat]));
  end;

  LFmt.WriteStream(ASource, AStream, AOptions);
end;

var
  ManagerResStrings: array[0..0] of TResStringItem;

initialization
  ManagerResStrings[0].Res := @SExportUnsupportedFormat; ManagerResStrings[0].Name := 'SExportUnsupportedFormat';
  SCRegisterResStrings('Data.Export.Manager', ManagerResStrings);

finalization
  SCUnregisterResStrings(ManagerResStrings);

end.
