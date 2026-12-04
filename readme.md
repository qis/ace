# ACE
Self-contained C23/C++23 toolchain and SDK for Linux game development and Windows cross-compilation.

```
Architectures: x86-64 (C), x86-64-v3 / AVX2 (C++)
Linux Sysroot: Debian 12 (Bookworm)
MinGW Runtime: UCRT
```

## Features
* **Relocatable Linux Toolchain:** PGO, ThinLTO, and BOLT-optimized LLVM 23 toolchain
  with `libc++` (unstable ABI v2, C++26 `import std;`), `compiler-rt`, `libunwind`,
  `clangd`, `clang-tidy`, `clang-format`, CMake, and Ninja.
* **Cross-Compilation for Windows:** Out-of-the-box MinGW-w64 (UCRT) headers, import libraries,
  static `libc++`, and prebuilt static libraries (`SDL3`, `Vulkan`, `FreeType`, `HarfBuzz`,
  `OpenEXR`, `libavif`, `libspng`, `KTX`, `Lua`, `simdjson`, `fastgltf`, etc.).
* **Split C / C++ Architecture Targets:** C defaults to `-march=x86-64` (Windows 7 `0x0601` / Debian 12 baseline)
  for lightweight CPU/AVX2-checking launchers, while C++ defaults to `-march=x86-64-v3 -mavx2`
  for game engines and shared libraries.
* **Remote Windows Debugging:** Includes standalone `sys/mingw/bin/lldb-server.exe` for debugging
  cross-compiled Windows binaries directly from Linux `lldb` / `lldb-dap` (with Lua scripting enabled by default).

## Build
Build instructions.

```sh
# Install dependencies.
sudo apt install bash docker.io git sudo

# Clone project.
git clone git@hub.mos.ru:qis/ace

# Build: ace-0.4.tar.xz
cd ace && src/build.sh
```

Other build commands:
* `src/build.sh stop` - stops and removes the active Docker build container
* `src/build.sh reset` - removes all build artifacts and generated SDK directories
* `src/build.sh reset-ports <linux|mingw>` - removes installed vcpkg ports for a target triplet

## Install
Installation instructions.

```sh
# Install dependencies.
sudo apt install coreutils sudo tar wget xz-utils

# Install toolchain.
wget -O /tmp/ace.tar.xz https://de.harm.dev/ace-0.4.tar.xz && \
sudo rm -rf /opt/ace && sudo mkdir -p /opt/ace && \
sudo tar xf /tmp/ace.tar.xz -C /opt/ace --strip-components=1 && \
rm /tmp/ace.tar.xz

sudo tee /etc/profile.d/ace.sh >/dev/null <<'EOF'
export ACE="/opt/ace"
EOF

sudo chmod 0755 /etc/profile.d/ace.sh
source /etc/profile.d/ace.sh
```

## Usage
Use the following `CMakePresets.json` template:

```json
{
  "version": 10,
  "cmakeMinimumRequired": {
    "major": 4,
    "minor": 5
  },
  "configurePresets": [
    {
      "hidden": true,
      "name": "default",
      "generator": "Ninja",
      "binaryDir": "${sourceDir}/build/${presetName}",
      "installDir": "${sourceDir}/build/${presetName}/install",
      "architecture": { "strategy": "external", "value": "x64" },
      "warnings": { "dev": false },
      "cacheVariables": {
        "CMAKE_EXPORT_COMPILE_COMMANDS": true,
        "CMAKE_VERBOSE_MAKEFILE": false
      }
    },
    {
      "hidden": true,
      "name": "linux",
      "inherits": "default",
      "toolchainFile": "$env{ACE}/linux.cmake",
      "condition": { "type": "equals", "lhs": "${hostSystemName}", "rhs": "Linux" }
    },
    {
      "hidden": true,
      "name": "mingw",
      "inherits": "default",
      "toolchainFile": "$env{ACE}/mingw.cmake"
    },
    {
      "name": "linux-debug",
      "inherits": "linux",
      "cacheVariables": {
        "CMAKE_BUILD_TYPE": "Debug",
        "BUILD_SHARED_LIBS": true
      }
    },
    {
      "name": "linux-release",
      "inherits": "linux",
      "cacheVariables": {
        "CMAKE_BUILD_TYPE": "Release"
      }
    },
    {
      "name": "linux-relwithdebinfo",
      "inherits": "linux",
      "cacheVariables": {
        "CMAKE_BUILD_TYPE": "RelWithDebInfo",
        "BUILD_SHARED_LIBS": true
      }
    },
    {
      "name": "mingw-debug",
      "inherits": "mingw",
      "cacheVariables": {
        "CMAKE_BUILD_TYPE": "Debug",
        "BUILD_SHARED_LIBS": true
      }
    },
    {
      "name": "mingw-release",
      "inherits": "mingw",
      "cacheVariables": {
        "CMAKE_BUILD_TYPE": "Release"
      }
    },
    {
      "name": "mingw-relwithdebinfo",
      "inherits": "mingw",
      "cacheVariables": {
        "CMAKE_BUILD_TYPE": "RelWithDebInfo",
        "BUILD_SHARED_LIBS": true
      }
    }
  ]
}
```

## Windows
Debug cross-compiled applications over the network.

1. Copy `${ACE}/sys/mingw/bin/lldb-server.exe` to your Windows machine and start it:

```powershell
lldb-server.exe platform --listen "*:12345" --server
```

2. Connect from Linux:

```sh
"${ACE}/bin/lldb" \
  -o "platform select remote-windows" \
  -o "platform connect connect://<WINDOWS_HOST>:12345"
```

<!--
git config user.name "Харм Алексей"
git config user.email "alexej@harm.dev"
-->
