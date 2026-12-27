unit luni_panel;

{$mode objfpc}{$H+}

interface

uses
  Classes, luni_component_base;

type
  TLuniPanel = class(TLuniControl)
  private
    FOnClick: TNotifyEvent;
  published
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

implementation

end.