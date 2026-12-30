{ TThread.GetSystemTimes from /proc/stat, adapted from rtl/unix/classes.pp }
class function TThread.GetSystemTimes(out aSystemTimes : TSystemTimes) : Boolean;
var
  Times: TSystemTimes;

  procedure StoreTime(aField : integer; aTime : QWord);
  begin
    case aField of
      1: Times.UserTime:=aTime;
      2: Times.NiceTime:=aTime;
      3,6,7,8: Inc(Times.KernelTime,aTime);
      4,5: begin
           Inc(Times.IdleTime,aTime);
           Inc(Times.KernelTime,aTime);
           end;
    end;
  end;


const
  StatFile = '/proc/stat';
  CPULine = 'cpu';
  BufSize = 1024;

var
  { /proc/stat is bytes; Char is a WideChar in the Unicode RTL }
  Buf: array[0..BufSize-1] of AnsiChar;
  fd: cint;
  BytesRead, Pos, Len: SizeInt;
  V: QWord;
  lField: Integer;
  lDigits: Boolean;
  Ch: AnsiChar;



begin
  Result := False;
  aSystemTimes := Default(TSystemTimes);
  Times := Default(TSystemTimes);
  fd:=FileOpen(StatFile,fmOpenRead or fmShareDenyNone);
  if fd<0 then
    Exit;
  try
    BytesRead:=fpRead(fd,Buf,BufSize);
    if BytesRead<=0 then
      Exit;
    Len:=BytesRead;
    { Find the first line starting with 'cpu ' (the aggregate line). }
    Pos:=0;
    if (Len<4) or (Buf[0]<>'c') or (Buf[1]<>'p') or (Buf[2]<>'u') or (Buf[3]<>' ') then
      Exit;
    Pos:=4;
    // user nice system idle iowait irq softirq steal; guest is already in user/nice
    lField:=1;
    V:=0;
    lDigits:=False;
    while Pos<Len do
      begin
      Ch:=Buf[Pos];
      if Ch=#10 then
        Break;
      if (Ch>='0') and (Ch<='9') then
        begin
        lDigits:=True;
        V:=V*10+(Ord(Ch)-Ord('0'));
        end
      else begin
        If not (Ch in [#9,' ']) then
          Exit;
        If lDigits then begin
          StoreTime(lField,V);
          Inc(lField);
          V:=0;
          lDigits:=False;
          If lField > 8 then
            Break;
        end;
      end;
      Inc(Pos);
    end;
    { A number ending at the read boundary may be truncated. A newline ends a complete field. }
    If lDigits and (lField<=8) and (Pos<Len) then
      begin
      StoreTime(lField,V);
      Inc(lField);
      end;
    Result:=lField>8;
    If Result then
      aSystemTimes:=Times;
  finally
    fpClose(fd);
  end;
end;
