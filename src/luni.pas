unit luni;

{$mode objfpc}{$H+}

{ Public facade unit for the Luni UI framework (mirrors crates/rune/src/lib.rs).
  Zero Lazarus LCL dependencies. }

interface

uses
  luni_core_color,
  luni_core_blend_mode,
  luni_core_color_matrix,
  luni_core_tok,
  luni_core_machine,
  luni_core_shape,
  luni_core_live,
  luni_core_gradient,
  luni_core_prefs,
  luni_core_tracked,
  luni_motion_easing,
  luni_motion_spring,
  luni_motion_gesture,
  luni_motion_keyframes,
  luni_motion_loop,
  luni_motion_store,
  luni_taffy,
  luni_image_place,
  luni_image_shelf,
  luni_image,
  luni_text_layout,
  luni_text_bidi,
  luni_text,
  luni_highlights,
  luni_spell,
  luni_i18n,
  luni_fx,
  luni_mermaid,
  luni_notify,
  luni_perf,
  luni_media,
  luni_knobs,
  luni_edit,
  luni_render_types,
  luni_ref,
  luni_staging,
  luni_gpu_gl,
  luni_gpu_vk,
  luni_clipboard,
  luni_platform_dialogs,
  luni_window_x11,
  luni_window_wayland,
  luni_platform_host,
  luni_tx,
  luni_input_dispatch,
  luni_touch_hold,
  luni_touch_machine,
  luni_autoscroll,
  luni_el,
  luni_runtime,
  luni_a11y,
  luni_kit,
  luni_tooling;

type
  TColorLuni = luni_core_color.TColorLuni;
  TBlendMode = luni_core_blend_mode.TBlendMode;
  TBlendDissolve = luni_core_blend_mode.TBlendDissolve;
  TColorMatrix = luni_core_color_matrix.TColorMatrix;
  TLuniTextStyle = luni_core_tok.TLuniTextStyle;
  TLuniTokTheme = luni_core_tok.TLuniTokTheme;
  TSpring = luni_motion_spring.TSpring;
  TEasing = luni_motion_easing.TEasing;
  TRectLuni = luni_motion_store.TRectLuni;
  TLuniPixels = luni_image.TLuniPixels;
  TSurfaceFit = luni_image_place.TSurfaceFit;
  TImageFilter = luni_image_place.TImageFilter;
  TLuniTextEdit = luni_edit.TLuniTextEdit;
  TLuniKeyCode = luni_el.TLuniKeyCode;
  TLuniKeyEvent = luni_el.TLuniKeyEvent;
  TLuniCursor = luni_el.TLuniCursor;
  TLuniTx = luni_tx.TLuniTx;
  TLuniPointerEvent = luni_tx.TLuniPointerEvent;
  TLuniDrag = luni_tx.TLuniDrag;
  TPoint2f = luni_core_shape.TPoint2f;
  TShape = luni_core_shape.TShape;
  TLineCap = luni_core_shape.TLineCap;
  TLuniDragPhase = luni_tx.TLuniDragPhase;
  TLuniPointerButton = luni_tx.TLuniPointerButton;
  TLuniTouchPhase = luni_tx.TLuniTouchPhase;
  TLuniPointerDispatch = luni_input_dispatch.TLuniPointerDispatch;
  TLuniKeyboardDispatch = luni_input_dispatch.TLuniKeyboardDispatch;
  TLuniPressTxProc = luni_el.TLuniPressTxProc;
  TLuniKeyTxProc = luni_el.TLuniKeyTxProc;
  TLuniDragProc = luni_el.TLuniDragProc;
  PLiveFloat = luni_el.PLiveFloat;
  TLiveFloat = luni_core_live.TLiveFloat;
  TGrowTrack = luni_core_live.TGrowTrack;
  TLuniDirection = luni_text_bidi.TLuniDirection;
  TLuniFlow = luni_text_bidi.TLuniFlow;
  TLuniGradient = luni_core_gradient.TLuniGradient;
  TGradientStop = luni_core_gradient.TGradientStop;
  TAppDirs = luni_core_prefs.TAppDirs;
  TPrefsStore = luni_core_prefs.TPrefsStore;
  TKeyframeTrack = luni_motion_keyframes.TKeyframeTrack;
  TLoopSpec = luni_motion_loop.TLoopSpec;
  TLuniLoopTrack = luni_motion_loop.TLuniLoopTrack;
  THighlightLang = luni_highlights.THighlightLang;
  THighlightRole = luni_highlights.THighlightRole;
  TLuniSpellChecker = luni_spell.TLuniSpellChecker;
  Ti18nCatalog = luni_i18n.Ti18nCatalog;
  TPluralCategory = luni_i18n.TPluralCategory;
  TFxKind = luni_fx.TFxKind;
  TMermaidGraph = luni_mermaid.TMermaidGraph;
  TLuniNotifyQueue = luni_notify.TLuniNotifyQueue;
  TPerfMonitor = luni_perf.TPerfMonitor;
  TLuniAudioDevice = luni_media.TLuniAudioDevice;
  TKnobRegistry = luni_knobs.TKnobRegistry;
  TVkProbeInfo = luni_gpu_vk.TVkProbeInfo;
  TVkUberContext = luni_gpu_vk.TVkUberContext;
  TWaylandProbeInfo = luni_window_wayland.TWaylandProbeInfo;
  TLuniPlatformBackend = luni_platform_host.TLuniPlatformBackend;
  TLuniMenuItem = luni_platform_host.TLuniMenuItem;
  TLuniMenuSpec = luni_platform_host.TLuniMenuSpec;
  TLuniTraySpec = luni_platform_host.TLuniTraySpec;
  TA11yRole = luni_a11y.TA11yRole;
  TA11yNode = luni_a11y.TA11yNode;
  TA11yTree = luni_a11y.TA11yTree;
  TKitVariant = luni_kit.TKitVariant;
  TEl = luni_el.TEl;
  TLuniEnv = luni_runtime.TLuniEnv;
  TLuniCx = luni_runtime.TLuniCx;
  TLuniRuntime = luni_runtime.TLuniRuntime;
  TLuniTitlebarAction = luni_runtime.TLuniTitlebarAction;
  TLuniAppSpec = luni_tooling.TLuniAppSpec;
  TLuniInstance = luni_render_types.TLuniInstance;

const
  lkUnknown   = luni_tx.lkUnknown;
  lkEscape    = luni_tx.lkEscape;
  lkReturn    = luni_tx.lkReturn;
  lkTab       = luni_tx.lkTab;
  lkBackspace = luni_tx.lkBackspace;
  lkDelete    = luni_tx.lkDelete;
  lkLeft      = luni_tx.lkLeft;
  lkRight     = luni_tx.lkRight;
  lkUp        = luni_tx.lkUp;
  lkDown      = luni_tx.lkDown;
  lkHome      = luni_tx.lkHome;
  lkEnd       = luni_tx.lkEnd;
  lkPageUp    = luni_tx.lkPageUp;
  lkPageDown  = luni_tx.lkPageDown;
  lkSpace     = luni_tx.lkSpace;
  lkChar      = luni_tx.lkChar;
  lcDefault   = luni_el.lcDefault;
  lcPointer   = luni_el.lcPointer;
  lcText      = luni_el.lcText;
  lcGrab      = luni_el.lcGrab;
  lcGrabbing  = luni_el.lcGrabbing;
  lcResizeEW  = luni_el.lcResizeEW;
  lcResizeNS  = luni_el.lcResizeNS;
  lcNotAllowed = luni_el.lcNotAllowed;
  lcPanNorth = luni_el.lcPanNorth;
  lcPanSouth = luni_el.lcPanSouth;
  lcPanEast = luni_el.lcPanEast;
  lcPanWest = luni_el.lcPanWest;
  lcPanNorthEast = luni_el.lcPanNorthEast;
  lcPanNorthWest = luni_el.lcPanNorthWest;
  lcPanSouthEast = luni_el.lcPanSouthEast;
  lcPanSouthWest = luni_el.lcPanSouthWest;
  lcPanMiddle = luni_el.lcPanMiddle;
  lcPanMiddleHorizontal = luni_el.lcPanMiddleHorizontal;
  lcPanMiddleVertical = luni_el.lcPanMiddleVertical;
  kvPrimary   = luni_kit.kvPrimary;
  kvNeutral   = luni_kit.kvNeutral;
  kvSecondary = luni_kit.kvSecondary;
  kvGhost     = luni_kit.kvGhost;
  bmNormal      = luni_core_blend_mode.bmNormal;
  bmPlusLighter = luni_core_blend_mode.bmPlusLighter;
  bmMultiply    = luni_core_blend_mode.bmMultiply;
  bmScreen      = luni_core_blend_mode.bmScreen;
  bmDarken      = luni_core_blend_mode.bmDarken;
  bmLighten     = luni_core_blend_mode.bmLighten;
  bmDstOver     = luni_core_blend_mode.bmDstOver;
  bmSrcAtop     = luni_core_blend_mode.bmSrcAtop;
  bmDstOut      = luni_core_blend_mode.bmDstOut;
  bmXor         = luni_core_blend_mode.bmXor;

function LuniEl: TEl;
function LuniCol: TEl;
function LuniRow: TEl;
function LuniText(const S: string): TEl;
function LuniPixels(const Pix: TLuniPixels): TEl;
function LuniCanvas(const S: TShape): TEl;
function ShapeNew: TShape;
function Pt2(X, Y: Single): TPoint2f;

function PixelsFromRGBA(W, H: LongWord; const RGBA: array of Byte): TLuniPixels;
function PixelsFromFile(const FilePath: string; out Pix: TLuniPixels): Boolean;

function TokTheme(Dark: Boolean): TLuniTokTheme;
function TokAccent(Idx: Integer; Dark: Boolean): TColorLuni;
function TypeBody: TLuniTextStyle;
function TypeLabel: TLuniTextStyle;
function TypeSmall: TLuniTextStyle;
function TypeTitle: TLuniTextStyle;

function Oklch(L, C, H: Single): TColorLuni;
function Oklcha(L, C, H, A: Single): TColorLuni;

function SpringSmooth: TSpring;
function SpringSnappy: TSpring;
function SpringBouncy: TSpring;
function LiveFloatNew(InitialVal: Single; SmoothSec: Single = 0.0): TLiveFloat;
procedure LiveFloatSet(var L: TLiveFloat; NewVal: Single);
procedure LiveFloatSnap(var L: TLiveFloat; NewVal: Single);
function FirstStrongDirection(const S: string; Across: Boolean; out HasStrong: Boolean): TLuniDirection;
function GestureProject(X, V, Rate: Single): Single;
function RubberBand(Overshoot, Dimension: Single): Single;
function RubberBandClamp(X, MinVal, MaxVal, Dimension: Single): Single;

function DefaultEnv: TLuniEnv;
function LuniAppSpec(const Title: string; W, H: Single; State: Pointer; View: TLuniViewFn): TLuniAppSpec;
procedure AddAppScene(var Spec: TLuniAppSpec; const Name: string; Setup: TLuniSceneSetupProc);
procedure LuniRun(const Spec: TLuniAppSpec);

implementation

function LuniEl: TEl; begin Result := luni_el.LuniEl; end;
function LuniCol: TEl; begin Result := luni_el.LuniCol; end;
function LuniRow: TEl; begin Result := luni_el.LuniRow; end;
function LuniText(const S: string): TEl; begin Result := luni_el.LuniText(S); end;
function LuniPixels(const Pix: TLuniPixels): TEl; begin Result := luni_el.LuniPixels(Pix); end;
function LuniCanvas(const S: TShape): TEl; begin Result := luni_el.LuniCanvas(S); end;
function ShapeNew: TShape; begin Result := luni_core_shape.ShapeNew; end;
function Pt2(X, Y: Single): TPoint2f; begin Result := luni_core_shape.Pt2(X, Y); end;

function PixelsFromRGBA(W, H: LongWord; const RGBA: array of Byte): TLuniPixels;
begin
  Result := luni_image.PixelsFromRGBA(W, H, RGBA);
end;
function PixelsFromFile(const FilePath: string; out Pix: TLuniPixels): Boolean;
begin
  Result := luni_image.PixelsFromFile(FilePath, Pix);
end;

function TokTheme(Dark: Boolean): TLuniTokTheme; begin Result := luni_core_tok.TokTheme(Dark); end;
function TokAccent(Idx: Integer; Dark: Boolean): TColorLuni; begin Result := luni_core_tok.TokAccent(Idx, Dark); end;
function TypeBody: TLuniTextStyle; begin Result := luni_core_tok.TypeBody; end;
function TypeLabel: TLuniTextStyle; begin Result := luni_core_tok.TypeLabel; end;
function TypeSmall: TLuniTextStyle; begin Result := luni_core_tok.TypeSmall; end;
function TypeTitle: TLuniTextStyle; begin Result := luni_core_tok.TypeTitle; end;

function Oklch(L, C, H: Single): TColorLuni; begin Result := luni_core_color.Oklch(L, C, H); end;
function Oklcha(L, C, H, A: Single): TColorLuni; begin Result := luni_core_color.Oklcha(L, C, H, A); end;

function SpringSmooth: TSpring; begin Result := luni_motion_spring.SpringSmooth; end;
function SpringSnappy: TSpring; begin Result := luni_motion_spring.SpringSnappy; end;
function SpringBouncy: TSpring; begin Result := luni_motion_spring.SpringBouncy; end;
function LiveFloatNew(InitialVal: Single; SmoothSec: Single): TLiveFloat;
begin
  Result := luni_core_live.LiveFloatNew(InitialVal, SmoothSec);
end;
procedure LiveFloatSet(var L: TLiveFloat; NewVal: Single);
begin
  luni_core_live.LiveFloatSet(L, NewVal);
end;
procedure LiveFloatSnap(var L: TLiveFloat; NewVal: Single);
begin
  luni_core_live.LiveFloatSnap(L, NewVal);
end;
function FirstStrongDirection(const S: string; Across: Boolean; out HasStrong: Boolean): TLuniDirection;
begin
  Result := luni_text_bidi.FirstStrongDirection(S, Across, HasStrong);
end;
function GestureProject(X, V, Rate: Single): Single;
begin
  Result := luni_motion_gesture.GestureProject(X, V, Rate);
end;
function RubberBand(Overshoot, Dimension: Single): Single;
begin
  Result := luni_motion_gesture.RubberBand(Overshoot, Dimension);
end;
function RubberBandClamp(X, MinVal, MaxVal, Dimension: Single): Single;
begin
  Result := luni_motion_gesture.RubberBandClamp(X, MinVal, MaxVal, Dimension);
end;

function DefaultEnv: TLuniEnv; begin Result := luni_runtime.DefaultEnv; end;
function LuniAppSpec(const Title: string; W, H: Single; State: Pointer; View: TLuniViewFn): TLuniAppSpec;
begin
  Result := luni_tooling.LuniAppSpec(Title, W, H, State, View);
end;
procedure AddAppScene(var Spec: TLuniAppSpec; const Name: string; Setup: TLuniSceneSetupProc);
begin
  luni_tooling.AddAppScene(Spec, Name, Setup);
end;
procedure LuniRun(const Spec: TLuniAppSpec);
begin
  luni_tooling.LuniRun(Spec);
end;

end.
