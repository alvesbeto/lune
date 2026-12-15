unit luni_core_marks;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/marks.rs — launch marks, metrics, notes, test scopes. }

interface

uses
  SysUtils, Classes, Contnrs;

type
  TMarkStamp = record
    Name: string;
    AtSec: Double;
  end;

  TMarkStampArray = array of TMarkStamp;

  TMarkItem = class
  public
    Name: string;
    AtSec: Double;
  end;

  TMarksTestScope = class
  private
    FPrevActive: Boolean;
  public
    constructor Create;
    destructor Destroy; override;
  end;

procedure MarksResetForProbe;

procedure MarksMarkAt(const Name: string; AtSec: Double);
procedure MarksMark(const Name: string; AtSec: Double);
procedure MarksNote(const Key, Value: string);
procedure MarksAdd(const Name: string; Amount: QWord);

function MarksList: TMarkStampArray;
function MarksCounting: Boolean;
function MarksMetric(const Name: string; out Total: QWord): Boolean;

function MarksOnDisplayAt(AtSec: Double): Boolean;
function MarksPresented: Boolean;
procedure MarksLoopWaits;

function MarksProbeMarkAtCount: Integer;
function MarksProbeMarkAtKeepsEarlier: Integer;
function MarksProbeScopeStartsEmpty: Integer;
function MarksProbeOnDisplayFirstWins: Integer;
function MarksProbePresentedStopsCounting: Integer;
function MarksProbeLoopWaitsInputReady: Integer;
function MarksProbeSecondScopeEmpty: Integer;
function MarksProbeNoteFirstWins: Integer;
function MarksProbeAddMetricSums: QWord;

implementation

type
  TMarksBook = class
  public
    Marks: TObjectList;
    Metrics: TStringList;
    Notes: TStringList;
    TotalsDone: Boolean;
    Missed: Boolean;
    TextComplete: Boolean;
    InputReady: Boolean;
    OnDisplayRecorded: Boolean;
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
  end;

var
  GlobalBook: TMarksBook;
  ScopeBook: TMarksBook;
  ScopeActive: Boolean;
  ScopeNest: Integer;

constructor TMarksBook.Create;
begin
  inherited Create;
  Marks := TObjectList.Create(True);
  Metrics := TStringList.Create;
  Notes := TStringList.Create;
  TStringList(Metrics).NameValueSeparator := '=';
  TStringList(Notes).NameValueSeparator := '=';
  Clear;
end;

destructor TMarksBook.Destroy;
begin
  Marks.Free;
  Metrics.Free;
  Notes.Free;
  inherited Destroy;
end;

procedure TMarksBook.Clear;
begin
  Marks.Clear;
  Metrics.Clear;
  Notes.Clear;
  TotalsDone := False;
  Missed := False;
  TextComplete := False;
  InputReady := False;
  OnDisplayRecorded := False;
end;

function ActiveBook: TMarksBook;
begin
  if ScopeActive then Result := ScopeBook else Result := GlobalBook;
end;

procedure RecordMark(B: TMarksBook; const Name: string; AtSec: Double);
var
  I: Integer;
  E: TMarkItem;
begin
  for I := 0 to B.Marks.Count - 1 do
    if TMarkItem(B.Marks[I]).Name = Name then Exit;
  E := TMarkItem.Create;
  E.Name := Name;
  E.AtSec := AtSec;
  B.Marks.Add(E);
end;

procedure MarksResetForProbe;
begin
  GlobalBook.Clear;
  if ScopeActive then ScopeBook.Clear;
end;

procedure MarksMarkAt(const Name: string; AtSec: Double);
begin
  RecordMark(ActiveBook, Name, AtSec);
end;

procedure MarksMark(const Name: string; AtSec: Double);
begin
  MarksMarkAt(Name, AtSec);
end;

procedure MarksNote(const Key, Value: string);
var
  B: TMarksBook;
begin
  B := ActiveBook;
  if B.Notes.IndexOfName(Key) >= 0 then Exit;
  B.Notes.Add(Key + '=' + Value);
end;

procedure MarksAdd(const Name: string; Amount: QWord);
var
  B: TMarksBook;
  I: Integer;
  Cur: QWord;
begin
  if not MarksCounting then Exit;
  B := ActiveBook;
  I := B.Metrics.IndexOfName(Name);
  if I >= 0 then
  begin
    Cur := QWord(StrToInt64Def(B.Metrics.ValueFromIndex[I], 0));
    B.Metrics.ValueFromIndex[I] := IntToStr(Cur + Amount);
  end
  else
    B.Metrics.Add(Name + '=' + IntToStr(Amount));
end;

function MarksList: TMarkStampArray;
var
  B: TMarksBook;
  I: Integer;
begin
  B := ActiveBook;
  SetLength(Result, B.Marks.Count);
  for I := 0 to B.Marks.Count - 1 do
  begin
    Result[I].Name := TMarkItem(B.Marks[I]).Name;
    Result[I].AtSec := TMarkItem(B.Marks[I]).AtSec;
  end;
end;

function MarksCounting: Boolean;
begin
  Result := not ActiveBook.TotalsDone;
end;

function MarksMetric(const Name: string; out Total: QWord): Boolean;
var
  I: Integer;
begin
  I := ActiveBook.Metrics.IndexOfName(Name);
  Result := I >= 0;
  if Result then
    Total := QWord(StrToInt64Def(ActiveBook.Metrics.ValueFromIndex[I], 0));
end;

function MarksOnDisplayAt(AtSec: Double): Boolean;
var
  B: TMarksBook;
  First: Boolean;
begin
  B := ActiveBook;
  First := not B.OnDisplayRecorded;
  B.OnDisplayRecorded := True;
  Result := First;
  if First then
    MarksMarkAt('frame.first.on_display', AtSec);
end;

function MarksPresented: Boolean;
var
  B: TMarksBook;
  First, Complete: Boolean;
begin
  B := ActiveBook;
  First := not B.TotalsDone;
  B.TotalsDone := True;
  Complete := (not B.Missed) and (not B.TextComplete);
  B.Missed := False;
  if Complete then
    B.TextComplete := True;
  Result := First;
  if First then
    MarksMarkAt('frame.first.presented', 0.0);
  if Complete then
    MarksMarkAt('text.complete', 0.0);
end;

procedure MarksLoopWaits;
var
  B: TMarksBook;
  RecordReady: Boolean;
begin
  B := ActiveBook;
  if ScopeActive then
  begin
    RecordReady := B.TotalsDone and (not B.InputReady);
    B.InputReady := True;
    if RecordReady then
      MarksMarkAt('input.ready', 0.0);
    Exit;
  end;
  if not MarksCounting then
    MarksMarkAt('input.ready', 0.0);
end;

constructor TMarksTestScope.Create;
begin
  inherited Create;
  Inc(ScopeNest);
  FPrevActive := ScopeActive;
  ScopeActive := True;
  ScopeBook.Clear;
end;

destructor TMarksTestScope.Destroy;
begin
  if ScopeNest > 0 then Dec(ScopeNest);
  if ScopeNest = 0 then
    ScopeActive := False
  else
    ScopeActive := FPrevActive;
  inherited Destroy;
end;

function FindMarkAt(const Name: string; out AtSec: Double): Boolean;
var
  L: TMarkStampArray;
  I: Integer;
begin
  L := MarksList;
  for I := 0 to High(L) do
    if L[I].Name = Name then
    begin
      AtSec := L[I].AtSec;
      Exit(True);
    end;
  Result := False;
end;

function HasMark(const Name: string): Boolean;
var
  At: Double;
begin
  Result := FindMarkAt(Name, At);
end;

function CountMarkNamed(const Name: string): Integer;
var
  L: TMarkStampArray;
  I: Integer;
begin
  Result := 0;
  L := MarksList;
  for I := 0 to High(L) do
    if L[I].Name = Name then Inc(Result);
end;

function MarksProbeMarkAtCount: Integer;
begin
  MarksResetForProbe;
  MarksMarkAt('test.mark_at.first_wins', 100.0);
  MarksMarkAt('test.mark_at.first_wins', 120.0);
  Result := CountMarkNamed('test.mark_at.first_wins');
end;

function MarksProbeMarkAtKeepsEarlier: Integer;
var
  At: Double;
begin
  MarksResetForProbe;
  MarksMarkAt('test.mark_at.first_wins', 100.0);
  MarksMarkAt('test.mark_at.first_wins', 120.0);
  if not FindMarkAt('test.mark_at.first_wins', At) then Exit(0);
  if Abs(At - 100.0) < 1e-9 then Result := 1 else Result := 0;
end;

function MarksProbeScopeStartsEmpty: Integer;
var
  Scope: TMarksTestScope;
begin
  MarksResetForProbe;
  Scope := TMarksTestScope.Create;
  try
    if (Length(MarksList) = 0) and MarksCounting then
      Result := 1
    else
      Result := 0;
  finally
    Scope.Free;
  end;
end;

function MarksProbeOnDisplayFirstWins: Integer;
var
  Scope: TMarksTestScope;
  At: Double;
begin
  MarksResetForProbe;
  Scope := TMarksTestScope.Create;
  try
    MarksOnDisplayAt(100.0);
    MarksOnDisplayAt(110.0);
    if FindMarkAt('frame.first.on_display', At) and (Abs(At - 100.0) < 1e-9) then
      Result := 1
    else
      Result := 0;
  finally
    Scope.Free;
  end;
end;

function MarksProbePresentedStopsCounting: Integer;
var
  Scope: TMarksTestScope;
begin
  MarksResetForProbe;
  Scope := TMarksTestScope.Create;
  try
    if not MarksPresented then Exit(0);
    if MarksCounting then Exit(0);
    Result := 1;
  finally
    Scope.Free;
  end;
end;

function MarksProbeLoopWaitsInputReady: Integer;
var
  Scope: TMarksTestScope;
begin
  MarksResetForProbe;
  Scope := TMarksTestScope.Create;
  try
    MarksPresented;
    MarksLoopWaits;
    if HasMark('input.ready') then Result := 1 else Result := 0;
  finally
    Scope.Free;
  end;
end;

function MarksProbeSecondScopeEmpty: Integer;
var
  Scope: TMarksTestScope;
begin
  MarksResetForProbe;
  Scope := TMarksTestScope.Create;
  try
    MarksPresented;
    MarksLoopWaits;
  finally
    Scope.Free;
  end;
  Scope := TMarksTestScope.Create;
  try
    if (Length(MarksList) = 0) and MarksCounting then Result := 1 else Result := 0;
  finally
    Scope.Free;
  end;
end;

function MarksProbeNoteFirstWins: Integer;
var
  I: Integer;
begin
  MarksResetForProbe;
  MarksNote('uber', 'first');
  MarksNote('uber', 'second');
  I := ActiveBook.Notes.IndexOfName('uber');
  if (I >= 0) and (ActiveBook.Notes.ValueFromIndex[I] = 'first') then
    Result := 1
  else
    Result := 0;
end;

function MarksProbeAddMetricSums: QWord;
begin
  MarksResetForProbe;
  MarksAdd('text.glyphs', 3);
  MarksAdd('text.glyphs', 5);
  if not MarksMetric('text.glyphs', Result) then Result := 0;
end;

initialization
  GlobalBook := TMarksBook.Create;
  ScopeBook := TMarksBook.Create;
  ScopeActive := False;
  ScopeNest := 0;

finalization
  ScopeBook.Free;
  GlobalBook.Free;

end.