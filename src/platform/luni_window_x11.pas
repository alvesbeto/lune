unit luni_window_x11;

{$mode objfpc}{$H+}

{ Native Linux X11 + GLX window host for Luni (ported from crates/rune/src/window/).
  Drives TLuniRuntime directly with TLuniGlUberRenderer without Lazarus LCL. }

interface

uses
  SysUtils, Classes, Math, ctypes,
  x, xlib, xutil, keysym, gl, glx,
  luni_el, luni_runtime, luni_gpu_gl;

function RunX11Window(const Title: string; RT: TLuniRuntime; MaxFrames: Integer;
  out FramesRendered: Integer; out ErrMsg: string): Boolean;

implementation

function TranslateXKey(var KeyEv: TXKeyEvent): TLuniKeyEvent;
var
  Buf: array[0..31] of AnsiChar;
  Len: cint;
  KS: TKeySym;
begin
  Result := Default(TLuniKeyEvent);
  Result.Shift := (KeyEv.state and ShiftMask) <> 0;
  Result.Ctrl := (KeyEv.state and ControlMask) <> 0;
  Result.Alt := (KeyEv.state and Mod1Mask) <> 0;
  KS := 0;
  Len := XLookupString(@KeyEv, @Buf[0], SizeOf(Buf) - 1, @KS, nil);
  if Len < 0 then Len := 0;
  Buf[Len] := #0;
  case KS of
    XK_Escape: Result.Code := lkEscape;
    XK_Return, XK_KP_Enter: Result.Code := lkReturn;
    XK_Tab, XK_ISO_Left_Tab:
      begin
        Result.Code := lkTab;
        if KS = XK_ISO_Left_Tab then Result.Shift := True;
      end;
    XK_BackSpace: Result.Code := lkBackspace;
    XK_Delete: Result.Code := lkDelete;
    XK_Left: Result.Code := lkLeft;
    XK_Right: Result.Code := lkRight;
    XK_Home: Result.Code := lkHome;
    XK_End: Result.Code := lkEnd;
    XK_space:
      begin
        Result.Code := lkSpace;
        Result.Text := ' ';
      end;
  else
    if (Len > 0) and (Ord(Buf[0]) >= 32) then
    begin
      Result.Code := lkChar;
      Result.Text := string(PAnsiChar(@Buf[0]));
    end;
  end;
end;

function RunX11Window(const Title: string; RT: TLuniRuntime; MaxFrames: Integer;
  out FramesRendered: Integer; out ErrMsg: string): Boolean;
var
  Dpy: PDisplay;
  Screen: cint;
  RootWin, Win: TWindow;
  VisInfo: PXVisualInfo;
  CMap: TColormap;
  SWA: TXSetWindowAttributes;
  GlCtx: GLXContext;
  WMDelete: TAtom;
  Ev: TXEvent;
  GlAttribs: array[0..10] of cint;
  WinW, WinH: cuint;
  Running: Boolean;
  Renderer: TLuniGlUberRenderer;
  LastTick, NowTick: QWord;
  Dt: Double;
  Scale, PtrX, PtrY: Single;
  LKey: TLuniKeyEvent;
begin
  Result := False;
  FramesRendered := 0;
  ErrMsg := '';
  if RT = nil then
  begin
    ErrMsg := 'Runtime is nil';
    Exit;
  end;

  Dpy := XOpenDisplay(nil);
  if Dpy = nil then
  begin
    ErrMsg := 'XOpenDisplay(nil) failed (no X11 display available)';
    Exit;
  end;

  Scale := RT.Env.Scale;
  if Scale <= 0.0 then Scale := 1.0;
  WinW := Max(1, Round(RT.ViewportW * Scale));
  WinH := Max(1, Round(RT.ViewportH * Scale));

  GlAttribs[0] := GLX_RGBA;
  GlAttribs[1] := GLX_DOUBLEBUFFER;
  GlAttribs[2] := GLX_RED_SIZE;   GlAttribs[3] := 8;
  GlAttribs[4] := GLX_GREEN_SIZE; GlAttribs[5] := 8;
  GlAttribs[6] := GLX_BLUE_SIZE;  GlAttribs[7] := 8;
  GlAttribs[8] := GLX_ALPHA_SIZE; GlAttribs[9] := 8;
  GlAttribs[10] := None;

  Screen := DefaultScreen(Dpy);
  VisInfo := glXChooseVisual(Dpy, Screen, @GlAttribs[0]);
  if VisInfo = nil then
  begin
    ErrMsg := 'glXChooseVisual failed';
    XCloseDisplay(Dpy);
    Exit;
  end;

  RootWin := RootWindow(Dpy, VisInfo^.screen);
  CMap := XCreateColormap(Dpy, RootWin, VisInfo^.visual, AllocNone);
  SWA := Default(TXSetWindowAttributes);
  SWA.colormap := CMap;
  SWA.event_mask := ExposureMask or KeyPressMask or ButtonPressMask or
                    ButtonReleaseMask or PointerMotionMask or StructureNotifyMask;

  Win := XCreateWindow(
    Dpy, RootWin, 0, 0, WinW, WinH, 0,
    VisInfo^.depth, InputOutput, VisInfo^.visual,
    CWColormap or CWEventMask, @SWA
  );
  XStoreName(Dpy, Win, PAnsiChar(AnsiString(Title)));

  WMDelete := XInternAtom(Dpy, 'WM_DELETE_WINDOW', False);
  XSetWMProtocols(Dpy, Win, @WMDelete, 1);
  XMapWindow(Dpy, Win);

  GlCtx := glXCreateContext(Dpy, VisInfo, nil, True);
  if GlCtx = nil then
  begin
    ErrMsg := 'glXCreateContext failed';
    XDestroyWindow(Dpy, Win);
    XFreeColormap(Dpy, CMap);
    XCloseDisplay(Dpy);
    Exit;
  end;

  glXMakeCurrent(Dpy, Win, GlCtx);

  Renderer := TLuniGlUberRenderer.Create;
  try
    if not Renderer.InitGL then
    begin
      ErrMsg := Renderer.LastError;
      Exit(False);
    end;

    LastTick := GetTickCount64;
    Running := True;
    while Running do
    begin
      while XPending(Dpy) > 0 do
      begin
        XNextEvent(Dpy, @Ev);
        case Ev._type of
          ClientMessage:
            if TAtom(Ev.xclient.data.l[0]) = WMDelete then
              Running := False;
          ConfigureNotify:
            if (Ev.xconfigure.width > 0) and (Ev.xconfigure.height > 0) then
            begin
              WinW := Ev.xconfigure.width;
              WinH := Ev.xconfigure.height;
              RT.SetViewport(WinW / Scale, WinH / Scale);
            end;
          MotionNotify:
            begin
              PtrX := Ev.xmotion.x / Scale;
              PtrY := Ev.xmotion.y / Scale;
              RT.PointerMove(PtrX, PtrY);
            end;
          ButtonPress:
            begin
              PtrX := Ev.xbutton.x / Scale;
              PtrY := Ev.xbutton.y / Scale;
              case Ev.xbutton.button of
                Button1: RT.PointerDown(PtrX, PtrY);
                Button4: RT.PointerWheel(PtrX, PtrY, 0.0, 1.0);
                Button5: RT.PointerWheel(PtrX, PtrY, 0.0, -1.0);
              end;
            end;
          ButtonRelease:
            if Ev.xbutton.button = Button1 then
            begin
              PtrX := Ev.xbutton.x / Scale;
              PtrY := Ev.xbutton.y / Scale;
              RT.PointerUp(PtrX, PtrY);
            end;
          KeyPress:
            begin
              LKey := TranslateXKey(Ev.xkey);
              if LKey.Code = lkEscape then
                Running := False
              else
                RT.KeyDown(LKey);
            end;
        end;
      end;

      NowTick := GetTickCount64;
      Dt := (NowTick - LastTick) / 1000.0;
      LastTick := NowTick;
      if Dt > 0.05 then Dt := 0.05;

      RT.Frame(Dt);
      Renderer.RenderFrame(Integer(WinW), Integer(WinH), RT.Instances,
        RT.TextSystem, RT.ImageAtlas, 0.07, 0.075, 0.08, 1.0);
      glXSwapBuffers(Dpy, Win);
      Inc(FramesRendered);

      if (MaxFrames > 0) and (FramesRendered >= MaxFrames) then
        Running := False
      else if not RT.HasActiveMotion then
        Sleep(16)
      else
        Sleep(4);
    end;

    Result := True;
  finally
    Renderer.Free;
    glXMakeCurrent(Dpy, 0, nil);
    glXDestroyContext(Dpy, GlCtx);
    XDestroyWindow(Dpy, Win);
    XFreeColormap(Dpy, CMap);
    XCloseDisplay(Dpy);
  end;
end;

end.
