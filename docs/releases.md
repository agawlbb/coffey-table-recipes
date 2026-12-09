> Current workflow (November 17, 2026): all development, dependencies, tests,
> packaging and image builds run on VM-laptop under `/home/dev/projects`, using
> `dev COMMAND...` and VM-only test databases. The VPS is production only;
> deploy VM-prepared files/prebuilt images through the existing `vps-admin`
> pairing only when requested. Older VPS development paths, `vps-host` aliases,
> host-side build commands and Windows checkout instructions below are historical
> and must not be followed. Never start the retained VPS development/BuildKit
> containers. See the repository AGENTS.md and `/home/dev/projects/AGENTS.md`.
> Requested Apple builds retain the existing macOS runner exception.

# Releases

Historical record: named chats, checkout ownership and branch locations below describe past work, not current workflow requirements. Follow [AGENTS.md](../AGENTS.md) for GitHub-canonical development, task coordination, merging and branch cleanup.

## Release command

### Required native link verification

Native shared-link routing is not complete until the domain-root association
files are published and verified. The Flutter web deploy does not publish these
files. Before marking a release complete, inspect the delivered APK certificate
with `apksigner verify --print-certs`, then run
`python tool/verify-app-links.py --fingerprint ACTUAL_CERTIFICATE_SHA256`.
The default fingerprint belongs to the APK delivered for 1.6.0; Play App Signing
may require a different certificate from the upload key. The web deployment
workflow now fails before building if the configured Android association is
missing or mismatched. Update the checker when signing changes.

For iOS, separately verify the signed app's Associated Domains entitlement,
provisioning, and matching Apple application identifier in the domain-root AASA
file. Do not treat the Android check as iOS verification. Test both cold/warm
shared-link opening on installed devices; report unperformed device checks.

If iOS AASA is missing or needs repair, the manual Ubuntu-only `ios-association.yml`
workflow uses the existing deployment token and signing team to publish only the
app's association. It verifies the domain document root, preserves existing JSON
entries and MIME rules, and requires a public HTTPS 200 JSON response without
redirects. It does not build an app or change Apple distribution settings.

The source for the domain-root Android file lives in the backend repository at
`hosting/assetlinks.json`. Deploy it to `coffeybean.com/.well-known/assetlinks.json`,
preserving any entries for other apps. This can be repaired independently of an
app build. Android may retain failed verification until it retries; check Open
by default / Open supported links on an already installed phone if necessary.

### Release execution

Android link repair after 1.6.0/1.6.1 on 2026-10-16: the domain-root
`assetlinks.json` was still 404 because only web assets had been deployed.
Published the association for the verified APK certificate. The public checker
and its three regression tests passed; Android re-verification reported the
domain verified with this app as owner. A normal, unforced link intent opened
recipe 14 directly in the installed emulator app and displayed its public
recipe screen. This was a warm-start check, not physical-phone/cold-start
acceptance. No new app build or reinstall was needed. The separate iOS
association repair and release validation are recorded under 1.6.1 below.

When the user says "create a release", review progress since the previous release, choose an appropriate version and increment its build number, validate and commit, create and push an immutable annotated tag, rebuild web/Android/signed iOS, explicitly dispatch hosted deployment using the release tag, publish the verified Android APK to the existing Google Drive recipe app folder using the procedure below, and upload signed iOS to TestFlight. Requested iOS runs need no separate approval; other macOS runner builds still require explicit approval. Verify Apple processing and internal distribution, observing the France exclusion policy. The Android publisher moves older Drive release APKs to trash only after downloading and verifying the replacement; retain unrelated files and signed iOS packages. A tag by itself does not authorize hosted deployment; the web workflow is manual-only and requires a release tag.

`CHANGELOG.md` covers previous releases using Git history, tags, and the release records below. Every future release must update it with the version, release date, and meaningful changes since the prior release. Commit the changelog before tagging the release. Describe only changes supported by the project history.

## VPS release setup

Run Git, Flutter and release tools through `/home/debian/.local/bin/dev exec`.
For login shells, first source `/home/debian/projects/.dev-tools/ctr-env.sh`.
Flutter and Android APK verification tools are persistent under `.dev-tools`
outside this repository. Never replace the existing Android signing identity
during setup.

Persistent release tooling is under `/home/debian/projects/.release-tools`,
outside Git. GitHub CLI uses `GH_CONFIG_DIR` set to its `github` subdirectory;
the authenticated account is `agawlbb`. Apple signing, Firebase and web hosting
secrets remain in GitHub Actions. iOS builds run on the existing macOS workflow;
the Linux VPS dispatches and monitors it.

The private `credentials` subdirectory contains `android-original.keystore` and
`firebase.json`, transferred from the laptop over Tailscale SSH. Keep that
directory mode 700 and credential files mode 600. The Android key was verified
against the previously distributed APK certificate:
`F8:DE:93:3F:14:B9:BB:4B:31:91:A9:4A:ED:C8:63:79:72:C5:AB:22:45:65:F6:AB:D7:80:8F:80:38:D1:20:97`.
For local recovery, explicitly sign the compiled APK with this keystore using
SDK `apksigner`; do not rely on Gradle's default debug-key location. Pass the
persistent Firebase file with `--dart-define-from-file` when building locally;
never commit either file.

The VPS accepts administration SSH on its Tailscale address `100.81.219.127`;
public-hostname SSH is blocked by its firewall. The laptop's existing
`vps_coffeybean_admin_ed25519` key authenticates as `debian`.

Android compilation uses the manual `android-release.yml` workflow on the
standard `ubuntu-latest` runner. It builds the requested immutable release tag
using Flutter 3.47.8, the existing encrypted `FIREBASE_CONFIG_JSON`, and
`ANDROID_KEYSTORE_BASE64`, which holds the original laptop signing key. The
workflow verifies package identity, version, signing certificate, non-debuggable
status and hosted app links, then saves the APK and `verification.json` as a
14-day Actions artifact. Dispatch from current `main` with the intended
`release_tag`; the workflow checks out that tag for compilation. Source and tag
pushes do not dispatch builds. The public repository's standard runner does not
use paid larger-runner capacity.
Allow the release build command to run pub itself: with this Flutter version,
`--no-pub` after a normal `pub get` skips release plugin regeneration and can
leave the dev-only integration-test plugin referenced by generated Android Java.
The original key is restored to a restricted temporary file and its public
certificate checked before compilation. After compilation, SDK Build Tools
36.0.0 explicitly signs the APK with that key, independently of Gradle's generated
debug identity. Certificate verification hashes its PEM certificate's DER bytes,
avoiding SDK-dependent human-readable output. Failed-verification APKs are kept
for one day as inspection-only artifacts; never distribute them without the
independent signature/version/provenance checks above.

Local Android attempts exceeded the 1.5 GiB development container's memory
limit, including after reducing Gradle memory. No successful local VPS APK build
is claimed. Local Gradle, NDK, SDK compilation platforms and setup/device tools
have since been removed, along with the obsolete Gradle settings template.
The VPS retains Build Tools 36.0.0 and a headless Java runtime for APK signing,
metadata, alignment and certificate checks. Flutter analysis and unit/widget
tests remain local; Android compilation runs on Actions without changing VPS
production/development resource limits.

### Android publication and automatic cleanup

Android releases are distributed in the existing Google Drive **recipe app**
folder. After a new APK is uploaded and checksum-verified, send Android devices
an informational notification that a new version is available in Google Drive.
It includes no link or click action. VPS APK hosting and the in-app update dialog
are retired. Historical release records below describe the previous delivery
method and remain evidence; they are not current publication instructions.

Download the successful Android workflow artifact into ignored `build/` storage.
Check `verification.json` against the release tag's exact source commit and the
APK SHA-256. Independently inspect the APK using `apksigner verify --print-certs`
and `aapt dump badging`; verify version, build, non-debuggable flag and original
certificate, then run the hosted app-link checker with that actual certificate.
Builds still need an explicit build/release request.

Publish using the private Drive OAuth configuration and the exact folder ID
recorded during setup (not the folder's display name):

```bash
/home/debian/.local/bin/dev exec python3 tool/publish-android.py \
  --apk build/verified-android/CoffeyTableRecipes-VERSION-buildBUILD.apk \
  --version VERSION --build BUILD --sha256 VERIFIED_SHA256 \
  --folder-id 1VM1K1Ge6sgjEjtoEjS7aGzHYiSzlLVE-
```

The publisher uses `/home/debian/projects/.release-tools/rclone` and
`/home/debian/projects/.release-tools/credentials/rclone.conf`, outside Git.
Run one Android publication at a time. It refuses newer/conflicting builds,
duplicate release filenames, and changed bytes under an existing release name.
It uploads the APK, downloads the actual Drive bytes and checks SHA-256, then
moves only lower-build `CoffeyTableRecipes-VERSION-buildBUILD.apk` files in the
selected folder to Drive trash. Upload/check failures preserve all older files.
Unrelated files, inspection APKs, subfolders and signed iOS packages are retained.
Repeated publication verifies the existing file without uploading a duplicate.
After Drive verification, the publisher sends the Android release announcement
using the private Firebase credential, then cleans up older authorized APKs.
A send failure keeps the verified new file and older releases; rerun publication
to retry. The private `/home/debian/projects/.release-tools/android-release-notifications.json`
receipt suppresses repeat sends after success. If a send response/receipt is
lost after FCM acceptance, a retry may resend; Android replaces the existing
App updates notification instead of stacking duplicates. Cleanup retries reuse
the receipt and do not announce the release again. Only one publication should
run at a time. Output includes the Drive link, checksum, notification-send status
and trashed names. Folder/file sharing is preserved; nothing is made public.
Give the user the verified Drive link.

Android subscribes to `android_releases` on launch after Firebase initialization,
independent of sign-in or timer sharing, and requests OS notification permission.
Registration is best effort and does not block startup. The native receiver posts
an App updates notice only for a higher build, including with Flutter stopped.
Its text says that the version is available in Google Drive. There is no
click action or embedded link; recipients use their own shared Drive location.
No metadata check, update dialog or automatic installation is performed.
iOS/web do not register for these announcements. Notification denial suppresses
the notice. Native receipt and device delivery require a later authorized build
and device test; existing 2.3.0 clients may already be subscribed, but retain their
original notification behavior until updated.

The sender uses `/home/debian/projects/.release-tools/credentials/timer-push.local.json`
(mode 600), Python's standard library and OpenSSL, with only Firebase messaging
permission. It is separate from the Drive OAuth credential. The release payload
contains kind/version/build only, without an account, link or folder path.
On 2026-10-29, OAuth and FCM `validate_only` checks passed for this payload;
no live announcement was sent. Existing release 2.3.0/build 39 was recorded as
the private baseline, so copying or republishing it does not generate a new
announcement. Future releases use their greater build number.

### Google Drive access setup

Setup is separate from publication. Use the owner's Google OAuth authorization
for rclone, not the Firebase messaging service account. rclone v1.75.2 is installed
as a private standalone executable from the official release with its SHA-256
checked. The config directory is mode 700 and `rclone.conf` must be mode 600.
Never paste OAuth tokens into chat, put them in Git, or include them in artifacts.

Run the one-time setup helper on the VPS host:

```bash
python3 tool/authorize-google-drive.py
```

For the initial browser consent only, forward loopback port 53682 over SSH:

```bash
ssh -N -L 53682:127.0.0.1:53682 debian@100.81.219.127
```

Open the helper's current authorization link in that browser. It requests only
`drive.file`, excludes prior broader scopes, asks for offline access, and enables
Google's OAuth-integrated Picker (`trigger_onepick=true`,
`allow_folder_selection=true`). Select the existing **recipe app** folder.
Do not approve a request for all-Drive access. The helper saves the refresh token
privately; the laptop is not required for future publications. The ChatGPT Drive
plugin is separate and its permission grant is not used as a VPS credential.

Google's restricted scope covers files/folders explicitly selected for the app
and files it creates. Existing child files are not assumed authorized by folder
selection alone: explicitly select any existing release APKs that the publisher
must clean up, or handle that initial legacy cleanup manually. Routine cleanup
then applies to APKs created by this publisher. A separate folder ID alone is
not an OAuth security boundary. See Google's
[desktop Picker authorization](https://developers.google.com/workspace/drive/picker/guides/desktop-mobile-picker)
and [Drive scopes](https://developers.google.com/workspace/drive/api/guides/api-specific-auth).

The user identified the [existing recipe app folder](https://drive.google.com/drive/folders/1VM1K1Ge6sgjEjtoEjS7aGzHYiSzlLVE-).
The setup helper pins `root_folder_id = 1VM1K1Ge6sgjEjtoEjS7aGzHYiSzlLVE-`
in the private `[ctr-drive]` config. Folder identity was supplied by the user and live
read/write access was verified after consent.
The publisher requires `type = drive`, `scope = drive.file`, and rejects a
command-line folder ID different from that configured destination. It also
sets `--drive-root-folder-id` and `--drive-scope drive.file` on every command.
No `drive`, read-all, sync or purge grant/operation is needed. All-Drive,
missing/mixed-scope or unpinned destination configs are rejected before any Drive operation.

After consent, list only the selected folder's immediate children. Exercise
upload/download/trash with a disposable probe before marking setup verified.
Do not create a second recipe app folder or change its sharing permissions.
The initial all-Drive authorization attempt was stopped without saving a Drive
credential. The replacement request was inspected and verified to include only
`drive.file`, Picker folder selection, `include_granted_scopes=false`, and
`access_type=offline`. Google consent completed on 2026-10-29. The private config is mode 600,
contains offline renewal credentials, and is pinned to the supplied folder.
Direct Google metadata readback verified the folder ID/name and upload capability.
The exact publisher client passed a live disposable upload/download/SHA-256/
trash check; the probe was confirmed absent afterward. No pre-existing file was
changed by the check. The SSH tunnel can be closed after initial consent.
A forced-expiry test verified unattended renewal using the private refresh token.
The already-released signed 2.3.0/build 39 APK was migrated to
[the verified Drive file](https://drive.google.com/file/d/1mNnSFKwYrEigaJf94mIr9Jnr744yUf2J/view) with
SHA-256 `e6915b67ecda537a6127a92d315c32eb59fc2bc8e8e5409f325668f26d81bf2b`.
The actual publisher uploaded it, downloaded it and verified the checksum.
No older APKs were visible to the restricted grant, so no old files were
removed. Existing manually uploaded files may need one-time individual
selection for cleanup; there is no claim that all legacy folder contents were
visible or removed. Folder/file sharing was preserved. This was a transfer of
an existing approved release, not a new build or release; that APK retains
its original 2.3.0 code. Source removal remains on the feature branch.


See [Android distribution change](android-updates.md) for source/removal checks,
live hosting status and any remaining Drive authorization step.

## 2.5.0 — conversational dish creation and completed VPS cutover

The user accepted the AI dish-chat work, requested merging all accepted work and
removing working branches, suppressed InMotion PHP/backend deployment, and
requested web/Android/iOS release. The user separately confirmed that the static
web app should still be published on InMotion. The accepted app/VPS feature
branches were merged into main and deleted locally and remotely. App acceptance
merge is `41761ebe32d913653a7b7641f1d8c6f3db1e98fd`; VPS main is
`7d66c4dc49e650150df83843e4d91180578f5821`. Running backend source hashes match
that VPS main, so no redundant restart or data/schema change is needed.

Version 2.5.0/build 47 includes conversational dish creation and variation/edit
review for all households, account and SQL child-mode migration to the VPS,
VPS recipe links/media and native associations, shared shopping refinements,
main-dishes-first meal planning and the Android timer-preferences startup repair.
It supersedes Android test build 46 and the previous 2.4.0 release. See CHANGELOG.
Release preparation uses the isolated `release/2.5.0` branch from fetched accepted
main. App pushes/builds are manual-only; the VPS has no push deployment workflow.

Local full Flutter analysis passed. The complete Flutter run passed 557 tests and
found one outdated import-choice assertion; the new AI method is now included
before Blank recipe, preserving the established blank-last order. After that
bounded correction, affected-file analysis and all 29 tests in
`flutter test --no-pub --concurrency=1 test/blank_recipe_test.dart test/recipe_chat_test.dart`
passed. The full local suite was not repeated. Existing web/iOS build workflows
perform their configured full checks on the tagged source. Previous deployed
backend validation remains applicable because its implementation is unchanged.

The InMotion repository is synchronized at
`5dc9dd03568a38c619a808fc08fac30bd18aa8b1`, whose accepted merge uses `[skip ci]`.
Its all-branches/all-tags push was already up to date and started no deployment.
The last existing backend run remains `41194982790`; do not dispatch retirement,
PHP upgrade, migration or configuration jobs as part of this release. Static
web publication writes generated app assets only. MySQL and SMTP remain on
InMotion. Existing encryption declarations remain accurate, no new cryptography
was introduced, and existing tester/territory settings excluding France are
retained. Package/source checks, actual signed identities and hosted associations,
Google Drive verification/notification and TestFlight processing are recorded
below after delivery. Physical-device native-link checks require an available
device; none is attached to this development environment.

Web run [41235473623](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41235473623)
succeeded with analysis, all **558 tests**, compilation, isolated deployment-client
checks and hosted metadata/asset hash verification. Independent public HTTPS
checks confirm 2.5.0/build 47 at immutable source
`02170f6f5c4a9cf69d92523fe638f0154dfea0fe`, the expected `/CoffeyTableRecipes/app/`
base path and available JS/font assets. Published `main.dart.js` SHA-256 is
`71b02fbeb52e3cb55130aae534a01fbf5c62fa2ca1b4a9cfcf9ddd01fc9b25df`.
Only static Flutter assets were published on InMotion; its PHP/backend retirement
workflow was not dispatched and its last existing run remains `41194982790`.

Android run [41235471250](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41235471250)
succeeded from the exact release tag. Independent artifact verification confirms
package `com.coffeytable.coffey_table_recipes`, version 2.5.0/build 47,
non-debuggable status, immutable source `02170f6f5c4a9cf69d92523fe638f0154dfea0fe`,
compiled VPS recipe-link route and original certificate SHA-256
`f8de933f14b9bb4b3191a94aedc8637972c5ab224565f6abd7808f8038d12097`. The actual-certificate hosted Android
association check passed. The workflow also verified the retained Kotlin JNI
classes required by timer preferences. APK size is 70,014,442 bytes;
SHA-256 is `0a53a84506c4ee8360b9bc438d4783b2280b29871ba1f8b983a877828ef6215e`.

The exact-tag `tool/publish-android.py` used the private restricted Drive OAuth
configuration and pinned recipe app folder. Uploaded bytes were downloaded and
SHA-256 matched before informational FCM notification and cleanup. FCM accepted
the notice with no link or click action; device receipt is not claimed. No older
matching release APK was visible (`removed=[]`); test APKs, unrelated files,
signed iOS packages and sharing were retained. Verified
[Android Drive APK](https://drive.google.com/file/d/16lsi95dbnFOkP2A1y6YmRJ3hZ9rkHfHe/view). No APK or metadata was published on the VPS.

Signed iOS run [41235472392](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41235472392)
succeeded with analysis, all **558 tests**, iOS tooling checks, archive/export,
actual signed-package verification and App Store Connect upload. Exported IPA
SHA-256 is `ac5b4d6968bd34ec8928ff459b8b98c3f45ce4eee6e15b2c0ee4d53159451317`, from immutable source
`02170f6f5c4a9cf69d92523fe638f0154dfea0fe`. Runner, ShareExtension and TimerWidget verify
version 2.5.0/build 47, strict signatures, unexpired App Store Connect profiles,
matching signed application/team identities, and non-exempt-encryption false
flags. Actual exported Runner production APNs and Associated Domains match the
hosted AASA; required App Groups pass. Verification completed at 19:57:02Z and
upload submission completed at 20:00:22Z. Existing tester/territory settings were
not changed; France exclusion is retained. Read-only Apple processing and existing
Family-group availability verification follows below.

Apple status run [41236913969](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41236913969)
verified build `a132afee-3e90-4fd0-ba21-3409b06b9281`: processing **VALID**,
usesNonExemptEncryption false, internal state **IN_BETA_TESTING**, and
ready=true for the existing **Family testers** group. No
additional upload, tester invitation or territory change was needed. All three
platforms are delivered from `v2.5.0`; web and native actual-package association
checks passed. Physical-device installation/link resolution, background behavior
and notification receipt were not exercised because no device is attached.
Release records are committed back to main; temporary release branches are removed
only after verifying their commits are contained in main. Historical detached
worktrees, recovery evidence, test APKs and immutable release tags are preserved.

## 2.4.0 — VPS AI transport and Google Drive Android releases

User requested stale local branch cleanup and all-platform release from main. After fetch/prune, live app and inMotion remotes contained only main. The deleted feature/vps-ai-websocket local branch was verified as an ancestor of canonical main and removed without discarding unique work; historical detached archives were preserved. Laptop integration copies fast-forwarded cleanly. Isolated task codex/release-2.4.0 began from fetched app main `573e51e7ce94174c851b9efa83b2a56bb78493ef`. The active backend task was coordinated with user permission and completed its integration, deployment and branch retirement before release publication; no overlapping source/signing job was found. All project local branches/tags are synchronized before immutable tagging.

Version 2.4.0/build 40 includes the approved existing-screen AI stage/elapsed display, authenticated VPS AI WebSocket transport for imports/clarifications/variations/photos/categories, long-run heartbeat responsiveness and cancellation. Signup/account administration remains on inMotion. Drive-only Android delivery and informational higher-build notices replace VPS APK hosting, metadata polling and update dialogs; no link/click action or automatic installation is added. Release uses the original Android signing identity and exact authorized Google Drive folder `1VM1K1Ge6sgjEjtoEjS7aGzHYiSzlLVE-`; credentials stay private and sharing unchanged.

Backend task confirms VPS main deployment and source/artwork/public-WebSocket verification. Shared-hosting deployment [41194982790](https://github.com/agawlbb/coffey-table-recipes-server/actions/runs/41194982790) succeeded at main `42ab6258f6a2ace0fcdeb9f64e5df538028241ec`; independent receipt/health checks match. No redundant deployment or schema/data/outbox reset is required. Source validation records 544 full Flutter tests followed by 40 focused AI/reconnect/import/editor tests, affected analysis and companion fixture/wire checks; Android notices passed 14 focused tests. Release CI runs the complete integrated suite. The Drive publisher's 23 fixture tests passed again on Linux at source main; Windows passed its other assertions but cannot implement the POSIX mode-600 assertion, so that Windows suite is not claimed passing. No paid AI calls or physical-device background/notification tests are included. Existing HTTPS/WSS and Firebase encryption declarations remain accurate; France exclusion is retained. Platform delivery, actual package identities/app links and TestFlight processing results follow below.

Web run [41195671399](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41195671399) succeeded with analysis, all 545 tests, compilation, deployment-client checks and hosted asset verification. Public metadata confirms 2.4.0/build 40 at immutable source `6a4227a390f31f9edef9e3282667ec8bccd4a126`. Backend receipt/health matches already-deployed main; no redundant backend publication or data operation occurred.

Android runner [41195674124](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41195674124) succeeded on the exact tag. Artifact report source/version/build/hash were independently verified on the laptop; SDK apksigner verifies original certificate `F8:DE:93:3F:14:B9:BB:4B:31:91:A9:4A:ED:C8:63:79:72:C5:AB:22:45:65:F6:AB:D7:80:8F:80:38:D1:20:97`, v2/v3 signatures and non-debuggable package 2.4.0/code 40. Actual-certificate hosted assetlinks check passed. APK size 69,940,371 bytes, SHA-256 `a58d3f3055e7efce15cac7bc9fe066d2b305a264f12026eada4fb8df14e40f77`. Data-preserving emulator update verifies installed version, verified domain, unforced cold/warm recipe 14 opening and Chinese Orange Chicken rendering. Only the test emulator started here was stopped; no cache/outbox/retained-data reset occurred. No physical Android device was connected.

The exact-tag publisher ran in the existing Linux development environment from private staging, using restricted Drive OAuth and the pinned recipe folder ID. Uploaded APK bytes were downloaded and SHA-256 verified before FCM announcement/cleanup. Result notified=true; no older authorized release APKs were visible, so removed=[] and no unrelated files were touched. Sharing remains unchanged. Verified [Google Drive APK](https://drive.google.com/file/d/1WX2lyLe95dkJROVl1Yy4Ftxl6Djg_oUg/view). The notification contains no link/click action; no in-app update window, VPS APK/metadata publication or automatic installation occurs. Physical notification receipt and manual device installation remain unverified; FCM acceptance is not proof of delivery.


Single signed iOS run [41195676572](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41195676572) succeeded with analysis, all 545 tests and iOS tooling checks. UTC stages: Apple archive 11:20:52Z, export 11:25:00Z, signed-package verification 11:28:00Z, upload success 11:31:11Z and credential/keychain/job cleanup complete 11:31:13Z. Exported IPA SHA-256 `84a190789f278844f2e7da7774c1cf69afc1c772b02699689ca7dcee86ef1bb5`, immutable source `6a4227a390f31f9edef9e3282667ec8bccd4a126`. Runner, ShareExtension and TimerWidget verify strict signatures, version 2.4.0/build 40, nonexpired App Store Connect profiles, matching signed application/team identities and non-exempt-encryption false declarations. Actual exported Runner production APNs/Associated Domains match hosted AASA; required App Groups pass. No tester/territory changes were made; France exclusion retained. Initial read-only checker 41196546897 expired before upload completed; only status verification was repeated, without duplicate build/upload. Physical iPhone links, background timer alarms and AI suspension behavior remain unverified.

Apple recheck [41197244452](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41197244452) verified build `6502c90b-d292-4d0a-b42a-12e46a09bbf0` at 11:33:42Z: processing VALID, usesNonExemptEncryption false, internal state IN_BETA_TESTING and ready true for the existing Family testers group. The signed build/upload ran once; only the read-only listing check was repeated.

## 2.3.0 — VPS data transport and Android release updates

User-requested all-platform release, version 2.3.0/build 39. Isolated task `codex/release-2.3.0` began from fetched canonical app main `0c4af6813e2452589497b3a955ce790d1f7a8f35`, then integrated completed maintenance main `3e87e53cade5f5f0ec07c3b249ca8445a5d9697b`. No permanent owner approval is required. The active tool-cleanup task was coordinated with user permission; its source and container changes were completed before release integration. This release does not start or use the development container; GitHub runners compile all three apps, independent laptop SDK tools verify Android, and the VPS host performs publication. Canonical main is integration-only; preparation and final evidence use the isolated temporary branch.

The user requested removal of backend_migration if fully merged. Fresh live app/inMotion heads showed only main; migration branches were already merged and retired. Historical archive worktrees and unrelated files remain untouched. App source includes accepted Android release notifications/update dialog and the VPS recipe/household/meal/timer transport migration. The visible behavior was disclosed before release: the existing green connected icon applies throughout the household app, obsolete manual data-sync/status controls are removed, and Android offers the trusted APK download on launch/resume. Installation remains manual. SQL, signup/invitations/account policy and AI access stay on inMotion; existing photos remain valid, new uploads persist on VPS.

Matching inMotion main `c5503a3312c680cf5f39d5a4a96b8ab56a534926` is deployed with a matching public receipt and healthy API. VPS main `b977c8f0bf18fc4845ee1f9c81b5e0e402105c09` records deployed runtime `f3056931e90ead6ca6b91a5ffad1daca89916863`; its validation confirms live socket/public-recipe reads, credential revocation and production CPU policy. No redundant backend publication, schema migration or data reset/replay is required for this app release. Source evidence covers 544 full Flutter tests followed by 85 focused account/timer/socket tests, Android update tests, 11 publisher tests and companion disposable-PHP/real-WebSocket/deployment-preservation checks. Release web/iOS CI runs the complete integrated suite. No dependencies or cryptographic algorithms were added; existing HTTPS/WSS and Firebase transport retain the accurate non-exempt-encryption false declaration and France exclusion. Physical device notification delivery, app-update tapping/installation and iPhone links remain acceptance limits, not proven by CI.

All project branches/tags are synchronized before immutable tagging. Frontend workflows are manual-only; backend main normally deploys on push, but unchanged synchronized backend source needs no redundant deployment. Runtime source/provenance, hosted web, actual Android certificate/app links, public APK checksums/FCM publication and signed iOS/TestFlight results follow after verification.

Web run [40865014303](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40865014303) succeeded with analysis, all 545 tests, compilation, deployment-client checks and public hosted asset verification. Public metadata confirms 2.3.0/build 39 from immutable source `fe83d0399c83a5da089bb2223ac1feb326a84b96`. Both backend deployments were already live and their source/receipt evidence was checked; no redundant backend restart or schema change was performed.

Android GitHub runner [40865021115](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40865021115) succeeded using the exact tag. Artifact report source/version/build/hash were checked independently on the laptop. SDK apksigner verifies original certificate `F8:DE:93:3F:14:B9:BB:4B:31:91:A9:4A:ED:C8:63:79:72:C5:AB:22:45:65:F6:AB:D7:80:8F:80:38:D1:20:97`, signatures v2/v3 and non-debuggable package 2.3.0/code 39; explicit actual-certificate hosted assetlinks check passed. APK size 69,940,371 bytes, SHA-256 `e6915b67ecda537a6127a92d315c32eb59fc2bc8e8e5409f325668f26d81bf2b`. Data-preserving emulator update verifies installed version, verified domain and unforced cold/warm recipe 14 links rendering Chinese Orange Chicken. The new notification permission was granted only on the test emulator to complete first-launch testing; physical notification delivery/tapping remains unverified. Only the emulator started here was stopped; no data/cache/outbox reset occurred.

The exact-tag Linux publisher ran on the VPS host from a private temporary staging directory, using the existing protected Firebase sender credential. Both versioned and stable HTTPS downloads passed MIME/status/hash checks, latest.json was updated, FCM accepted the release notification and its private receipt records build 39. Only then was obsolete hosted 2.2.1/build 38 APK removed. The stable download is https://vps.coffeybean.com/recipes/android/latest.apk; public metadata SHA-256 matches the artifact. No Google Drive copy or automatic app installation occurs. The optional publisher test attempt on Windows could not import Linux fcntl; it is not claimed passed there. Existing Linux 11-test source evidence is retained, and actual host publication passed. This task did not restart the development container; it was later observed running, so no attempt was made to stop other tasks' work.


Single signed iOS run [40865025239](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40865025239) succeeded with analysis, all 545 tests and iOS tooling checks. UTC stages: Apple archive 11:33:07Z, export 11:36:54Z, signed-package verification 11:40:00Z, upload success 11:43:16Z and credential/keychain/job cleanup complete 11:43:22Z. Exported IPA SHA-256 `7ca4a678e651a14e2c19736fe81fec2367136a2f3955e9be8f853946df1fa784`, source `fe83d0399c83a5da089bb2223ac1feb326a84b96`. Runner, ShareExtension and TimerWidget verify strict signatures, version 2.3.0/build 39, nonexpired App Store Connect profiles, matching signed application/team identities and non-exempt-encryption false declarations. Actual exported Runner production APNs and Associated Domains match hosted AASA; required App Groups pass. No Apple territory/tester changes were made; retain France exclusion. Physical iPhone links, background timer alarms and push delivery remain unverified; successful signing does not prove device behavior. No duplicate build/upload was started.

Initial Apple checker 40867013723 expired before the build appeared; only the read-only check was repeated. Recheck [40868262310](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40868262310) verified build `3094273a-185e-4108-b858-2326812aa14b` at 11:50:22Z: processing VALID, usesNonExemptEncryption false, internal state IN_BETA_TESTING and ready true for the existing Family testers group. No duplicate build/upload or distribution changes were needed.

## 2.2.1 — shopping reconnect and VPS release setup

Version 2.2.1/build 38 uses immutable tag `v2.2.1`, app source
`bbb647d84182f6f8540df47b99da68fff09391a7`. The accepted reconnect fix starts
shopping synchronization immediately when networking returns, caps retry delay
at five seconds and prevents stale connection attempts/snapshots from blocking
recovery. Pending edits are preserved; no app update control is added.

Android compilation in
[40789084508](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40789084508)
used the exact tagged source. Its guard rejected Gradle's generated runner debug
identity and retained the APK for inspection. On the VPS, SDK `apksigner` signed
that compiled package with the original key. Independent checks passed for the
actual F8:DE release certificate, package identity, version/build 2.2.1/38,
non-debuggable flag, 16 KiB ZIP alignment, all four native Firebase resource values
against the owner's configuration, and hosted Android app links. No source
changes or recompilation were needed for signing recovery. The final delivered
APK SHA-256 is
`4a2575be159618f820fc25553d6ea337ab0fca9dbac3b1b88df086b1fefcd9d1`.
The publisher verified both public HTTPS URLs and installed
<https://vps.coffeybean.com/recipes/android/latest.apk>. This first publication
had no older hosted APKs to delete; future publications automatically prune them
only after public-download verification. Google Drive was not authorized or
modified. CI now performs explicit original-key preflight and signing.
The corrected standard-runner workflow passed end to end in
[40790077811](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40790077811),
including saved-key preflight, compilation, explicit original-key signing,
package/provenance/certificate/app-link verification and verified artifact upload.
This validated future builds without replacing the already verified public APK.

Local Flutter 3.47.8 analysis and all 535 tests passed. All six publisher tests
passed, covering successful cleanup, invalid source hashes, failed public
downloads, latest-link rollback, newer-release protection and immutable release
filenames. Android workflow YAML, shell and embedded Python validation passed;
the certificate hash calculation was checked against the actual original public
certificate. The VPS setup and publication procedure above records persistent
credentials and the switch from resource-limited local Android compilation to
standard public-repository GitHub runners. No paid larger runner was selected.

Web deployment [40783695459](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40783695459)
passed; independent cache-busted HTTPS metadata confirms version 2.2.1/build 38
and the exact tagged source. The PHP backend remains synchronized at
`5424e9dbb9e5e559784f5aa6e3bedd070d3b6edb`; unchanged source required no backend
redeployment or database changes.

Signed iOS [40783699387, attempt 2](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40783699387/attempts/2)
passed archive, export, strict app/ShareExtension/TimerWidget signature and
provisioning checks, production APNs, encryption declarations, and hosted AASA
matching against the actual signed app. IPA SHA-256 is
`3623a8f12ab332f22f55e7c1b908deed84a2fd531dee17f2925f55f44c391255`,
source matches the tag. Attempt 1 stopped at an Apple distribution-signature
export error before any upload; the single failed-job retry succeeded without
credential replacement or revocation. Read-only TestFlight checker
[40788369855](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40788369855)
confirmed Apple build `d2c3d52a-e483-4734-b16b-9a5ec4b30255` is VALID,
usesNonExemptEncryption false, IN_BETA_TESTING and ready for the existing Family
testers group. No tester invitations or territory changes were made; France
exclusion remains in force. Physical-device installation, cold/warm recipe
links and native alarm/push acceptance were not performed in this VPS session.

## 2.2.0 — persistent shopping synchronization

Release 2.2.0/build 37, tag `v2.2.0`, built from app main commit `111407cc8b34b623e5458166b92ebf23461fd859`. App migration `migration/shopping-websocket` and HA migration of the same name were fast-forwarded into main. Backend `migration-take-2` was fast-forwarded into main at `5424e9dbb9e5e559784f5aa6e3bedd070d3b6edb`; the superseded `migration/vps-backend` was excluded on explicit user instruction. All development branches are retained at the user's request. The independent VPS repository already has its accepted source on main; this release does not recreate or redeploy that service.

Local Flutter 3.47.8 analysis passed and all 530 tests passed in one release-suite run. Web deployment [40770549091](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40770549091) passed its checks and verified hosted version 2.2.0/build 37 and the expected source commit. Backend deployment [40769983879](https://github.com/agawlbb/coffey-table-recipes-server/actions/runs/40769983879) verified its exact hosted source, health, CORS and private paths; live health is ok and the retired HA shopping HTTP endpoint returns 410. HA main validation [40769939128](https://github.com/agawlbb/home-assistant-coffey-table-recipes/actions/runs/40769939128) passed.

Android `flutter build apk --release --no-pub --dart-define-from-file=config/firebase.local.json` passed from main. The delivered APK is `G:\My Drive\recipe app\CoffeyTableRecipes-2.2.0-build37.apk`, SHA-256 `b57860377fe02c85d6a3301a2c99d1cd9af5e234fc84696ac03381e1a2f1c6d0`. Its existing debug signing certificate is `f8de933f14b9bb4b3191a94aedc8637972c5ab224565f6abd7808f8038d12097`; APK signature, version/build and copied hash verified. The hosted Android association checker passed against that actual certificate. The superseded release APK was removed after replacement verification; the separately named migration test APK remains.

Signed iOS build/upload [40770553353](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40770553353) succeeded. The exported IPA SHA-256 is `02cff31040d35da2f8d69d263d7c4c3793f6b6e0dcdb1970fc38b3c593ca97a2`, source `111407cc8b34b623e5458166b92ebf23461fd859`. Runner, ShareExtension and TimerWidget all passed strict signature, App Store provisioning, identity, version 2.2.0/build 37 and encryption-declaration checks. Production APNs, required App Groups and hosted iOS association matched the signed app. Apple upload succeeded at 21:34:26 UTC. Read-only checker [40772705018](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40772705018) confirmed VALID processing and readiness for the existing Family testers group. No distribution territory or tester changes are requested; the existing France exclusion remains. Physical-device cold/warm recipe links and native alarm/push behavior are not claimed by these source/package checks.

## 2.1.5 — recipe variation timeout recovery

User-requested all-platform patch release 2.1.5/build 36. CTR owner granted fresh exclusive canonical client/backend/build/signing handoff. Fresh inspection found clean client main `f5cd6a8b92736758be145b1cb9323bd68177336b` and backend main `8b423fe6796f35d4c1f8831f68a262797cd68ae1`, matching live GitHub. The unrelated remote FanControl signing-infrastructure branch is preserved under Joe's standing instruction not to worry about branches unrelated to this project; no CTR feature branch exists. Historical detached archive worktrees are untouched. Latest signing run 40523722391 and backend deploy 40564277229 completed successfully, no Dart/Flutter/Java processes or competing canonical writes were found; existing adb server retained. Both repositories' local branches/tags are synchronized before immutable tagging. Frontend workflows remain manual-only. Backend main normally deploys on push; compatible source is already deployed, so unchanged synchronization needs no redundant publication.

The disclosed visible behavior is bounded recovery on the existing variation preparation screen (six attempts/150-second total deadline), with stable request identity/answers, input-preserving typed errors, and cancellation on navigation/offline. Explicit provider failures are not automatically regenerated; no controls or screens added. Source handoff verified 43 focused variation/API tests and affected-file analysis. Backend 93 variation/provider, 256 AI validation and two diagnostic-parser checks plus changed PHP syntax passed; legacy recipe-import MySQL suite remains unavailable due to retired local database and is not claimed passed. Release CI performs the complete app suite. Exact original network/client failure is unproven: read-only inspection found the reported draft completed. No paid AI calls, saved-recipe/shopping data edits, data/outbox reset/replay, membership or hosting-setting changes are performed. No dependency/encryption/signing identity changes; retain accurate declarations and France exclusion. Isolated SDK remains Flutter 3.47.8/Dart 3.13.7 in ignored build/tools; shared SDK/PATH untouched, no flutter clean. Platform delivery and actual signed-artifact link checks follow below.

Web run [40565933360](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40565933360) succeeded with analysis, all 523 tests, compilation, deployment-client checks and hosted asset verification. Public metadata confirms 2.1.5/build 36 from immutable source `3b82139db213a5c62e75b09de2aa01e5d56d012b`. Independent backend health is OK and receipt matches already-deployed compatible `8b423fe6796f35d4c1f8831f68a262797cd68ae1`; no redundant backend deployment occurred.

Android release compilation passed in 211.9 seconds using isolated Flutter 3.47.8. Signature/metadata verify non-debuggable 2.1.5/code 36. Delivered `G:\My Drive\recipe app\CoffeyTableRecipes-2.1.5-build36.apk` matches source SHA-256 `5cb2fc56b55342f5c9d482d47ed2cc2b2957250c061acec6768653667f3e9ca1` (69,645,568 bytes). Actual certificate `F8:DE:93:3F:14:B9:BB:4B:31:91:A9:4A:ED:C8:63:79:72:C5:AB:22:45:65:F6:AB:D7:80:8F:80:38:D1:20:97` matches hosted assetlinks via the explicit fingerprint checker. Data-preserving emulator update verifies installed 2.1.5/36, verified domain, unforced cold/warm recipe 14 opening and Chinese Orange Chicken rendering. Only obsolete 2.1.4/build 35 APK was removed after replacement checksum verification; only the test emulator started here was stopped. No physical Android device was connected. Physical iPhone universal links and native reminder/push/alarm delivery remain unverified. No data, pending edits or retained archives were reset/replayed, and no paid AI generation was invoked for release validation.


Single signed iOS run [40565938514](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40565938514) succeeded after analysis, all 523 tests and iOS tooling checks. UTC stages: Apple archive 19:15:54Z, export 19:20:37Z, actual signed-package verification 19:24:08Z, upload success 19:27:26Z and credential/keychain/job cleanup complete 19:27:33Z. Signing slot returned to CTR owner; no additional CTR build/upload started. Exported IPA SHA-256 `8a1f0d441036aea33f252836599a8dc6be19733384b653f34d6a0286842ce599`, source `3b82139db213a5c62e75b09de2aa01e5d56d012b`. Runner, ShareExtension and TimerWidget verify strict signatures, version 2.1.5/build 36, nonexpired App Store Connect profiles, matching signed application/team identities and non-exempt-encryption false declarations. Actual exported Runner production APNs and Associated Domains match hosted AASA; required App Groups pass. No Apple territory/tester changes; France exclusion retained. Physical iPhone universal links and native reminder/push/alarm delivery remain unverified. Original variation-response failure remains unproven; mocked timeout recovery coverage does not establish physical-device reproduction.

Apple checker 40568253640 expired before the new build appeared; only the read-only status check was repeated. Recheck [40569689724](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40569689724) verified build `751a7ca7-7cce-484a-9021-afbe918cf1f5` at 19:31:56Z: processing VALID, usesNonExemptEncryption false, internal state IN_BETA_TESTING and ready true for the existing Family testers group. No duplicate build/upload or distribution changes were needed.

## 2.1.4 — remove unrequested local draft controls

User-requested all-platform patch release 2.1.4/build 35. CTR owner granted fresh exclusive canonical client/backend/build/signing handoff, confirming FanControl 0.9.0/build 18 signing handback. Fresh inspection found clean client main `2129576aa8cb76a07c2dc27580380c1d53cbec16` and backend main `67c6804283d5e70c82419ddf2e506f4299f4c130`, matching live GitHub, only main locally/remotely, historical detached archive worktrees untouched, no app build processes or active release jobs. Existing adb server is retained. All branches and tags in both repositories are synchronized before immutable release tagging. Frontend workflows remain manual-only; backend main normally deploys on push, but unchanged source needs no redundant publication.

The disclosed visible change removes the unrequested Saved local drafts history control/dialog and archive-only Local drafts retained status. Underlying retained edits, pending uploads, errors and conflict resolution remain unchanged; no history/data repair, outbox replay/reset, cache clearing, uninstall or membership change is performed. Source handoff verified all 43 local-data tests and affected-file analysis under isolated Flutter 3.47.8/Dart 3.13.7. Release CI performs the full suite; version/docs edits require diff review. No dependency, native signing or encryption changes; retain the accurate encryption declaration and France exclusion. Shared SDK/global PATH are untouched; isolated SDK remains inside ignored build/tools/flutter-3.47.8, so do not flutter clean. Actual package delivery, installed links and TestFlight processing results follow after verification.

Web run [40259735484](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40259735484) succeeded with analysis, all 518 tests, compilation, deployment-client checks and hosted asset verification. Public metadata confirms 2.1.4/build 35 from immutable source `407cb033d330149230344d4283b38db596ffec3d`. Independent backend health is OK and receipt remains unchanged `67c6804283d5e70c82419ddf2e506f4299f4c130`; no redundant backend deploy occurred.

Android release compilation passed in 212.9 seconds with isolated Flutter 3.47.8. Signature/metadata verify non-debuggable 2.1.4/code 35. Delivered `G:\My Drive\recipe app\CoffeyTableRecipes-2.1.4-build35.apk` matches source SHA-256 `30a339f0a7e02d583afff6bb351567c8908238640f12812d9d24bd6f44006380` (69,645,572 bytes). Actual certificate `F8:DE:93:3F:14:B9:BB:4B:31:91:A9:4A:ED:C8:63:79:72:C5:AB:22:45:65:F6:AB:D7:80:8F:80:38:D1:20:97` matches hosted assetlinks via the explicit fingerprint checker. Data-preserving emulator update verifies installed 2.1.4/35, verified domain and unforced cold/warm recipe 14 opening with Chinese Orange Chicken rendered. Only obsolete 2.1.3/build 34 APK was removed after replacement checksum verification; only the test emulator started here was stopped. No physical Android device was connected. Physical iPhone universal links and native reminder/push/alarm delivery remain unverified. No household data, pending edits or internal retained archives were reset or replayed.


Single signed iOS run [40259737746](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40259737746) succeeded with analysis, all 518 tests and iOS tooling checks. UTC stage times on October 26 (October 25 local): Apple archive 02:45:17Z, export 02:49:40Z, signed-package verification 02:52:46Z, upload success 02:56:12Z and credential/keychain/job cleanup complete 02:56:19Z. Signing slot returned to CTR owner at completion for separate-project coordination; no further CTR signing run was started. Exported IPA SHA-256 `0ca3711f93d413528bfe5df9511b45e7ae7a602ed1dc54a4d7f39349a52c9a18`, source `407cb033d330149230344d4283b38db596ffec3d`. Runner, ShareExtension and TimerWidget verify strict signatures, version 2.1.4/build 35, nonexpired App Store Connect profiles, matching signed application/team identities and accurate non-exempt-encryption false declarations. Actual exported Runner production APNs and Associated Domains match hosted AASA; required App Groups pass. No Apple territory/tester changes; France exclusion remains required. First read-only Apple checker 40260893167 expired while the uploaded build was not yet listed; repeated only status verification, without duplicate build/upload. Physical iPhone links and native reminder/push/alarm delivery remain unverified.

Apple recheck [40261675884](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40261675884) verified build `0c7f74b0-996d-4638-b857-23e448749c6f` at 02:58:38Z October 26 (October 25 local): processing VALID, usesNonExemptEncryption false, internal state IN_BETA_TESTING and ready true for the existing Family testers group. Only the read-only check was repeated; the signed build/upload ran once.

## 2.1.3 — durable and repeat-safe shopping synchronization

User-authorized all-platform repair release, version 2.1.3/build 34 and immutable tag v2.1.3. CTR owner and fix chat granted exclusive canonical checkout/build/signing handoff. Fresh inspection found clean client main `44c8a1e551a8a83ac1e9368447d36ef9657b9745` and backend main `67c6804283d5e70c82419ddf2e506f4299f4c130`, matching live GitHub heads; only main exists in either repository. Historical archive worktrees are untouched. No active release workflows or app build processes were found (existing Gradle/Kotlin daemons and adb server retained). Frontend workflows remain manual-only. Backend main normally deploys on push; its compatible shopping protocol already deployed successfully in run 40141205344, so unchanged synchronization needs no redundant deployment.

Changes and source validation are recorded in docs/shopping-sync-reliability.md. Reused the matching 518-test full-suite evidence under isolated official Flutter 3.47.8/Dart 3.13.7, followed by all 43 local-data tests and affected-file analysis for the diagnostic-only final change. Version/docs edits do not invalidate that evidence; platform CI retains its full-suite gates. PHP syntax and ephemeral shopping/snapshot/request/Home Assistant fixtures passed in the source handoff. Both repositories' branches and tags are synchronized before tagging. No dependency/encryption/signing identity changes; retain accurate export declaration and France exclusion. No historical shopping repair, department/item edits, outbox replay/reset, uninstall or cache clearing is authorized or performed. Original physical-device HTTP failure and recovery remain unproven. SDK remains in ignored build/tools/flutter-3.47.8; do not flutter clean while it is there. Platform publication and actual signed-artifact link verification follow below.

Web run [40141852764](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40141852764) succeeded: clean analysis, all 518 CI tests, compilation, deployment-client checks and hosted asset verification passed. Public version metadata confirms 2.1.3/build 34 from immutable source `260cf4fe238cd807041d54445230ea16ab2ecef6`. Independent backend health is OK and public receipt remains the already deployed compatible `67c6804283d5e70c82419ddf2e506f4299f4c130`; no redundant backend publication or live shopping edit occurred.

Android release compiled successfully in 123.1 seconds through isolated Flutter 3.47.8. Signature/metadata verify non-debuggable version 2.1.3/code 34. Delivered `G:\My Drive\recipe app\CoffeyTableRecipes-2.1.3-build34.apk` matches source SHA-256 `6c74016419970ae849e1c18c33c1887561ae6275fe2b2acfc949dcb1c9de801d` (69,645,652 bytes). Actual certificate `F8:DE:93:3F:14:B9:BB:4B:31:91:A9:4A:ED:C8:63:79:72:C5:AB:22:45:65:F6:AB:D7:80:8F:80:38:D1:20:97` matches hosted assetlinks through the explicit fingerprint checker. Data-preserving update of the existing emulator verifies installed 2.1.3/34, verified domain, unforced cold/warm recipe 14 links and Chinese Orange Chicken rendering. Removed only obsolete 2.1.2/build 33 APK after replacement checksum verification; stopped only the test emulator started here. No physical Android device was connected. Physical-device shopping failure/recovery and native reminder/push/alarm behavior remain unverified; no uninstall, cache/outbox reset or department changes were performed.


Signed iOS run [40141854461](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40141854461) succeeded after analysis, all 518 tests and iOS tooling checks. Apple archive started 23:21:58Z, export 23:25:55Z; actual exported-package checks passed 23:28:47Z and upload succeeded 23:32:00Z. IPA SHA-256 `6c7ca3086d7f02f8d486ebfa4b6d405c89bbaa6155ccf643d1329cf2b99d212f` matches immutable source `260cf4fe238cd807041d54445230ea16ab2ecef6`. Runner, ShareExtension and TimerWidget all verify strict signatures, version 2.1.3/build 34, nonexpired App Store Connect profiles, matching signed team/application identities and non-exempt-encryption false declarations. The actual exported Runner entitlements passed production APNs and hosted AASA association checks; required App Groups passed for Runner/share. No Apple tester or territory changes occurred; France exclusion is retained. Original physical-device failure/recovery, physical iPhone universal links and reminder/push/alarm delivery remain unverified. This release does not repair historical shopping data or clear/replay outboxes.

Apple status run [40143020502](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40143020502) verified build `8a1af618-f835-4de6-bcf9-833288e4fcfa` at 23:34:26Z: VALID processing, non-exempt encryption false, IN_BETA_TESTING, ready true for the existing Family testers group. No duplicate build/upload or distribution changes were needed.

## 2.1.2 — household access recovery and patched HTTPS SDK

Joe explicitly authorized SDK update and repair release for web, Android and signed iOS/TestFlight via the bug-fix chat. CTR owner granted exclusive canonical checkout, build/signing ownership and confirmed FanControl signing handback. Fresh inspection found clean client main `68150155ce7f59676315e354bb5ba88df2fd2704` and backend main `074eb9ccc9c463efd71f6bbd1ec95e26bebd955d`, matching live GitHub, only main, no active/queued/waiting/pending Actions or app builds. The shared SDK was below the required floor and had uncertain cross-project users, so an isolated official SDK installation in ignored `build/tools/flutter-3.47.8` preserves shared tooling/global PATH. Exact Flutter revision is `737ba8f885dc774b53b442759999a312c9461e4e`, reported Flutter 3.47.8/Dart 3.13.7. All platform workflows are pinned to 3.47.8 and package SDK minima enforce the patched baseline. Firebase dependencies/configuration remain unchanged.

Before builds, formatted the unvalidated access fix and ran affected-file analysis and all 62 focused local-data/snapshot/child-mode checks; all passed. Full-project analysis and the complete 509-test release suite passed under patched tooling. Source needed formatting only, with no behavioral corrections. Both repositories' branches/tags are synchronized before immutable `v2.1.2`, version `2.1.2+33`. Backend runtime is unchanged; no redundant deployment, schema change, membership/role change or device cache reset is needed. Encryption behavior is unchanged; retain the accurate declaration and France exclusion. Actual iPhone cause/recovery is unproven; source regressions validate safe recovery without deleting local drafts. Platform delivery, actual SDK provenance and native association checks follow after verification.
Web run [40135814724](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40135814724) succeeded with explicit publish. Its SDK clone log confirms exact approved revision `737ba8f885dc774b53b442759999a312c9461e4e`; analysis and all 509 Flutter tests passed, followed by compilation and hosted asset hash verification. Public metadata confirms 2.1.2/build 33 from immutable tag source `3b1b5d74f98c1283694091c5ae7ca811d97f9d9a`; backend health and unchanged receipt are OK. Built-in browser inspection preserved storage/session: the existing signed-in account opened its household/people and populated recipe categories successfully. No credentials, memberships, roles, records or account policy were changed. This establishes current web access, not the cause/recovery of the reported physical iPhone failure. Temporary verification tab was closed without clearing storage.

First Android build with `--no-pub` failed because ignored generated plugin registration still referenced dev-only integration_test, while patched Gradle excludes it from release. The official SDK's releaseMode plugin regeneration filters dev dependencies; rerunning the supported build with regeneration enabled corrected metadata without source edits, SDK-floor bypass or data reset. Retry passed in 98.6 seconds (initial failed build 136.1 seconds). Signature/metadata verify non-debuggable 2.1.2/build 33. Source and delivered `G:\My Drive\recipe app\CoffeyTableRecipes-2.1.2-build33.apk` match SHA-256 `af24da9f380cbb395ad394f94b8c58af237a9261da9a669fe7d385b7f4dc410b` (69,596,420 bytes), built explicitly through the isolated patched SDK. Actual certificate `F8:DE:93:3F:14:B9:BB:4B:31:91:A9:4A:ED:C8:63:79:72:C5:AB:22:45:65:F6:AB:D7:80:8F:80:38:D1:20:97` matches hosted assetlinks via the explicit fingerprint check. Installed over the existing emulator app with data preserved; installed version 2.1.2/33, verified domain, and cold/warm unforced recipe 14 links displayed Chinese Orange Chicken. Removed only obsolete 2.1.1/build 32 APK after verified replacement. Stopped only the emulator started here. No physical Android device was connected; physical iPhone recovery, links and reminder/push/alarm delivery remain unverified. Do not uninstall or clear caches/outboxes as a repair step. The ignored android/local.properties now points to the isolated SDK; the shared SDK/global PATH remain untouched.

Signed iOS run [40135816093](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40135816093) completed successfully in about 19 minutes 22 seconds. Its pinned Flutter 3.47.8 workflow passed analysis, the complete Flutter suite and iOS tooling checks. Preparation began 21:52:19Z, Apple archive 21:56:37Z, export 22:01:32Z, exported-package verification 22:04:21Z and successful App Store Connect upload 22:07:35Z. Exported IPA SHA-256 is `f7cfa61b0379386d30be423bba9ea259f669809bbfc938928aa29b18e6feee07`, source `3b1b5d74f98c1283694091c5ae7ca811d97f9d9a`. Runner, ShareExtension and TimerWidget all verify version 2.1.2/build 33, strict signatures, nonexpired App Store Connect profiles, matching signed team/application identities and accurate non-exempt-encryption false declaration. The verifier checked the actual exported app's production APNs and Associated Domains against hosted AASA before upload; app/share App Groups passed. No Apple territory/tester changes were made; France exclusion remains required. Physical iPhone recovery, universal-link resolution and reminder/push/alarm delivery remain unperformed. A successful signed build does not establish the original device failure's cause or recovery.

Apple status run [40137072817](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40137072817) verified build `0e42aa0a-8368-4d67-9f19-275d3d9ddc39` at 22:10:21Z: processing VALID, usesNonExemptEncryption false, internal state IN_BETA_TESTING, ready true for the existing Family testers group. No duplicate build/upload or tester changes were needed.

## 2.1.1 — compact planner and consistent drag holds

User-requested three-platform patch release `2.1.1+32`, immutable tag `v2.1.1`. CTR owner granted exclusive canonical checkout access and stays quiescent until clean handback. Fresh inspection verified clean main client `8da6fb86c5f46dbdb7b0543f7e55fe4114afda0a` and unchanged backend `074eb9ccc9c463efd71f6bbd1ec95e26bebd955d`, matching live GitHub heads, only main locally/remotely, no active/queued/waiting/pending Actions or competing app builds. All branches and tags are synchronized before tagging. Archives and private config/signing material are retained. Focused source validation/local test-build evidence is in docs/meal-planning.md; release workflows perform their required full-suite/platform checks, without an additional local full-suite run. Documentation/version preparation receives diff review.

Changes since 2.1.0 are compact three-column phone rows, portrait-tablet recipe browsing, caption wrapping and a shared 200 ms drag hold with swipe scrolling preserved. No native code, dependencies, encryption or backend runtime changes are included. Backend main normally deploys on push; synchronized unchanged source needs no redundant deployment or migration. Retain the accurate encryption declaration and France distribution exclusion. Platform build/publication and actual native-association results follow after verification.
Web run [40048908405](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40048908405) succeeded with explicit publish, clean analysis and all 498 Flutter tests passed. Compilation, patched deployment-client checks and public asset hashes passed. Public metadata confirms 2.1.1/build 32 from tag source `b9b45c6b7ea64c29fb07a034f03bbbb49ae01089`; hosted health is OK. Backend receipt still matches unchanged `074eb9ccc9c463efd71f6bbd1ec95e26bebd955d` and its existing package hash.

Android release compilation passed in 107.3 seconds without redundant dependency resolution. Signature/metadata verification confirms non-debuggable 2.1.1/build 32. Source and delivered `G:\My Drive\recipe app\CoffeyTableRecipes-2.1.1-build32.apk` match SHA-256 `01f03ee988d4240cebaeec7388a6b453be438ccfaf73e9af590843377e7a0aed` (69,556,848 bytes). Actual certificate `F8:DE:93:3F:14:B9:BB:4B:31:91:A9:4A:ED:C8:63:79:72:C5:AB:22:45:65:F6:AB:D7:80:8F:80:38:D1:20:97` matches hosted assetlinks via the explicit fingerprint checker. Installed with data preserved on existing Pixel 8/API 36 emulator; domain is verified and unforced recipe 14 HTTPS intents resolved to MainActivity cold/warm, displaying Chinese Orange Chicken. Installed metadata confirms 2.1.1/32. Removed only obsolete 2.1.0/build 31 APK after replacement verification; current APK remains. Stopped the test emulator started here. Physical iPhone links and native child-mode/reminder/push/alarm tests remain unperformed.
Signed iOS run [40048910447](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40048910447) succeeded in 18m04s from the immutable release tag. Analysis, all 498 Flutter tests, iOS configuration/distribution checks, native compilation, archive and App Store export/upload passed. Archive completed at 01:26:32 UTC on October 24 (October 23 in New York), distribution export at 01:29:40 UTC, and successful upload at 01:32:58 UTC. Actual signed-package verification confirmed production APNs, hosted AASA against signed identity/entitlements, app groups, exempt-encryption metadata and correct 2.1.1/build 32 App Store profiles for Runner and both extensions. Verified export SHA-256 is `b1456e21ec2a55b9f03ac9aa4df1dde27c1268dbc89493daf69cf94ce4071aa8`, source `b9b45c6b7ea64c29fb07a034f03bbbb49ae01089`. No desktop unsigned IPA or public signed-package artifact was produced. No testers or territories were added; France remains excluded. Final Apple processing and internal availability follow after verification.
Apple readiness run [40050357500](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40050357500) succeeded at 01:35:20 UTC on October 24 (October 23 in New York): build `e102ddd7-6da8-487a-8c12-0a07373ea312`, version 2.1.1/build 32, `VALID`, `IN_BETA_TESTING`, `usesNonExemptEncryption: false`, existing Family testers group `e07f3ba7-8a77-4f7a-8160-3668ed441a37`, and `ready: true`. One signed build/upload and one read-only status check completed without reruns. Actual Runner, ShareExtension and TimerWidget archive codesign commands reused identity `BA5B3DCFC67E3C2CD132D8BE6296129DD70D07B4`. All three deliveries and native associations are verified, retaining the physical-device limits above. Release work is complete and canonical checkout ownership returns to CTR owner after clean synchronization and handback.
## 2.1.0 — child mode, planner refinements and shared shopping notes

User requested a release after reviewing changes since 2.0.0. CTR owner explicitly granted exclusive canonical checkout access and remains quiescent until clean handback. Read-only inspection verified clean main client `7027a83b868d7252d004b5ae389261f5dbf62c81` and backend `074eb9ccc9c463efd71f6bbd1ec95e26bebd955d`, matching live GitHub heads, only main locally/remotely, no active/queued/waiting/pending Actions or competing app builds. All branches/tags will be synchronized before the immutable `v2.1.0` tag for version `2.1.0+31`. Existing focused validation is recorded with the source changes; release workflows run their required full app/platform checks before publication, without an additional redundant local full-suite run. Documentation/version preparation is verified with diff review. Archives, credentials and private configuration are preserved.

Backend run 40040002921 succeeded at exact current main `074eb9c`, including shared shopping notes; prior child-status deployment 40036698869 and child-mode deployment 40021112944 are recorded in project docs. Main backend pushes normally deploy, so an already synchronized backend requires no redundant source change/push-triggered publication or migration. Live health is OK; the frontend still reported 2.0.0/build 30 before this release. PIN protection uses existing standard server password hashing; no non-exempt app encryption was introduced. Retain the accurate encryption declaration and France distribution exclusion. Platform build, delivery and actual native association results follow after verification.
Web run [40040963360](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40040963360) succeeded with explicit `publish: true`, clean analysis and all 488 Flutter tests passed on the release source. Deployment-client tests, compilation and hosted asset hashes passed. Public metadata confirms 2.1.0/build 31 from immutable tag source `eb023c0dc92a9cffc4c711fcbce21c3a1a8644fc`; backend health is OK. Actual deployment bundle is certifi 2026.10.19, SHA-256 `50f79f98dac192b20dbf73f35c56f0b0c557ab267ff5199d1117cc1180b70785`. Backend public receipt independently matches `074eb9ccc9c463efd71f6bbd1ec95e26bebd955d`, package SHA-256 `5851df3d7462f922a81eca30a6ffff19aafaa430130c412a23d211558714b388`.

Android release compilation passed in 183.6 seconds without redundant dependency resolution. Signature/metadata verify non-debuggable 2.1.0/build 31. Source and delivered `G:\My Drive\recipe app\CoffeyTableRecipes-2.1.0-build 31.apk` match SHA-256 `85debe0e0c2db1fe029636df1dbd06b32b13abb12150fdf258162fb5e187ecfd` (69,556,852 bytes). Actual certificate `F8:DE:93:3F:14:B9:BB:4B:31:91:A9:4A:ED:C8:63:79:72:C5:AB:22:45:65:F6:AB:D7:80:8F:80:38:D1:20:97` matches hosted assetlinks using the explicit fingerprint checker. Installed on the existing Pixel 8/API 36 emulator preserving data; domain is verified and unforced recipe 14 HTTPS intents resolve to MainActivity cold/warm, displaying Chinese Orange Chicken. Installed version confirms 2.1.0/31. Removed only obsolete 2.0.0/build 30 APK after replacement verification, leaving the current APK. Stopped the test emulator started here. Physical iPhone links and native child-mode/notification/push/alarm checks remain unperformed.
Signed iOS run [40040966008](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40040966008) succeeded in 22m14s from the immutable release tag. Analysis, all 488 Flutter tests, iOS configuration/distribution checks, native compilation, archive and App Store export/upload passed. Archive completed at 23:55:59 UTC on October 23 and distribution export at 23:59:01 UTC. Actual signed-package verification confirmed production APNs and hosted AASA against signed identity/entitlements, app groups, exempt-encryption metadata, and correct 2.1.0/build 31 App Store profiles for Runner and both extensions. Verified export SHA-256 is `3b18d0536ba08307b9a2b651550df5c5b63b876b45fb583aa1a1987808269f37`, source `eb023c0dc92a9cffc4c711fcbce21c3a1a8644fc`. Xcode reported successful upload at 00:02:29 UTC on October 24 (October 23 in New York). No desktop unsigned IPA or public signed-package artifact was produced. No testers or territories were added; France remains excluded. Apple processing and internal availability follow after verification.
Apple readiness run [40042671183](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40042671183) succeeded at 00:05:02 UTC on October 24 (October 23 in New York): build `f8d189d5-3e21-447d-89c4-3f43b926e1b2`, version 2.1.0/build 31, `VALID`, `IN_BETA_TESTING`, `usesNonExemptEncryption: false`, existing Family testers group `e07f3ba7-8a77-4f7a-8160-3668ed441a37`, and `ready: true`. One signed build/upload and one read-only processing check completed without reruns. Actual Runner, ShareExtension and TimerWidget archive codesign commands reused identity `BA5B3DCFC67E3C2CD132D8BE6296129DD70D07B4`. All platform deliveries and native associations are verified, retaining the physical-device validation limits above. Release work is complete and canonical checkout ownership returns to CTR owner after clean synchronization and handback.
## 2.0.0 — accepted meal planning and local-first household data

User-authorized three-platform release `2.0.0+30`, immutable tag `v2.0.0`, following the accepted non-squash meal-planning merges. Read-only handoff verified canonical client main `5005f94a96a014e16f2e7310cbd843e3ba75ccdd` and backend main `6b7470a0a00ed80f6b722329e76ce9b63450580e`, clean and matching live GitHub heads; only main exists locally/remotely. No competing builds/deployments were active. Existing archival worktrees and local configuration/signing material are preserved. All local branches and tags in both repositories were pushed/synchronized before release preparation; frontend workflows are manual-only. Backend main normally deploys on push, so no redundant source/documentation change was pushed there. Hosted runtime d434c92 contains the accepted backend runtime tree; later differences are documentation/ownership, deployment verification, and LAN-origin propagation tooling. Existing protected migrations016/018, 57 preserved recipes and restored privileges are recorded in backend docs/meal-planning.md and successful verification run40012562865. No additional schema migration is required for this release. Hosted health and protected planner route were independently checked again.

October 23 release validation: clean analysis and all 470 Flutter tests passed; 13 iOS configuration/distribution checks, four Apple status/signing guard checks and four offline deployment-client tests passed. Backend planner (23 checks plus restaurant isolation/conflict/name retention), snapshot (28 fixed queries), save-receipt, shopping and sharing fixtures passed, along with all 127 mocked Python tooling tests. Native save reminders and Android tooling changed since 1.8.5; no encryption-related source/dependency changes were introduced, retaining the accurate non-exempt-encryption false declaration and France distribution exclusion. The accepted required-date behavior is preserved. Platform publication and native link results follow after verification.
Web run [40014027483](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40014027483) succeeded with explicit `publish: true`, including patched deployment-client validation, analysis/tests, compilation and hosted asset hash checks. Public metadata confirms 2.0.0/build 30 from immutable tag commit `41240e7f2edd22e34eed69c427bab235de88c6b0`. Backend health is OK. No backend runtime republish or schema change was needed.

Android release compilation passed in 241.9 seconds. APK signature and metadata verification confirm non-debuggable 2.0.0/build 30. Source and delivered `G:\My Drive\recipe app\CoffeyTableRecipes-2.0.0-build30.apk` match SHA-256 `c74cc88d54b34ad3f0ce752cc931593e629416c01cca1ad457df6bc720e9eb39` (69,245,232 bytes). Actual certificate `F8:DE:93:3F:14:B9:BB:4B:31:91:A9:4A:ED:C8:63:79:72:C5:AB:22:45:65:F6:AB:D7:80:8F:80:38:D1:20:97` matches hosted assetlinks via the explicit fingerprint checker. Installed with data preserved on the existing Pixel 8/API 36 emulator; domain is verified and unforced recipe 14 HTTPS intents resolved to MainActivity cold and warm, displaying Chinese Orange Chicken. Installed metadata confirms 2.0.0/30. Only the current APK is present in the destination; no obsolete APKs were present to remove. Stopped the emulator started for this check. Physical iPhone links and native reminder/push/alarm delivery remain untested.
Signed iOS run [40014031473](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40014031473) succeeded in 20m48s from the immutable release tag. Analysis, all app/iOS checks, native compilation, archive and App Store export/upload passed. Archive completed at 20:01:05 UTC and distribution export at 20:03:43 UTC on October 23. Actual signed-package verification confirmed production APNs, hosted AASA against signed identity/entitlements, app groups, exempt-encryption metadata, and correct 2.0.0/build 30 App Store profiles for Runner and both extensions. Verified export SHA-256 is `8e2c3534ffb8892bd2a1bdafa9a9b36057888edd346f6fde8862411ed3f018be`, source `41240e7f2edd22e34eed69c427bab235de88c6b0`. Xcode reported successful upload at 20:07:03 UTC. No desktop unsigned IPA or public signed-package artifact was produced. No testers or territories were added; France remains excluded. Final Apple processing and internal availability follow after verification.
Apple readiness run [40016366661](https://github.com/agawlbb/coffey-table-recipes/actions/runs/40016366661) confirmed at 20:09:51 UTC on October 23: build `6c918cfc-d5d2-4c94-9ba1-f41fe3af5e25`, version 2.0.0/build 30, `VALID`, `IN_BETA_TESTING`, `usesNonExemptEncryption: false`, existing Family testers group `e07f3ba7-8a77-4f7a-8160-3668ed441a37`, and `ready: true`. One signed build/upload was performed; the status poll began before upload and completed successfully without a rerun. Actual archive codesign commands for Runner, ShareExtension and TimerWidget all reused identity `BA5B3DCFC67E3C2CD132D8BE6296129DD70D07B4`. All three deliveries and native associations are verified, with physical iPhone links and notification/push/alarm tests remaining unperformed. The subsequently withdrawn menu-planning request made no source changes and is excluded from this immutable release. Deployment release work is complete; canonical checkout coordination returns to the designated CTR owner after final synchronization.
## 1.8.5 — rate-limit recovery and patched deployment client

Requested three-platform release `1.8.5+29`, tag `v1.8.5`, from reconciled main. Both repositories have only main locally and on GitHub; all local branches/tags were pushed and synchronized before release preparation. Backend remains `6934f4592a6ab3b9b5778ee60b4e568f6e0ab40d` with no runtime changes or migrations. Immutable 1.8.4/build 28 remains validation-only and excludes the rate-limit fix; 1.8.5 delivers both that fix and the patched deployment client after last delivered 1.8.3. Native code, package dependencies, signing identity and encryption behavior are unchanged. Retain the exempt-encryption declaration and France distribution exclusion.

Local verification on October 22: analysis passed, all 358 Flutter tests passed, all 13 iOS configuration/distribution tests and four Apple status/signing guard tests passed. An ignored isolated deployment environment with pinned Requests 2.32.5 and certifi 2026.10.19 passed all four offline deployment-client tests and dependency consistency checks. Mock upload output in those tests did not contact hosting. Website publishing will explicitly select `publish: true` on the new release tag. Platform delivery and native link results follow after verification.
Web run [39720892173](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39720892173) succeeded with explicit `publish: true`; both validate-client and deploy jobs ran. The validated bundle is certifi 2026.10.19, SHA-256 `50f79f98dac192b20dbf73f35c56f0b0c557ab267ff5199d1117cc1180b70785`. Authenticated publishing used the isolated client and verified public asset hashes. Public version metadata confirms 1.8.5/build 29 from tag commit `848c71553fb9fbd3eb95e568d967deaaf626dcde`; hosted `/api/v1/health` returns OK. Unlike the earlier 1.8.4 validation, this run did publish production assets.

Android release compilation passed in 168.9 seconds. Metadata/signature verification confirms 1.8.5/build 29. Source and delivered `G:\My Drive\recipe app\CoffeyTableRecipes-1.8.5-build29.apk` match SHA-256 `3667c25e4ea87ae3cd3d90038f3daab813120730ea1846fbdd7b652c8a35ff95`. Actual certificate `F8:DE:93:3F:14:B9:BB:4B:31:91:A9:4A:ED:C8:63:79:72:C5:AB:22:45:65:F6:AB:D7:80:8F:80:38:D1:20:97` matches hosted assetlinks via the explicit fingerprint checker. Installed release on the existing Pixel 8/API 36 emulator with data preserved; domain is verified and unforced recipe 14 HTTPS intents resolved to MainActivity cold and warm. UI hierarchy confirmed Chinese Orange Chicken and installed metadata confirmed 1.8.5/29. Removed only obsolete numbered 1.8.3/build 27 APK after replacement checksum verification. Stopped the emulator started for this check. Physical iPhone link and cross-device push/alarm tests remain unperformed.
Signed iOS run [39720896510](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39720896510) succeeded in 22m26s from the immutable release tag. Analysis, tests, native compilation, archive, App Store export and upload passed. Archive completed at 04:26:03 UTC and distribution export at 04:29:32 UTC on October 22. Actual signed-package verification confirmed production APNs and hosted AASA against signed app identity/entitlements, correct app groups, exempt-encryption metadata, and 1.8.5/build 29 App Store profiles for Runner and both extensions. Verified export SHA-256 is `ccc207b290dab45738fd4969bbca7e09996b86add5b260d015837a9871d01c58`, source `848c71553fb9fbd3eb95e568d967deaaf626dcde`. Xcode reported successful upload at 04:33:02 UTC. No desktop unsigned IPA or public signed-package artifact was produced. No testers or territories were added; France remains excluded. Apple processing/internal access follow after verification.
Apple readiness was verified by read-only run [39723224490](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39723224490) at 04:35:35 UTC on October 22: build `bfea3c0e-4090-4db3-afec-31f4d526d59c`, version 1.8.5/build 29, `VALID`, `IN_BETA_TESTING`, `usesNonExemptEncryption: false`, existing Family testers group `e07f3ba7-8a77-4f7a-8160-3668ed441a37`, and `ready: true`. Earlier read-only run `39722381343` began before upload and exhausted its polling window before Apple exposed the build; only the status check was repeated, with no duplicate build/upload. Actual archive codesign commands for Runner, ShareExtension and TimerWidget reused identity `BA5B3DCFC67E3C2CD132D8BE6296129DD70D07B4`. All three platform deliveries and native domain associations are verified, with the physical-device test limitations noted above. The built-in browser independently confirmed the successful iOS job; its temporary inspection tab was closed afterward.
## 1.8.3 — shopping editing and communication recovery

Explicitly requested version `1.8.3+27`, tag `v1.8.3`, releases main. Both repositories were clean and all local branches/tags were pushed and synchronized before release preparation. Backend main is unchanged at `6934f4592a6ab3b9b5778ee60b4e568f6e0ab40d`; no backend runtime deployment or migration is included. The changelog records four app changes since 1.8.2. Native code, dependencies, encryption behavior and signing identity are unchanged; retain exempt-encryption metadata and the France distribution exclusion.

Pre-release verification: analysis passed, all 353 Flutter tests passed, all 13 iOS configuration/distribution checks passed, and four Apple JWT/status/certificate-guard tests passed. Platform deliveries and installed native-link validation follow as verified.
Web run [39185574430](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39185574430) succeeded, including analysis/tests and hosted asset hash verification. Public metadata confirms 1.8.3/build 27 from immutable tag commit `94b102427650021ce0bc899ad8fd79deef877c6d`. Hosted `/api/v1/health` returns OK.

Android release build succeeded in 149.2 seconds. Package metadata and signature verification confirm version 1.8.3/build 27 with the existing certificate. Source and delivered `G:\My Drive\recipe app\CoffeyTableRecipes-1.8.3-build27.apk` match SHA-256 `d54a72c93a110b5c1e8e0e95cba6ca17372c6c4f1d662cb8deb75d81f40cade5`. Actual certificate `F8:DE:93:3F:14:B9:BB:4B:31:91:A9:4A:ED:C8:63:79:72:C5:AB:22:45:65:F6:AB:D7:80:8F:80:38:D1:20:97` matches the hosted assetlinks, verified with the explicit fingerprint checker. Installed on the existing Pixel 8/API 36 emulator with data preserved; installed version is 1.8.3/27, domain is verified, and unforced recipe 14 HTTPS intents resolved to MainActivity cold and warm. UI hierarchy confirmed Chinese Orange Chicken. The emulator started for this check was stopped. Final destination listing contains only the current APK; the obsolete numbered build 26 package was already absent at cleanup. Physical iPhone link and cross-device push/alarm testing remain unperformed.
Signed iOS run [39185576798](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39185576798) succeeded in 20m49s from the immutable release tag. Tests, native compilation, archive and App Store export passed. Archive completed at 01:44:39 UTC on October 19 (October 18 in New York); export succeeded at 01:47:19 UTC. Actual signed-package verification confirmed production APNs and hosted AASA against the signed app identity/entitlements, app groups, exempt-encryption metadata and correct 1.8.3/build 27 App Store profiles for the app and both extensions. Export SHA-256 is `8126a19c35fcb75104ed8f276dffeeee422a070ad30113a26915acbe3a5a48ab`, source `94b102427650021ce0bc899ad8fd79deef877c6d`. Xcode reported successful upload at 01:50:11 UTC. No public signed-package artifact or desktop unsigned IPA was produced. No testers or territories were added; the France exclusion is retained. Final Apple processing and internal availability follow after verification.
Apple readiness was verified by read-only run [39187369892](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39187369892) at 01:53:19 UTC on October 19 (October 18 in New York): build `449b5247-9f4a-4c1b-b749-cb25091ecfeb`, version 1.8.3/build 27, `VALID`, `IN_BETA_TESTING`, `usesNonExemptEncryption: false`, and existing Family testers group `e07f3ba7-8a77-4f7a-8160-3668ed441a37`; `ready: true`. Earlier status run `39186672428` began during compilation and exhausted its polling window before Apple exposed the uploaded build; only the read-only status check was repeated, without rebuilding or uploading a duplicate. Actual archive codesign commands for Runner, ShareExtension and TimerWidget all reused identity `BA5B3DCFC67E3C2CD132D8BE6296129DD70D07B4`. All three platform deliveries and native association checks are verified, retaining the device-test limitations noted above.
## 1.8.2 — recipe shopping selection and refinements

Explicitly requested version `1.8.2+26`, tag `v1.8.2`, releases main. Both repositories' local branches and tags were pushed and synchronized before release preparation. Backend main remains `6934f4592a6ab3b9b5778ee60b4e568f6e0ab40d` with no runtime changes or migrations. Changelog entries reflect changes since 1.8.1. Native source, dependencies and encryption behavior are unchanged, retaining the exempt-encryption declaration and France exclusion.

Pre-release validation: analysis passed; all 341 Flutter tests, 13 iOS configuration/distribution tests, and four Apple status/signing guard tests passed. The Python tests used an ignored workspace temporary directory after the sandbox temporary directory denied access. Platform delivery and native association verification follow after completion.
Web deployment [39170956738](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39170956738) succeeded. Public metadata confirms 1.8.2/build 26 from immutable release commit `c1c0c3c07e84b6a12a995d9224d584caddd9e2d0`; the deploy verified hosted asset hashes. Backend `/api/v1/health` responds successfully. No backend runtime deployment or migration was needed.

Android release compilation succeeded in 163.0 seconds. Signature verification and package metadata confirm 1.8.2/build 26 with the existing signing identity. Delivered `G:\My Drive\recipe app\CoffeyTableRecipes-1.8.2-build26.apk` matches source SHA-256 `e66bcf990a62b5a1f44ca8cd51186d0f444698fe0e2745768f6300ca2236d12f`. Actual APK certificate `F8:DE:93:3F:14:B9:BB:4B:31:91:A9:4A:ED:C8:63:79:72:C5:AB:22:45:65:F6:AB:D7:80:8F:80:38:D1:20:97` matches the hosted association, verified with `tool/verify-app-links.py --fingerprint`. Only the obsolete numbered build 25 APK was removed after replacement verification. Installed build 26 on the existing Pixel 8/API 36 emulator with data preserved; Android reports the domain verified. Unforced recipe 14 HTTPS intents resolved to MainActivity cold and warm, and the UI hierarchy displayed Chinese Orange Chicken. Stopped only the emulator started for this release. Physical iPhone link and cross-device push/alarm tests remain unperformed.
Signed iOS run [39170958560](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39170958560) succeeded from the original release tag. Tests, native archive and App Store export passed. Actual archive signing for Runner, ShareExtension and TimerWidget used the reusable `BA5B3DCFC67E3C2CD132D8BE6296129DD70D07B4` identity. Archive completed at 22:20:41 UTC and distribution export at 22:23:52 UTC on October 18. The actual signed IPA verifier confirmed production APNs and hosted AASA against the signed app identity/entitlements, correct App Store profiles and 1.8.2/build 26 for all targets, app groups and exempt-encryption metadata. Verified distribution export SHA-256 is `3513feeb42443ac2ab8cdf22078f014c6b96dec46a225147a52c580968b96822`, source `c1c0c3c07e84b6a12a995d9224d584caddd9e2d0`. Xcode reported successful upload at 22:27:13 UTC. No public signed-package artifact or desktop unsigned IPA was produced. Apple processing and internal availability follow after verification; no testers or territories were added, retaining the France exclusion.
Read-only delivery run [39172336852](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39172336852) confirmed Apple readiness at 22:29:34 UTC on October 18: build `c3087743-f206-4cbf-be82-670c20519b9c`, marketing version 1.8.2/build 26, `VALID`, `IN_BETA_TESTING`, `usesNonExemptEncryption: false`, existing Family testers group `e07f3ba7-8a77-4f7a-8160-3668ed441a37`, and `ready: true`. The signed iOS job completed successfully in 18m12s. All three platform deliveries and native domain association checks are verified; physical iPhone link and cross-device notification/alarm tests remain unperformed as noted above.
## 1.8.1 — shopping list checking and presentation

Version `1.8.1+25`, tagged `v1.8.1`, is the explicitly requested patch release. Both repositories contain only main locally and on GitHub; project branches and tags were pushed before release preparation. Changes since 1.8.0 add tap-to-check shopping rows, a separate completed-items group that preserves departments, larger bold headings, assigned-item indentation and regression coverage. Native code, dependencies, encryption behavior and signing identities are unchanged; production APNs, actual signed universal-link identity and distribution profiles remain gated before upload. France exclusion is retained. Platform and validation results follow as verified.

Local validation on 2026-10-18: analysis passed, all 327 Flutter tests passed, all 13 iOS configuration/distribution checks passed, both Apple JWT/status tests passed and diff whitespace checks passed. The requested release tag was verified unused. Backend source remains synchronized at `6934f4592a6ab3b9b5778ee60b4e568f6e0ab40d`; no backend runtime changes or migrations are included in this patch.

Web deployment [39159414813](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39159414813) succeeded in 3m31s, including analysis/tests, compilation and hosted asset verification. Public metadata confirms 1.8.1/build 25 from immutable release commit `b37537d211b39f81f0217f055390abd2373b630f`; backend health is OK.

Android release compilation succeeded in 138.6 seconds. Package metadata confirms 1.8.1/build 25. Delivered `G:\My Drive\recipe app\CoffeyTableRecipes-1.8.1-build25.apk` matches source SHA-256 `7e6e225b0f61535de7551c184c2594c1b3113825b54c2e2cfad319fa6ba98a6c`. Signature verification passed and actual certificate `F8:DE:93:3F:14:B9:BB:4B:31:91:A9:4A:ED:C8:63:79:72:C5:AB:22:45:65:F6:AB:D7:80:8F:80:38:D1:20:97` matches the hosted association. Removed the obsolete numbered build 24 APK only after replacement checksum verification.

Installed the verified release on the existing headless Pixel 8/API 36 emulator with data preserved. Android reports the domain verified. Unforced HTTPS VIEW intents opened MainActivity cold and delivered to the running activity warm; the UI hierarchy confirmed Chinese Orange Chicken (recipe 14). Installed metadata confirms 1.8.1/build 25. The emulator started for this check was stopped afterward. Physical-device push/alarm and iPhone link checks were not performed.

Initial iOS run `39159417126` passed analysis, Flutter tests and all 13 iOS checks but failed automatic archive provisioning because Apple reached its development-certificate limit; no iOS upload occurred. Read-only certificate audit `39160467546` identified temporary API development certificate `UH5NHSV67V`, SHA-1 `02CA6CF204A5A828CE04B345C76B53265EDB59DA`, matching the exact codesign identity in the successful 1.8.0 CI log. Its private key was removed with that runner's temporary keychain. Prepared guarded replacement tooling and reusable identity import; certificate revocation and encrypted signing-secret storage await explicit owner approval. Personal and distribution certificates have not been modified. The release tag remains unchanged and web/Android remain delivered.

The owner subsequently approved that exact certificate replacement, encrypted GitHub secret storage and iOS retry. Operation [39160933165](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39160933165) revoked only `UH5NHSV67V` and issued reusable development certificate `MUX6GX7BLL`, SHA-1 `BA5B3DCFC67E3C2CD132D8BE6296129DD70D07B4`. Public-key binding to the locally generated CSR was verified before packaging. Only the public CSR/certificate reached the public workflow/artifact; private key and password were transferred directly to encrypted repository secrets `IOS_DEVELOPMENT_CERT_P12` and `IOS_DEVELOPMENT_CERT_PASSWORD`, without command-line values or log output. The P12 includes Apple's matching G3 intermediate. Recovery run `39161086200` passed Ubuntu secret preflight and Mac keychain import using the original `v1.8.1` checkout; temporary local secret copies were then removed. Personal and distribution certificates were retained. Signing recovery checks passed two focused guard/CSR tests and YAML/13 shell-block syntax validation. Final upload and processing results follow after verification.

Recovery run [39161086200](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39161086200) succeeded in 17m33s. Its keychain contains one valid identity, and actual codesign commands for Runner, ShareExtension and TimerWidget all use the imported `BA5B3D...D70D07B4` identity. Analysis, Flutter tests, all 13 iOS checks, native compilation and provisioning passed. Archive succeeded at 20:08:35 UTC on October 18; distribution export and actual IPA verification passed at 20:11:42 UTC. The signed package report confirms original release source `b37537d211b39f81f0217f055390abd2373b630f`, version 1.8.1/build 25, production APNs, hosted AASA identity/route, App Store profiles, app groups and exempt-encryption metadata. The verified local distribution export SHA-256 is `2d9c00885c1a543143e66683d5fbd73d24b52a603724e915a72b2ebd47a07c98`. Xcode then uploaded from the same archive and reported `Upload succeeded` / `EXPORT SUCCEEDED` at 20:14:54 UTC. The immutable tag and previously delivered web/Android packages remain unchanged. No unsigned desktop IPA or public signed-package artifact was produced.

Apple processing and internal distribution were verified by read-only run [39163334736](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39163334736) at 20:26:56 UTC on October 18. Build `75240522-3001-475a-bfbb-21c528d99b16` is `VALID`, `IN_BETA_TESTING`, `usesNonExemptEncryption: false`, and available to existing internal group Family testers (`e07f3ba7-8a77-4f7a-8160-3668ed441a37`); the delivery checker returned `ready: true`. The first processing check timed out before the build appeared, so only the read-only check was repeated, without a duplicate upload. The built-in App Store Connect page independently displayed version 1.8.1/build 25 and Family testers. No testers or territories were added; the existing France exclusion is retained. Physical iPhone link opening and cross-device push/alarm delivery remain untested. Release delivery and native association validation are complete with those device-test limitations.
## 1.8.0 — household shopping lists and mobile timer mirroring

Version `1.8.0+24`, tagged `v1.8.0`, releases main in both repositories. Local and GitHub branch inspection found only main when this release began. All local branches and tags were synchronized before preparation. Build 23 was the earlier Android timer-sync test package, so this release uses build 24. Features include household shopping lists and department memory, scoped list caching and visible refresh, external synchronization requests, mobile timer mirroring and shared navigation/presentation refinements.

Firebase Messaging and shared preferences are new dependencies. Review found standard platform/Firebase transport and storage, with no added non-exempt encryption; the existing declaration and France exclusion policy are retained. The iOS release exports a distribution IPA, verifies actual signatures/profiles, production APNs, application identity and hosted universal-link association before the existing Xcode upload. Physical-device push delivery, background timing and audibility require device acceptance and are not established by compilation or FCM acceptance. Platform results follow as verified.

Local validation on 2026-10-18: Flutter analysis passed and all 326 unit/widget tests passed. The first full run found a stale editor regression expecting duplicate recipe titles after the intentional app-bar-only change. Updated it to require one title in the app bar; the complete suite then passed. All 13 iOS configuration/distribution checks, two Apple JWT/status checks, signing-shell syntax and Python syntax checks passed. Backend main `6934f4592a6ab3b9b5778ee60b4e568f6e0ab40d` is already pushed; supporting timer/shopping migrations and hosted deployments were performed and verified during feature work, so no one-time migration is rerun for this release.

Web deployment [39152414619](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39152414619) succeeded in 3m25s, including analysis/tests, compilation and hosted asset verification. Public metadata confirms 1.8.0/build 24 from immutable release commit `be111854107292beddc6f8863f79d9b1dcf351f1`. Backend deployment `39148973036` succeeded from runtime source `8ec35404908a745cc549735580e8c3164d9c124b`; live health is OK and unauthenticated account access returns 401.

Android release compilation succeeded in 218.7 seconds. Package metadata and the installed emulator confirm 1.8.0/build 24. Delivered `G:\My Drive\recipe app\CoffeyTableRecipes-1.8.0-build24.apk` matches source SHA-256 `75ac7ec0932c55596f3d1a4a51188a71434e8ded24d21bb05a283fcdadb74e11`. APK signature verification passed, and actual certificate `F8:DE:93:3F:14:B9:BB:4B:31:91:A9:4A:ED:C8:63:79:72:C5:AB:22:45:65:F6:AB:D7:80:8F:80:38:D1:20:97` matches the public association. No obsolete numbered release APK remained in the destination; the separate build 23 timer-sync test package was retained.

Started the existing Pixel 8/API 36 emulator headlessly, installed the verified release while preserving its data, and requested ordinary domain re-verification. Android reports `coffeybean.com: verified`. Unforced HTTPS VIEW intents launched MainActivity cold and delivered to the running instance warm; visual inspection confirmed Chinese Orange Chicken (public recipe 14) with its recipe content. The generic package-resolution query separately returned ResolverActivity, so acceptance evidence is the actual unforced cold/warm starts and displayed recipe, not that query. No link preference was forced. The emulator started for this check was stopped afterward. This verifies emulator link routing, not physical-device push delivery or alarm audibility.

Signed iOS run [39152416625](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39152416625) succeeded in 17m35s. Analysis, Flutter tests, all 13 iOS configuration/distribution checks, native Swift compilation, provisioning, archive, strict app/extension signatures and distribution IPA verification passed. Xcode reported `ARCHIVE SUCCEEDED` at 18:15:39 UTC on October 18, local distribution export succeeded at 18:18:16 UTC, and the verifier confirmed production APNs in Runner's actual signed entitlements and distribution profile plus the hosted AASA against its signed application identity and shared-recipe route. It also verified all three target versions/builds, app groups, exempt-encryption metadata and App Store Connect profiles. The locally verified distribution export SHA-256 is `d1ced06aa6fe6f5c37044fc66d02ae1e0a1c043b821e3e9da21e08af8cc3c9e7`; Xcode then performed its upload export from the same archive and reported `Upload succeeded` / `EXPORT SUCCEEDED` at 18:21:14 UTC. No iOS IPA was published as a workflow artifact or copied to the desktop. Physical iPhone universal-link and push/alarm acceptance checks were not performed.

Apple verification [39153850892](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39153850892) succeeded: version 1.8.0/build 24, Apple build ID `c443b679-78c9-4677-ad26-45afe8bf5616`, processing `VALID`, `usesNonExemptEncryption=false`, internal state `IN_BETA_TESTING`, and existing `Family testers` group attached. No testers or territories were added; France exclusion is retained. All three requested platforms are delivered, with physical-device timer delivery/audibility and iPhone link acceptance explicitly outstanding.

## 1.7.0 — household favorites, blank recipes and import methods

Version `1.7.0+22`, tagged `v1.7.0`, releases main only; the user explicitly requested leaving other branches intact. Both repositories' local branches and tags were pushed before release preparation. This release adds household favorites and combined filters, blank recipes and import into placeholders, alternative-method review and linked variations, ingredient reordering/deletion and presentation refinements. No encryption dependencies or entitlements changed from 1.6.1; the exempt-encryption declaration and France exclusion policy are retained. Android is delivered to `G:\My Drive\recipe app`, web is explicitly published from the tag, and signed iOS is uploaded to TestFlight. Platform and validation results are recorded below as verified.

Local release checks on 2026-10-17: analysis passed, all 290 Flutter tests passed, seven iOS configuration checks passed, three Android association regression checks passed and both Apple JWT/status tests passed. The first full run exposed a seven-pixel variation-menu overflow after adding favorite controls. Constraining the menu to the remaining action-row width fixed it; the existing navigation/layout regression and complete suite then passed. Backend deployment `39061791888` succeeded from main commit `037b053d8ccd26729c81f8c51fb9cba991467328`, including PHP/Python checks. No one-time migration was rerun.

Web deployment [39062224114](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39062224114) passed analysis/tests, compilation, deployment-tool tests and hosted asset verification in 3m27s. Public metadata confirms version 1.7.0/build 22 from release commit `a877c6390b7be43bc525016a6c878efc216224e8`. Backend health is OK; the public recipe 14 share page returns 200 and unauthenticated account access returns 401.

Android release compilation succeeded in 196 seconds. Package metadata confirms version 1.7.0/build 22 and the existing app identifier. Delivered `G:\My Drive\recipe app\CoffeyTableRecipes-1.7.0-build22.apk` matches source SHA-256 `0ce2099565577763a25d21f2be7cfb07103cecef2036930ed89bd3c284c869df`. Strict APK signature verification passed; certificate SHA-256 `F8:DE:93:3F:14:B9:BB:4B:31:91:A9:4A:ED:C8:63:79:72:C5:AB:22:45:65:F6:AB:D7:80:8F:80:38:D1:20:97` matches the hosted domain-root Android association. Obsolete build 21 was removed after replacement checksum verification. No connected Android device or emulator was available for OS link-opening tests.

Signed iOS run [39062226300](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39062226300) succeeded in 20m3s, including analysis, Flutter tests, seven configuration checks, native compilation, provisioning, archive and strict signatures for Runner, ShareExtension and TimerWidget. Xcode reported `ARCHIVE SUCCEEDED` at 19:38:38 UTC and `Upload succeeded` / `EXPORT SUCCEEDED` at 19:42:58 UTC on October 17. Archive signing entitlements show the expected `com.coffeytable.coffeyTableRecipes` application identifier under the configured signing team and `applinks:coffeybean.com`. The domain-root AASA was independently verified against that identity and `/CoffeyTableRecipes/share.php`, requiring HTTPS 200, JSON MIME and no redirect. No association repair was needed. Physical iPhone cold/warm link checks were not performed.

Apple verification [39063785892](https://github.com/agawlbb/coffey-table-recipes/actions/runs/39063785892) passed: version 1.7.0/build 22, Apple build ID `ce2b2f94-1992-4665-a2f9-5e1eb41f132d`, processing `VALID`, `usesNonExemptEncryption=false`, state `IN_BETA_TESTING`, and existing `Family testers` group attached. The earlier read-only checker `39063178613` exhausted its polling window before the uploaded build appeared; no second app build was needed. No testers or territories were added, and France exclusion is retained. No unsigned desktop IPA was delivered. Concurrent backend documentation-only commit `d636d0e` was also synchronized without changing deployed runtime source or the immutable app tag; unrelated detached worktree changes were preserved.

## 1.6.1 — timer widget App Store metadata correction

Version `1.6.1+21`, tagged `v1.6.1`, completes all three platforms after the initial 1.6.0 iOS upload was rejected for missing `CFBundleDisplayName` in TimerWidget. The widget now declares its display name; source configuration checks cover all three bundles, and archive/export tooling checks actual bundle metadata before upload. The signed IPA verifier checks it too. No Dart application behavior changed from 1.6.0. Web and Android are rebuilt at 1.6.1/build 21 for alignment. The immutable 1.6.0 tag remains unchanged. Native compilation, signing and provisioning of all three targets succeeded in the earlier run; only Apple's upload metadata validation rejected it.

Web deployment [38995426326](https://github.com/agawlbb/coffey-table-recipes/actions/runs/38995426326) succeeded. Public metadata confirms version 1.6.1/build 21 and immutable release commit `16fe8e9e72a570fb1815bb77b1914d5e2209775b`. Android release compilation succeeded; package metadata confirms 1.6.1/build 21. The delivered `G:\My Drive\recipe app\CoffeyTableRecipes-1.6.1-build21.apk` matches source SHA-256 `6f60a581b35ba9eef2bb51ad6a5b66fa163dd0a459edf38aa3e4f4272d7e315b`. The obsolete numbered build 20 package was removed only after verification, retaining unrelated packages.

The actual APK certificate matches the hosted Android association (`F8:DE:93:3F:14:B9:BB:4B:31:91:A9:4A:ED:C8:63:79:72:C5:AB:22:45:65:F6:AB:D7:80:8F:80:38:D1:20:97`). iOS association deployment [38995992032](https://github.com/agawlbb/coffey-table-recipes/actions/runs/38995992032) published the previously missing domain-root AASA, preserving other entries and verifying the configured signing-team/bundle identifier, HTTPS 200, application/json and no redirect. The association covers `/CoffeyTableRecipes/share.php`. Tooling was committed after tagging without changing the immutable release source. Physical iPhone cold/warm link checks were not performed; browser rendering was unavailable in this session.

Signed iOS run [38995428244](https://github.com/agawlbb/coffey-table-recipes/actions/runs/38995428244) succeeded in 15m50s, including analysis, all 248 Flutter tests, seven configuration checks, native compilation, automatic provisioning, archive and strict signatures for Runner, ShareExtension and TimerWidget. The archive's signing entitlements show `com.coffeytable.coffeyTableRecipes` under the same configured signing team as AASA, with `applinks:coffeybean.com`. Xcode reported `ARCHIVE SUCCEEDED` at 02:45:20 UTC on October 17 (October 16 locally), verified display names in all bundles, then `Upload succeeded` and `EXPORT SUCCEEDED` at 02:49:53 UTC. No additional unsigned IPA was delivered.

Apple API verification [38996172143](https://github.com/agawlbb/coffey-table-recipes/actions/runs/38996172143) succeeded: version 1.6.1/build 21, Apple build ID `6e5490ec-708d-4f03-8e3e-e782f6dd6eb9`, processing `VALID`, `usesNonExemptEncryption=false`, internal state `IN_BETA_TESTING`, and existing `Family testers` group attached. No testers or distribution territories were added; the France exclusion policy is retained. Both merged feature branches were verified absent locally and on GitHub. Release validation is complete apart from the explicitly unperformed physical-iPhone link acceptance checks.

## 1.6.0 — shared recipes and native cooking timers

Version `1.6.0+20`, tagged `v1.6.0`, merges app branch `feature/shared-recipes-native-timers` and corresponding backend branch `feature/shared-recipes-public-reads` into their respective main branches. Build 20 follows development packages through build 19. The release includes public canonical recipe reads and household attachment, guarded shared editing, family navigation, native mobile alarms, app-wide timer controls and tone previews, the iOS timer widget, responsive/keyboard fixes, menu refinements and menu version display. Web is explicitly deployed, Android goes to `G:\My Drive\recipe app`, and signed iOS is uploaded to TestFlight. Existing exempt-encryption declarations and France distribution exclusion remain. Physical-device alarm audibility, permissions, lifecycle/Live Activity behavior and OS link association require device acceptance; unit tests or compilation do not establish those guarantees. The backend migrations were already applied and verified before this merge; no replay of the one-time migration job is requested.

Local verification: analysis passed, all 248 Flutter tests and seven iOS configuration checks passed. Backend fixture checks passed: 18 shared recipe, 97 canonical variation relationship and six migration checksum assertions. App merge `a260496` and backend merge `e859ca7` preserve both histories. Both feature branches were confirmed merged, then deleted locally and on GitHub after main was pushed. The backend workflow's apparent modification was stat-only: its normalized content matched the committed blob and refreshing its index cleared the status without changing source. Backend validation record commit `beb52d5` was pushed independently. Platform delivery results follow below.

Android release compilation passed; package metadata confirms 1.6.0/build 20. The APK at `G:\My Drive\recipe app\CoffeyTableRecipes-1.6.0-build20.apk` matches SHA-256 `f0c24eed3706834dabd23be3342cbfa6796bf501479c47b8814feceb5d956949`. No obsolete numbered release APKs were present; separately named test/debug packages and unrelated files were retained. Web deployment [38994336167](https://github.com/agawlbb/coffey-table-recipes/actions/runs/38994336167) passed tests, compilation and hosted source/asset verification. Public metadata confirms release commit `449f504f3f2885ff055ca2a2c0a897ceb4d2c141`, version 1.6.0/build 20. Backend health, unauthenticated recipe 14 and share-page reads passed; unauthenticated `/me` returned 401. Browser rendering could not be checked because no browser was available in this session.

Backend main deployment initially failed in an outdated in-memory parent-category fixture before publishing. Fixture correction `b96a576` added canonical recipe memberships without changing production logic. All 17 PHP deployment fixture scripts passed locally afterward, and corrected deployment [38994460644](https://github.com/agawlbb/coffey-table-recipes-server/actions/runs/38994460644) succeeded. No one-time shared-recipe migration was rerun. A separate Ubuntu-only read-only Apple status workflow was added after tagging; local JWT/status tests passed and verification of prior release 1.5.0/build 16 succeeded in run `38994638819`. This tooling does not change the immutable app tag or create a package.

Signed iOS run `38994337950` passed analysis, all 248 Flutter tests, seven configuration checks, native compilation and strict signatures for Runner, ShareExtension and TimerWidget. Its archive succeeded, but Apple rejected export/upload because TimerWidget lacked the required display name. No TestFlight delivery is claimed for 1.6.0/build 20. The corrective release is 1.6.1/build 21.

## 1.5.0 — faster browsing and focused recipe review

Version `1.5.0+16`, tagged `v1.5.0`, adds cached type-ahead search, immediate cached category text, linked-photo prefetching, focused recipe editing with ingredient groups and quantity handling, imported-category preservation, clearer import failures, shared parent-category administration with AI covers, and recipe layout refinements. Supporting backend import/grouping/category changes are recorded separately. The user requested pushing all local changes and releasing all three platforms. Requested iOS builds no longer need separate approval. Web is explicitly published, Android goes to `G:\My Drive\recipe app`, and signed iOS is uploaded to TestFlight with the existing exempt-encryption declaration and France exclusion policy. Verification results follow as platforms complete.

Local validation on 2026-10-16: Flutter analysis passed, all 228 Flutter tests passed, all five iOS configuration checks passed, and diff whitespace checks passed. App dependencies are unchanged since 1.4.0; the existing exempt-encryption declaration is retained. All pre-release local commits were pushed in both repositories before version tagging.

Backend deployment [38920295003](https://github.com/agawlbb/coffey-table-recipes-server/actions/runs/38920295003) succeeded from `deed3b01d29541f611184bd9c4439728db090775`. Android release compilation passed; metadata confirms 1.5.0/build 16, and `G:\My Drive\recipe app\CoffeyTableRecipes-1.5.0-build16.apk` matches source SHA-256 `112b87aabbecb6a0fd69ff03aa0d8a79718435356b6cb29c23aa8f30b9dc2bac`. The obsolete numbered 1.4.0/build 15 APK was removed after replacement verification. Unrelated files were retained. Web deployment [38920656416](https://github.com/agawlbb/coffey-table-recipes/actions/runs/38920656416) passed analysis/tests, compilation and hosted asset verification. Public metadata confirms 1.5.0/build 16 from release source `63c95c09bbcf19d16b0c718c278588b65ce5f001`; backend health passed. The authenticated collection loaded after a session reload resolved an initial household connection error. Live type-ahead search for `muffin` returned Bran Flax Muffins and the ingredient-matching Caramelized Onion and Cornbread Stuffing without explicit search submission; clearing search restored categories. No recipe data was changed.

Signed iOS run [38920660514](https://github.com/agawlbb/coffey-table-recipes/actions/runs/38920660514) succeeded in 17m5s from the immutable release tag. Analysis, all 228 Flutter tests, five configuration checks, native compilation, archive and strict app/extension signature checks passed. Xcode reported `ARCHIVE SUCCEEDED` at 15:15:55 UTC and `Upload succeeded` / `EXPORT SUCCEEDED` at 15:19:34 UTC. Apple received 1.5.0/build 16 with delivery ID `5b29ef8f-b05d-4ec0-b28b-b629a8e8d15e`. Apple processing and internal access are checked separately below. The menu-version commit `5e2643c`, created during the builds, was also pushed at the user's request but is outside immutable `v1.5.0` and its packages.

The built-in browser confirmed Apple finished processing: build 16 has status `Ready to Submit`, no Missing Compliance warning, and the existing Family testers internal group with two testers. The embedded exempt-encryption declaration required no manual questionnaire. No new testers, France distribution, external beta review or public App Store submission were configured. No unsigned desktop IPA was produced; TestFlight is the iOS delivery destination. Device acceptance remains user-managed.

## 1.4.0 — reviewed recipe variations

Version `1.4.0+15`, tagged `v1.4.0`, adds reviewed recipe adaptations, family browsing and variation navigation, temporary change explanations, approved parent-photo reuse, clickable source links, recipe-title layout and cooking-temperature fixes. It includes the Android wrapper security update and the exempt-encryption declaration. Supporting backend variation work is recorded separately in the server repository. The user separately approved one signed `xcode-27` build and TestFlight upload for build 15. Web is explicitly deployed and Android delivered to `G:\My Drive\recipe app`; iOS is delivered through TestFlight, excluding France. Release validation follows below after each platform completes.

Local release validation on 2026-10-15: Flutter analysis passed, all 195 Flutter tests passed, and all five iOS configuration checks passed. The full suite initially exposed a source-link integration test inspecting offscreen inline children; it now scrolls the complete source paragraph into view before checking both link destinations. The focused 41 source-link checks and full suite passed afterward. Latest functional backend deployment run `38741522409` succeeded from `bcb7800`; subsequent backend HEAD `ee83c7d` records live validation without runtime changes.

Android release compilation succeeded; metadata confirms 1.4.0/build 15. The APK in `G:\My Drive\recipe app\CoffeyTableRecipes-1.4.0-build15.apk` matches the source SHA-256 `ab871ec84c17a3fab876bc05517d4b74fd7e97b9928e8863680bedbe72fa3cea`. The obsolete numbered 1.3.1/build 14 APK was removed afterward, retaining unrelated files. Web deployment [38749862363](https://github.com/agawlbb/coffey-table-recipes/actions/runs/38749862363) passed analysis/tests, compilation, metadata and hosted asset verification. Public version metadata confirms release source `b896cb53efe674c8dd253f0d7aedeb634cb50d81`, version 1.4.0/build 15. The authenticated recipe collection loaded after a session reload, and backend health passed. The Chicken list loaded after a connection retry; the released full-width title and Variations menu were visually verified on Smoked Jerk Chicken Thighs, with both family members and the current selection visible. No recipe was edited or saved.

Signed iOS run [38749867442](https://github.com/agawlbb/coffey-table-recipes/actions/runs/38749867442) succeeded from the same immutable tag, passing analysis, all 195 Flutter tests, five configuration checks, native compilation, archive and app/extension signature checks. Xcode reported `ARCHIVE SUCCEEDED` at 14:30:32 UTC, then `Upload succeeded` and `EXPORT SUCCEEDED` at 14:34:25 UTC. App Store Connect processed version 1.4.0/build 15 (delivery ID `68aa0f25-b65c-479c-ac11-ae3dec7f9c36`) and shows `Ready to Submit` without a missing-compliance warning. Build details confirm the existing Family testers internal group with two testers. The embedded exempt-encryption declaration required no manual questionnaire. No new testers, France distribution or public App Store/external beta submission were configured. No unsigned desktop IPA or additional macOS run was produced. Physical-device acceptance remains user-managed. Later concurrent image-prefetch edits are outside immutable `v1.4.0`.

## 1.3.1 — category selection and imported-photo defaults

Version `1.3.1+14`, tagged `v1.3.1`, separates parent/child category controls, sorts category selectors, and defaults imported photos to selected while preserving review. Build 14 follows the separately accepted TestFlight 1.3.0 build 13. Web and Android are rebuilt and the hosted app is explicitly published. The user revised the iOS delivery request to a signed build uploaded to TestFlight and separately approved one signed macOS build/upload on the public repository's standard `xcode-27` runner. No unsigned or simulator workflow is requested. App Store Connect processing and tester availability are verified separately after upload.

Verified on 2026-10-13: Flutter analysis passed and all 124 Flutter tests passed. Android release compilation succeeded; APK metadata confirms 1.3.1/build 14 and the destination copy SHA-256 matches `4a6e648c12f98d1bd0be71f2083ca863aad44627081b6b2bad6afa330d65b489` in `G:\My Drive\recipe app`. The obsolete numbered 1.3.0/build 12 APK was removed after verification; unrelated files were retained. Web deployment [38485427067](https://github.com/agawlbb/coffey-table-recipes/actions/runs/38485427067) passed tests, source metadata and asset verification. Public metadata confirms 1.3.1/build 14 from immutable release commit `62055747acf64dec8e513e1ff96d5c5223f3ea3d`. The built-in browser loaded the authenticated recipe collection after a reload resolved an initial household connection error; backend health passed.

Signed iOS run [38485430242](https://github.com/agawlbb/coffey-table-recipes/actions/runs/38485430242) succeeded in 13m23s, including analysis, all 124 Flutter tests, five iOS configuration checks, native archive and strict app/extension signature checks. Xcode reported `Upload succeeded` and `EXPORT SUCCEEDED` at 23:51:29 UTC. App Store Connect received version 1.3.1/build 14, delivery ID `bed37ac6-2987-47c3-b3b3-86322bda6b94`, and finished processing. The user completed the encryption declaration directly in Chrome. The built-in browser then confirmed the compliance warning cleared, build 14 has status `Ready to Submit`, and the existing Family testers internal group is assigned with two invites. No external beta review submission occurred. No App Store release was submitted, no extra macOS run was triggered, and no unsigned desktop IPA was produced for this signed-delivery request. Device acceptance remains pending.

## 1.3.0 — recipe recovery and simpler editing

Version `1.3.0+12`, tagged `v1.3.0`, adds recipe deletion, Undo and 30-day recovery, offline cache consistency, simplified import/editing with visible categories, and alphabetical browsing. Supporting backend migration 010 and scheduled expiry cleanup were already deployed and verified. Web and Android are built as part of the release; unsigned iOS is separately dispatched only after explicit approval, using the public repository's standard `xcode-27` runner. GitHub documents standard hosted runner usage as free for public repositories; this does not replace the project's per-run approval requirement or verify account billing independently.

Verified on 2026-10-12: analysis passed, all 124 Flutter tests passed, and five iOS configuration checks passed. Android release compilation succeeded; metadata confirms 1.3.0/build 12 and the APK copy hash matched in the configured recipe app folder. Obsolete numbered 1.2.0 APK was removed after verification. Ubuntu web deployment [38332015428](https://github.com/agawlbb/coffey-table-recipes/actions/runs/38332015428) passed source and asset verification; hosted metadata identifies release commit `69065e8`. The built-in browser loaded the collection and authenticated Recently Deleted list without deleting or restoring a recipe.

The user separately approved one iOS run. Public-repository run [38332017587](https://github.com/agawlbb/coffey-table-recipes/actions/runs/38332017587) succeeded on standard `xcode-27` in 8m49s, including native compilation and unsigned packaging; simulator jobs were skipped. GitHub's [runner documentation](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) lists this standard runner and free public-repository use. The run usage page reports runtime, without a priced charge field. The app and embedded share extension both confirm 1.3.0/build 12. The unsigned IPA is on the desktop and its copy hash matched. A final read-only check confirmed no obsolete numbered unsigned desktop IPAs; signed and unrelated files were retained. Signing, installation and physical-device acceptance remain user-managed.

## 1.2.0 — web and Android photo editing release

Version `1.2.0+11`, tagged `v1.2.0`, adds local recipe photo crop, rotation, flip and resize tools and includes the sanitized AGPL public-source publication. Build 11 follows the distributed iOS development build 10. Only web and Android are built at the user's request; no macOS workflow or iOS package is produced. The hosted app is explicitly deployed using the release tag, and the verified APK is saved in the configured recipe app destination. Previous iOS packages are retained.

Verified on 2026-10-12: Flutter analysis passed and all 110 tests passed, including photo transformation and editor coverage. Android release compilation succeeded; package metadata confirms 1.2.0/build 11 and the APK copy hash matches in the configured recipe app folder. Public-repository Ubuntu deployment [38313238174](https://github.com/agawlbb/coffey-table-recipes/actions/runs/38313238174) passed build/tests, source metadata and asset verification. Hosted version metadata identifies release commit `75836e0`, and the built-in browser loaded the authenticated recipe collection. Only the web deployment workflow ran for this release commit. No macOS or iOS workflow was dispatched. No obsolete numbered APKs were found during cleanup; unrelated files and iOS packages were retained.

## iOS-only development builds

The iOS workflow can build an explicitly selected branch without creating a release
tag. Leave `release_tag` empty and optionally set a positive `build_number` to
distinguish the development IPA from the last release. This builds unsigned iOS
only; the tag-triggered release path and hosted web remain separate. Upload names
use the source commit when no release tag is supplied, so branch names containing
slashes are safe. Push the build branch only with the user's authorization.

### 1.1.1 build 10 — free-account share importer

Built on 2026-10-12 from `cd75d29` on the authorized
`codex/ios-free-account-share-build` branch, with the iOS build-number override
set to 10 and no new release tag. The app includes the self-contained share-sheet
importer without App Groups and refreshes recipes when returning to iOS. This is
an iOS-only development build; the version in pubspec remains 1.1.1+9.

Workflow [38233730579](https://github.com/agawlbb/coffey_table_recipes/actions/runs/38233730579)
passed analysis, all 110 Flutter tests, five iOS configuration checks, eight
extension-flow tests, native Xcode compilation and unsigned IPA packaging. The
initial build failed embedded-extension validation because a custom top-level
Resources directory is reserved by iOS; the successful source uses ShareUI and
includes a regression check for that folder name.

Downloaded artifact 11739777041 matched GitHub's artifact checksum. Runner and
ShareExtension metadata both confirm 1.1.1/build 10. All four importer UI assets
match the committed source, Firebase client configuration is present, the compiled
extension contains the hosted API bridge, and neither target declares AppGroupId.
The package contains no embedded provisioning profile. The verified IPA was saved
as `C:\Users\developer\OneDrive\Desktop\CoffeyTableRecipes-1.1.1-build10-unsigned.ipa`;
its SHA256 and desktop-copy hash are
`0503deb23fd273387026c7c54ce3f8ab02a82d455ec115c0beffc86c673f9c1f`.
Signing and physical-device share-sheet execution remain to be verified. The
previous build 9 IPA was retained.

## 1.1.1 — iOS-only startup and document-opening patch

Version `1.1.1+9`, tagged `v1.1.1`, fixes share errors opening Add recipe on ordinary launches and adds a persistent app-sandbox file-opening inbox for PDFs, images and text. Only unsigned iOS is built and delivered to the desktop at the user's request; Android and hosted web stay on 1.1.0. Signed-device file delivery still requires validation; the App Group share extension remains dependent on its signing entitlements.

Verified on 2026-10-11: iOS workflow run `38192709614` passed analysis, all 106 Flutter tests, five iOS configuration checks, native Xcode compilation and unsigned IPA packaging. The app and embedded share extension both confirm 1.1.1/build 9, and the packaged app declares document-opening support. The unsigned IPA was copied to the desktop and its copy hash matched. Obsolete numbered unsigned desktop IPAs were eligible for removal only after replacement verification; signed and unrelated files were retained. No Android build or hosted deployment was performed. Signed-device normal-launch and file-opening tests remain pending.

## 1.1.0 — import photo review and mobile sharing refinements

Version `1.1.0+8`, tagged `v1.1.0`, adds suggested source food photos/crop review, typed import categories, visible persistent iOS share handoff, readable duration editing, and simplified recipe tiles. Web, Android and unsigned iOS use the same version and build number. For this release only, the user requested that only `CHANGELOG.md` be copied to the desktop: Android remains in `G:\My Drive\recipe app`, and the unsigned IPA remains in the ignored project build folder. Existing desktop packages are retained.

Verified on 2026-10-11: analysis passed, all 103 Flutter tests passed, and four iOS configuration tests passed. Android release compilation succeeded; its APK metadata confirms 1.1.0/build 8 and the destination copy hash matched. Web deployment run `38191055363` published and verified release commit `ad7dbde`; public metadata confirms 1.1.0/build 8, and the built-in browser loaded the recipe collection after a connection retry. iOS run `38191054507` successfully built the app and share extension; both IPA metadata versions confirm 1.1.0/build 8. The unsigned IPA is retained at `build/ios-release-1.1.0/CoffeyTableRecipes-1.1.0-build8-unsigned.ipa`. The desktop changelog copy hash matches the committed changelog. Only numbered obsolete APKs were eligible for cleanup in the Android destination; unrelated test files and desktop mobile packages were retained. Signing and physical-device checks remain user-managed.

## 1.0.0 — first usable release with recipe import

Version `1.0.0+7`, tagged `v1.0.0`, marks the user's first usable release. It adds AI-assisted recipe import from text, descriptions, websites, uploads and camera photos, clarification and editor review before saving, mobile incoming shares, optional AI imagery, and ingredient/category/editor refinements. Web, Android and unsigned iOS share the version and build number. Android retains its existing signing identity for upgrade compatibility. iOS signing, App Group provisioning for both Runner and ShareExtension, and physical device share-sheet checks remain user-managed.

Verified on 2026-10-11: analysis passed and all 96 Flutter tests passed. iOS configuration tests passed (three after adding the build-order regression). Supporting backend HEAD deployed successfully in run `38183194195`. Android release metadata confirms 1.0.0/build 7 and the APK copy hash matched in `G:\My Drive\recipe app`. Web run `38185606646` published and verified release commit `13145b1`; the built-in browser loaded the collection and Add recipe screen without submitting AI input or saving data. Initial iOS compilation found a dependency cycle; corrected workflow run `38185920984` rebuilt immutable `v1.0.0` app source with extension embedding moved before Flutter thinning. Its unsigned IPA contains ShareExtension, and both app and extension metadata confirm 1.0.0/build 7. The IPA is on the desktop; old numbered 0.5.0 packages were removed after verification. The separately named share-import test APK was retained after automatic approval review rejected its deletion. Device signing and physical share-sheet testing remain pending.

## 0.5.0 — recipe editing, sharing, and resumable downloads

Version `0.5.0+6`, tagged `v0.5.0`, adds the complete recipe editor with device photos and step actions, database-ID recipe link sharing, and resumable full recipe-text downloads with offline readiness checks. Supporting backend changes are already hosted. Web, Android and unsigned iOS use the same version and build number. The initial historical changelog was created from prior release records and Git history before tagging this release.

Verified on 2026-10-11: Flutter analysis passed and all 77 tests passed. Android release compilation succeeded; the APK was copied to `G:\My Drive\recipe app`, its copy hash matched, and its metadata confirms 0.5.0/build 6. Hosted deployment run `38144164128` passed version and asset verification; public metadata identifies release commit `932e943` and the built-in browser loaded the recipe collection. iOS run `38144162621` successfully built the unsigned IPA using Xcode 26.3; its metadata also confirms 0.5.0/build 6. The IPA was saved on the desktop, replacing the obsolete 0.4.0 unsigned IPA. No obsolete APKs were present in the Android destination. Signing and device installation remain user-managed.

## 0.4.0 — offline recipe library and browsing

Version `0.4.0+5`, tagged `v0.4.0`, adds an offline mobile recipe library and recent-photo caching, scoped recipes below distinct category cards, backend-delivered verification emails, and administration of Firebase-only accounts. The existing hosted verification backend is already deployed; this release rebuilds and distributes the app without database or backend changes. All three platforms share this version and build number; iOS is unsigned for user-managed signing.

The connectivity plugin requires the iOS 26 SDK. The iOS workflow selects Xcode 26.3 and supports manually rebuilding an existing release tag with updated workflow tooling, preserving the tag and application source.

Verified on 2026-10-11: analysis passed and all 60 Flutter tests passed. Android release compilation succeeded after regenerating plugin registration following tests. Web deployment run `38136744689` passed source metadata and asset verification; public metadata identifies `a6ded16`, version 0.4.0/build 5, and browser category browsing succeeded after a connection retry. Initial iOS compilation failed with the older SDK; corrected run `38137001260` checked out the unchanged `v0.4.0` source and successfully produced the unsigned IPA using Xcode 26.3. APK and IPA metadata both confirm version 0.4.0/build 5. Both packages were saved on the desktop, and the obsolete 0.1.0 APK found there was removed after replacement verification. Signing and on-device installation remain user-managed.

## 0.3.0 — email verification and administration

Version `0.3.0+4`, tagged `v0.3.0`, adds a dedicated email verification screen, explicit resend and refreshed verification claims before loading household invitations. Administration supports deleting accounts and unlinked table people. Android, web and unsigned iOS packages share this version and build number. The release tag publishes the hosted web app and builds iOS through GitHub Actions; signing and device installation remain user-managed.

Release verification on 2026-10-10: Flutter analysis passed and all 39 tests passed. Android release APK metadata confirms version 0.3.0/build 4. Hosted deployment run `38085019825` passed publication and asset verification; public version metadata identifies release commit `4ee5b75`, and the browser loaded recipe categories after a connection retry. iOS run `38085019826` built and packaged the unsigned IPA successfully. Both mobile packages were saved to the user's desktop; signing and on-device installation are pending.

## 0.2.0 — household invitations

Version `0.2.0+3`, tagged `v0.2.0`, adds household invitation dialogs, invitation responses after login, retry handling and duplicate submission protection. It targets the hosted coffeybean.com backend with the previously deployed invitation support.

Android release APK and unsigned iOS release IPA use the same version and build number. The iOS package is built by GitHub Actions for user-managed signing and installation. Validate with Flutter analysis and the complete test suite before distributing the builds. Generated packages and private Firebase configuration remain outside Git.

The initial demonstration is **0.1.0+1**, tagged `v0.1.0` in the app and backend repositories. It uses the hosted coffeybean.com API.

`pubspec.yaml` is the authoritative app version: `major.minor.patch+build`. Before 1.0, minor versions add demonstration features and patch versions fix bugs. Increment the integer build number for every distributed build. At the user's request, 1.0.0 marks the first usable release with recipe import. Never move an existing release tag.

All platforms in a release use the same version and build number. Android demonstrations use the existing debug signing identity. iOS Actions packages an unsigned release IPA for inspection; it is not directly installable. Current paid-account signing uses Apple-native archive/export with separate app and extension profiles and App Group membership (see mobile-share-import.md). Firebase iOS registration and device testing are required before calling iOS ready.

Validate with `flutter analyze` and `flutter test`, build web and APK with the ignored `config/firebase.local.json`, then commit and create an annotated version tag. Push the commit and tag. The tag triggers the iOS workflow; its private artifact expires after 30 days, so keep a local copy.

The web entry is `/CoffeyTableRecipes/`, with assets in `/CoffeyTableRecipes/app/`. `app/version.json` records the version, build and source commit for deployment verification. Credentials, generated artifacts, signing identities and local Firebase configuration remain outside Git.

## 0.1.0 — initial demonstration

Household authentication, recipe categories and browsing, recipe details, cooking mode and navigation breadcrumbs. Hosted backend remains selected; no database or API changes are part of this release.

### iOS build 2

The iOS follow-up uses `0.1.0+2` and tag `v0.1.0-ios.2`; the initial `v0.1.0` tag remains immutable. Web and Android build 1 remain the published initial demo. The iOS workflow requires its Firebase client values and inserts the Google callback URL scheme during the build, keeping local client configuration outside source control. Sideloadly signing and on-device authentication must be verified separately.

## 2.6.0 — accepted recipe chat and shopping pictures

Release preparation on 2026-11-01: version 2.6.0/build 52 integrates accepted
chat-direct-save and shopping-item-photo history. Main integration and cleanup
were explicitly requested. Unrelated photo-optimization and repository-rules
branches are preserved separately. InMotion PHP/backend deployment stays
suppressed; web publication on InMotion remains authorized.

Full local analysis passed. A full local Flutter run reached 70 passes before
its compiler was killed by the 1.5 GiB development-container limit; no complete
local suite is claimed. All eight invitations tests passed after updating the
stale test-only “Your name” expectation to the existing “Full name” label.
Earlier focused integration validation covered all 32 chat scenarios plus
20 import and four account scenarios. Full-suite release validation is performed
by the existing web and iOS workflows before their build/publication steps.
VPS backend integration/validation is recorded in RELEASE-2.6.0.md there.

Verified delivery:

- Immutable source: `b260ce67a23b54938f6f71b291d04162c9ca645e`, tag `v2.6.0`.
- Web: [deployment 41348738474](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41348738474)
  passed full analysis and all **590 Flutter tests**, built and published to
  InMotion. Public `/CoffeyTableRecipes/app/version.json` confirms 2.6.0/build 52
  and the exact tagged source. No PHP/backend deployment to InMotion ran.
- Android: [build 41348736649](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41348736649)
  passed original-certificate, package/version/provenance, JNI and hosted app-link
  checks. APK SHA-256 is
  `56861f5a98cc7daefd91be2b4f1f542722c8f70556905ea16b7fcf26c30ff3d5`.
  The downloaded Drive upload matched. [Verified APK](https://drive.google.com/file/d/1oxANPJ4VG16Wu9HK4Z98TaYdFCBKRKKr/view).
  The release publisher sent the informational notification. No older matching
  release APK needed removal; unrelated/test packages and signed iOS packages remain.
- iOS: [signed upload 41348740399](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41348740399)
  passed all **590 Flutter tests**, signing/profile checks for app, share extension
  and timer widget, and production APNs/hosted association verification against
  the exported signed app. All targets are 2.6.0/build 52. Exported IPA SHA-256:
  `18a0055df7dbd3f1e835045d5b854a652a4d99653cdea57c8ba1866c299d14af`.
- [Apple verification 41350497223](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41350497223)
  confirms build `0d0042e4-291f-4840-b9b5-4061e2c113b6`: `VALID`,
  `usesNonExemptEncryption:false`, `IN_BETA_TESTING`, available to the existing
  **Family testers** internal group. Existing France exclusions were retained;
  no testers or territories were added.
- VPS backend main contains the accepted changes, with deployment/source checks
  already recorded there. Public health and both association endpoints return 200.
- All merged chat/shopping feature and combined-test branches were removed locally
  and remotely. The temporary release branch is removed after this record merges.
  Unrelated `task/explicit-main-approval` (app) and `task/photo-optimization` (VPS)
  remain synchronized and unmerged; their unique work has not been discarded.
- No physical-device cold/warm recipe-link resolution or browser UI smoke run
  was available in this environment. Native association/package checks and hosted
  asset/version verification passed; these are not device acceptance claims.

## 2.7.0 — cooking sessions and timer notification actions

Released 2026-11-03, version 2.7.0/build 54. Cooking sessions and timer ranges,
including the bottom-of-menu session list and direct “Share with” selection,
are accepted into main. Expired notifications offer the remaining ranged time;
Stop clears the cooking timer and synchronizes other joined devices. Accepted
VPS photo optimization is included. InMotion PHP deployment remains deferred.

- Immutable tag `v2.7.0` points to verified source
  `4f2eb0a6b4370059794eedab6631f7cf80a22e8c`, included in main. Main also preserves
  an earlier integration-only merge with no source differences.
- Full `flutter analyze --no-pub` passed. Isolated full
  `flutter test --no-pub --concurrency=1 --reporter expanded` passed **600 tests**;
  the earlier memory-interrupted attempt is not counted. Focused checks passed
  all 32 cooking-session, notification, timer and menu regression tests.
- [Web deployment 41566239364](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41566239364)
  passed all **600 tests**, analysis, asset hashes and public deployment metadata.
  Public version.json independently confirms 2.7.0/build 54 and the tagged source.
- [Signed iOS archive 41563197897](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41563197897)
  verifies all three targets, App Store profiles, production APNs, App Group,
  export compliance and hosted universal-link association against the signed app.
  Retained IPA SHA-256:
  `6c3eace85b71bdd22510dec9dfcbfe70f05478a57a6f8b697f1664844a3fc11d`.
  [Upload 41566253985](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41566253985)
  reverified and uploaded that exact artifact, without rebuilding it.
- [Apple verification 41566552353](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41566552353)
  confirms build `d725ab8d-6b5a-419a-aa41-fd1a83e34b53`: `VALID`,
  `usesNonExemptEncryption:false`, `IN_BETA_TESTING`, available to the existing
  **Family testers** internal group. No testers or territories were added;
  existing France exclusions remain unchanged.
- VPS backend accepted source `7c1cfd3` was deployed with the existing script;
  service restart, socket, CPU policy and public health passed. Validation and
  deployment evidence are recorded in COOKING-SESSIONS.md in the VPS repository.
- Completed worktree source, private configuration and release packages were
  archived privately with verified hashes before removal. Recovery evidence and
  immutable tags are retained; no published history was rewritten.
- No physical devices were available for notification/background behavior or
  cold/warm recipe-link resolution. Native compilation, signing, hosted
  associations and automated behavior checks passed; device behavior remains
  a manual follow-up.
- [Android release build 41566237220](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41566237220)
  passed source/version, original certificate, JNI and hosted assetlinks checks.
  Downloaded APK SHA-256:
  `92f00b96c86153138b8df1f292e7fc991904d7bdd3a28f9226a9434bf2b8c055`.
  `tool/publish-android.py` verified the downloaded Drive bytes and sent the
  informational release notification. No older matching release filenames needed
  removal; test packages, signed iOS packages and unrelated files remain.
  [Verified Android APK](https://drive.google.com/file/d/1tlxQ_l0cL6Ij1BZS0VzJyhsFOg4_LTLc/view).
- All completed app and VPS working branches are removed after verifying ancestry
  in canonical main. Twenty-two completed temporary worktrees are removed after
  privately archiving their source, configuration and packages with hash checks.
  Base repositories and managed chat workspaces remain. Both backend repositories
  and the app are synchronized with their existing GitHub origins; only main
  branches and historical release tags remain.

## 2.7.1 — cooking navigation and controls

Release 2026-11-03, version 2.7.1/build 56. The user accepted the cooking/shopping
controls and requested main integration, temporary-worktree cleanup and release
on all three platforms. When the displayed cooking session ends, return to the
recipe browser and remove its cooking/detail/overlay routes. Ending a covered
session removes it without interrupting the active screen. This release also
includes the fixed cooking header, shared connected icon, Stop sheet dismissal,
viewer-only shopping photo deletion and guarded swipe-to-end session controls.

- Immutable tag `v2.7.1`, source
  `bb100a4d1eb5787f23dcda8d96ccdf86014d19d0`, is merged into canonical main.
  The changelog and version are included in the tag.
- Full `flutter analyze --no-pub` passed. All **613 tests** passed in the isolated
  full `flutter test --no-pub --concurrency=1 --reporter expanded` release run.
  Focused navigation/session validation passed all 20 tests before that run.
- [Web 41623665527](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41623665527)
  passed analysis and all 613 tests, then deployed and verified public metadata
  and asset hashes. Independent public metadata confirms 2.7.1/build 56 and the
  exact tagged commit.
- [Android 41623661942](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41623661942)
  passed source, package/version, original signing identity, timer JNI and hosted
  association checks. Independent `apksigner` and actual-certificate
  `tool/verify-app-links.py` checks passed. APK SHA-256:
  `fdd4b4c6b400626134aded7b69ee467e719a249c73e2c813bde9cf6640938b9d`.
  [Verified APK in Drive](https://drive.google.com/file/d/1z35sbaCz7wuYi018LfWPwCuSfqAeVX-3/view).
  `tool/publish-android.py` verified the downloaded upload, sent the informational
  release notification, and trashed only `CoffeyTableRecipes-2.7.0-build54.apk`.
  Existing test APKs, signed iOS packages and unrelated files were retained.
- [Signed iOS archive 41622457779](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41622457779)
  passed all 613 tests and verified app, share extension and timer widget
  signatures/profiles at 2.7.1/build 56. Production APNs, App Group, encryption
  declarations and hosted universal-link association were checked against the
  signed app. The retained IPA checksum matches its verification report:
  `9114628b6d2c99ff19fa8b01d19952effe4ed3e42cc783c25b954d6b54141c53`.
- VPS main includes the accepted swipe-ending permission adjustment. Existing
  deployment source remains current, with public health passing. Cooking-session
  authorization/cancellation and data-socket tests passed again before merge.
  InMotion PHP main remains unchanged; its deferred deployment was preserved.
- No physical devices were available for cold/warm installed-app link resolution
  or background alarm checks. Native signing and hosted associations passed;
  device behavior remains a manual check.
- [iOS upload 41625562798](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41625562798)
  reverified the exact signed artifact and reported **UPLOAD SUCCEEDED with no
  errors**, delivery UUID `e796dd4a-0c13-4c6d-87f8-b04b9d1f0003`. Apple returned
  several HTTP 500 errors before its uploader recovered and accepted the package.
- **TestFlight availability remains blocked on Apple ingestion.** The early
  verification window ended before upload completion. Two subsequent full
  verification windows still returned `NOT_FOUND`, most recently
  [41628518203](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41628518203)
  at 06:42 EST on 2026-11-03. Build processing, compliance state and existing
  internal-group access therefore cannot yet be verified. No duplicate upload,
  testers or territory changes were made; existing France exclusions remain
  untouched. Do not describe the three-platform release as fully verified until
  Apple exposes this build and the existing status check succeeds.
- The app and VPS temporary worktrees are archived privately with per-file and
  archive SHA-256 checks before removal. Managed chat workspaces, base repositories,
  immutable release tags, historical evidence and signed packages are preserved.
- All accepted task branches are removed locally and remotely after verifying
  their ancestry in canonical main. The user workspace is clean on main, matching
  GitHub. Only release documentation differs from the immutable tagged app source.


## 2.7.2 — silent cooking communication failures

Release 2026-11-03, version 2.7.2/build 57. Immutable tag `v2.7.2` points to
`7dd377eab5601c1d523901b6c903615c1f94f4eb`. Preparation starts from accepted
canonical main `0a8c817`. Cooking communication failures no longer produce
startup or cooking-action messages. Device push registration failure no longer
skips the initial session refresh. The underlying repeated device disconnect
remains unconfirmed; no claim of repairing that cause is made.

- App, VPS backend and InMotion PHP checkouts were clean and matched GitHub at
  release start, with only main branches. All local tags were pushed/confirmed
  synchronized before tagging. Existing backend source and deployment were
  unchanged; InMotion endpoint-retirement deployment remains deferred.
- [Web 41638287113](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41638287113)
  passed full analysis and all **616 tests**, deployed, and verified asset hashes.
  Independent public version.json confirms 2.7.2/build 57 and the exact tag source.
- [Android 41638283731](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41638283731)
  verified package/version, provenance, existing signing identity, timer JNI and
  hosted associations. Independent downloaded-APK `apksigner` and actual-certificate
  `tool/verify-app-links.py` checks passed. APK SHA-256:
  `79283145a0017402b1a46d1e393aae5ea08e30d392ce56b2bbd88b270b767bf9`.
  [Verified APK in Drive](https://drive.google.com/file/d/1FVepkeDebPHnXbDXTIJBb5YY4_RoHdB6/view).
  The existing publisher verified downloaded Drive bytes, sent the informational
  notification without a link/click action, and trashed only
  `CoffeyTableRecipes-2.7.1-build56.apk`. Test packages, signed iOS packages and
  unrelated files remain.
- No physical devices are available for cold/warm installed-app recipe links or
  background alarm acceptance. Automated signing and hosted-association checks
  do not establish physical-device behavior.

- [Initial iOS attempt 41638290700](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41638290700)
  passed analysis, all 616 tests, archive, export and signed-package verification
  for all three targets, including production APNs, App Group, encryption and
  hosted universal-link association. Exported IPA SHA-256:
  `6a1b581664b4fe25e1f1bc57ac2a7de9b5a1b20c1cd39cfafab5d6ebde169a19`.
  The combined 25-minute archive/sign/upload step timed out during upload.
  The final log contains archive/export success, but no upload success.
- [Apple check 41643129851](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41643129851)
  repeatedly returned build 57 `NOT_FOUND`, last at 13:26:50 UTC. A separate
  no-upload build was therefore started to retain the signed IPA and enable the
  existing artifact-only uploader without repeating archive work for each retry.
  No testers, groups or territories were changed; existing France exclusions
  remain unchanged.

- [Retained iOS build 41643188653](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41643188653)
  passed analysis, all 616 tests, signed archive/export and all three target
  signature/profile/version checks. The downloaded signed IPA matches its report:
  `016563dc6583327010876dba0d526f27b8873f5c8303bd0b7c7980ae69578d8e`.
  Artifact `13234878488` has archive digest
  `e6e8a011b3cf0a51525a87681869059e51e547a7d3b366cb5c01c1c30bd0d886`.
- [Artifact-only upload 41646603171](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41646603171)
  reverified that exact signed package and its hosted universal-link association.
  Apple reported **UPLOAD SUCCEEDED with no errors** at 13:43:23 UTC,
  delivery UUID `57002a4b-3798-4625-80c6-6cc70e658255`.
  The signed package and reports are retained privately outside Git.

- [Final Apple verification 41647055206](https://github.com/agawlbb/coffey-table-recipes/actions/runs/41647055206)
  confirms build `57002a4b-3798-4625-80c6-6cc70e658255` at 13:47:01 UTC:
  `VALID`, `usesNonExemptEncryption:false`, `IN_BETA_TESTING`, available to the
  existing **Family testers** internal group. All three platform deliveries are
  verified. No duplicate upload was submitted after this successful delivery.
- Release preparation and evidence remain on `release/2.7.2`, synchronized with
  GitHub and ready for explicit main integration. The immutable tag retains the
  exact validated source; later release-documentation changes do not alter it.


## 2.7.3 — meal-plan sync, sharing and native-only delivery

Prepared 2026-11-05, version 2.7.3/build 58. The user explicitly accepted the
sync/sharing repair, InMotion retirement in all three repositories, and the prior
2.7.2 release records for main integration, requested cleanup of merged task
branches/worktrees, and authorized a new native app release and VPS deployment
after verifying that only main remains.

The sync/sharing source passed all 627 Flutter tests and affected-file analysis.
After integrating the retirement changes, invitation and verification-delivery
checks passed (10 tests), and email-verification checks passed (7 tests).
The first combined invocation also named a nonexistent verification test file;
its two existing files passed, and the correct third file was then run separately.
The signed release workflow will run full analysis and the full app suite on the
immutable release source before packaging.

The VPS merge passed 14 invitation-mail, 14 verification, 25 account, 21 remaining
account/HA, 34 HTTP checks, private account configuration checks, and 10 account
WebSocket fixture tests. No fixtures sent mail or used production data.

Verified delivery and branch-cleanup evidence is recorded below. The retired
hosted web app was not built or published.


The first iOS 58 attempt, run 42053084032, passed full analysis and all app and
iOS tooling tests, then failed before archive/export/upload: Xcode requires iOS
16 for `UIApplication.openNotificationSettingsURLString`, but the new settings
handler guarded it at 15.4. The correction uses the existing general-app-settings
fallback below iOS 16. This changes iOS source only; the delivered Android APK
and immutable `v2.7.3` source are retained. The corrected iOS source is identified
by a separate immutable `v2.7.3-ios.1` tag, still marketing version 2.7.3/build 58.
No build 58 package was uploaded by the failed attempt.


### Verified delivery — 2026-11-05

- App main includes the accepted sync/sharing repair, InMotion retirement, and
  2.7.2 release records. Only main remains locally and on GitHub in both active
  repositories, with one primary checkout each. The legacy PHP repository was
  briefly unarchived with explicit approval, fast-forwarded to retirement commit
  `50fcbe1a8703f00d4b53230951528409dc437963`, its merged branch deleted, and
  archived again. It also has only main; its local checkouts had been removed.
- VPS main `e426455ee7b78f46105d4a05fb044c18e50d8c24` was deployed with the
  existing copy-and-restart deployer. All 72 deployed runtime files matched
  source. Health, recipe 9 and both native associations returned 200; public
  WebSocket authentication, recipe read and heartbeat passed without writing
  data. CPU, memory, security and restart settings were unchanged, including
  CPU shares 1024 and unlimited cpu.max. Private configuration, database and
  persistent media were preserved. No retired web app was built or published.
- [Android run 42053078693](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42053078693)
  passed package/version, signing, timer JNI and hosted-association checks.
  The downloaded artifact/archive and actual APK were independently verified.
  APK SHA-256: `361ec041fb13445c73308a19773ce08ef95d851b7613a96dcb80a273fe5d2aa6`.
  `apksigner` confirmed the existing certificate; `tool/verify-app-links.py`
  passed against that APK's actual certificate fingerprint.
  [Verified APK in Drive](https://drive.google.com/file/d/1zqKiNlnHFAkmCzKINM5ESqhcqGwnkC45/view).
  The existing publisher downloaded and hashed the Drive bytes, sent the
  informational notification without a link/click action, then trashed only
  `CoffeyTableRecipes-2.7.2-build57.apk`. Other files and signed iOS packages remain.
- [Corrected signed iOS run 42055797456](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42055797456)
  passed full analysis, all 627 app tests, iOS tooling tests, archive/export,
  and actual app/extension signature/profile/version checks. Production APNs,
  App Group, encryption declarations and the hosted universal-link association
  were verified against the exported signed app. Signed IPA SHA-256:
  `c66226acb0251aec948243d1ae2d51d648fe67ad830571120d5ac244b8904a1c`.
  Retained artifact `13430418007` has archive SHA-256
  `0cc63bc775c80628c6f951b7066737253c525b3db71d18541d512a3739e91dfa`.
  Downloaded bytes, source and all three targets were independently checked;
  the signed IPA and reports are retained privately outside Git.
- [Upload run 42059557386](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42059557386)
  reverified that exact package and its signed native association, then reported
  **UPLOAD SUCCEEDED with no errors**, delivery UUID
  `8583d330-cb29-4659-8e6f-88cecbb70567`, at 15:55:34 UTC.
- [Apple verification 42060013935](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42060013935)
  confirms version 2.7.3/build 58 is VALID, declares no non-exempt encryption,
  and is available to the existing internal group. No testers, groups or
  distribution territories were changed; existing France exclusions remain.
- Android source is immutable tag `v2.7.3` at
  `ae8cbd4e9dba643c80227b337a17b60808a46fca`. iOS uses the one-line availability
  correction at `aaa98d727f53e3dcd4e671820a1f92550ae14d5c`, tag
  `v2.7.3-ios.1`, with the same marketing version/build. Published history and
  the delivered Android package were preserved. Later documentation commits
  do not alter either package source.
- Physical-device recipe-link handoff and acceptance of the original iPad
  symptom were unavailable here. Automated app logic, native package signatures
  and hosted associations passed; installed-device behavior remains a manual
  acceptance check after updating.


## 2.7.4 — synchronization audit and recovery

Release requested 2026-11-05, version 2.7.4/build 59, immutable tag `v2.7.4`.
The user authorized merging all working branches, deleting merged branches and
worktrees, then releasing the app. Both repositories fast-forwarded their tested
`fix/data-sync-audit` branches into main. No source integration conflicts.

The exact application source passed full analysis and all 651 tests, including
production Dart/PHP transport integration with injected server failure. Backend
validation and limitations are recorded in [the audit](data-sync-audit.md).
Backend commit `649c99c` is already deployed: the unchanged released Dart client
passed the live public-recipe read that failed before the repair. The backend
merge does not change deployed bytes, private configuration or persistent data.

Client changes require installation of this release. Green indicates the latest
persisted canonical confirmation, not instantaneous knowledge of another device's
commit before its notification arrives. Physical iPad acceptance remains pending.
Delivery evidence will be added after verification. No retired web app release.


### Verified 2.7.4 delivery — 2026-11-05

- Both active repositories have only main locally and on GitHub and one primary
  worktree each; merged audit branches/worktrees were deleted. The archived legacy
  repository also has only main. Backend main is `649c99c`; all 60 checked deployed
  PHP runtime files match main. Health 200, no container OOM/restarts.
- Immutable app source `c49a605d48d247ca4283923ac48e7e2112e0d96f`, tag `v2.7.4`.
  Release metadata and changelog were committed before tagging. The application
  source passed 651 tests with real PHP integration; the signed workflow also
  passed analysis, its app suite and native tooling checks.
- [Android run 42078875493](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42078875493)
  succeeded. Artifact `13439959197` archive SHA-256:
  `dbc01f7013491b2ae54f2bf0851c21109ab8740af8dfe705c9da80d1e05e82cd`.
  Downloaded archive, source provenance, version/build and APK checksum verified.
  APK SHA-256 `7ec8cd5660d03c1cf0627f37c1eddb15c53b9d17284354f7948280008c015f68`.
  Independent apksigner verification confirms the existing certificate
  `f8de933f14b9bb4b3191a94aedc8637972c5ab224565f6abd7808f8038d12097`;
  `tool/verify-app-links.py` passed against that actual certificate.
- [Android APK in Drive](https://drive.google.com/file/d/1acb0rWAI6FoIcssLlWiQqCC0zyZAgG9I/view)
  was downloaded and hashed by the existing publisher before the informational
  notification and trashing only `CoffeyTableRecipes-2.7.3-build58.apk`.
- [Signed iOS run 42078879338](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42078879338)
  attempt 1 failed before upload while downloading Firebase grpc: network
  connection lost. Attempt 2 used the same source and passed archive, export,
  strict signatures/profiles/version for app and both extensions, production APNs
  and the hosted iOS recipe-link association. Exported IPA SHA-256:
  `16e63d5bded697b5ec5b340fe2960ce16bb77fa02ecc2324c0eb01adf41ebb69`.
  Xcode reported upload succeeded at 18:31:59 UTC. Upload-enabled workflow does
  not retain a downloadable IPA artifact; verification and logs are retained.
- [Apple check 42082393873](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42082393873)
  attempt 2 confirms Apple build `3cea0818-9096-417d-b5ad-9b02120563b3`, version
  2.7.4/build 59: VALID, no non-exempt encryption, IN_BETA_TESTING, available to
  the existing Family testers internal group. The early check ended before upload
  and correctly reported NOT_FOUND; it did not indicate an Apple rejection.
  No new testers or distribution-territory changes; France exclusions preserved.
- No retired web app was built or published. Physical-device link handoff and
  multi-device iPad acceptance remain manual checks after installing build 59.


## 2.7.5 — client recovery and copyable diagnostics

Release requested 2026-11-05, version 2.7.5/build 60, tag `v2.7.5`.
The user explicitly authorized merging and deleting the working branch and
releasing the app. The tested `fix/client-sync-diagnostics` branch fast-forwarded
into main without source conflicts. The VPS repository has no working branch or
source change; deployed backend main remains `649c99c`.

Validation and reproduced released-behavior failures are documented in
[client sync diagnostics](client-sync-diagnostics.md): 662 full-suite tests passed,
then 16 final targeted checks covered the last safe error-code logging refinement;
analysis clean. The signed release workflow runs analysis and its app/native
checks again on the immutable release source before packaging.

Only Settings → Error log and its viewer/copy action are added to the interface.
The log starts with this build and cannot recover errors from older installations.
Physical affected-device diagnosis and multi-device acceptance remain pending.
Delivery evidence follows after verification. No retired web app release and
no backend redeployment needed for these client-only changes.


### Verified 2.7.5 packaging and delivery — 2026-11-05

- The accepted diagnostics branch is merged and deleted locally/on GitHub; its
  worktree is removed. Both active repositories have only main and one primary
  worktree. Backend main remains `649c99c`; no redeployment or state change.
- Immutable app tag `v2.7.5` points to
  `c805ab3ecb9e63cf792556535ad47953a354aac9` (2.7.5/build 60).
- [Android run 42112794763](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42112794763)
  succeeded. Artifact `13455850117` archive SHA-256:
  `36e195ba427edf679db0a57c5733209c492a364644502a598720b221aa8a4b4b`.
  Downloaded artifact/source/version and actual APK checksums were verified.
  APK SHA-256 `099f82177ee5fa476746d6f77f61e163b0d97febe59c85dcc4288c519ba7d336`.
  Independent apksigner verification confirms the existing distribution
  certificate `f8de933f14b9bb4b3191a94aedc8637972c5ab224565f6abd7808f8038d12097`.
  Hosted recipe-link association matches that actual certificate.
- [Verified Android APK in Drive](https://drive.google.com/file/d/1d3EmguQSjNx4dQl5oXfJdLf5m-juI09a/view).
  The publisher downloaded and hashed the uploaded bytes, sent the informational
  notification, and trashed only `CoffeyTableRecipes-2.7.4-build59.apk`.
- [Signed iOS run 42112797823](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42112797823)
  succeeded on its first attempt. Analysis, app tests (including the real account
  coordinator regression), native tooling, archive/export and strict signatures,
  profiles and version/build for all three targets passed. Production APNs and
  the hosted recipe-link association matched the actual signed app.
  Exported IPA SHA-256:
  `9ec1a4b487bd560b4e29734f61182bf24102ebc30e3b1e248efdb72a19cfadd8`.
  Xcode confirmed upload success at 21:47:49 UTC. This upload-enabled workflow
  retains its verification log but no downloadable IPA artifact.
- Physical iPad/iPhone synchronization and link handoff acceptance remain manual
  checks after installing build 60. Settings → Error log → Copy to clipboard
  supplies diagnostics if an installed device still fails. Existing tester
  memberships and France exclusions are preserved; no retired web app release.

- [Apple verification 42115958745](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42115958745)
  confirms build `e78bcd00-8c37-4012-98f5-ef60741fb236`: version 2.7.5/build 60 is VALID,
  declares no non-exempt encryption, is IN_BETA_TESTING, and is available
  to the existing Family testers internal group. No new tester invitations,
  public App Store submission or distribution-territory changes.

## 2.7.6 — one foreground connection and server reload

User authorized implementation, merging both repositories, deleting working branches and releasing the apps. Version 2.7.6/build 61 clears old local recipe state and pending edits once, preserving authentication. Server data becomes the source of truth. The comparison screen and recipe outbox are removed from production operation. Green means an open server connection. See [connection behavior](server-first-sync.md).

Backend validation: five unified-connection tests (including four-client commands and updates), ten account websocket tests, seven legacy data websocket tests, two cooking websocket tests, PHP identity/account/cooking and data-contract checks passed. App analysis is clean. Final local app suite: 665 passed, two optional real-server tests skipped in that invocation (both passed separately). An earlier local runner stalled and was restarted; the completed run passed. The immutable iOS release workflow also passed its app analysis/tests before archiving.

### Verified 2.7.6 delivery — 2026-11-06

- App source tag `v2.7.6`: `21bbfeca5ce825416feaba5bf12eab7e497bce61`.
  Backend main `d122df5` deployed by existing copy/restart script. All 60 live PHP
  source files match. Health, public recipe links and both native associations
  return HTTP 200. Live app-scope authentication and public recipe read passed.
- Both task branches are merged and deleted locally/on GitHub. Both repositories
  have only main and one primary worktree.
- [Android run 42132630041](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42132630041)
  passed. Artifact `13464427570` ZIP SHA-256
  `6798a6364d2ebc2e12d7a0e807a84cc009fbfebd8412c52e363b4a545e464988`.
  Downloaded APK source/version/build and bytes verified; APK SHA-256
  `f194af2353cc48619f8e34f4fe157b84beb65b3ffaebeabb91e21a16c492275d`.
  Independent apksigner check confirms the existing distribution certificate
  `f8de933f14b9bb4b3191a94aedc8637972c5ab224565f6abd7808f8038d12097`;
  hosted app-link association matches.
- [Android APK in Drive](https://drive.google.com/file/d/18HNfVxCaqdOO-s2266Um0JnZyHb-CxCI/view).
  Uploaded bytes downloaded and hashed by publisher; informational notification
  sent and only the older 2.7.5/build60 release APK trashed.
- Physical affected-device acceptance remains unverified. On first launch,
  unsent local edits are intentionally discarded and server data reloads.
  Settings → Error log → Copy to clipboard remains available.

- [iOS run 42132632663](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42132632663)
  passed on its first attempt. Analysis, app tests, native tooling, archive,
  export and strict signatures/profiles passed. App and both extensions are
  2.7.6/build61 from the immutable source commit. Production APNs and the hosted
  association match the exported signed app. IPA SHA-256
  `29cd7fed29ecf925fbd4baec9057e349a6f822c9d83e4e1a9de13a1bfdf4e348`.
  Xcode confirmed upload success at 00:18:21 UTC on November 6.
  The upload-enabled workflow retains verification logs rather than an IPA artifact.

- [Apple verification 42137104688](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42137104688)
  confirms build `c25a9343-47ac-4757-99ec-c8fa1fb33f3c` is VALID,
  IN_BETA_TESTING and available to the existing Family testers group, with
  no non-exempt encryption. The first availability check timed out while Apple
  returned NOT_FOUND; the second check passed at 00:30:23 UTC. No rebuild,
  new tester invitations or public App Store submission.

## 2.7.7 — staged approval, 2026-11-06

For this release only, the user authorized deploying backend branch
`feature/last-update-wins`, tagging the next app version, building signed iOS
and uploading to TestFlight without assigning the test group. Main integration,
branch cleanup, test-group assignment and Android build/release await approval.
The approved iOS package must be retained without rebuilding after approval.
This is not a standing release-policy change.

Backend source `949aaa22818e13827be78d9335c039446063c119` was copied using
the existing deployer and restarted. All 60 deployed source/lock files match;
health and both native association endpoints return HTTP 200. CPU policy passes.
No database schema or private configuration was changed.

App version is 2.7.7/build62. Apple preflight found Family testers configured
with `hasAccessToAllBuilds=true`; upload is held until automatic distribution
is disabled and verified. The signed package can be built independently.
The temporary Apple inspection workflow is solely for this staged release
and will be restored after verification. Existing app validation is recorded
in [simple offline saves](simple-offline-saves.md); the signed-build workflow
runs its existing analysis/test/signing checks.

The user subsequently authorized proceeding with normal iOS TestFlight
distribution, including the existing automatic Family testers assignment.
The no-group upload hold is therefore lifted for this release. Android and main
integration remain deferred. The temporary Apple inspection workflow is restored
to its original form; there is no standing release-policy or workflow change.
The signed package from tag v2.7.7 will be uploaded without rebuilding.

### Verified staged iOS delivery

- Immutable app tag `v2.7.7` points to
  `4651b3d85a843f71fe8e336a26bab3115ff74a64`, version 2.7.7/build62.
- [Signed build 42253404405](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42253404405)
  passed analysis, app tests, native tooling, archive/export, all three target
  signatures/profiles and hosted iOS recipe-link association verification.
- Artifact `13522897155` archive SHA-256:
  `79f7ead97697bbb52db0eed924721549412233e40d6122b84e12ce757b9d689f`.
  IPA SHA-256:
  `a1c389679a8e906bbabe7912aa2f20cae20eef0b3c6a75871b49a5827fd7a7dd`.
  A local copy of the exact signed package and verification logs is retained
  outside Git under `.release-tools/release-2.7.7` beyond artifact expiry.
- [Upload 42256676746](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42256676746)
  uploaded that same verified IPA, without rebuilding, successfully.
- [Apple verification 42257079315](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42257079315)
  confirms Apple build `e2eff33c-070e-4f3c-986d-a681a3f8ba64` is VALID,
  IN_BETA_TESTING, declares no non-exempt encryption and is available to the
  existing Family testers group under the user's superseding instruction.
- Application source still matches the tag exactly. Subsequent branch changes
  restore the original verification workflow and record delivery only.
  After approval, merge these branches and build Android from `v2.7.7`; retain
  this existing Apple build. Do not bump/rebuild iOS for that merge.
- Both main branches and working branches are retained. No Android build,
  Android publication, main integration or branch/worktree deletion occurred.
  Physical-device acceptance remains with the user before further release work.


## 2.8.0 — SQLite local working data, iOS release

Requested scope: deploy backend `feature/last-update-wins`, tag and build signed
iOS, and use normal TestFlight distribution. Android is deferred. Main integration
and working-branch deletion are not requested.

Application implementation: `28f16e4`; backend implementation: `8a51af5`.
Version 2.8.0/build63. See [SQLite sync behavior](local-sqlite-sync.md).
Focused development checks passed in the shared development Docker container:
15 SQLite/account/wire/Dart-PHP integration cases, 28 cooking/timer cases, the
individual request-timeout case, and backend data-socket, meal-plan and shopping
fixtures. Affected-file Dart analysis reported no issues. No full test suite was
run. Native-device acceptance remains outstanding.

Backend deployment, signed iOS upload and Apple processing verification are
pending at the version tag; their outcomes will be recorded after completion.


### Verified 2.8.0 delivery

- Immutable tag `v2.8.0` points to
  `990d1ec355417460f01854db4b82fbedb411f601`, version 2.8.0/build63.
- Backend implementation `8a51af582b09e443659eca14d646691e1ced7196` was copied
  to the VPS and restarted using the existing deployer. All 63 checked source,
  lockfile and association files match; Compose matches; private configuration
  is unchanged. Health and both native associations return HTTP 200. CPU shares
  remain 1024 with unlimited cpu.max. No schema change or live user-data write.
- [Signed build and upload 42282002238](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42282002238)
  passed analysis, native archive/export, app and both extension signatures and
  distribution profiles, matching versions/builds and hosted iOS association.
  The workflow ran no Flutter test suite. Upload succeeded from the tagged source.
- Exported IPA SHA-256:
  `1fdddde99ed094408f572ab2105b02217126b5942a8d7392dccc157a38d8cb2e`.
- [Apple verification 42284708115](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42284708115)
  confirms build `7def3289-9f01-42db-9bf9-a55cc7728df2` is VALID,
  IN_BETA_TESTING, declares no non-exempt encryption, and is available to the
  existing Family testers group. No group or territory setting was changed.
- Build/upload and Apple verification logs are retained outside Git under
  `.release-tools/release-2.8.0`. This upload workflow does not publish an IPA
  artifact. No additional build was started.
- Android build/publication is deferred. Main integration and branch/worktree
  deletion did not occur. Native iPad/iPhone acceptance remains with the user.
  A later merge can retain this tag and existing Apple build without rebuilding
  iOS, provided application source is unchanged.


## 2.8.1 — Meal-plan warning and error-log cleanup

Owner requested the scoped warning/log changes, merging all working branches to
main, removal of the merged branches/worktrees, and release on iOS and Android.
Version 2.8.1/build64, tag `v2.8.1`.

The meal-plan warning is shared by planner changes and recipe-to-plan additions.
Continue offline suppresses it for the current offline period. A healthy
connection resets the in-memory flag; a process relaunch naturally starts fresh.
No timer or persisted warning preference. The error log adds Clear log, expires
entries after 24 hours (including idle expiry), and remembers its last app version
for a one-time update clear. App data and pending saves are unaffected.

Validation is limited to the two focused warning/log test files and analysis of
the eight affected Dart files. No full suite or backend tests are run for these
client-only tweaks. Existing package signing, identity, link and delivery checks
remain part of the release. Merge/cleanup and delivery outcomes follow below.


### Verified 2.8.1 delivery and cleanup

- Both working branches were fast-forwarded into main and pushed. App tag
  `v2.8.1` points to `c888450bc6573296d10f7cc4322bc7e0ed0302df`;
  backend main is `759167faf6959ca64a61e4c146d81ff7dc4b45cc`.
- Deleted local/remote `feature/simple-offline-saves` and
  `feature/last-update-wins` and their worktrees after confirming the merges.
  Both repositories then contained only main and their main worktree.
- Eight focused warning/log tests passed. Analysis of the eight affected Dart
  files was clean. Build workflows ran no Flutter test suite. The signed iOS
  workflow's existing analysis check also passed.
- [Android build 42288129256](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42288129256)
  verified version/build, tagged source, original certificate, required native
  timer classes and hosted app links. APK SHA-256:
  `300df67186f17ec442b206204d847756cdcdc82bb1c6ea54e76da55dd7976606`.
- [Android APK](https://drive.google.com/file/d/1ZQxzN0IqJ2zH31Id8qKz6dpYnvr7Mg6b/view)
  was uploaded to the pinned recipe app folder. The downloaded checksum matched;
  the Android informational notification was sent. Only the prior release APK,
  `CoffeyTableRecipes-2.7.6-build61.apk`, was moved to Drive trash.
- [iOS build/upload 42288125416](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42288125416)
  passed archive/export, app/extension signatures, distribution profiles,
  version/build and hosted iOS association verification. Exported IPA SHA-256:
  `43d3c40db84a3b8d6f444ef69a05d5c4d4e65734077f62ea9163d7e3cbc1e8af`.
- [Apple verification 42290882390](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42290882390)
  confirms build `1b16de89-4703-42e1-a722-02dd74344aa1` is VALID,
  IN_BETA_TESTING, declares no non-exempt encryption and is available to Family
  testers. No group or territory setting was changed.
- Delivery logs, Android APK and verification/publication records are retained
  outside Git under `.release-tools/release-2.8.1`.
- All 63 checked deployed backend source/lock/association files match merged main.
  No backend code changed for these tweaks, so no redeployment was necessary.
  Physical iPad/iPhone/Android acceptance remains with the user.


## 2.9.0 — Combined cooking plans

Owner requested the feedback-sheet safe area and bordered side-by-side cooking
actions, clearing the queued plan, merging the completed cooking task into main,
removing its branches/worktrees and releasing Android and iOS. Version
2.9.0/build69, immutable tag v2.9.0.

Includes the complete combined-cooking task since 2.8.1: dinner-based AI timelines,
explicit preparation, low-first planning with an explicit More reasoning upgrade,
private feedback/context, reusable plans, device start alarms and scheduled-time
displays, session clearing confirmation, shared-connection fixes and compact day
headers. General plan notes are omitted from the cooking screen. See
[combined cooking](combined-cooking.md) for implementation and earlier validation.

The final repair adds bottom SafeArea to feedback and equal-width outlined
More reasoning/Provide feedback actions in one row. Labels wrap inside their
buttons at narrow widths. Existing medium-upgrade behavior is preserved.
26 focused combined-cooking/session checks and scoped Dart analysis passed.
Tests cover keyboard/nav insets, 320px action geometry, chat sending, progress,
alarms and existing session navigation. No full suite or backend/tooling suite
was run for these final client-only changes.

The latest requested soup/bread session was already ended. Its unique matching
reusable cache entry was removed; its normal ended-session tombstone remains for
device cleanup. Recipes, cooking context and unrelated plans were preserved.
Backend source already matches its task branch and requires no redeployment.
Native encryption declarations remain unchanged; existing France restrictions
are preserved. Merge, branch cleanup and signed delivery results follow below.


### Verified 2.9.0 delivery and cleanup

- App and backend tasks were fast-forwarded into main and pushed. Immutable
  `v2.9.0` points to `05fa06eb2634e4d1eee009217df60518cb76f672`;
  backend implementation is `e42f47e09894c9628485bfd751a4196451936dbc`.
- Local/remote feature/combined-cooking and both working worktrees were removed
  after verifying merge ancestry, clean source and matching task heads. Existing
  test APKs and evaluation artifacts were preserved outside Git in
  `.release-tools/combined-cooking-work-artifacts-20261107`.
- 26 focused combined-cooking/session cases passed and scoped Dart analysis was
  clean. iOS workflow analysis passed as well. Build workflows ran no app/tooling
  test suites. No full test suite was run.
- [Android build 42416424442](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42416424442)
  passed original signing identity, exact package/version/build/source, native
  preferences JNI, nondebuggable status, 16KiB alignment and hosted Android app
  links against certificate
  `f8de933f14b9bb4b3191a94aedc8637972c5ab224565f6abd7808f8038d12097`.
  APK SHA-256:
  `d2e68107c55ce81d80a1a80bdabb76fc0eb69911bb3abaeb7a5084f400d11845`.
- [Android release APK](https://drive.google.com/file/d/143buXBGpRCzng3qx_W_o7zO1v6kkfr88/view)
  was uploaded to the pinned recipe app Drive folder. Downloaded bytes matched
  SHA-256; informational Android notification was sent. No older release APKs
  required trashing; test APKs and unrelated files were retained.
- [Signed iOS build/upload 42416424974](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42416424974)
  passed app and both extension signatures/profiles, source/version/build,
  production APNs and hosted iOS association against the actual signed identity.
  Exported IPA SHA-256:
  `b10d2bb9ef13e613cd630ee2a8d640c323300ffe6d98106c2ed3d89a5d71ce9d`.
- [Apple verification 42418749617](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42418749617)
  confirms build `28ab6448-47b7-4474-93ec-841c56dfd852` is VALID,
  IN_BETA_TESTING, declares no non-exempt encryption and is available to Family
  testers. The first status check did not find the build before Apple processing
  completed; only status verification was repeated, not build/upload. Existing
  group and France distribution restrictions were unchanged.
- All 64 checked deployed backend source/lock/association files match merged
  main. No backend source changed during the final UI repair, so no redeployment
  was necessary. The requested matching plan cache was removed without changing
  recipes/context or other plans; the session was already ended.
- Logs, Android artifact, publication receipt and signed iOS verification are
  retained outside Git under `.release-tools/release-2.9.0`. The existing upload
  workflow does not publish an IPA artifact. Physical-device installation and
  OS link-opening acceptance remain unverified.

## 2.9.1 — 2026-11-09: planner and recipe layout refinements

The owner explicitly approved merging all completed changes and deleting all seven
included task/test branches. App source was fast-forwarded into main, and immutable
`v2.9.1` points to `01c047022347a4c5faccb65e13afe631f5ba99c4` (build 71).
The backend remains synchronized at `fde81a024a9b5b8cd47ad18953cc6a40e1457de0`;
there are no backend changes to deploy. Both repositories' local branches and tags
were synchronized before tagging.

This release includes compact planner date actions, planner picture-caption removal,
combined shopping ingredients, clearer device settings, recipe-detail overflow actions,
and favorite/variation controls beside and below the full recipe title.
`CHANGELOG.md` records the supported changes since 2.9.0. `AGENTS.md` now records
that sequential work may reuse one task branch and checkout when no simultaneous
work is running; main remains integration-only.

Focused analysis passed. The 35 cases in `meal_planner_test.dart`,
`meal_plan_ingredient_review_test.dart`, and `recipe_detail_layout_test.dart`, plus
four selected settings section/platform/child-mode cases, passed on release source.
Earlier task checks cover favorite tap/hold, variation navigation, sharing,
delete/undo and existing shared-edit confirmations. No full suite or tooling suite
was run. Two previously documented, unrelated cooking-navigation/offline-trash test
failures also reproduce with unchanged pre-release main source; no behavior was
added to satisfy them.

### Android delivery

[Android build 42549446730](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42549446730)
succeeded. [Download 2.9.1 build 71](https://drive.google.com/file/d/1dSSxSyQwzA0wJPsbGyyjm_CjChf6pNSW/view).

- APK: `CoffeyTableRecipes-2.9.1-build71.apk`, 71,775,897 bytes.
- SHA-256: `ab2f279759af86a80b63d9836e4e1f9fcd020e7a9f103ca6d17c9dcd4cd4285a`.
- Original certificate SHA-256: `f8de933f14b9bb4b3191a94aedc8637972c5ab224565f6abd7808f8038d12097`.
- Workflow and independent local verification passed exact source, package,
  version/build, signature, non-debuggable status, 16 KiB alignment and hosted
  app links against the APK's actual signing certificate. Workflow also verified
  required native timer-preferences JNI classes.
- The pinned Drive-folder upload was downloaded and its SHA-256 matched. The
  informational Android release notification was sent without a link or click
  action. No older release APKs required trashing; unrelated/test files and
  sharing settings were preserved.

### Signed iOS delivery

[Signed iOS build/upload 42549448910](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42549448910)
succeeded for release source, version `2.9.1`, build 71. The signed-package receipt
verifies the app, TimerWidget and ShareExtension signatures and App Store profiles,
matching versions/builds/source, production APNs, associated-domain entitlements and
the hosted iOS association against the actual exported app identity. All targets
retain the no-non-exempt-encryption declaration. Existing France distribution and
tester restrictions remain unchanged; no testers, groups or territories were added.

Exported IPA SHA-256:
`0591ca3abae770164b3d7b07e435f94aa2e2b4a8326789bf917e19507272119a`.
The workflow confirmed successful upload. Its existing upload mode does not publish
an IPA artifact; logs and the extracted signed-package verification receipt are
retained outside Git under `.release-tools/release-2.9.1`.

[Apple verification 42550593307](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42550593307)
confirmed build `3a38426f-a329-4094-809b-748b318969d6` is VALID,
IN_BETA_TESTING, declares no non-exempt encryption, and is available to the
existing Family testers internal group. No repeat build/upload was needed.

### Final cleanup and limits

All seven approved app task/test branches are removed locally and on GitHub only
after verifying their commits are ancestors of published main and their remote
heads match the local branches. There were no extra active worktrees in either
repository; recovery archives and generated/test artifacts were preserved. The
last task branch was reused for release preparation and delivery documentation.
Both repositories finish with clean main checkouts synchronized to GitHub.

No web build/publication, backend redeployment, physical-device installation or OS
link-opening check was performed. Android association was checked against the
actual APK certificate; the iOS workflow checked the hosted association against
the actual exported app identity/entitlements. Native device behavior still needs
physical-device acceptance. Release evidence is retained outside Git under
`.release-tools/release-2.9.1`; private credentials and packages remain excluded.


## 2.10.0 / build 73 — 2026-11-10

The owner explicitly authorized merging all three work-calendar repositories to
main, deleting the merged task branches and releasing the app. The branch audit
found only `feat/work-calendar` alongside main in the Flutter, VPS backend and
HA repositories; no unrelated feature work needs integration. All task branches
were synchronized before release preparation.

This release adds the optional HA work calendar, any-event occupied-date markers,
a household color palette, offline calendar/color availability and automatic
calendar updates. It includes the final single-line phone date header repair.
The earlier temporary Android APK predates that repair. CHANGELOG.md records
the supported changes since 2.9.1. The sync window and date/timezone behavior are
documented in docs/work-calendar.md. Backend setup/deployment and HA installation
were already verified during the task and are not repeated as release setup.

Fetched and integrated canonical main into each task branch; all were already
up to date, with no conflicts or unaccepted changes. Affected Dart analysis was
clean and all seven selected calendar/date-header layout checks passed on the
release source. Five HA calendar/options/real-loopback-transport checks and the
PHP work_calendar, data_socket and meal_plans fixtures passed. No full suite or
release/signing tooling tests were run. Native workflows retain their signature,
profile, package/source and hosted association verification. No encryption or
dependency change; no-non-exempt-encryption declarations and France restrictions
remain in effect. Platform delivery evidence follows after builds complete.

### Android delivery

[Android build 42733440225](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42733440225)
succeeded from immutable `v2.10.0` source
`04d045798c9428aa91e1d8fe07f3206a33e57547`.
[Download 2.10.0 build 73](https://drive.google.com/file/d/1UhScyd89qM0kiupnHhPEogMA0HMVitpT/view).

- APK: `CoffeyTableRecipes-2.10.0-build73.apk`, 71,874,201 bytes.
- SHA-256: `9a019b61ca7d66696aba12320ee356150eba21b7226cc1ef3c15495477cf289e`.
- Original certificate SHA-256: `f8de933f14b9bb4b3191a94aedc8637972c5ab224565f6abd7808f8038d12097`.
- Workflow checked source, signature, package/version, non-debuggable status,
  retained Kotlin classes needed by native timer preferences and hosted app links.
- Independent downloaded-artifact verification passed SHA-256, certificate,
  package/build, non-debuggable status, 16 KiB alignment and the hosted Android
  association against the actual APK certificate.
- The existing publisher uploaded to the pinned recipe app Drive folder,
  downloaded the uploaded bytes and verified SHA-256. The informational Android
  release notification was sent without a link/click action. No older release
  APKs were eligible for cleanup (`removed=[]`); other files and sharing were
  preserved. No APK was published on the VPS.

### Signed iOS delivery

[Signed iOS build/upload 42733443472](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42733443472)
uses immutable `v2.10.0` source and build 73. The first attempt compiled the
unsigned app successfully, then Apple's automatic provisioning request timed out
for the ShareExtension development profile during archive. No export/upload
occurred. Retried only the failed signing job on the same release tag, without
source changes, another Android build or changing the version/build number.
The second attempt succeeded. Its signed-package receipt verifies the app,
TimerWidget and ShareExtension signatures and App Store profiles, exact release
source and version/build, production APNs, app-group/associated-domain entitlements,
and the hosted iOS association against the actual exported app identity. All
three targets retain the no-non-exempt-encryption declaration. The workflow
confirmed upload to App Store Connect. No testers, groups or territories were
added; France restrictions are retained.

Exported IPA SHA-256:
`92c06f526fda64d68ab66d146b51c2a51fbb43d094a3c2faca6430814ff16222`.
The upload workflow does not publish an IPA artifact; its successful logs and
extracted verification receipt are retained outside Git. The early read-only
TestFlight monitor returned NOT_FOUND while signing/upload was still running;
reran it after confirmed upload to verify processing and existing internal access.
[Apple verification 42736059298](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42736059298)
confirmed build `dff6e887-e773-4cd1-b0b1-6bef1e68f986` is VALID,
IN_BETA_TESTING, declares no non-exempt encryption and is available to the existing
Family testers internal group. No repeat upload or tester/group/territory changes
were needed. The monitor's second attempt ran after the confirmed upload.

### Integration, cleanup and limits

All three accepted calendar task branches were fast-forwarded into their canonical
main branches after fetching, diff review and focused validation. The backend and
HA task branches were deleted locally and on GitHub only after verifying their
exact heads were merged. HACS now tracks HA main `59fefbf`; the component source
is identical to the previously installed/verified `d8ffc96`, so no further restart
was required. Its integration remained loaded with the selected work calendar.
Backend main `44c1261` likewise matches the deployed application source; the
one-time setup was not repeated. The live health endpoint remained healthy.

The app task branch is removed locally and on GitHub after this delivery record
is integrated into main and its merged ancestry/remote head is checked. The
immutable release tag remains on `04d0457`; the later main commit records delivery
only. All canonical main checkouts and GitHub heads are checked clean/matching
before completion. Accepted detached task worktrees and unique recovery evidence
are retained; no unmerged work or unrelated branch was deleted.

All release artifacts and verification logs/reports are retained outside Git in
`/home/debian/projects/.release-tools/release-2.10.0/`. No credentials, generated
packages or private configuration were committed. No web build/publication,
additional backend setup, Home Assistant Core/OS upgrade or full app/tooling suite was run.
Android and iOS hosted associations passed against actual release signing
identities. Device-level link resolution and physical UI acceptance remain
untested: this environment has no adb executable or attached native iOS device.

## 2.10.1 / build 74 — 2026-11-10

The owner explicitly approved merging the calendar connection repairs into main,
deleting the merged working branches and releasing the app. Branch inspection
found only fix/calendar-connection in the app and VPS backend; HA has only main.
Fetched and integrated main into both repair branches; no conflicts or additional
source updates. All task work/tags are synchronized before the release tag.

This patch adds work-calendar to the existing authenticated WebSocket route list,
so existing pending calendar color saves deliver instead of falling back to a
missing HTTP endpoint on foregrounding. No pending changes or caches are cleared,
and no send-error messages are suppressed. The backend isolates calendar read
exceptions from the mandatory household snapshot, logging a safe error and
providing empty markers/default color until its stored data becomes readable.
This preserves core app startup and updates while calendar data is unavailable;
it does not guarantee against unrelated network/database failures or stalled SQL.
The backend repair was already deployed from 1439d90 and is not redeployed or
migrated for this release. No HA changes or additional setup are needed.

Focused validation on release source: affected Dart analysis clean; all three
app_connection_test cases passed, including token renewal, slow AI isolation and
real Dart-to-PHP traffic with a queued calendar color save plus two foreground
reconnections. Four backend app WebSocket checks (three calendar-failure/recovery
cases and normal bootstrap/bidirectional updates), plus PHP work_calendar and
data_socket fixtures passed against disposable data. No full app/tooling suites
were run. No dependency or encryption-related change; retain existing accurate
export declarations and France distribution/tester restrictions.

### Android delivery

[Android build 42740740504](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42740740504)
succeeded from immutable `v2.10.1` source
`ad45604e9c2df8cfa9bdcc3b050e4ffe4a404b97`.
[Download 2.10.1 build 74](https://drive.google.com/file/d/1t77Iuvn0u7cvjTbZwrsP9wcCO_nkgmvh/view).

- APK: `CoffeyTableRecipes-2.10.1-build74.apk`, 71,874,201 bytes.
- SHA-256: `ee91cb7827eeec7fd8cf4505b23d43d28b537b7f76875e518e6943a7ca3f3b8c`.
- Original certificate SHA-256: `f8de933f14b9bb4b3191a94aedc8637972c5ab224565f6abd7808f8038d12097`.
- Workflow and independent checks verified signature, package, version/build,
  source/checksum, non-debuggable status and hosted app links against the actual
  APK certificate. Independent 16 KiB alignment passed; workflow also checked
  Kotlin classes required by native timer preferences.
- The pinned-folder publisher uploaded the APK, downloaded and verified its
  SHA-256, then sent the informational Android notification without a link/click
  action. Only the precisely named older `CoffeyTableRecipes-2.10.0-build73.apk`
  was moved to Drive trash afterward. All other files and sharing were preserved.

### Signed iOS delivery

[Signed iOS build/upload 42740743094](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42740743094)
succeeded on its first attempt for exact release source and build 74. The
signed-package receipt verifies the app, TimerWidget and ShareExtension signatures
and App Store profiles, matching versions/builds/source, production APNs and
app-group/associated-domain entitlements. The hosted iOS association passed
against the actual exported signed app identity. All targets retain accurate
no-non-exempt-encryption declarations. Existing France restrictions remain;
no testers, groups or territories were added.

Exported IPA SHA-256:
`d598897b47b8631a26aff6993308a8cffdf4a0fcde7bde4b3eba563da4fe3130`.
Upload to App Store Connect was confirmed. The existing upload mode does not
publish an IPA artifact; successful logs and the extracted verification receipt
are retained outside Git. Apple processing/internal-access verification is running
in [status check 42743320852](https://github.com/agawlbb/coffey-table-recipes/actions/runs/42743320852).


Apple verification confirmed build `6b2f88de-60a3-4188-aed0-755bb360f163` is VALID,
IN_BETA_TESTING, declares no non-exempt encryption and is available to the existing
Family testers internal group. No retry, duplicate upload, or tester/group/territory
change was needed for this release.

### Integration, cleanup and limits

The app and backend repair branches were fast-forwarded into their canonical main
branches after fresh remote checks and the focused validations recorded above.
Backend main `486b10b` matches the already deployed repair code from `1439d90`;
its merged task branch was then removed locally and remotely. HA remained clean
on main `59fefbf`, with no source or installation change required.

The app working branch is removed locally and remotely after this delivery record
is integrated and its exact head/merged ancestry is verified. The immutable tag
remains at `ad45604`; the later main commit records delivery only. All three
canonical main checkouts, GitHub main heads, local/remote branch inventories and
tags are checked before reporting completion. Accepted detached task worktrees
and unique recovery evidence are retained. No unmerged work was discarded.

Release artifacts and verification logs/reports remain outside Git under
`/home/debian/projects/.release-tools/release-2.10.1/`. No credentials, private
configuration or generated packages were committed. No web build/publication,
new backend setup, HA/Core/OS upgrade or full app/tooling suite was run. The
foreground repair was exercised with real Dart-to-PHP fixtures; physical-device
UI acceptance and OS link opening remain untested. Hosted Android/iOS link
associations were checked against the actual signed release identities.

## 2.10.2 / build 76 — 2026-11-12

The owner approved merging the dish-name repair, deleting working branches and
releasing Android/iOS. Inspection found only `fix/meal-planner-dish-names` in the
app and only `main` in the backend. Both repositories' task heads and local tags
were synchronized with GitHub before tagging. Main was fetched and integrated
into the repair branch without source changes; focused analysis and all 32 tests
across `meal_planner_test.dart`, `meal_plan_dish_title_test.dart`, and
`meal_planner_drag_stop_test.dart` passed. No full test suite was run.

This patch restores visible dish names beneath recipe photos in the meal planner.
The changelog and version were committed before immutable tag `v2.10.2`, source
`2553e986e0f0a7bed98977f126b7fa3069dd2855`. Build 76 upgrades test build 75.
Backend main remains `486b10b7557031c7cc21af89bc6cced8586daa6d`; no backend
source, database or deployment change is needed. No encryption-related change;
existing no-non-exempt-encryption declarations and France restrictions remain.
No distribution territories, testers or groups were changed.

### Android delivery

Built locally inside the VM development container from the immutable release
source, using the existing private Firebase configuration and original signing key.
[Download Android 2.10.2 build 76](https://drive.google.com/file/d/1ha-3DkTerfzJkmk7YbNtMqBOeFH_u3ow/view).

- APK: `CoffeyTableRecipes-2.10.2-build76.apk`.
- SHA-256: `f73dd36f419cbfeef12c4d227533fca80f59281fa0986e2ab25ef76ceae776d4`.
- Certificate SHA-256: `f8de933f14b9bb4b3191a94aedc8637972c5ab224565f6abd7808f8038d12097`.
- Signature, package/version/source, non-debuggable status, 16 KiB ZIP alignment,
  required Kotlin classes for native timer preferences and hosted app links passed.
- `tool/publish-android.py` uploaded to the existing pinned recipe app folder and
  downloaded/verified SHA-256 before sending the informational Android notification.
  It reported `removed=[]`; no older matching release was visible at publication.
  Final listing contains the new release and the unrelated NEGA APK.

### iOS delivery

Signed build/upload run:
[43255613225](https://github.com/agawlbb/coffey-table-recipes/actions/runs/43255613225),
using release tag `v2.10.2`, build 76, succeeded. The signed receipt verifies the
app, TimerWidget and ShareExtension signatures and App Store profiles, matching
release source/version/build, production APNs, app-group/associated-domain
entitlements and hosted iOS association against the actual signed app identity.
All three targets retain accurate no-non-exempt-encryption declarations.

Exported IPA SHA-256:
`78effd439ab9a5be0c8e0afa61a0e3746e3ce80128688510e068bd40baf98dab`.
Upload succeeded; this workflow mode retains no downloadable IPA artifact.
Successful logs and the extracted verification receipt are saved outside Git.
The [combined-query status checker](https://github.com/agawlbb/coffey-table-recipes/actions/runs/43259823333)
timed out: Apple's combined build query returned `VALID` and the correct encryption
declaration but omitted beta-detail/group relationships. Direct read-only API
checks subsequently verified build `29725d6f-2968-4db1-b8f7-8ce4ceb56297` is
`VALID`, `IN_BETA_TESTING`, unexpired and declares no non-exempt encryption.
Its direct beta-detail relationship confirms the internal state; the existing
Family testers group's builds endpoint contains this exact build. That internal
group already has access to all builds. No group assignment, tester invitation or
territory change was required. These direct responses and the asserted delivery
receipt are saved outside Git; the timed-out checker is not reported as passing.

### Integration, cleanup and limits

The approved fix and release preparation were fast-forwarded into main before
tagging. The later delivery documentation is committed on the same task branch,
then merged to main; the merged working branch is removed locally and remotely.
App/backend main heads and clean working trees are checked against GitHub at
handback. The immutable release tag remains on `2553e98`.

Artifacts and verification receipts remain outside Git under
`build/android-delivery/`. No private configuration, signing material or generated
packages were committed. No web build/publication, backend deployment, database
change, new testers or full app/tooling test suites were performed. The iOS
workflow's existing analysis step also passed. Hosted Android/iOS recipe-link
associations were checked against actual signed identities. `adb devices -l`
found no connected device; native installation, visual acceptance and OS link
opening remain physical-device checks. No further deployment is needed for this
source change.


## 2.10.3 / build 77 — 2026-11-17

Owner-requested Android and iOS release of the endpoint migration. App and VPS
backend main checkouts were clean and matched fetched GitHub heads. Since
2.10.2, the only application change is the move of HTTP API, WebSocket/native
timer connections and managed image destinations to `coffeybean.com/ctr`.
Public recipe-sharing links and native associated domains remain unchanged.
The production storage namespace is retained to preserve offline data/outbox.

Changed Dart files were formatted; focused analysis and all 22 tests in
`test/api_test.dart` passed before release preparation. No full suite was run.
Read-only live checks returned health JSON 200, image JPEG 200 and a valid
WebSocket 101 handshake. HTTP GET `/ctr/api/v1/me` returns an API JSON 404;
authenticated account operations were not exercised. Android hosted association
preflight passed; actual artifact identity checks and delivery follow below.

Version/changelog are committed before immutable `v2.10.3`. Android builds on
VM-laptop; signed iOS builds/uploads on the existing macOS runner. No backend
source/deployment, database, web build/publication, dependency or encryption
change is included. Existing exempt-encryption declarations and France exclusion
remain; no tester, group or territory settings are changed.


### Android delivery

Built on VM-laptop from immutable `v2.10.3`, source
`b88d7aa72a7898517f13a474d3ee9327249e6a01`, with the existing private Firebase
configuration and original signing key.
[Download Android 2.10.3 build 77](https://drive.google.com/file/d/1fh9XG_atGhys4EbNfAN_CT_trTkQJmeU/view).

- APK: `CoffeyTableRecipes-2.10.3-build77.apk`, 71,874,201 bytes.
- SHA-256: `eecf3ef367737aa1351aa0aa2f6d8d1df3e218d4f135291d1e30c10119c89419`.
- Certificate SHA-256: `f8de933f14b9bb4b3191a94aedc8637972c5ab224565f6abd7808f8038d12097`.
- Signature, package/version/source, non-debuggable status, 16 KiB ZIP alignment,
  native timer Kotlin classes and compiled HTTP/native WebSocket URLs verified.
- `tool/verify-app-links.py --fingerprint` passed using the actual APK certificate.
- `tool/publish-android.py` uploaded to the pinned recipe app Drive folder,
  downloaded and verified SHA-256, then sent the informational Android release
  notification. Its receipt reports `removed=[]`; no older matching release APK
  was visible. Final listing contains this release and the unrelated NEGA APK.

No connected device was available (`adb devices -l`); installed-app cold/warm
link opening and physical-device acceptance were not performed. Android build,
signing, publication and verification receipts are in ignored
`build/release-2.10.3/`; credentials and packages remain outside Git.


### iOS delivery

Signed iOS build/upload run
[44194785449](https://github.com/agawlbb/coffey-table-recipes/actions/runs/44194785449)
succeeded from immutable `v2.10.3`, build 77. Its exported signed receipt matches
release source `b88d7aa72a7898517f13a474d3ee9327249e6a01` and verifies Runner,
TimerWidget and ShareExtension signatures, App Store Connect profiles, version
and build, accurate exempt-encryption declarations, production APNs and App Group
entitlements. Hosted AASA passed against the actual signed app identity and
associated domain. IPA SHA-256:
`cf5a47ded1ba4fd3ce1c761606957033b2b9512c0bf65f98e0cb24a2fb329888`.
Archive succeeded at 23:12:36 UTC, export at 23:15:53 UTC and upload at 23:20:19 UTC
on November 17. Upload mode retains no downloadable IPA artifact.

Direct read-only App Store Connect queries verified build
`4c284962-d9cf-46da-a150-89ac368b2361`: processing `VALID`, unexpired,
`usesNonExemptEncryption=false`, internal state `IN_BETA_TESTING`. The existing
Family testers group's direct builds endpoint contains this exact build; the
group already has access to all builds. No tester, group or territory changes
were needed; the France exclusion remains in effect. Signed receipt, successful
run log and asserted TestFlight report are saved in ignored
`build/release-2.10.3/`. No additional build or upload was dispatched.

### Completion and limits

Android Drive checksum/signature delivery and internal TestFlight delivery are
finished and verified. The workflow's existing Flutter analysis also passed.
No full app/tooling suite, web build/publication, backend deployment, database
change or physical-device test was performed. Native domain associations were
verified against the actual signed package identities; installed-device cold/warm
link resolution, native timer operation and authenticated end-to-end use remain
unperformed device checks. No further deployment or app build is needed for this
release. Final release verification documentation is committed and pushed to main;
the immutable tag continues to reference the release source above.


## 2.10.4 / build 78 — 2026-11-17

Owner explicitly authorized backend/association deployment, Home Assistant update,
and corrected Android/iOS release to complete the hostname migration. Release
source includes app `4934210`; backend `a016376` and HA `071b76b` were committed
and pushed before deployment. Ten affected backend files were checked against
expected prior/current hashes, transferred from VM-laptop and verified against
committed source after restart. Backend is healthy, CpuShares=1024 and cpu.max
is unlimited. No database/schema, credentials or runtime-image change was made.

VPS configuration `3ef667c` adds only the two apex association routes, preserving
other site handlers and the transitional subdomain. Candidate Caddy config was
validated, the exact old live hash checked, then installed and gracefully reloaded.
Both root association checks passed. Recipe page, health, recipe image, branding
asset and HA auth-config returned HTTPS 200; rendered recipe contains the new
canonical URL and no `ctr.coffeybean.com` reference.

Prior focused validation remains applicable: changed Dart analysis, 30 Flutter
tests, six iOS and three Android association tooling checks, 34 backend HTTP
assertions plus category/media fixtures, four selected data/AI WebSocket scenarios,
and two HA transport scenarios passed. No full suite was run. No dependency,
encryption or signing-identity change; retain exempt-encryption declarations and
France exclusion. New Android/iOS packages and delivery verification follow below.


### Home Assistant and iOS delivery

Marketplace/HACS installed the corrected main source `071b76b`. All 16 component
files were read through File editor and exactly matched the canonical checkout.
The validating restart returned CTR to `loaded`; existing Google Keep, iCloud,
work-calendar and interval settings were retained. Filtered system logs contained
no CTR entries after restart. Canonical WebSocket upgrade returned 101. Deployment
records are backend `293eba6`, HA `791fb39` and VPS `2a42109`.

Signed iOS run
[44202080929](https://github.com/agawlbb/coffey-table-recipes/actions/runs/44202080929)
succeeded in 19m16s. Actual exported Runner, TimerWidget and ShareExtension match
2.10.4/build 78 and source `6533a1c6c05573d9e91d8e27fc4fda4d9274dc4e`;
strict signatures, App Store profiles, production APNs, App Groups, encryption
declarations and hosted AASA against signed `applinks:coffeybean.com` passed.
IPA SHA-256:
`f1e25361c02396f2429fb77f4d929d564ec4e0d6ebeb2a56eb8b23e4cb479e50`.
Archive succeeded November 17 at 23:57:58 UTC; export November 18 at 00:01:01 UTC;
upload November 18 at 00:04:21 UTC. No downloadable IPA artifact is published.

Direct read-only Apple queries verified build `b19ed6fe-22e3-4529-9c8c-a0b69aaa6452`
as `VALID`, unexpired, `usesNonExemptEncryption=false`, `IN_BETA_TESTING`, with
this exact build in the existing Family testers group's builds endpoint. No
new testers, group settings or territories were changed; France stays excluded.
The full log, signed receipt and asserted TestFlight delivery report are in
ignored `build/release-2.10.4/`.


### Android package and remaining Drive obstacle

Android was built on VM-laptop from immutable `v2.10.4`, source
`6533a1c6c05573d9e91d8e27fc4fda4d9274dc4e`, with existing private Firebase config
and original signing identity. Signed APK:
`build/release-2.10.4/CoffeyTableRecipes-2.10.4-build78.apk`, 71,874,201 bytes.
SHA-256: `921a0e4de7c96d450c460ed1ca4bce530654f607f3836ae2d4878859fbf7bf70`.
Certificate SHA-256:
`f8de933f14b9bb4b3191a94aedc8637972c5ab224565f6abd7808f8038d12097`.
Signature, version/build/package/source, non-debuggable status, 16 KiB ZIP
alignment, native timer Kotlin classes, compiled HTTP/native WebSocket URLs,
and native manifest `coffeybean.com` + `/ctr/recipes/` passed. Hosted Android
association verification passed against the actual signing certificate.

Drive publication is NOT complete. The standard publisher's upload timed out at
600 seconds. Bounded immutable retries then returned Google HTTP 403
`rateLimitExceeded`: Drive API project `202264815644`, `defaultPerMinutePerProject`
Queries / previous Requests-per-minute quota (840000). After more than five
minutes without Drive calls, a folder listing succeeded, but another unchanged
APK upload failed with the same quota. A final single-large-chunk, slower-paced
attempt also failed on the initial listing. No new Drive release file was visible
in successful post-failure listings. Existing 2.10.3/build 77 and the unrelated
NEGA APK remained; no release notification or old-file cleanup occurred.
The APK remains available locally for direct delivery. No credentials, Drive
permissions, folders, sharing settings or quota settings were changed.

Logs and verification reports remain in ignored `build/release-2.10.4/`.
The optional Google Drive connector was discovered but is not confirmed connected;
it was not used. Resume the existing publisher with the verified APK/hash once
Drive permits uploads, then verify the downloaded hash before notification/cleanup.
No additional app build is needed. Do not report Android Drive delivery complete
until that receipt succeeds.

### Verification limits and DNS retirement

Backend and HA deployments and internal TestFlight delivery are finished and
verified; Android Drive upload remains the exact external obstacle above.
Both native association documents were checked against actual signed identities.
`adb devices -l` found no device, so installed-device cold/warm link opening,
visual acceptance and physical-device timer behavior were not exercised.
No full app/tooling suite, web build, DNS change or production test-data mutation
was performed. Install 2.10.4/build 78 on all devices before retiring the alias;
old `ctr.coffeybean.com` shared links/bookmarks still need its DNS entry to resolve.
No further backend deployment or app build is needed; only Android publication is
pending. The immutable tag remains on the release source; final records are pushed
on main and all four repositories have clean synchronized default checkouts.


## 2.11.0 / build 79 — 2026-11-18

Owner requested the app release and verification of the current Apple SDK.
Immutable tag `v2.11.0` points to source
`7e787810d3e7092f7cd23f280cb3543ea8e560bc`, committed and pushed before builds.
This release adds the native Siri shopping action and today/tomorrow dinner
actions, with `CTR` as the app-name synonym and the agreed optional words.
Actions use the existing CTR identity and backend, without iCloud or HA.

Signed iOS run
[44365081082](https://github.com/agawlbb/coffey-table-recipes/actions/runs/44365081082)
succeeded. Logs confirm Xcode 27.0 (27A266a) and iPhoneOS27.0.sdk. The native
Siri sources compiled and App Intents metadata/training generation completed.
Actual exported Runner, TimerWidget and ShareExtension match 2.11.0/build 79
and the tagged source. Strict signatures, App Store profiles, production APNs,
App Groups, encryption declarations and hosted AASA against the signed app
passed. IPA SHA-256:
`c33f35f1aa0db6f3c6b5bddc97b58ec5b8b3640fc447301a15af148f46705cc4`.
The previous 2.10.4 build also used Xcode 27/iOS 27; this release explicitly
verifies the SDK in its own build log. No minimum-iOS-version increase was made.

Direct read-only Apple queries verified build
`cfd3ef67-5d0d-4f2d-a88d-1a1f395ab685` as VALID, unexpired,
usesNonExemptEncryption=false and IN_BETA_TESTING. This exact build was present
in the existing Family testers group. No tester, territory or signing-identity
settings changed; retain the existing France exclusion.

Android was built on VM-laptop with the existing private configuration and
original signing identity. Package/version/build/source, signature,
non-debuggable status, 16 KiB ZIP alignment, native timer Kotlin classes,
compiled endpoint URLs and hosted Android app links passed. APK:
`CoffeyTableRecipes-2.11.0-build79.apk`, 71,874,201 bytes. SHA-256:
`8ecc5d2d44e5ac474415b2f78a20187fca4748fd171f9ce01727d43c77c3d0e2`.
Signing certificate SHA-256:
`f8de933f14b9bb4b3191a94aedc8637972c5ab224565f6abd7808f8038d12097`.

[Android delivery](https://drive.google.com/file/d/1r_PYlxd5Cbf6G1obyYV5DpvU8VZ3IIjo/view)
was downloaded and its SHA-256 matched. The informational Android release
notification was sent after verification; no older release APKs were present
for removal. The prior Google Drive quota blocker did not recur.

Build logs, signature and delivery receipts remain in ignored
`build/release-2.11.0/`. Flutter analysis passed in the existing iOS workflow;
no complete test suite or native XCTest run was performed. Siri phrase
recognition, dictated input, locked/background execution and Apple Watch
invocation still need checks on the owner’s devices. Installed-app OS link
resolution was not exercised during this release; hosted associations were
verified against the actual signed packages. No backend, HA, database or web
deployment was performed. This later documentation commit does not move the
immutable source tag.


## 2.11.1 / build 80 — 2026-11-18 — iOS only

Owner explicitly requested the Siri startup correction for iOS only.
Immutable tag `v2.11.1` points to source
`e02786bcabc2182192eb2b8e594e62446dc04928`.
No Android build, upload, notification or cleanup was performed.

The correction provides native Firebase options from the same private build
configuration as Flutter, awaits the initial restored auth state, and returns
actionable spoken request errors. A focused exported-package check rejects
missing, incomplete or mismatched native configuration without printing its
values. Two configuration regressions and two package-check tests passed;
no full suite or native XCTest run was performed.

The first attempt stopped before upload on an optional bundle-ID compiler
error. The final source unwraps the bundle identity before configuring Firebase.
Signed run
[44374337465](https://github.com/agawlbb/coffey-table-recipes/actions/runs/44374337465)
succeeded using Xcode 27.0 and iPhoneOS27.0.sdk. The actual exported Runner,
TimerWidget and ShareExtension all match 2.11.1/build 80 and the tagged source.
Strict signatures, App Store profiles, App Groups, production APNs,
exempt-encryption declarations and the hosted AASA against signed app
entitlements passed. The actual exported main app's native Siri Firebase
settings matched the private build input. IPA SHA-256:
`953bc8d1fd8c92ea940ce21fa9a367ee0ab3d543fd31a22da918626bcfa93f1f`.

Direct read-only Apple queries verified build
`bcbcf9e0-7bd3-4708-b082-5378c1785afe` as VALID, unexpired,
usesNonExemptEncryption=false and IN_BETA_TESTING, with this exact build present
in the existing Family testers group. No tester, territory or signing-identity
settings changed; retain the existing France exclusion.

Build logs and signed-package/TestFlight receipts remain in ignored
`build/release-2.11.1/`. Siri recognition, actual cold/background execution
and Apple Watch behavior still require testing on the owner's devices; package
verification and successful upload do not prove those runtime outcomes.
Installed-app OS link resolution was not exercised; the hosted association was
verified against the signed package. No server, HA, database or web deployment
was performed. This later validation commit does not move the immutable tag.


## 2.11.2 / build 81 — 2026-11-18 — iOS only

Owner explicitly requested iOS-only delivery of the Siri progress-frame fix.
Immutable tag `v2.11.2` points to
`8e4c0cc432f7b166e30a263418b466dac203a75b`.
The native request loop now waits through normal account-job progress,
snapshots and heartbeat replies before accepting a matching final response.
The real account-job bridge was exercised locally with an isolated worker
fixture and emitted progress followed by the final response. Swift syntax
checks passed. Native XCTest cases cover repeated progress, final data,
connection loss and invalid results; they remain unrun. No full suite was run.

Signed run
[44382621847](https://github.com/agawlbb/coffey-table-recipes/actions/runs/44382621847)
succeeded with Xcode 27.0 and iPhoneOS27.0.sdk. The actual exported Runner,
TimerWidget and ShareExtension match 2.11.2/build 81 and the tagged source.
Strict signatures, App Store profiles, App Groups, production APNs,
exempt-encryption declarations and hosted AASA against the signed app passed.
The exported native Siri Firebase configuration matched the private build input.
IPA SHA-256:
`e3eb47e00d6da5b009e75698aff973245578850d1fa9681c079c133dd9e3babf`.

Direct read-only Apple queries verified build
`96d0178c-b95c-4602-b1a1-00d3f73779ed` as VALID, unexpired,
usesNonExemptEncryption=false and IN_BETA_TESTING. The exact build was present
in the existing Family testers group. No tester, territory or signing-identity
settings changed; retain the existing France exclusion.

Logs and signed-package/TestFlight receipts remain in ignored
`build/release-2.11.2/`. Siri recognition, actual shopping/dinner replies and
Watch/background behavior still require device validation. Installed-app OS
link resolution was not exercised; hosted association verification passed
against the signed package. No Android build, upload, notification or cleanup
was performed. No server, HA, database or web deployment was performed.
This later documentation commit does not move the immutable release tag.


## Cooking-session recovery release 2.12.1 (83) — December 8, 2026

Owner requested the startup cooking-session error fix and release. Existing-session
actions confirmed missing or ended by the server are retired durably, including
matching native notification actions, without the generic saved/retry warning.
Other sessions, new-session creation, unrelated data and recoverable failures are
preserved. No backend, database, HA or web changes are required.

Focused validation: eight new SQLite-backed retirement/restart/recovery cases,
37 existing SQLite/cooking/native-timer/healthy-connection cases, Dart formatting
and affected-file analysis passed. The first run exposed three incorrect fake
server expectations in the new tests; the fixtures were corrected to distinguish
delivery from pushed server state, and all eight new cases then passed. No full
suite ran. Release source `37b9e4a9f511ee0a82438805ff80405442aa491b` is committed,
pushed and tagged `v2.12.1`.

Android built locally on VM-laptop and retains the existing signing identity.
Package/version/build, non-debuggable status, JNI timer classes, compiled backend
endpoint and native recipe-link filters passed. The APK is 71,874,201 bytes,
SHA-256 `372c5672ff38e91ca5ce3d393d10d68e1924a026199c42e2926fb5e98987c6ec`.
Actual certificate fingerprint
`f8de933f14b9bb4b3191a94aedc8637972c5ab224565f6abd7808f8038d12097` matches
the domain-root association; 16 KiB alignment passed.
[Android Drive delivery](https://drive.google.com/file/d/1cUZdgfLLXGhG_bFBWhv8rz1hMQOHwNwq/view)
was downloaded and its checksum matched. The informational notification was sent
without a link/click action; only the older release APK
`CoffeyTableRecipes-2.12.0-build82.apk` was trashed. Unrelated files were preserved.
Local packages and disposable compiler/test/Gradle output have been removed.

[Signed iOS run](https://github.com/agawlbb/coffey-table-recipes/actions/runs/48066073367)
succeeded on standard `xcode-27`. Main app, TimerWidget and ShareExtension match
the release source and 2.12.1/build 83. Strict signatures, App Store profiles,
App Groups, production APNs, native Siri Firebase configuration and the domain-root
iOS association against signed entitlements passed. Encryption declarations remain
false; no cryptographic dependencies or distribution audience/settings changed,
preserving the existing France exclusion. IPA SHA-256:
`a69e37c8b0247d974cd3fab609a7450044b41b5f2dc8c836d3c6b87a1fb1dfa6`.
Upload and signing-credential cleanup succeeded; the workflow has zero artifacts.
Read-only Apple verification confirms build
`4150151c-84e4-4059-87f2-b6a0309d1cfe` is VALID, unexpired,
usesNonExemptEncryption=false and IN_BETA_TESTING, with auto-notify enabled and
membership in the existing Family testers internal group. No tester invitations,
audience or distribution settings were changed. Android and iOS delivery are
finished and verified; no deployment or app build remains pending.

No backend, HA, database or retired-web deployment was performed. Physical-device
startup, native alarms and OS-level recipe-link opening were not exercised; hosted
associations were checked against the actual signed packages.

Cleanup verified: local APKs, task Gradle/compiler/test caches, downloaded raw
logs/status files and the temporary 12 GiB filesystem/backing file
`.cooking-release.ext4` are absent. Both mount namespaces and the temporary device
node are cleared; the build directory is empty. Installed dependencies, permanent
credentials and unrelated work are preserved. VM free space is 91 GiB; no task
artifact is retained. No VPS staging or runtime change was made.

## Event-driven release 2.12.0 (82) — December 8, 2026

App source/tag: `d7e1a1c1fc5c7904b3d5d8c4c6d412a3276e0e68` / `v2.12.0`.
Backend deployment uses that source; HA 0.4.4 includes availability corrections
through `a11972b`. Their deployment records describe live source verification
and preserved configuration.

Android package/version/build and the retained signing certificate were verified.
APK SHA-256 `7680ff73d626a9f7345f842f598fb8b9ce63a339233faf66c9589ee4053822c7`
matched the downloaded [Drive upload](https://drive.google.com/file/d/1VzhhlolPOBoXcYb33xOcndxOB2dVRT4f/view).
The informational release notification succeeded; only the older release APK
`CoffeyTableRecipes-2.11.0-build79.apk` was trashed. Unrelated files were preserved.
Domain-root assetlinks passed against the actual certificate fingerprint.

[Signed iOS workflow](https://github.com/agawlbb/coffey-table-recipes/actions/runs/47958762278)
succeeded on standard `xcode-27`. The app and both extensions passed App Store
signature/profile, package identity, version/build and encryption-declaration
checks. Production APNs and the domain-root iOS recipe association were verified
against the exported app's signed entitlements. IPA SHA-256:
`f4521682f752cba433f0b6c9cf055e6b574aabf43659621a214b38e9ffa6396f`.
Apple build `9873fa3f-7936-4e24-bc00-a9bf28e52426` is VALID, not expired,
non-exempt encryption false, `IN_BETA_TESTING`, auto-notify enabled, and available
to the existing Family testers internal group. Tester audience was unchanged.
Workflow artifacts were empty and signing-keychain/credential cleanup passed.

Focused validation covered 52 Dart tests, affected Dart analysis, 21 HA lifecycle/
calendar/Keep tests, 30 HA transport/adapter tests, 40 distinct backend WebSocket
cases, and the affected worker/cooking/photo/extraction PHP fixtures. No complete
test suite ran. Extracted-text timeout, photo original preservation and cooking
deadline-only expiry were exercised. No Android device was connected; OS-level
recipe-link resolution and physical lock-screen alarm/extension behavior remain
manual acceptance checks. No live recipe/shopping test mutation was made.

Cleanup verified: the VM task filesystem/backing file, test environments, local
APK, image export, task builder cache, raw verification logs and staging are gone.
The shared VM builder is stopped with its prior cache restored. Both VPS staging
paths and the superseded runtime are absent; active runtime and installed
dependencies remain. VM free disk is 93 GiB; no disposable task artifact remains.

## Timer controls and synchronization release 2.13.0 (85) — December 9, 2026

Both platform packages use source 8174269, tag v2.13.0. The successful iOS
retry checked out that source, confirmed by the signed-package verification
report (the run metadata retains its original ecdf085 trigger). The visible changes are repeated Add
Time while running, Silence at expiry, and a separate extra countdown started
only when selected, with quiet native notification controls. Existing session
expiry remains unchanged. See docs/timer-sync-repair.md for behavior, recovery,
verification and the locked-device limitation.

Focused validation passed the affected PHP cooking-session fixtures, including
delayed additions retaining their chosen deadline, repeated additions, Silence,
extra timers, replay, account/device access and existing expiry. The five selected
Dart timer/cooking/retirement files passed across the focused runs; affected Dart
formatting/analysis passed. New cases cover acknowledgment before a socket
snapshot, offline Silence followed by extra time, and missing native records.
Obsolete one-use assertions were corrected. No complete test suite ran. Dart
native method-channel fakes do not exercise real AlarmKit or locked push delivery.

Final backend CookingSessions.php SHA-256
027cbd54ac89305c142728d7524c5cb4fce743c49ccb67695decbd676baeef41
matches installed source; public health is OK. Only CTR was restarted. Existing
runtime, configuration, credentials and data were preserved; no schema,
dependency/image build or VPS staging was needed.

Android package/version/build, non-debuggable status, manifest timer classes,
native control payloads, compiled backend endpoint and retained signing identity
were verified. APK size: 71,890,585 bytes. SHA-256:
55051cf8c1ffdd221c304b8d5092f92432fc75282ece909a5c0a5c283c96605e.
The downloaded [Drive APK](https://drive.google.com/file/d/1-yHn6s1nq8y-Fxlv3CPO2fZ-HplH-jdN/view)
matched. The informational notification succeeded, and only
CoffeyTableRecipes-2.12.1-build83.apk was trashed. Domain-root Android assetlinks
passed against the actual released APK certificate. No Android device was
connected, so OS link resolution remains a manual check.

[Signed iOS workflow](https://github.com/agawlbb/coffey-table-recipes/actions/runs/48192898844)
succeeded on its second attempt using standard xcode-27. The app and both
extensions passed strict signatures, App Store profiles, version/build,
encryption declaration and bundle-identity checks. Native Firebase configuration,
production APNs and the domain-root iOS recipe association matched the actual
exported app and signed entitlements. IPA SHA-256:
9e4a00a7d384eeb7c770a6187460bb0bc942d1b95a24cd22a0f1d13573c58e93.
Upload was submitted successfully at 00:44:45 UTC. Apple build
9acdf80b-8a69-478c-8862-273fd4ad03a3 is VALID, not expired, non-exempt
encryption false, IN_BETA_TESTING, auto-notify enabled, and available to the
existing Family testers group. Both GitHub status-check attempts in 48198847157 hit Apple API timeouts
(the first initially reported NOT_FOUND during processing). Direct VM API reads
then verified the version, internal-group flag, auto-notify and ready state.
The unchanged check-testflight.mjs evaluator returned ready=true against the
direct Apple response; no validation rule was relaxed. Tester audience and France
distribution restrictions were unchanged.

The superseded build 84 was cancelled, and App Store Connect confirmed no upload.
Build 85's first attempt completed unsigned compilation but timed out retrieving
the existing TimerWidget provisioning profile. Only the failed signing job was
retried, using the same standard runner and signing workflow. No manual identity
or profile changes were made. Temporary keychain/credential cleanup succeeded;
the successful upload workflow retained zero package artifacts.

Cleanup verified: the local APK, task compiler caches, 12 GiB build filesystem,
backing file, device node and both mount namespaces are clear. Original project
Gradle/Kotlin directories and installed dependencies remain. Build directory is
empty; temporary Flutter-cache link is absent. The task-started ADB server and
build daemons are stopped. VM free disk: 90 GiB. No local build artifact is
retained. Physical iPhone/iPad locked-device acceptance remains pending.
