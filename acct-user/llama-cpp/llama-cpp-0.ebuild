# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit acct-user

DESCRIPTION="User for the llama.cpp inference server"
ACCT_USER_ID=-1
ACCT_USER_HOME=/var/lib/llama-cpp
ACCT_USER_HOME_PERMS=0750
# render: /dev/dri/renderD* (Vulkan, ROCm) and /dev/kfd; video: NVIDIA
ACCT_USER_GROUPS=( llama-cpp render video )

acct-user_add_deps
