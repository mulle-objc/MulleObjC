# `.errors.Debug`

`throw.m` only throws/aborts in Debug. `.errors.Debug` is selected by
`mulle-test` only when `TEST_CONFIGURATION=Debug`; a non-TAO Release build
(`-DNDEBUG`) compiles the check out and exits cleanly.

See ../MulleObjCThreadSafe/README.errors.Debug.md for the semantics and
the `mulle-sde test coverage` flag gotcha (`-DNDEBUG` under a Debug config
makes this look like "TEST FAILED TO CRASH"). Fix the coverage flags, do
not mangle this test.
