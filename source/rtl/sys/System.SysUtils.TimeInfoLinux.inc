{ Linux: TDateTimeInfoRec. A file system need not keep a creation time: CreationTime is the time the file's entry
  last changed (ctime). }

function TDateTimeInfoRec.GetCreationTime: TDateTime;
begin
  Result := FileDateToDateTime(Data.CreationTime);
end;

function TDateTimeInfoRec.GetLastAccessTime: TDateTime;
begin
  Result := FileDateToDateTime(Data.LastAccessTime);
end;

function TDateTimeInfoRec.GetTimeStamp: TDateTime;
begin
  Result := FileDateToDateTime(Data.LastWriteTime);
end;
