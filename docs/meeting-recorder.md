# Meeting Recorder

Unattended meeting capture. While a call is in progress the machine records it; when the call
ends it transcribes the recording locally and leaves a Markdown transcript in `~/Meetings`.
Nothing is sent anywhere.

## Where it is declared

| Piece | Location |
|-------|----------|
| Module | `modules/home/services/meeting-recorder.nix` |
| Enabled in | `home.nix` (`services.meetingRecorder`) |
| Model weights | `packages/whisper-ggml-models.nix`, via `overlays/unstable-packages.nix` |
| Call detection | `modules/home/services/lib/video-call-active.nix` (shared, unmodified) |
| Audio prerequisite | `services.pipewire.pulse.enable` in `modules/system/audio.nix` |

## Why it does not use Meetily

[meetily.md](meetily.md) documents the app itself, which is the obvious tool for this and cannot
do it. Meetily's recording is reachable only from its GUI. Verified against the shipped binary:

- `meetily --help` prints nothing and exits 0 — there is no CLI.
- The tray has `Tray: Stopping recording...`, pause and resume, but no start.
- The only external IPC is `org.SingleInstance.DBus` `ExecuteCallback`, which forwards argv to
  the running instance to focus its window.

So no systemd unit can tell Meetily to record. Synthetic clicks through `ydotool` would mean
clicking blind at fixed coordinates inside a webview, which is not worth building on.

Meetily's audio import is not a route back in either, since this configuration keeps no audio
to import — see [Audio is not kept](#audio-is-not-kept).

## How it decides a meeting is happening

It reuses `lib/video-call-active.nix` unmodified, becoming that predicate's third consumer
alongside the keepalive and the screen-blank watchdog. That file's own header explains why an
active microphone *capture stream* is the right signal: it is app-agnostic (Zoom, Meet, Jitsi
and anything else), it distinguishes a call from passive video playback, and it excludes
PipeWire's permanently-running internal nodes structurally rather than by name.

Two properties come along for free:

- **The 2-hour idle cap.** A call left open in an empty room stops being recorded once there has
  been no keyboard or pointer input for two hours. Without that, a forgotten meeting would record
  until the disk filled.
- **One definition of "in a call".** A second, drifting copy of that logic would let the recorder
  and the keepalive disagree. The module must never grow its own.

## Units

Three units and two timers, following the shape of `video-call-keepalive.nix` for the same
reason: capturing needs a live process, deciding whether to capture does not.

| Unit | Role |
|------|------|
| `meeting-record-monitor.timer` | Fires every `interval` (15s) |
| `meeting-record-monitor.service` | Oneshot; starts or stops the recorder to match the call state |
| `meeting-record.service` | Holds the `ffmpeg` capture for the duration of the call |
| `meeting-transcribe.service` | Oneshot; drains the staging directory |
| `meeting-transcribe.timer` | Hourly backstop for audio a crash or reboot left behind |

Letting systemd own the recorder's lifetime is what makes the stop reliable: `systemctl --user
stop` tears down the control group, so `ffmpeg` cannot be orphaned holding a capture stream after
the call. That matters doubly here — an orphaned capture stream would make the detection
predicate see a call that is not happening.

The normal transcription trigger is `ExecStopPost` on the recorder, not the timer.

## Audio layout, and why the channels are split

Recording captures two sources into one stereo file: **your microphone on the left channel, the
far end on the right**, at 16 kHz signed 16-bit — exactly what Whisper wants.

The far end comes from the default sink's *monitor* source, the loopback of what the speakers are
playing. Both devices are resolved at the moment recording starts, never baked into the unit: the
default sink genuinely moves during normal use (connecting a Bluetooth headset switches it), and
recording the monitor of a sink that is not playing the call yields a silent far-end channel.

Each channel is then transcribed **separately** and the two results merged chronologically.

### Do not switch back to whisper's own diarization

`whisper-cli --diarize` looks like the obvious shortcut and gives wrong answers. It assigns a
speaker by comparing per-channel energy *within each segment it has already chosen*, so when
Whisper merges two speakers' consecutive utterances into one segment — which it readily does —
the louder or longer party wins the whole segment and the other's words are attributed to them.
Measured on a two-speaker fixture, both utterances came back as `(speaker 0)`.

The channel is ground truth. Splitting first means attribution is never inferred at all.

### VAD is not optional

Each channel is mostly silence by construction, since only one side talks at a time — and Whisper
*hallucinates over silence*. The same fixture produced an invented " Thank you." in a quiet
stretch of the far-end channel. Silero VAD (shipped in the model derivation) makes Whisper skip
the silence rather than inventing dialogue for it.

It also pays for the second pass: with VAD, transcribing both channels separately measured
*faster* than one stereo pass over the whole file (2.4s vs 3.3s on a 100s fixture), because the
silence is never decoded.

## Dictation and push-to-talk do not trigger it

The predicate fires on *any* microphone capture, which is what makes it work across Zoom, Meet
and Jitsi without special-casing — and is also why speech-to-text reads as a meeting unless
something says otherwise. Measured with no guard in place: with `whisper-dictate` running, the
predicate reported `call active (pw-cat)` and the recorder started 12 seconds later, capturing
the room and the system audio until dictation stopped.

Three guards prevent that, covering two different kinds of capture.

**Capture this configuration owns marks itself.** `whisper-dictate` tags its stream
`media.role=dictation` and the predicate skips it, the same mechanism the recorder uses on its
own ffmpeg. Anything else you want excluded can opt in the same way — but note the two audio APIs
put the property in different places, and the predicate checks both:

| How the capture is started | Tag with | Lands on |
|---|---|---|
| libpulse (`ffmpeg -f pulse`, most apps) | `PULSE_PROP=media.role=dictation` | the Client object |
| native PipeWire (`pw-record`, `pw-cat`) | `-P '{ media.role = dictation }'` | the Node object |

Add the value to the ignore list in `lib/video-call-active.nix` if you introduce a new one.

**Capture this configuration does not own is excluded by identity.** Claude Code's hold-to-talk
voice mode opens the microphone itself and cannot be told to tag anything, so the in-band
mechanism above has nothing to attach to. It can still be named: measured on a live dictation, it
holds the capture under its own binary, `claude.exe`, with no `media.role` set. The predicate's
`neverACall` list drops it on that basis, and both spellings of the executable are listed so a
rename between them changes nothing.

That list is kept narrow on one specific ground — being in a call must be *impossible* for the
named binary, not merely unusual. `ffmpeg` or `node` would be wrong entries for the same reason
the daemon exclusion is written structurally rather than as a name blacklist: both are shared
runtimes a genuine conferencing tool could be built on. Claude Code is not.

Identity beats an out-of-band announcement here, and it is worth being explicit about why, since
the announcement is the more obvious design. Whatever forwards the push-to-talk key does know the
gesture is dictation and could say so through a stamp file. But that only covers dictation
forwarded by that one component: the same voice mode used from a bare terminal would go
unannounced, and the exclusion would have to be agreed by hand between two repositories that
share no build. The binary is true of Claude Code everywhere, in one place.

The failure mode to know about is a rename. If a future release calls the executable something
else, dictation is recorded again. Two things make that visible rather than silent. The monitor
logs the holder names on the tick that starts a recording, so an unwanted recording says what it
blamed:

```
meeting-record-monitor: starting a recording -- call active (claude.exe), idle 4120ms within the 7200s cap
```

And `video-call-active --explain` answers the same question before anything is recorded. Run it
while a dictation is live:

```bash
video-call-active --explain
```

`no call: nothing is capturing the microphone` is the correct answer during dictation. Anything
naming a binary means that name needs adding to `neverACall`.

**A capture nothing announces at all still has a backstop.** `sustainedSeconds` (30s) requires a
call to be detected continuously for that long before recording starts, which no brief press
satisfies and a meeting trivially clears. It bounds the unnamed case rather than excluding it: a
dictation longer than the guard is still recorded, and `minimumSeconds` then transcribes it.
Raising the floor is not the fix for a specific application — naming it is.

`minimumSeconds` is not a substitute for any of the above, and the difference is the whole
point: it discards a short recording *after* it has been written to disk, while the guards above
stop one being made. For audio you would rather never capture, only the guards above help.

The cost is the opening of a real meeting — up to `sustainedSeconds` plus one `interval`, so
about 45 seconds. Set `sustainedSeconds = 0` to record from the first tick instead.

## Output

One file per meeting in `~/Meetings`, named for the recording's start time:

```markdown
# Meeting 2026-11-24T16-40-00

- Duration: 1m 40s
- Model: base.en (local, whisper.cpp with silero VAD)
- Speakers: **Me** is this microphone, **Them** is the far end

---

[00:00:00] **Me:** Thanks everyone for joining. I want to walk through the quarterly numbers.
[00:00:12] **Them:** Sounds good.
[00:00:13] **Them:** Before we start, could you confirm whether the deployment window moved?
```

Timestamps are offsets from the start of the recording.

## What gets thrown away

The predicate fires on any microphone capture, so not everything it catches is a meeting. Four
filters, each logged with its reason:

| Condition | Action |
|-----------|--------|
| Shorter than `minimumSeconds` (default 90) | Discarded untranscribed — a "can you hear me?", a dictation command, a mis-clicked call |
| No readable duration | Discarded — a truncated or corrupt file |
| Silence throughout | Transcribed, found empty, discarded — a muted call, or a capture stream that was not a meeting |
| Transcript already exists | Skipped |

That last one is load-bearing rather than an optimisation, and stays so whatever
`audioRetentionDays` is set to. Any audio that outlives its transcript — a positive retention
window, or a pass that wrote the `.md` but could not remove the `.wav` — would otherwise be
decoded again by the next hourly backstop, overwriting the `.md` and discarding any edits made
to it.

Deleting a transcript is therefore the supported way to force a re-transcribe. That needs the
audio to still be there, so at `audioRetentionDays = 0` it only works on a recording whose
transcript has not yet been written.

## Audio is not kept

`audioRetentionDays = 0` in `home.nix`: each recording is deleted the moment its transcript is
written. The transcript is the artifact worth having, and the audio is a by-product that is both
bulky — 16 kHz stereo PCM, roughly 115 MB per hour — and more sensitive than the text, since it
carries the room as well as the call.

What that forecloses is Meetily's audio import. Meetily has `start_import_audio_command` and
`validate_audio_file_command`, so a recording could otherwise be handed to it afterwards for its
summaries, templates and speaker handling, without Meetily having been running during the call.
That needs a `.wav` to point at, and there is never one for longer than a transcription pass.

Set `audioRetentionDays` to a positive number of days to buy that back; the audio then waits in
`stagingDir` for that long and the aging sweep collects it. Two things to know before doing so:
the sweep is compiled out entirely at `0`, so audio already on disk when the setting changes from
positive to `0` has nothing to collect it and must be removed by hand; and at `0` the deletion is
immediate and unrecoverable.

## Options

All under `services.meetingRecorder` in `home.nix`:

| Option | Default | Notes |
|--------|---------|-------|
| `transcriptDir` | `~/Meetings` | Plain directory, not a Nix-managed tree |
| `stagingDir` | `~/.local/share/meeting-recorder/staging` | Audio awaiting transcription |
| `model` | `base.en` | Or `small.en` — better on crosstalk and poor mics, ~3x the decode time |
| `microphone` | `null` | `null` resolves the default source at start; set to `mic_boosted` for the boosted filter chain |
| `threads` | `8` | Well under this host's 24 cores; the unit is also `Nice`d |
| `minimumSeconds` | `90` | Floor below which a recording is discarded after the fact |
| `sustainedSeconds` | `30` | How long a call must hold before recording starts; blocks push-to-talk |
| `audioRetentionDays` | `3` | **Set to `0` in `home.nix`** — discards audio immediately after transcription |
| `interval` | `15s` | How often to re-check the call state |

## Operating it

```bash
# Is a call being detected right now, and why?
# Names the binaries holding the microphone; run it during a dictation to check that
# the capture is still excluded. Installed by services/video-call-keepalive.nix.
video-call-active --explain

# What is the recorder doing?
systemctl --user status meeting-record.service
journalctl --user -u meeting-record.service -u meeting-transcribe.service -n 50

# Force a transcription pass (after changing model, or over leftover audio)
meeting-transcribe-now

# Stop recording for the rest of the day without a rebuild
systemctl --user stop meeting-record-monitor.timer
systemctl --user stop meeting-record.service
```

The monitor timer comes back on the next login or rebuild; to disable it durably, set
`services.meetingRecorder.enable = false` in `home.nix`.

## Troubleshooting

**A short call was not recorded at all.** Expected: `sustainedSeconds` requires 30 seconds of
continuous detection before recording starts, so nothing under roughly 45 seconds is captured.

**Something was recorded that was not a meeting.** The monitor logs what it blamed on the tick
it started, so the journal names the capture rather than needing the case reproduced:
`journalctl --user -u meeting-record-monitor.service | grep 'starting a recording'`. If the name
belongs to an application that is never in a call, add it to `neverACall` in
`lib/video-call-active.nix`.

**Nothing is being recorded.** Run `video-call-active --explain` during a call. If it reports
nothing capturing the microphone, the conferencing app is not holding a capture stream the way
the predicate expects; if it reports the idle cap exceeded, there has been no keyboard or pointer
input for two hours.

**The far-end channel is silent.** The call is playing through a sink other than the default one.
`pactl get-default-sink` shows which monitor was recorded.

**Recordings are too quiet.** Set `microphone = "mic_boosted"` to record through the filter chain
in `modules/system/audio.nix`; [screen-recording.md](screen-recording.md) measures why that
exists.

**Transcripts are poor.** Switch `model` to `small.en` for future recordings. Re-transcribing
an existing one is not possible at `audioRetentionDays = 0`: deleting the `.md` is what forces a
re-decode, and the audio it would decode is already gone.

**A transcription is pegging the CPU.** It should not be noticeable: the unit runs at `Nice = 15`
with `CPUWeight = 20`. If it is, lower `threads`.

## Privacy

Everything stays on the machine. The weights are a Nix store path, so no model is contacted over
the network and the first run needs no download. Recording, transcription and filing all happen
locally.

Worth stating plainly, because the module records without being asked each time: a meeting
recording may capture other people, and consent and legality vary by jurisdiction and by who is
on the call. The module decides *when* to record; whether you should is not a decision it can
make.

[← Back to documentation index](README.md)
