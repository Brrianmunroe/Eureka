# Eureka Project Plan

North Star document for building Eureka. Work linearly—plan once, build forward, avoid rewiring.

---

## Build Status

**Current focus:** Stability and functional testing — verify flows, fix bugs and hiccups. **Do not start UI polish until this pass is solid.**

**Recent:** Home error states (synthesis banner, recording interruption banner, speech error card, speech-unavailable card): **no** full-screen or orb tap-to-record/stop/resume; tap hint hidden; **stop recording** when an error becomes active. Add-to-Ideas handoff targets **~300ms** end-to-end: **0.24s** `easeOut` morph, short row-frame acquire, **255ms** settle before overlay teardown; **no** row pulse / success haptic / arrival highlight; scroll-to-top **0.12s** `easeOut`; Reduce Motion overlay crossfade **300ms**. “Add to Ideas” **explicit shrink**: `addToIdeasExplicitShrinkWrap` lerps **midX/midY** and size from overlay → measured **`topDrawerRowFrame`** (inverse-of-expand / corner-in read); **`scaleEffect`…`center`** and clip **`frame`…`center`**; **`addToIdeasExplicitShrinkAnimation`** + dim eases with progress; dismiss + unhide row; **Reduce Motion** crossfade unchanged. Synthesis “Add to Ideas” draft (`IdeaDetailView`): cancel sits at **safe area + 8** with **leading** X alignment; shell passes `safeAreaInsets` into the overlay for correct top inset. Global **UINavigationBar** / **UIToolbar** appearances use opaque **neutral100** (not system default gray). Cancel and library-shell transcript chevron use **SF Symbols** (compact `body` + `imageScale(.small)`), with **neutral400** / **neutral300** pressed/disabled; Ideas drawer **swipe-delete** uses **system red** (overrides global accent tint); drawer search field horizontal padding is **`EurekaSpacing.md`**. `LaunchScreen.storyboard` is blank **neutral100** only (no orb/title); animated chrome is **`LaunchSplashView`** only (`LaunchTitleUIKit` / `LaunchTitleUILabelRepresentable`, Bree Serif 48, **−0.05em** kern, #000000, 177×48). Orb **`LaunchOrbGraphic`** **96**/114 306×626. After main fade-in `eurekaLaunchHandoffToken` drives a one-time orb `scaleEffect`: 0 → 1.28 → 1 over **450ms** (two elastic `timingCurve` segments) + light/soft haptics; Reduce Motion sets scale 1 + light tap. `AppRootView` fades splash then `ContentView`. Synthesis path: `synthesisExpandLoadingChrome` (thumb lerp + dim scrim + top-leading **24×24** native loader, 8pt, shimmer **Loading** via `SynthesisLoadingViews`); **minimum 6s** before showing result (`commitSynthesizedProjectAfterMinimumLoad`); Reduce Motion skips minimum wait. Success: same overlay → `IdeaDetailView` draft with **typewriter** + throttled light haptics, then **Cancel** + **Add to Ideas** (chrome hidden until typing ends); Reduce Motion shows full UI immediately. “Save raw notes anyway” still full-bleed overlay. Failure: `dismissSynthesisExpandThen`. Earlier: `EurekaSlideAction`, drawer back-drop handoff, library edge-back ordering fix.

**Next after that:** UI polish (Phase 5), then final validation (Phase 6), then pre-launch error copy (Phase 7).

| Phase | Status |
|-------|--------|
| 1. Build | Done |
| 2. Plan | Done |
| 3. User flow | Done |
| 4. Functionality | Done |
| **Stability & functional testing** | **In progress** |
| 5. UI polish | Pending |
| 6. Test | Pending |
| 7. Pre-launch: user-facing error copy | Pending |

**Rule:** When starting work, read this section first. Update it when phases or tasks complete.

**Home capture behavior (V1):** One voice **draft thread** on Home until the user taps **X (Cancel)**—stop does not clear; record again **appends** to the same transcript; only Cancel starts a truly new idea.

---

## User Flow Deliverables

| Item | Value |
|------|-------|
| **Format** | Perplexity prompt (screens + error states) + FigJam file (flow map) |
| **Timing** | Share both before starting functionality work |
| **Purpose** | Solid plan and roadmap before we build |

---

## V1 Scope

| Feature | In V1? |
|---------|--------|
| Real AI synthesis (Anthropic) | In |
| Home → Record → Synthesize → Idea Detail | In |
| Drawer / Ideas library | In |
| Drawer search | In |
| Schedule (when + I will) | Defer |
| Start now (execution view) | Defer |
| Guided Prompts | Out |
| Continue by voice | Out |
| IdeaSessionView | Out |
| Save raw notes when synthesis fails | In |

---

## Phase Order

1. **Build** – Compile app (verify it runs)
2. **Plan** – Lock roadmap (this doc)
3. **User flow** – Share Perplexity + FigJam
4. **Functionality** – Wire all flows and error states
5. **Stability & functional testing** – Walk V1 flows, fix bugs and rough edges; treat confusing empty/loading/error behavior as in scope if it feels broken
6. **UI polish** – Refine visuals and interactions (after stability pass)
7. **Test** – Final validation (device, iOS versions, optional TestFlight)
8. **Pre-launch** – User-facing error messages (replace dev-oriented copy: Xcode, scheme env vars, raw API codes, etc.); do a **matrix pass** (each trigger → final string) before App Store or wide TestFlight.

*Note:* Steps 5–7 are sequential: **stability → UI polish → test.** Step **8** (pre-launch error copy) is **last**, right before App Store or wide TestFlight—dev-facing error text is acceptable until then.

---

## Phase Checklists

### Phase 1: Build
- [x] Run `./scripts/build-simulator.sh`
- [x] Build succeeds (exit code 0, `BUILD SUCCEEDED`)
- [x] App runs in simulator

### Phase 2: Plan
- [x] PROJECT_PLAN.md created (this doc)
- [x] User flow deliverables defined
- [x] V1 scope locked

### Phase 3: User Flow
- [x] Perplexity prompt shared (screens + error states)
- [x] FigJam link shared (flow map)
- [x] Flows reviewed and aligned with codebase

### Phase 4: Functionality
- [x] Real AI synthesis (Anthropic) wired
- [x] Home flow complete (record → synthesize → idea detail)
- [x] Drawer + search working
- [x] Save raw notes on synthesis failure working
- [x] All error states from user flow implemented
- [x] Offline/network handling for synthesis

### Stability & functional testing (before UI polish)
- [ ] All V1 flows exercised; bugs and hiccups fixed
- [ ] Edge cases (permissions, network, failed synthesis) verified
- [ ] Ready to lock behavior before visual polish

### Phase 5: UI Polish
- [ ] Visual refinement per design direction
- [ ] Empty states and loading states
- [ ] Error state **presentation** (layout, hierarchy, modals vs banners)
- [ ] *Retail / App Store error strings are deferred to Phase 7—dev-oriented synthesis/API copy is OK until then.*

### Phase 6: Test
- [ ] Full flow tested on device
- [ ] Multiple iOS versions tested
- [ ] TestFlight internal testing (optional)

### Phase 7: Pre-launch — user-facing error copy (before App Store / wide release)
- [ ] Inventory every user-visible error path (synthesis, speech, drawer, save banner, delete alert, recording interrupt, etc.)
- [ ] For each trigger: agree final **user-facing** message (no Xcode, scheme, env var names, or Anthropic-only jargon unless product requires it)
- [ ] Implement copy swap in code (e.g. `SynthesisService.userFacingMessage`, `SpeechRecognitionManager`, `IdeaStore`, `HomeView`, `DrawerView`, `ContentView`)
- [ ] Quick regression pass on error matrix after string changes

---

## Build Command

```bash
./scripts/build-simulator.sh
```

Or from project root:

```bash
xcodebuild -scheme Eureka -destination 'generic/platform=iOS Simulator' -allowProvisioningUpdates build
```

---

## Post-V1 (Future)

- **Local first** – Ship with device-only storage (ideas.json)
- **Then** – UI polish
- **Then** – Auth + cloud backend; swap IdeaStore storage without UI overhaul

---

## Principle

**Work linear.** Plan well, build forward. Avoid rewiring unless something new gets added or we missed something.
