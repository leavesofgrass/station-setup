# The station session

The station session is one terminal that holds your whole station. It is a tmux session with a window for each program you set up with station setup, and a plain shell. You move between the programs with fixed keys: Ctrl+B, then one letter.

It is built for a screen reader and a Braille display. Nothing in it speaks by itself, every line it prints fits a 40-cell display, and each line starts with what matters.

This page covers:

- what you need;
- starting the session;
- what you see in each window;
- moving between programs;
- reading back what scrolled by;
- leaving, coming back, and closing;
- what keeps running, and what can transmit;
- how a screen reader and a Braille display read it;
- a first session, walked through;
- when something goes wrong.

Every key is also on the keys page, [keys.md](keys.md), one per line.

## What you need

- **tmux 3.2 or newer.** tmux is the program that holds the windows. The setup offers to install it from your system's own packages. Every system station setup supports packages a new enough tmux: Debian 12 and Raspberry Pi OS have 3.3, and the others newer.
- **Programs set up with station setup.** A program gets a window when it is installed and the setup has written its settings. The shell window is always there.
- **A desktop, for WSJT-X, JS8Call and fldigi.** They open their own windows on the desktop. The session starts them and tells you their state, but you use them in their own windows.

You can add tmux at any time:

- in the first setup, tick **The station session, in tmux** in the list of parts;
- later, choose **Station session in tmux** in the main menu, then **Open the session**. If tmux is missing, the setup offers it.

## Starting the session

Type this in a terminal:

```
./station-setup.sh --session
```

Or run `./station-setup.sh`, choose **Station session in tmux**, then **Open the session, or go back to it**.

The first time, the setup starts the session and says what it made, one line each:

```text
Pass: The session started.
Its name is n0call.
shell: Ctrl+B then s.
rig: Ctrl+B then r.
xara: Ctrl+B then x.
pat: Ctrl+B then m.
Ctrl+B then k lists the keys.
Ctrl+B then d leaves. It runs on.
```

Then you are in the session, in the shell window. The session is named for your station: your call sign in small letters, or "station" if the profile has no call sign yet.

If the session is already running, the same command takes you back to it. See "Coming back", below.

## The windows

There is one window for each program, in this order. Only the programs you set up get a window.

- **shell**, Ctrl+B then s: a plain shell.
- **rig**, Ctrl+B then r: rig control, the rigctld service.
- **xara**, Ctrl+B then x: xara, the modem service.
- **pat**, Ctrl+B then m: Pat, Winlink email, and its web page. m is for mail.
- **wsjtx**, Ctrl+B then w: WSJT-X, for FT8.
- **js8call**, Ctrl+B then j: JS8Call.
- **fldigi**, Ctrl+B then f: fldigi, for keyboard modes.
- **direwolf**, Ctrl+B then a: Direwolf. a is for APRS.

Each window but the shell shows its program's state in words, and then waits. It prints only when it opens and when you press Enter. So a window never changes by itself, and never makes your screen reader talk while you are elsewhere.

The top line of each window names it. The second line says when it last looked, so you know how fresh the rest is.

### The shell window

A plain shell, your own login shell. It starts with three lines:

```text
The shell window: a plain shell.
Ctrl+B then l: the windows.
Ctrl+B then k: the keys.
```

Use it for anything: `pat` commands, `rigctl`, editing files, or `./station-setup.sh` itself to change a setting.

### The rig window

Rig control: the rigctld service that shares your radio with the other programs.

```text
rig window: rig control.
Checked at 14:05.
Pass: rigctld is running.
Radio: Icom IC-7300
Port 4532 is open.
It never transmits by itself.
Its log, newest last:
...
Enter: check again.
Ctrl+B then l: the windows.
```

"Port 4532 is open" means rigctld is listening. The window learns that from the computer's list of open ports. It never connects to the port, so it never sends the radio anything.

### The xara window

xara, the modem service: whether it runs, its mode, and whether it is listening on port 8300 for Pat or another program. While xara runs, the window says "Note: xara can transmit while it runs."

### The pat window

Pat's web page service: whether it runs, and the address of the web page, such as `http://localhost:8080`. Then Pat's own state: your gateway, and whether the password is set. Pat sends only when you connect.

To write and read mail, use the web page, or the shell window.

### The WSJT-X, JS8Call and fldigi windows

These programs have their own windows on the desktop. Their window in the session says whether the program is running, and starts it for you.

```text
wsjtx window: WSJT-X, for FT8.
Checked at 14:05.
Note: WSJT-X is not running.
s, then Enter: start it.
Enter: check again.
Ctrl+B then l: the windows.
```

Type `s` and press Enter to start it. Then:

- If another program may be using the radio's sound card, the window names it and asks "Start anyway?". It starts on No. Only one program can use the radio's sound card at a time.
- If the session has no desktop, for example when you joined it over SSH, it says "Fail: No desktop here to show it." and starts nothing.
- Otherwise it starts the program on the desktop, waits two seconds, and says "Pass: WSJT-X started." Press Enter to go on.

The program is started apart from the session, so it keeps running when you leave or close the session. To close it, close it in its own window. The session has no key that stops it: a program stopped in the middle of a transmission could leave the radio keyed.

fldigi is started on your radio's sound card, the same way its menu entry is.

If rig control is set up but stopped, these windows also say "Note: Rig control is stopped."

### The Direwolf window

The direwolf service: whether it runs, and whether its KISS port, 8001, is open. Direwolf does not start by itself, since it shares the sound card. To start it, use the setup's menu: **More programs**, then **Direwolf**, then **Start**. While it runs, the window says "Note: Direwolf can transmit."

### In every window but the shell

- **Enter** looks again and shows the state anew.
- **Ctrl+C** only draws the window again. It does not close it.
- If a window's program ends, the window stays, so you can read its last lines. On tmux 3.4 and newer its last line reads, for example, "Note: rig window ended." Run `./station-setup.sh --session` again to start it again.

## Moving between programs

Every session key is **Ctrl+B, then one letter**. Press Ctrl+B, let go, then press the letter.

- **Ctrl+B then a window's letter** goes to that window: s, r, x, m, w, j, f or a. The letters are bound to the windows' names, not their places, so they are the same on every station, whatever you set up.
- When you arrive, the bottom line shows the window's name for four seconds, such as "Window: wsjtx".
- A letter for a program you have not set up says so, such as "No wsjtx window. Not set up." Nothing else happens.
- **Ctrl+B then l** lists the windows by name, one a line, with each one's key. The window you are in says "You are here":

  ```text
  shell: Ctrl+B then s. You are here.
  rig: Ctrl+B then r.
  xara: Ctrl+B then x.
  pat: Ctrl+B then m.
  ```

  Press q or Escape to go back to the window.
- **Ctrl+B then n** goes to the next window, and **Ctrl+B then p** to the previous one. Each shows the name of the window you reach.
- **Ctrl+B then k** lists every key, with what it does. Press q or Escape to go back.

Every other key reaches the program in the window, as usual. After Ctrl+B, a letter the session does not use does nothing. To send Ctrl+B itself to a program, press it twice.

## Reading back

**Ctrl+B then [** lets you move back through what a window has shown: the last 20,000 lines. Use the arrow keys, Page Up and Page Down. Press q or Escape to go back to the window as it is now.

## Leaving and coming back

### Leaving

**Ctrl+B then d** leaves the session. You are back in the terminal you started from. The session and everything in it keep running.

When you leave, the setup says what is still running outside the session, and which of those can transmit:

```text
Note: You left. The session runs on.
Running: rigctld.
Running: xara. It can transmit.
Running: pat-web.
Running: WSJT-X. It can transmit.
Back in: station-setup.sh --session
```

If you started the session from the setup's menu, the menu comes back after that.

### Coming back

Run the same command again:

```
./station-setup.sh --session
```

It says "Note: The session was up already." and takes you back to the window you were in. On the way:

- a window whose program had ended is started again: "Pass: The xara window started again.";
- a program you set up since the session started gets its window: "Pass: The wsjtx window is added.".

You can come back from another terminal, or over SSH from another computer. Over SSH, the desktop programs cannot open their windows, since there is no desktop there.

### Closing the session

To close the session for good:

```
./station-setup.sh --session-close
```

Or choose **Station session in tmux**, then **Close the session**. The menu asks first, and starts on No.

Closing ends the shell window and the status windows. It does not stop rig control, xara, Pat's web page, Direwolf, or any program you started from a window. The setup names each one that keeps running, as it does when you leave.

If a window is running a program other than its shell, for example `pat connect` in the shell window, closing is refused, since closing would cut that program off:

```text
Fail: shell window runs pat.
Note: Nothing was closed. End it first.
```

End that program, then close again.

## What the session never does

- It never keys a radio.
- It never connects to a rig control port to check it. On some rig control programs, leaving the port unkeys the radio, or does something else you did not ask for. The session learns what it needs from the service manager (systemctl and journalctl), the list of running programs, and the computer's list of open ports.
- It never starts, stops or restarts a service. Use the setup's menu for that.
- It never stops a program you started. Close those in their own windows.
- It sends no keys to any window by itself.

## What keeps running, and what can transmit

The session holds windows, not the radio programs themselves. These run on their own, whether or not the session is open:

- **rigctld**, rig control. It keys the radio only when a program asks it to, such as WSJT-X or Direwolf.
- **xara**, the modem. It can transmit while it runs, when a program such as Pat connects through it.
- **pat-web**, Pat's web page. Pat sends only when you connect.
- **Direwolf**, when you started it. It can transmit: with the settings station setup writes, it sends what an APRS program asks it to.
- **WSJT-X, JS8Call and fldigi**, when started. Each transmits only when you tell it to, in its own window.

To stop the radio quickly, stop the program that is transmitting, in its own window or with the setup's menu. Turning the radio off always works.

## With a screen reader and a Braille display

The session was designed to be heard and read one short line at a time.

- **Quiet.** The status line is off, so nothing repaints at the bottom. Bells and activity alerts are off. The windows print only when they open and when you press Enter.
- **Short lines.** Every line the session prints is 40 characters or fewer, so it fits a 40-cell Braille display. Long lines from outside, such as a service's log, are folded at a space into pieces of 40 or fewer. The only longer lines are ones that show a command exactly: the question that offers to install tmux, and a dry run's "Would run:" lines.
- **Meaning first.** Results start with Pass, Fail or Note, then the fact. Window lines start with the window's name.
- **Words, not color or symbols.** The session prints no color and no symbols.
- **The window's name on arrival.** After you move, the bottom line shows "Window: NAME" for four seconds. Whether your screen reader reads it, or the window that comes up, depends on the screen reader and has not been tried. Ctrl+B then l always tells you where you are.
- **Lists in the window.** The window list and the key list appear in the window itself, one item a line. Read them with your screen reader's review keys, then press q or Escape.
- **No mouse.** The mouse is off in the session. Everything is from the keyboard.
- **Your own tmux settings do not apply.** The session runs on its own tmux server and reads no tmux settings file, so it behaves the same for everyone, and your own tmux sessions are not touched.

Things to check with your own screen reader, since they depend on it:

1. When you switch windows, is the new window read, and is "Window: NAME" read?
2. Is the window list read well, one line at a time?
3. Is each line clear by ear, and does each fit your display?

If something reads badly, that is a bug. Please report it.

## A first session, walked through

This walk assumes you set up rig control, xara, Pat and WSJT-X.

1. Open a terminal on your desktop and type `./station-setup.sh --session`. The setup says the session started, lists its windows and their keys, and puts you in the shell window.
2. Press **Ctrl+B then l**. The list says shell, rig, xara, pat and wsjtx, each with its key, and "You are here" beside shell. Press **q**.
3. Press **Ctrl+B then r**. "Window: rig" shows at the bottom. The window says whether rigctld is running, and names your radio.
4. Press **Ctrl+B then x**. The xara window says whether xara runs, its mode, and that it can transmit while it runs.
5. Press **Ctrl+B then m**. The pat window gives the address of Pat's web page.
6. Press **Ctrl+B then w**. The WSJT-X window says it is not running. Type **s** and press Enter. If xara is running, it asks "Start anyway?", since both use the sound card. Answer as you like. WSJT-X opens on the desktop, and the window says it started. Press Enter.
7. Use WSJT-X in its own window. When you come back to the session, press Enter in the wsjtx window to see its state again.
8. Press **Ctrl+B then d** to leave. The setup lists what keeps running. Everything goes on without you.
9. Later, type `./station-setup.sh --session` to come back. You are where you left off.

## When something goes wrong

- **"Fail: tmux is not installed."** The setup offers to install it. Say yes, or install tmux with your system's package manager.
- **"Fail: tmux 3.1 is too old. It needs 3.2."** Update your system, then try again.
- **"Fail: Inside tmux. Leave it first."** You ran the command inside another tmux session. Leave it, with its own detach key, then try again.
- **"Note: You are in the station session."** You are already in it. Ctrl+B then l shows the windows.
- **"Fail: The session is half made."** An earlier start was cut off. Close it with `./station-setup.sh --session-close`, then start it again.
- **"Fail: The session did not start."** The lines after it give tmux's own words. Include them when you ask for help.
- **"Fail: No desktop here to show it."** You joined the session where there is no desktop, for example over SSH. Start the program from a terminal on the desktop.
- **A program did not start.** Its log is in `~/.cache/station-setup/`, named for the program and the time.
- **A window you expect is missing.** A program gets a window only when it is installed and the setup has written its settings. Set it up in the setup's menu, then run `--session` again: the window is added.

The session keeps its own log beside the setup's logs, in `~/.cache/station-setup/session-` and the date. **Save a report for helpers** includes the session's state and your tmux version.

## For helpers: how the session is made

- The session runs on its own tmux server, `tmux -L station-setup`, started with `-f /dev/null`, so no tmux settings file is read. A tmux you run yourself is a different server.
- It is made in one tmux call. A stand-in window holds the session while the options and keys are set, then the real windows are made, so they get the options. The last step marks the session as whole, with the session option `@station_made`. A session without the mark is not joined.
- Each window's program is `station-setup.sh` itself, with a window name. Moving the script after the session starts breaks its windows: close the session and start it again.
- The options it sets, and why:
  - `status off`: no status line, so nothing repaints by itself;
  - `monitor-activity off`, `monitor-bell off`, `monitor-silence 0`, `activity-action none`, `bell-action none`, `visual-activity off`, `visual-bell off`: no window speaks up by itself;
  - `history-limit 20000`: lines to read back in each window;
  - `focus-events on`: programs that ask are told when their window is in front;
  - `mouse off`: keyboard only;
  - `escape-time 25`: Escape reaches programs quickly;
  - `remain-on-exit on`: a window stays when its program ends, so its last lines can be read;
  - `allow-rename off`, `automatic-rename off`, `set-titles off`: window names stay put, and the terminal's title is not changed;
  - `display-time 4000`: a message at the bottom shows for four seconds;
  - `mode-keys emacs`: q and Escape both leave the window list and reading back, whatever your editor setting;
  - `default-terminal tmux-256color`, or `screen` when the system does not know tmux-256color;
  - `remain-on-exit-format`, on tmux 3.4 and newer: the short line shown when a window's program ends.
- Every key in the prefix table is cleared first, then only the keys on [keys.md](keys.md) are bound. The root table, keys without Ctrl+B, is cleared and left empty. So tmux's own command prompt, its new-window and split keys, and its number keys are gone.

## What has been tested

The session was tested with a stand-in for tmux that records every call, in throwaway containers, for each mix of programs. The tests check the windows made, every key binding, the options, that nothing is sent to the radio programs, and that every line printed is 40 characters or fewer.

Not yet tried: a real tmux, a real screen reader, a real Braille display, and a real radio. Reports are welcome.

## See also

- [The keys](keys.md)
- [The documentation index](README.md)
- [The main README](../README.md)
