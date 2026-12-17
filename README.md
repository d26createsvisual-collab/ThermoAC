# Thermo

A SwiftUI remote for an AC, shaped like a thermometer you can push around.

## Play with it in your browser

**[thermoac.vercel.app](https://thermoac.vercel.app)**

The `web` folder is the same concept for any phone or computer, with nothing to install or build. Older or slower phones get a simpler picture. Add `?check` to the address to see how a phone is drawing it. To run it yourself, start a web server in that folder, for example `python3 -m http.server`, and open the address it shows. `vercel.json` tells Vercel to serve it as it is.

## Try the app on your Mac

You need a Mac with Xcode 26 or later. No iPhone or Apple developer account needed.

1. On GitHub, press Code, then Download ZIP, and unzip it.
2. Open `ThermoAC.xcodeproj`.
3. Pick an iPhone simulator at the top and press Run.
4. Tap Connect your AC, hold the little remote, and slide it until the beam hits the blue light.

This is a concept. The AC is simulated, so nothing is sent to a real one.

## Run it on your iPhone

1. Open `ThermoAC.xcodeproj` in Xcode.
2. In Signing & Capabilities, choose your own team and change the bundle identifier to something unique.
3. Plug in the iPhone (iOS 26 or later), select it at the top and press Run.

It starts with a simulated AC in a simulated room. Controlling a real one needs a separate infrared box, which is not in this repository and has not been tried on real hardware yet.

## How it behaves

- The liquid and the big number are the target. The mark to the right of the glass is the room.
- A change shows at once and says Sending. If the AC doesn't answer, it slides back to the last confirmed setting and offers Try again.
- To see that, tap the connection line and set the demo signal to Weak or None.
- The infrared box has no thermometer, so with a real AC the room temperature is hidden.

## Connecting

Tap Connect your AC at the top. Hold the little remote, slide until its beam is on the AC's blue light, say whether it beeped, and the cool air fills the remote back up to full size. To see it again, tap the connection line and choose Connect again. The AC is simulated.

## Try the Handover concept

In Xcode, choose the scheme called The Handover and press Run. It is a concept: it does not send anything to an AC yet. The normal app still opens on the home screen.

## Files

- `Climate.swift`: the AC's settings, what it has confirmed, and the link to the simulated AC or the infrared box
- `SimulatedAC.swift`: the pretend AC and its room
- `Palette.swift`: the colour of each mode
- `Liquid.swift`: the physics of the level, the slosh and the tilt
- `Shader.swift`: the glass, the liquid and the glow. Compiled at launch, so no Metal toolchain is needed
- `FrostTexture.swift`: grows the frost ferns
- `ScaleView.swift`: the marks beside the glass, and the room's temperature
- `ContentView.swift`: the screen, the drag, + and -, and the status line
- `Controls.swift`: the four tiles, their choices, and the presets
- `ConnectionSheet.swift`: the connection settings
- `RemoteView.swift`: moves between the remote and The Pour
- `Pour.swift`, `PourScene.swift`, `PourView.swift`: connecting an AC, its timing, its picture and its controls
- `Handover.swift`, `HandoverScene.swift`, `HandoverView.swift`: the connecting screen, its timing, its picture and its controls
- `web/`: the browser version. `shaders.js` is converted from `Shader.swift` and `PourScene.swift`, and `motion.js` and `climate.js` follow their Swift twins
