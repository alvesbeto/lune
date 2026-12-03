unit luni_spell;

{$mode objfpc}{$H+}

{ Dynamic Hunspell + fallback spell checker for Luni
  (ported from crates/rune-spell architecture). Loads libhunspell-1.7.so.0 at
  runtime when installed and discovers /usr/share/hunspell dictionaries, with
  a compact built-in dictionary fallback. Zero LCL dependencies. }

interface

uses
  SysUtils, Classes, ctypes, dynlibs;

type
  TSpellSpan = record
    StartIdx: Integer; { 1-based byte offset }
    Len: Integer;
    WordStr: string;
  end;

  TSpellSpanArray = array of TSpellSpan;

  TLuniSpellChecker = class
  private
    FLibHandle: TLibHandle;
    FHunHandle: Pointer;
    FHunCreate: function(const AffPath, DicPath: PAnsiChar): Pointer; cdecl;
    FHunDestroy: procedure(Handle: Pointer); cdecl;
    FHunSpell: function(Handle: Pointer; const Word: PAnsiChar): cint; cdecl;
    FHunSuggest: function(Handle: Pointer; out SList: PPAnsiChar; const Word: PAnsiChar): cint; cdecl;
    FHunFreeList: procedure(Handle: Pointer; var SList: PPAnsiChar; N: cint); cdecl;
    FHunAdd: function(Handle: Pointer; const Word: PAnsiChar): cint; cdecl;
    FCustomWords: TStringList;
    FLocaleTag: string;
    FReady: Boolean;
    function LoadLibrarySymbols: Boolean;
    function TryOpenDict(const LocaleTag: string): Boolean;
  public
    constructor Create(const LocaleTag: string = 'en_US');
    destructor Destroy; override;

    function CheckWord(const Word: string): Boolean;
    function Suggest(const Word: string; MaxSuggestions: Integer = 5): TStringArray;
    procedure AddCustomWord(const Word: string);
    function CheckText(const Text: string): TSpellSpanArray;

    property HunspellReady: Boolean read FReady;
    property LocaleTag: string read FLocaleTag;
  end;

implementation

const
  BUILTIN_WORDS =
    '|the|and|for|that|with|from|this|have|luni|rune|pascal|free|lazarus|layout|spring|' +
    'color|theme|text|window|button|switch|dialog|toast|modal|shader|vulkan|opengl|hello|' +
    'world|update|action|confirm|cancel|details|saved|changes|check|spell|code|frame|';

function TLuniSpellChecker.LoadLibrarySymbols: Boolean;
const
  LIB_CANDIDATES: array[0..2] of string = (
    'libhunspell-1.7.so.0',
    'libhunspell-1.7.so',
    'libhunspell.so'
  );
var
  I: Integer;
begin
  Result := False;
  for I := 0 to High(LIB_CANDIDATES) do
  begin
    FLibHandle := LoadLibrary(LIB_CANDIDATES[I]);
    if FLibHandle <> NilHandle then Break;
  end;
  if FLibHandle = NilHandle then Exit;

  Pointer(FHunCreate) := GetProcedureAddress(FLibHandle, 'Hunspell_create');
  Pointer(FHunDestroy) := GetProcedureAddress(FLibHandle, 'Hunspell_destroy');
  Pointer(FHunSpell) := GetProcedureAddress(FLibHandle, 'Hunspell_spell');
  Pointer(FHunSuggest) := GetProcedureAddress(FLibHandle, 'Hunspell_suggest');
  Pointer(FHunFreeList) := GetProcedureAddress(FLibHandle, 'Hunspell_free_list');
  Pointer(FHunAdd) := GetProcedureAddress(FLibHandle, 'Hunspell_add');

  Result := Assigned(FHunCreate) and Assigned(FHunDestroy) and
            Assigned(FHunSpell) and Assigned(FHunSuggest) and Assigned(FHunFreeList);
end;

function TLuniSpellChecker.TryOpenDict(const LocaleTag: string): Boolean;
const
  DIRS: array[0..1] of string = ('/usr/share/hunspell', '/usr/share/myspell/dicts');
var
  I: Integer;
  Tag, Aff, Dic: string;
begin
  Result := False;
  Tag := StringReplace(LocaleTag, '-', '_', [rfReplaceAll]);
  if Tag = '' then Tag := 'en_US';
  for I := 0 to High(DIRS) do
  begin
    Aff := DIRS[I] + '/' + Tag + '.aff';
    Dic := DIRS[I] + '/' + Tag + '.dic';
    if FileExists(Aff) and FileExists(Dic) then
    begin
      FHunHandle := FHunCreate(PAnsiChar(AnsiString(Aff)), PAnsiChar(AnsiString(Dic)));
      if FHunHandle <> nil then
        Exit(True);
    end;
  end;
end;

constructor TLuniSpellChecker.Create(const LocaleTag: string);
begin
  inherited Create;
  FLocaleTag := LocaleTag;
  FLibHandle := NilHandle;
  FHunHandle := nil;
  FCustomWords := TStringList.Create;
  FCustomWords.Sorted := True;
  FCustomWords.Duplicates := dupIgnore;
  FCustomWords.CaseSensitive := False;
  FReady := False;

  if LoadLibrarySymbols then
    FReady := TryOpenDict(LocaleTag) or TryOpenDict('en_US');
end;

destructor TLuniSpellChecker.Destroy;
begin
  if (FHunHandle <> nil) and Assigned(FHunDestroy) then
    FHunDestroy(FHunHandle);
  if FLibHandle <> NilHandle then
    UnloadLibrary(FLibHandle);
  FCustomWords.Free;
  inherited Destroy;
end;

function TLuniSpellChecker.CheckWord(const Word: string): Boolean;
var
  Low: string;
begin
  if Trim(Word) = '' then Exit(True);
  Low := LowerCase(Word);
  if FCustomWords.IndexOf(Low) >= 0 then Exit(True);
  if FReady and (FHunHandle <> nil) then
    Exit(FHunSpell(FHunHandle, PAnsiChar(AnsiString(Word))) <> 0);
  Result := Pos('|' + Low + '|', BUILTIN_WORDS) > 0;
end;

function TLuniSpellChecker.Suggest(const Word: string; MaxSuggestions: Integer): TStringArray;
var
  ListPtr: PPAnsiChar;
  Count, I, Cap: Integer;
begin
  SetLength(Result, 0);
  if (not FReady) or (FHunHandle = nil) or (Trim(Word) = '') then Exit;
  ListPtr := nil;
  Count := FHunSuggest(FHunHandle, ListPtr, PAnsiChar(AnsiString(Word)));
  if Count <= 0 then Exit;
  try
    Cap := Count;
    if (MaxSuggestions > 0) and (Cap > MaxSuggestions) then Cap := MaxSuggestions;
    SetLength(Result, Cap);
    for I := 0 to Cap - 1 do
      Result[I] := string(ListPtr[I]);
  finally
    FHunFreeList(FHunHandle, ListPtr, Count);
  end;
end;

procedure TLuniSpellChecker.AddCustomWord(const Word: string);
var
  Low: string;
begin
  Low := LowerCase(Trim(Word));
  if Low = '' then Exit;
  FCustomWords.Add(Low);
  if FReady and (FHunHandle <> nil) and Assigned(FHunAdd) then
    FHunAdd(FHunHandle, PAnsiChar(AnsiString(Word)));
end;

function TLuniSpellChecker.CheckText(const Text: string): TSpellSpanArray;
var
  I, N, Start, Len: Integer;
  W: string;
begin
  SetLength(Result, 0);
  I := 1;
  N := Length(Text);
  while I <= N do
  begin
    if Text[I] in ['A'..'Z', 'a'..'z'] then
    begin
      Start := I;
      Inc(I);
      while (I <= N) and (Text[I] in ['A'..'Z', 'a'..'z', '''']) do Inc(I);
      W := Copy(Text, Start, I - Start);
      if (Length(W) >= 2) and (not CheckWord(W)) then
      begin
        Len := Length(Result);
        SetLength(Result, Len + 1);
        Result[Len].StartIdx := Start;
        Result[Len].Len := Length(W);
        Result[Len].WordStr := W;
      end;
    end
    else
      Inc(I);
  end;
end;

end.
