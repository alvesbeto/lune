unit luni_component_base;

{$mode objfpc}{$H+}

{ Base types for Luni Lazarus components (runtime). No LCL in this unit. }

interface

uses
  Classes, Math;

type
  TLuniAlign = (
    laNone, laTop, laBottom, laLeft, laRight, laClient, laCenter
  );

  TLuniComponent = class(TComponent)
  private
    FTag: PtrInt;
  published
    property Tag: PtrInt read FTag write FTag;
  end;

  TLuniControl = class(TLuniComponent)
  private
    FLeft, FTop, FWidth, FHeight: Integer;
    FAlign: TLuniAlign;
    FVisible: Boolean;
    FEnabled: Boolean;
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Integer);
  protected
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property Left: Integer read FLeft write FLeft;
    property Top: Integer read FTop write FTop;
    property Width: Integer read FWidth write FWidth;
    property Height: Integer read FHeight write FHeight;
    property Align: TLuniAlign read FAlign write FAlign default laNone;
    property Visible: Boolean read FVisible write FVisible default True;
    property Enabled: Boolean read FEnabled write FEnabled default True;
  end;

implementation

constructor TLuniControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FWidth := 75;
  FHeight := 25;
  FVisible := True;
  FEnabled := True;
end;

procedure TLuniControl.SetBounds(ALeft, ATop, AWidth, AHeight: Integer);
begin
  FLeft := ALeft;
  FTop := ATop;
  FWidth := AWidth;
  FHeight := AHeight;
end;

procedure TLuniControl.Loaded;
begin
  inherited Loaded;
end;

end.