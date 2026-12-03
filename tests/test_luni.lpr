program test_luni;

{$mode objfpc}{$H+}

{ End-to-end verification suite for Luni: ABI invariants, Machine fencing,
  FreeType/Fontconfig text shaping + R8 glyph atlas, ImageAtlas + linear mips +
  PNG round-trip, and Hello switch tap + spring motion. Zero LCL. }

uses
  SysUtils, Math, luni, luni_core_color, luni_core_machine, luni_motion_easing,
  luni_motion_spring, luni_motion_gesture, luni_image_place, luni_image,
  luni_text, luni_edit, luni_kit, luni_staging, luni_gpu_gl,
  luni_render_types, luni_ref, luni_tx, luni_el, luni_runtime;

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
  WriteLn('ALL LUNI TESTS PASSED');
end.
