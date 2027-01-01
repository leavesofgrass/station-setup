# Station setup

One script, `station-setup.sh`, that sets up a ham radio station on a Linux computer. It starts with email over radio, and can add rig control, FT8, keyboard modes, APRS and more. Everything shares one station profile: your call sign, grid, radio and sound card, asked once. When it is done, the station session puts every program in one terminal, with fixed keys to move between them.

It is built to be easy for newcomers, and to work well with a screen reader and a Braille display.

It works on these systems:

- Arch, CachyOS, Manjaro and EndeavourOS;
- Debian 12 and 13;
- Ubuntu 24.04 and later, and Linux Mint;
- Raspberry Pi OS on a Raspberry Pi 4 or 5;
- Fedora 41 and later.

Version 0.1.0. It has been tested with stand-ins for the radio and the AUR, not yet on many real stations. Reports are welcome; see "Reporting a problem" below.

## What you are setting up

- **Winlink**: a worldwide system that carries email over radio. It works even when the internet is down, which is why emergency groups use it.
- **Pat**: the email program on your computer. You write and read mail in it.
- **xara**: a modem. It turns your email into sounds your radio can send, and turns sounds it hears back into email.
- A **gateway** is another ham's station that listens for you on the radio and passes your mail to the internet.

You can also add, now or later:

- **Rig control**: the computer reads and sets your radio's frequency through a program called rigctld. The other programs share it.
- **WSJT-X** and **JS8Call**: FT8, the popular weak-signal mode, and JS8, keyboard chat built on it.
- **fldigi**, **flrig** and **flmsg**: keyboard modes such as PSK31 and RTTY, and message forms.
- **Direwolf**: APRS position reports and packet radio.
- **CHIRP** for programming radios, **CQRLog** for logging contacts, **gpredict** for tracking satellites, and **QSSTV** for slow-scan TV pictures.
- **The station session**: one terminal, run by a program called tmux, with a window for each program you set up and a plain shell. Ctrl+B and one letter moves between them.

## What you need

- A ham radio license. A Technician license is enough for FM on the 2 meter and 70 centimeter bands. HF needs a General license for most bands.
- A radio, and a cable that connects it to your computer's USB port. Some radios have USB built in; others use an interface such as an AIOC or a Digirig.
- A computer running one of the systems above, connected to the internet for the setup. You need to be able to use sudo, as most desktop users can.
- A Winlink account. It is free, and uses your call sign. The setup can make one for you.

## Step 1: start the setup

1. Plug your radio into the computer and turn it on.
2. Open a terminal. Download the script with this line:

   ```
   curl -fLO https://raw.githubusercontent.com/leavesofgrass/station-setup/main/station-setup.sh
   ```

   Or, if you use git: `git clone https://github.com/leavesofgrass/station-setup.git`, then `cd station-setup`.
3. Type these two lines, pressing Enter after each:

   ```
   chmod +x station-setup.sh
   ./station-setup.sh
   ```

If you use a screen reader, type `./station-setup.sh --plain` instead. You get the same questions as plain text.

The setup asks what you want to install. xara and Pat are ticked to start with. Tick anything else you want, and press Enter. Tick **The station session, in tmux** too, if you want all your programs in one terminal; see "The station session", below. You can add more later.

## Step 2: answer the questions

You answer everything at the start. Then the setup does the rest. Each question is asked only once, even when several programs need the answer.

- **Call sign.** Your ham call sign, the one on your license.
- **Registered or not.** Choose **No**. Yes is only for people who bought a VARA licence. Saying Yes without one tells other stations you paid when you did not.
- **Mode.** Choose **FM Wide** if your radio has a 9600 data port. Choose **FM Narrow** for any other FM radio. Choose an **HF** mode only if you have an HF radio and a General license.
- **Sound card.** Pick the one marked "looks like a radio". Not sure? Choose **Find it by unplugging**, then follow the steps. Then the setup listens for 3 seconds to check that sound comes in from the radio. Open the squelch, or tune to a busy channel, so it has something to hear.
- **Keying.** This is how the computer makes your radio transmit. If your cable is an AIOC, choose **CM108**. If you set up rig control, choose **rig control**. If you are not sure, ask someone at your radio club.
- **Drive.** How loud the computer talks to the radio. Keep **-10**. You can change it later.
- **Grid square.** A short code for where you live, such as FN31 or FN31pr. To find yours, search the web for "Maidenhead grid square" and your town.
- **Web pages.** Say **Yes** to Pat's web page: it gives you an easy page in your web browser for writing and reading mail. xara's own web page is optional.
- **Your radio,** if you chose rig control. Pick the maker, then the model, then the cable's port. If you do not know the speed, choose the default. The setup then reads the radio's frequency to check it works. That does not transmit.
- **Your first name,** if you chose fldigi. It goes in fldigi's ready-made messages.
- **An SSID,** if you chose Direwolf: a number added to your call sign for APRS, such as -10. You can leave it blank.

## Step 3: your Winlink password

Pat asks for your Winlink password. The letters do not show while you type; that is normal.

- If you have no account, Pat offers to make one. Pick a password of 6 to 12 characters, and write it down somewhere safe.
- Press Enter when Pat shows your call sign and grid square. They are already filled in.

## Step 4: choose your gateway

The setup shows the gateways nearest to you, with how far away each one is, its direction and its frequency. Pick the closest one. If you belong to a club or an ARES group, ask which gateway they use.

## Step 5: send a test over the internet

The setup offers to send a test message to yourself over the internet first. Say Yes. This checks your password and your account before you use the radio.

After that, the setup installs any other programs you chose, and builds xara last. Some of these take many minutes, and on a Raspberry Pi the xara build can take half an hour. You may be asked for your computer password again partway through; that is normal.

## Step 6: your first message by radio

1. Tune your radio to your gateway's frequency.
2. Listen for a minute. Make sure nobody else is using the channel.
3. Run `./station-setup.sh` again, choose **Pat**, then **Connect by radio**. It warns you that it will transmit, and starts on No. Choose Yes.

You hear your radio send and receive bursts of sound. When it finishes, your outbox is sent, and new mail is in your inbox. Your first test message comes back to you this way.

## Writing and reading mail

- Open your web browser and go to **http://localhost:8080**. The setup tells you if it used 8090 instead.
- Or run `./station-setup.sh`, choose **Pat**, then **Write a message** or **Read mail**.

## The other programs

Open them from your desktop's menu. The setup has already put in your call sign, grid, rig control and sound card.

- **WSJT-X and JS8Call.** The first time, open File, then Settings, and look over the Radio and Audio tabs once. FT8 needs your computer's clock to be right; the setup checks it and offers to fix it.
- **fldigi.** Its menu entry is set to use your radio's sound card.
- **Direwolf.** It does not start by itself, because it shares the sound card with xara. Start it from the setup's menu: **More programs**, then **Direwolf**, then **Start**. APRS programs connect to it on this computer, port 8001.
- **Only one program can use the radio's sound card at a time.** Close one before you open another.

## The station session

The station session is one terminal for your whole station. Start it with:

```
./station-setup.sh --session
```

Or run `./station-setup.sh` and choose **Station session in tmux**. If tmux is not installed, the setup offers it.

- **One window for each program you set up:** shell, rig, xara, pat, wsjtx, js8call, fldigi and direwolf. Each window says its program's state in words, such as "Pass: rigctld is running.", and looks again when you press Enter. The WSJT-X, JS8Call and fldigi windows also start their program, on the desktop.
- **Fixed keys.** Press Ctrl+B, then one letter: s for the shell, r for rig control, x for xara, m for Pat's mail, w for WSJT-X, j for JS8Call, f for fldigi, a for Direwolf's APRS. The letters follow the windows' names, so they are the same on every station. The bottom line shows the name of the window you reach.
- **Finding your way.** Ctrl+B then l lists the windows by name. Ctrl+B then k lists every key. q or Escape goes back.
- **Leaving and coming back.** Ctrl+B then d leaves. The session keeps running, and the setup says what is still running and which of it can transmit. Run `./station-setup.sh --session` again to come back. `./station-setup.sh --session-close` closes it.
- **Quiet.** Nothing in the session speaks by itself, and every line fits a 40-cell Braille display.
- **Safe.** The session never keys a radio, never connects to a rig control port, and never starts or stops a service.

The full guide, with what you see in each window and a first session walked through, is [docs/session.md](docs/session.md). Every key is on [docs/keys.md](docs/keys.md).

## Changing things later

Run `./station-setup.sh` again. The main menu shows each part and how it is doing, such as "xara, the modem: FM Wide, running".

- **Station profile** holds your call sign, name, grid, radio, sound card and keying. Change one, and the setup offers to update every program that uses it.
- **xara** and **Pat** each have a menu of their own settings, each with its current value.
- **Rig control and clock** lets you choose your radio again, test it, and check the clock.
- **More programs** installs, updates or removes each program, and writes its settings again from your profile.
- **Station session in tmux** opens the station session or goes back to it, shows its keys, or closes it. A program you set up after the session started gets its window the next time you open it.
- Every change is shown before it is saved, and the old settings are kept as a backup.
- **Set up again** lets you choose what to set up and asks every question again, with your current answers filled in.
- **Save a report for helpers** writes a text file in your home folder about your system and setup, with your call sign and grid square taken out, to attach when you ask for help.

## Good habits

- **Radio messages are not private.** Anyone can listen. Do not send passwords, bank details, or anything you would not write on a postcard.
- **Keep messages short.** Radio is slow. Pictures and big files can take a long time.
- **Listen before you transmit,** every time.
- **No business, no bad language.** Ham radio has rules, and they apply to email too.
- Ask an experienced ham, sometimes called an **Elmer**, when you get stuck. Most clubs are happy to help.

## When something goes wrong

- **The listen check is silent.** Is the radio on? Is its volume or data level turned up? Is the squelch open?
- **The listen check is "too loud".** Turn the radio's volume or data level down a little.
- **The radio does not answer rig control.** Is it on, and the cable in? Does the speed match the CAT setting in the radio's menu? Choose **Rig control and clock**, then **Choose the radio again**.
- **The password step did not finish.** Run the setup again, choose **Pat**, then **Winlink password**.
- **The connection does not work.** Check you are on the gateway's exact frequency. Try another gateway that is close. Ask a club member to listen and tell you how you sound.
- **A program says the sound card is busy.** Another program is using it. Close it, or stop xara or Direwolf from the setup's menu.
- **The radio's USB cable vanishes as soon as it is plugged in.** On Ubuntu and Debian, brltty, the Braille display service, can grab cables with the CH340 chip. The setup spots this and offers a narrow fix that leaves Braille displays working.
- **The radio or TNC is slow to answer for the first half minute.** ModemManager may be probing the port. The setup offers to stop it, unless the computer uses a mobile broadband modem.
- **The station session does not start, or a window is missing.** See "When something goes wrong" in [docs/session.md](docs/session.md).
- **Something else.** Run the setup and choose **Save a report for helpers**, then share the report with whoever is helping you.

## Words to know

- **Call sign**: your ham radio name, given with your license.
- **CAT**: the cable connection that lets a computer read and set a radio's frequency.
- **Gateway**: a station that passes your radio mail to the internet. Its call sign usually ends in -10.
- **Grid square**: a short code for where you are on the map.
- **Modem**: a program that turns data into sound and back.
- **PTT**: push to talk. "Keying" means pressing it.
- **Squelch**: the radio setting that hides static when nobody is talking.
- **VARA**: a radio modem program for Windows. xara speaks the same language, so it can talk to VARA stations and gateways.

## Details, for helpers

- **Options.**
  - `--plain` gives plain text questions with no menus, colors or art; best with a screen reader or a Braille display.
  - `--dry-run` shows every command and changes nothing.
  - `--session` opens the station session, or goes back to it.
  - `--session-close` closes the station session. Services and programs started from it keep running.
  - `--help` shows the short usage.
- **Safety.**
  - It runs as your normal user. It transmits only when you choose Connect by radio, which warns first and starts on No.
  - sudo is used only for the system's package manager (pacman, apt or dnf) and the AUR helper, joining the serial port group, turning on clock sync, the brltty fix and stopping ModemManager. Each sudo command is shown before it runs, and nothing happens if you say No.
  - The rig test only reads the frequency, and the listen check only records.
  - Your Winlink password is typed into Pat itself; the script never sees or stores it.
  - The station session never keys a radio and never connects to a rig control port. It reads state only from systemctl, journalctl, the list of running programs and the list of open ports. It never starts, stops or restarts a service.
- **Order of work.** The small tools the setup itself uses (dialog, pactl, python3) come first, then all the questions. Then:
  1. missing packages from the system;
  2. rig control;
  3. Pat;
  4. the AUR programs, in one go;
  5. their settings;
  6. the clock check, if FT8 was chosen;
  7. tmux, if the station session was chosen;
  8. the xara build, last.
- **The station profile** is `~/.config/station-setup/station.conf`. The settings it writes:
  - **xara**: `~/.config/xara/xara.conf`, with a user service called `xara`. It is NR5P's fork, built in `~/src/xara-nr5p`, with the programs in `~/.local/bin`.
  - **Pat**: `~/.config/pat/config.json`, with a user service called `pat-web`. Pat comes from the AUR (pat-bin) or Pat's own release.
  - **Rig control**: a user service called `rigctld`, on 127.0.0.1 port 4532. It uses 4534 if 4532 is taken.
  - **WSJT-X and JS8Call**: `~/.config/WSJT-X.ini` and `~/.config/JS8Call.ini`, with the call sign, grid, "Hamlib NET rigctl" at localhost, CAT keying and the PipeWire sound devices. Check the keying once in their settings.
  - **fldigi**: `~/.fldigi/fldigi_def.xml`, with the call sign, name, grid and hamlib, plus a menu entry in `~/.local/share/applications` that picks the sound card.
  - **Direwolf**: `~/.config/direwolf/direwolf.conf`, on the radio's ALSA card at 1200 baud, with KISS on 8001 and AGW on 8000. Its user service `direwolf` is started by hand.
  - **The station session**: no settings file. It runs on its own tmux server, `tmux -L station-setup`, which reads no tmux settings file, so your own tmux is not touched. The session is named for your call sign in small letters. Its log is `~/.cache/station-setup/session-` and the date. Each window runs `station-setup.sh` itself, so after moving the script, close the session and open it again.
- **Where programs come from.**
  - Debian, Ubuntu, Mint, Raspberry Pi OS and Fedora: every program from the system's own packages, through apt or dnf. Pat comes from its official release: the .deb on the Debian family, the release file on Fedora.
  - Arch: hamlib from pacman, everything else from the AUR, built on the computer. CachyOS includes paru; on other Arch systems the setup offers to install paru first. WSJT-X and fldigi take the longest to build.
  - When a system does not package a program, the setup says so and skips it.
  - tmux, for the station session, comes from the system's own packages on every system, through pacman, apt or dnf. The session needs tmux 3.2 or newer.
- **Rust.** xara needs Rust 1.85 or newer. Arch, Fedora and Debian 13 package it. On Debian 12, Ubuntu 24.04 and Raspberry Pi OS, the setup offers rustup, which installs current Rust into `~/.cargo` with no sudo.
- **Serial ports** belong to the uucp group on Arch and the dialout group elsewhere; the setup offers to add you when keying or CHIRP needs it.
- **brltty.** When brltty's udev rules claim the CH340 chip (USB ID 1a86:7523), the setup offers to copy them to `/etc/udev/rules.d/85-brltty.rules` with only that line commented out. brltty keeps running.
- **Sound cards.**
  - One choice fills in both input and output. Radio interfaces are listed first.
  - It works with PipeWire or PulseAudio, and with plain ALSA when neither is running.
- **PATH.** If `~/.local/bin` is not on your PATH, the setup offers to add it to bash, zsh or fish.
- **Settings files.** Pat's, which hold your Winlink password, xara's and the station profile are readable only by you. Backups sit beside each changed file, with the date in their names.

## Accessibility

- `--plain` asks every question as plain text, one line at a time, with no menus, colors or art. It reads well with NVDA, JAWS, Orca or VoiceOver, and on a 40-cell Braille display.
- Messages start with the key fact, in words: "Pass", "Fail" or "Note". Status is never shown by color alone.
- Questions that could transmit or remove something start on No.
- The menus use dialog or whiptail. They show words only, and Escape on the main menu asks before quitting.
- The station session is quiet: no status line, bells, activity alerts or mouse, and its windows print only when they open and when you press Enter. Its keys are fixed and follow the windows' names, and it shows the name of the window you move to. Every line it prints fits a 40-cell display. See [docs/session.md](docs/session.md).
- If something is hard to use with your screen reader, that is a bug. Please report it.

## Reporting a problem

Open an issue at https://github.com/leavesofgrass/station-setup/issues. Include:

- what you chose and what happened;
- your system, such as CachyOS, and your radio and cable;
- the log from `~/.cache/station-setup/`. Look it over first: it may hold your call sign and grid square, but never your Winlink password.

## For developers

- It is one bash script. Check every change with `shellcheck station-setup.sh`, which should report nothing.
- `--dry-run` walks the whole setup and changes nothing. `--session --dry-run` shows the whole tmux call that would make the station session.
- To try the session without tmux, put a small stand-in `tmux` script first on the PATH that records its arguments, and check the calls.
- To try it on a clean system, run it in a container of each family, as a normal user with sudo:

  ```
  docker run -it --rm -v "$PWD/station-setup.sh:/opt/station-setup.sh:ro" debian:trixie bash
  ```

  Use `archlinux:latest`, `debian:bookworm`, `ubuntu:24.04` or `fedora:43` the same way. In the container, install sudo, add a user, and run `bash /opt/station-setup.sh --dry-run` as that user. There is no sound card and no systemd, so those steps report that.
- Never test against your own home folder. Give the script a throwaway one with HOME, XDG_CONFIG_HOME, XDG_CACHE_HOME and XDG_DATA_HOME.
- Settings the script honors from the environment:
  - XARA_REPO, the xara repository to build;
  - XARA_SRC, where to build it;
  - PAT_VERSION, Pat's release to download;
  - XARA_SOUND=alsa, to list ALSA cards even when PipeWire is running;
  - NO_COLOR, to turn colors off.

## Credits

Station setup only installs and configures other people's work:

- xara, the VARA-compatible modem, by x0rro, with NR5P's fork. MIT license.
- Pat, the Winlink client, by Martin Hebnes Pedersen, LA5NTA, and contributors.
- hamlib, by the Hamlib project.
- WSJT-X, by Joe Taylor, K1JT, and the WSJT development group.
- JS8Call, by Jordan Sherer, KN4CRD.
- fldigi, flrig and flmsg, by Dave Freese, W1HKJ, and contributors.
- Direwolf, by John Langner, WB2OSZ.
- CHIRP, CQRLog, gpredict and QSSTV, by their own authors.
- tmux, by the tmux project, which holds the station session.
- Winlink is a service of the Amateur Radio Safety Foundation. VARA is a product of EA5HVK; this project is not connected with either.

## License

MIT. See [LICENSE](LICENSE).

## See also

- Pat: https://getpat.io
- Winlink: https://winlink.org
- NR5P's xara: https://github.com/NR5P/xara
- hamlib: https://hamlib.github.io
- WSJT-X: https://wsjt.sourceforge.io
- JS8Call: https://js8call.com
- fldigi: https://www.w1hkj.org
- Direwolf: https://github.com/wb2osz/direwolf
- CHIRP: https://chirpmyradio.com
- tmux: https://github.com/tmux/tmux
- More documentation: [docs/README.md](docs/README.md)
