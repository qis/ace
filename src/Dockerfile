# docker stop ace; docker rm ace; docker rmi ace; docker builder prune
FROM debian:12-slim

ENV LC_ALL=C
ENV DEBIAN_FRONTEND=noninteractive
RUN sed -i 's|http://deb.debian.org/debian|http://mirror.yandex.ru/debian|g' /etc/apt/sources.list.d/debian.sources \
 && sed -i 's|http://security.debian.org/debian-security|http://mirror.yandex.ru/debian-security|g' /etc/apt/sources.list.d/debian.sources \
 && apt-get update && apt-get upgrade -y && apt-get dist-upgrade -y && apt-get autoremove -y --purge && apt-get clean \
 && apt-get install -y --no-install-recommends tar unzip wget ca-certificates

RUN wget -qO /tmp/cmake.tar.gz https://github.com/Kitware/CMake/releases/download/v4.3.3/cmake-4.3.3-linux-x86_64.tar.gz \
 && rm -rf /opt/cmake && mkdir -p /opt/cmake && tar xf /tmp/cmake.tar.gz -C /opt/cmake --strip-components=1 \
 && rm /tmp/cmake.tar.gz

RUN wget -qO /tmp/ninja.zip https://github.com/ninja-build/ninja/releases/download/v1.13.2/ninja-linux.zip \
 && rm -f /opt/cmake/bin/ninja && unzip -q /tmp/ninja.zip -d /opt/cmake/bin \
 && rm /tmp/ninja.zip

ENV PATH="/opt/cmake/bin:${PATH}"

RUN wget -qO /tmp/nodejs.sh https://deb.nodesource.com/setup_lts.x \
 && bash /tmp/nodejs.sh \
 && rm /tmp/nodejs.sh

RUN apt-get install -y --no-install-recommends \
 git mmdebstrap proot symlinks nodejs p7zip curl xz-utils zip unzip moreutils patch \
 autoconf autoconf-archive automake make nasm libtool patchelf pkg-config swig yasm \
 libstdc++6 libicu72 libxml2 libasound2-dev libdbus-1-dev libibus-1.0-dev libegl-dev

RUN apt-get autoremove -y --purge && apt-get clean

WORKDIR /opt/ace
