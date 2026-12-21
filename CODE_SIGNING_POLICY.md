# Code signing policy

Free code signing provided by [SignPath.io](https://about.signpath.io), certificate by [SignPath Foundation](https://signpath.org).

## What is signed

Only Clarity's own files are signed: `Clarity Setup.exe` (also shipped as
`payload\FFXI-Clarity-multibox\ClarityOff.exe`) and the installer scripts `ClaritySetup.ps1`, `Detection.ps1`,
`Options.ps1`, `Runtime.ps1`, `Setup.ps1` and `CollectLogs.ps1`.

They are built from this repository by the [Release build](.github/workflows/release-build.yml) workflow on
GitHub and signed through SignPath. Third-party files in the package (ReShade, dgVoodoo2, OptiScaler,
DLSS5-Feeder and the others in [CREDITS.md](CREDITS.md)) are shipped exactly as their authors released them and
are not signed by this project. NVIDIA's DLLs are never shipped.

Every release lists the SHA-256 of its ZIP. `manifest.json` inside the package lists every file's SHA-256, and
Setup refuses to install a package whose files do not match it.

## Team roles

- Committers and reviewers: [OpMoonRise2](https://github.com/OpMoonRise2)
- Approvers: [OpMoonRise2](https://github.com/OpMoonRise2)

Every signing request is approved by hand. Contributions from others are reviewed before they are merged.

## Privacy

Clarity's installer and launcher do not send any information to other networked systems.

The bundled ReShade can check reshade.me for a newer version when the game starts (ReShade's own setting). No other
data is sent by the files in this package. Your game client, launcher (PlayOnline, Windower, Ashita) and
private server keep their own network behaviour.
