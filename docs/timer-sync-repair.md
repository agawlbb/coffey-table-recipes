# Timer controls and synchronization repair — 2.13.0 (85)

Running cooking timers offer Cancel and Add Time. Each addition extends the
existing deadline by the preset extra duration, which remains available for
repeated use. At expiry, Silence cancels the alarm across joined devices.
Silence retains a separate extra-time offer, shown in CTR and a quiet native
notification. Selecting it starts a new countdown from the selection time and
retains the same preset for further additions. Cancel clears the offer. Existing
session expiry is unchanged and clears both timers and offers.

The existing timer endpoint, snapshots and pushes carry extra_offer_seconds
(default zero). Native actions use the existing durable operation queue, with
silence/start_extra commands and stable operation IDs. No new version scheme,
periodic reconciliation, session-expiry exception or user confirmation is added.
Canonical action responses are retained before optimistic changes are removed;
foreground native acknowledgment records confirmed revisions before clearing
the native action. Native reconciliation repairs missing future OS alarms even
when their server revision is unchanged, protects pending local actions, and
serializes batches. Cooking controls can also recover a missing native record from their shared timer state before applying Cancel, Silence or Add Time. Background iOS sending reuses restored Firebase identity and
the existing bounded WebSocket connection rather than a one-second setup poll.
Confirmed missing/ended sessions retire their native actions and alarms.

## Verification and limits

Focused PHP cooking-session fixtures cover repeated additions, delayed selection
of extra time, cancellation, Silence idempotency, account/device access and
existing expiry. Dart UI/outbox checks cover stage-specific controls, offline
Silence followed by an extra timer, acknowledgment without a socket snapshot,
original operation IDs, restart and recovery. Dart native method-channel fakes
do not execute AlarmKit, Android alarm delivery or real background pushes.

Physical iPhone/iPad acceptance is still required: start on either device, lock
the other, add time before expiry, Silence at expiry, wait while checking food,
start extra time from the quiet notification, and reopen both applications.
Repeat in both directions, using CTR and native controls. Confirm actual sound,
deadlines and displays, including a delayed/missed push.

## Stronger locked-device delivery investigation

Apple documents silent background pushes as discretionary and potentially
delayed. A notification service extension runs for eligible visible alert pushes
and can modify content; the documentation does not establish that it reliably
controls another app process's AlarmKit alarms while locked. Using it here also
requires shared alarm state and a separately signed extension. No physical Apple
device is attached to this Linux workspace to validate that path. Therefore this
candidate keeps the existing silent-push transport and does not ship an
unvalidated extension or claim guaranteed immediate remote silencing.

References:
- https://developer.apple.com/documentation/usernotifications/pushing-background-updates-to-your-app
- https://developer.apple.com/documentation/usernotifications/modifying-content-in-newly-delivered-notifications

## Candidate delivery

Source f1946aa introduced the repair. Final review added missing-native-record
recovery before delivery; the superseded iOS build 84 was cancelled before
publication. Candidate 2.13.0 build 85 includes that correction.

Affected Dart analysis and the timer/cooking/retirement files passed focused
validation, with the changed cases repeated only after relevant corrections.
The new behavior replaces obsolete one-use extension assertions. No complete
test suite ran. Platform build/signature/link checks and physical acceptance
are separate from these Dart method-channel and PHP fixture results.

Delayed Add Time delivery retains its originally selected deadline; it never
starts another countdown automatically after that deadline has elapsed.
Later-arriving timer edits still win, including Add Time after a cancellation.
Android extra countdowns use the selected timer tone even when their offer was
received from another device. These final backend/Android corrections do not
change the iOS candidate's Dart or Apple source.

The signed iOS retry and Android package both report source 8174269, tag
v2.13.0. Signature, package identity and hosted native-link checks passed.
Android delivery is checksum verified. iOS upload, VALID processing state,
non-exempt encryption false and availability to the existing internal Family
testers group are verified. Physical locked-device acceptance remains pending;
immediate silent-push delivery is not guaranteed.
