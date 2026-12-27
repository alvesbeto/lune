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
  public
    procedure LuniPressBridge(State: Pointer);
  published
    property Caption: string read FCaption write SetCaption;
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

implementation

procedure TLuniButton.SetCaption(const Value: string);
begin
  FCaption := Value;
end;

procedure TLuniButton.LuniPressBridge(State: Pointer);
begin
  if Enabled and Assigned(FOnClick) then
    FOnClick(Self);
end;

end.