program test_luni;

{$mode objfpc}{$H+}

{ End-to-end verification suite for Luni: ABI invariants, Machine fencing,
  FreeType/Fontconfig text shaping + R8 glyph atlas, ImageAtlas + linear mips +
  PNG round-trip, and Hello switch tap + spring motion. Zero LCL. }

uses
  SysUtils, Math, luni, luni_core_color, luni_core_machine, luni_core_shape,
  luni_core_live, luni_core_gradient, luni_core_prefs, luni_core_tracked,
  luni_motion_easing, luni_motion_spring, luni_motion_gesture, luni_motion_keyframes,
  luni_motion_loop,
  luni_image_place, luni_image, luni_text_bidi, luni_text, luni_edit, luni_kit,
  luni_staging, luni_gpu_gl, luni_gpu_vk, luni_clipboard, luni_platform_dialogs,
  luni_window_wayland, luni_platform_host, luni_render_types,
  luni_ref, luni_tx, luni_input_dispatch, luni_el, luni_runtime, luni_a11y, luni_highlights, luni_spell,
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
begin
  SeqInit(Seq);
  A1 := SeqNext(Seq);
  A2 := SeqNext(Seq);
  Check((A1 = 1) and (A2 = 2) and (SeqCurrent(Seq) = 2), 'Seq must issue monotonic attempts');
  WriteLn('[PASS] Machine fencing Seq/Attempt');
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
        .Child(KitTextInput('inp', 'Name', S^.Edit, False, True, @KitInputKey))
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
    Check(RT.IsFocused('inp'), 'first focusable inp must gain focus');

    Ev := Default(TLuniKeyEvent);
    Ev.Code := lkChar;
    Ev.Text := '!';
    Check(RT.KeyDown(Ev), 'KeyDown must edit focused input');
    Check(St.Edit.Text = 'Hi!', 'TLuniTextEdit must update to Hi!');

    { Tab again -> btn, then Return triggers OnPress }
    Ev := Default(TLuniKeyEvent);
    Ev.Code := lkTab;
    RT.KeyDown(Ev);
    Check(RT.IsFocused('btn'), 'second focusable btn must gain focus');
    Ev.Code := lkReturn;
    RT.KeyDown(Ev);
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
    RT.Frame(0.0);
    RT.PointerMove(20.0, 20.0);
    RT.PointerDown(20.0, 20.0);
    Check(St.Focused, 'focusable slider must focus on pointer down');
    Check(RT.Pressing, 'pointer down must set pressing');
    Check(St.DragPhases = 1, 'on_drag Down must run on pointer down');
    Check(Abs(St.LastDragData - 42.0) < 0.01, 'on_drag Down must seed Drag.Data');

    RT.PointerMove(60.0, 20.0);
    Check(St.DragPhases = 2, 'on_drag Move must run on pointer move while captured');
    Check(Abs(St.LastDragDx - 40.0) < 0.01, 'on_drag Move dx must be window delta');

    RT.PointerUp(90.0, 20.0);
    Check(not RT.Pressing, 'pointer up must clear pressing');
    Check(St.DragPhases = 3, 'on_drag Up must run on release');
    Check(Abs(St.LastDragDx - 70.0) < 0.01, 'final drag dx must include release position');

    Check(RT.Find('plain', PX, PY), 'plain area findable');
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

procedure TestBidiDirectionAndLiveFloat;
var
  HasStrong: Boolean;
  Dir: TLuniDirection;
  Flow: TLuniFlow;
  Ranges: TParagraphRangeArray;
  LF: TLiveFloat;
  GT: TGrowTrack;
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

  GT := GrowTrackNew(0.0);
  GrowTrackRetarget(GT, 100.0);
  while GrowTrackStep(GT, 0.05, 0.25) do ;
  Check(Abs(GT.Height - 100.0) < 0.1, 'GrowTrack must reach retargeted height');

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
        .LayerAlpha(0.5).Rotate(Pi * 0.25)
    );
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
      if Round(RT.Instances[I].Params[1]) = Ord(lkLayer) then HasLayerInst := True;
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
  TestBidiDirectionAndLiveFloat;
  TestFlexWrapGridAndMatchedModalLiveKit;
  TestCoreGradientPrefsTrackedAndKeyframes;
  TestHarfBuzzHighlightsSpellAndVulkan;
  TestFxMermaidI18nNotifyPerfMediaKnobsAndRichKit;
  TestHoleTriangulationLayersLoopAndGrid;
  TestEditFeaturesRichTextAndXdnd;
  TestBackdropBlurGlAndVulkanPipeline;
  TestA11yWaylandAndPlatformMenus;
  TestPointerDispatchEnvParse;
  TestPointerDispatchBatchedAndImmediate;
  TestPointerDispatchFifoOrder;
  WriteLn('ALL LUNI TESTS PASSED');
end.
