# ntbd-deps

Build recipes for native libraries. Each recipe compiles one library from its project's own source at a pinned commit, on the system it is built for.

## Dawn

`dawn/build.sh` builds [Dawn](https://dawn.googlesource.com/dawn), Google's WebGPU implementation, as one shared library. Dawn's own releases hold static libraries only.

The build uses the settings of Dawn's release build, which Dawn keeps in its `.github/workflows/dawn-ci.cmake`, and changes two things: it asks for one shared library, and it leaves out tests, samples and command-line tools.

On macOS, you need git, a C++20 compiler and Python 3:

```bash
dawn/build.sh
```

On Linux, you need only Docker. `dawn/build-linux.sh` runs the same script in a pinned container, so the library needs only glibc 2.28 or newer:

```bash
dawn/build-linux.sh
```

Either way the build is for the processor of the machine it runs on. The library and Dawn's license land in `out/dawn/<target>/`, where `<target>` names the system and processor. The script ends by loading the library and creating a WebGPU instance with it, so a build that produces an unusable library fails.

The targets so far are `osx-arm64`, `osx-x64`, `linux-x64` and `linux-arm64`. The [Dawn workflow](.github/workflows/dawn.yml) builds each one on a machine of that kind and keeps the result as a workflow artifact.

## License

The recipes are under the [MIT license](LICENSE). Each library they build stays under its own project's license, and a copy of that license sits beside the library.
