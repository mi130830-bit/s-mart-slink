# S-Link 5.1.6 (145)

Package: com.sorbolikan.slink. Signed Android App Bundle for the existing Google Play app.

Upload to the existing intended track; user screenshot shows an unnamed internal-testing draft and available build 143. Inspect the draft before replacing anything. Browser/Windows automation was unavailable during preparation (sandbox helper setup failed), so no Play Console changes were made.

After Play confirms build 145 is available to all affected employees and a device can download it, PATCH only the fields in firestore-update-patch.json to config/mobile_app. Use an update mask and current updateTime precondition; back up the current document immediately before changing it. The patch sets every role floor to 145 and keeps force_update_all false because older clients interpret true as an unconditional update loop even on the newest build. Do not apply before availability. Preserve store GPS/check-in and other unrelated fields.

Internal testing availability covers enrolled testers only. If employees are not all in that track, resolve distribution before enforcing the global minimum. Existing clients check on opening the home screen; this is not an instantaneous remote logout or server-side API ban.

## Verified artifact (2026-10-09)
- File: C:/Users/msiri/Desktop/SmartPOS_Builds/S_Link_v5.1.6_145.aab
- Bytes: 118396329
- SHA-256: 5364b8996d25f56fac6b29d020c7ac441ea30eca22ba9e41de643b2efd7ce3f3
- flutter build appbundle --release --no-pub: passed after final source changes.
- Bundletool 1.18.3 validate: passed; manifest package com.sorbolikan.slink, versionName 5.1.6, versionCode 145.
- jarsigner: jar verified, exit 0. Warnings: self-signed Android certificate, no timestamp, ZIP/JarInputStream manifest ordering. Google Play acceptance and matching its upload certificate are not yet verified.
- Targeted Flutter analysis: no issues. Policy and chat tests: 9 passed.
- Play upload and activation of minimum build 145: pending. Device notification receipt remains unverified.
