# Windows release recovery

The local 1.3.6-rc1 work is for testing only. Versions 1.3.4 and 1.3.5 are withdrawn. Keep protection enabled and leave quarantined files alone. Do not run a withdrawn installer or its ClarityOff helper. Source tags and previously uploaded Actions artifacts are separate from release assets. Check any mirrors before announcing availability.

## Publisher enrollment

1. Review [Azure pricing](https://azure.microsoft.com/en-us/pricing/details/artifact-signing/) and [Microsoft enrollment](https://learn.microsoft.com/en-us/azure/artifact-signing/quickstart). The account owner chooses the subscription and approves any charges. For an eligible individual, the Azure billing account must be Individual, and the legal name and sold-to address must match government ID. Review what appears on the certificate before proceeding.
2. In the Azure portal create an Artifact Signing account in the appropriate region. Use the Identity Verifier role for Public Trust identity validation. Complete that verification directly with Microsoft.
3. After approval create a Public Trust certificate profile. Grant the signing identity Artifact Signing Certificate Profile Signer scoped to that profile. Use interactive Azure authentication on the signing workstation. Keep credentials, identification and billing data out of the repository and chat.
4. Use the regional endpoint, signing account and profile to prepare an external metadata JSON file as described in [Microsoft signing integration](https://learn.microsoft.com/en-us/azure/artifact-signing/how-to-signing-integrations). Set Endpoint, CodeSigningAccountName and CertificateProfileName. Use the exact expected certificate subject for Publisher.
5. Build-Release.ps1 accepts StackDir, ForkCommit, Version, SigningMetadata, SigningLibrary (Microsoft x64 Azure.CodeSigning.Dlib.dll) and Publisher. The local verified client is Microsoft.Trusted.Signing.Client 1.0.95. Check credentials and signing costs before invoking. Build only from a reviewed clean checkout and verified inputs. TestOnly does not sign or produce a ZIP.

## Evidence and remaining work

- Local test directory only. Windows Defender 1.467.106.0 reported no threats on the unsigned folder. The archived-content check accepted a benign fixture and rejected a changed file. Missing signing configuration and invalid profile metadata stopped before signing.
- Windows PowerShell tests passed 137 installer assertions using copies of local NVIDIA files, 13 UI assertions, 9 VanaCore discovery assertions and 5 Options assertions. The dgVoodoo 2.87.2 upgrade lacked a fixture. Windower installation is suspended, and refusal replaces the normal Windower install suite for this build. The current test results do not qualify a release.
- The candidate excludes the modified Windower DLL. Do not substitute stock ReShade on Windower. Revalidate the keyboard and multibox behavior before restoring support. No cause for either Defender classification has been established.
- Sign only first-party files after review. Verify timestamps, publisher, script execution and the final archive on a fresh Windows system. The manifest checks consistency and is not a signed catalog. Verify all third-party inputs independently. Do not rely on the local manifest as proof of publisher identity.
- On a clean, fully updated Windows machine, download the exact candidate through a browser, extract in Explorer, and test GUI and command-line entry points, Retail, Ashita, VanaCore detection, unsupported renderer refusal, recovery and uninstall. Check Defender events, SmartScreen and publisher prompts. Record SHA-256, Windows build, engine and intelligence versions. Stop on any security alert. Never disable protection, add exclusions or suppress prompts. Validate the exact approved bytes again after any distribution step.
- No production signature, clean-machine validation, public advisory or release has been made on this branch. Update README and compatibility information before publishing. Public signing cannot guarantee future reputation or detection outcomes.

## Guided DLL import follow-up

The unsigned rc3 test directory used only the selected profile and files supplied through the GUI. Setup checks the profile before requesting missing files and defers live writes until validation succeeds. No external DLL downloads are performed. Options selections are session-only. The source guide opens in a browser on request.

Windows PowerShell tests passed 137 installer checks, 13 UI checks, 5 Options checks, 9 VanaCore discovery checks, 4 general discovery checks and 9 guided-install checks on each of two simulated GPU profiles. Both GPU fixtures used the locally available modified neural DLL. NVIDIA's original RTX 50 file and physical GPU rendering were not tested. The dgVoodoo 2.87.2 upgrade fixture was unavailable. Test-FreshSetup.ps1 takes -Package, -NvidiaDir and -Gpu 4080 or 5080.

The actual modal dialog accepted simulated WinForms file-drop events and returned a verified selection. A changed DLL was refused after preflight with no target writes. Defender 1.467.106.0 reported no threats in the unsigned rc3 test folder. This does not establish the cause of past detections or the reputation of a future signed download. The final documentation changes followed those tests. No signed build was produced.
