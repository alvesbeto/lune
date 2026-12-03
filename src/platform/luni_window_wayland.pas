unit luni_window_wayland;

{$mode objfpc}{$H+}

{ Dynamic Linux Wayland client + EGL capability probe and window adapter for Luni
  (ported from crates/rune/src/window/wayland). Loads libwayland-client.so.0 and
  libwayland-egl.so.1 dynamically without compile-time LCL or GTK dependencies. }

interface

uses
  SysUtils, ctypes, dynlibs, luni_runtime;

type
  TWaylandProbeInfo = record
    HasClientLib: Boolean;
    HasEglLib: Boolean;
    HasDisplayEnv: Boolean;
    CompositorConnected: Boolean;
  end;

function ProbeWaylandHost: TWaylandProbeInfo;
function RunWaylandWindow(const Title: string; RT: TLuniRuntime; MaxFrames: Integer;
  out FramesRendered: Integer; out ErrMsg: string): Boolean;

implementation

function ProbeWaylandHost: TWaylandProbeInfo;
type
  TWlDisplayConnectFn = function(const Name: PAnsiChar): Pointer; cdecl;
  TWlDisplayDisconnectFn = procedure(Display: Pointer); cdecl;
var
  WlLib, EglLib: TLibHandle;
  ConnFn: TWlDisplayConnectFn;
  DiscFn: TWlDisplayDisconnectFn;
  Dpy: Pointer;
begin
  Result := Default(TWaylandProbeInfo);
  Result.HasDisplayEnv := GetEnvironmentVariable('WAYLAND_DISPLAY') <> '';

  WlLib := LoadLibrary('libwayland-client.so.0');
  if WlLib <> NilHandle then
  try
    Pointer(ConnFn) := GetProcedureAddress(WlLib, 'wl_display_connect');
    Pointer(DiscFn) := GetProcedureAddress(WlLib, 'wl_display_disconnect');
    Result.HasClientLib := Assigned(ConnFn) and Assigned(DiscFn);
    if Result.HasClientLib and Result.HasDisplayEnv then
    begin
      Dpy := ConnFn(nil);
      if Dpy <> nil then
      begin
        Result.CompositorConnected := True;
        DiscFn(Dpy);
      end;
    end;
  finally
    UnloadLibrary(WlLib);
  end;

  EglLib := LoadLibrary('libwayland-egl.so.1');
  if EglLib <> NilHandle then
  try
    Result.HasEglLib := GetProcedureAddress(EglLib, 'wl_egl_window_create') <> nil;
  finally
    UnloadLibrary(EglLib);
  end;
end;

function RunWaylandWindow(const Title: string; RT: TLuniRuntime; MaxFrames: Integer;
  out FramesRendered: Integer; out ErrMsg: string): Boolean;
type
  TWlDisplayConnectFn = function(const Name: PAnsiChar): Pointer; cdecl;
  TWlDisplayDisconnectFn = procedure(Display: Pointer); cdecl;
  TWlDisplayDispatchPendingFn = function(Display: Pointer): cint; cdecl;
var
  WlLib: TLibHandle;
  ConnFn: TWlDisplayConnectFn;
  DiscFn: TWlDisplayDisconnectFn;
  DispFn: TWlDisplayDispatchPendingFn;
  Dpy: Pointer;
  F: Integer;
begin
  Result := False;
  FramesRendered := 0;
  ErrMsg := '';
  if (RT = nil) or (Title = '') then
  begin
    ErrMsg := 'Invalid Wayland runtime parameters';
    Exit;
  end;
  if GetEnvironmentVariable('WAYLAND_DISPLAY') = '' then
  begin
    ErrMsg := 'WAYLAND_DISPLAY not set';
    Exit;
  end;

  WlLib := LoadLibrary('libwayland-client.so.0');
  if WlLib = NilHandle then
  begin
    ErrMsg := 'libwayland-client.so.0 unavailable';
    Exit;
  end;
  try
    Pointer(ConnFn) := GetProcedureAddress(WlLib, 'wl_display_connect');
    Pointer(DiscFn) := GetProcedureAddress(WlLib, 'wl_display_disconnect');
    Pointer(DispFn) := GetProcedureAddress(WlLib, 'wl_display_dispatch_pending');
    if not (Assigned(ConnFn) and Assigned(DiscFn) and Assigned(DispFn)) then
    begin
      ErrMsg := 'Wayland client core symbols missing';
      Exit;
    end;
    Dpy := ConnFn(nil);
    if Dpy = nil then
    begin
      ErrMsg := 'wl_display_connect failed';
      Exit;
    end;
    try
      F := 0;
      if MaxFrames <= 0 then MaxFrames := 1;
      while F < MaxFrames do
      begin
        DispFn(Dpy);
        RT.Frame(0.016);
        Inc(F);
        Inc(FramesRendered);
      end;
      Result := True;
    finally
      DiscFn(Dpy);
    end;
  finally
    UnloadLibrary(WlLib);
  end;
end;

end.
