unit LumiDproj;

{ Delphi's project file (.dproj, MSBuild XML) read into .lumiproj.

  The project's own values come from the configuration every build shares: the PropertyGroup for $(Base), then
  the one for $(Base_Win64) over it (Win64 is what lumi builds), else the first group without a condition:
  - the main source (MainSource), the defines (DCC_Define), the unit search path (DCC_UnitSearchPath), the unit
    scopes (DCC_Namespace); the folders of the units the project names (DCCReference) join the paths
  - the compiler's settings (DCC_Optimize, DCC_DebugInformation, DCC_RangeChecking, ...), the image base
    (DCC_ImageBase), a console program (DCC_ConsoleTarget), writeable typed constants (DCC_WriteableConstants)
  - the application: the icon (Icon_MainIcon), the output folder (DCC_ExeOutput, $(Config) kept as $(CONFIG)),
    the manifest (Manifest_File, AppExecutionLevel), the version information (VerInfo_ keys)
  - running it: the parameters, the host application, the working folder (Debugger_ keys)
  The build configurations (BuildConfiguration items: Debug, Release and the like) go to "configurations" with
  only what they set themselves - their defines are added to the project's, as in Delphi.
  MSBuild macros ($(...)) are left out, and told. The build stays lumi's: .lumiproj is the one place its settings
  live. }

interface

uses
  SysUtils, Classes, LumiXml, System.Json;

{ the .dproj's settings as .lumiproj text; AWarnings: what was not carried over (macros, other configurations) }
function DprojToLumiJson(const ADproj: string; out AWarnings: TStringArray): string;

implementation

{ a list in MSBuild's form ("a;b;$(X)"): its parts without macros (those are told) }
procedure AddParts(const AText: string; AList, ASkipped: TStringList; AIsPath: Boolean);
begin
  for var Part in AText.Split([';']) do
  begin
    var Item := Trim(Part);
    if Item = '' then
      Continue;
    if Pos('$(', Item) > 0 then
    begin
      if not Item.StartsWith('$(DCC_') then
        ASkipped.Add(Item);
      Continue;
    end;
    if AIsPath then
      Item := Item.Replace('\', '/');
    if AList.IndexOf(Item) < 0 then
      AList.Add(Item);
  end;
end;

{ MSBuild's true: "true", or a number other than 0 (DCC_DebugInformation's "2") }
function IsTrue(const AText: string): Boolean;
begin
  Result := SameText(AText, 'true') or ((StrToIntDef(AText, 0) <> 0));
end;

{ the groups' settings, the later ones over the earlier: Base, then Base_Win64 }
function Merged(const AGroups: TArray<TXmlElement>): TStringList;
begin
  Result := TStringList.Create;
  for var Group in AGroups do
    for var Setting in Group.Children do
      Result.Values[Setting.Name] := Setting.Text;
end;

{ a PropertyGroup's condition without spaces names the key it is for ('$(Cfg_1)'!='' -> Cfg_1); else '' }
function GroupKey(const ACondition: string): string;
begin
  Result := '';
  var Condition := ACondition.Replace(' ', '');
  { Delphi's two forms: "'$(Base)'!=''" and "'$(Config)'=='Base' or '$(Base)'!=''" (the second only sets flags) }
  if not Condition.EndsWith(')''!=''''') then
    Exit;
  var Start := Condition.LastIndexOf('''$(');
  if Start < 0 then
    Exit;
  Result := Copy(Condition, Start + 4, Length(Condition) - Start - 3 - Length(')''!='''''));
end;

function DprojToLumiJson(const ADproj: string; out AWarnings: TStringArray): string;
begin
  AWarnings := nil;
  var Document := ReadXmlFile(ADproj);
  var Paths := TStringList.Create;
  var Defines := TStringList.Create;
  var Scopes := TStringList.Create;
  var Skipped := TStringList.Create;
  var Base: TStringList := nil;
  var Json: TJsonObject := nil;
  try
    var Main := '';
    { the groups by the key they are for (Base, Base_Win64, Cfg_1, Cfg_1_Win64, ...); the first plain group }
    var Keyed := TStringList.Create;
    try
      var Plain: TXmlElement := nil;
      var Groups := Document.Descendants('PropertyGroup');
      for var Group in Groups do
      begin
        var Condition := Group.Attribute('Condition');
        if (Condition = '') and (Plain = nil) then
          Plain := Group;
        { MainSource sits in the first group }
        if Main = '' then
          Main := Group.ChildText('MainSource');
        { a group of values (not one that only sets the flags: "'$(Config)'=='Debug' or '$(Cfg_2)'!=''") }
        var Key := GroupKey(Condition);
        if (Key <> '') and (Pos('==', Condition) = 0) then
          Keyed.AddObject(Key, Group);
      end;
      var GroupsOf := function(const AKey: string): TArray<TXmlElement>
        begin
          Result := nil;
          for var Suffix in ['', '_Win64'] do
            for var Index := 0 to Keyed.Count - 1 do
              if SameText(Keyed[Index], AKey + Suffix) then
                Result := Result + [TXmlElement(Keyed.Objects[Index])];
        end;
      var BaseGroups := GroupsOf('Base');
      if (Length(BaseGroups) = 0) and Assigned(Plain) then
        BaseGroups := [Plain];
      Base := Merged(BaseGroups);

      AddParts(Base.Values['DCC_Define'], Defines, Skipped, False);
      AddParts(Base.Values['DCC_UnitSearchPath'], Paths, Skipped, True);
      AddParts(Base.Values['DCC_Namespace'], Scopes, Skipped, False);
      { the units the project names: their folders }
      for var Reference in Document.Descendants('DCCReference') do
      begin
        var Include := Reference.Attribute('Include');
        var Folder := ExtractFilePath(Include).Replace('\', '/');
        if (Folder <> '') and (Paths.IndexOf(ExcludeTrailingPathDelimiter(Folder)) < 0) and (Paths.IndexOf(Folder) < 0) then
          Paths.Add(Folder.TrimRight(['/']));
      end;
      if Main = '' then
        Main := ChangeFileExt(ExtractFileName(ADproj), '.dpr');
      if Paths.IndexOf('.') < 0 then
        Paths.Insert(0, '.');

      Json := JsonObjectOf(['main', Main]);
      for var Item in Paths do
        Json.A['paths'].Add(Item);
      for var Item in Defines do
        Json.A['defines'].Add(Item);
      for var Item in Scopes do
        Json.A['unitScopes'].Add(Item);

      { a text with macros: $(Config) and $(Platform) are known, any other one is told and the value left out }
      var Told: TStringArray := nil;
      var Expanded := function(const AName, AText: string): string
        begin
          Result := Trim(AText).Replace('$(Config)', '$(CONFIG)', [rfIgnoreCase]).Replace('$(Platform)', 'Win64',
            [rfIgnoreCase]);
          if Result.StartsWith('.\') then
            Result := Copy(Result, 3, MaxInt);
          if Pos('$(', Result.Replace('$(CONFIG)', '')) > 0 then
          begin
            Told := Told + [Format('%s left out: %s', [AName, AText])];
            Result := '';
          end;
        end;

      { the compiler's settings, the project's or a configuration's: what ASettings says (a configuration: only
        what it sets itself) }
      var PutCompiler := procedure(ASettings: TStringList; ATarget: TJsonObject)
        begin
          var Flag := procedure(const ADelphi, AKey: string)
            begin
              if ASettings.IndexOfName(ADelphi) >= 0 then
                ATarget.B[AKey] := IsTrue(ASettings.Values[ADelphi]);
            end;
          Flag('DCC_Optimize', 'optimize');
          Flag('DCC_DebugInformation', 'debugInfo');
          Flag('DCC_RangeChecking', 'rangeChecks');
          Flag('DCC_IntegerOverflowCheck', 'overflowChecks');
          Flag('DCC_IOChecking', 'ioChecks');
          Flag('DCC_AssertionsAtRuntime', 'assertions');
          Flag('DCC_MapFile', 'mapFile');
          { the defaults lumi has already: not written }
          if ATarget.Contains('optimize') and not ATarget.B['optimize'] and (ATarget = Json) then
            ATarget.Remove('optimize');
          if ATarget.Contains('debugInfo') and not ATarget.B['debugInfo'] and (ATarget = Json) then
            ATarget.Remove('debugInfo');
        end;
      PutCompiler(Base, Json);

      { Delphi's typed constants are read-only unless the project says otherwise ($J-) }
      if not IsTrue(Base.Values['DCC_WriteableConstants']) then
        Json.B['constantsReadOnly'] := True;
      if IsTrue(Base.Values['DCC_ConsoleTarget']) then
        Json.S['appType'] := 'console';
      { Delphi's image base for every program ($400000): lumi's own is the one for 64-bit }
      var ImageBase := Trim(Base.Values['DCC_ImageBase']).TrimLeft(['$']);
      if (ImageBase <> '') and (StrToInt64Def('$' + ImageBase, 0) <> $400000) then
        Json.S['imageBase'] := ImageBase;

      { the application }
      var Icon := Expanded('Icon_MainIcon', Base.Values['Icon_MainIcon']);
      if Icon <> '' then
        Json.S['icon'] := Icon;
      var Output := Expanded('DCC_ExeOutput', Base.Values['DCC_ExeOutput']);
      if Output <> '' then
        Json.S['outputDir'] := Output;
      var Level := Base.Values['AppExecutionLevel'];
      if SameText(Level, 'highestAvailable') or SameText(Level, 'requireAdministrator') then
        Json.S['executionLevel'] := Level;
      { the manifest: Delphi's own ($(BDS)\bin\default_app.manifest) is lumi's "auto", a custom one its file }
      var Manifest := Trim(Base.Values['Manifest_File']);
      if SameText(Manifest, 'None') then
        Json.S['manifest'] := 'none'
      else if (Manifest <> '') and (Pos('$(', Manifest) = 0) then
        Json.S['manifest'] := Manifest;
      if IsTrue(Base.Values['VerInfo_IncludeVerInfo']) then
      begin
        var Info := Json.O['versionInfo'];
        Info.S['version'] := Format('%d.%d.%d.%d', [StrToIntDef(Base.Values['VerInfo_MajorVer'], 1),
          StrToIntDef(Base.Values['VerInfo_MinorVer'], 0), StrToIntDef(Base.Values['VerInfo_Release'], 0),
          StrToIntDef(Base.Values['VerInfo_Build'], 0)]);
        Info.I['language'] := StrToIntDef(Base.Values['VerInfo_Locale'], 1033);
        { the strings with a value; the version numbers come from "version" }
        for var Pair in Base.Values['VerInfo_Keys'].Split([';']) do
        begin
          var Equals := Pos('=', Pair);
          var Name := Trim(Copy(Pair, 1, Equals - 1));
          var Value := Trim(Copy(Pair, Equals + 1, MaxInt));
          if (Equals > 1) and (Value <> '') and (Pos('$(', Value) = 0) and not SameText(Name, 'FileVersion') and
            not SameText(Name, 'ProductVersion') then
            Info.O['strings'].S[Name] := Value;
        end;
      end;

      { running it (Delphi keeps these per configuration; lumi once: the project's, else the first configuration's) }
      var RunValue := function(const AName: string): string
        begin
          Result := Base.Values[AName];
          for var Index := 0 to Keyed.Count - 1 do
            if (Result = '') and Keyed[Index].StartsWith('Cfg_') then
              Result := TXmlElement(Keyed.Objects[Index]).ChildText(AName);
        end;
      var Parameters := RunValue('Debugger_RunParams');
      if Parameters <> '' then
        Json.S['runParameters'] := Parameters;
      var Host := Expanded('Debugger_HostApplication', RunValue('Debugger_HostApplication'));
      if Host <> '' then
        Json.S['runHost'] := Host;
      var Folder := Expanded('Debugger_CWD', RunValue('Debugger_CWD'));
      if Folder <> '' then
        Json.S['runFolder'] := Folder;

      { the build configurations: their names from the BuildConfiguration items, their own values }
      for var Item in Document.Descendants('BuildConfiguration') do
      begin
        var Name := Item.Attribute('Include');
        var Key := Item.ChildText('Key');
        if SameText(Name, 'Base') or (Key = '') then
          Continue;
        var Own := Merged(GroupsOf(Key));
        try
          var Config := Json.O['configurations'].O[Name];
          var OwnDefines := TStringList.Create;
          try
            AddParts(Own.Values['DCC_Define'], OwnDefines, Skipped, False);
            for var Define in OwnDefines do
              if Defines.IndexOf(Define) < 0 then
                Config.A['defines'].Add(Define);
          finally
            OwnDefines.Free;
          end;
          PutCompiler(Own, Config);
        finally
          Own.Free;
        end;
      end;
      { Delphi's chosen one: <Config Condition="'$(Config)'==''">Debug</Config> }
      if Json.Types['configurations'] = jdtObject then
        for var Group in Groups do
        begin
          var Chosen := Group.ChildText('Config');
          if (Chosen <> '') and Json.O['configurations'].Contains(Chosen) and not Json.Contains('configuration') then
            Json.S['configuration'] := Chosen;
        end;
      AWarnings := AWarnings + Told;
    finally
      Keyed.Free;
    end;
    for var Item in Skipped do
      AWarnings := AWarnings + ['MSBuild macro left out: ' + Item];
    Result := Json.ToJSON(False);
  finally
    Json.Free;
    Base.Free;
    Skipped.Free;
    Scopes.Free;
    Defines.Free;
    Paths.Free;
    Document.Free;
  end;
end;

end.
