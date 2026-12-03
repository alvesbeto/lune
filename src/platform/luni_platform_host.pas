unit luni_platform_host;

{$mode objfpc}{$H+}

{ Cross-platform window backend selector plus native menu bar and system tray
  specifications for Luni (ported from crates/rune/src/platform & menu/tray).
  Dispatches X11/GLX and Wayland cleanly on Linux while reserving clean Win32
  and Cocoa targets without any Lazarus LCL dependencies. }

interface

uses
  SysUtils, Classes,
  luni_runtime, luni_window_x11, luni_window_wayland;

type
  TLuniPlatformBackend = (pbAuto, pbX11, pbWayland, pbWin32, pbCocoa);

  TLuniMenuAction = procedure(State: Pointer);

  TLuniMenuItem = record
    Id: string;
    Title: string;
    Shortcut: string;
    Enabled: Boolean;
    Checked: Boolean;
    Separator: Boolean;
    OnTrigger: TLuniMenuAction;
  end;

  TLuniMenuSpec = record
    Title: string;
    Items: array of TLuniMenuItem;
  end;

  TLuniTraySpec = record
    Tooltip: string;
    IconPath: string;
    Menu: TLuniMenuSpec;
  end;

function MenuNew(const Title: string): TLuniMenuSpec;
procedure MenuAddItem(var M: TLuniMenuSpec; const Id, Title, Shortcut: string;
  OnTrigger: TLuniMenuAction; Enabled: Boolean = True; Checked: Boolean = False);
procedure MenuAddSeparator(var M: TLuniMenuSpec);
function MenuTriggerById(const M: TLuniMenuSpec; const Id: string; State: Pointer): Boolean;
function TrayNew(const Tooltip, IconPath: string; const Menu: TLuniMenuSpec): TLuniTraySpec;

function DetectPlatformBackend: TLuniPlatformBackend;
function PlatformBackendName(B: TLuniPlatformBackend): string;
function RunPlatformWindow(Backend: TLuniPlatformBackend; const Title: string;
  RT: TLuniRuntime; MaxFrames: Integer; out FramesRendered: Integer; out ErrMsg: string): Boolean;

implementation

function MenuNew(const Title: string): TLuniMenuSpec;
begin
  Result.Title := Title;
  SetLength(Result.Items, 0);
end;

procedure MenuAddItem(var M: TLuniMenuSpec; const Id, Title, Shortcut: string;
  OnTrigger: TLuniMenuAction; Enabled: Boolean; Checked: Boolean);
var
  N: Integer;
begin
  N := Length(M.Items);
  SetLength(M.Items, N + 1);
  M.Items[N].Id := Id;
  M.Items[N].Title := Title;
  M.Items[N].Shortcut := Shortcut;
  M.Items[N].Enabled := Enabled;
  M.Items[N].Checked := Checked;
  M.Items[N].Separator := False;
  M.Items[N].OnTrigger := OnTrigger;
end;

procedure MenuAddSeparator(var M: TLuniMenuSpec);
var
  N: Integer;
begin
  N := Length(M.Items);
  SetLength(M.Items, N + 1);
  M.Items[N] := Default(TLuniMenuItem);
  M.Items[N].Separator := True;
end;

function MenuTriggerById(const M: TLuniMenuSpec; const Id: string; State: Pointer): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(M.Items) do
    if (not M.Items[I].Separator) and M.Items[I].Enabled and (M.Items[I].Id = Id) then
    begin
      if Assigned(M.Items[I].OnTrigger) then
        M.Items[I].OnTrigger(State);
      Exit(True);
    end;
  Result := False;
end;

function TrayNew(const Tooltip, IconPath: string; const Menu: TLuniMenuSpec): TLuniTraySpec;
begin
  Result.Tooltip := Tooltip;
  Result.IconPath := IconPath;
  Result.Menu := Menu;
end;

function DetectPlatformBackend: TLuniPlatformBackend;
var
  WlInfo: TWaylandProbeInfo;
begin
  {$IFDEF WINDOWS}
  Exit(pbWin32);
  {$ENDIF}
  {$IFDEF DARWIN}
  Exit(pbCocoa);
  {$ENDIF}
  if GetEnvironmentVariable('DISPLAY') <> '' then
    Exit(pbX11);
  WlInfo := ProbeWaylandHost;
  if WlInfo.CompositorConnected then
    Exit(pbWayland);
  Result := pbX11;
end;

function PlatformBackendName(B: TLuniPlatformBackend): string;
begin
  case B of
    pbAuto:    Result := 'auto';
    pbX11:     Result := 'x11-glx';
    pbWayland: Result := 'wayland-egl';
    pbWin32:   Result := 'win32';
    pbCocoa:   Result := 'cocoa';
  end;
end;

function RunPlatformWindow(Backend: TLuniPlatformBackend; const Title: string;
  RT: TLuniRuntime; MaxFrames: Integer; out FramesRendered: Integer; out ErrMsg: string): Boolean;
var
  Target: TLuniPlatformBackend;
begin
  if Backend = pbAuto then Target := DetectPlatformBackend
  else Target := Backend;

  case Target of
    pbX11:
      Result := RunX11Window(Title, RT, MaxFrames, FramesRendered, ErrMsg);
    pbWayland:
      Result := RunWaylandWindow(Title, RT, MaxFrames, FramesRendered, ErrMsg);
  else
    begin
      FramesRendered := 0;
      ErrMsg := 'Window host not active on current OS target (' + PlatformBackendName(Target) + ')';
      Result := False;
    end;
  end;
end;

end.
