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

## Still to port (Phase 4)
Player photos in public teams,
Facebook login, PDF/share-card images, Broadcast (RootEncoder / Facebook Live).
