# Testa os templates gráficos (raylib, OpenGL, Vulkan) sem tela: mesa (llvmpipe
# para OpenGL, lavapipe para Vulkan) + xvfb. Usado por tests/graficos.sh.
# As bibliotecas (lib*-dev, glslc, validação) são as que o :DevCheck instala no
# grupo Gráficos: tests/devcheck.lua confere que nenhuma daqui falta lá.
FROM ubuntu:24.04
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      build-essential cmake ninja-build git ca-certificates curl \
      libglfw3-dev libx11-dev libxrandr-dev libxinerama-dev libxcursor-dev libxi-dev libgl1-mesa-dev \
      libvulkan-dev mesa-vulkan-drivers vulkan-validationlayers glslc \
      xvfb xauth mesa-utils \
 && rm -rf /var/lib/apt/lists/*
