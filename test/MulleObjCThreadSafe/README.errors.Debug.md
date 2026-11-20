# `.errors.Debug`

`<name>.errors.Debug` means "expect this error **only in Debug**". The test
runner (`mulle-test`) resolves datafiles as `<name>.<kind>.<triplet>`, so
`.errors` applies to every configuration while `.errors.Debug` is picked
only when `TEST_CONFIGURATION=Debug`.

Here `tao-check-fail.m` aborts (TAO/thread-affinity check) in Debug. In
Release the library is built non-TAO (`-DNDEBUG`), the check compiles out
and the program exits cleanly, so no error line appears -> use `.errors.Debug`
so a Release run is not marked failed.

## Gotcha: coverage

`mulle-sde test coverage` currently builds the dependency with
`-DNDEBUG -DNS_BLOCK_ASSERTIONS` although `TEST_CONFIGURATION` is still
`Debug`. The runner then selects `.errors.Debug`, but the binary behaves
like Release and does not abort -> "TEST FAILED TO CRASH: 0".

This is a tooling bug (wrong flags for the coverage build), not a problem
with the test. Do **not** move the test aside or edit the `.errors` file to
fake a pass. To measure coverage you must first fix the coverage flags.
