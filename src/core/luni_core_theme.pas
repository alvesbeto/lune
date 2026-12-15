unit luni_core_theme;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/theme.rs — JSON themes, blend mode, srgb_equivalent. }

interface

uses
  SysUtils, Classes, Math, fpjson, jsonparser, Generics.Collections,
  luni_core_color;

type
  TThemeColorMap = specialize TDictionary<string, TColorLuni>;
  TThemeNumberMap = specialize TDictionary<string, Single>;

  TTheme = record
    Name: string;
    Dark: Boolean;
    BlendBg: TColorLuni;
    HasBlendBg: Boolean;
    Colors: TThemeColorMap;
    Numbers: TThemeNumberMap;
  end;

procedure ThemeInit(var T: TTheme);
procedure ThemeFree(var T: TTheme);

function ThemeBlendsSrgb: Boolean;
function ThemeScopeEnter(Srgb: Boolean): Boolean;
procedure ThemeScopeExit(Previous: Boolean);

function ThemeSrgbEquivalent(const C, Bg: TColorLuni): TColorLuni;
function ThemeForBlend(const C, Bg: TColorLuni): TColorLuni;

function ThemeFromJson(const Src: string; Dark: Boolean; out Err: string): TTheme;
function ThemeAuthored(const T: TTheme; const Name: string; out C: TColorLuni): Boolean;
function ThemeTryColor(const T: TTheme; const Name: string; out C: TColorLuni): Boolean;
function ThemeColor(const T: TTheme; const Name: string): TColorLuni;
function ThemeNum(const T: TTheme; const Name: string): Single;

function ThemeProbeSrgbComposite: Single;
function ThemeProbeSrgbResolvedAlpha: Single;
function ThemeProbeDarkBorderAuthored: Single;
function ThemeProbeDarkBorderLinear: Single;
function ThemeProbeLightBorderAuthored: Single;
function ThemeProbeForBlendPreserves: Boolean;
function ThemeProbeBlendsSrgbDefault: Boolean;

implementation

threadvar
  GBlendsSrgb: Boolean;

const
  THEME_FIXTURE =
    '{"name":"Test","blend":{"mode":"srgb","over":"bg"},' +
    '"light":{"bg":"#f8f8f8","border":"#0000001f"},' +
    '"dark":{"bg":"#161616","border":"#ffffff1a"}}';

procedure ThemeInit(var T: TTheme);
begin
  T.Name := '';
  T.Dark := False;
  T.HasBlendBg := False;
  T.BlendBg := COLOR_TRANSPARENT;
  T.Colors := TThemeColorMap.Create;
  T.Numbers := TThemeNumberMap.Create;
end;

procedure ThemeFree(var T: TTheme);
begin
  if Assigned(T.Colors) then
  begin
    T.Colors.Free;
    T.Colors := nil;
  end;
  if Assigned(T.Numbers) then
  begin
    T.Numbers.Free;
    T.Numbers := nil;
  end;
end;

function ThemeBlendsSrgb: Boolean;
begin
  Result := GBlendsSrgb;
end;

function ThemeScopeEnter(Srgb: Boolean): Boolean;
begin
  Result := GBlendsSrgb;
  GBlendsSrgb := Srgb;
end;

procedure ThemeScopeExit(Previous: Boolean);
begin
  GBlendsSrgb := Previous;
end;

function ThemeSrgbEquivalent(const C, Bg: TColorLuni): TColorLuni;
var
  Parts: array[0..2] of record T, Cv, Bv: Single; end;
  W: array[0..2] of Single;
  I: Integer;
  Num, Den, A: Single;
  EncT: Single;
begin
  Result := C;
  if (C.A >= 0.999) or (C.A <= 0.0) then Exit;
  for I := 0 to 2 do
  begin
    case I of
      0: begin Parts[I].Cv := C.R; Parts[I].Bv := Bg.R; end;
      1: begin Parts[I].Cv := C.G; Parts[I].Bv := Bg.G; end;
      2: begin Parts[I].Cv := C.B; Parts[I].Bv := Bg.B; end;
    end;
    EncT := C.A * SrgbEncode(Parts[I].Cv) + (1.0 - C.A) * SrgbEncode(Parts[I].Bv);
    Parts[I].T := SrgbDecode(EncT);
  end;
  W[0] := 0.2126;
  W[1] := 0.7152;
  W[2] := 0.0722;
  Num := 0.0;
  Den := 0.0;
  for I := 0 to 2 do
  begin
    Num := Num + W[I] * (Parts[I].Cv - Parts[I].Bv) * (Parts[I].T - Parts[I].Bv);
    Den := Den + W[I] * Sqr(Parts[I].Cv - Parts[I].Bv);
  end;
  if Den > 1e-9 then
  begin
    A := Num / Den;
    if A < 0.0 then A := 0.0;
    if A > 1.0 then A := 1.0;
    Result.A := A;
  end;
end;

function ThemeForBlend(const C, Bg: TColorLuni): TColorLuni;
begin
  if ThemeBlendsSrgb then Result := C else Result := ThemeSrgbEquivalent(C, Bg);
end;

function ResolveColor(const Palette: TJSONObject; const Val: string; out C: TColorLuni): Boolean;
var
  Ref: TJSONData;
begin
  if ColorHex(Val, C) then Exit(True);
  if Palette = nil then Exit(False);
  Ref := Palette.Find(Val);
  if (Ref <> nil) and (Ref is TJSONString) and ColorHex(TJSONString(Ref).AsString, C) then
    Exit(True);
  Result := False;
end;

procedure ThemeLoadObject(const Palette: TJSONObject; Obj: TJSONObject;
  var Colors: TThemeColorMap);
var
  I: Integer;
  K: string;
  V: TJSONData;
  C: TColorLuni;
begin
  for I := 0 to Obj.Count - 1 do
  begin
    K := Obj.Names[I];
    V := Obj.Find(K);
    if (V = nil) or not (V is TJSONString) then Continue;
    if ResolveColor(Palette, TJSONString(V).AsString, C) then
      Colors.AddOrSetValue(K, C);
  end;
end;

function ThemeFromJson(const Src: string; Dark: Boolean; out Err: string): TTheme;
var
  RootData, Node: TJSONData;
  Root: TJSONObject;
  Palette, Tokens, Numbers, BlendObj: TJSONObject;
  Mode, BlendMode, Over: string;
  I: Integer;
  K: string;
  C: TColorLuni;
  NumVal: TJSONNumber;
begin
  ThemeInit(Result);
  Result.Dark := Dark;
  Err := '';
  RootData := GetJSON(Src);
  try
    if not (RootData is TJSONObject) then
    begin
      Err := 'theme: not an object';
      ThemeFree(Result);
      Exit;
    end;
    Root := TJSONObject(RootData);
    Node := Root.Find('name');
    if Node is TJSONString then Result.Name := TJSONString(Node).AsString else Result.Name := 'theme';
    Palette := nil;
    Node := Root.Find('palette');
    if Node is TJSONObject then Palette := TJSONObject(Node);
    if Dark then Mode := 'dark' else Mode := 'light';
    Node := Root.Find(Mode);
    if not (Node is TJSONObject) then
    begin
      Err := 'theme: no "' + Mode + '" section';
      ThemeFree(Result);
      Exit;
    end;
    Tokens := TJSONObject(Node);
    ThemeLoadObject(Palette, Tokens, Result.Colors);
    if Palette <> nil then
      for I := 0 to Palette.Count - 1 do
      begin
        K := Palette.Names[I];
        if Result.Colors.ContainsKey(K) then Continue;
        Node := Palette.Find(K);
        if (Node is TJSONString) and ColorHex(TJSONString(Node).AsString, C) then
          Result.Colors.AddOrSetValue(K, C);
      end;
    Node := Root.Find('blend');
    if Node is TJSONObject then
    begin
      BlendObj := TJSONObject(Node);
      BlendMode := '';
      Node := BlendObj.Find('mode');
      if (Node is TJSONString) and (TJSONString(Node).AsString = 'srgb') then
      begin
        Over := '';
        Node := BlendObj.Find('over');
        if (Node is TJSONString) then Over := TJSONString(Node).AsString;
        if (Over <> '') and Result.Colors.TryGetValue(Over, C) then
        begin
          Result.HasBlendBg := True;
          Result.BlendBg := C;
        end;
      end;
    end;
    Node := Root.Find('numbers');
    if Node is TJSONObject then
    begin
      Numbers := TJSONObject(Node);
      for I := 0 to Numbers.Count - 1 do
      begin
        K := Numbers.Names[I];
        Node := Numbers.Find(K);
        if Node is TJSONNumber then
        begin
          NumVal := TJSONNumber(Node);
          Result.Numbers.AddOrSetValue(K, NumVal.AsFloat);
        end;
      end;
    end;
  finally
    RootData.Free;
  end;
end;

function ThemeAuthored(const T: TTheme; const Name: string; out C: TColorLuni): Boolean;
begin
  Result := T.Colors.TryGetValue(Name, C);
end;

function ThemeTryColor(const T: TTheme; const Name: string; out C: TColorLuni): Boolean;
begin
  Result := T.Colors.TryGetValue(Name, C);
  if not Result then Exit;
  if T.HasBlendBg then C := ThemeForBlend(C, T.BlendBg);
end;

function ThemeColor(const T: TTheme; const Name: string): TColorLuni;
begin
  if not ThemeTryColor(T, Name, Result) then
    raise Exception.CreateFmt('theme %s has no colour %s', [T.Name, Name]);
end;

function ThemeNum(const T: TTheme; const Name: string): Single;
begin
  if not T.Numbers.TryGetValue(Name, Result) then
    raise Exception.CreateFmt('theme %s has no number %s', [T.Name, Name]);
end;

function ThemeProbeSrgbComposite: Single;
var
  Bg, C, R: TColorLuni;
begin
  if not ColorHex('#161616', Bg) then Exit(-1);
  Bg.A := 1.0;
  if not ColorHex('#ffffff0f', C) then Exit(-2);
  R := ThemeSrgbEquivalent(C, Bg);
  Result := R.A * R.R + (1.0 - R.A) * Bg.R;
end;

function ThemeProbeSrgbResolvedAlpha: Single;
var
  Bg, C, R: TColorLuni;
begin
  if not ColorHex('#161616', Bg) then Exit(-1);
  Bg.A := 1.0;
  if not ColorHex('#ffffff0f', C) then Exit(-2);
  R := ThemeSrgbEquivalent(C, Bg);
  Result := R.A;
end;

function ThemeProbeDarkBorderAuthored: Single;
var
  Th: TTheme;
  Err: string;
  C: TColorLuni;
begin
  Th := ThemeFromJson(THEME_FIXTURE, True, Err);
  try
    if Err <> '' then Exit(-1);
    C := ThemeColor(Th, 'border');
    Result := C.A;
  finally
    ThemeFree(Th);
  end;
end;

function ThemeProbeDarkBorderLinear: Single;
var
  Th: TTheme;
  Err: string;
  Prev: Boolean;
  C: TColorLuni;
begin
  Th := ThemeFromJson(THEME_FIXTURE, True, Err);
  try
    if Err <> '' then Exit(-1);
    Prev := ThemeScopeEnter(False);
    try
      if not ThemeTryColor(Th, 'border', C) then Exit(-2);
      Result := C.A;
    finally
      ThemeScopeExit(Prev);
    end;
  finally
    ThemeFree(Th);
  end;
end;

function ThemeProbeLightBorderAuthored: Single;
var
  Th: TTheme;
  Err: string;
begin
  Th := ThemeFromJson(THEME_FIXTURE, False, Err);
  try
    if Err <> '' then Exit(-1);
    Result := ThemeColor(Th, 'border').A;
  finally
    ThemeFree(Th);
  end;
end;

function ThemeProbeBlendsSrgbDefault: Boolean;
begin
  Result := ThemeBlendsSrgb;
end;

function ThemeProbeForBlendPreserves: Boolean;
var
  Bg, C, A, B: TColorLuni;
  Prev: Boolean;
begin
  if not ColorHex('#161616', Bg) then Exit(False);
  Bg.A := 1.0;
  if not ColorHex('#ffffff1a', C) then Exit(False);
  Prev := ThemeScopeEnter(True);
  A := ThemeForBlend(C, Bg);
  ThemeScopeExit(Prev);
  Prev := ThemeScopeEnter(False);
  B := ThemeForBlend(C, Bg);
  ThemeScopeExit(Prev);
  Result := (Abs(A.A - C.A) < 1e-6) and (B.A < C.A);
end;

initialization
  GBlendsSrgb := True;

end.