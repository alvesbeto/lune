unit luni_a11y;

{$mode objfpc}{$H+}

{ AccessKit / AT-SPI2 accessibility tree builder, JSON serializer, action
  dispatcher, and Linux libatspi.so.0 / libdbus-1.so.3 probe for Luni
  (ported from crates/rune/src/a11y architecture). Zero LCL dependencies. }

interface

uses
  SysUtils, dynlibs, fpjson,
  luni_motion_store, luni_tx, luni_runtime;

type
  TA11yRole = (
    arWindow,
    arGroup,
    arButton,
    arSwitch,
    arCheckBox,
    arRadioButton,
    arTextInput,
    arSlider,
    arTab,
    arDialog,
    arStaticText,
    arStatus
  );

  TA11yNode = record
    NodeId: Integer;
    ParentId: Integer;
    Key: string;
    Role: TA11yRole;
    RoleName: string;
    Name: string;
    Checked: Boolean;
    HasChecked: Boolean;
    Focusable: Boolean;
    Focused: Boolean;
    Bounds: TRectLuni;
  end;

  TA11yTree = record
    FocusNodeId: Integer;
    Nodes: array of TA11yNode;
  end;

  TA11yBridgeProbe = record
    HasAtSpi: Boolean;
    HasDBus: Boolean;
  end;

function ParseA11yRole(const RoleStr: string; HasText: Boolean): TA11yRole;
function A11yRoleName(R: TA11yRole): string;
function BuildA11yTree(RT: TLuniRuntime): TA11yTree;
function ExportA11yTreeJson(RT: TLuniRuntime): string;
function TriggerA11yPress(RT: TLuniRuntime; const Key: string): Boolean;
function ProbeA11yPlatform: TA11yBridgeProbe;

implementation

function ParseA11yRole(const RoleStr: string; HasText: Boolean): TA11yRole;
var
  S: string;
begin
  S := LowerCase(Trim(RoleStr));
  if S = 'button' then Result := arButton
  else if S = 'switch' then Result := arSwitch
  else if S = 'checkbox' then Result := arCheckBox
  else if S = 'radio' then Result := arRadioButton
  else if (S = 'textbox') or (S = 'textinput') then Result := arTextInput
  else if S = 'slider' then Result := arSlider
  else if S = 'tab' then Result := arTab
  else if S = 'dialog' then Result := arDialog
  else if S = 'status' then Result := arStatus
  else if HasText then Result := arStaticText
  else Result := arGroup;
end;

function A11yRoleName(R: TA11yRole): string;
begin
  case R of
    arWindow:      Result := 'window';
    arGroup:       Result := 'group';
    arButton:      Result := 'button';
    arSwitch:      Result := 'switch';
    arCheckBox:    Result := 'checkbox';
    arRadioButton: Result := 'radioButton';
    arTextInput:   Result := 'textInput';
    arSlider:      Result := 'slider';
    arTab:         Result := 'tab';
    arDialog:      Result := 'dialog';
    arStaticText:  Result := 'staticText';
    arStatus:      Result := 'status';
  end;
end;

function BuildA11yTree(RT: TLuniRuntime): TA11yTree;
var
  N, I: Integer;
  Snap: TLuniNodeSnapshot;
  RoleVal: TA11yRole;
begin
  Result := Default(TA11yTree);
  Result.FocusNodeId := -1;
  if RT = nil then Exit;
  N := RT.NodeCount;
  SetLength(Result.Nodes, N);
  for I := 0 to N - 1 do
  begin
    RT.NodeInfoAt(I, Snap);
    if I = 0 then RoleVal := arWindow
    else RoleVal := ParseA11yRole(Snap.Role, Snap.Text <> '');

    Result.Nodes[I].NodeId := I;
    Result.Nodes[I].ParentId := Snap.ParentIdx;
    Result.Nodes[I].Key := Snap.Key;
    Result.Nodes[I].Role := RoleVal;
    Result.Nodes[I].RoleName := A11yRoleName(RoleVal);
    if Snap.Lbl <> '' then Result.Nodes[I].Name := Snap.Lbl
    else Result.Nodes[I].Name := Snap.Text;
    Result.Nodes[I].Checked := Snap.Checked;
    Result.Nodes[I].HasChecked := Snap.HasChecked;
    Result.Nodes[I].Focusable := Snap.Focusable;
    Result.Nodes[I].Focused := Snap.Focused;
    Result.Nodes[I].Bounds := Snap.Rect;
    if Snap.Focused then Result.FocusNodeId := I;
  end;
end;

function ExportA11yTreeJson(RT: TLuniRuntime): string;
var
  Tree: TA11yTree;
  RootObj, NodeObj, RectObj: TJSONObject;
  Arr: TJSONArray;
  I: Integer;
  Nd: TA11yNode;
begin
  Tree := BuildA11yTree(RT);
  RootObj := TJSONObject.Create;
  try
    RootObj.Add('focus_node_id', Tree.FocusNodeId);
    Arr := TJSONArray.Create;
    for I := 0 to High(Tree.Nodes) do
    begin
      Nd := Tree.Nodes[I];
      NodeObj := TJSONObject.Create;
      NodeObj.Add('id', Nd.NodeId);
      NodeObj.Add('parent_id', Nd.ParentId);
      if Nd.Key <> '' then NodeObj.Add('key', Nd.Key);
      NodeObj.Add('role', Nd.RoleName);
      if Nd.Name <> '' then NodeObj.Add('name', Nd.Name);
      if Nd.HasChecked then NodeObj.Add('checked', Nd.Checked);
      if Nd.Focusable then NodeObj.Add('focusable', True);
      if Nd.Focused then NodeObj.Add('focused', True);
      RectObj := TJSONObject.Create;
      RectObj.Add('x', Nd.Bounds.X);
      RectObj.Add('y', Nd.Bounds.Y);
      RectObj.Add('w', Nd.Bounds.W);
      RectObj.Add('h', Nd.Bounds.H);
      NodeObj.Add('bounds', RectObj);
      Arr.Add(NodeObj);
    end;
    RootObj.Add('nodes', Arr);
    Result := RootObj.FormatJSON;
  finally
    RootObj.Free;
  end;
end;

function TriggerA11yPress(RT: TLuniRuntime; const Key: string): Boolean;
var
  CX, CY: Single;
begin
  if (RT = nil) or (Key = '') then Exit(False);
  if not RT.Find(Key, CX, CY) then Exit(False);
  RT.SetFocus(Key);
  RT.PointerDown(CX, CY, pbPrimary);
  RT.PointerUp(CX, CY, pbPrimary);
  RT.Frame(0.0);
  Result := True;
end;

function ProbeA11yPlatform: TA11yBridgeProbe;
var
  HAtSpi, HDBus: TLibHandle;
begin
  Result := Default(TA11yBridgeProbe);
  HAtSpi := LoadLibrary('libatspi.so.0');
  if HAtSpi <> NilHandle then
  begin
    Result.HasAtSpi := True;
    UnloadLibrary(HAtSpi);
  end;
  HDBus := LoadLibrary('libdbus-1.so.3');
  if HDBus <> NilHandle then
  begin
    Result.HasDBus := True;
    UnloadLibrary(HDBus);
  end;
end;

end.
