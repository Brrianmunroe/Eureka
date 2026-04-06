# Eureka Components SwiftUI Contract

This document translates selected Figma components into SwiftUI implementation contracts.
Use this as the source of truth when building reusable components.

## Token Binding Rules

- **Colors:** use `EurekaSemanticColor` first. If unavailable, use `EurekaColor`.
- **Typography:** use `EurekaTypography` with `.eurekaText(...)`.
- **Spacing / size:** use `EurekaSpacing` where value exists (`4`, `8`, `16`, `32`, `40`), otherwise define a component constant.
- **Radius:** use `EurekaRadius.round` for pills/circular controls.
- **Stroke:** use `EurekaStrokeWidth.xs` for 0.5pt borders.

### Typography text styles

| Figma (example name) | Swift | Rule |
|------------------------|-------|------|
| Text - Header 03 | `EurekaTypography.header03` | Bree Serif; **same** size (16), weight (regular), and line height (24) as `EurekaTypography.body` — display family on body copy metrics. |

---

## `EurekaButton`

- **Figma node:** `202:1558` (`Button`)
- **Styles:** `primary` (default), `secondary` (outlined on `neutral100`)
- **States:** `default`, `pressed`, `disabled`, `loading`
- **Default size:** `height = 44` (`EurekaSpacing.xxl`); horizontal padding `32` (`EurekaSpacing.lg`)
- **Layout:** pill (`EurekaRadius.round`); centered label; `16×16` loader in loading (tint `neutral100` on primary, `neutral600` on secondary)
- **Token bindings:**
  - Primary: fill `neutral600` / pressed `neutral400` / disabled `neutral400` + `1pt` `neutral500` border; label `neutral100` except disabled `neutral500`
  - Secondary: default/loading fill `neutral100` + `1pt` `neutral600` border + `neutral600` label; pressed fill `neutral400` + `neutral100` label; disabled same shell as primary disabled
  - Font: `EurekaTypography.body`
- **SwiftUI API:** `title`, `style`, `state`, `action`

## `EurekaLoaderIcon`

- **Figma node:** `202:1569` (`Icon - Loader`)
- **States:** `01`, `state2`, `state3`, `state4` (spinner frames)
- **Default size:** `16×16` (`EurekaSize.iconMd`); no scale shrink — matches Figma slot
- **Implementation note:** SwiftUI `ProgressView` circular + `.tint(...)` for V1 (Figma uses raster arc frames)
- **Token bindings:** caller `tint` (`neutral100` on primary, `neutral600` on secondary)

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
- **Default size:** `height = 44` (`EurekaSpacing.xxl`), pill container; horizontal padding `16`, vertical `8` (`EurekaSpacing.sm`); icon–field gap `4` (`EurekaSpacing.xs`)
- **Layout:** `HStack` vertical alignment `center`. **Default + empty (not focused):** icon and placeholder label are **centered** as a group (spacers + shrink-wrapped row). **Focused, filled, or error:** icon + field **leading**, animated when focus moves from idle. **Focused + empty:** custom placeholder **hidden**; insertion caret uses **`.tint`** (`EurekaColor.primary400`); typed text uses body + `textFilled`.
- **Border:** `Capsule().fill` + `Capsule().strokeBorder(..., lineWidth: EurekaStrokeWidth.sm)` so the 1pt stroke is **inside** the pill (avoids clipped / uneven edges from `stroke` + `clipShape`).
- **Token bindings:**
  - Background default/focused/filled: `EurekaColor.neutral100`
  - Background error: `EurekaColor.error100`
  - Background disabled: `EurekaColor.neutral300`
  - Border default: `EurekaColor.neutral200`
  - Border focused/filled: `EurekaColor.neutral600`
  - Border error: `EurekaColor.error600`
  - Border disabled: `EurekaColor.neutral500`
  - Text default: `EurekaColor.neutral500`
  - Placeholder (idle empty only): `EurekaColor.neutral500` (`textDefault`); not shown while focused and empty
  - Typed / filled text: `EurekaColor.neutral600` (`textFilled`)
  - Text error: `EurekaColor.error400`
  - Text disabled: `EurekaColor.neutral500`
  - Font: `EurekaTypography.body`
  - Caret / accent: `EurekaColor.primary400` via `TextField` **`.tint`**
  - Border width: `EurekaStrokeWidth.sm`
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
- **Default height:** content-driven
- **Layout:** `16pt` gap between title and date row (`EurekaSpacing.md`); calendar icon `EurekaSize.iconSm` (`14`); horizontal padding `EurekaSpacing.md`; bottom hairline `EurekaStrokeWidth.xs` `neutral300`
- **Token bindings:**
  - Background default/pressed: `EurekaColor.neutral100` / `EurekaColor.neutral200`
  - Divider: `EurekaColor.neutral300` @ `EurekaStrokeWidth.xs`
  - Title text: `EurekaColor.neutral600`
  - Meta text: `EurekaColor.neutral500`
  - Typography: `EurekaTypography.header03` (title), `EurekaTypography.label` (date)
- **SwiftUI API:**
  - `title: String`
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
