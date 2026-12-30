# Import stubs

The payload SDK has no stub for these system modules. Each `.c` here is built by `build.sh` into
`<name>.so` with the SONAME `<name>.sprx` and passed to the app converter as an import stub, so the app
can import the functions it lists. The bodies are never run: on the console the system binds the
imports once the module is loaded (`sceSysmoduleLoadModuleInternal`), as it does for
`libSceImeDialog`.
