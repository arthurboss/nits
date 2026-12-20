## Summary

Describe the problem and the change. Link the issue when there is one.

## Testing

- [ ] `swift test --package-path Packages/NitsCore`
- [ ] `xcodegen generate` succeeds
- [ ] Debug build succeeds
- [ ] Hardware checks performed, if the change touches display behavior

### Hardware matrix

List the displays used and what was tested. Remove serial numbers.

- Built-in only:
- Built-in plus external:
- Connections (USB-C, DisplayPort, HDMI):
- Unplug and replug:
- Sleep and wake:
- Lid open and closed:
- Auto Brightness and Night Shift:

## Risk and recovery

If the change touches HiDPI overrides, brightness, or turning off a display, describe how to undo it and what happens if it fails.
