unit Unit1;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, luni_form, luni_button;

type
  TMainForm = class(TLuniForm)
    BtnHello: TLuniButton;
    procedure BtnHelloClick(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
  end;

implementation

constructor TMainForm.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Caption := 'Luni Application';
  Width := 400;
  Height := 300;
  BtnHello := TLuniButton.Create(Self);
  BtnHello.Name := 'BtnHello';
  BtnHello.Left := 120;
  BtnHello.Top := 120;
  BtnHello.Width := 160;
  BtnHello.Height := 32;
  BtnHello.Caption := 'Hello Luni';
  BtnHello.OnClick := @BtnHelloClick;
end;

procedure TMainForm.BtnHelloClick(Sender: TObject);
begin
  // hook into TLuniRuntime / luni_kit (Spec 11 P2)
end;

end.