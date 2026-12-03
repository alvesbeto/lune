unit luni_runtime;

{$mode objfpc}{$H+}

{ Port of crates/rune/src/runtime/ for Luni.
  Implements retained node reconciliation, Measurement -> Measured -> Apply boundary,
  spring motion stepping, FreeType text shaping, ImageAtlas uploads, analytic
  shadows, gradients, hierarchical clipping, scroll physics, hover/focus/key/wheel
  routing, and headless PNG/PPM snapshots. }

interface

uses
  SysUtils, Classes, Math,
  luni_core_color, luni_core_tok, luni_core_shape, luni_core_live,
  luni_motion_spring, luni_motion_store,
  luni_taffy, luni_image_place, luni_image, luni_text_layout, luni_text,
  luni_render_types, luni_ref, luni_el, luni_tx, luni_clipboard, luni_input_dispatch;

type
  TLuniEnv = record
    SystemDark: Boolean;
    Scale: Single;
  end;

  {! Live view/runtime inspection context passed or queried via TLuniRuntime.Cx. }
  TLuniCx = record
    Runtime: TObject;
    ViewportW: Single;
    ViewportH: Single;
    Scale: Single;
    SystemDark: Boolean;
    Clock: Double;
  end;

  TLuniNodeSnapshot = record
    StableId: string;
    Key: string;
    Role: string;
    Lbl: string;
    Text: string;
    Checked: Boolean;
    HasChecked: Boolean;
    Focusable: Boolean;
    Focused: Boolean;
    Hovered: Boolean;
    IsModal: Boolean;
    Rect: TRectLuni;
    ParentIdx: Integer;
    FirstChild: Integer;
    NextSibling: Integer;
  end;

  TLuniViewFn = function(State: Pointer): TEl;

  TScrollEntry = record
    StableId: string;
    TargetY: Single;
    MaxY: Single;
    TrackY: TScalarTrack;
  end;

  TRetainedNode = record
    StableId: string;
    Key: string;
    Role: string;
    Lbl: string;
    Text: string;
    WrapText: Boolean;
    MaxTextWidth: Single;
    Kind: TElKind;
    HasChecked: Boolean;
    Checked: Boolean;
    Focusable: Boolean;
    Disabled: Boolean;
    Inert: Boolean;
    HasCursor: Boolean;
    CursorKind: TLuniCursor;
    TooltipText: string;
    BackgroundPress: Boolean;
    PressOnDown: Boolean;
    HasFill: Boolean;
    TargetFill: TColorLuni;
    HasHoverFill: Boolean;
    HoverFill: TColorLuni;
    HasPressFill: Boolean;
    PressFill: TColorLuni;
    HasGradient: Boolean;
    GradTop: TColorLuni;
    GradBottom: TColorLuni;
    HasRadial: Boolean;
    RadialMode: Integer;
    RadialCX, RadialCY, RadialRX, RadialRY, RadialAngle: Single;
    RadialC0, RadialC1: TColorLuni;
    BorderColor: TColorLuni;
    HasHoverBorder: Boolean;
    HoverBorder: TColorLuni;
    HasPressBorder: Boolean;
    PressBorder: TColorLuni;
    BorderWidth: Single;
    HasDashedBorder: Boolean;
    DashLen, GapLen, DashPhase: Single;
    TargetRadius: Single;
    OpacityVal: Single;
    HasShadow: Boolean;
    ShadowOffsetY: Single;
    ShadowSigma: Single;
    ShadowColor: TColorLuni;
    HasInsetShadow: Boolean;
    InsetOX, InsetOY, InsetSigma, InsetSpread: Single;
    InsetColor: TColorLuni;
    HasShape: Boolean;
    ShapeData: TShape;
    ClipContent: Boolean;
    ScrollY: Boolean;
    PadBottom: Single;
    TextColor: TColorLuni;
    TextStyle: TLuniTextStyle;
    ImageSlotIdx: Integer;
    ImageW, ImageH: LongWord;
    ImageFit: TSurfaceFit;
    ImageFilter: TImageFilter;
    TargetRect: TRectLuni;
    HasMotion: Boolean;
    Motion: TSpring;
    TrackX: TScalarTrack;
    TrackY: TScalarTrack;
    TrackW: TScalarTrack;
    TrackH: TScalarTrack;
    TrackRadius: TScalarTrack;
    TrackFill: TColorTrack;
    OnPressProc: TLuniPressProc;
    OnPressMethod: TLuniPressMethod;
    OnPressTxProc: TLuniPressTxProc;
    OnPressTxMethod: TLuniPressTxMethod;
    OnKeyProc: TLuniKeyProc;
    OnKeyTxProc: TLuniKeyTxProc;
    OnKeyTxMethod: TLuniKeyTxMethod;
    OnDragProc: TLuniDragProc;
    OnDragMethod: TLuniDragMethod;
    OnFocusChangeProc: TLuniFocusChangeProc;
    OnFocusChangeMethod: TLuniFocusChangeMethod;
    OnDoublePressProc: TLuniPressTxProc;
    OnSecondaryPressProc: TLuniPointerProc;
    OnMiddlePressProc: TLuniPressTxProc;
    OnHoverChangeProc: TLuniFocusChangeProc;
    OnPointerMoveProc: TLuniPointerProc;
    OnAnyPressProc: TLuniAnyPressProc;
    OnScrollOffsetProc: TLuniScrollOffsetProc;
    OnPasteProc: TLuniPasteProc;
    OnEscapeProc: TLuniPressTxProc;
    OnFileDropProc: TLuniFileDropProc;
    OnKeyUpProc: TLuniKeyTxProc;
    MatchedKey: string;
    IsModal: Boolean;
    LiveOpacityPtr: PLiveFloat;
    LiveOffsetXPtr: PLiveFloat;
    LiveOffsetYPtr: PLiveFloat;
    UsesLayer: Boolean;
    LayerAlpha: Single;
    RotateRad: Single;
    HasBackdropBlur: Boolean;
    BlurSigma: Single;
    BlurTint: TColorLuni;
    ParentIdx: Integer;
    FirstChild: Integer;
    NextSibling: Integer;
  end;

  TMeasuredNode = record
    StableId: string;
    ElRef: TEl;
    SlotId: TSlotId;
    TargetRect: TRectLuni;
    ParentIdx: Integer;
    FirstChild: Integer;
    NextSibling: Integer;
  end;

  PTextLeafCtx = ^TTextLeafCtx;
  TTextLeafCtx = record
    El: TEl;
    TextSys: TLuniTextSystem;
  end;

  TLuniInputActionKind = (
    iakWindowKey,
    iakHoverChange,
    iakAnyPress,
    iakDeliverPress
  );

  TLuniInputAction = record
    Kind: TLuniInputActionKind;
    KeyEv: TLuniKeyEvent;
    NewHoverId: string;
    NodeStableId: string;
    PressX: Single;
    PressY: Single;
    AnyPressButton: TLuniPointerButton;
    AnyPressX: Single;
    AnyPressY: Single;
  end;

  TLuniWindowKeyProc = function(State: Pointer; const Ev: TLuniKeyEvent; var Tx: TLuniTx): Boolean;

  TLuniRuntime = class
  private
    FState: Pointer;
    FViewFn: TLuniViewFn;
    FViewportW: Single;
    FViewportH: Single;
    FEnv: TLuniEnv;
    FClock: Double;
    FNeedsCommit: Boolean;
    FHasCommittedOnce: Boolean;
    FLayoutStore: TLuniLayoutStore;
    FTextSys: TLuniTextSystem;
    FImageAtlas: TLuniImageAtlas;
    FTextLeafCtxs: array of TTextLeafCtx;
    FTextLeafCtxCount: Integer;
    FNodes: array of TRetainedNode;
    FScrolls: array of TScrollEntry;
    FInstances: TLuniInstanceArray;
    FPressedIdx: Integer;
    FHoveredId: string;
    FFocusedId: string;
    FActiveSpring: TSpring;
    FHasActiveSpring: Boolean;
    FPressing: Boolean;
    FCaptureIdx: Integer;
    FPressX: Single;
    FPressY: Single;
    FPointerX: Single;
    FPointerY: Single;
    FDragData: Single;
    FDragActive: Boolean;
    FPressButton: TLuniPointerButton;
    FClickCount: LongWord;
    FLastClickTime: Double;
    FLastClickX, FLastClickY: Single;
    FLastClickId: string;
    FForceInstantCommit: Boolean;
    FPointerDispatch: TLuniPointerDispatch;
    FActionQueue: array of TLuniInputAction;
    FOnWindowKey: TLuniWindowKeyProc;
    FActiveCursor: TLuniCursor;
    function ResolveCursorAt(Idx: Integer): TLuniCursor;

    procedure MeasureAndApply;
    procedure FlattenNode(El: TEl; const Path: string; ParentMeasuredIdx: Integer;
      var Measured: array of TMeasuredNode; var MeasuredCount: Integer; var SlotsUsed: Integer);
    function FindRetainedById(const StableId: string): Integer;
    function FindRetainedByKey(const Key: string): Integer;
    function FindRetainedByMatchedKey(const MKey: string): Integer;
    function TopModalNodeIdx: Integer;
    function IsNodeInSubtree(NodeIdx, AncestorIdx: Integer): Boolean;
    function FindScrollIndex(const StableId: string; CreateIfMissing: Boolean): Integer;
    function CurrentScrollY(const StableId: string): Single;
    procedure BuildInstances;
    procedure AppendNodeInstances(Idx: Integer; OffX, OffY, ClipX0, ClipY0, ClipX1, ClipY1: Single);
    procedure DumpNode(Idx, Depth: Integer; SL: TStringList);
    function HitTestInteractive(Idx: Integer; X, Y, OffX, OffY, ClipX0, ClipY0, ClipX1, ClipY1: Single;
      Mode: Integer): Integer;
    procedure CycleFocus(Reverse: Boolean);
    function NodeInteractive(Idx: Integer): Boolean;
    function NodeLocalRect(Idx: Integer; out NX, NY, NW, NH: Single): Boolean;
    procedure ApplyTx(const Tx: TLuniTx);
    procedure DispatchPress(Idx: Integer; PressX, PressY: Single);
    procedure DispatchDrag(Idx: Integer; const Phase: TLuniDragPhase; X, Y: Single;
      Cancelled: Boolean = False; Escaped: Boolean = False);
    procedure NotifyFocusChange(const NewFocusId: string);
    procedure NotifyHoverChange(const NewHoverId: string);
    procedure NotifyAnyPress(Btn: TLuniPointerButton; X, Y: Single);
    function NodeHasPressHandler(Idx: Integer): Boolean;
    procedure EnqueuePress(const NodeStableId: string; PressX, PressY: Single);
    procedure EnqueueHoverChange(const NewHoverId: string);
    procedure EnqueueAnyPress(Btn: TLuniPointerButton; X, Y: Single);
    procedure EnqueueWindowKey(const Ev: TLuniKeyEvent);
    procedure DrainActionQueue;
  public
    constructor Create(AState: Pointer; AViewFn: TLuniViewFn; ViewportW, ViewportH: Single; const AEnv: TLuniEnv);
    destructor Destroy; override;

    procedure MarkDirty;
    procedure SetViewport(W, H: Single);
    function HasActiveMotion: Boolean;
    procedure Frame(Dt: Double);
    function Find(const Key: string; out X, Y: Single): Boolean;
    function Presented(const Key: string; out R: TRectLuni): Boolean;
    function FindLayout(const Key: string; out R: TRectLuni): Boolean;
    function Cx: TLuniCx;
    procedure PointerMove(X, Y: Single);
    procedure PointerDown(X, Y: Single; Button: TLuniPointerButton = pbPrimary);
    procedure PointerUp(X, Y: Single; Button: TLuniPointerButton = pbPrimary);
    procedure PointerWheel(X, Y, DeltaX, DeltaY: Single);
    function KeyDown(const Ev: TLuniKeyEvent): Boolean;
    function KeyUp(const Ev: TLuniKeyEvent): Boolean;
    procedure DispatchFileDrop(const Files: TStringArray; X: Single = 0.0; Y: Single = 0.0);
    procedure SetFocus(const Key: string);
    function IsHovered(const Key: string): Boolean;
    function IsFocused(const Key: string): Boolean;
    function ScrollOffset(const Key: string): Single;
    function ScrollMax(const Key: string): Single;
    function DumpTree: string;
    function NodeCount: Integer;
    function NodeInfoAt(Idx: Integer; out Info: TLuniNodeSnapshot): Boolean;
    procedure RenderToPPM(const FilePath: string);
    function RenderToSnap(const FilePath: string): Boolean;
    function HasInputWaiting: Boolean;
    function StepImmediateInput: Boolean;
    procedure SetPointerDispatch(Mode: TLuniPointerDispatch);
    procedure SetWindowOnKey(Handler: TLuniWindowKeyProc);

    property ViewportW: Single read FViewportW;
    property ViewportH: Single read FViewportH;
    property Env: TLuniEnv read FEnv;
    property Clock: Double read FClock;
    property Instances: TLuniInstanceArray read FInstances;
    property TextSystem: TLuniTextSystem read FTextSys;
    property ImageAtlas: TLuniImageAtlas read FImageAtlas;
    property HoveredId: string read FHoveredId;
    property FocusedId: string read FFocusedId;
    property ActiveCursor: TLuniCursor read FActiveCursor;
    property Pressing: Boolean read FPressing;
    property PointerDispatch: TLuniPointerDispatch read FPointerDispatch;
  end;

function DefaultEnv: TLuniEnv;

implementation

const
  HIT_PRESS     = 0;
  HIT_HOVER     = 1;
  HIT_SCROLL    = 2;
  HIT_MOVE      = 3;
  HIT_SECONDARY = 4;
  HIT_MIDDLE    = 5;

function DefaultEnv: TLuniEnv;
begin
  Result.SystemDark := True;
  Result.Scale := 2.0;
end;

procedure TextLeafMeasure(NodeId: TSlotId; UserData: Pointer; MaxWidth: Single; out OutW, OutH: Single);
var
  Ctx: PTextLeafCtx;
  EffMax: Single;
  Res: TTextLayoutResult;
begin
  Ctx := PTextLeafCtx(UserData);
  EffMax := -1.0;
  if Ctx^.El.WrapText then
  begin
    if Ctx^.El.MaxTextWidth > 0.0 then EffMax := Ctx^.El.MaxTextWidth
    else if MaxWidth > 0.0 then EffMax := MaxWidth;
  end
  else if Ctx^.El.MaxTextWidth > 0.0 then
    EffMax := Ctx^.El.MaxTextWidth;

  Res := Ctx^.TextSys.MeasureText(Ctx^.El.TextStr, Ctx^.El.TextStyle, EffMax);
  OutW := Res.Width;
  OutH := Res.Height;
end;

constructor TLuniRuntime.Create(AState: Pointer; AViewFn: TLuniViewFn; ViewportW, ViewportH: Single; const AEnv: TLuniEnv);
begin
  inherited Create;
  FState := AState;
  FViewFn := AViewFn;
  FViewportW := ViewportW;
  FViewportH := ViewportH;
  FEnv := AEnv;
  if FEnv.Scale <= 0.0 then FEnv.Scale := 1.0;
  FClock := 0.0;
  FNeedsCommit := True;
  FHasCommittedOnce := False;
  FPressedIdx := -1;
  FHoveredId := '';
  FFocusedId := '';
  FPressing := False;
  FCaptureIdx := -1;
  FDragActive := False;
  FForceInstantCommit := False;
  SetLength(FActionQueue, 0);
  FOnWindowKey := nil;
  FPointerDispatch := DefaultPointerDispatch;
  FPointerDispatch := ResolvePointerDispatch(FPointerDispatch,
    GetEnvironmentVariable(LUNI_POINTER_DISPATCH_ENV));
  FLayoutStore := TLuniLayoutStore.Create;
  FTextSys := TLuniTextSystem.Create;
  FImageAtlas := TLuniImageAtlas.Create;
end;

destructor TLuniRuntime.Destroy;
begin
  FImageAtlas.Free;
  FTextSys.Free;
  FLayoutStore.Free;
  inherited Destroy;
end;

procedure TLuniRuntime.MarkDirty;
begin
  FNeedsCommit := True;
end;

procedure TLuniRuntime.SetViewport(W, H: Single);
begin
  if (Abs(FViewportW - W) > 0.1) or (Abs(FViewportH - H) > 0.1) then
  begin
    FViewportW := Max(1.0, W);
    FViewportH := Max(1.0, H);
    FNeedsCommit := True;
  end;
end;

function TLuniRuntime.HasActiveMotion: Boolean;
var
  I: Integer;
begin
  if FNeedsCommit then Exit(True);
  for I := 0 to High(FNodes) do
  begin
    if not TrackIsSettled(FNodes[I].TrackX, FClock) then Exit(True);
    if not TrackIsSettled(FNodes[I].TrackY, FClock) then Exit(True);
    if not TrackIsSettled(FNodes[I].TrackW, FClock) then Exit(True);
    if not TrackIsSettled(FNodes[I].TrackH, FClock) then Exit(True);
    if not TrackIsSettled(FNodes[I].TrackRadius, FClock) then Exit(True);
    if not TrackColorSettled(FNodes[I].TrackFill, FClock) then Exit(True);
    if (FNodes[I].LiveOpacityPtr <> nil) and FNodes[I].LiveOpacityPtr^.Dirty then Exit(True);
    if (FNodes[I].LiveOffsetXPtr <> nil) and FNodes[I].LiveOffsetXPtr^.Dirty then Exit(True);
    if (FNodes[I].LiveOffsetYPtr <> nil) and FNodes[I].LiveOffsetYPtr^.Dirty then Exit(True);
  end;
  for I := 0 to High(FScrolls) do
    if not TrackIsSettled(FScrolls[I].TrackY, FClock) then Exit(True);
  Result := False;
end;

function TLuniRuntime.FindRetainedById(const StableId: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FNodes) do
    if FNodes[I].StableId = StableId then Exit(I);
  Result := -1;
end;

function TLuniRuntime.FindRetainedByKey(const Key: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FNodes) do
    if FNodes[I].Key = Key then Exit(I);
  Result := -1;
end;

function TLuniRuntime.FindRetainedByMatchedKey(const MKey: string): Integer;
var
  I: Integer;
begin
  if MKey = '' then Exit(-1);
  for I := 0 to High(FNodes) do
    if FNodes[I].MatchedKey = MKey then Exit(I);
  Result := -1;
end;

function TLuniRuntime.TopModalNodeIdx: Integer;
var
  I: Integer;
begin
  for I := High(FNodes) downto 0 do
    if FNodes[I].IsModal then Exit(I);
  Result := -1;
end;

function TLuniRuntime.IsNodeInSubtree(NodeIdx, AncestorIdx: Integer): Boolean;
var
  Cur: Integer;
begin
  if AncestorIdx < 0 then Exit(True);
  Cur := NodeIdx;
  while Cur >= 0 do
  begin
    if Cur = AncestorIdx then Exit(True);
    Cur := FNodes[Cur].ParentIdx;
  end;
  Result := False;
end;

function TLuniRuntime.FindScrollIndex(const StableId: string; CreateIfMissing: Boolean): Integer;
var
  I, N: Integer;
begin
  for I := 0 to High(FScrolls) do
    if FScrolls[I].StableId = StableId then Exit(I);
  if not CreateIfMissing then Exit(-1);
  N := Length(FScrolls);
  SetLength(FScrolls, N + 1);
  FScrolls[N] := Default(TScrollEntry);
  FScrolls[N].StableId := StableId;
  TrackSetScalar(FScrolls[N].TrackY, 0.0);
  Result := N;
end;

function TLuniRuntime.CurrentScrollY(const StableId: string): Single;
var
  Idx: Integer;
  Vel: Single;
begin
  Idx := FindScrollIndex(StableId, False);
  if Idx < 0 then Exit(0.0);
  Result := TrackSampleScalar(FScrolls[Idx].TrackY, FClock, Vel);
end;

procedure TLuniRuntime.FlattenNode(El: TEl; const Path: string; ParentMeasuredIdx: Integer;
  var Measured: array of TMeasuredNode; var MeasuredCount: Integer; var SlotsUsed: Integer);
var
  MyIdx, I, ChildMIdx, PrevChildMIdx, CtxIdx: Integer;
  MyId, ChildPath: string;
  Slot: TSlotId;
  ChildSlots: array of TSlotId;
  EffStyle: TCompactStyle;
begin
  MyIdx := MeasuredCount;
  Inc(MeasuredCount);
  if El.KeyStr <> '' then MyId := 'k:' + El.KeyStr
  else MyId := 'p:' + Path;

  Measured[MyIdx] := Default(TMeasuredNode);
  Measured[MyIdx].StableId := MyId;
  Measured[MyIdx].ElRef := El;
  Measured[MyIdx].ParentIdx := ParentMeasuredIdx;
  Measured[MyIdx].FirstChild := -1;
  Measured[MyIdx].NextSibling := -1;

  if El.HasMotion then
  begin
    FActiveSpring := El.MotionSpring;
    FHasActiveSpring := True;
  end;

  PrevChildMIdx := -1;
  SetLength(ChildSlots, El.ChildCount);
  for I := 0 to El.ChildCount - 1 do
  begin
    ChildPath := Path + '/' + IntToStr(I);
    ChildMIdx := MeasuredCount;
    FlattenNode(El.ChildAt(I), ChildPath, MyIdx, Measured, MeasuredCount, SlotsUsed);
    ChildSlots[I] := Measured[ChildMIdx].SlotId;
    if PrevChildMIdx < 0 then Measured[MyIdx].FirstChild := ChildMIdx
    else Measured[PrevChildMIdx].NextSibling := ChildMIdx;
    PrevChildMIdx := ChildMIdx;
  end;

  EffStyle := El.Style;
  if (ParentMeasuredIdx >= 0) and Measured[ParentMeasuredIdx].ElRef.IsScrollY then
    EffStyle.FlexShrink := 0.0;

  if (El.Kind = ekText) and (El.ChildCount = 0) then
  begin
    CtxIdx := FTextLeafCtxCount;
    Inc(FTextLeafCtxCount);
    FTextLeafCtxs[CtxIdx].El := El;
    FTextLeafCtxs[CtxIdx].TextSys := FTextSys;
    Slot := FLayoutStore.NewLeaf(EffStyle, @TextLeafMeasure, @FTextLeafCtxs[CtxIdx]);
  end
  else if El.ChildCount = 0 then
    Slot := FLayoutStore.NewLeaf(EffStyle, nil, nil)
  else
    Slot := FLayoutStore.NewWithChildren(EffStyle, ChildSlots);

  Measured[MyIdx].SlotId := Slot;
  Inc(SlotsUsed);
end;

function CountElNodes(El: TEl): Integer;
var
  I: Integer;
begin
  Result := 1;
  for I := 0 to El.ChildCount - 1 do
    Result := Result + CountElNodes(El.ChildAt(I));
end;

procedure TLuniRuntime.MeasureAndApply;
var
  RootEl, El: TEl;
  TotalNodes, MeasuredCount, SlotsUsed, I, OldIdx, MatchIdx, CurPar, ChildIdx, SIdx: Integer;
  Measured: array of TMeasuredNode;
  NewNodes: array of TRetainedNode;
  Box: TBoxLayout;
  EffMotion: TSpring;
  EffFill: TColorLuni;
  Instant, MatchedInherited: Boolean;
  ContentBottom, OldWinX, OldWinY, ParX, ParY, OldW, OldH, TmpVel: Single;
begin
  RootEl := FViewFn(FState);
  try
    TotalNodes := CountElNodes(RootEl);
    SetLength(Measured, TotalNodes);
    SetLength(FTextLeafCtxs, TotalNodes);
    FTextLeafCtxCount := 0;
    MeasuredCount := 0;
    SlotsUsed := 0;
    FLayoutStore.Clear;
    FHasActiveSpring := False;
    FActiveSpring := SpringNone;

    FlattenNode(RootEl, '0', -1, Measured, MeasuredCount, SlotsUsed);
    FLayoutStore.ComputeLayout(Measured[0].SlotId, FViewportW, FViewportH);

    for I := 0 to MeasuredCount - 1 do
    begin
      Box := FLayoutStore.GetLayout(Measured[I].SlotId);
      Measured[I].TargetRect := RectLuni(Box.X, Box.Y, Box.W, Box.H);
    end;

    SetLength(NewNodes, MeasuredCount);
    for I := 0 to MeasuredCount - 1 do
    begin
      El := Measured[I].ElRef;
      NewNodes[I] := Default(TRetainedNode);
      NewNodes[I].StableId := Measured[I].StableId;
      NewNodes[I].Key := El.KeyStr;
      NewNodes[I].Role := El.RoleStr;
      NewNodes[I].Lbl := El.LabelStr;
      NewNodes[I].Text := El.TextStr;
      NewNodes[I].WrapText := El.WrapText;
      NewNodes[I].MaxTextWidth := El.MaxTextWidth;
      NewNodes[I].Kind := El.Kind;
      NewNodes[I].HasChecked := El.HasChecked;
      NewNodes[I].Checked := El.IsChecked;
      NewNodes[I].Focusable := El.IsFocusable and (not El.IsDisabled) and (not El.IsInert);
      NewNodes[I].Disabled := El.IsDisabled;
      NewNodes[I].Inert := El.IsInert;
      NewNodes[I].HasCursor := El.HasCursor;
      NewNodes[I].CursorKind := El.CursorKind;
      NewNodes[I].TooltipText := El.TooltipStr;
      NewNodes[I].BackgroundPress := El.BackgroundPress;
      NewNodes[I].PressOnDown := El.PressOnDownActive;
      NewNodes[I].HasFill := El.HasFill;
      NewNodes[I].HasHoverFill := El.HasHoverFill;
      NewNodes[I].HoverFill := El.HoverFillColor;
      NewNodes[I].HasPressFill := El.HasPressFill;
      NewNodes[I].PressFill := El.PressFillColor;
      EffFill := El.FillColor;
      if (not El.IsDisabled) and (not El.IsInert) then
      begin
        if FPressing and El.HasPressFill and (FPressedIdx >= 0) and
           (FPressedIdx <= High(FNodes)) and (FNodes[FPressedIdx].StableId = NewNodes[I].StableId) then
          EffFill := El.PressFillColor
        else if El.HasHoverFill and (FHoveredId = NewNodes[I].StableId) then
          EffFill := El.HoverFillColor;
      end;
      NewNodes[I].TargetFill := EffFill;
      NewNodes[I].HasGradient := El.HasGradient;
      NewNodes[I].GradTop := El.GradTop;
      NewNodes[I].GradBottom := El.GradBottom;
      NewNodes[I].HasRadial := El.HasRadial;
      NewNodes[I].RadialMode := El.RadialMode;
      NewNodes[I].RadialCX := El.RadialCX;
      NewNodes[I].RadialCY := El.RadialCY;
      NewNodes[I].RadialRX := El.RadialRX;
      NewNodes[I].RadialRY := El.RadialRY;
      NewNodes[I].RadialAngle := El.RadialAngle;
      NewNodes[I].RadialC0 := El.RadialC0;
      NewNodes[I].RadialC1 := El.RadialC1;
      NewNodes[I].HasHoverBorder := El.HasHoverBorder;
      NewNodes[I].HoverBorder := El.HoverBorderColor;
      NewNodes[I].HasPressBorder := El.HasPressBorder;
      NewNodes[I].PressBorder := El.PressBorderColor;
      NewNodes[I].BorderColor := El.BorderColor;
      if FPressing and El.HasPressBorder and (FPressedIdx >= 0) and
         (FPressedIdx <= High(FNodes)) and (FNodes[FPressedIdx].StableId = NewNodes[I].StableId) then
        NewNodes[I].BorderColor := El.PressBorderColor
      else if El.HasHoverBorder and (FHoveredId = NewNodes[I].StableId) then
        NewNodes[I].BorderColor := El.HoverBorderColor;
      NewNodes[I].BorderWidth := El.BorderWidth;
      NewNodes[I].HasDashedBorder := El.HasDashedBorder;
      NewNodes[I].DashLen := El.DashLen;
      NewNodes[I].GapLen := El.GapLen;
      NewNodes[I].DashPhase := El.DashPhase;
      NewNodes[I].TargetRadius := El.CornerRadius;
      NewNodes[I].OpacityVal := El.OpacityVal;
      NewNodes[I].HasShadow := El.HasShadow;
      NewNodes[I].ShadowOffsetY := El.ShadowOffsetY;
      NewNodes[I].ShadowSigma := El.ShadowSigma;
      NewNodes[I].ShadowColor := El.ShadowColor;
      NewNodes[I].HasInsetShadow := El.HasInsetShadow;
      NewNodes[I].InsetOX := El.InsetOX;
      NewNodes[I].InsetOY := El.InsetOY;
      NewNodes[I].InsetSigma := El.InsetSigma;
      NewNodes[I].InsetSpread := El.InsetSpread;
      NewNodes[I].InsetColor := El.InsetColor;
      NewNodes[I].HasShape := El.HasShape;
      NewNodes[I].ShapeData := El.ShapeData;
      NewNodes[I].ClipContent := El.IsClipped;
      NewNodes[I].ScrollY := El.IsScrollY;
      NewNodes[I].PadBottom := El.Style.Padding.Bottom;
      NewNodes[I].TextColor := El.TextColor;
      NewNodes[I].TextStyle := El.TextStyle;
      NewNodes[I].ImageSlotIdx := -1;
      if El.Kind = ekImage then
      begin
        NewNodes[I].ImageW := El.Pixels.Width;
        NewNodes[I].ImageH := El.Pixels.Height;
        NewNodes[I].ImageFit := El.ImageFit;
        NewNodes[I].ImageFilter := El.ImageFilter;
        NewNodes[I].ImageSlotIdx := FImageAtlas.Upload(El.Pixels);
      end;
      NewNodes[I].TargetRect := Measured[I].TargetRect;
      NewNodes[I].HasMotion := El.HasMotion;
      NewNodes[I].Motion := El.MotionSpring;
      NewNodes[I].OnPressProc := El.OnPressProc;
      NewNodes[I].OnPressMethod := El.OnPressMethod;
      NewNodes[I].OnPressTxProc := El.OnPressTxProc;
      NewNodes[I].OnPressTxMethod := El.OnPressTxMethod;
      NewNodes[I].OnKeyProc := El.OnKeyProc;
      NewNodes[I].OnKeyTxProc := El.OnKeyTxProc;
      NewNodes[I].OnKeyTxMethod := El.OnKeyTxMethod;
      NewNodes[I].OnDragProc := El.OnDragProc;
      NewNodes[I].OnDragMethod := El.OnDragMethod;
      NewNodes[I].OnFocusChangeProc := El.OnFocusChangeProc;
      NewNodes[I].OnFocusChangeMethod := El.OnFocusChangeMethod;
      NewNodes[I].OnDoublePressProc := El.OnDoublePressProc;
      NewNodes[I].OnSecondaryPressProc := El.OnSecondaryPressProc;
      NewNodes[I].OnMiddlePressProc := El.OnMiddlePressProc;
      NewNodes[I].OnHoverChangeProc := El.OnHoverChangeProc;
      NewNodes[I].OnPointerMoveProc := El.OnPointerMoveProc;
      NewNodes[I].OnAnyPressProc := El.OnAnyPressProc;
      NewNodes[I].OnScrollOffsetProc := El.OnScrollOffsetProc;
      NewNodes[I].OnPasteProc := El.OnPasteProc;
      NewNodes[I].OnEscapeProc := El.OnEscapeProc;
      NewNodes[I].OnFileDropProc := El.OnFileDropProc;
      NewNodes[I].OnKeyUpProc := El.OnKeyUpProc;
      NewNodes[I].MatchedKey := El.MatchedKeyStr;
      NewNodes[I].IsModal := El.IsModal;
      NewNodes[I].LiveOpacityPtr := El.LiveOpacityPtr;
      NewNodes[I].LiveOffsetXPtr := El.LiveOffsetXPtr;
      NewNodes[I].LiveOffsetYPtr := El.LiveOffsetYPtr;
      NewNodes[I].UsesLayer := El.UsesLayer;
      NewNodes[I].LayerAlpha := El.LayerAlphaVal;
      NewNodes[I].RotateRad := El.RotateRad;
      NewNodes[I].HasBackdropBlur := El.HasBackdropBlur;
      NewNodes[I].BlurSigma := El.BlurSigma;
      NewNodes[I].BlurTint := El.BlurTint;
      NewNodes[I].ParentIdx := Measured[I].ParentIdx;
      NewNodes[I].FirstChild := Measured[I].FirstChild;
      NewNodes[I].NextSibling := Measured[I].NextSibling;

      MatchedInherited := False;
      OldIdx := FindRetainedById(NewNodes[I].StableId);
      if OldIdx >= 0 then
      begin
        NewNodes[I].TrackX := FNodes[OldIdx].TrackX;
        NewNodes[I].TrackY := FNodes[OldIdx].TrackY;
        NewNodes[I].TrackW := FNodes[OldIdx].TrackW;
        NewNodes[I].TrackH := FNodes[OldIdx].TrackH;
        NewNodes[I].TrackRadius := FNodes[OldIdx].TrackRadius;
        NewNodes[I].TrackFill := FNodes[OldIdx].TrackFill;
      end
      else if NewNodes[I].MatchedKey <> '' then
      begin
        MatchIdx := FindRetainedByMatchedKey(NewNodes[I].MatchedKey);
        if MatchIdx >= 0 then
        begin
          OldWinX := 0.0;
          OldWinY := 0.0;
          CurPar := MatchIdx;
          while CurPar >= 0 do
          begin
            OldWinX := OldWinX + TrackSampleScalar(FNodes[CurPar].TrackX, FClock, TmpVel);
            OldWinY := OldWinY + TrackSampleScalar(FNodes[CurPar].TrackY, FClock, TmpVel);
            if (FNodes[CurPar].ParentIdx >= 0) and FNodes[FNodes[CurPar].ParentIdx].ScrollY then
              OldWinY := OldWinY - CurrentScrollY(FNodes[FNodes[CurPar].ParentIdx].StableId);
            CurPar := FNodes[CurPar].ParentIdx;
          end;
          OldW := TrackSampleScalar(FNodes[MatchIdx].TrackW, FClock, TmpVel);
          OldH := TrackSampleScalar(FNodes[MatchIdx].TrackH, FClock, TmpVel);

          ParX := 0.0;
          ParY := 0.0;
          CurPar := NewNodes[I].ParentIdx;
          while CurPar >= 0 do
          begin
            ParX := ParX + NewNodes[CurPar].TargetRect.X;
            ParY := ParY + NewNodes[CurPar].TargetRect.Y;
            if (NewNodes[CurPar].ParentIdx >= 0) and NewNodes[NewNodes[CurPar].ParentIdx].ScrollY then
              ParY := ParY - CurrentScrollY(NewNodes[NewNodes[CurPar].ParentIdx].StableId);
            CurPar := NewNodes[CurPar].ParentIdx;
          end;

          TrackSetScalar(NewNodes[I].TrackX, OldWinX - ParX);
          TrackSetScalar(NewNodes[I].TrackY, OldWinY - ParY);
          TrackSetScalar(NewNodes[I].TrackW, OldW);
          TrackSetScalar(NewNodes[I].TrackH, OldH);
          TrackSetScalar(NewNodes[I].TrackRadius, TrackSampleScalar(FNodes[MatchIdx].TrackRadius, FClock, TmpVel));
          NewNodes[I].TrackFill := FNodes[MatchIdx].TrackFill;
          MatchedInherited := True;
        end;
      end;

      if El.HasMotion then EffMotion := El.MotionSpring
      else if FHasActiveSpring then EffMotion := FActiveSpring
      else if MatchedInherited then EffMotion := SpringSnappy
      else EffMotion := SpringNone;

      Instant := (not FHasCommittedOnce) or FForceInstantCommit;
      TrackAnimateScalar(NewNodes[I].TrackX, NewNodes[I].TargetRect.X, EffMotion, FClock, Instant);
      TrackAnimateScalar(NewNodes[I].TrackY, NewNodes[I].TargetRect.Y, EffMotion, FClock, Instant);
      TrackAnimateScalar(NewNodes[I].TrackW, NewNodes[I].TargetRect.W, EffMotion, FClock, Instant);
      TrackAnimateScalar(NewNodes[I].TrackH, NewNodes[I].TargetRect.H, EffMotion, FClock, Instant);
      TrackAnimateScalar(NewNodes[I].TrackRadius, NewNodes[I].TargetRadius, EffMotion, FClock, Instant);
      TrackAnimateColor(NewNodes[I].TrackFill, NewNodes[I].TargetFill, EffMotion, FClock, Instant);
    end;

    { Compute scroll limits for ScrollY nodes }
    for I := 0 to MeasuredCount - 1 do
    begin
      if not NewNodes[I].ScrollY then Continue;
      ContentBottom := 0.0;
      ChildIdx := NewNodes[I].FirstChild;
      while ChildIdx >= 0 do
      begin
        ContentBottom := Max(ContentBottom,
          NewNodes[ChildIdx].TargetRect.Y + NewNodes[ChildIdx].TargetRect.H);
        ChildIdx := NewNodes[ChildIdx].NextSibling;
      end;
      ContentBottom := ContentBottom + NewNodes[I].PadBottom;
      SIdx := FindScrollIndex(NewNodes[I].StableId, True);
      FScrolls[SIdx].MaxY := Max(0.0, ContentBottom - NewNodes[I].TargetRect.H);
      if FScrolls[SIdx].TargetY > FScrolls[SIdx].MaxY then
      begin
        FScrolls[SIdx].TargetY := FScrolls[SIdx].MaxY;
        TrackSetScalar(FScrolls[SIdx].TrackY, FScrolls[SIdx].TargetY);
      end;
    end;

    FNodes := NewNodes;
    FHasCommittedOnce := True;
    FForceInstantCommit := False;
    FNeedsCommit := False;
  finally
    RootEl.Free;
  end;
end;

procedure TLuniRuntime.AppendNodeInstances(Idx: Integer; OffX, OffY, ClipX0, ClipY0, ClipX1, ClipY1: Single);
var
  Vel, X, Y, W, H, R, Scale, CharW, CharH, GX, EffMax, EffAlpha: Single;
  CX0, CY0, CX1, CY1, ChildOffY: Single;
  FillC, BdrC, TxtC, ShdC, GradC0, GradC1, RadC0, RadC1, InsC: TColorLuni;
  Inst: TLuniInstance;
  ChildIdx, K, Len: Integer;
  PosText: TPositionedText;
  GEntry: TGlyphEntry;
  NodeF4, ImgF4: TRectF4;
  Slot: TImageAtlasSlot;
  OpIdx, J, PtLen: Integer;
  SX, SY: Single;
  Op: TShapeOp;
  Tris: TTriangleArray;
  CombVerts: TPoint2fArray;
  OpCol: TColorLuni;
  P0, P1: TPoint2f;
  LayerEmitted: Boolean;
begin
  Scale := FEnv.Scale;
  X := OffX + TrackSampleScalar(FNodes[Idx].TrackX, FClock, Vel);
  Y := OffY + TrackSampleScalar(FNodes[Idx].TrackY, FClock, Vel);
  if FNodes[Idx].LiveOffsetXPtr <> nil then
    X := X + LiveFloatGet(FNodes[Idx].LiveOffsetXPtr^);
  if FNodes[Idx].LiveOffsetYPtr <> nil then
    Y := Y + LiveFloatGet(FNodes[Idx].LiveOffsetYPtr^);
  W := TrackSampleScalar(FNodes[Idx].TrackW, FClock, Vel);
  H := TrackSampleScalar(FNodes[Idx].TrackH, FClock, Vel);
  R := TrackSampleScalar(FNodes[Idx].TrackRadius, FClock, Vel);
  EffAlpha := FNodes[Idx].OpacityVal;
  if FNodes[Idx].LiveOpacityPtr <> nil then
    EffAlpha := EffAlpha * LiveFloatGet(FNodes[Idx].LiveOpacityPtr^);
  if EffAlpha < 0.0 then EffAlpha := 0.0 else if EffAlpha > 1.0 then EffAlpha := 1.0;

  LayerEmitted := FNodes[Idx].UsesLayer;
  if LayerEmitted then
  begin
    Inst := MakeLayerStartInstance(
      X * Scale, Y * Scale, W * Scale, H * Scale,
      FNodes[Idx].LayerAlpha, FNodes[Idx].RotateRad,
      (X + W * 0.5) * Scale, (Y + H * 0.5) * Scale,
      ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
    );
    Len := Length(FInstances);
    SetLength(FInstances, Len + 1);
    FInstances[Len] := Inst;
  end;

  FillC := TrackSampleColor(FNodes[Idx].TrackFill, FClock);
  FillC.A := FillC.A * EffAlpha;
  BdrC := FNodes[Idx].BorderColor; BdrC.A := BdrC.A * EffAlpha;
  TxtC := FNodes[Idx].TextColor; TxtC.A := TxtC.A * EffAlpha;
  ShdC := FNodes[Idx].ShadowColor; ShdC.A := ShdC.A * EffAlpha;
  GradC0 := FNodes[Idx].GradTop; GradC0.A := GradC0.A * EffAlpha;
  GradC1 := FNodes[Idx].GradBottom; GradC1.A := GradC1.A * EffAlpha;
  RadC0 := FNodes[Idx].RadialC0; RadC0.A := RadC0.A * EffAlpha;
  RadC1 := FNodes[Idx].RadialC1; RadC1.A := RadC1.A * EffAlpha;
  InsC := FNodes[Idx].InsetColor; InsC.A := InsC.A * EffAlpha;

  if FNodes[Idx].HasShadow and (ShdC.A > 0.001) then
  begin
    Inst := MakeShadowInstance(
      X * Scale, (Y + FNodes[Idx].ShadowOffsetY) * Scale, W * Scale, H * Scale,
      R * Scale, FNodes[Idx].ShadowSigma * Scale, ShdC,
      ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
    );
    Len := Length(FInstances);
    SetLength(FInstances, Len + 1);
    FInstances[Len] := Inst;
  end;

  if FNodes[Idx].HasBackdropBlur then
  begin
    Inst := MakeBackdropBlurInstance(
      X * Scale, Y * Scale, W * Scale, H * Scale, R * Scale,
      FNodes[Idx].BlurSigma * Scale,
      LuniRgba(FNodes[Idx].BlurTint.R, FNodes[Idx].BlurTint.G, FNodes[Idx].BlurTint.B, FNodes[Idx].BlurTint.A * EffAlpha),
      ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
    );
    Len := Length(FInstances);
    SetLength(FInstances, Len + 1);
    FInstances[Len] := Inst;
  end;

  if FNodes[Idx].HasRadial then
  begin
    Inst := MakeRadialGradientInstance(
      X * Scale, Y * Scale, W * Scale, H * Scale, R * Scale,
      FNodes[Idx].RadialCX * Scale, FNodes[Idx].RadialCY * Scale,
      FNodes[Idx].RadialRX * Scale, FNodes[Idx].RadialRY * Scale,
      FNodes[Idx].RadialMode, FNodes[Idx].RadialAngle,
      RadC0, RadC1,
      ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
    );
    Len := Length(FInstances);
    SetLength(FInstances, Len + 1);
    FInstances[Len] := Inst;
  end
  else if FNodes[Idx].HasGradient then
  begin
    Inst := MakeGradientInstance(
      X * Scale, Y * Scale, W * Scale, H * Scale, R * Scale,
      GradC0, GradC1,
      BdrC, FNodes[Idx].BorderWidth * Scale,
      ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
    );
    Len := Length(FInstances);
    SetLength(FInstances, Len + 1);
    FInstances[Len] := Inst;
  end
  else if (FNodes[Idx].HasFill and (FillC.A > 0.001)) or
          ((FNodes[Idx].BorderWidth > 0.0) and (not FNodes[Idx].HasDashedBorder)) then
  begin
    if FNodes[Idx].HasDashedBorder then
      Inst := MakeRectInstance(
        X * Scale, Y * Scale, W * Scale, H * Scale, R * Scale,
        FillC, COLOR_TRANSPARENT, 0.0,
        ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
      )
    else
      Inst := MakeRectInstance(
        X * Scale, Y * Scale, W * Scale, H * Scale, R * Scale,
        FillC, BdrC, FNodes[Idx].BorderWidth * Scale,
        ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
      );
    Len := Length(FInstances);
    SetLength(FInstances, Len + 1);
    FInstances[Len] := Inst;
  end;

  if FNodes[Idx].HasDashedBorder and (FNodes[Idx].BorderWidth > 0.0) then
  begin
    Inst := MakeDashedBorderInstance(
      X * Scale, Y * Scale, W * Scale, H * Scale, R * Scale,
      FNodes[Idx].BorderWidth * Scale,
      FNodes[Idx].DashLen * Scale, FNodes[Idx].GapLen * Scale, FNodes[Idx].DashPhase * Scale,
      BdrC, BdrC,
      ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
    );
    Len := Length(FInstances);
    SetLength(FInstances, Len + 1);
    FInstances[Len] := Inst;
  end;

  if FNodes[Idx].HasInsetShadow and (InsC.A > 0.001) then
  begin
    Inst := MakeInsetShadowInstance(
      X * Scale, Y * Scale, W * Scale, H * Scale, R * Scale,
      FNodes[Idx].InsetOX * Scale, FNodes[Idx].InsetOY * Scale,
      FNodes[Idx].InsetSigma * Scale, FNodes[Idx].InsetSpread * Scale,
      InsC,
      ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
    );
    Len := Length(FInstances);
    SetLength(FInstances, Len + 1);
    FInstances[Len] := Inst;
  end;

  if FNodes[Idx].HasShape then
  begin
    if FNodes[Idx].ShapeData.HasViewBox and
       (FNodes[Idx].ShapeData.ViewBoxW > 0.0) and
       (FNodes[Idx].ShapeData.ViewBoxH > 0.0) then
    begin
      SX := (W / FNodes[Idx].ShapeData.ViewBoxW) * Scale;
      SY := (H / FNodes[Idx].ShapeData.ViewBoxH) * Scale;
    end
    else
    begin
      SX := Scale;
      SY := Scale;
    end;
    for OpIdx := 0 to High(FNodes[Idx].ShapeData.Ops) do
    begin
      Op := FNodes[Idx].ShapeData.Ops[OpIdx];
      OpCol := LuniRgba(Op.Color.R, Op.Color.G, Op.Color.B, Op.Color.A * EffAlpha);
      case Op.Kind of
        sokRect:
          begin
            Inst := MakeRectInstance(
              X * Scale + Op.RectX * SX, Y * Scale + Op.RectY * SY,
              Op.RectW * SX, Op.RectH * SY, Op.RectRadius * Scale,
              OpCol, COLOR_TRANSPARENT, 0.0,
              ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
            );
            Len := Length(FInstances);
            SetLength(FInstances, Len + 1);
            FInstances[Len] := Inst;
          end;
        sokStroke:
          begin
            PtLen := Length(Op.Points);
            if PtLen >= 2 then
            begin
              for J := 0 to PtLen - 2 do
              begin
                P0 := Op.Points[J];
                P1 := Op.Points[J + 1];
                Inst := MakeSegmentInstance(
                  X * Scale + P0.X * SX, Y * Scale + P0.Y * SY,
                  X * Scale + P1.X * SX, Y * Scale + P1.Y * SY,
                  Op.Width * Scale, Op.Cap = lcRound, OpCol,
                  ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
                );
                Len := Length(FInstances);
                SetLength(FInstances, Len + 1);
                FInstances[Len] := Inst;
              end;
              if Op.Closed and (PtLen >= 3) then
              begin
                P0 := Op.Points[PtLen - 1];
                P1 := Op.Points[0];
                Inst := MakeSegmentInstance(
                  X * Scale + P0.X * SX, Y * Scale + P0.Y * SY,
                  X * Scale + P1.X * SX, Y * Scale + P1.Y * SY,
                  Op.Width * Scale, Op.Cap = lcRound, OpCol,
                  ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
                );
                Len := Length(FInstances);
                SetLength(FInstances, Len + 1);
                FInstances[Len] := Inst;
              end;
            end;
          end;
        sokFill:
          begin
            if Length(Op.Holes) > 0 then
            begin
              Tris := TriangulatePolygonWithHoles(Op.Points, Op.Holes, CombVerts);
              for J := 0 to High(Tris) do
              begin
                Inst := MakeTriangleInstance(
                  X * Scale + CombVerts[Tris[J].I0].X * SX, Y * Scale + CombVerts[Tris[J].I0].Y * SY,
                  X * Scale + CombVerts[Tris[J].I1].X * SX, Y * Scale + CombVerts[Tris[J].I1].Y * SY,
                  X * Scale + CombVerts[Tris[J].I2].X * SX, Y * Scale + CombVerts[Tris[J].I2].Y * SY,
                  Tris[J].AaMask, OpCol,
                  ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
                );
                Len := Length(FInstances);
                SetLength(FInstances, Len + 1);
                FInstances[Len] := Inst;
              end;
            end
            else
            begin
              Tris := TriangulatePolygon(Op.Points);
              for J := 0 to High(Tris) do
              begin
                Inst := MakeTriangleInstance(
                  X * Scale + Op.Points[Tris[J].I0].X * SX, Y * Scale + Op.Points[Tris[J].I0].Y * SY,
                  X * Scale + Op.Points[Tris[J].I1].X * SX, Y * Scale + Op.Points[Tris[J].I1].Y * SY,
                  X * Scale + Op.Points[Tris[J].I2].X * SX, Y * Scale + Op.Points[Tris[J].I2].Y * SY,
                  Tris[J].AaMask, OpCol,
                  ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
                );
                Len := Length(FInstances);
                SetLength(FInstances, Len + 1);
                FInstances[Len] := Inst;
              end;
            end;
          end;
      end;
    end;
  end;

  if (FNodes[Idx].Kind = ekImage) and (FNodes[Idx].ImageSlotIdx >= 0) then
  begin
    Slot := FImageAtlas.GetSlot(FNodes[Idx].ImageSlotIdx);
    if Slot.Valid then
    begin
      NodeF4[0] := X * Scale; NodeF4[1] := Y * Scale;
      NodeF4[2] := W * Scale; NodeF4[3] := H * Scale;
      ImgF4 := ImageRect(NodeF4, FNodes[Idx].ImageW, FNodes[Idx].ImageH,
        FNodes[Idx].ImageFit, SurfacePlaceCentred);
      Inst := MakeImageInstance(
        ImgF4[0], ImgF4[1], ImgF4[2], ImgF4[3], R * Scale,
        FNodes[Idx].ImageSlotIdx,
        Slot.X, Slot.Y, Slot.W, Slot.H,
        FNodes[Idx].ImageFilter, EffAlpha,
        Max(ClipX0 * Scale, NodeF4[0]), Max(ClipY0 * Scale, NodeF4[1]),
        Min(ClipX1 * Scale, NodeF4[0] + NodeF4[2]), Min(ClipY1 * Scale, NodeF4[1] + NodeF4[3])
      );
      Len := Length(FInstances);
      SetLength(FInstances, Len + 1);
      FInstances[Len] := Inst;
    end;
  end
  else if (FNodes[Idx].Kind = ekText) and (FNodes[Idx].Text <> '') then
  begin
    if FTextSys.FreeTypeReady then
    begin
      EffMax := -1.0;
      if FNodes[Idx].WrapText then
      begin
        if FNodes[Idx].MaxTextWidth > 0.0 then EffMax := FNodes[Idx].MaxTextWidth
        else if W > 0.0 then EffMax := W;
      end
      else if FNodes[Idx].MaxTextWidth > 0.0 then
        EffMax := FNodes[Idx].MaxTextWidth;

      PosText := FTextSys.LayoutPositioned(FNodes[Idx].Text, FNodes[Idx].TextStyle, Scale, EffMax);
      for K := 0 to High(PosText.Glyphs) do
      begin
        GEntry := FTextSys.GetGlyph(PosText.Glyphs[K].EntryIdx);
        Inst := MakeAtlasGlyphInstance(
          X * Scale + PosText.Glyphs[K].X,
          Y * Scale + PosText.Glyphs[K].Y,
          PosText.Glyphs[K].W,
          PosText.Glyphs[K].H,
          GEntry.AtlasX, GEntry.AtlasY, GEntry.Width, GEntry.Height,
          TxtC,
          ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
        );
        Len := Length(FInstances);
        SetLength(FInstances, Len + 1);
        FInstances[Len] := Inst;
      end;
    end
    else
    begin
      CharW := FNodes[Idx].TextStyle.Size * 0.56 * Scale;
      CharH := FNodes[Idx].TextStyle.Size * Scale;
      GX := X * Scale;
      for K := 1 to Length(FNodes[Idx].Text) do
      begin
        Inst := MakeGlyphInstance(
          GX, (Y + (H - FNodes[Idx].TextStyle.Size) * 0.5) * Scale,
          CharW * 0.85, CharH,
          Ord(FNodes[Idx].Text[K]),
          TxtC,
          ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
        );
        Len := Length(FInstances);
        SetLength(FInstances, Len + 1);
        FInstances[Len] := Inst;
        GX := GX + CharW;
      end;
    end;
  end;

  if FNodes[Idx].ClipContent then
  begin
    CX0 := Max(ClipX0, X);
    CY0 := Max(ClipY0, Y);
    CX1 := Min(ClipX1, X + W);
    CY1 := Min(ClipY1, Y + H);
  end
  else
  begin
    CX0 := ClipX0; CY0 := ClipY0; CX1 := ClipX1; CY1 := ClipY1;
  end;

  ChildOffY := Y;
  if FNodes[Idx].ScrollY then
    ChildOffY := Y - CurrentScrollY(FNodes[Idx].StableId);

  ChildIdx := FNodes[Idx].FirstChild;
  while ChildIdx >= 0 do
  begin
    AppendNodeInstances(ChildIdx, X, ChildOffY, CX0, CY0, CX1, CY1);
    ChildIdx := FNodes[ChildIdx].NextSibling;
  end;

  if LayerEmitted then
  begin
    Len := Length(FInstances);
    SetLength(FInstances, Len + 1);
    FInstances[Len] := MakeLayerEndInstance;
  end;
end;

procedure TLuniRuntime.BuildInstances;
var
  HIdx, Len: Integer;
  Tip: string;
  NX, NY, NW, NH, TW, TH, TX, TY, Scale: Single;
  Inst: TLuniInstance;
  PosTip: TPositionedText;
  GEntry: TGlyphEntry;
  K: Integer;
begin
  SetLength(FInstances, 0);
  if Length(FNodes) > 0 then
    AppendNodeInstances(0, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH);

  if (FHoveredId <> '') then
  begin
    HIdx := FindRetainedById(FHoveredId);
    if (HIdx >= 0) and (FNodes[HIdx].TooltipText <> '') and NodeLocalRect(HIdx, NX, NY, NW, NH) then
    begin
      Tip := FNodes[HIdx].TooltipText;
      Scale := FEnv.Scale;
      if Scale <= 0.0 then Scale := 1.0;
      TW := Max(48.0, Length(Tip) * 7.2 + 16.0);
      TH := 24.0;
      TX := EnsureRange(NX + (NW - TW) * 0.5, 4.0, Max(4.0, FViewportW - TW - 4.0));
      TY := NY - TH - 6.0;
      if TY < 4.0 then TY := NY + NH + 6.0;
      Inst := MakeRectInstance(TX * Scale, TY * Scale, TW * Scale, TH * Scale,
        4.0 * Scale, LuniRgba(0.08, 0.09, 0.11, 0.96),
        LuniRgba(0.30, 0.33, 0.40, 1.0), 1.0 * Scale,
        0.0, 0.0, FViewportW * Scale, FViewportH * Scale);
      Len := Length(FInstances);
      SetLength(FInstances, Len + 1);
      FInstances[Len] := Inst;
      if FTextSys.FreeTypeReady then
      begin
        PosTip := FTextSys.LayoutPositioned(Tip, TypeLabel, Scale, -1.0);
        for K := 0 to High(PosTip.Glyphs) do
        begin
          GEntry := FTextSys.GetGlyph(PosTip.Glyphs[K].EntryIdx);
          Inst := MakeAtlasGlyphInstance(
            (TX + 8.0) * Scale + PosTip.Glyphs[K].X,
            (TY + 5.0) * Scale + PosTip.Glyphs[K].Y,
            PosTip.Glyphs[K].W, PosTip.Glyphs[K].H,
            GEntry.AtlasX, GEntry.AtlasY, GEntry.Width, GEntry.Height,
            LuniRgba(0.96, 0.97, 0.99, 1.0),
            0.0, 0.0, FViewportW * Scale, FViewportH * Scale);
          Len := Length(FInstances);
          SetLength(FInstances, Len + 1);
          FInstances[Len] := Inst;
        end;
      end;
    end;
  end;
end;

procedure TLuniRuntime.Frame(Dt: Double);
var
  I: Integer;
begin
  if not PointerDispatchIsImmediate(FPointerDispatch) then
    DrainActionQueue;
  if Dt > 0.0 then
    FClock := FClock + Dt;
  if FNeedsCommit then
    MeasureAndApply;
  if Dt > 0.0 then
    for I := 0 to High(FNodes) do
    begin
      if FNodes[I].LiveOpacityPtr <> nil then
        LiveFloatStep(FNodes[I].LiveOpacityPtr^, Dt);
      if FNodes[I].LiveOffsetXPtr <> nil then
        LiveFloatStep(FNodes[I].LiveOffsetXPtr^, Dt);
      if FNodes[I].LiveOffsetYPtr <> nil then
        LiveFloatStep(FNodes[I].LiveOffsetYPtr^, Dt);
    end;
  BuildInstances;
end;

function TLuniRuntime.Presented(const Key: string; out R: TRectLuni): Boolean;
var
  Idx, Cur, Parent: Integer;
  Vel, X, Y: Single;
begin
  Idx := FindRetainedByKey(Key);
  if Idx < 0 then
  begin
    R := RectLuni(0, 0, 0, 0);
    Exit(False);
  end;
  X := 0.0; Y := 0.0;
  Cur := Idx;
  while Cur >= 0 do
  begin
    X := X + TrackSampleScalar(FNodes[Cur].TrackX, FClock, Vel);
    Y := Y + TrackSampleScalar(FNodes[Cur].TrackY, FClock, Vel);
    Parent := FNodes[Cur].ParentIdx;
    if (Parent >= 0) and FNodes[Parent].ScrollY then
      Y := Y - CurrentScrollY(FNodes[Parent].StableId);
    Cur := Parent;
  end;
  R.X := X;
  R.Y := Y;
  R.W := TrackSampleScalar(FNodes[Idx].TrackW, FClock, Vel);
  R.H := TrackSampleScalar(FNodes[Idx].TrackH, FClock, Vel);
  Result := True;
end;

function TLuniRuntime.Find(const Key: string; out X, Y: Single): Boolean;
var
  R: TRectLuni;
begin
  Result := Presented(Key, R);
  if Result then
  begin
    X := R.X + R.W * 0.5;
    Y := R.Y + R.H * 0.5;
  end
  else
  begin
    X := 0.0; Y := 0.0;
  end;
end;

function TLuniRuntime.FindLayout(const Key: string; out R: TRectLuni): Boolean;
var
  Idx, Cur, Parent: Integer;
  X, Y: Single;
begin
  Idx := FindRetainedByKey(Key);
  if Idx < 0 then
  begin
    R := RectLuni(0, 0, 0, 0);
    Exit(False);
  end;
  X := 0.0; Y := 0.0;
  Cur := Idx;
  while Cur >= 0 do
  begin
    X := X + FNodes[Cur].TargetRect.X;
    Y := Y + FNodes[Cur].TargetRect.Y;
    Parent := FNodes[Cur].ParentIdx;
    if (Parent >= 0) and FNodes[Parent].ScrollY then
      Y := Y - CurrentScrollY(FNodes[Parent].StableId);
    Cur := Parent;
  end;
  R.X := X;
  R.Y := Y;
  R.W := FNodes[Idx].TargetRect.W;
  R.H := FNodes[Idx].TargetRect.H;
  Result := True;
end;

function TLuniRuntime.Cx: TLuniCx;
begin
  Result.Runtime := Self;
  Result.ViewportW := FViewportW;
  Result.ViewportH := FViewportH;
  Result.Scale := FEnv.Scale;
  Result.SystemDark := FEnv.SystemDark;
  Result.Clock := FClock;
end;

function TLuniRuntime.NodeInteractive(Idx: Integer): Boolean;
begin
  if FNodes[Idx].Disabled or FNodes[Idx].Inert then Exit(False);
  Result :=
    Assigned(FNodes[Idx].OnPressProc) or Assigned(FNodes[Idx].OnPressMethod) or
    Assigned(FNodes[Idx].OnPressTxProc) or Assigned(FNodes[Idx].OnPressTxMethod) or
    Assigned(FNodes[Idx].OnDoublePressProc) or
    Assigned(FNodes[Idx].OnSecondaryPressProc) or
    Assigned(FNodes[Idx].OnMiddlePressProc) or
    Assigned(FNodes[Idx].OnDragProc) or Assigned(FNodes[Idx].OnDragMethod) or
    FNodes[Idx].Focusable;
end;

function TLuniRuntime.ResolveCursorAt(Idx: Integer): TLuniCursor;
var
  Cur: Integer;
begin
  Result := lcDefault;
  Cur := Idx;
  while Cur >= 0 do
  begin
    if FNodes[Cur].Disabled then Exit(lcNotAllowed);
    if FNodes[Cur].HasCursor then Exit(FNodes[Cur].CursorKind);
    if (Result = lcDefault) and (FNodes[Cur].Role = 'textinput') then Result := lcText;
    if (Result = lcDefault) and (Assigned(FNodes[Cur].OnPressProc) or Assigned(FNodes[Cur].OnPressMethod) or
        Assigned(FNodes[Cur].OnPressTxProc) or Assigned(FNodes[Cur].OnPressTxMethod)) then
      Result := lcPointer;
    Cur := FNodes[Cur].ParentIdx;
  end;
end;

function TLuniRuntime.NodeLocalRect(Idx: Integer; out NX, NY, NW, NH: Single): Boolean;
var
  Vel, X, Y: Single;
  Cur, Parent: Integer;
begin
  if (Idx < 0) or (Idx > High(FNodes)) then Exit(False);
  X := 0.0;
  Y := 0.0;
  Cur := Idx;
  while Cur >= 0 do
  begin
    X := X + TrackSampleScalar(FNodes[Cur].TrackX, FClock, Vel);
    Y := Y + TrackSampleScalar(FNodes[Cur].TrackY, FClock, Vel);
    Parent := FNodes[Cur].ParentIdx;
    if (Parent >= 0) and FNodes[Parent].ScrollY then
      Y := Y - CurrentScrollY(FNodes[Parent].StableId);
    Cur := Parent;
  end;
  NX := X;
  NY := Y;
  NW := TrackSampleScalar(FNodes[Idx].TrackW, FClock, Vel);
  NH := TrackSampleScalar(FNodes[Idx].TrackH, FClock, Vel);
  Result := True;
end;

procedure TLuniRuntime.ApplyTx(const Tx: TLuniTx);
begin
  if Tx.HasMotionSpring then
  begin
    FActiveSpring := Tx.MotionSpring;
    FHasActiveSpring := True;
  end;
  if TxSnaps(Tx) then
    FForceInstantCommit := True;
  if not Tx.LiveOnly then
    FNeedsCommit := True;
end;

procedure TLuniRuntime.DispatchPress(Idx: Integer; PressX, PressY: Single);
var
  Tx: TLuniTx;
begin
  if (Idx < 0) or (Idx > High(FNodes)) then Exit;
  TxReset(Tx, PressX, PressY, pbPrimary);
  if Assigned(FNodes[Idx].OnPressTxProc) then
  begin
    FNodes[Idx].OnPressTxProc(FState, Tx);
    ApplyTx(Tx);
    Exit;
  end;
  if Assigned(FNodes[Idx].OnPressTxMethod) then
  begin
    FNodes[Idx].OnPressTxMethod(FState, Tx);
    ApplyTx(Tx);
    Exit;
  end;
  if Assigned(FNodes[Idx].OnPressProc) then
  begin
    FNodes[Idx].OnPressProc(FState);
    FNeedsCommit := True;
  end
  else if Assigned(FNodes[Idx].OnPressMethod) then
  begin
    FNodes[Idx].OnPressMethod(FState);
    FNeedsCommit := True;
  end;
end;

procedure TLuniRuntime.DispatchDrag(Idx: Integer; const Phase: TLuniDragPhase; X, Y: Single;
  Cancelled, Escaped: Boolean);
var
  Drag: TLuniDrag;
  Tx: TLuniTx;
  NX, NY, NW, NH: Single;
begin
  if (Idx < 0) or (Idx > High(FNodes)) then Exit;
  if not Assigned(FNodes[Idx].OnDragProc) and not Assigned(FNodes[Idx].OnDragMethod) then Exit;
  if not NodeLocalRect(Idx, NX, NY, NW, NH) then Exit;

  Drag.Phase := Phase;
  Drag.X := X - NX;
  Drag.Y := Y - NY;
  Drag.W := NW;
  Drag.H := NH;
  Drag.StartX := FPressX - NX;
  Drag.StartY := FPressY - NY;
  Drag.Dx := X - FPressX;
  Drag.Dy := Y - FPressY;
  Drag.Data := FDragData;
  Drag.Clicks := FClickCount;
  Drag.Cancelled := Cancelled;
  Drag.Escaped := Escaped;

  TxReset(Tx, FPressX, FPressY, FPressButton);

  if Assigned(FNodes[Idx].OnDragProc) then
    FNodes[Idx].OnDragProc(FState, Drag, Tx)
  else
    FNodes[Idx].OnDragMethod(FState, Drag, Tx);

  FDragData := Drag.Data;
  ApplyTx(Tx);
end;

procedure TLuniRuntime.NotifyHoverChange(const NewHoverId: string);
var
  I: Integer;
  Tx: TLuniTx;
  WasHovered: Boolean;
begin
  for I := 0 to High(FNodes) do
  begin
    if not Assigned(FNodes[I].OnHoverChangeProc) then Continue;
    WasHovered := FNodes[I].StableId = FHoveredId;
    if WasHovered or (FNodes[I].StableId = NewHoverId) then
    begin
      TxReset(Tx, FPointerX, FPointerY, pbPrimary);
      FNodes[I].OnHoverChangeProc(FState, FNodes[I].StableId = NewHoverId, Tx);
      ApplyTx(Tx);
    end;
  end;
end;

procedure TLuniRuntime.NotifyAnyPress(Btn: TLuniPointerButton; X, Y: Single);
var
  I: Integer;
  NX, NY, NW, NH: Single;
  Ev: TLuniPointerEvent;
  Tx: TLuniTx;
begin
  for I := High(FNodes) downto 0 do
  begin
    if not Assigned(FNodes[I].OnAnyPressProc) then Continue;
    if not NodeLocalRect(I, NX, NY, NW, NH) then Continue;
    Ev.X := X - NX;
    Ev.Y := Y - NY;
    Ev.W := NW;
    Ev.H := NH;
    Ev.WindowX := X;
    Ev.WindowY := Y;
    Ev.Pressing := True;
    TxReset(Tx, X, Y, Btn);
    FNodes[I].OnAnyPressProc(FState, Btn, Ev, Tx);
    ApplyTx(Tx);
  end;
end;

function TLuniRuntime.NodeHasPressHandler(Idx: Integer): Boolean;
begin
  if (Idx < 0) or (Idx > High(FNodes)) then Exit(False);
  Result := Assigned(FNodes[Idx].OnPressProc) or Assigned(FNodes[Idx].OnPressMethod) or
    Assigned(FNodes[Idx].OnPressTxProc) or Assigned(FNodes[Idx].OnPressTxMethod);
end;

procedure TLuniRuntime.EnqueuePress(const NodeStableId: string; PressX, PressY: Single);
var
  N: Integer;
begin
  if NodeStableId = '' then Exit;
  N := Length(FActionQueue);
  SetLength(FActionQueue, N + 1);
  FActionQueue[N].Kind := iakDeliverPress;
  FActionQueue[N].NodeStableId := NodeStableId;
  FActionQueue[N].PressX := PressX;
  FActionQueue[N].PressY := PressY;
end;

procedure TLuniRuntime.EnqueueHoverChange(const NewHoverId: string);
var
  N: Integer;
begin
  if (Length(FActionQueue) > 0) and
     (FActionQueue[High(FActionQueue)].Kind = iakHoverChange) and
     (FActionQueue[High(FActionQueue)].NewHoverId = NewHoverId) then
    Exit;
  N := Length(FActionQueue);
  SetLength(FActionQueue, N + 1);
  FActionQueue[N].Kind := iakHoverChange;
  FActionQueue[N].NewHoverId := NewHoverId;
end;

procedure TLuniRuntime.EnqueueAnyPress(Btn: TLuniPointerButton; X, Y: Single);
var
  N: Integer;
begin
  N := Length(FActionQueue);
  SetLength(FActionQueue, N + 1);
  FActionQueue[N].Kind := iakAnyPress;
  FActionQueue[N].AnyPressButton := Btn;
  FActionQueue[N].AnyPressX := X;
  FActionQueue[N].AnyPressY := Y;
end;

procedure TLuniRuntime.EnqueueWindowKey(const Ev: TLuniKeyEvent);
var
  N: Integer;
begin
  N := Length(FActionQueue);
  SetLength(FActionQueue, N + 1);
  FActionQueue[N].Kind := iakWindowKey;
  FActionQueue[N].KeyEv := Ev;
end;

procedure TLuniRuntime.DrainActionQueue;
var
  Q: array of TLuniInputAction;
  I, Idx: Integer;
  Tx: TLuniTx;
begin
  if Length(FActionQueue) = 0 then Exit;
  Q := Copy(FActionQueue);
  SetLength(FActionQueue, 0);
  for I := 0 to High(Q) do
  begin
    case Q[I].Kind of
      iakWindowKey:
        if Assigned(FOnWindowKey) then
        begin
          TxReset(Tx, FPointerX, FPointerY, pbPrimary);
          FOnWindowKey(FState, Q[I].KeyEv, Tx);
          ApplyTx(Tx);
        end;
      iakHoverChange:
        if Q[I].NewHoverId <> FHoveredId then
        begin
          NotifyHoverChange(Q[I].NewHoverId);
          FHoveredId := Q[I].NewHoverId;
          FNeedsCommit := True;
        end;
      iakAnyPress:
        NotifyAnyPress(Q[I].AnyPressButton, Q[I].AnyPressX, Q[I].AnyPressY);
      iakDeliverPress:
        begin
          Idx := FindRetainedById(Q[I].NodeStableId);
          if Idx >= 0 then
            DispatchPress(Idx, Q[I].PressX, Q[I].PressY);
        end;
    end;
  end;
end;

function TLuniRuntime.HasInputWaiting: Boolean;
begin
  Result := Length(FActionQueue) > 0;
end;

function TLuniRuntime.StepImmediateInput: Boolean;
begin
  Result := HasInputWaiting;
  if PointerDispatchIsImmediate(FPointerDispatch) then
    DrainActionQueue;
end;

procedure TLuniRuntime.SetPointerDispatch(Mode: TLuniPointerDispatch);
begin
  FPointerDispatch := Mode;
end;

procedure TLuniRuntime.SetWindowOnKey(Handler: TLuniWindowKeyProc);
begin
  FOnWindowKey := Handler;
end;

procedure TLuniRuntime.NotifyFocusChange(const NewFocusId: string);
var
  I: Integer;
  Tx: TLuniTx;
  WasFocused: Boolean;
begin
  for I := 0 to High(FNodes) do
  begin
    if not Assigned(FNodes[I].OnFocusChangeProc) and
       not Assigned(FNodes[I].OnFocusChangeMethod) then
      Continue;
    WasFocused := FNodes[I].StableId = FFocusedId;
    if WasFocused or (FNodes[I].StableId = NewFocusId) then
    begin
      TxReset(Tx, FPointerX, FPointerY, pbPrimary);
      if Assigned(FNodes[I].OnFocusChangeProc) then
        FNodes[I].OnFocusChangeProc(FState, FNodes[I].StableId = NewFocusId, Tx)
      else
        FNodes[I].OnFocusChangeMethod(FState, FNodes[I].StableId = NewFocusId, Tx);
      ApplyTx(Tx);
    end;
  end;
end;

function TLuniRuntime.HitTestInteractive(Idx: Integer; X, Y, OffX, OffY,
  ClipX0, ClipY0, ClipX1, ClipY1: Single; Mode: Integer): Integer;
var
  Vel, NX, NY, NW, NH, CX0, CY0, CX1, CY1, ChildOffY: Single;
  ChildIdx, Hit, ModalIdx: Integer;
  Matches, InClip: Boolean;
begin
  Result := -1;
  if FNodes[Idx].Inert then Exit;
  if FNodes[Idx].Disabled and (Mode <> HIT_HOVER) then Exit;
  NX := OffX + TrackSampleScalar(FNodes[Idx].TrackX, FClock, Vel);
  NY := OffY + TrackSampleScalar(FNodes[Idx].TrackY, FClock, Vel);
  NW := TrackSampleScalar(FNodes[Idx].TrackW, FClock, Vel);
  NH := TrackSampleScalar(FNodes[Idx].TrackH, FClock, Vel);

  InClip := (X >= ClipX0) and (X <= ClipX1) and (Y >= ClipY0) and (Y <= ClipY1);
  if not InClip then Exit;

  if FNodes[Idx].ClipContent then
  begin
    CX0 := Max(ClipX0, NX); CY0 := Max(ClipY0, NY);
    CX1 := Min(ClipX1, NX + NW); CY1 := Min(ClipY1, NY + NH);
  end
  else
  begin
    CX0 := ClipX0; CY0 := ClipY0; CX1 := ClipX1; CY1 := ClipY1;
  end;

  ChildOffY := NY;
  if FNodes[Idx].ScrollY then
    ChildOffY := NY - CurrentScrollY(FNodes[Idx].StableId);

  ChildIdx := FNodes[Idx].FirstChild;
  while ChildIdx >= 0 do
  begin
    Hit := HitTestInteractive(ChildIdx, X, Y, NX, ChildOffY, CX0, CY0, CX1, CY1, Mode);
    if Hit >= 0 then Result := Hit;
    ChildIdx := FNodes[ChildIdx].NextSibling;
  end;
  if Result >= 0 then Exit;

  if (X >= NX) and (X <= NX + NW) and (Y >= NY) and (Y <= NY + NH) then
  begin
    case Mode of
      HIT_PRESS:
        Matches := NodeInteractive(Idx);
      HIT_HOVER:
        Matches := NodeInteractive(Idx) or FNodes[Idx].HasHoverFill or
                   FNodes[Idx].HasHoverBorder or Assigned(FNodes[Idx].OnHoverChangeProc) or
                   FNodes[Idx].HasCursor or (FNodes[Idx].TooltipText <> '');
      HIT_SCROLL:
        Matches := FNodes[Idx].ScrollY;
      HIT_MOVE:
        Matches := Assigned(FNodes[Idx].OnPointerMoveProc);
      HIT_SECONDARY:
        Matches := Assigned(FNodes[Idx].OnSecondaryPressProc);
      HIT_MIDDLE:
        Matches := Assigned(FNodes[Idx].OnMiddlePressProc);
    else
      Matches := False;
    end;
    if Matches then
    begin
      ModalIdx := TopModalNodeIdx;
      if (ModalIdx < 0) or IsNodeInSubtree(Idx, ModalIdx) then
        Result := Idx;
    end;
  end;
end;

procedure TLuniRuntime.PointerMove(X, Y: Single);
var
  HitIdx, MoveIdx: Integer;
  NewHover: string;
  NX, NY, NW, NH: Single;
  Ev: TLuniPointerEvent;
  Tx: TLuniTx;
begin
  if Length(FNodes) = 0 then Exit;
  FPointerX := X;
  FPointerY := Y;
  if FPressing and (FPressButton = pbPrimary) and (FCaptureIdx >= 0) and
     (Assigned(FNodes[FCaptureIdx].OnDragProc) or Assigned(FNodes[FCaptureIdx].OnDragMethod)) then
  begin
    FDragActive := True;
    DispatchDrag(FCaptureIdx, dpMove, X, Y);
    Exit;
  end;
  MoveIdx := HitTestInteractive(0, X, Y, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH, HIT_MOVE);
  if (MoveIdx >= 0) and NodeLocalRect(MoveIdx, NX, NY, NW, NH) then
  begin
    Ev.X := X - NX; Ev.Y := Y - NY; Ev.W := NW; Ev.H := NH;
    Ev.WindowX := X; Ev.WindowY := Y; Ev.Pressing := FPressing;
    TxReset(Tx, X, Y, FPressButton);
    FNodes[MoveIdx].OnPointerMoveProc(FState, Ev, Tx);
    ApplyTx(Tx);
  end;
  HitIdx := HitTestInteractive(0, X, Y, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH, HIT_HOVER);
  FActiveCursor := ResolveCursorAt(HitIdx);
  if HitIdx >= 0 then NewHover := FNodes[HitIdx].StableId else NewHover := '';
  if NewHover <> FHoveredId then
    EnqueueHoverChange(NewHover);
end;

procedure TLuniRuntime.PointerDown(X, Y: Single; Button: TLuniPointerButton);
var
  HitIdx, Mode: Integer;
  NewFocusId, HitId: string;
  WithinDist: Boolean;
begin
  if Length(FNodes) = 0 then
  begin
    FPressedIdx := -1;
    FCaptureIdx := -1;
    Exit;
  end;
  FPointerX := X;
  FPointerY := Y;
  FPressX := X;
  FPressY := Y;
  FPressButton := Button;
  FDragData := 0.0;
  FDragActive := False;
  FPressing := True;

  EnqueueAnyPress(Button, X, Y);

  case Button of
    pbSecondary: Mode := HIT_SECONDARY;
    pbMiddle: Mode := HIT_MIDDLE;
  else
    Mode := HIT_PRESS;
  end;
  HitIdx := HitTestInteractive(0, X, Y, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH, Mode);
  FPressedIdx := HitIdx;
  FCaptureIdx := HitIdx;
  if FNodes[0].HasPressFill or ((HitIdx >= 0) and (FNodes[HitIdx].HasPressFill or FNodes[HitIdx].HasPressBorder)) then
    FNeedsCommit := True;

  if Button <> pbPrimary then Exit;

  if HitIdx >= 0 then HitId := FNodes[HitIdx].StableId else HitId := '';
  WithinDist := (Abs(X - FLastClickX) <= 4.0) and (Abs(Y - FLastClickY) <= 4.0);
  if (HitId <> '') and (HitId = FLastClickId) and WithinDist and
     (FClock - FLastClickTime >= 0.0) and (FClock - FLastClickTime <= 0.4) then
    Inc(FClickCount)
  else
    FClickCount := 1;
  FLastClickId := HitId;
  FLastClickX := X;
  FLastClickY := Y;
  FLastClickTime := FClock;

  NewFocusId := FFocusedId;
  if HitIdx >= 0 then
  begin
    if FNodes[HitIdx].BackgroundPress then
      NewFocusId := FFocusedId
    else if FNodes[HitIdx].Focusable then
      NewFocusId := FNodes[HitIdx].StableId
    else if not (Assigned(FNodes[HitIdx].OnDragProc) or Assigned(FNodes[HitIdx].OnDragMethod)) then
      NewFocusId := '';
  end
  else
    NewFocusId := '';

  if NewFocusId <> FFocusedId then
  begin
    NotifyFocusChange(NewFocusId);
    FFocusedId := NewFocusId;
    FNeedsCommit := True;
  end;

  if HitIdx >= 0 then
  begin
    if Assigned(FNodes[HitIdx].OnDragProc) or Assigned(FNodes[HitIdx].OnDragMethod) then
      DispatchDrag(HitIdx, dpDown, X, Y)
    else if FNodes[HitIdx].PressOnDown and NodeHasPressHandler(HitIdx) then
    begin
      EnqueuePress(FNodes[HitIdx].StableId, FPressX, FPressY);
    end;
  end;
end;

procedure TLuniRuntime.PointerUp(X, Y: Single; Button: TLuniPointerButton);
var
  HitIdx: Integer;
  NX, NY, NW, NH: Single;
  Ev: TLuniPointerEvent;
  Tx: TLuniTx;
begin
  if Length(FNodes) = 0 then Exit;
  FPointerX := X;
  FPointerY := Y;
  if not FPressing then Exit;

  if Button = pbSecondary then
  begin
    HitIdx := HitTestInteractive(0, X, Y, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH, HIT_SECONDARY);
    if (FCaptureIdx >= 0) and (HitIdx = FCaptureIdx) and
       Assigned(FNodes[HitIdx].OnSecondaryPressProc) and
       NodeLocalRect(HitIdx, NX, NY, NW, NH) then
    begin
      Ev.X := X - NX; Ev.Y := Y - NY; Ev.W := NW; Ev.H := NH;
      Ev.WindowX := X; Ev.WindowY := Y; Ev.Pressing := False;
      TxReset(Tx, FPressX, FPressY, pbSecondary);
      FNodes[HitIdx].OnSecondaryPressProc(FState, Ev, Tx);
      ApplyTx(Tx);
    end;
  end
  else if Button = pbMiddle then
  begin
    HitIdx := HitTestInteractive(0, X, Y, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH, HIT_MIDDLE);
    if (FCaptureIdx >= 0) and (HitIdx = FCaptureIdx) and Assigned(FNodes[HitIdx].OnMiddlePressProc) then
    begin
      TxReset(Tx, FPressX, FPressY, pbMiddle);
      FNodes[HitIdx].OnMiddlePressProc(FState, Tx);
      ApplyTx(Tx);
    end;
  end
  else if FDragActive or
     ((FCaptureIdx >= 0) and
      (Assigned(FNodes[FCaptureIdx].OnDragProc) or Assigned(FNodes[FCaptureIdx].OnDragMethod))) then
  begin
    DispatchDrag(FCaptureIdx, dpUp, X, Y);
  end
  else
  begin
    HitIdx := HitTestInteractive(0, X, Y, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH, HIT_PRESS);
    if (FCaptureIdx >= 0) and (HitIdx = FCaptureIdx) then
    begin
      if (not FNodes[FCaptureIdx].PressOnDown) and NodeHasPressHandler(FCaptureIdx) then
      begin
        EnqueuePress(FNodes[FCaptureIdx].StableId, FPressX, FPressY);
      end;
      if (FClickCount >= 2) and ((FClickCount mod 2) = 0) and
         Assigned(FNodes[FCaptureIdx].OnDoublePressProc) then
      begin
        TxReset(Tx, FPressX, FPressY, pbPrimary);
        FNodes[FCaptureIdx].OnDoublePressProc(FState, Tx);
        ApplyTx(Tx);
      end;
    end;
  end;

  FPressing := False;
  FDragActive := False;
  FPressedIdx := -1;
  FCaptureIdx := -1;
  FNeedsCommit := True;
  if PointerDispatchIsImmediate(FPointerDispatch) then
    DrainActionQueue;
end;

procedure TLuniRuntime.PointerWheel(X, Y, DeltaX, DeltaY: Single);
var
  HitIdx, SIdx: Integer;
  NewTarget: Single;
  Tx: TLuniTx;
begin
  if Length(FNodes) = 0 then Exit;
  if Abs(DeltaX) > 1e6 then ;
  HitIdx := HitTestInteractive(0, X, Y, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH, HIT_SCROLL);
  if HitIdx < 0 then Exit;
  SIdx := FindScrollIndex(FNodes[HitIdx].StableId, True);
  NewTarget := FScrolls[SIdx].TargetY - DeltaY * 32.0;
  if NewTarget < 0.0 then NewTarget := 0.0
  else if NewTarget > FScrolls[SIdx].MaxY then NewTarget := FScrolls[SIdx].MaxY;
  FScrolls[SIdx].TargetY := NewTarget;
  TrackAnimateScalar(FScrolls[SIdx].TrackY, NewTarget, SpringSnappy, FClock, False);
  if Assigned(FNodes[HitIdx].OnScrollOffsetProc) then
  begin
    TxReset(Tx, X, Y, pbPrimary);
    FNodes[HitIdx].OnScrollOffsetProc(FState, NewTarget, FScrolls[SIdx].MaxY, Tx);
    ApplyTx(Tx);
  end;
end;

procedure TLuniRuntime.CycleFocus(Reverse: Boolean);
var
  FocusList: array of Integer;
  I, CurPos, NextPos, ModalIdx: Integer;
begin
  SetLength(FocusList, 0);
  CurPos := -1;
  ModalIdx := TopModalNodeIdx;
  for I := 0 to High(FNodes) do
    if FNodes[I].Focusable and ((ModalIdx < 0) or IsNodeInSubtree(I, ModalIdx)) then
    begin
      SetLength(FocusList, Length(FocusList) + 1);
      FocusList[High(FocusList)] := I;
      if FNodes[I].StableId = FFocusedId then
        CurPos := High(FocusList);
    end;
  if Length(FocusList) = 0 then Exit;
  if CurPos < 0 then
  begin
    if Reverse then NextPos := High(FocusList) else NextPos := 0;
  end
  else if Reverse then
    NextPos := (CurPos - 1 + Length(FocusList)) mod Length(FocusList)
  else
    NextPos := (CurPos + 1) mod Length(FocusList);

  FFocusedId := FNodes[FocusList[NextPos]].StableId;
  FNeedsCommit := True;
end;

function TLuniRuntime.KeyDown(const Ev: TLuniKeyEvent): Boolean;
var
  Idx, I: Integer;
  Tx: TLuniTx;
  ClipTxt: string;
begin
  Result := False;
  if (Ev.Code = lkEscape) and FPressing and (FCaptureIdx >= 0) and
     (Assigned(FNodes[FCaptureIdx].OnDragProc) or Assigned(FNodes[FCaptureIdx].OnDragMethod)) then
  begin
    DispatchDrag(FCaptureIdx, dpUp, FPointerX, FPointerY, True, True);
    FPressing := False;
    FDragActive := False;
    FPressedIdx := -1;
    FCaptureIdx := -1;
    Exit(True);
  end;

  if Ev.Code = lkEscape then
  begin
    for I := High(FNodes) downto 0 do
      if Assigned(FNodes[I].OnEscapeProc) then
      begin
        TxReset(Tx, FPointerX, FPointerY, pbPrimary);
        FNodes[I].OnEscapeProc(FState, Tx);
        ApplyTx(Tx);
        Exit(True);
      end;
  end;

  if Ev.Code = lkTab then
  begin
    CycleFocus(Ev.Shift);
    Exit(True);
  end;

  if Assigned(FOnWindowKey) then
  begin
    EnqueueWindowKey(Ev);
    Exit(True);
  end;

  Idx := -1;
  if FFocusedId <> '' then
    Idx := FindRetainedById(FFocusedId);
  if Idx >= 0 then
  begin
    if Assigned(FNodes[Idx].OnKeyTxProc) then
    begin
      TxReset(Tx, FPointerX, FPointerY, pbPrimary);
      if FNodes[Idx].OnKeyTxProc(FState, Ev, Tx) then
      begin
        ApplyTx(Tx);
        Exit(True);
      end;
    end;
    if Assigned(FNodes[Idx].OnKeyTxMethod) then
    begin
      TxReset(Tx, FPointerX, FPointerY, pbPrimary);
      if FNodes[Idx].OnKeyTxMethod(FState, Ev, Tx) then
      begin
        ApplyTx(Tx);
        Exit(True);
      end;
    end;
    if Assigned(FNodes[Idx].OnKeyProc) then
    begin
      FNodes[Idx].OnKeyProc(FState, Ev);
      FNeedsCommit := True;
      Exit(True);
    end;
    if Ev.Code in [lkSpace, lkReturn] then
    begin
      if Assigned(FNodes[Idx].OnPressProc) or Assigned(FNodes[Idx].OnPressMethod) or
         Assigned(FNodes[Idx].OnPressTxProc) or Assigned(FNodes[Idx].OnPressTxMethod) then
      begin
        DispatchPress(Idx, FPointerX, FPointerY);
        Exit(True);
      end;
    end;
  end;

  if Ev.Ctrl and ((Ev.Text = 'v') or (Ev.Text = 'V')) then
  begin
    ClipTxt := ClipboardReadText;
    if ClipTxt <> '' then
    begin
      for I := 0 to High(FNodes) do
        if Assigned(FNodes[I].OnPasteProc) then
        begin
          TxReset(Tx, FPointerX, FPointerY, pbPrimary);
          FNodes[I].OnPasteProc(FState, ClipTxt, Tx);
          ApplyTx(Tx);
          Exit(True);
        end;
    end;
  end;
end;

function TLuniRuntime.KeyUp(const Ev: TLuniKeyEvent): Boolean;
var
  Idx: Integer;
  Tx: TLuniTx;
begin
  Result := False;
  if FFocusedId = '' then Exit;
  Idx := FindRetainedById(FFocusedId);
  if (Idx >= 0) and Assigned(FNodes[Idx].OnKeyUpProc) then
  begin
    TxReset(Tx, FPointerX, FPointerY, pbPrimary);
    if FNodes[Idx].OnKeyUpProc(FState, Ev, Tx) then
    begin
      ApplyTx(Tx);
      Result := True;
    end;
  end;
end;

procedure TLuniRuntime.DispatchFileDrop(const Files: TStringArray; X, Y: Single);
var
  I: Integer;
  Tx: TLuniTx;
begin
  if Length(Files) = 0 then Exit;
  for I := High(FNodes) downto 0 do
    if Assigned(FNodes[I].OnFileDropProc) then
    begin
      TxReset(Tx, X, Y, pbPrimary);
      FNodes[I].OnFileDropProc(FState, Files, Tx);
      ApplyTx(Tx);
      Exit;
    end;
end;

procedure TLuniRuntime.SetFocus(const Key: string);
begin
  if Key = '' then FFocusedId := ''
  else FFocusedId := 'k:' + Key;
  FNeedsCommit := True;
end;

function TLuniRuntime.IsHovered(const Key: string): Boolean;
begin
  Result := (Key <> '') and (FHoveredId = 'k:' + Key);
end;

function TLuniRuntime.IsFocused(const Key: string): Boolean;
begin
  Result := (Key <> '') and (FFocusedId = 'k:' + Key);
end;

function TLuniRuntime.ScrollOffset(const Key: string): Single;
var
  Idx, SIdx: Integer;
  Vel: Single;
begin
  Idx := FindRetainedByKey(Key);
  if Idx < 0 then Exit(0.0);
  SIdx := FindScrollIndex(FNodes[Idx].StableId, False);
  if SIdx < 0 then Exit(0.0);
  Result := TrackSampleScalar(FScrolls[SIdx].TrackY, FClock, Vel);
end;

function TLuniRuntime.ScrollMax(const Key: string): Single;
var
  Idx, SIdx: Integer;
begin
  Idx := FindRetainedByKey(Key);
  if Idx < 0 then Exit(0.0);
  SIdx := FindScrollIndex(FNodes[Idx].StableId, False);
  if SIdx < 0 then Exit(0.0);
  Result := FScrolls[SIdx].MaxY;
end;

procedure TLuniRuntime.DumpNode(Idx, Depth: Integer; SL: TStringList);
var
  Indent, Line: string;
  Vel, X, Y, W, H: Single;
  FillC: TColorLuni;
  ChildIdx, SIdx: Integer;
begin
  Indent := StringOfChar(' ', Depth * 2);
  X := TrackSampleScalar(FNodes[Idx].TrackX, FClock, Vel);
  Y := TrackSampleScalar(FNodes[Idx].TrackY, FClock, Vel);
  W := TrackSampleScalar(FNodes[Idx].TrackW, FClock, Vel);
  H := TrackSampleScalar(FNodes[Idx].TrackH, FClock, Vel);
  FillC := TrackSampleColor(FNodes[Idx].TrackFill, FClock);

  case FNodes[Idx].Kind of
    ekText: Line := Indent + 'text "' + FNodes[Idx].Text + '"';
    ekImage: Line := Indent + Format('image (%dx%d)', [FNodes[Idx].ImageW, FNodes[Idx].ImageH]);
  else
    Line := Indent + 'el';
  end;

  if FNodes[Idx].Key <> '' then Line := Line + ' key=' + FNodes[Idx].Key;
  if FNodes[Idx].Role <> '' then Line := Line + ' role=' + FNodes[Idx].Role;
  if FNodes[Idx].Lbl <> '' then Line := Line + ' label="' + FNodes[Idx].Lbl + '"';
  if FNodes[Idx].HasChecked then
    Line := Line + ' checked=' + LowerCase(BoolToStr(FNodes[Idx].Checked, True));
  if FFocusedId = FNodes[Idx].StableId then Line := Line + ' focused';
  if FHoveredId = FNodes[Idx].StableId then Line := Line + ' hovered';
  if FNodes[Idx].ScrollY then
  begin
    SIdx := FindScrollIndex(FNodes[Idx].StableId, False);
    if SIdx >= 0 then
      Line := Line + Format(' scroll=(%.1f/%.1f)', [CurrentScrollY(FNodes[Idx].StableId), FScrolls[SIdx].MaxY]);
  end;
  Line := Line + Format(' rect=(%.1f, %.1f, %.1f, %.1f)', [X, Y, W, H]);
  if FNodes[Idx].HasFill then
    Line := Line + ' fill=' + ColorToHex(FillC);
  if Abs(Vel) > 0.01 then
    Line := Line + Format(' vel=%.2f', [Vel]);
  SL.Add(Line);

  ChildIdx := FNodes[Idx].FirstChild;
  while ChildIdx >= 0 do
  begin
    DumpNode(ChildIdx, Depth + 1, SL);
    ChildIdx := FNodes[ChildIdx].NextSibling;
  end;
end;

function TLuniRuntime.DumpTree: string;
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    if Length(FNodes) > 0 then DumpNode(0, 0, SL);
    Result := SL.Text;
  finally
    SL.Free;
  end;
end;

procedure TLuniRuntime.RenderToPPM(const FilePath: string);
var
  FB: TLuniFramebuffer;
  PW, PH: Integer;
begin
  PW := Max(1, Round(FViewportW * FEnv.Scale));
  PH := Max(1, Round(FViewportH * FEnv.Scale));
  FB := CreateFramebuffer(PW, PH);
  RasterizeInstancesWithAtlases(FB, FInstances, FTextSys, FImageAtlas);
  SaveFramebufferPPM(FB, FilePath);
end;

function TLuniRuntime.RenderToSnap(const FilePath: string): Boolean;
var
  FB: TLuniFramebuffer;
  PW, PH: Integer;
begin
  PW := Max(1, Round(FViewportW * FEnv.Scale));
  PH := Max(1, Round(FViewportH * FEnv.Scale));
  FB := CreateFramebuffer(PW, PH);
  RasterizeInstancesWithAtlases(FB, FInstances, FTextSys, FImageAtlas);
  Result := SaveFramebufferAuto(FB, FilePath);
end;

function TLuniRuntime.NodeCount: Integer;
begin
  Result := Length(FNodes);
end;

function TLuniRuntime.NodeInfoAt(Idx: Integer; out Info: TLuniNodeSnapshot): Boolean;
var
  Cur, Par: Integer;
  GX, GY, Vel: Single;
begin
  if (Idx < 0) or (Idx > High(FNodes)) then
  begin
    Info := Default(TLuniNodeSnapshot);
    Exit(False);
  end;
  Info.StableId := FNodes[Idx].StableId;
  Info.Key := FNodes[Idx].Key;
  Info.Role := FNodes[Idx].Role;
  Info.Lbl := FNodes[Idx].Lbl;
  Info.Text := FNodes[Idx].Text;
  Info.Checked := FNodes[Idx].Checked;
  Info.HasChecked := FNodes[Idx].HasChecked;
  Info.Focusable := FNodes[Idx].Focusable;
  Info.Focused := (FFocusedId <> '') and (FFocusedId = FNodes[Idx].StableId);
  Info.Hovered := (FHoveredId <> '') and (FHoveredId = FNodes[Idx].StableId);
  Info.IsModal := FNodes[Idx].IsModal;
  Info.ParentIdx := FNodes[Idx].ParentIdx;
  Info.FirstChild := FNodes[Idx].FirstChild;
  Info.NextSibling := FNodes[Idx].NextSibling;

  GX := 0.0; GY := 0.0;
  Cur := Idx;
  while Cur >= 0 do
  begin
    GX := GX + TrackSampleScalar(FNodes[Cur].TrackX, FClock, Vel);
    GY := GY + TrackSampleScalar(FNodes[Cur].TrackY, FClock, Vel);
    Par := FNodes[Cur].ParentIdx;
    if (Par >= 0) and FNodes[Par].ScrollY then
      GY := GY - CurrentScrollY(FNodes[Par].StableId);
    Cur := Par;
  end;
  Info.Rect.X := GX;
  Info.Rect.Y := GY;
  Info.Rect.W := TrackSampleScalar(FNodes[Idx].TrackW, FClock, Vel);
  Info.Rect.H := TrackSampleScalar(FNodes[Idx].TrackH, FClock, Vel);
  Result := True;
end;

end.
