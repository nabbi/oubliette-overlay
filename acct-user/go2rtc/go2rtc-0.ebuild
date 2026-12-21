# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit acct-user

DESCRIPTION="User for the go2rtc camera streaming server"
ACCT_USER_ID=-1
ACCT_USER_HOME=/var/lib/go2rtc
ACCT_USER_HOME_PERMS=0750
# video: V4L2 cameras; render: ffmpeg VAAPI transcoding
ACCT_USER_GROUPS=( go2rtc video render )

acct-user_add_deps
