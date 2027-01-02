program test_luni;

{$mode objfpc}{$H+}

{ End-to-end verification suite for Luni: ABI invariants, Machine fencing,
  FreeType/Fontconfig text shaping + R8 glyph atlas, ImageAtlas + linear mips +
  PNG round-trip, and Hello switch tap + spring motion. Zero LCL. }

uses
  SysUtils, Math, luni, luni_core_color, luni_core_blend_mode, luni_core_color_matrix,
  luni_core_machine, luni_core_diagnostic, luni_core_shape, luni_core_stroke,
  luni_core_live, luni_core_gradient, luni_core_prefs, luni_core_tracked,
  luni_motion_easing, luni_motion_spring, luni_motion_gesture, luni_motion_keyframes,
  luni_motion_loop,
  luni_image_place, luni_image, luni_text_bidi, luni_text, luni_edit, luni_kit,
  luni_staging, luni_gpu_gl, luni_gpu_vk, luni_clipboard, luni_platform_dialogs,
  luni_window_wayland, luni_platform_host, luni_render_types,
  luni_ref, luni_tx, luni_input_dispatch, luni_touch_hold, luni_touch_machine, luni_edge_drag,
  luni_autoscroll, luni_virtual_places, luni_virtual_anchor,
  luni_el, luni_runtime, luni_runtime_growth, luni_core_marks, luni_core_growth,
  luni_gpu_headless, luni_a11y, luni_highlights, luni_spell,
  luni_i18n, luni_fx, luni_mermaid, luni_notify, luni_perf, luni_media, luni_knobs;

type
  PState = ^TState;
  TState = record
    On: Boolean;
  end;

  PImgState = ^TImgState;
  TImgState = record
    Pix: TLuniPixels;
  end;

  PKitTestState = ^TKitTestState;
  TKitTestState = record
    Clicks: Integer;
    Edit: TLuniTextEdit;
  end;

  PGrowthRowSt = ^TGrowthRowSt;
  TGrowthRowSt = record
    TargetH: Single;
  end;

procedure ToggleSwitch(StatePtr: Pointer);
begin
  PState(StatePtr)^.On := not PState(StatePtr)^.On;
end;

function HelloView(StatePtr: Pointer): TEl;
var
  S: PState;
  T: TLuniTokTheme;
  LabelEl, KnobEl, SwitchEl: TEl;
  KnobX: Single;
  SwitchFill: TColorLuni;
  LabelStr: string;
begin
  S := PState(StatePtr);
  T := TokTheme(True);
  if S^.On then LabelStr := 'Lights on' else LabelStr := 'Lights off';
  LabelEl := LuniText(LabelStr).Font(TypeTitle).Color(T.Text);

  if S^.On then KnobX := 18.0 else KnobX := 2.0;
  KnobEl := LuniEl.Key('knob').Size(18.0, 18.0).Radius(9.0).Fill(T.Knob)
    .Absolute(KnobX, 2.0);

  if S^.On then SwitchFill := TokAccent(0, True) else SwitchFill := T.ControlOff;
  SwitchEl := LuniEl.Key('switch').Role('switch').Lbl('Lights').Checked(S^.On)
    .Focusable(True).Size(38.0, 22.0).Radius(11.0)
    .Fill(SwitchFill)
    .Motion(SpringSnappy)
    .OnPress(@ToggleSwitch)
    .Child(KnobEl);

  Result := LuniCol.WFull.HFull.Center.Gap(16.0).Fill(T.Bg)
    .Child(LabelEl)
    .Child(SwitchEl);
end;

function ImgView(StatePtr: Pointer): TEl;
var
  S: PImgState;
begin
  S := PImgState(StatePtr);
  Result := LuniCol.WFull.HFull.Center.Fill(Oklch(0.2, 0.0, 0.0))
    .Child(LuniPixels(S^.Pix).Key('pic').Size(64.0, 64.0).Radius(8.0));
end;

procedure Check(Cond: Boolean; const Msg: string);
begin
  if not Cond then
  begin
    WriteLn(StdErr, 'FAIL: ', Msg);
    Halt(1);
  end;
end;

procedure TestAbiSizes;
begin
  Check(SizeOf(TLuniInstance) = 128, 'TLuniInstance must be 128 bytes');
  Check(SizeOf(TLuniGlobals) = 32, 'TLuniGlobals must be 32 bytes');
  WriteLn('[PASS] ABI sizes (TLuniInstance=128B, TLuniGlobals=32B)');
end;

procedure TestMachineSeq;
var
  Seq: TLuniSeq;
  A1, A2: TLuniAttempt;
  Eff: TEffects;
  Items: TIntDynArray;
begin
  SeqInit(Seq);
  A1 := SeqNext(Seq);
  A2 := SeqNext(Seq);
  Check((A1 = 1) and (A2 = 2) and (SeqCurrent(Seq) = 2), 'Seq must issue monotonic attempts');
  EffectsInitNone(Eff);
  EffectsPush(Eff, 1);
  EffectsPush(Eff, 2);
  EffectsPush(Eff, 3);
  EffectsClearMany(Eff);
  Check(EffectsIsEmpty(Eff), 'Effects::Many with drained vec must be empty');
  EffectsPush(Eff, 4);
  Check(not EffectsIsEmpty(Eff), 'push after drain must not be empty');
  Items := EffectsCollect(Eff);
  Check((Length(Items) = 1) and (Items[0] = 4), 'drained-then-push parity');
  WriteLn('[PASS] Machine Seq/Attempt + Effects buffer');
end;

procedure TestImagePipelineAndPngRoundTrip;
var
  Src, Down: TBytes;
  I, Slot: Integer;
  Pix, LoadedPix: TLuniPixels;
  Atlas: TLuniImageAtlas;
  TmpPng: string;
  St: TImgState;
  RT: TLuniRuntime;
  FB: TLuniFramebuffer;
  Node, FitRect: TRectF4;
  Place: TSurfacePlace;
begin
  { 4x4 checkerboard -> 2x2 linear-light downsample }
  SetLength(Src, 4 * 4 * 4);
  for I := 0 to 15 do
  begin
    if ((I div 4) + (I mod 4)) mod 2 = 0 then
    begin
      Src[I*4] := 255; Src[I*4+1] := 255; Src[I*4+2] := 255; Src[I*4+3] := 255;
    end
    else
    begin
      Src[I*4] := 0; Src[I*4+1] := 0; Src[I*4+2] := 0; Src[I*4+3] := 255;
    end;
  end;
  Check(DownsampleRgbaLinear(4, 4, Src, 2, 2, Down), 'DownsampleRgbaLinear must succeed');
  { Linear 0.5 encoded to sRGB is ~188, not 128 }
  Check((Down[0] >= 184) and (Down[0] <= 192), Format('linear-light 50%% gray expected ~188, got %d', [Down[0]]));

  { SurfaceFit::ScaleDown (#13805): 1:1 when the image fits, Fit when it must shrink }
  Node[0] := 0.0; Node[1] := 0.0; Node[2] := 200.0; Node[3] := 120.0;
  Place := SurfacePlaceCentred;
  FitRect := ImageRect(Node, 96, 64, sfScaleDown, Place);
  Check((Abs(FitRect[0] - 52.0) < 1e-4) and (Abs(FitRect[1] - 28.0) < 1e-4) and
    (Abs(FitRect[2] - 96.0) < 1e-4) and (Abs(FitRect[3] - 64.0) < 1e-4),
    'ScaleDown must keep a fitting image at 1:1');
  Node[2] := 48.0; Node[3] := 120.0;
  FitRect := ImageRect(Node, 96, 64, sfScaleDown, Place);
  Check((Abs(FitRect[2] - 48.0) < 1e-4) and (Abs(FitRect[3] - 32.0) < 1e-4),
    'ScaleDown must shrink like Fit when the image overflows');

  { Content-addressed atlas upload deduplication }
  Pix := PixelsFromRGBA(4, 4, Src);
  Atlas := TLuniImageAtlas.Create;
  try
    Slot := Atlas.Upload(Pix);
    Check(Slot >= 0, 'Atlas.Upload must succeed');
    Check(Atlas.Upload(Pix) = Slot, 'identical pixels hash must reuse same atlas slot');
  finally
    Atlas.Free;
  end;

  { PNG save + reload round-trip }
  TmpPng := GetTempDir(False) + 'luni_test_roundtrip.png';
  Check(SaveRGBAAsPNG(4, 4, Src, TmpPng), 'SaveRGBAAsPNG must succeed');
  Check(PixelsFromFile(TmpPng, LoadedPix), 'PixelsFromFile PNG must succeed');
  Check((LoadedPix.Width = 4) and (LoadedPix.Height = 4), 'loaded PNG dimensions must be 4x4');
  Check((LoadedPix.Data[0] = 255) and (LoadedPix.Data[4] = 0), 'loaded PNG pixel values must match');
  DeleteFile(TmpPng);

  { Image element inside TLuniRuntime + luni_ref }
  St.Pix := Pix;
  RT := TLuniRuntime.Create(@St, @ImgView, 100.0, 100.0, DefaultEnv);
  try
    RT.Frame(0.0);
    FB := CreateFramebuffer(200, 200);
    RasterizeInstancesWithAtlases(FB, RT.Instances, RT.TextSystem, RT.ImageAtlas);
    { Center pixel (100,100) is inside the 64x64 image -> opaque }
    Check(FB.Pixels[(100 * 200 + 100) * 4 + 3] = 255, 'rendered image pixel must be opaque');
  finally
    RT.Free;
  end;
  WriteLn('[PASS] Image pipeline (linear mips, shelf atlas dedup, PNG round-trip, runtime render)');
end;

procedure TestTextFreeTypeAndAtlas;
var
  TS: TLuniTextSystem;
  PT: TPositionedText;
begin
  TS := TLuniTextSystem.Create;
  try
    PT := TS.LayoutPositioned('Lights on', TypeTitle, 2.0, -1.0);
    Check(PT.Width > 20.0, 'positioned text width must be positive');
    Check(Length(PT.Glyphs) >= 8, 'positioned glyphs expected for "Lights on"');
    WriteLn(Format('[PASS] Text pipeline (FreeType=%s, glyphs=%d, width=%.1f)',
      [BoolToStr(TS.FreeTypeReady, True), Length(PT.Glyphs), PT.Width]));
  finally
    TS.Free;
  end;
end;

procedure TestHelloSwitchSpringAndSnap;
var
  St: TState;
  Env: TLuniEnv;
  RT: TLuniRuntime;
  R: TRectLuni;
  OffX, MidX, OnX, TapX, TapY: Single;
  I: Integer;
  FB: TLuniFramebuffer;
begin
  St.On := False;
  Env := DefaultEnv;
  RT := TLuniRuntime.Create(@St, @HelloView, 320.0, 200.0, Env);
  try
    RT.Frame(0.0);
    Check(RT.Presented('knob', R), 'knob should be presented');
    OffX := R.X;

    Check(RT.Find('switch', TapX, TapY), 'switch should be findable');
    RT.PointerDown(TapX, TapY);
    RT.PointerUp(TapX, TapY);
    for I := 1 to 6 do
      RT.Frame(1.0 / 60.0);

    Check(St.On, 'tapping switch must toggle state.on to true');
    Check(RT.Presented('knob', R), 'knob should be presented mid-flight');
    MidX := R.X;

    for I := 1 to 90 do
      RT.Frame(1.0 / 60.0);

    Check(RT.Presented('knob', R), 'knob should be presented after settling');
    OnX := R.X;

    Check((OffX < MidX) and (MidX < OnX),
      Format('knob travels smoothly across frames: %.3f -> %.3f -> %.3f', [OffX, MidX, OnX]));
    Check(Abs((OnX - OffX) - 16.0) < 0.02,
      Format('knob lands 16 points over (got delta=%.4f)', [OnX - OffX]));

    FB := CreateFramebuffer(640, 400);
    RasterizeInstancesWithAtlases(FB, RT.Instances, RT.TextSystem, RT.ImageAtlas);
    Check(Length(RT.Instances) >= 4, 'expected background, glyphs, switch, and knob instances');
    Check(FB.Pixels[3] = 255, 'rendered background pixel must be opaque');

    WriteLn(Format('[PASS] Hello tap flips switch & knob springs (%.2f -> %.2f -> %.2f)', [OffX, MidX, OnX]));
  finally
    RT.Free;
  end;
end;

var
  GDiagHookCount, GDiagTapCount: Integer;

procedure DiagTestHook(const D: TLuniDiagnostic);
begin
  if D.Code = dcGpuNoAdapter then Inc(GDiagHookCount);
end;

procedure DiagTestTap(const D: TLuniDiagnostic);
begin
  if D.Code = dcGpuNoAdapter then Inc(GDiagTapCount);
end;

procedure TestDiagnosticHookTap;
var
  TapId: Integer;
begin
  GDiagHookCount := 0;
  GDiagTapCount := 0;
  OnDiagnostic(@DiagTestHook);
  TapId := TapDiagnostics(@DiagTestTap);
  EmitDiagnostic(dssGpu, dsError, dcGpuNoAdapter, '', 'e2e-probe', 'gpu_no_adapter');
  Check(GDiagHookCount = 1, 'process hook must receive emit');
  Check(GDiagTapCount = 1, 'scoped tap must receive emit');
  ReleaseDiagnosticTap(TapId);
  ClearDiagnosticHook;
  WriteLn('[PASS] Diagnostic OnDiagnostic + TapDiagnostics');
end;

procedure TestGpuShaderAndStaging;
var
  VS, FS: AnsiString;
begin
  Check(PaddedRowBytes(640, 4) = 2560, 'padded row bytes for 640 RGBA must be 2560');
  Check(NextCapPow2(64, 65) = 128, 'NextCapPow2(64, 65) must grow to 128');
  VS := UberVertexShaderSrc;
  FS := UberFragmentShaderSrc;
  Check((Pos('#version 330 core', VS) > 0) and (Pos('a_fade', VS) > 0), 'uber VS must declare GLSL 330 + 128B attributes');
  Check((Pos('rounded_sdf', FS) > 0) and (Pos('u_text_atlas', FS) > 0) and (Pos('u_image_atlas', FS) > 0),
    'uber FS must declare SDF + text/image atlas samplers');
  WriteLn('[PASS] GPU staging & GLSL 330 uber-shader contracts');
end;

procedure KitBtnPress(StatePtr: Pointer);
begin
  Inc(PKitTestState(StatePtr)^.Clicks);
end;

procedure KitInputKey(StatePtr: Pointer; const Ev: TLuniKeyEvent);
begin
  ApplyKeyToTextEdit(PKitTestState(StatePtr)^.Edit, Ev);
end;

function KitTestView(StatePtr: Pointer): TEl;
var
  S: PKitTestState;
begin
  S := PKitTestState(StatePtr);
  Result := LuniCol.WFull.HFull.Center.Gap(10.0).Fill(TokTheme(True).Bg)
    .Child(
      KitCard(True, 'card')
        .Size(280.0, 140.0)
        .Child(KitTextInput('inp', 'Name', @S^.Edit, False, True, @KitInputKey))
        .Child(KitButton('btn', 'Go', kvPrimary, True, @KitBtnPress))
    );
end;

procedure TestShadowsGradientsHoverFocusAndKit;
var
  St: TKitTestState;
  RT: TLuniRuntime;
  BX, BY, IX, IY: Single;
  Ev: TLuniKeyEvent;
  FB: TLuniFramebuffer;
  HasShadow, HasGrad: Boolean;
  I: Integer;
begin
  St.Clicks := 0;
  St.Edit := TLuniTextEdit.Create('Hi');
  RT := TLuniRuntime.Create(@St, @KitTestView, 320.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    HasShadow := False;
    HasGrad := False;
    for I := 0 to High(RT.Instances) do
    begin
      if Round(RT.Instances[I].Params[1]) = Ord(lkShadow) then HasShadow := True;
      if Round(RT.Instances[I].Params[1]) = Ord(lkGradient) then HasGrad := True;
    end;
    Check(HasShadow and HasGrad, 'KitCard + KitButton must emit lkShadow and lkGradient instances');

    { Hover test on btn }
    Check(RT.Find('btn', BX, BY), 'btn should be findable');
    RT.PointerMove(BX, BY);
    RT.Frame(1.0 / 60.0);
    Check(RT.IsHovered('btn'), 'btn must be hovered after PointerMove');

    { Tab cycles focus -> inp, then type '!' }
    Ev := Default(TLuniKeyEvent);
    Ev.Code := lkTab;
    Check(RT.KeyDown(Ev), 'Tab must cycle focus');
    RT.Frame(0.0);
    Check(RT.IsFocused('inp'), 'first focusable inp must gain focus');

    Ev := Default(TLuniKeyEvent);
    Ev.Code := lkChar;
    Ev.Text := '!';
    Check(RT.KeyDown(Ev), 'KeyDown must edit focused input');
    RT.Frame(0.0);
    Check(St.Edit.Text = 'Hi!', 'TLuniTextEdit must update to Hi!');

    { Tab again -> btn, then Return triggers OnPress }
    Ev := Default(TLuniKeyEvent);
    Ev.Code := lkTab;
    RT.KeyDown(Ev);
    RT.Frame(0.0);
    Check(RT.IsFocused('btn'), 'second focusable btn must gain focus');
    Ev.Code := lkReturn;
    RT.KeyDown(Ev);
    RT.Frame(0.0);
    Check(St.Clicks = 1, 'Return on focused button must increment Clicks');

    { Click inp -> focus }
    Check(RT.Find('inp', IX, IY), 'inp should be findable');
    RT.PointerDown(IX, IY);
    RT.PointerUp(IX, IY);
    RT.Frame(1.0 / 60.0);
    Check(RT.IsFocused('inp'), 'clicking inp must focus it');

    { Render CPU shadow + gradient + text }
    FB := CreateFramebuffer(640, 400);
    RasterizeInstancesWithAtlases(FB, RT.Instances, RT.TextSystem, RT.ImageAtlas);
    Check(FB.Pixels[3] = 255, 'rendered Kit frame must be opaque');
    WriteLn('[PASS] Shadows, gradients, hover, Tab focus, keyboard editing & luni_kit');
  finally
    RT.Free;
    St.Edit.Free;
  end;
end;

type
  PScrollTestState = ^TScrollTestState;
  TScrollTestState = record
    Checked: Boolean;
    Tab: Integer;
    Val: Single;
  end;

procedure ScrollChkToggle(StatePtr: Pointer);
begin
  PScrollTestState(StatePtr)^.Checked := not PScrollTestState(StatePtr)^.Checked;
end;

procedure ScrollTab0(StatePtr: Pointer);
begin
  PScrollTestState(StatePtr)^.Tab := 0;
end;

procedure ScrollTab1(StatePtr: Pointer);
begin
  PScrollTestState(StatePtr)^.Tab := 1;
end;

procedure ScrollStepDec(StatePtr: Pointer);
begin
  PScrollTestState(StatePtr)^.Val := Max(0.0, PScrollTestState(StatePtr)^.Val - 0.2);
end;

procedure ScrollStepInc(StatePtr: Pointer);
begin
  PScrollTestState(StatePtr)^.Val := Min(1.0, PScrollTestState(StatePtr)^.Val + 0.2);
end;

function ScrollTestView(StatePtr: Pointer): TEl;
var
  S: PScrollTestState;
  ScrollBox: TEl;
  I: Integer;
begin
  S := PScrollTestState(StatePtr);
  ScrollBox := KitScrollArea('scr', 200.0, 90.0, True);
  for I := 1 to 6 do
    ScrollBox.Child(LuniEl.Size(176.0, 30.0).Fill(Oklch(0.4, 0.1, 200.0)));

  Result := LuniCol.WFull.HFull.Padding(12.0).Gap(8.0).Fill(TokTheme(True).Bg)
    .Child(KitTabItem('tab0', 'One', S^.Tab = 0, True, @ScrollTab0))
    .Child(KitTabItem('tab1', 'Two', S^.Tab = 1, True, @ScrollTab1))
    .Child(KitCheckbox('chk', 'Agree', S^.Checked, True, @ScrollChkToggle))
    .Child(KitSlider('sld', S^.Val, 200.0, True, @ScrollStepDec, @ScrollStepInc))
    .Child(ScrollBox);
end;

type
  PTxHarnessState = ^TTxHarnessState;
  TTxHarnessState = record
    PressCount: Integer;
    KeyHits: Integer;
    Focused: Boolean;
    DragPhases: Integer;
    LastDragDx: Single;
    LastDragData: Single;
  end;

procedure OnHarnessPressTx(State: Pointer; var Tx: TLuniTx);
begin
  Inc(PTxHarnessState(State)^.PressCount);
  TxInstant(Tx);
end;

function OnHarnessKeyTx(State: Pointer; const Ev: TLuniKeyEvent; var Tx: TLuniTx): Boolean;
begin
  if Ev.Code = lkReturn then
  begin
    Inc(PTxHarnessState(State)^.KeyHits);
    TxLiveOnly(Tx);
    Exit(True);
  end;
  Result := False;
end;

procedure OnHarnessFocus(State: Pointer; Focused: Boolean; var Tx: TLuniTx);
begin
  PTxHarnessState(State)^.Focused := Focused;
end;

procedure OnHarnessDrag(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
var
  S: PTxHarnessState;
begin
  S := PTxHarnessState(State);
  if Drag.Phase = dpDown then
    Drag.Data := 42.0;
  Inc(S^.DragPhases);
  S^.LastDragDx := Drag.Dx;
  S^.LastDragData := Drag.Data;
end;

function TxHarnessView(State: Pointer): TEl;
begin
  Result := LuniCol.WFull.HFull.Gap(8.0).Padding(8.0)
    .Child(LuniEl.Key('slider').Size(180.0, 50.0).Focusable(True)
      .OnFocusChange(@OnHarnessFocus)
      .OnDrag(@OnHarnessDrag))
    .Child(LuniEl.Key('plain').Size(180.0, 50.0))
    .Child(LuniEl.Key('btn').Size(120.0, 40.0).Focusable(True)
      .OnPressTx(@OnHarnessPressTx)
      .OnKeyTx(@OnHarnessKeyTx));
end;

procedure TestTxCommitMerge;
var
  C: TLuniCommitKind;
begin
  C := lckAnimate;
  MergeCommit(C, lckInstant);
  Check(C = lckInstant, 'MergeCommit animate+instant -> instant');
  C := lckAnimate;
  MergeCommit(C, lckSettle);
  Check(C = lckSettle, 'MergeCommit must prefer settle');
  Check(not TxSnaps(Default(TLuniTx)), 'fresh Tx must not snap');
  WriteLn('[PASS] TLuniTx commit merge helpers');
end;

procedure TestTxHandlersDragAndKey;
var
  St: TTxHarnessState;
  RT: TLuniRuntime;
  Ev: TLuniKeyEvent;
  SX, SY, PX, PY: Single;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @TxHarnessView, 240.0, 140.0, DefaultEnv);
  try
    RT.SetPointerDispatch(pdImmediate);
    RT.SetKeyboardDispatch(kdImmediate);
    RT.Frame(0.0);
    RT.PointerMove(20.0, 20.0);
    RT.PointerDown(20.0, 20.0);
    Check(St.Focused, 'focusable slider must focus on pointer down');
    Check(RT.Pressing, 'pointer down must set pressing');
    Check(St.DragPhases = 1, 'on_drag Down must run on pointer down');
    Check(Abs(St.LastDragData - 42.0) < 0.01, 'on_drag Down must seed Drag.Data');

    RT.PointerMove(60.0, 20.0);
    Check(St.DragPhases = 1, 'drag Move stays paced until next frame');
    RT.Frame(1.0 / 60.0);
    Check(St.DragPhases = 2, 'on_drag Move must run on paced frame');
    Check(Abs(St.LastDragDx - 40.0) < 0.01, 'on_drag Move dx must be window delta');

    RT.PointerMove(90.0, 20.0);
    RT.PointerUp(90.0, 20.0);
    Check(not RT.Pressing, 'pointer up must clear pressing');
    Check(St.DragPhases = 4, 'release flushes Move then Up');
    Check(Abs(St.LastDragDx - 70.0) < 0.01, 'final drag dx must include release position');

    Check(RT.Find('plain', PX, PY), 'plain area findable');
    RT.PointerMove(PX, PY);
    RT.PointerDown(PX, PY);
    Check(not St.Focused, 'clicking non-focusable plain must blur slider');
    RT.PointerUp(PX, PY);

    Check(RT.Find('btn', SX, SY), 'btn findable');
    RT.PointerDown(SX, SY);
    RT.PointerUp(SX, SY);
    Check(St.PressCount = 1, 'OnPressTx must run on release click');

    RT.SetFocus('btn');
    Ev := Default(TLuniKeyEvent);
    Ev.Code := lkReturn;
    Check(RT.KeyDown(Ev), 'OnKeyTx must consume Return');
    Check(St.KeyHits = 1, 'OnKeyTx must increment state when consumed');

    WriteLn('[PASS] TLuniTx handlers: drag, focus, press_tx, key_tx');
  finally
    RT.Free;
  end;
end;

procedure TestGestureScrollClipAndNewKit;
var
  Tr: TVelocityTracker;
  St: TScrollTestState;
  RT: TLuniRuntime;
  SX, SY, CX, CY, IX, IY: Single;
  OffBefore, OffAfter, MaxScr, PhysBottom, ScrPhysBottom: Single;
  SR: TRectLuni;
  FoundTighterClip: Boolean;
  I: Integer;
begin
  Check(Abs(GestureProject(0.0, 1000.0, DECEL_FAST) - 99.0) < 0.01,
    'GestureProject must match UIKit formula');
  Check(RubberBand(100.0, 500.0) < 100.0, 'RubberBand must compress overshoot');
  VelocityTrackerInit(Tr);
  VelocityTrackerAdd(Tr, 0.00, 0.0);
  VelocityTrackerAdd(Tr, 0.02, 10.0);
  VelocityTrackerAdd(Tr, 0.04, 20.0);
  VelocityTrackerAdd(Tr, 0.06, 30.0);
  Check(VelocityTrackerVelocity(Tr) > 450.0, 'VelocityTracker must estimate velocity (~500 px/s)');

  St.Checked := False;
  St.Tab := 0;
  St.Val := 0.4;
  RT := TLuniRuntime.Create(@St, @ScrollTestView, 300.0, 320.0, DefaultEnv);
  try
    RT.Frame(0.0);
    MaxScr := RT.ScrollMax('scr');
    Check(MaxScr > 0.0, 'KitScrollArea with 6x30 items inside 90px must have ScrollMax > 0');

    Check(RT.Find('scr', SX, SY), 'scr should be findable');
    OffBefore := RT.ScrollOffset('scr');
    Check(Abs(OffBefore) < 0.01, 'initial scroll offset must be 0');

    RT.PointerWheel(SX, SY, 0.0, -2.0);
    RT.Frame(1.0 / 60.0);
    OffAfter := RT.ScrollOffset('scr');
    Check(OffAfter > 0.0, 'wheel down must increase ScrollOffset');
    Check(OffAfter <= MaxScr + 0.01, 'ScrollOffset must stay within ScrollMax');

    Check(RT.Presented('scr', SR), 'scr rect should be presented');
    PhysBottom := 320.0 * DefaultEnv.Scale;
    ScrPhysBottom := (SR.Y + SR.H) * DefaultEnv.Scale;
    Check(ScrPhysBottom < PhysBottom - 1.0, 'scr bottom must sit inside viewport');

    FoundTighterClip := False;
    for I := 0 to High(RT.Instances) do
    begin
      Check(RT.Instances[I].Clip[3] <= PhysBottom + 0.5,
        'instance clip bottom must respect physical viewport');
      if (RT.Instances[I].Clip[3] > 0.0) and (RT.Instances[I].Clip[3] <= ScrPhysBottom + 0.5) then
        FoundTighterClip := True;
    end;
    Check(FoundTighterClip, 'KitScrollArea children must emit hierarchical Clip bounds');

    Check(RT.Find('chk', CX, CY), 'chk should be findable');
    RT.PointerDown(CX, CY);
    RT.PointerUp(CX, CY);
    RT.Frame(0.0);
    Check(St.Checked, 'KitCheckbox click must toggle Checked');

    Check(RT.Find('sld.inc', IX, IY), 'sld.inc should be findable');
    RT.PointerDown(IX, IY);
    RT.PointerUp(IX, IY);
    RT.Frame(0.0);
    Check(St.Val > 0.5, 'KitSlider + step click must increase Val');

    WriteLn('[PASS] Gesture physics, ScrollY wheel, hierarchical clipping & new kit controls');
  finally
    RT.Free;
  end;
end;

function ShapeTestView(StatePtr: Pointer): TEl;
var
  Sh: TShape;
begin
  if StatePtr <> nil then ;
  Sh := ShapeNew;
  ShapeSetViewBox(Sh, 100.0, 100.0);
  ShapeAddFillSvg(Sh, 'M 10 10 L 90 10 L 90 90 L 50 60 L 10 90 Z', ShapeCol(0.2, 0.7, 0.9, 1.0));
  ShapeAddStrokeSvg(Sh, 'M 10 50 Q 50 5 90 50', 3.0, lcRound, ShapeCol(1.0, 0.4, 0.2, 1.0));
  Result := LuniCol.Size(220.0, 180.0).Fill(TokTheme(True).Bg).Gap(8.0).Padding(8.0)
    .Child(
      LuniRow.Size(200.0, 90.0).Gap(8.0)
        .Child(LuniCanvas(Sh).Size(90.0, 80.0).Radius(8.0).DashedBorder(2.0, 6.0, 4.0, 0.0, Oklch(0.8, 0.15, 140.0)))
        .Child(LuniEl.Size(90.0, 80.0).Radius(10.0)
          .RadialGradient(45.0, 40.0, 45.0, 40.0, Oklch(0.7, 0.18, 250.0), Oklch(0.2, 0.05, 250.0))
          .InsetShadow(0.0, 2.0, 4.0, 1.0, Oklcha(0.0, 0.0, 0.0, 0.5)))
    )
    .Child(KitProgress(0.65, 180.0, True))
    .Child(KitDivider(True, 180.0));
end;

procedure TestVectorShapesAndUberShaderKinds;
var
  RT: TLuniRuntime;
  FB: TLuniFramebuffer;
  HasSeg, HasTri, HasDash, HasInset, HasRadial: Boolean;
  I: Integer;
  FragSrc: AnsiString;
begin
  FragSrc := UberFragmentShaderSrc;
  Check(Pos('segment_cov', FragSrc) > 0, 'GLSL 330 fragment shader must include segment_cov');
  Check(Pos('triangle_cov', FragSrc) > 0, 'GLSL 330 fragment shader must include triangle_cov');
  Check(Pos('kind > 9.5', FragSrc) > 0, 'GLSL 330 fragment shader must include dashed border kind');
  Check(Pos('kind > 10.5', FragSrc) > 0, 'GLSL 330 fragment shader must include radial gradient kind');

  RT := TLuniRuntime.Create(nil, @ShapeTestView, 220.0, 180.0, DefaultEnv);
  try
    RT.Frame(0.0);
    HasSeg := False; HasTri := False; HasDash := False; HasInset := False; HasRadial := False;
    for I := 0 to High(RT.Instances) do
    begin
      case Round(RT.Instances[I].Params[1]) of
        Ord(lkSegment): HasSeg := True;
        Ord(lkTriangle): HasTri := True;
        Ord(lkDashed): HasDash := True;
        Ord(lkInset): HasInset := True;
        Ord(lkRadial): HasRadial := True;
      end;
    end;
    Check(HasSeg and HasTri, 'LuniCanvas TShape must emit lkSegment and lkTriangle instances');
    Check(HasDash and HasInset and HasRadial, 'DashedBorder, InsetShadow and RadialGradient must emit shader instances');

    FB := CreateFramebuffer(440, 360);
    RasterizeInstancesWithAtlases(FB, RT.Instances, RT.TextSystem, RT.ImageAtlas);
    Check(FB.Pixels[3] = 255, 'Shape + shader frame must rasterize cleanly in luni_ref');
    WriteLn('[PASS] SVG vector shapes, triangulation, dashed borders, inset shadows & radial gradients');
  finally
    RT.Free;
  end;
end;

type
  PEvParityState = ^TEvParityState;
  TEvParityState = record
    AnyPressCount: Integer;
    DoubleClicks: Integer;
    SecondaryClicks: Integer;
    MiddleClicks: Integer;
    HoverOnCount: Integer;
    HoverOffCount: Integer;
    MoveCount: Integer;
    ScrollCallbacks: Integer;
    DragCancelled: Boolean;
    DragEscaped: Boolean;
    RadioIdx: Integer;
    Pasted: string;
    Edit: TLuniTextEdit;
  end;

procedure ParityAnyPress(StatePtr: Pointer; Btn: TLuniPointerButton; const Ev: TLuniPointerEvent; var Tx: TLuniTx);
begin
  if (Ord(Btn) >= 0) and (Ev.W > 0.0) and (Tx.Button = Btn) then
    Inc(PEvParityState(StatePtr)^.AnyPressCount);
end;

procedure ParityDouble(StatePtr: Pointer; var Tx: TLuniTx);
begin
  TxLiveOnly(Tx);
  Inc(PEvParityState(StatePtr)^.DoubleClicks);
end;

procedure ParitySecondary(StatePtr: Pointer; const Ev: TLuniPointerEvent; var Tx: TLuniTx);
begin
  TxLiveOnly(Tx);
  if (Ev.W > 0.0) and (Ev.H > 0.0) then
    Inc(PEvParityState(StatePtr)^.SecondaryClicks);
end;

procedure ParityMiddle(StatePtr: Pointer; var Tx: TLuniTx);
begin
  TxLiveOnly(Tx);
  Inc(PEvParityState(StatePtr)^.MiddleClicks);
end;

procedure ParityHoverChange(StatePtr: Pointer; Hovered: Boolean; var Tx: TLuniTx);
begin
  TxLiveOnly(Tx);
  if Hovered then Inc(PEvParityState(StatePtr)^.HoverOnCount)
  else Inc(PEvParityState(StatePtr)^.HoverOffCount);
end;

procedure ParityMove(StatePtr: Pointer; const Ev: TLuniPointerEvent; var Tx: TLuniTx);
begin
  TxLiveOnly(Tx);
  if Ev.W > 0.0 then Inc(PEvParityState(StatePtr)^.MoveCount);
end;

procedure ParityScroll(StatePtr: Pointer; OffsetY, MaxY: Single; var Tx: TLuniTx);
begin
  TxLiveOnly(Tx);
  if (OffsetY >= 0.0) and (MaxY >= 0.0) then
    Inc(PEvParityState(StatePtr)^.ScrollCallbacks);
end;

procedure ParityDrag(StatePtr: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
begin
  TxLiveOnly(Tx);
  if Drag.Cancelled then PEvParityState(StatePtr)^.DragCancelled := True;
  if Drag.Escaped then PEvParityState(StatePtr)^.DragEscaped := True;
end;

procedure ParityPaste(StatePtr: Pointer; const Text: string; var Tx: TLuniTx);
begin
  TxLiveOnly(Tx);
  PEvParityState(StatePtr)^.Pasted := Text;
end;

procedure ParityRadio1(StatePtr: Pointer);
begin
  PEvParityState(StatePtr)^.RadioIdx := 1;
end;

function EvParityView(StatePtr: Pointer): TEl;
var
  S: PEvParityState;
  Scr: TEl;
  I: Integer;
begin
  S := PEvParityState(StatePtr);
  Scr := KitScrollArea('scr_ev', 220.0, 60.0, True).OnScrollOffset(@ParityScroll);
  for I := 1 to 4 do
    Scr.Child(LuniEl.Size(180.0, 28.0).Fill(Oklch(0.35, 0.05, 220.0)));

  Result := LuniCol.Size(260.0, 240.0).Gap(6.0).Padding(8.0)
    .OnAnyPress(@ParityAnyPress)
    .OnPaste(@ParityPaste)
    .Child(
      LuniEl.Key('target').Size(120.0, 36.0).Focusable(True)
        .Fill(Oklch(0.4, 0.1, 200.0))
        .PressFill(Oklch(0.6, 0.15, 200.0))
        .OnDoublePress(@ParityDouble)
        .OnSecondaryPress(@ParitySecondary)
        .OnMiddlePress(@ParityMiddle)
        .OnHoverChange(@ParityHoverChange)
        .OnPointerMove(@ParityMove)
    )
    .Child(LuniEl.Key('dragbox').Size(120.0, 30.0).Fill(Oklch(0.5, 0.1, 140.0)).OnDrag(@ParityDrag))
    .Child(KitRadioItem('rad1', 'Option B', S^.RadioIdx = 1, True, @ParityRadio1))
    .Child(Scr);
end;

procedure TestRichEventsClipboardAndKitParity;
var
  St: TEvParityState;
  RT: TLuniRuntime;
  TX, TY, DX, DY, RX, RY, SX, SY: Single;
  Ev: TLuniKeyEvent;
begin
  FillChar(St, SizeOf(St), 0);
  St.Edit := TLuniTextEdit.Create('Rune to Pascal');
  ClipboardSetUseMemory(True);
  ClipboardClearMemory;
  RT := TLuniRuntime.Create(@St, @EvParityView, 260.0, 240.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(RT.Find('target', TX, TY), 'target findable');
    RT.PointerMove(TX, TY);
    RT.Frame(0.0);
    Check(St.HoverOnCount = 1, 'OnHoverChange must fire when entering target');
    Check(St.MoveCount >= 1, 'OnPointerMove must fire on PointerMove');
    RT.PointerMove(250.0, 230.0);
    RT.Frame(0.0);
    Check(St.HoverOffCount = 1, 'OnHoverChange must fire when leaving target');

    { Double-press }
    RT.PointerDown(TX, TY, pbPrimary);
    RT.PointerUp(TX, TY, pbPrimary);
    RT.Frame(0.1);
    RT.PointerDown(TX, TY, pbPrimary);
    RT.PointerUp(TX, TY, pbPrimary);
    RT.Frame(0.0);
    Check(St.DoubleClicks = 1, 'OnDoublePress must fire on second click within 400ms');
    Check(St.AnyPressCount = 2, 'OnAnyPress must observe both primary presses');

    { Secondary & Middle click }
    RT.PointerDown(TX, TY, pbSecondary);
    RT.PointerUp(TX, TY, pbSecondary);
    RT.Frame(0.0);
    Check(St.SecondaryClicks = 1, 'OnSecondaryPress must fire on pbSecondary');
    RT.PointerDown(TX, TY, pbMiddle);
    RT.PointerUp(TX, TY, pbMiddle);
    RT.Frame(0.0);
    Check(St.MiddleClicks = 1, 'OnMiddlePress must fire on pbMiddle');

    { Escape cancels active OnDrag }
    Check(RT.Find('dragbox', DX, DY), 'dragbox findable');
    RT.PointerDown(DX, DY, pbPrimary);
    RT.PointerMove(DX + 15.0, DY);
    Ev := Default(TLuniKeyEvent);
    Ev.Code := lkEscape;
    Check(RT.KeyDown(Ev), 'Escape must cancel active drag');
    Check(St.DragCancelled and St.DragEscaped, 'Drag.Cancelled and Drag.Escaped must be True');

    { Scroll offset callback }
    Check(RT.Find('scr_ev', SX, SY), 'scr_ev findable');
    RT.PointerWheel(SX, SY, 0.0, -1.0);
    Check(St.ScrollCallbacks = 1, 'OnScrollOffset must fire on wheel scroll');

    { KitRadioItem toggle }
    Check(RT.Find('rad1', RX, RY), 'rad1 findable');
    RT.PointerDown(RX, RY, pbPrimary);
    RT.PointerUp(RX, RY, pbPrimary);
    RT.Frame(0.0);
    Check(St.RadioIdx = 1, 'KitRadioItem click must invoke OnSelect');

    { Clipboard Ctrl+A / Ctrl+C / Ctrl+V + OnPaste }
    Ev := Default(TLuniKeyEvent); Ev.Code := lkChar; Ev.Ctrl := True; Ev.Text := 'a';
    ApplyKeyToTextEdit(St.Edit, Ev);
    Ev.Text := 'c';
    ApplyKeyToTextEdit(St.Edit, Ev);
    Check(ClipboardReadText = 'Rune to Pascal', 'Ctrl+C must copy to memory clipboard');
    St.Edit.Select(Length(St.Edit.Text), Length(St.Edit.Text));
    Ev.Text := 'v';
    ApplyKeyToTextEdit(St.Edit, Ev);
    Check(St.Edit.Text = 'Rune to PascalRune to Pascal', 'Ctrl+V must paste from clipboard');

    RT.SetFocus('');
    Ev := Default(TLuniKeyEvent); Ev.Code := lkChar; Ev.Ctrl := True; Ev.Text := 'v';
    Check(RT.KeyDown(Ev), 'Ctrl+V without focused text edit must invoke OnPaste');
    RT.Frame(0.0);
    Check(St.Pasted = 'Rune to Pascal', 'OnPaste must receive clipboard text');

    WriteLn('[PASS] Rich pointer/hover/drag-Escape events, clipboard Ctrl+C/V, OnPaste & KitRadioItem');
  finally
    RT.Free;
    St.Edit.Free;
  end;
end;

type
  PParity2State = ^TParity2State;
  TParity2State = record
    Expanded: Boolean;
    AccordionOpen: Boolean;
    SegmentIdx: Integer;
    ShowModal: Boolean;
    BgClicks: Integer;
    ModalConfirmClicks: Integer;
    ModalEscapes: Integer;
    ToastAlpha: TLiveFloat;
    ToastOffsetY: TLiveFloat;
  end;

procedure OnParity2Seg0(StatePtr: Pointer);
begin
  PParity2State(StatePtr)^.SegmentIdx := 0;
end;

procedure OnParity2Seg1(StatePtr: Pointer);
begin
  PParity2State(StatePtr)^.SegmentIdx := 1;
end;

procedure OnParity2Seg2(StatePtr: Pointer);
begin
  PParity2State(StatePtr)^.SegmentIdx := 2;
end;

procedure OnParity2BgPress(StatePtr: Pointer);
begin
  Inc(PParity2State(StatePtr)^.BgClicks);
end;

procedure OnParity2AccordionToggle(StatePtr: Pointer);
begin
  PParity2State(StatePtr)^.AccordionOpen := not PParity2State(StatePtr)^.AccordionOpen;
end;

procedure OnParity2ModalCancel(StatePtr: Pointer);
begin
  PParity2State(StatePtr)^.ShowModal := False;
end;

procedure OnParity2ModalConfirm(StatePtr: Pointer);
begin
  Inc(PParity2State(StatePtr)^.ModalConfirmClicks);
  PParity2State(StatePtr)^.ShowModal := False;
end;

procedure OnParity2ModalEscape(StatePtr: Pointer; var Tx: TLuniTx);
begin
  Inc(PParity2State(StatePtr)^.ModalEscapes);
  PParity2State(StatePtr)^.ShowModal := False;
  TxAnimated(Tx);
end;

function Parity2View(StatePtr: Pointer): TEl;
var
  S: PParity2State;
  WrapRow, GridRow, HeroEl, RootCol: TEl;
begin
  S := PParity2State(StatePtr);

  WrapRow := LuniRow.Key('wraprow').W(220.0).Gap(10.0).WrapFlex
    .Child(LuniEl.Key('w0').Size(100.0, 20.0).Fill(COLOR_WHITE))
    .Child(LuniEl.Key('w1').Size(100.0, 20.0).Fill(COLOR_WHITE))
    .Child(LuniEl.Key('w2').Size(100.0, 20.0).Fill(COLOR_WHITE))
    .Child(LuniEl.Key('w3').Size(100.0, 20.0).Fill(COLOR_WHITE));

  GridRow := LuniRow.Key('gridrow').W(320.0).Gap(10.0).EqualColumns(3)
    .Child(LuniEl.Key('g0').H(24.0).Fill(COLOR_WHITE))
    .Child(LuniEl.Key('g1').H(24.0).Fill(COLOR_WHITE))
    .Child(LuniEl.Key('g2').H(24.0).Fill(COLOR_WHITE));

  if S^.Expanded then
    HeroEl := LuniEl.Key('card_b').Matched('hero').Size(220.0, 120.0)
      .Radius(12.0).Fill(Oklch(0.65, 0.15, 250.0)).Motion(SpringSnappy)
  else
    HeroEl := LuniEl.Key('pill_a').Matched('hero').Size(60.0, 24.0)
      .Radius(12.0).Fill(Oklch(0.65, 0.15, 250.0)).Motion(SpringSnappy);

  RootCol := LuniCol.WFull.HFull.Padding(12.0).Gap(8.0).Fill(TokTheme(True).Bg)
    .Child(
      LuniEl.Key('bg_btn').Size(120.0, 32.0).Fill(TokAccent(0, True))
        .OnPress(@OnParity2BgPress)
    )
    .Child(WrapRow)
    .Child(GridRow)
    .Child(HeroEl)
    .Child(
      KitSegmented('seg', ['Day', 'Week', 'Month'], S^.SegmentIdx, True,
        [@OnParity2Seg0, @OnParity2Seg1, @OnParity2Seg2])
    )
    .Child(
      KitAccordion('acc', 'Details', S^.AccordionOpen, True, @OnParity2AccordionToggle,
        LuniText('Accordion body text').Key('acc_text'))
    )
    .Child(
      KitToast('toast', 'Saved changes', 2, True, @S^.ToastAlpha, @S^.ToastOffsetY)
    );

  if S^.ShowModal then
    RootCol.Child(
      KitDialog('dlg', 'Confirm Action', 'Proceed with update?', True,
        @OnParity2ModalCancel, @OnParity2ModalConfirm, @OnParity2ModalEscape)
    );

  Result := RootCol;
end;

function GrowthStackView(StatePtr: Pointer): TEl;
var
  S: PGrowthRowSt;
begin
  S := PGrowthRowSt(StatePtr);
  Result := LuniCol.Key('gstack').WFull.HFull.GrowthStack.Gap(4.0).Padding(8.0)
    .Fill(Oklch(0.18, 0.02, 260.0))
    .Child(LuniEl.Key('grow_row').WFull.H(S^.TargetH).Streaming.Fill(Oklch(0.55, 0.12, 250.0)));
end;

function TestMarkPresent(const Marks: TMarkStampArray; const Name: string): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Marks) do
    if Marks[I].Name = Name then
      Exit(True);
  Result := False;
end;

procedure TestGrowthStackStreamingRuntime;
var
  St: TGrowthRowSt;
  RT: TLuniRuntime;
  R: TRectLuni;
  GRow: luni_core_growth.TGrowTrack;
  H0, HMid, HEnd: Single;
  ClipY1: Single;
  I: Integer;
  SawMask, ClipOk: Boolean;
begin
  St.TargetH := 24.0;
  RT := TLuniRuntime.Create(@St, @GrowthStackView, 160.0, 120.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(RT.Presented('grow_row', R), 'growth row must be presented');
    H0 := R.H;
    St.TargetH := 88.0;
    RT.MarkDirty;
    RT.Frame(0.0);
    Check(RT.Presented('grow_row', R), 'growth row after retarget');
    Check(R.H < 88.0, 'presented height should start below target after retarget');
    HMid := R.H;
    SawMask := False;
    ClipOk := False;
    for I := 1 to 90 do
    begin
      RT.Frame(1.0 / 60.0);
      if RT.RowGrowTrack('grow_row', GRow) and (GRow.Mask > 0.05) then
      begin
        SawMask := True;
        if RT.Presented('grow_row', R) then
        begin
          ClipY1 := GrowthRowFeatherClipY1(GRow, R.Y, R.H, R.Y + R.H);
          if ClipY1 < R.Y + R.H - 0.01 then
            ClipOk := True;
        end;
      end;
    end;
    Check(RT.Presented('grow_row', R), 'growth row after frames');
    HEnd := R.H;
    Check(HEnd > HMid, Format('row height must grow: %.2f -> %.2f', [HMid, HEnd]));
    Check(Abs(HEnd - 88.0) < 2.0, Format('row should settle near target: got %.2f', [HEnd]));
    Check(H0 >= 20.0, 'initial row height should match layout');
    Check(SawMask, 'streaming row should develop feather mask while climbing');
    Check(ClipOk, 'feather clip must inset bottom while mask is active');
  finally
    RT.Free;
  end;
  WriteLn('[PASS] Growth stack streaming row (GrowTrack in runtime Frame)');
end;

procedure TestRuntimeLaunchMarks;
var
  St: TGrowthRowSt;
  RT: TLuniRuntime;
  L: TMarkStampArray;
begin
  MarksResetForProbe;
  St.TargetH := 40.0;
  RT := TLuniRuntime.Create(@St, @GrowthStackView, 120.0, 80.0, DefaultEnv);
  try
    RT.Frame(0.0);
    L := MarksList;
    Check(TestMarkPresent(L, 'frame.first.on_display'), 'first presented frame records on_display');
    Check(TestMarkPresent(L, 'frame.first.presented'), 'first presented frame records presented');
  finally
    RT.Free;
  end;
  WriteLn('[PASS] Runtime Frame records launch marks');
end;

procedure TestBidiDirectionAndLiveFloat;
var
  HasStrong: Boolean;
  Dir: TLuniDirection;
  Flow: TLuniFlow;
  Ranges: TParagraphRangeArray;
  LF: TLiveFloat;
  LiveGrow: luni_core_live.TGrowTrack;
  TS: TLuniTextSystem;
begin
  Dir := FirstStrongDirection('hello world', False, HasStrong);
  Check((Dir = ldLtr) and HasStrong, 'Latin text must detect ldLtr');

  { UTF-8 Arabic "marhaba" }
  Dir := FirstStrongDirection(#$D9#$85#$D8#$B1#$D8#$AD#$D8#$A8#$D8#$A7, False, HasStrong);
  Check((Dir = ldRtl) and HasStrong, 'Arabic text must detect ldRtl');

  Dir := FirstStrongDirection('12345 !!!', False, HasStrong);
  Check((Dir = ldLtr) and (not HasStrong), 'Neutral-only text must return fallback ldLtr with HasStrong=False');

  { FSI (#226#129#166) RTL PDI (#226#129#169) followed by Latin }
  Dir := FirstStrongDirection(#$E2#$81#$A6#$D9#$85#$D8#$B1#$E2#$81#$A9'ok', False, HasStrong);
  Check((Dir = ldLtr) and HasStrong, 'FSI/PDI isolate must skip enclosed RTL runs');

  Flow := ResolveParagraphFlow(#$D7#$A9#$D7#$9C#$D7#$95#$D7#$9D, lfLtr);
  Check(Flow = lfRtl, 'Hebrew paragraph must resolve lfRtl');

  Ranges := SplitParagraphRanges('a'#10'b'#13#10'c');
  Check(Length(Ranges) = 3, 'SplitParagraphRanges must split LF and CRLF into 3 lines');

  LF := LiveFloatNew(1.0, 0.20);
  LiveFloatSet(LF, 0.0);
  Check(LF.Dirty, 'LiveFloatSet to new target must mark Dirty');
  Check(LiveFloatStep(LF, 0.05), 'LiveFloatStep mid-transition must return True');
  Check((LiveFloatGet(LF) > 0.01) and (LiveFloatGet(LF) < 0.99), 'LiveFloat must interpolate smoothly');
  while LiveFloatStep(LF, 0.05) do ;
  Check((Abs(LiveFloatGet(LF)) < 0.001) and (not LF.Dirty), 'LiveFloat must settle to target');

  LiveGrow := luni_core_live.GrowTrackNew(0.0);
  luni_core_live.GrowTrackRetarget(LiveGrow, 100.0);
  while luni_core_live.GrowTrackStep(LiveGrow, 0.05, 0.25) do ;
  Check(Abs(LiveGrow.Height - 100.0) < 0.1, 'GrowTrack must reach retargeted height');

  TS := TLuniTextSystem.Create;
  try
    Check(TS.HasHarfBuzz, 'TLuniTextSystem must detect libharfbuzz.so.0 on Linux host');
    Check(TS.HarfBuzzVersion <> '', 'TLuniTextSystem must read HarfBuzz version string');
  finally
    TS.Free;
  end;

  WriteLn('[PASS] BiDi direction/isolates, TLiveFloat/TGrowTrack & HarfBuzz probe');
end;

procedure TestFlexWrapGridAndMatchedModalLiveKit;
var
  St: TParity2State;
  RT: TLuniRuntime;
  R0, R2, G0, G1, G2, HeroR, LayoutR: TRectLuni;
  CX, CY, AlphaBefore: Single;
  InstCount: Integer;
  Ev: TLuniKeyEvent;
  Ctx: TLuniCx;
begin
  St := Default(TParity2State);
  St.ToastAlpha := LiveFloatNew(0.25, 0.20);
  St.ToastOffsetY := LiveFloatNew(12.0, 0.20);

  RT := TLuniRuntime.Create(@St, @Parity2View, 640.0, 520.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Ctx := RT.Cx;
    Check((Ctx.ViewportW = 640.0) and (Ctx.ViewportH = 520.0), 'RT.Cx must expose viewport metrics');

    { FlexWrap verification }
    Check(RT.FindLayout('w0', R0) and RT.FindLayout('w2', R2), 'wrap children layout present');
    Check(R2.Y > R0.Y + 10.0, 'WrapFlex must move overflowing child onto next row');
    Check(Abs(R2.X - R0.X) < 0.5, 'Wrapped child must align with row start X');

    { EqualColumns grid verification: (320 - 2*10) / 3 = 100 }
    Check(RT.FindLayout('g0', G0) and RT.FindLayout('g1', G1) and RT.FindLayout('g2', G2), 'grid layout');
    Check((Abs(G0.W - 100.0) < 0.5) and (Abs(G1.W - 100.0) < 0.5) and (Abs(G2.W - 100.0) < 0.5),
      'EqualColumns(3) must divide width minus gaps equally');
    Check(Abs(G1.X - (G0.X + 110.0)) < 0.5, 'EqualColumns grid children must advance by col+gap');

    { Matched geometry flight across commit }
    St.Expanded := True;
    RT.MarkDirty;
    RT.Frame(0.01);
    Check(RT.Presented('card_b', HeroR), 'Matched card_b must be presented immediately');
    Check(Abs(HeroR.W - 60.0) < 0.5,
      'Matched element must start at previous pill_a width (60) at commit');
    RT.Frame(0.02);
    Check(RT.Presented('card_b', HeroR) and (HeroR.W > 60.5) and (HeroR.W < 219.0),
      'Matched element must animate from pill_a width (60) toward card_b (220)');
    RT.Frame(1.0);
    Check(RT.Presented('card_b', HeroR) and (Abs(HeroR.W - 220.0) < 1.0),
      'Matched element must settle at new width 220');

    { Zero-rebuild TLiveFloat animation in runtime }
    LiveFloatSet(St.ToastAlpha, 1.0);
    AlphaBefore := LiveFloatGet(St.ToastAlpha);
    RT.Frame(0.05);
    Check(LiveFloatGet(St.ToastAlpha) > AlphaBefore,
      'RT.Frame must step LiveOpacity without requiring tree rebuild');
    InstCount := Length(RT.Instances);
    Check(InstCount > 0, 'Live runtime frame must produce render instances');

    { KitSegmented & KitAccordion interaction }
    Check(RT.Find('seg.2', CX, CY), 'KitSegmented item 2 findable');
    RT.PointerDown(CX, CY, pbPrimary);
    RT.PointerUp(CX, CY, pbPrimary);
    RT.Frame(0.0);
    Check(St.SegmentIdx = 2, 'Clicking KitSegmented item 2 must update selection');

    Check(RT.Find('acc.header', CX, CY), 'KitAccordion header findable');
    RT.PointerDown(CX, CY, pbPrimary);
    RT.PointerUp(CX, CY, pbPrimary);
    RT.Frame(0.0);
    Check(St.AccordionOpen and RT.FindLayout('acc_text', LayoutR),
      'Clicking KitAccordion header must expand body content');

    { Modal subtree hit isolation + OnEscape dispatch }
    St.ShowModal := True;
    RT.MarkDirty;
    RT.Frame(0.0);
    Check(RT.Find('bg_btn', CX, CY), 'background button visually present behind modal');
    RT.PointerDown(CX, CY, pbPrimary);
    RT.PointerUp(CX, CY, pbPrimary);
    RT.Frame(0.0);
    Check(St.BgClicks = 0, 'Modal overlay must block pointer clicks to underlying nodes');

    Ev := Default(TLuniKeyEvent);
    Ev.Code := lkEscape;
    Check(RT.KeyDown(Ev), 'Escape key must invoke KitDialog OnEscape handler');
    RT.Frame(0.0);
    Check((St.ModalEscapes = 1) and (not St.ShowModal),
      'OnEscape must increment count and close modal');

    RT.PointerDown(CX, CY, pbPrimary);
    RT.PointerUp(CX, CY, pbPrimary);
    RT.Frame(0.0);
    Check(St.BgClicks = 1, 'Background button must become clickable again after modal closes');

    WriteLn('[PASS] FlexWrap, EqualColumns, Matched flight, LiveFloat, Modal/OnEscape & new Kit widgets');
  finally
    RT.Free;
  end;
end;

procedure TestCoreGradientPrefsTrackedAndKeyframes;
var
  Grad: TLuniGradient;
  V4: TVec4f;
  Dirs: TAppDirs;
  Prefs, Prefs2: TPrefsStore;
  TmpPrefs: string;
  FTracked: TTrackedFloat;
  Deps: TRegionDeps;
  Lat: TLatestStamp;
  SeenVer: QWord;
  LatOut: string;
  Tr: TKeyframeTrack;
begin
  Grad := GradientHorizontal(LuniRgba(1.0, 0.0, 0.0, 1.0), LuniRgba(0.0, 0.0, 1.0, 0.0));
  V4 := GradientSample(Grad, 0.5, False);
  Check((Abs(V4[0] - 0.5) < 1e-4) and (Abs(V4[3] - 0.5) < 1e-4),
    'Premultiplied transparent gradient sample must interpolate without dark fringe');

  Dirs := ResolveRootedDirs('/tmp/luni_dirs', 'com.luni.demo');
  Check(Dirs.IsRooted and (Pos('com.luni.demo', Dirs.ConfigDir) > 0),
    'ResolveRootedDirs must scope folders under root');

  TmpPrefs := '/tmp/luni_test_prefs.json';
  if FileExists(TmpPrefs) then DeleteFile(TmpPrefs);
  Prefs := TPrefsStore.Create(TmpPrefs);
  try
    Prefs.SetString('theme', 'dark');
    Prefs.SetInt('font_size', 15);
    Prefs.SetBool('wrap', True);
    Prefs.Save;
  finally
    Prefs.Free;
  end;

  Prefs2 := TPrefsStore.Create(TmpPrefs);
  try
    Check((Prefs2.GetString('theme') = 'dark') and (Prefs2.GetInt('font_size') = 15) and Prefs2.GetBool('wrap'),
      'TPrefsStore must persist JSON values across reload');
  finally
    Prefs2.Free;
    if FileExists(TmpPrefs) then DeleteFile(TmpPrefs);
  end;

  FTracked := TrackedFloatNew(10.0);
  BeginRegionRecord;
  Check(Abs(TrackedFloatGet(FTracked) - 10.0) < 1e-5, 'TrackedFloatGet reads value');
  Deps := EndRegionRecord;
  Check(RegionDepsUnchanged(Deps), 'Region deps unchanged before write');
  TrackedFloatSet(FTracked, 25.0);
  Check(not RegionDepsUnchanged(Deps), 'Region deps must invalidate after TrackedFloatSet');

  Lat := LatestNew('v1');
  SeenVer := 0;
  Check(LatestPoll(Lat, SeenVer, LatOut) and (LatOut = 'v1'), 'LatestPoll returns initial publish');
  Check(not LatestPoll(Lat, SeenVer, LatOut), 'LatestPoll returns False until next publish');
  LatestPublish(Lat, 'v2');
  Check(LatestPoll(Lat, SeenVer, LatOut) and (LatOut = 'v2'), 'LatestPoll observes v2');

  Tr := KeyframeTrackNew;
  Tr.Delay := 0.5;
  KeyframeAddMove(Tr, 40.0);
  KeyframeAddLinear(Tr, 140.0, 1.0);
  Check(Abs(KeyframeEvaluate(Tr, 0.0, 0.2) - 0.0) < 1e-4, 'Keyframe delay holds initial value');
  Check(Abs(KeyframeEvaluate(Tr, 0.0, 1.0) - 90.0) < 1e-4, 'Keyframe move+linear evaluates halfway');
  Check(Abs(StaggerDelay(4, 0.05) - 0.2) < 1e-5, 'StaggerDelay computes index offset');

  WriteLn('[PASS] Gradients, AppDirs/Prefs, Tracked/Latest regions & Keyframes/Stagger');
end;

procedure TestHarfBuzzHighlightsSpellAndVulkan;
var
  TS: TLuniTextSystem;
  PT: TPositionedText;
  CaretPos: Integer;
  Spans: THighlightSpanArray;
  InBlk: Boolean;
  Spell: TLuniSpellChecker;
  BadWords: TSpellSpanArray;
  Sug: TStringArray;
  Vk: TVkProbeInfo;
begin
  TS := TLuniTextSystem.Create;
  try
    Check(TS.HarfBuzzShapingReady, 'HarfBuzz dynamic shaping pipeline must bind all symbols');
    PT := TS.LayoutPositioned('Hello World!', TypeBody, 1.0);
    Check(Length(PT.Glyphs) >= 10, 'HarfBuzz shaping must position non-space glyphs');
    CaretPos := TS.CaretOffsetAtX('Hello', TypeBody, 0.0, 1.0);
    Check(CaretPos = 0, 'CaretOffsetAtX(0) must return offset 0');
    CaretPos := TS.CaretOffsetAtX('Hello', TypeBody, 1000.0, 1.0);
    Check(CaretPos = 5, 'CaretOffsetAtX past end must return string length');
  finally
    TS.Free;
  end;

  InBlk := False;
  Spans := HighlightLine('function Hello: Integer; // greet', DetectHighlightLang('demo.pas'), InBlk);
  Check((Length(Spans) >= 4) and (Spans[0].Role = hrKeyword) and
        (Spans[High(Spans)].Role = hrComment),
    'HighlightLine must classify Pascal keywords and trailing comments');

  Spell := TLuniSpellChecker.Create('en_US');
  try
    Check(Spell.HunspellReady, 'Hunspell must load en_US dictionary on Linux host');
    Check(Spell.CheckWord('window') and (not Spell.CheckWord('windwowzz')),
      'Hunspell CheckWord must distinguish valid vs misspelled words');
    Sug := Spell.Suggest('wondow', 5);
    Check(Length(Sug) > 0, 'Hunspell Suggest must return candidate corrections');
    Spell.AddCustomWord('LuniUI');
    BadWords := Spell.CheckText('LuniUI windwowzz okkxyz');
    Check(Length(BadWords) >= 2, 'CheckText must skip custom words and flag misspelled words');
  finally
    Spell.Free;
  end;

  Vk := ProbeVulkanCapability;
  Check(Vk.Available and (Vk.MajorVersion >= 1), 'ProbeVulkanCapability must detect Vulkan 1.x loader');

  WriteLn('[PASS] Live HarfBuzz shaping, Syntax Highlights, Hunspell spellcheck & Vulkan probe (',
    FormatVulkanVersion(Vk), ')');
end;

type
  PRichKitState = ^TRichKitState;
  TRichKitState = record
    SelectOpen: Boolean;
    SelectedOpt: string;
    Reg: TKnobRegistry;
    MermaidSrc: string;
    FxPix: TLuniPixels;
  end;

procedure OnRichSelectToggle(StatePtr: Pointer);
begin
  PRichKitState(StatePtr)^.SelectOpen := not PRichKitState(StatePtr)^.SelectOpen;
end;

procedure OnRichPickB(StatePtr: Pointer);
begin
  PRichKitState(StatePtr)^.SelectedOpt := 'Option B';
  PRichKitState(StatePtr)^.SelectOpen := False;
end;

function RichKitView(StatePtr: Pointer): TEl;
var
  S: PRichKitState;
  Rows: array[0..1] of TStringArray;
begin
  S := PRichKitState(StatePtr);
  SetLength(Rows[0], 2); Rows[0][0] := 'Alpha'; Rows[0][1] := 'OK';
  SetLength(Rows[1], 2); Rows[1][0] := 'Beta';  Rows[1][1] := 'Done';

  Result := LuniCol.WFull.HFull.Padding(12.0).Gap(8.0).Fill(TokTheme(True).Bg)
    .Child(LuniPixels(S^.FxPix).Key('fx').Size(64.0, 32.0))
    .Child(KitSelect('sel', S^.SelectedOpt, S^.SelectOpen, True, @OnRichSelectToggle,
      ['Option A', 'Option B'], [nil, @OnRichPickB]))
    .Child(KitTable('tbl', ['Name', 'Status'], Rows, True))
    .Child(KitBarChart('chart', [10.0, 25.0, 15.0], ['Q1', 'Q2', 'Q3'], 220.0, 96.0, True))
    .Child(KitCodeView('code', 'function Sum(A: Integer): Integer;', hlPascal, True))
    .Child(KitSplitDiff('diff', ['old line'], ['new line'], True))
    .Child(KitMarkdownView('md', '# Title' + LineEnding + '> Note', True))
    .Child(KitMermaidView('mmd', S^.MermaidSrc, 260.0, 120.0, True))
    .Child(KitKnobsPanel('knobs', S^.Reg, True))
    .Child(KitTooltip('Helpful hint', True));
end;

procedure TestFxMermaidI18nNotifyPerfMediaKnobsAndRichKit;
var
  Cat: Ti18nCatalog;
  NQ: TLuniNotifyQueue;
  PM: TPerfMonitor;
  Snap: TPerfSnapshot;
  Aud: TLuniAudioDevice;
  ToneSpec: TPcmToneSpec;
  Samples: TSingleArray;
  St: TRichKitState;
  RT: TLuniRuntime;
  CX, CY: Single;
  R: TRectLuni;
begin
  Cat := Ti18nCatalog.Create('pt-BR', 'en');
  try
    Cat.AddTranslation('en', 'greet', 'Hello {name}');
    Cat.AddTranslation('pt-BR', 'greet', 'Ola {name}');
    Cat.AddPlural('pt-BR', 'files', pcOne, '{n} arquivo');
    Cat.AddPlural('pt-BR', 'files', pcOther, '{n} arquivos');
    Check(Cat.Tr('greet', ['name'], ['Luni']) = 'Ola Luni', 'i18n catalog lookup');
    Check(Cat.TrPlural('files', 1, ['n'], ['1']) = '1 arquivo', 'i18n pt-BR singular for 1');
    Check(Cat.TrPlural('files', 3, ['n'], ['3']) = '3 arquivos', 'i18n pt-BR plural for 3');
  finally
    Cat.Free;
  end;

  NQ := TLuniNotifyQueue.Create;
  try
    NQ.Push('Build', 'All checks passed', 1.0, 0);
    Check(NQ.ActiveCount = 1, 'NotifyQueue stores pushed toast');
    NQ.Step(0.5);
    Check(NQ.ActiveCount = 1, 'NotifyQueue keeps toast before TTL');
    NQ.Step(0.6);
    Check(NQ.ActiveCount = 0, 'NotifyQueue expires toast after TTL');
  finally
    NQ.Free;
  end;

  PM := TPerfMonitor.Create(33.3);
  try
    PM.RecordFrameMs(8.0);
    PM.RecordFrameMs(16.0);
    PM.RecordFrameMs(40.0);
    Snap := PM.Snapshot;
    Check((Snap.SampleCount = 3) and (Snap.StallCount = 1) and (Snap.RssBytes > 0),
      'TPerfMonitor tracks frame stats, stalls, and Linux /proc/self/statm RSS');
  finally
    PM.Free;
  end;

  Aud := TLuniAudioDevice.Create;
  try
    Check(Aud.Ready, 'TLuniAudioDevice must detect PipeWire or PulseAudio on Linux host');
  finally
    Aud.Free;
  end;
  ToneSpec.SampleRate := 48000;
  ToneSpec.Channels := 2;
  ToneSpec.FreqHz := 440.0;
  ToneSpec.DurationSec := 0.05;
  ToneSpec.Gain := 0.25;
  Samples := SynthesizeSinePcm(ToneSpec);
  Check(Length(Samples) = 4800, 'SynthesizeSinePcm emits expected stereo frame samples');

  St.SelectOpen := False;
  St.SelectedOpt := 'Option A';
  St.Reg := TKnobRegistry.Create;
  St.Reg.RegisterFloat('spring_bounce', 0.25, 0.0, 1.0);
  St.Reg.RegisterBool('dark_mode', True);
  St.MermaidSrc := 'flowchart LR' + LineEnding + 'A[Input] --> B[Render]' + LineEnding + 'B --> C[Present]';
  St.FxPix := RenderFxPixels(32, 32, 0.5, fxAurora, TokAccent(0, True), Oklch(0.2, 0.05, 250.0));

  RT := TLuniRuntime.Create(@St, @RichKitView, 680.0, 720.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(RT.FindLayout('mmd', R) and (R.W = 260.0), 'KitMermaidView must lay out Mermaid shape');
    Check(RT.Find('sel.trigger', CX, CY), 'KitSelect trigger findable');
    RT.PointerDown(CX, CY, pbPrimary);
    RT.PointerUp(CX, CY, pbPrimary);
    RT.Frame(0.0);
    Check(St.SelectOpen and RT.Find('sel.opt.1', CX, CY), 'Clicking KitSelect opens option list');
    RT.PointerDown(CX, CY, pbPrimary);
    RT.PointerUp(CX, CY, pbPrimary);
    RT.Frame(0.0);
    Check((not St.SelectOpen) and (St.SelectedOpt = 'Option B'),
      'Selecting option in KitSelect updates state and closes dropdown');
  finally
    RT.Free;
    St.Reg.Free;
  end;

  WriteLn('[PASS] FX pixels, Mermaid diagrams, i18n, Notify, Perf, Media audio, Knobs & Rich Kit');
end;

type
  PLayerGridState = ^TLayerGridState;
  TLayerGridState = record
    Shp: TShape;
    DroppedCount: Integer;
    FirstDropped: string;
  end;

procedure OnTestFileDrop(StatePtr: Pointer; const Files: TStringArray; var Tx: TLuniTx);
begin
  PLayerGridState(StatePtr)^.DroppedCount := Length(Files);
  if Length(Files) > 0 then
    PLayerGridState(StatePtr)^.FirstDropped := Files[0];
  TxInstant(Tx);
end;

function ColorMatrixPaintView(StatePtr: Pointer): TEl;
begin
  Result := LuniEl.Key('cm').Size(16.0, 16.0).Fill(LuniRgba(0.0, 1.0, 0.0, 1.0)).Saturate(0.0);
end;

function ColorMatrixInheritView(StatePtr: Pointer): TEl;
begin
  Result := LuniCol.WFull.HFull.Fill(COLOR_BLACK).Gap(8.0).Padding(8.0)
    .Child(
      LuniCol.Key('parent').Sepia(1.0).Gap(4.0).Padding(4.0)
        .Child(LuniEl.Key('inherited').Size(24.0, 24.0).Fill(LuniRgba(1.0, 0.0, 0.0, 1.0)))
        .Child(LuniEl.Key('own').Size(24.0, 24.0).Fill(LuniRgba(0.0, 1.0, 0.0, 1.0))
          .ColorMatrix(ColorMatrixInvert(1.0)))
    );
end;

procedure ExpectedFilteredRgb8(const M: TColorMatrix; R, G, B: Single;
  out OutR, OutG, OutB: Byte);
var
  P: TColorPort;
begin
  P.R := R;
  P.G := G;
  P.B := B;
  P.A := 1.0;
  P := ColorMatrixApplyColor(M, P);
  OutR := Round(SrgbEncode(P.R) * 255.0);
  OutG := Round(SrgbEncode(P.G) * 255.0);
  OutB := Round(SrgbEncode(P.B) * 255.0);
end;

procedure TestElColorMatrixInherit;
var
  RT: TLuniRuntime;
  FB: TLuniFramebuffer;
  Sc: Single;
  RInh, GInh, BInh, ROwn, GOwn, BOwn, RExp, GExp, BExp: Byte;
  MChild, MRed: TColorMatrix;
  CX, CY: Integer;
  R: TRectLuni;
begin
  RT := TLuniRuntime.Create(nil, @ColorMatrixInheritView, 80.0, 48.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(RT.FindLayout('inherited', R), 'inherit layout');
    Sc := RT.Env.Scale;
    FB := CreateFramebuffer(Round(80 * Sc), Round(48 * Sc));
    RasterizeInstancesWithAtlases(FB, RT.Instances, RT.TextSystem, RT.ImageAtlas);

    MRed := ColorMatrixSepia(1.0);
    ExpectedFilteredRgb8(MRed, 1.0, 0.0, 0.0, RExp, GExp, BExp);
    CX := Round((R.X + R.W * 0.5) * Sc);
    CY := Round((R.Y + R.H * 0.5) * Sc);
    RInh := FB.Pixels[(CY * FB.Width + CX) * 4];
    GInh := FB.Pixels[(CY * FB.Width + CX) * 4 + 1];
    BInh := FB.Pixels[(CY * FB.Width + CX) * 4 + 2];
    Check((Abs(RInh - RExp) < 12) and (Abs(GInh - GExp) < 12) and (Abs(BInh - BExp) < 12),
      'ancestor sepia must inherit to child fill');

    Check(RT.FindLayout('own', R), 'own+inherit layout');
    MChild := ColorMatrixThen(ColorMatrixInvert(1.0), ColorMatrixSepia(1.0));
    ExpectedFilteredRgb8(MChild, 0.0, 1.0, 0.0, RExp, GExp, BExp);
    CX := Round((R.X + R.W * 0.5) * Sc);
    CY := Round((R.Y + R.H * 0.5) * Sc);
    ROwn := FB.Pixels[(CY * FB.Width + CX) * 4];
    GOwn := FB.Pixels[(CY * FB.Width + CX) * 4 + 1];
    BOwn := FB.Pixels[(CY * FB.Width + CX) * 4 + 2];
    Check((Abs(ROwn - RExp) < 12) and (Abs(GOwn - GExp) < 12) and (Abs(BOwn - BExp) < 12),
      'child matrix must compose child.then(ancestor) on fill');
  finally
    RT.Free;
  end;
end;

procedure TestElColorMatrixPaint;
var
  RT: TLuniRuntime;
  FB: TLuniFramebuffer;
  Sc: Single;
  CX, CY: Integer;
  Ar, Ag, Ab, ExpR, ExpG, ExpB: Byte;
  Err: string;
  SnapPath: string;
begin
  RT := TLuniRuntime.Create(nil, @ColorMatrixPaintView, 16.0, 16.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Sc := RT.Env.Scale;
    FB := CreateFramebuffer(Round(16 * Sc), Round(16 * Sc));
    RasterizeInstancesWithAtlases(FB, RT.Instances, RT.TextSystem, RT.ImageAtlas);
    CX := Round(8 * Sc);
    CY := Round(8 * Sc);
    Ar := FB.Pixels[(CY * FB.Width + CX) * 4];
    Ag := FB.Pixels[(CY * FB.Width + CX) * 4 + 1];
    Ab := FB.Pixels[(CY * FB.Width + CX) * 4 + 2];
    ExpectedFilteredRgb8(ColorMatrixSaturate(0.0), 0.0, 1.0, 0.0, ExpR, ExpG, ExpB);
    Check((Abs(Ar - ExpR) < 10) and (Abs(Ag - ExpG) < 10) and (Abs(Ab - ExpB) < 10),
      'TEl.Saturate(0) must desaturate solid fill at CPU rasterize');

    if LuniGpuHeadlessSnapAvailable then
    begin
      SnapPath := GetTempDir(False) + 'luni-cm-gpu.ppm';
      Check(LuniGpuHeadlessSnap(RT, SnapPath, Err), 'GPU headless snap with color matrix: ' + Err);
    end;
  finally
    RT.Free;
  end;
end;

function LayerGridView(StatePtr: Pointer): TEl;
var
  S: PLayerGridState;
begin
  S := PLayerGridState(StatePtr);
  Result := LuniCol.WFull.HFull.Padding(10.0).Gap(10.0).Fill(COLOR_BLACK)
    .OnFileDrop(@OnTestFileDrop)
    .Child(
      LuniCanvas(S^.Shp).Key('donut').Size(100.0, 100.0)
    )
    .Child(
      LuniRow.Key('frgrid').W(320.0).Gap(10.0).GridCols([80.0, -1.0, -2.0])
        .Child(LuniEl.Key('c0').H(20.0).Fill(COLOR_WHITE))
        .Child(LuniEl.Key('c1').H(20.0).Fill(COLOR_WHITE))
        .Child(LuniEl.Key('c2').H(20.0).Fill(COLOR_WHITE))
    )
    .Child(
      LuniEl.Key('rotlayer').Size(40.0, 40.0).Fill(LuniRgba(1.0, 0.0, 0.0, 1.0))
        .LayerAlpha(0.5).Rotate(Pi * 0.25).BlendMode(bmMultiply)
    );
end;

procedure TestStrokeExpandCaps;
var
  Pts: array[0..1] of TStrokePoint;
  LTurn: array[0..3] of TStrokePoint;
  St: TStrokeStyle;
  V: TStrokePointArr;
  T: TStrokeTriArr;
  Area: Double;
begin
  Pts[0].X := 10; Pts[0].Y := 20;
  Pts[1].X := 30; Pts[1].Y := 20;
  St := StrokeWithCap(StrokeStyleNew, TStrokeCap.lcSquare);
  Check(ExpandStyledStroke(Pts, False, 6, St, V, T), 'ExpandStyledStroke square cap');
  Area := StrokeMeshArea(V, T);
  Check(Abs(Area - 156) < 0.05, 'Square cap stroke area must be 156');
  LTurn[0].X := 0; LTurn[0].Y := 10;
  LTurn[1].X := 20; LTurn[1].Y := 10;
  LTurn[2].X := 20; LTurn[2].Y := 30;
  St := StrokeWithCap(StrokeWithJoin(StrokeStyleNew, TStrokeJoin.ljMiter), TStrokeCap.lcButt);
  Check(ExpandStyledStroke(LTurn, False, 8, St, V, T), 'miter join L-turn expand');
  Check(StrokeHitsAt(V, T, 23.5, 6.5) = 1, 'miter tip hit at outer corner');
  LTurn[0].X := 0; LTurn[0].Y := 0;
  LTurn[1].X := 10; LTurn[1].Y := 0;
  LTurn[2].X := 10; LTurn[2].Y := 10;
  LTurn[3].X := 0; LTurn[3].Y := 10;
  St := StrokeWithCap(StrokeWithJoin(StrokeStyleNew, TStrokeJoin.ljMiter), TStrokeCap.lcButt);
  Check(ExpandStyledStroke(LTurn, True, 4, St, V, T), 'closed square stroke');
  Check(StrokeHitsAt(V, T, -1.5, -1.5) = 1, 'closed miter outer corner');
  WriteLn('[PASS] Stroke expand caps, joins and closed ring');
end;

procedure TestShapeAreaContains;
var
  P: TSvgPath;
  Outer, Lake: array[0..3] of TPoint2f;
  A: TShapeArea;
begin
  Outer[0] := Pt2(0, 0); Outer[1] := Pt2(100, 0);
  Outer[2] := Pt2(100, 100); Outer[3] := Pt2(0, 100);
  Lake[0] := Pt2(40, 40); Lake[1] := Pt2(60, 40);
  Lake[2] := Pt2(60, 60); Lake[3] := Pt2(40, 60);
  P := SvgPathNew;
  P := PathPolygon(P, Outer);
  P := PathPolygon(P, Lake);
  A := ShapeAreaNew(P, frEvenOdd);
  Check(ShapeAreaContains(A, 10, 10), 'land point inside even-odd area');
  Check(not ShapeAreaContains(A, 50, 50), 'lake center must miss even-odd area');
  WriteLn('[PASS] ShapeArea contains (even-odd hole)');
end;

procedure TestHoleTriangulationLayersLoopAndGrid;
var
  LT: TLuniLoopTrack;
  OX, OY: Single;
  OuterPts: array[0..3] of TPoint2f;
  HolesArr: array[0..0] of TPoint2fArray;
  St: TLayerGridState;
  RT: TLuniRuntime;
  FB: TLuniFramebuffer;
  CenterA, RingA: Byte;
  R0, R1, R2: TRectLuni;
  HasLayerInst, HasLayerEndInst: Boolean;
  I, HCX, HCY, HRX: Integer;
  Sc: Single;
  Vk: TVkProbeInfo;
begin
  LT := LoopTrackNew(LoopOpacitySpec(2.0, 0.0, 0.25, 1.0), 0.0);
  Check(Abs(LoopTrackSampleScalar(LT, 1.0) - 1.0) < 1e-4, 'LoopTrack opacity peaks at half period');
  LT := LoopTrackNew(LoopSlideSpec(1.0, 0.0, 0.0, 100.0, 20.0, 1), 0.0);
  LoopTrackSampleSlide(LT, 0.5, OX, OY);
  Check((Abs(OX - 50.0) < 1e-3) and LoopTrackActive(LT, 0.5) and (not LoopTrackActive(LT, 1.5)),
    'LoopTrack finite slide interpolates & completes');

  OuterPts[0] := Pt2(0, 0); OuterPts[1] := Pt2(100, 0);
  OuterPts[2] := Pt2(100, 100); OuterPts[3] := Pt2(0, 100);
  SetLength(HolesArr[0], 4);
  HolesArr[0][0] := Pt2(30, 30); HolesArr[0][1] := Pt2(70, 30);
  HolesArr[0][2] := Pt2(70, 70); HolesArr[0][3] := Pt2(30, 70);

  St := Default(TLayerGridState);
  St.Shp := ShapeNew;
  ShapeSetViewBox(St.Shp, 100, 100);
  ShapeAddFillWithHoles(St.Shp, OuterPts, HolesArr, ShapeCol(0.0, 1.0, 0.0, 1.0));

  RT := TLuniRuntime.Create(@St, @LayerGridView, 400.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    { Verify CSS Grid px + fr columns: avail=320, gaps=20, fixed=80 -> rem=220 -> c1=73.33, c2=146.67 }
    Check(RT.FindLayout('c0', R0) and RT.FindLayout('c1', R1) and RT.FindLayout('c2', R2), 'fr grid layout');
    Check((Abs(R0.W - 80.0) < 0.5) and (Abs(R1.W - 73.333) < 0.8) and (Abs(R2.W - 146.667) < 0.8),
      'GridCols [80, -1fr, -2fr] must allocate fixed + proportional fr widths');

    HasLayerInst := False;
    HasLayerEndInst := False;
    for I := 0 to High(RT.Instances) do
    begin
      if Round(RT.Instances[I].Params[1]) = Ord(lkLayer) then
      begin
        HasLayerInst := True;
        Check(InstanceLayerBlendMode(RT.Instances[I]) = bmMultiply,
          'TEl.BlendMode must encode lkLayer params[0] blend flags');
        Check(Abs(InstanceLayerOpacity(RT.Instances[I]) - 0.5) < 1e-4,
          'Layer opacity must live in Fill[3] (Rune-style)');
      end;
      if Round(RT.Instances[I].Params[1]) = Ord(lkLayerEnd) then HasLayerEndInst := True;
    end;
    Check(HasLayerInst and HasLayerEndInst, 'Rotate/LayerAlpha must emit lkLayer..lkLayerEnd markers');

    Sc := RT.Env.Scale;
    FB := CreateFramebuffer(Round(400 * Sc), Round(300 * Sc));
    RasterizeInstancesWithAtlases(FB, RT.Instances, RT.TextSystem, RT.ImageAtlas);
    { Donut sits at logical (10,10)..(110,110); center=(60,60)*Sc is hole, (25,60)*Sc is filled green ring }
    HCX := Round(60 * Sc); HCY := Round(60 * Sc); HRX := Round(25 * Sc);
    CenterA := FB.Pixels[(HCY * FB.Width + HCX) * 4 + 1]; { Green channel inside hole }
    RingA := FB.Pixels[(HCY * FB.Width + HRX) * 4 + 1];   { Green channel on ring }
    Check((CenterA < 20) and (RingA > 200),
      'Hole triangulation must keep hole center dark while filling outer ring');

    Vk := ProbeVulkanCapability;
    Check((not Vk.Available) or (Vk.DeviceCount >= 1) or (Vk.DeviceName <> ''),
      'Vulkan probe reports physical devices cleanly when available');
  finally
    RT.Free;
  end;

  WriteLn('[PASS] LoopTrack, hole triangulation, lkLayer compositing & CSS Grid fr tracks');
end;

procedure TestEditFeaturesRichTextAndXdnd;
var
  Ed: TLuniTextEdit;
  TS: TLuniTextSystem;
  Spans: array[0..1] of TRichTextSpan;
  Rich: TPositionedRichText;
  Files: TStringArray;
  St: TLayerGridState;
  RT: TLuniRuntime;
begin
  Ed := TLuniTextEdit.Create('secret');
  try
    Ed.Masked := True;
    Check(Ed.DisplayText = '******', 'Masked TLuniTextEdit must hide characters');
    Ed.Masked := False;
    Ed.SetPreedit('[ka]');
    Check(Ed.DisplayText = 'secret[ka]', 'SetPreedit must appear inline in DisplayText');
    Ed.SetPreedit('');
    Ed.AddCaret(1);
    Ed.AddCaret(4);
    Check((Ed.ExtraCaretCount = 2) and (Ed.ExtraCaretAt(1) = 4), 'ExtraCarets tracked in TLuniTextEdit');
    Ed.ClearExtraCarets;
    Check(Ed.ExtraCaretCount = 0, 'ClearExtraCarets resets count');
  finally
    Ed.Free;
  end;

  TS := TLuniTextSystem.Create;
  try
    Spans[0] := RichSpan('Bold ', TypeTitle, COLOR_WHITE, False);
    Spans[1] := RichSpan('Link', TypeBody, TokAccent(0, True), True);
    Rich := TS.LayoutRichSpans(Spans, 1.0);
    Check((Length(Rich.Glyphs) >= 7) and (Rich.Width > 20.0), 'LayoutRichSpans positions styled glyphs');
  finally
    TS.Free;
  end;

  Files := ParseUriListPayload('# comment'#13#10'file:///tmp/hello%20world.pas'#13#10'file://localhost/tmp/b.txt');
  Check((Length(Files) = 2) and (Files[0] = '/tmp/hello world.pas') and (Files[1] = '/tmp/b.txt'),
    'ParseUriListPayload must decode file:// URIs and %20 escapes');

  St := Default(TLayerGridState);
  St.Shp := ShapeNew;
  RT := TLuniRuntime.Create(@St, @LayerGridView, 400.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.DispatchFileDrop(Files, 50.0, 50.0);
    Check((St.DroppedCount = 2) and (St.FirstDropped = '/tmp/hello world.pas'),
      'DispatchFileDrop must invoke OnFileDrop handler');
  finally
    RT.Free;
  end;

  WriteLn('[PASS] Masked/preedit/multi-caret edit, rich text spans & XDND file drop');
end;

type
  PParityAppState = ^TParityAppState;
  TParityAppState = record
    AutoSave: Boolean;
    MenuOpened: Boolean;
  end;

function BackdropBlurView(StatePtr: Pointer): TEl;
begin
  if StatePtr = nil then;
  Result := LuniEl.Size(200.0, 120.0)
    .Child(LuniRow.WFull.HFull
      .Child(LuniEl.W(100.0).HFull.Fill(LuniRgba(1.0, 1.0, 1.0, 1.0)))
      .Child(LuniEl.W(100.0).HFull.Fill(LuniRgba(0.06, 0.09, 0.19, 1.0)))
    )
    .Child(
      LuniEl.Key('blur-glass').Absolute(60.0, 20.0).Size(80.0, 80.0).Radius(8.0)
        .BackdropBlur(8.0, LuniRgba(1.0, 1.0, 1.0, 0.15))
    );
end;

procedure OnParitySwitchPress(StatePtr: Pointer; var Tx: TLuniTx);
begin
  PParityAppState(StatePtr)^.AutoSave := not PParityAppState(StatePtr)^.AutoSave;
  TxInstant(Tx);
end;

function ParityA11yView(StatePtr: Pointer): TEl;
var
  S: PParityAppState;
  AutoTxt: string;
begin
  S := PParityAppState(StatePtr);
  if S^.AutoSave then AutoTxt := 'auto-on' else AutoTxt := 'auto-off';
  Result := LuniCol.WFull.HFull.Padding(12.0).Gap(8.0).Fill(COLOR_BLACK)
    .Child(LuniEl.Key('btn-save').Role('button').Size(120.0, 32.0).Fill(TokAccent(0, True))
      .Child(LuniText('Save Document')))
    .Child(LuniEl.Key('chk-auto').Role('switch').Focusable(True).Size(80.0, 32.0)
      .Fill(LuniRgba(0.2, 0.5, 0.9, 1.0))
      .OnPressTx(@OnParitySwitchPress))
    .Child(LuniEl.Key('inp-name').Role('textinput').Focusable(True).Size(160.0, 32.0)
      .Fill(LuniRgba(0.15, 0.15, 0.18, 1.0))
      .Child(LuniText(AutoTxt)));
end;

procedure OnParityMenuOpen(State: Pointer);
begin
  PParityAppState(State)^.MenuOpened := True;
end;

procedure TestBackdropBlurGlAndVulkanPipeline;
var
  RT: TLuniRuntime;
  FB: TLuniFramebuffer;
  HasBlurInst: Boolean;
  I, BX, BY: Integer;
  Sc: Single;
  EdgeR: Byte;
  VkProbe: TVkProbeInfo;
  VkCtx: TVkUberContext;
begin
  RT := TLuniRuntime.Create(nil, @BackdropBlurView, 200.0, 120.0, DefaultEnv);
  try
    RT.Frame(0.0);
    HasBlurInst := False;
    for I := 0 to High(RT.Instances) do
      if Round(RT.Instances[I].Params[1]) = Ord(lkBackdropBlur) then
        HasBlurInst := True;
    Check(HasBlurInst, 'TEl.BackdropBlur must emit lkBackdropBlur (kind 13)');

    Sc := RT.Env.Scale;
    FB := CreateFramebuffer(Round(200.0 * Sc), Round(120.0 * Sc));
    RasterizeInstancesWithAtlases(FB, RT.Instances, RT.TextSystem, RT.ImageAtlas);
    { Sample exact boundary x=100,y=60 inside blurred glass overlay; unblurred left was white (255), right dark (16) }
    BX := Round(100.0 * Sc);
    BY := Round(60.0 * Sc);
    EdgeR := FB.Pixels[(BY * FB.Width + BX) * 4];
    Check((EdgeR > 40) and (EdgeR < 235),
      'BackdropBlur must blend blurred left/right boundary into mid-tone (' + IntToStr(EdgeR) + ')');

    Check(Pos('kind > 12.5', UberFragmentShaderSrc) > 0,
      'GL uber fragment shader must handle lkBackdropBlur (kind 13)');
    Check((Pos('u_layer_tex', LayerCompositeFragmentShaderSrc) > 0) and
          (Pos('u_angle', LayerCompositeVertexShaderSrc) > 0),
      'GL layer composite shaders must expose offscreen FBO texture & rotation uniforms');

    VkProbe := ProbeVulkanCapability;
    if VkProbe.Available then
    begin
      VkCtx := TVkUberContext.Create;
      try
        Check(VkCtx.InitVulkan, 'TVkUberContext.InitVulkan failed: ' + VkCtx.LastError);
        Check((VkCtx.VertModuleHandle <> 0) and (VkCtx.FragModuleHandle <> 0),
          'TVkUberContext must build SPIR-V vertex & fragment shader modules');
        Check((VkCtx.PipelineLayoutHandle <> 0) and (VkCtx.CommandPoolHandle <> 0),
          'TVkUberContext must create Vulkan pipeline layout & command pool');
        Check(VkCtx.UploadInstances(RT.Instances),
          'TVkUberContext.UploadInstances failed: ' + VkCtx.LastError);
        Check((VkCtx.InstanceBufferHandle <> 0) and (VkCtx.BufferCapacity >= LongWord(Length(RT.Instances))),
          'TVkUberContext must allocate host-visible instance buffer matching TLuniInstance count');
      finally
        VkCtx.Free;
      end;
    end;
  finally
    RT.Free;
  end;

  WriteLn('[PASS] BackdropBlur SDF/blur, GL FBO shaders & Vulkan SPIR-V/device/upload');
end;

procedure TestA11yWaylandAndPlatformMenus;
var
  St: TParityAppState;
  RT: TLuniRuntime;
  Tree: TA11yTree;
  JsonStr: string;
  SawBtn, SawSwitch, SawInput: Boolean;
  I: Integer;
  A11yProbe: TA11yBridgeProbe;
  WayProbe: TWaylandProbeInfo;
  Menu: TLuniMenuSpec;
  Tray: TLuniTraySpec;
  Backend: TLuniPlatformBackend;
begin
  St := Default(TParityAppState);
  RT := TLuniRuntime.Create(@St, @ParityA11yView, 320.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Tree := BuildA11yTree(RT);
    Check((Length(Tree.Nodes) >= 4) and (Tree.Nodes[0].Role = arWindow),
      'BuildA11yTree must expose root window and accessible child nodes');
    SawBtn := False; SawSwitch := False; SawInput := False;
    for I := 0 to High(Tree.Nodes) do
    begin
      if (Tree.Nodes[I].Key = 'btn-save') and (Tree.Nodes[I].Role = arButton) then SawBtn := True;
      if (Tree.Nodes[I].Key = 'chk-auto') and (Tree.Nodes[I].Role = arSwitch) then SawSwitch := True;
      if (Tree.Nodes[I].Key = 'inp-name') and (Tree.Nodes[I].Role = arTextInput) then SawInput := True;
    end;
    Check(SawBtn and SawSwitch and SawInput,
      'BuildA11yTree must map button/switch/textinput roles accurately');

    JsonStr := ExportA11yTreeJson(RT);
    Check((Pos('"btn-save"', JsonStr) > 0) and (Pos('"switch"', JsonStr) > 0),
      'ExportA11yTreeJson must serialize node keys and roles');

    Check(TriggerA11yPress(RT, 'chk-auto') and St.AutoSave,
      'TriggerA11yPress must invoke OnPressTx on target key');

    A11yProbe := ProbeA11yPlatform;
    if A11yProbe.HasAtSpi then
      Check(A11yProbe.HasDBus, 'AT-SPI2 bridge probe should detect DBus alongside libatspi');
    WayProbe := ProbeWaylandHost;
    if WayProbe.CompositorConnected then
      Check(WayProbe.HasClientLib, 'Wayland compositor connection implies libwayland-client');

    Menu := MenuNew('File');
    MenuAddItem(Menu, 'file.open', 'Open...', 'Ctrl+O', @OnParityMenuOpen);
    MenuAddSeparator(Menu);
    Check((Length(Menu.Items) = 2) and Menu.Items[1].Separator,
      'MenuNew/MenuAddItem/MenuAddSeparator must append structured entries');
    Check(MenuTriggerById(Menu, 'file.open', @St) and St.MenuOpened,
      'MenuTriggerById must dispatch action callback');
    Tray := TrayNew('Luni Parity Tray', '', Menu);
    Check((Tray.Tooltip = 'Luni Parity Tray') and (Length(Tray.Menu.Items) = 2),
      'TrayNew must attach tooltip and menu spec');
    Backend := DetectPlatformBackend;
    Check(PlatformBackendName(Backend) <> '', 'PlatformBackendName must return non-empty name');
  finally
    RT.Free;
  end;

  WriteLn('[PASS] AccessKit/AT-SPI2 tree, Wayland probe & cross-platform menu/tray');
end;

type
  PDState = ^TPDState;
  TPDState = record
    DownClicks: Integer;
    UpClicks: Integer;
  end;

procedure OnDownPress(State: Pointer);
begin Inc(PDState(State)^.DownClicks); end;

procedure OnUpPress(State: Pointer);
begin Inc(PDState(State)^.UpClicks); end;

function DispatchPolicyView(State: Pointer): TEl;
begin
  Result := LuniCol.WFull.HFull
    .Child(LuniEl.Key('down-btn').Size(100.0, 50.0).PressOnDown
      .OnPress(@OnDownPress))
    .Child(LuniEl.Key('up-btn').Size(100.0, 50.0).OnPress(@OnUpPress));
end;

procedure TestKeyboardDispatchEnvParse;
var
  Mode: TLuniKeyboardDispatch;
begin
  Mode := ResolveKeyboardDispatch(kdImmediate, 'off');
  Check(Mode = kdBatched, 'RUNE_KEYBOARD_DISPATCH off kills configured immediate');
  Mode := ResolveKeyboardDispatch(kdBatched, 'yes');
  Check(Mode = kdImmediate, 'RUNE_KEYBOARD_DISPATCH yes forces immediate');
  Check(KeyboardDispatchIsImmediate(kdImmediate), 'kdImmediate must be immediate');
  Check(not KeyboardDispatchIsImmediate(kdBatched), 'kdBatched must not be immediate');
  WriteLn('[PASS] Keyboard dispatch env parse (RUNE_KEYBOARD_DISPATCH parity)');
end;

type
  PKbdDispatchState = ^TKbdDispatchState;
  TKbdDispatchState = record
    DownHits: Integer;
    UpHits: Integer;
  end;

function OnKbdDownTx(State: Pointer; const Ev: TLuniKeyEvent; var Tx: TLuniTx): Boolean;
begin
  TxLiveOnly(Tx);
  if Ev.Code = lkChar then
  begin
    Inc(PKbdDispatchState(State)^.DownHits);
    Exit(True);
  end;
  Result := False;
end;

function OnKbdUpTx(State: Pointer; const Ev: TLuniKeyEvent; var Tx: TLuniTx): Boolean;
begin
  TxLiveOnly(Tx);
  if Ev.Code = lkChar then
  begin
    Inc(PKbdDispatchState(State)^.UpHits);
    Exit(True);
  end;
  Result := False;
end;

function KbdDispatchView(State: Pointer): TEl;
begin
  Result := LuniEl.Key('root').Size(200.0, 100.0).Focusable(True)
    .OnKeyTx(@OnKbdDownTx)
    .OnKeyUp(@OnKbdUpTx);
end;

procedure TestKeyboardDispatchBatchedAndImmediate;
var
  St: TKbdDispatchState;
  RT: TLuniRuntime;
  Ev: TLuniKeyEvent;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @KbdDispatchView, 200.0, 100.0, DefaultEnv);
  try
    RT.SetFocus('root');
    RT.SetKeyboardDispatch(kdBatched);
    RT.Frame(0.0);
    Ev := Default(TLuniKeyEvent);
    Ev.Code := lkChar;
    Ev.Text := 'a';
    Check(RT.KeyDown(Ev), 'KeyDown must queue under Batched keyboard');
    Check(RT.HasInputWaiting, 'Batched keyboard must keep key queued before frame');
    Check(St.DownHits = 0, 'Batched must not deliver key before paced frame');
    RT.Frame(1.0 / 60.0);
    Check(St.DownHits = 1, 'paced frame must drain queued key down');
    Check(not RT.HasInputWaiting, 'queue empty after keyboard drain');

    St.DownHits := 0;
    St.UpHits := 0;
    RT.Frame(0.0);
    Check(RT.KeyDown(Ev), 'batched key down');
    Check(RT.KeyUp(Ev), 'batched key up must queue');
    Check(RT.HasInputWaiting, 'batched down+up stay queued until frame');
    Check(St.DownHits = 0, 'batched must not deliver down before frame');
    RT.Frame(1.0 / 60.0);
    Check((St.DownHits = 1) and (St.UpHits = 1), 'paced frame drains batched down then up');
    Check(not RT.HasInputWaiting, 'queue empty after batched key pair');

    St.DownHits := 0;
    St.UpHits := 0;
    RT.SetKeyboardDispatch(kdImmediate);
    RT.Frame(0.0);
    Check(RT.KeyDown(Ev), 'immediate key down');
    Check(St.DownHits = 1, 'immediate must drain key down on receipt');
    Check(not RT.HasInputWaiting, 'immediate keyboard leaves no queued down');
    Check(RT.KeyUp(Ev), 'immediate key up');
    Check(St.UpHits = 1, 'immediate must deliver key up on receipt');
    RT.Frame(0.0);
    Check(St.DownHits = 1, 'next frame must not redeliver immediate key down');
    Check(St.UpHits = 1, 'next frame must not redeliver immediate key up');
    WriteLn('[PASS] Batched vs Immediate keyboard dispatch');
  finally
    RT.Free;
  end;
end;

type
  PKbdRepeatState = ^TKbdRepeatState;
  TKbdRepeatState = record
    Presses: Integer;
    Releases: Integer;
  end;

procedure OnKbdRepeatKey(State: Pointer; const Ev: TLuniKeyEvent);
begin
  if (Ev.Code = lkChar) and (Ev.Text = 'x') then
    Inc(PKbdRepeatState(State)^.Presses);
end;

function OnKbdRepeatUp(State: Pointer; const Ev: TLuniKeyEvent; var Tx: TLuniTx): Boolean;
begin
  TxLiveOnly(Tx);
  if (Ev.Code = lkChar) and (Ev.Text = 'x') then
  begin
    Inc(PKbdRepeatState(State)^.Releases);
    Exit(True);
  end;
  Result := False;
end;

function KbdRepeatView(State: Pointer): TEl;
begin
  Result := LuniEl.Key('root').Size(200.0, 100.0).Focusable(True)
    .OnKey(@OnKbdRepeatKey)
    .OnKeyUp(@OnKbdRepeatUp);
end;

type
  PImeFifoState = ^TImeFifoState;
  TImeFifoState = record
    Edit: TLuniTextEdit;
    EvCount: Integer;
    Events: array[0..3] of string;
  end;

procedure OnImeFifoBtnPress(State: Pointer; var Tx: TLuniTx);
var
  S: PImeFifoState;
begin
  S := State;
  if S^.EvCount < Length(S^.Events) then
  begin
    S^.Events[S^.EvCount] := 'click';
    Inc(S^.EvCount);
  end;
  TxFocusKey(Tx, 'field');
end;

procedure ImeFifoNoKey(State: Pointer; const Ev: TLuniKeyEvent);
begin
end;

function ImeFifoView(State: Pointer): TEl;
var
  S: PImeFifoState;
begin
  S := State;
  Result := LuniCol.Size(300.0, 200.0)
    .Child(LuniEl.Key('btn').Size(120.0, 40.0).OnPressTx(@OnImeFifoBtnPress))
    .Child(KitTextInput('field', 'placeholder', @S^.Edit, False, False, @ImeFifoNoKey));
end;

procedure TestKeyboardDispatchFifoPointerIme;
var
  St: TImeFifoState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  St.Edit := TLuniTextEdit.Create('');
  RT := TLuniRuntime.Create(@St, @ImeFifoView, 300.0, 200.0, DefaultEnv);
  try
    RT.SetKeyboardDispatch(kdImmediate);
    RT.SetPointerDispatch(pdBatched);
    RT.Frame(0.0);
    RT.PointerMove(20.0, 20.0);
    RT.PointerDown(20.0, 20.0);
    RT.PointerUp(20.0, 20.0);
    Check(RT.HasInputWaiting, 'pointer press must stay queued under batched pointer');
    RT.ImePreedit('ni');
    RT.ImeCommit('日');
    Check(RT.HasInputWaiting, 'IME must stay queued until immediate drain');
    Check(RT.StepImmediateInput, 'keyboard immediate step must drain pointer then IME');
    Check(St.Edit.Text = '日', 'click focused field before IME commit landed');
    Check((St.EvCount = 1) and (St.Events[0] = 'click'), 'click ran once before IME commit');
    Check(not RT.HasInputWaiting, 'queue empty after FIFO drain');
    RT.Frame(0.0);
    Check(St.Edit.Text = '日', 'paced frame must not replay IME commit');
    Check(St.EvCount = 1, 'paced frame must not replay click');
    WriteLn('[PASS] Immediate keyboard FIFO: pointer click, IME preedit, IME commit');
  finally
    RT.Free;
    St.Edit.Free;
  end;
end;

type
  PChainKeyState = ^TChainKeyState;
  TChainKeyState = record
    Seen: string;
    SpinCount: Integer;
  end;

function OnChainWindowKey(State: Pointer; const Ev: TLuniKeyEvent; var Tx: TLuniTx): Boolean;
var
  S: PChainKeyState;
  Next: TLuniKeyEvent;
begin
  S := State;
  S^.Seen := S^.Seen + Ev.Text;
  if Ev.Text = 'a' then
  begin
    Next := Default(TLuniKeyEvent);
    Next.Code := lkChar;
    Next.Text := 'b';
    TxSendKey(Tx, Next);
  end;
  Result := True;
end;

function OnSpinWindowKey(State: Pointer; const Ev: TLuniKeyEvent; var Tx: TLuniTx): Boolean;
var
  S: PChainKeyState;
  Next: TLuniKeyEvent;
begin
  S := State;
  Inc(S^.SpinCount);
  Next := Default(TLuniKeyEvent);
  Next.Code := lkChar;
  Next.Text := 'k';
  TxSendKey(Tx, Next);
  Result := True;
end;

function ChainKeyView(State: Pointer): TEl;
begin
  Result := LuniEl.Size(100.0, 100.0);
end;

procedure TestKeyboardDispatchChainedSendKey;
var
  St: TChainKeyState;
  RT: TLuniRuntime;
  Ev: TLuniKeyEvent;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @ChainKeyView, 100.0, 100.0, DefaultEnv);
  try
    RT.SetWindowOnKey(@OnChainWindowKey);
    RT.SetKeyboardDispatch(kdImmediate);
    RT.Frame(0.0);
    Ev := Default(TLuniKeyEvent);
    Ev.Code := lkChar;
    Ev.Text := 'a';
    Check(RT.KeyDown(Ev), 'initial key must queue/consume');
    Check(St.Seen = 'ab', 'finite chain drains in one step (a then b)');
    Check(not RT.HasInputWaiting, 'chained drain leaves no queue');
    WriteLn('[PASS] Immediate keyboard chained TxSendKey (keyboard_dispatch_tests)');
  finally
    RT.Free;
  end;
end;

procedure TestKeyboardDispatchChainedSendKeyCap;
var
  St: TChainKeyState;
  RT: TLuniRuntime;
  Ev: TLuniKeyEvent;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @ChainKeyView, 100.0, 100.0, DefaultEnv);
  try
    RT.SetWindowOnKey(@OnSpinWindowKey);
    RT.SetKeyboardDispatch(kdImmediate);
    RT.Frame(0.0);
    Ev := Default(TLuniKeyEvent);
    Ev.Code := lkChar;
    Ev.Text := 'k';
    Check(RT.KeyDown(Ev), 'spin key must queue/consume');
    Check(St.SpinCount = 5, 'self-requeue capped at 1 + 4 follow-up rounds');
    Check(RT.InputContinuationPending, 'capped drain must schedule continuation wake');
    WriteLn('[PASS] Immediate keyboard chained send_key cap and continuation wake');
  finally
    RT.Free;
  end;
end;

type
  PShellUrgentState = ^TShellUrgentState;
  TShellUrgentState = record
    Edit: TLuniTextEdit;
  end;

procedure ShellUrgentNoKey(State: Pointer; const Ev: TLuniKeyEvent);
begin
end;

function OnShellUrgentWindowKey(State: Pointer; const Ev: TLuniKeyEvent; var Tx: TLuniTx): Boolean;
begin
  if (Ev.Code = lkChar) and (Ev.Text = 'c') then
  begin
    TxCopy(Tx, 'copied-now');
    TxSetTitle(Tx, 'Updated Title');
    TxRequestUrgentFrame(Tx);
    TxFocusKey(Tx, 'editor');
    Exit(True);
  end;
  Result := False;
end;

function ShellUrgentView(State: Pointer): TEl;
var
  S: PShellUrgentState;
begin
  S := State;
  Result := KitTextInput('editor', 'hello', @S^.Edit, False, False, @ShellUrgentNoKey);
end;

procedure TestKeyboardDispatchShellUrgentImeFocus;
var
  St: TShellUrgentState;
  RT: TLuniRuntime;
  Ev: TLuniKeyEvent;
  Title: string;
begin
  FillChar(St, SizeOf(St), 0);
  St.Edit := TLuniTextEdit.Create('hello');
  ClipboardSetUseMemory(True);
  ClipboardClearMemory;
  RT := TLuniRuntime.Create(@St, @ShellUrgentView, 300.0, 100.0, DefaultEnv);
  try
    RT.SetWindowOnKey(@OnShellUrgentWindowKey);
    RT.SetKeyboardDispatch(kdImmediate);
    RT.Frame(0.0);
    Check(not RT.HasImeArea, 'no focused text field before Tx focus');
    Ev := Default(TLuniKeyEvent);
    Ev.Code := lkChar;
    Ev.Text := 'c';
    Check(RT.KeyDown(Ev), 'shell handler must consume key');
    Check(ClipboardReadText = 'copied-now', 'TxCopy must land in memory clipboard');
    Check(RT.TakeWindowTitleChange(Title) and (Title = 'Updated Title'),
      'TxSetTitle must surface before draw');
    Check(RT.TakeUrgentFrame, 'TxRequestUrgentFrame must arm one-shot urgent frame');
    Check(not RT.TakeUrgentFrame, 'urgent frame is one-shot');
    Check(RT.HasImeArea, 'Tx::focus during immediate step updates IME cursor area');
    Check(RT.IsFocused('editor'), 'focus must move to editor');
    WriteLn('[PASS] Immediate keyboard Tx copy/title/urgent/IME focus (keyboard_dispatch_tests)');
  finally
    RT.Free;
    St.Edit.Free;
  end;
end;

type
  PPollGateCtx = ^TPollGateCtx;
  TPollGateCtx = record
    RT: TLuniRuntime;
    Calls: Integer;
  end;

procedure OnPollGatePress(State: Pointer);
begin
  Inc(PInteger(State)^);
end;

function PollGateView(State: Pointer): TEl;
begin
  Result := LuniEl.Size(100.0, 100.0).OnPress(@OnPollGatePress);
end;

function PollGateImmediateStep(Data: Pointer): Boolean;
var
  C: PPollGateCtx;
begin
  C := PPollGateCtx(Data);
  Inc(C^.Calls);
  Result := C^.RT.StepImmediateInput;
end;

function PollGateBatchedStep(Data: Pointer): Boolean;
begin
  Inc(PPollGateCtx(Data)^.Calls);
  Result := False;
end;

procedure TestEdgeDragPureGeometry;
var
  E: TLuniSwipeEdge;
begin
  Check(MovesAwayEdge(12.0, 0.0, E) and (E = seLeft), 'moves away left');
  Check(MovesAwayEdge(-12.0, 0.0, E) and (E = seRight), 'moves away right');
  Check(MovesAwayEdge(0.0, 12.0, E) and (E = seTop), 'moves away top');
  Check(not MovesAwayEdge(4.0, 4.0, E), '45deg diagonal has no edge');
  Check(InEdgeZone(seLeft, 20.0, 100.0, 100.0, 0.0, 0.0, 0.0, 0.0, 5.0, 50.0),
    'left edge band contains point');
  Check(not InEdgeZone(seLeft, 20.0, 100.0, 100.0, 0.0, 0.0, 0.0, 0.0, 50.0, 50.0),
    'center outside left band');
  WriteLn('[PASS] Edge drag pure geometry (edge_drag.rs moves_away / in_zone)');
end;

type
  PEdgeSwipeState = ^TEdgeSwipeState;
  TEdgeSwipeState = record
    PageOpen: Boolean;
    DrawerDown, DrawerMove, DrawerUp: Boolean;
    DrawerDx: Single;
    DrawerCancel: Boolean;
    BackDown, BackUp: Boolean;
    ChartDown, ChartHadMove: Boolean;
    ChartUpCancel: Boolean;
    Taps: Integer;
  end;

procedure ClearEdgeGestureState(var S: TEdgeSwipeState);
begin
  S.DrawerDown := False;
  S.DrawerMove := False;
  S.DrawerUp := False;
  S.DrawerCancel := False;
  S.BackDown := False;
  S.BackUp := False;
  S.ChartDown := False;
  S.ChartHadMove := False;
  S.ChartUpCancel := False;
end;

procedure OnEdgeDrawerDrag(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
var
  S: PEdgeSwipeState;
begin
  S := State;
  case Drag.Phase of
    dpDown: S^.DrawerDown := True;
    dpMove: S^.DrawerMove := True;
    dpUp:
      begin
        S^.DrawerUp := True;
        S^.DrawerDx := Drag.Dx;
        S^.DrawerCancel := Drag.Cancelled;
      end;
  end;
end;

procedure OnEdgeChartDrag(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
var
  S: PEdgeSwipeState;
begin
  S := State;
  case Drag.Phase of
    dpDown: S^.ChartDown := True;
    dpMove: S^.ChartHadMove := True;
    dpUp: S^.ChartUpCancel := Drag.Cancelled;
  end;
end;

procedure OnEdgeChartTap(State: Pointer);
begin
  Inc(PEdgeSwipeState(State)^.Taps);
end;

procedure OnEdgeBackDrag(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
var
  S: PEdgeSwipeState;
begin
  S := State;
  case Drag.Phase of
    dpDown: S^.BackDown := True;
    dpUp: S^.BackUp := True;
  end;
end;

function EdgeSwipeDrawerView(State: Pointer): TEl;
begin
  Result := LuniCol.Key('root').Size(300.0, 300.0)
    .OnEdgeDrag(seLeft, 20.0, @OnEdgeDrawerDrag)
    .Child(LuniEl.Key('chart').Size(300.0, 200.0)
      .OnPress(@OnEdgeChartTap)
      .OnDrag(@OnEdgeChartDrag));
end;

function EdgeStripDrawerView(State: Pointer): TEl;
var
  Strip: TEl;
  I: Integer;
begin
  Strip := LuniRow.Key('strip').W(300.0).H(100.0).ScrollX(True);
  for I := 0 to 9 do
    Strip.Child(LuniEl.Key('frame' + IntToStr(I)).Size(100.0, 100.0));
  Result := LuniCol.Key('root').Size(300.0, 300.0)
    .OnEdgeDrag(seLeft, 20.0, @OnEdgeDrawerDrag)
    .Child(LuniEl.Key('chart').Size(300.0, 200.0).OnDrag(@OnEdgeChartDrag))
    .Child(Strip);
end;

function EdgeSwipePageView(State: Pointer): TEl;
var
  S: PEdgeSwipeState;
begin
  S := State;
  Result := EdgeSwipeDrawerView(State);
  if S^.PageOpen then
    Result.Child(LuniCol.Key('page').Size(300.0, 300.0).Absolute(0.0, 0.0)
      .OnEdgeDrag(seLeft, 20.0, @OnEdgeBackDrag)
      .Child(LuniEl.Key('page-body').Size(300.0, 300.0)));
end;

procedure TouchSwipe(ARt: TLuniRuntime; FromX, FromY, ToX, ToY: Single);
var
  I: Integer;
  K: Single;
begin
  ARt.Touch(1, tpStarted, FromX, FromY, 0.0);
  for I := 1 to 4 do
  begin
    K := I / 4.0;
    ARt.Touch(1, tpMoved, FromX + (ToX - FromX) * K, FromY + (ToY - FromY) * K, I * 0.01);
  end;
  ARt.Touch(1, tpEnded, ToX, ToY, 0.05);
  ARt.Frame(1.0 / 60.0);
end;

procedure TestTouchEdgeSwipeDrawerCancelsChart;
var
  St: TEdgeSwipeState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @EdgeSwipeDrawerView, 300.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    TouchSwipe(RT, 5.0, 100.0, 85.0, 100.0);
    Check(St.DrawerDown, 'drawer edge heard Down');
    Check(St.DrawerMove, 'drawer edge heard Move');
    Check(St.DrawerUp, 'drawer edge heard Up');
    Check(Abs(St.DrawerDx - 80.0) < 0.5, 'drawer edge dx ~ 80');
    Check(not St.DrawerCancel, 'drawer edge up not cancelled');
    Check(St.ChartDown, 'chart heard finger land');
    Check(St.ChartUpCancel, 'chart drag cancelled on edge claim');
    Check(not St.ChartHadMove, 'chart never received Move');
    Check(St.Taps = 0, 'no tap on edge swipe');
    Check(not RT.Touching, 'touch ended');
    WriteLn('[PASS] Touch edge swipe drawer (edge_drag_tests a_swipe_in_from_the_edge...)');
  finally
    RT.Free;
  end;
end;

procedure TestTouchEdgeAlongOrOffEdgeLeavesContent;
var
  St: TEdgeSwipeState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @EdgeSwipeDrawerView, 300.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    TouchSwipe(RT, 5.0, 20.0, 5.0, 120.0);
    Check(not St.DrawerDown, 'vertical along edge band is not a left edge swipe');
    ClearEdgeGestureState(St);
    TouchSwipe(RT, 100.0, 100.0, 180.0, 100.0);
    Check(not St.DrawerDown, 'off-edge horizontal swipe is not drawer edge');
    Check(St.ChartDown, 'chart heard press off edge');
    Check(not St.ChartUpCancel, 'chart drag completed without cancel');
    WriteLn('[PASS] Touch edge along/off edge leaves content drag');
  finally
    RT.Free;
  end;
end;

procedure TestTouchEdgeInnermostHandlerWins;
var
  St: TEdgeSwipeState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  St.PageOpen := True;
  RT := TLuniRuntime.Create(@St, @EdgeSwipePageView, 300.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    TouchSwipe(RT, 5.0, 100.0, 85.0, 100.0);
    Check(St.BackDown, 'page edge Down');
    Check(St.BackUp, 'page edge Up');
    Check(not St.DrawerDown, 'root drawer must not run when page overlays');
    WriteLn('[PASS] Touch edge innermost handler wins');
  finally
    RT.Free;
  end;
end;

procedure TestPointerDragFromEdgeIsContentNotEdge;
var
  St: TEdgeSwipeState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @EdgeSwipeDrawerView, 300.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.PointerMove(5.0, 100.0);
    RT.PointerDown(5.0, 100.0);
    RT.PointerMove(85.0, 100.0);
    RT.PointerUp(85.0, 100.0);
    RT.Frame(1.0 / 60.0);
    Check(not St.DrawerDown, 'mouse drag from edge is not on_edge_drag');
    Check(St.ChartDown, 'chart heard mouse down');
    Check(not St.ChartUpCancel, 'chart mouse drag not cancelled');
    WriteLn('[PASS] Pointer drag from edge stays content on_drag');
  finally
    RT.Free;
  end;
end;

procedure TestTouchEdgeBeatsScrollXStrip;
var
  St: TEdgeSwipeState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @EdgeStripDrawerView, 300.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(RT.ScrollMaxX('strip') > 50.0, 'strip must be horizontally scrollable');
    TouchSwipe(RT, 5.0, 250.0, 85.0, 250.0);
    Check(St.DrawerUp, 'left edge swipe reaches drawer Up');
    Check(RT.ScrollOffsetX('strip') < 0.5, 'filmstrip did not pan when edge claimed');
    WriteLn('[PASS] Touch edge swipe beats horizontal ScrollX strip');
  finally
    RT.Free;
  end;
end;

procedure TestTouchScrollXPanOnStrip;
var
  St: TEdgeSwipeState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @EdgeStripDrawerView, 300.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 200.0, 250.0, 0.0);
    RT.Touch(1, tpMoved, 120.0, 250.0, 0.01);
    RT.Touch(1, tpEnded, 120.0, 250.0, 0.02);
    RT.Frame(1.0 / 60.0);
    Check(RT.ScrollOffsetX('strip') > 10.0, 'horizontal pan must scroll strip');
    Check(not St.DrawerDown, 'center strip pan is not edge drag');
    WriteLn('[PASS] Touch horizontal pan on ScrollX strip');
  finally
    RT.Free;
  end;
end;

type
  PEdgeZoneState = ^TEdgeZoneState;
  TEdgeZoneState = record
    RowTaps: Integer;
    EdgeUp: Boolean;
    EdgeCancel: Boolean;
    LogN: Integer;
    LogPhase: array[0..9] of TLuniDragPhase;
    LogData: array[0..9] of Single;
    EdgeFieldN: Integer;
    EdgeFieldBad: Boolean;
    DragLogN: Integer;
    DragEdgeSeen: Boolean;
  end;

procedure OnEdgeListRowPress(State: Pointer);
begin
  Inc(PEdgeZoneState(State)^.RowTaps);
end;

procedure OnEdgeZoneDrag(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
var
  S: PEdgeZoneState;
  I: Integer;
begin
  S := State;
  case Drag.Phase of
    dpDown: Drag.Data := 7.0;
    dpMove: Drag.Data := Drag.Data + 1.0;
  end;
  I := S^.LogN;
  if I <= High(S^.LogPhase) then
  begin
    S^.LogPhase[I] := Drag.Phase;
    S^.LogData[I] := Drag.Data;
    Inc(S^.LogN);
  end;
  if Drag.Phase = dpUp then
  begin
    S^.EdgeUp := True;
    S^.EdgeCancel := Drag.Cancelled;
  end;
end;

procedure OnEdgeFieldEdge(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
var
  S: PEdgeZoneState;
begin
  S := State;
  if not Drag.HasEdge or (Drag.Edge <> seLeft) then
    S^.EdgeFieldBad := True;
  Inc(S^.EdgeFieldN);
end;

procedure OnEdgeFieldChartDrag(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
var
  S: PEdgeZoneState;
begin
  S := State;
  if Drag.HasEdge then
    S^.DragEdgeSeen := True;
  Inc(S^.DragLogN);
end;

function EdgeListZoneView(State: Pointer): TEl;
var
  List: TEl;
  I: Integer;
begin
  List := LuniCol.Key('list').W(300.0).H(300.0).ScrollY(True);
  for I := 0 to 29 do
    List.Child(LuniEl.WFull.H(40.0).OnPress(@OnEdgeListRowPress));
  Result := LuniCol.Key('root').Size(300.0, 300.0)
    .OnEdgeDrag(seLeft, 20.0, @OnEdgeZoneDrag)
    .Child(List);
end;

function EdgeFieldView(State: Pointer): TEl;
begin
  Result := LuniCol.Size(300.0, 300.0)
    .OnEdgeDrag(seLeft, 20.0, @OnEdgeFieldEdge)
    .Child(LuniEl.Size(300.0, 300.0).OnDrag(@OnEdgeFieldChartDrag));
end;

procedure TestTouchEdgeOverListNoScroll;
var
  St: TEdgeZoneState;
  RT: TLuniRuntime;
  I: Integer;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @EdgeListZoneView, 300.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(RT.ScrollMax('list') > 1.0, 'list must be scrollable');
    RT.Touch(1, tpStarted, 5.0, 150.0, 0.0);
    for I := 1 to 4 do
      RT.Touch(1, tpMoved, 5.0 + 20.0 * I, 150.0 - 2.0 * I, I * 0.01);
    RT.Touch(1, tpEnded, 85.0, 142.0, 0.05);
    for I := 1 to 10 do
      RT.Frame(1.0 / 60.0);
    Check(St.EdgeUp and not St.EdgeCancel, 'edge swipe completes');
    Check(RT.ScrollOffset('list') < 0.5, 'vertical list did not pan when edge claimed');
    Check(St.RowTaps = 0, 'edge swipe must not tap rows');
    WriteLn('[PASS] Touch edge swipe over ScrollY list (edge_drag_tests zone)');
  finally
    RT.Free;
  end;
end;

procedure TestTouchEdgeSwipeCancelled;
var
  St: TEdgeZoneState;
  RT: TLuniRuntime;
  Ups: Integer;
  I: Integer;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @EdgeListZoneView, 300.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 5.0, 150.0, 0.0);
    RT.Touch(1, tpMoved, 40.0, 150.0, 0.01);
    RT.Touch(1, tpCancelled, 40.0, 150.0, 0.02);
    RT.Frame(1.0 / 60.0);
    Ups := 0;
    for I := 0 to St.LogN - 1 do
      if St.LogPhase[I] = dpUp then
        Inc(Ups);
    Check(Ups = 1, 'exactly one edge Up on cancel');
    Check(St.EdgeCancel, 'edge Up is cancelled');
    Check(St.RowTaps = 0, 'cancelled edge must not tap');
    Check(not RT.Touching, 'touch cleared');
    WriteLn('[PASS] Touch cancelled edge swipe');
  finally
    RT.Free;
  end;
end;

procedure TestTouchEdgeDragDataAcrossPhases;
var
  St: TEdgeZoneState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @EdgeListZoneView, 300.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    TouchSwipe(RT, 5.0, 150.0, 85.0, 150.0);
    Check(St.LogN = 6, 'down + 4 moves + up');
    Check(St.LogPhase[0] = dpDown, 'first Down');
    Check(Abs(St.LogData[0] - 7.0) < 0.01, 'Down data=7');
    Check(St.LogPhase[5] = dpUp, 'last Up');
    Check(Abs(St.LogData[5] - 11.0) < 0.01, 'Up data=11 after 4 moves');
    WriteLn('[PASS] Touch edge Drag.Data carries across phases');
  finally
    RT.Free;
  end;
end;

type
  PAtOnceSliderState = ^TAtOnceSliderState;
  TAtOnceSliderState = record
    SliderMove: Boolean;
    SliderUp: Boolean;
    Menus: Integer;
    EdgeEvents: Integer;
  end;

procedure OnAtOnceSliderDrag(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
var
  S: PAtOnceSliderState;
begin
  S := State;
  if Drag.Phase = dpMove then S^.SliderMove := True;
  if Drag.Phase = dpUp then S^.SliderUp := True;
end;

procedure OnAtOnceSliderMenu(State: Pointer; const Ev: TLuniPointerEvent; var Tx: TLuniTx);
begin
  Inc(PAtOnceSliderState(State)^.Menus);
end;

function AtOnceSliderZoneView(State: Pointer): TEl;
begin
  Result := LuniCol.Key('root').Size(300.0, 300.0)
    .OnEdgeDrag(seLeft, 20.0, @OnEdgeZoneDrag)
    .Child(LuniEl.Key('slider').Size(300.0, 60.0).TouchDragsAtOnce
      .OnSecondaryPress(@OnAtOnceSliderMenu)
      .OnDrag(@OnAtOnceSliderDrag));
end;

procedure TestTouchAtOnceDragAlongEdgeNoHold;
var
  St: TAtOnceSliderState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @AtOnceSliderZoneView, 300.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 5.0, 20.0, 0.0);
    RT.Frame(0.8);
    RT.Touch(1, tpMoved, 5.0, 50.0, 0.81);
    RT.Touch(1, tpEnded, 5.0, 50.0, 0.82);
    RT.Frame(0.83);
    Check(St.Menus = 0, 'touch_drags_at_once suppresses long-press menu');
    Check(St.SliderMove, 'slider dragged along edge band');
    Check(St.SliderUp, 'slider drag completed');
    WriteLn('[PASS] Touch touch_drags_at_once along edge (edge_drag_tests zone)');
  finally
    RT.Free;
  end;
end;

type
  PPinchLogState = ^TPinchLogState;
  TPinchLogState = record
    N: Integer;
    SiblingN: Integer;
    Taps: Integer;
    Secondary: Integer;
    DragN: Integer;
    LastDragUp: Boolean;
    LastDragCancelled: Boolean;
    Phases: array[0..31] of TLuniGesturePhase;
    Deltas: array[0..31] of Single;
    LocalX: array[0..31] of Single;
    LocalY: array[0..31] of Single;
    MagnifyWheel: array[0..31] of Boolean;
    SiblingMagnifyWheel: array[0..31] of Boolean;
  end;

procedure OnPinchChartTap(State: Pointer);
begin
  Inc(PPinchLogState(State)^.Taps);
end;

procedure OnPinchChartSecondary(State: Pointer; const Ev: TLuniPointerEvent; var Tx: TLuniTx);
begin
  Inc(PPinchLogState(State)^.Secondary);
end;

function OnPinchMagnify(State: Pointer; const Ev: TLuniMagnifyEvent; var Tx: TLuniTx): Boolean;
var
  S: PPinchLogState;
  I: Integer;
begin
  S := State;
  I := S^.N;
  if I <= High(S^.Phases) then
  begin
    S^.Phases[I] := Ev.Phase;
    S^.Deltas[I] := Ev.Delta;
    S^.LocalX[I] := Ev.X;
    S^.LocalY[I] := Ev.Y;
    S^.MagnifyWheel[I] := Ev.Wheel;
    Inc(S^.N);
  end;
  Result := True;
end;

function OnSiblingPinchMagnify(State: Pointer; const Ev: TLuniMagnifyEvent; var Tx: TLuniTx): Boolean;
var
  S: PPinchLogState;
  I: Integer;
begin
  S := State;
  I := S^.SiblingN;
  if I <= High(S^.SiblingMagnifyWheel) then
  begin
    S^.SiblingMagnifyWheel[I] := Ev.Wheel;
    Inc(S^.SiblingN);
  end;
  Result := True;
end;

procedure OnPinchChartDrag(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
var
  S: PPinchLogState;
begin
  S := State;
  Inc(S^.DragN);
  if Drag.Phase = dpUp then
  begin
    S^.LastDragUp := True;
    S^.LastDragCancelled := Drag.Cancelled;
  end;
end;

function PinchChartView(State: Pointer): TEl;
begin
  Result := LuniCol.WFull.HFull
    .Child(LuniEl.Key('chart').Absolute(50.0, 50.0).Size(200.0, 200.0)
      .OnPress(@OnPinchChartTap).OnMagnify(@OnPinchMagnify));
end;

function PinchOwnerChartView(State: Pointer): TEl;
begin
  Result := LuniCol.WFull.HFull
    .Child(LuniEl.Key('chart').Absolute(50.0, 50.0).Size(200.0, 200.0)
      .OnPress(@OnPinchChartTap).OnSecondaryPress(@OnPinchChartSecondary)
      .OnDrag(@OnPinchChartDrag).OnMagnify(@OnPinchMagnify))
    .Child(LuniEl.Key('sibling').Absolute(270.0, 50.0).Size(100.0, 200.0)
      .OnMagnify(@OnSiblingPinchMagnify));
end;

type
  PPinchChartRigState = ^TPinchChartRigState;
  TPinchChartRigState = record
    Log: TPinchLogState;
    ModalOpen: Boolean;
    UseInertChart: Boolean;
    AcceptMagnify: Boolean;
    ShowChart: Boolean;
    LiveOnly: Boolean;
    LiveZoom: TLiveFloat;
    PinchLiveZoom: Single;
  end;

function OnPinchRigMagnify(State: Pointer; const Ev: TLuniMagnifyEvent; var Tx: TLuniTx): Boolean;
var
  Rig: PPinchChartRigState;
  Z: Single;
begin
  Rig := State;
  OnPinchMagnify(@Rig^.Log, Ev, Tx);
  if Rig^.LiveOnly then
  begin
    TxLiveOnly(Tx);
    if Ev.Phase <> gpEnded then
    begin
      Z := Rig^.PinchLiveZoom * (1.0 + Ev.Delta);
      if Z < 0.1 then Z := 0.1
      else if Z > 8.0 then Z := 8.0;
      Rig^.PinchLiveZoom := Z;
      LiveFloatSet(Rig^.LiveZoom, Z);
    end;
  end;
  Result := Rig^.AcceptMagnify;
end;

procedure OnPinchRigTap(State: Pointer);
begin
  OnPinchChartTap(@PPinchChartRigState(State)^.Log);
end;

procedure OnPinchRigSecondary(State: Pointer; const Ev: TLuniPointerEvent; var Tx: TLuniTx);
begin
  OnPinchChartSecondary(@PPinchChartRigState(State)^.Log, Ev, Tx);
end;

procedure OnPinchRigDrag(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
begin
  OnPinchChartDrag(@PPinchChartRigState(State)^.Log, Drag, Tx);
end;

function PinchChartRigView(State: Pointer): TEl;
var
  S: PPinchChartRigState;
  ChartEl, Body: TEl;
begin
  S := State;
  Body := LuniCol.Key('body').WFull.H(1200.0);
  if S^.ShowChart then
  begin
    ChartEl := LuniEl.Key('chart').Absolute(50.0, 50.0).Size(200.0, 200.0)
      .OnPress(@OnPinchRigTap).OnSecondaryPress(@OnPinchRigSecondary)
      .OnDrag(@OnPinchRigDrag).OnMagnify(@OnPinchRigMagnify);
    if S^.UseInertChart then
      ChartEl := ChartEl.Inert;
    Body := Body.Child(ChartEl);
  end;
  Body := Body.Child(LuniEl.Key('sibling').Absolute(270.0, 50.0).Size(100.0, 200.0)
    .OnMagnify(@OnSiblingPinchMagnify));
  Result := LuniCol.WFull.HFull
    .Child(KitScrollArea('list_chart', 400.0, 400.0, True).Child(Body));
  if S^.ModalOpen then
    Result.Child(LuniEl.Key('sheet').Absolute(10.0, 10.0).Size(80.0, 80.0).Modal);
end;

type
  PNestedPinchState = ^TNestedPinchState;
  TNestedPinchState = record
    InnerN: Integer;
    OuterN: Integer;
    OuterTakes: Boolean;
  end;

function OnNestedInnerMagnify(State: Pointer; const Ev: TLuniMagnifyEvent; var Tx: TLuniTx): Boolean;
begin
  Inc(PNestedPinchState(State)^.InnerN);
  Result := False;
end;

function OnNestedOuterMagnify(State: Pointer; const Ev: TLuniMagnifyEvent; var Tx: TLuniTx): Boolean;
begin
  Inc(PNestedPinchState(State)^.OuterN);
  Result := PNestedPinchState(State)^.OuterTakes;
end;

function NestedDecliningPinchView(State: Pointer): TEl;
begin
  Result := LuniEl.Key('outer').Size(200.0, 200.0).OnMagnify(@OnNestedOuterMagnify)
    .Child(LuniEl.Key('inner').Size(100.0, 100.0).OnMagnify(@OnNestedInnerMagnify));
end;

function PinchScrollPanView(State: Pointer): TEl;
var
  Body: TEl;
begin
  Body := LuniCol.Key('body').WFull.H(1200.0)
    .Child(LuniEl.Key('chart').Size(400.0, 400.0).OnMagnify(@OnPinchMagnify));
  Result := LuniCol.WFull.HFull
    .Child(KitScrollArea('list_pinch', 400.0, 400.0, True).Child(Body));
end;

procedure TestTwoFingerPinchSpanSlop;
var
  St: TPinchLogState;
  RT: TLuniRuntime;
  Expected: Single;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @PinchChartView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 100.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 200.0, 150.0, 0.01);
    RT.Frame(1.0 / 60.0);
    Check(RT.Touching, 'two-finger pinch session active');
    Check(St.N = 0, 'landing waits for span slop');
    RT.Touch(2, tpMoved, 216.0, 150.0, 0.02);
    RT.Frame(1.0 / 60.0);
    Check(St.N = 0, 'span change within SPAN_SLOP emits nothing');
    RT.Touch(2, tpMoved, 226.0, 150.0, 0.03);
    RT.Frame(1.0 / 60.0);
    Check(St.N = 2, 'Began + Moved after slop');
    Check(St.Phases[0] = gpBegan, 'first magnify Began');
    Check(St.Deltas[0] = 0.0, 'Began delta zero');
    Check(St.Phases[1] = gpMoved, 'second magnify Moved');
    Expected := 126.0 / 116.0 - 1.0;
    Check(Abs(St.Deltas[1] - Expected) < 1e-3, 'slop-subtracted first move delta');
    RT.Touch(2, tpEnded, 226.0, 150.0, 0.04);
    RT.Frame(1.0 / 60.0);
    Check(St.N = 3, 'Ended after lifting finger 2');
    Check(St.Phases[2] = gpEnded, 'third magnify Ended');
    Check(RT.Touching, 'finger 1 still down in PostPinch');
    RT.Touch(1, tpEnded, 0.0, 150.0, 0.05);
    RT.Frame(1.0 / 60.0);
    Check(St.N = 3, 'no second Ended after finger 1 lifts');
    Check(St.Taps = 0, 'PostPinch lift must not tap');
    Check(not RT.Touching, 'idle after final lift');
    WriteLn('[PASS] Two-finger pinch span slop (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestPinchBelowSlopLifting;
var
  St: TPinchLogState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @PinchChartView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 100.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 200.0, 150.0, 0.01);
    RT.Touch(2, tpMoved, 210.0, 150.0, 0.02);
    RT.Touch(2, tpEnded, 210.0, 150.0, 0.03);
    Check(RT.Touching, 'PostPinch with finger 1 down after sub-slop lift');
    RT.Touch(1, tpEnded, 100.0, 150.0, 0.04);
    RT.Frame(1.0 / 60.0);
    Check(St.N = 0, 'sub-slop pinch emits no magnify');
    Check(St.Taps = 0, 'cancelled press prevents tap');
    Check(not RT.Touching, 'idle after both lift');
    WriteLn('[PASS] Pinch below slop lifting (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestPinchPostPinchRatcheting;
var
  St: TPinchLogState;
  RT: TLuniRuntime;
  DragsBefore: Integer;
  Expected: Single;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @PinchChartView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 100.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 160.0, 150.0, 0.01);
    RT.Touch(2, tpMoved, 200.0, 150.0, 0.02);
    RT.Touch(2, tpEnded, 200.0, 150.0, 0.03);
    RT.Frame(1.0 / 60.0);
    Check(St.N = 3, 'first pinch Began+Moved+Ended');
    Check(St.Phases[2] = gpEnded, 'first pinch ended phase');
    Check(RT.Touching, 'PostPinch touching after lift finger 2');
    DragsBefore := St.DragN;
    RT.Touch(1, tpMoved, 130.0, 150.0, 0.04);
    RT.Frame(1.0 / 60.0);
    Check(St.N = 3, 'PostPinch move emits no magnify');
    Check(St.DragN = DragsBefore, 'PostPinch move emits no drag');
    RT.Touch(3, tpStarted, 190.0, 150.0, 0.05);
    RT.Touch(3, tpMoved, 220.0, 150.0, 0.06);
    RT.Touch(3, tpEnded, 220.0, 150.0, 0.07);
    RT.Frame(1.0 / 60.0);
    Check(St.N = 6, 'ratcheting second pinch adds Began+Moved+Ended');
    Check(St.Phases[3] = gpBegan, 'second pinch began');
    Check(St.Phases[4] = gpMoved, 'second pinch moved');
    Expected := 90.0 / 76.0 - 1.0;
    Check(Abs(St.Deltas[4] - Expected) < 1e-3, 'second pinch slop delta from updated anchor');
    Check(St.Phases[5] = gpEnded, 'second pinch ended');
    Check(RT.Touching, 'still touching after second pinch');
    RT.Touch(1, tpEnded, 130.0, 150.0, 0.08);
    RT.Frame(1.0 / 60.0);
    Check(St.N = 6, 'no extra Ended on final lift');
    Check(St.Taps = 0, 'PostPinch ratchet must not tap');
    Check(not RT.Touching, 'idle after finger 1 lifts');
    WriteLn('[PASS] Pinch PostPinch ratcheting (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestPinchOwnerLockOverSibling;
var
  St: TPinchLogState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @PinchOwnerChartView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 100.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 160.0, 150.0, 0.01);
    RT.Touch(2, tpMoved, 186.0, 150.0, 0.02);
    RT.Frame(1.0 / 60.0);
    Check(St.N = 2, 'pinch began on chart');
    Check(St.SiblingN = 0, 'sibling idle at pinch start');
    RT.Touch(1, tpMoved, 260.0, 150.0, 0.03);
    RT.Touch(2, tpMoved, 380.0, 150.0, 0.04);
    RT.Frame(1.0 / 60.0);
    Check(St.N = 4, 'locked chart receives moves over sibling');
    Check(St.SiblingN = 0, 'sibling must not steal active pinch');
    Check(Abs(St.LocalX[3] - 270.0) < 1.0, 'local X relative to chart owner at drifted mid');
    WriteLn('[PASS] Pinch owner lock over sibling (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestPinchNearEdgeLocksChartOwner;
var
  St: TPinchLogState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @PinchOwnerChartView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 240.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 248.0, 150.0, 0.01);
    RT.Touch(2, tpMoved, 270.0, 150.0, 0.02);
    RT.Touch(2, tpEnded, 270.0, 150.0, 0.03);
    RT.Touch(1, tpEnded, 240.0, 150.0, 0.04);
    RT.Frame(1.0 / 60.0);
    Check(St.N = 3, 'chart receives Began, Moved, Ended despite mid crossing edge during slop');
    Check(St.Phases[0] = gpBegan, 'first magnify Began');
    Check(Abs(St.LocalX[0] - 205.0) < 1.0, 'Began uses live mid in chart local coords');
    Check(St.SiblingN = 0, 'sibling magnify idle');
    WriteLn('[PASS] Pinch near-edge owner lock (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestPinchCancelsActiveDragAndHold;
var
  St: TPinchLogState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @PinchOwnerChartView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 100.0, 150.0, 0.0);
    Check(RT.TouchHoldDeadline > 0.0, 'pending touch arms hold timer');
    Check(RT.Pressing, 'single touch pressing before slop');
    RT.Touch(1, tpMoved, 120.0, 150.0, 0.02);
    RT.Touch(2, tpStarted, 200.0, 150.0, 0.03);
    Check(RT.TouchHoldDeadline < 0.0, 'pinch clears hold wake deadline');
    Check(not RT.Pressing, 'pinch drops pointer press state');
    RT.Touch(2, tpMoved, 230.0, 150.0, 0.04);
    RT.Touch(2, tpEnded, 230.0, 150.0, 0.05);
    RT.Touch(1, tpEnded, 120.0, 150.0, 0.06);
    RT.Frame(1.0);
    Check(St.Taps = 0, 'pinch after drag must not click');
    Check(St.LastDragUp, 'chart drag received Up');
    Check(St.LastDragCancelled, 'active drag Up must be cancelled');
    Check(St.N = 3, 'pinch Began+Moved+Ended after drag cancel');
    WriteLn('[PASS] Pinch cancels active drag and hold (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestPinchStopsTouchPanWithoutFling;
var
  St: TPinchLogState;
  RT: TLuniRuntime;
  Panned: Single;
  I: Integer;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @PinchScrollPanView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(RT.ScrollMax('list_pinch') > 90.0, 'scroll list must pan enough');
    RT.Touch(1, tpStarted, 150.0, 300.0, 0.0);
    for I := 1 to 5 do
      RT.Touch(1, tpMoved, 150.0, 300.0 - 20.0 * I, I * 0.01);
    RT.Frame(1.0 / 60.0);
    Panned := RT.ScrollOffset('list_pinch');
    Check(Panned >= 90.0, 'finger 1 must be panning list');
    RT.Touch(2, tpStarted, 250.0, 200.0, 0.055);
    RT.Touch(1, tpMoved, 120.0, 150.0, 0.065);
    RT.Touch(2, tpMoved, 280.0, 150.0, 0.075);
    RT.Touch(2, tpEnded, 280.0, 150.0, 0.085);
    RT.Touch(1, tpEnded, 120.0, 150.0, 0.095);
    for I := 1 to 30 do
      RT.Frame(1.0 / 60.0);
    Check(Abs(RT.ScrollOffset('list_pinch') - Panned) < 0.5,
      'pinch stops pan with zero fling');
    Check(St.Taps = 0, 'pinch mid-pan must not tap');
    Check(St.N >= 3, 'pinch emits magnify phases');
    Check(St.Phases[0] = gpBegan, 'magnify began');
    Check(St.Phases[St.N - 1] = gpEnded, 'magnify ended');
    WriteLn('[PASS] Pinch stops touch pan without fling (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

type
  PMultiGestureState = ^TMultiGestureState;
  TMultiGestureState = record
    WheelN: Integer;
    MagnifyN: Integer;
    RotateN: Integer;
    EvN: Integer;
    EvKind: array[0..31] of Integer;
    PanX: Single;
    PanY: Single;
    WheelPhases: array[0..15] of TLuniGesturePhase;
    WheelDx: array[0..15] of Single;
    WheelDy: array[0..15] of Single;
    WheelTouch: array[0..15] of Boolean;
    WheelPrecise: array[0..15] of Boolean;
    RotatePhases: array[0..15] of TLuniGesturePhase;
    RotateDegrees: array[0..15] of Single;
    TotalAngle: Single;
  end;

procedure MultiGesturePushKind(S: PMultiGestureState; Kind: Integer);
begin
  if S^.EvN <= High(S^.EvKind) then
  begin
    S^.EvKind[S^.EvN] := Kind;
    Inc(S^.EvN);
  end;
end;

function OnMultiCanvasWheel(State: Pointer; const Ev: TLuniWheelEvent; var Tx: TLuniTx): Boolean;
var
  S: PMultiGestureState;
  I: Integer;
begin
  S := State;
  MultiGesturePushKind(S, 0);
  I := S^.WheelN;
  if I <= High(S^.WheelPhases) then
  begin
    S^.WheelPhases[I] := Ev.Phase;
    S^.WheelDx[I] := Ev.Dx;
    S^.WheelDy[I] := Ev.Dy;
    S^.WheelTouch[I] := Ev.Touch;
    S^.WheelPrecise[I] := Ev.Precise;
    Inc(S^.WheelN);
  end;
  S^.PanX := S^.PanX + Ev.Dx;
  S^.PanY := S^.PanY + Ev.Dy;
  Result := True;
end;

function OnMultiCanvasMagnify(State: Pointer; const Ev: TLuniMagnifyEvent; var Tx: TLuniTx): Boolean;
begin
  MultiGesturePushKind(PMultiGestureState(State), 1);
  Inc(PMultiGestureState(State)^.MagnifyN);
  Result := True;
end;

function OnMultiCanvasRotate(State: Pointer; const Ev: TLuniRotateEvent; var Tx: TLuniTx): Boolean;
var
  S: PMultiGestureState;
  I: Integer;
begin
  S := State;
  MultiGesturePushKind(S, 2);
  I := S^.RotateN;
  if I <= High(S^.RotatePhases) then
  begin
    S^.RotatePhases[I] := Ev.Phase;
    S^.RotateDegrees[I] := Ev.Degrees;
    Inc(S^.RotateN);
  end;
  S^.TotalAngle := S^.TotalAngle + Ev.Degrees;
  Result := True;
end;

procedure Finger2AtSpanDegrees(AnchorX, AnchorY, Span, Deg: Single; out X, Y: Single);
var
  Rad: Single;
begin
  Rad := Deg * Pi / 180.0;
  X := AnchorX + Span * Cos(Rad);
  Y := AnchorY - Span * Sin(Rad);
end;

function MultiGestureCanvasView(State: Pointer): TEl;
begin
  Result := LuniCol.WFull.HFull
    .Child(LuniEl.Key('chart').Absolute(50.0, 50.0).Size(200.0, 200.0)
      .OnWheel(@OnMultiCanvasWheel).OnMagnify(@OnMultiCanvasMagnify)
      .OnRotate(@OnMultiCanvasRotate));
end;

function RotateOnlyCanvasView(State: Pointer): TEl;
begin
  Result := LuniCol.WFull.HFull
    .Child(LuniEl.Key('chart').Absolute(50.0, 50.0).Size(200.0, 200.0)
      .OnRotate(@OnMultiCanvasRotate));
end;

type
  PCanvasParityState = ^TCanvasParityState;
  TCanvasParityState = record
    AcceptWheel: Boolean;
    EnableWheel: Boolean;
    EnableMagnify: Boolean;
    EnableRotate: Boolean;
    LiveOnly: Boolean;
    WheelN: Integer;
    MagnifyN: Integer;
    RotateN: Integer;
    SiblingWheelN: Integer;
    SiblingMagnifyN: Integer;
    SiblingRotateN: Integer;
    WheelPhases: array[0..15] of TLuniGesturePhase;
    EvKind: array[0..31] of Integer;
    EvN: Integer;
  end;

procedure CanvasParityPushKind(S: PCanvasParityState; Kind: Integer);
begin
  if S^.EvN <= High(S^.EvKind) then
  begin
    S^.EvKind[S^.EvN] := Kind;
    Inc(S^.EvN);
  end;
end;

function OnCanvasParityWheel(State: Pointer; const Ev: TLuniWheelEvent; var Tx: TLuniTx): Boolean;
var
  S: PCanvasParityState;
  I: Integer;
begin
  S := State;
  CanvasParityPushKind(S, 0);
  I := S^.WheelN;
  if I <= High(S^.WheelPhases) then
  begin
    S^.WheelPhases[I] := Ev.Phase;
    Inc(S^.WheelN);
  end;
  if S^.LiveOnly then
    TxLiveOnly(Tx);
  Result := S^.AcceptWheel;
end;

function OnCanvasParityMagnify(State: Pointer; const Ev: TLuniMagnifyEvent; var Tx: TLuniTx): Boolean;
var
  S: PCanvasParityState;
begin
  S := State;
  CanvasParityPushKind(S, 1);
  Inc(S^.MagnifyN);
  if S^.LiveOnly then
    TxLiveOnly(Tx);
  Result := True;
end;

function OnCanvasParityRotate(State: Pointer; const Ev: TLuniRotateEvent; var Tx: TLuniTx): Boolean;
var
  S: PCanvasParityState;
begin
  S := State;
  CanvasParityPushKind(S, 2);
  Inc(S^.RotateN);
  if S^.LiveOnly then
    TxLiveOnly(Tx);
  Result := True;
end;

function OnCanvasParitySiblingWheel(State: Pointer; const Ev: TLuniWheelEvent; var Tx: TLuniTx): Boolean;
begin
  Inc(PCanvasParityState(State)^.SiblingWheelN);
  Result := True;
end;

function OnCanvasParitySiblingMagnify(State: Pointer; const Ev: TLuniMagnifyEvent; var Tx: TLuniTx): Boolean;
begin
  Inc(PCanvasParityState(State)^.SiblingMagnifyN);
  Result := True;
end;

function OnCanvasParitySiblingRotate(State: Pointer; const Ev: TLuniRotateEvent; var Tx: TLuniTx): Boolean;
begin
  Inc(PCanvasParityState(State)^.SiblingRotateN);
  Result := True;
end;

function CanvasParityScrollView(State: Pointer): TEl;
var
  S: PCanvasParityState;
  Chart, Sibling, Body: TEl;
begin
  S := State;
  Chart := LuniEl.Key('chart').Absolute(50.0, 50.0).Size(200.0, 200.0);
  if S^.EnableWheel then
    Chart := Chart.OnWheel(@OnCanvasParityWheel);
  if S^.EnableMagnify then
    Chart := Chart.OnMagnify(@OnCanvasParityMagnify);
  if S^.EnableRotate then
    Chart := Chart.OnRotate(@OnCanvasParityRotate);
  Sibling := LuniEl.Key('sibling').Absolute(270.0, 50.0).Size(100.0, 200.0)
    .OnWheel(@OnCanvasParitySiblingWheel)
    .OnMagnify(@OnCanvasParitySiblingMagnify)
    .OnRotate(@OnCanvasParitySiblingRotate);
  Body := LuniCol.Key('body').WFull.H(1200.0).Child(Chart).Child(Sibling);
  Result := LuniCol.WFull.HFull
    .Child(KitScrollArea('list', 400.0, 400.0, True).Child(Body));
end;

function CanvasParityEvKindPresent(const S: TCanvasParityState; Kind: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to S.EvN - 1 do
    if S.EvKind[I] = Kind then
      Exit(True);
end;

procedure TestTouchPanOwnerLocksAllChannelsLiveOnly;
var
  St: TCanvasParityState;
  RT: TLuniRuntime;
  CommitsBefore: Integer;
begin
  FillChar(St, SizeOf(St), 0);
  St.AcceptWheel := True;
  St.EnableWheel := True;
  St.EnableMagnify := True;
  St.EnableRotate := True;
  St.LiveOnly := True;
  RT := TLuniRuntime.Create(@St, @CanvasParityScrollView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 110.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 190.0, 150.0, 0.01);
    RT.Frame(1.0 / 60.0);
    CommitsBefore := RT.ViewCommitCount;
    RT.Touch(1, tpMoved, 120.0, 160.0, 0.02);
    RT.Touch(2, tpMoved, 230.0, 110.0, 0.03);
    RT.Frame(1.0 / 60.0);
    RT.Touch(1, tpMoved, 280.0, 150.0, 0.04);
    RT.Touch(2, tpMoved, 370.0, 120.0, 0.05);
    RT.Touch(2, tpEnded, 370.0, 120.0, 0.06);
    RT.Touch(1, tpEnded, 280.0, 150.0, 0.07);
    RT.Frame(1.0 / 60.0);
    Check(RT.ViewCommitCount = CommitsBefore,
      'live_only skips view commits across wheel, magnify, and rotate');
    Check((St.SiblingWheelN = 0) and (St.SiblingMagnifyN = 0) and (St.SiblingRotateN = 0),
      'all three channel owners stay locked to chart across bounds');
    Check(CanvasParityEvKindPresent(St, 0), 'wheel events on chart');
    Check(CanvasParityEvKindPresent(St, 1), 'magnify events on chart');
    Check(CanvasParityEvKindPresent(St, 2), 'rotate events on chart');
    WriteLn('[PASS] Touch pan owner locks all channels + live_only (touch_multi_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestDecliningTouchWheelNeverScrollsList;
var
  St: TCanvasParityState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  St.AcceptWheel := False;
  St.EnableWheel := True;
  St.EnableMagnify := False;
  St.EnableRotate := False;
  RT := TLuniRuntime.Create(@St, @CanvasParityScrollView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 110.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 190.0, 150.0, 0.01);
    RT.Touch(1, tpMoved, 110.0, 90.0, 0.02);
    RT.Touch(2, tpMoved, 190.0, 90.0, 0.03);
    RT.Touch(2, tpEnded, 190.0, 90.0, 0.04);
    RT.Touch(1, tpEnded, 110.0, 90.0, 0.05);
    RT.Frame(1.0 / 60.0);
    Check(Abs(RT.ScrollOffset('list')) < 0.01, 'declining touch on_wheel must never scroll outer list');
    Check(St.WheelN = 1, 'only Began offered; declined owner ignores Moved/Ended');
    Check(St.WheelPhases[0] = gpBegan, 'declined wheel lone event is Began');
    St.WheelN := 0;
    St.EvN := 0;
    RT.TouchWheel(150.0, 150.0, 0.0, -40.0);
    RT.Frame(1.0 / 60.0);
    Check(Abs(RT.ScrollOffset('list')) < 0.01, 'direct touch WheelEvent never falls through to scroll view');
    WriteLn('[PASS] Declining touch wheel never scrolls list (touch_multi_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestMagnifyOnlyInScrollListNeverScrollsOuter;
var
  St: TCanvasParityState;
  RT: TLuniRuntime;
  I: Integer;
begin
  FillChar(St, SizeOf(St), 0);
  St.AcceptWheel := True;
  St.EnableWheel := False;
  St.EnableMagnify := True;
  St.EnableRotate := False;
  RT := TLuniRuntime.Create(@St, @CanvasParityScrollView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 110.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 190.0, 150.0, 0.01);
    RT.Touch(1, tpMoved, 90.0, 90.0, 0.02);
    RT.Touch(2, tpMoved, 210.0, 90.0, 0.03);
    RT.Touch(2, tpEnded, 210.0, 90.0, 0.04);
    RT.Touch(1, tpEnded, 90.0, 90.0, 0.05);
    RT.Frame(1.0 / 60.0);
    Check(Abs(RT.ScrollOffset('list')) < 0.01, 'magnify-only pinch must not scroll outer list');
    Check(St.MagnifyN > 0, 'magnify events delivered');
    for I := 0 to St.EvN - 1 do
      Check(St.EvKind[I] = 1, 'log is magnify-only');
    WriteLn('[PASS] Magnify-only in scroll list never scrolls outer (touch_multi_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestPinchTwistFiveDegreesSkipsRotateThenFires;
var
  St: TMultiGestureState;
  RT: TLuniRuntime;
  X2, Y2: Single;
  I: Integer;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @MultiGestureCanvasView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 100.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 200.0, 150.0, 0.01);
    Finger2AtSpanDegrees(100.0, 150.0, 140.0, 5.0, X2, Y2);
    RT.Touch(2, tpMoved, X2, Y2, 0.02);
    RT.Frame(1.0 / 60.0);
    Check(St.MagnifyN > 0, 'span spread emits magnify');
    Check(St.RotateN = 0, '5 deg twist within ROTATE_SLOP stays silent');
    Finger2AtSpanDegrees(100.0, 150.0, 140.0, 20.0, X2, Y2);
    RT.Touch(2, tpMoved, X2, Y2, 0.03);
    Finger2AtSpanDegrees(100.0, 150.0, 140.0, 35.0, X2, Y2);
    RT.Touch(2, tpMoved, X2, Y2, 0.04);
    RT.Touch(2, tpEnded, X2, Y2, 0.05);
    RT.Touch(1, tpEnded, 100.0, 150.0, 0.06);
    RT.Frame(1.0 / 60.0);
    Check(St.RotateN = 4, 'rotate Began + 2 Moved + Ended');
    Check(St.RotatePhases[0] = gpBegan, 'rotate began');
    Check(St.RotateDegrees[0] = 0.0, 'began degrees zero');
    Check(St.RotatePhases[1] = gpMoved, 'first rotate move');
    Check(Abs(St.RotateDegrees[1] - 12.0) < 0.1, 'slop-subtracted first rotate step');
    Check(St.RotatePhases[2] = gpMoved, 'second rotate move');
    Check(Abs(St.RotateDegrees[2] - 15.0) < 0.1, 'second rotate step delta');
    Check(St.RotatePhases[3] = gpEnded, 'rotate ended');
    Check(Abs(St.TotalAngle - 27.0) < 0.1, 'total rotated angle');
    for I := 0 to St.EvN - 1 do
      Check((St.EvKind[I] = 2) or (St.EvKind[I] = 1) or (St.EvKind[I] = 0),
        'only wheel/magnify/rotate in log');
    WriteLn('[PASS] Pinch twist 5 deg silent then rotate slop (touch_multi_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestRotateBelowMinSpanIgnored;
var
  St: TMultiGestureState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @RotateOnlyCanvasView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 150.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 150.0, 150.0, 0.01);
    RT.Touch(2, tpMoved, 155.0, 150.0, 0.02);
    RT.Touch(2, tpMoved, 150.0, 145.0, 0.03);
    RT.Touch(2, tpEnded, 150.0, 145.0, 0.04);
    RT.Touch(1, tpEnded, 150.0, 150.0, 0.05);
    RT.Frame(1.0 / 60.0);
    Check(St.RotateN = 0, 'span below MIN_SPAN never triggers rotation');
    Check(St.EvN = 0, 'no rotate events below min span');
    WriteLn('[PASS] Rotate below MIN_SPAN ignored (touch_multi_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestRotateWrapAcross180BranchCut;
var
  St: TMultiGestureState;
  RT: TLuniRuntime;
  P0X, P0Y, P1X, P1Y, P2X, P2Y: Single;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @RotateOnlyCanvasView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Finger2AtSpanDegrees(150.0, 150.0, 60.0, 175.0, P0X, P0Y);
    Finger2AtSpanDegrees(150.0, 150.0, 60.0, -170.0, P1X, P1Y);
    Finger2AtSpanDegrees(320.0, 150.0, 60.0, -155.0, P2X, P2Y); { midpoint drifted; finger 2 on 60pt ring }
    RT.Touch(3, tpStarted, 150.0, 150.0, 0.10);
    RT.Touch(4, tpStarted, P0X, P0Y, 0.11);
    RT.Touch(4, tpMoved, P1X, P1Y, 0.12);
    RT.Frame(1.0 / 60.0);
    RT.Touch(3, tpMoved, 320.0, 150.0, 0.13);
    RT.Touch(4, tpMoved, P2X, P2Y, 0.14);
    RT.Touch(4, tpEnded, P2X, P2Y, 0.15);
    RT.Touch(3, tpEnded, 320.0, 150.0, 0.16);
    RT.Frame(1.0 / 60.0);
    Check(Abs(St.TotalAngle - 22.0) < 0.15, 'branch-cut CCW total ~22 deg');
    Check(St.RotatePhases[St.RotateN - 1] = gpEnded, 'rotate ends cleanly');
    WriteLn('[PASS] Rotate wraps across 180 branch cut (touch_multi_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestPinchWheelBeforeMagnifyOnDualMove;
var
  St: TMultiGestureState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @MultiGestureCanvasView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 100.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 140.0, 150.0, 0.01);
    RT.Touch(2, tpMoved, 180.0, 150.0, 0.02);
    RT.Frame(1.0 / 60.0);
    St.EvN := 0;
    RT.Touch(1, tpMoved, 120.0, 170.0, 0.03);
    RT.Touch(2, tpMoved, 260.0, 170.0, 0.04);
    RT.Frame(1.0 / 60.0);
    Check(St.EvN >= 2, 'wheel then magnify on dual move');
    Check(St.EvKind[0] = 0, 'wheel precedes magnify');
    Check(St.EvKind[1] = 1, 'magnify follows wheel');
    WriteLn('[PASS] Pinch wheel before magnify on dual move (touch_multi_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestPinchSymmetricWheelBeganAheadOfMagnify;
var
  St: TMultiGestureState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @MultiGestureCanvasView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 110.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 190.0, 150.0, 0.01);
    RT.Touch(1, tpMoved, 100.0, 150.0, 0.02);
    RT.Touch(2, tpMoved, 200.0, 150.0, 0.03);
    RT.Frame(1.0 / 60.0);
    Check(St.EvN = 3, 'Wheel(Began), Magnify(Began), Magnify(Moved)');
    Check(St.EvKind[0] = 0, 'first event wheel');
    Check(St.EvKind[1] = 1, 'second event magnify began');
    Check(St.EvKind[2] = 1, 'third event magnify moved');
    WriteLn('[PASS] Symmetric pinch emits wheel Began before magnify (touch_multi_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestPinchCancelsConfirmingHold;
var
  St: TPinchLogState;
  RT: TLuniRuntime;
  Attempt: Integer;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @PinchOwnerChartView, 400.0, 400.0, DefaultEnv);
  try
    RT.SetTouchHoldPolicy(thpConfirmingTimer);
    RT.SetPointerDispatch(pdBatched);
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 100.0, 150.0, 0.0);
    RT.Frame(0.6);
    Check(RT.TouchHoldConfirming, 'hold past deadline enters confirming');
    Attempt := RT.TouchHoldAttempt;
    RT.Touch(2, tpStarted, 180.0, 150.0, 0.61);
    Check(not RT.TouchHoldConfirming, 'second finger cancels confirming hold');
    Check(not RT.ConfirmTouchHold(Attempt), 'stale ConfirmHold after pinch must not fire');
    RT.Touch(2, tpEnded, 180.0, 150.0, 0.62);
    RT.Touch(1, tpEnded, 100.0, 150.0, 0.63);
    RT.Frame(0.0);
    Check((St.Taps = 0) and (St.Secondary = 0), 'no tap or secondary after pinch takeover');
    WriteLn('[PASS] Pinch cancels ConfirmingTimer hold (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestTwoFingerParallelTouchWheel;
var
  St: TMultiGestureState;
  RT: TLuniRuntime;
  I: Integer;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @MultiGestureCanvasView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 110.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 190.0, 150.0, 0.01);
    RT.Touch(1, tpMoved, 118.0, 150.0, 0.02);
    RT.Touch(2, tpMoved, 198.0, 150.0, 0.03);
    RT.Frame(1.0 / 60.0);
    Check(St.WheelN = 0, 'midpoint travel within PAN_SLOP emits nothing');
    Check(St.MagnifyN = 0, 'no magnify within pan slop');
    RT.Touch(1, tpMoved, 130.0, 150.0, 0.04);
    RT.Touch(2, tpMoved, 210.0, 150.0, 0.05);
    RT.Touch(2, tpEnded, 210.0, 150.0, 0.06);
    RT.Touch(1, tpEnded, 130.0, 150.0, 0.07);
    RT.Frame(1.0 / 60.0);
    Check(St.WheelN >= 2, 'touch wheel Began+Moved at least');
    Check(St.WheelPhases[0] = gpBegan, 'first wheel Began');
    Check(St.WheelDx[0] = 0.0, 'Began delta zero');
    Check(St.WheelPhases[St.WheelN - 1] = gpEnded, 'last wheel Ended');
    Check(St.WheelDx[St.WheelN - 1] = 0.0, 'Ended delta zero');
    for I := 0 to St.WheelN - 1 do
    begin
      Check(St.WheelTouch[I], 'touch wheel flag');
      Check(St.WheelPrecise[I], 'precise wheel flag');
    end;
    Check(Abs(St.PanX - 12.0) < 1e-3, 'slop-subtracted pan X = 12');
    Check(Abs(St.PanY) < 1e-3, 'pure horizontal pan');
    Check(St.MagnifyN = 0, 'parallel drag must not magnify');
    WriteLn('[PASS] Two-finger parallel touch wheel (touch_multi_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestThirdFingerIgnoredDuringPinch;
var
  St: TPinchLogState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @PinchChartView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 100.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 160.0, 150.0, 0.01);
    RT.Touch(2, tpMoved, 200.0, 150.0, 0.02);
    RT.Touch(3, tpStarted, 150.0, 200.0, 0.03);
    RT.Touch(3, tpMoved, 180.0, 220.0, 0.04);
    RT.Touch(3, tpEnded, 180.0, 220.0, 0.05);
    RT.Touch(2, tpMoved, 250.0, 150.0, 0.06);
    RT.Touch(1, tpEnded, 100.0, 150.0, 0.07);
    RT.Touch(2, tpEnded, 250.0, 150.0, 0.08);
    RT.Frame(1.0 / 60.0);
    Check(St.N = 4, 'third finger ignored: Began + 2 Moved + Ended');
    Check(St.Phases[0] = gpBegan, 'phase 0 Began');
    Check(St.Phases[1] = gpMoved, 'phase 1 Moved');
    Check(St.Phases[2] = gpMoved, 'phase 2 Moved after span 100->150');
    Check(Abs(St.Deltas[2] - (150.0 / 100.0 - 1.0)) < 1e-3, 'smooth continue after 3rd finger');
    Check(St.Phases[3] = gpEnded, 'phase 3 Ended');
    WriteLn('[PASS] Third finger ignored during pinch (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestCancelledFingerDuringPinch;
var
  St: TPinchLogState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @PinchChartView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 100.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 160.0, 150.0, 0.01);
    RT.Touch(2, tpMoved, 200.0, 150.0, 0.02);
    RT.Touch(1, tpCancelled, 0.0, 0.0, 0.03);
    Check(RT.Touching, 'finger 2 remains down in PostPinch');
    RT.Touch(2, tpCancelled, 0.0, 0.0, 0.04);
    RT.Frame(1.0 / 60.0);
    Check(St.N = 3, 'Began, Moved, single Ended on first cancel');
    Check(St.Phases[2] = gpEnded, 'Ended phase');
    Check(St.Deltas[2] = 0.0, 'Ended delta zero');
    Check(Abs(St.LocalX[2] - 100.0) < 1.0, 'Ended local X at last valid mid');
    Check(Abs(St.LocalY[2] - 100.0) < 1.0, 'Ended local Y at last valid mid');
    Check(St.Taps = 0, 'cancelled pinch must not tap');
    Check(not RT.Touching, 'idle after both cancel');
    WriteLn('[PASS] Cancelled finger during pinch (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestCoincidentCollapsingPinchClampMinSpan;
var
  St: TPinchLogState;
  RT: TLuniRuntime;
  I: Integer;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @PinchChartView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 150.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 150.0, 150.0, 0.01);
    RT.Touch(2, tpMoved, 150.0, 150.0, 0.02);
    RT.Touch(2, tpMoved, 170.0, 150.0, 0.03);
    RT.Touch(2, tpMoved, 150.0, 150.0, 0.04);
    RT.Touch(2, tpMoved, 154.0, 150.0, 0.05);
    RT.Touch(2, tpMoved, 182.0, 150.0, 0.06);
    RT.Touch(2, tpEnded, 182.0, 150.0, 0.07);
    RT.Touch(1, tpEnded, 150.0, 150.0, 0.08);
    RT.Frame(1.0 / 60.0);
    Check(St.N = 6, 'Began + 4 Moved + Ended without NaN');
    for I := 0 to St.N - 1 do
    begin
      Check((not IsNan(St.Deltas[I])) and (not IsInfinite(St.Deltas[I]))
        and (not IsNan(St.LocalX[I])) and (not IsInfinite(St.LocalX[I]))
        and (not IsNan(St.LocalY[I])) and (not IsInfinite(St.LocalY[I])),
        'magnify fields finite');
      Check((1.0 + St.Deltas[I]) > 0.0, 'scale factor strictly positive');
    end;
    Check(Abs(St.Deltas[1] - (20.0 / 16.0 - 1.0)) < 1e-3, 'first spread delta');
    Check(Abs(St.Deltas[2] - (16.0 / 20.0 - 1.0)) < 1e-3, 'collapse delta');
    Check(Abs(St.Deltas[3]) < 1e-3, 'held collapse delta zero');
    Check(Abs(St.Deltas[4] - (32.0 / 16.0 - 1.0)) < 1e-3, 'respread delta');
    WriteLn('[PASS] Coincident/collapsing pinch MIN_SPAN clamp (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestPinchListAreaIgnoresSecondFinger;
var
  Rig: TPinchChartRigState;
  RT: TLuniRuntime;
  Lifted, Coasted: Single;
  I: Integer;
begin
  FillChar(Rig, SizeOf(Rig), 0);
  Rig.ShowChart := True;
  Rig.AcceptMagnify := True;
  RT := TLuniRuntime.Create(@Rig, @PinchChartRigView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(RT.ScrollMax('list_chart') > 100.0, 'chart rig list scrolls');
    RT.Touch(1, tpStarted, 100.0, 350.0, 0.0);
    for I := 1 to 5 do
      RT.Touch(1, tpMoved, 100.0, 350.0 - 15.0 * I, I * 0.01);
    RT.Touch(2, tpStarted, 200.0, 300.0, 0.055);
    Check(not RT.TwoFingerGestureActive, 'second finger over list without magnify stays single');
    RT.Touch(2, tpMoved, 260.0, 300.0, 0.06);
    RT.Touch(2, tpEnded, 260.0, 300.0, 0.065);
    RT.Touch(1, tpEnded, 100.0, 275.0, 0.068);
    Lifted := RT.ScrollOffset('list_chart');
    for I := 1 to 30 do
      RT.Frame(1.0 / 60.0);
    Coasted := RT.ScrollOffset('list_chart');
    Check(Coasted > Lifted + 20.0, 'pan and fling uninterrupted');
    Check(Rig.Log.N = 0, 'no magnify over plain list');
    WriteLn('[PASS] No magnify handler area ignores second finger (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestPinchInertChartIgnoresSecondFinger;
var
  Rig: TPinchChartRigState;
  RT: TLuniRuntime;
begin
  FillChar(Rig, SizeOf(Rig), 0);
  Rig.ShowChart := True;
  Rig.AcceptMagnify := True;
  Rig.UseInertChart := True;
  RT := TLuniRuntime.Create(@Rig, @PinchChartRigView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 100.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 200.0, 150.0, 0.01);
    RT.Touch(2, tpMoved, 240.0, 150.0, 0.02);
    RT.Touch(2, tpEnded, 240.0, 150.0, 0.03);
    RT.Touch(1, tpEnded, 100.0, 150.0, 0.04);
    RT.Frame(1.0 / 60.0);
    Check(Rig.Log.N = 0, 'inert on_magnify ignores second finger');
    WriteLn('[PASS] Inert chart ignores pinch (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestPinchModalBlocksSecondFinger;
var
  Rig: TPinchChartRigState;
  RT: TLuniRuntime;
begin
  FillChar(Rig, SizeOf(Rig), 0);
  Rig.ShowChart := True;
  Rig.AcceptMagnify := True;
  Rig.ModalOpen := True;
  RT := TLuniRuntime.Create(@Rig, @PinchChartRigView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 100.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 200.0, 150.0, 0.01);
    RT.Touch(2, tpMoved, 240.0, 150.0, 0.02);
    RT.Touch(2, tpEnded, 240.0, 150.0, 0.03);
    RT.Touch(1, tpEnded, 100.0, 150.0, 0.04);
    RT.Frame(1.0 / 60.0);
    Check(Rig.Log.N = 0, 'chart behind modal ignores second finger');
    WriteLn('[PASS] Modal blocks pinch on covered chart (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestNestedDecliningPinchBubblesToOuter;
var
  St: TNestedPinchState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  St.OuterTakes := True;
  RT := TLuniRuntime.Create(@St, @NestedDecliningPinchView, 300.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 20.0, 50.0, 0.0);
    RT.Touch(2, tpStarted, 70.0, 50.0, 0.01);
    RT.Touch(2, tpMoved, 100.0, 50.0, 0.02);
    RT.Touch(1, tpMoved, 240.0, 240.0, 0.03);
    RT.Touch(2, tpMoved, 290.0, 240.0, 0.04);
    RT.Touch(2, tpEnded, 290.0, 240.0, 0.05);
    RT.Touch(1, tpEnded, 240.0, 240.0, 0.06);
    RT.Frame(1.0 / 60.0);
    Check(St.InnerN = 1, 'declining inner hears Began only');
    Check(St.OuterN = 5, 'outer owns Began + 3 Moved + Ended');
    WriteLn('[PASS] Nested declining magnify bubbles to outer (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestDeclinedPinchBeganDropsMovedAndSibling;
var
  Rig: TPinchChartRigState;
  RT: TLuniRuntime;
begin
  FillChar(Rig, SizeOf(Rig), 0);
  Rig.ShowChart := True;
  Rig.AcceptMagnify := False;
  RT := TLuniRuntime.Create(@Rig, @PinchChartRigView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 100.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 160.0, 150.0, 0.01);
    RT.Touch(2, tpMoved, 190.0, 150.0, 0.02);
    RT.Frame(1.0 / 60.0);
    Check(Rig.Log.N = 1, 'only Began offered before decline locks out Moved');
    RT.Touch(1, tpMoved, 280.0, 150.0, 0.03);
    RT.Touch(2, tpMoved, 360.0, 150.0, 0.04);
    RT.Touch(2, tpEnded, 360.0, 150.0, 0.05);
    RT.Touch(1, tpEnded, 280.0, 150.0, 0.06);
    RT.Frame(1.0 / 60.0);
    Check(Rig.Log.N = 1, 'declined pinch drops later chart magnifies');
    Check(Rig.Log.SiblingN = 0, 'declined pinch must not steal sibling');
    WriteLn('[PASS] Declined Began drops Moved/Ended (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestUnmountingPinchOwnerDropsLaterEvents;
var
  Rig: TPinchChartRigState;
  RT: TLuniRuntime;
begin
  FillChar(Rig, SizeOf(Rig), 0);
  Rig.ShowChart := True;
  Rig.AcceptMagnify := True;
  RT := TLuniRuntime.Create(@Rig, @PinchChartRigView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 100.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 160.0, 150.0, 0.01);
    RT.Touch(2, tpMoved, 190.0, 150.0, 0.02);
    RT.Frame(1.0 / 60.0);
    Check(Rig.Log.N = 2, 'pinch Began + Moved before unmount');
    Rig.ShowChart := False;
    RT.SetViewport(400.0, 400.1);
    RT.Frame(1.0 / 60.0);
    RT.SetViewport(400.0, 400.0);
    RT.Frame(1.0 / 60.0);
    RT.Touch(1, tpMoved, 280.0, 150.0, 0.03);
    RT.Touch(2, tpMoved, 360.0, 150.0, 0.04);
    RT.Touch(2, tpEnded, 360.0, 150.0, 0.05);
    RT.Touch(1, tpEnded, 280.0, 150.0, 0.06);
    RT.Frame(1.0 / 60.0);
    Check(Rig.Log.N = 2, 'unmounted owner drops subsequent magnifies');
    Check(Rig.Log.SiblingN = 0, 'sibling untouched');
    WriteLn('[PASS] Unmounting pinch owner drops events (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestTrackpadPhasedMagnifyAndPinchWheel;
var
  St: TPinchLogState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @PinchOwnerChartView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.MagnifyEvent(0.0, 100.0, 100.0, gpBegan);
    RT.Frame(1.0 / 60.0);
    RT.MagnifyEvent(0.25, 320.0, 100.0, gpMoved);
    RT.MagnifyEvent(0.0, 395.0, 395.0, gpEnded);
    RT.Frame(1.0 / 60.0);
    Check(St.N = 3, 'phased trackpad Began+Moved+Ended on locked chart');
    Check(St.SiblingN = 0, 'phased trackpad pinch stays on Began owner');
    Check(Abs(St.LocalX[1] - 270.0) < 1.0, 'Moved local X relative to chart at drifted point');

    FillChar(St, SizeOf(St), 0);
    RT.MagnifyEvent(0.0, 10.0, 10.0, gpBegan);
    Check(not RT.HasPendingInput, 'empty-space Began queues nothing');
    RT.MagnifyEvent(0.2, 100.0, 100.0, gpMoved);
    Check(not RT.HasPendingInput, 'declined phased Moved queues nothing');
    RT.MagnifyEvent(0.0, 100.0, 100.0, gpEnded);
    Check(not RT.HasPendingInput, 'declined phased Ended queues nothing');
    Check(not RT.TouchMagnifyOwnerActive, 'declined gesture owner idle');
    RT.Frame(1.0 / 60.0);
    Check(St.N = 0, 'no magnify delivered after empty-space Began');

    Check(RT.PinchWheel(100.0, 100.0, 20.0), 'ctrl wheel on chart');
    Check(RT.PinchWheel(320.0, 100.0, 20.0), 'ctrl wheel on sibling');
    RT.MagnifyEvent(0.1, 100.0, 100.0);
    RT.MagnifyEvent(0.2, 320.0, 100.0);
    RT.MagnifyEvent(0.3, 10.0, 10.0);
    RT.Frame(1.0 / 60.0);
    Check(St.N = 2, 'chart ctrl wheel + unphased magnify');
    Check(St.MagnifyWheel[0] and (not St.MagnifyWheel[1]), 'wheel then unphased on chart');
    Check(St.SiblingN = 2, 'sibling ctrl wheel + unphased magnify');
    Check(St.SiblingMagnifyWheel[0] and (not St.SiblingMagnifyWheel[1]),
      'sibling wheel then unphased');
    WriteLn('[PASS] Trackpad phased magnify + pinch wheel (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

type
  PBarPinchState = ^TBarPinchState;
  TBarPinchState = record
    MagnifyN: Integer;
  end;

function OnBarPinchMagnify(State: Pointer; const Ev: TLuniMagnifyEvent; var Tx: TLuniTx): Boolean;
begin
  Inc(PBarPinchState(State)^.MagnifyN);
  Result := True;
end;

function BarPinchWindowDragView(State: Pointer): TEl;
begin
  Result := LuniRow.Key('bar').Size(300.0, 100.0).WindowDrag
    .OnMagnify(@OnBarPinchMagnify);
end;

type
  PWindowDragBarState = ^TWindowDragBarState;
  TWindowDragBarState = record
    PressN: Integer;
  end;

procedure OnWindowDragBarPress(State: Pointer);
begin
  Inc(PWindowDragBarState(State)^.PressN);
end;

function WindowDragBarView(State: Pointer): TEl;
begin
  Result := LuniRow.Key('bar').Size(440.0, 40.0).WindowDrag
    .OnPress(@OnWindowDragBarPress);
end;

function BareWindowDragBarView(State: Pointer): TEl;
begin
  Result := LuniRow.Key('titlebar').Size(440.0, 44.0).WindowDrag;
end;

procedure TestTouchWindowDragTapWithinSlopNoPress;
var
  St: TWindowDragBarState;
  RT: TLuniRuntime;
  Action: TLuniTitlebarAction;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @WindowDragBarView, 440.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 250.0, 20.0, 0.0);
    Check(not RT.TakeTitlebarAction(Action), 'touch down must defer drag until slop');
    RT.Touch(1, tpMoved, 254.0, 23.0, 0.02);
    Check(not RT.TakeTitlebarAction(Action), 'move within slop must not drag');
    RT.Touch(1, tpEnded, 254.0, 23.0, 0.05);
    Check(St.PressN = 0, 'window-drag tap end must not synthesize on_press');
    Check(not RT.Pressing, 'window-drag tap end must release without click');
    WriteLn('[PASS] Window-drag tap within slop (touch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestTouchWindowDragEndAfterDragNoPress;
var
  St: TWindowDragBarState;
  RT: TLuniRuntime;
  Action: TLuniTitlebarAction;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @WindowDragBarView, 440.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 250.0, 20.0, 0.0);
    RT.Touch(1, tpMoved, 260.0, 20.0, 0.02);
    Check(RT.TakeTitlebarAction(Action) and (Action = luni_runtime.ltaDrag),
      'crossing slop must emit drag once');
    RT.Touch(1, tpEnded, 280.0, 30.0, 0.06);
    Check(St.PressN = 0, 'window-drag lift must not click titlebar');
    Check(not RT.Pressing, 'window-drag lift must cancel pointer');
    WriteLn('[PASS] Window-drag end after drag (touch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestTouchWindowDragCancelClearsPress;
var
  St: TWindowDragBarState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @WindowDragBarView, 440.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 250.0, 20.0, 0.0);
    RT.Touch(1, tpCancelled, 250.0, 20.0, 0.02);
    Check(St.PressN = 0, 'cancelled window-drag must not click');
    Check(not RT.Pressing, 'cancelled window-drag must clear press');
    WriteLn('[PASS] Cancelled window-drag releases cleanly (touch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestMouseDeferredWindowDrag;
var
  RT: TLuniRuntime;
  St: Byte;
  Action: TLuniTitlebarAction;
begin
  {$IFDEF UNIX}
  {$IFNDEF DARWIN}
  RT := TLuniRuntime.Create(@St, @BareWindowDragBarView, 440.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.PointerDown(250.0, 20.0);
    Check(not RT.TakeTitlebarAction(Action), 'deferred press must not drag immediately');
    RT.PointerMove(260.0, 20.0);
    Check(RT.TakeTitlebarAction(Action) and (Action = luni_runtime.ltaDrag),
      'motion past threshold must request drag once');
    RT.PointerUp(260.0, 20.0);
    WriteLn('[PASS] Mouse deferred bare window-drag (titlebar_press parity)');
  finally
    RT.Free;
  end;
  {$ENDIF}
  {$ENDIF}
end;

procedure TestTouchWindowDragDoubleTap;
var
  St: TWindowDragBarState;
  RT: TLuniRuntime;
  Action: TLuniTitlebarAction;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @BareWindowDragBarView, 440.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 250.0, 20.0, 0.0);
    Check(not RT.TakeTitlebarAction(Action), 'first touch down defers drag until slop');
    RT.Touch(1, tpMoved, 254.0, 23.0, 0.02);
    Check(not RT.TakeTitlebarAction(Action), 'move within slop must not drag');
    RT.Touch(1, tpEnded, 254.0, 23.0, 0.05);
    Check(not RT.TakeTitlebarAction(Action), 'first lift emits no titlebar action');
    RT.Touch(2, tpStarted, 251.0, 20.0, 0.15);
    Check(RT.TakeTitlebarAction(Action) and (Action = luni_runtime.ltaDoubleClick),
      'second tap within interval must double-click titlebar');
    RT.Touch(2, tpMoved, 270.0, 20.0, 0.17);
    Check(not RT.TakeTitlebarAction(Action), 'move after double-tap must not also drag');
    RT.Touch(2, tpEnded, 270.0, 20.0, 0.20);
    Check(not RT.TakeTitlebarAction(Action), 'double-tap lift must not re-emit');
    WriteLn('[PASS] Bare window-drag double-tap (touch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestMenuModeIgnoresSecondFingerPinch;
var
  St: TPinchLogState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @PinchOwnerChartView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 100.0, 150.0, 0.0);
    RT.Frame(0.6);
    Check(RT.TouchInMenu, 'long press enters menu touch mode');
    Check(St.Secondary = 1, 'hold fires secondary press');
    RT.Touch(2, tpStarted, 200.0, 150.0, 0.61);
    RT.Touch(2, tpMoved, 240.0, 150.0, 0.62);
    RT.Touch(2, tpEnded, 240.0, 150.0, 0.63);
    Check(RT.TouchInMenu, 'second finger must not leave menu mode');
    RT.Touch(1, tpEnded, 100.0, 150.0, 0.64);
    RT.Frame(0.0);
    Check(St.N = 0, 'menu mode ignores second-finger magnify');
    WriteLn('[PASS] Menu mode ignores second finger (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestWindowDraggingIgnoresSecondFingerPinch;
var
  St: TBarPinchState;
  RT: TLuniRuntime;
  Action: TLuniTitlebarAction;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @BarPinchWindowDragView, 300.0, 100.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 100.0, 50.0, 0.0);
    RT.Touch(1, tpMoved, 120.0, 50.0, 0.02);
    Check(RT.TakeTitlebarAction(Action) and (Action = luni_runtime.ltaDrag),
      'crossing slop starts window drag');
    RT.Touch(2, tpStarted, 200.0, 50.0, 0.03);
    RT.Touch(2, tpMoved, 250.0, 50.0, 0.04);
    RT.Touch(2, tpEnded, 250.0, 50.0, 0.05);
    RT.Touch(1, tpEnded, 120.0, 50.0, 0.06);
    RT.Frame(0.0);
    Check(St.MagnifyN = 0, 'window dragging must not hand off to pinch');
    WriteLn('[PASS] Window dragging ignores second finger (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestTouchPinchLiveOnlySkipsCommits;
var
  Rig: TPinchChartRigState;
  RT: TLuniRuntime;
  CommitsBefore: Integer;
begin
  FillChar(Rig, SizeOf(Rig), 0);
  Rig.ShowChart := True;
  Rig.AcceptMagnify := True;
  Rig.LiveOnly := True;
  Rig.PinchLiveZoom := 1.0;
  Rig.LiveZoom := LiveFloatNew(1.0, 0.15);
  RT := TLuniRuntime.Create(@Rig, @PinchChartRigView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 100.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 160.0, 150.0, 0.01);
    RT.Frame(1.0 / 60.0);
    CommitsBefore := RT.ViewCommitCount;
    RT.Touch(2, tpMoved, 200.0, 150.0, 0.02);
    RT.Frame(1.0 / 60.0);
    RT.Touch(2, tpMoved, 240.0, 150.0, 0.03);
    RT.Frame(1.0 / 60.0);
    Check(RT.ViewCommitCount = CommitsBefore, 'live_only touchscreen pinch skips view commits');
    Check(Rig.PinchLiveZoom > 1.5, 'live_zoom updated during pinch');
    RT.CancelPointer;
    Check(not RT.TouchMagnifyOwnerActive, 'cancel_pointer clears magnify owner');
    WriteLn('[PASS] Touch pinch live_only + cancel_pointer (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestTouchDragEdgeFieldOnEdgeVsOnDrag;
var
  St: TEdgeZoneState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @EdgeFieldView, 300.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 5.0, 100.0, 0.0);
    RT.Touch(1, tpMoved, 60.0, 100.0, 0.02);
    RT.Touch(1, tpEnded, 60.0, 100.0, 0.04);
    RT.Frame(1.0 / 60.0);
    Check(St.EdgeFieldN >= 3, 'edge handler saw down/move/up');
    Check(not St.EdgeFieldBad, 'edge drag always HasEdge Left');
    Check(St.DragLogN >= 1, 'chart on_drag heard landing');
    Check(not St.DragEdgeSeen, 'on_drag never HasEdge');
    WriteLn('[PASS] Drag.Edge on edge_drag only (not on_drag)');
  finally
    RT.Free;
  end;
end;

type
  PPtrTxShellState = ^TPtrTxShellState;
  TPtrTxShellState = record
    Edit: TLuniTextEdit;
  end;

procedure OnPtrTxBtnPress(State: Pointer; var Tx: TLuniTx);
begin
  TxCopy(Tx, 'copied-from-click');
  TxSetTitle(Tx, 'Clicked Title');
  TxRequestUrgentFrame(Tx);
  TxFocusKey(Tx, 'editor');
end;

function PtrTxShellView(State: Pointer): TEl;
var
  S: PPtrTxShellState;
begin
  S := State;
  Result := LuniCol.Size(300.0, 120.0)
    .Child(LuniEl.Key('btn').Size(120.0, 40.0).OnPressTx(@OnPtrTxBtnPress))
    .Child(KitTextInput('editor', 'hello', @S^.Edit, False, False, @ShellUrgentNoKey));
end;

procedure TestPointerDispatchImmediateTxClipboardShell;
var
  St: TPtrTxShellState;
  RT: TLuniRuntime;
  Title: string;
begin
  FillChar(St, SizeOf(St), 0);
  St.Edit := TLuniTextEdit.Create('hello');
  ClipboardSetUseMemory(True);
  ClipboardClearMemory;
  RT := TLuniRuntime.Create(@St, @PtrTxShellView, 300.0, 120.0, DefaultEnv);
  try
    RT.SetPointerDispatch(pdImmediate);
    RT.Frame(0.0);
    Check(not RT.HasImeArea, 'no ime area before focus');
    RT.PointerMove(20.0, 20.0);
    RT.PointerDown(20.0, 20.0);
    RT.PointerUp(20.0, 20.0);
    Check(ClipboardReadText = 'copied-from-click', 'TxCopy on pointer press');
    Check(RT.TakeWindowTitleChange(Title) and (Title = 'Clicked Title'), 'title from click Tx');
    Check(RT.TakeUrgentFrame, 'urgent frame from click Tx');
    Check(RT.HasImeArea, 'Tx focus updates ime area before draw');
    WriteLn('[PASS] Immediate pointer Tx copy/title/urgent/IME (pointer_dispatch_tests)');
  finally
    RT.Free;
    St.Edit.Free;
  end;
end;

procedure TestPolledKeysGate;
var
  Clicks: Integer;
  RT: TLuniRuntime;
  Ctx: TPollGateCtx;
  Redraw: Boolean;
begin
  Clicks := 0;
  RT := TLuniRuntime.Create(@Clicks, @PollGateView, 100.0, 100.0, DefaultEnv);
  try
    RT.SetPointerDispatch(pdBatched);
    RT.SetKeyboardDispatch(kdImmediate);
    RT.Frame(0.0);
    RT.PointerMove(24.0, 24.0);
    RT.PointerDown(24.0, 24.0);
    RT.PointerUp(24.0, 24.0);
    Check(RT.HasInputWaiting, 'batched pointer must keep press queued');
    Check(Clicks = 0, 'click must not drain before polled-keys handling');
    Ctx.RT := RT;
    Ctx.Calls := 0;
    Redraw := ShouldRedrawAfterPolledKeys(False, True, @PollGateImmediateStep, @Ctx);
    Check(not Redraw, 'empty fn_key/media_keys poll must not request redraw');
    Check(Ctx.Calls = 0, 'empty poll must not call immediate dispatch');
    Check(Clicks = 0, 'queued pointer must not drain on empty key poll');
    Check(RT.HasInputWaiting, 'pointer queue untouched for normal pacing');
    Ctx.Calls := 0;
    Redraw := ShouldRedrawAfterPolledKeys(True, False, @PollGateImmediateStep, @Ctx);
    Check(Redraw, 'queued keys without event loop still request redraw');
    Check(Ctx.Calls = 0, 'stop_showing skips immediate dispatch');
    Ctx.Calls := 0;
    Redraw := ShouldRedrawAfterPolledKeys(True, True, @PollGateImmediateStep, @Ctx);
    Check(not Redraw, 'immediate drain suppresses duplicate redraw');
    Check(Ctx.Calls = 1, 'dispatch_immediate_keyboard runs once');
    Check(Clicks = 1, 'queued pointer click drained');
    Check(not RT.HasInputWaiting, 'queue empty after immediate step');
    Ctx.Calls := 0;
    Redraw := ShouldRedrawAfterPolledKeys(True, True, @PollGateBatchedStep, @Ctx);
    Check(Redraw, 'batched hidden step keeps redraw request');
    Check(Ctx.Calls = 1, 'batched poll still invokes hook');
    WriteLn('[PASS] Polled keys gate (should_redraw_after_polled_keys)');
  finally
    RT.Free;
  end;
end;

procedure TestKeyboardDispatchImmediateRepeatRelease;
var
  St: TKbdRepeatState;
  RT: TLuniRuntime;
  Ev: TLuniKeyEvent;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @KbdRepeatView, 200.0, 100.0, DefaultEnv);
  try
    RT.SetFocus('root');
    RT.SetKeyboardDispatch(kdImmediate);
    RT.Frame(0.0);
    Ev := Default(TLuniKeyEvent);
    Ev.Code := lkChar;
    Ev.Text := 'x';
    Check(RT.KeyDown(Ev), 'initial press must queue/consume');
    Check(St.Presses = 1, 'immediate must drain first press');
    Check(not RT.HasInputWaiting, 'immediate press leaves no queue');
    RT.Frame(1.0 / 60.0);
    Check(St.Presses = 1, 'next frame must not redeliver first press');
    Ev.KeyRepeat := True;
    Check(RT.KeyDown(Ev), 'repeat press');
    Check(St.Presses = 2, 'immediate must drain key repeat');
    RT.Frame(1.0 / 60.0);
    Check(St.Presses = 2, 'next frame must not redeliver repeat');
    Ev.KeyRepeat := False;
    Check(RT.KeyUp(Ev), 'release');
    Check(St.Releases = 1, 'immediate must drain key up');
    RT.Frame(1.0 / 60.0);
    Check((St.Presses = 2) and (St.Releases = 1), 'paced frame must not redeliver keys');
    WriteLn('[PASS] Immediate keyboard repeat and release (keyboard_dispatch_tests)');
  finally
    RT.Free;
  end;
end;

procedure TestPointerDispatchEnvParse;
var
  Mode: TLuniPointerDispatch;
begin
  Check(ParseImmediateOrBatched('immediate') = pibImmediate, 'immediate');
  Check(ParseImmediateOrBatched(' 1 ') = pibImmediate, 'space-padded 1');
  Check(ParseImmediateOrBatched('FALSE') = pibBatched, 'FALSE -> batched');
  Check(ParseImmediateOrBatched('off') = pibBatched, 'off kill switch');
  Check(ParseImmediateOrBatched('bogus') = pibUnset, 'unknown -> unset');
  Mode := ResolvePointerDispatch(pdImmediate, 'off');
  Check(Mode = pdBatched, 'env off must kill configured immediate');
  Mode := ResolvePointerDispatch(pdBatched, 'yes');
  Check(Mode = pdImmediate, 'env yes must force immediate');
  WriteLn('[PASS] Pointer dispatch env parse (RUNE_POINTER_DISPATCH parity)');
end;

type
  PFifoState = ^TFifoState;
  TFifoState = record
    N: Integer;
    Ev: array[0..7] of AnsiString;
  end;

procedure FifoLog(State: Pointer; const Tag: AnsiString);
var
  S: PFifoState;
begin
  S := PFifoState(State);
  if S^.N <= High(S^.Ev) then
  begin
    S^.Ev[S^.N] := Tag;
    Inc(S^.N);
  end;
end;

procedure FifoHoverA(State: Pointer; Hovered: Boolean; var Tx: TLuniTx);
begin
  TxLiveOnly(Tx);
  if Hovered then FifoLog(State, 'hover-a');
end;

procedure FifoHoverB(State: Pointer; Hovered: Boolean; var Tx: TLuniTx);
begin
  TxLiveOnly(Tx);
  if Hovered then FifoLog(State, 'hover-b');
end;

procedure FifoPressA(State: Pointer);
begin FifoLog(State, 'press-a'); end;

procedure FifoPressB(State: Pointer);
begin FifoLog(State, 'press-b'); end;

function FifoWindowKey(State: Pointer; const Ev: TLuniKeyEvent; var Tx: TLuniTx): Boolean;
begin
  TxLiveOnly(Tx);
  if Ev.Code = lkReturn then
  begin
    FifoLog(State, 'key');
    Exit(True);
  end;
  Result := False;
end;

function FifoOrderView(State: Pointer): TEl;
begin
  Result := LuniCol.Size(200.0, 120.0)
    .Child(LuniEl.Key('a').Size(100.0, 50.0).OnHoverChange(@FifoHoverA).OnPress(@FifoPressA))
    .Child(LuniEl.Key('b').Size(100.0, 50.0).OnHoverChange(@FifoHoverB).OnPress(@FifoPressB));
end;

procedure TestPointerDispatchFifoOrder;
var
  St: TFifoState;
  RT: TLuniRuntime;
  Ev: TLuniKeyEvent;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @FifoOrderView, 200.0, 120.0, DefaultEnv);
  try
    RT.SetPointerDispatch(pdImmediate);
    RT.SetWindowOnKey(@FifoWindowKey);
    RT.Frame(0.0);
    Ev := Default(TLuniKeyEvent);
    Ev.Code := lkReturn;
    Check(RT.KeyDown(Ev), 'window on_key must accept Return');
    Check(RT.HasInputWaiting, 'key must stay queued until immediate drain');
    RT.PointerMove(25.0, 75.0);
    RT.PointerDown(25.0, 75.0);
    RT.PointerUp(25.0, 75.0);
    Check(St.N = 3, 'FIFO must deliver key + hover-b + press-b');
    Check(St.Ev[0] = 'key', 'first event must be window key');
    Check(St.Ev[1] = 'hover-b', 'second event must be hover on B');
    Check(St.Ev[2] = 'press-b', 'third event must be press on B');
    Check(not RT.HasInputWaiting, 'queue empty after FIFO drain');
    RT.Frame(0.0);
    Check(St.N = 3, 'paced frame must not redeliver drained FIFO events');
    WriteLn('[PASS] Immediate pointer FIFO: window key, hover, press');
  finally
    RT.Free;
  end;
end;

procedure TestPointerDispatchFifoLatestCursor;
var
  St: TFifoState;
  RT: TLuniRuntime;
  Ev: TLuniKeyEvent;
  BX, BY: Single;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @FifoOrderView, 200.0, 120.0, DefaultEnv);
  try
    RT.SetPointerDispatch(pdImmediate);
    RT.SetWindowOnKey(@FifoWindowKey);
    RT.Frame(0.0);
    Ev := Default(TLuniKeyEvent);
    Ev.Code := lkReturn;
    RT.KeyDown(Ev);
    RT.PointerMove(25.0, 75.0);
    RT.PointerDown(25.0, 75.0);
    RT.PointerUp(25.0, 75.0);
    Check((St.N = 3) and (St.Ev[2] = 'press-b'), 'press must target B after latest cursor position');
    Check(not RT.StepImmediateInput, 'pointer up already drained FIFO under immediate policy');
    Check(RT.Find('b', BX, BY), 'element B exists');
    Check(Abs(BX - 25.0) < 40.0, 'press uses cursor over B not stale hover on A');
    Check(not RT.HasInputWaiting, 'latest-cursor FIFO leaves no queued input');
    WriteLn('[PASS] Immediate FIFO uses latest cursor (pointer_dispatch_tests)');
  finally
    RT.Free;
  end;
end;

type
  PTouchTapState = ^TTouchTapState;
  TTouchTapState = record
  Clicks: Integer;
  end;

procedure TouchTapPress(State: Pointer);
begin
  Inc(PTouchTapState(State)^.Clicks);
end;

function TouchTapView(State: Pointer): TEl;
begin
  Result := LuniEl.Key('btn').Size(120.0, 60.0).OnPress(@TouchTapPress);
end;

procedure TestTouchTapBatchedDispatch;
var
  St: TTouchTapState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @TouchTapView, 200.0, 120.0, DefaultEnv);
  try
    RT.SetPointerDispatch(pdBatched);
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 30.0, 20.0, 0.01);
    Check(not RT.HasInputWaiting, 'Batched touch Started must not queue press edges');
    Check(St.Clicks = 0, 'Batched touch Started must not deliver press');
    RT.Touch(1, tpEnded, 30.0, 20.0, 0.02);
    Check(RT.HasInputWaiting, 'Batched touch must queue press until paced frame');
    Check(St.Clicks = 0, 'Batched must not drain touch tap before Frame');
    RT.Frame(1.0 / 60.0);
    Check(St.Clicks = 1, 'paced frame must drain touch tap');
    Check(not RT.HasInputWaiting, 'queue empty after batched touch drain');
    WriteLn('[PASS] Batched touch tap edges');
  finally
    RT.Free;
  end;
end;

type
  PTouchHoldState = ^TTouchHoldState;
  TTouchHoldState = record
    Taps: Integer;
    Secondary: Integer;
  end;

procedure TouchHoldTap(State: Pointer);
begin
  Inc(PTouchHoldState(State)^.Taps);
end;

procedure TouchHoldSecondary(State: Pointer; const Ev: TLuniPointerEvent; var Tx: TLuniTx);
begin
  TxLiveOnly(Tx);
  if (Ev.W > 0.0) and (Ev.H > 0.0) then
    Inc(PTouchHoldState(State)^.Secondary);
end;

function TouchHoldView(State: Pointer): TEl;
begin
  Result := LuniEl.Key('btn').Size(120.0, 60.0)
    .OnPress(@TouchHoldTap)
    .OnSecondaryPress(@TouchHoldSecondary);
end;

procedure TestTouchLongPressDirect;
var
  St: TTouchHoldState;
  RT: TLuniRuntime;
  Due: Double;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @TouchHoldView, 200.0, 120.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 30.0, 20.0, 0.0);
    Due := RT.TouchHoldDeadline;
    Check((Due >= 0.45) and (Due <= 0.55), 'DirectTimer hold must arm near 0.5 s deadline');
    Check(St.Secondary = 0, 'long press must not fire before hold duration');
    RT.Frame(0.55);
    Check(St.Secondary = 1, 'Frame past long-press must fire OnSecondaryPress');
    Check(St.Taps = 0, 'long press must not deliver primary tap on hold fire');
    RT.Touch(1, tpEnded, 30.0, 20.0, 0.6);
    Check(St.Taps = 0, 'lift after hold fire must not enqueue tap');
    Check(not RT.Touching, 'touch Ended clears Touching after hold');
    WriteLn('[PASS] Touch long-press DirectTimer → OnSecondaryPress');
  finally
    RT.Free;
  end;
end;

type
  PTouchListState = ^TTouchListState;
  TTouchListState = record
    RowClicks: Integer;
  end;

procedure TouchListRowPress(State: Pointer);
begin
  Inc(PTouchListState(State)^.RowClicks);
end;

function TouchListView(State: Pointer): TEl;
var
  ScrollBox: TEl;
  I: Integer;
begin
  ScrollBox := KitScrollArea('list_scr', 200.0, 120.0, True);
  for I := 0 to 9 do
    ScrollBox.Child(LuniEl.Size(180.0, 40.0).OnPress(@TouchListRowPress));
  Result := LuniCol.Size(220.0, 200.0).Child(ScrollBox);
end;

function PlainScrollListOnlyView(State: Pointer): TEl;
var
  List: TEl;
  I: Integer;
begin
  List := KitScrollArea('list', 300.0, 300.0, True);
  for I := 0 to 29 do
    List.Child(LuniEl.Key('r' + IntToStr(I)).WFull.H(40.0).OnPress(@TouchListRowPress));
  Result := List;
end;

procedure TestPlainScrollIgnoresSecondFingerKeepsFling;
var
  St: TTouchListState;
  RT: TLuniRuntime;
  Lifted, Coasted: Single;
  I: Integer;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @PlainScrollListOnlyView, 300.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(RT.ScrollMax('list') > 100.0, 'plain list must scroll');
    RT.Touch(1, tpStarted, 100.0, 250.0, 0.0);
    for I := 1 to 4 do
      RT.Touch(1, tpMoved, 100.0, 250.0 - 20.0 * I, I * 0.01);
    RT.Touch(2, tpStarted, 200.0, 200.0, 0.045);
    Check(not RT.TwoFingerGestureActive, 'plain scroll list stays single-finger');
    RT.Touch(2, tpMoved, 260.0, 120.0, 0.05);
    RT.Touch(2, tpEnded, 260.0, 120.0, 0.055);
    Check(not RT.TwoFingerGestureActive, 'second finger never arms pinch without canvas handlers');
    RT.Touch(1, tpMoved, 100.0, 140.0, 0.06);
    RT.Touch(1, tpEnded, 100.0, 140.0, 0.065);
    Lifted := RT.ScrollOffset('list');
    for I := 1 to 30 do
      RT.Frame(1.0 / 60.0);
    Coasted := RT.ScrollOffset('list');
    Check(Coasted > Lifted + 30.0, 'single-finger pan and fling stay uninterrupted');
    Check(St.RowClicks = 0, 'no row taps during pan');
    WriteLn('[PASS] Plain scroll ignores second finger, keeps fling (touch_multi_tests parity)');
  finally
    RT.Free;
  end;
end;

type
  PEdgeMultiState = ^TEdgeMultiState;
  TEdgeMultiState = record
    EdgeN: Integer;
    EdgePhases: array[0..7] of TLuniDragPhase;
    WheelN: Integer;
    RotateN: Integer;
  end;

procedure EdgeMultiPushPhase(S: PEdgeMultiState; Phase: TLuniDragPhase);
begin
  if S^.EdgeN <= High(S^.EdgePhases) then
  begin
    S^.EdgePhases[S^.EdgeN] := Phase;
    Inc(S^.EdgeN);
  end;
end;

procedure OnEdgeMultiRootEdge(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
begin
  EdgeMultiPushPhase(PEdgeMultiState(State), Drag.Phase);
end;

function OnEdgeMultiPaneWheel(State: Pointer; const Ev: TLuniWheelEvent; var Tx: TLuniTx): Boolean;
begin
  Inc(PEdgeMultiState(State)^.WheelN);
  Result := True;
end;

function OnEdgeMultiPaneRotate(State: Pointer; const Ev: TLuniRotateEvent; var Tx: TLuniTx): Boolean;
begin
  Inc(PEdgeMultiState(State)^.RotateN);
  Result := True;
end;

function EdgeMultiGestureView(State: Pointer): TEl;
begin
  Result := LuniCol.Key('root').Size(300.0, 300.0)
    .OnEdgeDrag(seLeft, 20.0, @OnEdgeMultiRootEdge)
    .Child(LuniEl.Key('pane').Size(300.0, 300.0)
      .OnWheel(@OnEdgeMultiPaneWheel).OnRotate(@OnEdgeMultiPaneRotate));
end;

type
  PSplitGestureState = ^TSplitGestureState;
  TSplitGestureState = record
    OuterWheelN: Integer;
    InnerMagnifyN: Integer;
    InnerRotateN: Integer;
    InnerRotateDegrees: array[0..7] of Single;
  end;

function OnSplitOuterWheel(State: Pointer; const Ev: TLuniWheelEvent; var Tx: TLuniTx): Boolean;
begin
  Inc(PSplitGestureState(State)^.OuterWheelN);
  Result := True;
end;

function OnSplitInnerMagnify(State: Pointer; const Ev: TLuniMagnifyEvent; var Tx: TLuniTx): Boolean;
begin
  Inc(PSplitGestureState(State)^.InnerMagnifyN);
  Result := True;
end;

function OnSplitInnerRotate(State: Pointer; const Ev: TLuniRotateEvent; var Tx: TLuniTx): Boolean;
var
  S: PSplitGestureState;
  I: Integer;
begin
  S := State;
  I := S^.InnerRotateN;
  if I <= High(S^.InnerRotateDegrees) then
    S^.InnerRotateDegrees[I] := Ev.Degrees;
  Inc(S^.InnerRotateN);
  Result := True;
end;

function SplitAncestorGestureView(State: Pointer): TEl;
begin
  Result := LuniEl.Key('outer').Size(300.0, 300.0).OnWheel(@OnSplitOuterWheel)
    .Child(LuniEl.Key('inner').Absolute(40.0, 40.0).Size(160.0, 160.0)
      .OnMagnify(@OnSplitInnerMagnify).OnRotate(@OnSplitInnerRotate));
end;

procedure TestSplitAncestorOwnersPhasedRotate;
var
  St: TSplitGestureState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @SplitAncestorGestureView, 300.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 80.0, 120.0, 0.0);
    RT.Touch(2, tpStarted, 160.0, 120.0, 0.01);
    RT.Touch(2, tpMoved, 210.0, 80.0, 0.02);
    RT.Touch(2, tpEnded, 210.0, 80.0, 0.03);
    RT.Touch(1, tpEnded, 80.0, 120.0, 0.04);
    RT.Frame(1.0 / 60.0);
    Check(St.OuterWheelN > 0, 'two-finger wheel reaches outer handler');
    Check(St.InnerMagnifyN > 0, 'pinch reaches inner magnify');
    Check(St.InnerRotateN > 0, 'twist reaches inner rotate');
    St.InnerRotateN := 0;
    RT.RotateEvent(100.0, 100.0, 0.0, gpBegan);
    RT.RotateEvent(280.0, 280.0, 12.0, gpMoved);
    RT.RotateEvent(280.0, 280.0, 0.0, gpEnded);
    RT.RotateEvent(280.0, 280.0, 5.0);
    RT.RotateEvent(100.0, 100.0, 7.0);
    RT.Frame(1.0 / 60.0);
    Check(St.InnerRotateN = 4, 'phased lock + unphased hit-test deliveries');
    Check(Abs(St.InnerRotateDegrees[1] - 12.0) < 0.01, 'locked owner hears moved degrees');
    Check(Abs(St.InnerRotateDegrees[3] - 7.0) < 0.01, 'unphased inside inner hears fresh degrees');
    WriteLn('[PASS] Split ancestor owners + phased rotate (touch_multi_tests parity)');
  finally
    RT.Free;
  end;
end;

type
  PEdgePinchState = ^TEdgePinchState;
  TEdgePinchState = record
    EdgeN: Integer;
    EdgePhases: array[0..7] of TLuniDragPhase;
    EdgeCancelled: array[0..7] of Boolean;
    MagnifyN: Integer;
    LastDragUp: Boolean;
    LastDragCancelled: Boolean;
  end;

procedure EdgePinchPushEdge(S: PEdgePinchState; Phase: TLuniDragPhase; Cancelled: Boolean);
var
  I: Integer;
begin
  I := S^.EdgeN;
  if I <= High(S^.EdgePhases) then
  begin
    S^.EdgePhases[I] := Phase;
    S^.EdgeCancelled[I] := Cancelled;
    Inc(S^.EdgeN);
  end;
end;

procedure OnEdgePinchRootEdge(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
begin
  EdgePinchPushEdge(PEdgePinchState(State), Drag.Phase, Drag.Cancelled);
end;

procedure OnEdgePinchChartDrag(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
begin
  if Drag.Phase = dpUp then
  begin
    PEdgePinchState(State)^.LastDragUp := True;
    PEdgePinchState(State)^.LastDragCancelled := Drag.Cancelled;
  end;
end;

function OnEdgePinchChartMagnify(State: Pointer; const Ev: TLuniMagnifyEvent; var Tx: TLuniTx): Boolean;
begin
  Inc(PEdgePinchState(State)^.MagnifyN);
  Result := True;
end;

function EdgePinchChartView(State: Pointer): TEl;
begin
  Result := LuniCol.Key('root').Size(300.0, 300.0)
    .OnEdgeDrag(seLeft, 20.0, @OnEdgePinchRootEdge)
    .Child(LuniEl.Key('chart').Size(300.0, 300.0).TouchDragsAtOnce
      .OnDrag(@OnEdgePinchChartDrag).OnMagnify(@OnEdgePinchChartMagnify));
end;

procedure TestEdgePinchBeforeSlopCancelsChartDrag;
var
  St: TEdgePinchState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @EdgePinchChartView, 300.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 8.0, 150.0, 0.0);
    RT.Touch(2, tpStarted, 108.0, 150.0, 0.01);
    RT.Touch(2, tpMoved, 148.0, 150.0, 0.02);
    RT.Touch(2, tpEnded, 148.0, 150.0, 0.03);
    RT.Touch(1, tpEnded, 8.0, 150.0, 0.04);
    RT.Frame(1.0 / 60.0);
    Check(St.EdgeN = 0, 'unclaimed edge candidate must not fire when pinch takes over');
    Check(St.MagnifyN = 3, 'pinch emits Began, Moved, Ended');
    Check(St.LastDragUp and St.LastDragCancelled, 'chart drag receives cancelled Up');
    Check(not RT.Touching, 'touch cleared after both lift');
    WriteLn('[PASS] Edge band pending + early pinch (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestActiveEdgeIgnoresSecondFingerMagnify;
var
  St: TEdgePinchState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @EdgePinchChartView, 300.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(10, tpStarted, 8.0, 150.0, 0.10);
    RT.Touch(10, tpMoved, 30.0, 150.0, 0.11);
    RT.Touch(11, tpStarted, 130.0, 150.0, 0.12);
    RT.Touch(11, tpMoved, 190.0, 150.0, 0.13);
    RT.Touch(11, tpEnded, 190.0, 150.0, 0.14);
    RT.Touch(10, tpMoved, 80.0, 150.0, 0.15);
    RT.Touch(10, tpEnded, 80.0, 150.0, 0.16);
    RT.Frame(1.0 / 60.0);
    Check(St.MagnifyN = 0, 'active edge drag ignores second finger');
    Check((St.EdgeN >= 2) and (St.EdgePhases[0] = dpDown) and (not St.EdgeCancelled[0])
      and (St.EdgePhases[St.EdgeN - 1] = dpUp) and (not St.EdgeCancelled[St.EdgeN - 1]),
      'edge Down then Up while active');
    Check(not RT.Touching, 'touch cleared');
    WriteLn('[PASS] Active edge ignores second-finger magnify (touch_pinch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestEdgeDragVsSecondFingerGesture;
var
  St: TEdgeMultiState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @EdgeMultiGestureView, 300.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 8.0, 150.0, 0.0);
    RT.Touch(1, tpMoved, 30.0, 150.0, 0.01);
    RT.Touch(2, tpStarted, 130.0, 150.0, 0.02);
    RT.Touch(2, tpMoved, 130.0, 90.0, 0.03);
    RT.Touch(2, tpEnded, 130.0, 90.0, 0.04);
    RT.Touch(1, tpEnded, 80.0, 150.0, 0.05);
    RT.Frame(1.0 / 60.0);
    Check((St.WheelN = 0) and (St.RotateN = 0), 'active edge drag ignores second finger');
    Check((St.EdgeN >= 2) and (St.EdgePhases[0] = dpDown) and (St.EdgePhases[St.EdgeN - 1] = dpUp),
      'edge drag Down then Up');
    St.EdgeN := 0;
    St.WheelN := 0;
    St.RotateN := 0;
    RT.Touch(3, tpStarted, 8.0, 150.0, 0.10);
    RT.Touch(4, tpStarted, 108.0, 150.0, 0.11);
    RT.Touch(3, tpMoved, 28.0, 150.0, 0.12);
    RT.Touch(4, tpMoved, 128.0, 110.0, 0.13);
    RT.Touch(4, tpEnded, 128.0, 110.0, 0.14);
    RT.Touch(3, tpEnded, 28.0, 150.0, 0.15);
    RT.Frame(1.0 / 60.0);
    Check(St.EdgeN = 0, 'pending edge candidate discarded when two-finger takes over');
    Check((St.WheelN > 0) and (St.RotateN > 0), 'wheel and rotate on pane after early second finger');
    WriteLn('[PASS] Edge drag vs second-finger wheel/rotate (touch_multi_tests parity)');
  finally
    RT.Free;
  end;
end;

type
  PTouchDragState = ^TTouchDragState;
  TTouchDragState = record
    LastDx: Single;
  end;

procedure TouchKnobDrag(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
begin
  TxLiveOnly(Tx);
  if Drag.Phase = dpMove then
    PTouchDragState(State)^.LastDx := Drag.Dx;
end;

function TouchDragKnobView(State: Pointer): TEl;
begin
  Result := LuniCol.Size(200.0, 300.0)
    .Child(LuniEl.Key('knob').Size(200.0, 40.0).OnDrag(@TouchKnobDrag));
end;

function TouchDragKnobListView(State: Pointer): TEl;
var
  ScrollBox: TEl;
  I: Integer;
begin
  ScrollBox := KitScrollArea('list_scr', 200.0, 120.0, True);
  for I := 0 to 9 do
    ScrollBox.Child(LuniEl.Size(180.0, 40.0));
  Result := LuniCol.Size(200.0, 300.0)
    .Child(LuniEl.Key('knob').Size(200.0, 40.0).OnDrag(@TouchKnobDrag))
    .Child(ScrollBox);
end;

procedure TestTouchSecondFingerIgnoredAndCancelNoTap;
var
  St: TTouchListState;
  RT: TLuniRuntime;
  SX, SY: Single;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @TouchListView, 220.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(RT.Find('list_scr', SX, SY), 'list_scr findable');
    RT.Touch(1, tpStarted, SX, SY, 0.0);
    RT.Touch(2, tpStarted, SX, SY + 40.0, 0.0);
    RT.Touch(2, tpEnded, SX, SY + 40.0, 0.01);
    Check(RT.Touching, 'primary finger still active while second finger ignored');
    RT.Touch(1, tpCancelled, SX, SY, 0.02);
    RT.Frame(1.0 / 60.0);
    Check(St.RowClicks = 0, 'cancelled touch must not deliver row OnPress');
    Check(not RT.Touching, 'cancel clears Touching');
    WriteLn('[PASS] Second touch finger ignored; cancel delivers no tap');
  finally
    RT.Free;
  end;
end;

procedure TestTouchDragOnElement;
var
  St: TTouchDragState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @TouchDragKnobView, 200.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 20.0, 20.0, 0.0);
    RT.Touch(1, tpMoved, 60.0, 30.0, 0.01);
    RT.Touch(1, tpEnded, 60.0, 30.0, 0.02);
    RT.Frame(1.0 / 60.0);
    Check(Abs(St.LastDx - 40.0) < 0.01, 'touch drag on OnDrag must report dx=40');
    WriteLn('[PASS] Touch drag on element (touch_tests knob parity)');
  finally
    RT.Free;
  end;
end;

procedure TestTouchDragNotScroll;
var
  St: TTouchDragState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @TouchDragKnobListView, 200.0, 300.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(RT.ScrollMax('list_scr') > 0.0, 'list must scroll');
    RT.Touch(1, tpStarted, 20.0, 20.0, 0.0);
    RT.Touch(1, tpMoved, 60.0, 30.0, 0.01);
    RT.Touch(1, tpEnded, 60.0, 30.0, 0.02);
    RT.Frame(1.0 / 60.0);
    Check(Abs(St.LastDx - 40.0) < 0.01, 'knob drag must win over scroll viewport');
    Check(RT.ScrollOffset('list_scr') < 0.01, 'touch drag on knob must not pan list');
    WriteLn('[PASS] Touch drag does not scroll page behind knob');
  finally
    RT.Free;
  end;
end;

procedure TestTouchScrollPanHoldNoFling;
var
  St: TTouchListState;
  RT: TLuniRuntime;
  SX, SY: Single;
  Lifted, AfterFrames: Single;
  I: Integer;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @TouchListView, 220.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(RT.Find('list_scr', SX, SY), 'list_scr findable');
    RT.Touch(1, tpStarted, SX, SY, 0.0);
    for I := 1 to 5 do
      RT.Touch(1, tpMoved, SX, SY - I * 10.0, I * 0.01);
    RT.Touch(1, tpEnded, SX, SY - 50.0, 0.5);
    RT.Frame(1.0 / 60.0);
    Lifted := RT.ScrollOffset('list_scr');
    Check(Lifted >= 40.0, 'slow pan must follow finger before coast check');
    for I := 1 to 30 do
      RT.Frame(1.0 / 60.0);
    AfterFrames := RT.ScrollOffset('list_scr');
    Check(Abs(AfterFrames - Lifted) < 2.0, 'held still before lift must not fling');
    Check(St.RowClicks = 0, 'hold-lift pan must not tap rows');
    WriteLn('[PASS] Touch pan hold still before lift throws nothing (touch_tests)');
  finally
    RT.Free;
  end;
end;

procedure TestTouchScrollPanFling;
var
  St: TTouchListState;
  RT: TLuniRuntime;
  SX, SY: Single;
  Lifted, Coasted: Single;
  I: Integer;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @TouchListView, 220.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(RT.Find('list_scr', SX, SY), 'list_scr findable');
    Check(RT.ScrollMax('list_scr') > 90.0, 'list must scroll enough for fling');
    RT.Touch(1, tpStarted, SX, SY, 0.0);
    for I := 1 to 5 do
      RT.Touch(1, tpMoved, SX, SY - I * 10.0, I * 0.008);
    RT.Touch(1, tpEnded, SX, SY - 50.0, 0.042);
    Check(St.RowClicks = 0, 'fling swipe must not tap rows');
    Lifted := RT.ScrollOffset('list_scr');
    Check(Lifted >= 40.0, 'fast swipe must scroll list with finger');
    for I := 1 to 30 do
      RT.Frame(1.0 / 60.0);
    Coasted := RT.ScrollOffset('list_scr');
    Check(Coasted > Lifted + 15.0, 'touch fling must coast past lift position');
    WriteLn('[PASS] Touch pan fling on ScrollY (velocity + spring)');
  finally
    RT.Free;
  end;
end;

type
  PTouchPagerClaimState = ^TTouchPagerClaimState;
  TTouchPagerClaimState = record
    PagerDragPhases: Integer;
    CardTaps: Integer;
  end;

procedure OnTouchPagerDrag(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
begin
  Inc(PTouchPagerClaimState(State)^.PagerDragPhases);
end;

procedure OnTouchCardPress(State: Pointer);
begin
  Inc(PTouchPagerClaimState(State)^.CardTaps);
end;

function TouchPagerClaimView(State: Pointer): TEl;
begin
  Result := LuniRow.Key('pager').Size(200.0, 120.0).OnDrag(@OnTouchPagerDrag).ClaimsDragAxis(True)
    .Child(LuniEl.Key('card').Size(100.0, 120.0).OnPress(@OnTouchCardPress));
end;

procedure TestTouchHorizontalSwipeClaimsPagerDrag;
var
  St: TTouchPagerClaimState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @TouchPagerClaimView, 200.0, 120.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 30.0, 60.0, 0.0);
    RT.Touch(1, tpMoved, 80.0, 60.0, 0.02);
    RT.Touch(1, tpEnded, 80.0, 60.0, 0.04);
    RT.Frame(1.0 / 60.0);
    Check(St.PagerDragPhases >= 2, 'horizontal touch swipe claims pager drag (claims_drag_axis)');
    Check(St.CardTaps = 0, 'claimed swipe must not tap card');
    WriteLn('[PASS] Touch horizontal swipe claims pager drag (claims_drag_axis_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestTouchScrollPanNoTap;
var
  St: TTouchListState;
  RT: TLuniRuntime;
  SX, SY: Single;
  OffAfter: Single;
  I: Integer;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @TouchListView, 220.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(RT.Find('list_scr', SX, SY), 'list_scr findable');
    Check(RT.ScrollMax('list_scr') > 50.0, 'list_scr must scroll');
    RT.Touch(1, tpStarted, SX, SY, 0.0);
    for I := 1 to 5 do
      RT.Touch(1, tpMoved, SX, SY - I * 10.0, I * 0.01);
    RT.Touch(1, tpEnded, SX, SY - 50.0, 0.06);
    RT.Frame(1.0 / 60.0);
    OffAfter := RT.ScrollOffset('list_scr');
    Check(OffAfter > 40.0, 'vertical touch pan must scroll list');
    Check(St.RowClicks = 0, 'pan across list must not fire row OnPress');
    WriteLn('[PASS] Touch vertical pan on ScrollY (no tap)');
  finally
    RT.Free;
  end;
end;

procedure TestTouchHoldConfirmingTimer;
var
  St: TTouchHoldState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @TouchHoldView, 200.0, 120.0, DefaultEnv);
  try
    RT.SetTouchHoldPolicy(thpConfirmingTimer);
    RT.SetPointerDispatch(pdBatched);
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 30.0, 20.0, 0.0);
    RT.Frame(0.55);
    Check(St.Secondary = 0, 'ConfirmingTimer must not fire inside rAF tick');
    Check(not RT.HasInputWaiting, 'confirming hold waits for drained queue');
    RT.Frame(0.0);
    Check(St.Secondary = 1, 'confirm after batched drain fires OnSecondaryPress');
    RT.Touch(1, tpEnded, 30.0, 20.0, 0.6);
    Check(St.Taps = 0, 'lift after hold must not tap');
    WriteLn('[PASS] Touch ConfirmingTimer hold after input drain');
  finally
    RT.Free;
  end;
end;

procedure TestTouchLongPressHostDelay;
var
  St: TTouchHoldState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @TouchHoldView, 200.0, 120.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(Abs(RT.TouchLongPress - 0.5) < 1e-9, 'default touch long-press is 0.5 s');
    RT.SetTouchLongPress(0.4);
    Check(Abs(RT.TouchLongPress - 0.4) < 1e-9, 'SetTouchLongPress(0.4) must stick');
    RT.Touch(1, tpStarted, 30.0, 20.0, 0.0);
    RT.Frame(0.35);
    Check(St.Secondary = 0, 'must not fire before 400 ms host delay');
    RT.Frame(0.06);
    Check(St.Secondary = 1, 'fires at host-supplied 400 ms delay');
    RT.SetTouchLongPress(0.0);
    Check(Abs(RT.TouchLongPress - 0.5) < 1e-9, 'invalid delay restores 0.5 s default');
    WriteLn('[PASS] SetTouchLongPress host delay (Android 400 ms parity)');
  finally
    RT.Free;
  end;
end;

procedure TestTouchLongPressSlopCancel;
var
  St: TTouchHoldState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @TouchHoldView, 200.0, 120.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 30.0, 20.0, 0.0);
    RT.Touch(1, tpMoved, 50.0, 20.0, 0.1);
    Check(RT.TouchHoldDeadline < 0.0, 'slop pan must cancel hold wake');
    RT.Frame(0.55);
    Check(St.Secondary = 0, 'slop must prevent long-press secondary');
    RT.Touch(1, tpEnded, 50.0, 20.0, 0.6);
    RT.Frame(1.0 / 60.0);
    Check(St.Taps = 1, 'slop pan still allows tap on Ended');
    Check(St.Secondary = 0, 'slop pan must not fire secondary');
    WriteLn('[PASS] Touch long-press cancelled past TOUCH_SLOP');
  finally
    RT.Free;
  end;
end;

type
  PTouchDblState = ^TTouchDblState;
  TTouchDblState = record
    Presses: Integer;
    Doubles: Integer;
  end;

procedure DblRowPress(State: Pointer);
begin
  Inc(PTouchDblState(State)^.Presses);
end;

procedure DblRowDouble(State: Pointer; var Tx: TLuniTx);
begin
  TxLiveOnly(Tx);
  Inc(PTouchDblState(State)^.Doubles);
end;

function DblRowView(State: Pointer): TEl;
begin
  Result := LuniEl.Key('row').Size(140.0, 40.0)
    .OnPress(@DblRowPress)
    .OnDoublePress(@DblRowDouble);
end;

type
  PExtraBtnState = ^TExtraBtnState;
  TExtraBtnState = record
    Secondary: Integer;
    Middle: Integer;
    Back: Integer;
  end;

procedure ExtraBtnBackPressTx(StatePtr: Pointer; var Tx: TLuniTx);
begin
  TxLiveOnly(Tx);
  if Tx.Button = pbBack then Inc(PExtraBtnState(StatePtr)^.Back);
end;

procedure ExtraBtnSecondary(StatePtr: Pointer; const Ev: TLuniPointerEvent; var Tx: TLuniTx);
begin
  TxLiveOnly(Tx);
  if Ev.W > 0.0 then Inc(PExtraBtnState(StatePtr)^.Secondary);
end;

procedure ExtraBtnMiddle(StatePtr: Pointer; var Tx: TLuniTx);
begin
  TxLiveOnly(Tx);
  Inc(PExtraBtnState(StatePtr)^.Middle);
end;

function ExtraButtonsView(StatePtr: Pointer): TEl;
begin
  Result := LuniEl.Key('target').Size(160.0, 80.0)
    .PointerButtons(LuniPointerButtonBit(pbBack))
    .OnPressTx(@ExtraBtnBackPressTx)
    .OnSecondaryPress(@ExtraBtnSecondary)
    .OnMiddlePress(@ExtraBtnMiddle);
end;

type
  PImmDragState = ^TImmDragState;
  TImmDragState = record
    N: Integer;
    Phase: array[0..7] of TLuniDragPhase;
    Dx: array[0..7] of Single;
    Data: array[0..7] of Single;
    Focused: Boolean;
  end;

procedure ImmDragFocus(State: Pointer; Focused: Boolean; var Tx: TLuniTx);
begin
  PImmDragState(State)^.Focused := Focused;
end;

procedure ImmDragLog(State: Pointer; var Drag: TLuniDrag; var Tx: TLuniTx);
var
  S: PImmDragState;
begin
  S := PImmDragState(State);
  if Drag.Phase = dpDown then
    Drag.Data := 42.0;
  if S^.N <= High(S^.Phase) then
  begin
    S^.Phase[S^.N] := Drag.Phase;
    S^.Dx[S^.N] := Drag.Dx;
    S^.Data[S^.N] := Drag.Data;
    Inc(S^.N);
  end;
end;

function ImmediateDragFocusView(State: Pointer): TEl;
begin
  Result := LuniCol.Size(240.0, 140.0)
    .Child(LuniEl.Key('slider').Size(180.0, 50.0).Focusable(True)
      .OnFocusChange(@ImmDragFocus)
      .OnDrag(@ImmDragLog))
    .Child(LuniEl.Key('plain').Size(180.0, 50.0));
end;

type
  PBtnBubbleState = ^TBtnBubbleState;
  TBtnBubbleState = record
    N: Integer;
    Tags: array[0..7] of AnsiString;
    LeafTakes: Boolean;
    MidTakes: Boolean;
  end;

  PAutoScrollBtnState = ^TAutoScrollBtnState;
  TAutoScrollBtnState = record
    ConsumeMiddle: Boolean;
    Heard: Integer;
  end;

  PAutoScrollAnyPressState = ^TAutoScrollAnyPressState;
  TAutoScrollAnyPressState = record
    AnyCount: Integer;
    LastBtn: TLuniPointerButton;
    LastX, LastY: Single;
    TargetHits: Integer;
  end;

procedure BtnBubbleLog(S: PBtnBubbleState; const Tag: AnsiString);
begin
  if S^.N <= High(S^.Tags) then
  begin
    S^.Tags[S^.N] := Tag;
    Inc(S^.N);
  end;
end;

function BtnBubbleLeaf(State: Pointer; Btn: TLuniPointerButton; var Tx: TLuniTx): Boolean;
begin
  TxLiveOnly(Tx);
  BtnBubbleLog(PBtnBubbleState(State), 'leaf');
  Result := PBtnBubbleState(State)^.LeafTakes;
end;

function BtnBubbleMid(State: Pointer; Btn: TLuniPointerButton; var Tx: TLuniTx): Boolean;
begin
  TxLiveOnly(Tx);
  BtnBubbleLog(PBtnBubbleState(State), 'mid');
  Result := PBtnBubbleState(State)^.MidTakes;
end;

function BtnBubbleRoot(State: Pointer; Btn: TLuniPointerButton; var Tx: TLuniTx): Boolean;
begin
  TxLiveOnly(Tx);
  BtnBubbleLog(PBtnBubbleState(State), 'root');
  Result := False;
end;

function BtnBubbleView(State: Pointer): TEl;
begin
  Result := LuniEl.Key('root').Size(300.0, 200.0).OnButton(@BtnBubbleRoot)
    .Child(LuniEl.Key('mid').Size(200.0, 150.0).OnButton(@BtnBubbleMid)
      .Child(LuniEl.Key('leaf').Size(100.0, 80.0).OnButton(@BtnBubbleLeaf)));
end;

function AutoScrollBtn(State: Pointer; Btn: TLuniPointerButton; var Tx: TLuniTx): Boolean;
begin
  TxLiveOnly(Tx);
  if Btn = pbMiddle then
  begin
    Inc(PAutoScrollBtnState(State)^.Heard);
    Result := PAutoScrollBtnState(State)^.ConsumeMiddle;
    Exit;
  end;
  Result := False;
end;

function AutoScrollMiddleView(State: Pointer): TEl;
begin
  Result := LuniEl.Key('root').Size(200.0, 200.0).OnButton(@AutoScrollBtn)
    .Child(LuniEl.Key('list').Size(200.0, 200.0).ScrollY
      .Child(LuniEl.Key('body').WFull.H(1000.0)));
end;

function AutoScrollPlainView(State: Pointer): TEl;
begin
  Result := LuniEl.Key('list').Size(200.0, 200.0).ScrollY
    .Child(LuniEl.Key('body').WFull.H(1000.0));
end;

procedure AutoScrollAnyPressObs(StatePtr: Pointer; Btn: TLuniPointerButton;
  const Ev: TLuniPointerEvent; var Tx: TLuniTx);
begin
  TxLiveOnly(Tx);
  Inc(PAutoScrollAnyPressState(StatePtr)^.AnyCount);
  PAutoScrollAnyPressState(StatePtr)^.LastBtn := Btn;
  PAutoScrollAnyPressState(StatePtr)^.LastX := Ev.WindowX;
  PAutoScrollAnyPressState(StatePtr)^.LastY := Ev.WindowY;
end;

procedure AutoScrollAnyPressTarget(StatePtr: Pointer);
begin
  Inc(PAutoScrollAnyPressState(StatePtr)^.TargetHits);
end;

function AutoScrollAnyPressView(State: Pointer): TEl;
begin
  Result := LuniCol.Key('vp').Size(200.0, 200.0).ScrollY.OnAnyPress(@AutoScrollAnyPressObs)
    .Child(LuniEl.Key('blank').WFull.H(100.0))
    .Child(LuniEl.Key('target').WFull.H(500.0).OnPress(@AutoScrollAnyPressTarget));
end;

procedure TestMiddleAutoscrollScrollAndPanCursor;
var
  RT: TLuniRuntime;
  Dummy: Byte;
  LX, LY, Off0, Off1: Single;
  I: Integer;
begin
  RT := TLuniRuntime.Create(@Dummy, @AutoScrollPlainView, 200.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(RT.Find('list', LX, LY), 'list findable');
    Off0 := RT.ScrollOffset('list');
    RT.PointerDown(LX, LY, pbMiddle);
    RT.PointerUp(LX, LY, pbMiddle);
    RT.PointerMove(LX, LY + 70.0);
    Check(RT.MiddleAutoscrollActive, 'latched autoscroll after middle up in deadzone');
    Check(RT.ActiveCursor = lcPanSouth, 'pan south cursor while scrolling down');
    for I := 1 to 90 do
      RT.Frame(1.0 / 60.0);
    Off1 := RT.ScrollOffset('list');
    Check(Off1 > Off0 + 5.0, 'autoscroll must increase ScrollOffset toward pointer');
    WriteLn('[PASS] Middle autoscroll scroll + pan cursor (autoscroll.rs)');
  finally
    RT.Free;
  end;
end;

type
  PAutoScrollFeedState = ^TAutoScrollFeedState;
  TAutoScrollFeedState = record
    BodyH: Single;
    Mounted: Boolean;
  end;

function AutoScrollFeedView(State: Pointer): TEl;
begin
  if not PAutoScrollFeedState(State)^.Mounted then
    Result := LuniEl.Key('empty').Size(200.0, 200.0)
  else
    Result := LuniEl.Key('feed').Size(200.0, 200.0).ScrollY
      .Child(LuniEl.Key('body').WFull.H(PAutoScrollFeedState(State)^.BodyH));
end;

procedure TestMiddleAutoscrollResumesAfterVirtualPrependAnchor;
var
  St: TAutoScrollFeedState;
  RT: TLuniRuntime;
  I: Integer;
  AfterPrepend: Single;
  MovedUp: Boolean;
begin
  St.BodyH := 1600.0;
  St.Mounted := True;
  RT := TLuniRuntime.Create(@St, @AutoScrollFeedView, 200.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.SnapScrollYToEnd('feed');
    RT.Frame(0.0);
    RT.PointerDown(100.0, 150.0, pbMiddle);
    RT.PointerUp(100.0, 150.0, pbMiddle);
    RT.PointerMove(100.0, 30.0);
    RT.Frame(1.0 / 60.0);
    Check(RT.MiddleAutoscrollActive, 'autoscroll latched toward pointer above feed');
    for I := 1 to 300 do
    begin
      RT.Frame(1.0 / 60.0);
      if (RT.ScrollOffset('feed') <= 1.0) and (not RT.MiddleAutoscrollStepArmed) then Break;
    end;
    Check(RT.ScrollOffset('feed') <= 1.0, 'autoscroll reaches top of loaded history');
    Check(not RT.MiddleAutoscrollStepArmed, 'stuck at top arms no wake while waiting');
    St.BodyH := St.BodyH + 800.0;
    RT.MarkDirty;
    RT.Frame(1.0 / 60.0);
    RT.AnchorScrollYPrepend('feed', 800.0);
    RT.Frame(1.0 / 60.0);
    AfterPrepend := RT.ScrollOffset('feed');
    Check(AfterPrepend > 400.0,
      'virtual prepend anchor must shift scroll offset down when older rows arrive');
    Check(RT.MiddleAutoscrollStepArmed, 'layout room must re-arm autoscroll toward pointer');
    MovedUp := False;
    for I := 1 to 300 do
    begin
      RT.Frame(1.0 / 60.0);
      if RT.ScrollOffset('feed') < AfterPrepend - 1.0 then MovedUp := True;
      if (RT.ScrollOffset('feed') <= 1.0) and (not RT.MiddleAutoscrollStepArmed) then Break;
    end;
    Check(MovedUp, 'autoscroll resumes scrolling up without pointer movement');
    WriteLn('[PASS] Middle autoscroll resumes after virtual prepend anchor (autoscroll_tests.rs)');
  finally
    RT.Free;
  end;
end;

type
  PVrowsMvpState = ^TVrowsMvpState;
  TVrowsMvpState = record
    Keys: TStringArray;
    Version: QWord;
    RowH: Single;
    TightOverscan: Boolean;
  end;

  PVrowsAppendState = ^TVrowsAppendState;
  TVrowsAppendState = record
    Keys: TStringArray;
    Version: QWord;
    RowH: Single;
    AppendOnly: Boolean;
  end;

var
  VrowsAppendKeyCalls: Integer;

function VrowsMvpKey(S: Pointer; I: Integer): string;
begin
  Result := PVrowsMvpState(S)^.Keys[I];
end;

function VrowsMvpBuild(S: Pointer; I: Integer): TEl;
begin
  Result := LuniEl.Key(VrowsMvpKey(S, I)).WFull.H(PVrowsMvpState(S)^.RowH);
end;

function VrowsMvpView(S: Pointer): TEl;
var
  St: PVrowsMvpState;
  Rows: TEl;
begin
  St := S;
  Rows := LuniCol.Key('rows').WFull.FlexCol.VirtualRows(Length(St^.Keys), St^.RowH,
    @VrowsMvpKey, @VrowsMvpBuild).VirtualRowsVersion(St^.Version);
  if St^.TightOverscan then
    Rows := Rows.VirtualOverscan(0.5, 0.25);
  Result := LuniCol.WFull.HFull.Child(
    LuniEl.Key('scroll').WFull.Grow.ScrollY.Child(Rows));
end;

function VrowsAppendKey(S: Pointer; I: Integer): string;
begin
  Inc(VrowsAppendKeyCalls);
  Result := PVrowsAppendState(S)^.Keys[I];
end;

function VrowsAppendBuild(S: Pointer; I: Integer): TEl;
begin
  Result := LuniEl.Key(VrowsAppendKey(S, I)).WFull.H(PVrowsAppendState(S)^.RowH);
end;

function VrowsAppendView(S: Pointer): TEl;
var
  St: PVrowsAppendState;
  Rows: TEl;
begin
  St := S;
  Rows := LuniCol.Key('rows').WFull.FlexCol.VirtualRows(Length(St^.Keys), St^.RowH,
    @VrowsAppendKey, @VrowsAppendBuild).VirtualRowsVersion(St^.Version);
  if St^.AppendOnly then
    Rows := Rows.VirtualRowsAppendOnly;
  Result := LuniCol.WFull.HFull.Child(
    LuniEl.Key('scroll').WFull.Grow.ScrollY.Child(Rows));
end;

procedure TestVirtualRowsTightOverscanMountsFewer;
var
  StLo, StHi: TVrowsMvpState;
  RTLo, RTHi: TLuniRuntime;
  I: Integer;
begin
  StLo.RowH := 36.0;
  StHi.RowH := 36.0;
  SetLength(StLo.Keys, 800);
  SetLength(StHi.Keys, 800);
  StLo.Version := 1;
  StHi.Version := 1;
  StLo.TightOverscan := True;
  StHi.TightOverscan := False;
  for I := 0 to High(StLo.Keys) do
  begin
    StLo.Keys[I] := 'r' + IntToStr(I);
    StHi.Keys[I] := StLo.Keys[I];
  end;
  RTLo := TLuniRuntime.Create(@StLo, @VrowsMvpView, 400.0, 400.0, DefaultEnv);
  RTHi := TLuniRuntime.Create(@StHi, @VrowsMvpView, 400.0, 400.0, DefaultEnv);
  try
    RTLo.Frame(0.0);
    RTHi.Frame(0.0);
    Check(RTLo.VirtualRowsLastMountHigh < RTHi.VirtualRowsLastMountHigh,
      'virtual_overscan(0.5,0.25) must mount fewer rows than default');
    WriteLn('[PASS] VirtualOverscan tight window (overscan_tests.rs parity)');
  finally
    RTHi.Free;
    RTLo.Free;
  end;
end;

procedure TestVirtualRowsAppendOnlyKeyScanFast;
var
  St: TVrowsAppendState;
  RT: TLuniRuntime;
  I, CallsBefore: Integer;
begin
  VrowsAppendKeyCalls := 0;
  St.RowH := 20.0;
  St.Version := 0;
  St.AppendOnly := True;
  SetLength(St.Keys, 10000);
  for I := 0 to High(St.Keys) do
    St.Keys[I] := 'r' + IntToStr(I);
  RT := TLuniRuntime.Create(@St, @VrowsAppendView, 300.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    for I := 1 to 8 do
      RT.Frame(1.0 / 60.0);
    CallsBefore := VrowsAppendKeyCalls;
    VrowsAppendKeyCalls := 0;
    SetLength(St.Keys, Length(St.Keys) + 1);
    St.Keys[High(St.Keys)] := 'r10000';
    RT.MarkDirty;
    RT.Frame(1.0 / 60.0);
    Check(VrowsAppendKeyCalls < 200,
      'append_only must not scan all keys on tail grow (virtual_rows_append_tests.rs)');
    Check(VrowsAppendKeyCalls >= 1, 'append must still read new tail keys');
    Check(CallsBefore > 1000, 'baseline commit must read full key list once');
    WriteLn('[PASS] VirtualRowsAppendOnly key-scan fast path (virtual_rows_append_tests.rs)');
  finally
    RT.Free;
  end;
end;

procedure TestVirtualRowsAppendOnlyPreservesScroll;
var
  St: TVrowsAppendState;
  RT: TLuniRuntime;
  I: Integer;
  OffBefore, MaxBefore, MaxAfter: Single;
begin
  St.RowH := 20.0;
  St.Version := 0;
  St.AppendOnly := True;
  SetLength(St.Keys, 400);
  for I := 0 to High(St.Keys) do
    St.Keys[I] := 'r' + IntToStr(I);
  RT := TLuniRuntime.Create(@St, @VrowsAppendView, 300.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.ScrollToInstantY('scroll', 0.0);
    RT.Frame(0.0);
    OffBefore := RT.ScrollOffset('scroll');
    MaxBefore := RT.ScrollMax('scroll');
    SetLength(St.Keys, Length(St.Keys) + 5);
    for I := Length(St.Keys) - 5 to High(St.Keys) do
      St.Keys[I] := 'r' + IntToStr(I);
    RT.MarkDirty;
    RT.Frame(0.0);
    Check(Abs(RT.ScrollOffset('scroll') - OffBefore) < 1.0,
      'virtual_rows_append_only must not shift scroll when tail grows');
    MaxAfter := RT.ScrollMax('scroll');
    Check(MaxAfter > MaxBefore + 80.0, 'append must extend scrollable range');
    WriteLn('[PASS] VirtualRowsAppendOnly preserves scroll (virtual_rows_append_tests.rs)');
  finally
    RT.Free;
  end;
end;

procedure TestVirtualRowsMvpMountsWindow;
var
  St: TVrowsMvpState;
  RT: TLuniRuntime;
  I: Integer;
  Keys2: TStringArray;
  MountHigh, OffBefore, OffAfter: Single;
begin
  St.RowH := 36.0;
  SetLength(St.Keys, 2000);
  for I := 0 to High(St.Keys) do
    St.Keys[I] := 'r' + IntToStr(I);
  St.Version := 1;
  RT := TLuniRuntime.Create(@St, @VrowsMvpView, 400.0, 400.0, DefaultEnv);
  try
    RT.Frame(0.0);
    MountHigh := RT.VirtualRowsLastMountHigh;
    Check(MountHigh >= 0, 'virtual_rows must mount at least one row');
    Check(MountHigh < 80, 'virtual_rows MVP must mount far fewer than 2000 rows');
    Check(RT.ScrollMax('scroll') > 70000.0, 'fixed estimate scroll max (count * row_h)');
    RT.ScrollToInstantY('scroll', 10000.0);
    RT.Frame(0.0);
    Check(RT.VirtualRowsLastMountHigh > 200, 'scrolled window must mount high indices');
    RT.ScrollToInstantY('scroll', 10000.0);
    OffBefore := RT.ScrollOffset('scroll');
    SetLength(Keys2, Length(St.Keys) + 50);
    for I := 0 to 49 do
      Keys2[I] := 'pre' + IntToStr(I);
    for I := 0 to High(St.Keys) do
      Keys2[50 + I] := St.Keys[I];
    St.Keys := Keys2;
    St.Version := 2;
    RT.MarkDirty;
    RT.Frame(0.0);
    OffAfter := RT.ScrollOffset('scroll');
    Check(OffAfter >= OffBefore + 50.0 * St.RowH - 2.0,
      'virtual_rows_version bump + prepend rows anchor scroll (rekey_tests parity)');
    WriteLn('[PASS] VirtualRows MVP mount window (virtual_rows.rs / virtual_list overscan)');
  finally
    RT.Free;
  end;
end;

procedure TestVirtualPlacesDedupeKeys;
var
  Keys: TStringArray;
  P: TVirtualPlaces;
  Renamed: array[0..7] of TVirtualRename;
  RenamedCount: Integer;
begin
  SetLength(Keys, 4);
  Keys[0] := 'a';
  Keys[1] := 'b';
  Keys[2] := 'a';
  Keys[3] := 'a';
  P := VirtualPlacesFromKeysDeduping(Keys, Renamed, RenamedCount);
  try
    Check(RenamedCount = 2, 'virtual_rows key dedupe rename count');
    Check(Keys[0] = 'a', 'first key kept');
    Check(Keys[2] = 'a#dup1', 'second duplicate renamed');
    Check(Keys[3] = 'a#dup2', 'third duplicate renamed');
    Check(VirtualPlacesGet(P, Keys, 'b') = 1, 'places.get(b)');
    Check(VirtualPlacesGet(P, Keys, '__absent__') < 0, 'missing key');
    Check(Round(VirtualAnchorDelta(True, 0.0, 120.0, 100.0)) = 20,
      'anchor_delta parity (virtual_list.rs)');
    Check(Round(VirtualScrollOffsetAfterPrepend(180.0, 50.0, 200.0)) = 200,
      'prepend scroll clamp');
    WriteLn('[PASS] VirtualPlaces dedupe keys (virtual_list/rekey_tests.rs parity)');
  finally
    VirtualPlacesDone(P);
  end;
end;

procedure TestMiddleAutoscrollResumesWhenContentGrows;
var
  St: TAutoScrollFeedState;
  RT: TLuniRuntime;
  I: Integer;
  Off: Single;
begin
  St.BodyH := 600.0;
  St.Mounted := True;
  RT := TLuniRuntime.Create(@St, @AutoScrollFeedView, 200.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.PointerDown(100.0, 50.0, pbMiddle);
    RT.PointerUp(100.0, 50.0, pbMiddle);
    RT.PointerMove(100.0, 170.0);
    for I := 1 to 400 do
    begin
      RT.Frame(1.0 / 60.0);
      if (Abs(RT.ScrollOffset('feed') - RT.ScrollMax('feed')) < 1.0) and
         (not RT.MiddleAutoscrollStepArmed) then Break;
    end;
    Off := RT.ScrollOffset('feed');
    Check(Abs(Off - RT.ScrollMax('feed')) < 2.0, 'autoscroll must reach initial bottom');
    Check(RT.MiddleAutoscrollActive, 'autoscroll stays latched at bottom');
    Check(not RT.MiddleAutoscrollStepArmed, 'no autoscroll wake while stuck at end');
    St.BodyH := 1200.0;
    RT.MarkDirty;
    RT.Frame(1.0 / 60.0);
    Check(RT.MiddleAutoscrollStepArmed, 'layout room must re-arm autoscroll toward pointer');
    for I := 1 to 400 do
    begin
      RT.Frame(1.0 / 60.0);
      if Abs(RT.ScrollOffset('feed') - RT.ScrollMax('feed')) < 2.0 then Break;
    end;
    Check(Abs(RT.ScrollOffset('feed') - RT.ScrollMax('feed')) < 4.0,
      'autoscroll resumes to new bottom after content grows');
    WriteLn('[PASS] Middle autoscroll resumes after content append (autoscroll_tests.rs)');
  finally
    RT.Free;
  end;
end;

procedure TestMiddleAutoscrollDeadzoneNoWakeOnGrow;
var
  St: TAutoScrollFeedState;
  RT: TLuniRuntime;
  I: Integer;
  OffBefore: Single;
begin
  St.BodyH := 600.0;
  St.Mounted := True;
  RT := TLuniRuntime.Create(@St, @AutoScrollFeedView, 200.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.PointerDown(100.0, 50.0, pbMiddle);
    RT.PointerUp(100.0, 50.0, pbMiddle);
    RT.PointerMove(100.0, 170.0);
    for I := 1 to 400 do
    begin
      RT.Frame(1.0 / 60.0);
      if Abs(RT.ScrollOffset('feed') - RT.ScrollMax('feed')) < 2.0 then Break;
    end;
    St.BodyH := 1200.0;
    RT.MarkDirty;
    for I := 1 to 120 do
      RT.Frame(1.0 / 60.0);
    Check(Abs(RT.ScrollOffset('feed') - RT.ScrollMax('feed')) < 4.0, 'settle at extended bottom');
    OffBefore := RT.ScrollOffset('feed');
    RT.PointerMove(100.0, 55.0);
    RT.Frame(1.0 / 60.0);
    St.BodyH := 1600.0;
    RT.MarkDirty;
    RT.Frame(1.0 / 60.0);
    Check(not RT.MiddleAutoscrollStepArmed,
      'pointer in deadzone must not re-arm on content growth');
    Check(Abs(RT.ScrollOffset('feed') - OffBefore) < 1.0,
      'deadzone must hold scroll offset steady');
    WriteLn('[PASS] Middle autoscroll deadzone ignores layout room (autoscroll_tests.rs)');
  finally
    RT.Free;
  end;
end;

procedure TestMiddleAutoscrollUnmountCancels;
var
  St: TAutoScrollFeedState;
  RT: TLuniRuntime;
  I: Integer;
begin
  St.BodyH := 600.0;
  St.Mounted := True;
  RT := TLuniRuntime.Create(@St, @AutoScrollFeedView, 200.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.PointerDown(100.0, 50.0, pbMiddle);
    RT.PointerUp(100.0, 50.0, pbMiddle);
    RT.PointerMove(100.0, 170.0);
    for I := 1 to 400 do
    begin
      RT.Frame(1.0 / 60.0);
      if (Abs(RT.ScrollOffset('feed') - RT.ScrollMax('feed')) < 2.0) and
         (not RT.MiddleAutoscrollStepArmed) then Break;
    end;
    Check(RT.MiddleAutoscrollActive, 'autoscroll active at stuck bottom');
    RT.PointerMove(100.0, 170.0);
    St.Mounted := False;
    RT.MarkDirty;
    RT.Frame(1.0 / 60.0);
    Check(not RT.MiddleAutoscrollActive, 'unmounting scroll viewport cancels autoscroll');
    Check(not RT.MiddleAutoscrollStepArmed, 'no wake after viewport unmount');
    WriteLn('[PASS] Middle autoscroll cancel on viewport unmount (autoscroll_tests.rs)');
  finally
    RT.Free;
  end;
end;

procedure TestMiddleAutoscrollOnButtonDeclined;
var
  St: TAutoScrollBtnState;
  RT: TLuniRuntime;
  LX, LY: Single;
begin
  FillChar(St, SizeOf(St), 0);
  St.ConsumeMiddle := True;
  RT := TLuniRuntime.Create(@St, @AutoScrollMiddleView, 200.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(RT.Find('list', LX, LY), 'scroll list findable');
    RT.PointerDown(LX, LY, pbMiddle);
    RT.Frame(0.0);
    Check(St.Heard = 1, 'on_button must hear middle');
    Check(not RT.MiddleAutoscrollActive, 'consumed middle must not latch autoscroll');
  finally
    RT.Free;
  end;
  St.ConsumeMiddle := False;
  St.Heard := 0;
  RT := TLuniRuntime.Create(@St, @AutoScrollMiddleView, 200.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.PointerDown(LX, LY, pbMiddle);
    RT.Frame(0.0);
    Check(St.Heard = 1, 'declined middle still heard once');
    Check(RT.MiddleAutoscrollActive, 'declined middle latches autoscroll');
    RT.PointerDown(LX, LY, pbMiddle);
    RT.PointerUp(LX, LY + 60.0, pbMiddle);
    RT.Frame(0.0);
    Check(not RT.MiddleAutoscrollActive,
      'release past autoscroll radius ends autoscroll (on_button.rs parity)');
    WriteLn('[PASS] Middle autoscroll on_button declined (autoscroll_tests / on_button.rs)');
  finally
    RT.Free;
  end;
end;

procedure TestMiddleAutoscrollPressNotifiesAnyPress;
var
  St: TAutoScrollAnyPressState;
  RT: TLuniRuntime;
  Buttons: array[0..2] of TLuniPointerButton;
  I: Integer;
  Btn: TLuniPointerButton;
begin
  Buttons[0] := pbPrimary;
  Buttons[1] := pbSecondary;
  Buttons[2] := pbMiddle;
  for I := 0 to High(Buttons) do
  begin
    Btn := Buttons[I];
    FillChar(St, SizeOf(St), 0);
    RT := TLuniRuntime.Create(@St, @AutoScrollAnyPressView, 200.0, 200.0, DefaultEnv);
    try
      RT.Frame(0.0);
      RT.PointerDown(100.0, 40.0, pbMiddle);
      RT.PointerUp(100.0, 40.0, pbMiddle);
      RT.Frame(1.0 / 60.0);
      Check(RT.MiddleAutoscrollActive, 'autoscroll latched before dismiss press');
      St.AnyCount := 0;
      St.TargetHits := 0;
      RT.PointerDown(100.0, 140.0, Btn);
      RT.PointerUp(100.0, 140.0, Btn);
      RT.Frame(1.0 / 60.0);
      Check(not RT.MiddleAutoscrollActive, 'dismiss press must end autoscroll');
      Check(St.AnyCount = 1, 'OnAnyPress must hear the press that ends autoscroll');
      Check(St.LastBtn = Btn, 'OnAnyPress button must match dismiss press');
      Check((Abs(St.LastX - 100.0) < 0.5) and (Abs(St.LastY - 140.0) < 0.5),
        'OnAnyPress must report window coords of dismiss press');
      Check(St.TargetHits = 0, 'dismiss press must stay consumed by autoscroll');
      St.AnyCount := 0;
      RT.PointerDown(100.0, 140.0, pbPrimary);
      RT.PointerUp(100.0, 140.0, pbPrimary);
      RT.Frame(1.0 / 60.0);
      Check(St.AnyCount = 1, 'next press after autoscroll must still notify OnAnyPress');
      Check(St.TargetHits = 1, 'next press after autoscroll must reach the target');
    finally
      RT.Free;
    end;
  end;

  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @AutoScrollAnyPressView, 200.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.PointerDown(100.0, 40.0, pbMiddle);
    RT.Frame(1.0 / 60.0);
    Check(RT.MiddleAutoscrollActive, 'held middle must keep autoscroll active');
    St.AnyCount := 0;
    St.TargetHits := 0;
    RT.PointerDown(100.0, 60.0, pbPrimary);
    RT.PointerUp(100.0, 60.0, pbPrimary);
    RT.PointerUp(100.0, 40.0, pbMiddle);
    RT.Frame(1.0 / 60.0);
    Check(not RT.MiddleAutoscrollActive, 'chorded press must end held autoscroll');
    Check(St.AnyCount = 0, 'chorded press ending held autoscroll must not fire OnAnyPress');
    Check(St.TargetHits = 0, 'chorded press must stay consumed');
  finally
    RT.Free;
  end;
  WriteLn('[PASS] Middle autoscroll press notifies OnAnyPress (#13796)');
end;

procedure TestOnButtonBubblesInnermostFirst;
var
  St: TBtnBubbleState;
  RT: TLuniRuntime;
  LX, LY: Single;
begin
  FillChar(St, SizeOf(St), 0);
  St.MidTakes := True;
  RT := TLuniRuntime.Create(@St, @BtnBubbleView, 300.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(RT.Find('leaf', LX, LY), 'leaf findable');
    RT.PointerDown(LX, LY, pbBack);
    RT.PointerUp(LX, LY, pbBack);
    RT.Frame(0.0);
    Check((St.N = 2) and (St.Tags[0] = 'leaf') and (St.Tags[1] = 'mid'),
      'on_button must bubble leaf then mid when mid consumes');
    St.N := 0;
    St.LeafTakes := True;
    St.MidTakes := False;
    RT.Frame(0.0);
    RT.PointerDown(LX, LY, pbForward);
    RT.PointerUp(LX, LY, pbForward);
    RT.Frame(0.0);
    Check((St.N = 1) and (St.Tags[0] = 'leaf'), 'leaf consume stops bubbling');
    St.N := 0;
    St.LeafTakes := False;
    RT.PointerDown(LX, LY, pbForward);
    RT.PointerUp(LX, LY, pbForward);
    RT.Frame(0.0);
    Check((St.N = 3) and (St.Tags[2] = 'root'), 'none consume reaches root');
    St.N := 0;
    RT.PointerDown(LX, LY, pbPrimary);
    RT.PointerUp(LX, LY, pbPrimary);
    Check(St.N = 0, 'primary must not reach on_button');
    WriteLn('[PASS] OnButton bubbles innermost-first (on_button.rs parity)');
  finally
    RT.Free;
  end;
end;

procedure TestTouchHoldHostContextMenu;
var
  St: TTouchHoldState;
  RT: TLuniRuntime;
  Att: Integer;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @TouchHoldView, 200.0, 120.0, DefaultEnv);
  try
    RT.SetTouchHoldPolicy(thpHostContextMenu);
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 30.0, 20.0, 0.0);
    RT.Frame(0.3);
    Check(St.Secondary = 0, 'host policy must not fire before host/contextmenu');
    RT.NotifyHostTouchHold;
    Check(St.Secondary = 1, 'HostHold must fire OnSecondaryPress from Armed');
    Att := RT.TouchHoldAttempt;
    Check(not RT.ConfirmTouchHold(Att + 1), 'stale confirm after host fire is ignored');
    St.Secondary := 0;
    RT.Touch(1, tpEnded, 30.0, 20.0, 0.35);
    Check(St.Taps = 0, 'lift after host hold must not tap');

    FillChar(St, SizeOf(St), 0);
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 30.0, 20.0, 0.0);
    RT.Frame(1.75);
    Check(St.Secondary = 0, 'tick must enter Confirming not fire directly');
    Att := RT.TouchHoldAttempt;
    Check(RT.ConfirmTouchHold(Att), 'matching confirm must fire secondary once');
    Check(St.Secondary = 1, 'ConfirmHold after host-policy stall');
    WriteLn('[PASS] Touch HostContextMenu hold + host/confirm paths');
  finally
    RT.Free;
  end;
end;

procedure TestPointerDispatchImmediateFocusDrag;
var
  St: TImmDragState;
  RT: TLuniRuntime;
  PX, PY: Single;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @ImmediateDragFocusView, 240.0, 140.0, DefaultEnv);
  try
    RT.SetPointerDispatch(pdImmediate);
    RT.Frame(0.0);
    RT.PointerMove(20.0, 20.0);
    RT.PointerDown(20.0, 20.0);
    Check(RT.StepImmediateInput, 'immediate down may drain queued edges');
    Check(St.Focused, 'focusable slider must focus on pointer down');
    Check(St.N = 1, 'Drag Down must run on pointer down');
    Check(St.Phase[0] = dpDown, 'first drag phase must be Down');
    Check(Abs(St.Data[0] - 42.0) < 0.01, 'Drag Down must seed data');
    Check(RT.Pressing, 'pointer down must leave pressing true');

    RT.PointerMove(60.0, 20.0);
    Check(St.N = 1, 'pointer_move alone must not drain drag Move immediately');
    RT.Frame(1.0 / 60.0);
    Check(St.N = 2, 'paced frame must deliver drag Move');
    Check(St.Phase[1] = dpMove, 'second phase must be Move');
    Check(Abs(St.Dx[1] - 40.0) < 0.01, 'Move dx must reflect paced cursor delta');

    RT.PointerMove(90.0, 20.0);
    RT.PointerUp(90.0, 20.0);
    Check(St.N = 4, 'release must flush Move then Up in order');
    Check((St.Phase[2] = dpMove) and (St.Phase[3] = dpUp), 'final phases Move then Up');
    Check(Abs(St.Dx[3] - 70.0) < 0.01, 'Up dx must include final cursor');
    Check(Abs(St.Data[3] - 42.0) < 0.01, 'drag data must stay intact through Up');
    Check(not RT.Pressing, 'pointer up must clear pressing');

    Check(RT.Find('plain', PX, PY), 'plain findable');
    RT.PointerMove(PX, PY);
    RT.PointerDown(PX, PY);
    Check(RT.StepImmediateInput, 'plain down immediate step');
    Check(not St.Focused, 'clicking plain non-focusable content must blur slider');
    WriteLn('[PASS] Immediate pointer preserves focus, capture and drag semantics');
  finally
    RT.Free;
  end;
end;

type
  PStalePressState = ^TStalePressState;
  TStalePressState = record
    Swapped: Boolean;
    Gate: Integer;
    Keys: Integer;
    Presses: Integer;
    Blurs: Integer;
  end;

procedure OnStaleHostBlur(State: Pointer; Focused: Boolean; var Tx: TLuniTx);
begin
  if not Focused then
    Inc(PStalePressState(State)^.Blurs);
end;

function OnStaleHostKey(State: Pointer; const Ev: TLuniKeyEvent; var Tx: TLuniTx): Boolean;
begin
  Result := False;
  if (Ev.Code = lkChar) and (Ev.Text = 'a') then
  begin
    Inc(PStalePressState(State)^.Keys);
    Result := True;
  end;
end;

procedure OnStaleBtnPress(State: Pointer);
begin
  Inc(PStalePressState(State)^.Presses);
end;

function StalePressView(State: Pointer): TEl;
var
  S: PStalePressState;
  BtnKey: string;
  Btn: TEl;
begin
  S := PStalePressState(State);
  if S^.Swapped then BtnKey := 'after-btn' else BtnKey := 'before-btn';
  Btn := LuniEl.Key(BtnKey).Size(100.0, 32.0).Focusable(True).OnPress(@OnStaleBtnPress);
  case S^.Gate of
    1: Btn := Btn.Disabled(True);
    2: Btn := Btn.Opacity(0.0);
    3: Btn := Btn.Inert(True);
  end;
  Result := LuniCol.Key('host').Size(240.0, 120.0).Focusable(True)
    .OnFocusChange(@OnStaleHostBlur)
    .OnKeyTx(@OnStaleHostKey)
    .Child(LuniCol.Child(Btn));
  if S^.Gate = 4 then
    Result := Result.Child(
      LuniCol.Key('inner').Size(160.0, 60.0).Focusable(True).Modal(True));
end;

procedure StalePressKey(RT: TLuniRuntime; const Ch: string);
var
  Ev: TLuniKeyEvent;
begin
  Ev := Default(TLuniKeyEvent);
  Ev.Code := lkChar;
  Ev.Text := Ch;
  RT.KeyDown(Ev);
end;

procedure TestStalePressFocus;
var
  St: TStalePressState;
  RT: TLuniRuntime;
  BX, BY, NX, NY: Single;
  Gate: Integer;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @StalePressView, 240.0, 120.0, DefaultEnv);
  try
    RT.Frame(0.0);
    RT.SetFocus('host');
    RT.Frame(0.0);
    Check(RT.IsFocused('host'), 'host must hold focus before the press');
    St.Blurs := 0;

    Check(RT.Find('before-btn', BX, BY), 'pressed button present');
    StalePressKey(RT, 'z');
    RT.PointerDown(BX, BY);
    St.Swapped := True;
    RT.MarkDirty;
    RT.PointerUp(BX, BY);
    RT.Frame(0.0);

    Check(St.Presses = 0, 'release must not activate the replacement button');
    Check(RT.IsFocused('host'), 'stale press focus must return to the prior owner');
    StalePressKey(RT, 'a');
    RT.Frame(0.0);
    Check(St.Keys = 1, 'prior owner must keep receiving keys');

    Check(RT.Find('after-btn', NX, NY), 'replacement button present');
    RT.PointerDown(NX, NY);
    RT.PointerUp(NX, NY);
    RT.Frame(0.0);
    Check(St.Presses = 1, 'a fresh press on the replacement must activate it');
    Check(RT.IsFocused('after-btn'), 'a fresh press on the replacement must focus it');
    WriteLn('[PASS] Stale press focus returns to the prior owner (#13920)');
  finally
    RT.Free;
  end;

  for Gate := 1 to 4 do
  begin
    FillChar(St, SizeOf(St), 0);
    RT := TLuniRuntime.Create(@St, @StalePressView, 240.0, 120.0, DefaultEnv);
    try
      RT.Frame(0.0);
      RT.SetFocus('host');
      RT.Frame(0.0);
      Check(RT.Find('before-btn', BX, BY), 'gated button present');
      StalePressKey(RT, 'z');
      RT.PointerDown(BX, BY);
      St.Gate := Gate;
      RT.MarkDirty;
      RT.PointerUp(BX, BY);
      RT.Frame(0.0);
      if Gate = 4 then
        Check(RT.IsFocused('inner'), 'modal cover must take focus from the stale press')
      else
        Check(RT.IsFocused('host'), 'disabled, hidden, or inert press must restore prior focus');
      Check(St.Presses = 0, 'gated button must not receive the stale press');
    finally
      RT.Free;
    end;
  end;
  WriteLn('[PASS] Pressed button becoming unfocusable drops stale focus (#13920)');
end;

procedure TrackpadMultiplierPress(StatePtr: Pointer; var Tx: TLuniTx);
begin
  if StatePtr <> nil then ;
  TxSetTrackpadScrollMultiplier(Tx, 0.5);
end;

function TrackpadMultiplierView(StatePtr: Pointer): TEl;
var
  ScrollBox: TEl;
  I: Integer;
begin
  if StatePtr <> nil then ;
  ScrollBox := KitScrollArea('scr', 200.0, 90.0, True);
  for I := 1 to 6 do
    ScrollBox.Child(LuniEl.Size(176.0, 30.0).Fill(Oklch(0.4, 0.1, 200.0)));
  Result := LuniCol.WFull.HFull.Child(ScrollBox)
    .Child(LuniEl.Key('mul').Size(40.0, 20.0).Focusable(True).OnPressTx(@TrackpadMultiplierPress));
end;

procedure SettleScroll(RT: TLuniRuntime);
var
  I: Integer;
begin
  for I := 1 to 45 do
    RT.Frame(1.0 / 60.0);
end;

procedure TestTrackpadScrollMultiplier;
var
  St: TScrollTestState;
  RT: TLuniRuntime;
  SX, SY, Off, MaxScr: Single;
  Bad: array[0..4] of Single;
  I: Integer;
begin
  FillChar(St, SizeOf(St), 0);
  Bad[0] := 0.0;
  Bad[1] := -1.5;
  Bad[2] := NaN;
  Bad[3] := Infinity;
  Bad[4] := NegInfinity;
  RT := TLuniRuntime.Create(@St, @TrackpadMultiplierView, 300.0, 200.0, DefaultEnv);
  try
    RT.Frame(0.0);
    Check(Abs(RT.TrackpadScrollMultiplier - 1.0) < 1e-6, 'trackpad multiplier defaults to 1');
    for I := 0 to High(Bad) do
    begin
      RT.SetTrackpadScrollMultiplier(2.5);
      RT.SetTrackpadScrollMultiplier(Bad[I]);
      Check(Abs(RT.TrackpadScrollMultiplier - 1.0) < 1e-6, 'invalid trackpad multiplier restores 1');
    end;

    Check(RT.Find('scr', SX, SY), 'scr should be findable');
    MaxScr := RT.ScrollMax('scr');
    Check(MaxScr > 40.0, 'scroll range must fit the multiplier checks');

    RT.SetTrackpadScrollMultiplier(2.5);
    RT.ScrollToInstantY('scr', 0.0);
    RT.PointerWheelPrecise(SX, SY, 0.0, -8.0);
    SettleScroll(RT);
    Off := RT.ScrollOffset('scr');
    Check(Abs(Off - 20.0) < 0.6, 'precise delta must scale by the trackpad multiplier');

    RT.PointerWheelPrecise(SX, SY, 0.0, -8.0);
    SettleScroll(RT);
    Off := RT.ScrollOffset('scr');
    Check(Abs(Off - 40.0) < 0.8, 'a second precise delta must keep the same multiplier');

    RT.SetTrackpadScrollMultiplier(4.0);
    RT.PointerWheel(SX, SY, 0.0, -1.0);
    SettleScroll(RT);
    Off := RT.ScrollOffset('scr');
    Check(Abs(Off - 72.0) < 0.8, 'discrete wheel notch must ignore the trackpad multiplier');

    RT.SetTrackpadScrollMultiplier(1.0E20);
    RT.ScrollToInstantY('scr', 0.0);
    RT.PointerWheelPrecise(SX, SY, 0.0, -1.0E30);
    SettleScroll(RT);
    Off := RT.ScrollOffset('scr');
    Check((Off >= 0.0) and (Off <= RT.ScrollMax('scr') + 0.6) and
      (not IsNan(Off)) and (not IsInfinite(Off)),
      'overflowing precise scale must not poison the scroll offset');

    Check(RT.Find('mul', SX, SY), 'multiplier button present');
    RT.PointerDown(SX, SY);
    RT.PointerUp(SX, SY);
    RT.Frame(0.0);
    Check(Abs(RT.TrackpadScrollMultiplier - 0.5) < 1e-6, 'Tx must update the trackpad multiplier');
    WriteLn('[PASS] Trackpad scroll multiplier scales precise deltas only (#14002)');
  finally
    RT.Free;
  end;
end;

procedure TestPointerDispatchSecondaryMiddleImmediate;
var
  St: TExtraBtnState;
  RT: TLuniRuntime;
  TX, TY: Single;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @ExtraButtonsView, 200.0, 100.0, DefaultEnv);
  try
    RT.SetPointerDispatch(pdImmediate);
    RT.Frame(0.0);
    Check(RT.Find('target', TX, TY), 'target findable');
    RT.PointerMove(TX, TY);
    RT.PointerDown(TX, TY, pbSecondary);
    RT.PointerUp(TX, TY, pbSecondary);
    Check(St.Secondary = 1, 'immediate secondary up must deliver OnSecondaryPress');
    RT.PointerDown(TX, TY, pbMiddle);
    RT.PointerUp(TX, TY, pbMiddle);
    Check(St.Middle = 1, 'immediate middle up must deliver OnMiddlePress');
    RT.PointerDown(TX, TY, pbBack);
    RT.PointerUp(TX, TY, pbBack);
    Check(St.Back = 1, 'immediate Back up must deliver OnPressTx with pbBack');
    Check(not RT.HasInputWaiting, 'extra buttons immediate leave no queue');
    RT.Frame(0.0);
    Check((St.Secondary = 1) and (St.Middle = 1) and (St.Back = 1), 'next frame must not redeliver');
    WriteLn('[PASS] Immediate pointer drains secondary, middle and Back (pointer_dispatch_tests)');
  finally
    RT.Free;
  end;
end;

procedure TestPointerDispatchDoubleClickImmediate;
var
  St: TTouchDblState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @DblRowView, 200.0, 100.0, DefaultEnv);
  try
    RT.SetPointerDispatch(pdImmediate);
    RT.Frame(0.0);
    RT.PointerMove(30.0, 20.0);
    RT.PointerDown(30.0, 20.0);
    RT.StepImmediateInput;
    RT.PointerUp(30.0, 20.0);
    Check((St.Presses = 1) and (St.Doubles = 0), 'first click: one press, no double');
    Check(not RT.HasInputWaiting, 'first click immediate leaves no queued input');

    RT.PointerDown(30.0, 20.0);
    RT.StepImmediateInput;
    RT.PointerUp(30.0, 20.0);
    Check((St.Presses = 2) and (St.Doubles = 1), 'second click within interval must double-press');
    Check(not RT.HasInputWaiting, 'double-click immediate leaves no queued input');

    RT.Frame(0.0);
    Check((St.Presses = 2) and (St.Doubles = 1), 'next frame must not redeliver clicks');
    WriteLn('[PASS] Immediate pointer preserves double-click semantics');
  finally
    RT.Free;
  end;
end;

procedure TestTouchTapImmediateDispatch;
var
  St: TTouchTapState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @TouchTapView, 200.0, 120.0, DefaultEnv);
  try
    RT.SetPointerDispatch(pdImmediate);
    RT.Frame(0.0);
    RT.Touch(1, tpStarted, 30.0, 20.0, 0.01);
    Check(not RT.StepImmediateInput, 'touch Started must not drain tap before Ended');
    Check(St.Clicks = 0, 'touch tap fires on Ended, not Started');
    RT.Touch(1, tpEnded, 30.0, 20.0, 0.02);
    Check(RT.StepImmediateInput, 'immediate step must drain touch Ended edges');
    Check(St.Clicks = 1, 'touch tap Ended drains press before next draw');
    Check(not RT.HasInputWaiting, 'queue empty after touch tap drain');
    Check(not RT.Touching, 'touch Ended clears Touching');
    RT.Frame(0.0);
    Check(St.Clicks = 1, 'next frame must not redeliver touch tap');
    WriteLn('[PASS] Immediate touch tap edges (pointer_dispatch_tests parity)');
  finally
    RT.Free;
  end;
end;

procedure TestPointerDispatchBatchedAndImmediate;
var
  St: TPDState;
  RT: TLuniRuntime;
begin
  FillChar(St, SizeOf(St), 0);
  RT := TLuniRuntime.Create(@St, @DispatchPolicyView, 200.0, 120.0, DefaultEnv);
  try
    RT.SetPointerDispatch(pdBatched);
    RT.Frame(0.0);
    RT.PointerMove(20.0, 20.0);
    RT.PointerDown(20.0, 20.0);
    Check(RT.HasInputWaiting, 'press_on_down must queue press under Batched');
    Check(St.DownClicks = 0, 'Batched must not drain press_on_down before paced frame');
    RT.PointerUp(20.0, 20.0);
    Check(St.UpClicks = 0, 'press_on_down does not enqueue release press');
    RT.PointerMove(20.0, 75.0);
    RT.PointerDown(20.0, 75.0);
    RT.PointerUp(20.0, 75.0);
    Check(RT.HasInputWaiting, 'release click on normal button stays queued under Batched');
    Check(St.UpClicks = 0, 'Batched must not drain release click before paced frame');
    RT.Frame(1.0 / 60.0);
    Check(St.DownClicks = 1, 'paced frame drains press_on_down');
    Check(St.UpClicks = 1, 'paced frame drains release click');
    Check(not RT.HasInputWaiting, 'queue empty after paced drain');

    St.DownClicks := 0;
    St.UpClicks := 0;
    RT.SetPointerDispatch(pdImmediate);
    RT.Frame(0.0);
    RT.PointerMove(20.0, 75.0);
    RT.PointerDown(20.0, 75.0);
    Check(St.UpClicks = 0, 'immediate down on normal button does not press yet');
    RT.PointerUp(20.0, 75.0);
    Check(St.UpClicks = 1, 'immediate drains release press on pointer up');
    Check(not RT.HasInputWaiting, 'immediate leaves no queued press');

    RT.PointerMove(20.0, 20.0);
    RT.PointerDown(20.0, 20.0);
    Check(RT.StepImmediateInput, 'immediate step must drain press_on_down after down');
    Check(St.DownClicks = 1, 'immediate press_on_down fires on down');
    Check(not RT.HasInputWaiting, 'press_on_down queue empty after immediate step');
    RT.PointerUp(20.0, 20.0);
    Check(St.DownClicks = 1, 'press_on_down does not refire on release');

    WriteLn('[PASS] Batched vs Immediate pointer press queue');
  finally
    RT.Free;
  end;
end;

begin
  TestAbiSizes;
  TestMachineSeq;
  TestDiagnosticHookTap;
  TestGpuShaderAndStaging;
  TestImagePipelineAndPngRoundTrip;
  TestTextFreeTypeAndAtlas;
  TestHelloSwitchSpringAndSnap;
  TestShadowsGradientsHoverFocusAndKit;
  TestGestureScrollClipAndNewKit;
  TestTxCommitMerge;
  TestTxHandlersDragAndKey;
  TestVectorShapesAndUberShaderKinds;
  TestRichEventsClipboardAndKitParity;
  TestGrowthStackStreamingRuntime;
  TestRuntimeLaunchMarks;
  TestBidiDirectionAndLiveFloat;
  TestFlexWrapGridAndMatchedModalLiveKit;
  TestCoreGradientPrefsTrackedAndKeyframes;
  TestHarfBuzzHighlightsSpellAndVulkan;
  TestFxMermaidI18nNotifyPerfMediaKnobsAndRichKit;
  TestElColorMatrixInherit;
  TestElColorMatrixPaint;
  TestStrokeExpandCaps;
  TestShapeAreaContains;
  TestHoleTriangulationLayersLoopAndGrid;
  TestEditFeaturesRichTextAndXdnd;
  TestBackdropBlurGlAndVulkanPipeline;
  TestA11yWaylandAndPlatformMenus;
  TestKeyboardDispatchEnvParse;
  TestKeyboardDispatchBatchedAndImmediate;
  TestKeyboardDispatchImmediateRepeatRelease;
  TestKeyboardDispatchFifoPointerIme;
  TestKeyboardDispatchChainedSendKey;
  TestKeyboardDispatchChainedSendKeyCap;
  TestKeyboardDispatchShellUrgentImeFocus;
  TestPolledKeysGate;
  TestEdgeDragPureGeometry;
  TestTouchEdgeSwipeDrawerCancelsChart;
  TestTouchEdgeAlongOrOffEdgeLeavesContent;
  TestTouchEdgeInnermostHandlerWins;
  TestPointerDragFromEdgeIsContentNotEdge;
  TestTouchEdgeBeatsScrollXStrip;
  TestTouchScrollXPanOnStrip;
  TestTouchEdgeOverListNoScroll;
  TestTouchEdgeSwipeCancelled;
  TestTouchEdgeDragDataAcrossPhases;
  TestTouchDragEdgeFieldOnEdgeVsOnDrag;
  TestTouchAtOnceDragAlongEdgeNoHold;
  TestTwoFingerPinchSpanSlop;
  TestPinchBelowSlopLifting;
  TestPinchPostPinchRatcheting;
  TestPinchOwnerLockOverSibling;
  TestPinchNearEdgeLocksChartOwner;
  TestThirdFingerIgnoredDuringPinch;
  TestCancelledFingerDuringPinch;
  TestCoincidentCollapsingPinchClampMinSpan;
  TestPinchListAreaIgnoresSecondFinger;
  TestPinchInertChartIgnoresSecondFinger;
  TestPinchModalBlocksSecondFinger;
  TestNestedDecliningPinchBubblesToOuter;
  TestDeclinedPinchBeganDropsMovedAndSibling;
  TestUnmountingPinchOwnerDropsLaterEvents;
  TestTouchPinchLiveOnlySkipsCommits;
  TestTrackpadPhasedMagnifyAndPinchWheel;
  TestMenuModeIgnoresSecondFingerPinch;
  TestWindowDraggingIgnoresSecondFingerPinch;
  TestTouchWindowDragTapWithinSlopNoPress;
  TestTouchWindowDragEndAfterDragNoPress;
  TestTouchWindowDragCancelClearsPress;
  TestTouchWindowDragDoubleTap;
  TestMouseDeferredWindowDrag;
  TestPinchCancelsActiveDragAndHold;
  TestPinchStopsTouchPanWithoutFling;
  TestDecliningTouchWheelNeverScrollsList;
  TestMagnifyOnlyInScrollListNeverScrollsOuter;
  TestTouchPanOwnerLocksAllChannelsLiveOnly;
  TestPlainScrollIgnoresSecondFingerKeepsFling;
  TestEdgeDragVsSecondFingerGesture;
  TestEdgePinchBeforeSlopCancelsChartDrag;
  TestActiveEdgeIgnoresSecondFingerMagnify;
  TestSplitAncestorOwnersPhasedRotate;
  TestTwoFingerParallelTouchWheel;
  TestPinchWheelBeforeMagnifyOnDualMove;
  TestPinchSymmetricWheelBeganAheadOfMagnify;
  TestPinchCancelsConfirmingHold;
  TestPinchTwistFiveDegreesSkipsRotateThenFires;
  TestRotateBelowMinSpanIgnored;
  TestRotateWrapAcross180BranchCut;
  TestPointerDispatchImmediateTxClipboardShell;
  TestPointerDispatchEnvParse;
  TestPointerDispatchBatchedAndImmediate;
  TestPointerDispatchFifoOrder;
  TestPointerDispatchFifoLatestCursor;
  TestTouchTapBatchedDispatch;
  TestTouchTapImmediateDispatch;
  TestTouchLongPressDirect;
  TestTouchHorizontalSwipeClaimsPagerDrag;
  TestTouchScrollPanNoTap;
  TestTouchScrollPanHoldNoFling;
  TestTouchScrollPanFling;
  TestTouchSecondFingerIgnoredAndCancelNoTap;
  TestTouchDragOnElement;
  TestTouchDragNotScroll;
  TestTouchHoldConfirmingTimer;
  TestTouchHoldHostContextMenu;
  TestTouchLongPressHostDelay;
  TestTouchLongPressSlopCancel;
  TestPointerDispatchDoubleClickImmediate;
  TestOnButtonBubblesInnermostFirst;
{$IFDEF DARWIN}
  WriteLn('[PASS] Middle autoscroll suite skipped (autoscroll disabled on DARWIN)');
{$ELSE}
  TestMiddleAutoscrollOnButtonDeclined;
  TestMiddleAutoscrollPressNotifiesAnyPress;
  TestMiddleAutoscrollScrollAndPanCursor;
  TestMiddleAutoscrollResumesAfterVirtualPrependAnchor;
  TestMiddleAutoscrollResumesWhenContentGrows;
  TestMiddleAutoscrollDeadzoneNoWakeOnGrow;
  TestMiddleAutoscrollUnmountCancels;
{$ENDIF}
  TestVirtualRowsTightOverscanMountsFewer;
  TestVirtualRowsAppendOnlyPreservesScroll;
  TestVirtualRowsAppendOnlyKeyScanFast;
  TestVirtualRowsMvpMountsWindow;
  TestVirtualPlacesDedupeKeys;
  TestPointerDispatchImmediateFocusDrag;
  TestPointerDispatchSecondaryMiddleImmediate;
  TestStalePressFocus;
  TestTrackpadScrollMultiplier;
  WriteLn('ALL LUNI TESTS PASSED');
end.
