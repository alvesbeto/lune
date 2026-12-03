unit luni_el;

{$mode objfpc}{$H+}

{ Declarative element tree builder (TEl) ported from crates/rune/src/el/.
  Supports Box, Text, Image/Pixels, analytic Shadows, Gradients, HoverFill,
  Motion springs, Press and Key events. Zero Lazarus LCL dependencies. }

interface

uses
  SysUtils, Classes,
  luni_core_color, luni_core_tok, luni_motion_spring, luni_taffy,
  luni_image_place, luni_image, luni_tx;

type
  TLuniKeyCode = (
    lkUnknown,
    lkEscape,
    lkReturn,
    lkTab,
    lkBackspace,
    lkDelete,
    lkLeft,
    lkRight,
    lkHome,
    lkEnd,
    lkSpace,
    lkChar
  );

  TLuniKeyEvent = record
    Code: TLuniKeyCode;
    Text: string;
    Shift: Boolean;
    Ctrl: Boolean;
    Alt: Boolean;
  end;

  TLuniPressProc = procedure(State: Pointer);
  TLuniPressMethod = procedure(State: Pointer) of object;
  TLuniPressTxProc = procedure(State: Pointer; var Tx: TLuniTx);
  TLuniPressTxMethod = procedure(State: Pointer; var Tx: TLuniTx) of object;
  TLuniKeyProc = procedure(State: Pointer; const Ev: TLuniKeyEvent);
  TLuniKeyTxProc = function(State: Pointer; const Ev: TLuniKeyEvent; var Tx: TLuniTx): Boolean;
  TLuniKeyTxMethod = function(State: Pointer; const Ev: TLuniKeyEvent; var Tx: TLuniTx): Boolean of object;
  TLuniDragProc = procedure(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
  TLuniDragMethod = procedure(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx) of object;
  TLuniFocusChangeProc = procedure(State: Pointer; Focused: Boolean; var Tx: TLuniTx);
  TLuniFocusChangeMethod = procedure(State: Pointer; Focused: Boolean; var Tx: TLuniTx) of object;

  TElKind = (ekBox, ekText, ekImage);

  TEl = class
  private
    FKind: TElKind;
    FKey: string;
    FRole: string;
    FLabel: string;
    FText: string;
    FWrapText: Boolean;
    FMaxWidth: Single;
    FChecked: Boolean;
    FHasChecked: Boolean;
    FFocusable: Boolean;
    FStyle: TCompactStyle;
    FFill: TColorLuni;
    FHasFill: Boolean;
    FHoverFill: TColorLuni;
    FHasHoverFill: Boolean;
    FGradTop: TColorLuni;
    FGradBottom: TColorLuni;
    FHasGradient: Boolean;
    FBorderColor: TColorLuni;
    FBorderWidth: Single;
    FRadius: Single;
    FOpacity: Single;
    FHasShadow: Boolean;
    FShadowOffsetY: Single;
    FShadowSigma: Single;
    FShadowColor: TColorLuni;
    FClipContent: Boolean;
    FScrollY: Boolean;
    FTextColor: TColorLuni;
    FTextStyle: TLuniTextStyle;
    FPixels: TLuniPixels;
    FImageFit: TSurfaceFit;
    FImageFilter: TImageFilter;
    FHasMotion: Boolean;
    FMotion: TSpring;
    FOnPressProc: TLuniPressProc;
    FOnPressMethod: TLuniPressMethod;
    FOnPressTxProc: TLuniPressTxProc;
    FOnPressTxMethod: TLuniPressTxMethod;
    FOnKeyProc: TLuniKeyProc;
    FOnKeyTxProc: TLuniKeyTxProc;
    FOnKeyTxMethod: TLuniKeyTxMethod;
    FOnDragProc: TLuniDragProc;
    FOnDragMethod: TLuniDragMethod;
    FOnFocusChangeProc: TLuniFocusChangeProc;
    FOnFocusChangeMethod: TLuniFocusChangeMethod;
    FChildren: TFPList;
  public
    constructor Create(AKind: TElKind);
    destructor Destroy; override;

    function Key(const AKey: string): TEl;
    function Role(const ARole: string): TEl;
    function Lbl(const ALabel: string): TEl;
    function Checked(AVal: Boolean): TEl;
    function Focusable(AVal: Boolean): TEl;

    function Size(W, H: Single): TEl;
    function MaxW(W: Single): TEl;
    function Wrap(Enable: Boolean = True): TEl;
    function WFull: TEl;
    function HFull: TEl;
    function FlexRow: TEl;
    function FlexCol: TEl;
    function Center: TEl;
    function JustifyBetween: TEl;
    function Gap(V: Single): TEl;
    function Padding(V: Single): TEl;
    function Grow(V: Single = 1.0): TEl;
    function Absolute(X, Y: Single): TEl;

    function Radius(R: Single): TEl;
    function Opacity(A: Single): TEl;
    function ClipContent(Enable: Boolean = True): TEl;
    function ScrollY(Enable: Boolean = True): TEl;
    function Fill(const C: TColorLuni): TEl;
    function HoverFill(const C: TColorLuni): TEl;
    function Gradient(const TopC, BottomC: TColorLuni): TEl;
    function Shadow(OffsetY, Sigma: Single; const C: TColorLuni): TEl;
    function Border(W: Single; const C: TColorLuni): TEl;
    function Color(const C: TColorLuni): TEl;
    function Font(const S: TLuniTextStyle): TEl;
    function Fit(AFit: TSurfaceFit): TEl;
    function Filter(AFilter: TImageFilter): TEl;
    function Motion(const S: TSpring): TEl;

    function OnPress(Handler: TLuniPressProc): TEl; overload;
    function OnPress(Handler: TLuniPressMethod): TEl; overload;
    function OnPressTx(Handler: TLuniPressTxProc): TEl; overload;
    function OnPressTx(Handler: TLuniPressTxMethod): TEl; overload;
    function OnKey(Handler: TLuniKeyProc): TEl;
    function OnKeyTx(Handler: TLuniKeyTxProc): TEl; overload;
    function OnKeyTx(Handler: TLuniKeyTxMethod): TEl; overload;
    function OnDrag(Handler: TLuniDragProc): TEl; overload;
    function OnDrag(Handler: TLuniDragMethod): TEl; overload;
    function OnFocusChange(Handler: TLuniFocusChangeProc): TEl; overload;
    function OnFocusChange(Handler: TLuniFocusChangeMethod): TEl; overload;
    function Child(C: TEl): TEl;

    property Kind: TElKind read FKind;
    property KeyStr: string read FKey;
    property RoleStr: string read FRole;
    property LabelStr: string read FLabel;
    property TextStr: string read FText;
    property WrapText: Boolean read FWrapText;
    property MaxTextWidth: Single read FMaxWidth;
    property IsChecked: Boolean read FChecked;
    property HasChecked: Boolean read FHasChecked;
    property IsFocusable: Boolean read FFocusable;
    property Style: TCompactStyle read FStyle;
    property FillColor: TColorLuni read FFill;
    property HasFill: Boolean read FHasFill;
    property HoverFillColor: TColorLuni read FHoverFill;
    property HasHoverFill: Boolean read FHasHoverFill;
    property GradTop: TColorLuni read FGradTop;
    property GradBottom: TColorLuni read FGradBottom;
    property HasGradient: Boolean read FHasGradient;
    property BorderColor: TColorLuni read FBorderColor;
    property BorderWidth: Single read FBorderWidth;
    property CornerRadius: Single read FRadius;
    property OpacityVal: Single read FOpacity;
    property HasShadow: Boolean read FHasShadow;
    property ShadowOffsetY: Single read FShadowOffsetY;
    property ShadowSigma: Single read FShadowSigma;
    property ShadowColor: TColorLuni read FShadowColor;
    property IsClipped: Boolean read FClipContent;
    property IsScrollY: Boolean read FScrollY;
    property TextColor: TColorLuni read FTextColor;
    property TextStyle: TLuniTextStyle read FTextStyle;
    property Pixels: TLuniPixels read FPixels;
    property ImageFit: TSurfaceFit read FImageFit;
    property ImageFilter: TImageFilter read FImageFilter;
    property HasMotion: Boolean read FHasMotion;
    property MotionSpring: TSpring read FMotion;
    property OnPressProc: TLuniPressProc read FOnPressProc;
    property OnPressMethod: TLuniPressMethod read FOnPressMethod;
    property OnPressTxProc: TLuniPressTxProc read FOnPressTxProc;
    property OnPressTxMethod: TLuniPressTxMethod read FOnPressTxMethod;
    property OnKeyProc: TLuniKeyProc read FOnKeyProc;
    property OnKeyTxProc: TLuniKeyTxProc read FOnKeyTxProc;
    property OnKeyTxMethod: TLuniKeyTxMethod read FOnKeyTxMethod;
    property OnDragProc: TLuniDragProc read FOnDragProc;
    property OnDragMethod: TLuniDragMethod read FOnDragMethod;
    property OnFocusChangeProc: TLuniFocusChangeProc read FOnFocusChangeProc;
    property OnFocusChangeMethod: TLuniFocusChangeMethod read FOnFocusChangeMethod;
    function ChildCount: Integer;
    function ChildAt(Idx: Integer): TEl;
  end;

function LuniEl: TEl;
function LuniCol: TEl;
function LuniRow: TEl;
function LuniText(const S: string): TEl;
function LuniPixels(const Pix: TLuniPixels): TEl;

implementation

function LuniEl: TEl; begin Result := TEl.Create(ekBox); end;
function LuniCol: TEl; begin Result := TEl.Create(ekBox).FlexCol; end;
function LuniRow: TEl; begin Result := TEl.Create(ekBox).FlexRow; end;

function LuniText(const S: string): TEl;
begin
  Result := TEl.Create(ekText);
  Result.FText := S;
end;

function LuniPixels(const Pix: TLuniPixels): TEl;
begin
  Result := TEl.Create(ekImage);
  Result.FPixels := Pix;
  if (Pix.Width > 0) and (Pix.Height > 0) then
    Result.Size(Pix.Width, Pix.Height);
end;

constructor TEl.Create(AKind: TElKind);
begin
  inherited Create;
  FKind := AKind;
  FStyle := DefaultCompactStyle;
  FFill := COLOR_TRANSPARENT;
  FHoverFill := COLOR_TRANSPARENT;
  FGradTop := COLOR_TRANSPARENT;
  FGradBottom := COLOR_TRANSPARENT;
  FBorderColor := COLOR_TRANSPARENT;
  FShadowColor := COLOR_TRANSPARENT;
  FTextColor := COLOR_WHITE;
  FTextStyle := TypeBody;
  FOpacity := 1.0;
  FMaxWidth := -1.0;
  FImageFit := sfFit;
  FImageFilter := ifLinear;
  FChildren := TFPList.Create;
end;

destructor TEl.Destroy;
var
  I: Integer;
begin
  for I := 0 to FChildren.Count - 1 do
    TEl(FChildren[I]).Free;
  FChildren.Free;
  inherited Destroy;
end;

function TEl.Key(const AKey: string): TEl; begin FKey := AKey; Result := Self; end;
function TEl.Role(const ARole: string): TEl; begin FRole := ARole; Result := Self; end;
function TEl.Lbl(const ALabel: string): TEl; begin FLabel := ALabel; Result := Self; end;
function TEl.Checked(AVal: Boolean): TEl; begin FHasChecked := True; FChecked := AVal; Result := Self; end;
function TEl.Focusable(AVal: Boolean): TEl; begin FFocusable := AVal; Result := Self; end;

function TEl.Size(W, H: Single): TEl;
begin
  FStyle.Width := DimPoints(W);
  FStyle.Height := DimPoints(H);
  Result := Self;
end;

function TEl.MaxW(W: Single): TEl;
begin
  FMaxWidth := W;
  FStyle.MaxWidth := DimPoints(W);
  Result := Self;
end;

function TEl.Wrap(Enable: Boolean): TEl; begin FWrapText := Enable; Result := Self; end;
function TEl.WFull: TEl; begin FStyle.Width := DimPercent(1.0); Result := Self; end;
function TEl.HFull: TEl; begin FStyle.Height := DimPercent(1.0); Result := Self; end;
function TEl.FlexRow: TEl; begin FStyle.FlexDirection := fdRow; Result := Self; end;
function TEl.FlexCol: TEl; begin FStyle.FlexDirection := fdColumn; Result := Self; end;
function TEl.Center: TEl; begin FStyle.JustifyContent := jmCenter; FStyle.AlignItems := amCenter; Result := Self; end;
function TEl.JustifyBetween: TEl; begin FStyle.JustifyContent := jmSpaceBetween; FStyle.AlignItems := amCenter; Result := Self; end;
function TEl.Gap(V: Single): TEl; begin FStyle.GapRow := V; FStyle.GapCol := V; Result := Self; end;
function TEl.Padding(V: Single): TEl; begin FStyle.Padding := EdgesAll(V); Result := Self; end;
function TEl.Grow(V: Single): TEl; begin FStyle.FlexGrow := V; Result := Self; end;

function TEl.Absolute(X, Y: Single): TEl;
begin
  FStyle.Position := pmAbsolute;
  FStyle.Inset.Left := X;
  FStyle.Inset.Top := Y;
  FStyle.HasInsetLeft := True;
  FStyle.HasInsetTop := True;
  Result := Self;
end;

function TEl.Radius(R: Single): TEl; begin FRadius := R; Result := Self; end;
function TEl.Opacity(A: Single): TEl; begin FOpacity := A; Result := Self; end;
function TEl.ClipContent(Enable: Boolean): TEl; begin FClipContent := Enable; Result := Self; end;
function TEl.ScrollY(Enable: Boolean): TEl;
begin
  FScrollY := Enable;
  if Enable then FClipContent := True;
  Result := Self;
end;
function TEl.Fill(const C: TColorLuni): TEl; begin FHasFill := True; FFill := C; Result := Self; end;
function TEl.HoverFill(const C: TColorLuni): TEl; begin FHasHoverFill := True; FHoverFill := C; Result := Self; end;

function TEl.Gradient(const TopC, BottomC: TColorLuni): TEl;
begin
  FHasGradient := True;
  FGradTop := TopC;
  FGradBottom := BottomC;
  FHasFill := True;
  FFill := TopC;
  Result := Self;
end;

function TEl.Shadow(OffsetY, Sigma: Single; const C: TColorLuni): TEl;
begin
  FHasShadow := True;
  FShadowOffsetY := OffsetY;
  FShadowSigma := Sigma;
  FShadowColor := C;
  Result := Self;
end;

function TEl.Border(W: Single; const C: TColorLuni): TEl; begin FBorderWidth := W; FBorderColor := C; Result := Self; end;
function TEl.Color(const C: TColorLuni): TEl; begin FTextColor := C; Result := Self; end;
function TEl.Font(const S: TLuniTextStyle): TEl; begin FTextStyle := S; Result := Self; end;
function TEl.Fit(AFit: TSurfaceFit): TEl; begin FImageFit := AFit; Result := Self; end;
function TEl.Filter(AFilter: TImageFilter): TEl; begin FImageFilter := AFilter; Result := Self; end;
function TEl.Motion(const S: TSpring): TEl; begin FHasMotion := True; FMotion := S; Result := Self; end;
function TEl.OnPress(Handler: TLuniPressProc): TEl; begin FOnPressProc := Handler; Result := Self; end;
function TEl.OnPress(Handler: TLuniPressMethod): TEl; begin FOnPressMethod := Handler; Result := Self; end;
function TEl.OnPressTx(Handler: TLuniPressTxProc): TEl; begin FOnPressTxProc := Handler; Result := Self; end;
function TEl.OnPressTx(Handler: TLuniPressTxMethod): TEl; begin FOnPressTxMethod := Handler; Result := Self; end;
function TEl.OnKey(Handler: TLuniKeyProc): TEl; begin FOnKeyProc := Handler; Result := Self; end;
function TEl.OnKeyTx(Handler: TLuniKeyTxProc): TEl; begin FOnKeyTxProc := Handler; Result := Self; end;
function TEl.OnKeyTx(Handler: TLuniKeyTxMethod): TEl; begin FOnKeyTxMethod := Handler; Result := Self; end;
function TEl.OnDrag(Handler: TLuniDragProc): TEl; begin FOnDragProc := Handler; Result := Self; end;
function TEl.OnDrag(Handler: TLuniDragMethod): TEl; begin FOnDragMethod := Handler; Result := Self; end;
function TEl.OnFocusChange(Handler: TLuniFocusChangeProc): TEl;
begin FOnFocusChangeProc := Handler; Result := Self; end;
function TEl.OnFocusChange(Handler: TLuniFocusChangeMethod): TEl;
begin FOnFocusChangeMethod := Handler; Result := Self; end;

function TEl.Child(C: TEl): TEl;
begin
  if C <> nil then FChildren.Add(C);
  Result := Self;
end;

function TEl.ChildCount: Integer; begin Result := FChildren.Count; end;
function TEl.ChildAt(Idx: Integer): TEl; begin Result := TEl(FChildren[Idx]); end;

end.
