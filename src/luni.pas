unit luni;

{$mode objfpc}{$H+}

{ Public facade unit for the Luni UI framework (mirrors crates/rune/src/lib.rs).
  Zero Lazarus LCL dependencies. }

interface

uses
  luni_core_color,
  luni_core_tok,
  luni_core_machine,
  luni_motion_easing,
  luni_motion_spring,
  luni_motion_gesture,
  luni_motion_store,
  luni_taffy,
  luni_image_place,
  luni_image_shelf,
  luni_image,
  luni_text_layout,
  luni_text,
  luni_edit,
  luni_render_types,
  luni_ref,
  luni_staging,
  luni_gpu_gl,
  luni_window_x11,
  luni_tx,
  luni_el,
  luni_runtime,
  luni_kit,
  luni_tooling;

type
  TColorLuni = luni_core_color.TColorLuni;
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
  TLuniTx = luni_tx.TLuniTx;
  TLuniDrag = luni_tx.TLuniDrag;
  TLuniDragPhase = luni_tx.TLuniDragPhase;
  TLuniPointerButton = luni_tx.TLuniPointerButton;
  TLuniPressTxProc = luni_el.TLuniPressTxProc;
  TLuniKeyTxProc = luni_el.TLuniKeyTxProc;
  TLuniDragProc = luni_el.TLuniDragProc;
  TKitVariant = luni_kit.TKitVariant;
  TEl = luni_el.TEl;
  TLuniEnv = luni_runtime.TLuniEnv;
  TLuniRuntime = luni_runtime.TLuniRuntime;
  TLuniAppSpec = luni_tooling.TLuniAppSpec;
  TLuniInstance = luni_render_types.TLuniInstance;

const
  lkUnknown   = luni_el.lkUnknown;
  lkEscape    = luni_el.lkEscape;
  lkReturn    = luni_el.lkReturn;
  lkTab       = luni_el.lkTab;
  lkBackspace = luni_el.lkBackspace;
  lkDelete    = luni_el.lkDelete;
  lkLeft      = luni_el.lkLeft;
  lkRight     = luni_el.lkRight;
  lkHome      = luni_el.lkHome;
  lkEnd       = luni_el.lkEnd;
  lkSpace     = luni_el.lkSpace;
  lkChar      = luni_el.lkChar;
  kvPrimary   = luni_kit.kvPrimary;
  kvSecondary = luni_kit.kvSecondary;
  kvGhost     = luni_kit.kvGhost;

function LuniEl: TEl;
function LuniCol: TEl;
function LuniRow: TEl;
function LuniText(const S: string): TEl;
function LuniPixels(const Pix: TLuniPixels): TEl;

function PixelsFromRGBA(W, H: LongWord; const RGBA: array of Byte): TLuniPixels;
function PixelsFromFile(const FilePath: string; out Pix: TLuniPixels): Boolean;

function TokTheme(Dark: Boolean): TLuniTokTheme;
function TokAccent(Idx: Integer; Dark: Boolean): TColorLuni;
function TypeBody: TLuniTextStyle;
function TypeLabel: TLuniTextStyle;
function TypeTitle: TLuniTextStyle;

function Oklch(L, C, H: Single): TColorLuni;
function Oklcha(L, C, H, A: Single): TColorLuni;

function SpringSmooth: TSpring;
function SpringSnappy: TSpring;
function SpringBouncy: TSpring;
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
function TypeTitle: TLuniTextStyle; begin Result := luni_core_tok.TypeTitle; end;

function Oklch(L, C, H: Single): TColorLuni; begin Result := luni_core_color.Oklch(L, C, H); end;
function Oklcha(L, C, H, A: Single): TColorLuni; begin Result := luni_core_color.Oklcha(L, C, H, A); end;

function SpringSmooth: TSpring; begin Result := luni_motion_spring.SpringSmooth; end;
function SpringSnappy: TSpring; begin Result := luni_motion_spring.SpringSnappy; end;
function SpringBouncy: TSpring; begin Result := luni_motion_spring.SpringBouncy; end;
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
