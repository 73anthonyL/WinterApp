<p align="center"><img src="assets/icon.png" width="128" alt="WinterApp icon"></p>

# ❄︎ WinterApp

A quiet snowfall for your Mac desktop.

Flakes drift down in three soft layers, pushed around by a gusty wind. That's it: the snow never lands or
piles up anywhere, it just keeps falling. Clicks pass straight through it, so you can keep working.
It snows on every display you have connected.

WinterApp is based on [WinterIsComing](https://github.com/yike-shi/WINTER_IS_COMING) by
[Shi Yike](https://github.com/yike-shi). See [Credits](#credits).

## Download

Get the **WinterApp-mac** zip from the [latest release](https://github.com/73anthonyL/WinterApp/releases/latest)
(not the "Source code" ones), unzip it, move WinterApp to Applications and open it.

It runs on macOS 12 or later (macOS 14 or later on Intel Macs).

**The first time you open it**, macOS will stop it, because the app isn't signed with a paid developer
account: click **Done**, then go to **System Settings → Privacy & Security** and click **Open Anyway**.
You only need to do this once.

The app asks for no permissions and never connects to the internet, and all of its code is right here.

## Using it

There is no window and no Dock icon. Everything lives under the ❄︎ in the menu bar:

- **Pause Snow / Resume Snow**
- **Snow Amount**: Light, Medium or Heavy
- **Snow Behind Windows**: off, the snow falls in front of everything. On, the bigger flakes pass behind
  your windows and only the smallest ones drift in front of them.
- **Fairy Lights ✨**: hangs a string of twinkling lights along the top of every window
- **Quit**

Your choices are remembered the next time you open it.

## Build it yourself

Needs `swiftc` (run `xcode-select --install` if you don't have it).

```sh
git clone https://github.com/73anthonyL/WinterApp.git
cd WinterApp
zsh build.sh            # build and run from the Terminal
zsh make_app.sh 1.0     # or package dist/WinterApp.app and a zip of it
```

## Make it yours

Every setting lives at the top of `WinterApp.swift`: how many flakes, how fast they fall, how the three
layers look. Change a number and run it again. `swift tools/make_icon.swift` redraws the app icon.

## Credits

WinterApp started from [WinterIsComing](https://github.com/yike-shi/WINTER_IS_COMING) by
[Shi Yike](https://github.com/yike-shi), a desktop snow app for Mac, Windows and Linux in which the snow
settles on your windows and the Dock, and you can roll it into snowballs and build snowmen. The snowfall,
the fairy lights and the menu bar design here all come from that project.

WinterApp keeps the snowfall and the lights, and leaves out everything to do with snow collecting. If you
want the playful version, go and get the original.

## License

[MIT](LICENSE), the same as the original, whose copyright notice is kept in the license file.
