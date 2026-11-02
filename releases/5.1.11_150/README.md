# S-Link 5.1.11 (150)

Deliver AAB only. Update requirement for this release targets ADMIN and HR only.

Do not apply the Firestore patch until Google Play serves build 150 to the affected users. Otherwise the older app can block access while no update is downloadable.

After availability is verified, read and back up `config/mobile_app`, then PATCH only the fields in `firestore-update-patch.json` with an update mask and the document's current updateTime precondition. Preserve the existing global minimum, other role minimums, store coordinates, and all unrelated fields. Confirm the global floor is below 150 before applying; if it is already 150 or higher, reconcile the existing policy first. Keep `force_update_all` false for compatibility with older clients.

Expected: ADMIN/HR builds below 150 must update; build 150 does not force itself to update. Other roles retain their existing minimum. This file is preparation, not confirmation that the live policy has changed.
