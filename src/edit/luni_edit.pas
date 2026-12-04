unit luni_edit;

{$mode objfpc}{$H+}

{ Port of crates/rune-edit (TextEdit + undo/redo history + UTF-8 caret motion) for Luni.
  Zero Lazarus LCL dependencies. }

interface

uses
  SysUtils, Math;

const
  EDIT_HISTORY_STEPS = 128;

type
  TEditSnapshot = record
    Text: string;
    Anchor: Integer; { 0-based byte offset in Text }
    Focus: Integer;  { 0-based byte offset in Text }
  end;

  TLuniTextEdit = class;

  PLuniTextEdit = ^TLuniTextEdit;

  TLuniTextEdit = class
  private
    FText: string;
    FAnchor: Integer;
    FFocus: Integer;
    FMasked: Boolean;
    FMaskChar: string;
    FPreedit: string;
    FExtraCarets: array of Integer;
    FUndo: array of TEditSnapshot;
    FRedo: array of TEditSnapshot;
    procedure PushUndoSnapshot(const Snap: TEditSnapshot);
    function PrevCharBoundary(BytePos: Integer): Integer;
    function NextCharBoundary(BytePos: Integer): Integer;
    function Snapshot: TEditSnapshot;
    procedure Restore(const Snap: TEditSnapshot);
  public
    constructor Create(const InitialText: string = '');
    procedure SetText(const S: string);
    procedure Select(AnchorPos, FocusPos: Integer);
    procedure InsertText(const S: string);
    procedure Backspace;
    procedure DeleteForward;
    procedure MoveLeft(ExtendSel: Boolean = False);
    procedure MoveRight(ExtendSel: Boolean = False);
    procedure MoveHome(ExtendSel: Boolean = False);
    procedure MoveEnd(ExtendSel: Boolean = False);
    procedure MoveWordLeft(ExtendSel: Boolean = False);
    procedure MoveWordRight(ExtendSel: Boolean = False);
    procedure MoveUp(ExtendSel: Boolean = False);
    procedure MoveDown(ExtendSel: Boolean = False);
    procedure BackspaceWord;
    procedure DeleteWord;
    procedure InsertNewline;
    function Undo: Boolean;
    function Redo: Boolean;
    function HasSelection: Boolean;
    procedure SelectionRange(out StartPos, EndPos: Integer);
    function SelectedText: string;
    procedure SelectAll;
    function DisplayText: string;
    procedure SetPreedit(const S: string);
    procedure AddCaret(BytePos: Integer);
    procedure ClearExtraCarets;
    function ExtraCaretCount: Integer;
    function ExtraCaretAt(Idx: Integer): Integer;
    property Text: string read FText;
    property Anchor: Integer read FAnchor;
    property Focus: Integer read FFocus;
    property Masked: Boolean read FMasked write FMasked;
    property MaskChar: string read FMaskChar write FMaskChar;
    property Preedit: string read FPreedit;
  end;

implementation

constructor TLuniTextEdit.Create(const InitialText: string);
begin
  inherited Create;
  FText := InitialText;
  FAnchor := Length(FText);
  FFocus := Length(FText);
  FMasked := False;
  FMaskChar := '*';
  FPreedit := '';
  SetLength(FExtraCarets, 0);
  SetLength(FUndo, 0);
  SetLength(FRedo, 0);
end;

function TLuniTextEdit.Snapshot: TEditSnapshot;
begin
  Result.Text := FText;
  Result.Anchor := FAnchor;
  Result.Focus := FFocus;
end;

procedure TLuniTextEdit.Restore(const Snap: TEditSnapshot);
begin
  FText := Snap.Text;
  FAnchor := Min(Snap.Anchor, Length(FText));
  FFocus := Min(Snap.Focus, Length(FText));
end;

procedure TLuniTextEdit.PushUndoSnapshot(const Snap: TEditSnapshot);
var
  I, N: Integer;
begin
  N := Length(FUndo);
  if N >= EDIT_HISTORY_STEPS then
  begin
    for I := 0 to N - 2 do
      FUndo[I] := FUndo[I + 1];
    FUndo[N - 1] := Snap;
  end
  else
  begin
    SetLength(FUndo, N + 1);
    FUndo[N] := Snap;
  end;
  SetLength(FRedo, 0);
end;

function TLuniTextEdit.PrevCharBoundary(BytePos: Integer): Integer;
begin
  if BytePos <= 0 then Exit(0);
  Result := Min(BytePos, Length(FText)) - 1;
  while (Result > 0) and ((Ord(FText[Result + 1]) and $C0) = $80) do
    Dec(Result);
end;

function TLuniTextEdit.NextCharBoundary(BytePos: Integer): Integer;
var
  Len: Integer;
begin
  Len := Length(FText);
  if BytePos >= Len then Exit(Len);
  Result := BytePos + 1;
  while (Result < Len) and ((Ord(FText[Result + 1]) and $C0) = $80) do
    Inc(Result);
end;

procedure TLuniTextEdit.SetText(const S: string);
begin
  FText := S;
  FAnchor := Length(FText);
  FFocus := Length(FText);
  SetLength(FUndo, 0);
  SetLength(FRedo, 0);
end;

procedure TLuniTextEdit.Select(AnchorPos, FocusPos: Integer);
var
  Len: Integer;
begin
  Len := Length(FText);
  FAnchor := Max(0, Min(Len, AnchorPos));
  FFocus := Max(0, Min(Len, FocusPos));
end;

function TLuniTextEdit.HasSelection: Boolean;
begin
  Result := FAnchor <> FFocus;
end;

procedure TLuniTextEdit.SelectionRange(out StartPos, EndPos: Integer);
begin
  if FAnchor <= FFocus then
  begin
    StartPos := FAnchor;
    EndPos := FFocus;
  end
  else
  begin
    StartPos := FFocus;
    EndPos := FAnchor;
  end;
end;

function TLuniTextEdit.SelectedText: string;
var
  S0, S1: Integer;
begin
  SelectionRange(S0, S1);
  if S1 <= S0 then Exit('');
  Result := Copy(FText, S0 + 1, S1 - S0);
end;

procedure TLuniTextEdit.SelectAll;
begin
  FAnchor := 0;
  FFocus := Length(FText);
end;

procedure TLuniTextEdit.InsertText(const S: string);
var
  S0, S1: Integer;
  Prefix, Suffix: string;
begin
  if (S = '') and (not HasSelection) then Exit;
  PushUndoSnapshot(Snapshot);
  SelectionRange(S0, S1);
  Prefix := Copy(FText, 1, S0);
  Suffix := Copy(FText, S1 + 1, MaxInt);
  FText := Prefix + S + Suffix;
  FAnchor := S0 + Length(S);
  FFocus := FAnchor;
end;

procedure TLuniTextEdit.Backspace;
var
  S0, S1, CutStart: Integer;
begin
  if HasSelection then
  begin
    InsertText('');
    Exit;
  end;
  if FFocus <= 0 then Exit;
  PushUndoSnapshot(Snapshot);
  CutStart := PrevCharBoundary(FFocus);
  S0 := CutStart;
  S1 := FFocus;
  FText := Copy(FText, 1, S0) + Copy(FText, S1 + 1, MaxInt);
  FAnchor := S0;
  FFocus := S0;
end;

procedure TLuniTextEdit.DeleteForward;
var
  S0, S1, CutEnd: Integer;
begin
  if HasSelection then
  begin
    InsertText('');
    Exit;
  end;
  if FFocus >= Length(FText) then Exit;
  PushUndoSnapshot(Snapshot);
  CutEnd := NextCharBoundary(FFocus);
  S0 := FFocus;
  S1 := CutEnd;
  FText := Copy(FText, 1, S0) + Copy(FText, S1 + 1, MaxInt);
  FAnchor := S0;
  FFocus := S0;
end;

procedure TLuniTextEdit.MoveLeft(ExtendSel: Boolean);
var
  S0, S1: Integer;
begin
  if (not ExtendSel) and HasSelection then
  begin
    SelectionRange(S0, S1);
    FAnchor := S0;
    FFocus := S0;
    Exit;
  end;
  FFocus := PrevCharBoundary(FFocus);
  if not ExtendSel then
    FAnchor := FFocus;
end;

procedure TLuniTextEdit.MoveRight(ExtendSel: Boolean);
var
  S0, S1: Integer;
begin
  if (not ExtendSel) and HasSelection then
  begin
    SelectionRange(S0, S1);
    FAnchor := S1;
    FFocus := S1;
    Exit;
  end;
  FFocus := NextCharBoundary(FFocus);
  if not ExtendSel then
    FAnchor := FFocus;
end;

procedure TLuniTextEdit.MoveHome(ExtendSel: Boolean);
begin
  FFocus := 0;
  if not ExtendSel then
    FAnchor := 0;
end;

procedure TLuniTextEdit.MoveEnd(ExtendSel: Boolean);
begin
  FFocus := Length(FText);
  if not ExtendSel then
    FAnchor := FFocus;
end;

function IsWordByte(Ch: Char): Boolean; inline;
begin
  Result := (Ch in ['0'..'9', 'A'..'Z', 'a'..'z', '_']) or (Ord(Ch) >= 128);
end;

procedure TLuniTextEdit.MoveWordLeft(ExtendSel: Boolean);
var
  Pos: Integer;
begin
  Pos := FFocus;
  while (Pos > 0) and (not IsWordByte(FText[Pos])) do
    Pos := PrevCharBoundary(Pos);
  while (Pos > 0) and IsWordByte(FText[Pos]) do
    Pos := PrevCharBoundary(Pos);
  FFocus := Pos;
  if not ExtendSel then FAnchor := FFocus;
end;

procedure TLuniTextEdit.MoveWordRight(ExtendSel: Boolean);
var
  Pos, N: Integer;
begin
  Pos := FFocus;
  N := Length(FText);
  while (Pos < N) and (not IsWordByte(FText[Pos + 1])) do
    Pos := NextCharBoundary(Pos);
  while (Pos < N) and IsWordByte(FText[Pos + 1]) do
    Pos := NextCharBoundary(Pos);
  FFocus := Pos;
  if not ExtendSel then FAnchor := FFocus;
end;

procedure TLuniTextEdit.MoveUp(ExtendSel: Boolean);
var
  LineStart, PrevStart, Col, PrevLen: Integer;
begin
  LineStart := FFocus;
  while (LineStart > 0) and (FText[LineStart] <> #10) do Dec(LineStart);
  if LineStart = 0 then
  begin
    FFocus := 0;
    if not ExtendSel then FAnchor := 0;
    Exit;
  end;
  Col := FFocus - LineStart;
  PrevStart := LineStart - 1;
  while (PrevStart > 0) and (FText[PrevStart] <> #10) do Dec(PrevStart);
  PrevLen := (LineStart - 1) - PrevStart;
  if Col > PrevLen then Col := PrevLen;
  FFocus := PrevStart + Col;
  if not ExtendSel then FAnchor := FFocus;
end;

procedure TLuniTextEdit.MoveDown(ExtendSel: Boolean);
var
  LineStart, LineEnd, NextStart, NextEnd, Col, NextLen: Integer;
begin
  LineStart := FFocus;
  while (LineStart > 0) and (FText[LineStart] <> #10) do Dec(LineStart);
  Col := FFocus - LineStart;
  LineEnd := FFocus;
  while (LineEnd < Length(FText)) and (FText[LineEnd + 1] <> #10) do Inc(LineEnd);
  if LineEnd >= Length(FText) then
  begin
    FFocus := Length(FText);
    if not ExtendSel then FAnchor := FFocus;
    Exit;
  end;
  NextStart := LineEnd + 1;
  NextEnd := NextStart;
  while (NextEnd < Length(FText)) and (FText[NextEnd + 1] <> #10) do Inc(NextEnd);
  NextLen := NextEnd - NextStart;
  if Col > NextLen then Col := NextLen;
  FFocus := NextStart + Col;
  if not ExtendSel then FAnchor := FFocus;
end;

procedure TLuniTextEdit.BackspaceWord;
begin
  if HasSelection then
  begin
    Backspace;
    Exit;
  end;
  FAnchor := FFocus;
  MoveWordLeft(True);
  Backspace;
end;

procedure TLuniTextEdit.DeleteWord;
begin
  if HasSelection then
  begin
    DeleteForward;
    Exit;
  end;
  FAnchor := FFocus;
  MoveWordRight(True);
  DeleteForward;
end;

procedure TLuniTextEdit.InsertNewline;
begin
  InsertText(#10);
end;

function TLuniTextEdit.Undo: Boolean;
var
  N, RLen: Integer;
begin
  N := Length(FUndo);
  if N = 0 then Exit(False);
  RLen := Length(FRedo);
  SetLength(FRedo, RLen + 1);
  FRedo[RLen] := Snapshot;
  Restore(FUndo[N - 1]);
  SetLength(FUndo, N - 1);
  Result := True;
end;

function TLuniTextEdit.Redo: Boolean;
var
  N, ULen: Integer;
begin
  N := Length(FRedo);
  if N = 0 then Exit(False);
  ULen := Length(FUndo);
  SetLength(FUndo, ULen + 1);
  FUndo[ULen] := Snapshot;
  Restore(FRedo[N - 1]);
  SetLength(FRedo, N - 1);
  Result := True;
end;

function TLuniTextEdit.DisplayText: string;
var
  I, CpCount: Integer;
  MaskUnit: string;
  S: string;
begin
  if FPreedit <> '' then
    S := Copy(FText, 1, FFocus) + FPreedit + Copy(FText, FFocus + 1, Length(FText))
  else
    S := FText;
  if not FMasked then Exit(S);
  if FMaskChar = '' then MaskUnit := '*' else MaskUnit := FMaskChar;
  CpCount := 0;
  for I := 1 to Length(S) do
    if (Ord(S[I]) and $C0) <> $80 then
      Inc(CpCount);
  Result := '';
  for I := 1 to CpCount do
    Result := Result + MaskUnit;
end;

procedure TLuniTextEdit.SetPreedit(const S: string);
begin
  FPreedit := S;
end;

procedure TLuniTextEdit.AddCaret(BytePos: Integer);
var
  Clamped, N: Integer;
begin
  Clamped := EnsureRange(BytePos, 0, Length(FText));
  N := Length(FExtraCarets);
  SetLength(FExtraCarets, N + 1);
  FExtraCarets[N] := Clamped;
end;

procedure TLuniTextEdit.ClearExtraCarets;
begin
  SetLength(FExtraCarets, 0);
end;

function TLuniTextEdit.ExtraCaretCount: Integer;
begin
  Result := Length(FExtraCarets);
end;

function TLuniTextEdit.ExtraCaretAt(Idx: Integer): Integer;
begin
  if (Idx >= 0) and (Idx <= High(FExtraCarets)) then
    Result := FExtraCarets[Idx]
  else
    Result := 0;
end;

end.
