unit luni_button;

{$mode objfpc}{$H+}

interface

uses
  Classes, luni_component_base;

type
  TLuniButton = class(TLuniControl)
  private
    FCaption: string;
    FOnClick: TNotifyEvent;
    procedure SetCaption(const Value: string);
  published
    property Caption: string read FCaption write SetCaption;
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

implementation

procedure TLuniButton.SetCaption(const Value: string);
begin
  FCaption := Value;
end;

end.