unit luni_gpu_headless;

{$mode objfpc}{$H+}

{ Headless OpenGL 3.3 snap via X11 GLX (pbuffer or unmapped window drawable).
  Same TLuniGlUberRenderer path as the interactive host — not luni_ref CPU. }

interface

uses
  luni_runtime;

function LuniGpuHeadlessSnapAvailable: Boolean;
function LuniGpuHeadlessSnap(RT: TLuniRuntime; const FilePath: string; out ErrMsg: string): Boolean;

implementation

uses
  SysUtils, Math, ctypes,
  x, xlib, gl, glx,
  luni_ref, luni_gpu_gl, luni_core_diagnostic;

function LuniGpuHeadlessSnapAvailable: Boolean;
var
  Dpy: PDisplay;
begin
  Dpy := XOpenDisplay(nil);
  if Dpy = nil then
    Exit(False);
  XCloseDisplay(Dpy);
  Result := True;
end;

procedure FlipRowsRgbA(var Pixels: array of Byte; W, H: Integer);
var
  Y, RowBytes: Integer;
  Tmp: array of Byte;
  SrcOff, DstOff: Integer;
begin
  RowBytes := W * 4;
  if (RowBytes <= 0) or (H < 2) then Exit;
  SetLength(Tmp, RowBytes);
  for Y := 0 to (H div 2) - 1 do
  begin
    SrcOff := Y * RowBytes;
    DstOff := (H - 1 - Y) * RowBytes;
  Move(Pixels[SrcOff], Tmp[0], RowBytes);
  Move(Pixels[DstOff], Pixels[SrcOff], RowBytes);
  Move(Tmp[0], Pixels[DstOff], RowBytes);
  end;
end;

function LuniGpuHeadlessSnap(RT: TLuniRuntime; const FilePath: string; out ErrMsg: string): Boolean;
var
  Dpy: PDisplay;
  Screen: cint;
  FBConfig: PGLXFBConfig;
  FBAttribs: array[0..12] of cint;
  PBAttribs: array[0..4] of cint;
  NCfg: cint;
  PBuf: GLXDrawable;
  Ctx: GLXContext;
  Renderer: TLuniGlUberRenderer;
  PW, PH: Integer;
  Scale: Single;
  FB: TLuniFramebuffer;
  PixSize: Integer;
begin
  Result := False;
  ErrMsg := '';
  if RT = nil then
  begin
    ErrMsg := 'runtime is nil';
    Exit;
  end;

  Dpy := XOpenDisplay(nil);
  if Dpy = nil then
  begin
    ErrMsg := 'XOpenDisplay(nil) failed (set DISPLAY for GPU --snap)';
    EmitDiagnostic(dssGpu, dsError, dcGpuBackendUnavailable, '', ErrMsg,
      DiagnosticCodeAsStr(dcGpuBackendUnavailable));
    Exit;
  end;

  Scale := RT.Env.Scale;
  if Scale <= 0.0 then Scale := 1.0;
  PW := Max(1, Round(RT.ViewportW * Scale));
  PH := Max(1, Round(RT.ViewportH * Scale));
  Screen := DefaultScreen(Dpy);

  FBAttribs[0] := GLX_RENDER_TYPE;
  FBAttribs[1] := GLX_RGBA_BIT;
  FBAttribs[2] := GLX_DRAWABLE_TYPE;
  FBAttribs[3] := GLX_PBUFFER_BIT;
  FBAttribs[4] := GLX_RED_SIZE;
  FBAttribs[5] := 8;
  FBAttribs[6] := GLX_GREEN_SIZE;
  FBAttribs[7] := 8;
  FBAttribs[8] := GLX_BLUE_SIZE;
  FBAttribs[9] := 8;
  FBAttribs[10] := GLX_ALPHA_SIZE;
  FBAttribs[11] := 8;
  FBAttribs[12] := None;
  NCfg := 0;
  FBConfig := glXChooseFBConfig(Dpy, Screen, @FBAttribs[0], NCfg);
  if (FBConfig = nil) or (NCfg <= 0) then
  begin
    ErrMsg := 'glXChooseFBConfig (pbuffer) failed';
    EmitDiagnostic(dssGpu, dsError, dcGpuNoAdapter, '', ErrMsg,
      DiagnosticCodeAsStr(dcGpuNoAdapter));
    XCloseDisplay(Dpy);
    Exit;
  end;

  PBAttribs[0] := GLX_PBUFFER_WIDTH;
  PBAttribs[1] := PW;
  PBAttribs[2] := GLX_PBUFFER_HEIGHT;
  PBAttribs[3] := PH;
  PBAttribs[4] := None;
  PBuf := glXCreatePbuffer(Dpy, FBConfig^, @PBAttribs[0]);
  if PBuf = 0 then
  begin
    ErrMsg := 'glXCreatePbuffer failed';
    XFree(FBConfig);
    XCloseDisplay(Dpy);
    Exit;
  end;

  Ctx := glXCreateNewContext(Dpy, FBConfig^, GLX_RGBA_TYPE, nil, True);
  if Ctx = nil then
  begin
    ErrMsg := 'glXCreateNewContext failed';
    glXDestroyPbuffer(Dpy, PBuf);
    XFree(FBConfig);
    XCloseDisplay(Dpy);
    Exit;
  end;

  if glXMakeContextCurrent(Dpy, PBuf, PBuf, Ctx) <> True then
  begin
    ErrMsg := 'glXMakeContextCurrent failed';
    glXDestroyContext(Dpy, Ctx);
    glXDestroyPbuffer(Dpy, PBuf);
    XFree(FBConfig);
    XCloseDisplay(Dpy);
    Exit;
  end;

  Renderer := TLuniGlUberRenderer.Create;
  try
    if not Renderer.InitGL then
    begin
      ErrMsg := Renderer.LastError;
      Exit;
    end;

    Renderer.RenderFrame(PW, PH, RT.Instances, RT.TextSystem, RT.ImageAtlas, 0.0, 0.0, 0.0, 0.0);

    FB := CreateFramebuffer(PW, PH);
    PixSize := PW * PH * 4;
    if Length(FB.Pixels) < PixSize then
      SetLength(FB.Pixels, PixSize);
    glReadPixels(0, 0, PW, PH, GL_RGBA, GL_UNSIGNED_BYTE, @FB.Pixels[0]);
    FlipRowsRgbA(FB.Pixels, PW, PH);
    Result := SaveFramebufferAuto(FB, FilePath);
    if not Result then
      ErrMsg := 'SaveFramebufferAuto failed';
  finally
    Renderer.Free;
    glXMakeContextCurrent(Dpy, 0, 0, nil);
    glXDestroyContext(Dpy, Ctx);
    glXDestroyPbuffer(Dpy, PBuf);
    XFree(FBConfig);
    XCloseDisplay(Dpy);
  end;
end;

end.