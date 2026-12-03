program hello;

{$mode objfpc}{$H+}

{ Direct Pascal port of rune/examples/hello/src/main.rs.
  The smallest Luni app: one piece of state, a view of it, and a switch that flips it on a spring.
  Run:
    ./bin/hello --tree
    ./bin/hello --snap hello.ppm --scene on
    ./bin/hello --tap switch --frames 12 --tree }

uses
  SysUtils, luni;

type
  PState = ^TState;
  TState = record
    On: Boolean;
  end;

procedure ToggleSwitch(StatePtr: Pointer);
var
  S: PState;
begin
  S := PState(StatePtr);
  S^.On := not S^.On;
end;

function View(StatePtr: Pointer): TEl;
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

procedure SceneOn(StatePtr: Pointer);
begin
  PState(StatePtr)^.On := True;
end;

var
  AppState: TState;
  Spec: TLuniAppSpec;
begin
  AppState.On := False;
  Spec := LuniAppSpec('Hello', 320.0, 200.0, @AppState, @View);
  AddAppScene(Spec, 'on', @SceneOn);
  LuniRun(Spec);
end.
