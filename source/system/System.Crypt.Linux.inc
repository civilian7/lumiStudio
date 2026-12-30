{ System.Crypt on Linux: AES-256-GCM by OpenSSL's libcrypto, random bytes by the kernel, and ProtectData with a key kept
  in a file, in place of DPAPI. }

resourcestring
  SNoCryptoLibrary = 'AES-GCM 에 필요한 libcrypto.so.3(OpenSSL 3)을 쓸 수 없습니다: %s';
  SCryptoCallFailed = '%s 실패 (OpenSSL)';
  SKeyFileProblem = '보호 키 파일 %s: %s';
  SKeyFileNoRegularFile = '보통 파일이 아닙니다';
  SKeyFileOwner = '다른 사용자(%d)의 것입니다';
  SKeyFileMode = '다른 사용자가 읽거나 쓸 수 있습니다(모드 %s). 0600 이어야 합니다';
  SKeyFileSize = '크기가 %d 바이트가 아닙니다';
  SNoHomeFolder = 'HOME 이 없어 사용자의 키를 둘 자리를 모릅니다';
  SProtectedDataBroken = '보호된 데이터를 풀지 못했습니다(다른 키나 엔트로피, 또는 변조)';

{ ---- OpenSSL ---- }

const
  CryptoLibrary = 'libcrypto.so.3';
  EVP_CTRL_GCM_SET_IVLEN = 9;
  EVP_CTRL_GCM_GET_TAG = $10;
  EVP_CTRL_GCM_SET_TAG = $11;

type
  TCipherInit = function(AContext, ACipher, AEngine: Pointer; AKey, ANonce: PByte): LongInt; cdecl;
  TCipherUpdate = function(AContext: Pointer; AOut: PByte; var AOutSize: LongInt; AIn: PByte; AInSize: LongInt): LongInt; cdecl;
  TCipherFinal = function(AContext: Pointer; AOut: PByte; var AOutSize: LongInt): LongInt; cdecl;

  TCryptoApi = record
    NewContext: function: Pointer; cdecl;
    FreeContext: procedure(AContext: Pointer); cdecl;
    Control: function(AContext: Pointer; AWhat, ASize: LongInt; AData: Pointer): LongInt; cdecl;
    Aes256Gcm: function: Pointer; cdecl;
    { [encrypt] }
    Init: array[Boolean] of TCipherInit;
    Update: array[Boolean] of TCipherUpdate;
    Final: array[Boolean] of TCipherFinal;
  end;

var
  CryptoLock: TRTLCriticalSection;
  CryptoIsLoaded: Boolean;
  Crypto: TCryptoApi;

procedure LoadCrypto;

  function Need(AHandle: Pointer; const AName: AnsiString): Pointer;
  begin
    Result := dlsym(AHandle, PAnsiChar(AName));
    if Result = nil then
      raise ECryptError.Create(SRes(@SNoCryptoLibrary, [string(AName)]));
  end;

begin
  EnterCriticalSection(CryptoLock);
  try
    if CryptoIsLoaded then
      Exit;
    { the system's: a security update of it is one for us too. Never unloaded, as OpenSSL wants it }
    var Handle := dlopen(PAnsiChar(CryptoLibrary), RTLD_NOW);
    if Handle = nil then
      raise ECryptError.Create(SRes(@SNoCryptoLibrary, [string(AnsiString(dlerror()))]));
    @Crypto.NewContext := Need(Handle, 'EVP_CIPHER_CTX_new');
    @Crypto.FreeContext := Need(Handle, 'EVP_CIPHER_CTX_free');
    @Crypto.Control := Need(Handle, 'EVP_CIPHER_CTX_ctrl');
    @Crypto.Aes256Gcm := Need(Handle, 'EVP_aes_256_gcm');
    @Crypto.Init[True] := Need(Handle, 'EVP_EncryptInit_ex');
    @Crypto.Init[False] := Need(Handle, 'EVP_DecryptInit_ex');
    @Crypto.Update[True] := Need(Handle, 'EVP_EncryptUpdate');
    @Crypto.Update[False] := Need(Handle, 'EVP_DecryptUpdate');
    @Crypto.Final[True] := Need(Handle, 'EVP_EncryptFinal_ex');
    @Crypto.Final[False] := Need(Handle, 'EVP_DecryptFinal_ex');
    CryptoIsLoaded := True;
  finally
    LeaveCriticalSection(CryptoLock);
  end;
end;

function PtrOf(const B: TBytes): PByte; inline;
begin
  if Length(B) > 0 then
    Result := @B[0]
  else
    Result := nil;
end;

procedure Wipe(var ABytes: TBytes);
begin
  if Length(ABytes) > 0 then
    FillChar(ABytes[0], Length(ABytes), 0);
  ABytes := nil;
end;

{ AHeader: signed with it, not encrypted }
procedure GcmWithHeader(AEncrypt: Boolean; const AKey, ANonce, AHeader, AIn: TBytes; var AOut: TBytes; var ATag: TBytes);

  procedure Check(AResult: LongInt; const AWhat: string);
  begin
    if AResult <> 1 then
      raise ECryptError.Create(SRes(@SCryptoCallFailed, [AWhat]));
  end;

begin
  if Length(AKey) <> 32 then
    raise ECryptError.Create(SRes(@SAes256KeyMustBe32Bytes));
  if Length(ANonce) <> 12 then
    raise ECryptError.Create(SRes(@SAesGcmNonceMustBe12Bytes));

  LoadCrypto;
  var Context := Crypto.NewContext();
  if Context = nil then
    raise ECryptError.Create(SRes(@SCryptoCallFailed, ['EVP_CIPHER_CTX_new']));
  try
    Check(Crypto.Init[AEncrypt](Context, Crypto.Aes256Gcm(), nil, nil, nil), 'EVP_CipherInit');
    Check(Crypto.Control(Context, EVP_CTRL_GCM_SET_IVLEN, Length(ANonce), nil), 'EVP_CTRL_GCM_SET_IVLEN');
    Check(Crypto.Init[AEncrypt](Context, nil, nil, PtrOf(AKey), PtrOf(ANonce)), 'EVP_CipherInit');
    var Size: LongInt := 0;
    if Length(AHeader) > 0 then
      Check(Crypto.Update[AEncrypt](Context, nil, Size, PtrOf(AHeader), Length(AHeader)), 'EVP_CipherUpdate');

    { a buffer of its own: AOut may be AIn }
    var Text: TBytes;
    SetLength(Text, Length(AIn));
    if Length(AIn) > 0 then
    begin
      Check(Crypto.Update[AEncrypt](Context, PtrOf(Text), Size, PtrOf(AIn), Length(AIn)), 'EVP_CipherUpdate');
      if Size <> Length(AIn) then
        raise ECryptError.Create(SRes(@SCryptoCallFailed, ['EVP_CipherUpdate']));
    end;

    var Rest: array[0..15] of Byte;
    if AEncrypt then
    begin
      Check(Crypto.Final[True](Context, @Rest[0], Size), 'EVP_EncryptFinal');
      SetLength(ATag, 16);
      Check(Crypto.Control(Context, EVP_CTRL_GCM_GET_TAG, 16, PtrOf(ATag)), 'EVP_CTRL_GCM_GET_TAG');
    end
    else
    begin
      Check(Crypto.Control(Context, EVP_CTRL_GCM_SET_TAG, Length(ATag), PtrOf(ATag)), 'EVP_CTRL_GCM_SET_TAG');
      if Crypto.Final[False](Context, @Rest[0], Size) <> 1 then
      begin
        { what was decrypted is not to be believed, and nobody gets it }
        Wipe(Text);
        AOut := nil;
        raise ECryptError.Create(SRes(@SDecryptFailedWrongPasswordOrTampered));
      end;
    end;
    AOut := Text;
  finally
    { wipes the key in it }
    Crypto.FreeContext(Context);
  end;
end;

procedure GcmCore(AEncrypt: Boolean; const AKey, ANonce, AIn: TBytes; var AOut: TBytes; var ATag: TBytes);
begin
  GcmWithHeader(AEncrypt, AKey, ANonce, nil, AIn, AOut, ATag);
end;

{ ---- the key files ---- }

const
  KeySize = 32;
  MachineKeyFile = '/etc/lumi/machine.key';
  MachineKeyVariable = 'LUMI_MACHINE_KEY';

procedure KeyFileError(const AFile, AReason: string);
begin
  raise ECryptError.Create(SRes(@SKeyFileProblem, [AFile, AReason]));
end;

function KeyFileOf(AScope: TDPAPIScope): string;
begin
  if AScope = dsMachine then
  begin
    Result := GetEnvironmentVariable(MachineKeyVariable);
    if Result = '' then
      Result := MachineKeyFile;
  end
  else
  begin
    Result := GetEnvironmentVariable('XDG_CONFIG_HOME');
    if not Result.StartsWith('/') then
    begin
      Result := GetEnvironmentVariable('HOME');
      if not Result.StartsWith('/') then
        raise ECryptError.Create(SRes(@SNoHomeFolder));
      Result := IncludeTrailingPathDelimiter(Result) + '.config';
    end;
    Result := IncludeTrailingPathDelimiter(Result) + 'lumi/user.key';
  end;
  if not Result.StartsWith('/') then
    KeyFileError(Result, SysErrorMessage(ESysEINVAL));
end;

{ False: there is none. One that somebody else could have read or put there is an error, not used and not replaced }
function ReadKeyFile(const AFile: string; out AKey: TBytes): Boolean;
var
  Info: Stat;
begin
  AKey := nil;
  { a FIFO would keep us waiting }
  var Handle := fpOpen(PAnsiChar(LinuxPath(AFile)), O_RDONLY or O_NOFOLLOW or O_CLOEXEC or O_NONBLOCK);
  if Handle = -1 then
  begin
    if (fpgeterrno = ESysENOENT) or (fpgeterrno = ESysENOTDIR) then
      Exit(False);
    KeyFileError(AFile, SysErrorMessage(fpgeterrno));
  end;
  try
    if fpFStat(Handle, Info) <> 0 then
      KeyFileError(AFile, SysErrorMessage(fpgeterrno));
    if not fpS_ISREG(Info.st_mode) then
      KeyFileError(AFile, SRes(@SKeyFileNoRegularFile));
    if TrustOf(Info) = ltForeignOwner then
      KeyFileError(AFile, SRes(@SKeyFileOwner, [Info.st_uid]));
    if (Info.st_mode and &077) <> 0 then
      KeyFileError(AFile, SRes(@SKeyFileMode, [OctStr(Info.st_mode and &7777, 4)]));
    if Info.st_size <> KeySize then
      KeyFileError(AFile, SRes(@SKeyFileSize, [KeySize]));
    var Folder := FolderProblem(ExtractFileDir(AFile));
    if Folder <> '' then
      KeyFileError(AFile, Folder);

    SetLength(AKey, KeySize);
    var Total := 0;
    while Total < KeySize do
    begin
      var Got := fpRead(Handle, @AKey[Total], KeySize - Total);
      if (Got < 0) and (fpgeterrno = ESysEINTR) then
        Continue;
      if Got <= 0 then
        KeyFileError(AFile, SRes(@SKeyFileSize, [KeySize]));
      Inc(Total, Got);
    end;
    Result := True;
  finally
    fpClose(Handle);
  end;
end;

{ makes the key, whole or not at all: of two processes that do it at once the first one's stays }
procedure MakeKeyFile(const AFile: string);
begin
  var Folder := ExtractFileDir(AFile);
  if not MakeFolders(Folder, &700) then
    KeyFileError(AFile, SysErrorMessage(fpgeterrno));
  var Problem := FolderProblem(Folder);
  if Problem <> '' then
    KeyFileError(AFile, Problem);

  var Temporary := AFile + '.' + TCrypt.HexEncode(TCrypt.RandomBytes(8));
  var TemporaryPath := LinuxPath(Temporary);
  var Handle := fpOpen(PAnsiChar(TemporaryPath), O_WRONLY or O_CREAT or O_EXCL or O_NOFOLLOW or O_CLOEXEC, &600);
  if Handle = -1 then
    KeyFileError(AFile, SysErrorMessage(fpgeterrno));
  var Key := TCrypt.RandomBytes(KeySize);
  try
    var Error: Integer := 0;
    { an umask may have taken the owner's own rights }
    if (do_syscall(syscall_nr_fchmod, Handle, &600) <> 0) or (fpWrite(Handle, @Key[0], KeySize) <> KeySize) or
      (do_syscall(syscall_nr_fsync, Handle) <> 0) then
      Error := if fpgeterrno <> 0 then fpgeterrno else ESysEIO;
    fpClose(Handle);
    if (Error = 0) and (fpLink(PAnsiChar(TemporaryPath), PAnsiChar(LinuxPath(AFile))) <> 0) and
      (fpgeterrno <> ESysEEXIST) then
      Error := fpgeterrno;
    if Error <> 0 then
      KeyFileError(AFile, SysErrorMessage(Error));
  finally
    Wipe(Key);
    fpUnlink(PAnsiChar(TemporaryPath));
  end;
  { secrets are written with it next: it must be there after a power cut if they are }
  Handle := fpOpen(PAnsiChar(LinuxPath(Folder)), O_RDONLY or O_DIRECTORY or O_CLOEXEC);
  if Handle <> -1 then
  begin
    do_syscall(syscall_nr_fsync, Handle);
    fpClose(Handle);
  end;
end;

{ ---- ProtectData ---- }

{ LMK1 | scope | nonce (12) | tag (16) | encrypted. The first five bytes are signed with the rest }
const
  ProtectMagic: array[0..3] of Byte = (Ord('L'), Ord('M'), Ord('K'), Ord('1'));
  ProtectHeaderSize = 5;
  ProtectOverhead = ProtectHeaderSize + 12 + 16;

function KeyFor(const AMaster, AHeader, AEntropy: TBytes): TBytes;
begin
  Result := TCrypt.HMAC(TEncoding.UTF8.GetBytes('lumi.ProtectData') + AHeader + AEntropy, AMaster, haSHA256);
end;

function ProtectWithKeyFile(const AData, AEntropy: TBytes; AScope: TDPAPIScope): TBytes;
var
  Master, Tag, Encrypted: TBytes;
begin
  var KeyFile := KeyFileOf(AScope);
  if not ReadKeyFile(KeyFile, Master) then
  begin
    MakeKeyFile(KeyFile);
    if not ReadKeyFile(KeyFile, Master) then
      KeyFileError(KeyFile, SysErrorMessage(ESysENOENT));
  end;
  var Header: TBytes := [ProtectMagic[0], ProtectMagic[1], ProtectMagic[2], ProtectMagic[3], Ord(AScope)];
  var Key := KeyFor(Master, Header, AEntropy);
  try
    var Nonce := TCrypt.RandomBytes(12);
    GcmWithHeader(True, Key, Nonce, Header, AData, Encrypted, Tag);
    Result := Header + Nonce + Tag + Encrypted;
  finally
    Wipe(Key);
    Wipe(Master);
  end;
end;

function UnprotectWithKeyFile(const AData, AEntropy: TBytes): TBytes;
var
  Master: TBytes;
begin
  if (Length(AData) < ProtectOverhead) or not CompareMem(@AData[0], @ProtectMagic[0], SizeOf(ProtectMagic)) or
    (AData[4] > Ord(High(TDPAPIScope))) then
    raise ECryptError.Create(SRes(@SProtectedDataBroken));
  var KeyFile := KeyFileOf(TDPAPIScope(AData[4]));
  if not ReadKeyFile(KeyFile, Master) then
    KeyFileError(KeyFile, SysErrorMessage(ESysENOENT));
  var Header := Copy(AData, 0, ProtectHeaderSize);
  var Key := KeyFor(Master, Header, AEntropy);
  try
    var Tag := Copy(AData, ProtectHeaderSize + 12, 16);
    try
      GcmWithHeader(False, Key, Copy(AData, ProtectHeaderSize, 12), Header, Copy(AData, ProtectOverhead, MaxInt), Result, Tag);
    except
      on ECryptError do
        raise ECryptError.Create(SRes(@SProtectedDataBroken));
    end;
  finally
    Wipe(Key);
    Wipe(Master);
  end;
end;
