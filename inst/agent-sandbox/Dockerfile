# The image the container sandbox of harnessr runs commands in.
#
# R with testthat and git, and the packages harnessr itself imports, so a
# task mined from harnessr's history can install it and run its tests. Commands run with no network, a
# read-only root, /tmp in memory and the workspace mounted at /work; see
# ag_sandbox() and ag_sandbox_image(). Built once, on your machine, with
# ag_sandbox_image(); the build is the only step that downloads.
# Pinned by digest, so a rebuild starts from the same base even if the tag
# moves. The digest is that of the copy already on this machine.
FROM rocker/r-ver:4.4.2@sha256:df26749182af64d5263bf64149d51a427b476ed28c4e046997143be3f97fdd7c

RUN apt-get update \
 && apt-get install -y --no-install-recommends git perl \
 && rm -rf /var/lib/apt/lists/* \
 && install2.r --error --skipinstalled testthat withr \
 && rm -rf /tmp/downloaded_packages

# A layer of its own, so adding it reuses the system layer above.
# httr needs the curl and OpenSSL headers to build.
RUN apt-get update \
 && apt-get install -y --no-install-recommends libcurl4-openssl-dev libssl-dev \
 && rm -rf /var/lib/apt/lists/* \
 && install2.r --error --skipinstalled digest httr jsonlite \
 && rm -rf /tmp/downloaded_packages

WORKDIR /work
