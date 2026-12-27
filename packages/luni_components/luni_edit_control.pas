unit luni_edit_control;

{$mode objfpc}{$H+}

interface

uses
  Classes, luni_component_base;

type
  TLuniEdit = class(TLuniControl)
  private
    FText: string;
    FOnChange: TNotifyEvent;
    procedure SetText(const Value: string);
  published
    property Text: string read FText write SetText;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

implementation

procedure TLuniEdit.SetText(const Value: string);
begin
  if FText <> Value then
  begin
    FText := Value;
    if Assigned(FOnChange) then
      FOnChange(Self);
  end;
end;

end.