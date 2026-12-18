# GCloud Menu Bar

Check your Google Cloud CLI and Application Default Credentials (ADC) from the macOS menu bar. If one needs attention, sign in through your browser without opening a terminal.

<img src="Assets/menu.png" width="350" alt="The gcloud CLI is ready for dev@example.com while Application Default needs sign-in.">

## Install

You'll need macOS 13 or later, a Swift 6 toolchain, and the [Google Cloud CLI](https://docs.cloud.google.com/sdk/docs/install). From the repository root, run the following to build the app and start it at login.

```sh
./script/install_startup.sh
```

This installs a locally signed build in `~/Applications/GCloudMenuBar.app` and starts it in the background. Run the same command to update it.

**Can't see the cloud icon?** Press **⌘Space**, search for **GCloud Menu Bar**, and press Return. Opening the app from Spotlight or Finder brings up a standalone window, even when the app is already running. Close the window to keep the menu bar item active.

To try the app without setting up automatic startup, run `./script/build_and_run.sh` instead.

## Which sign-in do I need?

| Row | Used by | Sign-in command |
| --- | --- | --- |
| **gcloud CLI** | Commands you run with `gcloud` | [`gcloud auth login`](https://docs.cloud.google.com/sdk/gcloud/reference/auth/login) |
| **Application Default** | Local applications and Google Cloud client libraries that use ADC | [`gcloud auth application-default login`](https://docs.cloud.google.com/sdk/gcloud/reference/auth/application-default/login) |

The two sessions can expire independently. Choose **Sign in** on the row that needs it. If you close the browser tab, choose **Cancel** in the app or wait for the five-minute timeout.

**Ready** means the credential check succeeded at the displayed time. The CLI check requests a fresh token so a cached token can't mask a failed refresh. The ADC check asks gcloud for an access token and discards the output. Neither check predicts when you'll next need to sign in or tests permissions on a specific project.

The app checks on launch and about every 15 minutes. Waking your Mac or opening the controls triggers a check if the last one was at least a minute ago. Press **⌘R** to check both immediately.

## Troubleshooting

- **gcloud not found** — The app searches its own `PATH`, `~/google-cloud-sdk/bin`, `/opt/homebrew/bin`, and `/usr/local/bin`. A shell alias or a path set only in your shell profile may be unavailable at login.
- **Connection failed** or **Check timed out** — Check your network and retry with **⌘R**.
- **Using GOOGLE_APPLICATION_CREDENTIALS** — The selected file takes precedence over credentials created by browser sign-in. Update that file or remove the override from the app's environment and relaunch.

## Remove automatic startup

Run `./script/uninstall_startup.sh` to remove the per-user LaunchAgent. To uninstall the app too, choose **Quit** and move `~/Applications/GCloudMenuBar.app` to the Trash. Your gcloud credentials stay in place.

## Development

```sh
swift test
./script/build_and_run.sh --verify
./script/package_app.sh --release
```

The tests use local fixtures and require no Google account. The verification command quits any running copy, launches the debug build, and checks its process. The release command produces `dist/GCloudMenuBar.app` with an ad hoc signature for local use.
