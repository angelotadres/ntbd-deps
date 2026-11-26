# ntbd-deps

Build recipes for native libraries. Each recipe compiles one library from its project's own source at a pinned commit, on the system it is built for.

## Dawn

`dawn/build.sh` builds [Dawn](https://dawn.googlesource.com/dawn), Google's WebGPU implementation, as one shared library. Dawn's own releases hold static libraries only.

The script pins a Chrome version and the Dawn commit that version is built with, which Chromium's `DEPS` file names as `dawn_revision`.

The build uses the settings of Dawn's release build, which Dawn keeps in its `.github/workflows/dawn-ci.cmake`, and changes three things: it asks for one shared library, it leaves out tests, samples and command-line tools, and on Windows it links Microsoft's C++ runtime into the DLLs, so they need nothing installed.

On macOS, you need git, a C++20 compiler and Python 3:

```bash
dawn/build.sh
```

On Linux, you need only Docker. `dawn/build-linux.sh` runs the same script in a pinned container, so the library needs only glibc 2.28 or newer:

```bash
dawn/build-linux.sh
```

On Windows, you need Git for Windows, Visual Studio with its C++ tools, and Python 3. Run the script in Git Bash:

```bash
dawn/build.sh
```

On macOS and Linux the build is for the processor of the machine it runs on. On Windows it is for the processor type of the Python that runs it, so an x64 Python on an arm64 machine gives an x64 library.

The result lands in `out/dawn/<target>/`, where `<target>` names the system and processor:

- The library. On macOS and Linux it is stripped of its symbol table, and `out/dawn/<target>-unstripped/` holds it as built, for reading a crash inside Dawn.
- On Windows, `dxcompiler.dll`: Dawn's release settings use Microsoft's shader compiler for Direct3D 12, and Dawn loads it from beside its own library.
- `LICENSE`, Dawn's license, and `THIRD-PARTY-NOTICES.txt`, the licenses of the projects compiled into the library. `dawn/notices.py` collects them from CMake's description of the build, and fails the build if one of those projects has no license file.

`out/dawn/api/` holds `dawn.json`, the description of the library's API that Dawn generates its own header from.

The script ends by loading the library and creating a WebGPU instance with it, so a build that produces an unusable library fails.

The targets are `osx-arm64`, `osx-x64`, `linux-x64`, `linux-arm64`, `win-x64` and `win-arm64`. The [Dawn workflow](.github/workflows/dawn.yml) builds each one on a machine of that kind and keeps the result as a workflow artifact.

Pushing a tag named `dawn-<Chrome version>-<number>`, such as `dawn-159.0.8154.34-1`, also publishes the results as a [release](https://github.com/angelotadres/ntbd-deps/releases). The Chrome version must be the one the script pins, and the number tells rebuilds of it apart. A release holds `dawn-<target>.zip` for each target, `dawn-<target>-unstripped.zip` for macOS and Linux, `dawn.json`, and `SHA256SUMS` with the hash of each of those files.

## License

The recipes are under the [MIT license](LICENSE). Each library they build stays under its own project's license, and a copy of that license sits beside the library, with the licenses of the projects compiled into it.
