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
    FlexWrap: Boolean;
    GridColumns: Integer;
    GridTemplateCols: array of Single; { >0 = px, <0 = Abs(v) fr }
  end;

  TSingleArray = array of Single;

  TMeasureCacheSlot = record
    Valid: Boolean;
    AvailW, AvailH: Single;
    OutW, OutH: Single;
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
    Cache: array[0..8] of TMeasureCacheSlot;
    CacheNext: Integer;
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

procedure SetGridTemplateCols(var St: TCompactStyle; const Tracks: array of Single);
function ResolveGridTrackWidths(const St: TCompactStyle; InnerAvailW: Single): TSingleArray;

implementation

procedure SetGridTemplateCols(var St: TCompactStyle; const Tracks: array of Single);
var
  I: Integer;
begin
  SetLength(St.GridTemplateCols, Length(Tracks));
  for I := 0 to High(Tracks) do
    St.GridTemplateCols[I] := Tracks[I];
  St.GridColumns := Length(Tracks);
end;

function ResolveGridTrackWidths(const St: TCompactStyle; InnerAvailW: Single): TSingleArray;
var
  Cols, I: Integer;
  FixedSum, FrSum, RemW, GapsW, EqualW: Single;
begin
  Cols := Length(St.GridTemplateCols);
  if Cols > 0 then
  begin
    SetLength(Result, Cols);
    GapsW := St.GapCol * Max(0, Cols - 1);
    FixedSum := 0.0;
    FrSum := 0.0;
    for I := 0 to Cols - 1 do
    begin
      if St.GridTemplateCols[I] >= 0.0 then
        FixedSum := FixedSum + St.GridTemplateCols[I]
      else
        FrSum := FrSum + Abs(St.GridTemplateCols[I]);
    end;
    if InnerAvailW > 0.0 then
      RemW := Max(0.0, InnerAvailW - GapsW - FixedSum)
    else
      RemW := 0.0;
    for I := 0 to Cols - 1 do
    begin
      if St.GridTemplateCols[I] >= 0.0 then
        Result[I] := St.GridTemplateCols[I]
      else if FrSum > 1e-6 then
        Result[I] := RemW * (Abs(St.GridTemplateCols[I]) / FrSum)
      else
        Result[I] := 0.0;
    end;
    Exit;
  end;

  Cols := Max(1, St.GridColumns);
  SetLength(Result, Cols);
  if InnerAvailW > 0.0 then
    EqualW := Max(0.0, (InnerAvailW - St.GapCol * Max(0, Cols - 1)) / Cols)
  else
    EqualW := 0.0;
  for I := 0 to Cols - 1 do
    Result[I] := EqualW;
end;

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
  I, RelCount, ColIdx, LineCount, NumCols, CacheIdx: Integer;
  Cid: TSlotId;
  CSt: TCompactStyle;
  CW, CH, MainSum, CrossMax, Gap, ColW, CurLineW, LineMaxH, TotalWrapH, MaxLineW: Single;
  TrackWs: TSingleArray;
begin
  St := FSlots[Id].Style;
  if St.Display = dmNone then
  begin
    W := 0.0;
    H := 0.0;
    Exit;
  end;

  { Check 9-slot measure cache }
  for CacheIdx := 0 to 8 do
    if FSlots[Id].Cache[CacheIdx].Valid and
       (Abs(FSlots[Id].Cache[CacheIdx].AvailW - AvailW) < 1e-4) and
       (Abs(FSlots[Id].Cache[CacheIdx].AvailH - AvailH) < 1e-4) then
    begin
      W := FSlots[Id].Cache[CacheIdx].OutW;
      H := FSlots[Id].Cache[CacheIdx].OutH;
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
  else if (St.GridColumns > 0) or (Length(St.GridTemplateCols) > 0) then
  begin
    TrackWs := ResolveGridTrackWidths(St, InnerAvailW);
    NumCols := Length(TrackWs);
    TotalWrapH := 0.0;
    LineMaxH := 0.0;
    ColIdx := 0;
    RelCount := 0;
    for I := 0 to High(FSlots[Id].Children) do
    begin
      Cid := FSlots[Id].Children[I];
      CSt := FSlots[Cid].Style;
      if (CSt.Display = dmNone) or (CSt.Position = pmAbsolute) then Continue;
      ColW := TrackWs[ColIdx];
      MeasureSubtree(Cid, ColW, InnerAvailH, CW, CH);
      LineMaxH := Max(LineMaxH, CH + CSt.Margin.Top + CSt.Margin.Bottom);
      Inc(ColIdx);
      Inc(RelCount);
      if ColIdx >= NumCols then
      begin
        if TotalWrapH > 0.0 then TotalWrapH := TotalWrapH + St.GapRow;
        TotalWrapH := TotalWrapH + LineMaxH;
        LineMaxH := 0.0;
        ColIdx := 0;
      end;
    end;
    if ColIdx > 0 then
    begin
      if TotalWrapH > 0.0 then TotalWrapH := TotalWrapH + St.GapRow;
      TotalWrapH := TotalWrapH + LineMaxH;
    end;
    if InnerAvailW > 0.0 then W := InnerAvailW + PadW
    else
    begin
      W := St.GapCol * Max(0, NumCols - 1) + PadW;
      for I := 0 to NumCols - 1 do W := W + TrackWs[I];
    end;
    H := TotalWrapH + PadH;
  end
  else if St.FlexWrap and (St.FlexDirection = fdRow) then
  begin
    CurLineW := 0.0;
    LineMaxH := 0.0;
    TotalWrapH := 0.0;
    MaxLineW := 0.0;
    LineCount := 0;
    for I := 0 to High(FSlots[Id].Children) do
    begin
      Cid := FSlots[Id].Children[I];
      CSt := FSlots[Cid].Style;
      if (CSt.Display = dmNone) or (CSt.Position = pmAbsolute) then Continue;
      MeasureSubtree(Cid, InnerAvailW, InnerAvailH, CW, CH);
      CW := CW + CSt.Margin.Left + CSt.Margin.Right;
      CH := CH + CSt.Margin.Top + CSt.Margin.Bottom;
      if (LineCount > 0) and (InnerAvailW > 0.0) and (CurLineW + St.GapCol + CW > InnerAvailW + 0.5) then
      begin
        if TotalWrapH > 0.0 then TotalWrapH := TotalWrapH + St.GapRow;
        TotalWrapH := TotalWrapH + LineMaxH;
        MaxLineW := Max(MaxLineW, CurLineW);
        CurLineW := CW;
        LineMaxH := CH;
        LineCount := 1;
      end
      else
      begin
        if LineCount > 0 then CurLineW := CurLineW + St.GapCol;
        CurLineW := CurLineW + CW;
        LineMaxH := Max(LineMaxH, CH);
        Inc(LineCount);
      end;
    end;
    if LineCount > 0 then
    begin
      if TotalWrapH > 0.0 then TotalWrapH := TotalWrapH + St.GapRow;
      TotalWrapH := TotalWrapH + LineMaxH;
      MaxLineW := Max(MaxLineW, CurLineW);
    end;
    W := MaxLineW + PadW;
    H := TotalWrapH + PadH;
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
  CacheIdx := FSlots[Id].CacheNext;
  FSlots[Id].Cache[CacheIdx].Valid := True;
  FSlots[Id].Cache[CacheIdx].AvailW := AvailW;
  FSlots[Id].Cache[CacheIdx].AvailH := AvailH;
  FSlots[Id].Cache[CacheIdx].OutW := W;
  FSlots[Id].Cache[CacheIdx].OutH := H;
  FSlots[Id].CacheNext := (CacheIdx + 1) mod 9;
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
  ColW, CursorX, CursorY, RowMaxH: Single;
  ColIdx, RowStartIdx, LineCount, J, NumCols: Integer;
  RowHs, TrackWs: TSingleArray;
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

  if (St.GridColumns > 0) or (Length(St.GridTemplateCols) > 0) then
  begin
    TrackWs := ResolveGridTrackWidths(St, InnerW);
    NumCols := Length(TrackWs);
    SetLength(RelIdx, N);
    SetLength(RowHs, N);
    RelCount := 0;
    ColIdx := 0;
    for I := 0 to N - 1 do
    begin
      Cid := FSlots[Id].Children[I];
      CSt := FSlots[Cid].Style;
      if CSt.Display = dmNone then begin LayoutSubtree(Cid, 0, 0, 0, 0); Continue; end;
      if CSt.Position = pmAbsolute then Continue;
      ColW := TrackWs[ColIdx];
      MeasureSubtree(Cid, ColW, InnerH, CW, CH);
      RelIdx[RelCount] := I;
      RowHs[RelCount] := CH;
      Inc(RelCount);
      ColIdx := (ColIdx + 1) mod NumCols;
    end;
    CursorY := PadT;
    I := 0;
    while I < RelCount do
    begin
      RowMaxH := 0.0;
      RowStartIdx := I;
      ColIdx := 0;
      while (ColIdx < NumCols) and (I < RelCount) do
      begin
        RowMaxH := Max(RowMaxH, RowHs[I]);
        Inc(ColIdx);
        Inc(I);
      end;
      CursorX := PadL;
      for ColIdx := 0 to (I - RowStartIdx) - 1 do
      begin
        Cid := FSlots[Id].Children[RelIdx[RowStartIdx + ColIdx]];
        CSt := FSlots[Cid].Style;
        ColW := TrackWs[ColIdx];
        ChildX := CursorX + CSt.Margin.Left;
        ChildY := CursorY + CSt.Margin.Top;
        ChildW := Max(0.0, ColW - CSt.Margin.Left - CSt.Margin.Right);
        ChildH := RowHs[RowStartIdx + ColIdx];
        LayoutSubtree(Cid, ChildX, ChildY, ChildW, ChildH);
        CursorX := CursorX + ColW + St.GapCol;
      end;
      CursorY := CursorY + RowMaxH + St.GapRow;
    end;
    { Still position absolute children below }
    RelCount := 0;
  end
  else if St.FlexWrap and (St.FlexDirection = fdRow) then
  begin
    SetLength(RelIdx, N);
    SetLength(BaseMain, N);
    SetLength(BaseCross, N);
    RelCount := 0;
    for I := 0 to N - 1 do
    begin
      Cid := FSlots[Id].Children[I];
      CSt := FSlots[Cid].Style;
      if CSt.Display = dmNone then begin LayoutSubtree(Cid, 0, 0, 0, 0); Continue; end;
      if CSt.Position = pmAbsolute then Continue;
      MeasureSubtree(Cid, InnerW, InnerH, CW, CH);
      RelIdx[RelCount] := I;
      BaseMain[RelCount] := CW;
      BaseCross[RelCount] := CH;
      Inc(RelCount);
    end;
    CursorY := PadT;
    I := 0;
    while I < RelCount do
    begin
      RowStartIdx := I;
      CursorX := 0.0;
      RowMaxH := 0.0;
      LineCount := 0;
      while I < RelCount do
      begin
        Cid := FSlots[Id].Children[RelIdx[I]];
        CSt := FSlots[Cid].Style;
        ChildW := BaseMain[I] + CSt.Margin.Left + CSt.Margin.Right;
        if (LineCount > 0) and (CursorX + St.GapCol + ChildW > InnerW + 0.5) then Break;
        if LineCount > 0 then CursorX := CursorX + St.GapCol;
        CursorX := CursorX + ChildW;
        RowMaxH := Max(RowMaxH, BaseCross[I] + CSt.Margin.Top + CSt.Margin.Bottom);
        Inc(LineCount);
        Inc(I);
      end;
      CursorX := PadL;
      for J := RowStartIdx to I - 1 do
      begin
        Cid := FSlots[Id].Children[RelIdx[J]];
        CSt := FSlots[Cid].Style;
        ChildX := CursorX + CSt.Margin.Left;
        ChildY := CursorY + CSt.Margin.Top;
        LayoutSubtree(Cid, ChildX, ChildY, BaseMain[J], BaseCross[J]);
        CursorX := CursorX + BaseMain[J] + CSt.Margin.Left + CSt.Margin.Right + St.GapCol;
      end;
      CursorY := CursorY + RowMaxH + St.GapRow;
    end;
    RelCount := 0;
  end;

  if not ((St.GridColumns > 0) or (Length(St.GridTemplateCols) > 0) or (St.FlexWrap and (St.FlexDirection = fdRow))) then
  begin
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
