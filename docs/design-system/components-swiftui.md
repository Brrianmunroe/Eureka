# Eureka Components SwiftUI Contract

This document translates selected Figma components into SwiftUI implementation contracts.
Use this as the source of truth when building reusable components.

## Token Binding Rules

- **Colors:** use `EurekaSemanticColor` first. If unavailable, use `EurekaColor`.
- **Typography:** use `EurekaTypography` with `.eurekaText(...)`.
- **Spacing / size:** use `EurekaSpacing` where value exists (`4`, `8`, `16`, `32`, `40`), otherwise define a component constant.
- **Radius:** use `EurekaRadius.round` for pills/circular controls.
- **Stroke:** use `EurekaStrokeWidth.xs` for 0.5pt borders.

---

## `EurekaButton`

- **Figma node:** `202:1558` (`Button`)
- **States:** `default`, `pressed`, `disabled`, `loading`
- **Default size:** `height = 40`
- **Layout:**
  - Horizontal pill container
  - Horizontal padding `32`
  - Vertical padding `8`
  - Centered label in normal states
  - Loader icon in loading state
- **Token bindings:**
  - Background default/pressed: `EurekaColor.neutral600` / `EurekaColor.neutral500`
  - Label default: `EurekaColor.neutral100`
  - Label disabled: `EurekaColor.neutral400`
  - Font: `EurekaTypography.body`
- **SwiftUI API:**
  - `title: String`
  - `state: State`
  - `role: Role` (for future expansion)
  - `action: () -> Void`

## `EurekaLoaderIcon`

- **Figma node:** `202:1569` (`Icon - Loader`)
- **States:** `01`, `state2`, `state3`, `state4` (spinner frames)
- **Default size:** `16x16`
- **Implementation note:** use SwiftUI `ProgressView` with circular style and token color for V1.
- **Token bindings:** `EurekaColor.neutral100`

---

## `EurekaIconButton`

- **Figma node:** `204:1603` (`Icon Button`)
- **States:** `default`, `pressed`, `disabled`
- **Size:** `44x44` (accessibility target compliant)
- **Layout:** centered icon slot (`24x24`) with `8` inner padding
- **Token bindings:**
  - Icon default: `EurekaColor.neutral600`
  - Icon pressed (explicit state or finger-down): near-black (`Color.black` via `iconPressed` / `iconInteractivePressed`)
  - Icon disabled: `EurekaColor.neutral300`
  - Background: transparent for V1
- **SwiftUI API:**
  - `systemImage: String`
  - `state: State`
  - `accessibilityLabel: String`
  - `action: () -> Void`

---

## `EurekaSearchField`

- **Figma node:** `204:1622` (`Search Bar`)
- **States:** `default`, `focused`, `filled`, `error`, `disabled`
- **Default size:** `height = 40`, pill container
- **Layout:** leading search icon + text content, horizontal padding `16`; default + empty centers icon and placeholder as a group; clip shape then stroke so the hairline border is not clipped
- **Token bindings:**
  - Background default/focused/filled: `EurekaColor.neutral100`
  - Background error: `EurekaColor.error100`
  - Background disabled: `EurekaColor.neutral300`
  - Border default: `EurekaColor.neutral200`
  - Border focused/filled: `EurekaColor.neutral600`
  - Border error: `EurekaColor.error600`
  - Border disabled: `EurekaColor.neutral500`
  - Text default: `EurekaColor.neutral500`
  - Placeholder while focused and empty: `EurekaColor.primary400` (`textFocused`)
  - Typed / filled text: `EurekaColor.neutral600` (`textFilled`)
  - Text error: `EurekaColor.error400`
  - Text disabled: `EurekaColor.neutral500`
  - Font: `EurekaTypography.body`
- **SwiftUI API:**
  - `text: Binding<String>`
  - `placeholder: String`
  - `state: State` (derived or explicit override)
  - `errorText: String?`
  - `isEnabled: Bool`

---

## `EurekaListRow`

- **Figma node:** `204:1658` (`List Row`)
- **States:** `default`, `pressed`
- **Default height:** ~`96` content-driven
- **Layout:** title, summary, date/meta row with leading calendar icon; horizontal padding `16` to align with drawer search inset
- **Token bindings:**
  - Background default/pressed: `EurekaColor.neutral100` / `EurekaColor.neutral200`
  - Divider: `EurekaColor.neutral300` @ `0.5pt`
  - Title text: `EurekaColor.neutral600`
  - Summary/meta text: `EurekaColor.neutral500`
  - Typography: `EurekaTypography.bodySemibold`, `EurekaTypography.body`, `EurekaTypography.label`
- **SwiftUI API:**
  - `title: String`
  - `summary: String`
  - `dateText: String`
  - `isPressed: Bool`
  - `action: () -> Void`

---

## `EurekaSlideAction`

- **Figma node:** `204:1675` (`Slider`)
- **States:** `default`, `slide`
- **Default size:** `386x60`
- **Layout:**
  - Outer dark pill with border
  - `2pt` inset between outer edge and track fill (thumb travels inside this inset)
  - Draggable white thumb (above label for hit testing)
  - Label begins to the **right** of the thumb (not centered under it)
  - Light haptic on successful completion
- **Token bindings:**
  - Outer bg: `EurekaColor.neutral600`
  - Outer border: `EurekaColor.neutral300` (`0.5pt`)
  - Label: `EurekaColor.neutral100`, `EurekaTypography.bodySemibold`
  - Thumb bg: `EurekaColor.neutral100`
  - Thumb border: `EurekaColor.neutral500`
- **SwiftUI API:**
  - `title: String`
  - `onComplete: () -> Void`
  - `isEnabled: Bool`
  - `progress: CGFloat` (internal state)

---

## Accessibility Requirements (All Components)

- Minimum tap targets: **44x44**
- Text controls should scale with Dynamic Type where practical
- Provide `accessibilityLabel` for icon-only actions
- Disabled states must remain readable and clearly non-interactive

---

## Integration Priority

1. `EurekaButton`
2. `EurekaIconButton`
3. `EurekaSearchField`
4. `EurekaListRow`
5. `EurekaSlideAction`
6. `EurekaLoaderIcon` (support primitive)
