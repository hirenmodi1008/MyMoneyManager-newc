# Milestone 101: Staged File Hash Length Stability

## Change

The selected-generation final integrity verifier's `_fileFacts` routine now
counts bytes actually yielded by the file stream and checks the file length
again after the stream completes.

It rejects the input if:
- the stream yields more bytes than the initially advertised length;
- the streamed byte count differs from the initial length; or
- the file's reported length after reading differs from the initial length.

Previously, the verifier recorded the file length before streaming but did not
compare that value with the number of bytes actually hashed. A size change
during the read could therefore produce a digest paired with a stale length
observation.

## Coverage

Added Dart and Python source-contract assertions for streamed-byte counting
and the post-read length check.

## Scope and limitations

This detects size changes observed by these checks. It does not prove an
immutable file descriptor snapshot, detect every same-length concurrent
rewrite, or eliminate path-based TOCTOU races. The verifier remains read-only.
