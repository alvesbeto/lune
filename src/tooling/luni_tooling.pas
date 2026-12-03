unit luni_tooling;

{$mode objfpc}{$H+}

{ Headless agent tooling + native X11/Wayland window launch for Luni.
  Supports --tree, --a11y, --snap <file.png|file.ppm>, --scene <name>,
  --tap <key>, --frames N, --scale S, --light, --dark, and
  --window-frames N (smoke test). Zero LCL. }

interface

uses
  SysUtils, Classes,
  luni_el, luni_runtime, luni_a11y, luni_platform_host;

type
  TLuniSceneSetupProc = procedure(State: Pointer);
  TLuniStateInitProc = procedure(State: Pointer);

  TLuniSceneEntry = record
    Name: string;
    Setup: TLuniSceneSetupProc;
  end;

  TLuniAppSpec = record
    Title: string;
    Width: Single;
    Height: Single;
    State: Pointer;
    InitState: TLuniStateInitProc;
    View: TLuniViewFn;
    Scenes: array of TLuniSceneEntry;
  end;

function LuniAppSpec(const Title: string; W, H: Single; State: Pointer; View: TLuniViewFn): TLuniAppSpec;
procedure AddAppScene(var Spec: TLuniAppSpec; const Name: string; Setup: TLuniSceneSetupProc);
procedure LuniRun(const Spec: TLuniAppSpec);

implementation

function LuniAppSpec(const Title: string; W, H: Single; State: Pointer; View: TLuniViewFn): TLuniAppSpec;
begin
  Result := Default(TLuniAppSpec);
  Result.Title := Title;
  Result.Width := W;
  Result.Height := H;
  Result.State := State;
  Result.View := View;
end;

procedure AddAppScene(var Spec: TLuniAppSpec; const Name: string; Setup: TLuniSceneSetupProc);
var
  N: Integer;
begin
  N := Length(Spec.Scenes);
  SetLength(Spec.Scenes, N + 1);
  Spec.Scenes[N].Name := Name;
  Spec.Scenes[N].Setup := Setup;
end;

procedure LuniRun(const Spec: TLuniAppSpec);
var
  I, J, Frames, K, WinFrames, RenderedFrames: Integer;
  Arg, SnapPath, SceneName, TapKey, WinErr: string;
  WantTree, WantSnap, WantA11y: Boolean;
  Env: TLuniEnv;
  RT: TLuniRuntime;
  TX, TY: Single;
begin
  WantTree := False;
  WantSnap := False;
  WantA11y := False;
  SnapPath := '';
  SceneName := '';
  TapKey := '';
  Frames := 90;
  WinFrames := 0;
  Env := DefaultEnv;

  I := 1;
  while I <= ParamCount do
  begin
    Arg := ParamStr(I);
    if Arg = '--tree' then
      WantTree := True
    else if Arg = '--a11y' then
      WantA11y := True
    else if (Arg = '--snap') and (I < ParamCount) then
    begin
      Inc(I);
      WantSnap := True;
      SnapPath := ParamStr(I);
    end
    else if (Arg = '--scene') and (I < ParamCount) then
    begin
      Inc(I);
      SceneName := ParamStr(I);
    end
    else if (Arg = '--tap') and (I < ParamCount) then
    begin
      Inc(I);
      TapKey := ParamStr(I);
    end
    else if (Arg = '--frames') and (I < ParamCount) then
    begin
      Inc(I);
      Frames := StrToIntDef(ParamStr(I), Frames);
    end
    else if (Arg = '--window-frames') and (I < ParamCount) then
    begin
      Inc(I);
      WinFrames := StrToIntDef(ParamStr(I), 0);
    end
    else if (Arg = '--scale') and (I < ParamCount) then
    begin
      Inc(I);
      Env.Scale := StrToFloatDef(ParamStr(I), Env.Scale);
    end
    else if Arg = '--light' then
      Env.SystemDark := False
    else if Arg = '--dark' then
      Env.SystemDark := True;
    Inc(I);
  end;

  if Assigned(Spec.InitState) then
    Spec.InitState(Spec.State);

  if SceneName <> '' then
  begin
    for J := 0 to High(Spec.Scenes) do
      if Spec.Scenes[J].Name = SceneName then
      begin
        if Assigned(Spec.Scenes[J].Setup) then
          Spec.Scenes[J].Setup(Spec.State);
        Break;
      end;
  end;

  RT := TLuniRuntime.Create(Spec.State, Spec.View, Spec.Width, Spec.Height, Env);
  try
    RT.Frame(0.0);

    if TapKey <> '' then
    begin
      if RT.Find(TapKey, TX, TY) then
      begin
        RT.PointerDown(TX, TY);
        RT.PointerUp(TX, TY);
        for K := 1 to Frames do
          RT.Frame(1.0 / 60.0);
      end
      else
        WriteLn(StdErr, 'warning: --tap key not found: ', TapKey);
    end;

    if WantTree then
      Write(RT.DumpTree);

    if WantA11y then
      WriteLn(ExportA11yTreeJson(RT));

    if WantSnap then
    begin
      if RT.RenderToSnap(SnapPath) then
        WriteLn('Snapshot written: ', SnapPath, ' (', Round(Spec.Width * Env.Scale), 'x', Round(Spec.Height * Env.Scale), ')')
      else
        WriteLn(StdErr, 'error: failed to write snapshot: ', SnapPath);
    end;

    if (not WantTree) and (not WantSnap) and (not WantA11y) then
    begin
      if RunPlatformWindow(pbAuto, Spec.Title, RT, WinFrames, RenderedFrames, WinErr) then
        WriteLn(PlatformBackendName(DetectPlatformBackend), ' window closed cleanly (', RenderedFrames, ' frames rendered)')
      else
      begin
        WriteLn(StdErr, 'Window host unavailable (', WinErr, '); headless flags: --tree, --a11y, --snap <out.png|out.ppm>, --scene <name>, --tap <key>');
        if WinFrames > 0 then Halt(1);
      end;
    end;
  finally
    RT.Free;
  end;
end;

end.
