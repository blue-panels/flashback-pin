# flashback-pin

PIN unlock for the GNOME Flashback lock screen, like the PIN of Windows Hello
or of a phone:

- a short numeric PIN unlocks the locked screen, submitted automatically as
  soon as all its digits are typed; the account password works there too;
- after 3 wrong PINs (configurable) only the password is accepted, until it is
  entered; closing the unlock dialog does not give an attempt back;
- the password is required again when it was not entered for 72 hours
  (configurable);
- after a reboot or a logout, and for sudo, terminals and SSH, only the
  password works: those are untouched.

The PIN is not the account password. The password stays long; the PIN only
unlocks a session that the password opened.

## Install

```sh
sudo add-apt-repository ppa:bluepanels/flashback-pin
sudo apt install gnome-flashback-pin
```

Then log out and in again (or `systemctl --user restart gnome-flashback.service`),
open **Screen Unlock Settings** (Settings in the applications menu), press
**Change PIN…** and enter the PIN twice. Until a PIN is set the lock screen
works as before, with the password.

## How it works

| Part | Where |
| --- | --- |
| The lock screen | `gnome-flashback` with `patches/gnome-flashback/pin-unlock.diff` |
| PAM service: PIN or password | `/etc/pam.d/gnome-flashback-pin` |
| PIN check, run by `pam_exec` as the user | `/usr/libexec/flashback-pin/pin-check` |
| PIN change, run by `pkexec` | `/usr/libexec/flashback-pin/pin-set` |
| PIN hash of each user | `/etc/security/pin.d/<user>`, `root:<user>` 0640 |
| Settings window | `/usr/bin/flashback-pin-settings` |
| Settings | `~/.config/gnome-flashback/pin.conf` |
| Attempts and last password | `~/.local/state/gnome-flashback/pin-state` |

Before every PAM transaction the unlock dialog chooses the service:
`gnome-flashback-pin` while a PIN is allowed, or Ubuntu's own
`gnome-flashback`, which takes the password only. Once the password is
required, PAM itself refuses the PIN, whatever is typed. An attempt is counted
before the PIN reaches PAM; if the counter cannot be written, the dialog asks
for the password.

Without the PIN checker, without a PIN, or with the PIN switched off, the lock
screen asks for the password as it always did.

`gnome-flashback-pin` depends on `gnome-flashback-pin-support`, which only the
patched `gnome-flashback` provides. When Ubuntu publishes a new
`gnome-flashback`, apt keeps the patched one until the PPA has the new version
with the patch.

## Build

```sh
packaging/local-debs.sh                  # binary packages for this machine, in dist/local
NOSIGN=yes packaging/ppa-source.sh 1.0.0 resolute:26.04   # source packages, a dry run
UPLOAD=yes PPA=ppa:bluepanels/flashback-pin packaging/ppa-source.sh 1.0.0 resolute:26.04
```

A release is an annotated tag: its message becomes the changelog entry.
Pushing the tag runs the `ppa` workflow, which builds the series of the
repository variable `PPA_SERIES` (default `resolute:26.04`) and uploads them,
signed with the secret `PPA_GPG_KEY`. Run by hand, the workflow rehearses
unless asked to upload.

```sh
git tag -a v1.0.0 -m "First release."
git push origin v1.0.0
```

`packaging/fetch-gnome-flashback.sh` takes the `gnome-flashback` source Ubuntu
publishes for a series from Launchpad and applies the patch; it stops when the
patch no longer applies.

## License

GPL-3.0-or-later, as gnome-flashback.
