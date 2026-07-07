#!/bin/bash
set -euo pipefail
export LC_ALL=C
SCRIPT=$(readlink -f -- "${0}" || realpath -- "${0}")
SRC=$(dirname "${SCRIPT}")
ACE=$(dirname "${SRC}")
cd "${ACE}"

error() {
  printf "\e[1;31m$*\e[0m\n" 1>&2
  exit 1
}

print() {
  printf "\e[1;32m$*\e[0m\n" 1>&2
}

if [ $# -eq 0 ]; then
  if [ ! -f build/docker ] || [ src/Dockerfile -nt build/docker ]; then
    docker pull cr.yandex/mirror/library/debian:12-slim
    docker tag cr.yandex/mirror/library/debian:12-slim debian:12-slim
    mkdir -p build; docker build -t ace -f src/Dockerfile build
    touch build/docker
  fi
  docker rm -f ace >/dev/null 2>&1 || true
  docker run --name ace --init --rm --cap-add=SYS_ADMIN \
    -v "${ACE}:/opt/ace" -v "${ACE}/src:/opt/ace/src:ro" ace bash src/build.sh run
  exit 0
fi

if [ "${1}" = "reset-ports" ]; then
  RESET_PORTS_SYSTEM=
  if [ "${2}" = "linux" ]; then
    RESET_PORTS_SYSTEM="liburing:linux expat:linux libffi:linux wayland-protocols:linux wayland:linux"
  fi
  sudo \
  VCPKG_DISABLE_METRICS=1 \
  VCPKG_FORCE_SYSTEM_BINARIES=1 \
  VCPKG_WORKS_SYSTEM_BINARIES=1 \
  VCPKG_ROOT="${ACE}/build/src/vcpkg" \
  PATH="${ACE}/build/src/powershell:${PATH}" \
  build/src/vcpkg/vcpkg remove \
    --recurse \
    --overlay-ports="${ACE}/src/ports" \
    --overlay-triplets="${ACE}/src/triplets" \
    --downloads-root="${ACE}/build/downloads" \
    --x-buildtrees-root="${ACE}/build/vcpkg/buildtrees" \
    --x-packages-root="${ACE}/build/vcpkg/packages" \
    --x-install-root="${ACE}/build/vcpkg" \
    --feature-flags=-binarycaching \
    --host-triplet=linux \
    zlib:${2} bzip2:${2} liblzma:${2} lz4:${2} brotli:${2} zstd:${2} libdeflate:${2} \
    libjpeg-turbo:${2} libpng:${2} imath:${2} openjph:${2} openexr:${2} libyuv:${2} aom:${2} libavif:${2} draco:${2} \
    freetype:${2} harfbuzz:${2} lunasvg:${2} plutovg:${2} plutosvg:${2} \
    utf8proc:${2} openssl:${2} spirv-headers:${2} spirv-tools:${2} glslang:${2} shaderc:${2} \
    volk:${2} vulkan-headers:${2} vulkan-utility-libraries:${2} vulkan-memory-allocator:${2} \
    convectionkernels:${2} meshoptimizer:${2} recastnavigation:${2} polyclipping:${2} \
    simdjson:${2} fastgltf:${2} glm:${2} egl-registry:${2} opengl-registry:${2} ktx:${2} sdl3:${2} \
    ${RESET_PORTS_SYSTEM}
  sudo rm -f build/vcpkg/${2}.txt
  exit 0
fi

if [ "${1}" = "stop" ] || [ "${1}" = "reset" ]; then
  print "Removing docker container ..."
  docker stop ace >/dev/null 2>&1 && docker rm ace >/dev/null 2>&1 || true
  if [ "${1}" = "reset" ]; then
    print "Removing build artifacts ..."
    sudo rm -rf bin doc include lib libexec man share sys \
      build/src/host/include/x86_64-ace-linux-gnu \
      build/src/host/lib/clang/22/lib/x86_64-ace-linux-gnu \
      build/src/host/lib/x86_64-ace-linux-gnu \
      build/host-builtins \
      build/host-runtimes \
      build/ninja \
      build/ninja-install \
      build/llvm \
      build/llvm-install \
      build/llvm-builtins \
      build/llvm-runtimes \
      build/llvm-compiler-rt \
      build/mingw \
      build/mingw-builtins \
      build/mingw-runtimes \
      build/mingw-compiler-rt \
      build/windows \
      build/vcpkg \
      build/Ace
  fi
  exit 0
fi

if [ "${1}" != "run" ]; then
  error "Unknown command: \e[1;33m${1}"
fi

verify() {
  for i in "${@}"; do
    test -e "${i}" || error "File not found: ${i}"
  done
}

# ======================================================================================================================
# downloads
# ======================================================================================================================

mkdir -p build/src/downloads

download_tar() {
  if [ ! -f "build/src/downloads/${3}" ]; then
    print "Downloading ${2} as ${3} ..."
    wget --progress=bar:force -O "build/src/downloads/${3}" "${2}" || \
      (rm -f "build/src/downloads/${3}"; error "Download failed.")
  fi
  if [ ! -d "build/src/${1}" ]; then
    print "Extracting ${3} into ${1} ..."
    mkdir "build/src/${1}"
    if [ ${4} -gt 0 ]; then
      tar xf "build/src/downloads/${3}" -C "build/src/${1}" --strip-components=${4} || \
        (rm -rf "build/src/downloads/${3}" "build/src/${1}"; error "Extraction failed.")
    else
      tar xf "build/src/downloads/${3}" -C "build/src/${1}" || \
        (rm -rf "build/src/downloads/${3}" "build/src/${1}"; error "Extraction failed.")
    fi
  fi
  verify "build/src/${1}/${5}"
}

download_tag() {
  if [ ! -d "build/src/${1}" ]; then
    print "Cloning ${2} ${3} into ${1} ..."
    git clone -c advice.detachedHead=false -b "${3}" --depth 1 "${2}" "build/src/${1}" || \
      (rm -rf "build/src/${1}"; error "Cloning failed.")
  fi
  verify "build/src/${1}/${4}"
}

download_sha() {
  if [ ! -d "build/src/${1}" ]; then
    print "Cloning ${2} ${3} into ${1} ..."
    mkdir -p "build/src/${1}"
    env --chdir="build/src/${1}" git init -b master || \
      (rm -rf "build/src/${1}"; error "Could not initialize repository.")
    env --chdir="build/src/${1}" git remote add origin "${2}" || \
      (rm -rf "build/src/${1}"; error "Could not add origin: ${2}")
    env --chdir="build/src/${1}" git fetch origin "${3}" || \
      (rm -rf "build/src/${1}"; error "Could not fetch commit: ${3}")
    env --chdir="build/src/${1}" git reset --hard FETCH_HEAD || \
      (rm -rf "build/src/${1}"; error "Could not reset to fetch head.")
  fi
  verify "build/src/${1}/${4}"
}

# ======================================================================================================================
# download_tar "name" "${NAME_URL}" "${NAME_TAR}" <strip> "CMakeLists.txt"
# download_tag "name" "${NAME_GIT}" "${NAME_TAG}" "CMakeLists.txt"
# download_sha "name" "${NAME_GIT}" "${NAME_SHA}" "CMakeLists.txt"

LLVM_VER="22.1.7"
LLVM_TAG="llvmorg-${LLVM_VER}"
LLVM_GIT="https://github.com/llvm/llvm-project"
LLVM_URL="${LLVM_GIT}/releases/download/${LLVM_TAG}/LLVM-${LLVM_VER}-Linux-X64.tar.xz"
download_tar "host" "${LLVM_URL}" "host.tar.xz" 1 "bin/clang"
download_tag "llvm" "${LLVM_GIT}" "${LLVM_TAG}" "README.md"
LLVM_RES="lib/clang/$(cmake -P src/version.cmake)"

if [ -f "src/llvm-${LLVM_VER}.patch" ] && [ ! -e build/src/llvm/ace-patch ]; then
  print "Patching llvm with src/llvm-${LLVM_VER}.patch ..."
  env --chdir=build/src/llvm git apply "${ACE}/src/llvm-${LLVM_VER}.patch"
  touch build/src/llvm/ace-patch
fi

if [ -d build/src/host/include/x86_64-unknown-linux-gnu ]; then
  rm -rf build/src/host/include/x86_64-unknown-linux-gnu
fi
if [ -d build/src/host/${LLVM_RES}/lib/x86_64-unknown-linux-gnu ]; then
  rm -rf build/src/host/${LLVM_RES}/lib/x86_64-unknown-linux-gnu
fi
if [ -d build/src/host/lib/x86_64-unknown-linux-gnu ]; then
  rm -rf build/src/host/lib/x86_64-unknown-linux-gnu
fi

NINJA_VER="1.13.2"
NINJA_TAG="v${NINJA_VER}"
NINJA_GIT="https://github.com/ninja-build/ninja"
download_tag "ninja" "${NINJA_GIT}" "${NINJA_TAG}" "CMakeLists.txt"

CLANGD_VER="0.6.0"
CLANGD_GIT="https://github.com/clangd/vscode-clangd"
download_tag "clangd" "${CLANGD_GIT}" "${CLANGD_VER}" "package.json"

MINGW_VER="14.0.0"
MINGW_TAG="v${MINGW_VER}"
MINGW_GIT="https://github.com/mingw-w64/mingw-w64"
download_tag "mingw" "${MINGW_GIT}" "${MINGW_TAG}" "configure"

POWERSHELL_VER="7.6.0"
POWERSHELL_GIT="https://github.com/PowerShell/PowerShell"
POWERSHELL_URL="${POWERSHELL_GIT}/releases/download/v${POWERSHELL_VER}/powershell-${POWERSHELL_VER}-linux-x64.tar.gz"
download_tar "powershell" "${POWERSHELL_URL}" "powershell.tar.gz" 0 "pwsh"

if [ ! -x build/src/powershell/pwsh ]; then
  chmod +x build/src/powershell/pwsh
fi

VCPKG_VER="2026.06.01"
VCPKG_GIT="https://github.com/microsoft/vcpkg"
download_tag "vcpkg" "${VCPKG_GIT}" "${VCPKG_VER}" "bootstrap-vcpkg.sh"

if [ ! -x build/src/vcpkg/vcpkg ]; then
  print "Initializing vcpkg ..."
  env --chdir=build/src/vcpkg sh bootstrap-vcpkg.sh -disableMetrics
  verify build/src/vcpkg/vcpkg
fi

if [ ! -e build/src/downloads/cmake.tar.gz ]; then
  print "Downloading cmake.tar.gz ..."
  wget -qO build/src/downloads/cmake.tar.gz \
    https://github.com/Kitware/CMake/releases/download/v4.3.3/cmake-4.3.3-linux-x86_64.tar.gz
fi

if [ ! -f build/src/downloads/cmake.zip ]; then
  print "Downloading cmake.zip ..."
  wget -qO build/src/downloads/cmake.zip \
    https://github.com/Kitware/CMake/releases/download/v4.3.3/cmake-4.3.3-windows-x86_64.zip
fi

# ======================================================================================================================
# linux
# ======================================================================================================================

if [ ! -d sys/linux ]; then
  mkdir -p sys/linux
  PACKAGES="linux-libc-dev,libc6-dev,libbsd-dev"
  PACKAGES="${PACKAGES},libudev-dev,libusb-1.0-0-dev"
  PACKAGES="${PACKAGES},libxkbcommon-dev,libxkbcommon-x11-dev,libx11-dev,libxext-dev"
  PACKAGES="${PACKAGES},libxcursor-dev,libxi-dev,libxrandr-dev,libxfixes-dev,libxrender-dev,libxss-dev,libxtst-dev"
  mmdebstrap --mode=root --variant=extract --architectures=amd64 --include="${PACKAGES}" \
    bookworm sys/linux http://mirror.yandex.ru/debian

  rm -rf \
    sys/linux/bin \
    sys/linux/sbin \
    sys/linux/dev \
    sys/linux/etc \
    sys/linux/tmp \
    sys/linux/var \
    sys/linux/usr/bin \
    sys/linux/usr/sbin \
    sys/linux/usr/share \
    sys/linux/usr/lib/mime \
    sys/linux/usr/lib/valgrind \
    sys/linux/usr/lib/x86_64-linux-gnu/gconv \
    sys/linux/usr/lib/x86_64-linux-gnu/libc.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libanl.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libBrokenLocale.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libbsd.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libcrypt.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libdl.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libg.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libm.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libmcheck.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libmd.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libmvec.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libnsl.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libpthread_nonshared.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libpthread.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libresolv.a \
    sys/linux/usr/lib/x86_64-linux-gnu/librt.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libtirpc.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libusb-1.0.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libutil.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libxcb-xkb.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libxcb.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libX*.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libm-*.a \
    sys/linux/usr/lib/x86_64-linux-gnu/libBrokenLocale.so* \
    sys/linux/lib/x86_64-linux-gnu/libBrokenLocale.so*

  # Kerberos
  rm -f sys/linux/usr/lib/x86_64-linux-gnu/libgssapi_krb5.so*
  rm -f sys/linux/usr/lib/x86_64-linux-gnu/libk5crypto.so*
  rm -f sys/linux/usr/lib/x86_64-linux-gnu/libkrb5.so*
  rm -f sys/linux/usr/lib/x86_64-linux-gnu/libkrb5support.so*
  rm -f sys/linux/lib/x86_64-linux-gnu/libkeyutils.so*
  rm -f sys/linux/lib/x86_64-linux-gnu/libcom_err.so*
  rm -rf sys/linux/usr/lib/x86_64-linux-gnu/krb5

  # RPC Framework
  rm -f sys/linux/usr/lib/x86_64-linux-gnu/pkgconfig/libtirpc.pc
  rm -f sys/linux/usr/lib/x86_64-linux-gnu/libtirpc.so*
  rm -f sys/linux/lib/x86_64-linux-gnu/libtirpc.so*
  rm -rf sys/linux/usr/include/tirpc

  # NIS/NFS Name Service
  rm -f sys/linux/usr/lib/x86_64-linux-gnu/pkgconfig/libnsl.pc
  rm -f sys/linux/usr/lib/x86_64-linux-gnu/libnsl.so*
  rm -f sys/linux/lib/x86_64-linux-gnu/libnsl.so*

  # NSS Runtime Modules
  rm -f sys/linux/usr/lib/x86_64-linux-gnu/libnss_compat.so*
  rm -f sys/linux/usr/lib/x86_64-linux-gnu/libnss_hesiod.so*
  rm -f sys/linux/lib/x86_64-linux-gnu/libnss_compat.so*
  rm -f sys/linux/lib/x86_64-linux-gnu/libnss_dns.so*
  rm -f sys/linux/lib/x86_64-linux-gnu/libnss_files.so*
  rm -f sys/linux/lib/x86_64-linux-gnu/libnss_hesiod.so*

  # Runtime Profiling
  rm -f sys/linux/lib/x86_64-linux-gnu/libpcprofile.so*

  # Runtime Malloc Debugging
  rm -f sys/linux/usr/lib/x86_64-linux-gnu/libc_malloc_debug.so*
  rm -f sys/linux/lib/x86_64-linux-gnu/libc_malloc_debug.so*

  # Runtime Threads Debugging
  rm -f sys/linux/usr/lib/x86_64-linux-gnu/libthread_db.so*
  rm -f sys/linux/lib/x86_64-linux-gnu/libthread_db.so*

  # Audit Plugin
  rm -rf sys/linux/usr/lib/x86_64-linux-gnu/audit

  # OpenSSL
  rm -f sys/linux/usr/lib/x86_64-linux-gnu/libcrypto.so*
  rm -f sys/linux/usr/lib/x86_64-linux-gnu/libssl.so*
  rm -rf sys/linux/usr/lib/x86_64-linux-gnu/engines*
  rm -rf sys/linux/usr/lib/x86_64-linux-gnu/ossl-modules

  # Fix symlinks.
  proot -r sys/linux -w / \
    -b /usr/bin/symlinks \
    -b /lib64/ld-linux-x86-64.so.2 \
    -b /lib/x86_64-linux-gnu/libc.so.6 \
    /usr/bin/symlinks -csdr /

  # Fix absolute links.
  ln -sf ../lib/x86_64-linux-gnu/ld-linux-x86-64.so.2 sys/linux/lib64/ld-linux-x86-64.so.2

  # Fix linker scripts.
  echo 'OUTPUT_FORMAT(elf64-x86-64)' > sys/linux/usr/lib/x86_64-linux-gnu/libc.so
  echo 'GROUP ( libc.so.6 libc_nonshared.a AS_NEEDED ( ld-linux-x86-64.so.2 ) )' \
    >> sys/linux/usr/lib/x86_64-linux-gnu/libc.so

  echo 'GROUP ( AS_NEEDED ( libc.so.6 ) )' > sys/linux/lib/x86_64-linux-gnu/librt.so
  echo 'GROUP ( AS_NEEDED ( libc.so.6 ) )' > sys/linux/lib/x86_64-linux-gnu/libanl.so
  echo 'GROUP ( AS_NEEDED ( libc.so.6 ) )' > sys/linux/lib/x86_64-linux-gnu/libutil.so
  echo 'GROUP ( AS_NEEDED ( libc.so.6 ) )' > sys/linux/usr/lib/x86_64-linux-gnu/libpthread.so
  echo 'GROUP ( AS_NEEDED ( libc.so.6 ) )' > sys/linux/usr/lib/x86_64-linux-gnu/libdl.so

  find sys/linux -type d -exec chmod 0755 '{}' ';'
  find sys/linux -type f -exec chmod 0644 '{}' ';'
fi

# ======================================================================================================================
# host
# ======================================================================================================================

if [ ! -e build/src/host/${LLVM_RES}/lib/x86_64-ace-linux-gnu/libclang_rt.builtins.a ]; then
  if [ ! -e build/host-builtins/build.ninja ]; then
    print "Configuring host builtins ..."
    rm -rf build/host-builtins
    cmake -GNinja -Wno-dev --no-warn-unused-cli \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX="${ACE}/build/src/host/${LLVM_RES}" \
      -DCMAKE_TOOLCHAIN_FILE="${ACE}/src/toolchains/host.cmake" \
      -DLLVM_DEFAULT_TARGET_TRIPLE="x86_64-ace-linux-gnu" \
      -DLLVM_ENABLE_RUNTIMES="compiler-rt" \
      -DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=ON \
      -DLLVM_ENABLE_WARNINGS=OFF \
      -DLLVM_ENABLE_LTO="Thin" \
      -DLLVM_INCLUDE_TESTS=OFF \
      -DLLVM_INCLUDE_DOCS=OFF \
      -DCOMPILER_RT_BUILD_BUILTINS=ON \
      -DCOMPILER_RT_BUILD_GWP_ASAN=OFF \
      -DCOMPILER_RT_BUILD_LIBFUZZER=OFF \
      -DCOMPILER_RT_BUILD_MEMPROF=OFF \
      -DCOMPILER_RT_BUILD_ORC=OFF \
      -DCOMPILER_RT_BUILD_PROFILE=OFF \
      -DCOMPILER_RT_BUILD_CTX_PROFILE=OFF \
      -DCOMPILER_RT_BUILD_SANITIZERS=OFF \
      -DCOMPILER_RT_BUILD_XRAY=OFF \
      -DCOMPILER_RT_DEFAULT_TARGET_ONLY=OFF \
      -DCAN_TARGET_x86_64=ON \
      -DACE_DISABLE_LIBCXX=ON \
      -B build/host-builtins build/src/llvm/runtimes
    verify build/host-builtins/build.ninja
  fi

  print "Installing host builtins ..."
  ninja -C build/host-builtins install/strip

  verify build/src/host/${LLVM_RES}/lib/x86_64-ace-linux-gnu/libclang_rt.builtins.a
fi

if [ ! -e build/src/host/lib/x86_64-ace-linux-gnu/libc++.a ]; then
  if [ ! -e build/host-runtimes/build.ninja ]; then
    print "Configuring host runtimes ..."
    rm -rf build/host-runtimes
    cmake -GNinja -Wno-dev \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX="${ACE}/build/src/host" \
      -DCMAKE_TOOLCHAIN_FILE="${ACE}/src/toolchains/host.cmake" \
      -DLLVM_DEFAULT_TARGET_TRIPLE="x86_64-ace-linux-gnu" \
      -DLLVM_ENABLE_RUNTIMES="libunwind;libcxxabi;libcxx" \
      -DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=ON \
      -DLLVM_ENABLE_WARNINGS=OFF \
      -DLLVM_ENABLE_LTO="Thin" \
      -DLLVM_INCLUDE_TESTS=OFF \
      -DLLVM_INCLUDE_DOCS=OFF \
      -DLIBUNWIND_ENABLE_SHARED=OFF \
      -DLIBUNWIND_ENABLE_STATIC=ON \
      -DLIBUNWIND_INSTALL_HEADERS=ON \
      -DLIBUNWIND_INSTALL_LIBRARY=ON \
      -DLIBUNWIND_USE_COMPILER_RT=ON \
      -DLIBCXXABI_ENABLE_SHARED=OFF \
      -DLIBCXXABI_ENABLE_STATIC=ON \
      -DLIBCXXABI_ENABLE_STATIC_UNWINDER=ON \
      -DLIBCXXABI_ENABLE_EXCEPTIONS=ON \
      -DLIBCXXABI_INSTALL_HEADERS=ON \
      -DLIBCXXABI_INSTALL_LIBRARY=OFF \
      -DLIBCXXABI_STATICALLY_LINK_UNWINDER_IN_STATIC_LIBRARY=ON \
      -DLIBCXXABI_USE_COMPILER_RT=ON \
      -DLIBCXXABI_USE_LLVM_UNWINDER=ON \
      -DLIBCXX_ABI_UNSTABLE=ON \
      -DLIBCXX_ABI_VERSION=2 \
      -DLIBCXX_ADDITIONAL_COMPILE_FLAGS="-march=x86-64-v3;-mavx2;-flto=thin" \
      -DLIBCXX_ENABLE_SHARED=OFF \
      -DLIBCXX_ENABLE_STATIC=ON \
      -DLIBCXX_ENABLE_STATIC_ABI_LIBRARY=ON \
      -DLIBCXX_HAS_ATOMIC_LIB=OFF \
      -DLIBCXX_INCLUDE_BENCHMARKS=OFF \
      -DLIBCXX_INSTALL_HEADERS=ON \
      -DLIBCXX_INSTALL_LIBRARY=ON \
      -DLIBCXX_INSTALL_MODULES=ON \
      -DLIBCXX_USE_COMPILER_RT=ON \
      -DACE_DISABLE_LIBCXX=ON \
      -B build/host-runtimes build/src/llvm/runtimes
    verify build/host-runtimes/build.ninja
  fi

  print "Installing host runtimes ..."
  ninja -C build/host-runtimes install/strip
  verify build/src/host/lib/x86_64-ace-linux-gnu/libc++.a
  verify build/src/host/lib/x86_64-ace-linux-gnu/libunwind.a
fi

if [ ! -e bin/ninja ]; then
  if [ ! -e build/ninja-install/bin/ninja ]; then
    if [ ! -e build/ninja/build.ninja ]; then
      print "Configuring ninja ..."
      cmake -GNinja -Wno-dev \
        -DBUILD_TESTING=OFF \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="${ACE}/build/ninja-install" \
        -DCMAKE_TOOLCHAIN_FILE="${ACE}/src/toolchains/host.cmake" \
        -B build/ninja build/src/ninja
      verify build/ninja/build.ninja
    fi

    print "Installing ninja ..."
    ninja -C build/ninja install/strip
    verify build/ninja-install/bin/ninja
  fi

  mkdir -p bin
  build/src/host/bin/llvm-strip --strip-all -o bin/ninja build/ninja-install/bin/ninja
fi

# ======================================================================================================================
# llvm
# ======================================================================================================================

if [ ! -f build/vcpkg/host.txt ]; then
  VCPKG_DISABLE_METRICS=1 \
  VCPKG_FORCE_SYSTEM_BINARIES=1 \
  VCPKG_WORKS_SYSTEM_BINARIES=1 \
  VCPKG_ROOT="${ACE}/build/src/vcpkg" \
  PKG_CONFIG_SYSROOT_DIR="${ACE}/sys/linux" \
  PKG_CONFIG_PATH="${ACE}/sys/linux/usr/lib/x86_64-linux-gnu/pkgconfig" \
  PATH="${ACE}/build/src/powershell:${PATH}" \
  build/src/vcpkg/vcpkg install \
    --no-print-usage \
    --overlay-ports="${ACE}/src/ports" \
    --overlay-triplets="${ACE}/src/triplets" \
    --downloads-root="${ACE}/build/downloads" \
    --x-buildtrees-root="${ACE}/build/vcpkg/buildtrees" \
    --x-packages-root="${ACE}/build/vcpkg/packages" \
    --x-install-root="${ACE}/build/vcpkg" \
    --feature-flags=-binarycaching \
    --host-triplet=host \
    --triplet=host \
    expat[core] libxml2[core] \
    zlib[core] liblzma[core] zstd[core] \
    readline[core] readline-unix[core] libedit[core] \
    ncurses[core,check-size] ncurses-narrow[core,check-size] lua[core,cpp,tools] yasm[core,tools]

  find build/vcpkg/buildtrees/lua/src -name lua.hpp -print -quit | while read file; do
    cp -a "${file}" build/vcpkg/host/include/
  done
  verify build/vcpkg/host/include/lua.hpp

  mkdir -p bin
  build/src/host/bin/llvm-strip --strip-all -o bin/lua build/vcpkg/host/tools/lua/lua
  build/src/host/bin/llvm-strip --strip-all -o bin/luac build/vcpkg/host/tools/lua/luac
  build/src/host/bin/llvm-strip --strip-all -o bin/vsyasm build/vcpkg/host/tools/yasm/vsyasm
  build/src/host/bin/llvm-strip --strip-all -o bin/ytasm build/vcpkg/host/tools/yasm/ytasm
  build/src/host/bin/llvm-strip --strip-all -o bin/yasm build/vcpkg/host/tools/yasm/yasm

  env --chdir=build/vcpkg find host > build/vcpkg/host.txt
fi

if [ ! -e bin/clang ]; then
  if [ ! -e build/llvm/build.ninja ]; then
    print "Configuring llvm ..."
    rm -rf build/llvm
    cmake -GNinja -Wno-dev --no-warn-unused-cli \
      -DCMAKE_INSTALL_PREFIX="${ACE}/build/llvm-install" \
      -B build/llvm -S build/src/llvm/llvm -C src/build.cmake
    verify build/llvm/build.ninja
  fi

  print "Building llvm instrumented profile data ..."
  ninja -C build/llvm stage2-instrumented-generate-profdata

  print "Installing llvm ..."
  STAGE2=build/llvm/tools/clang/stage2-instrumented-bins/tools/clang/stage2-bins
  mkdir -p "${STAGE2}/${LLVM_RES}/lib" "${STAGE2}/include" "${STAGE2}/lib"
  ln -sfn "${ACE}/build/llvm/include/c++" "${STAGE2}/include/c++"
  ln -sfn "${ACE}/build/llvm/include/x86_64-ace-linux-gnu" "${STAGE2}/include/x86_64-ace-linux-gnu"
  ln -sfn "${ACE}/build/llvm/${LLVM_RES}/lib/x86_64-ace-linux-gnu" "${STAGE2}/${LLVM_RES}/lib/x86_64-ace-linux-gnu"
  ln -sfn "${ACE}/build/llvm/lib/x86_64-ace-linux-gnu" "${STAGE2}/lib/x86_64-ace-linux-gnu"
  ln -sfn "${ACE}/sys" "${STAGE2}/sys"
  ninja -C build/llvm stage2-install
  ninja -C build/llvm install-dsymutil-stripped
  verify build/llvm-install/bin/clang
  verify build/llvm-install/bin/dsymutil

  print "Stripping llvm binaries ..."
  rm -f bin/clang
  cp -a build/llvm-install/bin/clang-22 bin/clang
  for i in clang-format clang-query clang-scan-deps clang-tidy clang++ clangd ld.lld lld lld-link dsymutil \
    llvm-ar llvm-cov llvm-cvtres llvm-cxxfilt llvm-dlltool llvm-dwarfdump llvm-dwp llvm-lib llvm-ml llvm-ml64 \
    llvm-mt llvm-nm llvm-objcopy llvm-objdump llvm-profdata llvm-ranlib llvm-rc llvm-readelf llvm-readobj \
    llvm-size llvm-strings llvm-strip llvm-symbolizer llvm-windres lldb lldb-argdumper lldb-dap lldb-server
  do
    rm -f bin/${i}
    cp -a build/llvm-install/bin/${i} bin/
  done

  find bin -maxdepth 1 -type f -exec file {} + \
    | awk -F: '/ELF/{print $1}' \
    | xargs build/src/host/bin/llvm-strip --strip-all

  mkdir -p lib
  rm -rf lib/lua
  cp -a build/llvm-install/lib/lua lib/
  cp -a build/llvm-install/lib/libclang.so* lib/
  cp -a build/llvm-install/lib/liblldb.so* lib/

  find lib -maxdepth 1 -type f -name "*.so*" -exec file {} + \
    | awk -F: '/ELF.*shared object/{print $1}' \
    | xargs bin/llvm-strip --strip-all

  mkdir -p ${LLVM_RES}
  rm -rf ${LLVM_RES}/include
  cp -a build/llvm-install/${LLVM_RES}/include ${LLVM_RES}/

  verify bin/clang
fi

if [ ! -e ${LLVM_RES}/lib/x86_64-ace-linux-gnu/libclang_rt.builtins.a ]; then
  if [ ! -e build/llvm-builtins/build.ninja ]; then
    print "Configuring llvm builtins ..."
    rm -rf build/llvm-builtins
    cmake -GNinja -Wno-dev --no-warn-unused-cli \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX="${ACE}/${LLVM_RES}" \
      -DCMAKE_TOOLCHAIN_FILE="${ACE}/src/toolchains/linux.cmake" \
      -DLLVM_DEFAULT_TARGET_TRIPLE="x86_64-ace-linux-gnu" \
      -DLLVM_ENABLE_RUNTIMES="compiler-rt" \
      -DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=ON \
      -DLLVM_ENABLE_WARNINGS=OFF \
      -DLLVM_ENABLE_LTO=OFF \
      -DLLVM_INCLUDE_TESTS=OFF \
      -DLLVM_INCLUDE_DOCS=OFF \
      -DCOMPILER_RT_BUILD_BUILTINS=ON \
      -DCOMPILER_RT_BUILD_GWP_ASAN=OFF \
      -DCOMPILER_RT_BUILD_LIBFUZZER=OFF \
      -DCOMPILER_RT_BUILD_MEMPROF=OFF \
      -DCOMPILER_RT_BUILD_ORC=OFF \
      -DCOMPILER_RT_BUILD_PROFILE=OFF \
      -DCOMPILER_RT_BUILD_CTX_PROFILE=OFF \
      -DCOMPILER_RT_BUILD_SANITIZERS=OFF \
      -DCOMPILER_RT_BUILD_XRAY=OFF \
      -DCOMPILER_RT_DEFAULT_TARGET_ONLY=OFF \
      -DCAN_TARGET_x86_64=ON \
      -DACE_DISABLE_AVX2=ON \
      -DACE_DISABLE_IPO=ON \
      -DACE_DISABLE_VISIBILITY=ON \
      -B build/llvm-builtins build/src/llvm/runtimes
    verify build/llvm-builtins/build.ninja
  fi

  print "Installing llvm builtins ..."
  ninja -C build/llvm-builtins install/strip

  verify ${LLVM_RES}/lib/x86_64-ace-linux-gnu/libclang_rt.builtins.a
fi

if [ ! -e lib/x86_64-ace-linux-gnu/libc++.so ]; then
  if [ ! -e build/llvm-runtimes/build.ninja ]; then
    print "Configuring llvm runtimes ..."
    rm -rf build/llvm-runtimes
    cmake -GNinja -Wno-dev \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX="${ACE}" \
      -DCMAKE_TOOLCHAIN_FILE="${ACE}/src/toolchains/linux.cmake" \
      -DLLVM_DEFAULT_TARGET_TRIPLE="x86_64-ace-linux-gnu" \
      -DLLVM_ENABLE_RUNTIMES="libunwind;libcxxabi;libcxx" \
      -DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=ON \
      -DLLVM_ENABLE_WARNINGS=OFF \
      -DLLVM_ENABLE_LTO=OFF \
      -DLLVM_INCLUDE_TESTS=OFF \
      -DLLVM_INCLUDE_DOCS=OFF \
      -DLIBUNWIND_ENABLE_SHARED=ON \
      -DLIBUNWIND_ENABLE_STATIC=ON \
      -DLIBUNWIND_INSTALL_HEADERS=ON \
      -DLIBUNWIND_INSTALL_LIBRARY=ON \
      -DLIBUNWIND_USE_COMPILER_RT=ON \
      -DLIBCXXABI_ENABLE_SHARED=OFF \
      -DLIBCXXABI_ENABLE_STATIC=ON \
      -DLIBCXXABI_ENABLE_STATIC_UNWINDER=ON \
      -DLIBCXXABI_ENABLE_EXCEPTIONS=ON \
      -DLIBCXXABI_INSTALL_HEADERS=ON \
      -DLIBCXXABI_INSTALL_LIBRARY=OFF \
      -DLIBCXXABI_STATICALLY_LINK_UNWINDER_IN_STATIC_LIBRARY=ON \
      -DLIBCXXABI_USE_COMPILER_RT=ON \
      -DLIBCXXABI_USE_LLVM_UNWINDER=ON \
      -DLIBCXX_ABI_UNSTABLE=ON \
      -DLIBCXX_ABI_VERSION=2 \
      -DLIBCXX_ADDITIONAL_COMPILE_FLAGS="-march=x86-64-v3;-mavx2;-fomit-frame-pointer;-flto;-fstrict-vtable-pointers;-fwhole-program-vtables" \
      -DLIBCXX_ENABLE_SHARED=ON \
      -DLIBCXX_ENABLE_STATIC=ON \
      -DLIBCXX_ENABLE_STATIC_ABI_LIBRARY=ON \
      -DLIBCXX_HAS_ATOMIC_LIB=OFF \
      -DLIBCXX_INCLUDE_BENCHMARKS=OFF \
      -DLIBCXX_INSTALL_HEADERS=ON \
      -DLIBCXX_INSTALL_LIBRARY=ON \
      -DLIBCXX_INSTALL_MODULES=ON \
      -DLIBCXX_USE_COMPILER_RT=ON \
      -DACE_DISABLE_AVX2=ON \
      -DACE_DISABLE_IPO=ON \
      -DACE_DISABLE_VISIBILITY=ON \
      -B build/llvm-runtimes build/src/llvm/runtimes
    verify build/llvm-runtimes/build.ninja
  fi

  print "Installing llvm runtimes ..."
  ninja -C build/llvm-runtimes install/strip
  verify lib/x86_64-ace-linux-gnu/libunwind.a
  verify lib/x86_64-ace-linux-gnu/libc++.so
  verify lib/x86_64-ace-linux-gnu/libc++.a
  verify share/libc++/v1/std.compat.cppm
  verify share/libc++/v1/std.cppm

  sed -i '1s/^/\# 1 "std.cppm" 1 3\n/' share/libc++/v1/std.cppm
  sed -i '1s/^/\# 1 "std.compat.cppm" 1 3\n/' share/libc++/v1/std.compat.cppm

  mkdir -p lib/x86_64-ace-linux-gnu/static
  mv lib/x86_64-ace-linux-gnu/libunwind.a lib/x86_64-ace-linux-gnu/static/
  mv lib/x86_64-ace-linux-gnu/libc++.a lib/x86_64-ace-linux-gnu/static/
fi

if [ ! -e ${LLVM_RES}/lib/x86_64-ace-linux-gnu/libclang_rt.profile.a ]; then
  if [ ! -e build/llvm-compiler-rt/build.ninja ]; then
    print "Configuring llvm compiler-rt ..."
    rm -rf build/llvm-compiler-rt
    cmake -GNinja -Wno-dev \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX="${ACE}/${LLVM_RES}" \
      -DCMAKE_TOOLCHAIN_FILE="${ACE}/src/toolchains/linux.cmake" \
      -DLLVM_DEFAULT_TARGET_TRIPLE="x86_64-ace-linux-gnu" \
      -DLLVM_ENABLE_RUNTIMES="compiler-rt" \
      -DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=ON \
      -DLLVM_ENABLE_WARNINGS=OFF \
      -DLLVM_ENABLE_LTO=OFF \
      -DLLVM_INCLUDE_TESTS=OFF \
      -DLLVM_INCLUDE_DOCS=OFF \
      -DCOMPILER_RT_BUILD_BUILTINS=OFF \
      -DCOMPILER_RT_BUILD_GWP_ASAN=OFF \
      -DCOMPILER_RT_BUILD_LIBFUZZER=OFF \
      -DCOMPILER_RT_BUILD_MEMPROF=OFF \
      -DCOMPILER_RT_BUILD_ORC=OFF \
      -DCOMPILER_RT_BUILD_PROFILE=ON \
      -DCOMPILER_RT_BUILD_CTX_PROFILE=OFF \
      -DCOMPILER_RT_BUILD_SANITIZERS=OFF \
      -DCOMPILER_RT_BUILD_XRAY=OFF \
      -DCOMPILER_RT_DEFAULT_TARGET_ONLY=OFF \
      -DCAN_TARGET_x86_64=ON \
      -DACE_DISABLE_AVX2=ON \
      -DACE_DISABLE_IPO=ON \
      -DACE_DISABLE_VISIBILITY=ON \
      -B build/llvm-compiler-rt build/src/llvm/runtimes
    verify build/llvm-compiler-rt/build.ninja
  fi

  print "Installing llvm compiler-rt ..."
  ninja -C build/llvm-compiler-rt install/strip
  verify ${LLVM_RES}/lib/x86_64-ace-linux-gnu/libclang_rt.profile.a
fi

if [ ! -f build/vcpkg/linux.txt ]; then
  print "Building linux ports ..."
  VCPKG_DISABLE_METRICS=1 \
  VCPKG_FORCE_SYSTEM_BINARIES=1 \
  VCPKG_WORKS_SYSTEM_BINARIES=1 \
  VCPKG_ROOT="${ACE}/build/src/vcpkg" \
  PATH="${ACE}/build/src/powershell:${PATH}" \
  build/src/vcpkg/vcpkg install \
    --no-print-usage \
    --overlay-ports="${ACE}/src/ports" \
    --overlay-triplets="${ACE}/src/triplets" \
    --downloads-root="${ACE}/build/downloads" \
    --x-buildtrees-root="${ACE}/build/vcpkg/buildtrees" \
    --x-packages-root="${ACE}/build/vcpkg/packages" \
    --x-install-root="${ACE}/build/vcpkg" \
    --feature-flags=-binarycaching \
    --host-triplet=linux \
    --triplet=linux \
    zlib[core] bzip2[core] liblzma[core] lz4[core] brotli[core] zstd[core] libdeflate[core,compression,decompression,gzip,zlib] \
    libjpeg-turbo[core] libpng[core] imath[core] openjph[core] openexr[core] libyuv[core] aom[core] libavif[core,aom] draco[core] \
    freetype[core,zlib,bzip2,brotli,png,subpixel-rendering] harfbuzz[core,freetype] lunasvg[core] plutovg[core] plutosvg[core] \
    utf8proc[core] openssl[core,tools] spirv-headers[core] spirv-tools[core,tools] glslang[core,opt,tools] shaderc[core] \
    volk[core] vulkan-headers[core] vulkan-utility-libraries[core] vulkan-memory-allocator[core] \
    convectionkernels[core] meshoptimizer[core] recastnavigation[core] polyclipping[core] \
    simdjson[core,deprecated,threads,utf8-validation] fastgltf[core] glm[core] \
    egl-registry[core] opengl-registry[core] ktx[core,vulkan] sdl3[core] \
    liburing[core] expat[core] libffi[core] \
    wayland-protocols[core,force-build] \
    wayland[core,force-build]

  bin/llvm-strip --strip-all -o bin/glslc build/vcpkg/linux/tools/shaderc/glslc
  bin/llvm-strip --strip-all -o bin/glslang build/vcpkg/linux/tools/glslang/glslang
  bin/llvm-strip --strip-all -o bin/openssl build/vcpkg/linux/tools/openssl/openssl
  bin/llvm-strip --strip-all -o bin/spirv-as build/vcpkg/linux/tools/spirv-tools/spirv-as
  bin/llvm-strip --strip-all -o bin/spirv-cfg build/vcpkg/linux/tools/spirv-tools/spirv-cfg
  bin/llvm-strip --strip-all -o bin/spirv-diff build/vcpkg/linux/tools/spirv-tools/spirv-diff
  bin/llvm-strip --strip-all -o bin/spirv-dis build/vcpkg/linux/tools/spirv-tools/spirv-dis
  bin/llvm-strip --strip-all -o bin/spirv-link build/vcpkg/linux/tools/spirv-tools/spirv-link
  bin/llvm-strip --strip-all -o bin/spirv-lint build/vcpkg/linux/tools/spirv-tools/spirv-lint
  bin/llvm-strip --strip-all -o bin/spirv-objdump build/vcpkg/linux/tools/spirv-tools/spirv-objdump
  bin/llvm-strip --strip-all -o bin/spirv-opt build/vcpkg/linux/tools/spirv-tools/spirv-opt
  bin/llvm-strip --strip-all -o bin/spirv-reduce build/vcpkg/linux/tools/spirv-tools/spirv-reduce
  bin/llvm-strip --strip-all -o bin/spirv-val build/vcpkg/linux/tools/spirv-tools/spirv-val
  find bin -exec chmod 0755 '{}' ';'

  rm -rf sys/linux/include
  cp -a build/vcpkg/linux/include sys/linux/
  find sys/linux/include -type d -exec chmod 0755 '{}' ';'
  find sys/linux/include -type f -exec chmod 0644 '{}' ';'

  mkdir -p sys/linux/lib/debug; chmod 0755 sys/linux/lib/debug
  find build/vcpkg/linux/debug/lib -maxdepth 1 -name '*.a' | while read path; do
    file=$(basename "${path}")
    if [ -h "${path}" ]; then
      cp -a "${path}" sys/linux/lib/debug/
    else
      bin/llvm-strip --strip-debug -o "sys/linux/lib/debug/${file}" "${path}"
    fi
    chmod 0644 "sys/linux/lib/debug/${file}"
  done

  mkdir -p sys/linux/lib/release; chmod 0755 sys/linux/lib/release
  find build/vcpkg/linux/lib -maxdepth 1 -name '*.a' | while read path; do
    file=$(basename "${path}")
    cp -a "${path}" sys/linux/lib/release/
    chmod 0644 "sys/linux/lib/release/${file}"
  done
  env --chdir=build/vcpkg find linux > build/vcpkg/linux.txt
fi

# ======================================================================================================================
# mingw
# ======================================================================================================================

MINGW_LFLAGS="--target=x86_64-w64-windows-gnu --sysroot=${ACE}/sys/mingw"
MINGW_CFLAGS="-O3 -DNDEBUG ${MINGW_LFLAGS} -fms-compatibility-version=19.50 -fomit-frame-pointer"
MINGW_RFLAGS="-I${ACE}/sys/mingw/include"

if [ ! -e build/mingw/headers/Makefile ]; then
  print "Configuring mingw headers ..."
  mkdir -p build/mingw/headers
  env --chdir=build/mingw/headers ../../src/mingw/mingw-w64-headers/configure \
    CC="${ACE}/bin/clang" \
    AR="${ACE}/bin/llvm-ar" \
    NM="${ACE}/bin/llvm-nm" \
    RC="${ACE}/bin/llvm-windres" \
    RANLIB="${ACE}/bin/llvm-ranlib" \
    OBJCOPY="${ACE}/bin/llvm-objcopy" \
    OBJDUMP="${ACE}/bin/llvm-objdump" \
    DLLTOOL="${ACE}/bin/llvm-dlltool" \
    DSYMUTIL="${ACE}/bin/dsymutil" \
    STRIP="${ACE}/bin/llvm-strip" \
    SIZE="${ACE}/bin/llvm-size" \
    CFLAGS="${MINGW_CFLAGS}" \
    LDFLAGS="${MINGW_LFLAGS}" \
    LIBTOOLFLAGS="${MINGW_LFLAGS}" \
    RCFLAGS="${MINGW_RFLAGS}" \
    --with-default-win32-winnt="0x0A00" \
    --with-default-msvcrt="ucrt" \
    --prefix="${ACE}/sys/mingw" \
    --host="x86_64-w64-mingw32" \
    --enable-idl \
    > build/mingw/headers/configure.log 2>&1
  verify build/mingw/headers/Makefile
fi

if [ ! -e sys/mingw/include/stddef.h ]; then
  print "Installing mingw headers ..."
  env --chdir=build/mingw/headers make -j17 install-strip \
    > build/mingw/headers/make-install-strip.log 2>&1
  verify sys/mingw/include/stddef.h
fi

if [ ! -e build/mingw/crt/Makefile ]; then
  print "Configuring mingw crt ..."
  mkdir -p build/mingw/crt
  env --chdir=build/mingw/crt ../../src/mingw/mingw-w64-crt/configure \
    CC="${ACE}/bin/clang" \
    AR="${ACE}/bin/llvm-ar" \
    NM="${ACE}/bin/llvm-nm" \
    RC="${ACE}/bin/llvm-windres" \
    RANLIB="${ACE}/bin/llvm-ranlib" \
    OBJCOPY="${ACE}/bin/llvm-objcopy" \
    OBJDUMP="${ACE}/bin/llvm-objdump" \
    DLLTOOL="${ACE}/bin/llvm-dlltool" \
    DSYMUTIL="${ACE}/bin/dsymutil" \
    STRIP="${ACE}/bin/llvm-strip" \
    SIZE="${ACE}/bin/llvm-size" \
    CFLAGS="${MINGW_CFLAGS}" \
    LDFLAGS="${MINGW_LFLAGS}" \
    LIBTOOLFLAGS="${MINGW_LFLAGS}" \
    RCFLAGS="${MINGW_RFLAGS}" \
    --with-default-msvcrt="ucrt" \
    --prefix="${ACE}/sys/mingw" \
    --host="x86_64-w64-mingw32" \
    --disable-lib32 \
    --enable-lib64 \
    > build/mingw/crt/configure.log 2>&1
  verify build/mingw/crt/Makefile
fi

if [ ! -e sys/mingw/lib/libntdll.a ]; then
  print "Installing mingw crt ..."
  env --chdir=build/mingw/crt make -j17 install-strip \
    > build/mingw/crt/make-install-strip.log 2>&1
  verify sys/mingw/lib/libntdll.a
fi

if [ ! -e build/mingw/tools/Makefile ]; then
  print "Configuring mingw tools ..."
  mkdir -p build/mingw/tools
  env --chdir=build/mingw/tools ../../src/mingw/configure \
    CC="${ACE}/bin/clang" \
    AR="${ACE}/bin/llvm-ar" \
    NM="${ACE}/bin/llvm-nm" \
    RANLIB="${ACE}/bin/llvm-ranlib" \
    OBJCOPY="${ACE}/bin/llvm-objcopy" \
    OBJDUMP="${ACE}/bin/llvm-objdump" \
    STRIP="${ACE}/bin/llvm-strip" \
    SIZE="${ACE}/bin/llvm-size" \
    CFLAGS="-O3 -march=x86-64-v3 -mavx2 -flto" \
    --with-default-win32-winnt="0x0A00" \
    --with-default-msvcrt="ucrt" \
    --prefix="${ACE}" \
    --with-tools="all" \
    --without-libraries \
    --without-headers \
    --without-crt \
    > build/mingw/tools/configure.log 2>&1
  verify build/mingw/tools/Makefile
fi

if [ ! -e bin/genidl ]; then
  print "Installing mingw tools ..."
  env --chdir=build/mingw/tools make -j17 install-strip \
    > build/mingw/tools/make-install-strip.log 2>&1
  verify bin/genidl
fi

if [ ! -e ${LLVM_RES}/lib/x86_64-w64-windows-gnu/libclang_rt.builtins.a ]; then
  if [ ! -e build/mingw-builtins/build.ninja ]; then
    print "Configuring mingw builtins ..."
    rm -rf build/mingw-builtins
    cmake -GNinja -Wno-dev --no-warn-unused-cli \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX="${ACE}/${LLVM_RES}" \
      -DCMAKE_TOOLCHAIN_FILE="${ACE}/src/toolchains/mingw.cmake" \
      -DLLVM_DEFAULT_TARGET_TRIPLE="x86_64-w64-windows-gnu" \
      -DLLVM_ENABLE_RUNTIMES="compiler-rt" \
      -DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=ON \
      -DLLVM_ENABLE_WARNINGS=OFF \
      -DLLVM_ENABLE_LTO=OFF \
      -DLLVM_INCLUDE_TESTS=OFF \
      -DLLVM_INCLUDE_DOCS=OFF \
      -DCOMPILER_RT_BUILD_BUILTINS=ON \
      -DCOMPILER_RT_BUILD_GWP_ASAN=OFF \
      -DCOMPILER_RT_BUILD_LIBFUZZER=OFF \
      -DCOMPILER_RT_BUILD_MEMPROF=OFF \
      -DCOMPILER_RT_BUILD_ORC=OFF \
      -DCOMPILER_RT_BUILD_PROFILE=OFF \
      -DCOMPILER_RT_BUILD_CTX_PROFILE=OFF \
      -DCOMPILER_RT_BUILD_SANITIZERS=OFF \
      -DCOMPILER_RT_BUILD_XRAY=OFF \
      -DCOMPILER_RT_DEFAULT_TARGET_ONLY=OFF \
      -DCAN_TARGET_x86_64=ON \
      -DACE_DISABLE_AVX2=ON \
      -DACE_DISABLE_IPO=ON \
      -DACE_DISABLE_VISIBILITY=ON \
      -B build/mingw-builtins build/src/llvm/runtimes
    verify build/mingw-builtins/build.ninja
  fi

  print "Installing mingw builtins ..."
  ninja -C build/mingw-builtins install/strip
  verify ${LLVM_RES}/lib/x86_64-w64-windows-gnu/libclang_rt.builtins.a
fi

if [ ! -e sys/mingw/lib/static/libc++.a ]; then
  if [ ! -e build/mingw-runtimes/build.ninja ]; then
    print "Configuring mingw runtimes ..."
    rm -rf build/mingw-runtimes
    cmake -GNinja -Wno-dev \
      -DACE_DISABLE_IPO=ON \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX="${ACE}/sys/mingw" \
      -DCMAKE_TOOLCHAIN_FILE="${ACE}/src/toolchains/mingw.cmake" \
      -DLLVM_DEFAULT_TARGET_TRIPLE="x86_64-w64-windows-gnu" \
      -DLLVM_ENABLE_RUNTIMES="libunwind;libcxxabi;libcxx" \
      -DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=OFF \
      -DLLVM_ENABLE_WARNINGS=OFF \
      -DLLVM_ENABLE_LTO=OFF \
      -DLLVM_INCLUDE_TESTS=OFF \
      -DLLVM_INCLUDE_DOCS=OFF \
      -DLIBUNWIND_ENABLE_SHARED=ON \
      -DLIBUNWIND_ENABLE_STATIC=ON \
      -DLIBUNWIND_INSTALL_HEADERS=ON \
      -DLIBUNWIND_INSTALL_LIBRARY=ON \
      -DLIBUNWIND_USE_COMPILER_RT=ON \
      -DLIBCXXABI_ENABLE_SHARED=OFF \
      -DLIBCXXABI_ENABLE_STATIC=ON \
      -DLIBCXXABI_ENABLE_STATIC_UNWINDER=ON \
      -DLIBCXXABI_ENABLE_EXCEPTIONS=ON \
      -DLIBCXXABI_INSTALL_HEADERS=ON \
      -DLIBCXXABI_INSTALL_LIBRARY=OFF \
      -DLIBCXXABI_STATICALLY_LINK_UNWINDER_IN_STATIC_LIBRARY=ON \
      -DLIBCXXABI_USE_COMPILER_RT=ON \
      -DLIBCXXABI_USE_LLVM_UNWINDER=ON \
      -DLIBCXX_ABI_UNSTABLE=ON \
      -DLIBCXX_ABI_VERSION=2 \
      -DLIBCXX_ADDITIONAL_COMPILE_FLAGS="-march=x86-64-v3;-mavx2;-fomit-frame-pointer;-flto;-fstrict-vtable-pointers;-fwhole-program-vtables" \
      -DLIBCXX_ENABLE_SHARED=ON \
      -DLIBCXX_ENABLE_STATIC=ON \
      -DLIBCXX_ENABLE_STATIC_ABI_LIBRARY=ON \
      -DLIBCXX_HAS_ATOMIC_LIB=OFF \
      -DLIBCXX_INCLUDE_BENCHMARKS=OFF \
      -DLIBCXX_INSTALL_HEADERS=ON \
      -DLIBCXX_INSTALL_LIBRARY=ON \
      -DLIBCXX_INSTALL_MODULES=ON \
      -DLIBCXX_USE_COMPILER_RT=ON \
      -DACE_DISABLE_AVX2=ON \
      -DACE_DISABLE_IPO=ON \
      -DACE_DISABLE_VISIBILITY=ON \
      -B build/mingw-runtimes build/src/llvm/runtimes
    verify build/mingw-runtimes/build.ninja
  fi

  print "Installing mingw runtimes ..."
  ninja -C build/mingw-runtimes install/strip
  verify sys/mingw/share/libc++/v1/std.compat.cppm
  verify sys/mingw/share/libc++/v1/std.cppm
  verify sys/mingw/lib/libunwind.dll.a
  verify sys/mingw/bin/libunwind.dll
  verify sys/mingw/lib/libunwind.a
  verify sys/mingw/lib/libc++.dll.a
  verify sys/mingw/bin/libc++.dll
  verify sys/mingw/lib/libc++.a

  sed -i '1s/^/\# 1 "std.cppm" 1 3\n/' sys/mingw/share/libc++/v1/std.cppm
  sed -i '1s/^/\# 1 "std.compat.cppm" 1 3\n/' sys/mingw/share/libc++/v1/std.compat.cppm

  mkdir -p sys/mingw/lib/static
  mv sys/mingw/lib/libunwind.a sys/mingw/lib/static/
  mv sys/mingw/lib/libc++.a sys/mingw/lib/static/
fi

if [ ! -e ${LLVM_RES}/lib/x86_64-w64-windows-gnu/libclang_rt.profile.a ]; then
  if [ ! -e build/mingw-compiler-rt/build.ninja ]; then
    print "Configuring mingw compiler-rt ..."
    rm -rf build/mingw-compiler-rt
    cmake -GNinja -Wno-dev \
      -DACE_DISABLE_IPO=ON \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX="${ACE}/${LLVM_RES}" \
      -DCMAKE_TOOLCHAIN_FILE="${ACE}/src/toolchains/mingw.cmake" \
      -DLLVM_DEFAULT_TARGET_TRIPLE="x86_64-w64-windows-gnu" \
      -DLLVM_ENABLE_RUNTIMES="compiler-rt" \
      -DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=ON \
      -DLLVM_ENABLE_WARNINGS=OFF \
      -DLLVM_ENABLE_LTO=OFF \
      -DLLVM_INCLUDE_TESTS=OFF \
      -DLLVM_INCLUDE_DOCS=OFF \
      -DCOMPILER_RT_BUILD_BUILTINS=OFF \
      -DCOMPILER_RT_BUILD_GWP_ASAN=OFF \
      -DCOMPILER_RT_BUILD_LIBFUZZER=OFF \
      -DCOMPILER_RT_BUILD_MEMPROF=OFF \
      -DCOMPILER_RT_BUILD_ORC=OFF \
      -DCOMPILER_RT_BUILD_PROFILE=ON \
      -DCOMPILER_RT_BUILD_CTX_PROFILE=OFF \
      -DCOMPILER_RT_BUILD_SANITIZERS=OFF \
      -DCOMPILER_RT_BUILD_XRAY=OFF \
      -DCOMPILER_RT_DEFAULT_TARGET_ONLY=OFF \
      -DCAN_TARGET_x86_64=ON \
      -DACE_DISABLE_AVX2=ON \
      -DACE_DISABLE_IPO=ON \
      -DACE_DISABLE_VISIBILITY=ON \
      -B build/mingw-compiler-rt build/src/llvm/runtimes
    verify build/mingw-compiler-rt/build.ninja
  fi

  print "Installing mingw compiler-rt ..."
  ninja -C build/mingw-compiler-rt install/strip
  verify ${LLVM_RES}/lib/x86_64-w64-windows-gnu/libclang_rt.profile.a
fi

if [ ! -f build/vcpkg/mingw.txt ]; then
  print "Building mingw ports ..."
  VCPKG_DISABLE_METRICS=1 \
  VCPKG_FORCE_SYSTEM_BINARIES=1 \
  VCPKG_WORKS_SYSTEM_BINARIES=1 \
  VCPKG_ROOT="${ACE}/build/src/vcpkg" \
  PATH="${ACE}/build/src/powershell:${PATH}" \
  build/src/vcpkg/vcpkg install \
    --no-print-usage \
    --overlay-ports="${ACE}/src/ports" \
    --overlay-triplets="${ACE}/src/triplets" \
    --downloads-root="${ACE}/build/downloads" \
    --x-buildtrees-root="${ACE}/build/vcpkg/buildtrees" \
    --x-packages-root="${ACE}/build/vcpkg/packages" \
    --x-install-root="${ACE}/build/vcpkg" \
    --feature-flags=-binarycaching \
    --host-triplet=linux \
    --triplet=mingw \
    zlib[core] bzip2[core] liblzma[core] lz4[core] brotli[core] zstd[core] libdeflate[core,compression,decompression,gzip,zlib] \
    libjpeg-turbo[core] libpng[core] imath[core] openjph[core] openexr[core] libyuv[core] aom[core] libavif[core,aom] draco[core] \
    freetype[core,zlib,bzip2,brotli,png,subpixel-rendering] harfbuzz[core,freetype] lunasvg[core] plutovg[core] plutosvg[core] \
    utf8proc[core] openssl[core,tools] spirv-headers[core] spirv-tools[core,tools] glslang[core,opt,tools] shaderc[core] \
    volk[core] vulkan-headers[core] vulkan-utility-libraries[core] vulkan-memory-allocator[core] \
    convectionkernels[core] meshoptimizer[core] recastnavigation[core] polyclipping[core] \
    simdjson[core,deprecated,threads,utf8-validation] fastgltf[core] glm[core] \
    egl-registry[core] opengl-registry[core] ktx[core,vulkan] sdl3[core]

  find build/vcpkg/mingw/include -mindepth 1 -maxdepth 1 | while read path; do
    name=$(basename "${path}")
    rm -rf "sys/mingw/include/${name}"
    cp -R "${path}" sys/mingw/include/
  done

  find sys/mingw/bin -exec chmod 0755 '{}' ';'
  find sys/mingw/include sys/mingw/lib sys/mingw/share -type d -exec chmod 0755 '{}' ';'
  find sys/mingw/include sys/mingw/lib sys/mingw/share -type f -exec chmod 0644 '{}' ';'

  mkdir -p sys/mingw/lib/debug; chmod 0755 sys/mingw/lib/debug
  find build/vcpkg/mingw/debug/lib -maxdepth 1 -name '*.a' | while read path; do
    file=$(basename "${path}")
    if [ -h "${path}" ]; then
      cp -a "${path}" sys/mingw/lib/debug/
    else
      bin/llvm-strip --strip-debug -o "sys/mingw/lib/debug/${file}" "${path}"
    fi
    chmod 0644 "sys/mingw/lib/debug/${file}"
  done

  mkdir -p sys/mingw/lib/release; chmod 0755 sys/mingw/lib/release
  find build/vcpkg/mingw/lib -maxdepth 1 -name '*.a' | while read path; do
    file=$(basename "${path}")
    cp -a "${path}" sys/mingw/lib/release/
    chmod 0644 "sys/mingw/lib/release/${file}"
  done

  verify sys/mingw/lib/debug/libpng16d.a
  verify sys/mingw/lib/release/libpng16.a
  rm -f sys/mingw/lib/debug/libpng.a sys/mingw/lib/release/libpng.a
  mv sys/mingw/lib/debug/libpng16d.a sys/mingw/lib/debug/libpng.a
  mv sys/mingw/lib/release/libpng16.a sys/mingw/lib/release/libpng.a

  env --chdir=build/vcpkg find mingw > build/vcpkg/mingw.txt
fi

# ======================================================================================================================
# windows
# ======================================================================================================================

if [ ! -f build/vcpkg/windows.txt ]; then
  print "Building windows ports ..."
  VCPKG_DISABLE_METRICS=1 \
  VCPKG_FORCE_SYSTEM_BINARIES=1 \
  VCPKG_WORKS_SYSTEM_BINARIES=1 \
  VCPKG_ROOT="${ACE}/build/src/vcpkg" \
  PATH="${ACE}/build/src/powershell:${PATH}" \
  build/src/vcpkg/vcpkg install \
    --no-print-usage \
    --overlay-ports="${ACE}/src/ports" \
    --overlay-triplets="${ACE}/src/triplets" \
    --downloads-root="${ACE}/build/downloads" \
    --x-buildtrees-root="${ACE}/build/vcpkg/buildtrees" \
    --x-packages-root="${ACE}/build/vcpkg/packages" \
    --x-install-root="${ACE}/build/vcpkg" \
    --feature-flags=-binarycaching \
    --host-triplet=linux \
    --triplet=windows \
    expat[core] libxml2[core] \
    zlib[core] liblzma[core] zstd[core] \
    readline[core] readline-win32[core] \
    lua[core,cpp,tools] yasm[core,tools]
  env --chdir=build/vcpkg find windows > build/vcpkg/windows.txt
fi

if [ ! -e build/windows/ninja-install/bin/ninja.exe ]; then
  if [ ! -e build/windows/ninja/build.ninja ]; then
    print "Configuring windows ninja ..."
    cmake -GNinja -Wno-dev \
      -DBUILD_TESTING=OFF \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX="${ACE}/build/windows/ninja-install" \
      -DCMAKE_TOOLCHAIN_FILE="${ACE}/src/toolchains/windows.cmake" \
      -B build/windows/ninja build/src/ninja
    verify build/windows/ninja/build.ninja
  fi

  print "Installing windows ninja ..."
  ninja -C build/windows/ninja install/strip
  verify build/windows/ninja-install/bin/ninja.exe
fi

if [ ! -e build/windows/llvm/build.ninja ]; then
  print "Configuring windows llvm ..."
  cmake -GNinja -Wno-dev \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="${ACE}/build/windows/llvm-install" \
    -DCMAKE_TOOLCHAIN_FILE="${ACE}/src/toolchains/windows.cmake" \
    -DLLVM_NATIVE_TOOL_DIR="${ACE}/build/llvm/tools/clang/stage2-instrumented-bins/tools/clang/stage2-bins/bin" \
    -DLLVM_DEFAULT_TARGET_TRIPLE="x86_64-w64-windows-gnu" \
    -DLLVM_TARGETS_TO_BUILD="X86" \
    -DLLVM_ENABLE_PROJECTS="clang;clang-tools-extra;lld;lldb" \
    -DLLVM_ENABLE_BINDINGS=OFF \
    -DLLVM_ENABLE_DOXYGEN=OFF \
    -DLLVM_ENABLE_LIBCXX=ON \
    -DLLVM_ENABLE_RTTI=OFF \
    -DLLVM_ENABLE_LTO=OFF \
    -DLLVM_ENABLE_LIBXML2=FORCE_ON \
    -DLLVM_ENABLE_ZLIB=FORCE_ON \
    -DLLVM_ENABLE_ZSTD=FORCE_ON \
    -DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=ON \
    -DLLVM_ENABLE_WARNINGS=OFF \
    -DLLVM_INCLUDE_BENCHMARKS=OFF \
    -DLLVM_INCLUDE_EXAMPLES=OFF \
    -DLLVM_INCLUDE_TESTS=OFF \
    -DLLVM_INCLUDE_DOCS=OFF \
    -DLLVM_USE_LINKER="lld" \
    -DLLVM_USE_SYMLINKS=OFF \
    -DCLANG_DEFAULT_CXX_STDLIB="libc++" \
    -DCLANG_DEFAULT_RTLIB="compiler-rt" \
    -DCLANG_DEFAULT_UNWINDLIB="none" \
    -DCLANG_DEFAULT_LINKER="lld" \
    -DLLDB_ENABLE_CURSES=OFF \
    -DLLDB_ENABLE_LIBEDIT=OFF \
    -DLLDB_ENABLE_PYTHON=OFF \
    -DLLDB_ENABLE_SWIG=ON \
    -DLLDB_ENABLE_LUA=ON \
    -DDEFAULT_SYSROOT=".." \
    -DZLIB_LIBRARY="${ACE}/build/vcpkg/windows/lib/libzs.a" \
    -DLIBXML2_INCLUDE_DIR="${ACE}/build/vcpkg/windows/include/libxml2" \
    -DLIBXML2_LIBRARY="${ACE}/build/vcpkg/windows/lib/libxml2.a" \
    -DLUA_INCLUDE_DIR="${ACE}/build/vcpkg/windows/include" \
    -DLUA_LIBRARIES="${ACE}/build/vcpkg/windows/lib/liblua.a" \
    -B build/windows/llvm build/src/llvm/llvm
  verify build/windows/llvm/build.ninja
fi

if [ ! -e build/windows/llvm-install/lib/lua/lldb.dll ]; then
  print "Installing windows llvm ..."
  ninja -C build/windows/llvm \
    install-lld-stripped \
    install-lldb-stripped \
    install-lldb-dap-stripped \
    install-lldb-argdumper-stripped \
    install-lldb-lua-library-stripped \
    install-lldb-server-stripped \
    install-liblldb-stripped \
    install-llvm-ar-stripped \
    install-llvm-nm-stripped \
    install-llvm-mt-stripped \
    install-llvm-rc-stripped \
    install-llvm-cvtres-stripped \
    install-llvm-cxxfilt-stripped \
    install-llvm-objcopy-stripped \
    install-llvm-objdump-stripped \
    install-llvm-strings-stripped \
    install-llvm-ranlib-stripped \
    install-llvm-strip-stripped \
    install-llvm-size-stripped \
    install-llvm-cov-stripped \
    install-llvm-lib-stripped \
    install-llvm-ml-stripped \
    install-llvm-ml64-stripped \
    install-llvm-readobj-stripped \
    install-llvm-profdata-stripped \
    install-llvm-symbolizer-stripped \
    install-llvm-dwarfdump-stripped \
    install-llvm-dlltool-stripped \
    install-llvm-windres-stripped \
    install-llvm-dwp-stripped \
    install-clang-resource-headers \
    install-clang-scan-deps-stripped \
    install-clang-stripped \
    install-clang-format-stripped \
    install-clang-query-stripped \
    install-clang-tidy-stripped \
    install-clangd-stripped \
    install-dsymutil-stripped

  verify build/windows/llvm-install/lib/lua/lldb.dll
fi

if [ ! -e build/windows/tools/Makefile ]; then
  print "Configuring windows tools ..."
  mkdir -p build/windows/tools
  env --chdir=build/windows/tools ../../src/mingw/configure \
    CC="${ACE}/bin/clang" \
    AR="${ACE}/bin/llvm-ar" \
    NM="${ACE}/bin/llvm-nm" \
    RANLIB="${ACE}/bin/llvm-ranlib" \
    OBJCOPY="${ACE}/bin/llvm-objcopy" \
    OBJDUMP="${ACE}/bin/llvm-objdump" \
    STRIP="${ACE}/bin/llvm-strip" \
    SIZE="${ACE}/bin/llvm-size" \
    CFLAGS="${MINGW_CFLAGS}" \
    LDFLAGS="${MINGW_LFLAGS}" \
    LIBTOOLFLAGS="${MINGW_LFLAGS}" \
    RCFLAGS="${MINGW_RFLAGS}" \
    --host=x86_64-w64-mingw32 \
    --with-default-win32-winnt="0x0A00" \
    --with-default-msvcrt="ucrt" \
    --prefix="${ACE}/build/windows/tools-install" \
    --with-tools="all" \
    --without-libraries \
    --without-headers \
    --without-crt \
    > build/windows/tools/configure.log 2>&1
  verify build/windows/tools/Makefile
fi

if [ ! -e build/windows/tools-install/bin/genidl.exe ]; then
  print "Installing windows tools ..."
  env --chdir=build/windows/tools make -j17 install-strip \
    > build/windows/tools/make-install-strip.log 2>&1
  verify build/windows/tools-install/bin/genidl.exe
fi

if [ ! -e build/Ace/mingw.cmake ]; then
  print "Creating Ace ..."
  cp -R sys/mingw build/Ace
  for i in clang clang-format clang-query clang-scan-deps clang-tidy clang++ clangd ld.lld lld lld-link dsymutil \
    llvm-ar llvm-cov llvm-cvtres llvm-cxxfilt llvm-dlltool llvm-dwarfdump llvm-dwp llvm-lib llvm-ml llvm-ml64 \
    llvm-mt llvm-nm llvm-objcopy llvm-objdump llvm-profdata llvm-ranlib llvm-rc llvm-readobj llvm-size \
    llvm-strings llvm-strip llvm-symbolizer llvm-windres lldb lldb-argdumper lldb-dap lldb-server
  do
    rm -f build/Ace/bin/${i}.exe
    cp -a build/windows/llvm-install/bin/${i}.exe build/Ace/bin/
  done

  rm -f build/Ace/bin/liblldb.dll
  rm -rf build/Ace/lib/lua; mkdir -p build/Ace/lib/lua
  cp -a build/windows/llvm-install/bin/liblldb.dll build/Ace/bin/
  cp -R build/windows/llvm-install/bin/liblldb.dll build/Ace/lib/lua/

  bin/llvm-strip --strip-all -o build/Ace/bin/lua.exe build/vcpkg/windows/tools/lua/lua.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/luac.exe build/vcpkg/windows/tools/lua/luac.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/yasm.exe build/vcpkg/windows/tools/yasm/yasm.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/ytasm.exe build/vcpkg/windows/tools/yasm/ytasm.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/vsyasm.exe build/vcpkg/windows/tools/yasm/vsyasm.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/ninja.exe build/windows/ninja-install/bin/ninja.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/glslc.exe build/vcpkg/mingw/tools/shaderc/glslc.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/glslang.exe build/vcpkg/mingw/tools/glslang/glslang.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/openssl.exe build/vcpkg/mingw/tools/openssl/openssl.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/spirv-as.exe build/vcpkg/mingw/tools/spirv-tools/spirv-as.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/spirv-cfg.exe build/vcpkg/mingw/tools/spirv-tools/spirv-cfg.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/spirv-diff.exe build/vcpkg/mingw/tools/spirv-tools/spirv-diff.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/spirv-dis.exe build/vcpkg/mingw/tools/spirv-tools/spirv-dis.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/spirv-link.exe build/vcpkg/mingw/tools/spirv-tools/spirv-link.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/spirv-lint.exe build/vcpkg/mingw/tools/spirv-tools/spirv-lint.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/spirv-objdump.exe build/vcpkg/mingw/tools/spirv-tools/spirv-objdump.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/spirv-opt.exe build/vcpkg/mingw/tools/spirv-tools/spirv-opt.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/spirv-reduce.exe build/vcpkg/mingw/tools/spirv-tools/spirv-reduce.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/spirv-val.exe build/vcpkg/mingw/tools/spirv-tools/spirv-val.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/gendef.exe build/windows/tools-install/bin/gendef.exe
  bin/llvm-strip --strip-all -o build/Ace/bin/genidl.exe build/windows/tools-install/bin/genidl.exe

  rm -rf build/Ace/${LLVM_RES}/lib
  rm -rf build/Ace/${LLVM_RES}/include
  mkdir -p build/Ace/${LLVM_RES} build/Ace/${LLVM_RES}/lib
  cp -R ${LLVM_RES}/lib/x86_64-w64-windows-gnu build/Ace/${LLVM_RES}/lib
  cp -R ${LLVM_RES}/include build/Ace/${LLVM_RES}/

  cp src/mingw.cmake build/Ace/mingw.cmake
  verify build/Ace/mingw.cmake
fi

# ======================================================================================================================
# cmake
# ======================================================================================================================

if [ ! -e bin/cmake ]; then
  print "Extracting cmake.tar.gz ..."
  tar xf build/src/downloads/cmake.tar.gz -C "${ACE}" --strip-components=1
  verify bin/cmake
fi

if [ ! -e build/Ace/bin/cmake.exe ]; then
  print "Extracting cmake.zip ..."
  bsdtar xf build/src/downloads/cmake.zip -C build/Ace --strip-components=1
  verify build/Ace/bin/cmake.exe
fi


# ======================================================================================================================
# archives
# ======================================================================================================================
ACE_VERSION=0.3-rc1

if [ ! -e Ace-${ACE_VERSION}.7z ]; then
  print "Creating Ace-${ACE_VERSION}.7z ..."
  env --chdir=build 7zr a "${ACE}/Ace-${ACE_VERSION}.7z" Ace
fi

if [ ! -e ace-${ACE_VERSION}.tar.xz ]; then
  print "Creating ace-${ACE_VERSION}.tar.xz ..."
  env --chdir=.. tar cJf ace/ace-${ACE_VERSION}.tar.xz --transform "s|^ace|ace-${ACE_VERSION}|" \
    ace/bin \
    ace/include \
    ace/lib \
    ace/res \
    ace/share \
    ace/sys \
    ace/linux.cmake \
    ace/mingw.cmake
fi
