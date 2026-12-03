unit luni_taffy;

{$mode objfpc}{$H+}

{ Port of crates/rune-taffy/src/lib.rs + store.rs + Flexbox solver for Luni.
  Retained LayoutStore driving Flexbox / Block layout in pure Free Pascal without LCL. }

interface

uses
  SysUtils, Math;

type
  TSlotId = LongWord;

  TDisplayMode = (dmFlex, dmBlock, dmNone);
  TPositionMode = (pmRelative, pmAbsolute);
  TFlexDir = (fdRow, fdColumn);
  TAlignMode = (amAuto, amStart, amEnd, amCenter, amStretch);
  TJustifyMode = (jmStart, jmEnd, jmCenter, jmSpaceBetween, jmSpaceAround, jmSpaceEvenly);
  TDimKind = (dkAuto, dkPoints, dkPercent);

  TDim = record
    Kind: TDimKind;
    Value: Single;
  end;

  TEdges = record
    Left, Top, Right, Bottom: Single;
  end;

  TMeasureFunc = procedure(NodeId: TSlotId; UserData: Pointer; MaxWidth: Single; out OutW, OutH: Single);

  TCompactStyle = record
    Display: TDisplayMode;
    Position: TPositionMode;
    FlexDirection: TFlexDir;
    AlignItems: TAlignMode;
    AlignSelf: TAlignMode;
    JustifyContent: TJustifyMode;
    Width: TDim;
    Height: TDim;
    MinWidth: TDim;
    MinHeight: TDim;
    MaxWidth: TDim;
    MaxHeight: TDim;
    Padding: TEdges;
    Margin: TEdges;
    Inset: TEdges;
    HasInsetLeft, HasInsetTop, HasInsetRight, HasInsetBottom: Boolean;
    GapRow: Single;
    GapCol: Single;
    FlexGrow: Single;
    FlexShrink: Single;
  end;

  { 32-byte unrounded box geometry matching rune_taffy::BoxLayout }
  TBoxLayout = packed record
    X: Single;
    Y: Single;
    W: Single;
    H: Single;
    Inset: array[0..3] of Single; { left, top, right, bottom = padding + border }
  end;

  TLayoutSlot = record
    Style: TCompactStyle;
    Layout: TBoxLayout;
    Children: array of TSlotId;
    MeasureFn: TMeasureFunc;
    MeasureUser: Pointer;
    IntrinsicW: Single;
    IntrinsicH: Single;
  end;

  TLuniLayoutStore = class
  private
    FSlots: array of TLayoutSlot;
    procedure MeasureSubtree(Id: TSlotId; AvailW, AvailH: Single; out W, H: Single);
    procedure LayoutSubtree(Id: TSlotId; X, Y, W, H: Single);
  public
    constructor Create;
    procedure Clear;
    function NewLeaf(const Style: TCompactStyle; MeasureFn: TMeasureFunc = nil; UserData: Pointer = nil): TSlotId;
    function NewWithChildren(const Style: TCompactStyle; const ChildIds: array of TSlotId): TSlotId;
    procedure AddChild(ParentId, ChildId: TSlotId);
    procedure ComputeLayout(RootId: TSlotId; AvailW, AvailH: Single);
    function GetLayout(Id: TSlotId): TBoxLayout;
    function GetStyle(Id: TSlotId): TCompactStyle;
    function ChildCount(Id: TSlotId): Integer;
    function ChildAt(Id: TSlotId; Idx: Integer): TSlotId;
  end;

function DimAuto: TDim;
function DimPoints(V: Single): TDim;
function DimPercent(V: Single): TDim;
function EdgesZero: TEdges;
function EdgesAll(V: Single): TEdges;
function DefaultCompactStyle: TCompactStyle;

implementation

function DimAuto: TDim;
begin
  Result.Kind := dkAuto;
  Result.Value := 0.0;
end;

function DimPoints(V: Single): TDim;
begin
  Result.Kind := dkPoints;
  Result.Value := V;
end;

function DimPercent(V: Single): TDim;
begin
  Result.Kind := dkPercent;
  Result.Value := V;
end;

function EdgesZero: TEdges;
begin
  Result.Left := 0.0;
  Result.Top := 0.0;
  Result.Right := 0.0;
  Result.Bottom := 0.0;
end;

function EdgesAll(V: Single): TEdges;
begin
  Result.Left := V;
  Result.Top := V;
  Result.Right := V;
  Result.Bottom := V;
end;

function DefaultCompactStyle: TCompactStyle;
begin
  Result := Default(TCompactStyle);
  Result.Display := dmFlex;
  Result.Position := pmRelative;
  Result.FlexDirection := fdRow;
  Result.AlignItems := amStretch;
  Result.AlignSelf := amAuto;
  Result.JustifyContent := jmStart;
  Result.Width := DimAuto;
  Result.Height := DimAuto;
  Result.MinWidth := DimAuto;
  Result.MinHeight := DimAuto;
  Result.MaxWidth := DimAuto;
  Result.MaxHeight := DimAuto;
  Result.FlexGrow := 0.0;
  Result.FlexShrink := 1.0;
end;

function ResolveDim(const D: TDim; ParentVal: Single; out HasVal: Boolean): Single;
begin
  case D.Kind of
    dkPoints:
      begin
        HasVal := True;
        Result := D.Value;
      end;
    dkPercent:
      begin
        if ParentVal >= 0.0 then
        begin
          HasVal := True;
          Result := ParentVal * D.Value;
        end
        else
        begin
          HasVal := False;
          Result := 0.0;
        end;
      end;
  else
    HasVal := False;
    Result := 0.0;
  end;
end;

function ClampMinMax(V: Single; const MinD, MaxD: TDim; ParentVal: Single): Single;
var
  HasLim: Boolean;
  Lim: Single;
begin
  Result := V;
  Lim := ResolveDim(MaxD, ParentVal, HasLim);
  if HasLim and (Result > Lim) then Result := Lim;
  Lim := ResolveDim(MinD, ParentVal, HasLim);
  if HasLim and (Result < Lim) then Result := Lim;
  if Result < 0.0 then Result := 0.0;
end;

constructor TLuniLayoutStore.Create;
begin
  inherited Create;
  SetLength(FSlots, 0);
end;

procedure TLuniLayoutStore.Clear;
begin
  SetLength(FSlots, 0);
end;

function TLuniLayoutStore.NewLeaf(const Style: TCompactStyle; MeasureFn: TMeasureFunc; UserData: Pointer): TSlotId;
var
  Idx: Integer;
begin
  Idx := Length(FSlots);
  SetLength(FSlots, Idx + 1);
  FSlots[Idx] := Default(TLayoutSlot);
  FSlots[Idx].Style := Style;
  FSlots[Idx].MeasureFn := MeasureFn;
  FSlots[Idx].MeasureUser := UserData;
  Result := TSlotId(Idx);
end;

function TLuniLayoutStore.NewWithChildren(const Style: TCompactStyle; const ChildIds: array of TSlotId): TSlotId;
var
  I: Integer;
begin
  Result := NewLeaf(Style, nil, nil);
  SetLength(FSlots[Result].Children, Length(ChildIds));
  for I := 0 to High(ChildIds) do
    FSlots[Result].Children[I] := ChildIds[I];
end;

procedure TLuniLayoutStore.AddChild(ParentId, ChildId: TSlotId);
var
  N: Integer;
begin
  N := Length(FSlots[ParentId].Children);
  SetLength(FSlots[ParentId].Children, N + 1);
  FSlots[ParentId].Children[N] := ChildId;
end;

procedure TLuniLayoutStore.MeasureSubtree(Id: TSlotId; AvailW, AvailH: Single; out W, H: Single);
var
  St: TCompactStyle;
  HasW, HasH: Boolean;
  ExplW, ExplH, PadW, PadH, InnerAvailW, InnerAvailH: Single;
  I, RelCount: Integer;
  Cid: TSlotId;
  CSt: TCompactStyle;
  CW, CH, MainSum, CrossMax, Gap: Single;
begin
  St := FSlots[Id].Style;
  if St.Display = dmNone then
  begin
    W := 0.0;
    H := 0.0;
    Exit;
  end;

  PadW := St.Padding.Left + St.Padding.Right;
  PadH := St.Padding.Top + St.Padding.Bottom;

  ExplW := ResolveDim(St.Width, AvailW, HasW);
  ExplH := ResolveDim(St.Height, AvailH, HasH);

  if HasW then InnerAvailW := Max(0.0, ExplW - PadW)
  else if AvailW >= 0.0 then InnerAvailW := Max(0.0, AvailW - PadW)
  else InnerAvailW := -1.0;

  if HasH then InnerAvailH := Max(0.0, ExplH - PadH)
  else if AvailH >= 0.0 then InnerAvailH := Max(0.0, AvailH - PadH)
  else InnerAvailH := -1.0;

  if (Length(FSlots[Id].Children) = 0) and Assigned(FSlots[Id].MeasureFn) then
  begin
    FSlots[Id].MeasureFn(Id, FSlots[Id].MeasureUser, InnerAvailW, CW, CH);
    W := CW + PadW;
    H := CH + PadH;
  end
  else if Length(FSlots[Id].Children) = 0 then
  begin
    W := PadW;
    H := PadH;
  end
  else
  begin
    MainSum := 0.0;
    CrossMax := 0.0;
    RelCount := 0;
    if St.FlexDirection = fdRow then Gap := St.GapCol else Gap := St.GapRow;

    for I := 0 to High(FSlots[Id].Children) do
    begin
      Cid := FSlots[Id].Children[I];
      CSt := FSlots[Cid].Style;
      if (CSt.Display = dmNone) or (CSt.Position = pmAbsolute) then
        Continue;
      MeasureSubtree(Cid, InnerAvailW, InnerAvailH, CW, CH);
      CW := CW + CSt.Margin.Left + CSt.Margin.Right;
      CH := CH + CSt.Margin.Top + CSt.Margin.Bottom;
      Inc(RelCount);
      if St.FlexDirection = fdRow then
      begin
        MainSum := MainSum + CW;
        if CH > CrossMax then CrossMax := CH;
      end
      else
      begin
        MainSum := MainSum + CH;
        if CW > CrossMax then CrossMax := CW;
      end;
    end;
    if RelCount > 1 then
      MainSum := MainSum + Gap * (RelCount - 1);

    if St.FlexDirection = fdRow then
    begin
      W := MainSum + PadW;
      H := CrossMax + PadH;
    end
    else
    begin
      W := CrossMax + PadW;
      H := MainSum + PadH;
    end;
  end;

  if HasW then W := ExplW;
  if HasH then H := ExplH;
  W := ClampMinMax(W, St.MinWidth, St.MaxWidth, AvailW);
  H := ClampMinMax(H, St.MinHeight, St.MaxHeight, AvailH);
  FSlots[Id].IntrinsicW := W;
  FSlots[Id].IntrinsicH := H;
end;

procedure TLuniLayoutStore.LayoutSubtree(Id: TSlotId; X, Y, W, H: Single);
var
  St, CSt: TCompactStyle;
  PadL, PadT, PadR, PadB, InnerW, InnerH: Single;
  I, RelCount, N: Integer;
  RelIdx: array of Integer;
  BaseMain, BaseCross, FinalMain, FinalCross: array of Single;
  Cid: TSlotId;
  CW, CH, Gap, TotalBaseMain, FreeSpace, TotalGrow, TotalShrink, ShrinkScaled: Single;
  StartOffset, StepGap, CursorMain, ChildX, ChildY, ChildW, ChildH: Single;
  EffAlign: TAlignMode;
  HasCW, HasCH: Boolean;
begin
  St := FSlots[Id].Style;
  FSlots[Id].Layout.X := X;
  FSlots[Id].Layout.Y := Y;
  FSlots[Id].Layout.W := W;
  FSlots[Id].Layout.H := H;
  FSlots[Id].Layout.Inset[0] := St.Padding.Left;
  FSlots[Id].Layout.Inset[1] := St.Padding.Top;
  FSlots[Id].Layout.Inset[2] := St.Padding.Right;
  FSlots[Id].Layout.Inset[3] := St.Padding.Bottom;

  N := Length(FSlots[Id].Children);
  if N = 0 then Exit;

  PadL := St.Padding.Left;
  PadT := St.Padding.Top;
  PadR := St.Padding.Right;
  PadB := St.Padding.Bottom;
  InnerW := Max(0.0, W - PadL - PadR);
  InnerH := Max(0.0, H - PadT - PadB);

  SetLength(RelIdx, N);
  SetLength(BaseMain, N);
  SetLength(BaseCross, N);
  SetLength(FinalMain, N);
  SetLength(FinalCross, N);
  RelCount := 0;
  TotalBaseMain := 0.0;
  TotalGrow := 0.0;
  TotalShrink := 0.0;

  if St.FlexDirection = fdRow then Gap := St.GapCol else Gap := St.GapRow;

  { First collect relative children and their base sizes }
  for I := 0 to N - 1 do
  begin
    Cid := FSlots[Id].Children[I];
    CSt := FSlots[Cid].Style;
    if CSt.Display = dmNone then
    begin
      LayoutSubtree(Cid, 0.0, 0.0, 0.0, 0.0);
      Continue;
    end;
    if CSt.Position = pmAbsolute then
      Continue;

    MeasureSubtree(Cid, InnerW, InnerH, CW, CH);
    RelIdx[RelCount] := I;
    if St.FlexDirection = fdRow then
    begin
      BaseMain[RelCount] := CW;
      BaseCross[RelCount] := CH;
      TotalBaseMain := TotalBaseMain + CW + CSt.Margin.Left + CSt.Margin.Right;
    end
    else
    begin
      BaseMain[RelCount] := CH;
      BaseCross[RelCount] := CW;
      TotalBaseMain := TotalBaseMain + CH + CSt.Margin.Top + CSt.Margin.Bottom;
    end;
    TotalGrow := TotalGrow + Max(0.0, CSt.FlexGrow);
    TotalShrink := TotalShrink + Max(0.0, CSt.FlexShrink) * BaseMain[RelCount];
    Inc(RelCount);
  end;

  if RelCount > 1 then
    TotalBaseMain := TotalBaseMain + Gap * (RelCount - 1);

  if St.FlexDirection = fdRow then
    FreeSpace := InnerW - TotalBaseMain
  else
    FreeSpace := InnerH - TotalBaseMain;

  { Resolve main & cross sizes }
  for I := 0 to RelCount - 1 do
  begin
    Cid := FSlots[Id].Children[RelIdx[I]];
    CSt := FSlots[Cid].Style;
    FinalMain[I] := BaseMain[I];
    if (FreeSpace > 0.0) and (TotalGrow > 0.0) and (CSt.FlexGrow > 0.0) then
      FinalMain[I] := BaseMain[I] + FreeSpace * (CSt.FlexGrow / TotalGrow)
    else if (FreeSpace < 0.0) and (TotalShrink > 0.0) and (CSt.FlexShrink > 0.0) then
    begin
      ShrinkScaled := BaseMain[I] * CSt.FlexShrink;
      FinalMain[I] := Max(0.0, BaseMain[I] + FreeSpace * (ShrinkScaled / TotalShrink));
    end;

    EffAlign := CSt.AlignSelf;
    if EffAlign = amAuto then EffAlign := St.AlignItems;

    if St.FlexDirection = fdRow then
    begin
      ResolveDim(CSt.Height, InnerH, HasCH);
      if (EffAlign = amStretch) and (not HasCH) then
        FinalCross[I] := Max(0.0, InnerH - CSt.Margin.Top - CSt.Margin.Bottom)
      else
        FinalCross[I] := BaseCross[I];
    end
    else
    begin
      ResolveDim(CSt.Width, InnerW, HasCW);
      if (EffAlign = amStretch) and (not HasCW) then
        FinalCross[I] := Max(0.0, InnerW - CSt.Margin.Left - CSt.Margin.Right)
      else
        FinalCross[I] := BaseCross[I];
    end;
  end;

  { Recompute remaining free space after flex grow/shrink for justify-content }
  TotalBaseMain := 0.0;
  for I := 0 to RelCount - 1 do
  begin
    Cid := FSlots[Id].Children[RelIdx[I]];
    CSt := FSlots[Cid].Style;
    if St.FlexDirection = fdRow then
      TotalBaseMain := TotalBaseMain + FinalMain[I] + CSt.Margin.Left + CSt.Margin.Right
    else
      TotalBaseMain := TotalBaseMain + FinalMain[I] + CSt.Margin.Top + CSt.Margin.Bottom;
  end;
  if RelCount > 1 then
    TotalBaseMain := TotalBaseMain + Gap * (RelCount - 1);

  if St.FlexDirection = fdRow then
    FreeSpace := InnerW - TotalBaseMain
  else
    FreeSpace := InnerH - TotalBaseMain;

  StartOffset := 0.0;
  StepGap := Gap;
  case St.JustifyContent of
    jmStart: StartOffset := 0.0;
    jmEnd: StartOffset := Max(0.0, FreeSpace);
    jmCenter: StartOffset := FreeSpace * 0.5;
    jmSpaceBetween:
      if RelCount > 1 then
        StepGap := Gap + Max(0.0, FreeSpace) / (RelCount - 1);
    jmSpaceAround:
      if RelCount > 0 then
      begin
        StartOffset := Max(0.0, FreeSpace) / (RelCount * 2.0);
        StepGap := Gap + Max(0.0, FreeSpace) / RelCount;
      end;
    jmSpaceEvenly:
      if RelCount > 0 then
      begin
        StartOffset := Max(0.0, FreeSpace) / (RelCount + 1);
        StepGap := Gap + StartOffset;
      end;
  end;

  CursorMain := StartOffset;
  for I := 0 to RelCount - 1 do
  begin
    Cid := FSlots[Id].Children[RelIdx[I]];
    CSt := FSlots[Cid].Style;
    EffAlign := CSt.AlignSelf;
    if EffAlign = amAuto then EffAlign := St.AlignItems;

    if St.FlexDirection = fdRow then
    begin
      ChildW := FinalMain[I];
      ChildH := FinalCross[I];
      ChildX := PadL + CursorMain + CSt.Margin.Left;
      case EffAlign of
        amEnd: ChildY := PadT + InnerH - ChildH - CSt.Margin.Bottom;
        amCenter: ChildY := PadT + (InnerH - ChildH) * 0.5 + CSt.Margin.Top - CSt.Margin.Bottom;
      else
        ChildY := PadT + CSt.Margin.Top;
      end;
      CursorMain := CursorMain + CSt.Margin.Left + ChildW + CSt.Margin.Right + StepGap;
    end
    else
    begin
      ChildH := FinalMain[I];
      ChildW := FinalCross[I];
      ChildY := PadT + CursorMain + CSt.Margin.Top;
      case EffAlign of
        amEnd: ChildX := PadL + InnerW - ChildW - CSt.Margin.Right;
        amCenter: ChildX := PadL + (InnerW - ChildW) * 0.5 + CSt.Margin.Left - CSt.Margin.Right;
      else
        ChildX := PadL + CSt.Margin.Left;
      end;
      CursorMain := CursorMain + CSt.Margin.Top + ChildH + CSt.Margin.Bottom + StepGap;
    end;

    LayoutSubtree(Cid, ChildX, ChildY, ChildW, ChildH);
  end;

  { Position absolute children relative to parent padding box }
  for I := 0 to N - 1 do
  begin
    Cid := FSlots[Id].Children[I];
    CSt := FSlots[Cid].Style;
    if (CSt.Display = dmNone) or (CSt.Position <> pmAbsolute) then
      Continue;
    MeasureSubtree(Cid, W, H, CW, CH);
    ChildW := CW;
    ChildH := CH;
    if CSt.HasInsetLeft then ChildX := CSt.Inset.Left
    else if CSt.HasInsetRight then ChildX := W - ChildW - CSt.Inset.Right
    else ChildX := PadL;

    if CSt.HasInsetTop then ChildY := CSt.Inset.Top
    else if CSt.HasInsetBottom then ChildY := H - ChildH - CSt.Inset.Bottom
    else ChildY := PadT;

    LayoutSubtree(Cid, ChildX, ChildY, ChildW, ChildH);
  end;
end;

procedure TLuniLayoutStore.ComputeLayout(RootId: TSlotId; AvailW, AvailH: Single);
var
  RW, RH: Single;
begin
  Assert(SizeOf(TBoxLayout) = 32, 'TBoxLayout must be 32 bytes');
  MeasureSubtree(RootId, AvailW, AvailH, RW, RH);
  LayoutSubtree(RootId, 0.0, 0.0, RW, RH);
end;

function TLuniLayoutStore.GetLayout(Id: TSlotId): TBoxLayout;
begin
  Result := FSlots[Id].Layout;
end;

function TLuniLayoutStore.GetStyle(Id: TSlotId): TCompactStyle;
begin
  Result := FSlots[Id].Style;
end;

function TLuniLayoutStore.ChildCount(Id: TSlotId): Integer;
begin
  Result := Length(FSlots[Id].Children);
end;

function TLuniLayoutStore.ChildAt(Id: TSlotId; Idx: Integer): TSlotId;
begin
  Result := FSlots[Id].Children[Idx];
end;

end.
