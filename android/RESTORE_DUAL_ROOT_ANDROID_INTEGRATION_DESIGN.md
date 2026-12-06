# Milestone 50: Canonical Receipts Root and Trusted Dual-Root JNI Integration Design

## Verified application-level canonical layout

The existing `RestoreCompensationCanonicalProfilePathResolver` is the source of truth for the canonical profile paths:

- Database: `<sqflite databases path>/p_<profile UUIDv4>.db`
- Profile receipts: `<application documents directory>/private_receipts/<profile UUIDv4>`

The resolver verifies the UUIDv4 profile identifier, exact database filename and parent, and that the documents, private receipts, and profile receipt entries are real directories without following links. It is read-only and does not create or mutate canonical data.

The Android staging directory is currently derived in `MainActivity` as:

- `<noBackupFilesDir>/restore_staging`

Generated extracted-receipt directory names are constrained by the existing Android bridge to the `*_receipts_extracted` naming convention.

## Trusted-root mapping required for a future JNI call

The dual-root core API from Milestone 49 accepts already-open directory descriptors plus relative component arrays. A future Android JNI boundary should receive only:

- Trusted root directory paths derived inside `MainActivity` from Android `Context`, never from Dart or a MethodChannel argument.
- A validated canonical profile UUIDv4.
- A validated generated transaction identifier / extracted-directory name.

The intended relative traversals, once native root mapping is established, are:

| Side | Trusted root candidate | Relative components |
|---|---|---|
| Canonical receipts | Android app documents root | `private_receipts`, `<profile UUIDv4>` |
| Selected extracted receipts | Android no-backup root | `restore_staging`, `<generated extracted directory>` |

The Kotlin layer must construct the root candidates from `filesDir` / `noBackupFilesDir` Context properties. Dart must not submit absolute paths or arbitrary component arrays.

## Mapping still requiring verification

The repository's Dart resolver uses `getApplicationDocumentsDirectory()`. The current checked-in Android source does not itself prove that this plugin result is exactly `Context.filesDir` for every supported Android configuration. The Android Gradle dependency sources are not present in the checked-in project tree, and Android SDK/Gradle are unavailable in this environment.

Therefore this milestone does **not** assume that `filesDir` is interchangeable with the Dart documents directory. Before adding a JNI wrapper, verify the pinned `path_provider_android` implementation/version and its directory mapping, or add a narrowly scoped native path-provider bridge that returns the exact Context-derived documents directory and compare it against the Dart resolver result under a safe read-only check.

Similarly, the profile receipts root must be opened and inspected from its trusted app-private root, and staging from its independently trusted no-backup root. Do not pass the final profile directory as an unverified absolute path.

## Required JNI result contract

A future private JNI method should return a structured, bounded result containing:

- overall status and errno;
- first-root traversal status;
- second-root traversal status;
- terminal source-parent and destination-parent device/inode identities;
- same-filesystem comparison availability and result.

Both roots and all path components must be pinned and revalidated. The native method must fail closed if either side is missing, linked, a special entry, or changes identity during inspection. It must not create missing directories.

## Explicit non-capabilities

This milestone is design and source-contract work only.

- No dual-root JNI method was added or registered.
- No Kotlin caller can trigger dual-root inspection.
- No Flutter MethodChannel or Dart capability advertises this operation.
- No directory rename, replacement, journal append, retry, cleanup, or deletion is enabled.
- Same-filesystem evidence alone is not installation authorization.

## Verification limits

No Android SDK, NDK, Gradle executable, or Flutter SDK was available. No Android build, JNI compilation/loading, emulator test, physical-device test, Dart test, or analyzer run was performed for this milestone. Source-level checks and ZIP integrity checks are not runtime verification.


## Milestone 51 verification outcome

The follow-up source inspection found no `pubspec.lock` in the project archive, and no resolved `path_provider_android` source. Thus the Android documents-directory mapping remains unverified. See `MILESTONE_51_ANDROID_DOCUMENTS_DIRECTORY_MAPPING_VERIFICATION.md`. No native root-opening adapter was added based on an unverified `filesDir` assumption.
