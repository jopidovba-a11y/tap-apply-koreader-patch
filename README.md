# TapApply

A Koreader patch that prevents accidental loss of changes in numeric selectors. When adjusting a value using the arrow buttons, you can simply tap outside the dialog to save the new value and close it, without having to press the Apply button.

<img width="1220" height="2712" alt="24932" src="https://github.com/user-attachments/assets/d43990a7-7e42-44e6-acef-9f3ca640396e" />



**Features**
- Automatically applies pending changes when tapping outside a selector.
- Supports `SpinWidget`, `DoubleSpinWidget` and `DateTimeWidget`.
- Works globally, including compatible plugins that use Koreader's standard numeric selectors.
- Preserves the original Cancel and Back behavior.
- Lightweight implementation with no background tasks or timers.
