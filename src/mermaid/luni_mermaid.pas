unit luni_mermaid;

{$mode objfpc}{$H+}

{ Native Mermaid diagram parser, layered layout engine, and TShape vector
  renderer for Luni (ported from crates/rune-mermaid architecture).
  Supports flowchart / graph LR / graph TD and sequenceDiagram definitions,
  emitting TShape geometry ready for LuniCanvas(Shape). Zero LCL dependencies. }

interface

uses
  SysUtils, Classes, Math, luni_core_color, luni_core_tok, luni_core_shape;

type
  TMermaidKind = (mkFlowchartTD, mkFlowchartLR, mkSequence);

  TMermaidNode = record
    Id: string;
    Lbl: string;
    Layer: Integer;
    OrderInLayer: Integer;
    X, Y, W, H: Single;
  end;

  TMermaidEdge = record
    FromIdx: Integer;
    ToIdx: Integer;
    Lbl: string;
  end;

  TMermaidGraph = record
    Kind: TMermaidKind;
    Nodes: array of TMermaidNode;
    Edges: array of TMermaidEdge;
    Width: Single;
    Height: Single;
  end;

function ParseMermaid(const Source: string): TMermaidGraph;
procedure LayoutMermaid(var G: TMermaidGraph);
function MermaidToShape(const G: TMermaidGraph; Dark: Boolean): TShape;
function RenderMermaidToShape(const Source: string; Dark: Boolean): TShape;

implementation

function EnsureNode(var G: TMermaidGraph; const RawToken: string): Integer;
var
  CleanId, Lbl: string;
  P1, P2, I, N: Integer;
begin
  CleanId := Trim(RawToken);
  Lbl := CleanId;
  P1 := Pos('[', CleanId);
  if P1 > 0 then
  begin
    P2 := Pos(']', CleanId);
    if P2 > P1 then Lbl := Copy(CleanId, P1 + 1, P2 - P1 - 1);
    CleanId := Trim(Copy(CleanId, 1, P1 - 1));
  end
  else
  begin
    P1 := Pos('(', CleanId);
    if P1 > 0 then
    begin
      P2 := Pos(')', CleanId);
      if P2 > P1 then Lbl := Copy(CleanId, P1 + 1, P2 - P1 - 1);
      CleanId := Trim(Copy(CleanId, 1, P1 - 1));
    end;
  end;

  if CleanId = '' then CleanId := Lbl;
  for I := 0 to High(G.Nodes) do
    if G.Nodes[I].Id = CleanId then
    begin
      if (Lbl <> CleanId) and (G.Nodes[I].Lbl = CleanId) then
        G.Nodes[I].Lbl := Lbl;
      Exit(I);
    end;

  N := Length(G.Nodes);
  SetLength(G.Nodes, N + 1);
  G.Nodes[N] := Default(TMermaidNode);
  G.Nodes[N].Id := CleanId;
  G.Nodes[N].Lbl := Lbl;
  Result := N;
end;

procedure AddEdge(var G: TMermaidGraph; A, B: Integer; const Lbl: string);
var
  N: Integer;
begin
  if (A < 0) or (B < 0) then Exit;
  N := Length(G.Edges);
  SetLength(G.Edges, N + 1);
  G.Edges[N].FromIdx := A;
  G.Edges[N].ToIdx := B;
  G.Edges[N].Lbl := Lbl;
end;

function ParseMermaid(const Source: string): TMermaidGraph;
var
  SL: TStringList;
  I, ArrowPos, ColonPos, PipePos, PipeEnd, A, B: Integer;
  Line, LowLine, Lhs, Rhs, EdgeLbl: string;
begin
  Result := Default(TMermaidGraph);
  Result.Kind := mkFlowchartLR;

  SL := TStringList.Create;
  try
    SL.Text := Source;
    for I := 0 to SL.Count - 1 do
    begin
      Line := Trim(SL[I]);
      if (Line = '') or (Pos('%%', Line) = 1) then Continue;
      LowLine := LowerCase(Line);

      if (Pos('graph td', LowLine) = 1) or (Pos('flowchart td', LowLine) = 1) or
         (Pos('graph tb', LowLine) = 1) or (Pos('flowchart tb', LowLine) = 1) then
      begin
        Result.Kind := mkFlowchartTD;
        Continue;
      end;
      if (Pos('graph lr', LowLine) = 1) or (Pos('flowchart lr', LowLine) = 1) then
      begin
        Result.Kind := mkFlowchartLR;
        Continue;
      end;
      if Pos('sequencediagram', LowLine) = 1 then
      begin
        Result.Kind := mkSequence;
        Continue;
      end;

      if Result.Kind = mkSequence then
      begin
        if Pos('participant ', LowLine) = 1 then
        begin
          EnsureNode(Result, Trim(Copy(Line, 13, Length(Line))));
          Continue;
        end;
        ArrowPos := Pos('->>', Line);
        if ArrowPos = 0 then ArrowPos := Pos('->', Line);
        if ArrowPos > 0 then
        begin
          Lhs := Trim(Copy(Line, 1, ArrowPos - 1));
          if Pos('->>', Line) = ArrowPos then Rhs := Trim(Copy(Line, ArrowPos + 3, Length(Line)))
          else Rhs := Trim(Copy(Line, ArrowPos + 2, Length(Line)));
          EdgeLbl := '';
          ColonPos := Pos(':', Rhs);
          if ColonPos > 0 then
          begin
            EdgeLbl := Trim(Copy(Rhs, ColonPos + 1, Length(Rhs)));
            Rhs := Trim(Copy(Rhs, 1, ColonPos - 1));
          end;
          A := EnsureNode(Result, Lhs);
          B := EnsureNode(Result, Rhs);
          AddEdge(Result, A, B, EdgeLbl);
        end;
        Continue;
      end;

      { Flowchart edges: A --> B or A -->|lbl| B or A -> B }
      ArrowPos := Pos('-->', Line);
      if ArrowPos = 0 then ArrowPos := Pos('->', Line);
      if ArrowPos > 0 then
      begin
        Lhs := Trim(Copy(Line, 1, ArrowPos - 1));
        if Pos('-->', Line) = ArrowPos then Rhs := Trim(Copy(Line, ArrowPos + 3, Length(Line)))
        else Rhs := Trim(Copy(Line, ArrowPos + 2, Length(Line)));
        EdgeLbl := '';
        if (Rhs <> '') and (Rhs[1] = '|') then
        begin
          PipeEnd := Pos('|', Copy(Rhs, 2, Length(Rhs)));
          if PipeEnd > 0 then
          begin
            EdgeLbl := Trim(Copy(Rhs, 2, PipeEnd - 1));
            Rhs := Trim(Copy(Rhs, PipeEnd + 2, Length(Rhs)));
          end;
        end
        else
        begin
          PipePos := Pos('|', Lhs);
          if PipePos > 0 then ;
        end;
        A := EnsureNode(Result, Lhs);
        B := EnsureNode(Result, Rhs);
        AddEdge(Result, A, B, EdgeLbl);
      end
      else
        EnsureNode(Result, Line);
    end;
  finally
    SL.Free;
  end;

  LayoutMermaid(Result);
end;

procedure LayoutMermaid(var G: TMermaidGraph);
const
  NODE_W = 112.0;
  NODE_H = 38.0;
  GAP_X = 48.0;
  GAP_Y = 34.0;
  PAD = 20.0;
var
  N, I, J, MaxLayer: Integer;
  LayerCounts: array of Integer;
  Changed: Boolean;
begin
  N := Length(G.Nodes);
  if N = 0 then
  begin
    G.Width := 160.0;
    G.Height := 80.0;
    Exit;
  end;

  if G.Kind = mkSequence then
  begin
    for I := 0 to N - 1 do
    begin
      G.Nodes[I].Layer := I;
      G.Nodes[I].OrderInLayer := 0;
      G.Nodes[I].W := NODE_W;
      G.Nodes[I].H := NODE_H;
      G.Nodes[I].X := PAD + I * (NODE_W + GAP_X);
      G.Nodes[I].Y := PAD;
    end;
    G.Width := PAD * 2.0 + N * NODE_W + Max(0, N - 1) * GAP_X;
    G.Height := PAD * 2.0 + NODE_H + Max(1, Length(G.Edges)) * 36.0 + 24.0;
    Exit;
  end;

  { Longest-path layer assignment capped at N iterations for cycles }
  for I := 0 to N - 1 do G.Nodes[I].Layer := 0;
  for J := 0 to N - 1 do
  begin
    Changed := False;
    for I := 0 to High(G.Edges) do
    begin
      if G.Nodes[G.Edges[I].ToIdx].Layer <= G.Nodes[G.Edges[I].FromIdx].Layer then
      begin
        G.Nodes[G.Edges[I].ToIdx].Layer := G.Nodes[G.Edges[I].FromIdx].Layer + 1;
        Changed := True;
      end;
    end;
    if not Changed then Break;
  end;

  MaxLayer := 0;
  for I := 0 to N - 1 do
    if G.Nodes[I].Layer > MaxLayer then MaxLayer := G.Nodes[I].Layer;

  SetLength(LayerCounts, MaxLayer + 1);
  for I := 0 to MaxLayer do LayerCounts[I] := 0;
  for I := 0 to N - 1 do
  begin
    G.Nodes[I].OrderInLayer := LayerCounts[G.Nodes[I].Layer];
    Inc(LayerCounts[G.Nodes[I].Layer]);
  end;

  G.Width := PAD * 2.0;
  G.Height := PAD * 2.0;
  for I := 0 to N - 1 do
  begin
    G.Nodes[I].W := NODE_W;
    G.Nodes[I].H := NODE_H;
    if G.Kind = mkFlowchartLR then
    begin
      G.Nodes[I].X := PAD + G.Nodes[I].Layer * (NODE_W + GAP_X);
      G.Nodes[I].Y := PAD + G.Nodes[I].OrderInLayer * (NODE_H + GAP_Y);
    end
    else
    begin
      G.Nodes[I].X := PAD + G.Nodes[I].OrderInLayer * (NODE_W + GAP_X);
      G.Nodes[I].Y := PAD + G.Nodes[I].Layer * (NODE_H + GAP_Y);
    end;
    G.Width := Max(G.Width, G.Nodes[I].X + NODE_W + PAD);
    G.Height := Max(G.Height, G.Nodes[I].Y + NODE_H + PAD);
  end;
end;

function ToShapeCol(const C: TColorLuni): TShapeColor; inline;
begin
  Result := ShapeCol(C.R, C.G, C.B, C.A);
end;

function MermaidToShape(const G: TMermaidGraph; Dark: Boolean): TShape;
var
  T: TLuniTokTheme;
  Acc, EdgeCol, CardCol: TShapeColor;
  I: Integer;
  X0, Y0, X1, Y1, MsgY: Single;
  A, B: TMermaidNode;
  Tri: array[0..2] of TPoint2f;
  DirX, DirY, Len: Single;
begin
  T := TokTheme(Dark);
  Acc := ToShapeCol(TokAccent(0, Dark));
  EdgeCol := ToShapeCol(ColorMix(T.TextSecondary, TokAccent(0, Dark), 0.35));
  CardCol := ToShapeCol(T.Card);

  Result := ShapeNew;
  ShapeSetViewBox(Result, Max(160.0, G.Width), Max(80.0, G.Height));

  if G.Kind = mkSequence then
  begin
    { Lifelines }
    for I := 0 to High(G.Nodes) do
    begin
      A := G.Nodes[I];
      ShapeAddLine(Result, A.X + A.W * 0.5, A.Y + A.H, A.X + A.W * 0.5,
        Result.ViewBoxH - 16.0, 1.5, lcButt, EdgeCol);
    end;
    for I := 0 to High(G.Edges) do
    begin
      A := G.Nodes[G.Edges[I].FromIdx];
      B := G.Nodes[G.Edges[I].ToIdx];
      MsgY := A.Y + A.H + 26.0 + I * 36.0;
      X0 := A.X + A.W * 0.5;
      X1 := B.X + B.W * 0.5;
      ShapeAddLine(Result, X0, MsgY, X1, MsgY, 2.0, lcRound, Acc);
    end;
  end
  else
  begin
    for I := 0 to High(G.Edges) do
    begin
      A := G.Nodes[G.Edges[I].FromIdx];
      B := G.Nodes[G.Edges[I].ToIdx];
      if G.Kind = mkFlowchartLR then
      begin
        X0 := A.X + A.W; Y0 := A.Y + A.H * 0.5;
        X1 := B.X; Y1 := B.Y + B.H * 0.5;
      end
      else
      begin
        X0 := A.X + A.W * 0.5; Y0 := A.Y + A.H;
        X1 := B.X + B.W * 0.5; Y1 := B.Y;
      end;
      ShapeAddLine(Result, X0, Y0, X1, Y1, 2.0, lcRound, EdgeCol);
      DirX := X1 - X0; DirY := Y1 - Y0;
      Len := Sqrt(DirX * DirX + DirY * DirY);
      if Len > 4.0 then
      begin
        DirX := DirX / Len; DirY := DirY / Len;
        Tri[0] := Pt2(X1, Y1);
        Tri[1] := Pt2(X1 - DirX * 8.0 + DirY * 4.0, Y1 - DirY * 8.0 - DirX * 4.0);
        Tri[2] := Pt2(X1 - DirX * 8.0 - DirY * 4.0, Y1 - DirY * 8.0 + DirX * 4.0);
        ShapeAddFill(Result, Tri, Acc);
      end;
    end;
  end;

  for I := 0 to High(G.Nodes) do
  begin
    A := G.Nodes[I];
    ShapeAddRect(Result, A.X, A.Y, A.W, A.H, 8.0, CardCol);
  end;
end;

function RenderMermaidToShape(const Source: string; Dark: Boolean): TShape;
var
  G: TMermaidGraph;
begin
  G := ParseMermaid(Source);
  Result := MermaidToShape(G, Dark);
end;

end.
