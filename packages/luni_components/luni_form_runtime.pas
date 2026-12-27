unit luni_form_runtime;

{$mode objfpc}{$H+}

{ Connects TLuniForm / TLuni* controls to TLuniRuntime via LuniRun (native window loop).
  Zero LCL. Spec 11 P1. }

interface

uses
  Classes, SysUtils, luni, luni_component_base, luni_form, luni_panel, luni_button, luni_label,
  luni_edit_control;

procedure RunLuniForm(AForm: TLuniForm);

implementation

type
  PFormRunState = ^TFormRunState;
  TFormRunState = record
    Form: TLuniForm;
  end;

function ControlToEl(C: TLuniControl; const T: TLuniTokTheme): TEl;
var
  Btn: TLuniButton;
  Pnl: TLuniPanel;
  Lbl: TLuniLabel;
  Ed: TLuniEdit;
  I: Integer;
  Child: TComponent;
  Inner: TEl;
  KeyStr: string;
begin
  if C is TLuniLabel then
  begin
    Lbl := TLuniLabel(C);
    KeyStr := Lbl.Name;
    if KeyStr = '' then
      KeyStr := 'label';
    Result := LuniText(Lbl.Caption).Key(KeyStr).Absolute(Lbl.Left, Lbl.Top)
      .Font(TypeBody).Color(T.Text);
    Exit;
  end
  else if C is TLuniEdit then
  begin
    Ed := TLuniEdit(C);
    KeyStr := Ed.Name;
    if KeyStr = '' then
      KeyStr := 'edit';
    Result := LuniCol.Key(KeyStr).Size(Ed.Width, Ed.Height).Absolute(Ed.Left, Ed.Top)
      .Radius(6.0).Fill(T.ControlTrack).Border(1.0, T.CardBorder)
      .Padding(8.0)
      .Child(LuniText(Ed.Text).Font(TypeBody).Color(T.Text));
    Exit;
  end
  else if C is TLuniButton then
  begin
    Btn := TLuniButton(C);
    KeyStr := Btn.Name;
    if KeyStr = '' then
      KeyStr := 'button';
    Result := LuniEl.Key(KeyStr).Size(Btn.Width, Btn.Height).Absolute(Btn.Left, Btn.Top)
      .Radius(6.0).Fill(T.ControlOff).Motion(SpringSnappy)
      .OnPress(@Btn.LuniPressBridge).Lbl(Btn.Caption).Focusable(Btn.Enabled);
    Exit;
  end;
  if C is TLuniPanel then
  begin
    Pnl := TLuniPanel(C);
    KeyStr := Pnl.Name;
    if KeyStr = '' then
      KeyStr := 'panel';
    Inner := LuniCol.Key(KeyStr).Size(Pnl.Width, Pnl.Height).Absolute(Pnl.Left, Pnl.Top)
      .Fill(T.ControlTrack);
    for I := 0 to Pnl.ComponentCount - 1 do
    begin
      Child := Pnl.Components[I];
      if (Child is TLuniControl) and (Child <> Pnl) and TLuniControl(Child).Visible then
        Inner := Inner.Child(ControlToEl(TLuniControl(Child), T));
    end;
    Result := Inner;
    Exit;
  end;
  KeyStr := C.Name;
  if KeyStr = '' then
    KeyStr := 'control';
  Result := LuniCol.Key(KeyStr).Size(C.Width, C.Height).Absolute(C.Left, C.Top);
end;

function FormView(StatePtr: Pointer): TEl;
var
  St: PFormRunState;
  F: TLuniForm;
  T: TLuniTokTheme;
  Root: TEl;
  I: Integer;
  C: TComponent;
  Ctrl: TLuniControl;
begin
  St := PFormRunState(StatePtr);
  F := St^.Form;
  T := TokTheme(True);
  Root := LuniCol.WFull.HFull.Center.Gap(8.0).Fill(T.Bg);
  for I := 0 to F.ComponentCount - 1 do
  begin
    C := F.Components[I];
    if not (C is TLuniControl) then
      Continue;
    Ctrl := TLuniControl(C);
    if Ctrl = F then
      Continue;
    if Ctrl.Owner <> F then
      Continue;
    if not Ctrl.Visible then
      Continue;
    Root := Root.Child(ControlToEl(Ctrl, T));
  end;
  Result := Root;
end;

procedure RunLuniForm(AForm: TLuniForm);
var
  St: TFormRunState;
  Spec: TLuniAppSpec;
  Title: string;
  W, H: Single;
begin
  if AForm = nil then
    raise Exception.Create('RunLuniForm: form is nil');
  Title := AForm.Caption;
  if Title = '' then
    Title := AForm.Name;
  W := AForm.Width;
  H := AForm.Height;
  if W < 64 then
    W := 320;
  if H < 64 then
    H := 200;
  St.Form := AForm;
  Spec := LuniAppSpec(Title, W, H, @St, @FormView);
  if Assigned(AForm.OnShow) then
    AForm.OnShow(AForm);
  try
    LuniRun(Spec);
  finally
    if Assigned(AForm.OnClose) then
      AForm.OnClose(AForm);
  end;
end;

end.