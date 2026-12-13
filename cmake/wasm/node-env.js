//
// node-env.js -- post-js for the wasm32 (Emscripten JS host) build
//
// Emscripten does not forward the host environment into the wasm module: the
// `ENV` library object starts out empty and only contains the hardcoded
// defaults (USER=web_user, PATH=/, ...). So getenv() in the module can never
// see e.g. MULLE_OBJC_TRACE_ZOMBIE or MULLE_TESTALLOCATOR.
//
// On the JS host the process environment is the natural environment of the
// program, so copy it into `ENV` before the runtime starts (post-js runs after
// the library code, i.e. after `var ENV = {}`, and before run()).
//
// In a browser there is no process, the guard makes this a no-op. There the
// embedder can still replace `Module.ENV` (see
// https://emscripten.org/docs/api_reference/module.html).
//
if( typeof process !== 'undefined' && process.env)
   Object.assign( ENV, process.env);
