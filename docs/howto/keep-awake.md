# Keep the display awake

Nits can stop the display from turning off while you are away from the Mac. It holds a system power assertion named "Nits is keeping the display awake" for as long as the option is on, so macOS does not turn the display off after the idle timeout.

This is useful for dashboards, presentations, downloads, and long-running builds where the screen must stay readable without touching the keyboard or mouse. It only prevents *idle* display sleep. It does not stop a manual Sleep, closing the lid, or a low-battery sleep.

## Turn it on

Use either control; they show the same state:

- **Menu bar panel:** switch **Keep Display Awake** on. The panel shows **Display stays awake** while the assertion is held.
- **Settings > General:** turn on **Keep display awake** under the Display section.

The choice is saved in Nits's preferences and applies immediately. It is restored on the next launch, including after an update, so you do not have to turn it back on.

## Verify it is active

Ask macOS which assertions are held:

```sh
pmset -g assertions
```

With the option on, Nits appears under **Listed by owning process** with a `PreventUserIdleDisplaySleep` assertion named `Nits is keeping the display awake`.

## Turn it off

Switch the option off in the panel or Settings. Nits releases the assertion immediately and the display follows the normal idle-sleep setting again. Quitting Nits also releases the assertion; the saved preference stays on so the next launch restores it.

## If it does not stay on

- If Nits cannot create the power assertion, it turns the option back off and shows a message instead of claiming the display is being kept awake. Try again, and check for a conflicting app or a managed Mac that blocks power assertions.
- The assertion prevents idle display sleep only. If the Mac sleeps because of a closed lid, a manual Sleep command, or a battery threshold, that is expected.
- An app such as `caffeinate` or a presentation tool may also hold a sleep assertion. `pmset -g assertions` lists every owner, so you can confirm which one is responsible.
