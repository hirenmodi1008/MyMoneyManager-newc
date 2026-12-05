# Restore Compensation Native Capability Probe

## Scope

This milestone adds a read-only Flutter method-channel probe for Android and
iOS. It reports platform identity/version and the native guarantees currently
implemented by this project.

## Fail-closed behavior

Both native implementations report the bridge as available, but report
`atomicNoReplaceRename`, `durableFileSync`, `durableDirectorySync`, and
`nativeExclusiveLock` as `false`. The Dart parser accepts a capability only
when its value is the boolean `true`. Missing plugins, platform errors, null
responses, malformed values, and unknown keys cannot enable an operation.

`permitsCanonicalReplacement` remains false unless the native bridge reports
atomic no-replace rename, durable file sync, and durable directory sync.

## Explicit non-goals

This milestone does not rename, replace, delete, truncate, or promote any
canonical database, receipt directory, or journal. It does not claim that
Dart `flush()` is equivalent to fsync, or that portable rename APIs provide
exclusive no-replace semantics.

## Validation status

The Python source-contract suite can verify that both native channel handlers
and the Dart fail-closed contract are present. Flutter tests, Kotlin/Swift
compilation, Android/iOS builds, device filesystem behavior, and crash/power
loss durability tests require SDK-equipped platform runners and remain
unverified in this environment.
