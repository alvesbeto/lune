unit luni_image_shelf;

{$mode objfpc}{$H+}

{ Port of crates/rune-image/src/shelf.rs for Luni.
  Vertical-band shelf allocator with sorted coalesced free spans, empty band coalescing,
  and bottom row reclamation. }

interface

uses
  SysUtils, Math;

type
  TShelfSpan = record
    X0, X1: LongWord;
  end;

  TShelfBand = record
    Y: LongWord;
    H: LongWord;
    FreeSpans: array of TShelfSpan;
    Live: LongWord;
  end;

  TShelves = class
  private
    FPageSize: LongWord;
    FBands: array of TShelfBand;
    FUsedRows: LongWord;
    function FindActiveBand(W, H, MaxH: LongWord; out BandIdx, SpanIdx: Integer): Boolean;
    procedure TakeFromBand(BandIdx, SpanIdx: Integer; W: LongWord; out X, Y: LongWord);
    procedure RemoveBand(Idx: Integer);
    procedure InsertBand(Idx: Integer; const B: TShelfBand);
    procedure RemoveSpan(BandIdx, SpanIdx: Integer);
    procedure InsertSpan(BandIdx, SpanIdx: Integer; const Sp: TShelfSpan);
  public
    constructor Create(APageSize: LongWord = 2048);
    procedure Reset;
    function IsEmpty: Boolean;
    function HasFreeSpace: Boolean;
    function AllocShelf(W, H: LongWord; out X, Y: LongWord): Boolean;
    procedure FreeShelf(X, Y, W: LongWord);
    property UsedRows: LongWord read FUsedRows;
    property PageSize: LongWord read FPageSize;
  end;

implementation

constructor TShelves.Create(APageSize: LongWord);
begin
  inherited Create;
  FPageSize := APageSize;
  FUsedRows := 0;
end;

procedure TShelves.Reset;
begin
  SetLength(FBands, 0);
  FUsedRows := 0;
end;

function TShelves.IsEmpty: Boolean;
begin
  Result := FUsedRows = 0;
end;

function TShelves.HasFreeSpace: Boolean;
var
  I: Integer;
begin
  if FUsedRows < FPageSize then Exit(True);
  for I := 0 to High(FBands) do
    if (FBands[I].Live = 0) or (Length(FBands[I].FreeSpans) > 0) then
      Exit(True);
  Result := False;
end;

procedure TShelves.RemoveBand(Idx: Integer);
var
  I: Integer;
begin
  for I := Idx to High(FBands) - 1 do
    FBands[I] := FBands[I + 1];
  SetLength(FBands, Length(FBands) - 1);
end;

procedure TShelves.InsertBand(Idx: Integer; const B: TShelfBand);
var
  I: Integer;
begin
  SetLength(FBands, Length(FBands) + 1);
  for I := High(FBands) downto Idx + 1 do
    FBands[I] := FBands[I - 1];
  FBands[Idx] := B;
end;

procedure TShelves.RemoveSpan(BandIdx, SpanIdx: Integer);
var
  I, N: Integer;
begin
  N := Length(FBands[BandIdx].FreeSpans);
  for I := SpanIdx to N - 2 do
    FBands[BandIdx].FreeSpans[I] := FBands[BandIdx].FreeSpans[I + 1];
  SetLength(FBands[BandIdx].FreeSpans, N - 1);
end;

procedure TShelves.InsertSpan(BandIdx, SpanIdx: Integer; const Sp: TShelfSpan);
var
  I, N: Integer;
begin
  N := Length(FBands[BandIdx].FreeSpans);
  SetLength(FBands[BandIdx].FreeSpans, N + 1);
  for I := N downto SpanIdx + 1 do
    FBands[BandIdx].FreeSpans[I] := FBands[BandIdx].FreeSpans[I - 1];
  FBands[BandIdx].FreeSpans[SpanIdx] := Sp;
end;

function TShelves.FindActiveBand(W, H, MaxH: LongWord; out BandIdx, SpanIdx: Integer): Boolean;
var
  I, J: Integer;
  BestWaste, Waste: LongWord;
begin
  Result := False;
  BestWaste := High(LongWord);
  for I := 0 to High(FBands) do
  begin
    if (FBands[I].Live > 0) and (FBands[I].H >= H) and (FBands[I].H <= MaxH) then
    begin
      for J := 0 to High(FBands[I].FreeSpans) do
      begin
        if (FBands[I].FreeSpans[J].X1 - FBands[I].FreeSpans[J].X0) >= W then
        begin
          Waste := FBands[I].H - H;
          if (not Result) or (Waste < BestWaste) then
          begin
            Result := True;
            BestWaste := Waste;
            BandIdx := I;
            SpanIdx := J;
          end;
          Break;
        end;
      end;
    end;
  end;
end;

procedure TShelves.TakeFromBand(BandIdx, SpanIdx: Integer; W: LongWord; out X, Y: LongWord);
var
  Sp: TShelfSpan;
begin
  Sp := FBands[BandIdx].FreeSpans[SpanIdx];
  X := Sp.X0;
  Y := FBands[BandIdx].Y;
  if Sp.X0 + W < Sp.X1 then
    FBands[BandIdx].FreeSpans[SpanIdx].X0 := Sp.X0 + W
  else
    RemoveSpan(BandIdx, SpanIdx);
  Inc(FBands[BandIdx].Live);
end;

function TShelves.AllocShelf(W, H: LongWord; out X, Y: LongWord): Boolean;
var
  MaxTight, Rem, BestH: LongWord;
  BI, SI, I, BestEmpty: Integer;
  NewBand, SplitBand: TShelfBand;
begin
  X := 0; Y := 0;
  if (W = 0) or (H = 0) or (W > FPageSize) or (H > FPageSize) then
    Exit(False);

  { 1. Best-height active band within tight height envelope }
  MaxTight := Max(W * 0 + H * 2, H + 32);
  if FindActiveBand(W, H, MaxTight, BI, SI) then
  begin
    TakeFromBand(BI, SI, W, X, Y);
    Exit(True);
  end;

  { 2. Smallest coalesced empty band tall enough }
  BestEmpty := -1;
  BestH := High(LongWord);
  for I := 0 to High(FBands) do
    if (FBands[I].Live = 0) and (FBands[I].H >= H) and (FBands[I].H < BestH) then
    begin
      BestEmpty := I;
      BestH := FBands[I].H;
    end;
  if BestEmpty >= 0 then
  begin
    Y := FBands[BestEmpty].Y;
    Rem := FBands[BestEmpty].H - H;
    FBands[BestEmpty].H := H;
    FBands[BestEmpty].Live := 1;
    if W < FPageSize then
    begin
      SetLength(FBands[BestEmpty].FreeSpans, 1);
      FBands[BestEmpty].FreeSpans[0].X0 := W;
      FBands[BestEmpty].FreeSpans[0].X1 := FPageSize;
    end
    else
      SetLength(FBands[BestEmpty].FreeSpans, 0);

    if Rem > 0 then
    begin
      SplitBand := Default(TShelfBand);
      SplitBand.Y := Y + H;
      SplitBand.H := Rem;
      SplitBand.Live := 0;
      SetLength(SplitBand.FreeSpans, 1);
      SplitBand.FreeSpans[0].X0 := 0;
      SplitBand.FreeSpans[0].X1 := FPageSize;
      InsertBand(BestEmpty + 1, SplitBand);
    end;
    X := 0;
    Exit(True);
  end;

  { 3. Append new band below FUsedRows }
  if FUsedRows + H <= FPageSize then
  begin
    Y := FUsedRows;
    NewBand := Default(TShelfBand);
    NewBand.Y := Y;
    NewBand.H := H;
    NewBand.Live := 1;
    if W < FPageSize then
    begin
      SetLength(NewBand.FreeSpans, 1);
      NewBand.FreeSpans[0].X0 := W;
      NewBand.FreeSpans[0].X1 := FPageSize;
    end;
    SetLength(FBands, Length(FBands) + 1);
    FBands[High(FBands)] := NewBand;
    FUsedRows := Y + H;
    X := 0;
    Exit(True);
  end;

  { 4. Fallback: any active band tall enough }
  if FindActiveBand(W, H, FPageSize, BI, SI) then
  begin
    TakeFromBand(BI, SI, W, X, Y);
    Exit(True);
  end;

  Result := False;
end;

procedure TShelves.FreeShelf(X, Y, W: LongWord);
var
  Lo, Hi, Mid, Idx, Pos: Integer;
  XLo, XHi: LongWord;
  MergePrev, MergeNext: Boolean;
  Sp: TShelfSpan;
begin
  if Length(FBands) = 0 then Exit;
  Lo := 0; Hi := High(FBands); Idx := -1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if FBands[Mid].Y = Y then begin Idx := Mid; Break; end
    else if FBands[Mid].Y < Y then Lo := Mid + 1
    else Hi := Mid - 1;
  end;
  if Idx < 0 then Exit;

  if FBands[Idx].Live > 0 then
    Dec(FBands[Idx].Live);

  if FBands[Idx].Live = 0 then
  begin
    SetLength(FBands[Idx].FreeSpans, 1);
    FBands[Idx].FreeSpans[0].X0 := 0;
    FBands[Idx].FreeSpans[0].X1 := FPageSize;
    if (Idx + 1 < Length(FBands)) and (FBands[Idx + 1].Live = 0) then
    begin
      FBands[Idx].H := FBands[Idx].H + FBands[Idx + 1].H;
      RemoveBand(Idx + 1);
    end;
    if (Idx > 0) and (FBands[Idx - 1].Live = 0) then
    begin
      FBands[Idx - 1].H := FBands[Idx - 1].H + FBands[Idx].H;
      RemoveBand(Idx);
    end;
    while (Length(FBands) > 0) and (FBands[High(FBands)].Live = 0) do
      SetLength(FBands, Length(FBands) - 1);
    if Length(FBands) = 0 then
      FUsedRows := 0
    else
      FUsedRows := FBands[High(FBands)].Y + FBands[High(FBands)].H;
    Exit;
  end;

  XLo := X;
  XHi := X + W;
  Pos := 0;
  while (Pos < Length(FBands[Idx].FreeSpans)) and (FBands[Idx].FreeSpans[Pos].X0 < XLo) do
    Inc(Pos);

  MergePrev := (Pos > 0) and (FBands[Idx].FreeSpans[Pos - 1].X1 = XLo);
  MergeNext := (Pos < Length(FBands[Idx].FreeSpans)) and (FBands[Idx].FreeSpans[Pos].X0 = XHi);

  if MergePrev and MergeNext then
  begin
    FBands[Idx].FreeSpans[Pos - 1].X1 := FBands[Idx].FreeSpans[Pos].X1;
    RemoveSpan(Idx, Pos);
  end
  else if MergePrev then
    FBands[Idx].FreeSpans[Pos - 1].X1 := XHi
  else if MergeNext then
    FBands[Idx].FreeSpans[Pos].X0 := XLo
  else
  begin
    Sp.X0 := XLo;
    Sp.X1 := XHi;
    InsertSpan(Idx, Pos, Sp);
  end;
end;

end.
