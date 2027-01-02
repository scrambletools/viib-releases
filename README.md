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

A version is published only after the owner has approved it by name:

```sh
TRY=1 ./release.sh VERSION BUILD SHA256SUMS
./release.sh VERSION BUILD SHA256SUMS
```

`BUILD` is the number of the finished build and `SHA256SUMS` the list of the
files that were checked. The script stops if the build is not the one of the
version's tag, or if any file differs. With `TRY=1` it does all of that and
publishes nothing. A published release cannot be changed.

## Install tests

These tests install [viib](https://viib.run) the way people do, on clean
computers, and check that it works. Everything tested is downloaded
from viib.run.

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
