unit Unit1;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, luni_form, luni_button, luni_fm_stream;

type
  TMainForm = class(TLuniForm)
    procedure BtnHelloClick(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
  end;

implementation

function LunefmPath: string;
begin
  Result := ExpandFileName(ExtractFilePath(ParamStr(0)) + 'unit1.lunefm');
  if not FileExists(Result) then
    Result := ExpandFileName(ExtractFilePath(ParamStr(0)) + '../unit1.lunefm');
end;

constructor TMainForm.Create(AOwner: TComponent);
var
  Path: string;
  Btn: TLuniButton;
begin
  inherited Create(AOwner);
  Path := LunefmPath;
  if FileExists(Path) then
    LoadLunefmFile(Self, Path);
  Btn := TLuniButton(FindComponent('BtnHello'));
  if Btn <> nil then
    Btn.OnClick := @BtnHelloClick;
end;

procedure TMainForm.BtnHelloClick(Sender: TObject);
begin
  // hook into TLuniRuntime / luni_kit (Spec 11 P2)
end;

end.