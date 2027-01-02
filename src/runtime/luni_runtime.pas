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
  luni_core_color, luni_core_blend_mode, luni_core_color_matrix, luni_core_tok,
  luni_core_shape, luni_core_live, luni_core_growth,
  luni_motion_spring, luni_motion_store,
  luni_taffy, luni_image_place, luni_image, luni_text_layout, luni_text,
  luni_render_types, luni_ref, luni_el, luni_tx, luni_edit, luni_clipboard, luni_input_dispatch,
  luni_touch_hold, luni_touch_machine, luni_touch_claim, luni_virtual_anchor, luni_virtual_window,
  luni_motion_gesture,
  luni_edge_drag,
  luni_autoscroll, luni_titlebar_press, luni_virtual_append, luni_runtime_growth,
  luni_core_marks;

type
  TLuniEnv = record
    SystemDark: Boolean;
    Scale: Single;
    { When set, override Fontconfig sans/mono before the first frame (OpenCode Inter parity). }
    FontSansPath: string;
    FontBoldPath: string;
    FontMonoPath: string;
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

  TLuniTitlebarAction = (ltaNone, ltaDrag, ltaDoubleClick);

  TScrollEntry = record
    StableId: string;
    TargetY: Single;
    MaxY: Single;
    TrackY: TScalarTrack;
    TargetX: Single;
    MaxX: Single;
    TrackX: TScalarTrack;
  end;

  TVirtualListSnap = record
    ListStableId: string;
    Version: QWord;
    RowCount: Integer;
    Keys: TStringArray;
    AppendOnlyFast: Boolean;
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
    ScrollX: Boolean;
    TouchAtOnce: Boolean;
    ClaimsDragHoriz: Boolean;
    ClaimsDragVert: Boolean;
    WindowDrag: Boolean;
    OnMagnifyProc: TLuniMagnifyProc;
    OnWheelProc: TLuniWheelProc;
    OnRotateProc: TLuniRotateProc;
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
    EdgeDragActive: array[0..3] of Boolean;
    EdgeDragBand: array[0..3] of Single;
    EdgeDragProc: array[0..3] of TLuniDragProc;
    OnFocusChangeProc: TLuniFocusChangeProc;
    OnFocusChangeMethod: TLuniFocusChangeMethod;
    OnDoublePressProc: TLuniPressTxProc;
    OnSecondaryPressProc: TLuniPointerProc;
    OnMiddlePressProc: TLuniPressTxProc;
    OnHoverChangeProc: TLuniFocusChangeProc;
    OnPointerMoveProc: TLuniPointerProc;
    OnAnyPressProc: TLuniAnyPressProc;
    OnButtonProc: TLuniButtonProc;
    OnScrollOffsetProc: TLuniScrollOffsetProc;
    OnPasteProc: TLuniPasteProc;
    OnEscapeProc: TLuniPressTxProc;
    OnFileDropProc: TLuniFileDropProc;
    OnKeyUpProc: TLuniKeyTxProc;
    ImeTextEdit: PLuniTextEdit;
    PointerButtonMask: Word;
    MatchedKey: string;
    IsModal: Boolean;
    LiveOpacityPtr: PLiveFloat;
    LiveOffsetXPtr: PLiveFloat;
    LiveOffsetYPtr: PLiveFloat;
    UsesLayer: Boolean;
    LayerAlpha: Single;
    LayerBlendMode: TBlendMode;
    HasColorMatrix: Boolean;
    ColorMatrixFilter: TColorMatrix;
    RotateRad: Single;
    HasBackdropBlur: Boolean;
    BlurSigma: Single;
    BlurTint: TColorLuni;
    ParentIdx: Integer;
    FirstChild: Integer;
    NextSibling: Integer;
    VirtualRowsActive: Boolean;
    VirtualRowCount: Integer;
    VirtualEstimate: Single;
    VirtualVersion: QWord;
    VirtualOverscanVp: Single;
    VirtualAppendOnly: Boolean;
    IsGrowthStack: Boolean;
    UseRowGrow: Boolean;
    RowStreaming: Boolean;
    RowGrow: TGrowTrack;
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
    iakDeliverPress,
    iakDeliverSecondary,
    iakKeyDown,
    iakKeyUp,
    iakImePreedit,
    iakImeCommit
  );

  TLuniInputAction = record
    Kind: TLuniInputActionKind;
    KeyEv: TLuniKeyEvent;
    NewHoverId: string;
    NodeStableId: string;
    PressX: Single;
    PressY: Single;
    PressButton: TLuniPointerButton;
    AnyPressButton: TLuniPointerButton;
    AnyPressX: Single;
    AnyPressY: Single;
    ImeText: string;
  end;

  TLuniWindowKeyProc = function(State: Pointer; const Ev: TLuniKeyEvent; var Tx: TLuniTx): Boolean;

  TArrayOfLuniKeyEvent = array of TLuniKeyEvent;

  TLuniImeArea = record
    X: Single;
    Y: Single;
    CaretW: Single;
    CaretH: Single;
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
    FViewCommitCount: Integer;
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
    FFocusRestoreId: string;
    FPressFocusPending: Boolean;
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
    FPendingDragMove: Boolean;
    FPressButton: TLuniPointerButton;
    FTouching: Boolean;
    FTouchContactId: QWord;
    FTouchStartX: Single;
    FTouchStartY: Single;
    FTouchEventTime: Double;
    FTouchHoldState: Integer;
    FTouchHoldDue: Double;
    FTouchHoldSeq: Integer;
    FTouchHoldIdx: Integer;
    FTouchHoldFired: Boolean;
    FTouchHoldPolicy: Integer;
    FTouchLongPress: Double;
    FTouchMode: Integer;
    FEdgeCandidates: array[0..3] of Integer;
    FEdgeDragIdx: Integer;
    FActiveEdgeDrag: TLuniSwipeEdge;
    FTouchScrollId: string;
    FTouchPanHorizontal: Boolean;
    FTouchPanLastX: Single;
    FTouchPanLastY: Single;
    FTouchPanLastT: Double;
    FTouchDragsAtOnce: Boolean;
    FTouchSlopClaimIdx: Integer;
    FTouch2Active: Boolean;
    FTouch2ContactId: QWord;
    FTouch2X: Single;
    FTouch2Y: Single;
    FPinchIdx: Integer;
    FWheelIdx: Integer;
    FTwoFingerInitialMidX: Single;
    FTwoFingerInitialMidY: Single;
    FPinchChannel: TPinchChannel;
    FPanChannel: TPanChannel;
    FRotateIdx: Integer;
    FRotateChannel: TRotateChannel;
    FTouchWheelClaimed: Boolean;
    FTrackpadRotateOwnerIdx: Integer;
    FTrackpadRotateDeclined: Boolean;
    FTouchMagnifyOwnerId: string;
    FTouchMagnifyDeclined: Boolean;
    FTrackpadMagnifyOwnerId: string;
    FTrackpadMagnifyDeclined: Boolean;
    FTrackpadScrollMultiplier: Single;
    FTouchVel: TVelocityTracker;
    FClickCount: LongWord;
    FLastClickTime: Double;
    FLastClickX, FLastClickY: Single;
    FLastClickId: string;
    FForceInstantCommit: Boolean;
    FPointerDispatch: TLuniPointerDispatch;
    FKeyboardDispatch: TLuniKeyboardDispatch;
    FActionQueue: array of TLuniInputAction;
    FOnWindowKey: TLuniWindowKeyProc;
    FImeEdit: PLuniTextEdit;
    FChainedInputWakePending: Boolean;
    FPendingTitlebarAction: TLuniTitlebarAction;
    FTitlebarPressTag: Integer;
    FTitlebarPairAt: Double;
    FTitlebarPairX, FTitlebarPairY: Single;
    FPendingWindowTitle: string;
    FHasPendingWindowTitle: Boolean;
    FUrgentFramePending: Boolean;
    FHasImeArea: Boolean;
    FImeArea: TLuniImeArea;
    FActiveCursor: TLuniCursor;
    FAutoscrollSeq: Integer;
    FAutoscroll: TAutoscrollState;
    FAutoscrollHorzId: string;
    FAutoscrollVertId: string;
    FFlattenScrollStableId: string;
    FVirtualListSnaps: array of TVirtualListSnap;
    FVirtualMountHigh: Integer;
    FFlattenOwnedEls: TFPList;
    procedure ReleaseFlattenOwnedEls;
    procedure OwnFlattenEl(El: TEl);
    function ResolveCursorAt(Idx: Integer): TLuniCursor;
    function ScrollAxisCanAutoscroll(X, Y: Single; Horizontal: Boolean): string;
    procedure MiddleAutoscrollTryStart(X, Y: Single);
    procedure MiddleAutoscrollPointerMove(X, Y: Single);
    function MiddleAutoscrollConsumePress(Button: TLuniPointerButton): Boolean;
    function MiddleAutoscrollConsumeRelease(Button: TLuniPointerButton): Boolean;
    function MiddleAutoscrollConsumeKey: Boolean;
    procedure MiddleAutoscrollCancel;
    procedure MiddleAutoscrollFrameStep;
    procedure MiddleAutoscrollAfterLayout;
    procedure MiddleAutoscrollValidateViewports;
    function MiddleAutoscrollApplyScroll(ByX, ByY: Double): Boolean;
    function MiddleAutoscrollScrollIdsValid: Boolean;
    function MiddleAutoscrollHasRoom: Boolean;
    function ResolveMiddleAutoscrollCursor: TLuniCursor;
    procedure SyncAutoscrollCursor;

    procedure MeasureAndApply;
    function ScrollViewportHeight(const ScrollStableId: string): Single;
    function CountFlattenSlots(El: TEl): Integer;
    procedure FlattenVirtualPadding(Height: Single; const Path: string; ParentIdx: Integer;
      var Measured: array of TMeasuredNode; var MeasuredCount: Integer; var SlotsUsed: Integer);
    procedure FlattenNode(El: TEl; const Path: string; ParentMeasuredIdx: Integer;
      var Measured: array of TMeasuredNode; var MeasuredCount: Integer; var SlotsUsed: Integer);
    procedure ApplyVirtualListScrollAnchors(const NewNodes: array of TRetainedNode);
    function FindVirtualListSnap(const ListStableId: string): Integer;
    procedure SetVirtualListSnap(const ListStableId: string; Version: QWord; RowCount: Integer);
    procedure EnsureVirtualRowKeysSynced(const ListStableId: string; El: TEl);
    function VirtualRowKeyCached(const ListStableId: string; El: TEl; Index: Integer): string;
    function FindRetainedById(const StableId: string): Integer;
    function FindRetainedByKey(const Key: string): Integer;
    function FindRetainedByMatchedKey(const MKey: string): Integer;
    function TopModalNodeIdx: Integer;
    function IsNodeInSubtree(NodeIdx, AncestorIdx: Integer): Boolean;
    function FindScrollIndex(const StableId: string; CreateIfMissing: Boolean): Integer;
    function CurrentScrollY(const StableId: string): Single;
    function CurrentScrollX(const StableId: string): Single;
    procedure BuildInstances;
    procedure AppendNodeInstances(Idx: Integer; OffX, OffY, ClipX0, ClipY0, ClipX1, ClipY1: Single);
    procedure DumpNode(Idx, Depth: Integer; SL: TStringList);
    function HitTestInteractive(Idx: Integer; X, Y, OffX, OffY, ClipX0, ClipY0, ClipX1, ClipY1: Single;
      Mode: Integer; PressButton: TLuniPointerButton = pbPrimary): Integer;
    function NodeTakesButton(Idx: Integer; Button: TLuniPointerButton): Boolean;
    function NodePressHit(Idx: Integer; Button: TLuniPointerButton): Boolean;
    procedure CycleFocus(Reverse: Boolean);
    function NodeHasEdgeDrag(Idx: Integer): Boolean;
    function AnyEdgeCandidate: Boolean;
    function NodeTouchDragsAtOnce(Idx: Integer): Boolean;
    function NodeHasWindowDrag(Idx: Integer): Boolean;
    function NodeBareWindowDrag(Idx: Integer): Boolean;
    procedure TitlebarPressBareRegion(NowAt: Double; X, Y: Single; DeferDrag: Boolean);
    procedure TitlebarReleasePrimary;
    procedure TitlebarClearPress;
    procedure TitlebarPointerMove(X, Y: Single);
    function HandlerTargetAt(X, Y: Single; NeedMagnify, NeedWheel, NeedRotate: Boolean): Integer;
    function MagnifyTargetAt(X, Y: Single): Integer;
    function WheelTargetAt(X, Y: Single): Integer;
    function RotateTargetAt(X, Y: Single): Integer;
    procedure CancelActiveTouchPress;
    procedure CommitWindowDragTap;
    procedure ReleaseTouchWithoutClick;
    procedure ResetActiveTouchContact;
    procedure ApplyTouchEffectsMask(EffectMask: Integer; X, Y: Single; Cancelled: Boolean);
    function TouchTapFocusAtPress: Boolean;
    procedure BeginTouchPanFromSlop(HorizontalBias, HasHorzScroll, HasVertScroll: Boolean;
      ATime: Double);
    procedure ActivateTouchEdgeFromSlop(X, Y: Single);
    procedure OrchestrateTouchSingleMove(X, Y: Single; ATime: Double);
    procedure OrchestrateTouchSingleEnd(X, Y: Single; ATime: Double; Cancelled: Boolean);
    function ScrollViewportNodeIdxAt(X, Y: Single; Horizontal: Boolean): Integer;
    function ResolveTouchDragClaim(PressedIdx: Integer; Horizontal: Boolean;
      SameAxisScrollIdx: Integer): Integer;
    procedure ClaimPressDrag(ClaimIdx: Integer);
    procedure TryBeginSecondFinger(ContactId: QWord; X, Y: Single);
    procedure SyncTwoFingerGesture(var G: TTwoFingerGestureState);
    procedure ApplyTwoFingerGesture(const G: TTwoFingerGestureState);
    procedure UpdatePinchGestureAfterMove(ContactId: QWord; X, Y: Single);
    procedure EndPinchFinger(ContactId: QWord; X, Y: Single; Cancelled: Boolean);
    function DispatchMagnify(Idx: Integer; Phase: TLuniGesturePhase; Delta: Single;
      MidX, MidY: Single; Wheel: Boolean = False): Boolean;
    function DispatchMagnifyChainAt(HitX, HitY, DelX, DelY: Single; Phase: TLuniGesturePhase;
      Delta: Single; Wheel: Boolean; out OwnerStableId: string): Boolean;
    procedure DispatchTouchPinchMagnify(Phase: TLuniGesturePhase; Delta: Single;
      MidX, MidY: Single);
    function ResolveTouchMagnifyOwnerIdx: Integer;
    function ResolveTrackpadMagnifyOwnerIdx: Integer;
    function DispatchTouchWheel(Idx: Integer; Phase: TLuniGesturePhase; Dx, Dy, MidX, MidY: Single;
      UseInitialMidCoords: Boolean): Boolean;
    function DispatchRotate(Idx: Integer; Phase: TLuniGesturePhase; Degrees: Single;
      MidX, MidY: Single; UseInitialMidCoords: Boolean): Boolean;
    function DispatchUnphasedRotateAt(X, Y, Degrees: Single): Boolean;
    function NodeInteractive(Idx: Integer): Boolean;
    function NodeLocalRect(Idx: Integer; out NX, NY, NW, NH: Single): Boolean;
    procedure ApplyTx(const Tx: TLuniTx);
    procedure ApplyScrollWheel(X, Y, DeltaY: Single);
    procedure DispatchPress(Idx: Integer; PressX, PressY: Single;
      Button: TLuniPointerButton = pbPrimary);
    procedure DispatchDrag(Idx: Integer; const Phase: TLuniDragPhase; X, Y: Single;
      Cancelled: Boolean = False; Escaped: Boolean = False);
    procedure DispatchEdgeDrag(const Phase: TLuniDragPhase; X, Y: Single;
      Cancelled: Boolean = False; Escaped: Boolean = False);
    procedure BuildEdgeCandidates(StartX, StartY: Single);
    procedure TryBeginTouchEdge(X, Y: Single);
    procedure NotifyFocusChange(const NewFocusId: string);
    function NodeCanKeepFocus(Idx: Integer): Boolean;
    function PressTargetDeliverable(const NodeStableId: string): Boolean;
    function FallbackFocusId: string;
    procedure DropStaleFocus;
    procedure RememberPressFocus(const PreviousFocusId: string);
    procedure ClearPressFocusRestore;
    procedure NotifyHoverChange(const NewHoverId: string);
    procedure NotifyAnyPress(Btn: TLuniPointerButton; X, Y: Single);
    function NodeHasPressHandler(Idx: Integer): Boolean;
    procedure EnqueuePress(const NodeStableId: string; PressX, PressY: Single;
      Button: TLuniPointerButton = pbPrimary);
    procedure EnqueueSecondaryPress(const NodeStableId: string; PressX, PressY: Single);
    procedure DispatchSecondaryPress(Idx: Integer; PressX, PressY: Single);
    procedure ArmTouchHold(ATime: Double);
    procedure CancelTouchHold;
    procedure ProcessTouchHold;
    procedure FireTouchHoldSecondary;
    procedure TryConfirmTouchHold;
    function NodeClaimsExtraButton(Idx: Integer; Button: TLuniPointerButton): Boolean;
    function HitTestContain(Idx: Integer; X, Y, OffX, OffY, ClipX0, ClipY0, ClipX1, ClipY1: Single): Integer;
    function DispatchOnButtonChain(ContainIdx: Integer; X, Y: Single;
      Button: TLuniPointerButton): Boolean;
    function ScrollViewportAt(X, Y: Single): string;
    function ScrollViewportAxisAt(X, Y: Single; Horizontal: Boolean): string;
    procedure TryBeginTouchPan(X, Y: Single; ATime: Double);
    procedure ApplyTouchPanScroll(X, Y: Single; ATime: Double);
    procedure EndTouchPanScroll(ATime: Double; Cancelled: Boolean);
    procedure EnqueueHoverChange(const NewHoverId: string);
    procedure EnqueueAnyPress(Btn: TLuniPointerButton; X, Y: Single);
    procedure EnqueueWindowKey(const Ev: TLuniKeyEvent);
    procedure EnqueueKeyDown(const Ev: TLuniKeyEvent);
    procedure EnqueueKeyUp(const Ev: TLuniKeyEvent);
    procedure EnqueueImePreedit(const Text: string);
    procedure EnqueueImeCommit(const Text: string);
    procedure DeliverImeAction(Kind: TLuniInputActionKind; const Text: string);
    function ResolveImeTextEdit: PLuniTextEdit;
    procedure FlushPendingDragMove;
    procedure AppendPendingKey(var Pending: TArrayOfLuniKeyEvent; const Ev: TLuniKeyEvent);
    function DeliverOneKeyDown(const Ev: TLuniKeyEvent; out Tx: TLuniTx): Boolean;
    function DeliverKeyDownWithChain(const Ev: TLuniKeyEvent): Boolean;
    function InvokeWindowKeyWithChain(const Ev: TLuniKeyEvent): Boolean;
    function DeliverKeyDown(const Ev: TLuniKeyEvent): Boolean;
    function DeliverKeyUp(const Ev: TLuniKeyEvent): Boolean;
    procedure DrainActionQueue;
    procedure SyncImeAreaForFocus;
  public
    constructor Create(AState: Pointer; AViewFn: TLuniViewFn; ViewportW, ViewportH: Single; const AEnv: TLuniEnv);
    destructor Destroy; override;

    procedure MarkDirty;
    procedure SetViewport(W, H: Single);
    function HasActiveMotion: Boolean;
    procedure Frame(Dt: Double);
    procedure StepGrowthRows(Dt: Double);
    function Find(const Key: string; out X, Y: Single): Boolean;
    function Presented(const Key: string; out R: TRectLuni): Boolean;
    function RowGrowTrack(const Key: string; out T: TGrowTrack): Boolean;
    function FindLayout(const Key: string; out R: TRectLuni): Boolean;
    function Cx: TLuniCx;
    procedure PointerMove(X, Y: Single);
    procedure PointerDown(X, Y: Single; Button: TLuniPointerButton = pbPrimary); overload;
    procedure PointerDown(X, Y: Single; Button: TLuniPointerButton; QueueEdges: Boolean); overload;
    procedure PointerUp(X, Y: Single; Button: TLuniPointerButton = pbPrimary); overload;
    procedure PointerUp(X, Y: Single; Button: TLuniPointerButton; DrainImmediate: Boolean); overload;
    procedure CancelPointer;
    procedure Touch(ContactId: QWord; Phase: TLuniTouchPhase; X, Y: Single; ATime: Double = 0.0);
    procedure PointerWheel(X, Y, DeltaX, DeltaY: Single);
    { Precise trackpad/touchpad pixels (Rune WheelEvent.precise). Scaled by TrackpadScrollMultiplier. }
    procedure PointerWheelPrecise(X, Y, DeltaX, DeltaY: Single);
    function TrackpadScrollMultiplier: Single;
    procedure SetTrackpadScrollMultiplier(Multiplier: Single);
    { Handler-only touchscreen pan; never scrolls scroll views (Rune WheelEvent.touch). }
    procedure TouchWheel(X, Y, DeltaX, DeltaY: Single);
    { Trackpad / desktop phased rotation (Rune Runtime::rotate_event). }
    procedure RotateEvent(X, Y, Degrees: Single; Phase: TLuniGesturePhase = gpMoved);
    procedure MagnifyEvent(Delta, X, Y: Single; Phase: TLuniGesturePhase = gpMoved;
      Wheel: Boolean = False);
    function PinchWheel(X, Y, Dy: Single): Boolean;
    function HasPendingInput: Boolean;
    function KeyDown(const Ev: TLuniKeyEvent): Boolean;
    function KeyUp(const Ev: TLuniKeyEvent): Boolean;
    procedure DispatchFileDrop(const Files: TStringArray; X: Single = 0.0; Y: Single = 0.0);
    procedure SetFocus(const Key: string);
    function IsHovered(const Key: string): Boolean;
    function IsFocused(const Key: string): Boolean;
    function ScrollOffset(const Key: string): Single;
    function ScrollOffsetX(const Key: string): Single;
    function MiddleAutoscrollActive: Boolean;
    function MiddleAutoscrollStepArmed: Boolean;
    function ScrollMax(const Key: string): Single;
    function ScrollMaxX(const Key: string): Single;
    function VirtualRowsLastMountHigh: Integer;
    { Test / virtual-list parity: pin scroll to bottom and anchor offset when rows prepend at top. }
    procedure SnapScrollYToEnd(const Key: string);
    procedure ScrollToInstantY(const Key: string; Offset: Single);
    procedure AnchorScrollYPrepend(const Key: string; PrependHeight: Single);
    function DumpTree: string;
    function NodeCount: Integer;
    function NodeInfoAt(Idx: Integer; out Info: TLuniNodeSnapshot): Boolean;
    procedure RenderToPPM(const FilePath: string);
    function RenderToSnap(const FilePath: string; PreferGpu: Boolean = True): Boolean;
    function RenderToSnapBackend(const FilePath: string; PreferGpu: Boolean;
      out Backend: string; out ErrMsg: string): Boolean;
    function HasInputWaiting: Boolean;
    function InputContinuationPending: Boolean;
    function StepImmediateInput: Boolean;
    procedure SetPointerDispatch(Mode: TLuniPointerDispatch);
    procedure SetKeyboardDispatch(Mode: TLuniKeyboardDispatch);
    procedure SetWindowOnKey(Handler: TLuniWindowKeyProc);
    { Test / host hook: IME routes to this edit when focused field binding is not wired yet. }
    procedure SetImeTextEdit(AEdit: PLuniTextEdit);
    procedure ImePreedit(const Text: string);
    procedure ImeCommit(const Text: string);
    procedure SetTouchLongPress(Seconds: Double);
    function TouchLongPress: Double;
    procedure SetTouchHoldPolicy(Policy: Integer);
    function TouchHoldPolicy: Integer;
    function TakeWindowTitleChange(out Title: string): Boolean;
    function TakeUrgentFrame: Boolean;
    function HasImeArea: Boolean;
    function ImeArea: TLuniImeArea;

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
    property Touching: Boolean read FTouching;
    property TwoFingerGestureActive: Boolean read FTouch2Active;
    property ViewCommitCount: Integer read FViewCommitCount;
    function TouchMagnifyOwnerActive: Boolean;
    function TouchHoldDeadline: Double;
    function TouchHoldConfirming: Boolean;
    function ConfirmTouchHold(Attempt: Integer): Boolean;
    procedure NotifyHostTouchHold;
    function TouchHoldAttempt: Integer;
    function TouchInMenu: Boolean;
    function TakeTitlebarAction(out Action: TLuniTitlebarAction): Boolean;
    property PointerDispatch: TLuniPointerDispatch read FPointerDispatch;
    property KeyboardDispatch: TLuniKeyboardDispatch read FKeyboardDispatch;
  end;

function DefaultEnv: TLuniEnv;

implementation

uses
  luni_gpu_headless;

const
  HIT_PRESS     = 0;
  HIT_HOVER     = 1;
  HIT_SCROLL    = 2;
  HIT_MOVE      = 3;
  HIT_SECONDARY = 4;
  HIT_MIDDLE    = 5;
  HIT_CONTAIN   = 6;

function DefaultEnv: TLuniEnv;
begin
  Result.SystemDark := True;
  Result.Scale := 2.0;
end;

function NodeColorFiltered(const C: TColorLuni; const M: TColorMatrix): TColorLuni;
var
  P: TColorPort;
begin
  Result := C;
  if ColorMatrixIsIdentity(M) then Exit;
  P.R := C.R;
  P.G := C.G;
  P.B := C.B;
  P.A := C.A;
  P := ColorMatrixApplyColor(M, P);
  Result.R := P.R;
  Result.G := P.G;
  Result.B := P.B;
  Result.A := P.A;
end;

procedure ResolveInheritedColorMatrices(var Nodes: array of TRetainedNode; Count: Integer);
var
  I, Par: Integer;
  OwnHas, ParHas: Boolean;
  OwnM, ParM, Eff: TColorMatrix;
begin
  for I := 0 to Count - 1 do
  begin
    OwnHas := Nodes[I].HasColorMatrix;
    if OwnHas then
      OwnM := Nodes[I].ColorMatrixFilter;
    Par := Nodes[I].ParentIdx;
    ParHas := False;
    if Par >= 0 then
    begin
      ParHas := Nodes[Par].HasColorMatrix;
      if ParHas then
        ParM := Nodes[Par].ColorMatrixFilter;
    end;

    if not OwnHas and not ParHas then
    begin
      Nodes[I].HasColorMatrix := False;
      Continue;
    end;
    if OwnHas and (not ParHas) then
    begin
      if ColorMatrixIsIdentity(OwnM) then
        Nodes[I].HasColorMatrix := False
      else
      begin
        Nodes[I].HasColorMatrix := True;
        Nodes[I].ColorMatrixFilter := OwnM;
      end;
      Continue;
    end;
    if (not OwnHas) and ParHas then
    begin
      Nodes[I].HasColorMatrix := True;
      Nodes[I].ColorMatrixFilter := ParM;
      Continue;
    end;
    Eff := ColorMatrixThen(OwnM, ParM);
    if ColorMatrixIsIdentity(Eff) then
      Nodes[I].HasColorMatrix := False
    else
    begin
      Nodes[I].HasColorMatrix := True;
      Nodes[I].ColorMatrixFilter := Eff;
    end;
  end;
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
var
  E: Integer;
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
  FViewCommitCount := 0;
  FPressedIdx := -1;
  FHoveredId := '';
  FFocusedId := '';
  FFocusRestoreId := '';
  FPressFocusPending := False;
  FPressing := False;
  FCaptureIdx := -1;
  FDragActive := False;
  FPendingDragMove := False;
  FTouching := False;
  FTouchContactId := 0;
  FTouchHoldState := lhsIdle;
  FTouchHoldDue := 0.0;
  FTouchHoldSeq := 0;
  FTouchHoldIdx := -1;
  FTouchHoldFired := False;
  FTouchHoldPolicy := thpDirectTimer;
  FTouchLongPress := -1.0;
  FTouchMode := ttmNone;
  for E := 0 to 3 do
    FEdgeCandidates[E] := -1;
  FEdgeDragIdx := -1;
  FTouchScrollId := '';
  FTouchDragsAtOnce := False;
  FTouch2Active := False;
  FPinchIdx := -1;
  FWheelIdx := -1;
  FRotateIdx := -1;
  PinchChannelDisable(FPinchChannel);
  PanChannelDisable(FPanChannel);
  RotateChannelDisable(FRotateChannel);
  FTouchWheelClaimed := False;
  FTrackpadScrollMultiplier := 1.0;
  FTrackpadRotateOwnerIdx := -1;
  FTrackpadRotateDeclined := False;
  FTouchMagnifyOwnerId := '';
  FTouchMagnifyDeclined := False;
  FTrackpadMagnifyOwnerId := '';
  FTrackpadMagnifyDeclined := False;
  VelocityTrackerInit(FTouchVel);
  FForceInstantCommit := False;
  SetLength(FActionQueue, 0);
  FOnWindowKey := nil;
  FImeEdit := nil;
  FChainedInputWakePending := False;
  FPendingTitlebarAction := ltaNone;
  FTitlebarPressTag := ttpRest;
  FTitlebarPairAt := 0.0;
  FTitlebarPairX := 0.0;
  FTitlebarPairY := 0.0;
  FHasPendingWindowTitle := False;
  FPendingWindowTitle := '';
  FUrgentFramePending := False;
  FHasImeArea := False;
  FAutoscrollSeq := 0;
  FAutoscroll := AutoscrollDefaultState;
  FAutoscrollHorzId := '';
  FAutoscrollVertId := '';
  FPointerDispatch := DefaultPointerDispatch;
  FPointerDispatch := ResolvePointerDispatch(FPointerDispatch,
    GetEnvironmentVariable(LUNI_POINTER_DISPATCH_ENV));
  FKeyboardDispatch := DefaultKeyboardDispatch;
  FKeyboardDispatch := ResolveKeyboardDispatch(FKeyboardDispatch,
    GetEnvironmentVariable(LUNI_KEYBOARD_DISPATCH_ENV));
  FLayoutStore := TLuniLayoutStore.Create;
  FTextSys := TLuniTextSystem.Create;
  if (AEnv.FontSansPath <> '') or (AEnv.FontBoldPath <> '') or (AEnv.FontMonoPath <> '') then
    FTextSys.SetFontPaths(AEnv.FontSansPath, AEnv.FontBoldPath, AEnv.FontMonoPath);
  FImageAtlas := TLuniImageAtlas.Create;
  FFlattenOwnedEls := TFPList.Create;
end;

destructor TLuniRuntime.Destroy;
begin
  ReleaseFlattenOwnedEls;
  FFlattenOwnedEls.Free;
  FImageAtlas.Free;
  FTextSys.Free;
  FLayoutStore.Free;
  inherited Destroy;
end;

procedure TLuniRuntime.ReleaseFlattenOwnedEls;
var
  I: Integer;
begin
  for I := 0 to FFlattenOwnedEls.Count - 1 do
    TEl(FFlattenOwnedEls[I]).Free;
  FFlattenOwnedEls.Clear;
end;

procedure TLuniRuntime.OwnFlattenEl(El: TEl);
begin
  if El = nil then Exit;
  FFlattenOwnedEls.Add(El);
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
    if FNodes[I].UseRowGrow and GrowMoving(FNodes[I].RowGrow) then Exit(True);
  end;
  for I := 0 to High(FScrolls) do
  begin
    if not TrackIsSettled(FScrolls[I].TrackY, FClock) then Exit(True);
    if not TrackIsSettled(FScrolls[I].TrackX, FClock) then Exit(True);
  end;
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
  TrackSetScalar(FScrolls[N].TrackX, 0.0);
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

function TLuniRuntime.CurrentScrollX(const StableId: string): Single;
var
  Idx: Integer;
  Vel: Single;
begin
  Idx := FindScrollIndex(StableId, False);
  if Idx < 0 then Exit(0.0);
  Result := TrackSampleScalar(FScrolls[Idx].TrackX, FClock, Vel);
end;

function TLuniRuntime.ScrollViewportHeight(const ScrollStableId: string): Single;
var
  Idx: Integer;
  Vel: Single;
begin
  Result := FViewportH;
  if ScrollStableId = '' then Exit;
  Idx := FindRetainedById(ScrollStableId);
  if Idx < 0 then Exit;
  Result := TrackSampleScalar(FNodes[Idx].TrackH, FClock, Vel);
  if Result < 1.0 then Result := FViewportH;
end;

function TLuniRuntime.CountFlattenSlots(El: TEl): Integer;
var
  I, StartRow, EndRow: Integer;
  ScrollOff, ViewH, Est: Single;
  RowEl: TEl;
  SavedScroll: string;
begin
  Result := 1;
  if El.HasVirtualRows then
  begin
    Est := El.VirtualEstimate;
    ViewH := ScrollViewportHeight(FFlattenScrollStableId);
    ScrollOff := CurrentScrollY(FFlattenScrollStableId);
    VirtualRowsMountedRange(ScrollOff, ViewH, Est, El.VirtualRowCount, El.VirtualOverscanVp,
      StartRow, EndRow);
    Result := Result + 2;
    for I := StartRow to EndRow - 1 do
    begin
      RowEl := El.VirtualRowBuildProc(FState, I);
      try
        Result := Result + CountFlattenSlots(RowEl);
      finally
        RowEl.Free;
      end;
    end;
    Exit;
  end;
  SavedScroll := FFlattenScrollStableId;
  if El.IsScrollY and (El.KeyStr <> '') then
    FFlattenScrollStableId := 'k:' + El.KeyStr;
  for I := 0 to El.ChildCount - 1 do
    Result := Result + CountFlattenSlots(El.ChildAt(I));
  FFlattenScrollStableId := SavedScroll;
end;

procedure TLuniRuntime.FlattenVirtualPadding(Height: Single; const Path: string;
  ParentIdx: Integer; var Measured: array of TMeasuredNode; var MeasuredCount: Integer;
  var SlotsUsed: Integer);
var
  PadEl: TEl;
begin
  if Height <= 0.0 then Exit;
  PadEl := LuniEl.WFull.H(Height);
  FlattenNode(PadEl, Path, ParentIdx, Measured, MeasuredCount, SlotsUsed);
  OwnFlattenEl(PadEl);
end;

procedure TLuniRuntime.FlattenNode(El: TEl; const Path: string; ParentMeasuredIdx: Integer;
  var Measured: array of TMeasuredNode; var MeasuredCount: Integer; var SlotsUsed: Integer);
var
  MyIdx, I, ChildMIdx, PrevChildMIdx, CtxIdx, StartRow, EndRow: Integer;
  MyId, ChildPath: string;
  Slot: TSlotId;
  ChildSlots: array of TSlotId;
  EffStyle: TCompactStyle;
  ScrollOff, ViewH, Est, BeforeH, AfterH: Single;
  RowEl: TEl;
  RowKey: string;
  SavedScroll: string;
  SlotIdx, SlotN: Integer;
begin
  SavedScroll := FFlattenScrollStableId;
  if El.IsScrollY and (El.KeyStr <> '') then
    FFlattenScrollStableId := 'k:' + El.KeyStr;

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
  if El.HasVirtualRows then
  begin
    Est := El.VirtualEstimate;
    ViewH := ScrollViewportHeight(FFlattenScrollStableId);
    ScrollOff := CurrentScrollY(FFlattenScrollStableId);
    EnsureVirtualRowKeysSynced(MyId, El);
    VirtualRowsMountedRange(ScrollOff, ViewH, Est, El.VirtualRowCount, El.VirtualOverscanVp,
      StartRow, EndRow);
    BeforeH := VirtualRowsBeforeHeight(StartRow, Est);
    AfterH := VirtualRowsAfterHeight(EndRow, El.VirtualRowCount, Est);
    SlotN := (EndRow - StartRow);
    if BeforeH > 0.0 then Inc(SlotN);
    if AfterH > 0.0 then Inc(SlotN);
    SetLength(ChildSlots, SlotN);
    SlotIdx := 0;
    if BeforeH > 0.0 then
    begin
      ChildMIdx := MeasuredCount;
      FlattenVirtualPadding(BeforeH, Path + '/vb', MyIdx, Measured, MeasuredCount, SlotsUsed);
      ChildSlots[SlotIdx] := Measured[ChildMIdx].SlotId;
      Inc(SlotIdx);
      Measured[MyIdx].FirstChild := ChildMIdx;
      PrevChildMIdx := ChildMIdx;
    end;
    for I := StartRow to EndRow - 1 do
    begin
      if I > FVirtualMountHigh then
        FVirtualMountHigh := I;
      RowKey := VirtualRowKeyCached(MyId, El, I);
      RowEl := El.VirtualRowBuildProc(FState, I);
      if RowKey <> '' then
        RowEl.Key(RowKey);
      ChildPath := Path + '/vr' + IntToStr(I);
      ChildMIdx := MeasuredCount;
      FlattenNode(RowEl, ChildPath, MyIdx, Measured, MeasuredCount, SlotsUsed);
      OwnFlattenEl(RowEl);
      ChildSlots[SlotIdx] := Measured[ChildMIdx].SlotId;
      Inc(SlotIdx);
      if PrevChildMIdx < 0 then Measured[MyIdx].FirstChild := ChildMIdx
      else Measured[PrevChildMIdx].NextSibling := ChildMIdx;
      PrevChildMIdx := ChildMIdx;
    end;
    if AfterH > 0.0 then
    begin
      ChildMIdx := MeasuredCount;
      FlattenVirtualPadding(AfterH, Path + '/va', MyIdx, Measured, MeasuredCount, SlotsUsed);
      ChildSlots[SlotIdx] := Measured[ChildMIdx].SlotId;
      if PrevChildMIdx < 0 then Measured[MyIdx].FirstChild := ChildMIdx
      else Measured[PrevChildMIdx].NextSibling := ChildMIdx;
      PrevChildMIdx := ChildMIdx;
    end;
    SetLength(ChildSlots, SlotIdx);
  end
  else
  begin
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
  end;
  FFlattenScrollStableId := SavedScroll;

  EffStyle := El.Style;
  if (ParentMeasuredIdx >= 0) and
     (Measured[ParentMeasuredIdx].ElRef.IsScrollY or Measured[ParentMeasuredIdx].ElRef.IsScrollX) then
    EffStyle.FlexShrink := 0.0;

  if (El.Kind = ekText) and (El.ChildCount = 0) then
  begin
    CtxIdx := FTextLeafCtxCount;
    Inc(FTextLeafCtxCount);
    FTextLeafCtxs[CtxIdx].El := El;
    FTextLeafCtxs[CtxIdx].TextSys := FTextSys;
    Slot := FLayoutStore.NewLeaf(EffStyle, @TextLeafMeasure, @FTextLeafCtxs[CtxIdx]);
  end
  else if Measured[MyIdx].FirstChild < 0 then
    Slot := FLayoutStore.NewLeaf(EffStyle, nil, nil)
  else
    Slot := FLayoutStore.NewWithChildren(EffStyle, ChildSlots);

  Measured[MyIdx].SlotId := Slot;
  Inc(SlotsUsed);
end;

function TLuniRuntime.FindVirtualListSnap(const ListStableId: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to High(FVirtualListSnaps) do
    if FVirtualListSnaps[I].ListStableId = ListStableId then
      Exit(I);
end;

procedure TLuniRuntime.SetVirtualListSnap(const ListStableId: string; Version: QWord;
  RowCount: Integer);
var
  I: Integer;
begin
  I := FindVirtualListSnap(ListStableId);
  if I < 0 then
  begin
    I := Length(FVirtualListSnaps);
    SetLength(FVirtualListSnaps, I + 1);
    FVirtualListSnaps[I].ListStableId := ListStableId;
  end;
  FVirtualListSnaps[I].Version := Version;
  FVirtualListSnaps[I].RowCount := RowCount;
end;

procedure TLuniRuntime.EnsureVirtualRowKeysSynced(const ListStableId: string; El: TEl);
var
  Idx, N: Integer;
  Keys: TStringArray;
  Prev: TVirtualListSnap;
begin
  if not Assigned(El.VirtualRowKeyProc) then
    Exit;
  Idx := FindVirtualListSnap(ListStableId);
  if Idx < 0 then
  begin
    VirtualRebuildAllKeys(Keys, El.VirtualRowCount, FState, El.VirtualRowKeyProc);
    N := Length(FVirtualListSnaps);
    SetLength(FVirtualListSnaps, N + 1);
    FVirtualListSnaps[N].ListStableId := ListStableId;
    FVirtualListSnaps[N].Version := El.VirtualRowsVersionVal;
    FVirtualListSnaps[N].RowCount := El.VirtualRowCount;
    FVirtualListSnaps[N].Keys := Keys;
    FVirtualListSnaps[N].AppendOnlyFast := False;
    Exit;
  end;
  Prev := FVirtualListSnaps[Idx];
  Keys := Prev.Keys;
  FVirtualListSnaps[Idx].AppendOnlyFast := False;
  if El.VirtualAppendOnly and (El.VirtualRowsVersionVal = Prev.Version) and
     (El.VirtualRowCount > Length(Keys)) and (Length(Keys) > 0) then
  begin
    if VirtualTryAppendKeys(Keys, El.VirtualRowCount, FState, El.VirtualRowKeyProc) then
      FVirtualListSnaps[Idx].AppendOnlyFast := True
    else
      VirtualRebuildAllKeys(Keys, El.VirtualRowCount, FState, El.VirtualRowKeyProc);
  end
  else if (El.VirtualRowCount <> Length(Keys)) or
          (El.VirtualRowsVersionVal <> Prev.Version) or
          (not El.VirtualAppendOnly) then
    VirtualRebuildAllKeys(Keys, El.VirtualRowCount, FState, El.VirtualRowKeyProc);
  FVirtualListSnaps[Idx].Keys := Keys;
end;

function TLuniRuntime.VirtualRowKeyCached(const ListStableId: string; El: TEl;
  Index: Integer): string;
var
  Idx: Integer;
begin
  Idx := FindVirtualListSnap(ListStableId);
  if (Idx >= 0) and (Index >= 0) and (Index <= High(FVirtualListSnaps[Idx].Keys)) then
    Exit(FVirtualListSnaps[Idx].Keys[Index]);
  if Assigned(El.VirtualRowKeyProc) then
    Result := El.VirtualRowKeyProc(FState, Index)
  else
    Result := '';
end;

procedure TLuniRuntime.ApplyVirtualListScrollAnchors(const NewNodes: array of TRetainedNode);
var
  I, SnapIdx, ParIdx, SIdx: Integer;
  Delta, NewY: Single;
  Prev: TVirtualListSnap;
begin
  for I := 0 to High(NewNodes) do
  begin
    if not NewNodes[I].VirtualRowsActive then Continue;
    SnapIdx := FindVirtualListSnap(NewNodes[I].StableId);
    if SnapIdx < 0 then
    begin
      SetVirtualListSnap(NewNodes[I].StableId, NewNodes[I].VirtualVersion,
        NewNodes[I].VirtualRowCount);
      Continue;
    end;
    Prev := FVirtualListSnaps[SnapIdx];
    if (not NewNodes[I].VirtualAppendOnly) and (NewNodes[I].VirtualVersion <> Prev.Version) and
       (NewNodes[I].VirtualRowCount > Prev.RowCount) then
    begin
      ParIdx := NewNodes[I].ParentIdx;
      if (ParIdx >= 0) and NewNodes[ParIdx].ScrollY then
      begin
        Delta := (NewNodes[I].VirtualRowCount - Prev.RowCount) * NewNodes[I].VirtualEstimate;
        SIdx := FindScrollIndex(NewNodes[ParIdx].StableId, False);
        if (SIdx >= 0) and (Delta > 0.0) then
        begin
          NewY := VirtualScrollOffsetAfterPrepend(FScrolls[SIdx].TargetY, Delta,
            FScrolls[SIdx].MaxY);
          FScrolls[SIdx].TargetY := NewY;
          TrackSetScalar(FScrolls[SIdx].TrackY, NewY);
        end;
      end;
    end;
    SetVirtualListSnap(NewNodes[I].StableId, NewNodes[I].VirtualVersion,
      NewNodes[I].VirtualRowCount);
  end;
end;

function TLuniRuntime.VirtualRowsLastMountHigh: Integer;
begin
  Result := FVirtualMountHigh;
end;

procedure TLuniRuntime.MeasureAndApply;
var
  RootEl, El: TEl;
  TotalNodes, MeasuredCount, SlotsUsed, I, E, OldIdx, MatchIdx, CurPar, ChildIdx, SIdx: Integer;
  Measured: array of TMeasuredNode;
  NewNodes: array of TRetainedNode;
  Box: TBoxLayout;
  EffMotion: TSpring;
  EffFill: TColorLuni;
  Instant, MatchedInherited: Boolean;
  ContentBottom, OldWinX, OldWinY, ParX, ParY, OldW, OldH, TmpVel: Single;
begin
  Inc(FViewCommitCount);
  ReleaseFlattenOwnedEls;
  RootEl := FViewFn(FState);
  try
    FFlattenScrollStableId := '';
    FVirtualMountHigh := -1;
    TotalNodes := CountFlattenSlots(RootEl);
    SetLength(Measured, TotalNodes);
    SetLength(FTextLeafCtxs, TotalNodes);
    FTextLeafCtxCount := 0;
    MeasuredCount := 0;
    SlotsUsed := 0;
    FLayoutStore.Clear;
    FHasActiveSpring := False;
    FActiveSpring := SpringNone;

    FlattenNode(RootEl, '0', -1, Measured, MeasuredCount, SlotsUsed);
    if MeasuredCount > TotalNodes then
      raise Exception.Create('virtual flatten exceeded slot budget');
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
      NewNodes[I].PointerButtonMask := El.PointerButtonMask;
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
      NewNodes[I].ScrollX := El.IsScrollX;
      NewNodes[I].TouchAtOnce := El.TouchAtOnce;
      NewNodes[I].ClaimsDragHoriz := El.ClaimsDragHoriz;
      NewNodes[I].ClaimsDragVert := El.ClaimsDragVert;
      NewNodes[I].WindowDrag := El.IsWindowDrag;
      NewNodes[I].VirtualRowsActive := El.HasVirtualRows;
      NewNodes[I].VirtualRowCount := El.VirtualRowCount;
      NewNodes[I].VirtualEstimate := El.VirtualEstimate;
      NewNodes[I].VirtualVersion := El.VirtualRowsVersionVal;
      NewNodes[I].VirtualOverscanVp := El.VirtualOverscanVp;
      NewNodes[I].VirtualAppendOnly := El.VirtualAppendOnly;
      NewNodes[I].OnMagnifyProc := El.OnMagnifyProc;
      NewNodes[I].OnWheelProc := El.OnWheelProc;
      NewNodes[I].OnRotateProc := El.OnRotateProc;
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
      for E := 0 to 3 do
      begin
        NewNodes[I].EdgeDragActive[E] := El.EdgeDragBinding(E).Active;
        NewNodes[I].EdgeDragBand[E] := El.EdgeDragBinding(E).BandWidth;
        NewNodes[I].EdgeDragProc[E] := El.EdgeDragBinding(E).Proc;
      end;
      NewNodes[I].OnFocusChangeProc := El.OnFocusChangeProc;
      NewNodes[I].OnFocusChangeMethod := El.OnFocusChangeMethod;
      NewNodes[I].OnDoublePressProc := El.OnDoublePressProc;
      NewNodes[I].OnSecondaryPressProc := El.OnSecondaryPressProc;
      NewNodes[I].OnMiddlePressProc := El.OnMiddlePressProc;
      NewNodes[I].OnHoverChangeProc := El.OnHoverChangeProc;
      NewNodes[I].OnPointerMoveProc := El.OnPointerMoveProc;
      NewNodes[I].OnAnyPressProc := El.OnAnyPressProc;
      NewNodes[I].OnButtonProc := El.OnButtonProc;
      NewNodes[I].OnScrollOffsetProc := El.OnScrollOffsetProc;
      NewNodes[I].OnPasteProc := El.OnPasteProc;
      NewNodes[I].OnEscapeProc := El.OnEscapeProc;
      NewNodes[I].OnFileDropProc := El.OnFileDropProc;
      NewNodes[I].OnKeyUpProc := El.OnKeyUpProc;
      NewNodes[I].ImeTextEdit := El.TextEdit;
      NewNodes[I].MatchedKey := El.MatchedKeyStr;
      NewNodes[I].IsModal := El.IsModal;
      NewNodes[I].LiveOpacityPtr := El.LiveOpacityPtr;
      NewNodes[I].LiveOffsetXPtr := El.LiveOffsetXPtr;
      NewNodes[I].LiveOffsetYPtr := El.LiveOffsetYPtr;
      NewNodes[I].UsesLayer := El.UsesLayer;
      NewNodes[I].LayerAlpha := El.LayerAlphaVal;
      NewNodes[I].LayerBlendMode := El.LayerBlendModeVal;
      NewNodes[I].HasColorMatrix := El.HasColorMatrixVal;
      NewNodes[I].ColorMatrixFilter := El.ColorMatrixVal;
      NewNodes[I].RotateRad := El.RotateRad;
      NewNodes[I].HasBackdropBlur := El.HasBackdropBlur;
      NewNodes[I].BlurSigma := El.BlurSigma;
      NewNodes[I].BlurTint := El.BlurTint;
      NewNodes[I].ParentIdx := Measured[I].ParentIdx;
      NewNodes[I].FirstChild := Measured[I].FirstChild;
      NewNodes[I].NextSibling := Measured[I].NextSibling;
      NewNodes[I].IsGrowthStack := El.IsGrowthStack;
      NewNodes[I].UseRowGrow := (Measured[I].ParentIdx >= 0) and
        NewNodes[Measured[I].ParentIdx].IsGrowthStack;
      NewNodes[I].RowStreaming := El.IsStreaming;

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
        if NewNodes[I].UseRowGrow then
          NewNodes[I].RowGrow := FNodes[OldIdx].RowGrow;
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

      if NewNodes[I].UseRowGrow then
      begin
        if OldIdx < 0 then
          NewNodes[I].RowGrow := GrowTrackSettled(NewNodes[I].TargetRect.H);
        if NewNodes[I].RowStreaming then
        begin
          GrowTrackSetKind(NewNodes[I].RowGrow, True, False);
          NewNodes[I].ClipContent := True;
        end;
        GrowTrackRetarget(NewNodes[I].RowGrow, NewNodes[I].TargetRect.H);
      end;

      Instant := (not FHasCommittedOnce) or FForceInstantCommit;
      TrackAnimateScalar(NewNodes[I].TrackX, NewNodes[I].TargetRect.X, EffMotion, FClock, Instant);
      TrackAnimateScalar(NewNodes[I].TrackY, NewNodes[I].TargetRect.Y, EffMotion, FClock, Instant);
      TrackAnimateScalar(NewNodes[I].TrackW, NewNodes[I].TargetRect.W, EffMotion, FClock, Instant);
      if NewNodes[I].UseRowGrow then
        TrackSetScalar(NewNodes[I].TrackH, NewNodes[I].RowGrow.H)
      else
        TrackAnimateScalar(NewNodes[I].TrackH, NewNodes[I].TargetRect.H, EffMotion, FClock, Instant);
      TrackAnimateScalar(NewNodes[I].TrackRadius, NewNodes[I].TargetRadius, EffMotion, FClock, Instant);
      TrackAnimateColor(NewNodes[I].TrackFill, NewNodes[I].TargetFill, EffMotion, FClock, Instant);
    end;

    ResolveInheritedColorMatrices(NewNodes, MeasuredCount);

    FNodes := NewNodes;

  { Compute scroll limits for ScrollY / ScrollX nodes }
    for I := 0 to MeasuredCount - 1 do
    begin
      if not NewNodes[I].ScrollY and not NewNodes[I].ScrollX then Continue;
      SIdx := FindScrollIndex(NewNodes[I].StableId, True);
      if NewNodes[I].ScrollY then
      begin
        ContentBottom := 0.0;
        ChildIdx := NewNodes[I].FirstChild;
        if (ChildIdx >= 0) and NewNodes[ChildIdx].VirtualRowsActive then
          ContentBottom := VirtualRowsTotalHeight(NewNodes[ChildIdx].VirtualRowCount,
            NewNodes[ChildIdx].VirtualEstimate) + NewNodes[ChildIdx].TargetRect.Y
        else
          while ChildIdx >= 0 do
          begin
            ContentBottom := Max(ContentBottom,
              NewNodes[ChildIdx].TargetRect.Y + NewNodes[ChildIdx].TargetRect.H);
            ChildIdx := NewNodes[ChildIdx].NextSibling;
          end;
        ContentBottom := ContentBottom + NewNodes[I].PadBottom;
        FScrolls[SIdx].MaxY := Max(0.0, ContentBottom - NewNodes[I].TargetRect.H);
        if FScrolls[SIdx].TargetY > FScrolls[SIdx].MaxY then
        begin
          FScrolls[SIdx].TargetY := FScrolls[SIdx].MaxY;
          TrackSetScalar(FScrolls[SIdx].TrackY, FScrolls[SIdx].TargetY);
        end;
      end;
      if NewNodes[I].ScrollX then
      begin
        ContentBottom := 0.0;
        ChildIdx := NewNodes[I].FirstChild;
        while ChildIdx >= 0 do
        begin
          ContentBottom := Max(ContentBottom,
            NewNodes[ChildIdx].TargetRect.X + NewNodes[ChildIdx].TargetRect.W);
          ChildIdx := NewNodes[ChildIdx].NextSibling;
        end;
        FScrolls[SIdx].MaxX := Max(0.0, ContentBottom - NewNodes[I].TargetRect.W);
        if FScrolls[SIdx].TargetX > FScrolls[SIdx].MaxX then
        begin
          FScrolls[SIdx].TargetX := FScrolls[SIdx].MaxX;
          TrackSetScalar(FScrolls[SIdx].TrackX, FScrolls[SIdx].TargetX);
        end;
      end;
    end;

    ApplyVirtualListScrollAnchors(FNodes);
    FHasCommittedOnce := True;
    FForceInstantCommit := False;
    FNeedsCommit := False;
    MiddleAutoscrollAfterLayout;
    MiddleAutoscrollValidateViewports;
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
      ClipX0 * Scale, ClipY0 * Scale, ClipX1 * Scale, ClipY1 * Scale,
      FNodes[Idx].LayerBlendMode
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

  if FNodes[Idx].HasColorMatrix then
  begin
    FillC := NodeColorFiltered(FillC, FNodes[Idx].ColorMatrixFilter);
    BdrC := NodeColorFiltered(BdrC, FNodes[Idx].ColorMatrixFilter);
    TxtC := NodeColorFiltered(TxtC, FNodes[Idx].ColorMatrixFilter);
    ShdC := NodeColorFiltered(ShdC, FNodes[Idx].ColorMatrixFilter);
    GradC0 := NodeColorFiltered(GradC0, FNodes[Idx].ColorMatrixFilter);
    GradC1 := NodeColorFiltered(GradC1, FNodes[Idx].ColorMatrixFilter);
    RadC0 := NodeColorFiltered(RadC0, FNodes[Idx].ColorMatrixFilter);
    RadC1 := NodeColorFiltered(RadC1, FNodes[Idx].ColorMatrixFilter);
    InsC := NodeColorFiltered(InsC, FNodes[Idx].ColorMatrixFilter);
  end;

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

  GrowthRowChildClipRect(FNodes[Idx].ClipContent, FNodes[Idx].UseRowGrow, FNodes[Idx].RowGrow,
    X, Y, W, H, ClipX0, ClipY0, ClipX1, ClipY1, CX0, CY0, CX1, CY1);

  ChildOffY := Y;
  if FNodes[Idx].ScrollY then
    ChildOffY := Y - CurrentScrollY(FNodes[Idx].StableId);
  if FNodes[Idx].ScrollX then
    X := X - CurrentScrollX(FNodes[Idx].StableId);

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

procedure TLuniRuntime.StepGrowthRows(Dt: Double);
var
  I: Integer;
  Spring: TSpring;
  Edge: TStreamEdge;
begin
  if Dt <= 0.0 then Exit;
  Spring := SpringNew(GROWTH_SPRING_DURATION, 0.0);
  if FHasActiveSpring then
    Spring := FActiveSpring;
  Edge := StreamEdgeFeather;
  for I := 0 to High(FNodes) do
  begin
    if not FNodes[I].UseRowGrow then Continue;
    GrowthRuntimeAdvanceTrack(FNodes[I].RowGrow, Dt, Spring, Edge);
    TrackSetScalar(FNodes[I].TrackH, FNodes[I].RowGrow.H);
  end;
end;

procedure TLuniRuntime.Frame(Dt: Double);
var
  I: Integer;
begin
  if (not PointerDispatchIsImmediate(FPointerDispatch)) or
     (not KeyboardDispatchIsImmediate(FKeyboardDispatch)) then
    DrainActionQueue;
  TryConfirmTouchHold;
  if Dt > 0.0 then
  begin
    FClock := FClock + Dt;
    FlushPendingDragMove;
    MiddleAutoscrollFrameStep;
    ProcessTouchHold;
    if not PointerDispatchIsImmediate(FPointerDispatch) then
      DrainActionQueue;
  end;
  if FNeedsCommit then
    MeasureAndApply;
  DropStaleFocus;
  if Dt > 0.0 then
  begin
    StepGrowthRows(Dt);
    for I := 0 to High(FNodes) do
    begin
      if FNodes[I].LiveOpacityPtr <> nil then
        LiveFloatStep(FNodes[I].LiveOpacityPtr^, Dt);
      if FNodes[I].LiveOffsetXPtr <> nil then
        LiveFloatStep(FNodes[I].LiveOffsetXPtr^, Dt);
      if FNodes[I].LiveOffsetYPtr <> nil then
        LiveFloatStep(FNodes[I].LiveOffsetYPtr^, Dt);
    end;
  end;
  BuildInstances;
  if Length(FInstances) > 0 then
  begin
    MarksOnDisplayAt(FClock);
    MarksPresented;
  end;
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
    if (Parent >= 0) and FNodes[Parent].ScrollX then
      X := X - CurrentScrollX(FNodes[Parent].StableId);
    Cur := Parent;
  end;
  R.X := X;
  R.Y := Y;
  R.W := TrackSampleScalar(FNodes[Idx].TrackW, FClock, Vel);
  R.H := TrackSampleScalar(FNodes[Idx].TrackH, FClock, Vel);
  Result := True;
end;

function TLuniRuntime.RowGrowTrack(const Key: string; out T: TGrowTrack): Boolean;
var
  Idx: Integer;
begin
  Idx := FindRetainedByKey(Key);
  if (Idx < 0) or (not FNodes[Idx].UseRowGrow) then
  begin
    T := GrowTrackSettled(0.0);
    Exit(False);
  end;
  T := FNodes[Idx].RowGrow;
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
    if (Parent >= 0) and FNodes[Parent].ScrollX then
      X := X - CurrentScrollX(FNodes[Parent].StableId);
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

function TLuniRuntime.AnyEdgeCandidate: Boolean;
var
  E: Integer;
begin
  for E := 0 to 3 do
    if FEdgeCandidates[E] >= 0 then Exit(True);
  Result := False;
end;

function TLuniRuntime.NodeTouchDragsAtOnce(Idx: Integer): Boolean;
begin
  Result := (Idx >= 0) and (Idx <= High(FNodes)) and FNodes[Idx].TouchAtOnce and
    (Assigned(FNodes[Idx].OnDragProc) or Assigned(FNodes[Idx].OnDragMethod));
end;

function TLuniRuntime.NodeHasWindowDrag(Idx: Integer): Boolean;
begin
  Result := False;
  while Idx >= 0 do
  begin
    if FNodes[Idx].WindowDrag then Exit(True);
    Idx := FNodes[Idx].ParentIdx;
  end;
end;

function TLuniRuntime.NodeBareWindowDrag(Idx: Integer): Boolean;
begin
  Result := False;
  if (Idx < 0) or (Idx > High(FNodes)) then Exit;
  Result := FNodes[Idx].WindowDrag and not NodeHasPressHandler(Idx) and
    not Assigned(FNodes[Idx].OnDoublePressProc) and
    not (Assigned(FNodes[Idx].OnDragProc) or Assigned(FNodes[Idx].OnDragMethod));
end;

procedure TLuniRuntime.TitlebarPressBareRegion(NowAt: Double; X, Y: Single; DeferDrag: Boolean);
var
  WantDrag, WantDouble: Boolean;
begin
  TitlebarPressRegion(FTitlebarPressTag, FTitlebarPairAt, FTitlebarPairX, FTitlebarPairY,
    NowAt, X, Y, LUNI_TITLEBAR_DOUBLE_CLICK_INTERVAL, DeferDrag, WantDrag, WantDouble);
  if WantDouble then
    FPendingTitlebarAction := ltaDoubleClick
  else if WantDrag then
    FPendingTitlebarAction := ltaDrag;
end;

procedure TLuniRuntime.TitlebarReleasePrimary;
begin
  TitlebarPressReleasePrimary(FTitlebarPressTag);
end;

procedure TLuniRuntime.TitlebarClearPress;
begin
  TitlebarPressClear(FTitlebarPressTag);
end;

procedure TLuniRuntime.TitlebarPointerMove(X, Y: Single);
var
  WantDrag: Boolean;
begin
  TitlebarPressMovePointer(FTitlebarPressTag, FTitlebarPairX, FTitlebarPairY, X, Y, WantDrag);
  if WantDrag then
    FPendingTitlebarAction := ltaDrag;
end;

function TLuniRuntime.HandlerTargetAt(X, Y: Single; NeedMagnify, NeedWheel,
  NeedRotate: Boolean): Integer;
var
  Idx: Integer;
begin
  Result := -1;
  if Length(FNodes) = 0 then Exit;
  Idx := HitTestInteractive(0, X, Y, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH, HIT_PRESS);
  while Idx >= 0 do
  begin
    if NeedMagnify and Assigned(FNodes[Idx].OnMagnifyProc) then Exit(Idx);
    if NeedWheel and Assigned(FNodes[Idx].OnWheelProc) then Exit(Idx);
    if NeedRotate and Assigned(FNodes[Idx].OnRotateProc) then Exit(Idx);
    Idx := FNodes[Idx].ParentIdx;
  end;
end;

function TLuniRuntime.MagnifyTargetAt(X, Y: Single): Integer;
begin
  Result := HandlerTargetAt(X, Y, True, False, False);
end;

function TLuniRuntime.WheelTargetAt(X, Y: Single): Integer;
begin
  Result := HandlerTargetAt(X, Y, False, True, False);
end;

function TLuniRuntime.RotateTargetAt(X, Y: Single): Integer;
begin
  Result := HandlerTargetAt(X, Y, False, False, True);
end;

function TLuniRuntime.NodeHasEdgeDrag(Idx: Integer): Boolean;
var
  S: Integer;
begin
  for S := 0 to 3 do
    if FNodes[Idx].EdgeDragActive[S] then Exit(True);
  Result := False;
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
    NodeHasEdgeDrag(Idx) or Assigned(FNodes[Idx].OnMagnifyProc) or
    Assigned(FNodes[Idx].OnWheelProc) or Assigned(FNodes[Idx].OnRotateProc) or
    FNodes[Idx].Focusable or FNodes[Idx].WindowDrag;
end;

procedure TLuniRuntime.CancelActiveTouchPress;
begin
  if FDragActive or ((FCaptureIdx >= 0) and
     (Assigned(FNodes[FCaptureIdx].OnDragProc) or Assigned(FNodes[FCaptureIdx].OnDragMethod))) then
  begin
    DispatchDrag(FCaptureIdx, dpUp, FPointerX, FPointerY, True, False);
    FDragActive := False;
    FPendingDragMove := False;
  end;
  FPressing := False;
  FPressedIdx := -1;
  FCaptureIdx := -1;
end;

function TLuniRuntime.DispatchMagnify(Idx: Integer; Phase: TLuniGesturePhase; Delta: Single;
  MidX, MidY: Single; Wheel: Boolean): Boolean;
var
  Ev: TLuniMagnifyEvent;
  Tx: TLuniTx;
  NX, NY, NW, NH: Single;
begin
  Result := False;
  if (Idx < 0) or (Idx > High(FNodes)) then Exit;
  if not Assigned(FNodes[Idx].OnMagnifyProc) then Exit;
  if not NodeLocalRect(Idx, NX, NY, NW, NH) then Exit;
  Ev.Phase := Phase;
  Ev.Delta := Delta;
  Ev.X := MidX - NX;
  Ev.Y := MidY - NY;
  Ev.Wheel := Wheel;
  TxReset(Tx, MidX, MidY, pbPrimary);
  Result := FNodes[Idx].OnMagnifyProc(FState, Ev, Tx);
  ApplyTx(Tx);
end;

function TLuniRuntime.DispatchMagnifyChainAt(HitX, HitY, DelX, DelY: Single;
  Phase: TLuniGesturePhase; Delta: Single; Wheel: Boolean;
  out OwnerStableId: string): Boolean;
var
  Idx, Cur: Integer;
begin
  Result := False;
  OwnerStableId := '';
  if Length(FNodes) = 0 then Exit;
  Cur := HitTestInteractive(0, HitX, HitY, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH, HIT_PRESS);
  Idx := Cur;
  while Idx >= 0 do
  begin
    if Assigned(FNodes[Idx].OnMagnifyProc) then
    begin
      if DispatchMagnify(Idx, Phase, Delta, DelX, DelY, Wheel) then
      begin
        OwnerStableId := FNodes[Idx].StableId;
        Exit(True);
      end;
    end;
    Idx := FNodes[Idx].ParentIdx;
  end;
end;

function TLuniRuntime.ResolveTouchMagnifyOwnerIdx: Integer;
begin
  if FTouchMagnifyOwnerId = '' then
    Result := -1
  else
    Result := FindRetainedById(FTouchMagnifyOwnerId);
end;

function TLuniRuntime.ResolveTrackpadMagnifyOwnerIdx: Integer;
begin
  if FTrackpadMagnifyOwnerId = '' then
    Result := -1
  else
    Result := FindRetainedById(FTrackpadMagnifyOwnerId);
end;

function TLuniRuntime.TouchMagnifyOwnerActive: Boolean;
begin
  Result := (FTouchMagnifyOwnerId <> '') or (FTrackpadMagnifyOwnerId <> '');
end;

function TLuniRuntime.HasPendingInput: Boolean;
begin
  Result := FNeedsCommit or (Length(FActionQueue) > 0) or FUrgentFramePending or
    FChainedInputWakePending or AutoscrollAttemptArmed(FAutoscroll);
end;

procedure TLuniRuntime.DispatchTouchPinchMagnify(Phase: TLuniGesturePhase; Delta: Single;
  MidX, MidY: Single);
var
  Idx: Integer;
begin
  if FPinchIdx < 0 then Exit;
  case Phase of
    gpBegan:
      begin
        FTouchMagnifyOwnerId := '';
        FTouchMagnifyDeclined := False;
        if not DispatchMagnifyChainAt(FTwoFingerInitialMidX, FTwoFingerInitialMidY, MidX, MidY,
          gpBegan, 0.0, False, FTouchMagnifyOwnerId) then
          FTouchMagnifyDeclined := True;
      end;
    gpMoved:
      begin
        if FTouchMagnifyDeclined then Exit;
        Idx := ResolveTouchMagnifyOwnerIdx;
        if Idx < 0 then
        begin
          FTouchMagnifyDeclined := True;
          Exit;
        end;
        if not Assigned(FNodes[Idx].OnMagnifyProc) then
        begin
          FTouchMagnifyDeclined := True;
          Exit;
        end;
        if not DispatchMagnify(Idx, gpMoved, Delta, MidX, MidY) then
          FTouchMagnifyDeclined := True;
      end;
    gpEnded:
      begin
        if FTouchMagnifyDeclined then
        begin
          FTouchMagnifyOwnerId := '';
          Exit;
        end;
        Idx := ResolveTouchMagnifyOwnerIdx;
        if (Idx >= 0) and Assigned(FNodes[Idx].OnMagnifyProc) then
          DispatchMagnify(Idx, gpEnded, 0.0, MidX, MidY);
        FTouchMagnifyOwnerId := '';
        FTouchMagnifyDeclined := False;
      end;
  end;
end;

function TLuniRuntime.DispatchTouchWheel(Idx: Integer; Phase: TLuniGesturePhase; Dx, Dy: Single;
  MidX, MidY: Single; UseInitialMidCoords: Boolean): Boolean;
var
  Ev: TLuniWheelEvent;
  Tx: TLuniTx;
  NX, NY, NW, NH: Single;
  WX, WY: Single;
begin
  Result := False;
  if (Idx < 0) or (Idx > High(FNodes)) then Exit;
  if not Assigned(FNodes[Idx].OnWheelProc) then Exit;
  if not NodeLocalRect(Idx, NX, NY, NW, NH) then Exit;
  if UseInitialMidCoords then
  begin
    WX := FTwoFingerInitialMidX;
    WY := FTwoFingerInitialMidY;
  end
  else
  begin
    WX := MidX;
    WY := MidY;
  end;
  Ev.Phase := Phase;
  Ev.Dx := Dx;
  Ev.Dy := Dy;
  Ev.X := WX - NX;
  Ev.Y := WY - NY;
  Ev.Touch := True;
  Ev.Precise := True;
  Ev.Momentum := False;
  Ev.Notch := False;
  TxReset(Tx, WX, WY, pbPrimary);
  Result := FNodes[Idx].OnWheelProc(FState, Ev, Tx);
  ApplyTx(Tx);
end;

function TLuniRuntime.DispatchRotate(Idx: Integer; Phase: TLuniGesturePhase;
  Degrees: Single; MidX, MidY: Single; UseInitialMidCoords: Boolean): Boolean;
var
  Ev: TLuniRotateEvent;
  Tx: TLuniTx;
  NX, NY, NW, NH: Single;
  WX, WY: Single;
begin
  Result := False;
  if (Idx < 0) or (Idx > High(FNodes)) then Exit;
  if not Assigned(FNodes[Idx].OnRotateProc) then Exit;
  if not NodeLocalRect(Idx, NX, NY, NW, NH) then Exit;
  if UseInitialMidCoords then
  begin
    WX := FTwoFingerInitialMidX;
    WY := FTwoFingerInitialMidY;
  end
  else
  begin
    WX := MidX;
    WY := MidY;
  end;
  Ev.Phase := Phase;
  Ev.Degrees := Degrees;
  Ev.X := WX - NX;
  Ev.Y := WY - NY;
  TxReset(Tx, WX, WY, pbPrimary);
  Result := FNodes[Idx].OnRotateProc(FState, Ev, Tx);
  ApplyTx(Tx);
end;

function TLuniRuntime.DispatchUnphasedRotateAt(X, Y, Degrees: Single): Boolean;
var
  Idx: Integer;
begin
  if FTrackpadRotateDeclined then
    Exit(False);
  Idx := RotateTargetAt(X, Y);
  if Idx < 0 then
    Exit(False);
  Result := DispatchRotate(Idx, gpMoved, Degrees, X, Y, False);
end;

procedure TLuniRuntime.MagnifyEvent(Delta, X, Y: Single; Phase: TLuniGesturePhase; Wheel: Boolean);
var
  Idx: Integer;
  DummyOwner: string;
begin
  if Wheel then
  begin
    if MagnifyTargetAt(X, Y) < 0 then Exit;
    DispatchMagnifyChainAt(X, Y, X, Y, gpMoved, Delta, True, DummyOwner);
    Exit;
  end;
  case Phase of
    gpBegan:
      begin
        FTrackpadMagnifyOwnerId := '';
        FTrackpadMagnifyDeclined := False;
        if not DispatchMagnifyChainAt(X, Y, X, Y, gpBegan, Delta, False,
          FTrackpadMagnifyOwnerId) then
          FTrackpadMagnifyDeclined := True;
      end;
    gpMoved:
      begin
        if FTrackpadMagnifyDeclined then Exit;
        if FTrackpadMagnifyOwnerId <> '' then
        begin
          Idx := ResolveTrackpadMagnifyOwnerIdx;
          if Idx < 0 then
          begin
            FTrackpadMagnifyDeclined := True;
            Exit;
          end;
          if not Assigned(FNodes[Idx].OnMagnifyProc) then
          begin
            FTrackpadMagnifyDeclined := True;
            Exit;
          end;
          if not DispatchMagnify(Idx, gpMoved, Delta, X, Y, False) then
            FTrackpadMagnifyDeclined := True;
        end
        else
          DispatchMagnifyChainAt(X, Y, X, Y, gpMoved, Delta, False, DummyOwner);
      end;
    gpEnded:
      begin
        if not FTrackpadMagnifyDeclined then
        begin
          if FTrackpadMagnifyOwnerId <> '' then
          begin
            Idx := ResolveTrackpadMagnifyOwnerIdx;
            if (Idx >= 0) and Assigned(FNodes[Idx].OnMagnifyProc) then
              DispatchMagnify(Idx, gpEnded, Delta, X, Y, False);
          end
          else
            DispatchMagnifyChainAt(X, Y, X, Y, gpEnded, Delta, False, DummyOwner);
        end;
        FTrackpadMagnifyOwnerId := '';
        FTrackpadMagnifyDeclined := False;
      end;
  end;
end;

function TLuniRuntime.PinchWheel(X, Y, Dy: Single): Boolean;
const
  LUNI_PINCH_WHEEL = 200.0;
var
  Delta: Single;
  DummyOwner: string;
begin
  Result := False;
  if Abs(Dy) < 1e-9 then Exit;
  if MagnifyTargetAt(X, Y) < 0 then Exit;
  Delta := Dy / LUNI_PINCH_WHEEL;
  Result := DispatchMagnifyChainAt(X, Y, X, Y, gpMoved, Delta, True, DummyOwner);
end;

procedure TLuniRuntime.RotateEvent(X, Y, Degrees: Single; Phase: TLuniGesturePhase);
var
  Idx: Integer;
  Accepted: Boolean;
begin
  case Phase of
    gpBegan:
      begin
        FTrackpadRotateOwnerIdx := -1;
        FTrackpadRotateDeclined := False;
        Idx := RotateTargetAt(X, Y);
        if Idx < 0 then
        begin
          FTrackpadRotateDeclined := True;
          Exit;
        end;
        Accepted := DispatchRotate(Idx, gpBegan, Degrees, X, Y, False);
        if Accepted then
          FTrackpadRotateOwnerIdx := Idx
        else
          FTrackpadRotateDeclined := True;
      end;
    gpMoved:
      begin
        if FTrackpadRotateDeclined then
          Exit;
        if FTrackpadRotateOwnerIdx >= 0 then
          DispatchRotate(FTrackpadRotateOwnerIdx, gpMoved, Degrees, X, Y, False)
        else
          DispatchUnphasedRotateAt(X, Y, Degrees);
      end;
    gpEnded:
      begin
        if not FTrackpadRotateDeclined then
        begin
          if FTrackpadRotateOwnerIdx >= 0 then
            DispatchRotate(FTrackpadRotateOwnerIdx, gpEnded, Degrees, X, Y, False)
          else
            DispatchUnphasedRotateAt(X, Y, Degrees);
        end;
        FTrackpadRotateOwnerIdx := -1;
        FTrackpadRotateDeclined := False;
      end;
  end;
end;

procedure TLuniRuntime.TryBeginSecondFinger(ContactId: QWord; X, Y: Single);
var
  MidX, MidY, Span: Single;
  MagnifyIdx, WheelIdx, RotateIdx, E: Integer;
begin
  if FTouchMode = ttmPinch then Exit;
  if not RuntimeTouchPinchEligible(FTouchMode) then Exit;
  MidX := TouchMidpointX(FPointerX, FPointerY, X, Y);
  MidY := TouchMidpointY(FPointerX, FPointerY, X, Y);
  MagnifyIdx := MagnifyTargetAt(MidX, MidY);
  WheelIdx := WheelTargetAt(MidX, MidY);
  RotateIdx := RotateTargetAt(MidX, MidY);
  if not SecondDownStartsPinch(RuntimeTouchModeToFingerMode(FTouchMode), FTouchContactId,
    ContactId, WheelIdx >= 0, MagnifyIdx >= 0, RotateIdx >= 0) then
    Exit;
  if FTouchMode <> ttmPostPinch then
    ApplyTouchEffectsMask(StepTouchSecondDownEffects(False), MidX, MidY, True);
  FTouch2Active := True;
  FTouch2ContactId := ContactId;
  FTouch2X := X;
  FTouch2Y := Y;
  FPinchIdx := MagnifyIdx;
  FWheelIdx := WheelIdx;
  FRotateIdx := RotateIdx;
  FTwoFingerInitialMidX := MidX;
  FTwoFingerInitialMidY := MidY;
  FTouchMode := ttmPinch;
  Span := TouchSpan(FPointerX, FPointerY, X, Y);
  if MagnifyIdx >= 0 then
    PinchChannelArm(FPinchChannel, Span)
  else
    PinchChannelDisable(FPinchChannel);
  if WheelIdx >= 0 then
    PanChannelArm(FPanChannel, MidX, MidY)
  else
    PanChannelDisable(FPanChannel);
  if RotateIdx >= 0 then
    RotateChannelArm(FRotateChannel, Span, FPointerX, FPointerY, X, Y)
  else
    RotateChannelDisable(FRotateChannel);
  FTouchWheelClaimed := False;
  FTouchMagnifyOwnerId := '';
  FTouchMagnifyDeclined := False;
  FEdgeDragIdx := -1;
  for E := 0 to 3 do
    FEdgeCandidates[E] := -1;
  FNeedsCommit := True;
end;

procedure TLuniRuntime.SyncTwoFingerGesture(var G: TTwoFingerGestureState);
begin
  G.FirstId := FTouchContactId;
  G.SecondId := FTouch2ContactId;
  G.FirstX := FPointerX;
  G.FirstY := FPointerY;
  G.SecondX := FTouch2X;
  G.SecondY := FTouch2Y;
  G.InitialMidX := FTwoFingerInitialMidX;
  G.InitialMidY := FTwoFingerInitialMidY;
  G.Pan := FPanChannel;
  G.Pinch := FPinchChannel;
  G.Rotate := FRotateChannel;
end;

procedure TLuniRuntime.ApplyTwoFingerGesture(const G: TTwoFingerGestureState);
begin
  FPointerX := G.FirstX;
  FPointerY := G.FirstY;
  FTouch2X := G.SecondX;
  FTouch2Y := G.SecondY;
  FPanChannel := G.Pan;
  FPinchChannel := G.Pinch;
  FRotateChannel := G.Rotate;
end;

procedure TLuniRuntime.UpdatePinchGestureAfterMove(ContactId: QWord; X, Y: Single);
var
  G: TTwoFingerGestureState;
  MidX, MidY, MagnifyDelta, PanDx, PanDy, RotateDeg: Single;
  EmitMask: Integer;
begin
  if not FTouch2Active then Exit;
  if (FPinchIdx < 0) and (FWheelIdx < 0) and (FRotateIdx < 0) then Exit;
  SyncTwoFingerGesture(G);
  if not StepTouchTwoFingerMoveStep(G, ContactId, X, Y, EmitMask, MagnifyDelta, PanDx, PanDy,
    RotateDeg) then
    Exit;
  ApplyTwoFingerGesture(G);
  MidX := TouchMidpointX(G.FirstX, G.FirstY, G.SecondX, G.SecondY);
  MidY := TouchMidpointY(G.FirstX, G.FirstY, G.SecondX, G.SecondY);
  if FWheelIdx >= 0 then
  begin
    if (EmitMask and GESTURE_EMIT_WHEEL_BEGAN) <> 0 then
    begin
      FTouchWheelClaimed := DispatchTouchWheel(FWheelIdx, gpBegan, 0.0, 0.0, MidX, MidY, True);
      if not FTouchWheelClaimed then
        PanChannelDisable(FPanChannel);
    end;
    if ((EmitMask and GESTURE_EMIT_WHEEL_MOVED) <> 0) and FTouchWheelClaimed then
      DispatchTouchWheel(FWheelIdx, gpMoved, PanDx, PanDy, MidX, MidY, False);
  end;
  if FPinchIdx >= 0 then
  begin
    if (EmitMask and GESTURE_EMIT_MAGNIFY_BEGAN) <> 0 then
      DispatchTouchPinchMagnify(gpBegan, 0.0, MidX, MidY);
    if (EmitMask and GESTURE_EMIT_MAGNIFY_MOVED) <> 0 then
      DispatchTouchPinchMagnify(gpMoved, MagnifyDelta, MidX, MidY);
  end;
  if FRotateIdx >= 0 then
  begin
    if (EmitMask and GESTURE_EMIT_ROTATE_BEGAN) <> 0 then
      DispatchRotate(FRotateIdx, gpBegan, 0.0, MidX, MidY, True);
    if (EmitMask and GESTURE_EMIT_ROTATE_MOVED) <> 0 then
      DispatchRotate(FRotateIdx, gpMoved, RotateDeg, MidX, MidY, False);
  end;
end;

procedure TLuniRuntime.EndPinchFinger(ContactId: QWord; X, Y: Single; Cancelled: Boolean);
var
  MidX, MidY: Single;
  RemainingId: QWord;
  RemX, RemY, LiftX, LiftY: Single;
begin
  if not FTouch2Active then Exit;
  if (ContactId <> FTouchContactId) and (ContactId <> FTouch2ContactId) then Exit;
  if ContactId = FTouchContactId then
  begin
    RemainingId := FTouch2ContactId;
    RemX := FTouch2X;
    RemY := FTouch2Y;
    LiftX := X;
    LiftY := Y;
  end
  else
  begin
    RemainingId := FTouchContactId;
    RemX := FPointerX;
    RemY := FPointerY;
    LiftX := X;
    LiftY := Y;
    FTouch2X := X;
    FTouch2Y := Y;
  end;
  TwoFingerLiftMidpoint(RemX, RemY, LiftX, LiftY, Cancelled,
    TouchMidpointX(FPointerX, FPointerY, FTouch2X, FTouch2Y),
    TouchMidpointY(FPointerX, FPointerY, FTouch2X, FTouch2Y), MidX, MidY);
  if (FPinchIdx >= 0) and (FPinchChannel.Mode = pchActive) then
    DispatchTouchPinchMagnify(gpEnded, 0.0, MidX, MidY);
  if (FWheelIdx >= 0) and FTouchWheelClaimed and (FPanChannel.Mode = pchActive) then
    DispatchTouchWheel(FWheelIdx, gpEnded, 0.0, 0.0, MidX, MidY, False);
  FTouchWheelClaimed := False;
  if (FRotateIdx >= 0) and (FRotateChannel.Mode = pchActive) then
    DispatchRotate(FRotateIdx, gpEnded, 0.0, MidX, MidY, False);
  FTouch2Active := False;
  FTouch2ContactId := 0;
  FPinchIdx := -1;
  FWheelIdx := -1;
  FRotateIdx := -1;
  FTouchMagnifyOwnerId := '';
  FTouchMagnifyDeclined := False;
  PinchChannelDisable(FPinchChannel);
  PanChannelDisable(FPanChannel);
  RotateChannelDisable(FRotateChannel);
  FTouchContactId := RemainingId;
  FPointerX := RemX;
  FPointerY := RemY;
  FTouchMode := ttmPostPinch;
  FPressing := False;
  FDragActive := False;
  FPressedIdx := -1;
  FCaptureIdx := -1;
  FTouchDragsAtOnce := False;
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
    if (Parent >= 0) and FNodes[Parent].ScrollX then
      X := X - CurrentScrollX(FNodes[Parent].StableId);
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
  if Tx.HasFocusKey and (Tx.FocusStableId <> FFocusedId) then
  begin
    NotifyFocusChange(Tx.FocusStableId);
    FFocusedId := Tx.FocusStableId;
    ClearPressFocusRestore;
    FNeedsCommit := True;
    SyncImeAreaForFocus;
  end;
  if Tx.HasCopyText then
    ClipboardWriteText(Tx.CopyText);
  if Tx.HasWindowTitle then
  begin
    FPendingWindowTitle := Tx.WindowTitle;
    FHasPendingWindowTitle := True;
  end;
  if Tx.UrgentFrame then
    FUrgentFramePending := True;
  if Tx.HasTrackpadScrollMultiplier then
    SetTrackpadScrollMultiplier(Tx.TrackpadScrollMultiplier);
  if TxSnaps(Tx) then
    FForceInstantCommit := True;
  if not Tx.LiveOnly then
    FNeedsCommit := True;
end;

function TLuniRuntime.NodeTakesButton(Idx: Integer; Button: TLuniPointerButton): Boolean;
begin
  if (Idx < 0) or (Idx > High(FNodes)) then Exit(False);
  if Button = pbPrimary then Exit(True);
  Result := (FNodes[Idx].PointerButtonMask and LuniPointerButtonBit(Button)) <> 0;
end;

function TLuniRuntime.NodePressHit(Idx: Integer; Button: TLuniPointerButton): Boolean;
begin
  if not NodeTakesButton(Idx, Button) then Exit(False);
  Result := NodeHasPressHandler(Idx) or
    Assigned(FNodes[Idx].OnDragProc) or Assigned(FNodes[Idx].OnDragMethod);
end;

function TLuniRuntime.NodeClaimsExtraButton(Idx: Integer; Button: TLuniPointerButton): Boolean;
begin
  if (Idx < 0) or (Idx > High(FNodes)) then Exit(False);
  case Button of
    pbMiddle:
      Result := Assigned(FNodes[Idx].OnMiddlePressProc) or NodePressHit(Idx, Button);
    pbBack, pbForward:
      Result := NodePressHit(Idx, Button);
  else
    Result := False;
  end;
end;

function TLuniRuntime.HitTestContain(Idx: Integer; X, Y, OffX, OffY,
  ClipX0, ClipY0, ClipX1, ClipY1: Single): Integer;
var
  Vel, NX, NY, NW, NH, CX0, CY0, CX1, CY1, ChildOffY: Single;
  ChildIdx, Hit, ModalIdx: Integer;
begin
  Result := -1;
  if FNodes[Idx].Inert then Exit;
  NX := OffX + TrackSampleScalar(FNodes[Idx].TrackX, FClock, Vel);
  NY := OffY + TrackSampleScalar(FNodes[Idx].TrackY, FClock, Vel);
  NW := TrackSampleScalar(FNodes[Idx].TrackW, FClock, Vel);
  NH := TrackSampleScalar(FNodes[Idx].TrackH, FClock, Vel);
  if (X < ClipX0) or (X > ClipX1) or (Y < ClipY0) or (Y > ClipY1) then Exit;
  GrowthRowChildClipRect(FNodes[Idx].ClipContent, FNodes[Idx].UseRowGrow, FNodes[Idx].RowGrow,
    NX, NY, NW, NH, ClipX0, ClipY0, ClipX1, ClipY1, CX0, CY0, CX1, CY1);
  ChildOffY := NY;
  if FNodes[Idx].ScrollY then
    ChildOffY := NY - CurrentScrollY(FNodes[Idx].StableId);
  if FNodes[Idx].ScrollX then
    NX := NX - CurrentScrollX(FNodes[Idx].StableId);
  ChildIdx := FNodes[Idx].FirstChild;
  while ChildIdx >= 0 do
  begin
    Hit := HitTestContain(ChildIdx, X, Y, NX, ChildOffY, CX0, CY0, CX1, CY1);
    if Hit >= 0 then Result := Hit;
    ChildIdx := FNodes[ChildIdx].NextSibling;
  end;
  if Result >= 0 then Exit;
  if (X >= NX) and (X <= NX + NW) and (Y >= NY) and (Y <= NY + NH) then
  begin
    ModalIdx := TopModalNodeIdx;
    if (ModalIdx < 0) or IsNodeInSubtree(Idx, ModalIdx) then
      Result := Idx;
  end;
end;

function TLuniRuntime.DispatchOnButtonChain(ContainIdx: Integer; X, Y: Single;
  Button: TLuniPointerButton): Boolean;
var
  Cur: Integer;
  Tx: TLuniTx;
  ModalIdx: Integer;
begin
  Result := False;
  if (Button = pbPrimary) or (Button = pbSecondary) then Exit;
  Cur := ContainIdx;
  ModalIdx := TopModalNodeIdx;
  while Cur >= 0 do
  begin
    if (ModalIdx >= 0) and not IsNodeInSubtree(Cur, ModalIdx) then Break;
    if Assigned(FNodes[Cur].OnButtonProc) then
    begin
      TxReset(Tx, X, Y, Button);
      if FNodes[Cur].OnButtonProc(FState, Button, Tx) then
      begin
        ApplyTx(Tx);
        Exit(True);
      end;
      ApplyTx(Tx);
    end;
    Cur := FNodes[Cur].ParentIdx;
  end;
end;

procedure TLuniRuntime.DispatchPress(Idx: Integer; PressX, PressY: Single;
  Button: TLuniPointerButton);
var
  Tx: TLuniTx;
begin
  if (Idx < 0) or (Idx > High(FNodes)) then Exit;
  if not NodeTakesButton(Idx, Button) then Exit;
  TxReset(Tx, PressX, PressY, Button);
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

procedure TLuniRuntime.FlushPendingDragMove;
begin
  if not FPendingDragMove then Exit;
  if not FPressing or (FPressButton <> pbPrimary) or (FCaptureIdx < 0) then
  begin
    FPendingDragMove := False;
    Exit;
  end;
  if not Assigned(FNodes[FCaptureIdx].OnDragProc) and
     not Assigned(FNodes[FCaptureIdx].OnDragMethod) then
  begin
    FPendingDragMove := False;
    Exit;
  end;
  FPendingDragMove := False;
  FDragActive := True;
  DispatchDrag(FCaptureIdx, dpMove, FPointerX, FPointerY);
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
  Drag.HasEdge := False;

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

procedure TLuniRuntime.EnqueueSecondaryPress(const NodeStableId: string; PressX, PressY: Single);
var
  N: Integer;
begin
  if NodeStableId = '' then Exit;
  N := Length(FActionQueue);
  SetLength(FActionQueue, N + 1);
  FActionQueue[N].Kind := iakDeliverSecondary;
  FActionQueue[N].NodeStableId := NodeStableId;
  FActionQueue[N].PressX := PressX;
  FActionQueue[N].PressY := PressY;
end;

procedure TLuniRuntime.DispatchSecondaryPress(Idx: Integer; PressX, PressY: Single);
var
  NX, NY, NW, NH: Single;
  Ev: TLuniPointerEvent;
  Tx: TLuniTx;
begin
  if (Idx < 0) or not Assigned(FNodes[Idx].OnSecondaryPressProc) then Exit;
  if not NodeLocalRect(Idx, NX, NY, NW, NH) then Exit;
  Ev.X := PressX - NX;
  Ev.Y := PressY - NY;
  Ev.W := NW;
  Ev.H := NH;
  Ev.WindowX := PressX;
  Ev.WindowY := PressY;
  Ev.Pressing := False;
  TxReset(Tx, PressX, PressY, pbSecondary);
  FNodes[Idx].OnSecondaryPressProc(FState, Ev, Tx);
  ApplyTx(Tx);
end;

procedure TLuniRuntime.ArmTouchHold(ATime: Double);
var
  EvFin: Boolean;
begin
  CancelTouchHold;
  if FTouchDragsAtOnce then Exit;
  if (FCaptureIdx < 0) or not Assigned(FNodes[FCaptureIdx].OnSecondaryPressProc) then Exit;
  if NodeTouchDragsAtOnce(FCaptureIdx) then Exit;
  FTouchHoldIdx := FCaptureIdx;
  EvFin := ATime >= 0.0;
  FTouchEventTime := ATime;
  HoldStepStart(FTouchHoldState, FTouchHoldSeq, FClock, ATime, FTouchHoldPolicy,
    TouchLongPress, EvFin, FTouchHoldDue);
end;

procedure TLuniRuntime.SetTouchHoldPolicy(Policy: Integer);
begin
  if (Policy >= thpDirectTimer) and (Policy <= thpHostContextMenu) then
    FTouchHoldPolicy := Policy;
end;

function TLuniRuntime.TouchHoldPolicy: Integer;
begin
  Result := FTouchHoldPolicy;
end;

procedure TLuniRuntime.SetTouchLongPress(Seconds: Double);
begin
  FTouchLongPress := SanitizeLongPress(Seconds);
end;

function TLuniRuntime.TouchLongPress: Double;
begin
  if FTouchLongPress < 0.0 then
    Result := LUNI_LONG_PRESS
  else
    Result := FTouchLongPress;
end;

procedure TLuniRuntime.CancelTouchHold;
begin
  HoldStepCancel(FTouchHoldState);
  FTouchHoldIdx := -1;
end;

procedure TLuniRuntime.FireTouchHoldSecondary;
var
  FingerMode, Eff: Integer;
begin
  if (FTouchHoldIdx < 0) or (FTouchHoldIdx > High(FNodes)) then Exit;
  FingerMode := RuntimeTouchModeToFingerMode(FTouchMode);
  StepTouchOnHoldFired(FingerMode, ModeHoldEligible(FingerMode),
    FTouchMode = ttmWindowDragPending, Eff);
  ApplyTouchEffectsMask(Eff, FPressX, FPressY, False);
  FTouchHoldFired := True;
  FTouchMode := ttmMenu;
  DrainActionQueue;
end;

procedure TLuniRuntime.TryConfirmTouchHold;
begin
  if FTouchHoldState <> lhsConfirming then Exit;
  if not FTouching then Exit;
  if HasInputWaiting then Exit;
  if not HoldStepConfirm(FTouchHoldState, FTouchHoldSeq, FTouchHoldSeq) then Exit;
  FireTouchHoldSecondary;
end;

function TLuniRuntime.ConfirmTouchHold(Attempt: Integer): Boolean;
begin
  Result := False;
  if FTouchHoldState <> lhsConfirming then Exit;
  if not HoldStepConfirm(FTouchHoldState, Attempt, FTouchHoldSeq) then Exit;
  FireTouchHoldSecondary;
  Result := True;
end;

procedure TLuniRuntime.NotifyHostTouchHold;
begin
  if HoldStepHost(FTouchHoldState) then
    FireTouchHoldSecondary;
end;

function TLuniRuntime.TouchHoldAttempt: Integer;
begin
  Result := FTouchHoldSeq;
end;

procedure TLuniRuntime.ProcessTouchHold;
begin
  if FTouchDragsAtOnce then Exit;
  if FTouchHoldState <> lhsArmed then Exit;
  HoldStepTick(FTouchHoldState, FTouchHoldDue, FClock, FTouchHoldPolicy, FTouchHoldSeq);
  if FTouchHoldState = lhsFired then
    FireTouchHoldSecondary;
end;

function TLuniRuntime.TouchHoldDeadline: Double;
begin
  if FTouchHoldState = lhsArmed then
    Result := FTouchHoldDue
  else
    Result := -1.0;
end;

function TLuniRuntime.TouchHoldConfirming: Boolean;
begin
  Result := FTouchHoldState = lhsConfirming;
end;

function TLuniRuntime.TouchInMenu: Boolean;
begin
  Result := FTouchMode = ttmMenu;
end;

function TLuniRuntime.TakeTitlebarAction(out Action: TLuniTitlebarAction): Boolean;
begin
  Result := FPendingTitlebarAction <> ltaNone;
  if Result then
  begin
    Action := FPendingTitlebarAction;
    FPendingTitlebarAction := ltaNone;
  end
  else
    Action := ltaNone;
end;

procedure TLuniRuntime.EnqueuePress(const NodeStableId: string; PressX, PressY: Single;
  Button: TLuniPointerButton);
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
  FActionQueue[N].PressButton := Button;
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

procedure TLuniRuntime.EnqueueKeyDown(const Ev: TLuniKeyEvent);
var
  N: Integer;
begin
  N := Length(FActionQueue);
  SetLength(FActionQueue, N + 1);
  FActionQueue[N].Kind := iakKeyDown;
  FActionQueue[N].KeyEv := Ev;
end;

procedure TLuniRuntime.EnqueueKeyUp(const Ev: TLuniKeyEvent);
var
  N: Integer;
begin
  N := Length(FActionQueue);
  SetLength(FActionQueue, N + 1);
  FActionQueue[N].Kind := iakKeyUp;
  FActionQueue[N].KeyEv := Ev;
end;

procedure TLuniRuntime.EnqueueImePreedit(const Text: string);
var
  N: Integer;
begin
  N := Length(FActionQueue);
  SetLength(FActionQueue, N + 1);
  FActionQueue[N].Kind := iakImePreedit;
  FActionQueue[N].ImeText := Text;
end;

procedure TLuniRuntime.EnqueueImeCommit(const Text: string);
var
  N: Integer;
begin
  N := Length(FActionQueue);
  SetLength(FActionQueue, N + 1);
  FActionQueue[N].Kind := iakImeCommit;
  FActionQueue[N].ImeText := Text;
end;

function TLuniRuntime.ResolveImeTextEdit: PLuniTextEdit;
var
  Idx: Integer;
begin
  Result := FImeEdit;
  if (FFocusedId <> '') and (Result = nil) then
  begin
    Idx := FindRetainedById(FFocusedId);
    if Idx >= 0 then
      Result := FNodes[Idx].ImeTextEdit;
  end;
end;

procedure TLuniRuntime.DeliverImeAction(Kind: TLuniInputActionKind; const Text: string);
var
  Edit: PLuniTextEdit;
begin
  Edit := ResolveImeTextEdit;
  if Edit = nil then Exit;
  case Kind of
    iakImePreedit:
      Edit^.SetPreedit(Text);
    iakImeCommit:
      begin
        Edit^.SetPreedit('');
        if Text <> '' then
          Edit^.InsertText(Text);
      end;
  else
    ;
  end;
  FNeedsCommit := True;
end;

procedure TLuniRuntime.DrainActionQueue;
var
  Q: array of TLuniInputAction;
  I, Idx: Integer;
begin
  if Length(FActionQueue) = 0 then Exit;
  Q := Copy(FActionQueue);
  SetLength(FActionQueue, 0);
  for I := 0 to High(Q) do
  begin
    { A pending view commit (state swap, routed key) must land before the next
      queued action, so a press cannot fire against a control that is gone (#13920). }
    if FNeedsCommit then
    begin
      MeasureAndApply;
      DropStaleFocus;
    end;
    case Q[I].Kind of
      iakWindowKey:
        InvokeWindowKeyWithChain(Q[I].KeyEv);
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
          if PressTargetDeliverable(Q[I].NodeStableId) then
          begin
            Idx := FindRetainedById(Q[I].NodeStableId);
            if Idx >= 0 then
              DispatchPress(Idx, Q[I].PressX, Q[I].PressY, Q[I].PressButton);
          end;
        end;
      iakDeliverSecondary:
        begin
          if PressTargetDeliverable(Q[I].NodeStableId) then
          begin
            Idx := FindRetainedById(Q[I].NodeStableId);
            if Idx >= 0 then
              DispatchSecondaryPress(Idx, Q[I].PressX, Q[I].PressY);
          end;
        end;
      iakKeyDown:
        DeliverKeyDownWithChain(Q[I].KeyEv);
      iakKeyUp:
        DeliverKeyUp(Q[I].KeyEv);
      iakImePreedit:
        DeliverImeAction(iakImePreedit, Q[I].ImeText);
      iakImeCommit:
        DeliverImeAction(iakImeCommit, Q[I].ImeText);
    end;
  end;
end;

function TLuniRuntime.HasInputWaiting: Boolean;
begin
  Result := Length(FActionQueue) > 0;
end;

function TLuniRuntime.InputContinuationPending: Boolean;
begin
  Result := FChainedInputWakePending;
end;

function TLuniRuntime.StepImmediateInput: Boolean;
begin
  Result := HasInputWaiting;
  if Result and (PointerDispatchIsImmediate(FPointerDispatch) or
     KeyboardDispatchIsImmediate(FKeyboardDispatch)) then
  begin
    DrainActionQueue;
    TryConfirmTouchHold;
  end;
end;

procedure TLuniRuntime.SetPointerDispatch(Mode: TLuniPointerDispatch);
begin
  FPointerDispatch := Mode;
end;

procedure TLuniRuntime.SetKeyboardDispatch(Mode: TLuniKeyboardDispatch);
begin
  FKeyboardDispatch := Mode;
end;

procedure TLuniRuntime.SetWindowOnKey(Handler: TLuniWindowKeyProc);
begin
  FOnWindowKey := Handler;
end;

procedure TLuniRuntime.SetImeTextEdit(AEdit: PLuniTextEdit);
begin
  FImeEdit := AEdit;
end;

procedure TLuniRuntime.ImePreedit(const Text: string);
begin
  EnqueueImePreedit(Text);
end;

procedure TLuniRuntime.ImeCommit(const Text: string);
begin
  EnqueueImeCommit(Text);
end;

procedure TLuniRuntime.ClearPressFocusRestore;
begin
  FFocusRestoreId := '';
  FPressFocusPending := False;
end;

procedure TLuniRuntime.RememberPressFocus(const PreviousFocusId: string);
begin
  FFocusRestoreId := PreviousFocusId;
  FPressFocusPending := True;
end;

function TLuniRuntime.NodeCanKeepFocus(Idx: Integer): Boolean;
var
  ModalIdx: Integer;
begin
  Result := False;
  if (Idx < 0) or (Idx > High(FNodes)) then Exit;
  if not FNodes[Idx].Focusable then Exit;
  if FNodes[Idx].OpacityVal <= 0.0 then Exit;
  ModalIdx := TopModalNodeIdx;
  if (ModalIdx >= 0) and (not IsNodeInSubtree(Idx, ModalIdx)) then Exit;
  Result := True;
end;

function TLuniRuntime.PressTargetDeliverable(const NodeStableId: string): Boolean;
var
  Idx, ModalIdx: Integer;
begin
  Result := False;
  if NodeStableId = '' then Exit;
  Idx := FindRetainedById(NodeStableId);
  if Idx < 0 then Exit;
  if FNodes[Idx].Disabled or FNodes[Idx].Inert then Exit;
  if FNodes[Idx].OpacityVal <= 0.0 then Exit;
  ModalIdx := TopModalNodeIdx;
  if (ModalIdx >= 0) and (not IsNodeInSubtree(Idx, ModalIdx)) then Exit;
  Result := True;
end;

function TLuniRuntime.FallbackFocusId: string;
var
  I, ModalIdx, RestoreIdx: Integer;
begin
  Result := '';
  if FPressFocusPending and (FFocusRestoreId <> '') then
  begin
    RestoreIdx := FindRetainedById(FFocusRestoreId);
    if NodeCanKeepFocus(RestoreIdx) then
      Exit(FFocusRestoreId);
  end;
  ModalIdx := TopModalNodeIdx;
  if ModalIdx < 0 then Exit;
  if NodeCanKeepFocus(ModalIdx) then
    Exit(FNodes[ModalIdx].StableId);
  for I := 0 to High(FNodes) do
    if IsNodeInSubtree(I, ModalIdx) and NodeCanKeepFocus(I) then
      Exit(FNodes[I].StableId);
end;

procedure TLuniRuntime.DropStaleFocus;
var
  Idx: Integer;
  NewFocusId: string;
begin
  if FFocusedId = '' then
  begin
    if FPressFocusPending then
      ClearPressFocusRestore;
    Exit;
  end;
  Idx := FindRetainedById(FFocusedId);
  if NodeCanKeepFocus(Idx) then
    Exit;
  NewFocusId := FallbackFocusId;
  if NewFocusId <> FFocusedId then
  begin
    NotifyFocusChange(NewFocusId);
    FFocusedId := NewFocusId;
    FNeedsCommit := True;
    SyncImeAreaForFocus;
  end;
  ClearPressFocusRestore;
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
  ClipX0, ClipY0, ClipX1, ClipY1: Single; Mode: Integer;
  PressButton: TLuniPointerButton): Integer;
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

  GrowthRowChildClipRect(FNodes[Idx].ClipContent, FNodes[Idx].UseRowGrow, FNodes[Idx].RowGrow,
    NX, NY, NW, NH, ClipX0, ClipY0, ClipX1, ClipY1, CX0, CY0, CX1, CY1);

  ChildOffY := NY;
  if FNodes[Idx].ScrollY then
    ChildOffY := NY - CurrentScrollY(FNodes[Idx].StableId);
  if FNodes[Idx].ScrollX then
    NX := NX - CurrentScrollX(FNodes[Idx].StableId);

  ChildIdx := FNodes[Idx].FirstChild;
  while ChildIdx >= 0 do
  begin
    Hit := HitTestInteractive(ChildIdx, X, Y, NX, ChildOffY, CX0, CY0, CX1, CY1, Mode, PressButton);
    if Hit >= 0 then Result := Hit;
    ChildIdx := FNodes[ChildIdx].NextSibling;
  end;
  if Result >= 0 then Exit;

  if (X >= NX) and (X <= NX + NW) and (Y >= NY) and (Y <= NY + NH) then
  begin
    case Mode of
      HIT_PRESS:
        if PressButton = pbPrimary then
          Matches := NodeInteractive(Idx)
        else
          Matches := NodePressHit(Idx, PressButton);
      HIT_HOVER:
        Matches := NodeInteractive(Idx) or FNodes[Idx].HasHoverFill or
                   FNodes[Idx].HasHoverBorder or Assigned(FNodes[Idx].OnHoverChangeProc) or
                   FNodes[Idx].HasCursor or (FNodes[Idx].TooltipText <> '');
      HIT_SCROLL:
        Matches := FNodes[Idx].ScrollY or FNodes[Idx].ScrollX;
      HIT_MOVE:
        Matches := Assigned(FNodes[Idx].OnPointerMoveProc);
      HIT_SECONDARY:
        Matches := Assigned(FNodes[Idx].OnSecondaryPressProc);
      HIT_MIDDLE:
        Matches := Assigned(FNodes[Idx].OnMiddlePressProc);
      HIT_CONTAIN:
        Matches := not FNodes[Idx].Inert;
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
  TitlebarPointerMove(X, Y);
  MiddleAutoscrollPointerMove(X, Y);
  if FDragActive and (FCaptureIdx >= 0) and
     (Assigned(FNodes[FCaptureIdx].OnDragProc) or Assigned(FNodes[FCaptureIdx].OnDragMethod)) then
  begin
    if not FPressing then
    begin
      DispatchDrag(FCaptureIdx, dpMove, X, Y);
      SyncAutoscrollCursor;
      Exit;
    end;
    FPendingDragMove := True;
    SyncAutoscrollCursor;
    Exit;
  end;
  if FPressing and (FPressButton = pbPrimary) and (FCaptureIdx >= 0) and
     (Assigned(FNodes[FCaptureIdx].OnDragProc) or Assigned(FNodes[FCaptureIdx].OnDragMethod)) then
  begin
    FPendingDragMove := True;
    SyncAutoscrollCursor;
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
  if AutoscrollIsActive(FAutoscroll) then
    FActiveCursor := ResolveMiddleAutoscrollCursor
  else
    FActiveCursor := ResolveCursorAt(HitIdx);
  if HitIdx >= 0 then NewHover := FNodes[HitIdx].StableId else NewHover := '';
  if NewHover <> FHoveredId then
    EnqueueHoverChange(NewHover);
end;

procedure TLuniRuntime.PointerDown(X, Y: Single; Button: TLuniPointerButton); overload;
begin
  PointerDown(X, Y, Button, True);
end;

procedure TLuniRuntime.PointerDown(X, Y: Single; Button: TLuniPointerButton; QueueEdges: Boolean);
var
  HitIdx, Mode: Integer;
  NewFocusId, HitId: string;
  WithinDist: Boolean;
  StartsGesture: Boolean;
begin
  if Length(FNodes) = 0 then
  begin
    FPressedIdx := -1;
    FCaptureIdx := -1;
    Exit;
  end;
  StartsGesture := (not FPressing) and (FCaptureIdx < 0);
  if MiddleAutoscrollConsumePress(Button) then
  begin
    FPointerX := X;
    FPointerY := Y;
    FPressX := X;
    FPressY := Y;
    FPressButton := Button;
    FPressing := True;
    { Press ends autoscroll; passive OnAnyPress still hears a new gesture (#13796). }
    if QueueEdges and StartsGesture then
      EnqueueAnyPress(Button, X, Y);
    Exit;
  end;
  FPointerX := X;
  FPointerY := Y;
  FPressX := X;
  FPressY := Y;
  FPressButton := Button;
  FDragData := 0.0;
  FDragActive := False;
  FPendingDragMove := False;
  FPressing := True;

  if QueueEdges then
    EnqueueAnyPress(Button, X, Y);

  case Button of
    pbSecondary: Mode := HIT_SECONDARY;
    pbMiddle: Mode := HIT_MIDDLE;
  else
    Mode := HIT_PRESS;
  end;
  HitIdx := HitTestInteractive(0, X, Y, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH, Mode, Button);
  FPressedIdx := HitIdx;
  if (Button in [pbMiddle, pbBack, pbForward]) and
     ((HitIdx < 0) or not NodeClaimsExtraButton(HitIdx, Button)) then
  begin
    FCaptureIdx := -1;
    HitIdx := HitTestContain(0, X, Y, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH);
    if (not DispatchOnButtonChain(HitIdx, X, Y, Button)) and (Button = pbMiddle) then
      MiddleAutoscrollTryStart(X, Y);
    Exit;
  end;
  FCaptureIdx := HitIdx;
  if FNodes[0].HasPressFill or ((HitIdx >= 0) and (FNodes[HitIdx].HasPressFill or FNodes[HitIdx].HasPressBorder)) then
    FNeedsCommit := True;

  if Button <> pbPrimary then Exit;

  if QueueEdges and (HitIdx >= 0) and NodeBareWindowDrag(HitIdx) then
  begin
    TitlebarPressBareRegion(FClock, X, Y, TitlebarDeferMouseDrag);
    if FFocusedId <> '' then
    begin
      NotifyFocusChange('');
      FFocusedId := '';
      ClearPressFocusRestore;
      FNeedsCommit := True;
    end;
    Exit;
  end;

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
    RememberPressFocus(FFocusedId);
    NotifyFocusChange(NewFocusId);
    FFocusedId := NewFocusId;
    FNeedsCommit := True;
  end;

  if HitIdx >= 0 then
  begin
    if Assigned(FNodes[HitIdx].OnDragProc) or Assigned(FNodes[HitIdx].OnDragMethod) then
      DispatchDrag(HitIdx, dpDown, X, Y)
    else if QueueEdges and FNodes[HitIdx].PressOnDown and NodeHasPressHandler(HitIdx) then
    begin
      EnqueuePress(FNodes[HitIdx].StableId, FPressX, FPressY, Button);
    end;
  end;
end;

procedure TLuniRuntime.PointerUp(X, Y: Single; Button: TLuniPointerButton); overload;
begin
  PointerUp(X, Y, Button, True);
end;

procedure TLuniRuntime.PointerUp(X, Y: Single; Button: TLuniPointerButton; DrainImmediate: Boolean);
var
  HitIdx: Integer;
  NX, NY, NW, NH: Single;
  Ev: TLuniPointerEvent;
  Tx: TLuniTx;
  AutoscrollTook: Boolean;
begin
  if Length(FNodes) = 0 then Exit;
  FPointerX := X;
  FPointerY := Y;
  if not FPressing then
  begin
    if FDragActive and (Button = pbPrimary) and (FCaptureIdx >= 0) and
       (Assigned(FNodes[FCaptureIdx].OnDragProc) or Assigned(FNodes[FCaptureIdx].OnDragMethod)) then
    begin
      FlushPendingDragMove;
      DispatchDrag(FCaptureIdx, dpUp, X, Y);
      FDragActive := False;
      FPendingDragMove := False;
      FCaptureIdx := -1;
    end;
    Exit;
  end;
  if Button = pbPrimary then
    TitlebarReleasePrimary;
  AutoscrollTook := MiddleAutoscrollConsumeRelease(Button);
  if AutoscrollTook and (Button = pbMiddle) then
    MiddleAutoscrollPointerMove(X, Y);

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
  else if (Button = pbBack) or (Button = pbForward) then
  begin
    HitIdx := HitTestInteractive(0, X, Y, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH,
      HIT_PRESS, Button);
    if (FCaptureIdx >= 0) and (HitIdx = FCaptureIdx) and NodePressHit(FCaptureIdx, Button) and
       (not FNodes[FCaptureIdx].PressOnDown) and NodeHasPressHandler(FCaptureIdx) then
      EnqueuePress(FNodes[FCaptureIdx].StableId, FPressX, FPressY, Button);
  end
  else if FDragActive or FPendingDragMove or
     ((FCaptureIdx >= 0) and
      (Assigned(FNodes[FCaptureIdx].OnDragProc) or Assigned(FNodes[FCaptureIdx].OnDragMethod))) then
  begin
    FlushPendingDragMove;
    DispatchDrag(FCaptureIdx, dpUp, X, Y);
  end
  else
  begin
    HitIdx := HitTestInteractive(0, X, Y, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH, HIT_PRESS);
    if (FCaptureIdx >= 0) and (HitIdx = FCaptureIdx) then
    begin
      if (not FNodes[FCaptureIdx].PressOnDown) and NodeHasPressHandler(FCaptureIdx) and
         NodeTakesButton(FCaptureIdx, Button) then
      begin
        EnqueuePress(FNodes[FCaptureIdx].StableId, FPressX, FPressY, Button);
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
  FPendingDragMove := False;
  FPressedIdx := -1;
  FCaptureIdx := -1;
  FNeedsCommit := True;
  if DrainImmediate and PointerDispatchIsImmediate(FPointerDispatch) then
    DrainActionQueue;
end;

function TLuniRuntime.MiddleAutoscrollActive: Boolean;
begin
  Result := AutoscrollIsActive(FAutoscroll);
end;

function TLuniRuntime.MiddleAutoscrollStepArmed: Boolean;
begin
  Result := AutoscrollAttemptArmed(FAutoscroll);
end;

function TLuniRuntime.ScrollAxisCanAutoscroll(X, Y: Single; Horizontal: Boolean): string;
var
  SIdx: Integer;
begin
  Result := ScrollViewportAxisAt(X, Y, Horizontal);
  if Result = '' then Exit;
  SIdx := FindScrollIndex(Result, False);
  if SIdx < 0 then
  begin
    Result := '';
    Exit;
  end;
  if Horizontal then
  begin
    if FScrolls[SIdx].MaxX <= 0.0 then Result := '';
  end
  else if FScrolls[SIdx].MaxY <= 0.0 then
    Result := '';
end;

procedure TLuniRuntime.MiddleAutoscrollTryStart(X, Y: Single);
var
  Ev: TAutoscrollEvent;
  R: TAutoscrollStepResult;
begin
  if not LUNI_AUTOSCROLL_ENABLED then Exit;
  if AutoscrollIsActive(FAutoscroll) then Exit;
  FAutoscrollHorzId := ScrollAxisCanAutoscroll(X, Y, True);
  FAutoscrollVertId := ScrollAxisCanAutoscroll(X, Y, False);
  if (FAutoscrollHorzId = '') and (FAutoscrollVertId = '') then Exit;
  FillChar(Ev, SizeOf(Ev), 0);
  Ev.Kind := aseDown;
  Ev.Now := FClock;
  Ev.OriginX := X;
  Ev.OriginY := Y;
  if FAutoscrollHorzId <> '' then Ev.Views.HNode := 1 else Ev.Views.HNode := 0;
  if FAutoscrollVertId <> '' then Ev.Views.VNode := 1 else Ev.Views.VNode := 0;
  R := AutoscrollStep(FAutoscrollSeq, FAutoscroll, Ev);
  if not R.Took then
  begin
    FAutoscrollHorzId := '';
    FAutoscrollVertId := '';
  end
  else
    SyncAutoscrollCursor;
end;

procedure TLuniRuntime.MiddleAutoscrollPointerMove(X, Y: Single);
var
  Ev: TAutoscrollEvent;
  R: TAutoscrollStepResult;
begin
  if not AutoscrollIsActive(FAutoscroll) then Exit;
  Ev.Kind := aseMoved;
  Ev.AtX := X;
  Ev.AtY := Y;
  Ev.Now := FClock;
  R := AutoscrollStep(FAutoscrollSeq, FAutoscroll, Ev);
  if ((R.EffectMask and aefWake) <> 0) and AutoscrollAttemptArmed(FAutoscroll) then
    FChainedInputWakePending := True;
  SyncAutoscrollCursor;
end;

function TLuniRuntime.ResolveMiddleAutoscrollCursor: TLuniCursor;
var
  Views: TAutoscrollViewports;
  Vx, Vy: Single;
  Kind: Integer;
begin
  Result := lcDefault;
  if not AutoscrollIsActive(FAutoscroll) then Exit;
  Views.HNode := 0;
  Views.VNode := 0;
  if FAutoscrollHorzId <> '' then Views.HNode := 1;
  if FAutoscrollVertId <> '' then Views.VNode := 1;
  AutoscrollVelocity(Views, FAutoscroll.OriginX, FAutoscroll.OriginY,
    FAutoscroll.AtX, FAutoscroll.AtY, Vx, Vy);
  Kind := AutoscrollPanCursorKind(Views.HNode <> 0, Views.VNode <> 0, Vx, Vy);
  case Kind of
    apckNorth: Result := lcPanNorth;
    apckSouth: Result := lcPanSouth;
    apckEast: Result := lcPanEast;
    apckWest: Result := lcPanWest;
    apckNorthEast: Result := lcPanNorthEast;
    apckNorthWest: Result := lcPanNorthWest;
    apckSouthEast: Result := lcPanSouthEast;
    apckSouthWest: Result := lcPanSouthWest;
    apckMiddleHorizontal: Result := lcPanMiddleHorizontal;
    apckMiddleVertical: Result := lcPanMiddleVertical;
  else
    Result := lcPanMiddle;
  end;
end;

procedure TLuniRuntime.SyncAutoscrollCursor;
begin
  if AutoscrollIsActive(FAutoscroll) then
    FActiveCursor := ResolveMiddleAutoscrollCursor;
end;

function TLuniRuntime.MiddleAutoscrollConsumePress(Button: TLuniPointerButton): Boolean;
var
  Ev: TAutoscrollEvent;
  R: TAutoscrollStepResult;
begin
  if not AutoscrollIsActive(FAutoscroll) then Exit(False);
  Ev.Kind := asePress;
  Ev.Button := Ord(Button);
  R := AutoscrollStep(FAutoscrollSeq, FAutoscroll, Ev);
  Result := R.Took;
  if Result then
  begin
    FAutoscrollHorzId := '';
    FAutoscrollVertId := '';
    SyncAutoscrollCursor;
  end;
end;

function TLuniRuntime.MiddleAutoscrollConsumeRelease(Button: TLuniPointerButton): Boolean;
var
  Ev: TAutoscrollEvent;
  R: TAutoscrollStepResult;
begin
  if not AutoscrollIsActive(FAutoscroll) and (FAutoscroll.Tag <> astSwallowing) then Exit(False);
  Ev.Kind := aseRelease;
  Ev.Button := Ord(Button);
  R := AutoscrollStep(FAutoscrollSeq, FAutoscroll, Ev);
  Result := R.Took;
  if not AutoscrollIsActive(FAutoscroll) then
  begin
    FAutoscrollHorzId := '';
    FAutoscrollVertId := '';
  end;
  SyncAutoscrollCursor;
end;

function TLuniRuntime.MiddleAutoscrollConsumeKey: Boolean;
var
  Ev: TAutoscrollEvent;
  R: TAutoscrollStepResult;
begin
  if not AutoscrollIsActive(FAutoscroll) then Exit(False);
  Ev.Kind := aseKey;
  R := AutoscrollStep(FAutoscrollSeq, FAutoscroll, Ev);
  Result := R.Took;
  if Result then
  begin
    FAutoscrollHorzId := '';
    FAutoscrollVertId := '';
  end;
end;

procedure TLuniRuntime.MiddleAutoscrollCancel;
var
  Ev: TAutoscrollEvent;
begin
  if not AutoscrollIsActive(FAutoscroll) then Exit;
  Ev.Kind := aseCancel;
  AutoscrollStep(FAutoscrollSeq, FAutoscroll, Ev);
  FAutoscrollHorzId := '';
  FAutoscrollVertId := '';
end;

function TLuniRuntime.MiddleAutoscrollApplyScroll(ByX, ByY: Double): Boolean;
var
  Idx, SIdx: Integer;
  NewTarget: Single;
begin
  Result := False;
  if (FAutoscrollHorzId <> '') and (Abs(ByX) > 1e-9) then
  begin
    Idx := FindRetainedById(FAutoscrollHorzId);
    if Idx >= 0 then
    begin
      SIdx := FindScrollIndex(FAutoscrollHorzId, True);
      NewTarget := FScrolls[SIdx].TargetX + ByX;
      if NewTarget < 0.0 then NewTarget := 0.0
      else if NewTarget > FScrolls[SIdx].MaxX then NewTarget := FScrolls[SIdx].MaxX;
      if Abs(NewTarget - FScrolls[SIdx].TargetX) > 1e-6 then
      begin
        FScrolls[SIdx].TargetX := NewTarget;
        TrackSetScalar(FScrolls[SIdx].TrackX, NewTarget);
        Result := True;
      end;
    end;
  end;
  if (FAutoscrollVertId <> '') and (Abs(ByY) > 1e-9) then
  begin
    Idx := FindRetainedById(FAutoscrollVertId);
    if Idx >= 0 then
    begin
      SIdx := FindScrollIndex(FAutoscrollVertId, True);
      NewTarget := FScrolls[SIdx].TargetY + ByY;
      if NewTarget < 0.0 then NewTarget := 0.0
      else if NewTarget > FScrolls[SIdx].MaxY then NewTarget := FScrolls[SIdx].MaxY;
      if Abs(NewTarget - FScrolls[SIdx].TargetY) > 1e-6 then
      begin
        FScrolls[SIdx].TargetY := NewTarget;
        TrackSetScalar(FScrolls[SIdx].TrackY, NewTarget);
        Result := True;
      end;
    end;
  end;
end;

function TLuniRuntime.MiddleAutoscrollHasRoom: Boolean;
var
  SIdx: Integer;
  Vx, Vy: Single;
  Views: TAutoscrollViewports;
begin
  Result := False;
  if not AutoscrollIsActive(FAutoscroll) then Exit;
  Views.HNode := 0;
  Views.VNode := 0;
  if FAutoscrollHorzId <> '' then Views.HNode := 1;
  if FAutoscrollVertId <> '' then Views.VNode := 1;
  if not AutoscrollVelocity(Views, FAutoscroll.OriginX, FAutoscroll.OriginY,
     FAutoscroll.AtX, FAutoscroll.AtY, Vx, Vy) then Exit;
  if (FAutoscrollHorzId <> '') and (Vx <> 0.0) then
  begin
    SIdx := FindScrollIndex(FAutoscrollHorzId, False);
    if SIdx >= 0 then
      if (Vx < 0.0) and (FScrolls[SIdx].TargetX > 0.0) then Exit(True)
      else if (Vx > 0.0) and (FScrolls[SIdx].TargetX < FScrolls[SIdx].MaxX) then Exit(True);
  end;
  if (FAutoscrollVertId <> '') and (Vy <> 0.0) then
  begin
    SIdx := FindScrollIndex(FAutoscrollVertId, False);
    if SIdx >= 0 then
      if (Vy < 0.0) and (FScrolls[SIdx].TargetY > 0.0) then Exit(True)
      else if (Vy > 0.0) and (FScrolls[SIdx].TargetY < FScrolls[SIdx].MaxY) then Exit(True);
  end;
end;

function TLuniRuntime.MiddleAutoscrollScrollIdsValid: Boolean;
var
  Idx: Integer;
begin
  Result := False;
  if FAutoscrollHorzId <> '' then
  begin
    Idx := FindRetainedById(FAutoscrollHorzId);
    if (Idx < 0) or not FNodes[Idx].ScrollX then Exit;
    Result := True;
  end;
  if FAutoscrollVertId <> '' then
  begin
    Idx := FindRetainedById(FAutoscrollVertId);
    if (Idx < 0) or not FNodes[Idx].ScrollY then Exit;
    Result := True;
  end;
end;

procedure TLuniRuntime.MiddleAutoscrollValidateViewports;
begin
  if not AutoscrollIsActive(FAutoscroll) then Exit;
  if not MiddleAutoscrollScrollIdsValid then
    MiddleAutoscrollCancel;
end;

procedure TLuniRuntime.MiddleAutoscrollFrameStep;
var
  Ev: TAutoscrollEvent;
  R: TAutoscrollStepResult;
begin
  if not AutoscrollAttemptArmed(FAutoscroll) then Exit;
  if not MiddleAutoscrollScrollIdsValid then
  begin
    MiddleAutoscrollCancel;
    Exit;
  end;
  Ev.Kind := aseDue;
  Ev.Attempt := FAutoscroll.Attempt;
  Ev.Now := FClock;
  R := AutoscrollStep(FAutoscrollSeq, FAutoscroll, Ev);
  if (R.EffectMask and aefScroll) <> 0 then
  begin
    if not MiddleAutoscrollApplyScroll(R.ScrollByX, R.ScrollByY) then
    begin
      Ev.Kind := aseStuck;
      AutoscrollStep(FAutoscrollSeq, FAutoscroll, Ev);
    end
    else
      FNeedsCommit := True;
  end;
  if ((R.EffectMask and aefWake) <> 0) and AutoscrollAttemptArmed(FAutoscroll) then
    FChainedInputWakePending := True;
end;

procedure TLuniRuntime.MiddleAutoscrollAfterLayout;
var
  Ev: TAutoscrollEvent;
  R: TAutoscrollStepResult;
begin
  if not AutoscrollIsActive(FAutoscroll) then Exit;
  if FAutoscroll.Attempt >= 0 then Exit;
  if not MiddleAutoscrollHasRoom then Exit;
  Ev.Kind := aseRoom;
  Ev.Now := FClock;
  R := AutoscrollStep(FAutoscrollSeq, FAutoscroll, Ev);
  if ((R.EffectMask and aefWake) <> 0) and AutoscrollAttemptArmed(FAutoscroll) then
    FChainedInputWakePending := True;
end;

function TLuniRuntime.ScrollViewportAxisAt(X, Y: Single; Horizontal: Boolean): string;
var
  Idx: Integer;
begin
  Result := '';
  if Length(FNodes) = 0 then Exit;
  Idx := HitTestInteractive(0, X, Y, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH, HIT_SCROLL);
  if Idx < 0 then
    Idx := HitTestInteractive(0, X, Y, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH, HIT_PRESS);
  while Idx >= 0 do
  begin
    if Horizontal then
    begin
      if FNodes[Idx].ScrollX then
        Exit(FNodes[Idx].StableId);
    end
    else if FNodes[Idx].ScrollY then
      Exit(FNodes[Idx].StableId);
    Idx := FNodes[Idx].ParentIdx;
  end;
end;

function TLuniRuntime.ScrollViewportAt(X, Y: Single): string;
begin
  Result := ScrollViewportAxisAt(X, Y, False);
end;

procedure TLuniRuntime.BuildEdgeCandidates(StartX, StartY: Single);
var
  Idx, Slot, E: Integer;
  LX, LY, NW, NH: Single;
begin
  for E := 0 to 3 do
    FEdgeCandidates[E] := -1;
  if Length(FNodes) = 0 then Exit;
  Idx := HitTestInteractive(0, StartX, StartY, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH, HIT_PRESS);
  while Idx >= 0 do
  begin
    if NodeLocalRect(Idx, LX, LY, NW, NH) and
       (StartX >= LX) and (StartX <= LX + NW) and (StartY >= LY) and (StartY <= LY + NH) then
    begin
      for Slot := 0 to 3 do
        if FNodes[Idx].EdgeDragActive[Slot] then
        begin
          E := Slot;
          if (FEdgeCandidates[E] < 0) and
             InEdgeZone(TLuniSwipeEdge(E), FNodes[Idx].EdgeDragBand[E],
               FViewportW, FViewportH, 0.0, 0.0, 0.0, 0.0, StartX, StartY) then
            FEdgeCandidates[E] := Idx;
        end;
    end;
    Idx := FNodes[Idx].ParentIdx;
  end;
end;

procedure TLuniRuntime.DispatchEdgeDrag(const Phase: TLuniDragPhase; X, Y: Single;
  Cancelled, Escaped: Boolean);
var
  Idx, Slot: Integer;
  Drag: TLuniDrag;
  Tx: TLuniTx;
  NX, NY, NW, NH: Single;
begin
  Idx := FEdgeDragIdx;
  if (Idx < 0) or (Idx > High(FNodes)) then Exit;
  Slot := SwipeEdgeIndex(FActiveEdgeDrag);
  if not FNodes[Idx].EdgeDragActive[Slot] then Exit;
  if not Assigned(FNodes[Idx].EdgeDragProc[Slot]) then Exit;
  if not NodeLocalRect(Idx, NX, NY, NW, NH) then Exit;

  Drag.Phase := Phase;
  Drag.X := X - NX;
  Drag.Y := Y - NY;
  Drag.W := NW;
  Drag.H := NH;
  Drag.StartX := FTouchStartX - NX;
  Drag.StartY := FTouchStartY - NY;
  Drag.Dx := X - FTouchStartX;
  Drag.Dy := Y - FTouchStartY;
  Drag.Data := FDragData;
  Drag.Clicks := FClickCount;
  Drag.Cancelled := Cancelled;
  Drag.Escaped := Escaped;
  Drag.HasEdge := True;
  Drag.Edge := FActiveEdgeDrag;

  TxReset(Tx, FTouchStartX, FTouchStartY, pbPrimary);
  FNodes[Idx].EdgeDragProc[Slot](FState, Drag, Tx);
  FDragData := Drag.Data;
  ApplyTx(Tx);
end;

procedure TLuniRuntime.TryBeginTouchEdge(X, Y: Single);
var
  DX, DY: Single;
  Edge: TLuniSwipeEdge;
  E, Idx: Integer;
begin
  if FTouchMode <> ttmPending then Exit;
  DX := X - FTouchStartX;
  DY := Y - FTouchStartY;
  if not TouchCrossesSlop(FTouchStartX, FTouchStartY, X, Y) then Exit;
  if not EdgeSlopClaimNode(FEdgeCandidates[0], FEdgeCandidates[1], FEdgeCandidates[2],
    FEdgeCandidates[3], DX, DY, Idx) then Exit;
  if not MovesAwayEdge(DX, DY, Edge) then Exit;
  E := SwipeEdgeIndex(Edge);
  if FNodes[Idx].EdgeDragActive[E] = False then Exit;

  CancelTouchHold;
  if FDragActive or ((FCaptureIdx >= 0) and
     (Assigned(FNodes[FCaptureIdx].OnDragProc) or Assigned(FNodes[FCaptureIdx].OnDragMethod))) then
  begin
    DispatchDrag(FCaptureIdx, dpUp, X, Y, True, False);
    FDragActive := False;
    FPendingDragMove := False;
  end;
  FEdgeDragIdx := Idx;
  FActiveEdgeDrag := Edge;
  FTouchMode := ttmEdge;
  FPressing := False;
  FPressedIdx := -1;
  FCaptureIdx := Idx;
  FDragData := 0.0;
  DispatchEdgeDrag(dpDown, FTouchStartX, FTouchStartY, False, False);
  FDragActive := True;
  FNeedsCommit := True;
end;

procedure TLuniRuntime.TryBeginTouchPan(X, Y: Single; ATime: Double);
var
  DX, DY: Single;
  SIdx: Integer;
  HasVertScroll, HasHorzScroll, HorizontalBias: Boolean;
  ModeTag: Integer;
  SelectionDrag: Boolean;
begin
  SelectionDrag := False;
  if FTouchMode <> ttmPending then Exit;
  if FTouchDragsAtOnce then Exit;
  if FDragActive then Exit;
  DX := X - FTouchStartX;
  DY := Y - FTouchStartY;
  if not TouchCrossesSlop(FTouchStartX, FTouchStartY, X, Y) then Exit;
  HasVertScroll := ScrollViewportAxisAt(FTouchStartX, FTouchStartY, False) <> '';
  HasHorzScroll := ScrollViewportAxisAt(FTouchStartX, FTouchStartY, True) <> '';
  HorizontalBias := TouchPanHorizontalBias(DX, DY);
  if not HorizontalBias and not TouchPanVerticalBias(DX, DY) then Exit;
  PendingSlopPickMode(HorizontalBias, HasHorzScroll, HasVertScroll, False, ModeTag, SelectionDrag);
  if ModeTag <> tmPan then Exit;
  if HorizontalBias then
  begin
    FTouchScrollId := ScrollViewportAxisAt(FTouchStartX, FTouchStartY, True);
    FTouchPanHorizontal := True;
  end
  else
  begin
    FTouchScrollId := ScrollViewportAxisAt(FTouchStartX, FTouchStartY, False);
    FTouchPanHorizontal := False;
  end;
  if FTouchScrollId = '' then Exit;
  if (FCaptureIdx >= 0) and
     (Assigned(FNodes[FCaptureIdx].OnDragProc) or Assigned(FNodes[FCaptureIdx].OnDragMethod)) then
    Exit;
  CancelTouchHold;
  FTouchMode := ttmPan;
  FPressing := False;
  FPressedIdx := -1;
  FCaptureIdx := -1;
  FDragActive := False;
  VelocityTrackerInit(FTouchVel);
  SIdx := FindScrollIndex(FTouchScrollId, True);
  FTouchPanLastT := ATime;
  if FTouchPanHorizontal then
  begin
    FTouchPanLastX := FTouchStartX;
    VelocityTrackerAdd(FTouchVel, ATime, FScrolls[SIdx].TargetX);
  end
  else
  begin
    FTouchPanLastY := FTouchStartY;
    VelocityTrackerAdd(FTouchVel, ATime, FScrolls[SIdx].TargetY);
  end;
  FNeedsCommit := True;
end;

procedure TLuniRuntime.ApplyTouchPanScroll(X, Y: Single; ATime: Double);
var
  SIdx: Integer;
  Delta, NewTarget: Single;
begin
  if FTouchScrollId = '' then Exit;
  SIdx := FindScrollIndex(FTouchScrollId, True);
  if FTouchPanHorizontal then
  begin
    Delta := X - FTouchPanLastX;
    NewTarget := FScrolls[SIdx].TargetX - Delta;
    if NewTarget < 0.0 then NewTarget := 0.0
    else if NewTarget > FScrolls[SIdx].MaxX then NewTarget := FScrolls[SIdx].MaxX;
    FScrolls[SIdx].TargetX := NewTarget;
    TrackSetScalar(FScrolls[SIdx].TrackX, NewTarget);
    FTouchPanLastX := X;
  end
  else
  begin
    Delta := Y - FTouchPanLastY;
    NewTarget := FScrolls[SIdx].TargetY - Delta;
    if NewTarget < 0.0 then NewTarget := 0.0
    else if NewTarget > FScrolls[SIdx].MaxY then NewTarget := FScrolls[SIdx].MaxY;
    FScrolls[SIdx].TargetY := NewTarget;
    TrackSetScalar(FScrolls[SIdx].TrackY, NewTarget);
    FTouchPanLastY := Y;
  end;
  if ATime >= 0.0 then
  begin
    FTouchPanLastT := ATime;
    VelocityTrackerAdd(FTouchVel, ATime, NewTarget);
  end;
  FNeedsCommit := True;
end;

procedure TLuniRuntime.EndTouchPanScroll(ATime: Double; Cancelled: Boolean);
var
  SIdx: Integer;
  V, Dest: Single;
begin
  if FTouchMode <> ttmPan then Exit;
  if FTouchScrollId = '' then Exit;
  SIdx := FindScrollIndex(FTouchScrollId, True);
  if not Cancelled then
  begin
    V := VelocityTrackerVelocity(FTouchVel);
    V := TouchFlingVelocityAtEnd(True, Cancelled, V, ATime, FTouchPanLastT);
    if Abs(V) > 1.0 then
    begin
      if FTouchPanHorizontal then
      begin
        Dest := GestureProject(FScrolls[SIdx].TargetX, V, DECEL_FAST);
        if Dest < 0.0 then Dest := 0.0
        else if Dest > FScrolls[SIdx].MaxX then Dest := FScrolls[SIdx].MaxX;
        FScrolls[SIdx].TargetX := Dest;
        TrackAnimateScalar(FScrolls[SIdx].TrackX, Dest, SpringSnappy, FClock, False);
      end
      else
      begin
        Dest := GestureProject(FScrolls[SIdx].TargetY, V, DECEL_FAST);
        if Dest < 0.0 then Dest := 0.0
        else if Dest > FScrolls[SIdx].MaxY then Dest := FScrolls[SIdx].MaxY;
        FScrolls[SIdx].TargetY := Dest;
        TrackAnimateScalar(FScrolls[SIdx].TrackY, Dest, SpringSnappy, FClock, False);
      end;
    end;
  end;
  FTouchMode := ttmPending;
end;

procedure TLuniRuntime.CancelPointer;
begin
  CancelTouchHold;
  CancelActiveTouchPress;
  FTouchMagnifyOwnerId := '';
  FTouchMagnifyDeclined := False;
  FTrackpadMagnifyOwnerId := '';
  FTrackpadMagnifyDeclined := False;
  FTrackpadRotateOwnerIdx := -1;
  FTrackpadRotateDeclined := False;
end;

procedure TLuniRuntime.CommitWindowDragTap;
begin
  if FFocusedId <> '' then
  begin
    NotifyFocusChange('');
    FFocusedId := '';
    ClearPressFocusRestore;
    FNeedsCommit := True;
  end;
end;

procedure TLuniRuntime.ReleaseTouchWithoutClick;
begin
  CancelActiveTouchPress;
  if FHoveredId <> '' then
    EnqueueHoverChange('');
end;

procedure TLuniRuntime.ResetActiveTouchContact;
begin
  FTouching := False;
  FTouchContactId := 0;
  FTouchMode := ttmNone;
  FEdgeDragIdx := -1;
  FTouchScrollId := '';
  FTouchDragsAtOnce := False;
  FTouchSlopClaimIdx := -1;
end;

function TLuniRuntime.ScrollViewportNodeIdxAt(X, Y: Single; Horizontal: Boolean): Integer;
var
  Sid: string;
begin
  Result := -1;
  if Horizontal then
    Sid := ScrollViewportAxisAt(X, Y, True)
  else
    Sid := ScrollViewportAxisAt(X, Y, False);
  if Sid = '' then Exit;
  Result := FindRetainedById(Sid);
end;

function TLuniRuntime.ResolveTouchDragClaim(PressedIdx: Integer; Horizontal: Boolean;
  SameAxisScrollIdx: Integer): Integer;
var
  I, N: Integer;
  ParentIdx: array of Integer;
  HasDrag, CH, CV, Dis: array of Boolean;
begin
  Result := -1;
  N := Length(FNodes);
  if N = 0 then Exit;
  SetLength(ParentIdx, N);
  SetLength(HasDrag, N);
  SetLength(CH, N);
  SetLength(CV, N);
  SetLength(Dis, N);
  for I := 0 to N - 1 do
  begin
    ParentIdx[I] := FNodes[I].ParentIdx;
    HasDrag[I] := Assigned(FNodes[I].OnDragProc) or Assigned(FNodes[I].OnDragMethod);
    CH[I] := FNodes[I].ClaimsDragHoriz;
    CV[I] := FNodes[I].ClaimsDragVert;
    Dis[I] := FNodes[I].Disabled;
  end;
  Result := TouchDragClaimResolve(PressedIdx, Horizontal, SameAxisScrollIdx, ParentIdx,
    HasDrag, CH, CV, Dis, N);
end;

procedure TLuniRuntime.ClaimPressDrag(ClaimIdx: Integer);
begin
  if (ClaimIdx < 0) or (ClaimIdx > High(FNodes)) then Exit;
  if not (Assigned(FNodes[ClaimIdx].OnDragProc) or Assigned(FNodes[ClaimIdx].OnDragMethod)) then
    Exit;
  CancelActiveTouchPress;
  FPressing := False;
  FPressedIdx := -1;
  FCaptureIdx := ClaimIdx;
  FDragData := 0.0;
  FDragActive := True;
  DispatchDrag(ClaimIdx, dpDown, FPressX, FPressY, False, False);
  FNeedsCommit := True;
end;

procedure TLuniRuntime.ApplyTouchEffectsMask(EffectMask: Integer; X, Y: Single;
  Cancelled: Boolean);
var
  Idx: Integer;
begin
  if EffectMask = 0 then Exit;
  if (EffectMask and STEP_EFFECT_CANCEL_HOLD) <> 0 then
    CancelTouchHold;
  if (EffectMask and STEP_EFFECT_START_WINDOW_DRAG) <> 0 then
    FPendingTitlebarAction := ltaDrag;
  if (EffectMask and STEP_EFFECT_CLEAR_TITLEBAR) <> 0 then
    TitlebarClearPress;
  if (EffectMask and STEP_EFFECT_END_SCROLL) <> 0 then
  begin
    if FTouchMode = ttmPan then
      EndTouchPanScroll(FClock, Cancelled)
    else
      FTouchScrollId := '';
  end;
  if (EffectMask and STEP_EFFECT_CLAIM_DRAG) <> 0 then
    ClaimPressDrag(FTouchSlopClaimIdx);
  if (EffectMask and STEP_EFFECT_CANCEL_DRAG) <> 0 then
  begin
    if FDragActive or ((FCaptureIdx >= 0) and
       (Assigned(FNodes[FCaptureIdx].OnDragProc) or Assigned(FNodes[FCaptureIdx].OnDragMethod))) then
    begin
      DispatchDrag(FCaptureIdx, dpUp, X, Y, True, False);
      FDragActive := False;
      FPendingDragMove := False;
    end;
  end;
  if (EffectMask and STEP_EFFECT_COMMIT_HOLD) <> 0 then
  begin
    Idx := FTouchHoldIdx;
    if (Idx >= 0) and (Idx <= High(FNodes)) then
      EnqueueSecondaryPress(FNodes[Idx].StableId, FPressX, FPressY);
  end;
  if (EffectMask and STEP_EFFECT_CANCEL_POINTER) <> 0 then
    CancelPointer;
  if (EffectMask and STEP_EFFECT_COMMIT_WINDOW_DRAG_TAP) <> 0 then
  begin
    CommitWindowDragTap;
    TitlebarReleasePrimary;
  end;
  if (EffectMask and STEP_EFFECT_RELEASE_WITHOUT_CLICK) <> 0 then
    ReleaseTouchWithoutClick;
  if (EffectMask and STEP_EFFECT_PAN_MOVE) <> 0 then
    ApplyTouchPanScroll(X, Y, FClock);
  if (EffectMask and STEP_EFFECT_EDGE_DRAG_MOVE) <> 0 then
    DispatchEdgeDrag(dpMove, X, Y, False, False);
  if (EffectMask and STEP_EFFECT_EDGE_DRAG_UP) <> 0 then
    DispatchEdgeDrag(dpUp, X, Y, Cancelled, False);
  if (EffectMask and STEP_EFFECT_POINTER_MOVE) <> 0 then
    PointerMove(X, Y);
  if (EffectMask and STEP_EFFECT_POINTER_UP) <> 0 then
    PointerUp(X, Y, pbPrimary, False);
  if (EffectMask and STEP_EFFECT_POINTER_LEAVE) <> 0 then
    EnqueueHoverChange('');
  if (EffectMask and STEP_EFFECT_COMMIT_TAP) <> 0 then
  begin
    EnqueueAnyPress(pbPrimary, FPressX, FPressY);
    PointerUp(X, Y, pbPrimary, False);
  end;
end;

function TLuniRuntime.TouchTapFocusAtPress: Boolean;
begin
  Result := False;
  if (FPressedIdx >= 0) and (FPressedIdx <= High(FNodes)) then
    Result := FNodes[FPressedIdx].Role = 'textinput';
end;

procedure TLuniRuntime.BeginTouchPanFromSlop(HorizontalBias, HasHorzScroll, HasVertScroll: Boolean;
  ATime: Double);
var
  SIdx: Integer;
  ModeTag: Integer;
  SelectionDrag: Boolean;
begin
  SelectionDrag := False;
  PendingSlopPickMode(HorizontalBias, HasHorzScroll, HasVertScroll, TouchTapFocusAtPress,
    ModeTag, SelectionDrag);
  if ModeTag <> tmPan then Exit;
  if HorizontalBias then
  begin
    FTouchScrollId := ScrollViewportAxisAt(FTouchStartX, FTouchStartY, True);
    FTouchPanHorizontal := True;
  end
  else
  begin
    FTouchScrollId := ScrollViewportAxisAt(FTouchStartX, FTouchStartY, False);
    FTouchPanHorizontal := False;
  end;
  if FTouchScrollId = '' then Exit;
  FTouchMode := ttmPan;
  FPressing := False;
  FPressedIdx := -1;
  FCaptureIdx := -1;
  FDragActive := False;
  VelocityTrackerInit(FTouchVel);
  SIdx := FindScrollIndex(FTouchScrollId, True);
  FTouchPanLastT := ATime;
  if FTouchPanHorizontal then
  begin
    FTouchPanLastX := FTouchStartX;
    VelocityTrackerAdd(FTouchVel, ATime, FScrolls[SIdx].TargetX);
  end
  else
  begin
    FTouchPanLastY := FTouchStartY;
    VelocityTrackerAdd(FTouchVel, ATime, FScrolls[SIdx].TargetY);
  end;
  FNeedsCommit := True;
end;

procedure TLuniRuntime.ActivateTouchEdgeFromSlop(X, Y: Single);
var
  DX, DY: Single;
  Edge: TLuniSwipeEdge;
  E, Idx: Integer;
begin
  DX := X - FTouchStartX;
  DY := Y - FTouchStartY;
  if not EdgeSlopClaimNode(FEdgeCandidates[0], FEdgeCandidates[1], FEdgeCandidates[2],
    FEdgeCandidates[3], DX, DY, Idx) then Exit;
  if not MovesAwayEdge(DX, DY, Edge) then Exit;
  E := SwipeEdgeIndex(Edge);
  if not FNodes[Idx].EdgeDragActive[E] then Exit;
  if FDragActive or ((FCaptureIdx >= 0) and
     (Assigned(FNodes[FCaptureIdx].OnDragProc) or Assigned(FNodes[FCaptureIdx].OnDragMethod))) then
  begin
    DispatchDrag(FCaptureIdx, dpUp, X, Y, True, False);
    FDragActive := False;
    FPendingDragMove := False;
  end;
  FEdgeDragIdx := Idx;
  FActiveEdgeDrag := Edge;
  FTouchMode := ttmEdge;
  FPressing := False;
  FPressedIdx := -1;
  FCaptureIdx := Idx;
  FDragData := 0.0;
  DispatchEdgeDrag(dpDown, FTouchStartX, FTouchStartY, False, False);
  FDragActive := True;
  FNeedsCommit := True;
end;

procedure TLuniRuntime.OrchestrateTouchSingleMove(X, Y: Single; ATime: Double);
var
  FingerMode, Eff: Integer;
  HasSlop, PressDrags, DragAxisMatches, HBias, HasAcross, HasVert, HasClaim, HasEdge,
    TapFocus: Boolean;
  DX, DY: Single;
  EdgeClaimIdx, DragClaimIdx: Integer;
begin
  if FTouchMode = ttmMenu then Exit;
  FingerMode := RuntimeTouchModeToFingerMode(FTouchMode);
  HasSlop := False;
  PressDrags := False;
  DragAxisMatches := True;
  HBias := False;
  HasAcross := False;
  HasVert := False;
  HasClaim := False;
  HasEdge := False;
  TapFocus := TouchTapFocusAtPress;
  if FingerMode = tmPending then
  begin
    DX := X - FTouchStartX;
    DY := Y - FTouchStartY;
    if TouchCrossesSlop(FTouchStartX, FTouchStartY, X, Y) then
    begin
      HasSlop := True;
      HBias := TouchPanHorizontalBias(DX, DY);
      HasVert := ScrollViewportAxisAt(FTouchStartX, FTouchStartY, False) <> '';
      HasAcross := ScrollViewportAxisAt(FTouchStartX, FTouchStartY, True) <> '';
      PressDrags := (FCaptureIdx >= 0) and
        (Assigned(FNodes[FCaptureIdx].OnDragProc) or Assigned(FNodes[FCaptureIdx].OnDragMethod)) and
        (not FTouchDragsAtOnce);
      HasEdge := EdgeSlopClaimNode(FEdgeCandidates[0], FEdgeCandidates[1],
        FEdgeCandidates[2], FEdgeCandidates[3], DX, DY, EdgeClaimIdx);
      DragClaimIdx := -1;
      if not PressDrags then
      begin
        if HBias then
          DragClaimIdx := ResolveTouchDragClaim(FCaptureIdx, True,
            ScrollViewportNodeIdxAt(FTouchStartX, FTouchStartY, True))
        else
          DragClaimIdx := ResolveTouchDragClaim(FCaptureIdx, False,
            ScrollViewportNodeIdxAt(FTouchStartX, FTouchStartY, False));
        HasClaim := DragClaimIdx >= 0;
        FTouchSlopClaimIdx := DragClaimIdx;
      end;
    end;
  end;
  if FTouchDragsAtOnce and (FingerMode = tmPending) and (not HasEdge) then
  begin
    if TouchCrossesSlop(FTouchStartX, FTouchStartY, X, Y) then
      CancelTouchHold;
    PointerMove(X, Y);
    FlushPendingDragMove;
    Exit;
  end;
  StepTouchSingleMoveStep(FingerMode, FTouchStartX, FTouchStartY, X, Y, HasSlop, PressDrags,
    DragAxisMatches, HBias, HasAcross, HasVert, HasClaim, TapFocus, HasEdge, Eff);
  if (Eff and STEP_EFFECT_BEGIN_PAN) <> 0 then
    BeginTouchPanFromSlop(HBias, HasAcross, HasVert, ATime);
  ApplyTouchEffectsMask(Eff and not (STEP_EFFECT_EDGE_DRAG_DOWN or STEP_EFFECT_EDGE_DRAG_MOVE),
    X, Y, False);
  if (Eff and STEP_EFFECT_EDGE_DRAG_DOWN) <> 0 then
    ActivateTouchEdgeFromSlop(X, Y);
  if (Eff and STEP_EFFECT_EDGE_DRAG_MOVE) <> 0 then
    DispatchEdgeDrag(dpMove, X, Y, False, False);
  if ((Eff and (STEP_EFFECT_PAN_MOVE or STEP_EFFECT_EDGE_DRAG_MOVE or
    STEP_EFFECT_POINTER_MOVE)) = 0) and
    ((FingerMode = tmWindowDragPending) or (FingerMode = tmWindowDragging)) then
    PointerMove(X, Y);
  FTouchMode := FingerModeToRuntimeTouchMode(FingerMode);
end;

procedure TLuniRuntime.OrchestrateTouchSingleEnd(X, Y: Single; ATime: Double;
  Cancelled: Boolean);
var
  FingerMode, Eff: Integer;
  RX, RY: Single;
begin
  FingerMode := RuntimeTouchModeToFingerMode(FTouchMode);
  if FTouchHoldFired then
    FingerMode := tmMenu;
  Eff := StepTouchSingleEndEffects(FingerMode, Cancelled, TouchTapFocusAtPress);
  TouchLiftReleasePoint(FingerMode = tmPan, FTouchStartX, FTouchStartY, X, Y, RX, RY);
  if (FingerMode = tmPending) and (not Cancelled) and (not FTouchHoldFired) and
     ((Eff and STEP_EFFECT_POINTER_UP) <> 0) and
     ((Eff and STEP_EFFECT_CANCEL_POINTER) = 0) and
     ((Eff and STEP_EFFECT_RELEASE_WITHOUT_CLICK) = 0) then
    EnqueueAnyPress(pbPrimary, FPressX, FPressY);
  ApplyTouchEffectsMask(Eff, RX, RY, Cancelled);
  FPressing := False;
  FDragActive := False;
  FPressedIdx := -1;
  FCaptureIdx := -1;
  FEdgeDragIdx := -1;
  FNeedsCommit := True;
  ResetActiveTouchContact;
end;

procedure TLuniRuntime.Touch(ContactId: QWord; Phase: TLuniTouchPhase; X, Y: Single; ATime: Double);
begin
  if ATime > FClock then
    FClock := ATime;
  case Phase of
    tpStarted:
      begin
        if FTouching then
        begin
          if FTouchContactId = ContactId then Exit;
          TryBeginSecondFinger(ContactId, X, Y);
          Exit;
        end;
        FTouching := True;
        FTouchContactId := ContactId;
        FTouchStartX := X;
        FTouchStartY := Y;
        FTouchHoldFired := False;
        FTouchScrollId := '';
        FTouchPanHorizontal := False;
        FTouchMode := ttmPending;
        FEdgeDragIdx := -1;
        FTouchDragsAtOnce := False;
        PointerDown(X, Y, pbPrimary, False);
        BuildEdgeCandidates(X, Y);
        if (FCaptureIdx >= 0) and NodeBareWindowDrag(FCaptureIdx) then
        begin
          TitlebarPressBareRegion(ATime, X, Y, False);
          if FPendingTitlebarAction = ltaDoubleClick then
            FTouchMode := ttmWindowDragging
          else if FPendingTitlebarAction = ltaDrag then
          begin
            FPendingTitlebarAction := ltaNone;
            FTouchMode := ttmWindowDragPending;
          end;
        end
        else if (FCaptureIdx >= 0) and NodeHasWindowDrag(FCaptureIdx) then
          FTouchMode := ttmWindowDragPending;
        if (FCaptureIdx >= 0) and NodeTouchDragsAtOnce(FCaptureIdx) then
          FTouchDragsAtOnce := True;
        if (not FTouchDragsAtOnce) and (FTouchMode <> ttmWindowDragPending) and
           (FTouchMode <> ttmWindowDragging) then
          ArmTouchHold(ATime)
        else if FTouchMode in [ttmWindowDragPending, ttmWindowDragging] then
          ArmTouchHold(ATime);
      end;
    tpMoved:
      begin
        if FTouchMode = ttmPostPinch then
        begin
          if PostPinchContactUpdate(FTouchContactId, ContactId, X, Y, FPointerX, FPointerY) then;
          Exit;
        end;
        if FTouchMode = ttmPinch then
        begin
          UpdatePinchGestureAfterMove(ContactId, X, Y);
          Exit;
        end;
        if not FTouching or (FTouchContactId <> ContactId) then Exit;
        OrchestrateTouchSingleMove(X, Y, ATime);
      end;
    tpEnded:
      begin
        if FTouchMode = ttmPinch then
        begin
          EndPinchFinger(ContactId, X, Y, False);
          Exit;
        end;
        if FTouchMode = ttmPostPinch then
        begin
          if FTouchContactId <> ContactId then Exit;
          FPressing := False;
          FDragActive := False;
          FPressedIdx := -1;
          FCaptureIdx := -1;
          ResetActiveTouchContact;
          Exit;
        end;
        if not FTouching or (FTouchContactId <> ContactId) then Exit;
        OrchestrateTouchSingleEnd(X, Y, ATime, False);
      end;
    tpCancelled:
      begin
        if FTouchMode = ttmPinch then
        begin
          EndPinchFinger(ContactId, X, Y, True);
          Exit;
        end;
        if not FTouching or (FTouchContactId <> ContactId) then Exit;
        OrchestrateTouchSingleEnd(X, Y, ATime, True);
      end;
  end;
end;

procedure TLuniRuntime.TouchWheel(X, Y, DeltaX, DeltaY: Single);
var
  Idx: Integer;
begin
  if Length(FNodes) = 0 then Exit;
  Idx := WheelTargetAt(X, Y);
  if Idx < 0 then Exit;
  DispatchTouchWheel(Idx, gpMoved, DeltaX, DeltaY, X, Y, False);
end;

function NormalizeTrackpadScrollMultiplier(Multiplier: Single): Single;
begin
  if (not IsNan(Multiplier)) and (not IsInfinite(Multiplier)) and (Multiplier > 0.0) then
    Result := Multiplier
  else
    Result := 1.0;
end;

function ScaleTrackpadDelta(V, Multiplier: Single): Single;
var
  S: Single;
begin
  S := V * Multiplier;
  if IsNan(S) or IsInfinite(S) then
    Result := V
  else if S = 0.0 then
    Result := 0.0
  else
    Result := S;
end;

procedure TLuniRuntime.ApplyScrollWheel(X, Y, DeltaY: Single);
var
  HitIdx, SIdx: Integer;
  NewTarget: Single;
  Tx: TLuniTx;
begin
  if Length(FNodes) = 0 then Exit;
  HitIdx := HitTestInteractive(0, X, Y, 0.0, 0.0, 0.0, 0.0, FViewportW, FViewportH, HIT_SCROLL);
  if HitIdx < 0 then Exit;
  SIdx := FindScrollIndex(FNodes[HitIdx].StableId, True);
  NewTarget := FScrolls[SIdx].TargetY - DeltaY;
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

function TLuniRuntime.TrackpadScrollMultiplier: Single;
begin
  Result := FTrackpadScrollMultiplier;
end;

procedure TLuniRuntime.SetTrackpadScrollMultiplier(Multiplier: Single);
begin
  FTrackpadScrollMultiplier := NormalizeTrackpadScrollMultiplier(Multiplier);
end;

procedure TLuniRuntime.PointerWheel(X, Y, DeltaX, DeltaY: Single);
begin
  if Abs(DeltaX) > 1e6 then ;
  { Discrete mouse-wheel notches stay on the 32 px line and ignore the trackpad multiplier. }
  ApplyScrollWheel(X, Y, DeltaY * 32.0);
end;

procedure TLuniRuntime.PointerWheelPrecise(X, Y, DeltaX, DeltaY: Single);
var
  M: Single;
begin
  M := FTrackpadScrollMultiplier;
  if M <> 1.0 then
  begin
    DeltaX := ScaleTrackpadDelta(DeltaX, M);
    DeltaY := ScaleTrackpadDelta(DeltaY, M);
  end;
  if Abs(DeltaX) > 1e6 then ;
  ApplyScrollWheel(X, Y, DeltaY);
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
  ClearPressFocusRestore;
  FNeedsCommit := True;
end;

procedure TLuniRuntime.AppendPendingKey(var Pending: TArrayOfLuniKeyEvent;
  const Ev: TLuniKeyEvent);
var
  N: Integer;
begin
  N := Length(Pending);
  SetLength(Pending, N + 1);
  Pending[N] := Ev;
end;

function TLuniRuntime.DeliverOneKeyDown(const Ev: TLuniKeyEvent; out Tx: TLuniTx): Boolean;
var
  Idx, I: Integer;
  ClipTxt: string;
begin
  Result := False;
  TxReset(Tx, FPointerX, FPointerY, pbPrimary);

  if Ev.Code = lkEscape then
  begin
    for I := High(FNodes) downto 0 do
      if Assigned(FNodes[I].OnEscapeProc) then
      begin
        FNodes[I].OnEscapeProc(FState, Tx);
        Exit(True);
      end;
  end;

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
      if FNodes[Idx].OnKeyTxProc(FState, Ev, Tx) then
        Exit(True);
    if Assigned(FNodes[Idx].OnKeyTxMethod) then
      if FNodes[Idx].OnKeyTxMethod(FState, Ev, Tx) then
        Exit(True);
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
          FNodes[I].OnPasteProc(FState, ClipTxt, Tx);
          Exit(True);
        end;
    end;
  end;
end;

function TLuniRuntime.DeliverKeyDownWithChain(const Ev: TLuniKeyEvent): Boolean;
var
  Pending: TArrayOfLuniKeyEvent;
  Cur: TLuniKeyEvent;
  Tx: TLuniTx;
  Rounds, I: Integer;
begin
  SetLength(Pending, 0);
  AppendPendingKey(Pending, Ev);
  Result := False;
  Rounds := 0;
  FChainedInputWakePending := False;
  while (Length(Pending) > 0) and (Rounds < LUNI_MAX_KEY_CHAIN_ROUNDS) do
  begin
    Cur := Pending[0];
    if Length(Pending) > 1 then
      Pending := Copy(Pending, 1, Length(Pending) - 1)
    else
      SetLength(Pending, 0);
    if DeliverOneKeyDown(Cur, Tx) then
      begin
        Result := True;
        ApplyTx(Tx);
      end;
    for I := 0 to Tx.ChainedKeyCount - 1 do
      AppendPendingKey(Pending, Tx.ChainedKeys[I]);
    Inc(Rounds);
  end;
  if Length(Pending) > 0 then
  begin
    for I := 0 to High(Pending) do
      EnqueueKeyDown(Pending[I]);
    FChainedInputWakePending := True;
  end;
end;

function TLuniRuntime.InvokeWindowKeyWithChain(const Ev: TLuniKeyEvent): Boolean;
var
  Pending: TArrayOfLuniKeyEvent;
  Cur: TLuniKeyEvent;
  Tx: TLuniTx;
  Rounds, I: Integer;
begin
  if not Assigned(FOnWindowKey) then Exit(False);
  SetLength(Pending, 0);
  AppendPendingKey(Pending, Ev);
  Result := False;
  Rounds := 0;
  FChainedInputWakePending := False;
  while (Length(Pending) > 0) and (Rounds < LUNI_MAX_KEY_CHAIN_ROUNDS) do
  begin
    Cur := Pending[0];
    if Length(Pending) > 1 then
      Pending := Copy(Pending, 1, Length(Pending) - 1)
    else
      SetLength(Pending, 0);
    TxReset(Tx, FPointerX, FPointerY, pbPrimary);
    if FOnWindowKey(FState, Cur, Tx) then
      begin
        Result := True;
        ApplyTx(Tx);
      end;
    for I := 0 to Tx.ChainedKeyCount - 1 do
      AppendPendingKey(Pending, Tx.ChainedKeys[I]);
    Inc(Rounds);
  end;
  if Length(Pending) > 0 then
  begin
    for I := 0 to High(Pending) do
      EnqueueWindowKey(Pending[I]);
    FChainedInputWakePending := True;
  end;
end;

function TLuniRuntime.DeliverKeyDown(const Ev: TLuniKeyEvent): Boolean;
begin
  Result := DeliverKeyDownWithChain(Ev);
end;

function TLuniRuntime.DeliverKeyUp(const Ev: TLuniKeyEvent): Boolean;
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

function TLuniRuntime.KeyDown(const Ev: TLuniKeyEvent): Boolean;
begin
  Result := False;
  if MiddleAutoscrollConsumeKey then Exit(True);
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

  if KeyboardDispatchIsImmediate(FKeyboardDispatch) then
  begin
    if Assigned(FOnWindowKey) then
    begin
      EnqueueWindowKey(Ev);
      DrainActionQueue;
      Exit(True);
    end;
    Exit(DeliverKeyDown(Ev));
  end;

  if Assigned(FOnWindowKey) then
    EnqueueWindowKey(Ev)
  else
    EnqueueKeyDown(Ev);
  Result := True;
end;

function TLuniRuntime.KeyUp(const Ev: TLuniKeyEvent): Boolean;
begin
  if KeyboardDispatchIsImmediate(FKeyboardDispatch) then
    Exit(DeliverKeyUp(Ev));
  EnqueueKeyUp(Ev);
  Result := True;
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

procedure TLuniRuntime.SyncImeAreaForFocus;
var
  Idx: Integer;
  R: TRectLuni;
  Key: string;
  CaretH: Single;
begin
  FHasImeArea := False;
  if FFocusedId = '' then Exit;
  Idx := FindRetainedById(FFocusedId);
  if Idx < 0 then Exit;
  if (FNodes[Idx].Role <> 'textbox') and (FNodes[Idx].Role <> 'textinput') then Exit;
  Key := FNodes[Idx].Key;
  if Key = '' then Exit;
  if not Presented(Key, R) then Exit;
  CaretH := 18.0;
  if R.H < CaretH then CaretH := R.H;
  FImeArea.X := R.X + 8.0;
  FImeArea.Y := R.Y + (R.H - CaretH) * 0.5;
  FImeArea.CaretW := 2.0;
  FImeArea.CaretH := CaretH;
  FHasImeArea := True;
end;

function TLuniRuntime.TakeWindowTitleChange(out Title: string): Boolean;
begin
  Result := FHasPendingWindowTitle;
  if Result then
  begin
    Title := FPendingWindowTitle;
    FHasPendingWindowTitle := False;
    FPendingWindowTitle := '';
  end
  else
    Title := '';
end;

function TLuniRuntime.TakeUrgentFrame: Boolean;
begin
  Result := FUrgentFramePending;
  if Result then
    FUrgentFramePending := False;
end;

function TLuniRuntime.HasImeArea: Boolean;
begin
  Result := FHasImeArea;
end;

function TLuniRuntime.ImeArea: TLuniImeArea;
begin
  Result := FImeArea;
end;

procedure TLuniRuntime.SetFocus(const Key: string);
begin
  if Key = '' then FFocusedId := ''
  else FFocusedId := 'k:' + Key;
  ClearPressFocusRestore;
  FNeedsCommit := True;
  SyncImeAreaForFocus;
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

procedure TLuniRuntime.SnapScrollYToEnd(const Key: string);
var
  Idx, SIdx: Integer;
begin
  Idx := FindRetainedByKey(Key);
  if Idx < 0 then Exit;
  SIdx := FindScrollIndex(FNodes[Idx].StableId, True);
  if SIdx < 0 then Exit;
  FScrolls[SIdx].TargetY := FScrolls[SIdx].MaxY;
  TrackSetScalar(FScrolls[SIdx].TrackY, FScrolls[SIdx].TargetY);
  FNeedsCommit := True;
end;

procedure TLuniRuntime.ScrollToInstantY(const Key: string; Offset: Single);
var
  Idx, SIdx: Integer;
  NewY: Single;
begin
  Idx := FindRetainedByKey(Key);
  if Idx < 0 then Exit;
  SIdx := FindScrollIndex(FNodes[Idx].StableId, True);
  if SIdx < 0 then Exit;
  NewY := Offset;
  if NewY < 0.0 then NewY := 0.0;
  if NewY > FScrolls[SIdx].MaxY then NewY := FScrolls[SIdx].MaxY;
  FScrolls[SIdx].TargetY := NewY;
  TrackSetScalar(FScrolls[SIdx].TrackY, NewY);
  FNeedsCommit := True;
end;

procedure TLuniRuntime.AnchorScrollYPrepend(const Key: string; PrependHeight: Single);
var
  Idx, SIdx: Integer;
  NewY: Single;
begin
  if PrependHeight <= 0.0 then Exit;
  Idx := FindRetainedByKey(Key);
  if Idx < 0 then Exit;
  SIdx := FindScrollIndex(FNodes[Idx].StableId, True);
  if SIdx < 0 then Exit;
  NewY := VirtualScrollOffsetAfterPrepend(FScrolls[SIdx].TargetY, PrependHeight,
    FScrolls[SIdx].MaxY);
  FScrolls[SIdx].TargetY := NewY;
  TrackSetScalar(FScrolls[SIdx].TrackY, NewY);
  FNeedsCommit := True;
end;

function TLuniRuntime.ScrollOffsetX(const Key: string): Single;
var
  Idx, SIdx: Integer;
  Vel: Single;
begin
  Idx := FindRetainedByKey(Key);
  if Idx < 0 then Exit(0.0);
  SIdx := FindScrollIndex(FNodes[Idx].StableId, False);
  if SIdx < 0 then Exit(0.0);
  Result := TrackSampleScalar(FScrolls[SIdx].TrackX, FClock, Vel);
end;

function TLuniRuntime.ScrollMaxX(const Key: string): Single;
var
  Idx, SIdx: Integer;
begin
  Idx := FindRetainedByKey(Key);
  if Idx < 0 then Exit(0.0);
  SIdx := FindScrollIndex(FNodes[Idx].StableId, False);
  if SIdx < 0 then Exit(0.0);
  Result := FScrolls[SIdx].MaxX;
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

function TLuniRuntime.RenderToSnapBackend(const FilePath: string; PreferGpu: Boolean;
  out Backend: string; out ErrMsg: string): Boolean;
var
  FB: TLuniFramebuffer;
  PW, PH: Integer;
begin
  Backend := 'cpu-ref';
  ErrMsg := '';
  if PreferGpu and LuniGpuHeadlessSnapAvailable then
  begin
    if LuniGpuHeadlessSnap(Self, FilePath, ErrMsg) then
    begin
      Backend := 'opengl-glx';
      Exit(True);
    end;
    if ErrMsg = '' then ErrMsg := 'GPU snap failed';
  end;
  PW := Max(1, Round(FViewportW * FEnv.Scale));
  PH := Max(1, Round(FViewportH * FEnv.Scale));
  FB := CreateFramebuffer(PW, PH);
  RasterizeInstancesWithAtlases(FB, FInstances, FTextSys, FImageAtlas);
  Result := SaveFramebufferAuto(FB, FilePath);
  if not Result then
    ErrMsg := 'cpu-ref SaveFramebufferAuto failed';
end;

function TLuniRuntime.RenderToSnap(const FilePath: string; PreferGpu: Boolean): Boolean;
var
  Backend, ErrMsg: string;
begin
  Result := RenderToSnapBackend(FilePath, PreferGpu, Backend, ErrMsg);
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
    if (Par >= 0) and FNodes[Par].ScrollX then
      GX := GX - CurrentScrollX(FNodes[Par].StableId);
    Cur := Par;
  end;
  Info.Rect.X := GX;
  Info.Rect.Y := GY;
  Info.Rect.W := TrackSampleScalar(FNodes[Idx].TrackW, FClock, Vel);
  Info.Rect.H := TrackSampleScalar(FNodes[Idx].TrackH, FClock, Vel);
  Result := True;
end;

end.
