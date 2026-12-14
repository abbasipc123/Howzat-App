# Howzat - Flutter redesign (Phase 1)

Same Firebase project, same Firestore documents (`users/{uid}/matches|teams|tournaments|clubs|manual_entries|images`),
same on-disk file formats (`.lcm .lct .lcn`, clubs, manual entries, pending-sync queue), same LCM1 match codec and scoring rules.

## Build (GitHub, like before)
1. Put your existing `google-services.json` in the repo root (next to `pubspec.yaml`).
2. Push, run the **Build APK** workflow. It generates the Android shell as `com.localcricket.app`,
   builds `lib/firebase_options.dart` from your json, patches permissions/minSdk, builds the APK.

Local: `flutter create --platforms=android --org com.localcricket --project-name app --no-overwrite .`
then `python3 tools/gen_firebase_options.py google-services.json && python3 tools/patch_android.py && flutter run`.

## In Phase 1
Home, Matches, Cups (tournaments), Discover, Teams (+logos), Account (email/Google, sync), appearance (12 palettes, dark/light),
New match -> lineup -> live scoring (all extras, wickets, undo, free hit, innings break, chase) -> scorecard + share.

## Phase 2 added
Tournaments (create, fixtures, points table, knockouts, no-result, manual table edits), public sharing (same public_teams / public_matches / public_tournaments documents, auto-shared on every ball), Discover (live now, search, public tournaments), usernames, sharing switch.

## Phase 3a added
Stats (batting/bowling/fielding/MVP leaderboards, records, player profiles, period + public filters), past scores (manual entries), clubs + club stats, your profile (name/photo, local only), edit earlier deliveries.

## Phase 3b added
Second scorer (add by username, live two-phone scoring with take-over/take-back, invites on Home), man of the match, match insights (run chart, over by over, partnerships, required rate).

## Phase 4 progress

### Phase 4A
- Added player photo management to saved teams, using stable player IDs where available and name-based keys for older players.
- Player photos are included in public team documents and re-shared when changed or removed.
- Added paginated PDF scorecard export through the system share sheet.
- Added a branded PNG match-result card with innings scores, result, and Man of the Match; it can be shared through the system share sheet.

### Phase 4B
- Added Android RootEncoder camera preview and RTMP/RTMPS streaming bridge (native host files are copied into the generated Android shell by `tools/patch_android.py`).
- Added live broadcast screen from the scoring screen, with 480p/720p/1080p quality selection, camera switching, start/stop controls, connection status, and encrypted stream-key storage.
- Added a live score strip overlay (team, score, overs, current batters) that refreshes as the match changes.
- Facebook account login and automated Page/profile Live creation were added in Phase 4C; custom RTMP/RTMPS streaming remains available as a fallback.

### Phase 4C
- Added Facebook Login using the Facebook app configuration already present in the old Android app.
- Added secure storage for the Facebook user token and connected-account label; Page access tokens are held in memory only.
- Added Facebook profile/Page destination loading, audience selection for profile broadcasts, title/description, automatic Live Video creation, RTMPS ingest, and end-live request when the stream is stopped.
- Added three broadcast overlay content modes (live score, compact scorecard, match summary), three visual presets (Classic, Stadium, World Cup), top/bottom placement, opacity, and toggles for batter, bowler, and over details. Overlay preferences persist on-device.
- Kept manual RTMP/RTMPS streaming as a separate fallback destination.

### Remaining Phase 4 verification
- Meta must have the Android package `com.localcricket.app` and the debug/release signing key hashes configured. The Facebook app must grant the requested permissions and be approved or used by an eligible app-role tester. Meta may enforce the 60-day account and 100-follower eligibility rules for Live Video.
- Device-level verification is still required for Facebook login callback, Page permissions, Live Video creation/ending, camera permissions, encoder compatibility, reconnect behaviour, RTMP/RTMPS destinations, and overlay placement/rendering.
- Verify player-photo rendering in every relevant local screen and preserve legacy photo migration behaviour.


### Android build compatibility
The Android patch aligns Java and Kotlin at JVM 17. It applies Java 17 to each Android module's compileOptions through the Android Components DSL-finalization hook, and also configures JavaCompile tasks lazily. This avoids afterEvaluate hooks and covers Android library plugins such as flutter_facebook_auth.
