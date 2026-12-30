/// <summary>XML export writer — &lt;rows&gt;&lt;row&gt;&lt;col name="..."&gt;value&lt;/col&gt;.</summary>
unit Data.Export.Xml;

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Data.Export.Types,
  Data.Export.Base,
  Data.Export.Manager;
{$ENDREGION}

type
  TXmlExportFormat = class(TExportFormatBase)
  public
    function  FormatName: string; override;
    function  FileExtension: string; override;
    procedure WriteStream(const ASource: IExportSource; AStream: TStream; const AOptions: TExportOptions); override;
  end;

{ 주의: XML 1.0 이 허용하지 않는 글자(탭·LF·CR 밖의 제어 문자, U+FFFE/FFFF, 짝 없는 서로게이트)는 U+FFFD 로 바꾼다 —
  문자 참조(&#x1;)로도 쓸 수 없어, 값 하나에 섞이면 파일 전체가 파싱되지 않는다. }
function XmlEscape(const S: string): string;
var
  LSb: TStringBuilder;
begin
  LSb := TStringBuilder.Create(Length(S) + 16);
  try
    var I := 1;
    while I <= Length(S) do
    begin
      var LCh := S[I];
      case LCh of
        '&':
          LSb.Append('&amp;');
        '<':
          LSb.Append('&lt;');
        '>':
          LSb.Append('&gt;');
        '"':
          LSb.Append('&quot;');
        '''':
          LSb.Append('&apos;');
        #9, #10, #13:
          LSb.Append(LCh);
        #0..#8, #11, #12, #14..#31, #$FFFE, #$FFFF:
          LSb.Append(#$FFFD);
        #$D800..#$DBFF:
          if (I < Length(S)) and (Ord(S[I + 1]) >= $DC00) and (Ord(S[I + 1]) <= $DFFF) then
          begin
            LSb.Append(LCh).Append(S[I + 1]);
            Inc(I);
          end
          else
            LSb.Append(#$FFFD);
        #$DC00..#$DFFF:
          LSb.Append(#$FFFD);
      else
        LSb.Append(LCh);
      end;

      Inc(I);
    end;

    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

function TXmlExportFormat.FormatName: string;
begin
  Result := 'xml';
end;

function TXmlExportFormat.FileExtension: string;
begin
  Result := 'xml';
end;

procedure TXmlExportFormat.WriteStream(const ASource: IExportSource; AStream: TStream;
  const AOptions: TExportOptions);
begin
  var LCols := ASource.ColumnCount;
  var LEnc := AOptions.Encoding;
  if LEnc = nil then
  begin
    LEnc := TEncoding.UTF8;
  end;

  var LSb := TStringBuilder.Create;
  try
    { 주의: 선언의 encoding 은 실제로 쓰는 인코딩이어야 한다 — 늘 UTF-8 이라 적으면 UTF-16·ANSI 파일이 깨져 읽힌다. }
    var LCharset := LEnc.MIMEName;
    if LCharset = '' then
    begin
      LCharset := 'UTF-8';
    end;

    LSb.Append('<?xml version="1.0" encoding="').Append(LCharset).Append('"?>').Append(sLineBreak);
    LSb.Append('<rows>').Append(sLineBreak);

    ASource.Reset;
    while ASource.MoveNext do
    begin
      LSb.Append('  <row>').Append(sLineBreak);
      for var I := 0 to LCols - 1 do
      begin
        LSb.Append('    <col name="').Append(XmlEscape(ASource.ColumnName(I))).Append('"');
        if ASource.IsNull(I) then
          LSb.Append(' null="true"/>').Append(sLineBreak)
        else
          LSb.Append('>').Append(XmlEscape(ASource.Value(I))).Append('</col>').Append(sLineBreak);
      end;

      LSb.Append('  </row>').Append(sLineBreak);
    end;

    LSb.Append('</rows>').Append(sLineBreak);

    var LBytes := LEnc.GetBytes(LSb.ToString);
    if Length(LBytes) > 0 then
    begin
      AStream.WriteBuffer(LBytes[0], Length(LBytes));
    end;
  finally
    LSb.Free;
  end;
end;

initialization
  TDataExport.RegisterFormat(TXmlExportFormat.Create);

end.
