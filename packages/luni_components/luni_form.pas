unit luni_form;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, luni_component_base;

type
  TCloseAction = (caNone, caHide, caFree);

  TLuniForm = class(TLuniControl)
  private
    FCaption: string;
    FOnShow, FOnClose, FOnResize: TNotifyEvent;
    procedure SetCaption(const Value: string);
  public
    constructor Create(AOwner: TComponent); override;
    procedure Show; virtual;
    procedure Close; virtual;
  published
    property Caption: string read FCaption write SetCaption;
    property OnShow: TNotifyEvent read FOnShow write FOnShow;
    property OnClose: TNotifyEvent read FOnClose write FOnClose;
    property OnResize: TNotifyEvent read FOnResize write FOnResize;
  end;

implementation

constructor TLuniForm.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 400;
  Height := 300;
end;

procedure TLuniForm.SetCaption(const Value: string);
begin
  FCaption := Value;
end;

procedure TLuniForm.Show;
begin
  if Assigned(FOnShow) then
    FOnShow(Self);
end;

procedure TLuniForm.Close;
begin
  if Assigned(FOnClose) then
    FOnClose(Self);
end;

end.