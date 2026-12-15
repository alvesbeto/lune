unit luni_core_prefs;

{$mode objfpc}{$H+}

{ Cross-platform XDG/app folder resolver and JSON preference store for Luni
  (ported from crates/rune-core/src/dirs.rs and prefs.rs). Zero LCL dependencies. }

interface

uses
  SysUtils, Classes, fpjson, jsonparser;

const
  LUNI_DIRS_ROOT_ENV = 'RUNE_DIRS_ROOT';

type
  TAppDirs = record
    AppId: string;
    HomeDir: string;
    ConfigDir: string;
    DataDir: string;
    CacheDir: string;
    StateDir: string;
    LogsDir: string;
    DownloadsDir: string;
    IsRooted: Boolean;
  end;

  TPrefsStore = class
  private
    FFilePath: string;
    FRoot: TJSONObject;
  public
    constructor Create(const FilePath: string);
    constructor CreateForApp(const AppId: string; const FileName: string = 'prefs.json');
    destructor Destroy; override;

    procedure Load;
    procedure Save;
    function HasKey(const Key: string): Boolean;
    function GetString(const Key: string; const DefaultVal: string = ''): string;
    function GetInt(const Key: string; DefaultVal: Int64 = 0): Int64;
    function GetFloat(const Key: string; DefaultVal: Double = 0.0): Double;
    function GetBool(const Key: string; DefaultVal: Boolean = False): Boolean;

    procedure SetString(const Key, Val: string);
    procedure SetInt(const Key: string; Val: Int64);
    procedure SetFloat(const Key: string; Val: Double);
    procedure SetBool(const Key: string; Val: Boolean);
    procedure RemoveKey(const Key: string);

    property FilePath: string read FFilePath;
  end;

function SanitizeAppId(const AppId: string): string;
function ResolveRootedDirs(const RootPath, AppId: string): TAppDirs;
function ResolveAppDirs(const AppId: string): TAppDirs;

implementation

var
  GPrefsTmpSeq: QWord = 0;

function IsAbsPath(const P: string): Boolean;
begin
  Result := (P <> '') and ((P[1] = '/') or ((Length(P) >= 3) and (P[2] = ':')));
end;

function SanitizeAppId(const AppId: string): string;
var
  Src, Id: string;
  I, NewLen: Integer;
  Ch: Char;
begin
  Src := Trim(AppId);
  Id := '';
  for I := 1 to Length(Src) do
  begin
    Ch := Src[I];
    if (Ord(Ch) < 32) or (Ch in ['/', '\', ':', '*', '?', '"', '<', '>', '|']) then
      Id := Id + '_'
    else
      Id := Id + Ch;
  end;
  NewLen := Length(Id);
  while (NewLen > 0) and ((Id[NewLen] = '.') or (Id[NewLen] in [#9, #10, #13, ' '])) do
    Dec(NewLen);
  Id := Copy(Id, 1, NewLen);
  if Id = '' then Result := 'app' else Result := Id;
end;

function ResolveRootedDirs(const RootPath, AppId: string): TAppDirs;
var
  CleanRoot, CleanId: string;
begin
  CleanId := SanitizeAppId(AppId);
  CleanRoot := ExcludeTrailingPathDelimiter(RootPath);
  Result.AppId := CleanId;
  Result.HomeDir := GetEnvironmentVariable('HOME');
  Result.ConfigDir := CleanRoot + DirectorySeparator + 'config' + DirectorySeparator + CleanId;
  Result.DataDir := CleanRoot + DirectorySeparator + 'data' + DirectorySeparator + CleanId;
  Result.CacheDir := CleanRoot + DirectorySeparator + 'cache' + DirectorySeparator + CleanId;
  Result.StateDir := CleanRoot + DirectorySeparator + 'state' + DirectorySeparator + CleanId;
  Result.LogsDir := CleanRoot + DirectorySeparator + 'logs' + DirectorySeparator + CleanId;
  Result.DownloadsDir := CleanRoot + DirectorySeparator + 'downloads';
  Result.IsRooted := True;
end;

function ResolveAppDirs(const AppId: string): TAppDirs;
var
  RootOverride, Home, XdgCfg, XdgData, XdgCache, XdgState, CleanId: string;
begin
  RootOverride := GetEnvironmentVariable(LUNI_DIRS_ROOT_ENV);
  if RootOverride <> '' then
    Exit(ResolveRootedDirs(RootOverride, AppId));

  CleanId := SanitizeAppId(AppId);
  Home := GetEnvironmentVariable('HOME');
  if Home = '' then Home := GetUserDir;
  Home := ExcludeTrailingPathDelimiter(Home);

  XdgCfg := GetEnvironmentVariable('XDG_CONFIG_HOME');
  if not IsAbsPath(XdgCfg) then XdgCfg := Home + DirectorySeparator + '.config';
  XdgData := GetEnvironmentVariable('XDG_DATA_HOME');
  if not IsAbsPath(XdgData) then XdgData := Home + DirectorySeparator + '.local' + DirectorySeparator + 'share';
  XdgCache := GetEnvironmentVariable('XDG_CACHE_HOME');
  if not IsAbsPath(XdgCache) then XdgCache := Home + DirectorySeparator + '.cache';
  XdgState := GetEnvironmentVariable('XDG_STATE_HOME');
  if not IsAbsPath(XdgState) then XdgState := Home + DirectorySeparator + '.local' + DirectorySeparator + 'state';

  Result.AppId := CleanId;
  Result.HomeDir := Home;
  Result.ConfigDir := ExcludeTrailingPathDelimiter(XdgCfg) + DirectorySeparator + CleanId;
  Result.DataDir := ExcludeTrailingPathDelimiter(XdgData) + DirectorySeparator + CleanId;
  Result.CacheDir := ExcludeTrailingPathDelimiter(XdgCache) + DirectorySeparator + CleanId;
  Result.StateDir := ExcludeTrailingPathDelimiter(XdgState) + DirectorySeparator + CleanId;
  Result.LogsDir := Result.StateDir + DirectorySeparator + 'logs';
  Result.DownloadsDir := Home + DirectorySeparator + 'Downloads';
  Result.IsRooted := False;
end;

constructor TPrefsStore.Create(const FilePath: string);
begin
  inherited Create;
  FFilePath := FilePath;
  FRoot := TJSONObject.Create;
  Load;
end;

constructor TPrefsStore.CreateForApp(const AppId: string; const FileName: string);
var
  Dirs: TAppDirs;
begin
  Dirs := ResolveAppDirs(AppId);
  Create(IncludeTrailingPathDelimiter(Dirs.ConfigDir) + FileName);
end;

destructor TPrefsStore.Destroy;
begin
  FRoot.Free;
  inherited Destroy;
end;

procedure TPrefsStore.Load;
var
  SL: TStringList;
  Parsed: TJSONData;
  Raw, BadPath: string;
begin
  if (FFilePath = '') or (not FileExists(FFilePath)) then Exit;
  SL := TStringList.Create;
  try
    SL.LoadFromFile(FFilePath);
    Raw := SL.Text;
    if Trim(Raw) = '' then Exit;
    try
      Parsed := GetJSON(Raw);
      if Parsed is TJSONObject then
      begin
        FRoot.Free;
        FRoot := TJSONObject(Parsed);
        Exit;
      end;
      Parsed.Free;
    except
    end;
    BadPath := FFilePath + '.bad';
    if not RenameFile(FFilePath, BadPath) then
    begin
      SL.SaveToFile(BadPath);
      DeleteFile(FFilePath);
    end;
    FRoot.Free;
    FRoot := TJSONObject.Create;
  finally
    SL.Free;
  end;
end;

procedure WritePrefsAtomic(const Path: string; const JsonText: string);
var
  Dir, TmpPath: string;
  SL: TStringList;
begin
  if Path = '' then Exit;
  Dir := ExtractFileDir(Path);
  if Dir <> '' then ForceDirectories(Dir);
  TmpPath := Path + Format('.%d.%d.tmp', [GetProcessID, GPrefsTmpSeq]);
  Inc(GPrefsTmpSeq);
  SL := TStringList.Create;
  try
    SL.Text := JsonText;
    SL.SaveToFile(TmpPath);
    if FileExists(Path) then
      DeleteFile(Path);
    if not RenameFile(TmpPath, Path) then
    begin
      SL.SaveToFile(Path);
      DeleteFile(TmpPath);
    end;
  finally
    SL.Free;
  end;
end;

procedure TPrefsStore.Save;
begin
  if FFilePath = '' then Exit;
  WritePrefsAtomic(FFilePath, FRoot.FormatJSON);
end;

function TPrefsStore.HasKey(const Key: string): Boolean;
begin
  Result := FRoot.IndexOfName(Key) >= 0;
end;

function TPrefsStore.GetString(const Key: string; const DefaultVal: string): string;
var
  D: TJSONData;
begin
  D := FRoot.Find(Key);
  if (D <> nil) and (D.JSONType = jtString) then Result := D.AsString
  else Result := DefaultVal;
end;

function TPrefsStore.GetInt(const Key: string; DefaultVal: Int64): Int64;
var
  D: TJSONData;
begin
  D := FRoot.Find(Key);
  if (D <> nil) and (D.JSONType = jtNumber) then Result := D.AsInt64
  else Result := DefaultVal;
end;

function TPrefsStore.GetFloat(const Key: string; DefaultVal: Double): Double;
var
  D: TJSONData;
begin
  D := FRoot.Find(Key);
  if (D <> nil) and (D.JSONType = jtNumber) then Result := D.AsFloat
  else Result := DefaultVal;
end;

function TPrefsStore.GetBool(const Key: string; DefaultVal: Boolean): Boolean;
var
  D: TJSONData;
begin
  D := FRoot.Find(Key);
  if (D <> nil) and (D.JSONType = jtBoolean) then Result := D.AsBoolean
  else Result := DefaultVal;
end;

procedure TPrefsStore.SetString(const Key, Val: string);
begin
  RemoveKey(Key);
  FRoot.Add(Key, Val);
end;

procedure TPrefsStore.SetInt(const Key: string; Val: Int64);
begin
  RemoveKey(Key);
  FRoot.Add(Key, Val);
end;

procedure TPrefsStore.SetFloat(const Key: string; Val: Double);
begin
  RemoveKey(Key);
  FRoot.Add(Key, Val);
end;

procedure TPrefsStore.SetBool(const Key: string; Val: Boolean);
begin
  RemoveKey(Key);
  FRoot.Add(Key, Val);
end;

procedure TPrefsStore.RemoveKey(const Key: string);
var
  Idx: Integer;
begin
  Idx := FRoot.IndexOfName(Key);
  if Idx >= 0 then
    FRoot.Delete(Idx);
end;

end.
