# Routine VPS source deployment

Run preparation, dependencies, selected tests and Git in VM-laptop's existing
checkout using `dev COMMAND...`, from the clean committed default branch.
Use VM-only test credentials. Deploy only when explicitly requested.
Run the commands below from `backend/` in this combined checkout.
From `dev bash`, use standard rsync and `ssh vps-admin` with the existing pairing.
Transfer prepared files only, preserving private settings, runtime state and
infrastructure. Never build images or install dependencies on the VPS.
Infrastructure, schema and access changes need their own requested scope.

Prepare the locked runtime dependencies in development:

    composer install --no-dev --prefer-dist --no-interaction

Run only the focused checks for the requested change. Do not run a full suite
automatically. Never use production data for development tests.
Routine deployment does not rebuild the PHP runtime or copy Compose/Caddy.
Do not use the old host-only deploy.py for this restricted-account path.

Validate Compose, stop only backend, transfer prepared code, then start it.
A failed transfer must be resolved before restarting; downtime is acceptable.
Private settings and persistent media/state are outside the code directory.

    ssh vps-admin 'sudo -n /usr/bin/docker compose --env-file /dev/null -f /opt/services/ctr-backend/compose.yaml config --quiet'
    ssh vps-admin 'sudo -n /usr/bin/docker compose --env-file /dev/null -f /opt/services/ctr-backend/compose.yaml stop backend'

    rsync -rlt --omit-dir-times --delete --exclude __pycache__ --exclude "*.pyc" --exclude ".env*" src/ vps-admin:/opt/services/ctr-backend/code/src/
    rsync -rlt --omit-dir-times --delete --exclude __pycache__ --exclude "*.pyc" --exclude ".env*" vendor/ vps-admin:/opt/services/ctr-backend/code/vendor/
    rsync -rlt --omit-dir-times --delete --exclude __pycache__ --exclude "*.pyc" --exclude ".env*" assets/ vps-admin:/opt/services/ctr-backend/code/assets/
    rsync -rlt --omit-dir-times --delete --exclude __pycache__ --exclude "*.pyc" --exclude ".env*" bin/ vps-admin:/opt/services/ctr-backend/code/bin/
    rsync -rlt --omit-dir-times --delete --exclude __pycache__ --exclude "*.pyc" --exclude ".env*" associations/ vps-admin:/opt/services/ctr-backend/code/associations/
    rsync -rlt --omit-dir-times bootstrap.php server.php ai-worker.php account-worker.php composer.lock vps-admin:/opt/services/ctr-backend/code/

    ssh vps-admin 'sudo -n /usr/bin/docker compose --env-file /dev/null -f /opt/services/ctr-backend/compose.yaml up -d --no-build --no-deps --wait --wait-timeout 120 backend'
    ssh vps-admin 'sudo -n /usr/bin/docker inspect --format {{.State.Status}} ctr-backend'
    ssh vps-admin 'sudo -n /usr/bin/docker logs --tail 60 ctr-backend'

Check https://coffeybean.com/ctr/health and affected read-only public behavior.
Authenticated account/shopping/timer checks must use authorized test identities;
never change live recipes or send notifications as an unsolicited smoke test.
The fixed source/state/private mounts and production CPU/memory policy are
unchanged. The service has no Docker healthcheck, so running is not a health claim.
Do not rerun migrations, image builds, media cutover, credential imports or Caddy
reloads for routine source deployment. Those need separate administration.
Source rollback repeats this procedure from canonical main, retaining current data.


## Public hostname migration

Source-generated share links and managed recipe/category/photo URLs now use
`https://coffeybean.com/ctr`; internal HTTP and WebSocket paths remain unchanged.
The existing proxy must continue stripping `/ctr` before forwarding. Public
branding assets use `/ctr/assets/email/`. `backend.caddy` is the retained legacy
subdomain configuration; do not replace the main site's configuration with it.

On an explicitly requested deployment, publish the updated backend source and
merge this app's association entries into the domain-root
`https://coffeybean.com/.well-known/assetlinks.json` and
`https://coffeybean.com/.well-known/apple-app-site-association`, preserving other
apps' entries. Serve HTTPS 200 JSON without redirects. The iOS association
component is `/ctr/recipes/*`; Android package and signing certificate are unchanged.
No Caddy configuration or production data was modified during source preparation.

The Flutter app must be rebuilt/released with its new associated domain and
recipe path. The separate Home Assistant integration must also be updated.
Keep the old DNS entry until deployment and client updates are verified; old
shared links/bookmarks require that entry even afterward.

Focused source validation: 34 HTTP fixture assertions, category-artwork and
media-migration fixtures, and four selected data/AI WebSocket scenarios passed
with disposable SQLite and fake AI providers. The page scenario checks canonical
URLs, image/branding URLs and the association route. No complete suite, live
mutations or deployment was run. Live `/ctr/recipes/12` returned 200 but still
contained the old hostname, and both new domain-root associations returned 404.


### Authorized deployment — November 17, 2026

Backend `a016376` is deployed. The ten changed source/association files were
checked against expected prior/current source before transfer and read-back
verified against VM hashes afterward. Root-owned code required sudo rsync;
file ownership and persistent data were preserved. Backend restart is healthy,
CpuShares=1024 and cpu.max=`max 100000`. No dependency/image/schema change.

VPS config `3ef667c` adds the two apex association routes to the existing root
site. Caddy candidate validation and exact-live-hash check passed before its
graceful reload, retaining unrelated handlers and the transitional hostname.
No other apps' association entries were present. Both root association checkers
passed; public page, image, branding, health and HA bootstrap returned 200.
The rendered recipe no longer contains the old hostname. No live data mutation,
DNS change, app build or full test suite was performed in this backend repository.
Corrected native app release is 2.10.4/build 78; its delivery and actual signed
association verification are tracked in the Flutter repository.

The ctr.coffeybean.com alias is retired. backend.caddy is intentionally a
comment-only placeholder: deploy.py can still install it, but it must not recreate
the old host. Active HTTP/WSS routes are maintained in vps_admin at
https://coffeybean.com/ctr and wss://coffeybean.com/ctr/shopping. No backend restart
or image build is needed for the hostname retirement itself.

### Database connection reduction — November 26, 2026

Deployed source commit `b403bc5` by copying only `server.php`,
`src/Runtime.php` and `src/CookingSessions.php`, then restarting the existing
backend with `--no-build`. All three live prior hashes matched `main` before
transfer and all three new hashes matched afterward. No staging bundle, image,
dependency installation, schema migration or production-data mutation.

SQL administration set `ctr_backend`@`%` to `MAX_USER_CONNECTIONS 11` (previously
uncapped). A fresh connection from the actual backend verified both
`CURRENT_USER() = ctr_backend@%` and session `max_user_connections = 11`.
The budget is documented in README: WebSocket + HTTP + four AI + four account
workers + one transient expiry-notification connection. This is the configured
peak requirement, not a claim of eleven observed concurrent requests. Live
observations showed one shared connection in use; existing client traffic kept
it active, so a zero-connection idle state was not established on production.
No global SQL limits/timeouts or other database accounts were changed.

Validation: PHP syntax for the three changed runtime files; 34 HTTP fixture
assertions; the cooking-session fixture including SQL-free unchanged sweeps and
lazy expiry; four WebSocket cases covering cooking broadcasts/automatic expiry,
timer account isolation/public read-only access and recipe-save replay. Wire
checks used the existing backend Python virtualenv and disposable SQLite.
No full test suite or throughput benchmark. HTTPS health and public recipe 12
returned 200, deployed logs showed a clean start, CpuShares remained 1024 and
cpu.max remained `max 100000`. Existing dependency environments were retained;
task-created Python bytecode was removed. No deployment staging or rollback
artifacts were created or retained.

A live public WebSocket also reauthenticated and read recipe 12 successfully
on the same socket after 66 seconds without sending messages. An initial probe
waited 81 seconds and hit the existing 70-second client timeout; correcting the
probe to stay below that timeout passed. This verifies read-only socket
continuity, not SQL idle release while other clients remain active.

### Website import recovery — December 7, 2026

Deployed source `ccfe196` by transferring only `src/RecipeImportService.php`
in place and restarting the existing container. Prior/live hashes were checked
for each correction; final SHA-256 is
`c09ccaabb7933e865fd7a2fe94c70bf22a6a30fd476bb5ba923d3a9c241f9565`.
Food & Wine challenges the VPS even with a browser user agent. Live web access
and recognition of completed page-open provenance let the exact reported URL
prepare a verified draft: seven ingredients, nine formatted steps, no questions.
No recipe save or database mutation occurred. All 23 focused website-import
checks and PHP syntax checks passed in development.

HTTPS health and both domain-root associations returned 200 JSON. Existing
private settings, all backend container settings and 14 unrelated running
containers were preserved. The live backend already used CpuShares=4096 and
uncapped `cpu.max`; no CPU/infrastructure setting was changed by this deployment.
Running status, zero restart-loop count/OOM events and source hash were verified.
No app/image build, dependency install, schema change, deployment staging or
rollback artifact. No deployment or app build remains pending for this repair.


### Event-driven runtime — December 8, 2026

Deployed backend source `d7e1a1c` with PHP 8.4.28 and inotify 3.0.1 as
`ctr-backend:event-driven-20261208`. Runtime manifest
`3735f3f5ecbafb8865f908dc1499e1bad16a3e164d79645b1d99b8a4b32e49fc`;
transfer SHA-256 `8fb6d749e3c3ad5a13ebb1f7aa82045ea9a877b2ff834d61390e5d1d9439cc9a`.
The prepared image passed isolated worker/photo checks at 256 MiB. All ten
installed source hashes match the release. Only CTR was replaced; fourteen
other running container IDs were unchanged. The installed Compose change was
image-only, retaining 4096 CPU shares, uncapped `cpu.max=max 100000`, 256 MiB
memory/no additional swap and PIDs 100. Runtime reports zero restarts/OOM;
public health and both domain-root app associations return HTTPS 200 JSON.
The container has no Docker healthcheck; health is established by the endpoint.

Worker output/file notifications replace idle scans. Photos retain one-per-second
pacing, and cooking sessions expire at their calculated deadlines. Forty distinct
loopback wire cases and focused worker, cooking, photo and extraction fixtures
passed. No full test suite or production recipe mutation was used for validation.
The transfer/Compose staging files and both tags on the unused previous runtime
were removed after verification. Local image-export/cache cleanup is part of the
combined app-release completion record.

## Timer control repair — December 9, 2026

Installed the single committed CookingSessions.php from source f1946aa using
VM-prepared source and the existing vps-admin pairing; restarted only CTR.
Installed SHA-256 matches the VM:
676700b501367cc9b32fa84221980ab6abe3734ef82d93df512096f1c7df9b29.
Public /ctr/health returns HTTPS 200 with status ok. Existing runtime image,
Compose, credentials, database and persistent state were preserved. Observed
resource settings remain 4096 CPU shares, cpu.max=max 100000, 256 MiB memory
and memory-plus-swap, PIDs 100, zero restarts and no OOM.

Local PHP syntax and isolated cooking-session fixtures passed. No production
recipe/timer mutation was used as a smoke test. The new Silence/extra-timer
behavior requires updated apps; locked-device delivery remains a physical
acceptance check. No VPS staging directory, dependency or image build was used.

The final delayed-delivery correction from 8174269 was then installed through
the same single-file procedure. Current installed SHA-256 is
027cbd54ac89305c142728d7524c5cb4fce743c49ccb67695decbd676baeef41;
the restarted service is healthy. This preserves the chosen deadline of a queued
addition and last-server-arrival behavior without replaying an elapsed alarm.
