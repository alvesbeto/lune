unit luni_clipboard;

{$mode objfpc}{$H+}

{ Clipboard subsystem ported from crates/rune/src/clipboard.rs (memory.rs + x11.rs).
  Provides deterministic in-memory clipboard for headless runs and unit tests,
  plus native X11 CLIPBOARD / PRIMARY selection ownership & UTF8_STRING transfer
  without Lazarus LCL dependencies. }

interface

uses
  SysUtils, ctypes, x, xlib, xatom;

procedure ClipboardSetUseMemory(UseMemOnly: Boolean);
procedure ClipboardClearMemory;
procedure ClipboardWriteText(const S: string);
function ClipboardReadText: string;
procedure ClipboardWritePrimary(const S: string);
function ClipboardReadPrimary: string;
function ClipboardRevision: QWord;

procedure ClipboardAttachX11(Dpy: PDisplay; Win: TWindow);
procedure ClipboardDetachX11;
function ClipboardHandleX11Event(const Ev: TXEvent): Boolean;

implementation

var
  GUseMemoryOnly: Boolean = False;
  GMemText: string = '';
  GMemPrimary: string = '';
  GRevision: QWord = 0;

  GX11Dpy: PDisplay = nil;
  GX11Win: TWindow = 0;
  GAtomClipboard: TAtom = 0;
  GAtomPrimary: TAtom = 0;
  GAtomUtf8: TAtom = 0;
  GAtomTargets: TAtom = 0;
  GAtomProp: TAtom = 0;
  GX11OwnedText: string = '';
  GX11OwnedPrimary: string = '';

procedure EnsureX11Atoms;
begin
  if GX11Dpy = nil then Exit;
  if GAtomClipboard = 0 then GAtomClipboard := XInternAtom(GX11Dpy, 'CLIPBOARD', False);
  if GAtomPrimary = 0 then GAtomPrimary := XInternAtom(GX11Dpy, 'PRIMARY', False);
  if GAtomUtf8 = 0 then GAtomUtf8 := XInternAtom(GX11Dpy, 'UTF8_STRING', False);
  if GAtomTargets = 0 then GAtomTargets := XInternAtom(GX11Dpy, 'TARGETS', False);
  if GAtomProp = 0 then GAtomProp := XInternAtom(GX11Dpy, 'LUNI_CLIP', False);
end;

procedure ClipboardSetUseMemory(UseMemOnly: Boolean);
begin
  GUseMemoryOnly := UseMemOnly;
end;

procedure ClipboardClearMemory;
begin
  GMemText := '';
  GMemPrimary := '';
  Inc(GRevision);
end;

function ClipboardRevision: QWord;
begin
  Result := GRevision;
end;

procedure ClipboardAttachX11(Dpy: PDisplay; Win: TWindow);
begin
  GX11Dpy := Dpy;
  GX11Win := Win;
  GAtomClipboard := 0;
  GAtomPrimary := 0;
  GAtomUtf8 := 0;
  GAtomTargets := 0;
  GAtomProp := 0;
  EnsureX11Atoms;
end;

procedure ClipboardDetachX11;
begin
  GX11Dpy := nil;
  GX11Win := 0;
end;

procedure ClipboardWriteText(const S: string);
begin
  GMemText := S;
  Inc(GRevision);
  if (not GUseMemoryOnly) and (GX11Dpy <> nil) and (GX11Win <> 0) then
  begin
    EnsureX11Atoms;
    GX11OwnedText := S;
    XSetSelectionOwner(GX11Dpy, GAtomClipboard, GX11Win, CurrentTime);
    XFlush(GX11Dpy);
  end;
end;

procedure ClipboardWritePrimary(const S: string);
begin
  GMemPrimary := S;
  Inc(GRevision);
  if (not GUseMemoryOnly) and (GX11Dpy <> nil) and (GX11Win <> 0) then
  begin
    EnsureX11Atoms;
    GX11OwnedPrimary := S;
    XSetSelectionOwner(GX11Dpy, GAtomPrimary, GX11Win, CurrentTime);
    XFlush(GX11Dpy);
  end;
end;

function ReadX11Selection(SelAtom: TAtom): string;
var
  Ev: TXEvent;
  ActualType: TAtom;
  ActualFmt: cint;
  NItems, BytesAfter: culong;
  PropPtr: PByte;
  Tries: Integer;
begin
  Result := '';
  if (GX11Dpy = nil) or (GX11Win = 0) then Exit;
  EnsureX11Atoms;
  if XGetSelectionOwner(GX11Dpy, SelAtom) = GX11Win then
  begin
    if SelAtom = GAtomPrimary then Exit(GX11OwnedPrimary)
    else Exit(GX11OwnedText);
  end;
  if XGetSelectionOwner(GX11Dpy, SelAtom) = None then Exit('');

  XConvertSelection(GX11Dpy, SelAtom, GAtomUtf8, GAtomProp, GX11Win, CurrentTime);
  XFlush(GX11Dpy);
  for Tries := 0 to 25 do
  begin
    if XCheckTypedWindowEvent(GX11Dpy, GX11Win, SelectionNotify, @Ev) then
    begin
      if Ev.xselection._property <> None then
      begin
        PropPtr := nil;
        if XGetWindowProperty(GX11Dpy, GX11Win, GAtomProp, 0, $100000, True,
             AnyPropertyType, @ActualType, @ActualFmt, @NItems, @BytesAfter, @PropPtr) = 0 then
        begin
          if (PropPtr <> nil) and (NItems > 0) then
            SetString(Result, PAnsiChar(PropPtr), NItems);
          if PropPtr <> nil then
            XFree(PropPtr);
        end;
      end;
      Exit;
    end;
    Sleep(2);
  end;
end;

function ClipboardReadText: string;
begin
  if (not GUseMemoryOnly) and (GX11Dpy <> nil) and (GX11Win <> 0) then
  begin
    Result := ReadX11Selection(GAtomClipboard);
    if Result <> '' then Exit;
  end;
  Result := GMemText;
end;

function ClipboardReadPrimary: string;
begin
  if (not GUseMemoryOnly) and (GX11Dpy <> nil) and (GX11Win <> 0) then
  begin
    Result := ReadX11Selection(GAtomPrimary);
    if Result <> '' then Exit;
  end;
  Result := GMemPrimary;
end;

function ClipboardHandleX11Event(const Ev: TXEvent): Boolean;
var
  Reply: TXEvent;
  Req: PXSelectionRequestEvent;
  Payload: string;
  Atoms: array[0..2] of TAtom;
begin
  Result := False;
  if (GX11Dpy = nil) or (Ev._type <> SelectionRequest) then Exit;
  EnsureX11Atoms;
  Req := @Ev.xselectionrequest;
  Reply := Default(TXEvent);
  Reply.xselection._type := SelectionNotify;
  Reply.xselection.display := Req^.display;
  Reply.xselection.requestor := Req^.requestor;
  Reply.xselection.selection := Req^.selection;
  Reply.xselection.target := Req^.target;
  Reply.xselection.time := Req^.time;
  Reply.xselection._property := None;

  if Req^.selection = GAtomPrimary then Payload := GX11OwnedPrimary
  else Payload := GX11OwnedText;

  if (Req^.target = GAtomTargets) and (Req^._property <> None) then
  begin
    Atoms[0] := GAtomTargets;
    Atoms[1] := GAtomUtf8;
    Atoms[2] := XA_STRING;
    XChangeProperty(Req^.display, Req^.requestor, Req^._property, XA_ATOM, 32,
      PropModeReplace, @Atoms[0], 3);
    Reply.xselection._property := Req^._property;
  end
  else if ((Req^.target = GAtomUtf8) or (Req^.target = XA_STRING)) and (Req^._property <> None) then
  begin
    if Length(Payload) > 0 then
      XChangeProperty(Req^.display, Req^.requestor, Req^._property, Req^.target, 8,
        PropModeReplace, PByte(@Payload[1]), Length(Payload))
    else
      XChangeProperty(Req^.display, Req^.requestor, Req^._property, Req^.target, 8,
        PropModeReplace, nil, 0);
    Reply.xselection._property := Req^._property;
  end;

  XSendEvent(Req^.display, Req^.requestor, False, 0, @Reply);
  XFlush(Req^.display);
  Result := True;
end;

end.
