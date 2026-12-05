# ACE
Self-contained C23/C++23 toolchain and SDK for Linux game development and Windows cross-compilation.

```
Architectures: x86-64 (C), x86-64-v3/AVX2 (C++)
Linux Sysroot: Debian 12 (Bookworm)
MinGW Runtime: UCRT
```

## Build
Build instructions.

<details>
<summary><b>WSL</b></summary>

Configure WSL2 in `%UserProfile%\.wslconfig`.

```ini
[wsl2]
firewall=false
autoProxy=true
networkingMode=mirrored
kernelCommandLine=vsyscall=emulate
nestedVirtualization=true
maxCrashDumpCount=-1
guiApplications=true
processors=16
memory=20GB
swap=44GB
```

</details>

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
Use [linux.cmake](linux.cmake) and [mingw.cmake](mingw.cmake) as CMake toolchain files.

<details>
<summary><b>CMakePresets.json</b></summary>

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
      "cacheVariables": {}
    },
    {
      "hidden": true,
      "name": "linux",
      "inherits": "default",
      "toolchainFile": "$env{ACE}/linux.cmake"
    },
    {
      "hidden": true,
      "name": "mingw",
      "inherits": "default",
      "toolchainFile": "$env{ACE}/mingw.cmake"
    },
    {
      "name": "linux-debug",
      "displayName": "Linux: Debug",
      "inherits": "linux",
      "cacheVariables": {
        "CMAKE_BUILD_TYPE": "Debug",
        "BUILD_SHARED_LIBS": true
      }
    },
    {
      "name": "linux-release",
      "displayName": "Linux: Release",
      "inherits": "linux",
      "cacheVariables": {
        "CMAKE_BUILD_TYPE": "Release"
      }
    },
    {
      "name": "linux-relwithdebinfo",
      "displayName": "Linux: RelWithDebInfo",
      "inherits": "linux",
      "cacheVariables": {
        "CMAKE_BUILD_TYPE": "RelWithDebInfo",
        "BUILD_SHARED_LIBS": true
      }
    },
    {
      "name": "mingw-debug",
      "displayName": "MinGW: Debug",
      "inherits": "mingw",
      "cacheVariables": {
        "CMAKE_BUILD_TYPE": "Debug",
        "BUILD_SHARED_LIBS": true
      }
    },
    {
      "name": "mingw-release",
      "displayName": "MinGW: Release",
      "inherits": "mingw",
      "cacheVariables": {
        "CMAKE_BUILD_TYPE": "Release"
      }
    },
    {
      "name": "mingw-relwithdebinfo",
      "displayName": "MinGW: RelWithDebInfo",
      "inherits": "mingw",
      "cacheVariables": {
        "CMAKE_BUILD_TYPE": "RelWithDebInfo",
        "BUILD_SHARED_LIBS": true
      }
    }
  ]
}
```

</details>

## Windows
Debug cross-compiled applications over the network.

1. Copy `${ACE}/sys/mingw/bin/lldb-server.exe` to the Windows debug machine and start it:

```bat
lldb-server.exe platform --listen "*:12345" --server
```

2. Connect to the server from the Linux development machine:

```sh
"${ACE}/bin/lldb" \
  -o "platform select remote-windows" \
  -o "platform connect connect://<WINDOWS_HOST>:12345"
```

<!--
git config user.name "Харм Алексей"
git config user.email "alexej@harm.dev"
-->
