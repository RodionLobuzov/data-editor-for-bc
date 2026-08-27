# Cloud Agent base image for the Data Editor Tool (Business Central AL / AL-Go PTE).
#
# Business Central itself only runs on Windows containers, which are not available
# in a Linux Cloud Agent VM. What IS fully supported cross-platform is compiling and
# packaging the AL apps with the official AL compiler, exactly like the AL-Go CI
# pipeline does. This image provides that toolchain: the .NET 8 runtime plus the
# Microsoft AL development tools (the `al` CLI, which wraps `alc`).
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        git \
        unzip \
        libicu74 \
        libssl3 \
        tzdata \
    && rm -rf /var/lib/apt/lists/*

# .NET 8 SDK (required by the AL development tools .NET global tool).
ENV DOTNET_ROOT=/usr/share/dotnet
ENV DOTNET_CLI_TELEMETRY_OPTOUT=1
ENV DOTNET_NOLOGO=1
RUN curl -fsSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh \
    && bash /tmp/dotnet-install.sh --channel 8.0 --install-dir "$DOTNET_ROOT" \
    && rm -f /tmp/dotnet-install.sh

# Microsoft AL development tools (provides the `al` command that invokes `alc`).
# Installed to a shared tool path so every user/shell can run it.
ENV AL_TOOL_PATH=/usr/local/dotnet-tools
RUN "$DOTNET_ROOT/dotnet" tool install \
        --tool-path "$AL_TOOL_PATH" \
        Microsoft.Dynamics.BusinessCentral.Development.Tools

ENV PATH=$DOTNET_ROOT:$AL_TOOL_PATH:$PATH

# The default runtime user for the Cloud Agent. `ubuntu` (uid 1000) already exists
# in the ubuntu:24.04 base image.
USER ubuntu
