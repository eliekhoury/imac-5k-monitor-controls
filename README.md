# iMac 5K Monitor Controls

A Mac menu bar app for a 5K iMac converted into an external monitor with a StoneTaskin R1820 V1.0 board. It controls the screen over the video cable, with no extra hardware.

<p>
  <img src="docs/panel-dark.png" width="300" alt="The panel in dark mode">
  <img src="docs/panel-light.png" width="300" alt="The panel in light mode">
</p>

## What it does

- Turns the iMac screen off and on, while your other displays stay on
- Sets brightness, contrast and volume
- Follows an Apple Studio Display's brightness, at a distance you choose
- Shifts warmth and tint to match another screen
- Saves looks as presets
- Switches inputs, and switches back after 10 seconds unless you confirm

## Install

You need a Mac with Apple silicon and macOS 14 or later.

1. Download `Monitor-Controls.zip` from the [latest release](https://github.com/eliekhoury/imac-5k-monitor-controls/releases/latest) and unzip it.
2. Move **Monitor Controls** to your Applications folder and open it.
3. macOS will block it the first time, because the app is not notarized by Apple. Go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**.

The app has no Dock icon. Look for the display icon in the menu bar.

## Will it work with my board?

It has been tested on one setup: a StoneTaskin R1820 V1.0 board that macOS lists as `iMacPro5K`, on an M4 Max with macOS 27.

The app finds the monitor by its manufacturer code, `SGT` (bytes `4C F4`). A board with another code shows "Monitor not found". If yours supports DDC/CI, you can try changing the code in `Sources/DDC/Monitor.swift` and `Sources/App/ScreenColor.swift`.

## Good to know

- **Color:** the board accepts red, green and blue changes, then undoes them within a second. Warmth and tint are applied by the Mac instead, so they only work while the app is running.
- **Colors too saturated?** macOS may treat the panel as a standard color screen. If your iMac has a wide color (P3) panel, as 5K models from late 2015 on do, choose **Display P3** as its color profile in System Settings > Displays.
- **Off** puts the monitor in standby. macOS still counts it as connected, so windows stay where they are.
- **Input switching** has been tested only against a simulated monitor. Keep the monitor's own buttons in reach the first time.
- The app uses private macOS interfaces, so a macOS update could break it.

## Command line

```sh
cd "/Applications/Monitor Controls.app/Contents/MacOS"
./MonitorControls get
./MonitorControls set brightness 40
./MonitorControls power off
./MonitorControls power on
```

## Build it yourself

With Xcode installed:

```sh
swift test
./build.sh
```

The app is created in `build/`.

## License

[MIT](LICENSE)
