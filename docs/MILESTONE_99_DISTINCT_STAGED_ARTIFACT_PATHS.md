# Milestone 99: Distinct Staged Artifact Paths

## Change

The selected-generation final integrity verifier now requires the staged
database path and staged receipt-archive path to be different.

Previously, both artifacts were independently checked against their supplied
length and SHA-256 values, and both were required to be direct children of the
native staging directory. However, those checks did not explicitly prohibit
both artifact roles from naming the same file. If the supplied fingerprints
also matched, the isolation predicate could accept one physical file as both
artifacts.

The verifier now rejects that alias by requiring
`dbStagePath != receiptStagePath`.

## Coverage

Added a Dart source-contract assertion and a Python source-contract test for
the distinct-path invariant.

## Scope and limitations

The verifier remains read-only and does not authorize installation. This
change prevents identical normalized path strings from being assigned both
staged artifact roles; it is not a claim of filesystem race freedom or
physical-file identity verification through file descriptors.
