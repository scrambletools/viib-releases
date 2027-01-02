# viib releases

Finished releases of [viib](https://viib.run) for Windows and Mac. There is no
viib code here.

| File | For |
|---|---|
| `viib-VERSION-windows-x86_64.msix`, `viib-VERSION-windows-arm64.msix` | Windows, as a package |
| `viib-VERSION-windows-x86_64.zip`, `viib-VERSION-windows-arm64.zip` | Windows, the app and the `viib` command |
| `viib-VERSION-macos.zip` | Mac, the app |
| `viib-command-VERSION-...` | the `viib` command alone |
| `SHA256SUMS` | the hashes of all of them |

`x86_64` is for Intel and AMD processors. The Mac app is for Apple silicon and
Intel.

## Publishing

Only the owner publishes a version, in three steps:

1. `draft.sh` puts the files of a finished build in a draft release. It stops
   if the build is not the one of the version's tag, if a file differs from
   those that were checked, or if the version has a release or a draft already.

   ```sh
   TRY=1 ./draft.sh VERSION BUILD SHA256SUMS NOTES
   ./draft.sh VERSION BUILD SHA256SUMS NOTES
   ```

   `BUILD` is the number of the build, `SHA256SUMS` the list of the checked
   files and `NOTES` a file with the release's text. With `TRY=1` it checks
   everything and makes no draft.
2. The draft is checked again and marked as ready. From then on it stays as it
   is, and nothing is pushed here, because the next step refuses a release that
   has changed.
3. The owner presses Publish on the Scramble Tools admin site and enters a code.

A published release cannot be changed. A mistake needs a new version.

## Install tests

These tests install [viib](https://viib.run) the way people do, on clean
computers, and check that it works. Everything tested is what viib.run offers
on that day, which can be older than the newest release here.

To run them: Actions, Install tests, Run workflow.

| Where | What is tried |
|---|---|
| Windows Server 2025 on x64, Windows 11 on ARM64 | the zip and the MSIX package |
| Ubuntu 22.04 and 26.04, Debian 13, Fedora on x86-64 and ARM64 | the package, the archive and the install script |
| Debian 12 and Arch on x86-64 | the same |

For each file, a test

1. downloads it and checks it against the hashes viib.run lists
2. installs it
3. runs the `viib` command, opens the app and checks that it draws something
4. removes it and checks that nothing of it is left installed

A file viib.run does not offer is skipped, and the run's summary says so. A
file it does offer but that is missing, differs or does not work fails the run.
An ARM64 PC tries the x64 zip while there is none for ARM64, as Windows runs
that too.
