unit luni_el;

{$mode objfpc}{$H+}

{ Declarative element tree builder (TEl) ported from crates/rune/src/el/.
  Supports Box, Text, Image/Pixels, analytic Shadows, Gradients, HoverFill,
  Motion springs, Press and Key events. Zero Lazarus LCL dependencies. }

interface

uses
  SysUtils, Classes, Math,
  luni_core_color, luni_core_blend_mode, luni_core_color_matrix, luni_core_tok,
  luni_core_shape, luni_core_live,
  luni_virtual_window,
  luni_motion_spring, luni_taffy, luni_image_place, luni_image, luni_tx, luni_edit,
  luni_edge_drag;

type
  TLuniKeyCode = luni_tx.TLuniKeyCode;
  TLuniKeyEvent = luni_tx.TLuniKeyEvent;

  TLuniCursor = (
    lcDefault,
    lcPointer,
    lcText,
    lcGrab,
    lcGrabbing,
    lcResizeEW,
    lcResizeNS,
    lcNotAllowed,
    lcPanNorth,
    lcPanSouth,
    lcPanEast,
    lcPanWest,
    lcPanNorthEast,
    lcPanNorthWest,
    lcPanSouthEast,
    lcPanSouthWest,
    lcPanMiddle,
    lcPanMiddleHorizontal,
    lcPanMiddleVertical
  );

  TLuniPressProc = procedure(State: Pointer);
  TLuniPressMethod = procedure(State: Pointer) of object;
  TLuniPressTxProc = procedure(State: Pointer; var Tx: TLuniTx);
  TLuniPressTxMethod = procedure(State: Pointer; var Tx: TLuniTx) of object;
  TLuniKeyProc = procedure(State: Pointer; const Ev: TLuniKeyEvent);
  TLuniKeyTxProc = function(State: Pointer; const Ev: TLuniKeyEvent; var Tx: TLuniTx): Boolean;
  TLuniKeyTxMethod = function(State: Pointer; const Ev: TLuniKeyEvent; var Tx: TLuniTx): Boolean of object;
  TLuniDragProc = procedure(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
  TLuniDragMethod = procedure(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx) of object;

  TLuniGesturePhase = (gpBegan, gpMoved, gpEnded);

  TLuniMagnifyEvent = record
    Phase: TLuniGesturePhase;
    Delta: Single;
    X: Single;
    Y: Single;
    Wheel: Boolean;
  end;

  TLuniMagnifyProc = function(State: Pointer; const Ev: TLuniMagnifyEvent; var Tx: TLuniTx): Boolean;

  TLuniWheelEvent = record
    Phase: TLuniGesturePhase;
    Dx: Single;
    Dy: Single;
    X: Single;
    Y: Single;
    Touch: Boolean;
    Precise: Boolean;
    Momentum: Boolean;
    Notch: Boolean;
  end;

  TLuniWheelProc = function(State: Pointer; const Ev: TLuniWheelEvent; var Tx: TLuniTx): Boolean;

  TLuniRotateEvent = record
    Phase: TLuniGesturePhase;
    Degrees: Single;
    X: Single;
    Y: Single;
  end;

  TLuniRotateProc = function(State: Pointer; const Ev: TLuniRotateEvent; var Tx: TLuniTx): Boolean;

  TLuniEdgeDragBinding = record
    Active: Boolean;
    BandWidth: Single;
    Proc: TLuniDragProc;
  end;
  TLuniFocusChangeProc = procedure(State: Pointer; Focused: Boolean; var Tx: TLuniTx);
  TLuniFocusChangeMethod = procedure(State: Pointer; Focused: Boolean; var Tx: TLuniTx) of object;
  TLuniPointerProc = procedure(State: Pointer; const Ev: TLuniPointerEvent; var Tx: TLuniTx);
  TLuniAnyPressProc = procedure(State: Pointer; Btn: TLuniPointerButton; const Ev: TLuniPointerEvent; var Tx: TLuniTx);
  TLuniButtonProc = function(State: Pointer; Btn: TLuniPointerButton; var Tx: TLuniTx): Boolean;
  TLuniScrollOffsetProc = procedure(State: Pointer; OffsetY, MaxY: Single; var Tx: TLuniTx);
  TLuniPasteProc = procedure(State: Pointer; const Text: string; var Tx: TLuniTx);
  TLuniFileDropProc = procedure(State: Pointer; const Files: TStringArray; var Tx: TLuniTx);

  PLiveFloat = ^TLiveFloat;
  TElKind = (ekBox, ekText, ekImage);

  TEl = class;

  TLuniVirtualRowKeyProc = function(State: Pointer; Index: Integer): string;
  TLuniVirtualRowBuildProc = function(State: Pointer; Index: Integer): TEl;

  TEl = class
  private
    FKind: TElKind;
    FKey: string;
    FMatchedKey: string;
    FIsModal: Boolean;
    FLiveOpacityPtr: PLiveFloat;
    FLiveOffsetXPtr: PLiveFloat;
    FLiveOffsetYPtr: PLiveFloat;
    FRole: string;
    FLabel: string;
    FText: string;
    FWrapText: Boolean;
    FMaxWidth: Single;
    FChecked: Boolean;
    FHasChecked: Boolean;
    FFocusable: Boolean;
    FDisabled: Boolean;
    FInert: Boolean;
    FHasCursor: Boolean;
    FCursorKind: TLuniCursor;
    FTooltip: string;
    FStyle: TCompactStyle;
    FFill: TColorLuni;
    FHasFill: Boolean;
    FHoverFill: TColorLuni;
    FHasHoverFill: Boolean;
    FHasPressFill: Boolean;
    FPressFill: TColorLuni;
    FGradTop: TColorLuni;
    FGradBottom: TColorLuni;
    FHasGradient: Boolean;
    FHasRadial: Boolean;
    FRadialMode: Integer;
    FRadialCX, FRadialCY, FRadialRX, FRadialRY, FRadialAngle: Single;
    FRadialC0, FRadialC1: TColorLuni;
    FBorderColor: TColorLuni;
    FHasHoverBorder: Boolean;
    FHoverBorder: TColorLuni;
    FHasPressBorder: Boolean;
    FPressBorder: TColorLuni;
    FBorderWidth: Single;
    FHasDashedBorder: Boolean;
    FDashLen, FGapLen, FDashPhase: Single;
    FRadius: Single;
    FOpacity: Single;
    FRotateRad: Single;
    FLayerAlpha: Single;
    FLayerBlendMode: TBlendMode;
    FHasColorMatrix: Boolean;
    FColorMatrix: TColorMatrix;
    FUsesLayer: Boolean;
    FHasBackdropBlur: Boolean;
    FBlurSigma: Single;
    FBlurTint: TColorLuni;
    FHasShadow: Boolean;
    FShadowOffsetY: Single;
    FShadowSigma: Single;
    FShadowColor: TColorLuni;
    FHasInsetShadow: Boolean;
    FInsetOX, FInsetOY, FInsetSigma, FInsetSpread: Single;
    FInsetColor: TColorLuni;
    FHasShape: Boolean;
    FShape: TShape;
    FClipContent: Boolean;
    FScrollY: Boolean;
    FScrollX: Boolean;
    FTouchAtOnce: Boolean;
    FClaimsDragHoriz: Boolean;
    FClaimsDragVert: Boolean;
    FWindowDrag: Boolean;
    FOnMagnifyProc: TLuniMagnifyProc;
    FOnWheelProc: TLuniWheelProc;
    FOnRotateProc: TLuniRotateProc;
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
    FEdgeDragBindings: array[0..3] of TLuniEdgeDragBinding;
    FOnFocusChangeProc: TLuniFocusChangeProc;
    FOnFocusChangeMethod: TLuniFocusChangeMethod;
    FOnDoublePressProc: TLuniPressTxProc;
    FOnSecondaryPressProc: TLuniPointerProc;
    FOnMiddlePressProc: TLuniPressTxProc;
    FOnHoverChangeProc: TLuniFocusChangeProc;
    FOnPointerMoveProc: TLuniPointerProc;
    FOnAnyPressProc: TLuniAnyPressProc;
    FOnButtonProc: TLuniButtonProc;
    FOnScrollOffsetProc: TLuniScrollOffsetProc;
    FOnPasteProc: TLuniPasteProc;
    FOnEscapeProc: TLuniPressTxProc;
    FOnFileDropProc: TLuniFileDropProc;
    FOnKeyUpProc: TLuniKeyTxProc;
    FBackgroundPress: Boolean;
    FPressOnDown: Boolean;
    FPointerButtonMask: Word;
    FTextEditRef: PLuniTextEdit;
    FHasVirtualRows: Boolean;
    FVirtualRowCount: Integer;
    FVirtualEstimate: Single;
    FVirtualRowsVersion: QWord;
    FVirtualRowKey: TLuniVirtualRowKeyProc;
    FVirtualRowBuild: TLuniVirtualRowBuildProc;
    FVirtualOverscanVp: Single;
    FVirtualEdgeVp: Single;
    FVirtualAppendOnly: Boolean;
    FIsGrowthStack: Boolean;
    FStreaming: Boolean;
    FChildren: TFPList;
    function PushColorMatrix(const Step: TColorMatrix): TEl;
  public
    constructor Create(AKind: TElKind);
    destructor Destroy; override;

    function Key(const AKey: string): TEl;
    function Matched(const AMatchKey: string): TEl;
    function Modal(Enable: Boolean = True): TEl;
    function LiveOpacity(APtr: PLiveFloat): TEl;
    function LiveOffsetX(APtr: PLiveFloat): TEl;
    function LiveOffsetY(APtr: PLiveFloat): TEl;
    function Role(const ARole: string): TEl;
    function Lbl(const ALabel: string): TEl;
    function Checked(AVal: Boolean): TEl;
    function Focusable(AVal: Boolean): TEl;
    function Disabled(AVal: Boolean = True): TEl;
    function Inert(AVal: Boolean = True): TEl;
    function Cursor(C: TLuniCursor): TEl;
    function Tooltip(const S: string): TEl;

    function W(AW: Single): TEl;
    function H(AH: Single): TEl;
    function Size(AW, AH: Single): TEl;
    function MaxW(AW: Single): TEl;
    function Wrap(Enable: Boolean = True): TEl;
    function WFull: TEl;
    function HFull: TEl;
    function WFrac(F: Single): TEl;
    function HFrac(F: Single): TEl;
    function FlexRow: TEl;
    function FlexCol: TEl;
    function WrapFlex(Enable: Boolean = True): TEl;
    function EqualColumns(Cols: Integer): TEl;
    function GridCols(const Tracks: array of Single): TEl;
    function Center: TEl;
    function ItemsStart: TEl;
    function ItemsCenter: TEl;
    function ItemsEnd: TEl;
    function JustifyStart: TEl;
    function JustifyCenter: TEl;
    function JustifyEnd: TEl;
    function JustifyBetween: TEl;
    function Gap(V: Single): TEl;
    function Padding(V: Single): TEl;
    function Px(V: Single): TEl;
    function Py(V: Single): TEl;
    function Margin(V: Single): TEl;
    function Grow(V: Single = 1.0): TEl;
    function Shrink(V: Single): TEl;
    function Absolute(X, Y: Single): TEl;

    function Radius(R: Single): TEl;
    function Opacity(A: Single): TEl;
    function Rotate(AngleRad: Single): TEl;
    function LayerAlpha(A: Single): TEl;
    function BlendMode(Mode: TBlendMode): TEl;
    function ColorMatrix(const M: TColorMatrix): TEl;
    function Grayscale(Amount: Single): TEl;
    function Saturate(Amount: Single): TEl;
    function Contrast(Amount: Single): TEl;
    function Sepia(Amount: Single): TEl;
    function Invert(Amount: Single): TEl;
    function HueRotate(Radians: Single): TEl;
    function BackdropBlur(Sigma: Single; const Tint: TColorLuni): TEl;
    function ClipContent(Enable: Boolean = True): TEl;
    function ScrollY(Enable: Boolean = True): TEl;
    function ScrollX(Enable: Boolean = True): TEl;
    function Fill(const C: TColorLuni): TEl;
    function HoverFill(const C: TColorLuni): TEl;
    function PressFill(const C: TColorLuni): TEl;
    function Gradient(const TopC, BottomC: TColorLuni): TEl;
    function RadialGradient(CX, CY, RX, RY: Single; const C0, C1: TColorLuni): TEl;
    function AngledGradient(AngleRad: Single; const C0, C1: TColorLuni): TEl;
    function Shadow(OffsetY, Sigma: Single; const C: TColorLuni): TEl;
    function InsetShadow(OX, OY, Sigma, Spread: Single; const C: TColorLuni): TEl;
    function Border(ABorderW: Single; const C: TColorLuni): TEl;
    function HoverBorder(const C: TColorLuni): TEl;
    function PressBorder(const C: TColorLuni): TEl;
    function DashedBorder(ABorderW, ADash, AGap, APhase: Single; const C: TColorLuni): TEl;
    function Shape(const S: TShape): TEl;
    function Color(const C: TColorLuni): TEl;
    function Font(const S: TLuniTextStyle): TEl;
    function Fit(AFit: TSurfaceFit): TEl;
    function Filter(AFilter: TImageFilter): TEl;
    function Motion(const S: TSpring): TEl;
    function PressOnDown: TEl;

    function OnPress(Handler: TLuniPressProc): TEl; overload;
    function OnPress(Handler: TLuniPressMethod): TEl; overload;
    function OnPressTx(Handler: TLuniPressTxProc): TEl; overload;
    function OnPressTx(Handler: TLuniPressTxMethod): TEl; overload;
    function OnKey(Handler: TLuniKeyProc): TEl;
    function OnKeyTx(Handler: TLuniKeyTxProc): TEl; overload;
    function OnKeyTx(Handler: TLuniKeyTxMethod): TEl; overload;
    function OnDrag(Handler: TLuniDragProc): TEl; overload;
    function OnDrag(Handler: TLuniDragMethod): TEl; overload;
    function OnEdgeDrag(Edge: TLuniSwipeEdge; BandWidth: Single; Handler: TLuniDragProc): TEl;
    function TouchDragsAtOnce: TEl;
    function ClaimsDragAxis(Horizontal: Boolean): TEl;
    function WindowDrag(AEnable: Boolean = True): TEl;
    function OnMagnify(Handler: TLuniMagnifyProc): TEl;
    function OnWheel(Handler: TLuniWheelProc): TEl;
    function OnRotate(Handler: TLuniRotateProc): TEl;
    function OnFocusChange(Handler: TLuniFocusChangeProc): TEl; overload;
    function OnFocusChange(Handler: TLuniFocusChangeMethod): TEl; overload;
    function OnDoublePress(Handler: TLuniPressTxProc): TEl;
    function OnSecondaryPress(Handler: TLuniPointerProc): TEl;
    function OnMiddlePress(Handler: TLuniPressTxProc): TEl;
    function OnHoverChange(Handler: TLuniFocusChangeProc): TEl;
    function OnPointerMove(Handler: TLuniPointerProc): TEl;
    function OnAnyPress(Handler: TLuniAnyPressProc): TEl;
    function OnButton(Handler: TLuniButtonProc): TEl;
    function OnScrollOffset(Handler: TLuniScrollOffsetProc): TEl;
    function OnPaste(Handler: TLuniPasteProc): TEl;
    function OnEscape(Handler: TLuniPressTxProc): TEl;
    function OnFileDrop(Handler: TLuniFileDropProc): TEl;
    function OnKeyUp(Handler: TLuniKeyTxProc): TEl;
    function VirtualRows(Count: Integer; Estimate: Single; KeyFn: TLuniVirtualRowKeyProc;
      BuildFn: TLuniVirtualRowBuildProc): TEl;
    function VirtualRowsVersion(V: QWord): TEl;
    function VirtualOverscan(Overscan, Edge: Single): TEl;
    function VirtualRowsAppendOnly: TEl;
    function GrowthStack: TEl;
    function Streaming(Enable: Boolean = True): TEl;
    function TextEditRef(AEdit: PLuniTextEdit): TEl;
    function OnBackgroundPress(Handler: TLuniPressProc): TEl;
    function OnBackgroundPressTx(Handler: TLuniPressTxProc): TEl;
    function PointerButtons(AMask: Word): TEl;
    function Child(C: TEl): TEl;

    property Kind: TElKind read FKind;
    property KeyStr: string read FKey;
    property MatchedKeyStr: string read FMatchedKey;
    property IsModal: Boolean read FIsModal;
    property LiveOpacityPtr: PLiveFloat read FLiveOpacityPtr;
    property LiveOffsetXPtr: PLiveFloat read FLiveOffsetXPtr;
    property LiveOffsetYPtr: PLiveFloat read FLiveOffsetYPtr;
    property RotateRad: Single read FRotateRad;
    property LayerAlphaVal: Single read FLayerAlpha;
    property LayerBlendModeVal: TBlendMode read FLayerBlendMode;
    property HasColorMatrixVal: Boolean read FHasColorMatrix;
    property ColorMatrixVal: TColorMatrix read FColorMatrix;
    property UsesLayer: Boolean read FUsesLayer;
    property HasBackdropBlur: Boolean read FHasBackdropBlur;
    property BlurSigma: Single read FBlurSigma;
    property BlurTint: TColorLuni read FBlurTint;
    property RoleStr: string read FRole;
    property LabelStr: string read FLabel;
    property TextStr: string read FText;
    property WrapText: Boolean read FWrapText;
    property MaxTextWidth: Single read FMaxWidth;
    property IsChecked: Boolean read FChecked;
    property HasChecked: Boolean read FHasChecked;
    property IsFocusable: Boolean read FFocusable;
    property IsDisabled: Boolean read FDisabled;
    property IsInert: Boolean read FInert;
    property HasCursor: Boolean read FHasCursor;
    property CursorKind: TLuniCursor read FCursorKind;
    property TooltipStr: string read FTooltip;
    property BackgroundPress: Boolean read FBackgroundPress;
    property PointerButtonMask: Word read FPointerButtonMask;
    property TextEdit: PLuniTextEdit read FTextEditRef;
    property PressOnDownActive: Boolean read FPressOnDown;
    property Style: TCompactStyle read FStyle;
    property FillColor: TColorLuni read FFill;
    property HasFill: Boolean read FHasFill;
    property HoverFillColor: TColorLuni read FHoverFill;
    property HasHoverFill: Boolean read FHasHoverFill;
    property PressFillColor: TColorLuni read FPressFill;
    property HasPressFill: Boolean read FHasPressFill;
    property GradTop: TColorLuni read FGradTop;
    property GradBottom: TColorLuni read FGradBottom;
    property HasGradient: Boolean read FHasGradient;
    property HasRadial: Boolean read FHasRadial;
    property RadialMode: Integer read FRadialMode;
    property RadialCX: Single read FRadialCX;
    property RadialCY: Single read FRadialCY;
    property RadialRX: Single read FRadialRX;
    property RadialRY: Single read FRadialRY;
    property RadialAngle: Single read FRadialAngle;
    property RadialC0: TColorLuni read FRadialC0;
    property RadialC1: TColorLuni read FRadialC1;
    property BorderColor: TColorLuni read FBorderColor;
    property HasHoverBorder: Boolean read FHasHoverBorder;
    property HoverBorderColor: TColorLuni read FHoverBorder;
    property HasPressBorder: Boolean read FHasPressBorder;
    property PressBorderColor: TColorLuni read FPressBorder;
    property BorderWidth: Single read FBorderWidth;
    property HasDashedBorder: Boolean read FHasDashedBorder;
    property DashLen: Single read FDashLen;
    property GapLen: Single read FGapLen;
    property DashPhase: Single read FDashPhase;
    property CornerRadius: Single read FRadius;
    property OpacityVal: Single read FOpacity;
    property HasShadow: Boolean read FHasShadow;
    property ShadowOffsetY: Single read FShadowOffsetY;
    property ShadowSigma: Single read FShadowSigma;
    property ShadowColor: TColorLuni read FShadowColor;
    property HasInsetShadow: Boolean read FHasInsetShadow;
    property InsetOX: Single read FInsetOX;
    property InsetOY: Single read FInsetOY;
    property InsetSigma: Single read FInsetSigma;
    property InsetSpread: Single read FInsetSpread;
    property InsetColor: TColorLuni read FInsetColor;
    property HasShape: Boolean read FHasShape;
    property ShapeData: TShape read FShape;
    property IsClipped: Boolean read FClipContent;
    property IsScrollY: Boolean read FScrollY;
    property IsScrollX: Boolean read FScrollX;
    property TouchAtOnce: Boolean read FTouchAtOnce;
    property ClaimsDragHoriz: Boolean read FClaimsDragHoriz;
    property ClaimsDragVert: Boolean read FClaimsDragVert;
    property IsWindowDrag: Boolean read FWindowDrag;
    property OnMagnifyProc: TLuniMagnifyProc read FOnMagnifyProc;
    property OnWheelProc: TLuniWheelProc read FOnWheelProc;
    property OnRotateProc: TLuniRotateProc read FOnRotateProc;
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
    function EdgeDragBinding(Slot: Integer): TLuniEdgeDragBinding;
    property OnFocusChangeProc: TLuniFocusChangeProc read FOnFocusChangeProc;
    property OnFocusChangeMethod: TLuniFocusChangeMethod read FOnFocusChangeMethod;
    property OnDoublePressProc: TLuniPressTxProc read FOnDoublePressProc;
    property OnSecondaryPressProc: TLuniPointerProc read FOnSecondaryPressProc;
    property OnMiddlePressProc: TLuniPressTxProc read FOnMiddlePressProc;
    property OnHoverChangeProc: TLuniFocusChangeProc read FOnHoverChangeProc;
    property OnPointerMoveProc: TLuniPointerProc read FOnPointerMoveProc;
    property OnAnyPressProc: TLuniAnyPressProc read FOnAnyPressProc;
    property OnButtonProc: TLuniButtonProc read FOnButtonProc;
    property OnScrollOffsetProc: TLuniScrollOffsetProc read FOnScrollOffsetProc;
    property OnPasteProc: TLuniPasteProc read FOnPasteProc;
    property OnEscapeProc: TLuniPressTxProc read FOnEscapeProc;
    property OnFileDropProc: TLuniFileDropProc read FOnFileDropProc;
    property OnKeyUpProc: TLuniKeyTxProc read FOnKeyUpProc;
    property HasVirtualRows: Boolean read FHasVirtualRows;
    property VirtualRowCount: Integer read FVirtualRowCount;
    property VirtualEstimate: Single read FVirtualEstimate;
    property VirtualRowsVersionVal: QWord read FVirtualRowsVersion;
    property VirtualRowKeyProc: TLuniVirtualRowKeyProc read FVirtualRowKey;
    property VirtualRowBuildProc: TLuniVirtualRowBuildProc read FVirtualRowBuild;
    property VirtualOverscanVp: Single read FVirtualOverscanVp;
    property VirtualEdgeVp: Single read FVirtualEdgeVp;
    property VirtualAppendOnly: Boolean read FVirtualAppendOnly;
    property IsGrowthStack: Boolean read FIsGrowthStack;
    property IsStreaming: Boolean read FStreaming;
    function ChildCount: Integer;
    function ChildAt(Idx: Integer): TEl;
  end;

function LuniEl: TEl;
function LuniCol: TEl;
function LuniRow: TEl;
function LuniText(const S: string): TEl;
function LuniPixels(const Pix: TLuniPixels): TEl;
function LuniCanvas(const S: TShape): TEl;

implementation

function LuniEl: TEl; begin Result := TEl.Create(ekBox); end;
function LuniCol: TEl; begin Result := TEl.Create(ekBox).FlexCol; end;
function LuniRow: TEl; begin Result := TEl.Create(ekBox).FlexRow; end;

function LuniCanvas(const S: TShape): TEl;
begin
  Result := TEl.Create(ekBox).Shape(S);
end;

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
  FLiveOpacityPtr := nil;
  FLiveOffsetXPtr := nil;
  FLiveOffsetYPtr := nil;
  FTextEditRef := nil;
  FVirtualRowKey := nil;
  FVirtualRowBuild := nil;
  FHasVirtualRows := False;
  FVirtualAppendOnly := False;
  FIsGrowthStack := False;
  FStreaming := False;
  FVirtualOverscanVp := LUNI_VIRTUAL_OVERSCAN_VP;
  FVirtualEdgeVp := LUNI_VIRTUAL_EDGE_VP;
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
  FLayerAlpha := 1.0;
  FLayerBlendMode := bmNormal;
  FRotateRad := 0.0;
  FUsesLayer := False;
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
function TEl.Matched(const AMatchKey: string): TEl; begin FMatchedKey := AMatchKey; Result := Self; end;
function TEl.Modal(Enable: Boolean): TEl; begin FIsModal := Enable; Result := Self; end;
function TEl.LiveOpacity(APtr: PLiveFloat): TEl; begin FLiveOpacityPtr := APtr; Result := Self; end;
function TEl.LiveOffsetX(APtr: PLiveFloat): TEl; begin FLiveOffsetXPtr := APtr; Result := Self; end;
function TEl.LiveOffsetY(APtr: PLiveFloat): TEl; begin FLiveOffsetYPtr := APtr; Result := Self; end;
function TEl.Role(const ARole: string): TEl; begin FRole := ARole; Result := Self; end;
function TEl.Lbl(const ALabel: string): TEl; begin FLabel := ALabel; Result := Self; end;
function TEl.Checked(AVal: Boolean): TEl; begin FHasChecked := True; FChecked := AVal; Result := Self; end;
function TEl.Focusable(AVal: Boolean): TEl; begin FFocusable := AVal; Result := Self; end;
function TEl.Disabled(AVal: Boolean): TEl; begin FDisabled := AVal; Result := Self; end;
function TEl.Inert(AVal: Boolean): TEl; begin FInert := AVal; Result := Self; end;
function TEl.Cursor(C: TLuniCursor): TEl; begin FHasCursor := True; FCursorKind := C; Result := Self; end;
function TEl.Tooltip(const S: string): TEl; begin FTooltip := S; Result := Self; end;

function TEl.W(AW: Single): TEl;
begin
  FStyle.Width := DimPoints(AW);
  Result := Self;
end;

function TEl.H(AH: Single): TEl;
begin
  FStyle.Height := DimPoints(AH);
  Result := Self;
end;

function TEl.Size(AW, AH: Single): TEl;
begin
  FStyle.Width := DimPoints(AW);
  FStyle.Height := DimPoints(AH);
  Result := Self;
end;

function TEl.MaxW(AW: Single): TEl;
begin
  FMaxWidth := AW;
  FStyle.MaxWidth := DimPoints(AW);
  Result := Self;
end;

function TEl.Wrap(Enable: Boolean): TEl; begin FWrapText := Enable; Result := Self; end;
function TEl.WFull: TEl; begin FStyle.Width := DimPercent(1.0); Result := Self; end;
function TEl.HFull: TEl; begin FStyle.Height := DimPercent(1.0); Result := Self; end;
function TEl.WFrac(F: Single): TEl; begin FStyle.Width := DimPercent(F); Result := Self; end;
function TEl.HFrac(F: Single): TEl; begin FStyle.Height := DimPercent(F); Result := Self; end;
function TEl.FlexRow: TEl; begin FStyle.FlexDirection := fdRow; Result := Self; end;
function TEl.FlexCol: TEl; begin FStyle.FlexDirection := fdColumn; Result := Self; end;
function TEl.WrapFlex(Enable: Boolean): TEl; begin FStyle.FlexWrap := Enable; Result := Self; end;
function TEl.EqualColumns(Cols: Integer): TEl; begin FStyle.GridColumns := Cols; Result := Self; end;
function TEl.GridCols(const Tracks: array of Single): TEl;
begin
  SetGridTemplateCols(FStyle, Tracks);
  Result := Self;
end;
function TEl.Center: TEl; begin FStyle.JustifyContent := jmCenter; FStyle.AlignItems := amCenter; Result := Self; end;
function TEl.ItemsStart: TEl; begin FStyle.AlignItems := amStart; Result := Self; end;
function TEl.ItemsCenter: TEl; begin FStyle.AlignItems := amCenter; Result := Self; end;
function TEl.ItemsEnd: TEl; begin FStyle.AlignItems := amEnd; Result := Self; end;
function TEl.JustifyStart: TEl; begin FStyle.JustifyContent := jmStart; Result := Self; end;
function TEl.JustifyCenter: TEl; begin FStyle.JustifyContent := jmCenter; Result := Self; end;
function TEl.JustifyEnd: TEl; begin FStyle.JustifyContent := jmEnd; Result := Self; end;
function TEl.JustifyBetween: TEl; begin FStyle.JustifyContent := jmSpaceBetween; FStyle.AlignItems := amCenter; Result := Self; end;
function TEl.Gap(V: Single): TEl; begin FStyle.GapRow := V; FStyle.GapCol := V; Result := Self; end;
function TEl.Padding(V: Single): TEl; begin FStyle.Padding := EdgesAll(V); Result := Self; end;
function TEl.Px(V: Single): TEl; begin FStyle.Padding.Left := V; FStyle.Padding.Right := V; Result := Self; end;
function TEl.Py(V: Single): TEl; begin FStyle.Padding.Top := V; FStyle.Padding.Bottom := V; Result := Self; end;
function TEl.Margin(V: Single): TEl; begin FStyle.Margin := EdgesAll(V); Result := Self; end;
function TEl.Grow(V: Single): TEl; begin FStyle.FlexGrow := V; Result := Self; end;
function TEl.Shrink(V: Single): TEl; begin FStyle.FlexShrink := V; Result := Self; end;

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

function TEl.ScrollX(Enable: Boolean): TEl;
begin
  FScrollX := Enable;
  if Enable then FClipContent := True;
  Result := Self;
end;

function TEl.Fill(const C: TColorLuni): TEl; begin FHasFill := True; FFill := C; Result := Self; end;
function TEl.HoverFill(const C: TColorLuni): TEl; begin FHasHoverFill := True; FHoverFill := C; Result := Self; end;
function TEl.PressFill(const C: TColorLuni): TEl; begin FHasPressFill := True; FPressFill := C; Result := Self; end;

function TEl.Gradient(const TopC, BottomC: TColorLuni): TEl;
begin
  FHasGradient := True;
  FGradTop := TopC;
  FGradBottom := BottomC;
  FHasFill := True;
  FFill := TopC;
  Result := Self;
end;

function TEl.RadialGradient(CX, CY, RX, RY: Single; const C0, C1: TColorLuni): TEl;
begin
  FHasRadial := True;
  FRadialMode := 1;
  FRadialCX := CX; FRadialCY := CY; FRadialRX := RX; FRadialRY := RY;
  FRadialAngle := 0.0;
  FRadialC0 := C0; FRadialC1 := C1;
  Result := Self;
end;

function TEl.AngledGradient(AngleRad: Single; const C0, C1: TColorLuni): TEl;
begin
  FHasRadial := True;
  FRadialMode := 0;
  FRadialAngle := AngleRad;
  FRadialC0 := C0; FRadialC1 := C1;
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

function TEl.InsetShadow(OX, OY, Sigma, Spread: Single; const C: TColorLuni): TEl;
begin
  FHasInsetShadow := True;
  FInsetOX := OX; FInsetOY := OY; FInsetSigma := Sigma; FInsetSpread := Spread;
  FInsetColor := C;
  Result := Self;
end;

function TEl.Border(ABorderW: Single; const C: TColorLuni): TEl; begin FBorderWidth := ABorderW; FBorderColor := C; Result := Self; end;
function TEl.HoverBorder(const C: TColorLuni): TEl; begin FHasHoverBorder := True; FHoverBorder := C; Result := Self; end;
function TEl.PressBorder(const C: TColorLuni): TEl; begin FHasPressBorder := True; FPressBorder := C; Result := Self; end;
function TEl.DashedBorder(ABorderW, ADash, AGap, APhase: Single; const C: TColorLuni): TEl;
begin
  FHasDashedBorder := True;
  FBorderWidth := ABorderW;
  FDashLen := ADash;
  FGapLen := AGap;
  FDashPhase := APhase;
  FBorderColor := C;
  Result := Self;
end;

function TEl.Shape(const S: TShape): TEl;
begin
  FHasShape := True;
  FShape := S;
  Result := Self;
end;

function TEl.Rotate(AngleRad: Single): TEl;
begin
  FRotateRad := AngleRad;
  FUsesLayer := True;
  Result := Self;
end;

function TEl.LayerAlpha(A: Single): TEl;
begin
  if A < 0.0 then FLayerAlpha := 0.0
  else if A > 1.0 then FLayerAlpha := 1.0
  else FLayerAlpha := A;
  FUsesLayer := True;
  Result := Self;
end;

function TEl.BlendMode(Mode: TBlendMode): TEl;
begin
  FLayerBlendMode := Mode;
  if not BlendModeIsNormal(Mode) then
    FUsesLayer := True;
  Result := Self;
end;

function TEl.PushColorMatrix(const Step: TColorMatrix): TEl;
var
  Combined: TColorMatrix;
begin
  if (not ColorMatrixIsFinite(Step)) or ColorMatrixIsIdentity(Step) then
    Exit(Self);
  if FHasColorMatrix then
    Combined := ColorMatrixThen(FColorMatrix, Step)
  else
    Combined := Step;
  Combined := ColorMatrixCanonicalize(Combined);
  if ColorMatrixIsIdentity(Combined) then
    FHasColorMatrix := False
  else
  begin
    FColorMatrix := Combined;
    FHasColorMatrix := True;
  end;
  Result := Self;
end;

function TEl.ColorMatrix(const M: TColorMatrix): TEl;
begin
  if (not ColorMatrixIsFinite(M)) or ColorMatrixIsIdentity(M) then
    FHasColorMatrix := False
  else
  begin
    FColorMatrix := ColorMatrixCanonicalize(M);
    FHasColorMatrix := True;
  end;
  Result := Self;
end;

function TEl.Grayscale(Amount: Single): TEl;
begin
  Result := PushColorMatrix(ColorMatrixGrayscale(Amount));
end;

function TEl.Saturate(Amount: Single): TEl;
begin
  Result := PushColorMatrix(ColorMatrixSaturate(Amount));
end;

function TEl.Contrast(Amount: Single): TEl;
begin
  Result := PushColorMatrix(ColorMatrixContrast(Amount));
end;

function TEl.Sepia(Amount: Single): TEl;
begin
  Result := PushColorMatrix(ColorMatrixSepia(Amount));
end;

function TEl.Invert(Amount: Single): TEl;
begin
  Result := PushColorMatrix(ColorMatrixInvert(Amount));
end;

function TEl.HueRotate(Radians: Single): TEl;
begin
  Result := PushColorMatrix(ColorMatrixHueRotate(Radians));
end;

function TEl.BackdropBlur(Sigma: Single; const Tint: TColorLuni): TEl;
begin
  FHasBackdropBlur := True;
  FBlurSigma := Sigma;
  FBlurTint := Tint;
  Result := Self;
end;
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

function TEl.TouchDragsAtOnce: TEl;
begin
  FTouchAtOnce := True;
  Result := Self;
end;

function TEl.ClaimsDragAxis(Horizontal: Boolean): TEl;
begin
  if Horizontal then
    FClaimsDragHoriz := True
  else
    FClaimsDragVert := True;
  Result := Self;
end;

function TEl.WindowDrag(AEnable: Boolean): TEl;
begin
  FWindowDrag := AEnable;
  Result := Self;
end;

function TEl.OnMagnify(Handler: TLuniMagnifyProc): TEl;
begin
  FOnMagnifyProc := Handler;
  Result := Self;
end;

function TEl.OnWheel(Handler: TLuniWheelProc): TEl;
begin
  FOnWheelProc := Handler;
  Result := Self;
end;

function TEl.OnRotate(Handler: TLuniRotateProc): TEl;
begin
  FOnRotateProc := Handler;
  Result := Self;
end;

function TEl.OnEdgeDrag(Edge: TLuniSwipeEdge; BandWidth: Single; Handler: TLuniDragProc): TEl;
var
  I: Integer;
begin
  I := SwipeEdgeIndex(Edge);
  FEdgeDragBindings[I].Active := True;
  FEdgeDragBindings[I].BandWidth := BandWidth;
  FEdgeDragBindings[I].Proc := Handler;
  Result := Self;
end;

function TEl.EdgeDragBinding(Slot: Integer): TLuniEdgeDragBinding;
begin
  if (Slot >= 0) and (Slot <= 3) then
    Result := FEdgeDragBindings[Slot]
  else
    FillChar(Result, SizeOf(Result), 0);
end;
function TEl.OnFocusChange(Handler: TLuniFocusChangeProc): TEl;
begin FOnFocusChangeProc := Handler; Result := Self; end;
function TEl.OnFocusChange(Handler: TLuniFocusChangeMethod): TEl;
begin FOnFocusChangeMethod := Handler; Result := Self; end;
function TEl.OnDoublePress(Handler: TLuniPressTxProc): TEl;
begin FOnDoublePressProc := Handler; Result := Self; end;
function TEl.OnSecondaryPress(Handler: TLuniPointerProc): TEl;
begin FOnSecondaryPressProc := Handler; Result := Self; end;
function TEl.OnMiddlePress(Handler: TLuniPressTxProc): TEl;
begin FOnMiddlePressProc := Handler; Result := Self; end;
function TEl.OnHoverChange(Handler: TLuniFocusChangeProc): TEl;
begin FOnHoverChangeProc := Handler; Result := Self; end;
function TEl.OnPointerMove(Handler: TLuniPointerProc): TEl;
begin FOnPointerMoveProc := Handler; Result := Self; end;
function TEl.OnAnyPress(Handler: TLuniAnyPressProc): TEl;
begin FOnAnyPressProc := Handler; Result := Self; end;

function TEl.OnButton(Handler: TLuniButtonProc): TEl;
begin FOnButtonProc := Handler; Result := Self; end;
function TEl.OnScrollOffset(Handler: TLuniScrollOffsetProc): TEl;
begin FOnScrollOffsetProc := Handler; Result := Self; end;
function TEl.OnPaste(Handler: TLuniPasteProc): TEl;
begin FOnPasteProc := Handler; Result := Self; end;
function TEl.OnEscape(Handler: TLuniPressTxProc): TEl;
begin FOnEscapeProc := Handler; Result := Self; end;
function TEl.OnFileDrop(Handler: TLuniFileDropProc): TEl;
begin FOnFileDropProc := Handler; Result := Self; end;
function TEl.OnKeyUp(Handler: TLuniKeyTxProc): TEl;
begin FOnKeyUpProc := Handler; Result := Self; end;

function TEl.VirtualRows(Count: Integer; Estimate: Single; KeyFn: TLuniVirtualRowKeyProc;
  BuildFn: TLuniVirtualRowBuildProc): TEl;
begin
  FHasVirtualRows := Assigned(KeyFn) and Assigned(BuildFn);
  FVirtualRowCount := Count;
  if Estimate < 1.0 then
    FVirtualEstimate := 1.0
  else
    FVirtualEstimate := Estimate;
  FVirtualRowKey := KeyFn;
  FVirtualRowBuild := BuildFn;
  Result := Self;
end;

function TEl.VirtualRowsVersion(V: QWord): TEl;
begin
  FVirtualRowsVersion := V;
  Result := Self;
end;

function TEl.VirtualOverscan(Overscan, Edge: Single): TEl;
var
  O, E: Single;
begin
  if ClampVirtualOverscan(Overscan, Edge, O, E) then
  begin
    FVirtualOverscanVp := O;
    FVirtualEdgeVp := E;
  end;
  Result := Self;
end;

function TEl.VirtualRowsAppendOnly: TEl;
begin
  FVirtualAppendOnly := True;
  Result := Self;
end;

function TEl.GrowthStack: TEl;
begin
  FIsGrowthStack := True;
  Result := Self;
end;

function TEl.Streaming(Enable: Boolean): TEl;
begin
  FStreaming := Enable;
  Result := Self;
end;

function TEl.TextEditRef(AEdit: PLuniTextEdit): TEl;
begin FTextEditRef := AEdit; Result := Self; end;
function TEl.OnBackgroundPress(Handler: TLuniPressProc): TEl;
begin FOnPressProc := Handler; FBackgroundPress := True; FFocusable := False; Result := Self; end;
function TEl.OnBackgroundPressTx(Handler: TLuniPressTxProc): TEl;
begin FOnPressTxProc := Handler; FBackgroundPress := True; FFocusable := False; Result := Self; end;
function TEl.PressOnDown: TEl; begin FPressOnDown := True; Result := Self; end;

function TEl.PointerButtons(AMask: Word): TEl;
begin
  FPointerButtonMask := FPointerButtonMask or AMask;
  Result := Self;
end;

function TEl.Child(C: TEl): TEl;
begin
  if C <> nil then FChildren.Add(C);
  Result := Self;
end;

function TEl.ChildCount: Integer; begin Result := FChildren.Count; end;
function TEl.ChildAt(Idx: Integer): TEl; begin Result := TEl(FChildren[Idx]); end;

end.
