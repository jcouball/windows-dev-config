# windows-dev-config

Configuration for **sophon**, a Windows 11 Pro workstation used mainly for JRuby
development. Managed with [chezmoi](https://chezmoi.io).

Companion to [jcouball/mac-dev-config](https://github.com/jcouball/mac-dev-config) (macOS)
and [jcouball/ubuntu-dev-config](https://github.com/jcouball/ubuntu-dev-config) (Ubuntu).
This repo is scoped to one machine deliberately. It has no OS templating, so
every file is the file. The cost is that `topgrade.toml` and
`~/.claude/CLAUDE.md` exist in all three repos and will drift. The benefit is
that nothing here needs a conditional on the operating system.

The three are worked on together in
[jcouball/dev-config](https://github.com/jcouball/dev-config), the workspace
they are cloned into. Issues that span more than one of them are filed there.

| | |
| --- | --- |
| Host | sophon, Windows 11 Pro, build 26200 |
| Shell | PowerShell 7 (`pwsh`) |
| Terminal | Windows Terminal (managed) |
| Fonts | MesloLGS NF for terminals, Fira Code for the VS Code editor |
| Package manager | winget 1.29 |
| Runtimes | mise: runtimes and build tools pinned, linters at their newest release |
| WSL | 2.5.10 (Ubuntu 24.04.3, deliberately bare) |
| Remote access | OpenSSH server, keys only, from the LAN and the tailnet |
| Rebuild | certified on a clean VM |

---

## Contents

- **Do something**
  - [Rebuild from nothing](#rebuild-from-nothing): the emergency procedure
  - [Playbooks](#playbooks): everyday tasks, grouped by the layer that owns them
    - [Layer 2 — applications and core tools](#layer-2--applications-and-core-tools)
      - [Install an application](#install-an-application)
      - [Uninstall an application](#uninstall-an-application)
      - [Hold a version back](#hold-a-version-back)
    - [Layer 3 — language runtimes](#layer-3--language-runtimes)
      - [Upgrade a language version](#upgrade-a-language-version)
      - [Install a Ruby for one test run](#install-a-ruby-for-one-test-run)
      - [Add or move a gcc toolchain](#add-or-move-a-gcc-toolchain)
      - [Build Ruby from source](#build-ruby-from-source)
      - [Add a new runtime](#add-a-new-runtime)
      - [Pin a runtime for one project](#pin-a-runtime-for-one-project)
      - [Retire a runtime](#retire-a-runtime)
    - [Layer 4 and the editor](#layer-4-and-the-editor)
      - [Install a global CLI tool](#install-a-global-cli-tool)
      - [Install a VS Code extension](#install-a-vs-code-extension)
      - [Install a tool neither manager has](#install-a-tool-neither-manager-has)
    - [chezmoi](#chezmoi)
      - [Change a managed config](#change-a-managed-config)
      - [Start managing a new file](#start-managing-a-new-file)
      - [Stop managing a file](#stop-managing-a-file)
      - [Update everything](#update-everything)
      - [Find out what drifted](#find-out-what-drifted)
      - [Pull changes made elsewhere](#pull-changes-made-elsewhere)
    - [Main and stable](#main-and-stable)
      - [The hooks](#the-hooks)
    - [Re-certify the rebuild](#re-certify-the-rebuild)
      - [Record a run and move stable](#record-a-run-and-move-stable)
      - [The certified run](#the-certified-run)
      - [By hand](#by-hand)
    - [The certification VM](#the-certification-vm)
      - [Making a new checkpoint](#making-a-new-checkpoint)
- **Understand it**
  - [System tools vs project runtimes](#system-tools-vs-project-runtimes)
  - [The stack](#the-stack): the layers, and who owns what
  - [Repository layout](#repository-layout): every file, and two path traps
  - [Which shell](#which-shell)
  - [Remote access over SSH](#remote-access-over-ssh)
    - [Windows' own server, set up by a script](#windows-own-server-set-up-by-a-script)
    - [An admin login, and what limits it](#an-admin-login-and-what-limits-it)
    - [Tailscale](#tailscale)
    - [A second pwsh, just for sshd](#a-second-pwsh-just-for-sshd)
    - [What a session cannot do](#what-a-session-cannot-do)
    - [A long job over ssh](#a-long-job-over-ssh)
    - [Rex](#rex)
    - [Set up a client](#set-up-a-client)
    - [Connect from sophon to another machine](#connect-from-sophon-to-another-machine)
    - [Replace a key](#replace-a-key)
    - [Revoke a key](#revoke-a-key)
    - [Change the primary development machine](#change-the-primary-development-machine)
    - [Change sshd's settings](#change-sshds-settings)
    - [Bump sshd's pwsh](#bump-sshds-pwsh)
  - [Deploy key](#deploy-key): how a push from an ssh session authenticates
  - [Recreating this repo from scratch](#recreating-this-repo-from-scratch):
    not the machine
  - [How often to run what](#how-often-to-run-what)
- **Why it is the way it is**
  - [Ownership decisions](#ownership-decisions)
  - [Native JRuby development](#native-jruby-development)
  - [Static check](#static-check): what a pull request has to pass, and what
    that does not show
  - [Certification](#certification): the defects only a clean machine found
  - [Secrets](#secrets)
  - [Deliberately not managed](#deliberately-not-managed)
  - [Small gotchas](#small-gotchas)

---

## Rebuild from nothing

**The emergency procedure.** Neither detail below is optional. Both were found
the hard way on a clean VM, and without them the first step fails.

```powershell
# normal terminal
# --source winget is required: a fresh Windows image's msstore source fails its
# certificate check, and winget then refuses to auto-select a source
winget install twpayne.chezmoi --source winget

# NEW ELEVATED terminal - PATH is stale in the old one, and the manifest
# contains machine-scope packages that stall silently without elevation
chezmoi init --apply --branch stable jcouball/windows-dev-config
```

`stable` is the branch that holds the last certified commit;
[Main and stable](#main-and-stable) says how it moves. The rebuilt machine's
chezmoi source is then on `stable`. Leave it there until the configuration is
next changed on sophon, or a certification is to be run, and put it on `main`
then.

If the apply stops because a download failed, run `chezmoi apply` again from a
new elevated terminal. Every script is written to be run again.

Script 11 can stop the first apply with a warning to restart Windows: the
OpenSSH server capability sometimes needs a restart before its service exists.
Restart, open a new elevated terminal, and run `chezmoi apply`. chezmoi re-runs
script 11, which failed, and anything after it.

Script 11 can also stop saying that Windows would not install the OpenSSH
server, error `0x800f0950`. That is Windows Update: a new machine installs
updates in its first hour, and Windows will not add a capability while one is
going in. The cure is the same, and the script's warning gives it. Let Windows
Update finish, restart, and run `chezmoi apply` from a new elevated terminal.

This path is certified. It was run end to end on a clean Windows 11 Enterprise
25H2 VM as a different user. See [Certification](#certification) for what that
found.

Afterwards, by hand:

- Open Windows Terminal once, then run `chezmoi apply` again. Terminal
  generates its pwsh profile the first time it opens after pwsh is installed,
  and script 05 cannot set the default profile before that exists. The second
  apply does it. Script 05 is keyed on the file it has just changed, so
  `chezmoi status` lists it until one more apply, which finds nothing to do.
- If Windows Terminal or VS Code does not show `MesloLGS NF` or `Fira Code`
  after the first apply, restart the application. If it still does not, sign
  out of Windows and back in, because Windows loads a user's fonts at sign-in.
- Sign in to VS Code with GitHub and turn on Settings Sync. It brings the
  settings and the extensions, neither of which this repo manages.
- Sign in to Telegram: scan its QR code from the phone app.
- Sign in to Tailscale, so sophon can be reached from outside the LAN. See
  [Tailscale](#tailscale).
- Mark the LAN Private, or the firewall blocks SSH. Script 11 warns when no
  network is. In an elevated terminal, with the LAN adapter's name (`Ethernet`
  on sophon):

  ```powershell
  Get-NetConnectionProfile | Select-Object InterfaceAlias, Name, NetworkCategory
  Set-NetConnectionProfile -InterfaceAlias Ethernet -NetworkCategory Private
  ```

---

## Playbooks

One rule underlies all of them. **The repo must never lag the machine.**
Whenever you install, remove or re-pin something, the corresponding file goes
back into the repo in the same sitting.

### Layer 2 — applications and core tools

#### Install an application

```powershell
winget install <id>
Update-WingetManifest
# then commit it on a branch and open a pull request: see "Main and stable"
```

`Update-WingetManifest` is a function in the managed PowerShell profile. It
rewrites `winget-packages.json` from what is installed and strips the
deliberate exclusions, which `winget export` keeps re-adding. There is one:
`Microsoft.Outlook`, the new Outlook, which Windows installs itself.

**A portable package also goes in script 01's list.** A portable package is
one winget unpacks into `%LOCALAPPDATA%\Microsoft\WinGet\Packages`, with no
installer: `winget show --id <id>` says `Installer Type: portable`, or `zip`
for a portable program inside an archive. From winget 1.30, an import run from
an elevated terminal refuses these with "not permitted from an administrator
context on packages installed within the user scope", and the rebuild's import
is elevated. Script 01 therefore imports the packages named in its
`$portableIds` from a scheduled task that runs as the same user with no
elevated terminal behind it, and the rest as before. A portable package that
is in the manifest and not in that list is skipped by a rebuild, and
`tests\winget-install.tests.ps1` does not catch that: it checks only that
each name in the list is in the manifest.

**A package whose installer finds Windows Installer busy is imported again.**
Windows Installer runs one installation at a time, and an MSI started during
another ends with exit code 1618. `winget import` then goes on to the next
package. The other installation need not be winget's: winget counts the WSL
package as installed once it is registered, and the package's service goes on
installing `wsl.msi` for some seconds after. Script 01 reads winget's output
for packages that ended with 1618, waits 30 seconds and imports those again
one at a time, up to three times. If one is still not installed, because it
was busy every time or because a later try failed some other way, that is a
failed package, handled as the next paragraphs say.

**A package that will not install fails the apply, at the end.**
`winget import` exits non-zero when it tried to install a package and could
not, and names the package in what it prints. chezmoi stops at the first
script that exits non-zero, and script 01 runs before every other, so a
script 01 that exited 1 left a rebuilt machine with nothing after the winget
packages: no runtimes, no ssh server, no `verify.ps1`. One installer did that
on 2026-12-11, when Google Chrome's download no longer matched the hash in
winget's manifest. The script is in two parts for that reason:

- **Script 01 records the failure and exits 0.** It writes the time and one
  line for each package that failed to
  `%LOCALAPPDATA%\windows-dev-config\winget-failed.txt`, and the apply goes
  on.
- **Script 99 runs last and exits 1 while the record exists.** It prints the
  record, so the apply ends non-zero and says which packages are missing,
  after every other script has run. It runs on every apply, as script 15
  does.

**The apply still stops at script 01 in three cases.** It exits 1 there, as
it did for every failure before:

- **A package in script 01's `$neededIds` failed:** Git or PowerShell 7.
  Three scripts that run once exit 0 without doing their work when one of
  those is missing: the two numbered 02 leave out PowerShell 7's execution
  policy and its profile stub, and script 08 leaves Git's Unix tools off
  `PATH`. chezmoi would record them as done, and the package arriving later
  would not bring them back.
- **winget failed and named no package,** as when a source cannot be reached.
  The package that failed may then be a needed one. This is also what
  happens on a Windows that is not in English: script 01 reads winget's
  lines in English, and names no package from any other language.
- **The record could not be written or deleted.**

Add a package to `$neededIds` when a `run_once` script needs it and exits 0
without it. A script that exits 1 without its package, as 04 and 16 do, needs
no entry. Build Tools needs none either: script 98 installs it, with the C++
workload, and exits 1 until the workload is there. When script 98 fails,
script 99 does not run in that apply, and what winget could not install is
then in script 01's output and in `verify.ps1`.

The record is also what brings script 01 back. Script 01's text has the hash
of the record in it, beside the hash of the manifest, and chezmoi runs a
`run_onchange` script again when its text changes. So the apply after a
failure imports the manifest again. An import in which nothing failed deletes
the record, and the apply after that runs script 01 once more, because the
hash changed again. That run finds every package installed.

A machine with a record is not a certified one: the apply step exits 1, and
`verify.ps1` has a check that fails while the record exists.

One case of the exit code needs a second look: when a package found Windows
Installer busy, the code does not say whether that was all that failed. Once
the busy packages are installed, the script imports the whole part again,
which exits 0 only if winget has no failure left to report.

None of this proves every package is installed. A package winget cannot find
in its source is skipped, because the import is run with
`--ignore-unavailable`, and winget still exits 0. Script 01 then exits 0 with
that package missing, and chezmoi records it as done. winget prints "Package
not found" and the id when it happens.

#### Uninstall an application

```powershell
winget uninstall --id <id> --exact --purge
Update-WingetManifest
# then commit it on a branch and open a pull request: see "Main and stable"
```

The manifest has no cleanup semantics. Deleting a line never uninstalls
anything. It only stops a rebuild reinstalling it.

#### Hold a version back

```powershell
winget pin add --id <id>
winget pin list
winget pin remove --id <id>
```

Microsoft.Edge is pinned by script 12, because `winget upgrade --all` cannot
upgrade the copy Windows installed and Edge Update keeps it current anyway.
The script's header has the details.

### Layer 3 — language runtimes

These playbooks are this repo's steps around mise: which file changes, and how
the change gets back to the repo. The mise commands themselves, with what each
option is for, are in the [mise cheat sheet](https://github.com/jcouball/dev-config/blob/main/mise.md),
which every machine shares.

#### Upgrade a language version

```powershell
mise use -g ruby@4.0.7
chezmoi re-add ~/.config/mise/config.toml
# then commit it on a branch and open a pull request: see "Main and stable"
```

`mise use -g` rewrites `config.toml`, so that file must go back to the repo. It
is the declaration a rebuild replays.

`mise outdated --bump` lists the newer release of each pinned tool. `--bump` is
required: without it `mise outdated` looks only within an exact pin and reports
nothing for one. `mise upgrade --bump` would move every pin at once, `java`,
`ant` and Ruby included, so on this machine move one tool at a time with
`mise use -g`.

A Ruby bump normally needs no toolchain work. mise's postinstall hook links
the new Ruby to the shared toolchain for its gcc version as soon as it is
installed, and nothing is downloaded unless the new Ruby was built with a gcc
major that has no toolchain yet. The hook warns when that happens; see
[Add or move a gcc toolchain](#add-or-move-a-gcc-toolchain) and
[Ruby native extensions](#ruby-native-extensions--shared-toolchains-one-per-gcc-version).

The hook runs after every `mise use -g` and `mise install`, whether or not
mise installed anything, so a Ruby that was already on the machine, from a
test run say, is linked as well. What the hook cannot do is make a link that
needs administrator rights: from a terminal that is not elevated it only
warns. Its last lines say what each Ruby got. If one was not linked, run the
worker by hand, as
[Install a Ruby for one test run](#install-a-ruby-for-one-test-run) shows.

#### Install a Ruby for one test run

```powershell
mise install ruby@3.2
```

No `-g` and no `mise use`, so no default changes and `config.toml` is untouched.
The same hook links it, and its last lines say which toolchain it got:

```text
ruby 3.2.11 -> gcc15 (built with gcc 15), linked
```

If the hook did not run, a Ruby predates it, or the install was done from a
terminal that is not elevated and the Ruby will be used over SSH (see
[who makes the junction matters](#ruby-native-extensions--shared-toolchains-one-per-gcc-version)),
run the worker by hand. It is safe to rerun and works over SSH:

```powershell
& "$HOME\.local\bin\ruby-toolchains.ps1" -LinkOnly
```

Three things to know before installing one:

- **Do not run `ridk install` in it.** That puts a whole MSYS2 inside the
  Ruby, which RubyInstaller then uses in place of the shared toolchain, and
  which the next elevated run replaces with the link anyway.
- **A Ruby built with a gcc major that has no toolchain is linked to the
  nearest one.** The hook's output says so, with a warning. To give it a
  matching one, see [Add or move a gcc toolchain](#add-or-move-a-gcc-toolchain).
- **Ruby 3.0 and older are not linked.** They are `x64-mingw32` builds and the
  toolchains hold UCRT64 packages, so the hook reports them as left alone and
  they have no compiler from this repo.

#### Add or move a gcc toolchain

The pins are in `.chezmoidata.toml` under `[rubyToolchains.gcc]`. Each
toolchain is a date and the gcc version that date implies:

```toml
[rubyToolchains.gcc.15]
    date = "2026-04-29"
    version = "15.2.0"
```

The toolchain gets every UCRT64 package at the newest version MSYS2 had
published by that day. Add a block when a Ruby is linked with the warning
"there is no gccNN toolchain". To choose the date, list when MSYS2 published
each gcc, and take a day on which the major you want was the newest:

```powershell
(Invoke-WebRequest https://repo.msys2.org/mingw/ucrt64/).Content -split "`n" |
    Select-String 'ucrt-x86_64-gcc-\d[^"]*zst<' |
    ForEach-Object { $_.Line -replace '<[^>]+>', '' }
```

The last day before the next major appeared is the usual choice, because it has
that major's final build and the libraries of the same period. Check the same
listing for anything else that changed just before the day you pick. The
gcc 16 date stops one day short of OpenSSL 4 for that reason.

The Rubies have since crossed that line themselves. RubyInstaller's 4.1.0,
the pinned Ruby, ships OpenSSL 4.1, and the gcc 16 toolchain still holds 3.6.
A gem that links OpenSSL therefore builds against 3.6 while Ruby loads its own
4.1. That works for a gem that keeps to its own copy: `puma` was built that
way and served HTTPS to `net/http` in one process. It would not work for a gem
that hands an OpenSSL object from Ruby's own extension to its C code. If one
turns up, move the gcc 16 date past OpenSSL 4.

Then `chezmoi apply`. Script 06 builds the toolchain, about 1 GB and a few
minutes, and relinks any Ruby that was making do with a neighbour. If the
compiler in the result is not the `version` you wrote, the build fails and
says so.

To try a date before committing to it, build it somewhere else and leave the
Rubies alone. The worker carries the pins it was rendered with, so apply only
the worker, then run it by hand with another root:

```powershell
chezmoi apply ~/.local/bin/ruby-toolchains.ps1
& "$HOME\.local\bin\ruby-toolchains.ps1" -Root "$HOME\tc-test" -NoLink
```

Delete `~\tc-test` afterwards.

Adding to `packages` installs the addition in every toolchain on the next
apply. Removing a package from the list does not uninstall it. To move a
toolchain to another date, delete its folder under `~\.local\opt\msys2` and
apply, which builds it again from nothing; the Rubies linked to it need no
relinking, because the folder comes back at the same path.

**The old files have to still exist somewhere.** MSYS2 keeps years of old
package files on its server but promises nothing. Two copies stand behind it:

- `~\.local\opt\msys2\cache` keeps every package file a toolchain used and,
  per date, the list of files that set came to
  (`ucrt64\set-<date>-<id>.list`). Rebuilding a toolchain on this machine
  installs the dated packages from that list without asking any server.
- A release of this repo,
  [`ruby-toolchain-sets`](https://github.com/jcouball/windows-dev-config/releases/tag/ruby-toolchain-sets),
  keeps each set as one file, `set-<date>-<id>.tar`, holding the list, the
  packages and their MSYS2 signatures. A machine with no cache, which is any
  rebuilt machine, downloads the `.tar` for each toolchain it builds. The
  release also keeps the base archive, which the worker downloads from there
  if MSYS2's own release of it is gone.

The order is cache, then the release, then MSYS2's server. The server comes
last because it can no longer be relied on to produce the same set: once a
file is gone from its listing, the listing selects a different version, or
none. pacman checks every package against MSYS2's signing key wherever the
file came from, and the base archive against its pinned checksum.

A copy from the release is not trusted beyond that. It is unpacked beside the
cache, and nothing from it enters the cache unless the whole of it passes:
only ordinary files with plain names, the set's list, and every package the
list names with a signature that verifies and contents that match its file
name. A copy that fails is thrown away and the server is asked. After any
install from a recorded list, the script checks that every requested package
is installed; a list that left one out is deleted and the next source is
tried.

A build still needs the network for the MSYS-side build tools, which are not
dated.

**Upload a set once, after it is first built.** A new toolchain, a moved date
or a changed package list makes a set with a new name, and that set is built
from MSYS2's server because no copy of it exists yet. Once the apply has
succeeded, write the copies and add the new ones to the release:

```powershell
& "$HOME\.local\bin\ruby-toolchains-archive.ps1" -OutDir "$HOME\toolchain-sets"
gh release view ruby-toolchain-sets --repo jcouball/windows-dev-config --json assets --jq '.assets[].name'
gh release upload ruby-toolchain-sets --repo jcouball/windows-dev-config "$HOME\toolchain-sets\<new file>"
```

The first command writes a `.tar` for every set in the cache and copies the
base archive. The second lists what the release already has. Upload only the
files it lacks. `gh release upload` refuses a name that is already there, and
that is the point, since a file in the release is never replaced. A changed
`msys2Base` pin means a new base archive to upload as well. Delete
`~\toolchain-sets` afterwards.

Until a new set is uploaded, only this machine's cache holds it.

#### Build Ruby from source

Use a toolchain's own shell, with `MSYSTEM` set so it starts in the UCRT64
environment. Nothing from the Windows `PATH` reaches it:

```powershell
$env:MSYSTEM = 'UCRT64'
& "$HOME\.local\opt\msys2\gcc16\usr\bin\bash.exe" -lc 'gcc --version'
```

The package list includes the libraries Ruby's own build looks for: OpenSSL,
libyaml, libffi, zlib and gmp.

Ruby's build needs two programs the toolchain does not have: a Ruby that
already works, its "baseruby", and `git`. The toolchain's shell ignores the
Windows `PATH`, so neither is on it. Add both inside the shell, at the end of
`PATH` so that the toolchain's own programs still come first:

```powershell
$env:MSYSTEM = 'UCRT64'
& "$HOME\.local\opt\msys2\gcc16\usr\bin\bash.exe" -lc 'PATH=$PATH:$(cygpath -f - <<<$LOCALAPPDATA)/mise/installs/ruby/4.1.0/bin:$(cygpath -f - <<<$PROGRAMFILES)/Git/cmd; ruby --version; git --version; gcc --version'
```

The command has no quotes in it on purpose. Windows PowerShell 5.1 and pwsh 7
pass a double quote inside an argument to a program differently, so a quoted
path would work in one and not the other. `cygpath -f - <<<` reads the path
from its input, where bash does not split it at spaces, so a path with a
space in it, as `C:\Program Files` has, still works.

`git` is not optional. Without it `configure` records `HAVE_GIT='no'`, and
`make` then stops with "No rule to make target '../ruby/revision.h'".

To build, clone Ruby with Git for Windows as usual, then start the toolchain's
shell and work in it:

```powershell
git clone https://github.com/ruby/ruby.git "$HOME\ruby"
$env:MSYSTEM = 'UCRT64'
& "$HOME\.local\opt\msys2\gcc16\usr\bin\bash.exe" -l
```

```sh
PATH=$PATH:$(cygpath -f - <<<$LOCALAPPDATA)/mise/installs/ruby/4.1.0/bin:$(cygpath -f - <<<$PROGRAMFILES)/Git/cmd
home=$(cygpath -f - <<<$USERPROFILE)
cd "$home/ruby" && ./autogen.sh
mkdir -p "$home/ruby-build" && cd "$home/ruby-build"
../ruby/configure --prefix="$home/ruby-install" --disable-install-doc
make -j$(nproc)
make install
make test
```

The build goes in a folder of its own, so the checkout stays clean and a
second build with another toolchain can sit beside it.

**The result runs in the toolchain's shell and nowhere else, unless the
toolchain is on `PATH`.** `ruby.exe` loads `libgmp-10.dll` from the
toolchain's `ucrt64\bin`, and its extensions load OpenSSL, libyaml, libffi
and zlib from the same folder. Started from PowerShell it exits at once with
`-1073741515` (a DLL was not found) and prints nothing. To run it outside the
shell, put that folder first:

```powershell
$env:Path = "$HOME\.local\opt\msys2\gcc16\ucrt64\bin;$env:Path"
& "$HOME\ruby-install\bin\ruby.exe" -v
```

Done once, on 2026-11-19, with the gcc 16 toolchain and Ruby's `master` at
`5cefc5f` (4.1.0dev). No package had to be added to the toolchain. `configure`
took 4.5 minutes, `make` 7 minutes on 16 cores, `make install` 1 minute and
`make test` 2 minutes. The build folder came to 1.8 GB and the installed Ruby
to 0.5 GB. `make test` passed, and the built Ruby loaded `openssl`, `yaml`,
`fiddle`, `zlib` and `json` and reported GMP 6.3.0. `make install` skipped one
bundled gem, `syslog`, with "extensions not found or build failed".

Not done: `make test-all`, and a build with the gcc 14 or gcc 15 toolchain.

#### Add a new runtime

```powershell
mise registry | Select-String deno
mise use -g deno@2.5.1
chezmoi re-add ~/.config/mise/config.toml
```

That pins it to an exact version. For a tool that should follow its newest
release instead, name `latest`: `mise use -g deno@latest` writes
`deno = "latest"`.
[Pinned, or the newest release](#pinned-or-the-newest-release) says which to
choose.

#### Pin a runtime for one project

```powershell
cd ~/src/my-project
mise use node@26.5.0
mise install
```

No `-g`. That file belongs to the project's repo, never to windows-dev-config.

#### Retire a runtime

```powershell
mise uninstall ruby@4.0.6
mise unuse -g ruby
chezmoi re-add ~/.config/mise/config.toml
```

### Layer 4 and the editor

#### Install a global CLI tool

```powershell
npm i -g prettier markdownlint-cli
uv tool install yamllint
```

These live inside the runtime mise installed, so re-pinning that runtime loses
them. Record anything you would miss in `~/.default-npm-packages`.

#### Install a VS Code extension

```powershell
code --install-extension <publisher.name>
code --list-extensions
```

**Settings Sync owns these.** Install normally. This repo keeps no extension
list, so a rebuilt sophon gets its extensions when you sign in to VS Code and
turn Settings Sync on.

Settings Sync also carries the extension to the Macs and rama, which declare
theirs as well: in mac-dev-config's `.Brewfile` and ubuntu-dev-config's
`vscode-extensions.txt`. Add a line for it to each, or their `verify.sh` warns
about an extension that is installed and not declared.

#### Install a tool neither manager has

Do not hand-extract to `C:\Tools`. That is how Ant became invisible to every
inventory and was nearly deleted as vestigial. Use a chezmoi external:

```toml
# .chezmoiexternal.toml.tmpl
[".local/opt/thing"]
    type = "archive"
    url = "https://example.com/thing.zip"
    stripComponents = 1
```

### chezmoi

#### Change a managed config

```powershell
chezmoi re-add ~/.config/powershell/profile.ps1
# or, from the source side:
chezmoi edit ~/.config/powershell/profile.ps1 --apply
```

#### Start managing a new file

```powershell
chezmoi add ~/.gitconfig
# then commit it on a branch and open a pull request: see "Main and stable"
```

Never a path inside OneDrive or any synced folder. Use a stub that sources an
unsynced file instead.

#### Stop managing a file

```powershell
chezmoi forget ~/.some-file
```

`forget` drops it from the repo and leaves your copy alone. `destroy` deletes
both, so be sure.

#### Update everything

At sophon's desktop, first in an **elevated** terminal:

```powershell
winget upgrade --all
```

Then in a terminal that is **not** elevated:

```powershell
topgrade --dry-run
topgrade
```

The first command is for the packages that need administrator rights. From a
terminal that is not elevated, each of their installers shows an elevation
prompt of its own, and the run waits until it is answered. An elevated terminal
asks once, when it opens.

The second is for everything else. winget refuses to upgrade a portable package
from an elevated terminal, and topgrade is one. So are mise and Claude Code. The
first command reports them as failed when they are out of date, and topgrade's
winget step then upgrades them. Stay at the desktop for it: a package the first
command did not upgrade can still show a prompt.

Neither command updates Windows. Windows installs its own updates, and some wait
for a restart: when Start > Power says "Update and restart", do it.

The first run of a new major version of topgrade prints its breaking changes
and asks "Continue?". Read them, then answer yes.

**If `topgrade` is not found after a run was killed or the machine restarted
during one,** put it back, in a terminal that is not elevated:

```powershell
winget install --id topgrade-rs.topgrade --source winget --force
```

`self_rename` in `topgrade.toml` is why: topgrade moves its own exe to a folder
under `%TEMP%` while it runs, so that winget can replace it, and a killed run
never moves it back. Without `--force`, winget does nothing when there is no
newer version. A run that upgraded topgrade leaves the old exe in a `.tmp`
folder under `%TEMP%`, which can be deleted.

**On a rebuilt machine, `self_rename` starts off,** and topgrade cannot upgrade
itself. The winget step reports `FAILED` when there is a newer topgrade. Upgrade
it by hand once, in a terminal that is not elevated, and apply:

```powershell
winget upgrade --id topgrade-rs.topgrade --source winget
chezmoi apply
```

The comments in `topgrade.toml` say why. Open a new terminal afterwards, for the
changed `PATH`.

#### Find out what drifted

```powershell
chezmoi status
chezmoi diff
```

#### Pull changes made elsewhere

```powershell
chezmoi update --dry-run
chezmoi update
```

### Main and stable

A change merges to `main`. A rebuild clones `stable`. Between the two is a
certification.

| Branch | Holds | Moved by |
| --- | --- | --- |
| `main` | every merged change, certified or not | a pull request |
| `stable` | the last commit that was certified | `record.ps1`, and nothing else |

`main` is often ahead of `stable`, and that is the normal state, not a fault.
Several changes can merge and be certified together.

```powershell
chezmoi git -- fetch origin
chezmoi git -- log --oneline origin/stable..origin/main    # merged, not yet certified
```

sophon's own chezmoi source follows `main`, not `stable`. It is the one machine
this repo configures, so it is where the configuration is changed, and the
second half of a certification is the checks passing on it, so it has to take a
commit before the commit can be certified. `stable` is for
[Rebuild from nothing](#rebuild-from-nothing).

A sophon that has just been rebuilt is the exception. Its source is on
`stable`, which is what the rebuild cloned. `chezmoi update` there keeps
following `stable`, and `record.ps1` stops on a source that follows `stable`
and says so. Put the source on `main` before certifying or changing anything:

```powershell
chezmoi git -- fetch origin; chezmoi git -- switch main; chezmoi update
```

**Changing something on sophon** ends the same way whatever was changed, and
every playbook that says to commit on a branch means this. `chezmoi re-add` and
`chezmoi add` write to the source's working tree and commit nothing, and `main`
takes changes only through a pull request:

```powershell
chezmoi git -- switch -c fix/<what>
chezmoi git -- add -A                 # chezmoi add makes new files, which commit -a leaves out
chezmoi git -- commit -m "<what and why>"
chezmoi git -- push -u origin fix/<what>
gh pr create                          # in the source directory
# after the merge:
chezmoi git -- switch main; chezmoi update
```

While the pull request is open the source is on its branch, so the source and
the machine agree and `chezmoi status` is empty.

A ruleset stops `stable` being deleted or moved backwards. Nothing on GitHub
can check that a commit pushed to it was certified. `record.ps1` is what keeps
that true. It moves `stable` only to a commit it has just tagged, in the same
push as the tag.

mac-dev-config has two machines and so two roles, one following `stable`. Its
README describes them.

#### The hooks

That leaves one accident GitHub accepts: a commit made in a source that has
`stable` checked out, as a sophon that has just been rebuilt does, and then
pushed. Two git hooks in `.githooks/` stop it in the clone. They are the same
two as in mac-dev-config, in POSIX `sh`, because Git for Windows runs a hook
with its own `sh.exe`, whatever shell started git.

| Hook | Stops | Lets through |
| --- | --- | --- |
| `pre-commit` | a commit while `main` or `stable` is checked out | any other branch, and a detached `HEAD`, which is what a rebase commits with |
| `pre-push` | a push to `stable`, from any local branch, of a commit with no `certified/` tag | a commit that has the tag in this clone or gets it in the same push, which is what `record.ps1` pushes |

git runs a versioned hook only in a clone whose `core.hooksPath` names the
directory. Script 15 sets that in the chezmoi source on every apply, and the
checks cover it, by running the `pre-push` hook as well as reading the
setting. In any other clone:

```powershell
git config core.hooksPath .githooks
```

Scripts 15 and 99 are the two that run on every apply, so chezmoi always lists
them as still to run. `.chezmoi.toml.tmpl` leaves such scripts out of
`chezmoi status`, and the checks and `record.ps1` pass `--exclude=always`
themselves, so neither depends on that setting. A machine whose chezmoi config
was written before the setting existed lists
`.chezmoiscripts/15_git_hooks_path.ps1` and
`.chezmoiscripts/99_winget_failures.ps1` with an `R` in a bare `chezmoi status`
until the config is written again, which asks nothing:

```powershell
chezmoi init
```

The hooks are a guard against accidents, not a control. Each lives in one
clone, and `--no-verify` skips it. The rulesets are the control.

### Re-certify the rebuild

A pull request does not need a certification run to merge. It needs review, and
whatever shows the change itself works. `TESTING.md` says how to test a change
on sophon without changing the machine. The pull request says what was done.

Certify `main` when there is something on it that a rebuild should get, with
`main` applied on sophon first. A run takes 50 minutes to a little over an
hour, so one run usually covers several changes.

**What needs a run before it reaches `stable`:** anything a rebuild runs or
reads. That is a provisioning script, `winget-packages.json`, the mise
configuration, `.chezmoi.toml.tmpl`, `.chezmoidata.toml`, `.chezmoiexternal.toml.tmpl`,
`.chezmoiignore`, a managed file, and the checks, `verify.ps1.tmpl`.
A tightened check counts exactly as a changed script does, because the previous
run passed a test that no longer exists.

**What does not:** the README, `TESTING.md`, `CLAUDE.md` and the files under
`tests` and `.github`. A commit that changes only those can sit on `main` until the next run
takes it along. `certify.ps1`, `recertify-step.ps1`, `recertify-checkpoint.ps1`,
`recertify-vm.ps1` and `record.ps1` are
files chezmoi writes, so a change to one is in the tree a run builds; each is
tested by the next run it makes, and by its own tests where it has them.

**One run can cover several changes.** It certifies the tip of `main`, and
everything merged since the last tag is in that commit. When a run of several
changes fails, the logs usually name the script. If they do not, certify the
changes one at a time with `-Branch`.

**To try one change in the VM before it merges**, name its branch. At an hour
a run, this is for a new provisioning script or a change to the rebuild's own
commands, where a clean machine finds what nothing else does. Run it once,
after review, on the commit that will merge, because a new commit on the branch
means a new run.

One command, on sophon, elevated: from an elevated terminal, or over ssh, where
the session is elevated already.

```powershell
& "$HOME\.local\bin\certify.ps1"                    # certify main
& "$HOME\.local\bin\certify.ps1" -Branch <branch>   # try a change before it merges
& "$HOME\.local\bin\certify.ps1" -VerifyOnly        # run verify.ps1 in the VM as the last run left it
& "$HOME\.local\bin\certify.ps1" -NoReplace         # stop if the VM is running
```

Over ssh, a run stops when the session closes, so start it with
`start-detached.ps1`: [A long job over ssh](#a-long-job-over-ssh).

The three config repos' certification scripts take the same options, print the
same check lines and verdicts, and make the same tag.
[The certification script interface](https://github.com/jcouball/dev-config/blob/main/certification-interface.md)
says what they share. [Where this repo differs](#where-this-repo-differs) says
what is different here, and why.

A full run needs nobody once it has started. Most of the time is downloads. It:

1. Asks GitHub which commit the branch is at, and stops if the branch is not
   there. The VM clones from GitHub, so a branch has to be pushed.
2. Restores the VM's `clean-windows` checkpoint.
3. Runs [Rebuild from nothing](#rebuild-from-nothing) inside the VM, each part
   in a new process, as a person would use a new terminal: install chezmoi;
   `chezmoi init --apply`, elevated; open Windows Terminal once and apply
   twice more. One thing differs from the README's command: the branch.
   The README clones `stable`, and the run clones what is about to be
   certified, `main` or the branch given with `-Branch`.
4. Runs the checks, `verify.ps1`, in a new elevated pwsh.
5. Copies every log to `~\cert\<time>-<branch>`, and winget's own logs to a
   `winget` folder there.
6. Prints each step's outcome, the counts of the checks, and `CERTIFIED` or
   `NOT CERTIFIED`. The exit code is 0 only for the first.
7. Writes `result.json` in that folder: the verdict, the commit and the tree
   the VM built, what the VM was, and the counts of the checks. `record.ps1`
   reads it. A CERTIFIED run ends by printing the `record.ps1` command for it.

**The verdict.** `CERTIFIED` needs all of:

- every step ran and exited 0,
- the last line `verify.ps1` printed is its `VERIFY-COMPLETE` record, and the
  record counts no failed check, and
- the commit the VM built could be read, and is the one GitHub named before
  the checkpoint was restored. The two differ when the branch moved between
  that question and the VM's clone, and the run is then `NOT CERTIFIED`. A
  push after the clone does not matter: the run certifies the commit it names.

`certify.log` in that folder is the whole run as it was printed, `apply.log`
is the rebuild's own output, and `verify.log` is what `verify.ps1` printed.
The `winget` folder holds the log
winget keeps for each command it ran in the VM, and each installer's log
beside it. When a package was not installed, `apply.log` has the one line
winget printed and these have the reason. They are copied from every run,
about 7 MB, so a failed run's can be read against a good run's. winget names
each file for the package and the time:
`WinGet-<package id>.<version>-<time>.log` for an install, `WinGet-<time>.log`
for the command as a whole. For a branch run made before a merge, put the
verdict, the commit and the tree in the pull request.

The VM is left running as the rebuild left it, to be looked at. The next full
run restores the checkpoint.

**`-NoReplace`** keeps a run from doing that. With it, the run stops before
anything is changed while the VM is running. The VM is never deleted here, so
turning it off (`Stop-VM -Name sophon-cert`) is how to say it may be restored
over.

**`-VerifyOnly`** runs `verify.ps1` in the VM as the last run left it, and
nothing else. It takes a few minutes. Its verdict is
`CHECKS PASSED -- NOT A CERTIFICATION` or `CHECKS FAILED`, never `CERTIFIED`:
it did not rebuild the VM and does not know which commit the VM holds. It
writes no `result.json`, so it cannot be recorded. In the VM it works in a
new folder of its own and leaves the last run's logs where they are. The
`verify.ps1` it runs is
the one the VM's last apply wrote, so it is for looking into a failure, not
for trying a change to the checks.

**The checks verify outcomes, not exit codes.** A script returning zero has
proved nothing. They are in `dot_local/bin/verify.ps1.tmpl`, and what
they expect comes from the pins of the commit the VM was built from. They can
be run on sophon, in a new elevated shell:

```powershell
pwsh -File "$HOME\.local\bin\verify.ps1"
```

**What the checks print.** Sections, and under each one line per check:

```text
Tailscale
  PASS  Tailscale is running and starts with Windows
  FAIL  Tailscale stays connected with nobody signed in to Windows
        expected: ForceDaemon: true
        found:    ForceDaemon: false
  SKIP  Tailscale signed in not verified
        the certification VM is never signed in: that takes a person and a browser
```

`PASS` and `FAIL` are a check that was made. `WARN` is something unexpected
that a person should look at; no check uses it yet. `SKIP` is a check this
machine cannot make. There is one: the certification VM is never signed in to
Tailscale, because that takes a person and a browser. The VM is told by its
account, `certuser`. On sophon the same check is made, so a run there ends
with 0 excluded.

After the last section comes a summary, and then the completion record:

```text
VERIFY-COMPLETE <n> passed <n> failed <n> warnings <n> excluded
```

It is the last line `verify.ps1` prints. `certify.ps1` and `record.ps1`
require it to be the last line, because a run that died partway must not pass
as one that finished. The exit code is 1 if any check failed.

Two of the checks are not read-only. One runs `ruby-toolchains.ps1 -LinkOnly`,
as mise's hook does, which makes again any Ruby link it finds wrong. On a
machine with a bad link, running the checks repairs it. The other builds a gem
into a temporary folder and deletes the folder.

One of them needs explaining. Script 09 is a designed no-op on a clean VM, so
its check confirms nothing crept in, not that anything was deleted.

The SSH checks stop at the server's configuration. A login needs an authorized
private key, and none lives on the VM, so try one from an authorized machine
against sophon after the next real apply. The Rex checks stop short of a
connection for the same reason: they check that `rex` is on `PATH` once, in
`%ProgramFiles%\Rex Server`, that it runs, that the winget source is there,
and that `init.lua` has no error. Neither has a `SKIP` line.
Whether a client on another machine can
connect is something no machine can check about itself, on sophon or in the
VM, so it is not a check. The same goes for whether the ssh agent holds a key:
private keys are kept on one machine, and the agent here holds none by design.

**How it reaches the VM.** By PowerShell Direct, which needs no network. The
VM's firewall blocks ssh. That session has no desktop, and parts of the rebuild
need one, so it is used only to start each step and read its log. The step
itself runs as a scheduled task in the desktop session of the signed-in user,
which is why the checkpoint has to be taken while signed in.

**The password.** PowerShell Direct needs `certuser`'s password. The script
reads the first line of `~\.config\recertify\password.txt` if that file
exists, and asks otherwise, saying that it looked. Nothing typed is saved. The
file is what lets the script run over ssh, where nobody can be asked. It is a
plain file, which is acceptable for a password that opens nothing but a VM
with no network path to it. Do not reuse that password.

**A step that stops.** Each step's output goes to a file and its input stays
the console, so a program that stops to ask a question waits, as it would for
a person. Nobody answers. A step whose log has not grown for 30 minutes
(`-StallMinutes`) is reported as stalled, with the last lines of its log, and
the run ends. A rebuild that needs an answer has failed. The longest quiet
stretch in a good run is script 11 installing the OpenSSH server, which has
taken ten minutes.

**One run at a time.** A second run for the same VM refuses to start while one
is going, whether the first was started at the desktop or over ssh. It would
otherwise restore the checkpoint under the first.

**`-NoRestore`** runs the whole rebuild on the VM as it is, for trying the
script. Such a run ends with `NOT A CERTIFICATION` and exit code 2, whatever
its checks say.

**What it does not do.** It does not restart the VM. If script 11 asks for a
restart, the run ends as not certified with that message in the log; do the
rest by hand, below. It does not test an ssh login. And it changes nothing on
sophon except the folder under `~\cert`.

#### Where this repo differs

The other two config repos keep `certify.sh`, `verify.sh` and `record.sh` in a
`certification` directory and run them from a checkout. Here the three are in
`dot_local/bin`, chezmoi deploys them to `~\.local\bin`, and they run from
there. That is on purpose. `verify.ps1` is a template, so what it expects
comes from the pins of the commit the machine was built from, and the VM
checks itself with the copy its own apply wrote. So a run has no checkout to
compare a named branch with, and `-Branch main` is the same run as no option.
In the other two a named branch stops the run when the checkout is at another
commit.

The rest of what differs:

- **Logs.** A folder per run under `~\cert`, not a `certification/logs` in a
  checkout, because there is no checkout. The result `record.ps1` reads is
  `result.json` in that folder.
- **`-NoRestore`.** Only this repo has it.
- **One more condition for `CERTIFIED`.** A rebuild step that stalls or exits
  non-zero fails the run. In the other two the rebuild's exit status decides
  nothing. Here each step runs as a scheduled task with nobody to answer a
  question, and a step that stopped to ask one has failed whatever the checks
  find afterwards.
- **`-NoReplace`** stops while the VM is running. The other two stop when the
  VM exists, and here it always does.
- **Bad options.** PowerShell refuses an unknown parameter itself, with its
  own message and exit code 1, before the script runs. `certify.ps1`,
  `record.ps1` and `recertify-checkpoint.ps1` declare `[CmdletBinding()]` for
  that. Without it PowerShell
  accepts an unknown parameter in silence, and a mistyped `-VerifyOnly` would
  be a full run. Options that cannot go together exit 64, as in the other two.

#### Record a run and move stable

A run gives the VM's result only. To record it, on sophon, elevated, with the
commit applied there:

```powershell
chezmoi update                                   # after the merge, for a branch run
& "$HOME\.local\bin\record.ps1"                  # -DryRun shows the tag and makes nothing
```

`record.ps1` reads `result.json` from the newest run under `~\cert`, or from
the run folder given with `-Log`, then stops unless all of these hold:

- this machine is sophon, and the session is elevated,
- the run was CERTIFIED,
- the commit to certify is on `main` and has no `certified/` tag yet,
- `stable` is a commit of `main`,
- its tree is the tree the VM built,
- the chezmoi source on sophon is at that commit, with nothing uncommitted and
  nothing left for `chezmoi apply` to do, both before the checks run and after,
- the tag and `stable` can be pushed from this session, and
- `verify.ps1` passes on sophon with 0 warnings and 0 excluded, which is the
  real-hardware half. A warning or an excluded check there is a check that
  was not made.

It needs no password, so it can be run over ssh. The two checks that are not
read-only, described below, run on sophon as part of it.

It then shows the tag, creates it on the commit, and pushes the tag and
`stable` together, so both arrive or neither does. The push uses the
[deploy key](#deploy-key). It certifies the tip of `main` unless `-Commit`
names another commit. An older commit recorded with `-Commit` gets its tag and
leaves `stable` where it is. If the trees differ, certify `main` and record
that run.

Nothing is committed, so no pull request is needed to record a certification.
What a run found still goes under [Certification](#certification), which is a
change to this file.

#### The certified run

Each certification is an annotated tag on the commit it certifies, named
`certified/<date>-<short commit>`. The tag's message holds the result:

```powershell
chezmoi git -- fetch --tags
chezmoi git -- tag -l 'certified/*' --sort=-creatordate    # newest first
chezmoi git -- tag -n99 -l 'certified/*'                   # all of them, with results
```

```text
Certified 1a2b3c4 on 2026-11-24

Clean-machine result: 27 passed, 0 failed, 0 warnings, 1 excluded
Real-hardware result: 28 passed, 0 failed, 0 warnings, 0 excluded

Machine:      VM sophon-cert from checkpoint clean-windows, Microsoft Windows 11 Enterprise Evaluation build 26200, user certuser, computer DESKTOP-TVKM720
Host:         SOPHON, Microsoft Windows 11 Pro build 26300
Built from:   main
Tree:         <the tree of the commit>
```

A tag that exists always means both halves: the rebuild in the VM, and the
checks on sophon with the same commit applied. `Machine` and `Host` say what
each half ran on. They are not the same Windows. The VM is an evaluation copy
of the Enterprise edition, on whatever build its checkpoint has, and sophon is
Windows 11 Pro.

Tags made before 2026-12-05 give each result as `<n> of <n> checks passed`.
The four counts are what the other two config repos' tags have.

What changed between two certifications is in the commits between their tags:
`chezmoi git -- log <older tag>..<newer tag>`. A tag has one more line,
`Triggered by:`, when `record.ps1` was given `-Reason "<one line>"`. That is
for a trigger no commit records: a Windows feature update, a new checkpoint,
or a second run of a commit that has not changed.

The tags are not signed. A ruleset on `certified/*` stops one being deleted or
moved, so a record cannot change after it is made. To correct a wrong tag,
turn the ruleset off first, on purpose.

The certifications made before `record.ps1` existed are described under
[Certification](#certification), and have no tags.

#### By hand

When the script cannot be used, or to look at one step closely. On the host,
elevated:

```powershell
# every Hyper-V cmdlet needs elevation, and unelevated they return empty
# lists rather than errors
Restore-VMCheckpoint -VMName sophon-cert -Name 'clean-windows' -Confirm:$false
vmconnect.exe localhost sophon-cert
```

In the VM, run the [rebuild](#rebuild-from-nothing) **unmodified**. The point
is to test what this README says, not a convenient variant. Do both of its
steps: install chezmoi in an ordinary terminal, then in a new elevated one:

```powershell
Start-Transcript -Path "$HOME\bootstrap.log"
chezmoi init --apply --branch main jcouball/windows-dev-config
Stop-Transcript
```

`--branch main`, where the README's rebuild says `stable`, because a
certification builds what is about to be certified.

The transcript is not the whole log. Windows PowerShell does not record what
chezmoi's scripts write to the console, so `bootstrap.log` holds the start and
end times and only the last screenful of output. The full output exists only
in the terminal window. **Before closing that window**, right-click its tab,
choose Export Text, and save it as `$HOME\terminal.txt`.

Open Windows Terminal once, run `chezmoi apply` twice, then run the checks in
a new elevated shell:

```powershell
pwsh -File "$HOME\.local\bin\verify.ps1" | Tee-Object "$HOME\verify.txt"
```

Copy the logs out of the VM before reverting it. Run these on sophon, not in
the VM, in an elevated terminal, and one line at a time, because the second
line asks for `certuser`'s password, and a line pasted after it is typed into
that prompt.

```powershell
New-Item -ItemType Directory -Force "$HOME\cert" | Out-Null
$s = New-PSSession -VMName sophon-cert -Credential certuser
Copy-Item -FromSession $s -Path C:\Users\certuser\bootstrap.log, C:\Users\certuser\terminal.txt, C:\Users\certuser\verify.txt -Destination "$HOME\cert\"
Remove-PSSession $s
```

See [Certification](#certification) for why this exists and what it found.

### The certification VM

Hyper-V, Generation 2, 8 GB / 4 vCPU / 80 GB dynamic. Windows 11 requires TPM
2.0, so `Set-VMKeyProtector -NewLocalKeyProtector` must run **before**
`Enable-VMTPM`. Secure Boot uses the `MicrosoftWindows` template. Checkpoints
are standard ones, which capture memory, so a revert restores exactly.
Automatic checkpoints are disabled.

The guest account is `certuser`, a local account. Its password is in
1Password, under `sophon-config certification VM`, with the security-question
answers and the setup choices. The first VM was lost because
nothing recorded where the password was. Its `clean-windows` checkpoint had
been taken at the sign-in screen, so a restore landed on a lock screen nobody
could open, and the VM had to be rebuilt from the ISO. Take the checkpoint
while logged in.

The image is Enterprise Evaluation, which runs for 90 days from install and
then warns, and later shuts the VM down every hour. A restore does not reset
that clock, since it restores the install date with everything else.
`slmgr /rearm` inside the VM starts another 90 days, a limited number of
times, and it lasts only if a new `clean-windows` checkpoint captures it.
`recertify-checkpoint.ps1 -Rearm` does both. See
[Making a new checkpoint](#making-a-new-checkpoint), below. Every
`certify.ps1` run prints the days and the rearms left, and warns under 30
days.

The licence state of the `clean-windows` checkpoint, as
`recertify-checkpoint.ps1 -Rearm` printed it on 2026-12-22. The certification
run that restored the checkpoint later that day found 89 days and one rearm
left:

| | |
| --- | --- |
| Installed | 2026-10-22 |
| Licence expires | 2027-03-22 |
| Rearms remaining | 1 |

A rearm starts 90 days from the day it runs, so an early one throws the
remaining days away. With 30 days left as the earliest point worth doing it,
that is 2027-02-20. Update this table whenever a rearm is captured in a new
checkpoint. `recertify-checkpoint.ps1 -Rearm` ends by printing the new
numbers.

The one rearm left is the last this VM has. Done just before expiry, it carries
the VM to about 2027-06-20. After that nothing extends the licence. Restoring
an older checkpoint does not, because it has the same install date. The VM then
has to be made again from the evaluation ISO, which starts a new 90 days. This
README gives the VM's settings above but not the steps to build it, so write
them down when that is next done.

There are two traps. Connect with `vmconnect` **before** starting the VM, or
the "press any key to boot from CD" prompt expires and you land at
"No operating system was loaded". And every Hyper-V cmdlet needs elevation.
Unelevated they return empty lists rather than access-denied, so a checkpoint
can appear not to exist when it does.

**Automatic updates are turned off in the checkpoint.** A restored VM is as
old as its checkpoint, and Windows starts installing what it has missed. An
update that goes in while the rebuild runs makes script 11 fail (see
[the fourth certification](#the-fourth-certification-the-toolchain-copies-and-the-run-itself-november-2026)),
so whether a run passed depended on timing. The
checkpoint carries the policy that stops Windows scanning and installing by
itself:

```powershell
New-Item 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' -Force | Out-Null
Set-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' -Name NoAutoUpdate -Value 1 -Type DWord
```

The Windows Update service is left alone, because script 11 installs the
OpenSSH server through it; with the policy set, that install still works.
`recertify-checkpoint.ps1` sets the policy again in every checkpoint it makes,
and `certify.ps1` warns when the VM it restored does not have it. This
makes the VM unlike a new machine in one respect, on purpose. A new machine can
hit the same failure, and [Rebuild from nothing](#rebuild-from-nothing) says
what to do then.

The current `clean-windows` was taken on 2026-12-22 from the checkpoint of
2026-11-20, which is kept as `clean-windows-2026-11-20`, with the licence
rearmed. That one came from the first checkpoint, kept as
`clean-windows-2026-10-22`, with nothing changed but the update policy. The
current one still carries October's Windows. The restart that was pending in
the two older checkpoints is gone, because the rearm restarted the VM.

#### Making a new checkpoint

One command on sophon, elevated, makes a new `clean-windows` from the current
one and keeps the old one under a dated name. Do not run it while a
certification is running. The two share the VM, and each refuses to start
beside the other.

```powershell
& "$HOME\.local\bin\recertify-checkpoint.ps1"           # a new clean-windows from the current one
& "$HOME\.local\bin\recertify-checkpoint.ps1" -Rearm    # the same, with the licence extended first
```

A parameter the script does not have is refused by PowerShell before anything
runs, so a mistyped `-Rearm` does not make a checkpoint without the rearm.

It restores the source checkpoint, sets the update policy, checks the state,
waits for Windows' servicing to go quiet, and takes the checkpoint. It takes
six or seven minutes, with or without `-Rearm`, about half of it the wait. It
takes no checkpoint unless all of this holds:

- `certuser` is signed in,
- chezmoi is not installed and its source folder does not exist,
- the OpenSSH server capability is not present,
- the update policy reads back as set,
- automatic sign-in is off and no password is stored for it, and
- no `TiWorker` process has run for a full minute, within 20 minutes. A
  checkpoint taken while servicing is busy resumes in the middle of that work
  on every restore.

Those checks do not prove the VM is clean. They look for three things out of
everything a rebuild installs. The new checkpoint is clean because its source
was, which is why the script names the source and when it was made.

The new checkpoint is taken under a temporary name. Only then is the old
`clean-windows` renamed to `clean-windows-<the date it was made>`, with the
time added if that name is taken, and the new one given its name. If taking
the checkpoint fails, `clean-windows` is still the old one and `certify.ps1`
still works.

**It never deletes a checkpoint.** Each one kept holds a memory image of the
VM and a differencing disk. The script ends by listing the checkpoints, each
one's parent, and the size of the VM's folder. Removing old ones is a decision
for a person: `Remove-VMCheckpoint -VMName sophon-cert -Name <name>`.

**`-Rearm` extends the licence first.** A rearm needs a restart, and a restart
ends the signed-in session the checkpoint depends on. Automatic sign-in is the
only way back to a signed-in desktop without a person, so the script turns it
on for the one restart and off again. While it runs, the VM:

1. has its licence read. The script stops if no rearm is left, and if more
   than 30 days remain unless `-Force` is given;
2. gets automatic sign-in for `certuser`, with the password in the registry;
3. runs `slmgr /rearm`;
4. is shut down and started, and signs `certuser` in by itself;
5. has its licence read again. The script stops unless the days went up and
   the rearms went down by one;
6. has automatic sign-in turned off and the stored password removed.

The checks above then confirm that automatic sign-in is off. It is turned off
so that the checkpoint matches a new machine, which has none, not to keep the
password secret. The password opens nothing but this VM and is in a plain file
on sophon already. A checkpoint captures memory, so removing the registry
value does not prove the password is absent from the checkpoint. That is
accepted.

The restart changes more than the licence. It finishes whatever restart was
pending in the source. The script prints whether one was pending before and
after.

To try a new checkpoint before it replaces the real one, give it another
name, and certify from that:

```powershell
& "$HOME\.local\bin\recertify-checkpoint.ps1" -NewName clean-windows-test
& "$HOME\.local\bin\certify.ps1" -Checkpoint clean-windows-test
```

A tag records which checkpoint the VM was restored from, so a run from a test
checkpoint says so.

When there is no VM, or no clean checkpoint at all, none of this applies. The
VM has to be made again from the evaluation ISO, as the paragraphs above
describe.

---

## System tools vs project runtimes

The macOS `topgrade.toml` says:

> I use Topgrade to manage overall system and core tools, not the dependencies
> for individual software projects. This prevents a global update from
> accidentally breaking a project that depends on specific package versions.

**System and core tools** can be swept forward in bulk. **Project runtimes** are
pinned, and are never upgraded by a command that also upgrades your browser.
When adding something new, that question decides which layer owns it.

### Why `windows-dev-config` and not `dotfiles`

"dotfiles" is a Unix idiom. On Windows most of what is managed lives in
`%APPDATA%` and `%LOCALAPPDATA%`. Very little of it is dot-prefixed, so the name
would misdescribe the contents. `windows-dev-config` names the operating system
and the role, not a host, to match `mac-dev-config` and `ubuntu-dev-config`. It
stays tool-agnostic, so it survives if chezmoi is ever replaced. sophon is the
only machine it configures today.

---

## The stack

| Layer | Tool | Owns |
| --- | --- | --- |
| 0 | git + gh | **Transport.** If a setting exists only on the machine and not here, it is not managed and will be lost. |
| 1 | **chezmoi** | **Declaration and orchestrator.** Config file contents, and the manifest of what should be installed. Its scripts call the layers below; it installs nothing itself. |
| 2 | **winget** | **Applications and stable CLI tools.** Git, VS Code, Chrome, 1Password, Docker, `gh`, `jq`, `rg`, chezmoi itself. Driven from `winget-packages.json`. |
| 3 | **mise** | **All runtimes and tools.** Pinned exactly and never swept: ant, go, java, node, python, ruby, rust. Following their newest release: arbitre, lychee, markdownlint (an npm package, which mise installs by calling npm), shellcheck. See [Pinned, or the newest release](#pinned-or-the-newest-release). |
| 4 | npm, uv, gem, cargo | **Libraries and runtime-scoped tools.** `prettier`, `yamllint`, `@github/copilot`. Subordinate to layer 3. |
| 5 | **topgrade** | **Owns nothing.** Dispatches layers 2 and 4 plus VS Code, gh extensions and chezmoi, and runs `mise upgrade` for the layer 3 tools that follow their newest release. |
| 6 | WSL | **Escape hatch** for POSIX-only tooling: `skopeo`, `redis`, `htop`, GNU autotools. Separate machine, separate management. |

`mise activate pwsh` exports `JAVA_HOME`, `ANT_HOME`, `GOROOT`, `CARGO_HOME` and
`RUSTUP_HOME` as well as `PATH`. That is what lets it own the JDK, which `mvnw`
requires. Activation works in Windows PowerShell 5.1 too; only mise's `chpwd`
hook, and therefore per-directory switching, needs pwsh 7.

### Pinned, or the newest release

Each tool in `dot_config/mise/config.toml` is set one of two ways.

| Tool | Set to | Moves when |
| --- | --- | --- |
| ant | an exact version | the file is edited |
| go | an exact version | the file is edited |
| java | an exact version | the file is edited |
| node | an exact version | the file is edited |
| python | an exact version | the file is edited |
| ruby | an exact version | the file is edited |
| rust | an exact version | the file is edited |
| arbitre | `latest` | a new release is out and `mise upgrade` runs |
| lychee | `latest` | a new release is out and `mise upgrade` runs |
| markdownlint (`npm:markdownlint-cli`) | `latest` | a new release is out and `mise upgrade` runs |
| shellcheck | `latest` | a new release is out and `mise upgrade` runs |

**Pinned** is for a runtime, and for anything a build is tied to. A project
is built and tested against one version of its language, and the JRuby build
needs java 21 and ant 1.10.15. A pinned tool moves in a pull request that
edits the file: [Upgrade a language version](#upgrade-a-language-version).

**`latest`** is for a linter that reads files and that nothing is built
with. This repo's pull request check installs the newest shellcheck,
lychee and markdownlint on every run, so an older one on sophon passes a
file that the check then fails.

arbitre lints GitHub Actions workflows. It is a fork of actionlint that is
under active development; actionlint's last release was in March 2026.
Before version 3 arbitre was called jactionlint.

Two things about `latest`:

- **`mise install` does not move it.** On a machine with no version of the
  tool, `mise install` installs the newest release. Once a version is
  installed, `mise install` finds the tool installed and stops. A rebuild
  therefore gets the newest release of the day it runs.
- **`mise upgrade` moves it,** and leaves every pinned tool where it is.
  topgrade runs `mise plugins update` and then `mise upgrade` each week as a
  custom command (`AppData/Roaming/topgrade.toml.tmpl`). To move them by hand, run
  `mise upgrade`. mise marks the version it replaced to be pruned a day
  later.

`mise ls` shows which is which in its `Requested` column, and the version
each `latest` stands at in `Version`.

### How the layers call each other

```text
        github.com/jcouball/windows-dev-config
                       │
                       │  chezmoi update
                       ▼
                    chezmoi                 renders files, runs scripts
                       │
                       │  scripts invoke
          ┌────────────┼────────────┐
          ▼            ▼            ▼
        winget        mise       npm · uv
      apps & CLI    runtimes     libraries
          ▲            ▲            ▲
          └────────────┼────────────┘
                       │
                    topgrade                updates, never installs
```

Top-down is provisioning. Bottom-up is maintenance. The rule that keeps it
coherent is that **topgrade never introduces anything new.** If a tool appears
on this machine that isn't in the repo, something was installed without being
declared.

### Ownership rules

| Situation | Owner | Recorded in |
| --- | --- | --- |
| GUI app or stable CLI tool | winget | `winget-packages.json` |
| Language runtime, version matters | mise, pinned | `dot_config/mise/config.toml` |
| Linter that should match the newest release | mise, `latest` | the same file |
| Library inside a runtime | npm / uv / gem | `.default-npm-packages` etc. |
| Config file contents | chezmoi | the `dot_*` file itself |
| POSIX-only, no native build | WSL | WSL's own setup |

---

## Repository layout

```text
README.md                             this document (ignored, not deployed)
TESTING.md                            how a change is tested before it merges (ignored, not deployed)
.chezmoi.toml.tmpl                    PowerShell interpreter, -ExecutionPolicy Bypass
.chezmoiignore                        keeps README and the manifest source-only
.chezmoidata.toml                     pins: sshd's pwsh, the Ruby toolchains' dates, the fonts
.chezmoiexternal.toml.tmpl            sshd's pwsh, a pinned ZIP, one folder per version; the font files
.gitattributes                        * text=auto eol=lf
.githooks/pre-commit                  stops a commit on main or stable
.githooks/pre-push                    stops a push to stable of a commit that was not certified
.github/static-check.ps1              the static check: render, parse, lint and validate, applying nothing
.lychee.toml                          how the static check has lychee read links: offline, headings checked
.markdownlint.yml                     the rules the static check has markdownlint apply
.github/workflows/continuous_integration.yml   runs it on every pull request
winget-packages.json                  the winget packages; read by script 01, never deployed
administrators_authorized_keys        public keys for SSH; read by script 11, never deployed
sshd_config                           sshd's config; copied to C:\ProgramData\ssh by script 11

dot_ssh/config                        ssh from sophon: a Host block for each other machine
dot_claude/CLAUDE.md                  Claude Code: communication preferences, and how to work on each machine
dot_config/powershell/profile.ps1     mise activation, paging in a terminal; the real profile
dot_config/husky/init.sh              git hooks get mise on PATH
dot_config/mise/config.toml           the mise tools, each pinned or at `latest`; the setting that has mise call npm; the hook that links a new Ruby
AppData/Roaming/topgrade.toml.tmpl    update policy - NOT dot_config, see below
AppData/Roaming/rex/init.lua          Rex's config file, which sets nothing yet
dot_local/bin/sshd-pwsh-drift.ps1.tmpl   weekly, from topgrade: warn when sshd's pwsh lags
dot_local/bin/mise-path.ps1              put mise back on the user PATH after winget drops it
dot_local/bin/start-detached.ps1         start a command that outlasts the ssh session that started it
dot_local/bin/wait-detached.ps1          wait for that command, and exit with its status
dot_local/bin/ruby-toolchains.ps1.tmpl   build the MSYS2 toolchains, link each Ruby to one
dot_local/bin/ruby-toolchains-packages.sh   its helper: install MSYS2 packages as of a date
dot_local/bin/ruby-toolchains-archive.ps1   write each cached package set as a .tar, for the release
dot_local/bin/certify.ps1                 rebuild the certification VM and check it, in one command
dot_local/bin/recertify-step.ps1            its helper: one step of the rebuild, run inside the VM
dot_local/bin/recertify-checkpoint.ps1      make a new clean checkpoint of the VM, with -Rearm to extend its licence
dot_local/bin/recertify-vm.ps1              what those two share: the password, the lock, the waits, the licence
dot_local/bin/verify.ps1.tmpl     the checks a rebuilt machine has to pass

.chezmoiscripts/
  run_onchange_01_winget_install.ps1.tmpl          winget import, the portable packages separately; records a failure
  run_once_02_powershell_execution_policy.ps1      let 5.1 load the stubs at all
  run_once_02_powershell_profile_stubs.ps1         stubs at $PROFILE, wherever that is
  run_onchange_after_04_mise_install.ps1.tmpl      materialise the runtimes
  run_onchange_after_05_terminal_default_profile.ps1.tmpl   point Terminal at pwsh 7
  run_onchange_after_06_ruby_toolchains.ps1.tmpl   MSYS2 toolchains for native gems
  run_once_after_07_mise_shims_path.ps1            shims on user PATH, for cmd.exe
  run_once_after_08_git_unix_tools_path.ps1        Git's usr\bin on user PATH, for spawned Unix tools
  run_once_after_09_remove_stale_mise_version_pins.ps1   delete persisted MISE_*_VERSION env vars
  run_onchange_after_11_openssh_server.ps1.tmpl    SSH server: keys only, LAN and tailnet only, ZIP pwsh
  run_once_after_12_winget_pin_edge.ps1            keep winget upgrade --all off Edge
  run_onchange_after_13_register_fonts.ps1.tmpl    register the downloaded fonts for this user
  run_onchange_after_14_terminal_font.ps1.tmpl     set Terminal's font to MesloLGS NF
  run_after_15_git_hooks_path.ps1.tmpl             point the source's git at .githooks, on every apply
  run_onchange_after_16_tailscale.ps1              keep Tailscale connected with nobody signed in
  run_onchange_after_17_ssh_agent.ps1              run the ssh-agent, so a key's passphrase is typed once
  run_onchange_after_18_rex.ps1                    the Rex server, from its publisher's winget source
  run_onchange_after_19_no_pager.ps1               PAGER and GIT_PAGER for this user, so commands do not page
  run_onchange_after_20_rex_config_reload.ps1.tmpl   have a running Rex server read init.lua again, when the file changes
  run_once_after_98_build_tools.ps1                VS Build Tools C++ workload, late so that a failure costs no other script
  run_after_99_winget_failures.ps1                 fail the apply when script 01 recorded a failure, on every apply
```

Two scripts share the number `02` because they are one job, making PowerShell
load the managed profile. Writing a stub a shell refuses to execute
accomplishes nothing. They sort in the order they need to run, `e` before `p`.

### Two path traps

**`topgrade.toml` lives at `%APPDATA%`, not `~/.config`.** On macOS it's the Unix
location; on Windows it is not. Put it in the Unix location and it is silently
inert. `topgrade --dry-run` catches this. If steps you excluded still appear,
the config isn't being read.

**Anything in the source root without a leading dot becomes a target.**
`README.md` and `winget-packages.json` would be written to the home directory;
both are in `.chezmoiignore`. Dot-prefixed source files are ignored by chezmoi
automatically, which is why real dotfiles need the `dot_` prefix.

### The `after_` attribute is required, not stylistic

Targets are applied in lexicographic order, and `.chezmoiscripts/` sorts before
`.config/`, because `.ch` precedes `.co`. Any script depending on a
chezmoi-managed file must use `run_..._after_`, or it runs before that file
exists. See [Certification](#certification) for what that cost.

---

## Which shell

Keep the two ideas separate. The **terminal** is the window, and the **shell**
is what runs in it.

**Windows Terminal is the managed terminal.** It comes from the manifest, and
script 05 points its `defaultProfile` at pwsh 7. On a rebuild this lands one
apply late. Terminal generates its pwsh profile only when opened after pwsh is
installed, so the first apply skips the step, and the script is `run_onchange`
on `settings.json` so the next apply after Terminal has been opened finishes
it. Script 14 sets the font of every profile to `MesloLGS NF` the same way, and
waits for `settings.json` the same way. See
[Fonts](#fonts--downloaded-by-chezmoi-registered-by-a-script).

| Shell | Use it for |
| --- | --- |
| **PowerShell 7** (`pwsh`) | **Primary.** Everything here. `winget install Microsoft.PowerShell` |
| Windows PowerShell 5.1 | Avoid. `&&` and `\|\|` are parser errors, `Set-Content` defaults to ANSI rather than UTF-8, and a native command's stderr sets `$?` false even on a clean exit, which misfires constantly around `git` and `winget`. |
| Git Bash | POSIX scripts carried from the Mac. Also what runs git hooks. See `dot_config/husky/init.sh`. |
| WSL | Work that needs Linux. |
| cmd.exe | Never. |

### How the managed tools reach a shell

Two mechanisms, and knowing which one is carrying a given shell is the
difference between a five-minute diagnosis and an hour of it.

**`mise activate`, from the PowerShell profile.** The primary path. It injects
the tool directories into `PATH` and exports `JAVA_HOME`, `ANT_HOME`,
`GOROOT`, `CARGO_HOME` and `RUSTUP_HOME`. The JRuby build reads the first two,
so this is not optional and cannot be replaced by shims. PowerShell only.

**`%LOCALAPPDATA%\mise\shims` on the persisted user `PATH`.** Added by script
07. Real `.exe` files that re-dispatch through mise, so anything that reads
`PATH` finds them: cmd.exe, a 5.1 window whose policy is locked down, a GUI app
launched from Explorer. It resolves tools; it exports nothing.

**Both need `mise.exe` itself on `PATH`.** The profile activates only if it
finds `mise`, and a shim starts `mise` by name. winget puts it there, and an
upgrade of mise can take it away again
([winget-cli#6461](https://github.com/microsoft/winget-cli/issues/6461)). The
package stays installed, its directory leaves the user `PATH`, and every managed
tool fails in every shell with `mise-shim: failed to execute mise: program not
found`. That happened on sophon on 2026-11-09. `~\.local\bin\mise-path.ps1`
checks for it and puts the directory back. Script 04 runs it before
`mise install`, topgrade runs it after its winget step, and the profile runs it
when a new shell cannot find `mise`.

Script 08 uses the same channel to append Git for Windows' `usr\bin`, so
spawned Unix tools resolve outside Git Bash too. process_executer's spec suite
depends on `cat`, `false` and `sleep`. The persisted user PATH is the only
channel that reaches a `-NoProfile` shell, and Claude Code in VS Code runs
every command in one, so neither activation nor the profile can help it.

| Shell | Tools via | Why |
| --- | --- | --- |
| pwsh 7 | activation, plus shims | Profile loads; policy is `RemoteSigned` from a `powershell.config.json` inside its install directory |
| Windows PowerShell 5.1 | activation, plus shims | Only since script 02 set `CurrentUser` to `RemoteSigned`. Before that the stub was refused and the shell had nothing |
| cmd.exe | shims only | mise has no cmd.exe activation. There is no hook to install. Shims are the only route |
| pwsh 7 over SSH | activation, plus shims | sshd starts the ZIP copy at `~/.local/opt/pwsh-<version>`, which reads the same `$PROFILE` stub as the MSIX build |
| Git Bash | shims, prepended by `init.sh` | Only for git hooks, and only inside them. `mise activate bash` emits a Windows-form `;`-separated `PATH` that breaks a POSIX one. See `dot_config/husky/init.sh`. An interactive Git Bash still has neither |

The failure this fixed: `ruby` and `irb` were "not recognized" in both cmd.exe
and Windows PowerShell 5.1, for two unrelated reasons that presented
identically. 5.1 was refusing the profile stub under the default `Restricted`
policy, which is per-edition, so pwsh 7 was unaffected and hid it. cmd.exe was
never covered at all. Watch for `PSExecutionPolicyPreference` when diagnosing
this: an `-ExecutionPolicy Bypass` parent sets it, child processes inherit it,
and both editions then report a policy the real shell does not have.

### Commands run without a pager

A command run through Rex or ssh does not page its output, because script 19 sets
`PAGER` and `GIT_PAGER` to `cat.exe` in the user environment. The profile unsets
both variables in a terminal, so PowerShell still pages there. cmd.exe and Git
Bash do not.

### Documents is redirected to OneDrive

`$PROFILE` resolves under `C:\Users\james\OneDrive\Documents\...`. **chezmoi must
never manage a file inside a synced folder.** Both tools write the path
independently and produce `-SOPHON.ps1` conflict copies with no winner.

So chezmoi owns `~/.config/powershell/profile.ps1`, and one-line
stubs at `$PROFILE` source it. The stubs never change, so OneDrive has nothing
to conflict over. Script 02 writes them by asking each PowerShell edition for
`$PROFILE.CurrentUserCurrentHost` rather than constructing a path, which is
what makes the same code correct here and on a machine with no redirection.

---

## Remote access over SSH

This machine runs Windows' OpenSSH server, so another machine on the LAN or the
tailnet can run commands here. Each session logs in as james, starts pwsh 7 with the managed
profile, and so sees the same mise runtimes, `JAVA_HOME` and checkouts as a
terminal on the desk. Script 11 sets this up. The sections below cover
setting up a client, replacing a key, revoking one, and bumping pwsh.

### Windows' own server, set up by a script

The OpenSSH server is a Windows optional capability, not a winget package, so
the manifest cannot install it and script 11 does. The same script owns the
three settings outside the home directory that make it usable:
`C:\ProgramData\ssh\sshd_config`, the authorized keys beside it, and the
`DefaultShell` value under `HKLM:\SOFTWARE\OpenSSH`.

`sshd_config` is copied from the repo's `sshd_config`, not checked. An
earlier version edited one directive in Windows' default file and scanned the
rest for anything that could let a client in another way. That scan had to
parse the file the way sshd does and know every authentication method sshd
has, and each review found another spelling or method it missed. A copied
file needs neither. The repo's copy states only the authentication settings
and what differs from sshd's defaults, so everything else follows the sshd
Windows ships. An edit on sophon is overwritten by the next elevated apply;
[Change sshd's settings](#change-sshds-settings) says where to make one.

Two more files sit beside `sshd_config` on sophon. `sshd_config.applied` is
the config the server was last locked with: script 11 writes it at the point
it opens the firewall, so at rest it is identical to `sshd_config` and to the
repo's copy. It matters only during an apply that changes the config. The
server is still running the previous file then, and `.applied` is how script
11 knows that file is trusted, so a rejected replacement leaves the server
as it was instead of stopping it. `sshd_config.bak` is the previous file too,
but a scratch copy, written just before a replacement so a file that `sshd -t`
rejects in place can be put back. Nothing reads it afterwards.

### An admin login, and what limits it

Sessions log in as james so they share the runtimes and checkouts. A
dedicated non-admin account would need its own mise installs and its own
`chezmoi apply`, and scripts 01 and 03 assume an elevated run. That has a
cost. james is an administrator, and Windows does not filter an
administrator's token for a key login, so **every SSH session has full admin
rights.** Four limits narrow who can get one:

| Limit | Where |
| --- | --- |
| Keys only, from one file. `AuthenticationMethods publickey` allows nothing else, and the repo's `sshd_config` is the one sshd runs. Script 11 confirms both with `sshd -T` | `sshd_config`, script 11 |
| Port 22 answers only on Private networks, from the local subnet, and to a machine on the tailnet | firewall rule `OpenSSH-Server-In-TCP`, script 11; Tailscale's own `Tailscale-In` rules, which script 11 accepts. See [Tailscale](#tailscale) |
| No port, agent, X11 or tunnel forwarding. `DisableForwarding yes`, which no key option can override, and `restrict` on every key line as a second check | `sshd_config`, `administrators_authorized_keys` |
| A copy of a private key on a machine that travels has a passphrase, so a stolen copy of the file is useless. A copy on a machine that stays at home has none, so it works after a restart with nobody there to type one. sophon cannot enforce either | each client; on a Mac, the Keychain holds the passphrase |

The limits stop at who can log in. A session runs pwsh from
`~/.local/opt/pwsh-<version>` and loads `$PROFILE` and mise from the home directory, and
james can change all of that without elevation. So anything that can write to
james's home gets admin rights at the next SSH login. That is accepted, not
fixed. Windows does not treat UAC as a security boundary, so a process running
as james, an administrator, already has other ways to elevate. Moving pwsh out
of the home directory would close one of these paths and leave the profile and
mise open.

Locking each key to its client's address with `from=` was considered and
dropped. The firewall already confines logins to the LAN and the tailnet, so
`from=` only adds protection against a stolen key used from another device on
one of them. For a copy on a machine that travels, the passphrase covers that
case without locking a client out whenever its address changes. A copy on a
machine that stays at home has no passphrase, and is left to the home's own
security.

### Tailscale

sophon is on a tailnet, the Tailscale network the other machines are signed in
to, and has a name there: `sophon`. That is what makes `ssh sophon` work from
outside the LAN. The winget manifest installs Tailscale, and script 16 sets two
things a plain install leaves out:

- **Unattended mode.** Without it Tailscale connects only while someone is
  signed in at the desktop, so after a restart sophon would be out of reach.
  Script 16 runs `tailscale set --unattended=true`, and reads the setting back
  to see that it took.
- **The service starts with Windows.** The installer sets that. Script 16 puts
  it back if it has been changed.

**Signing in is done by hand, once.** It needs a browser:

```powershell
tailscale up --unattended
```

Open the address it prints on any machine and approve the login. Then, in the
[admin console](https://login.tailscale.com/admin/machines), turn off key
expiry for sophon. With it on, sophon leaves the tailnet after 180 days and has
to be signed in again at its console. Script 16 says when sophon is signed out.
The certification checks do not look, because the VM is never signed in.

A rebuilt sophon comes back as a new machine. Delete the old entry in the admin
console first, or the new one is named `sophon-1` and `ssh sophon` reaches
nothing.

**The firewall's default block does not cover the tailnet.** Windows Firewall
blocks an inbound connection that no rule allows, which is what keeps a port
with no rule off the LAN. Tailscale adds two inbound Allow rules of its own,
both named `Tailscale-In`, one for sophon's IPv4 tailnet address and one for
its IPv6. Each allows every program on every port, for whatever is addressed
to that address. So a machine on the tailnet reaches every port sophon listens
on that has no rule of its own, port 22 included. Tested on 2026-11-26 with a
listener on port 8099 and no rule for it: reachable from Neuromancer and from
rama over the tailnet, blocked from rama over the LAN.

**A Block rule still wins.** Windows Firewall puts an explicit Block rule
ahead of any Allow rule, Tailscale's included. Tested on 2026-11-27 with the
same listener: with a Block rule for TCP port 8099 the port could not be
reached over the tailnet, port 22 still could, and with the rule removed the
port was reachable again.

What limits the tailnet otherwise is who is on it. Only machines signed in to
this tailnet can send anything, and the tailnet's access rules, in the admin
console, say which of them may reach which ports. Those rules are not managed
here, and by default they allow everything. They are left that way on purpose:
only the owner's devices are signed in to the tailnet, and each may reach the
others. To keep a service off the tailnet, do one of these:

- Bind it to the loopback address or to sophon's LAN address.
- Add a Block rule for its port. It blocks the port from the LAN as well:

  ```powershell
  New-NetFirewallRule -DisplayName 'Block 3000' -Direction Inbound -Protocol TCP -LocalPort 3000 -Action Block
  ```

A Block rule for port 22 would shut ssh out, from the LAN and the tailnet
both. Script 11 looks at Allow rules only and would not notice it.

**Script 11 accepts those rules and no others.** It stops the apply when any
rule but its own lets SSH in. The exception is a rule whose every local
address is one address in Tailscale's ranges, `100.64.0.0/10` or
`fd7a:115c:a1e0::/48`, and is an address the adapter named `Tailscale` holds.
Such a rule lets SSH in from the tailnet alone. The range by itself would not do,
because carriers use `100.64.0.0/10` too. The rule is told by that address,
not by its name. `tests\openssh-server.tests.ps1` has the cases.

The exception holds only once sshd is locked. On a machine where sshd has not
been set up yet, script 11 starts it once on Windows' default config, which
allows passwords, and keeps every client away while it does. Tailscale's rules
would let the tailnet through, so with Tailscale connected the script stops and
says what to do: `tailscale down`, `chezmoi apply`, then
`tailscale up --unattended`. A rebuild does not meet this, because script 11
locks sshd in the apply that installs Tailscale, before anyone has signed in.

**Check a machine that has restarted with `ssh <name> hostname`, not
`tailscale ping`.** From the Mac app, `tailscale ping` to a machine that has
just restarted fails until some other connection is made to it. See
[dev-config#7](https://github.com/jcouball/dev-config/issues/7).

### A second pwsh, just for sshd

sshd is a Windows service, and a service cannot start the MSIX build of pwsh
that the manifest installs. Microsoft documents MSIX as unsupported for
remoting and for execution by system services, and its real `pwsh.exe` sits
under a versioned `WindowsApps` path that changes on every update. The MSI
build has neither problem, but Microsoft ships no MSI from PowerShell 7.7 on,
so choosing it would only defer the question.

The ZIP build is the same binaries with no installer.
`.chezmoiexternal.toml.tmpl` pins it, checks its sha256, and unpacks it to
`~/.local/opt/pwsh-<version>`, a path with no spaces. The version and checksum
live in `.chezmoidata.toml`. It is not on `PATH`, so interactive shells still
get the MSIX build. Both read the same `$PROFILE`, so a session gets the same
environment either way.

Each version gets its own folder because every SSH session runs this pwsh,
and a running pwsh holds its files locked. Replacing them in place could stop
partway and leave every login broken. A bump instead unpacks the new version
beside the old one. Script 11 switches sshd's `DefaultShell` once the new pwsh
starts, and deletes old folders no session is using.

The cost is a second copy that only updates when the pin changes. topgrade
runs `~/.local/bin/sshd-pwsh-drift.ps1` weekly, after its chezmoi step, so
drift surfaces within a week as a warning that prints the bump. It is a
topgrade command, not a chezmoi script that runs on every apply. A weekly
warning is often enough, and an apply should not start a second pwsh each
time. Script 15 is the one script that does run on every apply, and
`.chezmoi.toml.tmpl` leaves such scripts out of `chezmoi status`, which would
otherwise never come back empty.
Following the MSIX version automatically was rejected. It needs the MSIX
version when chezmoi renders its templates, which on a rebuild is before
script 01 has installed MSIX. It also changes the binary behind every admin
login without a commit to record it.

### What a session cannot do

- **Anything needing the desktop.** sshd sessions are non-interactive, so a
  GUI app cannot show a window you could see. Use the KVM, or sit at the
  machine.
- **Use stored credentials.** Expect `gh` and Git Credential Manager to fail
  inside a session; [Small gotchas](#small-gotchas) has the reason and the
  workaround.
- **Leave a job running.** sshd stops everything a session started when the
  session closes. [A long job over ssh](#a-long-job-over-ssh) starts one that
  carries on.

### A long job over ssh

`~\.local\bin\start-detached.ps1` starts a command that carries on after the
ssh session closes, and `wait-detached.ps1` waits for it from any later
session:

```powershell
& "$HOME\.local\bin\start-detached.ps1" -Log "$HOME\scratch\run.log" -- "$HOME\.local\bin\certify.ps1" -Branch main
& "$HOME\.local\bin\wait-detached.ps1" -Log "$HOME\scratch\run.log"
```

The first prints the job's process id, the log's path and whether the job is
elevated, and returns. The job writes everything the command prints to the
log and ends it with `DONE exit=<status>`. The second exits with that status
once the line is there. sshd runs a command with `pwsh -c`, which turns every
status but 0 into 1, so from another machine end the command with
`; exit $LASTEXITCODE`:

```sh
ssh sophon '& "$HOME\.local\bin\wait-detached.ps1" -Log "$HOME\scratch\run.log"; exit $LASTEXITCODE'
```

- **The command is a program and its arguments**, after `--`. Each argument
  reaches the program whole, so nothing is quoted twice. A pipeline goes in a
  `.ps1` file first, and so do arguments of more than about 6,000 characters
  together.
- **The program is a `.ps1`, `.exe`, `.com`, `.bat` or `.cmd` file.** Any
  other file is refused. Start a `.js`, `.vbs` or `.wsf` file with
  `cscript.exe`.
- **An argument to a `.cmd` or `.bat` file is refused** when it holds
  `& | < > ^ %` or a double quote, which cmd.exe reads as its own syntax. Put
  the call in a `.ps1` file and start that file. Or start the program the
  batch file starts: `bundle.bat` runs `ruby.exe` with the `bundle` script
  beside it, so give `start-detached.ps1` `ruby.exe`, then that script's path,
  then the arguments. An argument that holds a space or `, ; =` is passed in
  double quotes, so `%~1` is the argument and `%1` has the quotes.
- **An argument with a double quote is refused for the Windows Script Host**:
  `cscript.exe` and `wscript.exe`. The script host drops the quote.
- **Nobody can answer the job.** A `.ps1` that prompts fails at the prompt,
  and a program that reads standard input finds it at its end.
- **A process the command leaves running holds the `DONE` line back** until
  that process ends, even with its output sent to `nul`. Start such a process
  with `Start-Process -WindowStyle Hidden`.
- **Run `wait-detached.ps1` once `start-detached.ps1` has returned.**
- **The log must not exist yet.** Whoever starts the job names the log and
  removes it. The log names the program and not its arguments.
- **The job has a new logon's environment**, not the session's: a variable set
  in the session is not there.
- **Read the first word of the last line `wait-detached.ps1` prints**: `DONE`,
  `TIMEOUT` when `-TimeoutSeconds` passed with the job still running (exit
  124), or `LOST` when the job's process is gone and the log has no `DONE`
  line (exit 125).

A Rex terminal needs neither script, because the Rex server holds its jobs,
and cannot use the first: WMI refuses it. Use them for a job that needs the
administrator rights only an ssh session has.

### Rex

[Rex](https://www.superlogical.com/rex/) is a terminal with a server behind
it. The server holds the sessions, so a terminal opened on sophon from another
machine keeps running when that machine disconnects or sleeps, and can be
picked up again later. sophon has the server only. The clients are on the
Macs; the Windows client is in alpha and is not installed.

**Clients connect over ssh, and nothing else.** A client runs
`rex -S ssh://sophon ...`, which logs in with the key and `Host` block the
client already has and runs `rex` here. The server listens on no network
port, so there is no firewall rule for it and nothing to add to
[what limits a login](#an-admin-login-and-what-limits-it).

**Script 18 installs it**, not the winget manifest. The package,
`Superlogical.RexServer`, is in the publisher's own winget source, which has
to be added first, and it comes as an MSI and as a zip under one id.
`winget import` cannot say which, so the script runs `winget install` with
`--installer-type msi`. The MSI installs for every account into
`%ProgramFiles%\Rex Server` and puts that folder on the machine `PATH`,
which is where a client's connection looks. Rex's client reports "rex was not
found" when `rex` is not on the `PATH` an ssh session gets. A new connection
gets the new `PATH` at once. One that was open before the installation keeps
the old one, and an ssh client that shares connections (`ControlMaster`) can
hold one open for minutes. `Update-WingetManifest` needs no exclusion for
Rex, because `winget export` leaves out a package from an explicit source.

**No service.** The first connection starts a server for the account, and it
runs until Windows shuts down, with or without sessions. After a restart the
next connection starts it again, with nobody signed in. `rex server install`
would make a Windows Service that starts at boot; it is not used, because it
asks for the account's Windows password and keeps it with the service.

**`%AppData%\rex\init.lua` is managed and sets nothing**, so a change to
Rex's config file on sophon shows in `chezmoi status`. The server reads the
file when it starts and at `rex config reload`, which script 20 runs when the
file changes. A reload the server refuses fails the apply. `verify.ps1` checks
the file with `rex config check`.

**A Rex terminal is not elevated**, though the ssh session that started the
server is. For work that needs administrator rights, use a plain ssh session.

**Updating is by hand.** The source is added as explicit, so
`winget upgrade --all`, which topgrade runs, neither asks it anything nor
upgrades Rex. Stop the server first, from a shell on sophon, which ends every
session on it, because winget cannot replace the files of a running server.

```powershell
rex server stop
winget upgrade --id Superlogical.RexServer --source rex
```

Rex keeps its state and logs in `%LOCALAPPDATA%\rex`, which the repo does not
manage.

### Set up a client

The key is already listed in `administrators_authorized_keys`, so a client
needs only its own copy of the private half. Nothing changes on sophon. The
client is the primary development machine, so set one up when a machine takes
that role.

1. **Save the private key.** On the client, save the private key from the
   `id_ed25519_sophon` item in 1Password to `~/.ssh/id_ed25519_sophon`, and
   make it readable by its owner alone. ssh refuses a private key file that
   others can read. Delete any `id_ed25519_sophon.pub` left beside it from
   an earlier key. `ssh-keygen` reads a `.pub` file in place of the key it
   sits beside, so an old one makes the check in step 3 look for the old
   key.

   ```sh
   rm -f ~/.ssh/id_ed25519_sophon.pub
   chmod 600 ~/.ssh/id_ed25519_sophon
   ```

2. **Give the copy its passphrase, on a client that travels.** The passphrase
   is what makes a copied key file useless. On a client that stays at home
   the copy has none, so skip this step and the next. The passphrase is in the
   1Password item "sophon SSH key passphrase". `-N` puts it in the process
   list while `ssh-keygen` runs, about a second, which on a single-user Mac
   is acceptable.

   The `[ -n "$pass" ]` guard matters. If `op` fails, for example because the
   unlock prompt was dismissed, `-N ""` would leave the copy with no
   passphrase and print nothing different.

   ```sh
   pass=$(op item get "sophon SSH key passphrase" --fields label=password --reveal) &&
     [ -n "$pass" ] &&
     ssh-keygen -p -f ~/.ssh/id_ed25519_sophon -P '' -N "$pass"
   unset pass
   ```

   A copy that already has a passphrase is left as it is. The command stops
   with `incorrect passphrase supplied to decrypt private key`.

   This step and the next read the passphrase from 1Password, so it is never
   typed, pasted or written to disk. Copying it through the clipboard fails,
   because copying the next command from this README replaces it.

   Check: this fails with `incorrect passphrase supplied to decrypt private
   key`. If it prints a public key instead, the copy has no passphrase.

   ```sh
   ssh-keygen -y -P '' -f ~/.ssh/id_ed25519_sophon
   ```

3. **Store the passphrase in the Keychain**, on a Mac, so scripts and other
   non-interactive callers never meet a prompt. `ssh-add` gets the passphrase
   from a throwaway askpass script that asks `op` for it; the script holds the
   `op` command, not the passphrase.

   ```sh
   askpass=$(mktemp) && chmod 700 "$askpass" &&
     printf '#!/bin/sh\nexec op item get "sophon SSH key passphrase" --fields label=password --reveal\n' > "$askpass" &&
     SSH_ASKPASS="$askpass" SSH_ASKPASS_REQUIRE=force \
       ssh-add --apple-use-keychain ~/.ssh/id_ed25519_sophon
   rm -f "$askpass"
   ```

   Check: this prints the key's line from the agent. It removes the key from
   the agent and loads it back from the Keychain, so it proves the Keychain
   holds the passphrase, which is what survives a reboot. `ssh-add -l` alone
   shows only what the agent holds now. Your other keys stay loaded.

   ```sh
   ssh-add -d ~/.ssh/id_ed25519_sophon &&
     ssh-add --apple-load-keychain &&
     ssh-add -l | grep -F "$(ssh-keygen -lf ~/.ssh/id_ed25519_sophon | awk '{print $2}')"
   ```

4. **Give the client a host entry.** A Mac set up from mac-dev-config and a
   machine set up from ubuntu-dev-config already have it. On another client,
   add it to `~/.ssh/config`:

   ```text
   Host sophon
     HostName sophon
     User james
     IdentityFile ~/.ssh/id_ed25519_sophon
     IdentitiesOnly yes
     StrictHostKeyChecking accept-new
     ForwardAgent no
     WarnWeakCrypto no-pq-kex
     UseKeychain yes
     AddKeysToAgent yes
     ControlMaster auto
     ControlPath ~/.ssh/cm-%r@%h:%p
     ControlPersist 10m
   ```

   `sophon` is the name sophon has on the tailnet, so the entry works from
   anywhere the client has a network. It needs Tailscale running on the
   client and on sophon. See [Tailscale](#tailscale). With it off at either
   end, name sophon's LAN address from a client on the LAN:
   `ssh -o HostName=<sophon's address> sophon`. On sophon, this prints the
   address of the adapter with the default route:

   ```powershell
   (Get-NetIPConfiguration | Where-Object IPv4DefaultGateway).IPv4Address.IPAddress
   ```

   sophon gets that address from DHCP, so reserve it for sophon in the router.
   Without a reservation the lease can move it.

   `UseKeychain` is for a Mac. Leave the line out elsewhere, where ssh stops
   at it with `Bad configuration option`. It is what lets `ssh` read the
   passphrase back from the Keychain after a reboot; without it, anything
   non-interactive stops at a prompt it cannot answer. `ControlMaster` keeps
   one connection open for ten minutes, so a caller issuing dozens of short
   commands pays for the handshake once.
   `accept-new` records sophon's host key on the first connection and refuses
   one that changes later. After a rebuild of sophon, delete its old line with
   `ssh-keygen -R sophon`. `WarnWeakCrypto no-pq-kex` is for
   OpenSSH 10 clients, which warn on every connection that does not use a
   post-quantum key exchange. sophon's OpenSSH for Windows 9.5 offers none,
   and no server setting adds one. The risk, LAN traffic recorded now and
   decrypted later, is accepted; the option turns off only that warning.

   ssh takes the first value it finds for each setting, so this entry must
   come before any settings meant for every host. Settings at the top of the
   file outside a `Host` block apply to every host and win over this entry;
   move them into a `Host *` block at the end of the file. Left in place, a
   global `ForwardAgent yes` and `StrictHostKeyChecking no` would let another
   machine on the LAN pose as sophon without a warning and receive the
   forwarded agent, with every key in it. mac-dev-config's file is already
   in this order.

   Check: this prints `hostname sophon`, `user james`, the sophon key,
   `stricthostkeychecking accept-new` and `forwardagent no`. `ssh -G` prints
   the settings a connection would use without connecting, so it works before
   sophon is reachable.

   ```sh
   ssh -G sophon | grep -E '^(hostname|user|identityfile|stricthostkeychecking|forwardagent) '
   ```

5. **Check from the client.** All three should answer. An empty `JAVA_HOME`
   means the session ran without the profile; see
   [Small gotchas](#small-gotchas). `ControlPath=none` makes ssh log in
   afresh. Without it the command can travel over a connection `ControlPersist`
   has kept open, which after [Replace a key](#replace-a-key) is one the old
   key opened, and it would answer whether or not the new key works.

   ```sh
   ssh -o ControlPath=none sophon '$PSVersionTable.PSVersion.ToString(); $env:JAVA_HOME; ruby -v'
   ```

### Connect from sophon to another machine

sophon can open `neuromancer`, `cortex` and `rama` by name once it holds the
key for that machine. The private keys are kept on the primary development
machine, which is Neuromancer. sophon normally holds none, so `ssh rama` from
sophon is refused until it is given the key. It holds the keys only while it
is the primary development machine, and they come off when it stops being
that.

To give sophon the key for rama, copy it from Neuromancer:

```sh
scp ~/.ssh/id_ed25519_rama sophon:.ssh/
```

Then `ssh rama` on sophon connects. For another machine, use its name in place
of `rama`.

**Choose, for each copy, whether it keeps its passphrase.** sophon stays at
home, so the usual choice is none. Both work with the same config:

| The copy on sophon | To use it | After a restart of sophon | What a stolen copy of the file gives |
| --- | --- | --- | --- |
| Has its passphrase | `ssh-add` once, at the desktop, typing the passphrase | Fails until james has signed in at the desktop once | Nothing without the passphrase |
| Has none | Nothing | Works at once, with nobody signed in | The login it opens |

Either way, anything running as james on sophon can use the key with no
prompt. The difference is the restart, and the file.

**With its passphrase,** hand the key to the Windows ssh-agent, a service that
script 17 sets to start with Windows:

```powershell
ssh-add $env:USERPROFILE\.ssh\id_ed25519_rama
```

Without that, `ssh rama` asks for the passphrase on every connection. The
agent stores the key in the registry, under
`HKCU:\Software\OpenSSH\Agent\Keys`, so it still has it after a restart, with
nothing typed. `ssh-add -l` lists what it holds.

**With none,** take the passphrase off sophon's copy, and leave the key out of
the agent:

```powershell
ssh-keygen -p -f $env:USERPROFILE\.ssh\id_ed25519_rama
```

It asks for the old passphrase, and twice for a new one. Press Enter both
times. The copy on the primary development machine keeps its passphrase.

**Never put a key with no passphrase in the agent.** `ssh` uses the agent's
copy when there is one, and after a restart the agent refuses to sign until
someone has signed in. `ssh` does not go back to the file, so the connection
fails. Measured on 2026-11-28 with the deploy key, which has no passphrase, its
file in place and a copy in the agent, after a restart with nobody signed in:
`signing failed ... agent refused operation`, then `Permission denied`. With
`-o IdentityAgent=none`, and again once the key was out of the agent, the same
command connected. That is why the blocks
have no `AddKeysToAgent yes`, which would hand every key to the agent on its
first use. Tested without the option in sophon's own config:
`ssh -o AddKeysToAgent=yes` does add the key, with or without a passphrase.

**To take a key away, take it out of the agent first, then delete the file.**
Deleting the file alone leaves the agent's copy, which goes on working. So
take it out, and look at what the agent still holds:

```powershell
ssh-add -d $env:USERPROFILE\.ssh\id_ed25519_rama
ssh-add -l
```

Delete the file only when `ssh-add -l` has answered and does not list the
key. It answers with the keys the agent holds, one line each, or with `The
agent has no identities`. `ssh-keygen -lf <file>` prints the key's
fingerprint, to compare with those lines.

```powershell
Remove-Item $env:USERPROFILE\.ssh\id_ed25519_rama
```

- **`Error connecting to agent` means the service is stopped, not that the
  key is gone.** The agent's copy is in the registry and works again when the
  service starts. Start it, from an elevated terminal, and run the two
  commands again: `Start-Service ssh-agent`.
- **`ssh-add -d` fails for a key that was never in the agent,** which is every
  key with no passphrase: `Could not remove identity ... agent refused
  operation`. That is why the test is what `ssh-add -l` lists, not whether
  `ssh-add -d` succeeded.
- **If the file is already gone,** `ssh-add -d` takes a public key file in its
  place, and `ssh-add -D` empties the agent.

What was measured about the agent, all on 2026-11-28, in ssh sessions into
sophon that logged in with a key:

- **A session can use a key the agent holds, while james is signed in at the
  desktop.** `ssh-add -l` listed the keys, `ssh-add -T` signed with one, and
  `ssh-add` added one.
- **After a restart, the agent gives up no key until james signs in at the
  desktop.** With nobody signed in, `ssh-add -l` still listed the keys, and
  every use was refused. `ssh-add -T` said `agent refused operation`, and a
  connection failed with `signing failed ... agent refused operation`. Once
  james had signed in at the desktop, the same commands in a new ssh session
  worked, with nothing typed for the keys. The agent keeps each key encrypted
  for the account, and Windows can decrypt it only after a sign-in with the
  password, which a key login is not; that reason is inferred from the
  result, not tested.
- **One sign-in after a restart is enough.** The agent went on giving up keys
  with the desktop locked, and after james had signed out, with nobody signed
  in, four minutes later as well. Not measured: longer than those four
  minutes.
- **Only a session with no terminal cannot type a passphrase.** A key that
  has a passphrase, and is not in the agent yet, fails in a command run as
  `ssh sophon <command>`, which has no terminal to ask on. `ssh sophon` by
  hand has one, as does `ssh -t sophon <command>`. In such a session
  `ssh-add` asked for a key's passphrase and added the key. So add it at the
  desktop or in a session by hand. That was measured while james was signed
  in at the desktop, and not after a restart with nobody signed in.
- **In an ssh session, send what `ssh` writes to a file, not to a pipe.**
  [Small gotchas](#small-gotchas) has the reason.
- **The blocks use the tailnet names,** so Tailscale has to be running on
  sophon and on the other machine.
- **A machine's host key is trusted the first time it is seen.** The blocks
  set `StrictHostKeyChecking accept-new`, which writes the key to
  `known_hosts` and refuses a different one later. Without it the first
  connection asks, and in an ssh session nobody can answer.

### Replace a key

Replacing the key locks out every machine that holds a copy, normally only
the primary development machine, until it has the new private half. The steps
are for a Mac with the 1Password CLI (`op`).

1. **Choose a passphrase.** Generate one in 1Password and save it there. The
   copy a Mac keeps in its Keychain is lost with the Keychain, so 1Password
   is the copy that survives a new Mac. The 1Password CLI (`op`) does it, saving to
   your default vault. It creates the item only if none exists, because
   1Password allows duplicate titles and `op item get` refuses a title that
   matches two items. Re-running this reuses the passphrase the key already
   has.

   ```sh
   op item get "sophon SSH key passphrase" > /dev/null 2>&1 ||
     op item create --category password --title "sophon SSH key passphrase" \
       --generate-password='letters,digits,symbols,32' > /dev/null
   ```

   Check: this prints `1`. Anything higher means duplicate items; delete the
   extras in 1Password before step 2.

   ```sh
   op item list --categories Password | grep -c 'sophon SSH key passphrase'
   ```

   Step 2 reads the passphrase from 1Password, so it is never typed, pasted or
   written to disk. Copying it through the clipboard fails, because copying the
   next command from this README replaces it.

2. **Generate the new key.** The passphrase is what makes a copied key file
   useless, so never generate this key without one. `-N` puts the passphrase
   in the process list while `ssh-keygen` runs, about a second, which on a
   single-user Mac is acceptable. The comment names the account and the Mac
   that made the key. `ssh-keygen` asks before it writes over the old key
   file. Answer `y`.

   The `[ -n "$pass" ]` guard matters. If `op` fails, for example because the
   unlock prompt was dismissed, `-N ""` would create a key with no passphrase
   and print nothing different.

   ```sh
   pass=$(op item get "sophon SSH key passphrase" --fields label=password --reveal) &&
     [ -n "$pass" ] &&
     ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519_sophon \
       -C "$USER@$(scutil --get LocalHostName | tr '[:upper:]' '[:lower:]') to sophon" \
       -N "$pass"
   unset pass
   ```

   Check: this fails with `incorrect passphrase supplied to decrypt private
   key`. If it prints a public key instead, the key has no passphrase; delete
   both files and generate it again.

   ```sh
   ssh-keygen -y -P '' -f ~/.ssh/id_ed25519_sophon
   ```

   Check: this prints `match`, proving the 1Password passphrase opens the key.

   ```sh
   [ "$(ssh-keygen -y -f ~/.ssh/id_ed25519_sophon \
          -P "$(op item get "sophon SSH key passphrase" --fields label=password --reveal)" |
        cut -d' ' -f1-2)" = "$(cut -d' ' -f1-2 ~/.ssh/id_ed25519_sophon.pub)" ] && echo match
   ```

3. **Replace the private key in 1Password.** Put the new
   `~/.ssh/id_ed25519_sophon` in the `id_ed25519_sophon` item, in place of
   the old one.

4. **Replace the public key line**, in a clone of the windows-dev-config repo
   on the Mac. The `restrict,pty` prefix is required; the header of
   `administrators_authorized_keys` says what each option does. This prints
   the new line:

   ```sh
   cd ~/github/jcouball/dev-config/windows-dev-config
   git switch -c replace-sophon-key
   printf 'restrict,pty %s\n' "$(cat ~/.ssh/id_ed25519_sophon.pub)"
   ```

   Open `administrators_authorized_keys` and replace sophon's key line, the
   one line that is not a comment, with it. Commit only the key file, and
   merge it through a pull request:

   ```sh
   git commit administrators_authorized_keys -m "Replace sophon's SSH key"
   git push -u origin HEAD
   gh pr create --fill
   ```

5. **Apply on sophon**, after the pull request is merged, from an
   **elevated** terminal. The key file's hash is in script 11, so a changed
   key re-runs it. Run it at the machine or over a session that is already
   open, because the old key stops working once script 11 has rewritten the
   server's copy.

   ```powershell
   chezmoi update
   ```

6. **Set the clients up again.** On the Mac that made the key, the new file
   is in place with its passphrase, so do steps 3 to 5 of
   [Set up a client](#set-up-a-client). On each other machine that held the
   old key, do all of it.

### Revoke a key

Delete its line from `administrators_authorized_keys`, merge, and run an
elevated `chezmoi update`. Script 11 rewrites the server's copy, so sophon
refuses new logins with that key. It does not end connections already open,
including a client's `ControlPersist` connection, which lasts ten minutes
after its last use. To cut those off too, end the connection processes from
an elevated terminal. Each connection has its own `sshd.exe`, and restarting
the service does not touch them, so the service's own process is left alone
and the rest are stopped. This drops every SSH session, not just the revoked
client's:

```powershell
$service = (Get-CimInstance Win32_Service -Filter "Name='sshd'").ProcessId
Get-Process sshd, sshd-session -ErrorAction SilentlyContinue |
    Where-Object Id -ne $service | Stop-Process -Force
```

The key keeps working until an elevated apply succeeds. An unelevated run,
such as topgrade's, cannot write under `C:\ProgramData`, and script 11 stops
at its elevation check. Removing the last key leaves nobody able to log in, and
script 11 warns to say so.

### Change the primary development machine

One machine at a time is the primary development machine, the one the
configuration repos are worked on from. Today it is Neuromancer. Any of the
four can take the role. What follows the role, on sophon:

| What | While sophon has the role | While it does not |
| --- | --- | --- |
| The other machines' ssh keys | a copy of each | none |
| `gh` | logged in | logged out |

sophon's chezmoi source follows `main` either way, and its
[deploy key](#deploy-key) stays.

`gh` holds the account's GitHub login, which can write to every repository the
account can. So it is logged in only where the work needs it, like the keys.
sophon needs it for nothing else, because `record.ps1` pushes with the
[deploy key](#deploy-key), and `chezmoi update` fetches a public repo.

topgrade runs the same either way. Its `gh` extensions step reports `SKIPPED`
where `gh` is logged out.

The new machine takes the role before the old one gives it up, so the keys can
be copied from one to the other.

**When sophon takes the role:**

1. Give it the key of each other machine, and choose for each copy whether it
   keeps its passphrase:
   [Connect from sophon to another machine](#connect-from-sophon-to-another-machine).
2. In a terminal at sophon's desktop, run `gh auth login`. The login goes into
   Credential Manager, which an ssh session cannot reach. See
   [What a session cannot do](#what-a-session-cannot-do). So `gh` works at
   the desktop and not over ssh, whether or not it is logged in.

**When sophon gives the role up:**

1. Take the other machines' keys away, as the same section says: out of the
   agent first, then delete the file. The deploy key is not one of them and
   stays, because `record.ps1` pushes with it.
2. In a terminal at sophon's desktop, run `gh auth logout`.

**Then say where the role went.** Each of the three READMEs names the primary
development machine, in this section and wherever it says "which is
Neuromancer". Change those. Then update the 1Password secure note "Lost or
stolen machine, and drive disposal", which lists what each machine holds.

### Change sshd's settings

Edit `sshd_config` in the repo, merge, and run an elevated `chezmoi update`.
Script 11 checks the repo's file before touching the server's, with `sshd -t`
for syntax and `sshd -T` for passwords off and keys from the managed file,
copies it into place when the server's copy differs, and restarts sshd so the
new file is the one new connections get. Open sessions, including one running
the apply, are not ended by the restart. Each has its own `sshd.exe`, which
keeps the config and shell it started with until it closes. A file that fails
a check never reaches the server, which keeps running the file it was last
locked with, the one
`sshd_config.applied` records. An edit made directly in
`C:\ProgramData\ssh\sshd_config` lasts until the next elevated apply.

### Bump sshd's pwsh

When the weekly topgrade run warns that sshd's pwsh is behind the interactive
one, under its `sshd pwsh drift` step, it prints the new `version` and a `gh`
command that returns the matching `sha256`. Both go in `.chezmoidata.toml`.

Each version unpacks into its own folder, `~/.local/opt/pwsh-<version>`, so a
bump never overwrites a pwsh an SSH session is running, and open sessions can
stay open. Script 11 switches sshd to the new folder once that pwsh starts, so
the apply that does the bump must be **elevated**. An unelevated apply, such as
topgrade's, unpacks the new folder but fails at script 11, and sshd keeps the
old version until an elevated apply runs.

Start a branch in the source directory, edit the two values, and apply. The git
commands go through `chezmoi git`, because `chezmoi cd` starts a new shell, so
commands chained after it never run there.

```powershell
chezmoi git -- switch -c bump-sshd-pwsh
code --wait "$(chezmoi source-path)\.chezmoidata.toml"
chezmoi apply
```

Check: this prints that sshd's pwsh matches the interactive one, which also
proves the new version runs and that sshd now starts it.

```powershell
& "$HOME\.local\bin\sshd-pwsh-drift.ps1"
```

Script 11 keeps the old folder through this apply and deletes it the next
time it runs, with the next key change or bump. A connection a client keeps
open between commands, which the `ControlPersist` setting in the
[client config](#set-up-a-client) does for ten minutes, starts the shell its
sshd process read at login, even after `DefaultShell` changes, so deleting
the folder at once would break that connection's next command. Folders older
than that are deleted in the same apply unless a session is still running one.

Commit only the pin, and merge it through a pull request:

```powershell
chezmoi git -- commit .chezmoidata.toml -m "sshd pwsh 7.6.7 -> 7.6.8"
chezmoi git -- push -u origin HEAD
gh pr create --repo jcouball/windows-dev-config --head bump-sshd-pwsh `
  --title "sshd pwsh 7.6.7 -> 7.6.8" --body "Bump the pwsh ZIP that sshd runs."
```

After it merges, put the source directory back on `main`, or later
`chezmoi update` runs stay on the branch:

```powershell
chezmoi git -- switch main
chezmoi git -- pull
```

---

## Deploy key

`chezmoi update` fetches this repo over https with no credential, because the
repo is public. A push needs one, and an ssh session has none. `gh` and Git
Credential Manager both keep their GitHub login in Credential Manager, which
shows no saved credentials in a session that logged in with a key.
[Small gotchas](#small-gotchas) has the reason.

So sophon has a deploy key, an ssh key that GitHub accepts for this repo alone,
with write access. Only a push from the chezmoi source uses it. It is there so
a certification can be recorded as a tag from an ssh session
([issue 29](https://github.com/jcouball/windows-dev-config/issues/29)).

| What | Where |
| --- | --- |
| Private key, no passphrase | `C:\Users\james\.ssh\id_ed25519_windows_dev_config_deploy` on sophon |
| Public key | this repo's deploy keys on GitHub, titled `sophon: push certified tags`, with write access |
| GitHub's host keys | `C:\Users\james\.ssh\known_hosts` on sophon |
| Push URL and ssh command | the git config of the chezmoi source, `C:\Users\james\.local\share\chezmoi\.git\config` |

The key has no passphrase because the push runs with nobody there to type one.
The ssh-agent could not hold it for that push. After a restart the agent gives
up no key until someone signs in at the desktop, as
[Connect from sophon to another machine](#connect-from-sophon-to-another-machine)
says, and the push uses the ssh that Git for Windows ships, which does not use
the Windows agent.

**None of this is managed by chezmoi.** The key is a secret made by hand on the
machine, as [Deliberately not managed](#deliberately-not-managed) says, and the
two settings are in the chezmoi source's own git config, which a new
`chezmoi init` does not have. After a rebuild, set it up again with a new key
and delete the old one from GitHub. The key is not in 1Password, because it is
useful on sophon alone, and making a new one takes less time than restoring it.

**What the key can do.** Read this repo, and push to it. What it is for is
the two things `record.ps1` pushes: a new `certified/` tag, and `stable` moved
forward. It can also create, move and delete any other tag, and any branch
other than `main` and `stable`. It cannot change `main`, which takes changes
only through a pull request. It cannot move or delete a `certified/` tag, or
delete `stable` or move it backwards. Rulesets stop both, for everyone. It
opens nothing in any other repo.

So a stolen key could move `stable` forward to a commit of its own making, and
a rebuild would then clone that commit.

### Set up the deploy key

On sophon, in pwsh, make the key. The `'""'` is how pwsh passes an empty
passphrase:

```powershell
New-Item -ItemType Directory -Force $env:USERPROFILE\.ssh | Out-Null
ssh-keygen -t ed25519 -N '""' -C "sophon deploy key for windows-dev-config" `
  -f $env:USERPROFILE\.ssh\id_ed25519_windows_dev_config_deploy
```

Register its public half with write access, in a browser and not with `gh`.
Print it, and copy the one line:

```powershell
Get-Content $env:USERPROFILE\.ssh\id_ed25519_windows_dev_config_deploy.pub
```

On GitHub, open this repo's
[Settings, Deploy keys](https://github.com/jcouball/windows-dev-config/settings/keys)
and choose **Add deploy key**. Give it the title `sophon: push certified tags`,
paste the line, tick **Allow write access**, and add it.

**Why not `gh repo deploy-key add`.** GitHub deletes a deploy key along with
the token that made it: "If the deploy key is created with an OAuth app token,
revoking the token will also delete the deploy key"
([REST API, deploy keys](https://docs.github.com/en/rest/deploy-keys/deploy-keys)).
`gh`'s login is such a token. This key and rama's were first registered with
`gh`, and both were found missing on 2026-12-02, the day after every `gh`
token of the account was revoked. `record.ps1` stopped at its push check with
`Permission denied (publickey)`. A key added in the browser belongs to no
token. Listing and deleting keys with `gh` is safe, and each `gh` command in
this section names the repo with `-R`, so it runs from any machine where `gh`
is logged in.

Add GitHub's host keys. They come from GitHub's API over https, so they are not
taken on trust from the first ssh connection. `known_hosts` must not have a
byte-order mark, which is why this does not use `Out-File`:

```powershell
$keys = (Invoke-RestMethod https://api.github.com/meta).ssh_keys | ForEach-Object { "github.com $_" }
[IO.File]::AppendAllText("$env:USERPROFILE\.ssh\known_hosts", (($keys -join "`n") + "`n"))
```

Point pushes from the chezmoi source at the key. The fetch URL stays https, so
`chezmoi update` is unchanged:

```powershell
chezmoi git -- config --local remote.origin.pushurl git@github.com:jcouball/windows-dev-config.git
chezmoi git -- config --local core.sshCommand 'ssh -i C:/Users/james/.ssh/id_ed25519_windows_dev_config_deploy -o IdentitiesOnly=yes -o BatchMode=yes'
```

**The `ssh` in that setting must stay a bare `ssh`.** To git that means the
client Git for Windows ships. With `C:/WINDOWS/System32/OpenSSH/ssh.exe` there,
a push started from an ssh session hangs and leaves `git.exe` and `ssh.exe`
running, though the same client authenticates when it is run by itself.

Check it from an ssh session, with nobody logged in at the desktop. This pushes
nothing:

```powershell
$env:GIT_TERMINAL_PROMPT = 0
chezmoi git -- push --dry-run origin HEAD:refs/tags/certified/push-check
```

It prints a line that ends `[new tag]         HEAD -> certified/push-check`.

If it prints `Permission denied (publickey)` instead, GitHub refused what ssh
offered. That has two ends, and the message is the same for both:

- **The key file on sophon.** `core.sshCommand` names it. When the file is not
  there, ssh prints `Warning: Identity file ... not accessible` on the line
  above. When it is there, check that it is still the key GitHub has:
  `ssh-keygen -y -f $env:USERPROFILE\.ssh\id_ed25519_windows_dev_config_deploy`
  prints its public half.
- **The key on GitHub.** Settings, Deploy keys has to list that public half,
  with write access.
  `gh repo deploy-key list -R jcouball/windows-dev-config` shows the same,
  where `gh` is logged in. This is the end that was missing on 2026-12-02.

`record.ps1` can stop with the same message, for the same two reasons. It does
not run this check. After it has read the run's result and checked the commit,
the trees and the chezmoi source, and before the checks on sophon, it tries
the push it is about to make, as a dry run: the new tag, and `stable` with it
when `stable` is to move.

### Replace the deploy key

Delete the old key from GitHub, then from sophon:

```powershell
gh repo deploy-key list -R jcouball/windows-dev-config
gh repo deploy-key delete <id> -R jcouball/windows-dev-config
Remove-Item $env:USERPROFILE\.ssh\id_ed25519_windows_dev_config_deploy, $env:USERPROFILE\.ssh\id_ed25519_windows_dev_config_deploy.pub
```

Then make and register a new one as in
[Set up the deploy key](#set-up-the-deploy-key). The host keys and the two git
settings are still in place, so finish with the dry-run push.

### If the deploy key is compromised

Treat the key as compromised if sophon's disk, a backup of the james profile,
or the key file itself has been somewhere it should not be.

1. **Delete the key from GitHub first.** GitHub refuses it from that moment.
   This can be done from any machine where `gh` is logged in, or in a browser
   under the repo's Settings, Deploy keys:

   ```powershell
   gh repo deploy-key list -R jcouball/windows-dev-config
   gh repo deploy-key delete <id> -R jcouball/windows-dev-config
   ```

2. **Look for pushes you did not make.** The repo's
   [Activity](https://github.com/jcouball/windows-dev-config/activity) page
   lists every push, including branches and tags that were created or deleted.
   `main` cannot have been changed, and no `certified/` tag can have been
   moved or deleted. `stable` can have been moved forward, and a new tag
   made. Check that `stable` is a commit of `main` with a `certified/` tag you
   made:

   ```powershell
   chezmoi git -- fetch origin
   chezmoi git -- merge-base --is-ancestor origin/stable origin/main; "stable is on main: $($LASTEXITCODE -eq 0)"
   chezmoi git -- tag --points-at origin/stable
   chezmoi git -- ls-remote --tags origin
   ```

   If `stable` is somewhere it should not be, do not rebuild from it. Putting
   it back means turning its ruleset off first.

3. **Make a new key**, as in [Replace the deploy key](#replace-the-deploy-key).
4. **Find out how the key got out.** It was readable by anything that could
   read the james profile on sophon, and so was everything else in it.

---

## Recreating this repo from scratch

Only needed to recreate this repo from scratch; a rebuild uses the two commands
at the top.

1. **Install the shell.**
   `winget install Microsoft.PowerShell --source winget`. No terminal
   configuration is needed yet. Windows Terminal ships with Windows and script
   05 sets its default profile later.
2. **Install chezmoi and gh.**
   `winget install twpayne.chezmoi GitHub.cli --source winget`, then
   `gh auth login`. Neither will be on `PATH` in an already-running process.
   Restart the terminal, or in VS Code restart the editor, since new terminal
   tabs inherit the editor's stale environment.
3. **Create the repo.** `gh repo create jcouball/windows-dev-config --public`
4. **Initialise.** `chezmoi init jcouball/windows-dev-config`
5. **Set line endings before the first commit.**
   `chezmoi cd`, then
   `Set-Content -Path .gitattributes -Value '* text=auto eol=lf' -Encoding utf8`
6. **Capture the package set.**
   `winget export -o (chezmoi source-path)\winget-packages.json`
7. **Add configs.** `chezmoi add ~/.gitconfig` etc.
8. **Wire the profile via stubs**, never directly. See [Which shell](#which-shell).
9. **Write `topgrade.toml` at `%APPDATA%`.** See [Two path traps](#two-path-traps).
10. **Review, then apply.** `chezmoi diff`, then `chezmoi apply -v`
11. **Push.** `chezmoi cd; git add -A; git commit; git push -u origin main`

---

## How often to run what

| When | Command | Why |
| --- | --- | --- |
| Immediately after editing any config by hand | `chezmoi re-add` | The one habit that makes this work. Skip it once and the repo no longer matches the machine. |
| Weekly | `winget upgrade --all`, elevated | Upgrades the packages that need administrator rights, without a prompt for each. |
| Weekly, after that | `topgrade`, not elevated | Sweeps winget, VS Code and gh extensions, and pulls the repo. Then checks that mise is still on `PATH`, moves arbitre, lychee, markdownlint and shellcheck to their newest release, and checks that sshd's pwsh is current. |
| Weekly, before topgrade | `chezmoi status` | Catches files changed on disk that never made it back. |
| When adding a tool | `winget install` then `Update-WingetManifest` | Install, then re-snapshot. Commit both together. |
| Per project | `mise install` | Runtimes are project-scoped. Never on a schedule. |
| Monthly, or never | `chezmoi verify` | Optional audit that every managed file matches its declared state. |

**Run `winget upgrade --all` elevated, then topgrade from a terminal that is not
elevated, at the desktop, with Teams closed.**
[Update everything](#update-everything) says why there are two. A run that stops
with no output, no error and no CPU use is waiting for an elevation prompt: look
for it on the taskbar. A package that updates itself (`Microsoft.AppInstaller`)
cannot be upgraded while running.

Nothing needs holding back any more. The JDK and Ruby both left winget for mise,
so `winget upgrade --all` no longer touches anything a build depends on. The
version discipline moved to layer 3, and topgrade's `only` list excludes its
mise step. A custom command runs the same two mise commands that step would.
`mise plugins update` updates mise's plugins, of which there are none today,
and `mise upgrade` moves the tools set to `latest` and cannot move a pinned
one.

---

## Ownership decisions

### Everything runtime-shaped belongs to mise, natively on Windows

Settled by measurement. Three claims made along the way turned out to be wrong
and are recorded so the reasoning is not repeated:

- **"mise can't install Ruby natively, because ruby-build is POSIX."** Wrong. On
  Windows mise installs from RubyInstaller2. `gem env home` lands correctly inside
  the mise install.
- **"mise on Windows is shims-only, so no `JAVA_HOME`."** Outdated. That line is
  from the FAQ. `mise activate pwsh` is documented and exports the full
  environment.
- **"Ant in `C:\Tools` is probably vestigial."** Wrong, and the failure would have
  been silent: JRuby's bundled `rake/ant` resolves `ANT_HOME` or falls back to
  `ant` on `PATH`, and `rakelib/commands.rake` swallows the failure with a
  `warn`.

Verified end to end: `mvnw -v` reports
`runtime: ...\mise\installs\java\zulu-21.52.15.0`.

RubyInstaller and the winget-installed Zulu were both removed; `C:\Tools` is
gone.

### Rust linker — MSVC, via winget

rustup installs the msvc toolchain by default but there were no Build Tools on
the machine, so anything with native code failed at link time. MSVC was chosen
over the gnu toolchain because `Microsoft.VisualStudio.2022.BuildTools` is a
winget package, so layer 2 owns it and a rebuild reproduces it. The gnu
alternative would need `rustup set default-host`, whose state lives in
`~/.rustup/settings.toml` and is captured by neither mise nor the manifest.

`winget export` does record `InitialOverrideArguments`, but `winget import`
does not apply them. The data survives the round-trip and the effect does not.
Script 98 exists for that, and needs `--force` because a plain `winget install`
against an already-installed package answers "no available upgrade" and skips
the override. It exits 1 while `link.exe` is missing, so chezmoi runs it again
on the next apply. It runs near the end because nothing else in an apply needs
the workload.

### Ruby native extensions — shared toolchains, one per gcc version

mise installs Ruby from RubyInstaller2, but the bare build, with no compiler. The
symptom is a `bundle install` where every native gem fails identically with
`The compiler failed to generate an executable file`, which reads like a broken
Ruby rather than a missing toolchain. The compiler comes from MSYS2.

`~\.local\bin\ruby-toolchains.ps1` builds one MSYS2 per gcc major version in
`~\.local\opt\msys2` (`gcc14`, `gcc15`, `gcc16`, about 1 GB each) and puts a junction named
`msys64` inside each mise Ruby, pointing at the one for the gcc that built that
Ruby. The pins are in `.chezmoidata.toml`. Script 06 runs it on an apply, and a
postinstall hook in mise's config runs it, linking only, after every
`mise install`.

**Why one per gcc version.** RubyInstaller builds each Ruby with whatever gcc
MSYS2 shipped that week, and MSYS2 serves only its newest gcc by default. The
Rubies on this machine in November 2026 were built with three:

| Ruby | Built with |
| --- | --- |
| 3.1.7, 3.4.2 | gcc 14.2 |
| 3.2.11 | gcc 15.2 |
| 3.4.10, 4.0.6 | gcc 16.1 |

A Ruby's headers were tested with the gcc that built it. A later major changes
defaults underneath them, as gcc 15 did when it made C23 the default language,
and an old Ruby that is out of maintenance never gets the header fix. Matching
the major takes the compiler out of the list of things that differ between this
machine and the one that built the Ruby. The Ruby reports its own:
`RbConfig::CONFIG['CC_VERSION_MESSAGE']`.

**Why a junction inside the Ruby.** RubyInstaller looks for MSYS2 in a fixed
order: `$env:MSYS2_PATH`, `<ruby>\msys64`, `msys64` beside the Ruby, `C:\msys64`,
then the registry (`iterate_msys_paths` in
`ruby_installer/runtime/msys2_installation.rb`). `<ruby>\msys64` is the only
entry that can differ per Ruby without an environment variable somebody has to
remember. A junction needs no elevation.

**Who makes the junction matters.** A junction made from an ordinary, unelevated
session cannot be followed from an SSH session. Over SSH the path through it
does not exist, RubyInstaller moves on down its list, and the Ruby builds with
`C:\msys64` if there is one, without saying so. The same junction made over SSH
or from an elevated terminal works everywhere. Windows' sshd does not follow
junctions a non-administrator created; an elevated scheduled task follows them,
so it is the SSH session and not elevation that decides. The first real apply
found this: every link was right, every Ruby resolved to its toolchain in a
normal terminal, and every one resolved to `C:\msys64` over SSH. The script
therefore tests each link two ways: by looking through it, and by its owner,
which is the Administrators group only when the link was made with
administrator rights. A session that is not elevated can follow every link, so
the owner is the only thing that tells it an SSH session cannot. With
administrator rights the script makes again any link that fails either test.
Without them it cannot, so it warns, and an apply fails at script 06 and stays
pending until the links are right. The mise hook only warns. Most
test runs on this machine happen over SSH, so apply toolchain changes from an
elevated terminal, as the rebuild already does, or follow an unelevated apply
with one run over SSH:

```powershell
ssh sophon '& "$HOME\.local\bin\ruby-toolchains.ps1" -LinkOnly'
```

**When a Ruby is not linked, and what happens to an MSYS2 it already has.** A
Ruby that `ridk install` was run in has a real `msys64` directory, and
RubyInstaller uses that before anything else, so linking the Ruby means
replacing that directory. The script does so only when the replacement is
known to be at least as good:

- **Only `x64-mingw-ucrt` Rubies are linked.** The toolchains hold UCRT64
  packages. Ruby 3.0 and older are `x64-mingw32` builds that want MINGW64
  packages and would find no compiler in one. Such a Ruby is left as it is.
- **A toolchain is offered only if its compiler runs** and reports the major
  version in the folder's name. A `gccNN` folder that fails this is reported,
  no Ruby is linked to it, and the run fails.
- **A Ruby with its own MSYS2 keeps it unless a toolchain matches its gcc
  major.** A Ruby with none is linked to the nearest toolchain, with a warning,
  because a near match builds most gems and no compiler builds none.
- **The Ruby's own MSYS2 is moved to `msys64.replaced`, not deleted,** until
  the link has been made and looked through. If the link does not work, the
  directory is moved back. It is deleted once the link works. A run stopped in
  between leaves `msys64.replaced`, and the next run puts it back and starts
  again.
- **A Ruby's own MSYS2 is replaced only with administrator rights.** A link
  made without them does not work over SSH, and the Ruby's own MSYS2 does, so
  replacing it from an ordinary terminal would take the compiler away from SSH
  sessions. Such a run leaves the Ruby alone and warns; an apply fails at
  script 06 until it is run elevated or over SSH.
- **A link that works over SSH is moved only with administrator rights**, for
  the same reason. A Ruby linked to the nearest toolchain belongs with a
  matching one once that is built. Run without those rights, the script leaves
  the working link where it is and warns, and an apply fails the same way.
- **A link that is being moved is put back if its replacement does not work.**
  A link to the wrong toolchain still gives the Ruby a compiler, and no link
  gives it none.
- **A delete or move that fails stops that Ruby's linking** with a warning,
  and the run fails. The new link is also checked by its target, not only by
  looking through it, so a link left over from before cannot pass for it.

**What this replaced, and why.** Script 06 used to run `ridk install 1 3`, which
installs a whole MSYS2 inside the Ruby that `config.toml` pins. A shared
installation was considered then and rejected as more moving parts than ridk's
own path. Four things changed:

- **The other Rubies had been using an unmanaged copy all along.** Rubies
  installed for test runs (`mise install ruby@3.1`) got nothing from script 06.
  They built gems anyway, with `C:\msys64`, which Ruby 3.4.2's `ridk install`
  had created on 2026-08-27. That RubyInstaller release ran the MSYS2 installer
  with its default location. Nothing recorded it, a rebuild would not have
  reproduced it, and it held gcc 14 for Rubies built with 15 and 16.
- **The pinned Ruby's own copy did not match it either.** 4.0.6 was built with
  gcc 16.1 and its `ridk install` fetched 15.2.
- **The toolchain is used to build Ruby itself**, to test patches to Ruby. A
  compiler that lives inside one installed Ruby, and goes when that Ruby is
  uninstalled, is the wrong home for that.
- **A Ruby bump re-downloaded a gigabyte**, which the old design accepted as its
  cost. A shared toolchain is downloaded once.

The cost that came with the change is the one the old decision avoided: this
repo now carries its own pinned download of the MSYS2 base archive and its own
package list, where ridk's supported path used to carry both.

**Why each toolchain is a dated set.** The obvious build, today's MSYS2 with an
older gcc installed over it, does not work. In September 2026 MSYS2 split
`gcc-libs` into `libgcc`, `libstdc++` and others; every library built since
depends on the new names, and they conflict with any older `gcc-libs`. pacman
refuses the combination. An older gcc needs the libraries of its own period, so
each toolchain is defined by a date: every UCRT64 package at the newest version
MSYS2 had published by that day. MSYS2 offers no dated snapshots, but its server
keeps old package files with their dates, and `ruby-toolchains-packages.sh`
assembles the set from the listing, follows the dependencies recorded inside
each file, and gives the whole set to pacman as one transaction.

**What is pinned and what is not.** The base archive is pinned by version and
checksum. The UCRT64 packages, which are the compiler, the C runtime, and every
library a gem links against, are pinned by the date, and pacman checks each
file against MSYS2's signing key. A rolling install would have given a toolchain
built this week OpenSSL 4, published the day before this was written. The
MSYS-side build tools (autoconf, make, sed) are not dated. They are the current
ones on the day a toolchain is built. Nothing upgrades a toolchain afterwards.
topgrade has no MSYS2 step in its `only` list, nothing here runs `pacman -Syu`,
and gcc is in `IgnorePkg` in case somebody does.

**Gems can still ask for packages.** A gem that declares
`msys2_mingw_dependencies` makes RubyInstaller run `pacman -S` in the linked
toolchain when the gem is installed. That is how both of the old copies came to
hold OpenSSL, libyaml and libffi. Those are in the package list now, so the
request finds them installed and does nothing. A gem that asks for one that is
not in the list gets today's version of it, which in the gcc 14 and 15
toolchains pacman refuses, for the reason above. Add the package to
`[rubyToolchains.packages]` instead, where it is dated like the rest.

**`C:\msys64` was removed by hand, and the script will not remove one.**
Ruby 3.4.2's `ridk install` created it, and it held gcc 14.2. Once every Ruby
was linked, nothing this repo manages resolved to it, but it stayed the
fallback RubyInstaller finds for a Ruby whose link cannot be followed, so a
broken link would have shown up as a gem built with the wrong compiler and
not as an error. It was uninstalled on 2026-11-19 with its own uninstaller,
which also removes its Start menu folder and its entry in Installed apps:

```powershell
C:\msys64\uninstall.exe pr --confirm-command
```

The script does not delete a directory it did not create. If a later
`ridk install` puts one back, remove it the same way.
Delete it by hand when nothing else needs it; a rebuilt machine never has one.

**`mise uninstall` and the junction.** Removing a Ruby removes the junction and
leaves the toolchain it pointed at.

### Fonts — downloaded by chezmoi, registered by a script

Two fonts are shared with Neuromancer and rama, because VS Code's Settings Sync
carries the font settings to every host and not the fonts:

| Font family | Used by |
| --- | --- |
| `MesloLGS NF` | Windows Terminal and the VS Code terminal |
| `Fira Code` | the VS Code editor |

`MesloLGS NF` matters here even though the PowerShell prompt uses no Nerd Font
glyphs. The zsh prompt on the other two hosts is powerlevel10k, and an ssh
session from sophon draws it with sophon's font. Without the font its
separators and icons show as boxes.

winget cannot install a font on this machine. winget 1.29 has a `winget-font`
source, but the feature is experimental and off, and the source has neither
font. So the fonts take the route of any file winget cannot supply:

1. `.chezmoiexternal.toml.tmpl` downloads ten files into
   `%LOCALAPPDATA%\Microsoft\Windows\Fonts`, where Windows keeps fonts
   installed for one user. The pins are in `.chezmoidata.toml`: a commit and a
   checksum per file for `MesloLGS NF`, a release and one archive checksum for
   `Fira Code`. The folder is not `exact`, so fonts installed by hand stay.
   When GitHub does not serve a `MesloLGS NF` file, chezmoi downloads it from
   jsDelivr.
2. Script 13 registers each file under
   `HKCU\Software\Microsoft\Windows NT\CurrentVersion\Fonts`. A file in the
   folder is not a font until it has a value there. The value's name is the
   font's name, a space and `(TrueType)`, and its data is the file's path.
3. Script 14 sets `profiles.defaults.font.face` in Windows Terminal's
   `settings.json`. chezmoi starts it with Windows PowerShell 5.1 like every
   script, and it starts itself again under the pwsh 7 in `~/.local/opt`,
   because 5.1 cannot parse a `settings.json` that has comments. It skips when
   the file does not exist yet. Anything else that stops it setting the font
   fails the apply, so that chezmoi runs it again: a file it cannot parse, a
   file with no `profiles.defaults`, a file Terminal saved while the script
   was running, or a write that failed. It matches member names by exact case,
   as Terminal does, so a `Font` member does not count as the font. It writes
   the new text to a file beside `settings.json` and swaps the two, so the
   settings are never half written, and the old file stays as
   `settings.json.font.bak`.

Each font's name in `.chezmoidata.toml` is what `GetFontResourceInfoW` reports
for the file, which is the name Windows uses when it installs a font itself.
To add a font, add its file, name and checksum there; the external and the
script both read that list.

Fira Code's variable font is left out. The VS Code setting uses only named
weights, which the six static files provide.

**Updating a font needs a step by hand.** Windows keeps an installed font file
open for as long as the font is loaded, so nothing can replace it. Opening one
of these files for writing fails with "being used by another process". An apply
after a pin has changed in `.chezmoidata.toml` therefore fails when chezmoi
downloads the new file, before script 13 runs. An apply with unchanged pins is
not affected, because chezmoi does not rewrite a file that already matches.

To update a font, unload it first:

1. Delete that font's values under
   `HKCU\Software\Microsoft\Windows NT\CurrentVersion\Fonts`.
2. Sign out of Windows and back in, so that no session has the font loaded.
3. Run `chezmoi apply`. It downloads the new files, and script 13 registers
   them again.

This procedure has not been run, because neither font has had a release since
the pins were set. If it turns out not to free the files, the fix is the one
sshd's pwsh uses, a folder per version.

Windows loads a user's fonts at sign-in. Script 13 also loads them into the
current session and announces the change, so that an apply run at the desktop
should not need a sign-out. Over ssh that reaches no desktop, and running
applications see the fonts after a restart or the next sign-in.

VS Code's own settings are not touched, because Settings Sync owns them.

### Git hooks — husky's `init.sh`

Hooks run under Git for Windows' `sh.exe` and never see the PowerShell profile.
Fired from a terminal they inherit an activated environment and work; fired from
a GUI client (VS Code's Source Control panel, GitButler) they do not, and fail
with `npx: command not found` on the same commit. `~/.config/husky/init.sh` is
husky's documented hook for this. The file must stay LF-only.

### Accepted exceptions — not drift

Brother PowerENGAGE and the Google Gemini PWA registration stay,
unmanaged and deliberately so. The printer utility is tied to hardware; the
Gemini entry is a Chrome shortcut, not an application.

---

## Native JRuby development

JRuby is debugged and built natively on Windows, from `C:\Users\james\jruby`,
against mise's Zulu 21 via the repo's own `mvnw.cmd`. WSL is not in this path.

| What | Fix |
| --- | --- |
| **Windows long paths.** `core.longpaths=true` covers git, but Maven and the JDK hit `MAX_PATH` independently | `Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' -Name LongPathsEnabled -Value 1` (admin, reboot) |
| **Defender exclusions.** Maven is I/O-heavy and real-time scanning taxes every rebuild | `Add-MpPreference -ExclusionPath 'C:\Users\james\jruby', "$HOME\.m2"` |
| **VS Code Java tooling.** Debugging JRuby means stepping through Java | `code --install-extension vscjava.vscode-java-pack` |
| **git line endings.** Already correct, leave alone | `core.autocrlf=false`, `core.symlinks=false` |

The pom pins `base.java.version 21`. There is no MRI dependency. JRuby
bootstraps with its own `bin/jruby`.

---

## Static check

Every pull request to `main` has to pass a check that GitHub Actions runs on a
Windows runner. The `main` ruleset requires the job named "Static check". It
reads the repository and applies nothing, and it knows nothing about what any
script does.

The branch also has to be up to date with `main`. When `main` has moved since
the check ran, GitHub asks for the branch to be updated, and the check runs
again on the result.

| Step | What it looks at | What fails it |
| --- | --- | --- |
| render | every `*.tmpl`, with `chezmoi execute-template` | a template that does not render |
| parse | every `*.ps1`, the rendered ones included, with the parser of Windows PowerShell 5.1 | a syntax error, and pwsh 7 syntax such as `$a = $true ? 1 : 2` |
| bash -n | every shell script: `*.sh`, and a file whose first line names `sh` or `bash` | a syntax error |
| shellcheck | the same files | any finding, notes included |
| validate | every `*.toml`, `*.json`, `*.yml` and `*.yaml`, the rendered ones included, by having chezmoi read it | a file that does not parse |
| links | every `*.md`, with [lychee](https://lychee.cli.rs), as `.lychee.toml` says | a link to a file that is not in the repo, or to a heading its file does not have |
| markdown | every `*.md` but the agent files, with [markdownlint](https://github.com/DavidAnson/markdownlint), as `.markdownlint.yml` says | any finding: a line over 90 characters outside a table or a code block, a code block with no language, a heading level skipped, and the rest of its rules |

Run it on sophon before pushing, from the checkout being changed:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .github\static-check.ps1
```

Started from pwsh it starts itself again under Windows PowerShell, because the
parser has to be 5.1's, the PowerShell chezmoi starts every script
with. It needs git, chezmoi, shellcheck, lychee and markdownlint on the `PATH`
and stops if one is missing, so that a local run and the pull request's run
check the same things; mise installs shellcheck, lychee and markdownlint.
Rendering reads the machine it runs on, as scripts 05 and 14 hash Windows
Terminal's `settings.json`.

The two runs can still differ in one way: the runner installs the newest
release of shellcheck, lychee and markdownlint on every run. sophon's move
to the newest release when topgrade runs `mise upgrade`, so for up to a week
they can be a release behind. When a new release adds a finding and the
pull request's run fails first, run `mise upgrade` on sophon to see it
there.

An exception to a shellcheck finding is a `# shellcheck` comment beside the
line, with its reason, as `dot_config/husky/init.sh` has.

The markdown step leaves out the agent files: any `CLAUDE.md`, and everything
under `dot_claude`. They are copied between the config repos or written by a
tool, and their layout is not this repo's to change. Their links are still
checked.

**It does not replace the re-certification.** A passing check says the files
are well formed. It does not say a rebuild works. It applies nothing, and a
GitHub runner is not a clean machine in any case, with pwsh 7, Git, Ruby,
Visual Studio and an MSYS2 at `C:\msys64` already on it.
[Re-certify the rebuild](#re-certify-the-rebuild) says what needs a run before
it reaches `stable`, and a change that passes here needs it exactly as before.

**It does not replace testing the change either.** Three things it cannot find:

- **A pwsh 7 parameter on a command that 5.1 also has.**
  `Get-Content x -AsByteStream` parses under 5.1 and fails only when it runs.
  Script 14 was first written that way (#15). Running the script on sophon
  under `powershell`, as `TESTING.md` says, is what finds it.
- **Anything that is only wrong when it runs.**
- **A broken link to another repo or to a web page.** The links step requests
  no web address. Such a link fails for reasons no commit here causes, and a
  check that fails on another site's bad day stops being read.

PSScriptAnalyzer's compatibility rules would find the first. They were left
out because they also report code that works, and each such report would need
an exception kept up by hand; #23 has the measurements. If a mistake of that
kind reaches `main`, that is the case for adding them.

**The pieces.** `.github\static-check.ps1` is the check.
`.github\workflows\continuous_integration.yml` gets the newest release of
chezmoi, of shellcheck, of lychee and of markdownlint and runs it, on pull
requests to `main` and by hand
(`gh workflow run "Continuous Integration" --ref <branch>`).
`tests\static-check.tests.ps1` shows that each kind of mistake above makes the
check fail, and that the known gap passes. `.lychee.toml` and
`.markdownlint.yml` hold the settings of the two Markdown steps. chezmoi does
not apply a file or a directory in the source whose name begins with a dot,
and `.chezmoiignore` names `tests`, so none of these reaches the home
directory.

---

## Certification

A clean `chezmoi diff` proves the repo describes this machine. It says nothing
about whether the repo can produce one. So the rebuild was run against a
throwaway Hyper-V VM running Windows 11 Enterprise 25H2, build 26200, as user
`certuser`.

**The first run found eleven defects. Every one was invisible on sophon**,
and all sat in the recovery path you would only exercise under pressure. Later
runs found more, and each has a section below.

| Defect | Why sophon masked it |
| --- | --- |
| `winget install` fails without `--source winget` | sophon's `msstore` source is healthy |
| `ExecutionPolicy=Restricted` blocks every script | sophon is `RemoteSigned` |
| Profile stub path hardcoded to OneDrive | sophon's Documents is redirected there, so the wrong assumption was accidentally correct |
| Scripts ordered before the tools they use | everything already installed |
| No `PATH` refresh for same-run installs | mise and pwsh already on `PATH` |
| `winget import` ignores `InitialOverrideArguments` | Build Tools installed by hand, with workload |
| `winget install` silently no-ops on installed packages | never exercised |
| Build Tools script hit the msstore failure too | as above |
| **Script 04 ran before its own config file existed** | config already on disk |
| Windows Terminal rewrites its `settings.json` | corrosive only over time |
| Warp's installer is very slow and opens a window | tolerable interactively |

Three were caught by reasoning about a machine that wasn't sophon, by asking
what would happen to a user named `certuser`, before the VM ran at all. The
other eight needed a real clean machine. It took three revert-and-retry cycles
to get a clean run.

### The one that justifies the exercise

Script 04 ran before chezmoi had written `~/.config/mise/config.toml`, because
`.chezmoiscripts/` sorts before `.config/`. mise read no configuration, found
nothing to install, and reported **"all tools are installed"**. Which was true,
and meant nothing.

The run finished clean. No error, no warning, no missing step. A rebuild would
have looked successful and left the machine with no Java, no Ruby and no Ant,
which would have been discovered whenever JRuby was next built. Every other
failure announced itself. This one reported success. The fix is the `after_`
attribute.

### The second certification: shared Ruby toolchains (November 2026)

Replacing script 06 with the shared toolchains changed what a rebuild does, so
the rebuild was run again on the VM, from the branch that made the change. It
took 51 minutes. All three toolchains were built from nothing, which is the
only test there is that MSYS2's server still holds every dated package file;
the pinned Ruby was linked to gcc16; and a native gem compiled with it. The
mise hook ran during script 04, before any toolchain existed, and said so
without failing: "No toolchains in ... yet; no Ruby linked."

It took two runs, and the first found three defects. None was in the
toolchains.

| Defect | Why sophon masked it |
| --- | --- |
| **Script 12 stopped the apply with nothing on screen.** `winget pin list` asked whether to accept the msstore source's agreements, and the script captures that command's output, so the question was never shown. The rebuild sat after script 11 until someone typed Y. | sophon accepted the agreements long ago |
| The transcript the playbook asked for held only the last screenful of the apply | nobody had needed the log |
| The playbook did not say that the logs are copied out from the host, or that a line pasted after the password prompt is typed into it | never written down |

The second run, with script 12 fixed, went from start to finish without
input. This is the first defect's lesson again. The failure that reports
nothing is the one a clean machine is needed for.

### The third certification: shared fonts (November 2026)

Scripts 13 and 14 are new provisioning scripts, so the rebuild was run on the
VM again on 2026-11-19, from `main` after the change had merged. It found no
defect in either script. All ten font files were downloaded into a font folder
chezmoi had to create, all ten were registered, and Terminal's font was set,
all in the first apply.

Two things here could only be tested on the VM. No font had ever been
installed for `certuser`, so neither the folder nor any registry value
existed. And script 14 started itself again under the pwsh 7 in
`~/.local/opt`, which the same apply had downloaded a few minutes earlier.

One path was not tested. The rebuild was run inside Windows Terminal, so
`settings.json` already existed, and script 14 never took its "no settings
yet" exit. That exit has only been run on sophon, against a path with no file.

The run found two faults in the playbook, both now corrected:

| Fault | Why it had not been noticed |
| --- | --- |
| The checks expected 7 mise tools; there are 8 | a tool was added without the count being changed |
| The checks expected an empty `chezmoi status`, and it listed script 05 | script 05 changes the file it is keyed on, so it is listed until one more apply; the playbook did not say so |

### The fourth certification: the toolchain copies, and the run itself (November 2026)

Two changes to provisioning scripts had merged without a run: script 04
putting mise back on `PATH`, and the toolchain worker building from the copies
kept in a release. The run was also the first by `certify.ps1`, on
2026-11-20, from the branch that added it. The first run failed and the next
two passed.

**The first run failed, and not because of the repo.** Script 11 stopped with
`Add-WindowsCapability failed. Error code = 0x800f0950`, and nothing after it
ran. The checkpoint was a month old, and the restored VM had started
installing what it had missed. Its update history shows activity from the
first minute, and two updates went in during the 40 minutes before script 11.
The day before, a run by hand from the same checkpoint had passed. The
difference was timing.

| Defect | Why it had not been seen |
| --- | --- |
| A rebuild can fail at script 11 when Windows installs an update while it runs | earlier runs happened to reach script 11 first |
| The playbook's checks existed only as text to paste | they had always been run by hand |
| Nothing told a failed rebuild apart from a VM that had changed under it | nobody had looked |

So the checkpoint now has automatic updates off, `certify.ps1` says before a
run whether that holds and after it which updates went in, and script 11 and
[Rebuild from nothing](#rebuild-from-nothing) say what the error means on a
real machine and what to do. One thing was first believed and then found wrong.
A pending restart does not by itself cause the failure. The checkpoint has
carried one since it was made.

**The second run passed**, in 48 minutes with no input: every step, and 17 of
17 checks, with no update installed during it. A third, of the commit that
gave script 11 its message for that error, passed the same way in 66 minutes;
the difference was the speed of the downloads. All three toolchains were built
from the copies in the release and MSYS2's server was not asked for a dated
package, which is the first time that path ran on a clean machine. The OpenSSH
server took ten minutes to install in both passing runs, against seconds the
day before; Windows' own servicing was busy.

Not tested by this run: the fallback to MSYS2's server, which needs the copies
to be missing, and a rebuild during which Windows asks for a restart.

### The fifth certification: winget on a clean machine (November 2026)

Certification runs on 2026-11-27 and 2026-11-28 ended with packages missing, some
runs and not others. Two defects in script 01 were behind it. Both depended on
timing, and both left `winget import` going on to the next package and the
apply ending as if nothing had failed.

| Defect | Why sophon masked it |
| --- | --- |
| **winget 1.30 refuses a portable package from an elevated terminal.** The checkpoint has winget 1.6, and App Installer updates itself to 1.30 two or three minutes after a restore, even while an import is running. A run in which the update came first ended without Claude Code, mise and topgrade | all three were installed long ago, so an import there has nothing to install |
| **A package whose installer starts while Windows Installer is busy is skipped.** winget counts the WSL package as installed once it is registered, and the package's service goes on installing `wsl.msi` for some seconds after. The next MSI in the manifest, Tailscale's, ended with exit code 1618 | everything is installed, so no MSI runs |

Script 01 now imports the portable packages from a scheduled task that either
winget accepts (#41), imports a package that ended with 1618 again (#43), and
exits 1 when an import fails (#44). Since December 2026 a failed import is
recorded and fails the apply at its end, from script 99, so that the scripts
after 01 still run.
[Install an application](#install-an-application) describes all three, and
[#39](https://github.com/jcouball/windows-dev-config/issues/39) has the
measurements.

The first run of `main` with the first fix, on 2026-11-28, was the one that
showed the second defect. It ended not certified, with Tailscale not
installed. The run after the second fix passed, 22 of 22 checks.

Not established: whether the Tailscale failure with 1618 in the run of
2026-11-27 had the same cause. It probably did; that run's logs were not
checked.

### Running it again

The procedure lives with the other procedures, in
[Re-certify the rebuild](#re-certify-the-rebuild). Keep the VM and its
`clean-windows` checkpoint, because reverting costs seconds and rebuilding
that environment costs an hour.
[The certification VM](#the-certification-vm) gives the VM's settings and says
how a new checkpoint is made from the current one. It does not give the steps
to build the VM.

---

## Secrets

This repo is **public**. A value committed and deleted in the next commit is
still in the history, in every clone, and in GitHub's API. Rotation is the only
remedy.

| Situation | Mechanism |
| --- | --- |
| Mostly-public file, one secret field | **1Password at render time.** The template holds a reference; the value is fetched on apply. `{{ onepasswordRead "op://Private/npm/token" }}` |
| Whole file is secret | **age encryption.** `chezmoi add --encrypt ~/.gem/credentials` |
| SSH private keys, signing keys | **Don't manage it at all.** Encryption reduces exposure; it does not make a public repo an appropriate home for a private key. Provision by hand, per machine. |
| SSH public keys | Commit as-is. `administrators_authorized_keys` holds the clients' public keys, which are not secrets. |

### The bootstrap ordering problem

1Password templates create an ordering problem. `chezmoi apply` needs `op`, but
`op` arrives via the winget manifest, which is the apply. The `op` CLI is also
a separate package from the desktop app and needs CLI integration enabled there
before it will unlock. A rebuild using secret templates is three steps:

```powershell
winget install twpayne.chezmoi AgileBits.1Password AgileBits.1Password.CLI --source winget
op signin
chezmoi init --apply jcouball/windows-dev-config
```

Worth weighing against keeping secret-bearing files out entirely, which keeps the
bootstrap at two commands.

### If something leaks

**Rotate first, clean up second.** Public repositories are scraped continuously
and automatically; assume any committed credential was harvested within minutes.
`git filter-repo` and a force-push are housekeeping, not remediation, and doing
them first wastes the window in which rotation matters. GitHub also retains
unreachable objects, so the old commit may remain fetchable by SHA afterwards.

### If a machine is lost or stolen

The steps for a lost or stolen machine, and for a drive or a machine that
leaves the house for repair, sale or recycling, are in the 1Password secure
note "Lost or stolen machine, and drive disposal". They are not here because
this repo is public.

---

## Deliberately not managed

- **Secrets and keys.** 1Password holds them, and nothing in this repo reads
  it. The keys are made or copied by hand. [Secrets](#secrets) says how a
  secret would be handled if a file needed one.
- **VS Code extensions.** Settings Sync owns these, and this repo keeps no
  list. The Macs and rama declare theirs as well as syncing them. See
  [Install a VS Code extension](#install-a-vs-code-extension).
- **Windows Terminal's `settings.json`.** Terminal rewrites it whenever its
  generated profiles change, so chezmoi reported permanent drift, and constant
  false drift trains you to ignore the one command that tells you the repo is
  honest. Scripts 05 and 14 patch only `defaultProfile` and the default font
  instead.
- **Anything inside a OneDrive-synced folder.** Two writers, one path, no
  arbiter. Reach those locations through a static stub pointing at an unsynced
  file chezmoi owns.
- **Windows Store apps and inbox components.** Photos, Calculator, media
  extensions, WindowsAppRuntime. Windows owns these.
- **Per-project dependencies.** Gemfiles, package.json, JRuby's own `mvnw`
  wrapper. These belong to their repos.
- **The WSL guest's packages.** Ubuntu 24.04.3 is deliberately bare. If it grows
  past a handful of tools, give it its own chezmoi run against a Linux-scoped
  repo.
- **The client side of SSH.** Private keys and `Host sophon` entries live on
  each client. The Mac's are in jcouball/mac-dev-config.
- **The network category.** Marking a network Private says it is trusted,
  which is a judgment about that network, and Windows' profile names
  ("Network 3") do not identify the LAN reliably. Script 11 also runs on the
  certification VM, whose NAT network should stay Public. So it only warns,
  and the rebuild lists marking the LAN Private as a step by hand.
- **GitHub credentials for SSH sessions.** If a session needs them, they are a
  by-hand, per-machine secret like any other; see [Small gotchas](#small-gotchas).
  The one that exists is the [deploy key](#deploy-key).
- **Brother PowerENGAGE and the Google Gemini PWA.** Accepted exceptions.

---

## Small gotchas

- **`core.autocrlf=false`** globally, and `* text=auto eol=lf` here. A Ruby
  checkout is line-ending sensitive, and hook scripts must be LF or `sh` fails
  with a confusing `bad interpreter` error.
- **PowerShell 7 is the MSIX build**, reached through a 0-byte app-execution
  alias at `%LOCALAPPDATA%\Microsoft\WindowsApps\pwsh.exe`. `$PSHOME` is
  therefore read-only. `winget install Microsoft.PowerShell --scope machine`
  gets the conventional MSI if that ever matters.
- **`$PSVersionTable.PSEdition`** is the thing to branch on: `Desktop` for 5.1,
  `Core` for 7+. Version numbers alone require comparison; the edition is what
  determines behaviour.
- **`MISE_*_VERSION` environment variables outrank `config.toml`.** mise treats
  them as its highest-precedence pin, so one persisted in the user environment
  overrides layer 3 machine-wide, and Explorer hands the value to everything it
  launches until the next sign-in, even after the registry entry is gone. It
  presents as the wrong runtime version with nothing saying why; `mise ls
  <tool>` names the winning source. Script 09 deletes any it finds. Never
  `setx` one.
- **`ruby`, `node` and the rest all fail with `mise-shim: failed to execute
  mise`.** mise's directory has left the user `PATH`, most likely in a winget
  upgrade of mise. Open a new PowerShell window. The profile puts it back and
  says so. From cmd.exe, or to do it directly, run
  `powershell -File "%USERPROFILE%\.local\bin\mise-path.ps1"`. Windows already
  open keep the old `PATH`. See
  [How the managed tools reach a shell](#how-the-managed-tools-reach-a-shell).
- **`Restart-Service sshd` does not end open SSH sessions.** Each connection
  runs in its own `sshd.exe`, a child of the service that outlives it. A
  restart changes what new connections get; a session open across it keeps
  the old config and the old `DefaultShell`. To end sessions, stop those
  processes, as [Revoke a key](#revoke-a-key) does. Three reviewers
  and one author assumed otherwise before the apply was run.
- **`sshd -t` and `sshd -T` hang on a rejected config when stderr is a pipe.**
  OpenSSH for Windows 9.5 never returns from either when it has an error to
  report and stderr is not a console, which it is not under chezmoi or over
  SSH. Only `-E <logfile>`, or a redirect to a file, returns. Script 11 runs
  every sshd check with `-E` for that reason; a check added without it works
  until the first bad config, then stops the apply for good.
- **`ssh` and `ssh-add` do not return, in an SSH session, when stderr is a
  pipe.** Seen on 2026-11-28 with OpenSSH for Windows 9.5, in a session into
  sophon: `ssh -n -o BatchMode=yes -T git@github.com` printed GitHub's greeting
  on stderr and never exited when its stderr was a pipe, and exited at once
  when stderr was the session's own or a file. What stdout was made no
  difference. `ssh-add <file>`, which reports on stderr, did the same once.
  PowerShell's `2>&1` on such a command makes that pipe. So run it bare, or
  through `Start-Process` with `-RedirectStandardError` to a file and a time
  limit, and stop it by process id if the limit passes. Not tested at the
  desktop. This is likely what the [deploy key](#set-up-the-deploy-key)
  section describes for a push through this client, since git reads its ssh
  through pipes; that was not tested either.
- **Inside an SSH session, `pwsh` on `PATH` is still the MSIX alias**, which a
  session may not be able to start. Use `& "$PSHOME\pwsh.exe"` for a child
  shell; `$PSHOME` is the ZIP copy that sshd launched.
- **Credential Manager shows no saved credentials in an SSH session.** A key
  login is a network logon, and `cmdkey /list` in one lists nothing. DPAPI is
  not what fails: a `Protect` call succeeds there. Expect `gh` and Git
  Credential Manager to fail with "A specified logon session does not exist".
  Check with
  `ssh sophon 'gh auth status'`. Public repos clone without credentials; for
  private ones, the simplest route is to send the code from the client. Storing a
  token in plain text on sophon is the other route, and it is a by-hand
  secret, never this repo. A push from the chezmoi source does neither: it
  uses the [deploy key](#deploy-key).
- **An SSH session runs without mise if the profile stub cannot be read.** The
  stub lives in the OneDrive-redirected Documents folder. If OneDrive has made
  it online-only and is not running, the session starts with no activation and
  an empty `JAVA_HOME`. Mark `Documents\PowerShell` "Always keep on this
  device".
- **A tool installed while an SSH connection is open can be missing in that
  connection.** A connection keeps the environment its `sshd.exe` read at
  login, and the `ControlPersist` setting in the
  [client config](#set-up-a-client) keeps a connection open for ten minutes
  after its last use, so a later `ssh sophon` can still get the old `PATH`.
  If a tool works in a new local terminal but not over SSH, run the command
  with `ssh -o ControlPath=none sophon`, or close the kept connection with
  `ssh -O exit sophon` on the client. Restarting sshd is not needed, and it
  would not change a connection that is already open. Measured on 2026-12-05
  with a machine-level variable set while a kept connection was open. A new
  connection saw it at once, and the kept one did not.
