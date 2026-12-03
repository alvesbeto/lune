program kit_gallery;

{$mode objfpc}{$H+}

{ Showcase app using Luni Kit components: KitCard with Gaussian shadow,
  KitBadge, KitButton with vertical gradient & hover fill, KitSwitch on spring,
  KitCheckbox, KitSlider, KitTabItem, KitScrollArea, and KitTextInput backed
  by TLuniTextEdit. Zero Lazarus LCL. }

uses
  SysUtils, Math, luni, luni_core_tok, luni_edit, luni_kit;

type
  PGalleryState = ^TGalleryState;
  TGalleryState = record
    Dark: Boolean;
    Count: Integer;
    SwitchOn: Boolean;
    Agreed: Boolean;
    TabIdx: Integer;
    Progress: Single;
    Input: TLuniTextEdit;
  end;

procedure OnIncrement(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := PGalleryState(StatePtr);
  Inc(S^.Count);
end;

procedure OnToggleTheme(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := PGalleryState(StatePtr);
  S^.Dark := not S^.Dark;
end;

procedure OnToggleSwitch(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := PGalleryState(StatePtr);
  S^.SwitchOn := not S^.SwitchOn;
end;

procedure OnToggleAgreed(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := PGalleryState(StatePtr);
  S^.Agreed := not S^.Agreed;
end;

procedure OnTabControls(StatePtr: Pointer);
begin
  PGalleryState(StatePtr)^.TabIdx := 0;
end;

procedure OnTabFeed(StatePtr: Pointer);
begin
  PGalleryState(StatePtr)^.TabIdx := 1;
end;

procedure OnSliderDec(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := PGalleryState(StatePtr);
  S^.Progress := Max(0.0, S^.Progress - 0.1);
end;

procedure OnSliderInc(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := PGalleryState(StatePtr);
  S^.Progress := Min(1.0, S^.Progress + 0.1);
end;

procedure OnInputKey(StatePtr: Pointer; const Ev: TLuniKeyEvent);
var
  S: PGalleryState;
begin
  S := PGalleryState(StatePtr);
  ApplyKeyToTextEdit(S^.Input, Ev);
end;

function View(StatePtr: Pointer): TEl;
var
  S: PGalleryState;
  T: TLuniTokTheme;
  Card, HeaderRow, TabRow, BtnRow, SwitchRow, ScrollList: TEl;
  I: Integer;
begin
  S := PGalleryState(StatePtr);
  T := TokTheme(S^.Dark);

  HeaderRow := LuniRow
    .JustifyBetween
    .WFull
    .Child(LuniText('Luni Kit Gallery').Font(TypeTitle).Color(T.Text))
    .Child(KitBadge(Format('Count: %d', [S^.Count]), 0, S^.Dark));

  TabRow := LuniRow
    .Gap(8.0)
    .WFull
    .Child(KitTabItem('tab_controls', 'Controls', S^.TabIdx = 0, S^.Dark, @OnTabControls))
    .Child(KitTabItem('tab_feed', 'Feed', S^.TabIdx = 1, S^.Dark, @OnTabFeed));

  Card := KitCard(S^.Dark, 'main_card')
    .Size(380.0, 310.0)
    .Child(HeaderRow)
    .Child(TabRow);

  if S^.TabIdx = 0 then
  begin
    BtnRow := LuniRow
      .Gap(10.0)
      .Child(KitButton('btn_inc', 'Increment', kvPrimary, S^.Dark, @OnIncrement))
      .Child(KitButton('btn_theme', 'Toggle Theme', kvSecondary, S^.Dark, @OnToggleTheme));

    SwitchRow := LuniRow
      .Gap(12.0)
      .Center
      .Child(LuniText('Notify').Font(TypeBody).Color(T.TextSecondary))
      .Child(KitSwitch('sw_notify', 'Notify', S^.SwitchOn, S^.Dark, @OnToggleSwitch))
      .Child(KitCheckbox('chk_agree', 'Ready', S^.Agreed, S^.Dark, @OnToggleAgreed));

    Card
      .Child(KitTextInput('input_name', 'Type here...', S^.Input, False, S^.Dark, @OnInputKey))
      .Child(SwitchRow)
      .Child(KitSlider('sld_progress', S^.Progress, 240.0, S^.Dark, @OnSliderDec, @OnSliderInc))
      .Child(BtnRow);
  end
  else
  begin
    ScrollList := KitScrollArea('scroll_feed', 332.0, 190.0, S^.Dark);
    for I := 1 to 8 do
      ScrollList.Child(
        LuniRow
          .Size(308.0, 34.0)
          .Padding(8.0)
          .Radius(RADIUS_SM)
          .Fill(T.ControlTrack)
          .Border(1.0, T.CardBorder)
          .JustifyBetween
          .Center
          .Child(LuniText(Format('Feed item #%d', [I])).Font(TypeBody).Color(T.Text))
          .Child(KitBadge('OK', I, S^.Dark))
      );
    Card.Child(ScrollList);
  end;

  Result := LuniCol
    .WFull
    .HFull
    .Center
    .Fill(T.Bg)
    .Child(Card);
end;

procedure SceneClicked(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := PGalleryState(StatePtr);
  S^.Count := 42;
  S^.SwitchOn := True;
  S^.Agreed := True;
  S^.Progress := 0.72;
  S^.TabIdx := 0;
  S^.Input.SetText('Pure Pascal UI');
end;

var
  AppState: TGalleryState;
  Spec: TLuniAppSpec;
begin
  AppState.Dark := True;
  AppState.Count := 0;
  AppState.SwitchOn := False;
  AppState.Agreed := False;
  AppState.TabIdx := 0;
  AppState.Progress := 0.35;
  AppState.Input := TLuniTextEdit.Create('Luni v0.1');
  try
    Spec := LuniAppSpec('Luni Kit Gallery', 460.0, 380.0, @AppState, @View);
    AddAppScene(Spec, 'active', @SceneClicked);
    LuniRun(Spec);
  finally
    AppState.Input.Free;
  end;
end.
