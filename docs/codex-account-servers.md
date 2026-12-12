# Codex accounts and voice in the Android fork

Set `BRIDGE_CODEX_ACCOUNT_SERVERS=1` on the Linux bridge to advertise three local Codex daemons. Each daemon must be running under the bridge user's OS account.

| Account | Codex home |
| --- | --- |
| codex1 | `~/.codex` |
| codex2 | `~/.codex2` |
| codex3 | `~/.codex3` |

The bridge opens the daemon control socket at `app-server-control/app-server-control.sock` inside each home. The mobile protocol accepts only these three account names. The bridge resolves socket paths locally.

Choose the account in the upper-right corner of the session list. The label shows remaining quota for each window reported by the selected daemon. A selection applies to the next Codex start or resume. Existing conversations keep the account that started them. Recent history combines results from the available servers and keeps the newest entry for each thread ID.

To move a shared conversation, first release its writer on the previous server. When another account has the thread open, the app offers to continue on that account. Moving the same thread between accounts requires the destination to have access to its stored rollout. The three accounts on this installation share that directory.

Open a Codex conversation and tap **Talk to Codex** to begin a voice call. If bots are enabled, the neighboring bot call button opens a separate bot conversation using the bridge’s default Codex account. The app uses one microphone call at a time. The phone requests microphone access and negotiates WebRTC. The bridge sends the offer to the conversation's own daemon using the experimental Codex V3 realtime protocol and returns its answer to the calling client. The phone exchanges media with the realtime service. On Android a microphone foreground service displays a call notification with an elapsed timer and an End call action. Home and screen lock keep the connection active. Tapping the notification opens Sozoro. If notifications are disabled, the app keeps an in-app call bar. Ending the call releases the microphone and the service.

In a Codex composer, select `/voice` from autocomplete or submit the command. The standalone `./voice` alias works too. The picker reads the session account's catalog and selected voice through `account/voiceSettings/read`. It saves the chosen wire ID with `account/voiceSettings/write`. The change applies to that account's next voice conversation.

The bridge renders completed `thread/realtime/item/completed` transcript segments as ordinary user and assistant bubbles. On reconnect it reads `thread/timeline/list`, orders entries by rollout position across pages, and uses the same native segment IDs. This recovers earlier voice sessions on daemons with timeline support. The rollout index uses spoken text for voice conversation previews. The display uses the task text from a realtime delegation. Its transcript context and the automatic transcript flush are omitted. Voice segments do not consume editable user turn ordinals. Older daemons use the ordinary turn history RPCs.

The Android application ID is `app.refracta.sozoro`. It installs alongside `com.k9i.ccpocket` and has independent app storage. Existing clients can use the updated bridge. On bridges without the corresponding capability, the fork hides the account picker and voice control.
