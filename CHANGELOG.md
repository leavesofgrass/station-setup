# Changelog

What changed in each version of station setup, newest first.

## Unreleased

### Added

- **The station session.** `./station-setup.sh --session`, or **Station session in tmux** in the main menu, opens one tmux session for the station, or goes back to it. It has a window for each program you set up: rig control, xara, Pat, WSJT-X, JS8Call, fldigi and Direwolf, and a plain shell. See [docs/session.md](docs/session.md).
- **Fixed keys to move between programs.** Every key is Ctrl+B and one letter, bound to a window's name, not its place: s, r, x, m, w, j, f and a. Ctrl+B then l lists the windows by name, Ctrl+B then k lists the keys, and each move shows the name of the window you reach. See [docs/keys.md](docs/keys.md).
- **Windows that say their program's state in words.** The service windows read rig control, xara, Pat's web page and Direwolf from the service manager. The WSJT-X, JS8Call and fldigi windows start their program on request, and ask first when another program may hold the radio's sound card.
- **A quiet session for screen readers and Braille displays.** No status line, bells or activity alerts, no mouse, no color, and every line 40 characters or fewer, with the meaning first.
- **Plain words about what keeps running.** Leaving or closing the session names what keeps running outside it, and which of those can transmit.
- `./station-setup.sh --session-close` closes the session. It refuses while a window runs a program other than its shell.
- **tmux** can be installed from each system's packages, as a part in the setup's list or from the session's menu entry.
- The station status and the report for helpers show the session's state and the tmux version.
- A `docs` folder, with an index, the session guide and the keys page.

The session never keys a radio, never connects to a rig control port, and never starts, stops or restarts a service.

## 0.1.0

The first release: one script that sets up xara and Pat for Winlink email over radio, with rig control, WSJT-X, JS8Call, fldigi, flrig, flmsg, Direwolf, CHIRP, CQRLog, gpredict and QSSTV to add, all from one station profile.
