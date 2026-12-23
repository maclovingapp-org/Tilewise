# Permissions

Capability to permission, matching `Resources/Tilewise.entitlements` and `Resources/Info.plist`.

| Capability | Mechanism | Why | When it is asked for |
|---|---|---|---|
| Move and resize other apps' windows, read their frames, find the window under the pointer, watch an app's new windows | **Accessibility** (privacy permission, TCC) | The Accessibility API (`AXUIElement`) is the only supported way to move another app's windows | Onboarding page 2 explains it and opens Privacy & Security › Accessibility. Never forced: without it the app still opens, explains what is missing, and changes nothing |
| Global shortcuts | Carbon `RegisterEventHotKey` | Registers only Tilewise's own combinations; sees no other keys | Nothing to grant |
| Drag to snap | `NSEvent` global monitor for mouse buttons, drags and modifier changes | Notices a window drag; the window itself is read through Accessibility | Covered by Accessibility; no Input Monitoring |
| Snap preview | A borderless, click-through panel | Draws where the window will land | Nothing to grant |
| Open at login | `SMAppService.mainApp` | Off until the person turns it on | System's own approval if macOS asks for it |
| Updates, About, Report a Problem | MaclovingKit (Sparkle), network to macloving.app only | Update feed and the support page | Nothing to grant |
| Membership sign-in (only if the owner makes Tilewise a membership app) | Keychain Sharing group `YOURTEAMID.com.airlystudio.macloving` | Shared by all Macloving apps so one Mac counts once | Sign-in in the browser |

Not used: App Sandbox (it blocks the Accessibility API this app exists for), Input Monitoring, Screen
Recording, Automation, Full Disk Access, files outside Tilewise's own settings, notifications, location,
camera, microphone, administrator rights, helpers, private API. Hardened Runtime is on with no exceptions.

The settings file (`~/Library/Application Support/com.macloving.tilewise/Settings.json`) holds zones,
shortcuts, gaps and app rules. Logs record actions, bundle identifiers, sizes and timings; never window titles,
document names, keystrokes or full paths.
