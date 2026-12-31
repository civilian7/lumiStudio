/// <summary>
///   Export format registry + single entry point. Each format unit registers itself with RegisterFormat in
///   initialization (self-registration), and consumers export by format name.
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
  /// <summary>Data export entry point (class methods).</summary>
  TDataExport = class
  strict private
    class var FFormats: TDictionary<string, IExportFormat>;
    class var FLock: TCriticalSection;
    class constructor Create;
    class destructor Destroy;
  public
    /// <summary>Registers a format writer (name normalized to lowercase, overwriting allowed).</summary>
    class procedure RegisterFormat(const AFormat: IExportFormat);
    /// <summary>List of registered format names (UI drop-downs etc.).</summary>
    class function  Formats: TArray<string>;
    /// <summary>Looks up a format (nil if absent).</summary>
    class function  FindFormat(const AName: string): IExportFormat;
    /// <summary>Exports to a file in the given format. EExportError if unsupported.</summary>
    class procedure ExportFile(const ASource: IExportSource; const AFormat, AFileName: string; const AOptions: TExportOptions);
    /// <summary>Exports to a stream in the given format. EExportError if unsupported.</summary>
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
  RegisterLangStrings('Data.Export.Manager', ManagerResStrings);

finalization
  UnregisterLangStrings(ManagerResStrings);

end.
