unit port;

{$mode objfpc}{$H+}

{ Subset of crates/rune/src/clipboard/tx.rs + Tx cold merge for clipboard/title/urgent. }

interface

function ApplyTxClipboard(const PriorClipboard: string; HasCopy: Boolean;
  const CopyText: string): string;
function MergeTxUrgent(PriorUrgent, NewUrgent: Boolean): Boolean;
function MergeWindowTitle(const PriorTitle, NewTitle: string; HasNew: Boolean): string;

implementation

function ApplyTxClipboard(const PriorClipboard: string; HasCopy: Boolean;
  const CopyText: string): string;
begin
  if HasCopy then
    Result := CopyText
  else
    Result := PriorClipboard;
end;

function MergeTxUrgent(PriorUrgent, NewUrgent: Boolean): Boolean;
begin
  Result := PriorUrgent or NewUrgent;
end;

function MergeWindowTitle(const PriorTitle, NewTitle: string; HasNew: Boolean): string;
begin
  if HasNew then
    Result := NewTitle
  else
    Result := PriorTitle;
end;

end.