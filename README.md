# Resonate v1 — watchOS prototype

Detects attentional drift during focus sessions via HRV and delivers a
two-level haptic prompt to change something in the physical environment.
Built to the v1 spec: two haptic signals, four-screen UI, simulated-first
signal pipeline, refractory silence, per-action logging, A/B arm flag.

## Getting it running

The repo ships sources + an XcodeGen manifest (no `.xcodeproj` checked in):

```bash
brew install xcodegen
cd Resonate
xcodegen generate
open Resonate.xcodeproj
```

Then in Xcode: select your team under Signing & Capabilities, pick your
watch as the run destination, build. First run shows onboarding, then the
Start screen.

If you'd rather not use XcodeGen: create a new watchOS App project named
Resonate in Xcode, delete its template ContentView, drag the `ResonateWatch`
folder in, and add the HealthKit capability + the Info.plist keys listed in
`project.yml` (WKBackgroundModes: workout-processing, the three usage
descriptions).

## Try the loop in ~5 minutes (no HealthKit needed)

The simulated source is the default. Scenarios play back at 6× speed
(`Tunables.simulatedTimeScale`), so the "single mid-session drift" scenario
reaches Level 1 → Level 2 → check-in → refractory in a few minutes on-wrist.

1. Start screen → gear icon → confirm "Simulated source" is on and pick a scenario.
2. Begin Focus Session.
3. Wait. Level 1 is a lone gentle tap (no UI — that's intentional). Level 2
   is the rhythmic tap + check-in screen.
4. End the session → summary → Export JSON via the share sheet.

Haptic candidates (3 per level) are auditioned and selected in the same
debug screen. **Evaluate them on a physical watch** — the simulator plays
no haptics.

## Where things live

| Path | What |
|---|---|
| `Config/Tunables.swift` | Every `[TUNABLE]` from the spec. Nothing tunable lives anywhere else. |
| `Signal/` | `HRVSource` protocol, simulated + HealthKit sources, motion gate |
| `Engine/DriftDetector.swift` | Pure detection state machine (baseline → L1 → L2 → refractory) |
| `Engine/HapticsEngine.swift` | The two signals, 3 candidate feels each |
| `Engine/SessionController.swift` | Orchestration + A/B arm |
| `Logging/SessionStore.swift` | Per-session JSON persistence + export |
| `Views/` | The four screens + onboarding + debug settings |

## Status vs. the spec's build order

1. ✅ Simulated source + detection + haptics + check-in + refractory + logging
2. ✅ Onboarding
3. ✅ Summary + JSON export (ShareLink — no companion iPhone app needed)
4. ⚠️ `HealthKitHRVSource` is implemented but **unvalidated on hardware**.
   Per the spec, the first task when you switch to it (debug toggle) is to
   run a live session and inspect `sampleArrivalTimestamps` in the exported
   JSON — measure real cadence before tuning any threshold.
5. ✅ A/B arm flag (debug screen; default Arm A)

Calendar gating is the spec's "simpler v1" manual-start variant. The log
schema already carries `calendarBlockIdentifier` for the EventKit upgrade.

## Honest caveats

- Written off-device: it has **not been compiled**. Expect a handful of
  minor build errors on first open (typical for generated Swift), but the
  architecture and logic are the deliverable.
- The detection thresholds in `Tunables` are placeholders by design — the
  spec is explicit that they can only be tuned after measuring real sample
  cadence.
- The check-in's interactive dismissal (crown scroll) is logged as
  "Not now" rather than a distinct event.
