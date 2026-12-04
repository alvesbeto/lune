unit luni_text;

{$mode objfpc}{$H+}

{ Text shaping/metrics, Fontconfig discovery, FreeType glyph rasterization, and R8
  shelf glyph atlas for Luni (ported from crates/rune-text).
  Gracefully falls back to deterministic metrics if FreeType/Fontconfig is absent
  on a bare headless machine. Zero Lazarus LCL dependencies. }

interface

uses
  SysUtils, Classes, Math, ctypes, dynlibs, freetypehdyn, libfontconfig,
  luni_core_color, luni_core_tok, luni_image_shelf, luni_text_layout, luni_text_bidi;

const
  GLYPH_ATLAS_SIZE = 1024;
  FT_LOAD_RENDER = 4;
  FT_TAG_WGHT = FT_ULong((Ord('w') shl 24) or (Ord('g') shl 16) or (Ord('h') shl 8) or Ord('t'));
  FT_TAG_OPSZ = FT_ULong((Ord('o') shl 24) or (Ord('p') shl 16) or (Ord('s') shl 8) or Ord('z'));

type
  { Design coords match FT_Fixed width (64-bit on x86_64 FreeType builds). }
  FT_DesignCoord = Int64;
  PFT_DesignCoord = ^FT_DesignCoord;
  PFT_Var_AxisC = ^FT_Var_AxisC;
  FT_Var_AxisC = record
    name: PAnsiChar;
    minimum: FT_DesignCoord;
    def: FT_DesignCoord;
    maximum: FT_DesignCoord;
    tag: FT_ULong;
    _padTag: FT_UInt;
    strid: FT_UInt;
    _padEnd: FT_UInt;
  end;
  PFT_MM_VarC = ^FT_MM_VarC;
  FT_MM_VarC = record
    num_axis: FT_UInt;
    num_designs: FT_UInt;
    num_namedstyles: FT_UInt;
    _pad0: FT_UInt;
    axis: PFT_Var_AxisC;
    namedstyle: Pointer;
  end;

  TGlyphEntry = record
    Valid: Boolean;
    IsGlyphId: Boolean;
    CodePoint: LongWord;
    PixelSize: Word;
    FontWeight: Word;
    FontOpsz: Word;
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

  TRichTextSpan = record
    Text: string;
    Style: TLuniTextStyle;
    Color: TColorLuni;
    Underline: Boolean;
  end;

  TPositionedSpanGlyph = record
    Glyph: TPositionedGlyph;
    Color: TColorLuni;
    Underline: Boolean;
  end;

  TPositionedRichText = record
    Width: Single;
    Height: Single;
    Glyphs: array of TPositionedSpanGlyph;
  end;

  THbGlyphInfo = packed record
    CodePoint: cuint32;
    Mask: cuint32;
    Cluster: cuint32;
    Var1: cuint32;
    Var2: cuint32;
  end;
  PHbGlyphInfo = ^THbGlyphInfo;

  THbGlyphPosition = packed record
    XAdvance: cint32;
    YAdvance: cint32;
    XOffset: cint32;
    YOffset: cint32;
    Var1: cint32;
  end;
  PHbGlyphPosition = ^THbGlyphPosition;

  THbVariation = record
    Tag: cuint32;
    Value: Single;
  end;

  TLuniTextSystem = class
  private
    FFtReady: Boolean;
    FFtDynLib: TLibHandle;
    FFtLoadGlyph: function(Face: PFT_Face; GlyphIdx: cuint; LoadFlags: cint32): cint; cdecl;
    FVarApiReady: Boolean;
    FSansVariable: Boolean;
    FVarDefaultsReady: Boolean;
    FVarAxisCount: Integer;
    FVarWghtAxisIdx: Integer;
    FVarOpszAxisIdx: Integer;
    FVarWghtMin: FT_DesignCoord;
    FVarWghtMax: FT_DesignCoord;
    FVarOpszMin: FT_DesignCoord;
    FVarOpszMax: FT_DesignCoord;
    FVarStyleFace: PFT_Face;
    FVarStyleWeight: Single;
    FVarStyleSize: Single;
    FVarDefaults: array of FT_DesignCoord;
    FGetMMVar: function(Face: PFT_Face; Avar: PPointer): FT_Error; cdecl;
    FSetVarDesignCoords: function(Face: PFT_Face; NumCoords: FT_UInt; Coords: PFT_DesignCoord): FT_Error; cdecl;
    FDoneMMVar: procedure(Lib: PFT_Library; MMVar: Pointer); cdecl;
    FHarfBuzzReady: Boolean;
    FHarfBuzzShapingReady: Boolean;
    FHarfBuzzVer: string;
    FHarfBuzzLib: TLibHandle;
    FHbBufCreate: function: Pointer; cdecl;
    FHbBufDestroy: procedure(Buf: Pointer); cdecl;
    FHbBufAddUtf8: procedure(Buf: Pointer; const Text: PAnsiChar; TextLen: cint; ItemOffset: cuint; ItemLen: cint); cdecl;
    FHbBufSetDir: procedure(Buf: Pointer; Dir: cint); cdecl;
    FHbBufGuessSeg: procedure(Buf: Pointer); cdecl;
    FHbFtFontCreate: function(Face: PFT_Face; DestroyCb: Pointer): Pointer; cdecl;
    FHbFtFontChanged: procedure(Font: Pointer); cdecl;
    FHbFontSetVariations: procedure(Font: Pointer; Variations: Pointer; Count: cuint); cdecl;
    FHbFontDestroy: procedure(Font: Pointer); cdecl;
    FHbShape: procedure(Font, Buf, Features: Pointer; NumFeatures: cuint); cdecl;
    FHbBufGetInfos: function(Buf: Pointer; out Len: cuint): PHbGlyphInfo; cdecl;
    FHbBufGetPositions: function(Buf: Pointer; out Len: cuint): PHbGlyphPosition; cdecl;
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
    function FindGlyph(CP: LongWord; PxSize, WeightKey, OpszKey: Word; IsMono, IsBold, IsGlyphId: Boolean): Integer;
    function ResolveOpszPx(const Style: TLuniTextStyle): Single;
    function GlyphWeightKey(const Style: TLuniTextStyle): Word;
    function GlyphOpszKey(const Style: TLuniTextStyle): Word;
    procedure SyncHbVariations(HbFont: Pointer; const Style: TLuniTextStyle);
    procedure EnsureVarDefaultsLoaded;
    procedure ApplyVarStyle(Face: PFT_Face; const Style: TLuniTextStyle);
    procedure PrepareFace(Face: PFT_Face; const Style: TLuniTextStyle; PxSize: Integer);
    procedure DetectVariableSans;
    procedure ResetVarState;
    function RasterizeGlyph(CP: LongWord; const Style: TLuniTextStyle; Scale: Single): Integer;
    function RasterizeGlyphById(GlyphId: LongWord; const Style: TLuniTextStyle; Scale: Single): Integer;
  public
    constructor Create;
    destructor Destroy; override;
    function GlyphAdvance(CP: LongWord; const Style: TLuniTextStyle; Scale: Single): Single;
    function MeasureText(const Text: string; const Style: TLuniTextStyle; MaxWidth: Single = -1.0): TTextLayoutResult;
    function LayoutPositioned(const Text: string; const Style: TLuniTextStyle;
      Scale: Single; MaxWidth: Single = -1.0): TPositionedText;
    function LayoutRichSpans(const Spans: array of TRichTextSpan; Scale: Single): TPositionedRichText;
    function CaretOffsetAtX(const Text: string; const Style: TLuniTextStyle; TargetX: Single; Scale: Single = 1.0): Integer;
    function GetGlyph(Idx: Integer): TGlyphEntry;
    function GlyphCount: Integer;
    function SampleAtlasR8(X, Y: Integer): Byte;
    procedure SetFontPaths(const SansPath, BoldPath, MonoPath: string);
    property FreeTypeReady: Boolean read FFtReady;
    property HasHarfBuzz: Boolean read FHarfBuzzReady;
    property HarfBuzzShapingReady: Boolean read FHarfBuzzShapingReady;
    property HarfBuzzVersion: string read FHarfBuzzVer;
    property AtlasR8: TBytes read FAtlasR8;
  end;

function RichSpan(const Text: string; const Style: TLuniTextStyle; const Color: TColorLuni;
  Underline: Boolean = False): TRichTextSpan;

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
type
  THbVersionStringFn = function: PAnsiChar; cdecl;
var
  SansPath, MonoPath, BoldPath: string;
  HbVerFn: Pointer;
begin
  inherited Create;
  FShelves := TShelves.Create(GLYPH_ATLAS_SIZE);
  SetLength(FAtlasR8, GLYPH_ATLAS_SIZE * GLYPH_ATLAS_SIZE);
  FillChar(FAtlasR8[0], Length(FAtlasR8), 0);
  SetLength(FGlyphs, 0);

  FFtReady := False;
  FFtDynLib := NilHandle;
  FFtLoadGlyph := nil;
  FHarfBuzzReady := False;
  FHarfBuzzShapingReady := False;
  FHarfBuzzVer := '';
  FHarfBuzzLib := NilHandle;
  FFtLib := nil;
  FSansFace := nil;
  FMonoFace := nil;
  FBoldFace := nil;
  FVarApiReady := False;
  FSansVariable := False;
  FVarDefaultsReady := False;
  FVarAxisCount := 0;
  FVarWghtAxisIdx := -1;

  FHarfBuzzLib := LoadLibrary('libharfbuzz.so.0');
  if FHarfBuzzLib <> NilHandle then
  begin
    FHarfBuzzReady := True;
    HbVerFn := GetProcedureAddress(FHarfBuzzLib, 'hb_version_string');
    if HbVerFn <> nil then
      FHarfBuzzVer := string(THbVersionStringFn(HbVerFn)());
    Pointer(FHbBufCreate) := GetProcedureAddress(FHarfBuzzLib, 'hb_buffer_create');
    Pointer(FHbBufDestroy) := GetProcedureAddress(FHarfBuzzLib, 'hb_buffer_destroy');
    Pointer(FHbBufAddUtf8) := GetProcedureAddress(FHarfBuzzLib, 'hb_buffer_add_utf8');
    Pointer(FHbBufSetDir) := GetProcedureAddress(FHarfBuzzLib, 'hb_buffer_set_direction');
    Pointer(FHbBufGuessSeg) := GetProcedureAddress(FHarfBuzzLib, 'hb_buffer_guess_segment_properties');
    Pointer(FHbFtFontCreate) := GetProcedureAddress(FHarfBuzzLib, 'hb_ft_font_create');
    Pointer(FHbFtFontChanged) := GetProcedureAddress(FHarfBuzzLib, 'hb_ft_font_changed');
    Pointer(FHbFontSetVariations) := GetProcedureAddress(FHarfBuzzLib, 'hb_font_set_variations');
    Pointer(FHbFontDestroy) := GetProcedureAddress(FHarfBuzzLib, 'hb_font_destroy');
    Pointer(FHbShape) := GetProcedureAddress(FHarfBuzzLib, 'hb_shape');
    Pointer(FHbBufGetInfos) := GetProcedureAddress(FHarfBuzzLib, 'hb_buffer_get_glyph_infos');
    Pointer(FHbBufGetPositions) := GetProcedureAddress(FHarfBuzzLib, 'hb_buffer_get_glyph_positions');
  end;

  FFtDynLib := LoadLibrary('libfreetype.so.6');
  if FFtDynLib <> NilHandle then
  begin
    Pointer(FFtLoadGlyph) := GetProcedureAddress(FFtDynLib, 'FT_Load_Glyph');
    Pointer(FGetMMVar) := GetProcedureAddress(FFtDynLib, 'FT_Get_MM_Var');
    Pointer(FSetVarDesignCoords) := GetProcedureAddress(FFtDynLib, 'FT_Set_Var_Design_Coordinates');
    Pointer(FDoneMMVar) := GetProcedureAddress(FFtDynLib, 'FT_Done_MM_Var');
    FVarApiReady := Assigned(FGetMMVar) and Assigned(FSetVarDesignCoords) and Assigned(FDoneMMVar);
  end;

  FHarfBuzzShapingReady := FHarfBuzzReady and Assigned(FFtLoadGlyph) and
    Assigned(FHbBufCreate) and Assigned(FHbBufDestroy) and Assigned(FHbBufAddUtf8) and
    Assigned(FHbBufSetDir) and Assigned(FHbBufGuessSeg) and Assigned(FHbFtFontCreate) and
    Assigned(FHbFontDestroy) and Assigned(FHbShape) and Assigned(FHbBufGetInfos) and
    Assigned(FHbBufGetPositions);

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
  if FFtDynLib <> NilHandle then
  begin
    UnloadLibrary(FFtDynLib);
    FFtDynLib := NilHandle;
  end;
  if FHarfBuzzLib <> NilHandle then
  begin
    UnloadLibrary(FHarfBuzzLib);
    FHarfBuzzLib := NilHandle;
  end;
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

procedure TLuniTextSystem.SetFontPaths(const SansPath, BoldPath, MonoPath: string);
begin
  if FFtLib = nil then Exit;
  { Drop cached glyphs/atlas; leave prior FT faces allocated (kit-gallery one-shot swap). }
  FSansFace := nil;
  FBoldFace := nil;
  FMonoFace := nil;
  SetLength(FGlyphs, 0);
  FillChar(FAtlasR8[0], Length(FAtlasR8), 0);
  FShelves.Free;
  FShelves := TShelves.Create(GLYPH_ATLAS_SIZE);
  if SansPath <> '' then
    FSansFace := LoadFace(SansPath);
  if BoldPath <> '' then
    FBoldFace := LoadFace(BoldPath)
  else if SansPath <> '' then
    FBoldFace := LoadFace(SansPath);
  if MonoPath <> '' then
    FMonoFace := LoadFace(MonoPath);
  FFtReady := FSansFace <> nil;
  ResetVarState;
  DetectVariableSans;
  EnsureVarDefaultsLoaded;
end;

procedure TLuniTextSystem.ResetVarState;
begin
  FVarDefaultsReady := False;
  FVarAxisCount := 0;
  FVarWghtAxisIdx := -1;
  FVarOpszAxisIdx := -1;
  FVarWghtMin := 0;
  FVarWghtMax := 0;
  FVarOpszMin := 0;
  FVarOpszMax := 0;
  FVarStyleFace := nil;
  FVarStyleWeight := -1.0;
  FVarStyleSize := -1.0;
  SetLength(FVarDefaults, 0);
end;

procedure TLuniTextSystem.DetectVariableSans;
begin
  FSansVariable := FVarApiReady and (FSansFace <> nil) and
    ((FSansFace^.face_flags and FT_FACE_FLAG_MULTIPLE_MASTERS) <> 0);
end;

procedure TLuniTextSystem.EnsureVarDefaultsLoaded;
var
  MMVar: PFT_MM_VarC;
  MMVarHeap: Pointer;
  I: Integer;
  Ax: PFT_Var_AxisC;
begin
  if FVarDefaultsReady or not FSansVariable or (FSansFace = nil) then Exit;
  if not Assigned(FGetMMVar) or not Assigned(FDoneMMVar) then Exit;
  MMVarHeap := nil;
  if FGetMMVar(FSansFace, @MMVarHeap) <> 0 then Exit;
  MMVar := PFT_MM_VarC(MMVarHeap);
  try
    if (MMVar = nil) or (MMVar^.num_axis = 0) or (MMVar^.num_axis > 16) or (MMVar^.axis = nil) then
      Exit;
    FVarAxisCount := Integer(MMVar^.num_axis);
    SetLength(FVarDefaults, FVarAxisCount);
    Ax := MMVar^.axis;
    FVarWghtAxisIdx := -1;
    FVarOpszAxisIdx := -1;
    for I := 0 to FVarAxisCount - 1 do
    begin
      FVarDefaults[I] := (Ax + I)^.def;
      if (Ax + I)^.tag = FT_TAG_WGHT then
      begin
        FVarWghtAxisIdx := I;
        FVarWghtMin := (Ax + I)^.minimum;
        FVarWghtMax := (Ax + I)^.maximum;
      end
      else if (Ax + I)^.tag = FT_TAG_OPSZ then
      begin
        FVarOpszAxisIdx := I;
        FVarOpszMin := (Ax + I)^.minimum;
        FVarOpszMax := (Ax + I)^.maximum;
      end;
    end;
    FVarDefaultsReady := True;
  finally
    FDoneMMVar(FFtLib, MMVarHeap);
  end;
end;

function TLuniTextSystem.ResolveOpszPx(const Style: TLuniTextStyle): Single;
begin
  case Style.OpticalSize of
    losAuto:
      if Style.Size > 0.0 then
        Result := Style.Size
      else
        Result := -1.0;
    losFixed:
      if Style.OpticalSizeFixed > 0.0 then
        Result := Style.OpticalSizeFixed
      else
        Result := -1.0;
  else
    Result := -1.0;
  end;
end;

function TLuniTextSystem.GlyphWeightKey(const Style: TLuniTextStyle): Word;
begin
  if FSansVariable and not (Style.Family in [lfMono, lfSystemMono]) then
    Result := Word(Round(Style.Weight))
  else if Style.Weight >= 550.0 then
    Result := 700
  else
    Result := 400;
end;

function TLuniTextSystem.GlyphOpszKey(const Style: TLuniTextStyle): Word;
var
  Opsz: Single;
begin
  Opsz := ResolveOpszPx(Style);
  if (Opsz > 0.0) and FSansVariable and not (Style.Family in [lfMono, lfSystemMono]) then
    Result := Word(Round(Opsz * 10.0))
  else
    Result := 0;
end;

procedure TLuniTextSystem.SyncHbVariations(HbFont: Pointer; const Style: TLuniTextStyle);
var
  Vars: array[0..1] of THbVariation;
  Opsz,   DefWght, DefOpsz: Single;
  N: cuint;
begin
  if (HbFont = nil) or not FSansVariable or not FVarDefaultsReady or
     (Style.Family in [lfMono, lfSystemMono]) then
    Exit;
  if not Assigned(FHbFontSetVariations) then Exit;
  N := 0;
  DefWght := FVarDefaults[FVarWghtAxisIdx] / 65536.0;
  if (FVarWghtAxisIdx >= 0) and (Abs(Style.Weight - DefWght) >= 0.25) then
  begin
    Vars[N].Tag := cuint32(FT_TAG_WGHT);
    Vars[N].Value := Style.Weight;
    Inc(N);
  end;
  Opsz := ResolveOpszPx(Style);
  DefOpsz := FVarDefaults[FVarOpszAxisIdx] / 65536.0;
  if (FVarOpszAxisIdx >= 0) and (Opsz > 0.0) and (Abs(Opsz - DefOpsz) >= 0.05) then
  begin
    Vars[N].Tag := cuint32(FT_TAG_OPSZ);
    Vars[N].Value := Opsz;
    Inc(N);
  end;
  if N = 0 then Exit;
  FHbFontSetVariations(HbFont, @Vars[0], N);
  if Assigned(FHbFtFontChanged) then
    FHbFtFontChanged(HbFont);
end;

procedure TLuniTextSystem.ApplyVarStyle(Face: PFT_Face; const Style: TLuniTextStyle);
var
  Coords: array of FT_DesignCoord;
  Want: FT_DesignCoord;
  Opsz: Single;
  NeedWght, NeedOpsz: Boolean;
begin
  if not FSansVariable or not FVarApiReady or (Face <> FSansFace) then Exit;
  Opsz := ResolveOpszPx(Style);
  NeedWght := FVarWghtAxisIdx >= 0;
  if NeedWght and (Abs(Style.Weight - (FVarDefaults[FVarWghtAxisIdx] / 65536.0)) < 0.25) then
    NeedWght := False;
  NeedOpsz := (FVarOpszAxisIdx >= 0) and (Opsz > 0.0);
  if NeedOpsz and (Abs(Opsz - (FVarDefaults[FVarOpszAxisIdx] / 65536.0)) < 0.05) then
    NeedOpsz := False;
  if not NeedWght and not NeedOpsz then Exit;
  if (FVarStyleFace = Face) and (Abs(FVarStyleWeight - Style.Weight) < 0.25) and
     ((Opsz < 0.0) or (Abs(FVarStyleSize - Opsz) < 0.05)) then
    Exit;
  if not Assigned(FSetVarDesignCoords) or not FVarDefaultsReady or (FVarAxisCount = 0) then Exit;
  Coords := Copy(FVarDefaults, 0, FVarAxisCount);
  if FVarWghtAxisIdx >= 0 then
  begin
    Want := Round(Style.Weight * 65536.0);
    if Want < FVarWghtMin then Want := FVarWghtMin;
    if Want > FVarWghtMax then Want := FVarWghtMax;
    Coords[FVarWghtAxisIdx] := Want;
  end;
  if (FVarOpszAxisIdx >= 0) and (Opsz > 0.0) then
  begin
    { Rune shape.rs variations(): OpticalSize::Auto -> opsz = font size (not axis min). }
    Want := Round(Opsz * 65536.0);
    if Want > FVarOpszMax then Want := FVarOpszMax;
    Coords[FVarOpszAxisIdx] := Want;
  end;
  if FSetVarDesignCoords(Face, FT_UInt(FVarAxisCount), @Coords[0]) = 0 then
  begin
    FVarStyleFace := Face;
    FVarStyleWeight := Style.Weight;
    if Opsz > 0.0 then
      FVarStyleSize := Opsz
    else
      FVarStyleSize := Style.Size;
  end;
end;

procedure TLuniTextSystem.PrepareFace(Face: PFT_Face; const Style: TLuniTextStyle; PxSize: Integer);
begin
  { Design coords are applied via HarfBuzz in LayoutPositioned (Rune/parley path). }
  if not FHarfBuzzShapingReady then
    ApplyVarStyle(Face, Style);
  FT_Set_Pixel_Sizes(Face, 0, PxSize);
end;

function TLuniTextSystem.SelectFace(const Style: TLuniTextStyle): PFT_Face;
begin
  if (Style.Family in [lfMono, lfSystemMono]) and (FMonoFace <> nil) then
    Exit(FMonoFace);
  if FSansVariable and (FSansFace <> nil) then
    Exit(FSansFace);
  if (Style.Weight >= 550.0) and (FBoldFace <> nil) then
    Exit(FBoldFace);
  Result := FSansFace;
end;

function TLuniTextSystem.FindGlyph(CP: LongWord; PxSize, WeightKey, OpszKey: Word;
  IsMono, IsBold, IsGlyphId: Boolean): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FGlyphs) do
    if FGlyphs[I].Valid and (FGlyphs[I].IsGlyphId = IsGlyphId) and (FGlyphs[I].CodePoint = CP) and
       (FGlyphs[I].PixelSize = PxSize) and (FGlyphs[I].FontWeight = WeightKey) and
       (FGlyphs[I].FontOpsz = OpszKey) and (FGlyphs[I].IsMono = IsMono) and
       (FGlyphs[I].IsBold = IsBold) then
      Exit(I);
  Result := -1;
end;

function TLuniTextSystem.RasterizeGlyph(CP: LongWord; const Style: TLuniTextStyle; Scale: Single): Integer;
var
  Face: PFT_Face;
  PxSize, WKey, OKey: Word;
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
  WKey := GlyphWeightKey(Style);
  OKey := GlyphOpszKey(Style);

  Idx := FindGlyph(CP, PxSize, WKey, OKey, IsMono, IsBold, False);
  if Idx >= 0 then Exit(Idx);

  Face := SelectFace(Style);
  if (not FFtReady) or (Face = nil) then
  begin
    { Fallback entry without FreeType }
    Entry := Default(TGlyphEntry);
    Entry.Valid := True;
    Entry.IsGlyphId := False;
    Entry.CodePoint := CP;
    Entry.PixelSize := PxSize;
    Entry.FontWeight := WKey;
    Entry.FontOpsz := OKey;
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

  PrepareFace(Face, Style, PxSize);
  if FT_Load_Char(Face, CP, FT_LOAD_RENDER) <> 0 then
    Exit(-1);

  Slot := Face^.glyph;
  BW := Slot^.bitmap.width;
  BH := Slot^.bitmap.rows;
  Pitch := Abs(Slot^.bitmap.pitch);
  SrcBuf := PByte(Slot^.bitmap.buffer);

  Entry := Default(TGlyphEntry);
  Entry.Valid := True;
  Entry.IsGlyphId := False;
  Entry.CodePoint := CP;
  Entry.PixelSize := PxSize;
  Entry.FontWeight := WKey;
  Entry.FontOpsz := OKey;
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

function TLuniTextSystem.RasterizeGlyphById(GlyphId: LongWord; const Style: TLuniTextStyle; Scale: Single): Integer;
var
  Face: PFT_Face;
  PxSize, WKey, OKey: Word;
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
  WKey := GlyphWeightKey(Style);
  OKey := GlyphOpszKey(Style);

  Idx := FindGlyph(GlyphId, PxSize, WKey, OKey, IsMono, IsBold, True);
  if Idx >= 0 then Exit(Idx);

  Face := SelectFace(Style);
  if (not FFtReady) or (Face = nil) or (not Assigned(FFtLoadGlyph)) then
    Exit(-1);

  PrepareFace(Face, Style, PxSize);
  if FFtLoadGlyph(Face, cuint(GlyphId), FT_LOAD_RENDER) <> 0 then
    Exit(-1);

  Slot := Face^.glyph;
  BW := Slot^.bitmap.width;
  BH := Slot^.bitmap.rows;
  Pitch := Abs(Slot^.bitmap.pitch);
  SrcBuf := PByte(Slot^.bitmap.buffer);

  Entry := Default(TGlyphEntry);
  Entry.Valid := True;
  Entry.IsGlyphId := True;
  Entry.CodePoint := GlyphId;
  Entry.PixelSize := PxSize;
  Entry.FontWeight := WKey;
  Entry.FontOpsz := OKey;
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
const
  HB_DIR_LTR = 4;
  HB_DIR_RTL = 5;
var
  Layout: TTextLayoutResult;
  LIdx, PosIdx, GCount, K: Integer;
  CP: LongWord;
  GIdx, HbDir: Integer;
  CursorX, CursorY, BaselineY, LH, AscentPx: Single;
  Face: PFT_Face;
  Entry: TGlyphEntry;
  HbBuf, HbFont: Pointer;
  HbLen: cuint;
  Infos: PHbGlyphInfo;
  Posns: PHbGlyphPosition;
  LineStr: string;
  HasStrong: Boolean;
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
  if FHarfBuzzShapingReady and FFtReady and (Face <> nil) then
  begin
    HbFont := FHbFtFontCreate(Face, nil);
    if HbFont <> nil then
    try
      SyncHbVariations(HbFont, Style);
      PrepareFace(Face, Style, Max(6, Round(Style.Size * Scale)));
      for LIdx := 0 to High(Layout.Lines) do
      begin
        LineStr := Layout.Lines[LIdx].Text;
        if LineStr = '' then Continue;
        CursorX := 0.0;
        CursorY := 0.0;
        BaselineY := LIdx * LH + (LH - Style.Size * Scale) * 0.5 + AscentPx;
        HbBuf := FHbBufCreate();
        if HbBuf <> nil then
        try
          FHbBufAddUtf8(HbBuf, PAnsiChar(AnsiString(LineStr)), Length(LineStr), 0, Length(LineStr));
          if FirstStrongDirection(LineStr, False, HasStrong) = ldRtl then
            HbDir := HB_DIR_RTL
          else
            HbDir := HB_DIR_LTR;
          FHbBufSetDir(HbBuf, HbDir);
          FHbBufGuessSeg(HbBuf);
          FHbShape(HbFont, HbBuf, nil, 0);
          HbLen := 0;
          Infos := FHbBufGetInfos(HbBuf, HbLen);
          Posns := FHbBufGetPositions(HbBuf, HbLen);
          for K := 0 to Integer(HbLen) - 1 do
          begin
            GIdx := RasterizeGlyphById(Infos[K].CodePoint, Style, Scale);
            if GIdx >= 0 then
            begin
              Entry := FGlyphs[GIdx];
              if (Entry.Width > 0) and (Entry.Height > 0) then
              begin
                SetLength(Result.Glyphs, GCount + 1);
                Result.Glyphs[GCount].EntryIdx := GIdx;
                Result.Glyphs[GCount].CodePoint := Infos[K].CodePoint;
                Result.Glyphs[GCount].X := CursorX + (Posns[K].XOffset / 64.0) + Entry.BearingX;
                Result.Glyphs[GCount].Y := BaselineY - (Posns[K].YOffset / 64.0) - Entry.BearingY;
                Result.Glyphs[GCount].W := Entry.Width;
                Result.Glyphs[GCount].H := Entry.Height;
                Inc(GCount);
              end;
              CursorX := CursorX + (Posns[K].XAdvance / 64.0) + Style.Tracking * Scale;
              CursorY := CursorY + (Posns[K].YAdvance / 64.0);
            end
            else
              CursorX := CursorX + Style.Size * 0.56 * Scale;
          end;
        finally
          FHbBufDestroy(HbBuf);
        end;
      end;
      Exit;
    finally
      FHbFontDestroy(HbFont);
    end;
  end;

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

function TLuniTextSystem.CaretOffsetAtX(const Text: string; const Style: TLuniTextStyle;
  TargetX: Single; Scale: Single): Integer;
var
  PosIdx, PrevIdx: Integer;
  CP: LongWord;
  CurX, Adv, MidX: Single;
begin
  Result := 0;
  if (Text = '') or (TargetX <= 0.0) then Exit(0);
  CurX := 0.0;
  PosIdx := 1;
  while PosIdx <= Length(Text) do
  begin
    PrevIdx := PosIdx - 1;
    if not NextUtf8CodePoint(Text, PosIdx, CP) then Break;
    Adv := GlyphAdvance(CP, Style, Scale);
    MidX := CurX + Adv * 0.5;
    if TargetX < MidX then
      Exit(PrevIdx);
    CurX := CurX + Adv;
    Result := PosIdx - 1;
  end;
end;

function RichSpan(const Text: string; const Style: TLuniTextStyle; const Color: TColorLuni;
  Underline: Boolean): TRichTextSpan;
begin
  Result.Text := Text;
  Result.Style := Style;
  Result.Color := Color;
  Result.Underline := Underline;
end;

function TLuniTextSystem.LayoutRichSpans(const Spans: array of TRichTextSpan;
  Scale: Single): TPositionedRichText;
var
  I, K, GCount: Integer;
  CurX, MaxH: Single;
  Part: TPositionedText;
begin
  Result := Default(TPositionedRichText);
  CurX := 0.0;
  MaxH := 0.0;
  GCount := 0;
  for I := 0 to High(Spans) do
  begin
    if Spans[I].Text = '' then Continue;
    Part := LayoutPositioned(Spans[I].Text, Spans[I].Style, Scale, -1.0);
    for K := 0 to High(Part.Glyphs) do
    begin
      SetLength(Result.Glyphs, GCount + 1);
      Result.Glyphs[GCount].Glyph := Part.Glyphs[K];
      Result.Glyphs[GCount].Glyph.X := Result.Glyphs[GCount].Glyph.X + CurX;
      Result.Glyphs[GCount].Color := Spans[I].Color;
      Result.Glyphs[GCount].Underline := Spans[I].Underline;
      Inc(GCount);
    end;
    CurX := CurX + Part.Width;
    if Part.Height > MaxH then MaxH := Part.Height;
  end;
  Result.Width := CurX;
  Result.Height := MaxH;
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
