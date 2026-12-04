unit luni_window_x11;

{$mode objfpc}{$H+}

{ Native Linux X11 + GLX window host for Luni (ported from crates/rune/src/window/).
  Drives TLuniRuntime directly with TLuniGlUberRenderer without Lazarus LCL. }

interface

uses
  SysUtils, Classes, Math, ctypes,
  x, xlib, xutil, xatom, keysym, cursorfont, gl, glx,
  luni_tx, luni_el, luni_runtime, luni_gpu_gl, luni_clipboard, luni_platform_dialogs;

function RunX11Window(const Title: string; RT: TLuniRuntime; MaxFrames: Integer;
  out FramesRendered: Integer; out ErrMsg: string): Boolean;

implementation

type
  TLuniXIM = Pointer;
  TLuniXIC = Pointer;

function c_setlocale(Category: cint; Locale: PAnsiChar): PAnsiChar; cdecl; external 'c' name 'setlocale';
function XSetLocaleModifiers(ModifierList: PAnsiChar): PAnsiChar; cdecl; external 'X11';
function XOpenIM(Display: PDisplay; Db: Pointer; ResName, ResClass: PAnsiChar): TLuniXIM; cdecl; external 'X11';
function XCloseIM(Im: TLuniXIM): cint; cdecl; external 'X11';
function XCreateIC(Im: TLuniXIM): TLuniXIC; cdecl; varargs; external 'X11';
procedure XDestroyIC(Ic: TLuniXIC); cdecl; external 'X11';
function XFilterEvent(Event: PXEvent; Win: TWindow): LongBool; cdecl; external 'X11';
function Xutf8LookupString(Ic: TLuniXIC; Event: PXKeyPressedEvent; BufferReturn: PAnsiChar;
  BytesBuffer: cint; KeySymReturn: PKeySym; StatusReturn: PStatus): cint; cdecl; external 'X11';

function TranslateXKey(Xic: TLuniXIC; var KeyEv: TXKeyEvent): TLuniKeyEvent;
var
  Buf: array[0..127] of AnsiChar;
  Len: cint;
  KS: TKeySym;
  St: TStatus;
begin
  Result := Default(TLuniKeyEvent);
  Result.Shift := (KeyEv.state and ShiftMask) <> 0;
  Result.Ctrl := (KeyEv.state and ControlMask) <> 0;
  Result.Alt := (KeyEv.state and Mod1Mask) <> 0;
  KS := 0;
  St := 0;
  if Xic <> nil then
    Len := Xutf8LookupString(Xic, @KeyEv, @Buf[0], SizeOf(Buf) - 1, @KS, @St)
  else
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
    XK_Up: Result.Code := lkUp;
    XK_Down: Result.Code := lkDown;
    XK_Home: Result.Code := lkHome;
    XK_End: Result.Code := lkEnd;
    XK_Prior: Result.Code := lkPageUp;
    XK_Next: Result.Code := lkPageDown;
    XK_space:
      begin
        Result.Code := lkSpace;
        Result.Text := ' ';
      end;
  else
    if Len > 0 then
    begin
      if (Ord(Buf[0]) >= 32) or (Ord(Buf[0]) >= 128) then
      begin
        Result.Code := lkChar;
        Result.Text := string(PAnsiChar(@Buf[0]));
      end
      else if Result.Ctrl and (Ord(Buf[0]) >= 1) and (Ord(Buf[0]) <= 26) then
      begin
        Result.Code := lkChar;
        Result.Text := Chr(Ord('a') + Ord(Buf[0]) - 1);
      end;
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
  WMDelete, XdndAware, XdndEnter, XdndPosition, XdndStatus, XdndDrop, XdndFinished,
  XdndSelection, UriListAtom, DropPropAtom, ActionCopyAtom, ActualType: TAtom;
  XdndSourceWin: TWindow;
  XdndVer, ActualFmt: cint;
  NItems, BytesAfter: culong;
  PropPtr: PAnsiChar;
  DropPayload: string;
  DropFiles: TStringArray;
  ReplyEv: TXEvent;
  Xim: TLuniXIM;
  Xic: TLuniXIC;
  Ev: TXEvent;
  GlAttribs: array[0..10] of cint;
  WinW, WinH: cuint;
  Running: Boolean;
  Renderer: TLuniGlUberRenderer;
  LastCursor, CurCursor: TLuniCursor;
  Cursors: array[TLuniCursor] of TCursor;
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
  SWA.event_mask := ExposureMask or KeyPressMask or KeyReleaseMask or ButtonPressMask or
                    ButtonReleaseMask or PointerMotionMask or StructureNotifyMask;

  Win := XCreateWindow(
    Dpy, RootWin, 0, 0, WinW, WinH, 0,
    VisInfo^.depth, InputOutput, VisInfo^.visual,
    CWColormap or CWEventMask, @SWA
  );
  XStoreName(Dpy, Win, PAnsiChar(AnsiString(Title)));

  Cursors[lcDefault] := XCreateFontCursor(Dpy, XC_left_ptr);
  Cursors[lcPointer] := XCreateFontCursor(Dpy, XC_hand2);
  Cursors[lcText] := XCreateFontCursor(Dpy, XC_xterm);
  Cursors[lcGrab] := XCreateFontCursor(Dpy, XC_hand1);
  Cursors[lcGrabbing] := XCreateFontCursor(Dpy, XC_fleur);
  Cursors[lcResizeEW] := XCreateFontCursor(Dpy, XC_sb_h_double_arrow);
  Cursors[lcResizeNS] := XCreateFontCursor(Dpy, XC_sb_v_double_arrow);
  Cursors[lcNotAllowed] := XCreateFontCursor(Dpy, XC_pirate);
  Cursors[lcPanNorth] := XCreateFontCursor(Dpy, XC_top_side);
  Cursors[lcPanSouth] := XCreateFontCursor(Dpy, XC_bottom_side);
  Cursors[lcPanEast] := XCreateFontCursor(Dpy, XC_right_side);
  Cursors[lcPanWest] := XCreateFontCursor(Dpy, XC_left_side);
  Cursors[lcPanNorthEast] := XCreateFontCursor(Dpy, XC_top_right_corner);
  Cursors[lcPanNorthWest] := XCreateFontCursor(Dpy, XC_top_left_corner);
  Cursors[lcPanSouthEast] := XCreateFontCursor(Dpy, XC_bottom_right_corner);
  Cursors[lcPanSouthWest] := XCreateFontCursor(Dpy, XC_bottom_left_corner);
  Cursors[lcPanMiddle] := XCreateFontCursor(Dpy, XC_fleur);
  Cursors[lcPanMiddleHorizontal] := XCreateFontCursor(Dpy, XC_sb_h_double_arrow);
  Cursors[lcPanMiddleVertical] := XCreateFontCursor(Dpy, XC_sb_v_double_arrow);
  LastCursor := lcDefault;
  XDefineCursor(Dpy, Win, Cursors[lcDefault]);

  WMDelete := XInternAtom(Dpy, 'WM_DELETE_WINDOW', False);
  XSetWMProtocols(Dpy, Win, @WMDelete, 1);

  XdndVer := 5;
  XdndAware := XInternAtom(Dpy, 'XdndAware', False);
  XdndEnter := XInternAtom(Dpy, 'XdndEnter', False);
  XdndPosition := XInternAtom(Dpy, 'XdndPosition', False);
  XdndStatus := XInternAtom(Dpy, 'XdndStatus', False);
  XdndDrop := XInternAtom(Dpy, 'XdndDrop', False);
  XdndFinished := XInternAtom(Dpy, 'XdndFinished', False);
  XdndSelection := XInternAtom(Dpy, 'XdndSelection', False);
  UriListAtom := XInternAtom(Dpy, 'text/uri-list', False);
  DropPropAtom := XInternAtom(Dpy, 'LUNI_XDND_DATA', False);
  ActionCopyAtom := XInternAtom(Dpy, 'XdndActionCopy', False);
  XdndSourceWin := 0;
  XChangeProperty(Dpy, Win, XdndAware, XA_ATOM, 32, PropModeReplace, @XdndVer, 1);

  c_setlocale(0, PAnsiChar(''));
  if XSetLocaleModifiers(PAnsiChar('')) = nil then
    XSetLocaleModifiers(PAnsiChar('@im=none'));
  Xim := XOpenIM(Dpy, nil, nil, nil);
  if Xim = nil then
  begin
    XSetLocaleModifiers(PAnsiChar('@im=none'));
    Xim := XOpenIM(Dpy, nil, nil, nil);
  end;
  Xic := nil;
  if Xim <> nil then
    Xic := XCreateIC(Xim, PAnsiChar('inputStyle'), XIMPreeditNothing or XIMStatusNothing,
      PAnsiChar('clientWindow'), Win, PAnsiChar('focusWindow'), Win, nil);

  ClipboardAttachX11(Dpy, Win);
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
    PtrX := 0.0;
    PtrY := 0.0;
    Running := True;
    while Running do
    begin
      while XPending(Dpy) > 0 do
      begin
        XNextEvent(Dpy, @Ev);
        if XFilterEvent(@Ev, Win) then Continue;
        if ClipboardHandleX11Event(Ev) then Continue;
        case Ev._type of
          ClientMessage:
            begin
              if TAtom(Ev.xclient.data.l[0]) = WMDelete then
                Running := False
              else if Ev.xclient.message_type = XdndEnter then
                XdndSourceWin := TWindow(Ev.xclient.data.l[0])
              else if Ev.xclient.message_type = XdndPosition then
              begin
                XdndSourceWin := TWindow(Ev.xclient.data.l[0]);
                FillChar(ReplyEv, SizeOf(ReplyEv), 0);
                ReplyEv._type := ClientMessage;
                ReplyEv.xclient.display := Dpy;
                ReplyEv.xclient.window := XdndSourceWin;
                ReplyEv.xclient.message_type := XdndStatus;
                ReplyEv.xclient.format := 32;
                ReplyEv.xclient.data.l[0] := clong(Win);
                ReplyEv.xclient.data.l[1] := 1;
                ReplyEv.xclient.data.l[4] := clong(ActionCopyAtom);
                XSendEvent(Dpy, XdndSourceWin, False, NoEventMask, @ReplyEv);
              end
              else if Ev.xclient.message_type = XdndDrop then
              begin
                XdndSourceWin := TWindow(Ev.xclient.data.l[0]);
                XConvertSelection(Dpy, XdndSelection, UriListAtom, DropPropAtom, Win,
                  TTime(Ev.xclient.data.l[2]));
              end;
            end;
          SelectionNotify:
            if (Ev.xselection.selection = XdndSelection) and (Ev.xselection._property <> None) then
            begin
              PropPtr := nil;
              if XGetWindowProperty(Dpy, Win, DropPropAtom, 0, 65536, True, AnyPropertyType,
                   @ActualType, @ActualFmt, @NItems, @BytesAfter, @PropPtr) = Success then
              begin
                if (PropPtr <> nil) and (NItems > 0) then
                begin
                  SetString(DropPayload, PropPtr, NItems);
                  DropFiles := ParseUriListPayload(DropPayload);
                  RT.DispatchFileDrop(DropFiles, PtrX, PtrY);
                end;
                if PropPtr <> nil then XFree(PropPtr);
              end;
              if XdndSourceWin <> 0 then
              begin
                FillChar(ReplyEv, SizeOf(ReplyEv), 0);
                ReplyEv._type := ClientMessage;
                ReplyEv.xclient.display := Dpy;
                ReplyEv.xclient.window := XdndSourceWin;
                ReplyEv.xclient.message_type := XdndFinished;
                ReplyEv.xclient.format := 32;
                ReplyEv.xclient.data.l[0] := clong(Win);
                ReplyEv.xclient.data.l[1] := 1;
                ReplyEv.xclient.data.l[2] := clong(ActionCopyAtom);
                XSendEvent(Dpy, XdndSourceWin, False, NoEventMask, @ReplyEv);
                XdndSourceWin := 0;
              end;
            end;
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
              CurCursor := RT.ActiveCursor;
              if CurCursor <> LastCursor then
              begin
                XDefineCursor(Dpy, Win, Cursors[CurCursor]);
                LastCursor := CurCursor;
              end;
            end;
          ButtonPress:
            begin
              PtrX := Ev.xbutton.x / Scale;
              PtrY := Ev.xbutton.y / Scale;
              case Ev.xbutton.button of
                Button1: RT.PointerDown(PtrX, PtrY, pbPrimary);
                Button2: RT.PointerDown(PtrX, PtrY, pbMiddle);
                Button3: RT.PointerDown(PtrX, PtrY, pbSecondary);
                Button4: RT.PointerWheel(PtrX, PtrY, 0.0, 1.0);
                Button5: RT.PointerWheel(PtrX, PtrY, 0.0, -1.0);
              end;
            end;
          ButtonRelease:
            begin
              PtrX := Ev.xbutton.x / Scale;
              PtrY := Ev.xbutton.y / Scale;
              case Ev.xbutton.button of
                Button1: RT.PointerUp(PtrX, PtrY, pbPrimary);
                Button2: RT.PointerUp(PtrX, PtrY, pbMiddle);
                Button3: RT.PointerUp(PtrX, PtrY, pbSecondary);
              end;
            end;
          KeyPress:
            begin
              LKey := TranslateXKey(Xic, Ev.xkey);
              if not RT.KeyDown(LKey) then
              begin
                if LKey.Code = lkEscape then
                  Running := False;
              end;
            end;
          KeyRelease:
            begin
              LKey := TranslateXKey(Xic, Ev.xkey);
              RT.KeyUp(LKey);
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
    ClipboardDetachX11;
    for CurCursor := Low(TLuniCursor) to High(TLuniCursor) do
      if Cursors[CurCursor] <> 0 then XFreeCursor(Dpy, Cursors[CurCursor]);
    if Xic <> nil then XDestroyIC(Xic);
    if Xim <> nil then XCloseIM(Xim);
    Renderer.Free;
    glXMakeCurrent(Dpy, 0, nil);
    glXDestroyContext(Dpy, GlCtx);
    XDestroyWindow(Dpy, Win);
    XFreeColormap(Dpy, CMap);
    XCloseDisplay(Dpy);
  end;
end;

end.
