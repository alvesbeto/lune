# LCL ↔ Luni property and event parity

Living matrix for Spec 11. Update in the same commit as any published property or event change.

Legend: ✓ implemented | ○ planned | — not applicable | ≠ different name/semantics (see note)

## TLuniForm

| LCL (TForm) | Luni | Status | Note |
| --- | --- | --- | --- |
| Caption | Caption | ✓ | via `RunLuniForm` window title |
| Width / Height | Width / Height | ✓ | `RunLuniForm` viewport |
| OnShow | OnShow | ✓ | before `LuniRun` |
| OnClose | OnClose | ✓ | after `LuniRun` |
| OnResize | OnResize | ○ | |
| Position | LayoutKind + constraints | ≠ | flex-first |
| Color | BackgroundColor | ○ | OKLCH token |

## TLuniPanel

| LCL (TPanel) | Luni | Status |
| --- | --- | --- |
| Align | Align | ○ |
| BevelOuter | — | — |
| Caption | — | — |
| OnClick | OnClick | ○ |

## TLuniButton

| LCL (TButton) | Luni | Status |
| --- | --- | --- |
| Caption | Caption | ○ |
| Enabled | Enabled | ○ |
| OnClick | OnClick | ○ |