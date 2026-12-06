# TapApply

A Koreader patch that prevents accidental loss of changes in numeric selectors. When adjusting a value using the arrow buttons, you can simply tap outside the dialog to save the new value and close it, without having to press the Apply button.

Update: I recently noticed that quickly changing a value with repeated taps could also close the dialog without applying the changes. I fixed this by optimizing the numeric pickers so they no longer rebuild the entire dialog after every arrow press, while keeping the Apply button updated. I also added a safeguard to preserve the latest adjustment if the dialog closes unexpectedly.

<img width="1220" height="2712" alt="24932" src="https://github.com/user-attachments/assets/d43990a7-7e42-44e6-acef-9f3ca640396e" />

**Features**
- Automatically applies pending changes when tapping outside a selector.
- Supports `SpinWidget`, `DoubleSpinWidget` and `DateTimeWidget`.
- Works globally, including compatible plugins that use Koreader's standard numeric selectors.
- Preserves the original Cancel and Back behavior.
- Lightweight implementation with no background tasks or timers.
