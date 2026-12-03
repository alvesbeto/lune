unit luni_highlights;

{$mode objfpc}{$H+}

{ Ahead-of-time syntax highlighter and palette mapping for Luni
  (ported from crates/rune-highlights architecture).
  Supports Pascal, Rust, TypeScript/JavaScript, JSON, Markdown, and Plain text.
  Zero LCL dependencies. }

interface

uses
  SysUtils, luni_core_color, luni_core_tok;

type
  THighlightLang = (
    hlPlain,
    hlPascal,
    hlRust,
    hlTypeScript,
    hlJson,
    hlMarkdown
  );

  THighlightRole = (
    hrPlain,
    hrKeyword,
    hrType,
    hrString,
    hrNumber,
    hrComment,
    hrOperator,
    hrHeading
  );

  THighlightSpan = record
    StartIdx: Integer; { 1-based byte index into line }
    Len: Integer;
    Role: THighlightRole;
  end;

  THighlightSpanArray = array of THighlightSpan;

function DetectHighlightLang(const FileNameOrExt: string): THighlightLang;
function HighlightLine(const Line: string; Lang: THighlightLang;
  var InBlockComment: Boolean): THighlightSpanArray;
function HighlightRoleColor(Role: THighlightRole; Dark: Boolean): TColorLuni;

implementation

const
  PASCAL_KEYWORDS =
    '|program|unit|interface|implementation|uses|type|var|const|begin|end|if|then|else|' +
    'for|to|downto|while|repeat|until|case|of|function|procedure|record|class|object|' +
    'property|read|write|try|except|finally|raise|exit|continue|break|and|or|not|xor|' +
    'div|mod|in|is|as|nil|true|false|overload|inline|cdecl|stdcall|out|array|set|packed|';

  PASCAL_TYPES =
    '|integer|int64|qword|longword|word|byte|shortint|smallint|single|double|boolean|' +
    'char|string|ansistring|unicodestring|pointer|tbytes|tel|tluniruntime|tcolorluni|tspring|';

  RUST_KEYWORDS =
    '|fn|let|mut|pub|struct|enum|impl|trait|use|mod|crate|super|self|if|else|match|for|' +
    'in|while|loop|break|continue|return|as|ref|type|where|const|static|unsafe|async|await|' +
    'true|false|move|dyn|';

  RUST_TYPES =
    '|i8|i16|i32|i64|u8|u16|u32|u64|usize|isize|f32|f64|bool|char|str|string|vec|option|result|el|tx|cx|';

  TS_KEYWORDS =
    '|function|const|let|var|if|else|for|of|in|while|return|switch|case|break|continue|' +
    'import|export|from|type|interface|class|extends|implements|new|this|super|async|await|' +
    'try|catch|finally|throw|true|false|null|undefined|';

  TS_TYPES =
    '|string|number|boolean|void|any|unknown|never|object|record|array|promise|';

  JSON_KEYWORDS = '|true|false|null|';

function DetectHighlightLang(const FileNameOrExt: string): THighlightLang;
var
  Ext: string;
begin
  Ext := LowerCase(ExtractFileExt(FileNameOrExt));
  if Ext = '' then Ext := '.' + LowerCase(FileNameOrExt);
  if (Ext = '.pas') or (Ext = '.pp') or (Ext = '.lpr') or (Ext = '.inc') then
    Result := hlPascal
  else if Ext = '.rs' then
    Result := hlRust
  else if (Ext = '.ts') or (Ext = '.tsx') or (Ext = '.js') or (Ext = '.jsx') then
    Result := hlTypeScript
  else if Ext = '.json' then
    Result := hlJson
  else if (Ext = '.md') or (Ext = '.markdown') then
    Result := hlMarkdown
  else
    Result := hlPlain;
end;

procedure PushSpan(var Spans: THighlightSpanArray; StartIdx, Len: Integer; Role: THighlightRole);
var
  N: Integer;
begin
  if Len <= 0 then Exit;
  N := Length(Spans);
  SetLength(Spans, N + 1);
  Spans[N].StartIdx := StartIdx;
  Spans[N].Len := Len;
  Spans[N].Role := Role;
end;

function IsIdentStart(Ch: Char): Boolean;
begin
  Result := Ch in ['A'..'Z', 'a'..'z', '_'];
end;

function IsIdentCont(Ch: Char): Boolean;
begin
  Result := Ch in ['A'..'Z', 'a'..'z', '0'..'9', '_'];
end;

function LookupIdentRole(const Ident: string; Lang: THighlightLang): THighlightRole;
var
  Key: string;
begin
  Key := '|' + LowerCase(Ident) + '|';
  case Lang of
    hlPascal:
      begin
        if Pos(Key, PASCAL_KEYWORDS) > 0 then Exit(hrKeyword);
        if Pos(Key, PASCAL_TYPES) > 0 then Exit(hrType);
      end;
    hlRust:
      begin
        if Pos(Key, RUST_KEYWORDS) > 0 then Exit(hrKeyword);
        if Pos(Key, RUST_TYPES) > 0 then Exit(hrType);
      end;
    hlTypeScript:
      begin
        if Pos(Key, TS_KEYWORDS) > 0 then Exit(hrKeyword);
        if Pos(Key, TS_TYPES) > 0 then Exit(hrType);
      end;
    hlJson:
      if Pos(Key, JSON_KEYWORDS) > 0 then Exit(hrKeyword);
  end;
  Result := hrPlain;
end;

function HighlightLine(const Line: string; Lang: THighlightLang;
  var InBlockComment: Boolean): THighlightSpanArray;
var
  I, N, Start, PlainStart: Integer;
  Ch, QuoteCh: Char;
  Tok: string;
  Role: THighlightRole;
begin
  SetLength(Result, 0);
  N := Length(Line);
  if N = 0 then Exit;

  if Lang = hlPlain then
  begin
    PushSpan(Result, 1, N, hrPlain);
    Exit;
  end;

  if Lang = hlMarkdown then
  begin
    if Line[1] = '#' then
      PushSpan(Result, 1, N, hrHeading)
    else if (N >= 2) and (Line[1] = '>') then
      PushSpan(Result, 1, N, hrComment)
    else
      PushSpan(Result, 1, N, hrPlain);
    Exit;
  end;

  I := 1;
  PlainStart := 1;

  while I <= N do
  begin
    if InBlockComment then
    begin
      Start := I;
      while I <= N do
      begin
        if (Lang = hlPascal) and (Line[I] = '}') then
        begin
          Inc(I);
          InBlockComment := False;
          Break;
        end
        else if (Lang in [hlRust, hlTypeScript]) and (I + 1 <= N) and
                (Line[I] = '*') and (Line[I + 1] = '/') then
        begin
          Inc(I, 2);
          InBlockComment := False;
          Break;
        end;
        Inc(I);
      end;
      PushSpan(Result, Start, I - Start, hrComment);
      PlainStart := I;
      Continue;
    end;

    Ch := Line[I];

    { Line & block comments }
    if ((Lang in [hlPascal, hlRust, hlTypeScript]) and (I + 1 <= N) and (Ch = '/') and (Line[I + 1] = '/')) then
    begin
      PushSpan(Result, PlainStart, I - PlainStart, hrPlain);
      PushSpan(Result, I, N - I + 1, hrComment);
      Exit;
    end;
    if (Lang = hlPascal) and (Ch = '{') then
    begin
      PushSpan(Result, PlainStart, I - PlainStart, hrPlain);
      InBlockComment := True;
      Start := I;
      Inc(I);
      while (I <= N) and (Line[I] <> '}') do Inc(I);
      if (I <= N) and (Line[I] = '}') then
      begin
        Inc(I);
        InBlockComment := False;
      end;
      PushSpan(Result, Start, I - Start, hrComment);
      PlainStart := I;
      Continue;
    end;
    if (Lang in [hlRust, hlTypeScript]) and (I + 1 <= N) and (Ch = '/') and (Line[I + 1] = '*') then
    begin
      PushSpan(Result, PlainStart, I - PlainStart, hrPlain);
      InBlockComment := True;
      Start := I;
      Inc(I, 2);
      while I <= N do
      begin
        if (I + 1 <= N) and (Line[I] = '*') and (Line[I + 1] = '/') then
        begin
          Inc(I, 2);
          InBlockComment := False;
          Break;
        end;
        Inc(I);
      end;
      PushSpan(Result, Start, I - Start, hrComment);
      PlainStart := I;
      Continue;
    end;

    { Strings }
    if ((Ch = '"') and (Lang in [hlRust, hlTypeScript, hlJson])) or
       ((Ch = '''') and (Lang in [hlPascal, hlTypeScript])) then
    begin
      PushSpan(Result, PlainStart, I - PlainStart, hrPlain);
      QuoteCh := Ch;
      Start := I;
      Inc(I);
      while I <= N do
      begin
        if (Lang in [hlRust, hlTypeScript, hlJson]) and (Line[I] = '\') and (I + 1 <= N) then
          Inc(I, 2)
        else if Line[I] = QuoteCh then
        begin
          Inc(I);
          if (Lang = hlPascal) and (I <= N) and (Line[I] = '''') then
            Inc(I)
          else
            Break;
        end
        else
          Inc(I);
      end;
      PushSpan(Result, Start, I - Start, hrString);
      PlainStart := I;
      Continue;
    end;

    { Numbers }
    if (Ch in ['0'..'9']) or ((Ch = '$') and (Lang = hlPascal) and (I + 1 <= N) and
       (Line[I + 1] in ['0'..'9', 'a'..'f', 'A'..'F'])) then
    begin
      PushSpan(Result, PlainStart, I - PlainStart, hrPlain);
      Start := I;
      Inc(I);
      while (I <= N) and (Line[I] in ['0'..'9', 'a'..'f', 'A'..'F', '.', '_', 'x', 'X']) do
        Inc(I);
      PushSpan(Result, Start, I - Start, hrNumber);
      PlainStart := I;
      Continue;
    end;

    { Identifiers & keywords }
    if IsIdentStart(Ch) then
    begin
      Start := I;
      Inc(I);
      while (I <= N) and IsIdentCont(Line[I]) do Inc(I);
      Tok := Copy(Line, Start, I - Start);
      Role := LookupIdentRole(Tok, Lang);
      if Role <> hrPlain then
      begin
        PushSpan(Result, PlainStart, Start - PlainStart, hrPlain);
        PushSpan(Result, Start, I - Start, Role);
        PlainStart := I;
      end;
      Continue;
    end;

    { Operators / punctuation }
    if Ch in [':', '=', '+', '-', '*', '/', '<', '>', '!', '&', '|', '@', '^'] then
    begin
      PushSpan(Result, PlainStart, I - PlainStart, hrPlain);
      PushSpan(Result, I, 1, hrOperator);
      Inc(I);
      PlainStart := I;
      Continue;
    end;

    Inc(I);
  end;

  PushSpan(Result, PlainStart, N - PlainStart + 1, hrPlain);
end;

function HighlightRoleColor(Role: THighlightRole; Dark: Boolean): TColorLuni;
begin
  case Role of
    hrKeyword:  if Dark then Result := Oklch(0.75, 0.16, 300.0) else Result := Oklch(0.48, 0.18, 295.0);
    hrType:     if Dark then Result := Oklch(0.78, 0.14, 195.0) else Result := Oklch(0.45, 0.15, 200.0);
    hrString:   if Dark then Result := Oklch(0.78, 0.14, 145.0) else Result := Oklch(0.44, 0.16, 145.0);
    hrNumber:   if Dark then Result := Oklch(0.80, 0.15, 55.0)  else Result := Oklch(0.50, 0.18, 45.0);
    hrComment:  Result := TokTheme(Dark).TextSecondary;
    hrOperator: if Dark then Result := Oklch(0.76, 0.10, 230.0) else Result := Oklch(0.45, 0.12, 230.0);
    hrHeading:  Result := TokAccent(0, Dark);
  else
    Result := TokTheme(Dark).Text;
  end;
end;

end.
