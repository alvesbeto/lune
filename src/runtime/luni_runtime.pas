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
  luni_core_color, luni_core_tok, luni_motion_spring, luni_motion_store,
  luni_taffy, luni_image_place, luni_image, luni_text_layout, luni_text,
  luni_render_types, luni_ref, luni_el, luni_tx;

type
  TLuniEnv = record
    SystemDark: Boolean;
    Scale: Single;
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
    HasFill: Boolean;
    TargetFill: TColorLuni;
    HasHoverFill: Boolean;
    HoverFill: TColorLuni;
    HasGradient: Boolean;
    GradTop: TColorLuni;
    GradBottom: TColorLuni;
    BorderColor: TColorLuni;
    BorderWidth: Single;
    TargetRadius: Single;
    OpacityVal: Single;
    HasShadow: Boolean;
    ShadowOffsetY: Single;
    ShadowSigma: Single;
    ShadowColor: TColorLuni;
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
    FForceInstantCommit: Boolean;

    procedure MeasureAndApply;
    procedure FlattenNode(El: TEl; const Path: string; ParentMeasuredIdx: Integer;
      var Measured: array of TMeasuredNode; var MeasuredCount: Integer; var SlotsUsed: Integer);
    function FindRetainedById(const StableId: string): Integer;
    function FindRetainedByKey(const Key: string): Integer;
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
    procedure DispatchDrag(Idx: Integer; const Phase: TLuniDragPhase; X, Y: Single);
    procedure NotifyFocusChange(const NewFocusId: string);
  public
    constructor Create(AState: Pointer; AViewFn: TLuniViewFn; ViewportW, ViewportH: Single; const AEnv: TLuniEnv);
    destructor Destroy; override;

    procedure MarkDirty;
    procedure SetViewport(W, H: Single);
    function HasActiveMotion: Boolean;
    procedure Frame(Dt: Double);
    function Find(const Key: string; out X, Y: Single): Boolean;
    function Presented(const Key: string; out R: TRectLuni): Boolean;
    procedure PointerMove(X, Y: Single);
    procedure PointerDown(X, Y: Single);
    procedure PointerUp(X, Y: Single);
    procedure PointerWheel(X, Y, DeltaX, DeltaY: Single);
    function KeyDown(const Ev: TLuniKeyEvent): Boolean;
    procedure SetFocus(const Key: string);
    function IsHovered(const Key: string): Boolean;
    function IsFocused(const Key: string): Boolean;
    function ScrollOffset(const Key: string): Single;
    function ScrollMax(const Key: string): Single;
    function DumpTree: string;
    procedure RenderToPPM(const FilePath: string);
    function RenderToSnap(const FilePath: string): Boolean;

    property ViewportW: Single read FViewportW;
    property ViewportH: Single read FViewportH;
    property Env: TLuniEnv read FEnv;
    property Clock: Double read FClock;
    property Instances: TLuniInstanceArray read FInstances;
    property TextSystem: TLuniTextSystem read FTextSys;
    property ImageAtlas: TLuniImageAtlas read FImageAtlas;
    property HoveredId: string read FHoveredId;
    property FocusedId: string read FFocusedId;
    property Pressing: Boolean read FPressing;
  end;

function DefaultEnv: TLuniEnv;

implementation

const
  HIT_PRESS  = 0;
  HIT_HOVER  = 1;
  HIT_SCROLL = 2;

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
  TotalNodes, MeasuredCount, SlotsUsed, I, OldIdx, ChildIdx, SIdx: Integer;
  Measured: array of TMeasuredNode;
  NewNodes: array of TRetainedNode;
  Box: TBoxLayout;
  EffMotion: TSpring;
  EffFill: TColorLuni;
  Instant: Boolean;
  ContentBottom: Single;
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
      NewNodes[I].Focusable := El.IsFocusable;
      NewNodes[I].HasFill := El.HasFill;
      NewNodes[I].HasHoverFill := El.HasHoverFill;
      NewNodes[I].HoverFill := El.HoverFillColor;
      EffFill := El.FillColor;
      if El.HasHoverFill and (FHoveredId = NewNodes[I].StableId) then
        EffFill := El.HoverFillColor;
      NewNodes[I].TargetFill := EffFill;
      NewNodes[I].HasGradient := El.HasGradient;
      NewNodes[I].GradTop := El.GradTop;
      NewNodes[I].GradBottom := El.GradBottom;
      NewNodes[I].BorderColor := El.BorderColor;
      NewNodes[I].BorderWidth := El.BorderWidth;
      NewNodes[I].TargetRadius := El.CornerRadius;
      NewNodes[I].OpacityVal := El.OpacityVal;
      NewNodes[I].HasShadow := El.HasShadow;
      NewNodes[I].ShadowOffsetY := El.ShadowOffsetY;
      NewNodes[I].ShadowSigma := El.ShadowSigma;
      NewNodes[I].ShadowColor := El.ShadowColor;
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
      NewNodes[I].ParentIdx := Measured[I].ParentIdx;
      NewNodes[I].FirstChild := Measured[I].FirstChild;
      NewNodes[I].NextSibling := Measured[I].NextSibling;

      OldIdx := FindRetainedById(NewNodes[I].StableId);
      if OldIdx >= 0 then
      begin
        NewNodes[I].TrackX := FNodes[OldIdx].TrackX;
        NewNodes[I].TrackY := FNodes[OldIdx].TrackY;
        NewNodes[I].TrackW := FNodes[OldIdx].TrackW;
        NewNodes[I].TrackH := FNodes[OldIdx].TrackH;
        NewNodes[I].TrackRadius := FNodes[OldIdx].TrackRadius;
        NewNodes[I].TrackFill := FNodes[OldIdx].TrackFill;
      end;

      if El.HasMotion then EffMotion := El.MotionSpring
      else if FHasActiveSpring then EffMotion := FActiveSpring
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
  Vel, X, Y, W, H, R, Scale, CharW, CharH, GX, EffMax: Single;
  CX0, CY0, CX1, CY1, ChildOffY: Single;
  FillC: TColorLuni;
  Inst: TLuniInstance;
  ChildIdx, K, Len: Integer;
  PosText: TPositionedText;
  GEntry: TGlyphEntry;
  NodeF4, ImgF4: TRectF4;
  Slot: TImageAtlasSlot;
begin
  Scale := FEnv.Scale;
  X := OffX + TrackSampleScalar(FNodes[Idx].TrackX, FClock, Vel);
  Y := OffY + TrackSampleScalar(FNodes[Idx].TrackY, FClock, Vel);
  W := TrackSampleScalar(FNodes[Idx].TrackW, FClock, Vel);
  H := TrackSampleScalar(FNodes[Idx].TrackH, FClock, Vel);
  R := TrackSampleScalar(FNodes[Idx].TrackRadius, FClock, Vel);
  FillC := TrackSampleColor(FNodes[Idx].TrackFill, FClock);

  if FNodes[Idx].HasShadow and (FNodes[Idx].ShadowColor.A > 0.001) then
  begin
    Inst := MakeShadowInstance(
      X * Scale, (Y + FNodes[Idx].ShadowOffsetY) * Scale, W * Scale, H * Scale,
      R * Scale, FNodes[Idx].ShadowSigma * Scale, FNodes[Idx].ShadowColor,
      ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
    );
    Len := Length(FInstances);
    SetLength(FInstances, Len + 1);
    FInstances[Len] := Inst;
  end;

  if FNodes[Idx].HasGradient then
  begin
    Inst := MakeGradientInstance(
      X * Scale, Y * Scale, W * Scale, H * Scale, R * Scale,
      FNodes[Idx].GradTop, FNodes[Idx].GradBottom,
      FNodes[Idx].BorderColor, FNodes[Idx].BorderWidth * Scale,
      ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
    );
    Len := Length(FInstances);
    SetLength(FInstances, Len + 1);
    FInstances[Len] := Inst;
  end
  else if (FNodes[Idx].HasFill and (FillC.A > 0.001)) or (FNodes[Idx].BorderWidth > 0.0) then
  begin
    Inst := MakeRectInstance(
      X * Scale, Y * Scale, W * Scale, H * Scale, R * Scale,
      FillC, FNodes[Idx].BorderColor, FNodes[Idx].BorderWidth * Scale,
      ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale
    );
    Len := Length(FInstances);
    SetLength(FInstances, Len + 1);
    FInstances[Len] := Inst;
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
        FNodes[Idx].ImageFilter, FNodes[Idx].OpacityVal,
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
          FNodes[Idx].TextColor,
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
          FNodes[Idx].TextColor,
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
end;

procedure TLuniRuntime.BuildInstances;
begin
  SetLength(FInstances, 0);
  if Length(FNodes) > 0 then
    AppendNodeInstances(0, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH);
end;

procedure TLuniRuntime.Frame(Dt: Double);
begin
  if Dt > 0.0 then
    FClock := FClock + Dt;
  if FNeedsCommit then
    MeasureAndApply;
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

function TLuniRuntime.NodeInteractive(Idx: Integer): Boolean;
begin
  Result :=
    Assigned(FNodes[Idx].OnPressProc) or Assigned(FNodes[Idx].OnPressMethod) or
    Assigned(FNodes[Idx].OnPressTxProc) or Assigned(FNodes[Idx].OnPressTxMethod) or
    Assigned(FNodes[Idx].OnDragProc) or Assigned(FNodes[Idx].OnDragMethod) or
    FNodes[Idx].Focusable;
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

procedure TLuniRuntime.DispatchDrag(Idx: Integer; const Phase: TLuniDragPhase; X, Y: Single);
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
  Drag.Cancelled := False;

  TxReset(Tx, FPressX, FPressY, pbPrimary);

  if Assigned(FNodes[Idx].OnDragProc) then
    FNodes[Idx].OnDragProc(FState, Drag, Tx)
  else
    FNodes[Idx].OnDragMethod(FState, Drag, Tx);

  FDragData := Drag.Data;
  ApplyTx(Tx);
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
  ChildIdx, Hit: Integer;
  Matches, InClip: Boolean;
begin
  Result := -1;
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
        Matches := NodeInteractive(Idx) or FNodes[Idx].HasHoverFill;
      HIT_SCROLL:
        Matches := FNodes[Idx].ScrollY;
    else
      Matches := False;
    end;
    if Matches then
      Result := Idx;
  end;
end;

procedure TLuniRuntime.PointerMove(X, Y: Single);
var
  HitIdx: Integer;
  NewHover: string;
begin
  if Length(FNodes) = 0 then Exit;
  FPointerX := X;
  FPointerY := Y;
  if FPressing and (FCaptureIdx >= 0) and
     (Assigned(FNodes[FCaptureIdx].OnDragProc) or Assigned(FNodes[FCaptureIdx].OnDragMethod)) then
  begin
    FDragActive := True;
    DispatchDrag(FCaptureIdx, dpMove, X, Y);
    Exit;
  end;
  HitIdx := HitTestInteractive(0, X, Y, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH, HIT_HOVER);
  if HitIdx >= 0 then NewHover := FNodes[HitIdx].StableId else NewHover := '';
  if NewHover <> FHoveredId then
  begin
    FHoveredId := NewHover;
    FNeedsCommit := True;
  end;
end;

procedure TLuniRuntime.PointerDown(X, Y: Single);
var
  HitIdx: Integer;
  NewFocusId: string;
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
  FDragData := 0.0;
  HitIdx := HitTestInteractive(0, X, Y, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH, HIT_PRESS);
  FPressedIdx := HitIdx;
  FCaptureIdx := HitIdx;
  FPressing := True;
  FDragActive := False;

  NewFocusId := FFocusedId;
  if HitIdx >= 0 then
  begin
    if FNodes[HitIdx].Focusable then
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
      DispatchDrag(HitIdx, dpDown, X, Y);
  end;
end;

procedure TLuniRuntime.PointerUp(X, Y: Single);
var
  HitIdx: Integer;
begin
  if Length(FNodes) = 0 then Exit;
  FPointerX := X;
  FPointerY := Y;
  if not FPressing then Exit;

  if FDragActive or
     ((FCaptureIdx >= 0) and
      (Assigned(FNodes[FCaptureIdx].OnDragProc) or Assigned(FNodes[FCaptureIdx].OnDragMethod))) then
  begin
    DispatchDrag(FCaptureIdx, dpUp, X, Y);
  end
  else
  begin
    HitIdx := HitTestInteractive(0, X, Y, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH, HIT_PRESS);
    if (FCaptureIdx >= 0) and (HitIdx = FCaptureIdx) then
      DispatchPress(FCaptureIdx, FPressX, FPressY);
  end;

  FPressing := False;
  FDragActive := False;
  FPressedIdx := -1;
  FCaptureIdx := -1;
end;

procedure TLuniRuntime.PointerWheel(X, Y, DeltaX, DeltaY: Single);
var
  HitIdx, SIdx: Integer;
  NewTarget: Single;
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
end;

procedure TLuniRuntime.CycleFocus(Reverse: Boolean);
var
  FocusList: array of Integer;
  I, CurPos, NextPos: Integer;
begin
  SetLength(FocusList, 0);
  CurPos := -1;
  for I := 0 to High(FNodes) do
    if FNodes[I].Focusable then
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
  Idx: Integer;
  Tx: TLuniTx;
begin
  Result := False;
  if Ev.Code = lkTab then
  begin
    CycleFocus(Ev.Shift);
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

end.
