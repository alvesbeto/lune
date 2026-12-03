program luni_cli;

{$mode objfpc}{$H+}

{ Port of crates/rune-cli for Luni.
  Commands:
    luni new <dir>   - scaffold a pure-Pascal Luni application (zero LCL)
    luni doctor      - check fpc, pascal-anything, FreeType, Fontconfig, OpenGL, X11, Vulkan
    luni version     - show CLI version }

uses
  SysUtils, Classes, Process, dynlibs;

const
  LUNI_VERSION = '0.1.0';

function FindOnPath(const Exe: string): string;
var
  P: TProcess;
  SL: TStringList;
begin
  Result := '';
  P := TProcess.Create(nil);
  SL := TStringList.Create;
  try
    P.Executable := '/usr/bin/which';
    P.Parameters.Add(Exe);
    P.Options := [poUsePipes, poWaitOnExit, poStderrToOutPut];
    try
      P.Execute;
      SL.LoadFromStream(P.Output);
      if (P.ExitCode = 0) and (SL.Count > 0) then
        Result := Trim(SL[0]);
    except
      Result := '';
    end;
  finally
    SL.Free;
    P.Free;
  end;
end;

function CheckSharedLib(const LibName: string): Boolean;
var
  H: TLibHandle;
begin
  H := LoadLibrary(LibName);
  Result := H <> NilHandle;
  if Result then
    UnloadLibrary(H);
end;

function CmdDoctor: Integer;
var
  FpcPath, PaPath: string;
begin
  WriteLn('luni doctor ', LUNI_VERSION, ' (Free Pascal pure UI framework, zero LCL)');
  FpcPath := FindOnPath('fpc');
  if FpcPath <> '' then WriteLn('[ok] fpc: ', FpcPath)
  else WriteLn('[fail] fpc not found on PATH');

  PaPath := FindOnPath('pascal-anything');
  if PaPath <> '' then WriteLn('[ok] pascal-anything: ', PaPath)
  else WriteLn('[warn] pascal-anything not found on PATH');

  if CheckSharedLib('libfreetype.so.6') then WriteLn('[ok] libfreetype.so.6')
  else WriteLn('[warn] libfreetype.so.6 missing (will use 8x8 fallback font)');

  if CheckSharedLib('libfontconfig.so.1') then WriteLn('[ok] libfontconfig.so.1')
  else WriteLn('[warn] libfontconfig.so.1 missing');

  if CheckSharedLib('libGL.so.1') then WriteLn('[ok] libGL.so.1 (OpenGL 3.3 Core)')
  else WriteLn('[warn] libGL.so.1 missing (headless CPU luni_ref still works)');

  if CheckSharedLib('libX11.so.6') then WriteLn('[ok] libX11.so.6 (native window host)')
  else WriteLn('[warn] libX11.so.6 missing');

  if CheckSharedLib('libvulkan.so.1') then WriteLn('[ok] libvulkan.so.1 (available for Phase 2 Vulkan)')
  else WriteLn('[info] libvulkan.so.1 not loaded');

  if FpcPath <> '' then Result := 0 else Result := 1;
end;

function CmdNew(const TargetDir: string): Integer;
var
  AppName, LuniRoot, MainSrc, BuildSrc: string;
  SL: TStringList;
begin
  if TargetDir = '' then
  begin
    WriteLn(StdErr, 'usage: luni new <directory>');
    Exit(1);
  end;
  if DirectoryExists(TargetDir) then
  begin
    WriteLn(StdErr, 'error: directory already exists: ', TargetDir);
    Exit(1);
  end;
  ForceDirectories(TargetDir);
  AppName := ExtractFileName(ExcludeTrailingPathDelimiter(ExpandFileName(TargetDir)));
  LuniRoot := ExpandFileName(ExtractFilePath(ParamStr(0)) + '..');

  MainSrc :=
    'program ' + AppName + ';' + LineEnding +
    LineEnding +
    '{$mode objfpc}{$H+}' + LineEnding +
    LineEnding +
    'uses' + LineEnding +
    '  SysUtils, luni, luni_kit;' + LineEnding +
    LineEnding +
    'type' + LineEnding +
    '  PAppState = ^TAppState;' + LineEnding +
    '  TAppState = record' + LineEnding +
    '    Count: Integer;' + LineEnding +
    '  end;' + LineEnding +
    LineEnding +
    'procedure OnClick(StatePtr: Pointer);' + LineEnding +
    'begin' + LineEnding +
    '  Inc(PAppState(StatePtr)^.Count);' + LineEnding +
    'end;' + LineEnding +
    LineEnding +
    'function View(StatePtr: Pointer): TEl;' + LineEnding +
    'var' + LineEnding +
    '  S: PAppState;' + LineEnding +
    '  T: TLuniTokTheme;' + LineEnding +
    'begin' + LineEnding +
    '  S := PAppState(StatePtr);' + LineEnding +
    '  T := TokTheme(True);' + LineEnding +
    '  Result := LuniCol.WFull.HFull.Center.Gap(14.0).Fill(T.Bg)' + LineEnding +
    '    .Child(LuniText(''Hello from ' + AppName + ''').Font(TypeTitle).Color(T.Text))' + LineEnding +
    '    .Child(KitButton(''btn'', Format(''Clicked %d'', [S^.Count]), kvPrimary, True, @OnClick));' + LineEnding +
    'end;' + LineEnding +
    LineEnding +
    'var' + LineEnding +
    '  St: TAppState;' + LineEnding +
    '  Spec: TLuniAppSpec;' + LineEnding +
    'begin' + LineEnding +
    '  St.Count := 0;' + LineEnding +
    '  Spec := LuniAppSpec(''' + AppName + ''', 360.0, 240.0, @St, @View);' + LineEnding +
    '  LuniRun(Spec);' + LineEnding +
    'end.' + LineEnding;

  BuildSrc :=
    '#!/usr/bin/env bash' + LineEnding +
    'set -euo pipefail' + LineEnding +
    'LUNI_SRC="' + LuniRoot + '/src"' + LineEnding +
    'fpc -O2 -FE. -Fu"$LUNI_SRC" -Fu"$LUNI_SRC/core" -Fu"$LUNI_SRC/motion" ' +
      '-Fu"$LUNI_SRC/taffy" -Fu"$LUNI_SRC/image" -Fu"$LUNI_SRC/text" ' +
      '-Fu"$LUNI_SRC/edit" -Fu"$LUNI_SRC/render" -Fu"$LUNI_SRC/gpu" ' +
      '-Fu"$LUNI_SRC/platform" -Fu"$LUNI_SRC/runtime" -Fu"$LUNI_SRC/kit" ' +
      '-Fu"$LUNI_SRC/tooling" "' + AppName + '.lpr"' + LineEnding;

  SL := TStringList.Create;
  try
    SL.Text := MainSrc;
    SL.SaveToFile(IncludeTrailingPathDelimiter(TargetDir) + AppName + '.lpr');
    SL.Text := BuildSrc;
    SL.SaveToFile(IncludeTrailingPathDelimiter(TargetDir) + 'build.sh');
  finally
    SL.Free;
  end;

  WriteLn('Created pure-Pascal Luni app in ', TargetDir);
  WriteLn('  cd ', TargetDir, ' && bash build.sh && ./', AppName, ' --tree');
  Result := 0;
end;

procedure PrintHelp;
begin
  WriteLn('Luni CLI ', LUNI_VERSION, ' — pure Free Pascal GPU/headless UI framework');
  WriteLn('');
  WriteLn('Usage: luni <command> [args]');
  WriteLn('  new <dir>     scaffold a new Luni app (zero LCL)');
  WriteLn('  doctor        check fpc, pascal-anything, and native graphics/font libs');
  WriteLn('  version       print version');
end;

var
  Cmd: string;
begin
  if ParamCount < 1 then
  begin
    PrintHelp;
    Halt(0);
  end;
  Cmd := ParamStr(1);
  if Cmd = 'doctor' then Halt(CmdDoctor)
  else if Cmd = 'new' then
  begin
    if ParamCount < 2 then Halt(CmdNew(''))
    else Halt(CmdNew(ParamStr(2)));
  end
  else if Cmd = 'version' then
    WriteLn('luni ', LUNI_VERSION)
  else
  begin
    PrintHelp;
    if (Cmd <> 'help') and (Cmd <> '--help') then Halt(1);
  end;
end.
