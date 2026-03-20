# Eureka User Flow

Reference for screens, paths, and error states. Error states are shown as **pop-ups** (alert with message + Retry), not separate screens.

**FigJam:** [Idea Capture App – Vertical Flow](https://www.figma.com/board/G1Tl0QfFaecNrRkzy8eML3/Idea-Capture-App-%E2%80%93-Vertical-Flow-from-Record)

---

## Structure

- **Home Screen** – Hub. Two paths: Record New Idea (Path A) or View Library (Path B). Everything loops back to Home.
- **Path A** – Record Route: Record → Processing → Summary + Action Plan
- **Path B** – Library Route: Library → Idea Folder

---

## Path A: Record Route

### 1. Home Screen
- **Record New Idea** → Recording on Home (see below)
- **View Library** → Library Screen (drawer)
- **Error:** App fails to load → "Something went wrong. Please restart the app." → Relaunch → Home

**V1 draft thread (like one chat thread):**
- **Stop** (tap while recording) saves the transcript on screen; it is **not** cleared.
- **Tap to record again** continues the **same** idea: new speech is appended to that draft (with a blank line between takes). Only **Cancel (X)** clears the draft and returns to the empty default state (“new thread”).
- When there is text and the user is not recording → **Slide to synthesize** → AI run (“Synthesizing…”) → **Idea Detail**.

### 2. Record Screen
- **V1:** There is no separate Record screen; capture is **Home** (see above).
- **Concept / FigJam:** Record flow below applies to permissions and errors while the mic is active.
- First time → mic permission prompt
- Permission granted → recording begins
- **Error:** Permission denied → "Microphone access is required. Go to Settings > Privacy > Microphone to enable it." → Link to Settings → Retry
- **Error:** No audio detected → "We couldn't detect any audio. Make sure your mic isn't blocked and try again." → Retry
- **Error:** Incoming call interrupts → "Your call interrupted the recording. Your audio has been auto-saved." → Resume or Discard
- **Error:** App loses focus → "Recording was interrupted. Your audio has been auto-saved." → Resume or Discard
- **Error:** Low storage → "You're running low on storage. Free up space to continue." → Link to Storage Settings → Retry
- **Error:** Low battery → "Your battery is low. Your recording has been auto-saved." → Continue or Save and Exit
- **Error:** Recording too long → "You've hit the maximum recording length. Your audio has been auto-saved." → Proceed to Processing
- **V1 stop path:** Stop → transcript + Slide to synthesize on Home → (not a separate Processing screen for capture)
- Back → Home Screen

### 3. Processing Screen
- Audio saves locally first, then AI summarization
- **Error:** No network → "No internet connection. Don't worry, your recording is saved. Reconnect and tap Retry to generate your summary." → Retry
- **Error:** Server timeout → "This is taking longer than expected. Your recording is saved. Please try again." → Retry
- **Error:** AI returns empty summary → "We couldn't generate a summary. Your recording is saved. Tap Retry to try again." → Retry
- **Error:** Corrupted audio → "There was a problem with your recording. Please re-record your idea." → Back to Record Screen
- **Success** → Summary + Action Plan Screen

### 4. Summary + Action Plan Screen
- Displays AI-generated summary and structured action plan
- **Error:** Edit fails to save → "Your changes couldn't be saved. Please check your connection and try again." → Retry
- **Error:** Action plan fails → "We couldn't build your action plan. Tap Regenerate to try again." → Retry
- Save to Library → Confirm → Library Screen
- Back → Home Screen

---

## Path B: Library Route

### 5. Library Screen
- Lists all saved ideas (title, date, summary preview)
- Searchable and filterable
- Tap idea → Idea Folder Screen
- **Error:** Library fails to load → "We couldn't load your ideas. Please check your connection and try again." → Retry
- **Error:** No search results → "No ideas match your search. Try different keywords." → Clear search
- **Error:** Delete fails → "We couldn't delete this idea. Please try again." → Retry or Cancel
- Back → Home Screen

### 6. Idea Folder Screen
- Full summary, action plan, recordings for that idea
- **Error:** Save or sync fails → "Your changes couldn't be saved. Please check your connection and try again." → Retry
- Back → Library or Home Screen

---

## V1 Exclusions (Out of Scope)

- **Continue by voice** – Add new recordings from Idea Folder (deferred)
- **IdeaSessionView** – Separate recording screen (deferred)
- **Guided Prompts** – Goal, Audience, etc. refinement (deferred)
- **AI conversation** – Chat about the idea (deferred)

---

## Implementation Note

Error states are implemented as pop-ups (SwiftUI `Alert` with message + Retry button), not as separate screens.
