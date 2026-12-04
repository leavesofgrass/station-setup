# The station session's keys

Every key, one a line, key first. "Ctrl+B then s" means: press Ctrl+B, let go, then press s.

The full guide to the session is [session.md](session.md).

## Moving between programs

The letters are bound to the windows' names, so they are the same on every station. A letter for a program you have not set up says so, and nothing else happens.

- Ctrl+B then s: the shell window.
- Ctrl+B then r: the rig window, rig control.
- Ctrl+B then x: the xara window, the modem.
- Ctrl+B then m: the pat window, Winlink email. m is for mail.
- Ctrl+B then w: the wsjtx window, WSJT-X.
- Ctrl+B then j: the js8call window, JS8Call.
- Ctrl+B then f: the fldigi window.
- Ctrl+B then a: the direwolf window. a is for APRS.
- Ctrl+B then n: the next window.
- Ctrl+B then p: the previous window.

Each of these shows the name of the window you reach, at the bottom, for four seconds: "Window: wsjtx".

## Finding your way

- Ctrl+B then l: list the windows by name, each with its key. "You are here" marks the window you are in.
- Ctrl+B then k: list every key, with what it does.
- q: leave either list, and go back to the window.
- Escape: the same as q.

## Reading back

- Ctrl+B then [: move back through what the window has shown.
- Up and Down arrows: a line at a time.
- Page Up and Page Down: a screen at a time.
- q: back to the window as it is now.
- Escape: the same as q.

## Leaving

- Ctrl+B then d: leave the session. It keeps running, and so does everything in it.

To come back, type `./station-setup.sh --session`. To close the session, type `./station-setup.sh --session-close`.

## Inside a window

These keys are read by the window itself, not by tmux. They work in every window but the shell.

- Enter: look again, and show the state anew.
- s, then Enter: start the program, in the WSJT-X, JS8Call and fldigi windows.
- y or n, then Enter: answer a question, such as "Start anyway?".
- Ctrl+C: draw the window again. It does not close the window.

In the shell window, every key is the shell's own.

## Ctrl+B itself

- Ctrl+B twice: send one Ctrl+B to the program in the window.
- Ctrl+B then any other key: nothing happens. The key is not sent on.

## Keys without Ctrl+B

The session binds no key without Ctrl+B. Every other key, including the function keys, reaches the program in the window.

## tmux keys that are gone

The session clears tmux's own keys and binds only the ones above. These tmux keys do nothing in the station session:

- Ctrl+B then a colon: tmux's command prompt.
- Ctrl+B then c: a new window.
- Ctrl+B then a quotation mark, or a percent sign: splitting a window.
- Ctrl+B then a number: a window by its place. Use the letters, which follow the names.
- Ctrl+B then w: tmux's window chooser. In the session, w goes to WSJT-X.
- Ctrl+B then a question mark: tmux's key list. Use Ctrl+B then k.
- Ctrl+B then x and Ctrl+B then an ampersand: closing a pane or a window. In the session, x goes to xara.

Your own tmux sessions keep their keys. The station session runs on its own tmux server.
