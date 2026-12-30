---
name: feel-inspector
description: Add a shake-to-open tuning mode to an iOS SwiftUI app, make a control tunable by hand, update an older copy of the inspector, or apply copied feel values such as springs, shadows and haptics.
---

# Feel Inspector

Shake a debug build and it goes into tuning mode. The edge of the screen glows, a short message says what to do, and every tunable control gets an outline. Tap one to see its springs, shadows, sizes and haptics as labeled sliders. Press the real control to feel each change, then copy the values into the code. Shake again to leave. App Store builds don't have it.

Needs SwiftUI on iOS 17 or later. No package, no project setting, no setup call.

## When to Use

- A custom control works but doesn't feel right yet, and describing it in words isn't getting there
- You want to adjust a spring, shadow, size or haptic yourself, on your own iPhone
- You have values copied from the inspector to put in the code
- An app has an older copy of the inspector

## Prompts to Copy

```
Use the feel-inspector skill to add tuning mode to this app.
Make [the save button] and [the card] tunable.
Nothing should look or feel different until I change something.
```

```
Here are the values I like. Make them the new defaults:
[paste what you copied]
```

## Add It to an App

1. Follow the app's own rules first (CLAUDE.md): branch, folders, tokens, wording, tests.
2. Copy the `FeelInspector` folder from beside this file into the app target, for example `Utilities/FeelInspector`. Copy it as it is. If the Xcode project doesn't use synced folders, the four files also have to be added to the app target.
3. Search for another `motionEnded` override on `UIWindow`. There can only be one, so if the app has one, call `FeelInspector.toggle()` from it inside `#if (DEBUG || FEEL_INSPECTOR) && !FEEL_INSPECTOR_OFF` and delete the extension here.
4. If the app already uses shake for something, delete that extension and open the inspector with `FeelInspector.toggle()` from a debug-only row instead.
5. If an app extension (a widget, a Lock Screen camera) compiles these files too, add `FEEL_INSPECTOR_OFF` to that target's Swift active compilation conditions. The inspector uses things extensions can't. Tunable controls still work there, with the values in the code.
6. Make two or three custom controls tunable, as below. Ask which ones if it isn't clear. Leave stock system controls alone.
7. Build Debug and Release.

For an app with one shared button look, also copy `optional/FeelButtonStyle.swift`. Every button that uses it can then be tuned.

## Update an Older Copy

Replace the four files in the app's `FeelInspector` folder with the ones here, then put back anything the app changed on purpose, such as its own shake handling or its own name for `FEEL_INSPECTOR_OFF`. The `Tunable` types, `@Tuned` and `.tunable` haven't changed, so the controls stay as they are.

## Make a Control Tunable

Move its loose numbers into one type beside it. The defaults must be exactly what the control uses today, so nothing changes until someone tunes it.

```swift
struct DialFeel: Tunable {
    var turn = SpringFeel(duration: 0.25)
    var inset = 6.0
    var tick = HapticFeel(kind: .rigid, strength: 0.5)

    static var knobs: [Knob<DialFeel>] {
        [
            .spring("Turn", \.turn),
            .number("Inset", \.inset, in: 2...16, hint: "From the edge to the mark"),
            .haptic("Tick", \.tick)
        ]
    }
}
```

In the view:

```swift
@Tuned("Dial") private var feel = DialFeel()
// use feel.turn.animation, feel.inset, feel.tick.feedback in body
// then, last in the chain:
.tunable($feel)
```

- Knobs: `.spring`, `.shadow`, `.haptic`, `.number` (points, seconds, percent, degrees or plain) and `.toggle`.
- Give a knob Apple's own term, and a short plain hint when the term isn't obvious.
- Only add knobs for things the control really does. New depth starts at zero opacity.
- Keep Reduce Motion and any haptics setting working as before.
- Controls with the same name share values. Use that for things that should always match.
- If a control only shows at times but its view stays, outline it only while it shows: `.background { if isShown { Color.clear.tunable($feel) } }`.

## When Someone Pastes Values

```
Dial (DialFeel)
turn.duration: 0.32 (was 0.25)
turn.bounce: 0.15 (was 0)
```

Put each changed value in the defaults of that type, and change nothing else. The inspector drops the hand-tuned copy on its own once the defaults change.

## TestFlight

TestFlight builds are Release builds, so they don't have the inspector. To include it in one, add `FEEL_INSPECTOR` to that build's Swift active compilation conditions, and ask the app's owner first. Never set it for an App Store build.

## Anti-Patterns

| Temptation | Why It Fails |
|---|---|
| Improving a control's numbers while making it tunable | The app changes before anyone has tuned it, and "was" no longer means what shipped |
| Putting `.tunable` inside something that rotates or scales | The outline moves and the control is hard to select. Put it outside |
| Putting `.tunable` in a view drawn with `ImageRenderer` | It adds a UIKit view, which `ImageRenderer` can't draw |
| Making stock system controls tunable | They already feel like iOS, and that's the point of using them |
| A knob for every number | Too many sliders to find the one that matters |
| Judging haptics in the simulator | It doesn't have any |

## Verification

- [ ] Debug and Release both build, and so do any extensions
- [ ] Before tuning, every control looks and feels exactly as it did
- [ ] Shaking (Device, Shake in the simulator) makes the edge glow and shows the message
- [ ] Tapping an outlined control opens its panel, and a slider changes the real control
- [ ] The control still works while its panel is open
- [ ] Copy values gives the new number with the old one beside it, and Reset puts it back
- [ ] The panel's X closes the panel, and shaking again leaves tuning mode
- [ ] Haptics have been tried on a real iPhone
