# ACE
C++ toolchain for portable game development.

```
Supported Targets: Linux, MinGW
Supported Architectures: x86-64
Linux Sysroot: Debian 12
MinGW Runtime: UCRT
```

## Build
Build instructions for Linux.

```sh
# Install dependencies.
sudo apt install bash docker.io git sudo

# Clone project.
git clone git@hub.mos.ru:qis/ace

# Build project.
cd ace && src/build.sh
```

## Install
Installation instructions.

#### Linux
```sh
# Install dependencies.
sudo apt install coreutils sudo tar wget xz-utils

# Install CMake.
wget -qO /tmp/cmake.tar.gz https://github.com/Kitware/CMake/releases/download/v4.3.3/cmake-4.3.3-linux-x86_64.tar.gz \
 && rm -rf /opt/cmake && mkdir -p /opt/cmake && tar xf /tmp/cmake.tar.gz -C /opt/cmake --strip-components=1 \
 && rm /tmp/cmake.tar.gz

sudo tee /etc/profile.d/cmake.sh >/dev/null <<'EOF'
export PATH="/opt/cmake/bin:${PATH}"
EOF

sudo chmod 0755 /etc/profile.d/cmake.sh
source /etc/profile.d/cmake.sh

# Install toolchain.
wget -qO /tmp/ace.tar.xz https://de.harm.dev/ace-0.1.tar.xz \
 && rm -rf /opt/ace && mkdir -p /opt/ace && tar xf /tmp/ace.tar.xz -C /opt/ace --strip-components=1
 && rm /tmp/ace.tar.xz

sudo tee /etc/profile.d/ace.sh >/dev/null <<'EOF'
export ACE="/opt/ace"
EOF

sudo chmod 0755 /etc/profile.d/ace.sh
source /etc/profile.d/ace.sh
```

#### Windows
1. Download [Ace-0.1.7z](https://de.harm.dev/Ace-0.1.7z) and extract it to `C:`.
2. Set the system environment variable `ACE` to `C:\Ace`.

<!--
git config user.name "Харм Алексей"
git config user.email "alexej@harm.dev"
-->
