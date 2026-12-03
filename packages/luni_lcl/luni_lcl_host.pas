unit luni_lcl_host;

{$mode objfpc}{$H+}

{ Optional Lazarus LCL host control bridging TLuniRuntime into an existing LCL TForm
  via FPImage / TBitmap rasterization or spawning a native Luni X11/GLX window.
  Kept outside src/ so Luni's core engine remains 100% zero-LCL. }

interface

uses
  Classes, SysUtils, Controls, Graphics, ExtCtrls, IntfGraphics, GraphType,
  LCLType, luni, luni_ref, luni_window_x11;

type
  TLuniLCLSurface = class(TPanel)
  private
    FRT: TLuniRuntime;
    FTimer: TTimer;
    FLastTick: QWord;
    FBackBmp: TBitmap;
    procedure OnTick(Sender: TObject);
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure AttachRuntime(ARuntime: TLuniRuntime);
    property Runtime: TLuniRuntime read FRT;
  end;

function LaunchNativeLuniWindow(const Title: string; RT: TLuniRuntime; out ErrMsg: string): Boolean;

implementation

function LaunchNativeLuniWindow(const Title: string; RT: TLuniRuntime; out ErrMsg: string): Boolean;
var
  Frames: Integer;
begin
  Result := RunX11Window(Title, RT, 0, Frames, ErrMsg);
end;

constructor TLuniLCLSurface.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  TabStop := True;
  BevelOuter := bvNone;
  FBackBmp := TBitmap.Create;
  FLastTick := GetTickCount64;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 16;
  FTimer.OnTimer := @OnTick;
  FTimer.Enabled := True;
end;

destructor TLuniLCLSurface.Destroy;
begin
  FTimer.Enabled := False;
  FBackBmp.Free;
  inherited Destroy;
end;

procedure TLuniLCLSurface.AttachRuntime(ARuntime: TLuniRuntime);
begin
  FRT := ARuntime;
  if FRT <> nil then
    FRT.SetViewport(Width / FRT.Env.Scale, Height / FRT.Env.Scale);
  Invalidate;
end;

procedure TLuniLCLSurface.OnTick(Sender: TObject);
var
  NowTick: QWord;
  Dt: Double;
begin
  if FRT = nil then Exit;
  NowTick := GetTickCount64;
  Dt := (NowTick - FLastTick) / 1000.0;
  FLastTick := NowTick;
  if Dt > 0.05 then Dt := 0.05;
  FRT.Frame(Dt);
  Invalidate;
end;

procedure TLuniLCLSurface.Resize;
begin
  inherited Resize;
  if FRT <> nil then
    FRT.SetViewport(Width / FRT.Env.Scale, Height / FRT.Env.Scale);
end;

procedure TLuniLCLSurface.Paint;
var
  FB: TLuniFramebuffer;
  IntfImg: TLazIntfImage;
  RawImg: TRawImage;
  X, Y, Src: Integer;
  C: TFPColor;
begin
  if (FRT = nil) or (Width <= 0) or (Height <= 0) then Exit;
  FB := CreateFramebuffer(Width, Height);
  RasterizeInstancesWithAtlases(FB, FRT.Instances, FRT.TextSystem, FRT.ImageAtlas);
  RawImg.Init;
  RawImg.Description.Init_BPP32_B8G8R8A8_BIO_TTB(Width, Height);
  RawImg.CreateData(False);
  IntfImg := TLazIntfImage.Create(0, 0);
  try
    IntfImg.SetRawImage(RawImg);
    for Y := 0 to Height - 1 do
      for X := 0 to Width - 1 do
      begin
        Src := (Y * Width + X) * 4;
        C.Red := FB.Pixels[Src] shl 8;
        C.Green := FB.Pixels[Src + 1] shl 8;
        C.Blue := FB.Pixels[Src + 2] shl 8;
        C.Alpha := FB.Pixels[Src + 3] shl 8;
        IntfImg.Colors[X, Y] := C;
      end;
    FBackBmp.LoadFromIntfImage(IntfImg);
    Canvas.Draw(0, 0, FBackBmp);
  finally
    IntfImg.Free;
  end;
end;

procedure TLuniLCLSurface.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Btn: TLuniPointerButton;
begin
  inherited MouseDown(Button, Shift, X, Y);
  SetFocus;
  if FRT = nil then Exit;
  case Button of
    mbRight: Btn := pbSecondary;
    mbMiddle: Btn := pbMiddle;
  else
    Btn := pbPrimary;
  end;
  FRT.PointerDown(X / FRT.Env.Scale, Y / FRT.Env.Scale, Btn);
end;

procedure TLuniLCLSurface.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  if FRT <> nil then
    FRT.PointerMove(X / FRT.Env.Scale, Y / FRT.Env.Scale);
end;

procedure TLuniLCLSurface.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Btn: TLuniPointerButton;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if FRT = nil then Exit;
  case Button of
    mbRight: Btn := pbSecondary;
    mbMiddle: Btn := pbMiddle;
  else
    Btn := pbPrimary;
  end;
  FRT.PointerUp(X / FRT.Env.Scale, Y / FRT.Env.Scale, Btn);
end;

procedure TLuniLCLSurface.KeyDown(var Key: Word; Shift: TShiftState);
var
  Ev: TLuniKeyEvent;
begin
  inherited KeyDown(Key, Shift);
  if FRT = nil then Exit;
  Ev := Default(TLuniKeyEvent);
  Ev.Shift := ssShift in Shift;
  Ev.Ctrl := ssCtrl in Shift;
  Ev.Alt := ssAlt in Shift;
  case Key of
    VK_ESCAPE: Ev.Code := lkEscape;
    VK_RETURN: Ev.Code := lkReturn;
    VK_TAB: Ev.Code := lkTab;
    VK_BACK: Ev.Code := lkBackspace;
    VK_DELETE: Ev.Code := lkDelete;
    VK_LEFT: Ev.Code := lkLeft;
    VK_RIGHT: Ev.Code := lkRight;
    VK_HOME: Ev.Code := lkHome;
    VK_END: Ev.Code := lkEnd;
    VK_SPACE: begin Ev.Code := lkSpace; Ev.Text := ' '; end;
  end;
  if Ev.Code <> lkUnknown then
    FRT.KeyDown(Ev);
end;

end.
