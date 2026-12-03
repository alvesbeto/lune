unit luni_text;

{$mode objfpc}{$H+}

{ Text shaping/metrics, Fontconfig discovery, FreeType glyph rasterization, and R8
  shelf glyph atlas for Luni (ported from crates/rune-text).
  Gracefully falls back to deterministic metrics if FreeType/Fontconfig is absent
  on a bare headless machine. Zero Lazarus LCL dependencies. }

interface

uses
  SysUtils, Classes, Math, ctypes, freetypehdyn, libfontconfig,
  luni_core_tok, luni_image_shelf, luni_text_layout;

const
  GLYPH_ATLAS_SIZE = 1024;
  FT_LOAD_RENDER = 4;

type
  TGlyphEntry = record
    Valid: Boolean;
    CodePoint: LongWord;
    PixelSize: Word;
    IsMono: Boolean;
    IsBold: Boolean;
    AtlasX, AtlasY: LongWord;
    Width, Height: LongWord;
    BearingX, BearingY: Integer;
    AdvanceX: Single;
  end;

  TPositionedGlyph = record
    EntryIdx: Integer;
    CodePoint: LongWord;
    X, Y: Single;
    W, H: Single;
  end;

  TPositionedText = record
    Width: Single;
    Height: Single;
    Ascent: Single;
    Glyphs: array of TPositionedGlyph;
  end;

  TLuniTextSystem = class
  private
    FFtReady: Boolean;
    FFtLib: PFT_Library;
    FSansFace: PFT_Face;
    FMonoFace: PFT_Face;
    FBoldFace: PFT_Face;
    FShelves: TShelves;
    FAtlasR8: TBytes; { GLYPH_ATLAS_SIZE x GLYPH_ATLAS_SIZE R8 coverage }
    FGlyphs: array of TGlyphEntry;
    function ResolveSystemFont(const PatternStr: string): string;
    function LoadFace(const Path: string): PFT_Face;
    function SelectFace(const Style: TLuniTextStyle): PFT_Face;
    function FindGlyph(CP: LongWord; PxSize: Word; IsMono, IsBold: Boolean): Integer;
    function RasterizeGlyph(CP: LongWord; const Style: TLuniTextStyle; Scale: Single): Integer;
  public
    constructor Create;
    destructor Destroy; override;
    function GlyphAdvance(CP: LongWord; const Style: TLuniTextStyle; Scale: Single): Single;
    function MeasureText(const Text: string; const Style: TLuniTextStyle; MaxWidth: Single = -1.0): TTextLayoutResult;
    function LayoutPositioned(const Text: string; const Style: TLuniTextStyle;
      Scale: Single; MaxWidth: Single = -1.0): TPositionedText;
    function GetGlyph(Idx: Integer): TGlyphEntry;
    function GlyphCount: Integer;
    function SampleAtlasR8(X, Y: Integer): Byte;
    property FreeTypeReady: Boolean read FFtReady;
    property AtlasR8: TBytes read FAtlasR8;
  end;

implementation

type
  PTextMeasurerCtx = ^TTextMeasurerCtx;
  TTextMeasurerCtx = record
    Sys: TLuniTextSystem;
    Style: TLuniTextStyle;
  end;

function TextSysCharAdvance(CP: LongWord; UserData: Pointer): Single;
var
  Ctx: PTextMeasurerCtx;
begin
  Ctx := PTextMeasurerCtx(UserData);
  Result := Ctx^.Sys.GlyphAdvance(CP, Ctx^.Style, 1.0);
end;

constructor TLuniTextSystem.Create;
var
  SansPath, MonoPath, BoldPath: string;
begin
  inherited Create;
  FShelves := TShelves.Create(GLYPH_ATLAS_SIZE);
  SetLength(FAtlasR8, GLYPH_ATLAS_SIZE * GLYPH_ATLAS_SIZE);
  FillChar(FAtlasR8[0], Length(FAtlasR8), 0);
  SetLength(FGlyphs, 0);

  FFtReady := False;
  FFtLib := nil;
  FSansFace := nil;
  FMonoFace := nil;
  FBoldFace := nil;

  try
    if TryInitializeFreetype('libfreetype.so.6') > 0 then
    begin
      if (FFtLib = nil) and (FT_Init_FreeType(FFtLib) = 0) then
      begin
        LoadFontConfigLib('libfontconfig.so.1', False);
        SansPath := ResolveSystemFont('sans:weight=regular');
        BoldPath := ResolveSystemFont('sans:weight=bold');
        MonoPath := ResolveSystemFont('monospace:weight=regular');
        if SansPath <> '' then FSansFace := LoadFace(SansPath);
        if BoldPath <> '' then FBoldFace := LoadFace(BoldPath);
        if MonoPath <> '' then FMonoFace := LoadFace(MonoPath);
        FFtReady := FSansFace <> nil;
      end;
    end;
  except
    FFtReady := False;
  end;
end;

destructor TLuniTextSystem.Destroy;
begin
  FShelves.Free;
  inherited Destroy;
end;

function TLuniTextSystem.ResolveSystemFont(const PatternStr: string): string;
var
  Pat, Match: PFcPattern;
  Res: TFcResult;
  FilePtr: PFcChar8;
begin
  Result := '';
  try
    if FcInit() = 0 then Exit;
    Pat := FcNameParse(PFcChar8(PAnsiChar(AnsiString(PatternStr))));
    if Pat = nil then Exit;
    try
      FcConfigSubstitute(nil, Pat, FcMatchPattern);
      FcDefaultSubstitute(Pat);
      Res := FcResultNoMatch;
      Match := FcFontMatch(nil, Pat, @Res);
      if Match <> nil then
      try
        FilePtr := nil;
        if FcPatternGetString(Match, pcchar(PAnsiChar(FC_FILE)), 0, @FilePtr) = FcResultMatch then
          if FilePtr <> nil then
            Result := string(PAnsiChar(FilePtr));
      finally
        FcPatternDestroy(Match);
      end;
    finally
      FcPatternDestroy(Pat);
    end;
  except
    Result := '';
  end;
end;

function TLuniTextSystem.LoadFace(const Path: string): PFT_Face;
var
  F: PFT_Face;
begin
  Result := nil;
  if (FFtLib = nil) or (not FileExists(Path)) then Exit;
  F := nil;
  if FT_New_Face(FFtLib, PAnsiChar(AnsiString(Path)), 0, F) = 0 then
    Result := F;
end;

function TLuniTextSystem.SelectFace(const Style: TLuniTextStyle): PFT_Face;
begin
  if (Style.Family in [lfMono, lfSystemMono]) and (FMonoFace <> nil) then
    Exit(FMonoFace);
  if (Style.Weight >= 550.0) and (FBoldFace <> nil) then
    Exit(FBoldFace);
  Result := FSansFace;
end;

function TLuniTextSystem.FindGlyph(CP: LongWord; PxSize: Word; IsMono, IsBold: Boolean): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FGlyphs) do
    if FGlyphs[I].Valid and (FGlyphs[I].CodePoint = CP) and
       (FGlyphs[I].PixelSize = PxSize) and (FGlyphs[I].IsMono = IsMono) and
       (FGlyphs[I].IsBold = IsBold) then
      Exit(I);
  Result := -1;
end;

function TLuniTextSystem.RasterizeGlyph(CP: LongWord; const Style: TLuniTextStyle; Scale: Single): Integer;
var
  Face: PFT_Face;
  PxSize: Word;
  IsMono, IsBold: Boolean;
  Idx, BW, BH, Pitch, Row, Col: Integer;
  AX, AY: LongWord;
  SrcBuf: PByte;
  Slot: PFT_GlyphSlot;
  Entry: TGlyphEntry;
begin
  PxSize := Max(6, Round(Style.Size * Scale));
  IsMono := Style.Family in [lfMono, lfSystemMono];
  IsBold := Style.Weight >= 550.0;

  Idx := FindGlyph(CP, PxSize, IsMono, IsBold);
  if Idx >= 0 then Exit(Idx);

  Face := SelectFace(Style);
  if (not FFtReady) or (Face = nil) then
  begin
    { Fallback entry without FreeType }
    Entry := Default(TGlyphEntry);
    Entry.Valid := True;
    Entry.CodePoint := CP;
    Entry.PixelSize := PxSize;
    Entry.IsMono := IsMono;
    Entry.IsBold := IsBold;
    Entry.Width := Max(4, Round(Style.Size * 0.5 * Scale));
    Entry.Height := PxSize;
    Entry.BearingX := 0;
    Entry.BearingY := Round(PxSize * 0.8);
    Entry.AdvanceX := Style.Size * 0.56 * Scale;
    Idx := Length(FGlyphs);
    SetLength(FGlyphs, Idx + 1);
    FGlyphs[Idx] := Entry;
    Exit(Idx);
  end;

  FT_Set_Pixel_Sizes(Face, 0, PxSize);
  if FT_Load_Char(Face, CP, FT_LOAD_RENDER) <> 0 then
    Exit(-1);

  Slot := Face^.glyph;
  BW := Slot^.bitmap.width;
  BH := Slot^.bitmap.rows;
  Pitch := Abs(Slot^.bitmap.pitch);
  SrcBuf := PByte(Slot^.bitmap.buffer);

  Entry := Default(TGlyphEntry);
  Entry.Valid := True;
  Entry.CodePoint := CP;
  Entry.PixelSize := PxSize;
  Entry.IsMono := IsMono;
  Entry.IsBold := IsBold;
  Entry.Width := BW;
  Entry.Height := BH;
  Entry.BearingX := Slot^.bitmap_left;
  Entry.BearingY := Slot^.bitmap_top;
  Entry.AdvanceX := (Slot^.advance.x / 64.0) + Style.Tracking * Scale;

  if (BW > 0) and (BH > 0) and (SrcBuf <> nil) then
  begin
    if FShelves.AllocShelf(LongWord(BW + 2), LongWord(BH + 2), AX, AY) then
    begin
      Entry.AtlasX := AX + 1;
      Entry.AtlasY := AY + 1;
      for Row := 0 to BH - 1 do
        for Col := 0 to BW - 1 do
          FAtlasR8[(Entry.AtlasY + LongWord(Row)) * GLYPH_ATLAS_SIZE + Entry.AtlasX + LongWord(Col)] :=
            SrcBuf[Row * Pitch + Col];
    end;
  end;

  Idx := Length(FGlyphs);
  SetLength(FGlyphs, Idx + 1);
  FGlyphs[Idx] := Entry;
  Result := Idx;
end;

function TLuniTextSystem.GlyphAdvance(CP: LongWord; const Style: TLuniTextStyle; Scale: Single): Single;
var
  Idx: Integer;
begin
  Idx := RasterizeGlyph(CP, Style, Scale);
  if Idx >= 0 then
    Result := FGlyphs[Idx].AdvanceX
  else
    Result := Style.Size * 0.56 * Scale;
end;

function TLuniTextSystem.MeasureText(const Text: string; const Style: TLuniTextStyle; MaxWidth: Single): TTextLayoutResult;
var
  Ctx: TTextMeasurerCtx;
  LH: Single;
begin
  Ctx.Sys := Self;
  Ctx.Style := Style;
  LH := TextStyleLinePx(Style);
  Result := MeasureTextLines(Text, Style.Size * 0.56, LH, MaxWidth, @TextSysCharAdvance, @Ctx);
end;

function TLuniTextSystem.LayoutPositioned(const Text: string; const Style: TLuniTextStyle;
  Scale: Single; MaxWidth: Single): TPositionedText;
var
  Layout: TTextLayoutResult;
  LIdx, PosIdx, GCount: Integer;
  CP: LongWord;
  GIdx: Integer;
  CursorX, BaselineY, LH, AscentPx: Single;
  Face: PFT_Face;
  Entry: TGlyphEntry;
begin
  Result := Default(TPositionedText);
  Layout := MeasureText(Text, Style, MaxWidth);
  LH := TextStyleLinePx(Style) * Scale;
  Result.Width := Layout.Width * Scale;
  Result.Height := Layout.Height * Scale;

  Face := SelectFace(Style);
  if FFtReady and (Face <> nil) then
  begin
    FT_Set_Pixel_Sizes(Face, 0, Max(6, Round(Style.Size * Scale)));
    AscentPx := (Face^.size^.metrics.ascender) / 64.0;
    if AscentPx <= 0.0 then
      AscentPx := Style.Size * 0.8 * Scale;
  end
  else
    AscentPx := Style.Size * 0.8 * Scale;
  Result.Ascent := AscentPx;

  GCount := 0;
  for LIdx := 0 to High(Layout.Lines) do
  begin
    CursorX := 0.0;
    BaselineY := LIdx * LH + (LH - Style.Size * Scale) * 0.5 + AscentPx;
    PosIdx := 1;
    while NextUtf8CodePoint(Layout.Lines[LIdx].Text, PosIdx, CP) do
    begin
      GIdx := RasterizeGlyph(CP, Style, Scale);
      if GIdx >= 0 then
      begin
        Entry := FGlyphs[GIdx];
        if (Entry.Width > 0) and (Entry.Height > 0) then
        begin
          SetLength(Result.Glyphs, GCount + 1);
          Result.Glyphs[GCount].EntryIdx := GIdx;
          Result.Glyphs[GCount].CodePoint := CP;
          Result.Glyphs[GCount].X := CursorX + Entry.BearingX;
          Result.Glyphs[GCount].Y := BaselineY - Entry.BearingY;
          Result.Glyphs[GCount].W := Entry.Width;
          Result.Glyphs[GCount].H := Entry.Height;
          Inc(GCount);
        end;
        CursorX := CursorX + Entry.AdvanceX;
      end
      else
        CursorX := CursorX + Style.Size * 0.56 * Scale;
    end;
  end;
end;

function TLuniTextSystem.GetGlyph(Idx: Integer): TGlyphEntry;
begin
  if (Idx >= 0) and (Idx <= High(FGlyphs)) then
    Result := FGlyphs[Idx]
  else
    Result := Default(TGlyphEntry);
end;

function TLuniTextSystem.GlyphCount: Integer;
begin
  Result := Length(FGlyphs);
end;

function TLuniTextSystem.SampleAtlasR8(X, Y: Integer): Byte;
begin
  if (X < 0) or (Y < 0) or (X >= GLYPH_ATLAS_SIZE) or (Y >= GLYPH_ATLAS_SIZE) then
    Exit(0);
  Result := FAtlasR8[Y * GLYPH_ATLAS_SIZE + X];
end;

end.
