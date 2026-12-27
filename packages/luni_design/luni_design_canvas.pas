unit luni_design_canvas;

{$mode objfpc}{$H+}

{ LCL design surface: drag, resize (8 handles), grid snap for TLuni* controls. Spec 11 P2. }

interface

uses
  Classes, SysUtils, Math, Types, Forms, Controls, Graphics, ExtCtrls, Dialogs, ComponentEditors,
  luni_component_base, luni_form, luni_panel, luni_button, luni_label, luni_edit_control,
  luni_fm_stream;

procedure ShowLuniDesignCanvas(AForm: TLuniForm; ADesigner: TComponentEditorDesigner);

implementation

type
  THandleKind = (hhNone, hhTopLeft, hhTop, hhTopRight, hhRight, hhBottomRight, hhBottom,
    hhBottomLeft, hhLeft);

  { TLuniDesignCanvasForm }
  TLuniDesignCanvasForm = class(TForm)
    PaintBox: TPaintBox;
    procedure FormCreate(Sender: TObject);
    procedure PaintBoxPaint(Sender: TObject);
    procedure PaintBoxMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer);
    procedure PaintBoxMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure PaintBoxMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer);
  private
    FRoot: TLuniForm;
    FDesigner: TComponentEditorDesigner;
    FSelected: TLuniControl;
    FDragKind: (dkNone, dkMove, dkResize);
    FActiveHandle: THandleKind;
    FStartMX, FStartMY: Integer;
    FOrigL, FOrigT, FOrigW, FOrigH: Integer;
    function Snap(V: Integer): Integer;
    function FindControlAt(X, Y: Integer): TLuniControl;
    function HandleAt(C: TLuniControl; X, Y: Integer): THandleKind;
    procedure DrawControl(ACanvas: TCanvas; C: TLuniControl; Selected: Boolean);
    function ControlRect(C: TLuniControl): TRect;
  public
    procedure LoadRoot(AForm: TLuniForm; ADesigner: TComponentEditorDesigner);
  end;

var
  CanvasInstance: TLuniDesignCanvasForm;

procedure ShowLuniDesignCanvas(AForm: TLuniForm; ADesigner: TComponentEditorDesigner);
begin
  if CanvasInstance = nil then
    CanvasInstance := TLuniDesignCanvasForm.Create(nil);
  CanvasInstance.LoadRoot(AForm, ADesigner);
  CanvasInstance.Show;
  CanvasInstance.BringToFront;
end;

function TLuniDesignCanvasForm.Snap(V: Integer): Integer;
begin
  Result := (V + 4) div 8 * 8;
end;

function TLuniDesignCanvasForm.ControlRect(C: TLuniControl): TRect;
begin
  Result := Rect(C.Left, C.Top, C.Left + C.Width, C.Top + C.Height);
end;

procedure TLuniDesignCanvasForm.DrawControl(ACanvas: TCanvas; C: TLuniControl; Selected: Boolean);
var
  R: TRect;
  Cap: string;
  H: Integer;
  HR: TRect;
begin
  if not C.Visible then
    Exit;
  R := ControlRect(C);
  ACanvas.Pen.Color := clNavy;
  if Selected then
    ACanvas.Pen.Width := 2
  else
    ACanvas.Pen.Width := 1;
  ACanvas.Brush.Color := $00E8E8E8;
  ACanvas.Rectangle(R);
  Cap := C.Name;
  if C is TLuniButton then
    Cap := TLuniButton(C).Caption
  else if C is TLuniLabel then
    Cap := TLuniLabel(C).Caption
  else if C is TLuniEdit then
    Cap := TLuniEdit(C).Text;
  ACanvas.Font.Color := clBlack;
  ACanvas.TextRect(R, R.Left + 4, R.Top + 4, Cap);
  if not Selected then
    Exit;
  H := 6;
  HR := Rect(R.Left - H, R.Top - H, R.Left + H, R.Top + H);
  ACanvas.FillRect(HR);
  HR := Rect(R.Right - H, R.Top - H, R.Right + H, R.Top + H);
  ACanvas.FillRect(HR);
  HR := Rect(R.Left - H, R.Bottom - H, R.Left + H, R.Bottom + H);
  ACanvas.FillRect(HR);
  HR := Rect(R.Right - H, R.Bottom - H, R.Right + H, R.Bottom + H);
  ACanvas.FillRect(HR);
end;

function TLuniDesignCanvasForm.FindControlAt(X, Y: Integer): TLuniControl;
var
  I: Integer;
  C: TComponent;
  L: TLuniControl;
  R: TRect;
begin
  Result := nil;
  if FRoot = nil then
    Exit;
  for I := FRoot.ComponentCount - 1 downto 0 do
  begin
    C := FRoot.Components[I];
    if not (C is TLuniControl) or (C = FRoot) then
      Continue;
    if C.Owner <> FRoot then
      Continue;
    L := TLuniControl(C);
    if not L.Visible then
      Continue;
    R := ControlRect(L);
    if PtInRect(R, Point(X, Y)) then
      Exit(L);
  end;
end;

function TLuniDesignCanvasForm.HandleAt(C: TLuniControl; X, Y: Integer): THandleKind;
var
  R: TRect;
  Tolerance: Integer;
begin
  Result := hhNone;
  Tolerance := 8;
  R := ControlRect(C);
  if (Abs(X - R.Left) <= Tolerance) and (Abs(Y - R.Top) <= Tolerance) then Exit(hhTopLeft);
  if (Abs(X - R.Right) <= Tolerance) and (Abs(Y - R.Top) <= Tolerance) then Exit(hhTopRight);
  if (Abs(X - R.Left) <= Tolerance) and (Abs(Y - R.Bottom) <= Tolerance) then Exit(hhBottomLeft);
  if (Abs(X - R.Right) <= Tolerance) and (Abs(Y - R.Bottom) <= Tolerance) then Exit(hhBottomRight);
  if (X >= R.Left) and (X <= R.Right) and (Abs(Y - R.Top) <= Tolerance) then Exit(hhTop);
  if (X >= R.Left) and (X <= R.Right) and (Abs(Y - R.Bottom) <= Tolerance) then Exit(hhBottom);
  if (Y >= R.Top) and (Y <= R.Bottom) and (Abs(X - R.Left) <= Tolerance) then Exit(hhLeft);
  if (Y >= R.Top) and (Y <= R.Bottom) and (Abs(X - R.Right) <= Tolerance) then Exit(hhRight);
end;

procedure TLuniDesignCanvasForm.LoadRoot(AForm: TLuniForm; ADesigner: TComponentEditorDesigner);
begin
  FRoot := AForm;
  FDesigner := ADesigner;
  FSelected := nil;
  Caption := Format('Luni design: %s', [AForm.Name]);
  ClientWidth := Max(640, AForm.Width + 40);
  ClientHeight := Max(480, AForm.Height + 80);
  PaintBox.Invalidate;
end;

procedure TLuniDesignCanvasForm.FormCreate(Sender: TObject);
begin
  Position := poScreenCenter;
  Width := 720;
  Height := 560;
  PaintBox := TPaintBox.Create(Self);
  PaintBox.Parent := Self;
  PaintBox.Align := alClient;
  PaintBox.OnPaint := @PaintBoxPaint;
  PaintBox.OnMouseDown := @PaintBoxMouseDown;
  PaintBox.OnMouseMove := @PaintBoxMouseMove;
  PaintBox.OnMouseUp := @PaintBoxMouseUp;
end;

procedure TLuniDesignCanvasForm.PaintBoxPaint(Sender: TObject);
var
  I: Integer;
  C: TComponent;
  Grid: Integer;
begin
  with PaintBox.Canvas do
  begin
    Brush.Color := clWhite;
    FillRect(PaintBox.ClientRect);
    Pen.Color := $00E0E0E0;
    Grid := 8;
    for I := 0 to PaintBox.Width div Grid do
    begin
      MoveTo(I * Grid, 0);
      LineTo(I * Grid, PaintBox.Height);
    end;
    for I := 0 to PaintBox.Height div Grid do
    begin
      MoveTo(0, I * Grid);
      LineTo(PaintBox.Width, I * Grid);
    end;
    if FRoot <> nil then
    begin
      Pen.Color := clGray;
      Pen.Width := 2;
      Brush.Style := bsClear;
      Rectangle(10, 10, 10 + FRoot.Width, 10 + FRoot.Height);
      Brush.Style := bsSolid;
      for I := 0 to FRoot.ComponentCount - 1 do
      begin
        C := FRoot.Components[I];
        if (C is TLuniControl) and (C <> FRoot) and (C.Owner = FRoot) then
          DrawControl(PaintBox.Canvas, TLuniControl(C), C = FSelected);
      end;
    end;
  end;
end;

procedure TLuniDesignCanvasForm.PaintBoxMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  LX, LY: Integer;
  H: THandleKind;
begin
  if (Button <> mbLeft) or (FRoot = nil) then
    Exit;
  LX := X - 10;
  LY := Y - 10;
  FActiveHandle := hhNone;
  if FSelected <> nil then
  begin
    H := HandleAt(FSelected, LX, LY);
    if H <> hhNone then
    begin
      FDragKind := dkResize;
      FActiveHandle := H;
      FOrigL := FSelected.Left;
      FOrigT := FSelected.Top;
      FOrigW := FSelected.Width;
      FOrigH := FSelected.Height;
      FStartMX := LX;
      FStartMY := LY;
      Exit;
    end;
  end;
  FSelected := FindControlAt(LX, LY);
  if FSelected <> nil then
  begin
    FDragKind := dkMove;
    FStartMX := LX;
    FStartMY := LY;
    FOrigL := FSelected.Left;
    FOrigT := FSelected.Top;
  end;
  PaintBox.Invalidate;
end;

procedure TLuniDesignCanvasForm.PaintBoxMouseMove(Sender: TObject; Shift: TShiftState;
  X, Y: Integer);
var
  LX, LY, DX, DY: Integer;
begin
  if (ssLeft in Shift) and (FSelected <> nil) and (FDragKind <> dkNone) then
  begin
    LX := X - 10;
    LY := Y - 10;
    DX := LX - FStartMX;
    DY := LY - FStartMY;
    if FDragKind = dkMove then
    begin
      FSelected.Left := Snap(FOrigL + DX);
      FSelected.Top := Snap(FOrigT + DY);
    end
    else
    begin
      case FActiveHandle of
        hhRight, hhTopRight, hhBottomRight:
          FSelected.Width := Max(16, Snap(FOrigW + DX));
        hhLeft, hhTopLeft, hhBottomLeft:
        begin
          FSelected.Left := Snap(FOrigL + DX);
          FSelected.Width := Max(16, Snap(FOrigW - DX));
        end;
      end;
      case FActiveHandle of
        hhBottom, hhBottomLeft, hhBottomRight:
          FSelected.Height := Max(16, Snap(FOrigH + DY));
        hhTop, hhTopLeft, hhTopRight:
        begin
          FSelected.Top := Snap(FOrigT + DY);
          FSelected.Height := Max(16, Snap(FOrigH - DY));
        end;
      end;
    end;
    PaintBox.Invalidate;
    if FDesigner <> nil then
      FDesigner.Modified;
  end;
end;

procedure TLuniDesignCanvasForm.PaintBoxMouseUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  FDragKind := dkNone;
  FActiveHandle := hhNone;
end;

end.