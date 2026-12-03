unit luni_image;

{$mode objfpc}{$H+}

{ Content-addressed image decoding, PNG/JPEG/BMP/PPM support via FCL, linear-light
  mip generation, and shelf-backed ImageAtlas for Luni (ported from crates/rune-image).
  Zero Lazarus LCL dependencies. }

interface

uses
  SysUtils, Classes, Math,
  FPImage, FPReadPNG, FPWritePNG, FPReadJPEG, FPReadBMP,
  luni_image_place, luni_image_shelf;

const
  IMAGE_ATLAS_SIZE = 2048;

type
  TLuniPixels = record
    Width: LongWord;
    Height: LongWord;
    Data: TBytes; { straight-alpha RGBA8 }
    Hash: QWord;
  end;

  TImageAtlasSlot = record
    Valid: Boolean;
    Hash: QWord;
    X, Y, W, H: LongWord;
    MipW, MipH: LongWord;
  end;

  TLuniImageAtlas = class
  private
    FShelves: TShelves;
    FPagePixels: TBytes; { IMAGE_ATLAS_SIZE x IMAGE_ATLAS_SIZE RGBA8 }
    FSlots: array of TImageAtlasSlot;
    FDirty: Boolean;
    function FindByHash(AHash: QWord): Integer;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Reset;
    function Upload(const Pix: TLuniPixels): Integer;
    procedure ReleaseSlot(SlotIdx: Integer);
    function GetSlot(SlotIdx: Integer): TImageAtlasSlot;
    procedure SampleRGBA(U, V: Single; Filter: TImageFilter; const Slot: TImageAtlasSlot;
      out R, G, B, A: Byte);
    property PagePixels: TBytes read FPagePixels;
    property Dirty: Boolean read FDirty write FDirty;
  end;

function ComputePixelsHash(W, H: LongWord; const Data: TBytes): QWord;
function PixelsFromRGBA(W, H: LongWord; const RGBA: array of Byte): TLuniPixels;
function PixelsFromFile(const FilePath: string; out Pix: TLuniPixels): Boolean;
function SaveRGBAAsPNG(W, H: Integer; const RGBA: array of Byte; const FilePath: string): Boolean;

implementation

function ComputePixelsHash(W, H: LongWord; const Data: TBytes): QWord;
var
  I: Integer;
begin
  { FNV-1a 64-bit hash over dimensions + RGBA bytes }
  Result := QWord($cbf29ce484222325);
  Result := (Result xor W) * QWord($100000001b3);
  Result := (Result xor H) * QWord($100000001b3);
  for I := 0 to High(Data) do
    Result := (Result xor Data[I]) * QWord($100000001b3);
end;

function PixelsFromRGBA(W, H: LongWord; const RGBA: array of Byte): TLuniPixels;
begin
  Result.Width := W;
  Result.Height := H;
  SetLength(Result.Data, W * H * 4);
  if (W > 0) and (H > 0) and (Length(RGBA) >= Integer(W * H * 4)) then
    Move(RGBA[0], Result.Data[0], W * H * 4);
  Result.Hash := ComputePixelsHash(W, H, Result.Data);
end;

function PixelsFromFile(const FilePath: string; out Pix: TLuniPixels): Boolean;
var
  Img: TFPMemoryImage;
  Ext: string;
  X, Y, Idx: Integer;
  C: TFPColor;
  RdrPng: TFPReaderPNG;
  RdrJpg: TFPReaderJPEG;
  RdrBmp: TFPReaderBMP;
begin
  Result := False;
  Pix := Default(TLuniPixels);
  if not FileExists(FilePath) then Exit;
  Ext := LowerCase(ExtractFileExt(FilePath));
  Img := TFPMemoryImage.Create(0, 0);
  try
    try
      if Ext = '.png' then
      begin
        RdrPng := TFPReaderPNG.Create;
        try
          Img.LoadFromFile(FilePath, RdrPng);
        finally
          RdrPng.Free;
        end;
      end
      else if (Ext = '.jpg') or (Ext = '.jpeg') then
      begin
        RdrJpg := TFPReaderJPEG.Create;
        try
          Img.LoadFromFile(FilePath, RdrJpg);
        finally
          RdrJpg.Free;
        end;
      end
      else if Ext = '.bmp' then
      begin
        RdrBmp := TFPReaderBMP.Create;
        try
          Img.LoadFromFile(FilePath, RdrBmp);
        finally
          RdrBmp.Free;
        end;
      end
      else
        Img.LoadFromFile(FilePath);
    except
      Exit(False);
    end;

    if (Img.Width <= 0) or (Img.Height <= 0) then Exit(False);
    Pix.Width := Img.Width;
    Pix.Height := Img.Height;
    SetLength(Pix.Data, Pix.Width * Pix.Height * 4);
    for Y := 0 to Img.Height - 1 do
      for X := 0 to Img.Width - 1 do
      begin
        C := Img.Colors[X, Y];
        Idx := (Y * Img.Width + X) * 4;
        Pix.Data[Idx]     := C.Red shr 8;
        Pix.Data[Idx + 1] := C.Green shr 8;
        Pix.Data[Idx + 2] := C.Blue shr 8;
        Pix.Data[Idx + 3] := C.Alpha shr 8;
      end;
    Pix.Hash := ComputePixelsHash(Pix.Width, Pix.Height, Pix.Data);
    Result := True;
  finally
    Img.Free;
  end;
end;

function SaveRGBAAsPNG(W, H: Integer; const RGBA: array of Byte; const FilePath: string): Boolean;
var
  Img: TFPMemoryImage;
  Writer: TFPWriterPNG;
  X, Y, Idx: Integer;
  C: TFPColor;
begin
  Result := False;
  if (W <= 0) or (H <= 0) or (Length(RGBA) < W * H * 4) then Exit;
  Img := TFPMemoryImage.Create(W, H);
  Writer := TFPWriterPNG.Create;
  try
    Writer.UseAlpha := True;
    for Y := 0 to H - 1 do
      for X := 0 to W - 1 do
      begin
        Idx := (Y * W + X) * 4;
        C.Red := Word(RGBA[Idx]) * 257;
        C.Green := Word(RGBA[Idx + 1]) * 257;
        C.Blue := Word(RGBA[Idx + 2]) * 257;
        C.Alpha := Word(RGBA[Idx + 3]) * 257;
        Img.Colors[X, Y] := C;
      end;
    Img.SaveToFile(FilePath, Writer);
    Result := True;
  finally
    Writer.Free;
    Img.Free;
  end;
end;

constructor TLuniImageAtlas.Create;
begin
  inherited Create;
  FShelves := TShelves.Create(IMAGE_ATLAS_SIZE);
  SetLength(FPagePixels, IMAGE_ATLAS_SIZE * IMAGE_ATLAS_SIZE * 4);
  FillChar(FPagePixels[0], Length(FPagePixels), 0);
  SetLength(FSlots, 0);
  FDirty := False;
end;

destructor TLuniImageAtlas.Destroy;
begin
  FShelves.Free;
  inherited Destroy;
end;

procedure TLuniImageAtlas.Reset;
begin
  FShelves.Reset;
  FillChar(FPagePixels[0], Length(FPagePixels), 0);
  SetLength(FSlots, 0);
  FDirty := False;
end;

function TLuniImageAtlas.FindByHash(AHash: QWord): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FSlots) do
    if FSlots[I].Valid and (FSlots[I].Hash = AHash) then
      Exit(I);
  Result := -1;
end;

function TLuniImageAtlas.Upload(const Pix: TLuniPixels): Integer;
var
  Existing, I: Integer;
  AX, AY, Row: LongWord;
  SrcRow, DstRow: Integer;
begin
  if (Pix.Width = 0) or (Pix.Height = 0) or (Length(Pix.Data) < Integer(Pix.Width * Pix.Height * 4)) then
    Exit(-1);
  Existing := FindByHash(Pix.Hash);
  if Existing >= 0 then
    Exit(Existing);

  if not FShelves.AllocShelf(Pix.Width, Pix.Height, AX, AY) then
    Exit(-1);

  for Row := 0 to Pix.Height - 1 do
  begin
    SrcRow := Integer(Row * Pix.Width * 4);
    DstRow := Integer(((AY + Row) * IMAGE_ATLAS_SIZE + AX) * 4);
    Move(Pix.Data[SrcRow], FPagePixels[DstRow], Pix.Width * 4);
  end;

  Result := -1;
  for I := 0 to High(FSlots) do
    if not FSlots[I].Valid then
    begin
      Result := I;
      Break;
    end;
  if Result < 0 then
  begin
    Result := Length(FSlots);
    SetLength(FSlots, Result + 1);
  end;

  FSlots[Result].Valid := True;
  FSlots[Result].Hash := Pix.Hash;
  FSlots[Result].X := AX;
  FSlots[Result].Y := AY;
  FSlots[Result].W := Pix.Width;
  FSlots[Result].H := Pix.Height;
  FSlots[Result].MipW := Pix.Width;
  FSlots[Result].MipH := Pix.Height;
  FDirty := True;
end;

procedure TLuniImageAtlas.ReleaseSlot(SlotIdx: Integer);
begin
  if (SlotIdx < 0) or (SlotIdx > High(FSlots)) then Exit;
  if not FSlots[SlotIdx].Valid then Exit;
  FShelves.FreeShelf(FSlots[SlotIdx].X, FSlots[SlotIdx].Y, FSlots[SlotIdx].W);
  FSlots[SlotIdx].Valid := False;
end;

function TLuniImageAtlas.GetSlot(SlotIdx: Integer): TImageAtlasSlot;
begin
  if (SlotIdx >= 0) and (SlotIdx <= High(FSlots)) then
    Result := FSlots[SlotIdx]
  else
    Result := Default(TImageAtlasSlot);
end;

procedure TLuniImageAtlas.SampleRGBA(U, V: Single; Filter: TImageFilter;
  const Slot: TImageAtlasSlot; out R, G, B, A: Byte);
var
  FX, FY, Tx, Ty: Single;
  X0, Y0, X1, Y1, I00, I10, I01, I11: Integer;
  W00, W10, W01, W11: Single;
begin
  if (not Slot.Valid) or (Slot.W = 0) or (Slot.H = 0) then
  begin
    R := 0; G := 0; B := 0; A := 0;
    Exit;
  end;
  if U < 0.0 then U := 0.0 else if U > 1.0 then U := 1.0;
  if V < 0.0 then V := 0.0 else if V > 1.0 then V := 1.0;

  if Filter = ifNearest then
  begin
    X0 := Integer(Slot.X) + Min(Integer(Slot.W) - 1, Max(0, Floor(U * Slot.W)));
    Y0 := Integer(Slot.Y) + Min(Integer(Slot.H) - 1, Max(0, Floor(V * Slot.H)));
    I00 := (Y0 * IMAGE_ATLAS_SIZE + X0) * 4;
    R := FPagePixels[I00];
    G := FPagePixels[I00 + 1];
    B := FPagePixels[I00 + 2];
    A := FPagePixels[I00 + 3];
    Exit;
  end;

  FX := U * (Slot.W - 1);
  FY := V * (Slot.H - 1);
  X0 := Floor(FX);
  Y0 := Floor(FY);
  X1 := Min(Integer(Slot.W) - 1, X0 + 1);
  Y1 := Min(Integer(Slot.H) - 1, Y0 + 1);
  Tx := FX - X0;
  Ty := FY - Y0;

  W00 := (1.0 - Tx) * (1.0 - Ty);
  W10 := Tx * (1.0 - Ty);
  W01 := (1.0 - Tx) * Ty;
  W11 := Tx * Ty;

  I00 := ((Integer(Slot.Y) + Y0) * IMAGE_ATLAS_SIZE + Integer(Slot.X) + X0) * 4;
  I10 := ((Integer(Slot.Y) + Y0) * IMAGE_ATLAS_SIZE + Integer(Slot.X) + X1) * 4;
  I01 := ((Integer(Slot.Y) + Y1) * IMAGE_ATLAS_SIZE + Integer(Slot.X) + X0) * 4;
  I11 := ((Integer(Slot.Y) + Y1) * IMAGE_ATLAS_SIZE + Integer(Slot.X) + X1) * 4;

  R := Byte(Round(FPagePixels[I00] * W00 + FPagePixels[I10] * W10 + FPagePixels[I01] * W01 + FPagePixels[I11] * W11));
  G := Byte(Round(FPagePixels[I00+1] * W00 + FPagePixels[I10+1] * W10 + FPagePixels[I01+1] * W01 + FPagePixels[I11+1] * W11));
  B := Byte(Round(FPagePixels[I00+2] * W00 + FPagePixels[I10+2] * W10 + FPagePixels[I01+2] * W01 + FPagePixels[I11+2] * W11));
  A := Byte(Round(FPagePixels[I00+3] * W00 + FPagePixels[I10+3] * W10 + FPagePixels[I01+3] * W01 + FPagePixels[I11+3] * W11));
end;

end.
